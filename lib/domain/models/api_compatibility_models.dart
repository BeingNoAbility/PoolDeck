/// Models & built-in Expected Contract Registry for PoolDeck's Runtime API
/// Compatibility Engine (`core.get_methods` live schema introspection).
library;

/// Semantic compatibility classification for a single TrueNAS JSON-RPC method.
enum ApiCompatSeverity {
  /// Method exists and all PoolDeck-sent parameters match the server schema
  /// (extra server return fields or extra optional input params stay compatible).
  compatible,

  /// Non-blocking notice (e.g., optional read-only observation method absent on
  /// newer TrueNAS releases such as `virt.instance.query` on 27+).
  notice,

  /// Omitted from `core.get_methods` solely because the connected TrueNAS
  /// account lacks RBAC write roles (e.g., `READONLY_ADMIN`), NOT because the
  /// server version dropped or broke the method. Never triggers API-drift locks.
  rbacRestricted,

  /// Breaking incompatibility (method removed, new required input parameter
  /// without default not supplied by PoolDeck, sent parameter removed, or
  /// incompatible parameter type / enum removal). Write methods are locked!
  incompatible,
}

/// Compact description of what PoolDeck actually sends to a TrueNAS RPC method.
class ExpectedRpcContract {
  const ExpectedRpcContract({
    required this.method,
    required this.domain,
    this.isWrite = false,
    this.optional = false,
    this.payloadArgIndex,
    this.sentPayloadKeys = const {},
    this.sentEnumValues = const {},
    this.nativeWebUiPath,
  });

  final String method;
  final String domain;
  final bool isWrite;
  final bool optional;

  /// Zero-based index into `accepts` where PoolDeck passes a JSON object payload
  /// (e.g. `0` for `vm.create([payload])`, `1` for `vm.update([id, payload])`).
  final int? payloadArgIndex;

  /// Map of payload property name -> JSON type PoolDeck sends:
  /// `'string'`, `'integer'`, `'number'`, `'boolean'`, `'array'`, `'object'`.
  final Map<String, String> sentPayloadKeys;

  /// Critical enum values PoolDeck may send for specific payload keys.
  final Map<String, Set<String>> sentEnumValues;

  /// Native TrueNAS WebUI path for fallback link when locked.
  final String? nativeWebUiPath;
}

/// Per-method compatibility evaluation result against the connected NAS.
class ApiMethodCompatReport {
  const ApiMethodCompatReport({
    required this.method,
    required this.domain,
    required this.isWrite,
    required this.severity,
    this.reasons = const [],
    this.serverRoles = const [],
    this.nativeWebUiPath,
  });

  final String method;
  final String domain;
  final bool isWrite;
  final ApiCompatSeverity severity;
  final List<String> reasons;
  final List<String> serverRoles;
  final String? nativeWebUiPath;

  bool get isLocked => isWrite && severity == ApiCompatSeverity.incompatible;

  Map<String, dynamic> toJson() => {
        'method': method,
        'domain': domain,
        'isWrite': isWrite,
        'severity': severity.name,
        'reasons': reasons,
        'serverRoles': serverRoles,
        if (nativeWebUiPath != null) 'nativeWebUiPath': nativeWebUiPath,
      };

  factory ApiMethodCompatReport.fromJson(Map<String, dynamic> json) {
    final sevName = json['severity']?.toString() ?? 'compatible';
    final severity = ApiCompatSeverity.values.firstWhere(
      (s) => s.name == sevName,
      orElse: () => ApiCompatSeverity.compatible,
    );
    return ApiMethodCompatReport(
      method: json['method']?.toString() ?? '',
      domain: json['domain']?.toString() ?? '',
      isWrite: json['isWrite'] == true,
      severity: severity,
      reasons: (json['reasons'] is List)
          ? (json['reasons'] as List).map((e) => e.toString()).toList()
          : const [],
      serverRoles: (json['serverRoles'] is List)
          ? (json['serverRoles'] as List).map((e) => e.toString()).toList()
          : const [],
      nativeWebUiPath: json['nativeWebUiPath']?.toString(),
    );
  }
}

