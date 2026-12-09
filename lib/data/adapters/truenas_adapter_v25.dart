import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'dart:convert';

import 'package:pooldeck/data/adapters/truenas_adapter.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';

/// Adapter for TrueNAS 25.04 (Fangtooth) and 25.10 (Goldeye).
class TrueNasAdapterV25 implements TrueNasAdapter {
  TrueNasAdapterV25({
    required this.rpcClient,
    required TrueNasVersion version,
    String adapterName = 'TrueNAS 25.x JSON-RPC Adapter',
  }) : _capabilities = ServerCapabilities(
          version: version,
          adapterName: adapterName,
        );

  final TrueNasRpcClient rpcClient;
  final ServerCapabilities _capabilities;

  /// Session-scoped cache of `reporting.graphs` metadata (`vertical_label` and
  /// physical NIC identifiers) so 60s refreshes avoid repeating an extra RTT.
  Map<String, String>? _cachedGraphUnits;
  List<String>? _cachedPhysicalIfaces;

  @override
  ServerCapabilities get capabilities => _capabilities;

  @override
  Future<AuthUserDto> authenticateWithApiKey(
    String apiKey, {
    String? username,
  }) async {
    bool ok = false;
    // Unified 25.04+/26.x API key login:
    // - If an explicit username was supplied, try `auth.login_ex(API_KEY_PLAIN)`
    //   first (required on TrueNAS 26.x).
    // - If `login_ex` returns false or errors (for example, a non-truenas_admin
    //   least-privilege account like `audit_ro` whose key does not belong to a
    //   previously cached default username), ALWAYS fall back once to
    //   user-agnostic `auth.login_with_api_key` before rejecting!
    if (username != null && username.isNotEmpty) {
      try {
        final exResult = await rpcClient.call('auth.login_ex', [
          {
            'mechanism': 'API_KEY_PLAIN',
            'username': username,
            'api_key': apiKey,
          },
        ]);
        ok = _isLoginExSuccess(exResult);
        if (ok) {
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
  }) async {
    bool ok = false;
    try {
      final exResult = await rpcClient.call('auth.login_ex', [
        {
          'mechanism': 'PASSWORD_PLAIN',
          'username': username,
          'password': password,
        },
      ]);
      if (_isOtpRequired(exResult)) {
        final code = otpToken?.trim() ?? '';
        if (code.isEmpty) {
          throw TwoFactorRequiredException(username: username);
        }
        final contResult = await rpcClient.call('auth.login_ex_continue', [
          {
            'mechanism': 'OTP_TOKEN',
            'otp_token': code,
          },
        ]);
        ok = _isLoginExSuccess(contResult);
        if (!ok) {
          throw const TrueNasAuthException(
            'Invalid two-factor authentication (2FA) code.',
          );
        }
      } else {
        ok = _isLoginExSuccess(exResult);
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
  }) async {
    final user = await authenticateWithPasswordSessionOnly(
      username: username,
      password: password,
      otpToken: otpToken,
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
  Future<List<DatasetDto>> fetchDatasets() async {
    final raw = await rpcClient.call('pool.dataset.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(DatasetDto.fromJson)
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
    return DatasetDto.fromJson(Map<String, dynamic>.from(raw as Map));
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

    Future<bool?> fetchSshPass() async {
      try {
        final rawSsh = await rpcClient.call('ssh.config');
        if (rawSsh is Map && rawSsh['passwordauth'] is bool) {
          return rawSsh['passwordauth'] as bool;
        }
      } catch (_) {}
      return null;
    }

    final results = await Future.wait<dynamic>([
      fetchTwoFa(),
      fetchSshPass(),
    ]);
    return SecurityPostureDto(
      twoFactorGlobalEnabled: results[0] as bool,
      sshPasswordAuthEnabled: results[1] as bool?,
    );
  }

  // --- v0.5 Real-Time System Pulse ---

  @override
  Future<SystemMetricsPulseDto?> fetchSystemPulse({
    SystemInfoDto? systemInfo,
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

      final raw = await rpcClient.call('reporting.get_data', [
        requestedGraphs,
        {'unit': 'HOUR', 'page': 1, 'aggregate': false},
      ]);
      if (raw is List) {
        return SystemMetricsPulseDto.fromReportingData(
          raw,
          loadAvg: systemInfo?.loadAvg ?? const [],
          physMemBytes: systemInfo?.physMemBytes ?? 0,
          graphUnits: _cachedGraphUnits ?? const {},
        );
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
    if (!normalized.startsWith('/mnt/') || normalized.contains('..')) {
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
    if (!normalized.startsWith('/mnt/') || normalized.contains('..')) {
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
    if (!normalized.startsWith('/mnt/') || normalized.contains('..')) {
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
    if (!normalized.startsWith('/mnt/') || normalized.contains('..')) {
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
