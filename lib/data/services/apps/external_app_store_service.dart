import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pooldeck/domain/models/external_store_models.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:yaml/yaml.dart';

export 'package:pooldeck/domain/models/external_store_models.dart';

class _BoundedOutputStream extends OutputMemoryStream {
  _BoundedOutputStream({
    required this.maxBytes,
    required this.entryName,
  });

  final int maxBytes;
  final String entryName;
  int _written = 0;

  void _checkAdd(int delta) {
    _written += delta;
    if (_written > maxBytes) {
      throw UnsafeExternalStoreArchiveException(
        'Decompressed entry "$entryName" exceeded the ${maxBytes ~/ 1024} KB safety cap during streaming decompression (possible ZIP bomb).',
      );
    }
  }

  @override
  void writeByte(int value) {
    _checkAdd(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    final count = length ?? bytes.length;
    _checkAdd(count);
    super.writeBytes(bytes, length: length);
  }
}

/// Single-ZIP local-cached `x-casaos` external app store manager.
///
/// Guarantees:
/// - **Zero silent network calls on startup** ([defaultEnabledSources] is empty).
/// - **Zero GitHub API rate-limit issues** (single branch ZIP download per sync).
/// - **Hard ZIP security gates**: 50 MB download cap, 50 MB total decompression
///   bomb cap, 512 KB per-YAML cap, and strict ZIP Slip path traversal rejection.
/// - **0ms offline search**: parsed index cached locally in app-private JSON.
class ExternalAppStoreService {
  ExternalAppStoreService({
    Directory? storageDirectory,
    this.inMemoryOnly = false,
    this.allowLoopbackForTests = false,
    this.dnsLookupOverride,
  }) : _explicitDir = storageDirectory;

  final Future<List<InternetAddress>> Function(String host)? dnsLookupOverride;

  final Directory? _explicitDir;
  final bool inMemoryOnly;
  final bool allowLoopbackForTests;

  /// Cold-start invariant: PoolDeck ships with 0 enabled external stores.
  static const List<ExternalAppStoreSource> defaultEnabledSources = [];

  static const int kMaxDownloadBytes = kExternalStoreMaxDownloadBytes;
  static const int kMaxDecompressedBytes = kExternalStoreMaxDecompressedBytes;
  static const int kMaxSingleYamlBytes = kExternalStoreMaxSingleYamlBytes;
  static const int kMaxArchiveEntries = 10000;

  static const List<ExternalStorePreset> builtInPresets =
      kBuiltInExternalStorePresets;

  final List<ExternalAppStoreSource> _sources = [];
  final Map<String, List<ExternalStoreAppEntry>> _appsBySource = {};
  bool _loaded = false;
  Completer<void>? _loadCompleter;

  List<ExternalAppStoreSource> get sources => List.unmodifiable(_sources);

  List<ExternalStoreAppEntry> get allCachedApps => [
        for (final list in _appsBySource.values) ...list,
      ];

  List<ExternalStoreAppEntry> appsForSource(String sourceId) =>
      List.unmodifiable(_appsBySource[sourceId] ?? const []);

