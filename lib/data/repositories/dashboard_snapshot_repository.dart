import 'dart:developer' as developer;

import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/repositories/deep_audit_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';

/// Repository owning dashboard snapshot aggregation, system info, alerts,
/// official TrueNAS update checks/runs, and real-time System Pulse telemetry.
class DashboardSnapshotRepository {
  DashboardSnapshotRepository({
    required this.sessionRepository,
    required this.storageRepository,
    required this.appsRepository,
    this.guardrailEvaluator = const GuardrailEvaluator(),
    this.shareSpaceUseCase = const ShareSpaceUseCase(),
  }) : deepAudit = DeepAuditRepository(sessionRepository: sessionRepository);

  final SessionRepository sessionRepository;
  final StorageAndSpacesRepository storageRepository;
  final AppsAndCatalogRepository appsRepository;
  final GuardrailEvaluator guardrailEvaluator;
  final ShareSpaceUseCase shareSpaceUseCase;
  final DeepAuditRepository deepAudit;

  TrueNasRpcClient get _rpc => sessionRepository.rpcClient;

  UpdateAvailabilityDto? _cachedOfficialUpdate;
  DateTime? _cachedOfficialUpdateAt;
  String? _cachedOfficialUpdateServerId;

  int? _pulseCacheSessionId;
  Map<String, String>? _cachedGraphUnits;
  List<String>? _cachedPhysicalIfaces;
  SystemMetricsPulseDto? _cachedPulseBaseline;
  DateTime? _lastFullPulseAt;

  void _ensurePulseCacheForCurrentSession() {
    final activeId = sessionRepository.activeSessionId;
    if (activeId != _pulseCacheSessionId) {
      _pulseCacheSessionId = activeId;
      _cachedGraphUnits = null;
      _cachedPhysicalIfaces = null;
      _cachedPulseBaseline = null;
      _lastFullPulseAt = null;
    }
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

  // --- Core System Info, Alerts & Updates ---

  Future<SystemInfoDto> fetchSystemInfo() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('system.info');
    return SystemInfoDto.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  Future<List<AlertDto>> fetchAlerts() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('alert.list');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(AlertDto.fromJson)
        .toList();
  }

  Future<void> dismissAlert(String uuid) async {
    if (sessionRepository.client == null) return;
    await _rpc.call('alert.dismiss', [uuid]);
  }

  Future<void> dismissAllAlerts(Iterable<String> uuids) async {
    for (final uuid in uuids) {
      await dismissAlert(uuid);
    }
  }

  Stream<Map<String, dynamic>> subscribeAlerts() =>
      _rpc.subscribe('alert.list');