/// Aggregated compatibility summary for the currently connected TrueNAS server.
class ApiCompatibilitySummary {
  const ApiCompatibilitySummary({
    this.serverVersion = '',
    this.inspectedAt,
    this.totalServerMethods = 0,
    this.reports = const [],
    this.isInspected = false,
    this.isRbacFiltered = false,
    this.fromCache = false,
    this.inspectionError,
  });

  final String serverVersion;
  final DateTime? inspectedAt;
  final int totalServerMethods;
  final List<ApiMethodCompatReport> reports;
  final bool isInspected;

  /// True when `core.get_methods` was queried under a non-`FULL_ADMIN` account
  /// (e.g. `READONLY_ADMIN`), so TrueNAS intentionally omitted write methods.
  final bool isRbacFiltered;
  final bool fromCache;
  final String? inspectionError;

  Map<String, dynamic> toJson() => {
        'serverVersion': serverVersion,
        if (inspectedAt != null) 'inspectedAt': inspectedAt!.toIso8601String(),
        'totalServerMethods': totalServerMethods,
        'isInspected': isInspected,
        'isRbacFiltered': isRbacFiltered,
        'reports': reports.map((r) => r.toJson()).toList(),
      };

  factory ApiCompatibilitySummary.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = true,
  }) {
    return ApiCompatibilitySummary(
      serverVersion: json['serverVersion']?.toString() ?? '',
      inspectedAt: json['inspectedAt'] != null
          ? DateTime.tryParse(json['inspectedAt'].toString())
          : null,
      totalServerMethods: (json['totalServerMethods'] as num?)?.toInt() ?? 0,
      isInspected: json['isInspected'] == true,
      isRbacFiltered: json['isRbacFiltered'] == true,
      fromCache: fromCache,
      reports: (json['reports'] is List)
          ? (json['reports'] as List)
              .whereType<Map>()
              .map(
                (m) => ApiMethodCompatReport.fromJson(
                  Map<String, dynamic>.from(m),
                ),
              )
              .toList(growable: false)
          : const [],
    );
  }

  int get totalTracked => reports.length;
  int get compatibleCount =>
      reports.where((r) => r.severity == ApiCompatSeverity.compatible).length;
  int get noticeCount =>
      reports.where((r) => r.severity == ApiCompatSeverity.notice).length;
  int get rbacRestrictedCount => reports
      .where((r) => r.severity == ApiCompatSeverity.rbacRestricted)
      .length;
  int get incompatibleCount =>
      reports.where((r) => r.severity == ApiCompatSeverity.incompatible).length;

  bool get hasIncompatibleLocks =>
      reports.any((r) => r.isLocked);

  Map<String, List<String>> get incompatibleWriteLocks => {
        for (final r in reports)
          if (r.isLocked) r.method: r.reasons,
      };

  ApiMethodCompatReport? reportFor(String method) {
    for (final r in reports) {
      if (r.method == method) return r;
    }
    return null;
  }

  bool isMethodLocked(String method) => reportFor(method)?.isLocked ?? false;

  List<ApiMethodCompatReport> lockedReportsForMethods(
    Iterable<String> methods,
  ) {
    final target = methods.toSet();
    return reports
        .where((r) => target.contains(r.method) && r.isLocked)
        .toList(growable: false);
  }

  List<ApiMethodCompatReport> lockedReportsForDomain(String domain) => reports
      .where((r) => r.domain == domain && r.isLocked)
      .toList(growable: false);
}

