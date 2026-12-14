/// Strongly-typed DTOs mapping TrueNAS 25.04+ / 27.0+ JSON-RPC 2.0 payloads.
library;

import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';

class AuthUserDto {
  const AuthUserDto({
    required this.username,
    this.fullName,
    this.roles = const [],
  });

  final String username;
  final String? fullName;
  final List<String> roles;

  /// True when TrueNAS grants full administrative write access.
  bool get isFullAdmin =>
      roles.contains('FULL_ADMIN') || roles.isEmpty && username == 'root';

  /// True when TrueNAS RBAC explicitly restricts this user to read-only access
  /// (e.g. `READONLY_ADMIN` without `FULL_ADMIN`).
  bool get isServerReadOnly =>
      !isFullAdmin &&
      (roles.contains('READONLY_ADMIN') ||
          roles.any((r) => r.endsWith('_READ')));

  factory AuthUserDto.fromJson(Map<String, dynamic> json) {
    List<String> roles = const <String>[];
    final privilege = json['privilege'];
    if (privilege is Map) {
      final privRoles = privilege['roles'];
      if (privRoles is Map && privRoles[r'$set'] is List) {
        roles = (privRoles[r'$set'] as List).map((e) => e.toString()).toList();
      } else if (privRoles is List) {
        roles = privRoles.map((e) => e.toString()).toList();
      }
    }
    if (roles.isEmpty && json['roles'] is List) {
      roles = (json['roles'] as List).map((e) => e.toString()).toList();
    }
    return AuthUserDto(
      username: (json['pw_name'] ?? json['username'] ?? 'admin').toString(),
      fullName: json['pw_gecos']?.toString() ?? json['full_name']?.toString(),
      roles: roles,
    );
  }
}

class SystemInfoDto {
  const SystemInfoDto({
    required this.hostname,
    required this.version,
    required this.uptimeSeconds,
    required this.physMemBytes,
    required this.cores,
    required this.cpuModel,
    this.loadAvg = const [],
  });

  final String hostname;
  final String version;
  final double uptimeSeconds;
  final int physMemBytes;
  final int cores;
  final String cpuModel;
  final List<double> loadAvg;

  factory SystemInfoDto.fromJson(Map<String, dynamic> json) {
    final rawLoad = json['loadavg'];
    final load = rawLoad is List
        ? rawLoad.whereType<num>().map((e) => e.toDouble()).toList()
        : const <double>[];
    return SystemInfoDto(
      hostname: json['hostname']?.toString() ?? 'truenas',
      version: json['version']?.toString() ?? 'Unknown',
      uptimeSeconds: (json['uptime_seconds'] as num?)?.toDouble() ?? 0,
      physMemBytes: (json['physmem'] as num?)?.toInt() ?? 0,
      cores: (json['cores'] as num?)?.toInt() ?? 0,
      cpuModel: json['model']?.toString() ?? 'Unknown CPU',
      loadAvg: load,
    );
  }
}

class AlertDto {
  const AlertDto({
    required this.uuid,
    required this.level,
    required this.formatted,
    required this.klass,
    required this.dismissed,
    this.timestamp,
  });

  final String uuid;
  final String level; // INFO, NOTICE, WARNING, ERROR, CRITICAL, ALERT
  final String formatted;
  final String klass;
  final bool dismissed;
  final DateTime? timestamp;

  factory AlertDto.fromJson(Map<String, dynamic> json) {
    DateTime? ts;
    final dt = json['datetime'];
    if (dt is Map && dt[r'$date'] is num) {
      ts = DateTime.fromMillisecondsSinceEpoch((dt[r'$date'] as num).toInt());
    } else if (dt is String) {
      ts = DateTime.tryParse(dt);
    }
    return AlertDto(
      uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
      level: (json['level']?.toString() ?? 'INFO').toUpperCase(),
      formatted: json['formatted']?.toString() ??
          json['text']?.toString() ??
          'System notice',
      klass: json['klass']?.toString() ?? 'General',
      dismissed: json['dismissed'] as bool? ?? false,
      timestamp: ts,
    );
  }
}

class UpdateAvailabilityDto {
  const UpdateAvailabilityDto({
    required this.status,
    this.newVersion,
    this.changelog,
  });

  final String status; // AVAILABLE, UNAVAILABLE, REBOOT_REQUIRED
  final String? newVersion;
  final String? changelog;

  bool get isAvailable => status == 'AVAILABLE';

  factory UpdateAvailabilityDto.fromJson(Map<String, dynamic> json) {
    return UpdateAvailabilityDto(
      status: (json['status']?.toString() ?? 'UNAVAILABLE').toUpperCase(),
      newVersion: json['version']?.toString(),
      changelog: json['changelog']?.toString(),
    );
  }

  /// Parses TrueNAS 25.10+ `update.available_versions` list response.
  static UpdateAvailabilityDto? fromAvailableVersions(List<dynamic> list) {
    for (final item in list.whereType<Map>()) {
      final versionObj = item['version'];
      if (versionObj is Map && versionObj['version'] != null) {
        return UpdateAvailabilityDto(
          status: 'AVAILABLE',
          newVersion: versionObj['version'].toString(),
          changelog: versionObj['release_notes']?.toString(),
        );
      }
    }
    return const UpdateAvailabilityDto(status: 'UNAVAILABLE');
  }
}

class DiskDto {
  const DiskDto({
    required this.name,
    required this.serial,
    required this.model,
    required this.sizeBytes,
    this.identifier = '',
    this.pool,
    this.type = 'UNKNOWN',
    this.bus = '',
    this.temperatureCelsius,
    this.isUnused = false,
    this.exportedZpool,
    this.rotationRate,
    this.transferMode = '',
    this.hddStandby = '',
    this.advPowerMgmt = '',
    this.subsystem = '',
    this.description = '',
  });

  final String name;
  final String serial;
  final String model;
  final int sizeBytes;

  /// TrueNAS canonical disk identifier (e.g. `{serial}PD-HDD4G-04`), required
  /// by `pool.replace` (`options.disk`).
  final String identifier;
  final String? pool;
  final String type; // HDD, SSD, UNKNOWN
  final String bus;
  final int? temperatureCelsius;
  final bool isUnused;

  /// Non-null when TrueNAS `disk.details['used']` reports a stale exported ZFS
  /// pool label (`exported_zpool`) with no active `imported_zpool`, allowing
  /// PoolDeck to surface second-hand ZFS drives for quick-wipe & reuse.
  final String? exportedZpool;

  /// Extended hardware & power metadata returned natively by `disk.query`.
  final int? rotationRate;
  final String transferMode;
  final String hddStandby;
  final String advPowerMgmt;
  final String subsystem;
  final String description;

  bool get hasExportedZpool =>
      exportedZpool != null && exportedZpool!.isNotEmpty;

  /// Identifier to pass to TrueNAS `pool.replace`, falling back to [name]
  /// only if the server omitted `identifier`.
  String get replaceIdentifier => identifier.isNotEmpty ? identifier : name;

  /// True for zero-capacity virtual/empty media readers or unattached controller
  /// slots that should not clutter drive counts or pool creation wizards.
  bool get isPhantomZeroSize => sizeBytes <= 0;

  DiskDto copyWith({
    int? temperatureCelsius,
    bool? isUnused,
    String? exportedZpool,
  }) {
    return DiskDto(
      name: name,
      serial: serial,
      model: model,
      sizeBytes: sizeBytes,
      identifier: identifier,
      pool: pool,
      type: type,
      bus: bus,
      temperatureCelsius: temperatureCelsius ?? this.temperatureCelsius,
      isUnused: isUnused ?? this.isUnused,
      exportedZpool: exportedZpool ?? this.exportedZpool,
      rotationRate: rotationRate,
      transferMode: transferMode,
      hddStandby: hddStandby,
      advPowerMgmt: advPowerMgmt,
      subsystem: subsystem,
      description: description,
    );
  }

  factory DiskDto.fromJson(Map<String, dynamic> json, {bool isUnused = false}) {
    final poolValue = json['pool']?.toString();
    final exported = json['exported_zpool']?.toString();
    final rawRpm = json['rotationrate'];
    final rpm = rawRpm is num && rawRpm > 0 ? rawRpm.toInt() : null;
    return DiskDto(
      name: json['name']?.toString() ?? json['devname']?.toString() ?? 'disk',
      serial: json['serial']?.toString() ?? '',
      model: json['model']?.toString() ?? 'Storage Drive',
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      identifier: json['identifier']?.toString() ?? '',
      pool: (poolValue == null || poolValue.isEmpty) ? null : poolValue,
      type: (json['type']?.toString() ?? 'UNKNOWN').toUpperCase(),
      bus: json['bus']?.toString() ?? '',
      isUnused: isUnused,
      exportedZpool: (exported == null || exported.isEmpty) ? null : exported,
      rotationRate: rpm,
      transferMode: json['transfermode']?.toString() ?? '',
      hddStandby: json['hddstandby']?.toString() ?? '',
      advPowerMgmt: json['advpowermgmt']?.toString() ?? '',
      subsystem: json['subsystem']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
    );
  }
}

/// On-demand 24-hour thermal aggregates & temperature alerts for a single disk,
/// sourced from TrueNAS 25.10 `disk.temperature_agg` & `disk.temperature_alerts`.
class DiskThermalStatsDto {
  const DiskThermalStatsDto({
    required this.diskName,
    this.minC,
    this.avgC,
    this.maxC,
    this.alertMessages = const [],
  });

  final String diskName;
  final double? minC;
  final double? avgC;
  final double? maxC;
  final List<String> alertMessages;

  bool get hasRange => minC != null || avgC != null || maxC != null;
}

/// Individual member disk inside a ZFS Vdev (retains `guid` & `unavail_disk`
/// metadata for faulty/removed drives so PoolDeck can guide safe replacement).
class VdevDiskMemberDto {
  const VdevDiskMemberDto({
    required this.guid,
    required this.name,
    required this.status,
    this.diskName,
    this.readErrors = 0,
    this.writeErrors = 0,
    this.checksumErrors = 0,
    this.unavailDisk,
  });