  Future<UpdateAvailabilityDto?> checkOfficialUpdate() async {
    if (sessionRepository.client == null) return null;
    try {
      final raw = await _rpc.call('update.available_versions');
      if (raw is List) {
        return UpdateAvailabilityDto.fromAvailableVersions(raw);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<UpdateAvailabilityDto?> fetchOfficialUpdateCached({
    bool forceRefresh = false,
    Duration ttl = const Duration(hours: 1),
  }) async {
    final profile = sessionRepository.activeProfile;
    if (sessionRepository.client == null || profile == null) return null;

    if (!forceRefresh &&
        _cachedOfficialUpdateServerId == profile.id &&
        _cachedOfficialUpdateAt != null &&
        DateTime.now().difference(_cachedOfficialUpdateAt!) < ttl) {
      return _cachedOfficialUpdate;
    }

    final result = await checkOfficialUpdate();
    _cachedOfficialUpdate = result;
    _cachedOfficialUpdateAt = DateTime.now();
    _cachedOfficialUpdateServerId = profile.id;
    return result;
  }

  ExecutionPlan buildOfficialUpdatePlan(
    UpdateAvailabilityDto update, {
    bool reboot = false,
  }) {
    final newVersion = update.newVersion ?? 'Latest';
    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpdateTitle,
        {'p0': newVersion},
      ),
      summaryMessage: const LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpdateSummary,
      ),
      steps: [
        ExecutionStep(
          plainTitleMessage: const LocalizedMessage(
            UseCasePlanL10nKey.ucPlanUpdateStep,
          ),
          rpcMethod: 'update.run',
          rpcParamsPreview: [
            {'reboot': reboot},
          ],
          isDestructive: false,
        ),
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanUpdateWarn),
      ],
    );
  }

  Stream<TrueNasJobProgress> runOfficialUpdate({bool reboot = false}) {
    sessionRepository.requireClient();
    return _rpc.callJob('update.run', [
      {'reboot': reboot},
    ]);
  }

  // --- Services, Tasks & Posture ---

  Future<List<ServiceStatusDto>> fetchServices() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('service.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ServiceStatusDto.fromJson)
        .toList();
  }

  Future<List<ScrubTaskDto>> fetchScrubTasks() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('pool.scrub.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ScrubTaskDto.fromJson)
        .toList();
  }

  Future<UpsStatusDto?> fetchUpsStatus() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('ups.config');
    if (raw is Map) {
      return UpsStatusDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<List<ReplicationSummaryDto>> fetchReplications() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('replication.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ReplicationSummaryDto.fromJson)
        .toList();
  }

  Future<List<CloudSyncSummaryDto>> fetchCloudSyncs() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('cloudsync.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(CloudSyncSummaryDto.fromJson)
        .toList();
  }

  Future<List<VmSummaryDto>> fetchVms() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('vm.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(VmSummaryDto.fromJson)
        .toList();
  }

  Future<SecurityPostureDto> fetchSecurityPosture() async {
    sessionRepository.requireClient();
    Future<bool> fetchTwoFa() async {
      try {
        final raw2fa = await _rpc.call('auth.twofactor.config');
        if (raw2fa is Map && raw2fa['enabled'] is bool) {
          return raw2fa['enabled'] as bool;
        }
      } catch (e) {
        developer.log('auth.twofactor.config unavailable.', name: 'pooldeck.snapshot_repo', error: e);
      }
      return false;
    }

    Future<({bool? passwordAuth, bool? rootLogin})> fetchSshConfig() async {
      try {
        final rawSsh = await _rpc.call('ssh.config');
        if (rawSsh is Map) {
          return (
            passwordAuth: rawSsh['passwordauth'] is bool
                ? rawSsh['passwordauth'] as bool
                : null,
            rootLogin: rawSsh['rootlogin'] is bool
                ? rawSsh['rootlogin'] as bool
                : null,
          );
        }
      } catch (e) {
        developer.log('ssh.config unavailable.', name: 'pooldeck.snapshot_repo', error: e);
      }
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

  Future<DeepAuditContextDto> fetchDeepAuditContext() =>
      deepAudit.fetchDeepAuditContext();

  // --- Jobs & Host Power ---

  Future<List<Map<String, dynamic>>> fetchRecentJobs({int limit = 25}) async {
    if (!sessionRepository.isConnected) return const [];
    final raw = await _rpc.call(
      'core.get_jobs',
      [
        const <dynamic>[],
        <String, dynamic>{
          'order_by': const <String>['-id'],
          'limit': limit,
        },
      ],
    );
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList(growable: false);
  }

  Future<void> abortJob(int jobId) async {
    if (!sessionRepository.isConnected || sessionRepository.isReadOnlySession) {
      throw const TrueNasConnectionException(
        'Cannot abort jobs in Read-Only or disconnected state.',
      );
    }
    await _rpc.call('core.job_abort', [jobId]);
  }

  ExecutionPlan buildRebootSystemPlan(String hostname) {
    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRebootTitle,
        {'p0': hostname},
      ),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRebootSummary,
        {'p0': hostname},
      ),
      steps: const [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanRebootStep,
          ),
          rpcMethod: 'system.reboot',
          rpcParamsPreview: ['PoolDeck admin reboot'],
          isDestructive: true,
        ),
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanRebootWarn),
      ],
    );
  }

  Future<void> rebootSystem({String reason = 'PoolDeck admin reboot'}) async {
    sessionRepository.requireClient();
    await TrueNasJobRunner(_rpc).awaitShortJob(
      'system.reboot',
      [reason],
      const Duration(seconds: 8),
      const Duration(milliseconds: 400),
      true,
    );
  }

  ExecutionPlan buildShutdownSystemPlan(String hostname) {
    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanShutdownTitle,
        {'p0': hostname},
      ),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanShutdownSummary,
        {'p0': hostname},
      ),
      steps: const [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanShutdownStep,
          ),
          rpcMethod: 'system.shutdown',
          rpcParamsPreview: ['PoolDeck admin shutdown'],
          isDestructive: true,
        ),
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanShutdownWarn),
      ],
    );
  }

  Future<void> shutdownSystem({
    String reason = 'PoolDeck admin shutdown',
  }) async {
    sessionRepository.requireClient();
    await TrueNasJobRunner(_rpc).awaitShortJob(
      'system.shutdown',
      [reason],
      const Duration(seconds: 8),
      const Duration(milliseconds: 400),
      true,
    );
  }

  // --- Real-Time System Pulse ---

  Future<SystemMetricsPulseDto?> fetchSystemPulse({
    SystemInfoDto? systemInfo,
    bool incremental = false,
  }) async {
    if (sessionRepository.client == null) return null;
    _ensurePulseCacheForCurrentSession();
    try {
      if (_cachedGraphUnits == null || _cachedPhysicalIfaces == null) {
        final units = <String, String>{};
        final ifaces = <String>[];
        try {
          final rawGraphs = await _rpc.call('reporting.graphs');
          final parsed = parseReportingGraphsMetadata(rawGraphs);
          units.addAll(parsed.units);
          ifaces.addAll(parsed.physicalIfaces);
        } catch (e) {
          developer.log('reporting.graphs unavailable.', name: 'pooldeck.snapshot_repo', error: e);
        }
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

      final Map<String, dynamic> queryOpts = useIncrementalWindow
          ? {
              'start': (now.millisecondsSinceEpoch ~/ 1000) - 120,
              'end': now.millisecondsSinceEpoch ~/ 1000,
              'aggregate': false,
            }
          : const {'unit': 'HOUR', 'page': 1, 'aggregate': false};

      dynamic raw = await _rpc.call('reporting.get_data', [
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
          raw = await _rpc.call('reporting.get_data', [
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
    } catch (e) {
      developer.log('reporting.get_data unavailable; falling back to loadAvg.', name: 'pooldeck.snapshot_repo', error: e);
    }
    if (systemInfo == null) return null;
    return SystemMetricsPulseDto(
      loadAvg: systemInfo.loadAvg,
      memTotalBytes: systemInfo.physMemBytes,
    );
  }

  Future<SystemMetricsPulseDto?> fetchLiveSystemPulse({
    SystemInfoDto? fallbackSystemInfo,
    bool incremental = true,
  }) async {
    if (sessionRepository.client == null || !_rpc.isConnected) return null;
    final rawPulse = await fetchSystemPulse(incremental: incremental);
    if (rawPulse == null) return null;
    return fallbackSystemInfo != null
        ? rawPulse.withSystemInfo(fallbackSystemInfo)
        : rawPulse;
  }

  // --- Single-Source-of-Truth Dashboard Snapshot ---

  Future<DashboardSnapshot> fetchDashboardSnapshot({
    bool includeOfficialUpdate = false,
  }) async {
    final activeClient = sessionRepository.client;
    final profile = sessionRepository.activeProfile;
    final endpoint = sessionRepository.activeEndpoint;
    final sessionId = sessionRepository.activeSessionId;
    if (activeClient == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException(
        'Not connected to a TrueNAS server.',
      );
    }

    final results = await Future.wait<dynamic>([
      fetchSystemInfo(),
      storageRepository.fetchPools(),
      storageRepository.fetchDisks(),
      storageRepository.fetchDatasets(),
      storageRepository.fetchSmbShares(),
      fetchAlerts(),
      includeOfficialUpdate
          ? fetchOfficialUpdateCached()
          : Future<UpdateAvailabilityDto?>.value(
              _cachedOfficialUpdateServerId == profile.id
                  ? _cachedOfficialUpdate
                  : null,
            ),
      storageRepository
          .fetchLocalUsers()
          .catchError((_) => const <NasUserDto>[]),
      appsRepository
          .fetchDockerStatus()
          .then<DockerStatusDto?>((v) => v)
          .catchError((_) => null),
      appsRepository
          .fetchInstalledApps()
          .catchError((_) => const <InstalledAppDto>[]),
      appsRepository.fetchUsedAppPorts().catchError((_) => const <int>{}),
      fetchServices().catchError((_) => const <ServiceStatusDto>[]),
      storageRepository.timeMachine
          .fetchSnapshotTasks()
          .catchError((_) => const <SnapshotTaskDto>[]),
      fetchScrubTasks().catchError((_) => const <ScrubTaskDto>[]),
      fetchUpsStatus()
          .then<UpsStatusDto?>((v) => v)
          .catchError((_) => null),
      fetchReplications().catchError((_) => const <ReplicationSummaryDto>[]),
      fetchCloudSyncs().catchError((_) => const <CloudSyncSummaryDto>[]),
      fetchVms().catchError((_) => const <VmSummaryDto>[]),
      fetchSecurityPosture()
          .then<SecurityPostureDto?>((v) => v)
          .catchError((_) => null),
      fetchSystemPulse()
          .then<SystemMetricsPulseDto?>((v) => v)
          .catchError((_) => null),
    ]);

    final systemInfo = results[0] as SystemInfoDto;
    final rawPulse = results[19] as SystemMetricsPulseDto?;
    final systemPulse = rawPulse != null
        ? rawPulse.withSystemInfo(systemInfo)
        : SystemMetricsPulseDto(
            loadAvg: systemInfo.loadAvg,
            memTotalBytes: systemInfo.physMemBytes,
          );

    return _assembleDashboardSnapshot(
      results: results,
      systemInfo: systemInfo,
      systemPulse: systemPulse,
      profile: profile,
      endpoint: endpoint,
      sessionId: sessionId,
      adapterName: activeClient.capabilities.adapterName,
    );
  }

  Future<DashboardSnapshot> _assembleDashboardSnapshot({
    required List<dynamic> results,
    required SystemInfoDto systemInfo,
    required SystemMetricsPulseDto systemPulse,
    required NasServerProfile profile,
    required ResolvedEndpoint endpoint,
    required int? sessionId,
    required String adapterName,
  }) async {
    final rawPools = results[1] as List<PoolDto>;
    final rawDatasets = results[3] as List<DatasetDto>;
    final smbShares = results[4] as List<SmbShareDto>;
    final localUsers = results[7] as List<NasUserDto>;

    final rootDatasetByPool = <String, DatasetDto>{
      for (final ds in rawDatasets)
        if (!ds.name.contains('/')) ds.name: ds,
    };
    final poolSummaries = rawPools
        .map(
          (pool) => PoolSummary(
            dto: pool,
            rootDataset: rootDatasetByPool[pool.name],
            guardrail: guardrailEvaluator.evaluatePool(
              pool: pool,
              baseWebUiUri: endpoint.nativeWebUiUri,
            ),
          ),
        )
        .toList();

    final partitioned = await _buildDatasetAndZvolSummaries(
      rawDatasets: rawDatasets,
      rootDatasetByPool: rootDatasetByPool,
      smbShares: smbShares,
      localUsers: localUsers,
      endpoint: endpoint,
    );
    storageRepository.updateDatasetSummariesCache(
      sessionId,
      partitioned.datasets,
    );

    return DashboardSnapshot(
      serverProfile: sessionRepository.activeProfile ?? profile,
      endpoint: sessionRepository.activeEndpoint ?? endpoint,
      systemInfo: systemInfo,
      adapterName: adapterName,
      pools: poolSummaries,
      disks: results[2] as List<DiskDto>,
      datasets: partitioned.datasets,
      alerts: results[5] as List<AlertDto>,
      localUsers: localUsers,
      officialUpdate: results[6] as UpdateAvailabilityDto?,
      dockerStatus: results[8] as DockerStatusDto?,
      installedApps: results[9] as List<InstalledAppDto>,
      usedAppPorts: results[10] as Set<int>,
      services: results[11] as List<ServiceStatusDto>,
      snapshotTasks: results[12] as List<SnapshotTaskDto>,
      zvols: partitioned.zvols,
      allSmbShares: smbShares,
      scrubTasks: results[13] as List<ScrubTaskDto>,
      upsStatus: results[14] as UpsStatusDto?,
      replications: results[15] as List<ReplicationSummaryDto>,
      cloudSyncs: results[16] as List<CloudSyncSummaryDto>,
      vms: results[17] as List<VmSummaryDto>,
      securityPosture: results[18] as SecurityPostureDto?,
      systemPulse: systemPulse,
      fetchedAt: DateTime.now(),
    );
  }

  Future<({List<DatasetSpaceSummary> datasets, List<DatasetDto> zvols})>
      _buildDatasetAndZvolSummaries({
    required List<DatasetDto> rawDatasets,
    required Map<String, DatasetDto> rootDatasetByPool,
    required List<SmbShareDto> smbShares,
    required List<NasUserDto> localUsers,
    required ResolvedEndpoint endpoint,
  }) async {
    final zvols = <DatasetDto>[];
    final filesystemDatasets = <DatasetDto>[];
    for (final ds in rawDatasets) {
      if (!ds.name.contains('/')) continue;
      if (ds.isZvol) {
        zvols.add(ds);
      } else {
        filesystemDatasets.add(ds);
      }
    }

    String normMount(String raw) => SharedSpaceViewItem.normalizePath(raw);
    final sharesByDatasetId = <String, List<SmbShareDto>>{};
    final sortedByMountDesc = List<DatasetDto>.from(filesystemDatasets)
      ..sort(
        (a, b) => normMount(b.mountpoint).length.compareTo(
              normMount(a.mountpoint).length,
            ),
      );
    final rootFallbackDatasets = <String, DatasetDto>{};
    for (final share in smbShares) {
      final sharePath = normMount(share.path);
      if (sharePath.isEmpty) continue;
      var matched = false;
      for (final ds in sortedByMountDesc) {
        final dsMount = normMount(ds.mountpoint);
        if (dsMount.isEmpty) continue;
        if (sharePath == dsMount || sharePath.startsWith('$dsMount/')) {
          sharesByDatasetId.putIfAbsent(ds.id, () => []).add(share);
          matched = true;
          break;
        }
      }
      if (!matched) {
        for (final rootDs in rootDatasetByPool.values) {
          final rootMount = normMount(rootDs.mountpoint);
          if (rootMount.isEmpty) continue;
          if (sharePath == rootMount || sharePath.startsWith('$rootMount/')) {
            rootFallbackDatasets[rootDs.id] = rootDs;
            sharesByDatasetId.putIfAbsent(rootDs.id, () => []).add(share);
            break;
          }
        }
      }
    }
    if (rootFallbackDatasets.isNotEmpty) {
      filesystemDatasets.addAll(rootFallbackDatasets.values);
    }

    bool isMountablePath(String mountpoint) {
      final p = mountpoint.trim();
      return p.isNotEmpty && p != 'none' && p != 'legacy' && p.startsWith('/');
    }

    final eagerAclTargets = filesystemDatasets.where((ds) {
      final attached = sharesByDatasetId[ds.id];
      return attached != null &&
          attached.isNotEmpty &&
          !ds.locked &&
          isMountablePath(ds.mountpoint);
    }).toList(growable: false);

    final aclByDatasetId = <String, FilesystemAclDto?>{};
    const aclConcurrency = 6;
    for (var i = 0; i < eagerAclTargets.length; i += aclConcurrency) {
      final chunk = eagerAclTargets.skip(i).take(aclConcurrency).toList();
      final fetched = await Future.wait<FilesystemAclDto?>(
        chunk.map((ds) => storageRepository.fetchAcl(ds.mountpoint)),
      );
      for (var j = 0; j < chunk.length; j++) {
        aclByDatasetId[chunk[j].id] = fetched[j];
      }
    }

    final familyUsers = localUsers
        .where((u) => !u.builtin && !u.isAdmin && !u.isPrivilegedAccount)
        .toList();
    final familyUids = familyUsers.map((u) => u.uid).toSet();
    final datasetSummaries = <DatasetSpaceSummary>[];
    for (final ds in filesystemDatasets) {
      final attachedShares = sharesByDatasetId[ds.id] ?? const <SmbShareDto>[];
      final dsMount = normMount(ds.mountpoint);
      final directShare = attachedShares.cast<SmbShareDto?>().firstWhere(
            (s) => s != null && normMount(s.path) == dsMount,
            orElse: () =>
                attachedShares.isNotEmpty ? attachedShares.first : null,
          );
      final acl = aclByDatasetId[ds.id];
      final guardrail = guardrailEvaluator.evaluateDataset(
        dataset: ds,
        acl: acl,
        smbShare: directShare,
        baseWebUiUri: endpoint.nativeWebUiUri,
        familyUserUids: familyUids,
      );
      final decodedAccess = guardrail.isReadOnly
          ? const <int, FamilyAccessLevel>{}
          : shareSpaceUseCase.aclCompiler.decodeFromAcl(
              acl: acl,
              familyUsers: familyUsers,
            );
      datasetSummaries.add(
        DatasetSpaceSummary(
          dataset: ds,
          smbShare: directShare,
          smbShares: attachedShares,
          guardrail: guardrail,
          familyAccess: decodedAccess,
          acl: acl,
        ),
      );
    }
    return (datasets: datasetSummaries, zvols: zvols);
  }
}
