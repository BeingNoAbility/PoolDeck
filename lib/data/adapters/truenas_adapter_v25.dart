import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'dart:convert';

import 'package:pooldeck/data/adapters/truenas_adapter.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';

part 'truenas_adapter_v25_storage.dart';
part 'truenas_adapter_v25_apps_and_audit.dart';
part 'truenas_adapter_v25_catalog_and_files.dart';

/// Unified dialect-driven JSON-RPC 2.0 adapter for TrueNAS 25.10+ / 26.x / 27.0+.
abstract class _TrueNasAdapterV25Base implements TrueNasAdapter {
  _TrueNasAdapterV25Base({
    required this.rpcClient,
    required TrueNasVersion version,
    TrueNasApiDialect? dialect,
    String? adapterName,
  })  : _dialect = dialect ?? TrueNasApiDialectFactory.forVersion(version),
        _version = version {
    final built = _dialect.buildCapabilities(version);
    _capabilities = adapterName == null
        ? built
        : ServerCapabilities(
            version: built.version,
            adapterName: adapterName,
            dialectId: built.dialectId,
            supportsAuthLoginEx: built.supportsAuthLoginEx,
            supportsUserLinkedApiKeys: built.supportsUserLinkedApiKeys,
            supportsRaidzExpansion: built.supportsRaidzExpansion,
            supportsCustomComposeString: built.supportsCustomComposeString,
            supportsDiskTemperatures: built.supportsDiskTemperatures,
            supportsOfficialUpdateCheck: built.supportsOfficialUpdateCheck,
            supportsDatasetUserProperties: built.supportsDatasetUserProperties,
            supportsSmbMinimumProtocol: built.supportsSmbMinimumProtocol,
            supportsReplicationRunOptions: built.supportsReplicationRunOptions,
            supportsPrivilegeBecomeReadOnly:
                built.supportsPrivilegeBecomeReadOnly,
            supportsReconnectToken: built.supportsReconnectToken,
            supportsBulkAppUpgrade: built.supportsBulkAppUpgrade,
            supportsSmbStatus: built.supportsSmbStatus,
            supportsLxcContainers: built.supportsLxcContainers,
            supportsTrueSearch: built.supportsTrueSearch,
            supportsWebShare: built.supportsWebShare,
            supportsNativeS3: built.supportsNativeS3,
          );
  }

  final TrueNasRpcClient rpcClient;
  final TrueNasVersion _version;
  final TrueNasApiDialect _dialect;
  late ServerCapabilities _capabilities;
  String? _lastReconnectToken;

  /// Session-scoped cache of `reporting.graphs` metadata (`vertical_label` and
  /// physical NIC identifiers) so 60s refreshes avoid repeating an extra RTT.
  Map<String, String>? _cachedGraphUnits;
  List<String>? _cachedPhysicalIfaces;
  SystemMetricsPulseDto? _cachedPulseBaseline;
  DateTime? _lastFullPulseAt;

  @override
  ServerCapabilities get capabilities => _capabilities;

  @override
  TrueNasApiDialect get dialect => _dialect;

  @override
  String? get lastReconnectToken => _lastReconnectToken;

  @override
  void refineCapabilitiesWithLiveMethods(
    Set<String> liveMethods, {
    bool callerIsFullAdmin = true,
  }) {
    _capabilities = _dialect.buildCapabilities(
      _version,
      liveMethodNames: liveMethods,
      callerIsFullAdmin: callerIsFullAdmin,
    );
  }

  Map<String, dynamic> _loginOptionsPayload({
    required bool requestReconnectToken,
  }) =>
      <String, dynamic>{
        'user_info': true,
        if (requestReconnectToken) 'reconnect_token': true,
      };

  void _captureReconnectToken(dynamic result) {
    if (result is Map) {
      final token = result['reconnect_token']?.toString().trim();
      if (token != null && token.isNotEmpty) {
        _lastReconnectToken = token;
      }
    }
  }