  final String guid;
  final String name;
  final String status; // ONLINE, DEGRADED, FAULTED, OFFLINE, REMOVED, UNAVAIL
  final String? diskName;
  final int readErrors;
  final int writeErrors;
  final int checksumErrors;
  final DiskDto? unavailDisk;

  bool get isHealthy =>
      status == 'ONLINE' &&
      readErrors == 0 &&
      writeErrors == 0 &&
      checksumErrors == 0;

  bool get hasIoErrors =>
      readErrors > 0 || writeErrors > 0 || checksumErrors > 0;

  bool get needsReplacement =>
      status == 'REMOVED' ||
      status == 'FAULTED' ||
      status == 'UNAVAIL' ||
      status == 'OFFLINE' ||
      status == 'DEGRADED';

  bool get isAlreadyOfflineOrMissing =>
      status == 'REMOVED' || status == 'OFFLINE' || status == 'UNAVAIL';

  /// Effective device name (`disk` when online, or `unavail_disk.name` when removed).
  String get displayDiskName => diskName ?? unavailDisk?.name ?? name;

  factory VdevDiskMemberDto.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] is Map ? json['stats'] as Map : const {};
    final unavail = json['unavail_disk'];
    return VdevDiskMemberDto(
      guid: json['guid']?.toString() ?? json['name']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      status: (json['status']?.toString() ?? 'ONLINE').toUpperCase(),
      diskName: json['disk']?.toString(),
      readErrors: (stats['read_errors'] as num?)?.toInt() ?? 0,
      writeErrors: (stats['write_errors'] as num?)?.toInt() ?? 0,
      checksumErrors: (stats['checksum_errors'] as num?)?.toInt() ?? 0,
      unavailDisk: unavail is Map<String, dynamic>
          ? DiskDto.fromJson(unavail)
          : null,
    );
  }
}

class VdevTopologyDto {
  const VdevTopologyDto({
    required this.type,
    required this.status,
    required this.diskNames,
    this.guid = '',
    this.members = const [],
  });

  final String type; // MIRROR, RAIDZ1, RAIDZ2, STRIPE, DRAID, DISK
  final String status;
  final List<String> diskNames;
  final String guid;
  final List<VdevDiskMemberDto> members;

  factory VdevTopologyDto.fromJson(Map<String, dynamic> json) {
    final children = json['children'];
    final disks = <String>[];
    final members = <VdevDiskMemberDto>[];
    if (children is List && children.isNotEmpty) {
      for (final child in children.whereType<Map<String, dynamic>>()) {
        final member = VdevDiskMemberDto.fromJson(child);
        members.add(member);
        final disk = child['disk']?.toString() ??
            member.unavailDisk?.name ??
            child['name']?.toString();
        if (disk != null && disk.isNotEmpty) {
          disks.add(disk);
        }
      }
    } else if (json['disk'] != null || json['unavail_disk'] != null) {
      final member = VdevDiskMemberDto.fromJson(json);
      members.add(member);
      disks.add(member.displayDiskName);
    }
    return VdevTopologyDto(
      type: (json['type']?.toString() ?? 'UNKNOWN').toUpperCase(),
      status: (json['status']?.toString() ?? 'ONLINE').toUpperCase(),
      diskNames: disks,
      guid: json['guid']?.toString() ??
          (members.isNotEmpty ? members.first.guid : ''),
      members: members,
    );
  }
}

class PoolScanDto {
  const PoolScanDto({
    required this.function,
    required this.state,
    this.percentage = 0,
    this.errors = 0,
  });

  final String function; // SCRUB, RESILVER, NONE
  final String state; // SCANNING, FINISHED, CANCELED
  final double percentage;
  final int errors;

  bool get isResilvering => function == 'RESILVER' && state == 'SCANNING';

  factory PoolScanDto.fromJson(Map<String, dynamic> json) {
    return PoolScanDto(
      function: (json['function']?.toString() ?? 'NONE').toUpperCase(),
      state: (json['state']?.toString() ?? 'FINISHED').toUpperCase(),
      percentage: (json['percentage'] as num?)?.toDouble() ?? 0,
      errors: (json['errors'] as num?)?.toInt() ?? 0,
    );
  }
}

class PoolDto {
  const PoolDto({
    required this.id,
    required this.name,
    required this.status,
    required this.healthy,
    required this.sizeBytes,
    required this.allocatedBytes,
    required this.freeBytes,
    this.dataVdevs = const [],
    this.specialVdevs = const [],
    this.dedupVdevs = const [],
    this.cacheVdevs = const [],
    this.logVdevs = const [],
    this.spareVdevs = const [],
    this.autoTrim = 'OFF',
    this.statusDetail,
    this.scan,
  });

  final int id;
  final String name;
  final String status; // ONLINE, DEGRADED, FAULTED, OFFLINE
  final bool healthy;
  final int sizeBytes;
  final int allocatedBytes;
  final int freeBytes;
  final List<VdevTopologyDto> dataVdevs;
  final List<VdevTopologyDto> specialVdevs;
  final List<VdevTopologyDto> dedupVdevs;
  final List<VdevTopologyDto> cacheVdevs;
  final List<VdevTopologyDto> logVdevs;
  final List<VdevTopologyDto> spareVdevs;
  final String autoTrim; // ON, OFF
  final String? statusDetail;
  final PoolScanDto? scan;

  bool get isAutoTrimEnabled => autoTrim.toUpperCase() == 'ON';

  List<VdevDiskMemberDto> get allDataMembers =>
      dataVdevs.expand((v) => v.members).toList(growable: false);

  /// Every physical member across ALL vdev classes (data, special metadata,
  /// dedup, cache/L2ARC, log/SLOG, and spare) so critical non-data vdev
  /// failures (such as a degraded Special Metadata mirror) are never missed.
  List<VdevDiskMemberDto> get allMembers => [
        ...dataVdevs.expand((v) => v.members),
        ...specialVdevs.expand((v) => v.members),
        ...dedupVdevs.expand((v) => v.members),
        ...logVdevs.expand((v) => v.members),
        ...cacheVdevs.expand((v) => v.members),
        ...spareVdevs.expand((v) => v.members),
      ];

  List<VdevDiskMemberDto> get faultyMembers =>
      allMembers.where((m) => m.needsReplacement).toList(growable: false);

  List<VdevDiskMemberDto> get ioErrorMembers =>
      allMembers.where((m) => m.hasIoErrors && !m.needsReplacement).toList(growable: false);

  static List<VdevTopologyDto> _parseVdevs(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(VdevTopologyDto.fromJson)
        .toList();
  }

  factory PoolDto.fromJson(Map<String, dynamic> json) {
    final topo = json['topology'] is Map<String, dynamic>
        ? json['topology'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return PoolDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'pool',
      status: (json['status']?.toString() ?? 'UNKNOWN').toUpperCase(),
      healthy: json['healthy'] as bool? ?? false,
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      allocatedBytes: (json['allocated'] as num?)?.toInt() ?? 0,
      freeBytes: (json['free'] as num?)?.toInt() ?? 0,
      dataVdevs: _parseVdevs(topo['data']),
      specialVdevs: _parseVdevs(topo['special']),
      dedupVdevs: _parseVdevs(topo['dedup']),
      cacheVdevs: _parseVdevs(topo['cache']),
      logVdevs: _parseVdevs(topo['log']),
      spareVdevs: _parseVdevs(topo['spare']),
      autoTrim: ((json['autotrim'] is Map)
              ? (json['autotrim'] as Map)['value']?.toString()
              : json['autotrim']?.toString())
          ?.toUpperCase() ??
          'OFF',
      statusDetail: json['status_detail']?.toString(),
      scan: json['scan'] is Map<String, dynamic>
          ? PoolScanDto.fromJson(json['scan'] as Map<String, dynamic>)
          : null,
    );
  }
}

class DatasetDto {
  const DatasetDto({
    required this.id,
    required this.name,
    required this.pool,
    required this.mountpoint,
    required this.comments,
    required this.usedBytes,
    required this.availableBytes,
    required this.aclType,
    required this.aclMode,
    this.type = 'FILESYSTEM',
    this.isEncrypted = false,
    this.locked = false,
    this.recordSize = '',
    this.compression = '',
    this.quotaBytes = 0,
    this.refQuotaBytes = 0,
    this.atime = '',
    this.sync = '',
    this.encryptionRoot = '',
    this.keyFormat = '',
    this.keyLoaded = false,
  });

  final String id;
  final String name;
  final String pool;
  final String mountpoint;
  final String comments;
  final int usedBytes;
  final int availableBytes;
  final String aclType;
  final String aclMode;
  final String type; // FILESYSTEM or VOLUME (ZVOL)
  final bool isEncrypted;
  final bool locked;
  final String recordSize;
  final String compression;
  final int quotaBytes;
  final int refQuotaBytes;
  final String atime;
  final String sync;
  final String encryptionRoot;
  final String keyFormat; // PASSPHRASE, HEX, or empty
  final bool keyLoaded;

  bool get isZvol => type.toUpperCase() == 'VOLUME';

  /// True when this dataset owns its own encryption root (i.e. can be directly
  /// unlocked/locked via `pool.dataset.unlock` / `pool.dataset.lock`).
  bool get isEncryptionRoot =>
      isEncrypted &&
      (encryptionRoot.isEmpty ||
          encryptionRoot == name ||
          encryptionRoot == id);

  bool get isPassphraseEncrypted => keyFormat.toUpperCase() == 'PASSPHRASE';

  int get nestingDepth => name.split('/').length - 1;

  static int _extractParsedInt(dynamic field) {
    if (field is num) return field.toInt();
    if (field is Map && field['parsed'] is num) {
      return (field['parsed'] as num).toInt();
    }
    return 0;
  }

  static String _extractValueString(dynamic field) {
    if (field is String) return field;
    if (field is Map && field['value'] != null) {
      return field['value'].toString();
    }
    return '';
  }

