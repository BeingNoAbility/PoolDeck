/// Domain models for TrueNAS official configuration backups, declarative
/// read-only API audit snapshots, timeline diffs, and local plain-language notes.
library;

enum ConfigDiffType {
  added,
  removed,
  changed,
  baselineWarning,
  baselineOk,
}

/// Metadata record for a downloaded official TrueNAS `config.save` archive.
class OfficialConfigBackupRecord {
  const OfficialConfigBackupRecord({
    required this.id,
    required this.serverId,
    required this.hostname,
    required this.truenasVersion,
    required this.filename,
    required this.localPath,
    required this.sizeBytes,
    required this.sha256Hex,
    required this.includesSecretSeed,
    required this.includesPoolKeys,
    required this.createdAt,
    this.isEncrypted = false,
    this.note = '',
  });

  final String id;
  final String serverId;
  final String hostname;
  final String truenasVersion;
  final String filename;
  final String localPath;
  final int sizeBytes;
  final String sha256Hex;
  final bool includesSecretSeed;
  final bool includesPoolKeys;
  final DateTime createdAt;
  final bool isEncrypted;
  final String note;

  OfficialConfigBackupRecord copyWith({String? note, bool? isEncrypted}) {
    return OfficialConfigBackupRecord(
      id: id,
      serverId: serverId,
      hostname: hostname,
      truenasVersion: truenasVersion,
      filename: filename,
      localPath: localPath,
      sizeBytes: sizeBytes,
      sha256Hex: sha256Hex,
      includesSecretSeed: includesSecretSeed,
      includesPoolKeys: includesPoolKeys,
      createdAt: createdAt,
      isEncrypted: isEncrypted ?? this.isEncrypted,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'serverId': serverId,
        'hostname': hostname,
        'truenasVersion': truenasVersion,
        'filename': filename,
        'localPath': localPath,
        'sizeBytes': sizeBytes,
        'sha256Hex': sha256Hex,
        'includesSecretSeed': includesSecretSeed,
        'includesPoolKeys': includesPoolKeys,
        'createdAt': createdAt.toIso8601String(),
        'isEncrypted': isEncrypted,
        'note': note,
      };

  factory OfficialConfigBackupRecord.fromJson(Map<String, dynamic> json) {
    return OfficialConfigBackupRecord(
      id: json['id']?.toString() ?? '',
      serverId: json['serverId']?.toString() ?? '',
      hostname: json['hostname']?.toString() ?? '',
      truenasVersion: json['truenasVersion']?.toString() ?? '',
      filename: json['filename']?.toString() ?? '',
      localPath: json['localPath']?.toString() ?? '',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      sha256Hex: json['sha256Hex']?.toString() ?? '',
      includesSecretSeed: json['includesSecretSeed'] as bool? ?? true,
      includesPoolKeys: json['includesPoolKeys'] as bool? ?? true,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      isEncrypted: json['isEncrypted'] as bool? ?? false,
      note: json['note']?.toString() ?? '',
    );
  }
}

/// Declarative, human-readable JSON snapshot of core TrueNAS configuration
/// collected exclusively through read-only JSON-RPC endpoints (zero SQLite access).
class ConfigAuditSnapshot {
  const ConfigAuditSnapshot({
    required this.id,
    required this.serverId,
    required this.hostname,
    required this.truenasVersion,
    required this.capturedAt,
    required this.poolSummaries,
    required this.spaceSummaries,
    required this.userSummaries,
    required this.snapshotTaskSummaries,
    required this.appSummaries,
    required this.serviceSummaries,
    this.dockerPool,
    this.remoteHost,
    this.updateAvailableVersion,
    this.activeAlertCount = 0,
    this.hasStripePool = false,
    this.hasSmbShares = false,
    this.detectedRemoteApps = const [],
    this.scrubEnabledPoolCount,
    this.twoFactorEnabled,
    this.sshPasswordAuthEnabled,
    this.upsConfigured = false,
  });

  final String id;
  final String serverId;
  final String hostname;
  final String truenasVersion;
  final DateTime capturedAt;
  final Map<String, String> poolSummaries;
  final Map<String, String> spaceSummaries;
  final Map<String, String> userSummaries;
  final Map<String, String> snapshotTaskSummaries;
  final Map<String, String> appSummaries;
  final Map<String, String> serviceSummaries;
  final String? dockerPool;
  final String? remoteHost;
  final String? updateAvailableVersion;
  final int activeAlertCount;
  final bool hasStripePool;
  final bool hasSmbShares;
  final List<String> detectedRemoteApps;
  final int? scrubEnabledPoolCount;
  final bool? twoFactorEnabled;
  final bool? sshPasswordAuthEnabled;
  final bool upsConfigured;

