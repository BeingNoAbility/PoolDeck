import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/models/syncthing_models.dart';

export 'package:pooldeck/domain/models/syncthing_models.dart';

/// Pure `dart:io` HTTP/HTTPS client communicating directly with Syncthing's
/// REST API via `X-API-Key`, using strict TOFU certificate verification when
/// connecting over HTTPS (zero blind TLS trust).
class HttpSyncthingRestClient implements SyncthingRestClient {
  HttpSyncthingRestClient({
    required this.baseUri,
    required this.apiKey,
    this.certVerifier = const TofuCertVerifier(),
    this.pinnedCertFingerprint,
    this.timeout = const Duration(seconds: 12),
    this.maxResponseBytes = kMaxResponseBytes,
  });

  /// Hard streaming response cap (4 MiB) guarding against unbounded memory
  /// exhaustion from misconfigured or hostile Syncthing endpoints.
  static const int kMaxResponseBytes = 4 * 1024 * 1024;

  final Uri baseUri;
  final String apiKey;
  final TofuCertVerifier certVerifier;
  final String? pinnedCertFingerprint;
  final Duration timeout;
  final int maxResponseBytes;

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool allowNotFound = false,
  }) async {
    final uri = baseUri.replace(path: path, queryParameters: query);
    TofuCertificateInfo? rejectedCert;
    final expectedPort =
        uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80);
    final client = uri.scheme == 'https'
        ? certVerifier.createHttpClient(
            pinnedFingerprint: pinnedCertFingerprint,
            connectionTimeout: timeout,
            expectedHost: uri.host,
            expectedPort: expectedPort,
            onRejected: (info) => rejectedCert = info,
          )
        : (HttpClient()..connectionTimeout = timeout);

    try {
      final req = await client.openUrl(method, uri).timeout(timeout);
      req.followRedirects = false;
      req.headers.set('X-API-Key', apiKey);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final resp = await req.close().timeout(timeout);
      if (resp.contentLength > maxResponseBytes) {
        throw HttpException(
          'Syncthing $method $path response exceeds $maxResponseBytes byte safety cap.',
          uri: uri,
        );
      }
      final builder = BytesBuilder(copy: false);
      var totalBytes = 0;
      await () async {
        await for (final chunk in resp) {
          totalBytes += chunk.length;
          if (totalBytes > maxResponseBytes) {
            throw HttpException(
              'Syncthing $method $path response exceeded $maxResponseBytes byte safety cap.',
              uri: uri,
            );
          }
          builder.add(chunk);
        }
      }()
          .timeout(timeout);
      final text = utf8.decode(builder.takeBytes(), allowMalformed: true);
      if (allowNotFound && resp.statusCode == HttpStatus.notFound) {
        return null;
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException(
          'Syncthing $method $path failed (${resp.statusCode}): $text',
          uri: uri,
        );
      }
      if (text.trim().isEmpty) return null;
      return jsonDecode(text);
    } on HandshakeException catch (e) {
      if (rejectedCert != null) {
        if (pinnedCertFingerprint == null || pinnedCertFingerprint!.isEmpty) {
          throw UntrustedCertificateException(rejectedCert!, wsUri: uri);
        }
        throw CertificateMismatchException(
          certificate: rejectedCert!,
          expectedFingerprint: pinnedCertFingerprint!,
          wsUri: uri,
        );
      }
      throw HttpException(
        'Syncthing TLS handshake failed for ${uri.host}:${uri.port}: ${e.message}',
        uri: uri,
      );
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<SyncthingOverviewState> fetchOverview() async {
    final results = await Future.wait<dynamic>([
      _request('GET', '/rest/system/status'),
      _request('GET', '/rest/config'),
    ]);
    final statusMap = Map<String, dynamic>.from(results[0] as Map);
    final configMap = Map<String, dynamic>.from(results[1] as Map);
    final status = SyncthingSystemStatus.fromJson(statusMap);

    final rawDevices = configMap['devices'] is List
        ? configMap['devices'] as List
        : const [];
    final devices = rawDevices
        .whereType<Map<String, dynamic>>()
        .map(SyncthingPeerDevice.fromJson)
        .where((d) => d.deviceId != status.myId)
        .toList();

    final rawFolders = configMap['folders'] is List
        ? configMap['folders'] as List
        : const [];
    final folders = rawFolders
        .whereType<Map<String, dynamic>>()
        .map(SyncthingFolderConfig.fromJson)
        .toList();

    return SyncthingOverviewState(
      status: status,
      devices: devices,
      folders: folders,
    );
  }

  @override
  Future<void> upsertPeerDevice({
    required String deviceId,
    required String name,
    required bool untrusted,
  }) async {
    // GET-then-merge PUT to preserve existing Syncthing device settings
    // (custom addresses, bandwidth limits, introducer flags, etc.).
    final encodedDeviceId = Uri.encodeComponent(deviceId);
    final existingRaw = await _request(
      'GET',
      '/rest/config/devices/$encodedDeviceId',
      allowNotFound: true,
    );
    final payload = existingRaw is Map
        ? Map<String, dynamic>.from(existingRaw)
        : <String, dynamic>{
            'addresses': ['dynamic'],
            'compression': 'metadata',
            'paused': false,
          };
    payload['deviceID'] = deviceId;
    payload['name'] = name;
    payload['untrusted'] = untrusted;

    await _request(
      'PUT',
      '/rest/config/devices/$encodedDeviceId',
      body: payload,
    );
  }

  @override
  Future<void> upsertEncryptedFolder({
    required String folderId,
    required String label,
    required String containerPath,
    required String peerDeviceId,
    required String folderType,
    String encryptionPassword = '',
  }) async {
    final status = SyncthingSystemStatus.fromJson(
      Map<String, dynamic>.from(
        await _request('GET', '/rest/system/status') as Map,
      ),
    );
    // GET-then-merge PUT: preserves existing peers, versioning policies,
    // ignorePerms, and custom scan settings instead of blind overwrite.
    final encodedFolderId = Uri.encodeComponent(folderId);
    final existingRaw = await _request(
      'GET',
      '/rest/config/folders/$encodedFolderId',
      allowNotFound: true,
    );
    final payload = existingRaw is Map
        ? Map<String, dynamic>.from(existingRaw)
        : <String, dynamic>{
            'rescanIntervalS': 3600,
            'fsWatcherEnabled': true,
          };

    final mergedDevices = <Map<String, dynamic>>[];
    final rawDevices = payload['devices'];
    if (rawDevices is List) {
      for (final d in rawDevices.whereType<Map>()) {
        final copy = Map<String, dynamic>.from(d);
        final id = copy['deviceID']?.toString() ?? '';
        if (id.isNotEmpty && id != status.myId && id != peerDeviceId) {
          mergedDevices.add(copy);
        }
      }
    }
    mergedDevices.add({'deviceID': status.myId});
    mergedDevices.add({
      'deviceID': peerDeviceId,
      if (encryptionPassword.isNotEmpty)
        'encryptionPassword': encryptionPassword,
    });

    payload['id'] = folderId;
    payload['label'] = label;
    payload['path'] = containerPath;
    payload['type'] = folderType;
    payload['devices'] = mergedDevices;

    await _request(
      'PUT',
      '/rest/config/folders/$encodedFolderId',
      body: payload,
    );
  }

  @override
  Future<double> fetchFolderCompletion({
    required String folderId,
    required String deviceId,
  }) async {
    final raw = await _request(
      'GET',
      '/rest/db/completion',
      query: {'folder': folderId, 'device': deviceId},
    );
    if (raw is Map && raw['completion'] is num) {
      return (raw['completion'] as num).toDouble().clamp(0, 100);
    }
    return 0;
  }
}