  factory DatasetDto.fromJson(
    Map<String, dynamic> json, {
    TrueNasApiDialect? dialect,
  }) {
    final resolvedComments = dialect != null
        ? dialect.extractDatasetComments(json)
        : () {
            final top = _extractValueString(json['comments']);
            if (top.isNotEmpty) return top;
            final userProps = json['user_properties'];
            if (userProps is Map) {
              return _extractValueString(userProps['comments']);
            }
            return '';
          }();
    return DatasetDto(
      id: json['id']?.toString() ?? json['name']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      pool: json['pool']?.toString() ?? '',
      mountpoint: json['mountpoint']?.toString() ?? '',
      comments: resolvedComments,
      usedBytes: _extractParsedInt(json['used']),
      availableBytes: _extractParsedInt(json['available']),
      aclType: _extractValueString(json['acltype']).toUpperCase(),
      aclMode: _extractValueString(json['aclmode']).toUpperCase(),
      type: (json['type']?.toString() ?? 'FILESYSTEM').toUpperCase(),
      isEncrypted: json['encrypted'] as bool? ?? false,
      locked: json['locked'] as bool? ?? false,
      recordSize: _extractValueString(json['recordsize']),
      compression: _extractValueString(json['compression']),
      quotaBytes: _extractParsedInt(json['quota']),
      refQuotaBytes: _extractParsedInt(json['refquota']),
      atime: _extractValueString(json['atime']).toUpperCase(),
      sync: _extractValueString(json['sync']).toUpperCase(),
      encryptionRoot: json['encryption_root']?.toString() ?? '',
      keyFormat: _extractValueString(json['key_format']).toUpperCase(),
      keyLoaded: json['key_loaded'] as bool? ?? false,
    );
  }
}

class AclEntryDto {
  const AclEntryDto({
    required this.tag,
    required this.type,
    this.id,
    this.who,
    this.basicPerm,
    this.hasAdvancedFlags = false,
    this.rawPerms,
    this.rawFlags,
  });

  final String tag; // owner@, group@, everyone@, USER, GROUP
  final String type; // ALLOW, DENY
  final int? id;
  final String? who;
  final String? basicPerm; // FULL_CONTROL, MODIFY, READ, TRAVERSE
  final bool hasAdvancedFlags;
  final Map<String, dynamic>? rawPerms;
  final Map<String, dynamic>? rawFlags;

  /// Converts this entry back into a clean TrueNAS `filesystem.setacl` DACL map
  /// so non-family ACEs (e.g. `USER/GROUP 568 apps`) can be preserved losslessly.
  Map<String, dynamic> toSetAclEntry() {
    return <String, dynamic>{
      'tag': tag,
      if (id != null) 'id': id,
      'type': type,
      'perms': rawPerms ?? {'BASIC': basicPerm ?? 'READ'},
      'flags': rawFlags ?? const {'BASIC': 'INHERIT'},
    };
  }

  factory AclEntryDto.fromJson(Map<String, dynamic> json) {
    final flags = json['flags'];
    var advanced = false;
    Map<String, dynamic>? rawFlags;
    if (flags is Map) {
      rawFlags = Map<String, dynamic>.from(flags);
      if (flags.containsKey('BASIC')) {
        advanced = false;
      } else {
        // TrueNAS expanded NFSv4 flags always carry 5 boolean keys
        // (FILE_INHERIT, DIRECTORY_INHERIT, NO_PROPAGATE_INHERIT, INHERIT_ONLY,
        // INHERITED). Only flag genuinely non-standard TRUE inheritance flags!
        const standardFlags = {
          'FILE_INHERIT',
          'DIRECTORY_INHERIT',
          'INHERITED',
        };
        advanced = flags.entries.any(
          (e) =>
              e.value == true &&
              !standardFlags.contains(e.key.toString().toUpperCase()),
        );
      }
    }
    String? basic;
    Map<String, dynamic>? rawPerms;
    final perms = json['perms'];
    if (perms is Map) {
      rawPerms = Map<String, dynamic>.from(perms);
      if (perms['BASIC'] != null) {
        basic = perms['BASIC'].toString().toUpperCase();
      } else if (perms['WRITE_ACL'] == true || perms['WRITE_OWNER'] == true) {
        basic = 'FULL_CONTROL';
      } else if (perms['WRITE_DATA'] == true || perms['APPEND_DATA'] == true) {
        basic = 'MODIFY';
      } else if (perms['READ_DATA'] == true) {
        basic = 'READ';
      }
    }
    return AclEntryDto(
      tag: json['tag']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'ALLOW').toUpperCase(),
      id: (json['id'] as num?)?.toInt(),
      who: json['who']?.toString(),
      basicPerm: basic,
      hasAdvancedFlags: advanced,
      rawPerms: rawPerms,
      rawFlags: rawFlags,
    );
  }
}

class FilesystemAclDto {
  const FilesystemAclDto({
    required this.path,
    required this.aclType,
    required this.trivial,
    this.entries = const [],
  });

  final String path;
  final String aclType; // NFS4, POSIX1E
  final bool trivial;
  final List<AclEntryDto> entries;

  factory FilesystemAclDto.fromJson(Map<String, dynamic> json) {
    final rawAcl = json['acl'];
    final entries = rawAcl is List
        ? rawAcl
            .whereType<Map<String, dynamic>>()
            .map(AclEntryDto.fromJson)
            .toList()
        : const <AclEntryDto>[];
    return FilesystemAclDto(
      path: json['path']?.toString() ?? '',
      aclType: (json['acltype']?.toString() ?? 'POSIX1E').toUpperCase(),
      trivial: json['trivial'] as bool? ?? true,
      entries: entries,
    );
  }
}

class SmbShareDto {
  const SmbShareDto({
    required this.id,
    required this.name,
    required this.path,
    required this.comment,
    required this.enabled,
    required this.purpose,
    this.browsable = true,
    this.accessBasedShareEnumeration = false,
    this.guestOk = false,
    this.options = const {},
  });

  final int id;
  final String name;
  final String path;
  final String comment;
  final bool enabled;
  final String purpose;
  final bool browsable;
  final bool accessBasedShareEnumeration;
  final bool guestOk;
  final Map<String, dynamic> options;

  factory SmbShareDto.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final optsMap = rawOpts is Map ? rawOpts : const <dynamic, dynamic>{};
    return SmbShareDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      comment: json['comment']?.toString() ?? '',
      enabled: json['enabled'] as bool? ?? true,
      purpose: json['purpose']?.toString() ?? 'DEFAULT_SHARE',
      browsable: json['browsable'] as bool? ?? true,
      accessBasedShareEnumeration:
          (json['abe'] as bool?) ??
              (json['access_based_share_enumeration'] as bool?) ??
              (optsMap['abe'] as bool?) ??
              false,
      guestOk: (json['guestok'] as bool?) ??
          (optsMap['guestok'] as bool?) ??
          false,
      options: rawOpts is Map
          ? Map<String, dynamic>.from(rawOpts)
          : const <String, dynamic>{},
    );
  }
}

/// A local TrueNAS user (e.g. family member with SMB access or admin).
class NasUserDto {
  const NasUserDto({
    required this.id,
    required this.uid,
    required this.username,
    required this.fullName,
    this.smb = false,
    this.builtin = false,
    this.locked = false,
    this.roles = const [],
    this.email = '',
    this.sshPubKey = '',
    this.twoFactorConfigured = false,
    this.shell = '/usr/sbin/nologin',
    this.home = '',
    this.primaryGroupId,
    this.auxiliaryGroupIds = const [],
  });

  final int id;
  final int uid;
  final String username;
  final String fullName;
  final bool smb;
  final bool builtin;
  final bool locked;
  final List<String> roles;
  final String email;
  final String sshPubKey;
  final bool twoFactorConfigured;
  final String shell;
  final String home;
  final int? primaryGroupId;
  final List<int> auxiliaryGroupIds;

  bool get hasSshPubKey => sshPubKey.trim().isNotEmpty;

  bool get isAdmin => roles.contains('FULL_ADMIN');

  /// True for ANY TrueNAS RBAC administrative/operator account (`FULL_ADMIN`,
  /// `READONLY_ADMIN`, `SHARING_ADMIN`, etc.) so privileged accounts are never
  /// mixed into everyday family SMB member lists.
  bool get isPrivilegedAccount =>
      roles.isNotEmpty &&
      roles.any(
        (r) =>
            r.contains('ADMIN') ||
            r == 'FULL_ADMIN' ||
            r == 'READONLY_ADMIN' ||
            r == 'SHARING_ADMIN',
      );

  factory NasUserDto.fromJson(Map<String, dynamic> json) {
    final rawRoles = json['roles'];
    final roles = rawRoles is List
        ? rawRoles.map((e) => e.toString()).toList()
        : const <String>[];
    final grp = json['group'];
    final primaryGrp = grp is Map
        ? (grp['id'] as num?)?.toInt()
        : (grp as num?)?.toInt();
    final rawGroups = json['groups'];
    final auxGroups = rawGroups is List
        ? rawGroups.whereType<num>().map((e) => e.toInt()).toList(growable: false)
        : const <int>[];
    return NasUserDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      uid: (json['uid'] as num?)?.toInt() ?? 0,
      username: json['username']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? json['username']?.toString() ?? '',
      smb: json['smb'] as bool? ?? false,
      builtin: json['builtin'] as bool? ?? false,
      locked: json['locked'] as bool? ?? false,
      roles: roles,
      email: json['email']?.toString() ?? '',
      sshPubKey: json['sshpubkey']?.toString() ?? '',
      twoFactorConfigured: json['twofactor_auth_configured'] as bool? ?? false,
      shell: json['shell']?.toString() ?? '/usr/sbin/nologin',
      home: json['home']?.toString() ?? '',
      primaryGroupId: primaryGrp,
      auxiliaryGroupIds: auxGroups,
    );
  }
}

