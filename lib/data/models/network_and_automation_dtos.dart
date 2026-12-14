import 'package:pooldeck/data/models/data_protection_dtos.dart';

/// Strongly-typed DTOs for networking, automation, and boot environments:
/// - Anti-Lockout Network (`interface.*`, `network.configuration.*`, `staticroute.*`)
/// - Advanced Automation (`cronjob.*`, `initshutdownscript.*`)
/// - Boot Environments & Boot Pool (`boot.environment.*`, `boot.get_state`)

/// Single IPv4 / IPv6 alias on a TrueNAS network interface.
class NetworkAliasDto {
  const NetworkAliasDto({
    required this.type,
    required this.address,
    required this.netmask,
  });

  final String type; // INET, INET6
  final String address;
  final int netmask;

  String get cidr => '$address/$netmask';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'address': address,
        'netmask': netmask,
      };

  factory NetworkAliasDto.fromJson(Map<String, dynamic> json) {
    return NetworkAliasDto(
      type: (json['type']?.toString() ?? 'INET').toUpperCase(),
      address: json['address']?.toString() ?? '',
      netmask: (json['netmask'] as num?)?.toInt() ?? 24,
    );
  }
}

/// Full TrueNAS network interface (`interface.query`).
class NetworkInterfaceFullDto {
  const NetworkInterfaceFullDto({
    required this.id,
    required this.name,
    required this.type,
    this.description = '',
    this.ipv4Dhcp = false,
    this.ipv6Auto = false,
    this.mtu = 1500,
    this.aliases = const [],
    this.bridgeMembers = const [],
    this.vlanParentInterface = '',
    this.vlanTag,
    this.linkState = 'LINK_STATE_UP',
    this.activeMedia = '',
    this.activeAliases = const [],
  });

  final String id;
  final String name;
  final String type; // PHYSICAL, BRIDGE, VLAN, LINK_AGGREGATION
  final String description;
  final bool ipv4Dhcp;
  final bool ipv6Auto;
  final int mtu;
  final List<NetworkAliasDto> aliases;
  final List<String> bridgeMembers;
  final String vlanParentInterface;
  final int? vlanTag;
  final String linkState;
  final String activeMedia;
  final List<NetworkAliasDto> activeAliases;

  bool get isLinkUp => linkState.toUpperCase().contains('UP');
  bool get isBridge => type == 'BRIDGE';
  bool get isPhysical => type == 'PHYSICAL';

  List<String> get displayIps {
    final list = activeAliases.isNotEmpty ? activeAliases : aliases;
    return list
        .where((a) => a.type == 'INET' || a.type == 'INET6')
        .map((a) => a.cidr)
        .toList(growable: false);
  }

  factory NetworkInterfaceFullDto.fromJson(Map<String, dynamic> json) {
    final rawAliases = json['aliases'];
    final aliases = rawAliases is List
        ? rawAliases
            .whereType<Map>()
            .map((e) => NetworkAliasDto.fromJson(Map<String, dynamic>.from(e)))
            .where((a) => a.address.isNotEmpty && (a.type == 'INET' || a.type == 'INET6'))
            .toList(growable: false)
        : const <NetworkAliasDto>[];
    final state = json['state'] is Map ? json['state'] as Map : const {};
    final rawStateAliases = state['aliases'];
    final activeAliases = rawStateAliases is List
        ? rawStateAliases
            .whereType<Map>()
            .map((e) => NetworkAliasDto.fromJson(Map<String, dynamic>.from(e)))
            .where((a) => a.address.isNotEmpty && (a.type == 'INET' || a.type == 'INET6'))
            .toList(growable: false)
        : const <NetworkAliasDto>[];
    final rawMembers = json['bridge_members'];
    final members = rawMembers is List
        ? rawMembers.map((e) => e.toString()).where((s) => s.isNotEmpty).toList(growable: false)
        : const <String>[];

    return NetworkInterfaceFullDto(
      id: json['id']?.toString() ?? json['name']?.toString() ?? '',
      name: json['name']?.toString() ?? json['id']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'PHYSICAL').toUpperCase(),
      description: json['description']?.toString() ?? '',
      ipv4Dhcp: json['ipv4_dhcp'] as bool? ?? false,
      ipv6Auto: json['ipv6_auto'] as bool? ?? false,
      mtu: (json['mtu'] as num?)?.toInt() ?? 1500,
      aliases: aliases,
      bridgeMembers: members,
      vlanParentInterface: json['vlan_parent_interface']?.toString() ?? '',
      vlanTag: (json['vlan_tag'] as num?)?.toInt(),
      linkState: state['link_state']?.toString() ?? 'LINK_STATE_UNKNOWN',
      activeMedia: state['active_media_subtype']?.toString() ?? '',
      activeAliases: activeAliases,
    );
  }
}

