/// Strongly-typed DTOs for PoolDeck v0.9.0 Sharing (SMB Edit/Presets/Share ACL,
/// NFS CRUD, iSCSI/NVMe-oF Read-Only Monitoring), Full Users & Groups, and
/// Storage Pool Lifecycle (Import / Expand / Attach / Export / Upgrade).
library;

import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/pooldeck_strict_parsing.dart';

/// Shared parser for TrueNAS JSON-RPC timestamps, supporting:
/// - Official TrueNAS EJSON `ApiTimestamp`: `{"$date": <epoch_ms>}`
/// - Numeric Unix epoch (milliseconds or seconds)
/// - ISO-8601 string
DateTime? parseTrueNasApiTimestamp(dynamic raw) {
  if (raw == null) return null;
  if (raw is Map) {
    final epoch = raw[r'$date'];
    if (epoch is num) {
      final ms = epoch.abs() < 100000000000
          ? (epoch * 1000).round()
          : epoch.round();
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    return null;
  }
  if (raw is num) {
    final ms = raw.abs() < 100000000000 ? (raw * 1000).round() : raw.round();
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }
  return DateTime.tryParse(raw.toString());
}

/// Official TrueNAS SMB share purpose preset (`sharing.smb.presets`).
class SmbPresetDto {
  const SmbPresetDto({
    required this.key,
    required this.verboseName,
  });

  final String key; // DEFAULT_SHARE, TIMEMACHINE_SHARE, MULTIPROTOCOL_SHARE, ...
  final String verboseName;
}

/// Share-level SMB ACL entry (`sharing.smb.getacl` / `sharing.smb.setacl`).
class SmbShareAclEntryDto {
  const SmbShareAclEntryDto({
    required this.aeWhoSid,
    required this.aeWhoStr,
    required this.aePerm,
    required this.aeType,
  });

  final String aeWhoSid; // e.g. S-1-1-0 (Everyone)
  final String aeWhoStr; // e.g. Everyone, alice, family
  final String aePerm; // FULL, CHANGE, READ
  final String aeType; // ALLOWED, DENIED

  Map<String, dynamic> toSetPayload() => <String, dynamic>{
        'ae_who_sid': aeWhoSid,
        'ae_perm': aePerm,
        'ae_type': aeType,
      };

  factory SmbShareAclEntryDto.fromJson(Map<String, dynamic> json) {
    final whoId = json['ae_who_id'];
    final whoStr = json['ae_who_str']?.toString() ??
        (whoId is Map ? whoId['id_type']?.toString() : null) ??
        json['ae_who_sid']?.toString() ??
        'Everyone';
    return SmbShareAclEntryDto(
      aeWhoSid: json['ae_who_sid']?.toString() ?? 'S-1-1-0',
      aeWhoStr: whoStr,
      aePerm: (json['ae_perm']?.toString() ?? 'FULL').toUpperCase(),
      aeType: (json['ae_type']?.toString() ?? 'ALLOWED').toUpperCase(),
    );
  }
}

/// Full NFS export share (`sharing.nfs.query / create / update / delete`).
class NfsShareDto {
  const NfsShareDto({
    required this.id,
    required this.path,
    this.comment = '',
    this.networks = const [],
    this.hosts = const [],
    this.ro = false,
    this.maprootUser = '',
    this.maprootGroup = '',
    this.mapallUser = '',
    this.mapallGroup = '',
    this.enabled = true,
  });

  final int id;
  final String path;
  final String comment;
  final List<String> networks;
  final List<String> hosts;
  final bool ro;
  final String maprootUser;
  final String maprootGroup;
  final String mapallUser;
  final String mapallGroup;
  final bool enabled;

  bool get isUnrestricted => enabled && networks.isEmpty && hosts.isEmpty;

  factory NfsShareDto.fromJson(Map<String, dynamic> json) {
    final rawNets = json['networks'];
    final rawHosts = json['hosts'];
    return NfsShareDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      path: json['path']?.toString() ?? '',
      comment: json['comment']?.toString() ?? '',
      networks: rawNets is List
          ? rawNets.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : const [],
      hosts: rawHosts is List
          ? rawHosts.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : const [],
      ro: json['ro'] as bool? ?? false,
      maprootUser: json['maproot_user']?.toString() ?? '',
      maprootGroup: json['maproot_group']?.toString() ?? '',
      mapallUser: json['mapall_user']?.toString() ?? '',
      mapallGroup: json['mapall_group']?.toString() ?? '',
      enabled: json['enabled'] as bool? ?? true,
    );
  }
}