/// A ZFS snapshot returned by TrueNAS 25.10 `pool.snapshot.query`.
class SnapshotDto {
  const SnapshotDto({
    required this.id,
    required this.dataset,
    required this.snapshotName,
    this.usedBytes = 0,
    this.referencedBytes = 0,
    this.createdAt,
  });

  final String id; // e.g. "tank/photos@manual-2026-12-08"
  final String dataset;
  final String snapshotName;
  final int usedBytes;
  final int referencedBytes;
  final DateTime? createdAt;

  static int _parsePropInt(Map<String, dynamic> props, String key) {
    final field = props[key];
    if (field is num) return field.toInt();
    if (field is Map && field['parsed'] is num) {
      return (field['parsed'] as num).toInt();
    }
    return 0;
  }

  factory SnapshotDto.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? json['name']?.toString() ?? '';
    final props = json['properties'] is Map<String, dynamic>
        ? json['properties'] as Map<String, dynamic>
        : const <String, dynamic>{};

    DateTime? created;
    final creation = props['creation'];
    if (creation is Map) {
      final parsed = creation['parsed'];
      if (parsed is Map && parsed[r'$date'] is num) {
        created =
            DateTime.fromMillisecondsSinceEpoch((parsed[r'$date'] as num).toInt());
      } else if (parsed is num) {
        created = DateTime.fromMillisecondsSinceEpoch(parsed.toInt() * 1000);
      }
    }

    final parts = id.split('@');
    final dataset = json['dataset']?.toString() ?? parts.first;
    final snapName = json['snapshot_name']?.toString() ??
        (parts.length > 1 ? parts.sublist(1).join('@') : id);

    return SnapshotDto(
      id: id,
      dataset: dataset,
      snapshotName: snapName,
      usedBytes: _parsePropInt(props, 'used'),
      referencedBytes: _parsePropInt(props, 'referenced'),
      createdAt: created,
    );
  }
}

/// A scheduled periodic snapshot task (`pool.snapshottask.query`).
class SnapshotTaskDto {
  const SnapshotTaskDto({
    required this.id,
    required this.dataset,
    required this.recursive,
    required this.lifetimeValue,
    required this.lifetimeUnit,
    required this.enabled,
    this.namingSchema = '',
    this.exclude = const [],
    this.scheduleMinute = '00',
    this.scheduleHour = '03',
    this.scheduleDom = '*',
    this.scheduleMonth = '*',
    this.scheduleDow = '*',
    this.scheduleSummary = '',
  });

  final int id;
  final String dataset;
  final bool recursive;
  final int lifetimeValue;
  final String lifetimeUnit; // HOUR, DAY, WEEK, MONTH
  final bool enabled;
  final String namingSchema;
  final List<String> exclude;
  final String scheduleMinute;
  final String scheduleHour;
  final String scheduleDom;
  final String scheduleMonth;
  final String scheduleDow;
  final String scheduleSummary;

  static String _summarizeSchedule(dynamic raw) {
    if (raw is! Map) return '';
    final minute = raw['minute']?.toString() ?? '0';
    final hour = raw['hour']?.toString() ?? '*';
    final dom = raw['dom']?.toString() ?? '*';
    final dow = raw['dow']?.toString() ?? '*';
    if (minute.startsWith('*/')) {
      return 'Every ${minute.substring(2)}m';
    }
    if (hour == '*') {
      return 'Hourly (:$minute)';
    }
    if (dom == '*' && dow == '*') {
      return 'Daily at ${hour.padLeft(2, '0')}:${minute.padLeft(2, '0')}';
    }
    return '$minute $hour $dom * $dow';
  }

  factory SnapshotTaskDto.fromJson(Map<String, dynamic> json) {
    final rawExclude = json['exclude'];
    final exclude = rawExclude is List
        ? rawExclude.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final sched = json['schedule'] is Map ? json['schedule'] as Map : const {};
    return SnapshotTaskDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      dataset: json['dataset']?.toString() ?? '',
      recursive: json['recursive'] as bool? ?? true,
      lifetimeValue: (json['lifetime_value'] as num?)?.toInt() ?? 14,
      lifetimeUnit: (json['lifetime_unit']?.toString() ?? 'DAY').toUpperCase(),
      enabled: json['enabled'] as bool? ?? true,
      namingSchema: json['naming_schema']?.toString() ?? '',
      exclude: exclude,
      scheduleMinute: sched['minute']?.toString() ?? '00',
      scheduleHour: sched['hour']?.toString() ?? '03',
      scheduleDom: sched['dom']?.toString() ?? '*',
      scheduleMonth: sched['month']?.toString() ?? '*',
      scheduleDow: sched['dow']?.toString() ?? '*',
      scheduleSummary: _summarizeSchedule(json['schedule']),
    );
  }
}

/// TrueNAS 25.04+ Docker Apps engine configuration & live runtime status
/// combining `docker.status` and `docker.config`.
class DockerStatusDto {
  const DockerStatusDto({
    required this.status,
    this.description = '',
    this.pool,
    this.dataset,
    this.nvidiaEnabled = false,
  });

  final String status; // UNCONFIGURED, INITIALIZING, RUNNING, STOPPED, FAILED
  final String description;
  final String? pool;
  final String? dataset;
  final bool nvidiaEnabled;

  bool get isConfigured =>
      pool != null && pool!.isNotEmpty && status != 'UNCONFIGURED';

  bool get isRunning => status == 'RUNNING';

  factory DockerStatusDto.fromResponses({
    required Map<String, dynamic> statusJson,
    required Map<String, dynamic> configJson,
  }) {
    final poolVal = configJson['pool']?.toString();
    final dsVal = configJson['dataset']?.toString();
    return DockerStatusDto(
      status: (statusJson['status']?.toString() ?? 'UNCONFIGURED').toUpperCase(),
      description: statusJson['description']?.toString() ?? '',
      pool: (poolVal == null || poolVal.isEmpty) ? null : poolVal,
      dataset: (dsVal == null || dsVal.isEmpty) ? null : dsVal,
      nvidiaEnabled: configJson['nvidia'] as bool? ?? false,
    );
  }
}

/// A Docker application managed by TrueNAS 25.04+ (`app.query`).
class InstalledAppDto {
  const InstalledAppDto({
    required this.id,
    required this.name,
    required this.state,
    this.customApp = false,
    this.version = '',
    this.upgradeAvailable = false,
    this.portals = const {},
    this.usedPorts = const [],
    this.containerImages = const [],
    this.train = '',
    this.catalogAppName = '',
    this.iconUrl = '',
  });

  final String id;
  final String name;
  final String state; // RUNNING, STOPPED, DEPLOYING, STOPPING, CRASHED
  final bool customApp;
  final String version;
  final bool upgradeAvailable;
  final Map<String, String> portals;
  final List<int> usedPorts;
  final List<String> containerImages;
  final String train;
  final String catalogAppName;
  final String iconUrl;

  bool get isRunning => state == 'RUNNING';
  bool get isStopped => state == 'STOPPED';
  bool get isDeploying => state == 'DEPLOYING' || state == 'STOPPING';

  /// Known non-HTTP sync / database / tunnel ports that should never be
  /// mistaken for a browser WebUI portal when deriving a Custom Compose URL.
  static const Set<int> _nonWebPorts = {
    22000, // Syncthing sync protocol
    21027, // Syncthing local discovery
    5432, // PostgreSQL
    6379, // Redis / Valkey
    3306, // MySQL / MariaDB
    9993, // ZeroTier
    41641, // Tailscale WireGuard
  };

  /// Best candidate HTTP WebUI port from [usedPorts], prioritizing web ports
  /// (e.g. Syncthing 8384 over sync port 22000).
  int? get preferredWebPort {
    if (usedPorts.isEmpty) return null;
    for (final p in usedPorts) {
      if (!_nonWebPorts.contains(p)) return p;
    }
    return usedPorts.first;
  }

  String? get primaryPortalUrl {
    for (final v in portals.values) {
      if (v.startsWith('http://') || v.startsWith('https://')) {
        return v;
      }
    }
    return null;
  }

  factory InstalledAppDto.fromJson(Map<String, dynamic> json) {
    final portals = <String, String>{};
    final rawPortals = json['portals'];
    if (rawPortals is Map) {
      for (final entry in rawPortals.entries) {
        final v = entry.value?.toString() ?? '';
        if (v.isNotEmpty) {
          portals[entry.key.toString()] = v;
        }
      }
    }

    final portSet = <int>{};
    final images = <String>[];
    final workloads = json['active_workloads'];
    if (workloads is Map) {
      if (workloads['used_ports'] is List) {
        for (final item in workloads['used_ports'] as List) {
          if (item is Map && item['host_ports'] is List) {
            for (final hp in item['host_ports'] as List) {
              if (hp is Map && hp['host_port'] is num) {
                portSet.add((hp['host_port'] as num).toInt());
              }
            }
          } else if (item is num) {
            portSet.add(item.toInt());
          }
        }
      }
      if (workloads['container_details'] is List) {
        for (final cd in workloads['container_details'] as List) {
          if (cd is Map && cd['image'] != null) {
            final img = cd['image'].toString().trim();
            if (img.isNotEmpty) images.add(img);
          }
        }
      }
    }
    final ports = portSet.toList()..sort();

    final metadata = json['metadata'] is Map
        ? Map<String, dynamic>.from(json['metadata'] as Map)
        : const <String, dynamic>{};

    return InstalledAppDto(
      id: json['id']?.toString() ?? json['name']?.toString() ?? '',
      name: json['name']?.toString() ?? json['id']?.toString() ?? '',
      state: (json['state']?.toString() ?? 'STOPPED').toUpperCase(),
      customApp: json['custom_app'] as bool? ?? false,
      version: json['human_version']?.toString() ??
          json['version']?.toString() ??
          '',
      upgradeAvailable: json['upgrade_available'] as bool? ?? false,
      portals: portals,
      usedPorts: ports,
      containerImages: images,
      train: metadata['train']?.toString() ?? json['train']?.toString() ?? '',
      catalogAppName: metadata['name']?.toString() ?? '',
      iconUrl: metadata['icon']?.toString() ?? '',
    );
  }
}