  /// Validates an archive entry name against ZIP Slip path traversal attacks.
  static bool isSafeArchiveEntryPath(String rawName) {
    if (rawName.isEmpty || rawName.contains('\x00')) return false;
    final normalized = rawName.replaceAll(r'\', '/');
    if (normalized.startsWith('/')) return false;
    if (RegExp(r'^[a-zA-Z]:').hasMatch(normalized)) return false;
    for (final segment in normalized.split('/')) {
      if (segment == '..') return false;
    }
    return true;
  }

  /// Returns `true` when a Central Directory [header] marks a Unix symbolic
  /// link (`versionMadeBy` OS == 3 and POSIX mode `S_IFLNK` == `0xa000`).
  static bool isUnixSymlinkZipHeader(ZipFileHeader header) =>
      (header.versionMadeBy >> 8) == 3 &&
      (((header.externalFileAttributes >> 16) & 0xf000) == 0xa000);

  /// Pre-scans the ZIP Central Directory before invoking [ZipDecoder] so
  /// malicious Unix symlink bombs, excessive entry floods, ZIP Slip paths, and
  /// forged/negative ZIP64 sizes are rejected with zero entry decompression.
  static void _preScanZipCentralDirectory(List<int> zipBytes) {
    final ZipDirectory directory;
    try {
      final input = InputMemoryStream(zipBytes);
      directory = ZipDirectory()..read(input);
    } on UnsafeExternalStoreArchiveException {
      rethrow;
    } catch (e) {
      throw UnsafeExternalStoreArchiveException('Invalid ZIP archive: $e');
    }

    if (directory.filePosition < 0) {
      throw const UnsafeExternalStoreArchiveException(
        'Invalid ZIP archive: end of central directory not found.',
      );
    }
    if (directory.totalCentralDirectoryEntries < 0 ||
        directory.totalCentralDirectoryEntries > kMaxArchiveEntries ||
        directory.fileHeaders.length > kMaxArchiveEntries) {
      throw const UnsafeExternalStoreArchiveException(
        'Store archive exceeds the maximum safe entry count ($kMaxArchiveEntries).',
      );
    }

    for (final header in directory.fileHeaders) {
      if (isUnixSymlinkZipHeader(header)) {
        throw UnsafeExternalStoreArchiveException(
          'Blocked unsafe symbolic link entry [ARCHIVE_SYMLINK_REJECTED]: "${header.filename}".',
        );
      }
      if (!isSafeArchiveEntryPath(header.filename)) {
        throw UnsafeExternalStoreArchiveException(
          'Blocked unsafe ZIP Slip path traversal entry: "${header.filename}".',
        );
      }
      if (header.uncompressedSize < 0 ||
          header.compressedSize < 0 ||
          header.compressedSize > zipBytes.length ||
          header.uncompressedSize > kMaxDecompressedBytes) {
        throw UnsafeExternalStoreArchiveException(
          'Blocked suspicious ZIP header size for "${header.filename}".',
        );
      }
    }
  }

  /// Parses an `x-casaos` branch ZIP completely in memory with Central Directory
  /// symlink pre-scanning, ZIP Slip, and decompression bomb guards.
  static List<ExternalStoreAppEntry> parseZipBytes({
    required List<int> zipBytes,
    required String sourceId,
    required String sourceName,
    int maxDecompressedBytes = kMaxDecompressedBytes,
  }) {
    if (zipBytes.length > kMaxDownloadBytes) {
      final limitMb = kMaxDownloadBytes ~/ (1024 * 1024);
      throw UnsafeExternalStoreArchiveException(
        'Store archive exceeds the $limitMb MB download limit.',
      );
    }

    if (zipBytes.length < 22 || zipBytes[0] != 0x50 || zipBytes[1] != 0x4B) {
      throw const UnsafeExternalStoreArchiveException(
        'Downloaded file is not a valid ZIP archive (missing PK signature).',
      );
    }

    _preScanZipCentralDirectory(zipBytes);

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes);
    } catch (e) {
      throw UnsafeExternalStoreArchiveException('Invalid ZIP archive: $e');
    }

    var totalDecompressed = 0;
    final parsedApps = <ExternalStoreAppEntry>[];
    final seenKeys = <String>{};

    for (final file in archive.files) {
      final entryName = file.name;
      if (!isSafeArchiveEntryPath(entryName)) {
        throw UnsafeExternalStoreArchiveException(
          'Blocked unsafe ZIP Slip path traversal entry: "$entryName".',
        );
      }
      if (!file.isFile) continue;

      final lowerPath = entryName.replaceAll(r'\', '/').toLowerCase();
      final isComposeFile = lowerPath.endsWith('/docker-compose.yml') ||
          lowerPath.endsWith('/docker-compose.yaml') ||
          lowerPath == 'docker-compose.yml' ||
          lowerPath == 'docker-compose.yaml';
      if (!isComposeFile) continue;

      if (file.size > kMaxSingleYamlBytes) {
        throw UnsafeExternalStoreArchiveException(
          'Compose entry "$entryName" exceeds the 512 KB single-file limit.',
        );
      }

      final remainingBudget = maxDecompressedBytes - totalDecompressed;
      final effectiveEntryCap = remainingBudget < kMaxSingleYamlBytes
          ? remainingBudget
          : kMaxSingleYamlBytes;
      if (effectiveEntryCap <= 0) {
        throw const UnsafeExternalStoreArchiveException(
          'Archive decompression exceeded the 50 MB ZIP bomb safety limit.',
        );
      }
      final bounded = _BoundedOutputStream(
        maxBytes: effectiveEntryCap,
        entryName: entryName,
      );
      try {
        file.writeContent(bounded, freeMemory: true);
      } on UnsafeExternalStoreArchiveException {
        rethrow;
      } catch (e) {
        throw UnsafeExternalStoreArchiveException(
          'Blocked unsafe archive entry "$entryName" during streaming decompression: $e',
        );
      }
      final bytes = bounded.getBytes();
      if (bytes.length > kMaxSingleYamlBytes) {
        throw UnsafeExternalStoreArchiveException(
          'Decompressed compose entry "$entryName" exceeds the 512 KB limit (possible forged ZIP header).',
        );
      }
      totalDecompressed += bytes.length;
      if (totalDecompressed > maxDecompressedBytes) {
        throw const UnsafeExternalStoreArchiveException(
          'Archive decompression exceeded the 50 MB ZIP bomb safety limit.',
        );
      }

      final yamlText = utf8.decode(bytes, allowMalformed: true);
      final entry = _parseSingleComposeEntry(
        entryPath: entryName,
        yamlText: yamlText,
        sourceId: sourceId,
        sourceName: sourceName,
      );
      if (entry != null && seenKeys.add(entry.appKey)) {
        parsedApps.add(entry);
      }
    }

    parsedApps.sort((a, b) => a.titleEn.toLowerCase().compareTo(b.titleEn.toLowerCase()));
    return parsedApps;
  }

