import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:yaml/yaml.dart';

/// Security exception thrown when a third-party app store ZIP violates size
/// caps or attempts a ZIP Slip directory traversal attack.
class UnsafeExternalStoreArchiveException implements Exception {
  const UnsafeExternalStoreArchiveException(this.message);
  final String message;

  @override
  String toString() => 'UnsafeExternalStoreArchiveException: $message';
}

/// Curated opt-in preset definition for well-known `x-casaos` repositories.
///
/// Presets are NEVER enabled or contacted on startup — users explicitly choose
/// whether to subscribe in "Manage App Stores".
class ExternalStorePreset {
  const ExternalStorePreset({
    required this.id,
    required this.name,
    required this.zipUrl,
    required this.descriptionEn,
    required this.descriptionZh,
  });

  final String id;
  final String name;
  final String zipUrl;
  final String descriptionEn;
  final String descriptionZh;
}

/// Persisted user subscription for a third-party `x-casaos` ZIP app store.
class ExternalAppStoreSource {
  const ExternalAppStoreSource({
    required this.id,
    required this.name,
    required this.zipUrl,
    this.mirrorPrefix = '',
    this.lastSyncedAt,
    this.appCount = 0,
  });

  final String id;
  final String name;
  final String zipUrl;
  final String mirrorPrefix;
  final DateTime? lastSyncedAt;
  final int appCount;

  /// Effective download URL applying optional user mirror acceleration prefix.
  Uri get effectiveDownloadUri {
    final cleanUrl = zipUrl.trim();
    final prefix = mirrorPrefix.trim();
    if (prefix.isEmpty) return Uri.parse(cleanUrl);
    final normPrefix = prefix.endsWith('/') ? prefix : '$prefix/';
    return Uri.parse('$normPrefix$cleanUrl');
  }