/// TrueNAS system service status returned by `service.query`.
class ServiceStatusDto {
  const ServiceStatusDto({
    required this.id,
    required this.service,
    required this.enabled,
    required this.state,
  });

  final int id;
  final String service; // cifs, ssh, nfs, smartd, etc.
  final bool enabled;
  final String state; // RUNNING, STOPPED

  bool get isRunning => state == 'RUNNING';

  factory ServiceStatusDto.fromJson(Map<String, dynamic> json) {
    return ServiceStatusDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      service: json['service']?.toString() ?? '',
      enabled: json['enable'] as bool? ?? false,
      state: (json['state']?.toString() ?? 'STOPPED').toUpperCase(),
    );
  }
}

/// Download ticket returned by TrueNAS `core.download('config.save', ...)`.
class ConfigDownloadTicketDto {
  const ConfigDownloadTicketDto({
    required this.jobId,
    required this.downloadPath,
    required this.filename,
  });

  final int jobId;
  final String downloadPath; // e.g. "/_download/85?auth_token=..."
  final String filename;
}

/// Scheduled ZFS pool integrity scrub task (`pool.scrub.query`).
class ScrubTaskDto {
  const ScrubTaskDto({
    required this.id,
    required this.poolName,
    required this.thresholdDays,
    required this.enabled,
    this.poolId = 0,
    this.description = '',
    this.scheduleMinute = '00',
    this.scheduleHour = '03',
    this.scheduleDom = '1',
    this.scheduleMonth = '*',
    this.scheduleDow = '*',
    this.scheduleSummary = '',
  });

  final int id;
  final int poolId;
  final String poolName;
  final int thresholdDays;
  final bool enabled;
  final String description;
  final String scheduleMinute;
  final String scheduleHour;
  final String scheduleDom;
  final String scheduleMonth;
  final String scheduleDow;
  final String scheduleSummary;

  factory ScrubTaskDto.fromJson(Map<String, dynamic> json) {
    final sched = json['schedule'];
    var minute = '00';
    var hour = '03';
    var dom = '*';
    var month = '*';
    var dow = '*';
    var summary = '';
    if (sched is Map) {
      minute = sched['minute']?.toString() ?? '00';
      hour = sched['hour']?.toString() ?? '00';
      dom = sched['dom']?.toString() ?? '*';
      month = sched['month']?.toString() ?? '*';
      dow = sched['dow']?.toString() ?? '*';
      final hPad = hour.padLeft(2, '0');
      final mPad = minute.padLeft(2, '0');
      if (dom != '*') {
        summary = 'Day $dom at $hPad:$mPad';
      } else if (dow != '*') {
        summary = 'Weekday $dow at $hPad:$mPad';
      } else {
        summary = 'Every ${json['threshold'] ?? 35}d at $hPad:$mPad';
      }
    }
    return ScrubTaskDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      poolId: (json['pool'] as num?)?.toInt() ?? 0,
      poolName: json['pool_name']?.toString() ?? '',
      thresholdDays: (json['threshold'] as num?)?.toInt() ?? 35,
      enabled: json['enabled'] as bool? ?? true,
      description: json['description']?.toString() ?? '',
      scheduleMinute: minute,
      scheduleHour: hour,
      scheduleDom: dom,
      scheduleMonth: month,
      scheduleDow: dow,
      scheduleSummary: summary,
    );
  }
}

/// UPS battery backup configuration summary & full settings (`ups.config`).
class UpsStatusDto {
  const UpsStatusDto({
    required this.configured,
    this.mode = 'MASTER',
    this.shutdownMode = 'LOWBATT',
    this.identifier = 'ups',
    this.driver = '',
    this.port = '',
    this.description = '',
    this.shutdownTimerSeconds = 30,
    this.remoteHost = '',
    this.remotePort = 3493,
    this.monUser = 'upsmon',
    this.hasMonPwd = false,
    this.powerdown = true,
  });

  final bool configured;
  final String mode; // MASTER, SLAVE
  final String shutdownMode; // LOWBATT, BATT
  final String identifier;
  final String driver;
  final String port;
  final String description;
  final int shutdownTimerSeconds;
  final String remoteHost;
  final int remotePort;
  final String monUser;
  final bool hasMonPwd;
  final bool powerdown;

  factory UpsStatusDto.fromJson(Map<String, dynamic> json) {
    final driver = json['driver']?.toString().trim() ?? '';
    final remoteHost = json['remotehost']?.toString().trim() ?? '';
    final mode = (json['mode']?.toString() ?? 'MASTER').toUpperCase();
    final monpwd = json['monpwd']?.toString() ?? '';
    return UpsStatusDto(
      configured: driver.isNotEmpty || (mode == 'SLAVE' && remoteHost.isNotEmpty),
      mode: mode.isEmpty ? 'MASTER' : mode,
      shutdownMode: (json['shutdown']?.toString() ?? 'LOWBATT').toUpperCase(),
      identifier: json['identifier']?.toString() ?? 'ups',
      driver: driver,
      port: json['port']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      shutdownTimerSeconds: (json['shutdowntimer'] as num?)?.toInt() ?? 30,
      remoteHost: remoteHost,
      remotePort: (json['remoteport'] as num?)?.toInt() ?? 3493,
      monUser: json['monuser']?.toString() ?? 'upsmon',
      hasMonPwd: monpwd.isNotEmpty,
      powerdown: json['powerdown'] as bool? ?? true,
    );
  }
}

/// Read-only ZFS Replication task summary (`replication.query`).
class ReplicationSummaryDto {
  const ReplicationSummaryDto({
    required this.id,
    required this.name,
    required this.direction,
    required this.transport,
    required this.enabled,
    required this.state,
  });

  final int id;
  final String name;
  final String direction; // PUSH, PULL
  final String transport; // LOCAL, SSH, SSH+NETCAT
  final bool enabled;
  final String state; // FINISHED, RUNNING, ERROR, PENDING

  bool get hasError => state == 'ERROR' || state == 'FAILED';

  factory ReplicationSummaryDto.fromJson(Map<String, dynamic> json) {
    final stateMap = json['state'];
    final stateStr = stateMap is Map
        ? (stateMap['state']?.toString() ?? 'UNKNOWN')
        : (stateMap?.toString() ?? 'UNKNOWN');
    return ReplicationSummaryDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'Replication #${json['id'] ?? ''}',
      direction: (json['direction']?.toString() ?? 'PUSH').toUpperCase(),
      transport: (json['transport']?.toString() ?? 'LOCAL').toUpperCase(),
      enabled: json['enabled'] as bool? ?? true,
      state: stateStr.toUpperCase(),
    );
  }
}

/// Read-only Cloud Sync task summary (`cloudsync.query`).
class CloudSyncSummaryDto {
  const CloudSyncSummaryDto({
    required this.id,
    required this.description,
    required this.direction,
    required this.provider,
    required this.encryption,
    required this.enabled,
    required this.state,
  });

  final int id;
  final String description;
  final String direction; // PUSH, PULL
  final String provider;
  final bool encryption;
  final bool enabled;
  final String state;

  bool get hasError => state == 'ERROR' || state == 'FAILED';

  factory CloudSyncSummaryDto.fromJson(Map<String, dynamic> json) {
    final creds = json['credentials'];
    final stateMap = json['state'];
    final stateStr = stateMap is Map
        ? (stateMap['state']?.toString() ?? 'UNKNOWN')
        : (stateMap?.toString() ?? 'UNKNOWN');
    return CloudSyncSummaryDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      description: json['description']?.toString() ?? 'Cloud Sync',
      direction: (json['direction']?.toString() ?? 'PUSH').toUpperCase(),
      provider: creds is Map ? (creds['provider']?.toString() ?? 'CLOUD') : 'CLOUD',
      encryption: json['encryption'] as bool? ?? false,
      enabled: json['enabled'] as bool? ?? true,
      state: stateStr.toUpperCase(),
    );
  }
}

/// Lightweight read-only KVM VM status summary (`vm.query`).
class VmSummaryDto {
  const VmSummaryDto({
    required this.id,
    required this.name,
    required this.status,
    required this.vcpus,
    required this.memoryMiB,
    this.autostart = false,
    this.domainState,
    this.pid,
  });

  final int id;
  final String name;
  final String status; // RUNNING, STOPPED, ERROR
  final int vcpus;
  final int memoryMiB;
  final bool autostart;
  final String? domainState;
  final int? pid;

  bool get isRunning => status == 'RUNNING';
  bool get hasError => status == 'ERROR';

  /// True when TrueNAS libvirt reports `ERROR` on a VM with no live QEMU
  /// process (`pid == null`) — commonly caused by PCIe/USB passthrough
  /// binding/detachment or libvirt domain metadata checks on a powered-off VM.
  bool get isStoppedDomainError => hasError && pid == null;

  factory VmSummaryDto.fromJson(Map<String, dynamic> json) {
    final st = json['status'];
    final stateStr = st is Map
        ? (st['state']?.toString() ?? 'STOPPED')
        : (st?.toString() ?? 'STOPPED');
    final rawDomainState =
        st is Map ? st['domain_state']?.toString().trim() : null;
    final domainStateStr =
        (rawDomainState != null && rawDomainState.isNotEmpty)
            ? rawDomainState.toUpperCase()
            : null;
    final pidVal = st is Map ? (st['pid'] as num?)?.toInt() : null;
    final sockets = ((json['vcpus'] as num?)?.toInt() ?? 1).clamp(1, 256);
    final cores = ((json['cores'] as num?)?.toInt() ?? 1).clamp(1, 256);
    final threads = ((json['threads'] as num?)?.toInt() ?? 1).clamp(1, 16);
    return VmSummaryDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'VM #${json['id'] ?? ''}',
      status: stateStr.toUpperCase(),
      vcpus: sockets * cores * threads,
      memoryMiB: (json['memory'] as num?)?.toInt() ?? 0,
      autostart: json['autostart'] as bool? ?? false,
      domainState: domainStateStr,
      pid: pidVal,
    );
  }
}