/// Read-only iSCSI & NVMe-oF block storage monitor snapshot.
class BlockStorageSessionDto {
  const BlockStorageSessionDto({
    required this.protocol,
    required this.initiator,
    required this.target,
    this.clientAddress = '',
  });

  final String protocol; // iSCSI, NVMe-oF
  final String initiator;
  final String target;
  final String clientAddress;
}

class BlockStorageMonitorDto {
  const BlockStorageMonitorDto({
    this.iscsiTargetNames = const [],
    this.iscsiExtentCount = 0,
    this.iscsiSessions = const [],
    this.nvmetSubsysNames = const [],
    this.nvmetNamespaceCount = 0,
    this.nvmetSessions = const [],
  });

  final List<String> iscsiTargetNames;
  final int iscsiExtentCount;
  final List<BlockStorageSessionDto> iscsiSessions;
  final List<String> nvmetSubsysNames;
  final int nvmetNamespaceCount;
  final List<BlockStorageSessionDto> nvmetSessions;

  int get totalActiveSessions => iscsiSessions.length + nvmetSessions.length;
  int get totalTargets => iscsiTargetNames.length + nvmetSubsysNames.length;
}

/// Local TrueNAS User Group (`group.query / create / update / delete`).
class NasGroupDto {
  const NasGroupDto({
    required this.id,
    required this.gid,
    required this.name,
    this.builtin = false,
    this.smb = false,
    this.userIds = const [],
    this.roles = const [],
  });

  final int id;
  final int gid;
  final String name;
  final bool builtin;
  final bool smb;
  final List<int> userIds;
  final List<String> roles;

  factory NasGroupDto.fromJson(Map<String, dynamic> json) {
    final rawUsers = json['users'];
    final rawRoles = json['roles'];
    return NasGroupDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      gid: (json['gid'] as num?)?.toInt() ?? 0,
      name: json['group']?.toString() ?? json['name']?.toString() ?? '',
      builtin: json['builtin'] as bool? ?? false,
      smb: json['smb'] as bool? ?? false,
      userIds: rawUsers is List
          ? rawUsers.whereType<num>().map((e) => e.toInt()).toList(growable: false)
          : const [],
      roles: rawRoles is List
          ? rawRoles.map((e) => e.toString()).toList(growable: false)
          : const [],
    );
  }
}

/// Unimported ZFS storage pool discovered by `pool.import_find`.
class ImportablePoolDto {
  const ImportablePoolDto({
    required this.guid,
    required this.name,
    required this.status,
    this.hostname = '',
    this.vdevSummary = '',
  });

  final String guid;
  final String name;
  final String status; // ONLINE, DEGRADED
  final String hostname;
  final String vdevSummary;

  factory ImportablePoolDto.fromJson(Map<String, dynamic> json) {
    return ImportablePoolDto(
      guid: json['guid']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unknown Pool',
      status: (json['status']?.toString() ?? 'ONLINE').toUpperCase(),
      hostname: json['hostname']?.toString() ?? '',
      vdevSummary: json['vdev_summary']?.toString() ?? '',
    );
  }
}