  @override
  Future<AuthUserDto> authenticateWithApiKey(
    String apiKey, {
    String? username,
    bool requestReconnectToken = false,
  }) async {
    _lastReconnectToken = null;
    bool ok = false;
    // Unified 25.10+/27.0+ API key login:
    // - If an explicit username was supplied, try `auth.login_ex(API_KEY_PLAIN)`
    //   first (required on TrueNAS 26.x+ and needed for 27.0+ `reconnect_token`).
    // - If `login_ex` returns false or errors, fall back cleanly without
    //   `reconnect_token` (in case a 25.x server rejected the 27.0 option) and
    //   finally to user-agnostic `auth.login_with_api_key`.
    if (username != null && username.isNotEmpty) {
      Future<dynamic> callEx({required bool withToken}) {
        return rpcClient.call('auth.login_ex', [
          {
            'mechanism': 'API_KEY_PLAIN',
            'username': username,
            'api_key': apiKey,
            if (withToken)
              'login_options':
                  _loginOptionsPayload(requestReconnectToken: true),
          },
        ]);
      }

      try {
        dynamic exResult;
        try {
          exResult = await callEx(withToken: requestReconnectToken);
        } on TrueNasRpcException {
          if (requestReconnectToken) {
            exResult = await callEx(withToken: false);
          } else {
            rethrow;
          }
        }
        ok = _isLoginExSuccess(exResult);
        if (ok) {
          _captureReconnectToken(exResult);
          return await _fetchCurrentUser();
        }
      } on TrueNasRpcException {
        // Fall back to user-agnostic API key login below.
      }
    }

    try {
      final result = await rpcClient.call('auth.login_with_api_key', [apiKey]);
      ok = result == true;
    } on TrueNasRpcException {
      ok = false;
    }

    if (!ok) {
      throw const TrueNasAuthException(
        'API key authentication rejected.',
        code: AuthFailureCode.apiKeyRejected,
      );
    }
    return _fetchCurrentUser();
  }

  @override
  Future<AuthUserDto> authenticateWithPasswordSessionOnly({
    required String username,
    required String password,
    String? otpToken,
    bool requestReconnectToken = false,
  }) async {
    _lastReconnectToken = null;
    bool ok = false;
    Future<dynamic> callEx({required bool withToken}) {
      return rpcClient.call('auth.login_ex', [
        {
          'mechanism': 'PASSWORD_PLAIN',
          'username': username,
          'password': password,
          if (withToken)
            'login_options': _loginOptionsPayload(requestReconnectToken: true),
        },
      ]);
    }

    try {
      var tokenOptActive = requestReconnectToken;
      dynamic exResult;
      try {
        exResult = await callEx(withToken: tokenOptActive);
      } on TrueNasRpcException {
        if (tokenOptActive) {
          tokenOptActive = false;
          exResult = await callEx(withToken: false);
        } else {
          rethrow;
        }
      }
      if (_isOtpRequired(exResult)) {
        final code = otpToken?.trim() ?? '';
        if (code.isEmpty) {
          throw TwoFactorRequiredException(username: username);
        }
        final contResult = await rpcClient.call('auth.login_ex_continue', [
          {
            'mechanism': 'OTP_TOKEN',
            'otp_token': code,
            if (tokenOptActive)
              'login_options':
                  _loginOptionsPayload(requestReconnectToken: true),
          },
        ]);
        ok = _isLoginExSuccess(contResult);
        if (!ok) {
          throw const TrueNasAuthException(
            'Invalid two-factor authentication (2FA) code.',
          );
        }
        _captureReconnectToken(contResult);
      } else {
        ok = _isLoginExSuccess(exResult);
        if (ok) _captureReconnectToken(exResult);
      }
    } on TwoFactorRequiredException {
      rethrow;
    } on TrueNasAuthException {
      rethrow;
    }

    if (!ok) {
      throw const TrueNasAuthException('Invalid administrator credentials.');
    }

    return _fetchCurrentUser();
  }