/// Read-only security posture snapshot (`auth.twofactor.config` + `ssh.config`).
class SecurityPostureDto {
  const SecurityPostureDto({
    this.twoFactorGlobalEnabled = false,
    this.sshPasswordAuthEnabled,
    this.sshRootLoginEnabled,
  });

  final bool twoFactorGlobalEnabled;
  final bool? sshPasswordAuthEnabled;
  final bool? sshRootLoginEnabled;
}

/// Read-only network interface summary (`interface.query`).
class NetworkInterfaceAuditDto {
  const NetworkInterfaceAuditDto({
    required this.name,
    required this.type,
    required this.linkUp,
    this.mediaSubtype = '',
    this.mtu = 1500,
    this.addresses = const [],
  });

  final String name;
  final String type;
  final bool linkUp;
  final String mediaSubtype;
  final int mtu;
  final List<String> addresses;

  /// True when an active physical link negotiated at 100Mbps or 10Mbps
  /// (common faulty cable / switch-port downgrade symptom).
  bool get isSpeedDowngraded {
    if (!linkUp || type.toUpperCase() != 'PHYSICAL') return false;
    final lower = mediaSubtype.toLowerCase();
    return lower.contains('100base') ||
        lower.contains('10base') ||
        lower == '100mb/s' ||
        lower == '10mb/s';
  }
}

/// Read-only custom Cron job summary (`cronjob.query`).
class CronJobAuditDto {
  const CronJobAuditDto({
    required this.id,
    required this.description,
    required this.command,
    required this.user,
    required this.enabled,
    required this.scheduleLabel,
  });

  final int id;
  final String description;
  final String command;
  final String user;
  final bool enabled;
  final String scheduleLabel;
}

/// Read-only custom Init/Shutdown script summary (`initshutdownscript.query`).
class InitScriptAuditDto {
  const InitScriptAuditDto({
    required this.id,
    required this.when,
    required this.type,
    required this.target,
    required this.enabled,
    this.comment = '',
  });

  final int id;
  final String when;
  final String type;
  final String target;
  final bool enabled;
  final String comment;
}

/// Read-only NFS share summary (`sharing.nfs.query`).
class NfsShareAuditDto {
  const NfsShareAuditDto({
    required this.id,
    required this.path,
    required this.enabled,
    this.networks = const [],
    this.hosts = const [],
    this.comment = '',
  });

  final int id;
  final String path;
  final bool enabled;
  final List<String> networks;
  final List<String> hosts;
  final String comment;

  bool get isUnrestricted => enabled && networks.isEmpty && hosts.isEmpty;
}

/// Lazily fetched deep read-only audit context for Config Vault Security Audit
/// & Pro Configuration Diff (never slows down initial Dashboard load).
class DeepAuditContextDto {
  const DeepAuditContextDto({
    this.uiHttpsRedirect,
    this.activeCertName,
    this.activeCertValidUntil,
    this.enabledAlertServiceNames = const [],
    this.alertServicesQueried = false,
    this.interfaces = const [],
    this.cronJobs = const [],
    this.initScripts = const [],
    this.nfsShares = const [],
    this.fetchedAt,
  });

  final bool? uiHttpsRedirect;
  final String? activeCertName;
  final DateTime? activeCertValidUntil;
  final List<String> enabledAlertServiceNames;
  final bool alertServicesQueried;
  final List<NetworkInterfaceAuditDto> interfaces;
  final List<CronJobAuditDto> cronJobs;
  final List<InitScriptAuditDto> initScripts;
  final List<NfsShareAuditDto> nfsShares;
  final DateTime? fetchedAt;

  int? get activeCertDaysRemaining {
    final until = activeCertValidUntil;
    if (until == null) return null;
    return until.difference(DateTime.now()).inDays;
  }
}

/// Real-time system telemetry parsed from TrueNAS `reporting.get_data`
/// (`cpu`, `memory`, `arcsize`, `interface`) + `system.info.loadavg`.
class SystemMetricsPulseDto {
  const SystemMetricsPulseDto({
    this.cpuHistory = const [],
    this.currentCpuPercent,
    this.memTotalBytes = 0,
    this.memUsedBytes,
    this.memAvailableBytes,
    this.memArcBytes,
    this.netRxBytesPerSec,
    this.netTxBytesPerSec,
    this.interfaceName,
    this.loadAvg = const [],
  });

  /// Recent CPU utilization samples in `[0..100]` (oldest → newest).
  final List<double> cpuHistory;
  final double? currentCpuPercent;
  final int memTotalBytes;
  final int? memUsedBytes;
  final int? memAvailableBytes;
  final int? memArcBytes;
  final double? netRxBytesPerSec;
  final double? netTxBytesPerSec;
  final String? interfaceName;
  final List<double> loadAvg;

  bool get hasLiveCharts =>
      cpuHistory.isNotEmpty ||
      memUsedBytes != null ||
      memAvailableBytes != null ||
      memArcBytes != null ||
      netRxBytesPerSec != null;

  /// Resolves a mutually-exclusive 3-way RAM distribution matching TrueNAS
  /// SCALE's official dashboard breakdown (`reporting.realtime` / `reporting.get_data`):
  /// - `freeBytes`: available / free RAM (`available` from `reporting.get_data(memory)`).
  /// - `arcBytes`: ZFS ARC cache (`size` / `arc_size` from `reporting.get_data(arcsize)`),
  ///   clamped to `total - free` to guard against minor RRD timestamp skew.
  /// - `servicesBytes`: `total - free - arc` (kernel + OS + apps + VMs).
  ///
  /// Always preserves `servicesBytes + arcBytes + freeBytes == totalBytes` when
  /// `totalBytes > 0`, eliminating ZFS ARC double-counting in Linux `total - available`.
  ({int totalBytes, int servicesBytes, int arcBytes, int freeBytes})
      resolveMemoryBreakdown(int physMemBytes) {
    final total = physMemBytes > 0 ? physMemBytes : memTotalBytes;
    if (total <= 0) {
      return (totalBytes: 0, servicesBytes: 0, arcBytes: 0, freeBytes: 0);
    }
    final free = memAvailableBytes != null
        ? memAvailableBytes!.clamp(0, total)
        : memUsedBytes != null
            ? (total - memUsedBytes!).clamp(0, total)
            : (total - (memArcBytes ?? 0)).clamp(0, total);
    final nonFree = (total - free).clamp(0, total);
    final arc = (memArcBytes ?? 0).clamp(0, nonFree);
    final services = (nonFree - arc).clamp(0, total);
    return (
      totalBytes: total,
      servicesBytes: services,
      arcBytes: arc,
      freeBytes: free,
    );
  }

  /// Enriches a parallel-fetched pulse with [SystemInfoDto] (`loadAvg` and
  /// `physMemBytes`) without requiring a sequential round-trip.
  SystemMetricsPulseDto withSystemInfo(SystemInfoDto info) {
    final total = info.physMemBytes > 0 ? info.physMemBytes : memTotalBytes;
    int? resolvedUsed = memUsedBytes;
    if (memAvailableBytes != null && total > 0) {
      resolvedUsed = (total - memAvailableBytes!).clamp(0, total);
    } else if (resolvedUsed != null && total > 0 && resolvedUsed > total) {
      resolvedUsed = total;
    }
    final resolvedArc = (memArcBytes != null && total > 0)
        ? memArcBytes!.clamp(0, total)
        : memArcBytes;
    return SystemMetricsPulseDto(
      cpuHistory: cpuHistory,
      currentCpuPercent: currentCpuPercent,
      memTotalBytes: total,
      memUsedBytes: resolvedUsed,
      memAvailableBytes: memAvailableBytes,
      memArcBytes: resolvedArc,
      netRxBytesPerSec: netRxBytesPerSec,
      netTxBytesPerSec: netTxBytesPerSec,
      interfaceName: interfaceName,
      loadAvg: info.loadAvg.isNotEmpty ? info.loadAvg : loadAvg,
    );
  }

  /// Merges a lightweight 2-minute incremental `reporting.get_data` pulse
  /// onto the cached rolling sparkline buffer without re-fetching an entire
  /// 1-hour (~369 KB) dataset on every 5s/15s refresh tick.
  SystemMetricsPulseDto mergeIncremental(
    SystemMetricsPulseDto delta, {
    int maxHistoryPoints = 60,
  }) {
    final mergedCpu = <double>[...cpuHistory];
    if (delta.cpuHistory.isNotEmpty) {
      // Append the newest incremental points (typically 1-6 new ticks).
      final takeCount = delta.cpuHistory.length > 6 ? 6 : delta.cpuHistory.length;
      final tail = delta.cpuHistory.sublist(delta.cpuHistory.length - takeCount);
      mergedCpu.addAll(tail);
      if (mergedCpu.length > maxHistoryPoints) {
        mergedCpu.removeRange(0, mergedCpu.length - maxHistoryPoints);
      }
    }
    final nextTotal =
        delta.memTotalBytes > 0 ? delta.memTotalBytes : memTotalBytes;
    final nextAvail = delta.memAvailableBytes ?? memAvailableBytes;
    int? nextUsed = delta.memUsedBytes ?? memUsedBytes;
    if (delta.memAvailableBytes != null && nextTotal > 0) {
      nextUsed = (nextTotal - delta.memAvailableBytes!).clamp(0, nextTotal);
    }
    return SystemMetricsPulseDto(
      cpuHistory: List<double>.unmodifiable(mergedCpu),
      currentCpuPercent: delta.currentCpuPercent ?? currentCpuPercent,
      memTotalBytes: nextTotal,
      memUsedBytes: nextUsed,
      memAvailableBytes: nextAvail,
      memArcBytes: delta.memArcBytes ?? memArcBytes,
      netRxBytesPerSec: delta.netRxBytesPerSec ?? netRxBytesPerSec,
      netTxBytesPerSec: delta.netTxBytesPerSec ?? netTxBytesPerSec,
      interfaceName: delta.interfaceName ?? interfaceName,
      loadAvg: delta.loadAvg.isNotEmpty ? delta.loadAvg : loadAvg,
    );
  }

