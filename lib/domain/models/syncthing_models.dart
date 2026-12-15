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
  final String type;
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
