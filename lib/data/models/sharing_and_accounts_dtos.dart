/// Strongly-typed DTOs for PoolDeck v0.9.0 Sharing (SMB Edit/Presets/Share ACL,
/// NFS CRUD, iSCSI/NVMe-oF Read-Only Monitoring), Full Users & Groups, and
/// Storage Pool Lifecycle (Import / Expand / Attach / Export / Upgrade).
library;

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