  static ExternalStoreAppEntry? _parseSingleComposeEntry({
    required String entryPath,
    required String yamlText,
    required String sourceId,
    required String sourceName,
  }) {
    dynamic decoded;
    try {
      decoded = loadYaml(yamlText);
      ComposeAdapterAndLinter.validateYamlBudget(decoded);
    } catch (_) {
      return null;
    }
    if (decoded is! Map) return null;
    final root = <String, dynamic>{};
    for (final e in decoded.entries) {
      root[e.key.toString()] = e.value;
    }
    final hasServices = root['services'] is Map && (root['services'] as Map).isNotEmpty;
    final hasIncludes = root['include'] is List && (root['include'] as List).isNotEmpty;
    if (!hasServices && !hasIncludes) return null;

    final segs = entryPath.replaceAll(r'\', '/').split('/');
    final folderName = segs.length >= 2 ? segs[segs.length - 2] : 'app';
    final appKey = ComposeAdapterAndLinter.sanitizeAppName(
      root['name']?.toString().trim().isNotEmpty == true
          ? root['name'].toString()
          : folderName,
    );
    final meta = ComposeAdapterAndLinter.extractCasaOsMetadata(root);

    return ExternalStoreAppEntry(
      sourceId: sourceId,
      sourceName: sourceName,
      appKey: appKey,
      titleEn: meta?.titleEn.isNotEmpty == true ? meta!.titleEn : folderName,
      titleZh: meta?.titleZh ?? '',
      taglineEn: meta?.taglineEn.isNotEmpty == true
          ? meta!.taglineEn
          : (meta?.descriptionEn ?? ''),
      taglineZh: meta?.taglineZh.isNotEmpty == true
          ? meta!.taglineZh
          : (meta?.descriptionZh ?? ''),
      category: meta?.category.isNotEmpty == true ? meta!.category : 'Community',
      iconUrl: meta?.iconUrl ?? '',
      author: meta?.author ?? '',
      portMap: meta?.portMap ?? '',
      composeYaml: yamlText,
    );
  }

  Future<Directory> _resolveRootDir() async {
    if (_explicitDir != null) {
      if (!await _explicitDir.exists()) {
        await _explicitDir.create(recursive: true);
      }
      return _explicitDir;
    }
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/pooldeck/external_stores');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Loads previously user-subscribed stores and their cached offline indexes.
  /// Never initiates any network connection!
  ///
  /// Uses a single-flight [_loadCompleter] lock so concurrent callers during
  /// cold startup wait for the same disk load instead of observing an empty
  /// intermediate cache.
  Future<void> loadLocalCache() async {
    if (_loaded) return;
    final inFlight = _loadCompleter;
    if (inFlight != null) {
      return inFlight.future;
    }
    final completer = Completer<void>();
    _loadCompleter = completer;
    try {
      if (!inMemoryOnly) {
        await _readLocalCacheFromDisk();
      }
      _loaded = true;
      completer.complete();
    } catch (e, st) {
      _loadCompleter = null;
      completer.completeError(e, st);
      rethrow;
    }
  }

  Future<void> _readLocalCacheFromDisk() async {
    try {
      final dir = await _resolveRootDir();
      final metaFile = File('${dir.path}/sources.json');
      if (!await metaFile.exists()) return;
      final raw = jsonDecode(await metaFile.readAsString());
      if (raw is! List) return;
      _sources.clear();
      _appsBySource.clear();
      for (final item in raw.whereType<Map>()) {
        final src = ExternalAppStoreSource.fromJson(Map<String, dynamic>.from(item));
        if (src.id.isEmpty) continue;
        _sources.add(src);
        final cacheFile = File('${dir.path}/cache_${src.id}.json');
        if (await cacheFile.exists()) {
          final appList = jsonDecode(await cacheFile.readAsString());
          if (appList is List) {
            _appsBySource[src.id] = appList
                .whereType<Map>()
                .map((m) => ExternalStoreAppEntry.fromJson(Map<String, dynamic>.from(m)))
                .toList();
          }
        }
      }
    } catch (e, st) {
      // Ignore corrupt local cache and start clean.
      developer.log(
        'Ignoring corrupt external store local cache.',
        name: 'pooldeck.external_store',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Adds (or updates) a store source and immediately syncs its ZIP index,
  /// either from [overrideZipBytes] (tests / local ZIP) or via HTTPS download.
  Future<ExternalAppStoreSource> addOrSyncSource({
    required String id,
    required String name,
    required String zipUrl,
    String mirrorPrefix = '',
    List<int>? overrideZipBytes,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    await loadLocalCache();
    final safeId = ComposeAdapterAndLinter.sanitizeAppName(id);
    final candidate = ExternalAppStoreSource(
      id: safeId,
      name: name.trim().isNotEmpty ? name.trim() : safeId,
      zipUrl: zipUrl.trim(),
      mirrorPrefix: mirrorPrefix.trim(),
    );

    final bytes = overrideZipBytes ??
        await _downloadZipBytes(candidate.effectiveDownloadUri, timeout: timeout);
    final sourceId = candidate.id;
    final sourceName = candidate.name;
    final entries = await Isolate.run(
      () => parseZipBytes(
        zipBytes: bytes,
        sourceId: sourceId,
        sourceName: sourceName,
      ),
    );

    final synced = candidate.copyWith(
      lastSyncedAt: DateTime.now(),
      appCount: entries.length,
    );
    _sources.removeWhere((s) => s.id == synced.id);
    _sources.add(synced);
    _appsBySource[synced.id] = entries;
    await _persistSource(synced, entries);
    return synced;
  }

  /// Removes a subscribed store and deletes its local cached index.
  Future<void> removeSource(String sourceId) async {
    await loadLocalCache();
    _sources.removeWhere((s) => s.id == sourceId);
    _appsBySource.remove(sourceId);
    if (inMemoryOnly) return;
    final dir = await _resolveRootDir();
    final cacheFile = File('${dir.path}/cache_$sourceId.json');
    if (await cacheFile.exists()) {
      await cacheFile.delete();
    }
    await _persistSourcesList(dir);
  }

  Future<void> _persistSource(
    ExternalAppStoreSource source,
    List<ExternalStoreAppEntry> entries,
  ) async {
    if (inMemoryOnly) return;
    final dir = await _resolveRootDir();
    await _persistSourcesList(dir);
    final cacheFile = File('${dir.path}/cache_${source.id}.json');
    await cacheFile.writeAsString(
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _persistSourcesList(Directory dir) async {
    final metaFile = File('${dir.path}/sources.json');
    await metaFile.writeAsString(
      jsonEncode(_sources.map((s) => s.toJson()).toList()),
    );
  }

  static String _normalizeHost(String rawHost) =>
      rawHost.trim().toLowerCase().replaceFirst(RegExp(r'\.+$'), '');

  static bool isPrivateOrLoopbackAddress(InternetAddress ip) {
    if (ip.isLoopback || ip.isLinkLocal || ip.isMulticast) return true;
    final b = ip.rawAddress;
    if (b.every((x) => x == 0)) return true; // 0.0.0.0 and :: unspecified
    if (ip.type == InternetAddressType.IPv4) {
      if (b[0] == 0 || b[0] == 10 || b[0] == 127) return true;
      if (b[0] == 169 && b[1] == 254) return true;
      if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
      if (b[0] == 192 && b[1] == 168) return true;
      if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return true;
    } else if (ip.type == InternetAddressType.IPv6) {
      // fc00::/7 Unique Local, fe80::/10 Link-Local, ::ffff:0:0/96 IPv4-mapped
      if ((b[0] & 0xfe) == 0xfc) return true;
      if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true;
      final isV4Mapped = b.take(10).every((x) => x == 0) &&
          b[10] == 0xff &&
          b[11] == 0xff;
      if (isV4Mapped) {
        final v4 = InternetAddress(
          '${b[12]}.${b[13]}.${b[14]}.${b[15]}',
          type: InternetAddressType.IPv4,
        );
        return isPrivateOrLoopbackAddress(v4);
      }
    }
    return false;
  }

  static bool _isPrivateOrLoopbackHost(String rawHost) {
    final host = _normalizeHost(rawHost);
    if (host.isEmpty) return true;
    if (host == 'localhost' ||
        host == '::1' ||
        host == '::' ||
        host == '0.0.0.0' ||
        host.endsWith('.local') ||
        host.endsWith('.localhost') ||
        host.endsWith('.internal')) {
      return true;
    }
    final ip = InternetAddress.tryParse(host);
    if (ip != null) {
      return isPrivateOrLoopbackAddress(ip);
    }
    return false;
  }

  static bool isAllowedStoreUri(
    Uri uri, {
    bool allowLoopbackForTests = false,
    bool isRedirectTarget = false,
  }) {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) return false;
    if (allowLoopbackForTests &&
        !isRedirectTarget &&
        uri.scheme == 'http' &&
        (host == '127.0.0.1' || host == 'localhost')) {
      return true;
    }
    if (uri.scheme != 'https') return false;
    if (isRedirectTarget && _isPrivateOrLoopbackHost(host)) {
      return false;
    }
    if (!allowLoopbackForTests && _isPrivateOrLoopbackHost(host)) {
      return false;
    }
    return true;
  }

  Future<List<InternetAddress>> _resolveAndValidatePublicAddresses(
    Uri targetUri,
  ) async {
    final cleanHost = _normalizeHost(targetUri.host);
    final isLoopbackTestHttp = allowLoopbackForTests &&
        targetUri.scheme == 'http' &&
        (cleanHost == '127.0.0.1' || cleanHost == 'localhost');
    final parsedIp = InternetAddress.tryParse(cleanHost);
    final List<InternetAddress> resolved;
    if (parsedIp != null) {
      resolved = [parsedIp];
    } else {
      final lookup = dnsLookupOverride ?? InternetAddress.lookup;
      resolved = await lookup(cleanHost);
    }
    if (resolved.isEmpty) {
      throw UnsafeExternalStoreArchiveException(
        'DNS lookup returned no addresses for "$cleanHost".',
      );
    }
    if (!isLoopbackTestHttp) {
      for (final addr in resolved) {
        if (isPrivateOrLoopbackAddress(addr)) {
          throw UnsafeExternalStoreArchiveException(
            'Blocked SSRF connection: "$cleanHost" resolved to private/loopback address ${addr.address}.',
          );
        }
      }
    }
    return resolved;
  }

  Future<ConnectionTask<Socket>> _pinnedConnectionFactory(
    Uri targetUri,
    String? proxyHost,
    int? proxyPort,
  ) async {
    final cleanHost = _normalizeHost(targetUri.host);
    final port = targetUri.hasPort
        ? targetUri.port
        : (targetUri.isScheme('https') ? 443 : 80);
    final isHttps = targetUri.isScheme('https');

    // Resolve and SSRF-validate BEFORE constructing ConnectionTask so DNS /
    // private-IP rejections fail the awaited connectionFactory Future directly
    // (never racing dart:_http's listener attachment with an uncaught zone error).
    final addrs = await _resolveAndValidatePublicAddresses(targetUri);

    var cancelled = false;
    ConnectionTask<Socket>? activeTcpTask;
    Socket? openedSocket;

    final socketFuture = () async {
      Object? lastErr;
      for (final addr in addrs) {
        if (cancelled) {
          throw const SocketException('Connection cancelled.');
        }
        try {
          final task = await Socket.startConnect(addr, port);
          activeTcpTask = task;
          if (cancelled) {
            task.cancel();
            throw const SocketException('Connection cancelled.');
          }
          final tcpSocket = await task.socket;
          openedSocket = tcpSocket;
          if (cancelled) {
            tcpSocket.destroy();
            throw const SocketException('Connection cancelled.');
          }
          if (!isHttps) {
            return tcpSocket;
          }
          final secure = await SecureSocket.secure(
            tcpSocket,
            host: cleanHost,
          );
          openedSocket = secure;
          if (cancelled) {
            secure.destroy();
            throw const SocketException('Connection cancelled.');
          }
          return secure;
        } catch (e) {
          lastErr = e;
          openedSocket?.destroy();
          openedSocket = null;
          if (e is UnsafeExternalStoreArchiveException || cancelled) {
            rethrow;
          }
        }
      }
      throw lastErr ??
          SocketException('Unable to connect to validated host "$cleanHost".');
    }();
    // Prevent an unhandled zone error if dart:_http attaches to task.socket on
    // a subsequent microtask while still propagating the exact error to callers.
    socketFuture.ignore();

    return ConnectionTask.fromSocket<Socket>(
      socketFuture,
      () {
        cancelled = true;
        activeTcpTask?.cancel();
        openedSocket?.destroy();
      },
    );
  }

  Future<List<int>> _downloadZipBytes(
    Uri uri, {
    required Duration timeout,
  }) async {
    if (!isAllowedStoreUri(
      uri,
      allowLoopbackForTests: allowLoopbackForTests,
    )) {
      throw const UnsafeExternalStoreArchiveException(
        'External app store URLs must use HTTPS targeting a public host.',
      );
    }
    final deadline = DateTime.now().add(timeout);
    Duration remainingBudget() {
      final rem = deadline.difference(DateTime.now());
      if (rem <= Duration.zero) {
        throw TimeoutException(
          'External store download exceeded overall ${timeout.inSeconds}s deadline.',
          timeout,
        );
      }
      return rem;
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = _pinnedConnectionFactory;
    try {
      var currentUri = uri;
      HttpClientResponse? finalResp;
      for (var hop = 0; hop <= 5; hop++) {
        final req = await client.getUrl(currentUri).timeout(remainingBudget());
        req.headers.set(HttpHeaders.userAgentHeader, 'PoolDeck/1.7');
        req.followRedirects = false;
        final resp = await req.close().timeout(remainingBudget());
        if (resp.isRedirect) {
          final loc = resp.headers.value(HttpHeaders.locationHeader);
          await resp.drain<void>().timeout(remainingBudget());
          if (loc == null || loc.trim().isEmpty) {
            throw HttpException(
              'Store redirect missing Location header (HTTP ${resp.statusCode})',
              uri: currentUri,
            );
          }
          final nextUri = currentUri.resolve(loc.trim());
          // Never allow scheme downgrade (https -> http) or SSRF redirects to
          // loopback / RFC1918 / link-local / private addresses.
          if (currentUri.scheme == 'https' && nextUri.scheme != 'https') {
            throw const UnsafeExternalStoreArchiveException(
              'Blocked insecure redirect downgrade to non-HTTPS URL.',
            );
          }
          final curHost = _normalizeHost(currentUri.host);
          final nxtHost = _normalizeHost(nextUri.host);
          final sameLoopbackTestHop = allowLoopbackForTests &&
              currentUri.scheme == 'http' &&
              nextUri.scheme == 'http' &&
              (curHost == '127.0.0.1' || curHost == 'localhost') &&
              (nxtHost == '127.0.0.1' || nxtHost == 'localhost');
          if (!sameLoopbackTestHop &&
              !isAllowedStoreUri(
                nextUri,
                allowLoopbackForTests: allowLoopbackForTests,
                isRedirectTarget: true,
              )) {
            throw const UnsafeExternalStoreArchiveException(
              'Blocked unsafe redirect to private/loopback or non-HTTPS URL.',
            );
          }
          currentUri = nextUri;
          continue;
        }
        finalResp = resp;
        break;
      }
      if (finalResp == null) {
        throw const UnsafeExternalStoreArchiveException(
          'Store download exceeded maximum redirect limit (5).',
        );
      }
      if (finalResp.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Store download failed with HTTP ${finalResp.statusCode}',
          uri: currentUri,
        );
      }
      final contentLength = finalResp.contentLength;
      final limitMb = kMaxDownloadBytes ~/ (1024 * 1024);
      if (contentLength > kMaxDownloadBytes) {
        throw UnsafeExternalStoreArchiveException(
          'Store archive exceeds the $limitMb MB download limit.',
        );
      }
      final builder = BytesBuilder(copy: false);
      var totalBytes = 0;
      await () async {
        await for (final chunk in finalResp!) {
          remainingBudget();
          totalBytes += chunk.length;
          if (totalBytes > kMaxDownloadBytes) {
            throw UnsafeExternalStoreArchiveException(
              'Store archive exceeded the $limitMb MB streaming download limit.',
            );
          }
          builder.add(chunk);
        }
      }()
          .timeout(remainingBudget());
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }
}