  Map<String, dynamic> toJson() => {
        'id': id,
        'serverId': serverId,
        'hostname': hostname,
        'truenasVersion': truenasVersion,
        'capturedAt': capturedAt.toIso8601String(),
        'poolSummaries': poolSummaries,
        'spaceSummaries': spaceSummaries,
        'userSummaries': userSummaries,
        'snapshotTaskSummaries': snapshotTaskSummaries,
        'appSummaries': appSummaries,
        'serviceSummaries': serviceSummaries,
        'dockerPool': dockerPool,
        'remoteHost': remoteHost,
        'updateAvailableVersion': updateAvailableVersion,
        'activeAlertCount': activeAlertCount,
        'hasStripePool': hasStripePool,
        'hasSmbShares': hasSmbShares,
        'detectedRemoteApps': detectedRemoteApps,
        'scrubEnabledPoolCount': scrubEnabledPoolCount,
        'twoFactorEnabled': twoFactorEnabled,
        'sshPasswordAuthEnabled': sshPasswordAuthEnabled,
        'upsConfigured': upsConfigured,
      };

  static Map<String, String> _strMap(dynamic raw) {
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  factory ConfigAuditSnapshot.fromJson(Map<String, dynamic> json) {
    final rawRemoteApps = json['detectedRemoteApps'];
    return ConfigAuditSnapshot(
      id: json['id']?.toString() ?? '',
      serverId: json['serverId']?.toString() ?? '',
      hostname: json['hostname']?.toString() ?? '',
      truenasVersion: json['truenasVersion']?.toString() ?? '',
      capturedAt: DateTime.tryParse(json['capturedAt']?.toString() ?? '') ??
          DateTime.now(),
      poolSummaries: _strMap(json['poolSummaries']),
      spaceSummaries: _strMap(json['spaceSummaries']),
      userSummaries: _strMap(json['userSummaries']),
      snapshotTaskSummaries: _strMap(json['snapshotTaskSummaries']),
      appSummaries: _strMap(json['appSummaries']),
      serviceSummaries: _strMap(json['serviceSummaries']),
      dockerPool: json['dockerPool']?.toString(),
      remoteHost: json['remoteHost']?.toString(),
      updateAvailableVersion: json['updateAvailableVersion']?.toString(),
      activeAlertCount: (json['activeAlertCount'] as num?)?.toInt() ?? 0,
      hasStripePool: json['hasStripePool'] as bool? ?? false,
      hasSmbShares: json['hasSmbShares'] as bool? ?? false,
      detectedRemoteApps: rawRemoteApps is List
          ? rawRemoteApps.map((e) => e.toString()).toList()
          : const [],
      scrubEnabledPoolCount: (json['scrubEnabledPoolCount'] as num?)?.toInt(),
      twoFactorEnabled: json['twoFactorEnabled'] as bool?,
      sshPasswordAuthEnabled: json['sshPasswordAuthEnabled'] as bool?,
      upsConfigured: json['upsConfigured'] as bool? ?? false,
    );
  }
}

/// A single diff or baseline audit item shown in PoolDeck's Config Vault.
class ConfigDiffItem {
  const ConfigDiffItem({
    required this.section,
    required this.targetKey,
    required this.title,
    required this.changeType,
    this.beforeValue,
    this.afterValue,
    this.recommendedRoute,
  });

  final String section; // system, pools, spaces, users, snapshots, apps, services
  final String targetKey; // e.g. "pool:tank", "space:tank/photos", "app:jellyfin"
  final String title;
  final ConfigDiffType changeType;
  final String? beforeValue;
  final String? afterValue;

  /// Optional PoolDeck route (e.g. `/spaces`, `/storage`, `/apps`) so users can
  /// safely modify this item through guided RPC + Dry-Run instead of raw SQLite.
  final String? recommendedRoute;
}

/// User-authored plain-language local memo attached to any TrueNAS item
/// (stored locally in PoolDeck, never mutating TrueNAS SQLite schema).
class ConfigNoteEntry {
  const ConfigNoteEntry({
    required this.targetKey,
    required this.label,
    required this.note,
    required this.updatedAt,
  });

  final String targetKey;
  final String label;
  final String note;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'targetKey': targetKey,
        'label': label,
        'note': note,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ConfigNoteEntry.fromJson(Map<String, dynamic> json) {
    return ConfigNoteEntry(
      targetKey: json['targetKey']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