/// Deterministic in-memory Syncthing REST mock for Demo Sandbox & widget tests.
class InMemoryDemoSyncthingClient implements SyncthingRestClient {
  InMemoryDemoSyncthingClient({
    this.myDeviceId =
        'P73S4K2-POOLDEC-K2026DM-4X9W8Q1-V6B2N7M-3C5F8H2-J9K4L1P-7R2T6YA',
  });

  final String myDeviceId;
  final List<SyncthingPeerDevice> _devices = [];
  final List<SyncthingFolderConfig> _folders = [];

  @override
  Future<SyncthingOverviewState> fetchOverview() async {
    return SyncthingOverviewState(
      status: SyncthingSystemStatus(myId: myDeviceId, uptimeSeconds: 7240),
      devices: List.unmodifiable(_devices),
      folders: List.unmodifiable(_folders),
    );
  }

  @override
  Future<void> upsertPeerDevice({
    required String deviceId,
    required String name,
    required bool untrusted,
  }) async {
    _devices.removeWhere((d) => d.deviceId == deviceId);
    _devices.add(
      SyncthingPeerDevice(
        deviceId: deviceId,
        name: name,
        untrusted: untrusted,
      ),
    );
  }

  @override
  Future<void> upsertEncryptedFolder({
    required String folderId,
    required String label,
    required String containerPath,
    required String peerDeviceId,
    required String folderType,
    String encryptionPassword = '',
  }) async {
    final existing = _folders.where((f) => f.id == folderId).firstOrNull;
    final peers = <String>{
      ...?existing?.peerDeviceIds,
      myDeviceId,
      peerDeviceId,
    }.toList();
    _folders.removeWhere((f) => f.id == folderId);
    _folders.add(
      SyncthingFolderConfig(
        id: folderId,
        label: label,
        path: containerPath,
        type: folderType,
        peerDeviceIds: peers,
        hasEncryptedPeer:
            (existing?.hasEncryptedPeer ?? false) || encryptionPassword.isNotEmpty,
      ),
    );
  }

  @override
  Future<double> fetchFolderCompletion({
    required String folderId,
    required String deviceId,
  }) async =>
      100.0;
}