/// Active SMB client session reported by TrueNAS 27.0+ `smb.status(['SESSIONS'])`.
class SmbLiveSessionDto {
  const SmbLiveSessionDto({
    required this.sessionId,
    required this.username,
    required this.clientHost,
    this.remoteMachine = '',
    this.dialect = '',
    this.encryptionCipher = '',
    this.shareNames = const [],
  });

  final String sessionId;
  final String username;
  final String clientHost;
  final String remoteMachine;
  final String dialect;
  final String encryptionCipher;
  final List<String> shareNames;

  factory SmbLiveSessionDto.fromJson(Map<String, dynamic> json) {
    final enc = json['encryption'];
    final cipher = enc is Map ? (enc['cipher']?.toString() ?? '') : '';
    final rawConns = json['share_connections'];
    final shares = <String>[];
    if (rawConns is List) {
      for (final c in rawConns) {
        if (c is Map) {
          final svc = c['service']?.toString().trim() ?? '';
          if (svc.isNotEmpty && !shares.contains(svc)) {
            shares.add(svc);
          }
        }
      }
    }
    return SmbLiveSessionDto(
      sessionId: json['session_id']?.toString() ?? '',
      username: json['username']?.toString() ?? 'guest',
      clientHost: json['hostname']?.toString() ??
          json['machine']?.toString() ??
          '',
      remoteMachine: json['remote_machine']?.toString() ?? '',
      dialect: json['session_dialect']?.toString() ?? '',
      encryptionCipher: cipher,
      shareNames: shares,
    );
  }
}

/// Open SMB file lock reported by TrueNAS 27.0+ `smb.status(['LOCKS'])`.
class SmbOpenFileLockDto {
  const SmbOpenFileLockDto({
    required this.servicePath,
    required this.filename,
    required this.username,
    this.machine = '',
    this.shareMode = '',
  });

  final String servicePath;
  final String filename;
  final String username;
  final String machine;
  final String shareMode;

  factory SmbOpenFileLockDto.fromJson(Map<String, dynamic> json) {
    return SmbOpenFileLockDto(
      servicePath: json['service_path']?.toString() ?? '',
      filename: json['filename']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      machine: json['machine']?.toString() ?? '',
      shareMode: json['share_mode']?.toString() ?? '',
    );
  }
}

/// Aggregated read-only snapshot from TrueNAS 27.0+ `smb.status`.
class SmbLiveStatusDto {
  const SmbLiveStatusDto({
    this.sessions = const [],
    this.openLocks = const [],
    this.fetchedAt,
  });

  final List<SmbLiveSessionDto> sessions;
  final List<SmbOpenFileLockDto> openLocks;
  final DateTime? fetchedAt;
}

// ═════════════════════════════════════════════════════════════════════════════
// v1.4.0 TrueNAS 27.0+ TrueSearch & WebShare DTOs
// ═════════════════════════════════════════════════════════════════════════════

class TrueSearchDatasetStatusDto {
  const TrueSearchDatasetStatusDto({
    required this.dataset,
    required this.path,
    required this.state,
    this.reason,
    this.served = false,
    this.entries,
    this.watching = false,
    this.indexSizeBytes,
  });

  final String dataset;
  final String path;
  final String state; // READY, INDEXING, UNAVAILABLE, STOPPED
  final String? reason;
  final bool served;
  final int? entries;
  final bool watching;
  final int? indexSizeBytes;

  bool get isReady => state == 'READY';

  factory TrueSearchDatasetStatusDto.fromJson(Map<String, dynamic> json) {
    return TrueSearchDatasetStatusDto(
      dataset: json['dataset']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      state: (json['state']?.toString() ?? 'STOPPED').toUpperCase(),
      reason: json['reason']?.toString(),
      served: json['served'] as bool? ?? false,
      entries: (json['entries'] as num?)?.toInt(),
      watching: json['watching'] as bool? ?? false,
      indexSizeBytes: (json['index_size'] as num?)?.toInt(),
    );
  }
}