/// Global TrueNAS network configuration (`network.configuration.config`).
class NetworkGlobalConfigDto {
  const NetworkGlobalConfigDto({
    this.hostname = 'truenas',
    this.domain = 'local',
    this.ipv4Gateway = '',
    this.ipv6Gateway = '',
    this.nameserver1 = '',
    this.nameserver2 = '',
    this.nameserver3 = '',
    this.httpProxy = '',
  });

  final String hostname;
  final String domain;
  final String ipv4Gateway;
  final String ipv6Gateway;
  final String nameserver1;
  final String nameserver2;
  final String nameserver3;
  final String httpProxy;

  factory NetworkGlobalConfigDto.fromJson(Map<String, dynamic> json) {
    return NetworkGlobalConfigDto(
      hostname: json['hostname']?.toString() ?? 'truenas',
      domain: json['domain']?.toString() ?? 'local',
      ipv4Gateway: json['ipv4gateway']?.toString() ?? '',
      ipv6Gateway: json['ipv6gateway']?.toString() ?? '',
      nameserver1: json['nameserver1']?.toString() ?? '',
      nameserver2: json['nameserver2']?.toString() ?? '',
      nameserver3: json['nameserver3']?.toString() ?? '',
      httpProxy: json['httpproxy']?.toString() ?? '',
    );
  }
}

/// Static network route (`staticroute.query`).
class StaticRouteDto {
  const StaticRouteDto({
    required this.id,
    required this.destination,
    required this.gateway,
    this.description = '',
  });

  final int id;
  final String destination;
  final String gateway;
  final String description;

  factory StaticRouteDto.fromJson(Map<String, dynamic> json) {
    return StaticRouteDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      destination: json['destination']?.toString() ?? '',
      gateway: json['gateway']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
    );
  }
}

/// Anti-lockout two-phase network transaction status (`interface.has_pending_changes`,
/// `interface.checkin_waiting`, `interface.websocket_interface`, `interface.websocket_local_ip`).
class NetworkPendingStateDto {
  const NetworkPendingStateDto({
    this.hasPendingChanges = false,
    this.checkinWaitingSeconds,
    this.websocketInterface = '',
    this.websocketLocalIp = '',
  });

  final bool hasPendingChanges;
  final double? checkinWaitingSeconds; // non-null when inside 60s test window
  final String websocketInterface;
  final String websocketLocalIp;

  bool get isWaitingCheckin =>
      checkinWaitingSeconds != null && checkinWaitingSeconds! > 0;
}

/// Full Cron Job (`cronjob.query`).
class CronJobFullDto {
  const CronJobFullDto({
    required this.id,
    required this.command,
    required this.user,
    this.description = '',
    this.schedule = const CronScheduleDto(),
    this.stdout = true,
    this.stderr = false,
    this.enabled = true,
  });

  final int id;
  final String command;
  final String user;
  final String description;
  final CronScheduleDto schedule;
  final bool stdout; // true = hide stdout from mail
  final bool stderr; // true = hide stderr from mail
  final bool enabled;

  String get displayTitle =>
      description.trim().isNotEmpty ? description.trim() : command;

  factory CronJobFullDto.fromJson(Map<String, dynamic> json) {
    return CronJobFullDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      command: json['command']?.toString() ?? '',
      user: json['user']?.toString() ?? 'root',
      description: json['description']?.toString() ?? '',
      schedule: CronScheduleDto.fromJson(json['schedule']),
      stdout: json['stdout'] as bool? ?? true,
      stderr: json['stderr'] as bool? ?? false,
      enabled: json['enabled'] as bool? ?? true,
    );
  }
}