  /// Parses TrueNAS 25.x Netdata/RRD `reporting.get_data` list payload using
  /// authoritative [graphUnits] from `reporting.graphs` (`vertical_label`)
  /// because TrueNAS 25.x omits inline `units` on `reporting.get_data`.
  factory SystemMetricsPulseDto.fromReportingData(
    List<dynamic> graphs, {
    required List<double> loadAvg,
    required int physMemBytes,
    Map<String, String> graphUnits = const {},
  }) {
    final cpuPoints = <double>[];
    int? memUsed;
    int? memAvail;
    int? memArc;
    double? rxBps;
    double? txBps;
    String? ifaceName;
    double bestIfaceTrafficScore = -1.0;

    for (final item in graphs.whereType<Map>()) {
      final name = (item['name']?.toString() ?? '').toLowerCase();
      final legend = (item['legend'] is List)
          ? (item['legend'] as List)
              .map((e) => e.toString().toLowerCase())
              .toList()
          : const <String>[];
      final rows = (item['data'] is List)
          ? (item['data'] as List).whereType<List>().toList()
          : const <List>[];
      if (legend.isEmpty || rows.isEmpty) continue;

      final declaredUnit =
          (graphUnits[name] ?? item['units']?.toString() ?? '').toLowerCase();

      if (name == 'cpu') {
        final idleIdx = legend.indexWhere((k) => k == 'idle');
        final totalIdx = legend.indexWhere((k) => k == 'cpu' || k == 'usage');
        for (final row in rows) {
          if (row.length < legend.length) continue;
          double? pct;
          if (idleIdx >= 0 && row[idleIdx] is num) {
            pct = (100.0 - (row[idleIdx] as num).toDouble()).clamp(0.0, 100.0);
          } else if (totalIdx >= 0 && row[totalIdx] is num) {
            pct = (row[totalIdx] as num).toDouble().clamp(0.0, 100.0);
          } else {
            var sum = 0.0;
            var hasVal = false;
            for (var i = 1; i < legend.length; i++) {
              final k = legend[i];
              if (k == 'time' || k == 'idle') continue;
              final v = row[i];
              if (v is num) {
                sum += v.toDouble();
                hasVal = true;
              }
            }
            if (hasVal) pct = sum.clamp(0.0, 100.0);
          }
          if (pct != null && pct.isFinite) {
            cpuPoints.add(pct);
          }
        }
      } else if (name == 'memory') {
        for (var r = rows.length - 1; r >= 0; r--) {
          final row = rows[r];
          if (row.length < legend.length) continue;
          final usedIdx = legend.indexWhere(
            (k) => k == 'used' || k == 'active' || k == 'apps',
          );
          final availIdx = legend.indexWhere((k) => k == 'available');
          final freeIdx = legend.indexWhere((k) => k == 'free');
          if (usedIdx >= 0 && row[usedIdx] is num) {
            memUsed = _normalizeMemToBytes(
              (row[usedIdx] as num).toDouble(),
              physMemBytes,
              declaredUnit: declaredUnit,
            );
            break;
          } else if (availIdx >= 0 && row[availIdx] is num) {
            memAvail = _normalizeMemToBytes(
              (row[availIdx] as num).toDouble(),
              physMemBytes,
              declaredUnit: declaredUnit,
            );
            if (physMemBytes > 0) {
              memUsed = (physMemBytes - memAvail).clamp(0, physMemBytes);
            }
            break;
          } else if (freeIdx >= 0 && row[freeIdx] is num) {
            memAvail = _normalizeMemToBytes(
              (row[freeIdx] as num).toDouble(),
              physMemBytes,
              declaredUnit: declaredUnit,
            );
            if (physMemBytes > 0) {
              memUsed = (physMemBytes - memAvail).clamp(0, physMemBytes);
            }
            break;
          }
        }
      } else if (name == 'arcsize') {
        for (var r = rows.length - 1; r >= 0; r--) {
          final row = rows[r];
          if (row.length < legend.length) continue;
          final arcIdx = legend.indexWhere(
            (k) => k.contains('arc') || k == 'size',
          );
          final idx = arcIdx >= 0 ? arcIdx : (legend.length > 1 ? 1 : -1);
          if (idx >= 0 && row[idx] is num) {
            memArc = _normalizeMemToBytes(
              (row[idx] as num).toDouble(),
              physMemBytes,
              declaredUnit: declaredUnit,
            );
            break;
          }
        }
      } else if (name == 'interface') {
        final candName = item['identifier']?.toString();
        final rxIdx = legend.indexWhere(
          (k) => k.contains('receiv') || k == 'rx' || k.contains('in'),
        );
        final txIdx = legend.indexWhere(
          (k) => k.contains('sent') || k == 'tx' || k.contains('out'),
        );
        final scale = _interfaceUnitScale(declaredUnit);
        double? latestRx;
        double? latestTx;
        double recentTotal = 0.0;
        for (var r = rows.length - 1; r >= 0; r--) {
          final row = rows[r];
          if (row.length < legend.length) continue;
          final rxRaw = (rxIdx >= 0 && row[rxIdx] is num)
              ? (row[rxIdx] as num).toDouble().abs()
              : null;
          final txRaw = (txIdx >= 0 && row[txIdx] is num)
              ? (row[txIdx] as num).toDouble().abs()
              : null;
          if (rxRaw != null || txRaw != null) {
            final rxScaled = (rxRaw ?? 0) * scale;
            final txScaled = (txRaw ?? 0) * scale;
            if (latestRx == null && latestTx == null) {
              latestRx = rxScaled;
              latestTx = txScaled;
            }
            recentTotal += rxScaled + txScaled;
          }
        }
        if (latestRx != null || latestTx != null) {
          final latestSum = (latestRx ?? 0) + (latestTx ?? 0);
          final score = latestSum * 1000.0 + recentTotal;
          if (score > bestIfaceTrafficScore) {
            bestIfaceTrafficScore = score;
            ifaceName = candName;
            rxBps = latestRx;
            txBps = latestTx;
          }
        }
      }
    }

    final trimmedCpu = cpuPoints.length > 24
        ? cpuPoints.sublist(cpuPoints.length - 24)
        : cpuPoints;

    return SystemMetricsPulseDto(
      cpuHistory: trimmedCpu,
      currentCpuPercent: trimmedCpu.isNotEmpty ? trimmedCpu.last : null,
      memTotalBytes: physMemBytes,
      memUsedBytes: memUsed,
      memAvailableBytes: memAvail,
      memArcBytes: memArc,
      netRxBytesPerSec: rxBps,
      netTxBytesPerSec: txBps,
      interfaceName: ifaceName,
      loadAvg: loadAvg,
    );
  }

  static double _interfaceUnitScale(String declaredUnit) {
    if (declaredUnit.contains('kilobit') || declaredUnit.contains('kbit')) {
      return 125.0; // 1 kbit/s = 125 bytes/s
    }
    if (declaredUnit.contains('megabit') || declaredUnit.contains('mbit')) {
      return 125000.0;
    }
    if (declaredUnit.contains('gigabit') || declaredUnit.contains('gbit')) {
      return 125000000.0;
    }
    if (declaredUnit.contains('megabyte') || declaredUnit.contains('mib')) {
      return 1048576.0;
    }
    if (declaredUnit.contains('kilobyte') ||
        declaredUnit.contains('kib') ||
        declaredUnit.contains('kb/s')) {
      return 1024.0;
    }
    if (declaredUnit.contains('byte') || declaredUnit == 'b/s') {
      return 1.0;
    }
    // TrueNAS 25.x Netdata interface graphs report Kilobits/s when omitted.
    return 125.0;
  }

  static int _normalizeMemToBytes(
    double value,
    int physMemBytes, {
    String declaredUnit = '',
  }) {
    if (!value.isFinite || value <= 0) return 0;
    double bytes = value;
    if (declaredUnit.contains('gib') || declaredUnit.contains('gigabyte')) {
      bytes = value * 1024 * 1024 * 1024;
    } else if (declaredUnit.contains('mib') ||
        declaredUnit.contains('megabyte')) {
      bytes = value * 1024 * 1024;
    } else if (declaredUnit.contains('kib') ||
        declaredUnit.contains('kilobyte')) {
      bytes = value * 1024;
    } else if (!declaredUnit.contains('byte')) {
      // Only fall back to heuristic MiB scaling when no explicit Bytes unit
      // was declared by `reporting.graphs` (never corrupt small byte values!).
      if (physMemBytes > 1024 * 1024 * 1024 && value < 2 * 1024 * 1024) {
        bytes = value * 1024 * 1024;
      }
    }
    final rounded = bytes.round();
    if (physMemBytes > 0) {
      return rounded.clamp(0, physMemBytes);
    }
    return rounded;
  }
}

/// Lightweight read-only filesystem entry returned by TrueNAS `filesystem.listdir`.
class FileEntryDto {
  const FileEntryDto({
    required this.name,
    required this.path,
    required this.type,
    this.sizeBytes = 0,
    this.mtime,
  });

  final String name;
  final String path;
  final String type; // DIRECTORY, FILE, SYMLINK, OTHER
  final int sizeBytes;
  final DateTime? mtime;

  bool get isDirectory => type == 'DIRECTORY';
  bool get isFile => type == 'FILE';

  factory FileEntryDto.fromJson(Map<String, dynamic> json) {
    DateTime? parsedMtime;
    final rawMtime = json['mtime'];
    if (rawMtime is num && rawMtime > 0) {
      parsedMtime = DateTime.fromMillisecondsSinceEpoch(
        (rawMtime.toDouble() * 1000).round(),
      );
    }
    return FileEntryDto(
      name: json['name']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'OTHER').toUpperCase(),
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      mtime: parsedMtime,
    );
  }
}