class TrueSearchStatusDto {
  const TrueSearchStatusDto({
    this.running = false,
    this.indexBytes,
    this.freeBytes,
    this.spaceLow = false,
    this.datasets = const [],
  });

  final bool running;
  final int? indexBytes;
  final int? freeBytes;
  final bool spaceLow;
  final List<TrueSearchDatasetStatusDto> datasets;

  int get totalEntries => datasets.fold<int>(
        0,
        (acc, d) => acc + (d.entries ?? 0),
      );

  TrueSearchDatasetStatusDto? statusForPath(String targetPath) {
    final norm = targetPath.endsWith('/') && targetPath.length > 1
        ? targetPath.substring(0, targetPath.length - 1)
        : targetPath;
    for (final ds in datasets) {
      if (norm == ds.path || norm.startsWith('${ds.path}/')) {
        return ds;
      }
    }
    return null;
  }

  factory TrueSearchStatusDto.fromJson(Map<String, dynamic> json) {
    final rawDs = json['datasets'];
    final dsList = rawDs is List
        ? rawDs
            .whereType<Map>()
            .map(
              (m) => TrueSearchDatasetStatusDto.fromJson(
                Map<String, dynamic>.from(m),
              ),
            )
            .toList(growable: false)
        : const <TrueSearchDatasetStatusDto>[];
    return TrueSearchStatusDto(
      running: json['running'] as bool? ?? false,
      indexBytes: (json['index_bytes'] as num?)?.toInt(),
      freeBytes: (json['free_bytes'] as num?)?.toInt(),
      spaceLow: json['space_low'] as bool? ?? false,
      datasets: dsList,
    );
  }
}

class TrueSearchHitDto {
  const TrueSearchHitDto({
    required this.path,
    required this.name,
    required this.type,
    this.sizeBytes,
    this.mtime,
  });

  final String path;
  final String name;
  final String type; // DIRECTORY, FILE, SYMLINK, OTHER
  final int? sizeBytes;
  final DateTime? mtime;

  bool get isDirectory => type == 'DIRECTORY';

  /// Converts a TrueSearch hit into a [FileEntryDto] so it integrates directly
  /// with `SpaceFileBrowserSheet` preview & download actions.
  FileEntryDto toFileEntry() => FileEntryDto(
        name: name,
        path: path,
        type: type,
        sizeBytes: sizeBytes ?? 0,
        mtime: mtime,
      );

  factory TrueSearchHitDto.fromJson(Map<String, dynamic> json) {
    return TrueSearchHitDto(
      path: json['path']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'FILE').toUpperCase(),
      sizeBytes: (json['size'] as num?)?.toInt(),
      mtime: parseTrueNasApiTimestamp(json['mtime']),
    );
  }
}

class WebShareConfigDto {
  const WebShareConfigDto({
    this.id = 1,
    this.bindIps = const [],
    this.searchEnabled = false,
    this.passkeyPolicy = 'ENABLED',
    this.groups = const [],
    this.mcpEnabled = false,
    this.mcpAllowedGroups = const [],
    this.mcpAllowWrite = false,
  });

  final int id;
  final List<String> bindIps;
  final bool searchEnabled;
  final String passkeyPolicy; // ENABLED, DISABLED, REQUIRED
  final List<String> groups;
  final bool mcpEnabled;
  final List<String> mcpAllowedGroups;
  final bool mcpAllowWrite;

  factory WebShareConfigDto.fromJson(Map<String, dynamic> json) {
    List<String> strList(dynamic v) =>
        v is List ? v.map((e) => e.toString()).toList(growable: false) : const [];
    return WebShareConfigDto(
      id: (json['id'] as num?)?.toInt() ?? 1,
      bindIps: strList(json['bindip']),
      searchEnabled: json['search'] as bool? ?? false,
      passkeyPolicy:
          (json['passkey']?.toString() ?? 'ENABLED').toUpperCase(),
      groups: strList(json['groups']),
      mcpEnabled: json['mcp_enabled'] as bool? ?? false,
      mcpAllowedGroups: strList(json['mcp_allowed_groups']),
      mcpAllowWrite: json['mcp_allow_write'] as bool? ?? false,
    );
  }
}