/// Deterministic contract registry signature used to auto-invalidate cached
/// per-server `ApiCompatibilitySummary` snapshots whenever PoolDeck updates
/// its expected TrueNAS RPC contracts or when switching between `FULL_ADMIN`
/// and RBAC-restricted (`READONLY_ADMIN`) accounts.
String computePoolDeckContractFingerprint([
  List<ExpectedRpcContract> contracts = kPoolDeckExpectedContracts,
  String rbacScope = 'full_admin',
  String dialectId = 'v25_10',
]) {
  final buf = StringBuffer('v3|$dialectId|$rbacScope|${contracts.length}|');
  for (final c in contracts) {
    buf
      ..write(c.method)
      ..write(':')
      ..write(c.isWrite ? 'W' : 'R')
      ..write(':')
      ..write(c.sentPayloadKeys.keys.join(','))
      ..write(';');
  }
  // Compact FNV-1a style hex digest (deterministic across platforms).
  var hash = 0x811c9dc5;
  for (final code in buf.toString().codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return 'v3-$dialectId-$rbacScope-${contracts.length}-${hash.toRadixString(16).padLeft(8, '0')}';
}

/// Core built-in expected contract registry covering PoolDeck's key read & write
/// domains across TrueNAS 25.04 / 25.10 / 27.x / 28.x.
const List<ExpectedRpcContract> kPoolDeckExpectedContracts = [
  // Storage & Pools
  ExpectedRpcContract(
    method: 'pool.query',
    domain: 'storage',
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'disk.query',
    domain: 'storage',
    nativeWebUiPath: '/storage/disks',
  ),
  ExpectedRpcContract(
    method: 'pool.create',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'name': 'string', 'topology': 'object'},
    nativeWebUiPath: '/storage/create',
  ),
  ExpectedRpcContract(
    method: 'pool.update',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'autotrim': 'string'},
    sentEnumValues: {
      'autotrim': {'ON', 'OFF'},
    },
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'pool.export',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'destroy': 'boolean', 'cascade': 'boolean'},
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'pool.scrub.create',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'pool': 'integer',
      'threshold': 'integer',
      'schedule': 'object',
      'enabled': 'boolean',
    },
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'disk.update',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'description': 'string'},
    nativeWebUiPath: '/storage/disks',
  ),

  // Datasets, Sharing & Accounts
  ExpectedRpcContract(
    method: 'pool.dataset.create',
    domain: 'sharing',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'name': 'string'},
    nativeWebUiPath: '/datasets',
  ),
  ExpectedRpcContract(
    method: 'sharing.smb.create',
    domain: 'sharing',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'path': 'string', 'name': 'string'},
    nativeWebUiPath: '/sharing/smb',
  ),
  ExpectedRpcContract(
    method: 'sharing.smb.update',
    domain: 'sharing',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {
      'enabled': 'boolean',
      'browsable': 'boolean',
      'access_based_share_enumeration': 'boolean',
    },
    nativeWebUiPath: '/sharing/smb',
  ),
  ExpectedRpcContract(
    method: 'sharing.nfs.create',
    domain: 'sharing',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'path': 'string', 'networks': 'array', 'ro': 'boolean'},
    nativeWebUiPath: '/sharing/nfs',
  ),
  ExpectedRpcContract(
    method: 'user.create',
    domain: 'accounts',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'username': 'string', 'full_name': 'string'},
    nativeWebUiPath: '/credentials/users',
  ),
  ExpectedRpcContract(
    method: 'group.create',
    domain: 'accounts',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'name': 'string', 'smb': 'boolean'},
    nativeWebUiPath: '/credentials/groups',
  ),

  // 3-2-1 Data Protection
  ExpectedRpcContract(
    method: 'pool.snapshottask.create',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'dataset': 'string',
      'recursive': 'boolean',
      'schedule': 'object',
      'enabled': 'boolean',
    },
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.create',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'description': 'string',
      'direction': 'string',
      'transfer_mode': 'string',
      'path': 'string',
      'credentials': 'integer',
      'attributes': 'object',
      'schedule': 'object',
    },
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.credentials.create',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'name': 'string',
      'provider': 'object',
    },
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'cloud_backup.create',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'description': 'string',
      'path': 'string',
      'credentials': 'integer',
      'attributes': 'object',
      'password': 'string',
      'keep_last': 'integer',
      'schedule': 'object',
    },
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'replication.create',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'name': 'string',
      'direction': 'string',
      'transport': 'string',
      'source_datasets': 'array',
      'target_dataset': 'string',
      'recursive': 'boolean',
      'auto': 'boolean',
      'retention_policy': 'string',
    },
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'replication.run',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'rsynctask.create',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'path': 'string',
      'user': 'string',
      'direction': 'string',
      'schedule': 'object',
    },
    nativeWebUiPath: '/data-protection',
  ),

  // Apps & Virtualization
  ExpectedRpcContract(
    method: 'app.create',
    domain: 'apps',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'app_name': 'string', 'values': 'object'},
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'app.update',
    domain: 'apps',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'values': 'object'},
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'vm.create',
    domain: 'vms',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'name': 'string',
      'vcpus': 'integer',
      'cores': 'integer',
      'threads': 'integer',
      'memory': 'integer',
      'bootloader': 'string',
      'autostart': 'boolean',
    },
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'vm.update',
    domain: 'vms',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'name': 'string', 'memory': 'integer', 'autostart': 'boolean'},
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'vm.delete',
    domain: 'vms',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'zvols': 'boolean', 'force': 'boolean'},
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'vm.start',
    domain: 'vms',
    isWrite: true,
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'vm.stop',
    domain: 'vms',
    isWrite: true,
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'vm.device.create',
    domain: 'vms',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'vm': 'integer', 'attributes': 'object'},
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'virt.instance.query',
    domain: 'vms',
    optional: true,
    nativeWebUiPath: '/instances',
  ),

  // Anti-Lockout Network
  ExpectedRpcContract(
    method: 'interface.create',
    domain: 'network',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'name': 'string', 'type': 'string'},
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'interface.update',
    domain: 'network',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'ipv4_dhcp': 'boolean', 'aliases': 'array'},
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'interface.commit',
    domain: 'network',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'rollback': 'boolean', 'checkin_timeout': 'integer'},
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'interface.checkin',
    domain: 'network',
    isWrite: true,
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'interface.rollback',
    domain: 'network',
    isWrite: true,
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'network.configuration.update',
    domain: 'network',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'hostname': 'string', 'domain': 'string'},
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'staticroute.create',
    domain: 'network',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'destination': 'string', 'gateway': 'string'},
    nativeWebUiPath: '/network',
  ),

  // Automation, S.M.A.R.T. Cron & Boot Environments
  ExpectedRpcContract(
    method: 'cronjob.create',
    domain: 'automation',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'command': 'string',
      'user': 'string',
      'schedule': 'object',
      'enabled': 'boolean',
    },
    nativeWebUiPath: '/system/cron',
  ),
  ExpectedRpcContract(
    method: 'cronjob.update',
    domain: 'automation',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'command': 'string', 'enabled': 'boolean'},
    nativeWebUiPath: '/system/cron',
  ),
  ExpectedRpcContract(
    method: 'cronjob.delete',
    domain: 'automation',
    isWrite: true,
    nativeWebUiPath: '/system/cron',
  ),
  ExpectedRpcContract(
    method: 'cronjob.run',
    domain: 'automation',
    isWrite: true,
    nativeWebUiPath: '/system/cron',
  ),
  ExpectedRpcContract(
    method: 'initshutdownscript.create',
    domain: 'automation',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'type': 'string', 'when': 'string', 'enabled': 'boolean'},
    sentEnumValues: {
      'type': {'COMMAND', 'SCRIPT'},
      'when': {'PREINIT', 'POSTINIT', 'SHUTDOWN'},
    },
    nativeWebUiPath: '/system/initshutdown',
  ),
  ExpectedRpcContract(
    method: 'boot.environment.activate',
    domain: 'automation',
    isWrite: true,
    nativeWebUiPath: '/system/boot',
  ),
  ExpectedRpcContract(
    method: 'boot.environment.destroy',
    domain: 'automation',
    isWrite: true,
    nativeWebUiPath: '/system/boot',
  ),
  ExpectedRpcContract(
    method: 'boot.scrub',
    domain: 'automation',
    isWrite: true,
    nativeWebUiPath: '/system/boot',
  ),

  // System Ops, Alerts, Services, 2FA & TLS/ACME
  ExpectedRpcContract(
    method: 'mail.update',
    domain: 'alerts',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'fromemail': 'string', 'outgoingserver': 'string'},
    nativeWebUiPath: '/system/email',
  ),
  ExpectedRpcContract(
    method: 'alertservice.create',
    domain: 'alerts',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'name': 'string',
      'level': 'string',
      'enabled': 'boolean',
      'attributes': 'object',
    },
    nativeWebUiPath: '/system/alert-settings',
  ),
  ExpectedRpcContract(
    method: 'ssh.update',
    domain: 'services',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'tcpport': 'integer',
      'passwordauth': 'boolean',
      'tcpfwd': 'boolean',
    },
    nativeWebUiPath: '/services',
  ),
  ExpectedRpcContract(
    method: 'service.update',
    domain: 'services',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'enable': 'boolean'},
    nativeWebUiPath: '/services',
  ),
  ExpectedRpcContract(
    method: 'auth.twofactor.update',
    domain: 'security',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'enabled': 'boolean'},
    nativeWebUiPath: '/credentials/two-factor',
  ),
  ExpectedRpcContract(
    method: 'system.general.update',
    domain: 'general',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'timezone': 'string', 'ui_httpsredirect': 'boolean'},
    nativeWebUiPath: '/system/general',
  ),
  ExpectedRpcContract(
    method: 'certificate.query',
    domain: 'security',
    nativeWebUiPath: '/credentials/certificates',
  ),
  ExpectedRpcContract(
    method: 'certificate.create',
    domain: 'security',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'name': 'string', 'create_type': 'string'},
    sentEnumValues: {
      'create_type': {'CERTIFICATE_CREATE_IMPORTED'},
    },
    nativeWebUiPath: '/credentials/certificates',
  ),
  ExpectedRpcContract(
    method: 'certificate.delete',
    domain: 'security',
    isWrite: true,
    nativeWebUiPath: '/credentials/certificates',
  ),
  ExpectedRpcContract(
    method: 'acme.dns.authenticator.create',
    domain: 'security',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'name': 'string',
      'attributes': 'object',
    },
    nativeWebUiPath: '/credentials/certificates',
  ),
  ExpectedRpcContract(
    method: 'acme.dns.authenticator.delete',
    domain: 'security',
    isWrite: true,
    nativeWebUiPath: '/credentials/certificates',
  ),
  ExpectedRpcContract(
    method: 'config.upload',
    domain: 'vault',
    isWrite: true,
    nativeWebUiPath: '/system/general',
  ),
  // v1.2.1 Expanded Destructive & Critical Write RPC Guardrail Contracts
  ExpectedRpcContract(
    method: 'pool.replace',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'label': 'string', 'disk': 'string', 'force': 'boolean'},
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'pool.attach',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'target_vdev': 'string', 'new_disk': 'string'},
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'pool.expand',
    domain: 'storage',
    isWrite: true,
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'pool.dataset.delete',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'recursive': 'boolean', 'force': 'boolean'},
    nativeWebUiPath: '/datasets',
  ),
  ExpectedRpcContract(
    method: 'pool.snapshot.rollback',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'recursive': 'boolean', 'force': 'boolean'},
    nativeWebUiPath: '/datasets/snapshots',
  ),
  ExpectedRpcContract(
    method: 'disk.wipe',
    domain: 'storage',
    isWrite: true,
    nativeWebUiPath: '/storage/disks',
  ),
  ExpectedRpcContract(
    method: 'filesystem.setacl',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'path': 'string', 'dacl': 'array', 'options': 'object'},
    nativeWebUiPath: '/datasets',
  ),
  ExpectedRpcContract(
    method: 'app.delete',
    domain: 'apps',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {
      'remove_images': 'boolean',
      'remove_ix_volumes': 'boolean',
    },
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'user.delete',
    domain: 'accounts',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'delete_group': 'boolean'},
    nativeWebUiPath: '/credentials/users',
  ),
  ExpectedRpcContract(
    method: 'system.reboot',
    domain: 'general',
    isWrite: true,
    nativeWebUiPath: '/system/general',
  ),
  ExpectedRpcContract(
    method: 'system.shutdown',
    domain: 'general',
    isWrite: true,
    nativeWebUiPath: '/system/general',
  ),
  ExpectedRpcContract(
    method: 'ups.update',
    domain: 'services',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'mode': 'string',
      'identifier': 'string',
      'driver': 'string',
      'port': 'string',
      'powerdown': 'boolean',
    },
    sentEnumValues: {
      'mode': {'MASTER', 'SLAVE'},
    },
    nativeWebUiPath: '/services',
  ),
  ExpectedRpcContract(
    method: 'ftp.update',
    domain: 'services',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'port': 'integer',
      'clients': 'integer',
      'tls': 'boolean',
      'ssltls_certificate': 'integer',
    },
    nativeWebUiPath: '/services',
  ),
  ExpectedRpcContract(
    method: 'smb.update',
    domain: 'services',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'netbiosname': 'string',
      'workgroup': 'string',
      'description': 'string',
      'aapl_extensions': 'boolean',
      'multichannel': 'boolean',
      'enable_smb1': 'boolean',
    },
    nativeWebUiPath: '/services',
  ),
  // ── v1.4.1 Exhaustive Write Contract Coverage (100% of lib/ mutating RPCs) ──
  ExpectedRpcContract(
    method: 'acme.dns.authenticator.update',
    domain: 'security',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'name': 'string'},
    nativeWebUiPath: '/credentials/certificates',
  ),
  ExpectedRpcContract(
    method: 'alert.dismiss',
    domain: 'alerts',
    isWrite: true,
    nativeWebUiPath: '/dashboard',
  ),
  ExpectedRpcContract(
    method: 'alertclasses.update',
    domain: 'alerts',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'classes': 'object'},
    nativeWebUiPath: '/system/alert-settings',
  ),
  ExpectedRpcContract(
    method: 'alertservice.delete',
    domain: 'alerts',
    isWrite: true,
    nativeWebUiPath: '/system/alert-settings',
  ),
  ExpectedRpcContract(
    method: 'alertservice.test',
    domain: 'alerts',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {
      'name': 'string',
      'attributes': 'object',
      'level': 'string',
      'enabled': 'boolean',
    },
    nativeWebUiPath: '/system/alert-settings',
  ),
  ExpectedRpcContract(
    method: 'alertservice.update',
    domain: 'alerts',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {
      'name': 'string',
      'attributes': 'object',
      'level': 'string',
      'enabled': 'boolean',
    },
    nativeWebUiPath: '/system/alert-settings',
  ),
  ExpectedRpcContract(
    method: 'api_key.create',
    domain: 'security',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'name': 'string', 'username': 'string'},
    nativeWebUiPath: '/credentials/users',
  ),
  ExpectedRpcContract(
    method: 'api_key.delete',
    domain: 'security',
    isWrite: true,
    nativeWebUiPath: '/credentials/users',
  ),
  ExpectedRpcContract(
    method: 'app.convert_to_custom',
    domain: 'apps',
    isWrite: true,
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'app.pull_images',
    domain: 'apps',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'redeploy': 'boolean'},
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'app.redeploy',
    domain: 'apps',
    isWrite: true,
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'app.rollback',
    domain: 'apps',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'app_version': 'string'},
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'app.start',
    domain: 'apps',
    isWrite: true,
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'app.stop',
    domain: 'apps',
    isWrite: true,
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'app.upgrade',
    domain: 'apps',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'app_version': 'string'},
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'auth.generate_token',
    domain: 'security',
    isWrite: true,
    nativeWebUiPath: '/credentials/users',
  ),
  ExpectedRpcContract(
    method: 'boot.environment.clone',
    domain: 'boot',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'id': 'string', 'target': 'string'},
    nativeWebUiPath: '/system/boot',
  ),
  ExpectedRpcContract(
    method: 'boot.environment.keep',
    domain: 'boot',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'id': 'string', 'value': 'boolean'},
    nativeWebUiPath: '/system/boot',
  ),
  ExpectedRpcContract(
    method: 'catalog.sync',
    domain: 'apps',
    isWrite: true,
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'cloud_backup.abort',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloud_backup.delete',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloud_backup.sync',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'dry_run': 'boolean'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloud_backup.update',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'description': 'string', 'enabled': 'boolean'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.abort',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.credentials.delete',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.credentials.update',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'name': 'string'},
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.credentials.verify',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.delete',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.sync',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'dry_run': 'boolean'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'cloudsync.update',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'description': 'string', 'enabled': 'boolean'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'docker.update',
    domain: 'apps',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'pool': 'string'},
    nativeWebUiPath: '/apps',
  ),
  ExpectedRpcContract(
    method: 'filesystem.mkdir',
    domain: 'sharing',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'path': 'string'},
    nativeWebUiPath: '/datasets',
  ),
  ExpectedRpcContract(
    method: 'filesystem.put',
    domain: 'sharing',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'append': 'boolean'},
    nativeWebUiPath: '/datasets',
  ),
  ExpectedRpcContract(
    method: 'group.delete',
    domain: 'accounts',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'delete_users': 'boolean'},
    nativeWebUiPath: '/credentials/groups',
  ),
  ExpectedRpcContract(
    method: 'group.update',
    domain: 'accounts',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'name': 'string', 'smb': 'boolean'},
    nativeWebUiPath: '/credentials/groups',
  ),
  ExpectedRpcContract(
    method: 'initshutdownscript.delete',
    domain: 'automation',
    isWrite: true,
    nativeWebUiPath: '/system/initshutdown',
  ),
  ExpectedRpcContract(
    method: 'initshutdownscript.update',
    domain: 'automation',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'enabled': 'boolean', 'comment': 'string'},
    nativeWebUiPath: '/system/initshutdown',
  ),
  ExpectedRpcContract(
    method: 'interface.delete',
    domain: 'network',
    isWrite: true,
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'keychaincredential.create',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'keychaincredential.delete',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'cascade': 'boolean'},
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'keychaincredential.generate_ssh_key_pair',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'keychaincredential.remote_ssh_host_key_scan',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'host': 'string', 'port': 'integer'},
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'keychaincredential.update',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/credentials/backup-credentials',
  ),
  ExpectedRpcContract(
    method: 'mail.send',
    domain: 'alerts',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'subject': 'string', 'text': 'string'},
    nativeWebUiPath: '/system/email',
  ),
  ExpectedRpcContract(
    method: 'nfs.update',
    domain: 'services',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'protocols': 'array', 'allow_nonroot': 'boolean'},
    nativeWebUiPath: '/services',
  ),
  ExpectedRpcContract(
    method: 'pool.dataset.lock',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'force_umount': 'boolean'},
    nativeWebUiPath: '/datasets',
  ),
  ExpectedRpcContract(
    method: 'pool.dataset.unlock',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'recursive': 'boolean'},
    nativeWebUiPath: '/datasets',
  ),
  ExpectedRpcContract(
    method: 'pool.dataset.update',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'comments': 'string', 'compression': 'string'},
    nativeWebUiPath: '/datasets',
  ),
  ExpectedRpcContract(
    method: 'pool.import_pool',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'guid': 'string'},
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'pool.offline',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'label': 'string'},
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'pool.scrub',
    domain: 'storage',
    isWrite: true,
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'pool.scrub.delete',
    domain: 'storage',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'pool.scrub.update',
    domain: 'storage',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'enabled': 'boolean', 'threshold': 'integer'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'pool.snapshot.clone',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'snapshot': 'string', 'dataset_dst': 'string'},
    nativeWebUiPath: '/datasets/snapshots',
  ),
  ExpectedRpcContract(
    method: 'pool.snapshot.create',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/datasets/snapshots',
  ),
  ExpectedRpcContract(
    method: 'pool.snapshot.delete',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'defer': 'boolean', 'recursive': 'boolean'},
    nativeWebUiPath: '/datasets/snapshots',
  ),
  ExpectedRpcContract(
    method: 'pool.snapshottask.delete',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'fixate_removal_date': 'boolean'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'pool.snapshottask.run',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'pool.snapshottask.update',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'enabled': 'boolean', 'lifetime_value': 'integer'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'pool.upgrade',
    domain: 'storage',
    isWrite: true,
    nativeWebUiPath: '/storage',
  ),
  ExpectedRpcContract(
    method: 'replication.delete',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'replication.update',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'enabled': 'boolean'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'rsynctask.delete',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'rsynctask.run',
    domain: 'protection',
    isWrite: true,
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'rsynctask.update',
    domain: 'protection',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'enabled': 'boolean'},
    nativeWebUiPath: '/data-protection',
  ),
  ExpectedRpcContract(
    method: 'service.restart',
    domain: 'services',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'silent': 'boolean'},
    nativeWebUiPath: '/services',
  ),
  ExpectedRpcContract(
    method: 'service.start',
    domain: 'services',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'silent': 'boolean'},
    nativeWebUiPath: '/services',
  ),
  ExpectedRpcContract(
    method: 'sharing.nfs.delete',
    domain: 'sharing',
    isWrite: true,
    nativeWebUiPath: '/sharing/nfs',
  ),
  ExpectedRpcContract(
    method: 'sharing.nfs.update',
    domain: 'sharing',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'enabled': 'boolean', 'ro': 'boolean', 'comment': 'string'},
    nativeWebUiPath: '/sharing/nfs',
  ),
  ExpectedRpcContract(
    method: 'sharing.smb.delete',
    domain: 'sharing',
    isWrite: true,
    nativeWebUiPath: '/sharing/smb',
  ),
  ExpectedRpcContract(
    method: 'sharing.smb.setacl',
    domain: 'sharing',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'share_name': 'string', 'share_acl': 'array'},
    nativeWebUiPath: '/sharing/smb',
  ),
  ExpectedRpcContract(
    method: 'staticroute.delete',
    domain: 'network',
    isWrite: true,
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'staticroute.update',
    domain: 'network',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'destination': 'string', 'gateway': 'string'},
    nativeWebUiPath: '/network',
  ),
  ExpectedRpcContract(
    method: 'system.general.ui_restart',
    domain: 'general',
    isWrite: true,
    nativeWebUiPath: '/system/general',
  ),
  ExpectedRpcContract(
    method: 'system.ntpserver.create',
    domain: 'general',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'address': 'string', 'iburst': 'boolean'},
    nativeWebUiPath: '/system/general',
  ),
  ExpectedRpcContract(
    method: 'system.ntpserver.delete',
    domain: 'general',
    isWrite: true,
    nativeWebUiPath: '/system/general',
  ),
  ExpectedRpcContract(
    method: 'system.ntpserver.update',
    domain: 'general',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'address': 'string', 'iburst': 'boolean'},
    nativeWebUiPath: '/system/general',
  ),
  ExpectedRpcContract(
    method: 'update.run',
    domain: 'general',
    isWrite: true,
    payloadArgIndex: 0,
    sentPayloadKeys: {'reboot': 'boolean'},
    nativeWebUiPath: '/system/update',
  ),
  ExpectedRpcContract(
    method: 'user.renew_2fa_secret',
    domain: 'security',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'interval': 'integer', 'otp_digits': 'integer'},
    nativeWebUiPath: '/credentials/users',
  ),
  ExpectedRpcContract(
    method: 'user.unset_2fa_secret',
    domain: 'security',
    isWrite: true,
    nativeWebUiPath: '/credentials/users',
  ),
  ExpectedRpcContract(
    method: 'user.update',
    domain: 'accounts',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'full_name': 'string', 'smb': 'boolean'},
    nativeWebUiPath: '/credentials/users',
  ),
  ExpectedRpcContract(
    method: 'vm.clone',
    domain: 'vms',
    isWrite: true,
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'vm.device.delete',
    domain: 'vms',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'zvol': 'boolean'},
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'vm.device.update',
    domain: 'vms',
    isWrite: true,
    payloadArgIndex: 1,
    sentPayloadKeys: {'attributes': 'object'},
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'vm.random_mac',
    domain: 'vms',
    isWrite: true,
    nativeWebUiPath: '/vm',
  ),
  ExpectedRpcContract(
    method: 'core.download',
    domain: 'general',
    isWrite: true,
    nativeWebUiPath: '/system/general',
  ),
];
