/// Models & built-in Expected Contract Registry for PoolDeck's Runtime API
/// Compatibility Engine (`core.get_methods` live schema introspection).
library;

import 'api_compatibility_contracts_core.dart';
import 'api_compatibility_contracts_writes.dart';

export 'api_compatibility_contracts_core.dart';
export 'api_compatibility_contracts_writes.dart';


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
    this.exposedMethods = const {},
    this.isInspected = false,
    this.isRbacFiltered = false,
    this.fromCache = false,
    this.inspectionError,
  });

  final String serverVersion;
  final DateTime? inspectedAt;
  final int totalServerMethods;
  final List<ApiMethodCompatReport> reports;

  /// Full set of live RPC method names returned by `core.get_methods` for the
  /// active session (including methods outside [reports]).
  final Set<String> exposedMethods;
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
        if (exposedMethods.isNotEmpty)
          'exposedMethods': (exposedMethods.toList()..sort()),
      };

  factory ApiCompatibilitySummary.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = true,
  }) {
    final rawExposed = json['exposedMethods'];
    final exposed = rawExposed is List
        ? Set<String>.unmodifiable(
            rawExposed.map((e) => e.toString()).where((e) => e.isNotEmpty),
          )
        : const <String>{};
    return ApiCompatibilitySummary(
      serverVersion: json['serverVersion']?.toString() ?? '',
      inspectedAt: json['inspectedAt'] != null
          ? DateTime.tryParse(json['inspectedAt'].toString())
          : null,
      totalServerMethods: (json['totalServerMethods'] as num?)?.toInt() ?? 0,
      isInspected: json['isInspected'] == true,
      isRbacFiltered: json['isRbacFiltered'] == true,
      fromCache: fromCache,
      exposedMethods: exposed,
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

  bool isMethodRbacRestricted(String method) =>
      reportFor(method)?.severity == ApiCompatSeverity.rbacRestricted;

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

/// Builds a deterministic RBAC cache scope tag incorporating the active
/// account's sorted TrueNAS roles so switching between delegated accounts
/// (e.g. `READONLY_ADMIN` vs `SHARING_ADMIN`) never collides in the local cache.
String computeRbacScopeFingerprint({
  required bool callerIsFullAdmin,
  Iterable<String> roles = const [],
}) {
  if (callerIsFullAdmin) return 'full_admin';
  final normalized = roles
      .map((r) => r.trim().toUpperCase())
      .where((r) => r.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
  if (normalized.isEmpty) return 'rbac_restricted';
  var hash = 0x811c9dc5;
  for (final code in normalized.join(',').codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return 'rbac_restricted_${hash.toRadixString(16).padLeft(8, '0')}';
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
/// domains across TrueNAS 25.10 / 26.x / 27.x / 28.x.
const List<ExpectedRpcContract> kPoolDeckExpectedContracts = [
  ...kCoreExpectedContracts,
  ...kWriteExpectedContracts,
];