  ExternalAppStoreSource copyWith({
    String? name,
    String? zipUrl,
    String? mirrorPrefix,
    DateTime? lastSyncedAt,
    int? appCount,
  }) {
    return ExternalAppStoreSource(
      id: id,
      name: name ?? this.name,
      zipUrl: zipUrl ?? this.zipUrl,
      mirrorPrefix: mirrorPrefix ?? this.mirrorPrefix,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      appCount: appCount ?? this.appCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'zipUrl': zipUrl,
        'mirrorPrefix': mirrorPrefix,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        'appCount': appCount,
      };

  factory ExternalAppStoreSource.fromJson(Map<String, dynamic> json) {
    return ExternalAppStoreSource(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      zipUrl: json['zipUrl']?.toString() ?? '',
      mirrorPrefix: json['mirrorPrefix']?.toString() ?? '',
      lastSyncedAt: json['lastSyncedAt'] != null
          ? DateTime.tryParse(json['lastSyncedAt'].toString())
          : null,
      appCount: (json['appCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Locally cached third-party app entry parsed from an `x-casaos` Compose file.
class ExternalStoreAppEntry {
  const ExternalStoreAppEntry({
    required this.sourceId,
    required this.sourceName,
    required this.appKey,
    required this.titleEn,
    required this.titleZh,
    required this.taglineEn,
    required this.taglineZh,
    required this.category,
    required this.iconUrl,
    required this.author,
    required this.portMap,
    required this.composeYaml,
  });

  final String sourceId;
  final String sourceName;
  final String appKey;
  final String titleEn;
  final String titleZh;
  final String taglineEn;
  final String taglineZh;
  final String category;
  final String iconUrl;
  final String author;
  final String portMap;
  final String composeYaml;

  String displayTitle({required bool isZh}) {
    if (isZh && titleZh.isNotEmpty) return titleZh;
    if (titleEn.isNotEmpty) return titleEn;
    if (titleZh.isNotEmpty) return titleZh;
    return appKey;
  }

  String displayTagline({required bool isZh}) {
    if (isZh && taglineZh.isNotEmpty) return taglineZh;
    if (taglineEn.isNotEmpty) return taglineEn;
    return taglineZh;
  }

  Map<String, dynamic> toJson() => {
        'sourceId': sourceId,
        'sourceName': sourceName,
        'appKey': appKey,
        'titleEn': titleEn,
        'titleZh': titleZh,
        'taglineEn': taglineEn,
        'taglineZh': taglineZh,
        'category': category,
        'iconUrl': iconUrl,
        'author': author,
        'portMap': portMap,
        'composeYaml': composeYaml,
      };

  factory ExternalStoreAppEntry.fromJson(Map<String, dynamic> json) {
    return ExternalStoreAppEntry(
      sourceId: json['sourceId']?.toString() ?? '',
      sourceName: json['sourceName']?.toString() ?? '',
      appKey: json['appKey']?.toString() ?? '',
      titleEn: json['titleEn']?.toString() ?? '',
      titleZh: json['titleZh']?.toString() ?? '',
      taglineEn: json['taglineEn']?.toString() ?? '',
      taglineZh: json['taglineZh']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Utilities',
      iconUrl: json['iconUrl']?.toString() ?? '',
      author: json['author']?.toString() ?? '',
      portMap: json['portMap']?.toString() ?? '',
      composeYaml: json['composeYaml']?.toString() ?? '',
    );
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
  }) : _explicitDir = storageDirectory;

  final Directory? _explicitDir;
  final bool inMemoryOnly;

  /// Cold-start invariant: PoolDeck ships with 0 enabled external stores.
  static const List<ExternalAppStoreSource> defaultEnabledSources = [];

  static const int kMaxDownloadBytes = 50 * 1024 * 1024; // 50 MB
  static const int kMaxDecompressedBytes = 50 * 1024 * 1024; // 50 MB
  static const int kMaxSingleYamlBytes = 512 * 1024; // 512 KB

  static const List<ExternalStorePreset> builtInPresets = [
    ExternalStorePreset(
      id: 'casaos-official',
      name: 'CasaOS AppStore',
      zipUrl:
          'https://github.com/IceWhaleTech/CasaOS-AppStore/releases/latest/download/main.zip',
      descriptionEn:
          'Official CasaOS community catalog (~180 popular home apps, ~1.5 MB release ZIP).',
      descriptionZh: 'CasaOS 官方社区应用库（约 180 款常见家用应用，轻量发行版 ZIP 约 1.5 MB）。',
    ),
    ExternalStorePreset(
      id: 'linuxserver-casaos',
      name: 'LinuxServer.io AppStore',
      zipUrl:
          'https://github.com/WisdomSky/LinuxServer-AppStore/archive/refs/heads/main.zip',
      descriptionEn:
          '240+ actively maintained LinuxServer.io Docker Compose apps (~2.9 MB ZIP).',
      descriptionZh: '240+ 款 LinuxServer.io 精选镜像应用库（持续维护，约 2.9 MB）。',
    ),
    ExternalStorePreset(
      id: 'casaos-appstore-play',
      name: 'CasaOS AppStore Play',
      zipUrl:
          'https://github.com/Cp0204/CasaOS-AppStore-Play/releases/latest/download/AppStore.zip',
      descriptionEn:
          'Popular bilingual community Docker Compose catalog (~150 apps, ~0.2 MB release ZIP).',
      descriptionZh: '高人气中英双语社区应用库（约 150 款应用，轻量发行版 ZIP 仅 0.2 MB）。',
    ),
    ExternalStorePreset(
      id: 'casaos-coolstore',
      name: 'CasaOS Coolstore',
      zipUrl:
          'https://github.com/WisdomSky/CasaOS-Coolstore/archive/refs/heads/main.zip',
      descriptionEn:
          'Curated third-party self-hosted apps by WisdomSky (~60 apps, ~1.3 MB ZIP).',
      descriptionZh: 'WisdomSky 维护的精选自托管第三方应用库（约 60 款应用，约 1.3 MB）。',
    ),
  ];

  final List<ExternalAppStoreSource> _sources = [];
  final Map<String, List<ExternalStoreAppEntry>> _appsBySource = {};
  bool _loaded = false;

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

  /// Parses an `x-casaos` branch ZIP completely in memory with ZIP Slip and
  /// decompression bomb guards.
  static List<ExternalStoreAppEntry> parseZipBytes({
    required List<int> zipBytes,
    required String sourceId,
    required String sourceName,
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

      final bytes = file.content;
      if (bytes.length > kMaxSingleYamlBytes) {
        throw UnsafeExternalStoreArchiveException(
          'Decompressed compose entry "$entryName" exceeds the 512 KB limit (possible forged ZIP header).',
        );
      }
      totalDecompressed += bytes.length;
      if (totalDecompressed > kMaxDecompressedBytes) {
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
  Future<void> loadLocalCache() async {
    if (_loaded) return;
    _loaded = true;
    if (inMemoryOnly) return;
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
    } catch (_) {
      // Ignore corrupt local cache and start clean.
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

  static bool _isAllowedStoreUri(Uri uri) =>
      uri.scheme == 'https' ||
      (uri.scheme == 'http' &&
          (uri.host == '127.0.0.1' || uri.host == 'localhost'));

  Future<List<int>> _downloadZipBytes(
    Uri uri, {
    required Duration timeout,
  }) async {
    if (!_isAllowedStoreUri(uri)) {
      throw const UnsafeExternalStoreArchiveException(
        'External app store URLs must use HTTPS.',
      );
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      var currentUri = uri;
      HttpClientResponse? finalResp;
      for (var hop = 0; hop <= 5; hop++) {
        final req = await client.getUrl(currentUri).timeout(timeout);
        req.headers.set(HttpHeaders.userAgentHeader, 'PoolDeck/1.2');
        req.followRedirects = false;
        final resp = await req.close().timeout(timeout);
        if (resp.isRedirect) {
          final loc = resp.headers.value(HttpHeaders.locationHeader);
          await resp.drain<void>().timeout(timeout);
          if (loc == null || loc.trim().isEmpty) {
            throw HttpException(
              'Store redirect missing Location header (HTTP ${resp.statusCode})',
              uri: currentUri,
            );
          }
          final nextUri = currentUri.resolve(loc.trim());
          if (!_isAllowedStoreUri(nextUri)) {
            throw const UnsafeExternalStoreArchiveException(
              'Blocked insecure redirect downgrade to non-HTTPS URL.',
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
      await for (final chunk in finalResp.timeout(timeout)) {
        totalBytes += chunk.length;
        if (totalBytes > kMaxDownloadBytes) {
          throw UnsafeExternalStoreArchiveException(
            'Store archive exceeded the $limitMb MB streaming download limit.',
          );
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }
}
