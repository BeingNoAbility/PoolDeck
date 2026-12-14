import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'dart:convert';

import 'package:pooldeck/data/adapters/truenas_adapter.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';

/// Unified dialect-driven JSON-RPC 2.0 adapter for TrueNAS 25.04 / 25.10 / 27.0+.
class TrueNasAdapterV25 implements TrueNasAdapter {
  TrueNasAdapterV25({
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
            supportsDiskDetails: built.supportsDiskDetails,
            supportsUpdateAvailableVersions:
                built.supportsUpdateAvailableVersions,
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
  void refineCapabilitiesWithLiveMethods(Set<String> liveMethods) {
    _capabilities = _dialect.buildCapabilities(
      _version,
      liveMethodNames: liveMethods,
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
    // Unified 25.04+/27.0+ API key login:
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
    } on TrueNasRpcException {
      final legacyResult =
          await rpcClient.call('auth.login', [username, password]);
      ok = legacyResult == true;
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
    // v0.5 security hardening (Fail-Closed): never assume FULL_ADMIN when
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
    // TrueNAS 25.10+ uses `update.available_versions`
    try {
      final raw = await rpcClient.call('update.available_versions');
      if (raw is List) {
        return UpdateAvailabilityDto.fromAvailableVersions(raw);
      }
    } on TrueNasRpcException catch (e) {
      // Fall back to 25.04 `update.check_available` only if method doesn't exist
      if (e.error.code != -32601) return null;
    } catch (_) {
      return null;
    }

    try {
      final raw = await rpcClient.call('update.check_available');
      if (raw is Map) {
        return UpdateAvailabilityDto.fromJson(Map<String, dynamic>.from(raw));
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

  @override
  Future<List<PoolDto>> fetchPools() async {
    final raw = await rpcClient.call('pool.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(PoolDto.fromJson)
        .toList();
  }

  @override
  Future<List<DiskDto>> fetchDisks() async {
    final rawDisks = await rpcClient.call('disk.query');
    final allDisks = rawDisks is List
        ? rawDisks
            .whereType<Map<String, dynamic>>()
            .map(DiskDto.fromJson)
            .toList()
        : <DiskDto>[];

    // Parallelize `disk.details` (or 25.04 fallback `disk.get_unused`) and
    // `disk.temperatures` so disk inventory resolves in 1 round-trip after
    // `disk.query` instead of 2 sequential ones.
    Future<
        ({
          bool hasAuthoritative,
          Set<String> names,
          Map<String, String> exportedPools,
        })> fetchUnused() async {
      final names = <String>{};
      final exportedPools = <String, String>{};
      try {
        final rawDetails = await rpcClient.call('disk.details');
        if (rawDetails is Map && rawDetails['unused'] is List) {
          for (final entry in (rawDetails['unused'] as List)
              .whereType<Map<String, dynamic>>()) {
            final name = entry['name']?.toString();
            if (name != null) names.add(name);
          }
          // TrueNAS 25.10 places second-hand disks carrying a stale exported
          // ZFS pool label into `disk.details['used']` with `exported_zpool`
          // populated and `imported_zpool == null`. Surface them explicitly so
          // users can spot and quick-wipe them instead of seeing them vanish!
          if (rawDetails['used'] is List) {
            for (final entry in (rawDetails['used'] as List)
                .whereType<Map<String, dynamic>>()) {
              final name = entry['name']?.toString();
              final exp = entry['exported_zpool']?.toString();
              final imp = entry['imported_zpool']?.toString();
              if (name != null &&
                  exp != null &&
                  exp.isNotEmpty &&
                  (imp == null || imp.isEmpty)) {
                exportedPools[name] = exp;
              }
            }
          }
          return (
            hasAuthoritative: true,
            names: names,
            exportedPools: exportedPools,
          );
        }
      } catch (_) {
        try {
          final rawUnused = await rpcClient.call('disk.get_unused');
          if (rawUnused is List) {
            for (final entry in rawUnused.whereType<Map<String, dynamic>>()) {
              final name = entry['name']?.toString();
              if (name != null) names.add(name);
            }
            return (
              hasAuthoritative: true,
              names: names,
              exportedPools: exportedPools,
            );
          }
        } catch (_) {
          // Graceful fallback only if both endpoints fail.
        }
      }
      return (
        hasAuthoritative: false,
        names: names,
        exportedPools: exportedPools,
      );
    }

    Future<Map<String, int>> fetchTemps() async {
      final map = <String, int>{};
      if (allDisks.isEmpty) return map;
      try {
        final rawTemps = await rpcClient.call(
          'disk.temperatures',
          [allDisks.map((d) => d.name).toList()],
        );
        if (rawTemps is Map) {
          for (final entry in rawTemps.entries) {
            if (entry.value is num) {
              final rounded = (entry.value as num).round();
              // Ignore bogus non-sensor readings (TrueNAS reports 0.0 / null
              // for USB/virtual drives without SMART thermal sensors).
              if (rounded > 0 && rounded < 120) {
                map[entry.key.toString()] = rounded;
              }
            }
          }
        }
      } catch (_) {
        // Temperature sensors are optional; degrade cleanly without failing.
      }
      return map;
    }

    final diskExtras = await Future.wait<dynamic>([
      fetchUnused(),
      fetchTemps(),
    ]);
    final unusedResult = diskExtras[0] as ({
      bool hasAuthoritative,
      Set<String> names,
      Map<String, String> exportedPools,
    });
    final hasAuthoritativeUnusedList = unusedResult.hasAuthoritative;
    final unusedNames = unusedResult.names;
    final exportedPools = unusedResult.exportedPools;
    final temps = diskExtras[1] as Map<String, int>;

    return allDisks.map((disk) {
      final exportedName = exportedPools[disk.name] ?? disk.exportedZpool;
      final hasExported = exportedName != null && exportedName.isNotEmpty;
      return disk.copyWith(
        temperatureCelsius: temps[disk.name],
        exportedZpool: exportedName,
        // Never treat OS boot drive (pool == null in disk.query) as unused when
        // `disk.details` returned an authoritative list; DO surface salvageable
        // exported_zpool disks so users can quick-wipe and reuse them!
        isUnused: hasAuthoritativeUnusedList
            ? (unusedNames.contains(disk.name) || hasExported)
            : disk.pool == null,
      );
    }).toList();
  }

  @override
  Future<DiskThermalStatsDto?> fetchDiskThermalStats(String diskName) async {
    if (diskName.trim().isEmpty) return null;

    Future<dynamic> safeCall(String method, List<dynamic> params) async {
      try {
        return await rpcClient.call(method, params);
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait<dynamic>([
      safeCall('disk.temperature_agg', [
        [diskName],
        1,
      ]),
      safeCall('disk.temperature_alerts', [
        [diskName],
      ]),
    ]);

    double? parseValidTemp(dynamic raw) {
      if (raw is! num) return null;
      final v = raw.toDouble();
      if (v <= 0 || v >= 120) return null;
      return v;
    }

    double? minC;
    double? avgC;
    double? maxC;
    final rawAgg = results[0];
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

    final rawAlerts = results[1];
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

  @override
  Future<List<DatasetDto>> fetchDatasets() async {
    final raw = await rpcClient.call('pool.dataset.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map((m) => DatasetDto.fromJson(m, dialect: _dialect))
        .toList();
  }

  @override
  Future<List<SmbShareDto>> fetchSmbShares() async {
    final raw = await rpcClient.call('sharing.smb.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SmbShareDto.fromJson)
        .toList();
  }

  @override
  Future<FilesystemAclDto?> fetchAcl(String path) async {
    try {
      // Request simplified BASIC perms/flags first (TrueNAS 25.x positional
      // `filesystem.getacl(path, simplified=true)`), falling back cleanly.
      final raw = await rpcClient.call('filesystem.getacl', [path, true]);
      if (raw is Map) {
        return FilesystemAclDto.fromJson(Map<String, dynamic>.from(raw));
      }
      return null;
    } catch (_) {
      try {
        final raw = await rpcClient.call('filesystem.getacl', [path]);
        if (raw is Map) {
          return FilesystemAclDto.fromJson(Map<String, dynamic>.from(raw));
        }
        return null;
      } catch (_) {
        return null;
      }
    }
  }

  @override
  Stream<Map<String, dynamic>> subscribeAlerts() =>
      rpcClient.subscribe('alert.list');

  // --- M2 Storage Pool, Family Users & Shared Space Mutations ---

  @override
  Stream<TrueNasJobProgress> createPool({
    required String name,
    required String vdevType,
    required List<String> diskNames,
    bool encryption = false,
  }) {
    return rpcClient.callJob('pool.create', [
      {
        'name': name,
        'encryption': encryption,
        'topology': {
          'data': [
            {
              'type': vdevType,
              'disks': diskNames,
            },
          ],
        },
      },
    ]);
  }

  @override
  Stream<TrueNasJobProgress> wipeDisk(
    String diskName, {
    String mode = 'QUICK',
  }) {
    return rpcClient.callJob('disk.wipe', [diskName, mode, true]);
  }

  @override
  Future<List<NasUserDto>> fetchLocalUsers() async {
    final raw = await rpcClient.call('user.query', [
      [
        ['builtin', '=', false],
      ],
    ]);
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(NasUserDto.fromJson)
        .toList();
  }

  @override
  Future<NasUserDto> createFamilyUser({
    required String username,
    required String fullName,
    required String password,
  }) async {
    final createdId = await rpcClient.call('user.create', [
      {
        'username': username,
        'full_name': fullName,
        'password': password,
        'smb': true,
        'group_create': true,
      },
    ]);

    final users = await fetchLocalUsers();
    return users.firstWhere(
      (u) => u.id == createdId || u.username == username,
      orElse: () => NasUserDto(
        id: createdId is num ? createdId.toInt() : 0,
        uid: 0,
        username: username,
        fullName: fullName,
        smb: true,
      ),
    );
  }

  @override
  Future<void> updateFamilyUserPassword({
    required int userId,
    required String newPassword,
  }) async {
    await rpcClient.call('user.update', [
      userId,
      {'password': newPassword},
    ]);
  }

  @override
  Future<void> deleteFamilyUser(int userId) async {
    await rpcClient.call('user.delete', [
      userId,
      {'delete_group': true},
    ]);
  }

  @override
  Future<DatasetDto> createDataset({
    required String fullName,
    required String comments,
    int? quotaBytes,
  }) async {
    final payload = <String, dynamic>{
      'name': fullName,
      'share_type': 'SMB',
      'comments': comments,
    };
    if (quotaBytes != null && quotaBytes > 0) {
      payload['quota'] = quotaBytes;
    }
    final raw = await rpcClient.call('pool.dataset.create', [payload]);
    return DatasetDto.fromJson(
      Map<String, dynamic>.from(raw as Map),
      dialect: _dialect,
    );
  }

  @override
  Future<void> deleteDataset(
    String datasetId, {
    bool recursive = false,
  }) async {
    await rpcClient.call('pool.dataset.delete', [
      datasetId,
      {'recursive': recursive, 'force': false},
    ]);
  }

  @override
  Stream<TrueNasJobProgress> setFilesystemAcl({
    required String path,
    required List<Map<String, dynamic>> dacl,
    String aclType = 'NFS4',
    bool recursive = true,
  }) {
    return rpcClient.callJob('filesystem.setacl', [
      {
        'path': path,
        'acltype': aclType,
        'dacl': dacl,
        'options': {'recursive': recursive, 'traverse': false},
      },
    ]);
  }

  @override
  Future<SmbShareDto> createSmbShare({
    required String name,
    required String path,
    required String comment,
    bool accessBasedShareEnumeration = true,
  }) async {
    final raw = await rpcClient.call('sharing.smb.create', [
      {
        'name': name,
        'path': path,
        'comment': comment,
        'enabled': true,
        'access_based_share_enumeration': accessBasedShareEnumeration,
      },
    ]);
    return SmbShareDto.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  @override
  Future<void> deleteSmbShare(int shareId) async {
    await rpcClient.call('sharing.smb.delete', [shareId]);
  }

  @override
  Future<void> ensureSmbServiceRunning() async {
    await rpcClient.call('service.update', [
      'cifs',
      {'enable': true},
    ]);
    try {
      await rpcClient.call('service.start', ['cifs']);
    } catch (_) {
      // Service may already be running; safe to ignore start idempotency error.
    }
  }

  @override
  Future<void> createDailySnapshotTask({
    required String dataset,
    int retentionDays = 14,
  }) async {
    await createScheduledSnapshotTask(
      dataset: dataset,
      lifetimeValue: retentionDays,
      lifetimeUnit: 'DAY',
      schedule: const {
        'minute': '0',
        'hour': '3',
        'dom': '*',
        'month': '*',
        'dow': '*',
      },
    );
  }

  // --- M3 Time Machine Snapshots & Faulty Disk Replacement ---

  @override
  Future<List<SnapshotDto>> fetchSnapshots({
    String? dataset,
    int limit = 100,
  }) async {
    final queryFilters = dataset != null
        ? [
            ['dataset', '=', dataset],
          ]
        : const <dynamic>[];
    final queryOptions = <String, dynamic>{
      'order_by': ['-id'],
      if (limit > 0) 'limit': limit,
    };
    final raw = await rpcClient.call(
      'pool.snapshot.query',
      [queryFilters, queryOptions],
    );
    if (raw is! List) return const [];
    final list = raw
        .whereType<Map<String, dynamic>>()
        .map(SnapshotDto.fromJson)
        .toList();
    list.sort((a, b) {
      final at = a.createdAt?.millisecondsSinceEpoch ?? 0;
      final bt = b.createdAt?.millisecondsSinceEpoch ?? 0;
      return bt.compareTo(at);
    });
    return list;
  }

  @override
  Future<SnapshotDto> createManualSnapshot({
    required String dataset,
    required String name,
    bool recursive = false,
  }) async {
    final raw = await rpcClient.call('pool.snapshot.create', [
      {
        'dataset': dataset,
        'name': name,
        'recursive': recursive,
      },
    ]);
    if (raw is Map<String, dynamic>) {
      return SnapshotDto.fromJson(raw);
    }
    return SnapshotDto(
      id: '$dataset@$name',
      dataset: dataset,
      snapshotName: name,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<void> cloneSnapshot({
    required String snapshotId,
    required String destinationDataset,
  }) async {
    await rpcClient.call('pool.snapshot.clone', [
      {
        'snapshot': snapshotId,
        'dataset_dst': destinationDataset,
      },
    ]);
  }

  @override
  Future<void> rollbackSnapshot({
    required String snapshotId,
    bool force = false,
  }) async {
    await rpcClient.call('pool.snapshot.rollback', [
      snapshotId,
      {
        'force': force,
        'recursive': false,
        'recursive_clones': false,
      },
    ]);
  }

  @override
  Future<void> deleteSnapshot(String snapshotId) async {
    await rpcClient.call('pool.snapshot.delete', [snapshotId]);
  }

  @override
  Future<List<SnapshotTaskDto>> fetchSnapshotTasks({String? dataset}) async {
    final filters = dataset != null
        ? [
            [
              ['dataset', '=', dataset],
            ],
          ]
        : const <dynamic>[];
    final raw = await rpcClient.call('pool.snapshottask.query', filters);
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SnapshotTaskDto.fromJson)
        .toList();
  }

  @override
  Future<void> createScheduledSnapshotTask({
    required String dataset,
    required int lifetimeValue,
    required String lifetimeUnit,
    required Map<String, dynamic> schedule,
    bool recursive = true,
  }) async {
    await rpcClient.call('pool.snapshottask.create', [
      {
        'dataset': dataset,
        'recursive': recursive,
        'lifetime_value': lifetimeValue,
        'lifetime_unit': lifetimeUnit,
        'naming_schema': 'auto-%Y-%m-%d_%H-%M',
        'schedule': schedule,
        'enabled': true,
      },
    ]);
  }

  @override
  Future<void> deleteSnapshotTask(int taskId) async {
    await rpcClient.call('pool.snapshottask.delete', [taskId]);
  }

  @override
  Future<void> offlinePoolDisk({
    required int poolId,
    required String label,
  }) async {
    await rpcClient.call('pool.offline', [
      poolId,
      {'label': label},
    ]);
  }

  @override
  Stream<TrueNasJobProgress> replacePoolDisk({
    required int poolId,
    required String label,
    required String newDiskIdentifier,
    bool force = false,
  }) {
    return rpcClient.callJob('pool.replace', [
      poolId,
      {
        'label': label,
        'disk': newDiskIdentifier,
        'force': force,
      },
    ]);
  }

  // --- M4 Docker Apps Engine & Audited Custom Compose Templates ---

  @override
  Future<DockerStatusDto> fetchDockerStatus() async {
    final results = await Future.wait<dynamic>([
      rpcClient.call('docker.status'),
      rpcClient.call('docker.config'),
    ]);
    final statusMap = results[0] is Map
        ? Map<String, dynamic>.from(results[0] as Map)
        : const <String, dynamic>{};
    final configMap = results[1] is Map
        ? Map<String, dynamic>.from(results[1] as Map)
        : const <String, dynamic>{};
    return DockerStatusDto.fromResponses(
      statusJson: statusMap,
      configJson: configMap,
    );
  }

  @override
  Stream<TrueNasJobProgress> configureAppsPool(String poolName) {
    return rpcClient.callJob('docker.update', [
      {'pool': poolName},
    ]);
  }

  @override
  Future<List<InstalledAppDto>> fetchInstalledApps() async {
    final raw = await rpcClient.call('app.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(InstalledAppDto.fromJson)
        .toList();
  }

  @override
  Future<Set<int>> fetchUsedAppPorts() async {
    try {
      final raw = await rpcClient.call('app.used_ports');
      if (raw is! List) return const {};
      final ports = <int>{};
      for (final item in raw) {
        if (item is num) {
          ports.add(item.toInt());
        } else if (item is Map && item['port'] is num) {
          ports.add((item['port'] as num).toInt());
        }
      }
      return ports;
    } catch (_) {
      return const {};
    }
  }

  @override
  Stream<TrueNasJobProgress> createCustomComposeApp({
    required String appName,
    required String composeYaml,
  }) {
    return rpcClient.callJob('app.create', [
      {
        'app_name': appName,
        'custom_app': true,
        'custom_compose_config_string': composeYaml,
      },
    ]);
  }

  @override
  Stream<TrueNasJobProgress> startApp(String appName) {
    return rpcClient.callJob('app.start', [appName]);
  }

  @override
  Stream<TrueNasJobProgress> stopApp(String appName) {
    return rpcClient.callJob('app.stop', [appName]);
  }

  @override
  Stream<TrueNasJobProgress> redeployApp(String appName) {
    return rpcClient.callJob('app.redeploy', [appName]);
  }

  @override
  Stream<TrueNasJobProgress> upgradeApp(String appName) {
    return rpcClient.callJob('app.upgrade', [appName]);
  }

  @override
  Future<List<String>> fetchAppContainerIds(String appName) async {
    final raw = await rpcClient.call('app.container_ids', [appName]);
    return parseAppContainerIds(raw);
  }

  /// Parses TrueNAS `app.container_ids` across 25.04/25.10 wire shapes:
  /// TrueNAS 25.10 returns a JSON Map keyed by container ID (`{"<id>": {"id": ..., "service_name": ..., "state": ...}}`),
  /// while older builds/mocks may return a List of IDs or Maps.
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

  @override
  Stream<TrueNasJobProgress> deleteApp(
    String appName, {
    bool removeImages = false,
    bool forceRemoveCustomApp = true,
  }) {
    return rpcClient.callJob('app.delete', [
      appName,
      {
        'remove_images': removeImages,
        'remove_ix_volumes': false,
        'force_remove_custom_app': forceRemoveCustomApp,
      },
    ]);
  }

  // --- v0.2 Official Config Backup & Service Inspection ---

  @override
  Future<List<ServiceStatusDto>> fetchServices() async {
    final raw = await rpcClient.call('service.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ServiceStatusDto.fromJson)
        .toList();
  }

  @override
  Future<ConfigDownloadTicketDto> requestOfficialConfigBackupDownload({
    required String filename,
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
  }) async {
    final raw = await rpcClient.call('core.download', [
      'config.save',
      [
        {
          'secretseed': includeSecretSeed,
          'pool_keys': includePoolKeys,
        },
      ],
      filename,
      true, // buffered: waits for completion and keeps URL valid for 3600s
    ]);
    if (raw is List && raw.length >= 2) {
      return ConfigDownloadTicketDto(
        jobId: (raw[0] as num).toInt(),
        downloadPath: raw[1].toString(),
        filename: filename,
      );
    }
    throw const TrueNasConnectionException(
      'Unexpected response from TrueNAS core.download(config.save).',
    );
  }

  // --- v0.3 Production Ops, Scrub, Virtualization & Security Posture (Read-Only) ---

  @override
  Future<List<ScrubTaskDto>> fetchScrubTasks() async {
    final raw = await rpcClient.call('pool.scrub.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ScrubTaskDto.fromJson)
        .toList();
  }

  @override
  Future<UpsStatusDto?> fetchUpsStatus() async {
    final raw = await rpcClient.call('ups.config');
    if (raw is Map) {
      return UpsStatusDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  @override
  Future<List<ReplicationSummaryDto>> fetchReplications() async {
    final raw = await rpcClient.call('replication.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ReplicationSummaryDto.fromJson)
        .toList();
  }

  @override
  Future<List<CloudSyncSummaryDto>> fetchCloudSyncs() async {
    final raw = await rpcClient.call('cloudsync.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(CloudSyncSummaryDto.fromJson)
        .toList();
  }

  @override
  Future<List<VmSummaryDto>> fetchVms() async {
    final raw = await rpcClient.call('vm.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(VmSummaryDto.fromJson)
        .toList();
  }

  @override
  Future<SecurityPostureDto> fetchSecurityPosture() async {
    Future<bool> fetchTwoFa() async {
      try {
        final raw2fa = await rpcClient.call('auth.twofactor.config');
        if (raw2fa is Map && raw2fa['enabled'] is bool) {
          return raw2fa['enabled'] as bool;
        }
      } catch (_) {}
      return false;
    }

    Future<({bool? passwordAuth, bool? rootLogin})> fetchSshConfig() async {
      try {
        final rawSsh = await rpcClient.call('ssh.config');
        if (rawSsh is Map) {
          final pass =
              rawSsh['passwordauth'] is bool ? rawSsh['passwordauth'] as bool : null;
          final root =
              rawSsh['rootlogin'] is bool ? rawSsh['rootlogin'] as bool : null;
          return (passwordAuth: pass, rootLogin: root);
        }
      } catch (_) {}
      return (passwordAuth: null, rootLogin: null);
    }

    final results = await Future.wait<dynamic>([
      fetchTwoFa(),
      fetchSshConfig(),
    ]);
    final ssh = results[1] as ({bool? passwordAuth, bool? rootLogin});
    return SecurityPostureDto(
      twoFactorGlobalEnabled: results[0] as bool,
      sshPasswordAuthEnabled: ssh.passwordAuth,
      sshRootLoginEnabled: ssh.rootLogin,
    );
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

  @override
  Future<DeepAuditContextDto> fetchDeepAuditContext() async {
    Future<Map<String, dynamic>?> safeMap(String method) async {
      try {
        final res = await rpcClient.call(method);
        if (res is Map) return Map<String, dynamic>.from(res);
      } catch (_) {}
      return null;
    }

    Future<List<Map<String, dynamic>>?> safeList(
      String method, [
      List<dynamic> params = const [],
    ]) async {
      try {
        final res = await rpcClient.call(method, params);
        if (res is List) {
          return res
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(growable: false);
        }
      } catch (_) {}
      return null;
    }

    final results = await Future.wait<dynamic>([
      safeMap('system.general.config'),
      safeList('certificate.query', const [
        <dynamic>[],
        {
          'select': [
            'id',
            'name',
            'common',
            'SAN',
            'san',
            'from',
            'until',
            'issuer',
            'organization',
            'DN',
            'acme',
            'key_type',
            'key_length',
            'expired',
          ],
        },
      ]),
      safeList('alertservice.query'),
      safeList('interface.query'),
      safeList('cronjob.query'),
      safeList('initshutdownscript.query'),
      safeList('sharing.nfs.query'),
    ]);

    final sysGen = results[0] as Map<String, dynamic>?;
    final certs = results[1] as List<Map<String, dynamic>>?;
    final alertSvcs = results[2] as List<Map<String, dynamic>>?;
    final rawIfaces = results[3] as List<Map<String, dynamic>>?;
    final rawCrons = results[4] as List<Map<String, dynamic>>?;
    final rawInit = results[5] as List<Map<String, dynamic>>?;
    final rawNfs = results[6] as List<Map<String, dynamic>>?;

    final uiHttpsRedirect = sysGen?['ui_httpsredirect'] is bool
        ? sysGen!['ui_httpsredirect'] as bool
        : null;
    final uiCertObj = sysGen?['ui_certificate'];
    // TrueNAS 25.10 redacts `ui_certificate` to `"********"` for READONLY_ADMIN.
    final int? uiCertId;
    if (uiCertObj is Map && uiCertObj['id'] is num) {
      uiCertId = (uiCertObj['id'] as num).toInt();
    } else if (uiCertObj is num) {
      uiCertId = uiCertObj.toInt();
    } else {
      uiCertId = null;
    }

    String? activeCertName;
    DateTime? activeCertValidUntil;
    if (certs != null && certs.isNotEmpty) {
      Map<String, dynamic>? matched;
      if (uiCertId != null) {
        for (final c in certs) {
          if ((c['id'] as num?)?.toInt() == uiCertId) {
            matched = c;
            break;
          }
        }
      }
      matched ??= certs.first;
      activeCertName = matched['name']?.toString();
      activeCertValidUntil = _parseTrueNasTimestamp(matched['until']) ??
          _parseTrueNasTimestamp(
            matched['parsed'] is Map
                ? (matched['parsed'] as Map)['not_valid_after']
                : null,
          );
    }

    final enabledAlerts = <String>[];
    if (alertSvcs != null) {
      for (final svc in alertSvcs) {
        if (svc['enabled'] == true) {
          final label = svc['name']?.toString().trim();
          final attrs = svc['attributes'] is Map ? svc['attributes'] as Map : null;
          final type = (attrs?['type'] ?? svc['type'])?.toString().trim();
          enabledAlerts.add(
            (label != null && label.isNotEmpty)
                ? label
                : (type ?? 'Alert #${svc['id'] ?? ''}'),
          );
        }
      }
    }

    final interfaces = <NetworkInterfaceAuditDto>[];
    if (rawIfaces != null) {
      for (final row in rawIfaces) {
        final name = row['name']?.toString() ?? row['id']?.toString() ?? '';
        if (name.isEmpty) continue;
        final state = row['state'] is Map
            ? Map<String, dynamic>.from(row['state'] as Map)
            : const <String, dynamic>{};
        final linkStr = state['link_state']?.toString().toUpperCase() ?? '';
        final linkUp = linkStr.contains('UP');
        final media = state['active_media_subtype']?.toString() ??
            state['active_media_type']?.toString() ??
            '';
        final rawAliases = state['aliases'] is List
            ? state['aliases'] as List
            : (row['aliases'] is List ? row['aliases'] as List : const []);
        final addrs = <String>[];
        for (final a in rawAliases.whereType<Map<dynamic, dynamic>>()) {
          final t = a['type']?.toString().toUpperCase() ?? '';
          final ip = a['address']?.toString() ?? '';
          if (ip.isNotEmpty && (t == 'INET' || t == 'INET6')) {
            final mask = a['netmask'];
            addrs.add(mask != null ? '$ip/$mask' : ip);
          }
        }
        interfaces.add(
          NetworkInterfaceAuditDto(
            name: name,
            type: row['type']?.toString() ?? 'PHYSICAL',
            linkUp: linkUp,
            mediaSubtype: media,
            mtu: (row['mtu'] as num?)?.toInt() ?? 1500,
            addresses: addrs,
          ),
        );
      }
    }

    final cronJobs = <CronJobAuditDto>[];
    if (rawCrons != null) {
      for (final c in rawCrons) {
        final sched = c['schedule'] is Map ? c['schedule'] as Map : const {};
        final schedLabel = [
          sched['minute'] ?? '*',
          sched['hour'] ?? '*',
          sched['dom'] ?? '*',
          sched['month'] ?? '*',
          sched['dow'] ?? '*',
        ].join(' ');
        cronJobs.add(
          CronJobAuditDto(
            id: (c['id'] as num?)?.toInt() ?? 0,
            description: c['description']?.toString().trim() ?? '',
            command: c['command']?.toString().trim() ?? '',
            user: c['user']?.toString() ?? 'root',
            enabled: c['enabled'] as bool? ?? true,
            scheduleLabel: schedLabel,
          ),
        );
      }
    }

    final initScripts = <InitScriptAuditDto>[];
    if (rawInit != null) {
      for (final s in rawInit) {
        final type = s['type']?.toString() ?? 'COMMAND';
        final target = type.toUpperCase() == 'SCRIPT'
            ? (s['script']?.toString() ?? '')
            : (s['command']?.toString() ?? '');
        initScripts.add(
          InitScriptAuditDto(
            id: (s['id'] as num?)?.toInt() ?? 0,
            when: s['when']?.toString() ?? 'POSTINIT',
            type: type,
            target: target.trim(),
            enabled: s['enabled'] as bool? ?? true,
            comment: s['comment']?.toString().trim() ?? '',
          ),
        );
      }
    }

    final nfsShares = <NfsShareAuditDto>[];
    if (rawNfs != null) {
      for (final n in rawNfs) {
        final path = n['path']?.toString() ?? '';
        if (path.isEmpty) continue;
        nfsShares.add(
          NfsShareAuditDto(
            id: (n['id'] as num?)?.toInt() ?? 0,
            path: path,
            enabled: n['enabled'] as bool? ?? true,
            networks: n['networks'] is List
                ? (n['networks'] as List).map((e) => e.toString()).toList()
                : const [],
            hosts: n['hosts'] is List
                ? (n['hosts'] as List).map((e) => e.toString()).toList()
                : const [],
            comment: n['comment']?.toString().trim() ?? '',
          ),
        );
      }
    }

    return DeepAuditContextDto(
      uiHttpsRedirect: uiHttpsRedirect,
      activeCertName: activeCertName,
      activeCertValidUntil: activeCertValidUntil,
      enabledAlertServiceNames: enabledAlerts,
      alertServicesQueried: alertSvcs != null,
      interfaces: interfaces,
      cronJobs: cronJobs,
      initScripts: initScripts,
      nfsShares: nfsShares,
      fetchedAt: DateTime.now(),
    );
  }

  // --- v0.5 Real-Time System Pulse ---

  @override
  Future<SystemMetricsPulseDto?> fetchSystemPulse({
    SystemInfoDto? systemInfo,
    bool incremental = false,
  }) async {
    try {
      if (_cachedGraphUnits == null || _cachedPhysicalIfaces == null) {
        final units = <String, String>{};
        final ifaces = <String>[];
        try {
          final rawGraphs = await rpcClient.call('reporting.graphs');
          final parsed = parseReportingGraphsMetadata(rawGraphs);
          units.addAll(parsed.units);
          ifaces.addAll(parsed.physicalIfaces);
        } catch (_) {}
        _cachedGraphUnits = units;
        _cachedPhysicalIfaces = ifaces;
      }

      final ifacesToQuery = (_cachedPhysicalIfaces ?? const <String>[])
          .take(6)
          .toList(growable: false);
      final requestedGraphs = <Map<String, dynamic>>[
        {'name': 'cpu'},
        {'name': 'memory'},
        {'name': 'arcsize'},
        for (final iface in ifacesToQuery)
          {'name': 'interface', 'identifier': iface},
      ];

      final now = DateTime.now();
      final useIncrementalWindow = incremental &&
          _cachedPulseBaseline != null &&
          _lastFullPulseAt != null &&
          now.difference(_lastFullPulseAt!) < const Duration(minutes: 30);

      Map<String, dynamic> queryOpts;
      if (useIncrementalWindow) {
        final nowSec = now.millisecondsSinceEpoch ~/ 1000;
        queryOpts = {
          'start': nowSec - 120,
          'end': nowSec,
          'aggregate': false,
        };
      } else {
        queryOpts = const {'unit': 'HOUR', 'page': 1, 'aggregate': false};
      }

      dynamic raw = await rpcClient.call('reporting.get_data', [
        requestedGraphs,
        queryOpts,
      ]);

      if (raw is List) {
        final parsed = SystemMetricsPulseDto.fromReportingData(
          raw,
          loadAvg: systemInfo?.loadAvg ?? const [],
          physMemBytes: systemInfo?.physMemBytes ?? 0,
          graphUnits: _cachedGraphUnits ?? const {},
        );
        if (useIncrementalWindow && parsed.hasLiveCharts) {
          final merged = _cachedPulseBaseline!.mergeIncremental(parsed);
          _cachedPulseBaseline = merged;
          return merged;
        }
        if (useIncrementalWindow && !parsed.hasLiveCharts) {
          // Fallback to standard 1-hour query if a server's clock drifted outside [now-120, now].
          raw = await rpcClient.call('reporting.get_data', [
            requestedGraphs,
            const {'unit': 'HOUR', 'page': 1, 'aggregate': false},
          ]);
          if (raw is List) {
            final full = SystemMetricsPulseDto.fromReportingData(
              raw,
              loadAvg: systemInfo?.loadAvg ?? const [],
              physMemBytes: systemInfo?.physMemBytes ?? 0,
              graphUnits: _cachedGraphUnits ?? const {},
            );
            _cachedPulseBaseline = full;
            _lastFullPulseAt = now;
            return full;
          }
        }
        _cachedPulseBaseline = parsed;
        _lastFullPulseAt = now;
        return parsed;
      }
    } catch (_) {
      // Graceful fallback to loadAvg-only pulse if reporting is unavailable.
    }
    if (systemInfo == null) return null;
    return SystemMetricsPulseDto(
      loadAvg: systemInfo.loadAvg,
      memTotalBytes: systemInfo.physMemBytes,
    );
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

  @override
  Future<List<FileEntryDto>> listDirectory(
    String path, {
    int limit = 250,
  }) async {
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'filesystem.listdir',
        error: const JsonRpcError(
          code: -32602,
          message: 'Directory browsing is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final raw = await rpcClient.call('filesystem.listdir', [
      normalized,
      const <dynamic>[],
      {'limit': limit},
    ]);
    if (raw is! List) return const [];
    final entries = raw
        .whereType<Map<String, dynamic>>()
        .map(FileEntryDto.fromJson)
        .where((e) => e.name.isNotEmpty)
        .toList();
    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  @override
  Stream<TrueNasJobProgress> startPoolScrub(int poolId) {
    return rpcClient.callJob('pool.scrub', [poolId, 'START']);
  }

  @override
  Future<void> rebootSystem({String reason = 'PoolDeck admin reboot'}) async {
    await rpcClient.call('system.reboot', [reason]);
  }

  @override
  Future<void> shutdownSystem({
    String reason = 'PoolDeck admin shutdown',
  }) async {
    await rpcClient.call('system.shutdown', [reason]);
  }

  // --- v0.6 Official Catalog, Container Logs & File Operations ---

  @override
  Future<List<String>> fetchAppCategories() async {
    final raw = await rpcClient.call('app.categories');
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
  }

  @override
  Future<List<CatalogAppSummaryDto>> fetchCatalogApps() async {
    final raw = await rpcClient.call(
      'app.available',
      const <dynamic>[],
      const Duration(seconds: 40),
    );
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => CatalogAppSummaryDto.fromJson(Map<String, dynamic>.from(m)))
        .where((a) => a.name.isNotEmpty)
        .toList();
  }

  @override
  Future<CatalogAppDetailsDto> fetchCatalogAppDetails({
    required String appName,
    String train = 'stable',
  }) async {
    final raw = await rpcClient.call(
      'catalog.get_app_details',
      [
        appName,
        {'train': train},
      ],
      const Duration(seconds: 30),
    );
    if (raw is Map) {
      return CatalogAppDetailsDto.fromJson(Map<String, dynamic>.from(raw));
    }
    throw TrueNasConnectionException(
      'Unexpected response from catalog.get_app_details($appName).',
    );
  }

  @override
  Stream<TrueNasJobProgress> syncCatalog() {
    return rpcClient.callJob('catalog.sync');
  }

  @override
  Future<Map<String, dynamic>> fetchAppGpuChoices() async {
    try {
      final raw = await rpcClient.call('app.gpu_choices');
      if (raw is Map) return Map<String, dynamic>.from(raw);
    } catch (_) {}
    return const {};
  }

  @override
  Stream<TrueNasJobProgress> createCatalogApp({
    required String appName,
    required String catalogApp,
    String train = 'stable',
    String version = 'latest',
    required Map<String, dynamic> values,
  }) {
    return rpcClient.callJob('app.create', [
      {
        'app_name': appName,
        'catalog_app': catalogApp,
        'train': train,
        'version': version,
        'custom_app': false,
        'values': values,
      },
    ]);
  }

  @override
  Future<AppUpgradeSummaryDto?> fetchAppUpgradeSummary(
    String appName, {
    String appVersion = 'latest',
  }) async {
    try {
      final raw = await rpcClient.call('app.upgrade_summary', [
        appName,
        {'app_version': appVersion},
      ]);
      if (raw is Map) {
        return AppUpgradeSummaryDto.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (_) {}
    return null;
  }

  @override
  Stream<TrueNasJobProgress> upgradeAppsBulk(List<String> appNames) {
    final clean = appNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (clean.isEmpty) {
      throw ArgumentError('At least one app name is required for bulk upgrade.');
    }
    return rpcClient.callJob('app.upgrade_bulk', [
      [
        for (final name in clean)
          {
            'app_name': name,
            'options': const {
              'app_version': 'latest',
              'values': <String, dynamic>{},
              'snapshot_hostpaths': false,
            },
          },
      ],
    ]);
  }

  @override
  Future<List<String>> fetchAppRollbackVersions(String appName) async {
    try {
      final raw = await rpcClient.call('app.rollback_versions', [appName]);
      if (raw is List) {
        return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
      }
    } catch (_) {}
    return const [];
  }

  @override
  Stream<TrueNasJobProgress> rollbackApp({
    required String appName,
    required String appVersion,
    bool rollbackSnapshot = true,
  }) {
    return rpcClient.callJob('app.rollback', [
      appName,
      {
        'app_version': appVersion,
        'rollback_snapshot': rollbackSnapshot,
      },
    ]);
  }

  @override
  Stream<TrueNasJobProgress> convertAppToCustom(String appName) {
    return rpcClient.callJob('app.convert_to_custom', [appName]);
  }

  @override
  Future<Map<String, dynamic>> fetchAppConfig(String appName) async {
    final raw = await rpcClient.call('app.config', [appName]);
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return const <String, dynamic>{};
  }

  @override
  Stream<TrueNasJobProgress> updateAppConfig({
    required String appName,
    required Map<String, dynamic> payload,
  }) {
    return rpcClient.callJob('app.update', [appName, payload]);
  }

  @override
  Future<List<OutdatedAppImageDto>> fetchOutdatedAppImages(
    String appName,
  ) async {
    try {
      final raw = await rpcClient.call('app.outdated_docker_images', [appName]);
      if (raw is Map) {
        final out = <OutdatedAppImageDto>[];
        for (final entry in raw.entries) {
          final v = entry.value;
          if (v is bool && v) {
            out.add(OutdatedAppImageDto(imageName: entry.key.toString()));
          } else if (v is Map && (v['update_available'] == true || v['outdated'] == true)) {
            out.add(
              OutdatedAppImageDto(
                imageName: entry.key.toString(),
                currentTag: v['tag']?.toString() ?? '',
              ),
            );
          }
        }
        return out;
      }
      if (raw is List) {
        return raw
            .map((e) => OutdatedAppImageDto(imageName: e.toString()))
            .where((o) => o.imageName.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  @override
  Stream<TrueNasJobProgress> pullAppImages(
    String appName, {
    bool redeploy = true,
  }) {
    return rpcClient.callJob('app.pull_images', [
      appName,
      {'redeploy': redeploy},
    ]);
  }

  @override
  Future<List<ContainerInfoDto>> fetchAppContainers(String appName) async {
    final raw = await rpcClient.call('app.container_ids', [appName]);
    if (raw is Map) {
      final out = <ContainerInfoDto>[];
      for (final entry in raw.entries) {
        String id = entry.key.toString().trim();
        String serviceName = id;
        String state = 'running';
        if (entry.value is Map) {
          final m = entry.value as Map;
          if (m['id'] != null && m['id'].toString().trim().isNotEmpty) {
            id = m['id'].toString().trim();
          }
          if (m['service_name'] != null &&
              m['service_name'].toString().trim().isNotEmpty) {
            serviceName = m['service_name'].toString().trim();
          }
          if (m['state'] != null && m['state'].toString().trim().isNotEmpty) {
            state = m['state'].toString().trim();
          }
        }
        if (id.isNotEmpty) {
          out.add(
            ContainerInfoDto(id: id, serviceName: serviceName, state: state),
          );
        }
      }
      return out;
    }
    return parseAppContainerIds(raw)
        .map((id) => ContainerInfoDto(id: id, serviceName: id))
        .toList();
  }

  @override
  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  }) {
    final payload = jsonEncode({
      'app_name': appName,
      'container_id': containerId,
      'tail_lines': tailLines,
    });
    final eventName = 'app.container_log_follow:$payload';
    return rpcClient.subscribe(eventName).map((event) {
      final fields = event['fields'] is Map
          ? Map<String, dynamic>.from(event['fields'] as Map)
          : event;
      final data = fields['data']?.toString() ??
          fields['msg']?.toString() ??
          event['data']?.toString() ??
          '';
      DateTime? ts;
      final rawTs = fields['timestamp'];
      if (rawTs is String && rawTs.isNotEmpty) {
        ts = DateTime.tryParse(rawTs);
      }
      return ContainerLogLineDto(
        data: data,
        timestamp: ts,
        containerId: containerId,
      );
    });
  }

  @override
  Future<FileStatDto> statPath(String path) async {
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'filesystem.stat',
        error: const JsonRpcError(
          code: -32602,
          message: 'File inspection is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final raw = await rpcClient.call('filesystem.stat', [normalized]);
    if (raw is Map) {
      return FileStatDto.fromJson(Map<String, dynamic>.from(raw));
    }
    throw TrueNasConnectionException(
      'Unexpected response from filesystem.stat($normalized).',
    );
  }

  @override
  Future<void> mkdirPath(String path) async {
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'filesystem.mkdir',
        error: const JsonRpcError(
          code: -32602,
          message: 'Directory creation is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    // Real TrueNAS 25.10 ZFS NFSv4 RESTRICTED datasets reject `os.chmod` with
    // EPERM unless `raise_chmod_error: false` is explicitly passed!
    await rpcClient.call('filesystem.mkdir', [
      {
        'path': normalized,
        'options': {'raise_chmod_error': false},
      },
    ]);
  }

  @override
  Future<ConfigDownloadTicketDto> requestFileDownload({
    required String path,
    required String filename,
  }) async {
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'core.download',
        error: const JsonRpcError(
          code: -32602,
          message: 'File downloads are restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final raw = await rpcClient.call('core.download', [
      'filesystem.get',
      [normalized],
      filename,
      false,
    ]);
    if (raw is List && raw.length >= 2) {
      return ConfigDownloadTicketDto(
        jobId: (raw[0] as num).toInt(),
        downloadPath: raw[1].toString(),
        filename: filename,
      );
    }
    throw const TrueNasConnectionException(
      'Unexpected response from TrueNAS core.download(filesystem.get).',
    );
  }
}
