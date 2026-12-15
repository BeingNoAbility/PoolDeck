part of 'truenas_dtos.dart';

/// TrueNAS 25.10+ Docker Apps engine configuration & live runtime status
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

/// A Docker application managed by TrueNAS 25.10+ (`app.query`).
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