class WebShareEntryDto {
  const WebShareEntryDto({
    required this.id,
    required this.name,
    required this.path,
    this.dataset,
    this.enabled = true,
    this.isHomeBase = false,
  });

  final int id;
  final String name;
  final String path;
  final String? dataset;
  final bool enabled;
  final bool isHomeBase;

  factory WebShareEntryDto.fromJson(Map<String, dynamic> json) {
    return WebShareEntryDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      dataset: json['dataset']?.toString(),
      enabled: json['enabled'] as bool? ?? true,
      isHomeBase: json['is_home_base'] as bool? ?? false,
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// v1.4.0 TrueNAS 27.0+ Native S3 Object Storage DTOs
// ═════════════════════════════════════════════════════════════════════════════

class S3ListenerDto {
  const S3ListenerDto({
    required this.address,
    this.port = 9000,
    this.tls = false,
  });

  final String address;
  final int port;
  final bool tls;

  factory S3ListenerDto.fromJson(Map<String, dynamic> json) {
    return S3ListenerDto(
      address: json['address']?.toString() ?? '0.0.0.0',
      port: (json['port'] as num?)?.toInt() ?? 9000,
      tls: json['tls'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'address': address,
        'port': port,
        'tls': tls,
      };
}

class S3GlobalConfigDto {
  const S3GlobalConfigDto({
    this.id = 1,
    this.listeners = const [],
    this.servers = 1,
    this.certificateId,
    this.region = '',
    this.logLevel = 'NOTICE',
    this.managedRootDataset = '',
  });

  final int id;
  final List<S3ListenerDto> listeners;
  final int servers;
  final int? certificateId;
  final String region;
  final String logLevel;
  final String managedRootDataset;

  factory S3GlobalConfigDto.fromJson(Map<String, dynamic> json) {
    final rawListeners = json['listeners'];
    final listeners = rawListeners is List
        ? rawListeners
            .whereType<Map>()
            .map(
              (m) => S3ListenerDto.fromJson(Map<String, dynamic>.from(m)),
            )
            .toList(growable: false)
        : const <S3ListenerDto>[];
    return S3GlobalConfigDto(
      id: (json['id'] as num?)?.toInt() ?? 1,
      listeners: listeners,
      servers: (json['servers'] as num?)?.toInt() ?? 1,
      certificateId: (json['certificate'] as num?)?.toInt(),
      region: json['region']?.toString() ?? '',
      logLevel: (json['log_level']?.toString() ?? 'NOTICE').toUpperCase(),
      managedRootDataset: json['managed_root_dataset']?.toString() ?? '',
    );
  }
}

class S3GrantDto {
  const S3GrantDto({
    required this.principalType,
    this.xid,
    required this.access,
  });

  final String principalType; // USER, GROUP, EVERYONE
  final int? xid;
  final String access; // READONLY, WRITEONLY, READWRITE, DENY

  factory S3GrantDto.fromJson(Map<String, dynamic> json) {
    return S3GrantDto(
      principalType:
          (json['principal_type']?.toString() ?? 'USER').toUpperCase(),
      xid: (json['xid'] as num?)?.toInt(),
      access: (json['access']?.toString() ?? 'READONLY').toUpperCase(),
    );
  }

  Map<String, dynamic> toJson() => {
        'principal_type': principalType,
        if (principalType != 'EVERYONE' && xid != null) 'xid': xid,
        'access': access,
      };
}

class S3BucketDto {
  const S3BucketDto({
    required this.id,
    required this.name,
    required this.dataset,
    this.layout = 'BUCKET',
    this.enabled = true,
    required this.owner,
    this.ownerUid,
    this.grants = const [],
    this.permissionsModel = 'S3',
  });

  /// Official TrueNAS 27.0 DNS-compatible S3 bucket name validator.
  static final RegExp bucketNamePattern =
      RegExp(r'^[a-z0-9][a-z0-9.-]*[a-z0-9]$');
  static final RegExp ipv4LiteralPattern =
      RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

  static bool isValidBucketName(String raw) {
    final v = raw.trim();
    if (v.length < 3 || v.length > 63) return false;
    if (v.contains('..')) return false;
    if (ipv4LiteralPattern.hasMatch(v)) return false;
    return bucketNamePattern.hasMatch(v);
  }

  final int id;
  final String name;
  final String dataset;
  final String layout; // BUCKET (R/W) or DATASET (read-only overlay)
  final bool enabled;
  final String owner;
  final int? ownerUid;
  final List<S3GrantDto> grants;
  final String permissionsModel;

  bool get isReadOnlyDatasetOverlay => layout == 'DATASET';

  factory S3BucketDto.fromJson(Map<String, dynamic> json) {
    final rawGrants = json['grants'];
    final grants = rawGrants is List
        ? rawGrants
            .whereType<Map>()
            .map((m) => S3GrantDto.fromJson(Map<String, dynamic>.from(m)))
            .toList(growable: false)
        : const <S3GrantDto>[];
    return S3BucketDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      dataset: json['dataset']?.toString() ?? '',
      layout: (json['layout']?.toString() ?? 'BUCKET').toUpperCase(),
      enabled: json['enabled'] as bool? ?? true,
      owner: json['owner']?.toString() ?? '',
      ownerUid: (json['owner_uid'] as num?)?.toInt(),
      grants: grants,
      permissionsModel:
          (json['permissions_model']?.toString() ?? 'S3').toUpperCase(),
    );
  }
}

class S3AccessKeyDto {
  const S3AccessKeyDto({
    required this.id,
    required this.name,
    this.username,
    required this.accessKey,
    this.enabled = true,
    this.expiresAt,
    this.createdAt,
    this.lastUsedAt,
    this.manageBuckets = false,
    this.status = 'ENABLED',
  });

  final int id;
  final String name;
  final String? username;
  final String accessKey;
  final bool enabled;
  final DateTime? expiresAt;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
  final bool manageBuckets;
  final String status; // ENABLED, DISABLED, EXPIRED, USER_MISSING, SECRET_LOST

  bool get isUsable => status == 'ENABLED';

  factory S3AccessKeyDto.fromJson(Map<String, dynamic> json) {
    final status = PoolDeckStrictParsing.expectKnownEnum(
      dto: 'S3AccessKeyDto',
      field: 'status',
      value: (json['status']?.toString() ?? 'ENABLED').toUpperCase(),
      allowed: const {
        'ENABLED',
        'DISABLED',
        'EXPIRED',
        'USER_MISSING',
        'SECRET_LOST',
      },
      fallback: 'ENABLED',
    );
    return S3AccessKeyDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      username: json['username']?.toString(),
      accessKey: json['access_key']?.toString() ?? '',
      enabled: json['enabled'] as bool? ?? true,
      expiresAt: parseTrueNasApiTimestamp(json['expires_at']),
      createdAt: parseTrueNasApiTimestamp(json['created_at']),
      lastUsedAt: parseTrueNasApiTimestamp(json['last_used_at']),
      manageBuckets: json['manage_buckets'] as bool? ?? false,
      status: status,
    );
  }
}

/// One-time volatile result returned by `s3.accesskey.create`, carrying the
/// newly generated SigV4 [secret] (never persisted to disk or logs).
class S3CreatedAccessKeyDto {
  const S3CreatedAccessKeyDto({
    required this.key,
    required this.secret,
  });

  final S3AccessKeyDto key;
  final String secret;
}