// --- v0.6 Official TrueNAS Catalog, Container Logs & File Operations DTOs ---

/// Summary of an official TrueNAS Catalog application returned by `app.available`.
class CatalogAppSummaryDto {
  const CatalogAppSummaryDto({
    required this.name,
    required this.title,
    required this.train,
    this.latestVersion = '',
    this.latestAppVersion = '',
    this.latestHumanVersion = '',
    this.categories = const [],
    this.tags = const [],
    this.description = '',
    this.iconUrl = '',
    this.homeUrl = '',
    this.recommended = false,
    this.installed = false,
    this.healthy = true,
    this.popularityRank = 0,
    this.risks = const [],
  });

  final String name;
  final String title;
  final String train;
  final String latestVersion;
  final String latestAppVersion;
  final String latestHumanVersion;
  final List<String> categories;
  final List<String> tags;
  final String description;
  final String iconUrl;
  final String homeUrl;
  final bool recommended;
  final bool installed;
  final bool healthy;
  final int popularityRank;
  final List<String> risks;

  factory CatalogAppSummaryDto.fromJson(Map<String, dynamic> json) {
    final rawCats = json['categories'];
    final rawTags = json['tags'];
    final rawRisks = json['risks'];
    return CatalogAppSummaryDto(
      name: json['name']?.toString() ?? '',
      title: json['title']?.toString() ?? json['name']?.toString() ?? '',
      train: json['train']?.toString() ?? 'stable',
      latestVersion: json['latest_version']?.toString() ?? '',
      latestAppVersion: json['latest_app_version']?.toString() ?? '',
      latestHumanVersion: json['latest_human_version']?.toString() ??
          json['latest_version']?.toString() ??
          '',
      categories: rawCats is List
          ? rawCats.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : const [],
      tags: rawTags is List
          ? rawTags.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : const [],
      description: json['description']?.toString() ?? '',
      iconUrl: json['icon_url']?.toString() ?? '',
      homeUrl: json['home']?.toString() ?? '',
      recommended: json['recommended'] as bool? ?? false,
      installed: json['installed'] as bool? ?? false,
      healthy: json['healthy'] as bool? ?? true,
      popularityRank: (json['popularity_rank'] as num?)?.toInt() ?? 0,
      risks: rawRisks is List
          ? rawRisks
              .whereType<Map>()
              .map((r) => r['label']?.toString() ?? r['key']?.toString() ?? '')
              .where((s) => s.isNotEmpty)
              .toList()
          : const [],
    );
  }
}

/// Single question node inside TrueNAS `catalog.get_app_details` `schema.questions`.
class CatalogQuestionDto {
  const CatalogQuestionDto({
    required this.variable,
    required this.label,
    required this.type,
    this.description = '',
    this.required = false,
    this.defaultValue,
    this.isPrivate = false,
    this.enumValues = const [],
    this.attrs = const [],
    this.hasShowIf = false,
  });

  final String variable;
  final String label;
  final String type; // string, int, boolean, dict, list, hostpath, ...
  final String description;
  final bool required;
  final dynamic defaultValue;
  final bool isPrivate;
  final List<({String value, String description})> enumValues;
  final List<CatalogQuestionDto> attrs;
  final bool hasShowIf;

  factory CatalogQuestionDto.fromJson(Map<String, dynamic> json) {
    final schema = json['schema'] is Map
        ? Map<String, dynamic>.from(json['schema'] as Map)
        : const <String, dynamic>{};
    final rawEnums = schema['enum'];
    final enums = <({String value, String description})>[];
    if (rawEnums is List) {
      for (final e in rawEnums.whereType<Map>()) {
        final v = e['value']?.toString() ?? '';
        final d = e['description']?.toString() ?? v;
        enums.add((value: v, description: d));
      }
    }
    final rawAttrs = schema['attrs'];
    final subAttrs = rawAttrs is List
        ? rawAttrs
            .whereType<Map>()
            .map((m) => CatalogQuestionDto.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const <CatalogQuestionDto>[];

    final showIf = schema['show_if'] ?? json['show_if'];
    final hasShowIf = showIf is List && showIf.isNotEmpty;

    return CatalogQuestionDto(
      variable: json['variable']?.toString() ?? '',
      label: json['label']?.toString() ?? json['variable']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      type: (schema['type']?.toString() ?? 'string').toLowerCase(),
      required: schema['required'] as bool? ?? false,
      defaultValue: schema['default'],
      isPrivate: schema['private'] as bool? ?? false,
      enumValues: enums,
      attrs: subAttrs,
      hasShowIf: hasShowIf,
    );
  }
}

/// Full official app details from `catalog.get_app_details`.
class CatalogAppDetailsDto {
  const CatalogAppDetailsDto({
    required this.summary,
    required this.latestVersionKey,
    this.questions = const [],
    this.defaultValues = const {},
  });

  final CatalogAppSummaryDto summary;
  final String latestVersionKey;
  final List<CatalogQuestionDto> questions;
  final Map<String, dynamic> defaultValues;

  factory CatalogAppDetailsDto.fromJson(Map<String, dynamic> json) {
    final summary = CatalogAppSummaryDto.fromJson(json);
    final versions = json['versions'] is Map
        ? Map<String, dynamic>.from(json['versions'] as Map)
        : const <String, dynamic>{};
    String versionKey = summary.latestVersion;
    Map<String, dynamic> versionBody = const {};
    if (versions.isNotEmpty) {
      if (versions.containsKey(versionKey) && versions[versionKey] is Map) {
        versionBody = Map<String, dynamic>.from(versions[versionKey] as Map);
      } else {
        versionKey = versions.keys.first;
        if (versions[versionKey] is Map) {
          versionBody = Map<String, dynamic>.from(versions[versionKey] as Map);
        }
      }
    }
    final schema = versionBody['schema'] is Map
        ? Map<String, dynamic>.from(versionBody['schema'] as Map)
        : const <String, dynamic>{};
    final rawQuestions = schema['questions'];
    final questions = rawQuestions is List
        ? rawQuestions
            .whereType<Map>()
            .map((m) => CatalogQuestionDto.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const <CatalogQuestionDto>[];
    final rawValues = versionBody['values'];
    final defaultValues = rawValues is Map
        ? Map<String, dynamic>.from(rawValues)
        : const <String, dynamic>{};

    return CatalogAppDetailsDto(
      summary: summary,
      latestVersionKey: versionKey,
      questions: questions,
      defaultValues: defaultValues,
    );
  }
}

/// Upgrade diff summary returned by `app.upgrade_summary`.
class AppUpgradeSummaryDto {
  const AppUpgradeSummaryDto({
    this.latestVersion = '',
    this.latestHumanVersion = '',
    this.upgradeVersion = '',
    this.upgradeHumanVersion = '',
    this.changelog = '',
    this.availableVersions = const [],
  });

  final String latestVersion;
  final String latestHumanVersion;
  final String upgradeVersion;
  final String upgradeHumanVersion;
  final String changelog;
  final List<String> availableVersions;

  factory AppUpgradeSummaryDto.fromJson(Map<String, dynamic> json) {
    final rawAvail = json['available_versions_for_upgrade'];
    final avail = <String>[];
    if (rawAvail is List) {
      for (final item in rawAvail) {
        if (item is Map && item['version'] != null) {
          avail.add(item['version'].toString());
        } else if (item != null) {
          avail.add(item.toString());
        }
      }
    }
    return AppUpgradeSummaryDto(
      latestVersion: json['latest_version']?.toString() ?? '',
      latestHumanVersion: json['latest_human_version']?.toString() ?? '',
      upgradeVersion: json['upgrade_version']?.toString() ?? '',
      upgradeHumanVersion: json['upgrade_human_version']?.toString() ?? '',
      changelog: json['changelog']?.toString() ?? '',
      availableVersions: avail,
    );
  }
}

/// Outdated container image report returned by `app.outdated_docker_images`.
class OutdatedAppImageDto {
  const OutdatedAppImageDto({
    required this.imageName,
    this.currentTag = '',
    this.updateAvailable = true,
  });

  final String imageName;
  final String currentTag;
  final bool updateAvailable;
}

/// Rich container metadata parsed from TrueNAS 25.10 `app.container_ids` Map.
class ContainerInfoDto {
  const ContainerInfoDto({
    required this.id,
    required this.serviceName,
    this.state = 'running',
  });

  final String id;
  final String serviceName;
  final String state;
}

/// Single real-time log line emitted by `app.container_log_follow`.
class ContainerLogLineDto {
  const ContainerLogLineDto({
    required this.data,
    this.timestamp,
    this.containerId = '',
  });

  final String data;
  final DateTime? timestamp;
  final String containerId;
}

/// File/directory metadata returned by `filesystem.stat`.
class FileStatDto {
  const FileStatDto({
    required this.realpath,
    required this.type,
    required this.sizeBytes,
    this.mtime,
    this.user = '',
    this.group = '',
    this.hasAcl = false,
  });

  final String realpath;
  final String type;
  final int sizeBytes;
  final DateTime? mtime;
  final String user;
  final String group;
  final bool hasAcl;

  bool get isDirectory => type == 'DIRECTORY';
  bool get isFile => type == 'FILE';

  factory FileStatDto.fromJson(Map<String, dynamic> json) {
    DateTime? parsedMtime;
    final rawMtime = json['mtime'];
    if (rawMtime is num && rawMtime > 0) {
      parsedMtime = DateTime.fromMillisecondsSinceEpoch(
        (rawMtime.toDouble() * 1000).round(),
      );
    }
    return FileStatDto(
      realpath: json['realpath']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'OTHER').toUpperCase(),
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      mtime: parsedMtime,
      user: json['user']?.toString() ?? '',
      group: json['group']?.toString() ?? '',
      hasAcl: json['acl'] as bool? ?? false,
    );
  }
}