/// Full Init/Shutdown Script (`initshutdownscript.query`).
class InitShutdownScriptFullDto {
  const InitShutdownScriptFullDto({
    required this.id,
    required this.type,
    required this.when,
    this.command = '',
    this.script = '',
    this.timeout = 10,
    this.comment = '',
    this.enabled = true,
  });

  final int id;
  final String type; // COMMAND, SCRIPT
  final String when; // PREINIT, POSTINIT, SHUTDOWN
  final String command;
  final String script;
  final int timeout;
  final String comment;
  final bool enabled;

  String get displayTitle => comment.trim().isNotEmpty
      ? comment.trim()
      : (type == 'SCRIPT' ? script : command);

  factory InitShutdownScriptFullDto.fromJson(Map<String, dynamic> json) {
    return InitShutdownScriptFullDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: (json['type']?.toString() ?? 'COMMAND').toUpperCase(),
      when: (json['when']?.toString() ?? 'POSTINIT').toUpperCase(),
      command: json['command']?.toString() ?? '',
      script: json['script']?.toString() ?? '',
      timeout: (json['timeout'] as num?)?.toInt() ?? 10,
      comment: json['comment']?.toString() ?? '',
      enabled: json['enabled'] as bool? ?? true,
    );
  }
}

/// TrueNAS Boot Environment (`boot.environment.query`).
class BootEnvironmentDto {
  const BootEnvironmentDto({
    required this.id,
    required this.realname,
    this.active = false,
    this.activated = false,
    this.keep = false,
    this.rawspaceBytes = 0,
    this.createdText = '',
    this.canActivate = true,
  });

  final String id;
  final String realname;
  final bool active; // currently running
  final bool activated; // will boot next reboot
  final bool keep; // locked against pruning/deletion
  final int rawspaceBytes;
  final String createdText;
  final bool canActivate;

  bool get canSafelyDelete => !active && !activated && !keep;

  factory BootEnvironmentDto.fromJson(Map<String, dynamic> json) {
    final created = json['created'];
    var createdStr = '';
    if (created is Map && created[r'$date'] is num) {
      final dt = DateTime.fromMillisecondsSinceEpoch(
        (created[r'$date'] as num).toInt(),
      ).toLocal();
      createdStr =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } else if (created != null) {
      createdStr = created.toString();
    }
    return BootEnvironmentDto(
      id: json['id']?.toString() ?? json['realname']?.toString() ?? '',
      realname: json['realname']?.toString() ?? json['id']?.toString() ?? '',
      active: json['active'] as bool? ?? false,
      activated: json['activated'] as bool? ?? false,
      keep: json['keep'] as bool? ?? false,
      rawspaceBytes: (json['rawspace'] as num?)?.toInt() ??
          (json['used_bytes'] as num?)?.toInt() ??
          0,
      createdText: createdStr,
      canActivate: json['can_activate'] as bool? ?? true,
    );
  }
}

/// TrueNAS OS Boot Pool summary (`boot.get_state`).
class BootPoolStateDto {
  const BootPoolStateDto({
    this.name = 'boot-pool',
    this.status = 'ONLINE',
    this.healthy = true,
    this.sizeBytes = 0,
    this.diskNames = const [],
  });

  final String name;
  final String status;
  final bool healthy;
  final int sizeBytes;
  final List<String> diskNames;

  factory BootPoolStateDto.fromJson(Map<String, dynamic> json) {
    final disks = <String>[];
    void extractDisks(dynamic node) {
      if (node is Map) {
        final d = node['disk']?.toString();
        if (d != null && d.isNotEmpty) disks.add(d);
        if (node['children'] is List) {
          for (final c in node['children'] as List) {
            extractDisks(c);
          }
        }
      } else if (node is List) {
        for (final item in node) {
          extractDisks(item);
        }
      }
    }

    extractDisks(json['groups']);
    extractDisks(json['topology']);
    return BootPoolStateDto(
      name: json['name']?.toString() ?? 'boot-pool',
      status: (json['status']?.toString() ?? 'ONLINE').toUpperCase(),
      healthy: json['healthy'] as bool? ??
          (json['status']?.toString().toUpperCase() == 'ONLINE'),
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      diskNames: disks.toSet().toList(growable: false),
    );
  }
}
