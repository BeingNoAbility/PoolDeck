/// Strongly-typed DTOs mapping TrueNAS 25.10+ / 27.0+ JSON-RPC 2.0 payloads.
library;

import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';

part 'truenas_dtos_storage.dart';
part 'truenas_dtos_workloads.dart';
part 'truenas_dtos_audit_metrics.dart';
part 'truenas_dtos_catalog_files.dart';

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