  @override
  Future<ProvisionedApiKeyResult> authenticateWithPasswordAndIssueKey({
    required String username,
    required String password,
    required String deviceLabel,
    String? otpToken,
    bool requestReconnectToken = false,
  }) async {
    final user = await authenticateWithPasswordSessionOnly(
      username: username,
      password: password,
      otpToken: otpToken,
      requestReconnectToken: requestReconnectToken,
    );

    // Server-enforced READONLY_ADMIN accounts cannot call `api_key.create`;
    // degrade gracefully into a session-only read-only login instead of
    // throwing a permission error when the user leaves Full Admin selected.
    if (user.isServerReadOnly) {
      return ProvisionedApiKeyResult(
        apiKey: '',
        user: user,
        apiKeyId: null,
      );
    }

    final safeLabel =
        deviceLabel.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').trim();
    final keyName =
        'PoolDeck-${safeLabel.isEmpty ? 'Device' : safeLabel}-${DateTime.now().millisecondsSinceEpoch % 100000}';

    final created = await rpcClient.call('api_key.create', [
      {
        'name': keyName,
        'username': user.username,
      },
    ]);

    if (created is! Map || created['key'] == null) {
      throw const TrueNasAuthException(
        'Authenticated successfully, but TrueNAS did not return a new API key.',
      );
    }

    return ProvisionedApiKeyResult(
      apiKey: created['key'].toString(),
      user: user,
      apiKeyId: (created['id'] as num?)?.toInt(),
    );
  }

  @override
  Future<void> revokeApiKey(int apiKeyId) async {
    await rpcClient.call('api_key.delete', [apiKeyId]);
  }

  @override
  Future<AuthUserDto> authenticateWithReconnectToken(String token) async {
    _lastReconnectToken = null;
    final clean = token.trim();
    if (clean.isEmpty) {
      throw const TrueNasAuthException('Reconnect token is empty.');
    }
    final exResult = await rpcClient.call('auth.login_ex', [
      {
        'mechanism': 'TOKEN_PLAIN',
        'token': clean,
        'login_options': _loginOptionsPayload(requestReconnectToken: true),
      },
    ]);
    if (!_isLoginExSuccess(exResult)) {
      throw const TrueNasAuthException(
        'TrueNAS reconnect token expired or rejected.',
      );
    }
    _captureReconnectToken(exResult);
    return _fetchCurrentUser();
  }

  @override
  Future<void> becomeServerReadOnly() async {
    await rpcClient.call('privilege.become_readonly');
  }

  bool _isOtpRequired(dynamic result) {
    if (result is Map) {
      final responseType = result['response_type']?.toString().toUpperCase();
      final resField = result['result']?.toString().toUpperCase();
      if (responseType == 'OTP_REQUIRED' || resField == 'OTP_REQUIRED') {
        return true;
      }
    }
    return false;
  }

  bool _isLoginExSuccess(dynamic result) {
    if (result == true) return true;
    if (result is Map) {
      final responseType = result['response_type']?.toString().toUpperCase();
      if (responseType == 'SUCCESS') return true;
      if (result['successful_login'] == true) return true;
    }
    return false;
  }

  Future<AuthUserDto> _fetchCurrentUser() async {
    try {
      final raw = await rpcClient.call('auth.me');
      if (raw is Map<String, dynamic>) {
        return AuthUserDto.fromJson(raw);
      }
    } catch (_) {}
    // Fail-closed authorization: never assume FULL_ADMIN when
    // `auth.me` fails or returns an unexpected shape; fall back to READONLY_ADMIN.
    return const AuthUserDto(username: 'unknown', roles: ['READONLY_ADMIN']);
  }

