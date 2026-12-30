/// Strongly-typed DTOs mapping TrueNAS 25.10+ / 27.0+ JSON-RPC 2.0 payloads.
library;

import 'package:pooldeck/domain/models/alert_text_sanitizer.dart';

export 'truenas_dtos_storage.dart';
export 'truenas_dtos_workloads.dart';
export 'truenas_dtos_audit_metrics.dart';
export 'truenas_dtos_catalog_files.dart';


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

  bool get _hasWriteOrDelegatedAdminRole => roles.any(
        (r) =>
            r.endsWith('_WRITE') ||
            r == 'SHARING_ADMIN' ||
            r == 'LOCAL_ADMINISTRATOR' ||
            r == 'FILESYSTEM_FULL_CONTROL',
      );

  /// True when TrueNAS RBAC explicitly restricts this user to read-only access
  /// (e.g. `READONLY_ADMIN` without `FULL_ADMIN` or any write/delegated admin role).
  bool get isServerReadOnly =>
      !isFullAdmin &&
      !_hasWriteOrDelegatedAdminRole &&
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
    this.source = '',
    this.args,
  });

  final String uuid;
  final String level; // INFO, NOTICE, WARNING, ERROR, CRITICAL, ALERT
  final String formatted;
  final String klass;
  final bool dismissed;
  final DateTime? timestamp;
  final String source;
  final Object? args;

  factory AlertDto.fromJson(Map<String, dynamic> json) {
    DateTime? ts;
    final dt = json['datetime'];
    if (dt is Map && dt[r'$date'] is num) {
      ts = DateTime.fromMillisecondsSinceEpoch((dt[r'$date'] as num).toInt());
    } else if (dt is String) {
      ts = DateTime.tryParse(dt);
    }
    final rawFormatted = json['formatted']?.toString() ??
        json['text']?.toString() ??
        'System notice';
    return AlertDto(
      uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
      level: (json['level']?.toString() ?? 'INFO').toUpperCase(),
      formatted: AlertTextSanitizer.toPlainMultiline(rawFormatted),
      klass: json['klass']?.toString() ?? 'General',
      dismissed: json['dismissed'] as bool? ?? false,
      timestamp: ts,
      source: json['source']?.toString() ?? '',
      args: json['args'],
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

  factory DiskThermalStatsDto.fromRawResponses({
    required String diskName,
    dynamic rawAgg,
    dynamic rawAlerts,
  }) {
    double? parseValidTemp(dynamic raw) {
      if (raw is! num) return null;
      final v = raw.toDouble();
      return (v > 0 && v < 120) ? v : null;
    }

    double? minC;
    double? avgC;
    double? maxC;
    if (rawAgg is Map) {
      dynamic entry = rawAgg[diskName];
      if (entry == null && rawAgg['temperatures'] is Map) {
        entry = (rawAgg['temperatures'] as Map)[diskName];
      }
      if (entry is Map) {
        minC = parseValidTemp(entry['min']);
        avgC = parseValidTemp(entry['avg']);
        maxC = parseValidTemp(entry['max']);
      }
    }

    final alertMessages = <String>[];
    void extractAlertEntry(dynamic item) {
      if (item == null) return;
      if (item is String) {
        final trimmed = item.trim();
        if (trimmed.isNotEmpty) alertMessages.add(trimmed);
      } else if (item is Map) {
        final targetDisk = item['disk']?.toString() ?? item['name']?.toString();
        if (targetDisk != null &&
            targetDisk.isNotEmpty &&
            targetDisk != diskName) {
          return;
        }
        final text = (item['message'] ??
                item['formatted'] ??
                item['text'] ??
                item['alert'] ??
                '')
            .toString()
            .trim();
        if (text.isNotEmpty) alertMessages.add(text);
      }
    }

    if (rawAlerts is List) {
      for (final item in rawAlerts) {
        extractAlertEntry(item);
      }
    } else if (rawAlerts is Map) {
      final forDisk = rawAlerts[diskName];
      if (forDisk is List) {
        for (final item in forDisk) {
          extractAlertEntry(item);
        }
      } else if (forDisk != null) {
        extractAlertEntry(forDisk);
      }
    }

    return DiskThermalStatsDto(
      diskName: diskName,
      minC: minC,
      avgC: avgC,
      maxC: maxC,
      alertMessages: alertMessages,
    );
  }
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
    final disks = <String>[];
    final members = <VdevDiskMemberDto>[];

    void collectLeafDisks(Map<String, dynamic> node, {required bool isRoot}) {
      final nodeChildren = node['children'];
      if (nodeChildren is List && nodeChildren.isNotEmpty) {
        for (final child in nodeChildren.whereType<Map>()) {
          collectLeafDisks(Map<String, dynamic>.from(child), isRoot: false);
        }
        return;
      }
      // Leaf disk node (or single-disk stripe root with `disk`/`unavail_disk`).
      if (!isRoot || node['disk'] != null || node['unavail_disk'] != null) {
        final member = VdevDiskMemberDto.fromJson(node);
        members.add(member);
        final disk = node['disk']?.toString() ??
            member.unavailDisk?.name ??
            node['name']?.toString();
        if (disk != null && disk.isNotEmpty) {
          disks.add(disk);
        }
      }
    }

    collectLeafDisks(json, isRoot: true);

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

