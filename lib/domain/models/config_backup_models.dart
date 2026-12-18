/// Domain models for TrueNAS official configuration backups, declarative
/// read-only API audit snapshots, timeline diffs, and local plain-language notes.
library;

import 'package:pooldeck/domain/models/localized_message.dart';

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
    this.archiveFileName = '',
    this.isEncrypted = false,
    this.note = '',
  });

  final String id;
  final String serverId;
  final String hostname;
  final String truenasVersion;
  final String filename;
  final String localPath;
  final String archiveFileName;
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
      archiveFileName: archiveFileName,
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
        if (archiveFileName.isNotEmpty) 'archiveFileName': archiveFileName,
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
      archiveFileName: json['archiveFileName']?.toString() ?? '',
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
    this.vmSummaries = const {},
    this.interfaceSummaries = const {},
    this.cronJobSummaries = const {},
    this.initScriptSummaries = const {},
    this.nfsShareSummaries = const {},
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
    this.sshRootLoginEnabled,
    this.upsConfigured = false,
    this.highUsagePools = const [],
    this.ioErrorPools = const [],
    this.hotDisks = const [],
    this.encryptedDatasetCount = 0,
    this.unprotectedSharedDatasets = const [],
    this.failedReplications = const [],
    this.failedCloudSyncs = const [],
    this.guestOkShares = const [],
    this.unrestrictedNfsShares = const [],
    this.activeCertName,
    this.activeCertDaysRemaining,
    this.uiHttpsRedirect,
    this.enabledAlertServiceCount,
    this.crashedAppNames = const [],
    this.latestTagApps = const [],
    this.errorVmNames = const [],
    this.downgradedInterfaces = const [],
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
  final Map<String, String> vmSummaries;
  final Map<String, String> interfaceSummaries;
  final Map<String, String> cronJobSummaries;
  final Map<String, String> initScriptSummaries;
  final Map<String, String> nfsShareSummaries;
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
  final bool? sshRootLoginEnabled;
  final bool upsConfigured;
  final List<String> highUsagePools;
  final List<String> ioErrorPools;
  final List<String> hotDisks;
  final int encryptedDatasetCount;
  final List<String> unprotectedSharedDatasets;
  final List<String> failedReplications;
  final List<String> failedCloudSyncs;
  final List<String> guestOkShares;
  final List<String> unrestrictedNfsShares;
  final String? activeCertName;
  final int? activeCertDaysRemaining;
  final bool? uiHttpsRedirect;
  final int? enabledAlertServiceCount;
  final List<String> crashedAppNames;
  final List<String> latestTagApps;
  final List<String> errorVmNames;
  final List<String> downgradedInterfaces;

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
        'vmSummaries': vmSummaries,
        'interfaceSummaries': interfaceSummaries,
        'cronJobSummaries': cronJobSummaries,
        'initScriptSummaries': initScriptSummaries,
        'nfsShareSummaries': nfsShareSummaries,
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
        'sshRootLoginEnabled': sshRootLoginEnabled,
        'upsConfigured': upsConfigured,
        'highUsagePools': highUsagePools,
        'ioErrorPools': ioErrorPools,
        'hotDisks': hotDisks,
        'encryptedDatasetCount': encryptedDatasetCount,
        'unprotectedSharedDatasets': unprotectedSharedDatasets,
        'failedReplications': failedReplications,
        'failedCloudSyncs': failedCloudSyncs,
        'guestOkShares': guestOkShares,
        'unrestrictedNfsShares': unrestrictedNfsShares,
        'activeCertName': activeCertName,
        'activeCertDaysRemaining': activeCertDaysRemaining,
        'uiHttpsRedirect': uiHttpsRedirect,
        'enabledAlertServiceCount': enabledAlertServiceCount,
        'crashedAppNames': crashedAppNames,
        'latestTagApps': latestTagApps,
        'errorVmNames': errorVmNames,
        'downgradedInterfaces': downgradedInterfaces,
      };

  static Map<String, String> _strMap(dynamic raw) {
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  static List<String> _strList(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).toList(growable: false);
  }

  factory ConfigAuditSnapshot.fromJson(Map<String, dynamic> json) {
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
      vmSummaries: _strMap(json['vmSummaries']),
      interfaceSummaries: _strMap(json['interfaceSummaries']),
      cronJobSummaries: _strMap(json['cronJobSummaries']),
      initScriptSummaries: _strMap(json['initScriptSummaries']),
      nfsShareSummaries: _strMap(json['nfsShareSummaries']),
      dockerPool: json['dockerPool']?.toString(),
      remoteHost: json['remoteHost']?.toString(),
      updateAvailableVersion: json['updateAvailableVersion']?.toString(),
      activeAlertCount: (json['activeAlertCount'] as num?)?.toInt() ?? 0,
      hasStripePool: json['hasStripePool'] as bool? ?? false,
      hasSmbShares: json['hasSmbShares'] as bool? ?? false,
      detectedRemoteApps: _strList(json['detectedRemoteApps']),
      scrubEnabledPoolCount: (json['scrubEnabledPoolCount'] as num?)?.toInt(),
      twoFactorEnabled: json['twoFactorEnabled'] as bool?,
      sshPasswordAuthEnabled: json['sshPasswordAuthEnabled'] as bool?,
      sshRootLoginEnabled: json['sshRootLoginEnabled'] as bool?,
      upsConfigured: json['upsConfigured'] as bool? ?? false,
      highUsagePools: _strList(json['highUsagePools']),
      ioErrorPools: _strList(json['ioErrorPools']),
      hotDisks: _strList(json['hotDisks']),
      encryptedDatasetCount:
          (json['encryptedDatasetCount'] as num?)?.toInt() ?? 0,
      unprotectedSharedDatasets: _strList(json['unprotectedSharedDatasets']),
      failedReplications: _strList(json['failedReplications']),
      failedCloudSyncs: _strList(json['failedCloudSyncs']),
      guestOkShares: _strList(json['guestOkShares']),
      unrestrictedNfsShares: _strList(json['unrestrictedNfsShares']),
      activeCertName: json['activeCertName']?.toString(),
      activeCertDaysRemaining:
          (json['activeCertDaysRemaining'] as num?)?.toInt(),
      uiHttpsRedirect: json['uiHttpsRedirect'] as bool?,
      enabledAlertServiceCount:
          (json['enabledAlertServiceCount'] as num?)?.toInt(),
      crashedAppNames: _strList(json['crashedAppNames']),
      latestTagApps: _strList(json['latestTagApps']),
      errorVmNames: _strList(json['errorVmNames']),
      downgradedInterfaces: _strList(json['downgradedInterfaces']),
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
    this.domain = 'system',
    this.summaryValue,
    this.details = const [],
    this.detailMessages = const [],
    this.beforeValue,
    this.afterValue,
    this.titleMessage,
    this.summaryMessage,
    this.beforeMessage,
    this.afterMessage,
    this.recommendedRoute,
    this.nativeWebUiPath,
  });

  final String section; // system, pools, spaces, users, snapshots, apps, services, vms, network, cron, scripts, nfs
  final String domain; // storage, protection, security, runtime
  final String targetKey; // e.g. "pool:tank", "baseline:cert_expiry"
  final String title;
  final ConfigDiffType changeType;
  final String? summaryValue;
  final List<String> details;
  final List<LocalizedMessage> detailMessages;
  final String? beforeValue;
  final String? afterValue;
  final LocalizedMessage? titleMessage;
  final LocalizedMessage? summaryMessage;
  final LocalizedMessage? beforeMessage;
  final LocalizedMessage? afterMessage;

  /// Optional PoolDeck route (e.g. `/spaces`, `/storage`, `/apps`) so users can
  /// safely modify this item through guided RPC + Dry-Run instead of raw SQLite.
  final String? recommendedRoute;

  /// Optional TrueNAS native WebUI path (e.g. `/credentials/certificates`,
  /// `/system/alert-settings`, `/vm`) for power-user deep fixes.
  final String? nativeWebUiPath;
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