  @override
  Future<SystemInfoDto> fetchSystemInfo() async {
    final raw = await rpcClient.call('system.info');
    return SystemInfoDto.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  @override
  Future<List<AlertDto>> fetchAlerts() async {
    final raw = await rpcClient.call('alert.list');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(AlertDto.fromJson)
        .toList();
  }

  @override
  Future<void> dismissAlert(String uuid) async {
    await rpcClient.call('alert.dismiss', [uuid]);
  }

  @override
  Future<UpdateAvailabilityDto?> checkOfficialUpdate() async {
    // TrueNAS 25.10+ exposes `update.available_versions` as the canonical endpoint.
    try {
      final raw = await rpcClient.call('update.available_versions');
      if (raw is List) {
        return UpdateAvailabilityDto.fromAvailableVersions(raw);
      }
      return null;
    } catch (_) {
      // Graceful single-card degradation if offline or schema drifted.
      return null;
    }
  }

  @override
  Stream<TrueNasJobProgress> startOfficialUpdate({bool reboot = false}) {
    return rpcClient.callJob('update.run', [
      {'reboot': reboot},
    ]);
  }

}

/// Unified dialect-driven JSON-RPC 2.0 adapter for TrueNAS 25.10+ / 26.x / 27.0+.
class TrueNasAdapterV25 extends _TrueNasAdapterV25Base
    with
        _TrueNasAdapterV25Storage,
        _TrueNasAdapterV25AppsAndAudit,
        _TrueNasAdapterV25CatalogAndFiles {
  TrueNasAdapterV25({
    required super.rpcClient,
    required super.version,
    super.dialect,
    super.adapterName,
  });

  /// Parses TrueNAS `app.container_ids` across 25.10/27.0 wire shapes:
  /// TrueNAS 25.10 returns a JSON Map keyed by container ID (`{"<id>": {"id": ..., "service_name": ..., "state": ...}}`),
  /// while some builds or mocks return a List of IDs or Maps.
  static List<String> parseAppContainerIds(dynamic raw) {
    if (raw is Map) {
      final out = <String>[];
      for (final entry in raw.entries) {
        String id = entry.key.toString().trim();
        if (entry.value is Map) {
          final nested = (entry.value as Map)['id']?.toString().trim();
          if (nested != null && nested.isNotEmpty) id = nested;
        }
        if (id.isNotEmpty) out.add(id);
      }
      return out;
    }
    if (raw is List) {
      final out = <String>[];
      for (final item in raw) {
        if (item is Map) {
          final id = item['id']?.toString().trim();
          if (id != null && id.isNotEmpty) out.add(id);
        } else {
          final id = item.toString().trim();
          if (id.isNotEmpty) out.add(id);
        }
      }
      return out;
    }
    return const [];
  }


  static DateTime? _parseTrueNasTimestamp(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map && raw[r'$date'] is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        (raw[r'$date'] as num).toInt(),
        isUtc: true,
      );
    }
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    final iso = DateTime.tryParse(text);
    if (iso != null) return iso;
    // Handle ctime strings returned by OpenSSL/TrueNAS e.g. "Thu Jan  1 00:00:00 2026"
    final ctime = RegExp(
      r'^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{2}):(\d{2}):(\d{2})\s+(\d{4})',
    ).firstMatch(text);
    if (ctime != null) {
      const months = {
        'jan': 1,
        'feb': 2,
        'mar': 3,
        'apr': 4,
        'may': 5,
        'jun': 6,
        'jul': 7,
        'aug': 8,
        'sep': 9,
        'oct': 10,
        'nov': 11,
        'dec': 12,
      };
      final month = months[ctime.group(1)!.toLowerCase()];
      if (month != null) {
        return DateTime.utc(
          int.parse(ctime.group(6)!),
          month,
          int.parse(ctime.group(2)!),
          int.parse(ctime.group(3)!),
          int.parse(ctime.group(4)!),
          int.parse(ctime.group(5)!),
        );
      }
    }
    return null;
  }


  /// Extracts per-graph `vertical_label` units and physical network interface
  /// identifiers from TrueNAS `reporting.graphs`.
  static ({Map<String, String> units, List<String> physicalIfaces})
      parseReportingGraphsMetadata(dynamic rawGraphs) {
    final units = <String, String>{};
    final ifaces = <String>[];
    if (rawGraphs is List) {
      for (final g in rawGraphs.whereType<Map>()) {
        final name = g['name']?.toString() ?? '';
        final vLabel = g['vertical_label']?.toString();
        if (name.isNotEmpty && vLabel != null && vLabel.isNotEmpty) {
          units[name] = vLabel;
        }
        if (name == 'interface' && g['identifiers'] is List) {
          for (final id in (g['identifiers'] as List)) {
            final s = id.toString();
            if (s.isNotEmpty &&
                s != 'lo' &&
                !s.startsWith('docker') &&
                !s.startsWith('veth') &&
                !s.startsWith('br-') &&
                !s.startsWith('virbr') &&
                !s.startsWith('tailscale') &&
                !s.startsWith('zt')) {
              if (!ifaces.contains(s)) ifaces.add(s);
            }
          }
        }
      }
    }
    return (units: units, physicalIfaces: ifaces);
  }

}
