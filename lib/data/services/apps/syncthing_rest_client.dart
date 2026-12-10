import 'dart:convert';
import 'dart:io';

import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';

/// Runtime identity returned by Syncthing `GET /rest/system/status`.
class SyncthingSystemStatus {
  const SyncthingSystemStatus({
    required this.myId,
    required this.uptimeSeconds,
  });

  final String myId;
  final int uptimeSeconds;

  factory SyncthingSystemStatus.fromJson(Map<String, dynamic> json) {
    return SyncthingSystemStatus(
      myId: json['myID']?.toString() ?? '',
      uptimeSeconds: (json['uptime'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Configured remote peer device in Syncthing (`devices[]`).
class SyncthingPeerDevice {
  const SyncthingPeerDevice({
    required this.deviceId,
    required this.name,
    required this.untrusted,
    this.paused = false,
  });

  final String deviceId;
  final String name;

  /// When true, Syncthing treats this remote NAS as an untrusted encrypted
  /// vault (encrypts both file contents and obfuscates filenames before sending).
  final bool untrusted;
  final bool paused;

  factory SyncthingPeerDevice.fromJson(Map<String, dynamic> json) {
    return SyncthingPeerDevice(
      deviceId: json['deviceID']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      untrusted: json['untrusted'] as bool? ?? false,
      paused: json['paused'] as bool? ?? false,
    );
  }
}

/// Configured folder entry in Syncthing (`folders[]`).
class SyncthingFolderConfig {
  const SyncthingFolderConfig({
    required this.id,
    required this.label,
    required this.path,
    required this.type,
    this.peerDeviceIds = const [],
    this.hasEncryptedPeer = false,
  });

  final String id;
  final String label;
  final String path;
  final String type; // sendreceive, sendonly, receiveonly, receiveencrypted
  final List<String> peerDeviceIds;
  final bool hasEncryptedPeer;

  bool get isReceiveEncrypted => type == 'receiveencrypted';

  factory SyncthingFolderConfig.fromJson(Map<String, dynamic> json) {
    final rawDevices = json['devices'];
    final peerIds = <String>[];
    var encryptedPeer = false;
    if (rawDevices is List) {
      for (final d in rawDevices.whereType<Map>()) {
        final id = d['deviceID']?.toString() ?? '';
        if (id.isNotEmpty) peerIds.add(id);
        final pw = d['encryptionPassword']?.toString() ?? '';
        if (pw.isNotEmpty) encryptedPeer = true;
      }
    }
    return SyncthingFolderConfig(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      type: json['type']?.toString() ?? 'sendreceive',
      peerDeviceIds: peerIds,
      hasEncryptedPeer: encryptedPeer,
    );
  }
}

/// Snapshot of Syncthing's current identity, peers, and folders.
class SyncthingOverviewState {
  const SyncthingOverviewState({
    required this.status,
    required this.devices,
    required this.folders,
  });

  final SyncthingSystemStatus status;
  final List<SyncthingPeerDevice> devices;
  final List<SyncthingFolderConfig> folders;
}

/// Focused client over Syncthing's ultra-stable REST API (only the 4 endpoints
/// needed for Encrypted Friend Off-site Backup pairing).
abstract interface class SyncthingRestClient {
  Future<SyncthingOverviewState> fetchOverview();

  Future<void> upsertPeerDevice({
    required String deviceId,
    required String name,
    required bool untrusted,
  });

  Future<void> upsertEncryptedFolder({
    required String folderId,
    required String label,
    required String containerPath,
    required String peerDeviceId,
    required String folderType,
    String encryptionPassword = '',
  });

  Future<double> fetchFolderCompletion({
    required String folderId,
    required String deviceId,
  });
}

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
  });

  final Uri baseUri;
  final String apiKey;
  final TofuCertVerifier certVerifier;
  final String? pinnedCertFingerprint;
  final Duration timeout;

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool allowNotFound = false,
  }) async {
    final uri = baseUri.replace(path: path, queryParameters: query);
    TofuCertificateInfo? rejectedCert;
    final client = uri.scheme == 'https'
        ? certVerifier.createHttpClient(
            pinnedFingerprint: pinnedCertFingerprint,
            connectionTimeout: timeout,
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
      final text = await utf8.decoder.bind(resp).join();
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
    final existingRaw = await _request(
      'GET',
      '/rest/config/devices/$deviceId',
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
      '/rest/config/devices/$deviceId',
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
    final existingRaw = await _request(
      'GET',
      '/rest/config/folders/$folderId',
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
      '/rest/config/folders/$folderId',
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
