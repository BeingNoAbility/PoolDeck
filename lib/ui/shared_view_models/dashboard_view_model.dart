import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/repositories/dashboard_snapshot_repository.dart';
import 'package:pooldeck/data/repositories/files_and_backup_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/platform_file_picker_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';
import 'package:pooldeck/domain/use_cases/syncthing_peer_backup_use_case.dart';
import 'package:pooldeck/domain/use_cases/system_health_aggregator.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model_vault_and_files.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

export 'dashboard_view_model_actions.dart';
export 'dashboard_view_model_vault_and_files.dart';

/// Mutable auxiliary session caches owned by [DashboardViewModel] (Config Vault,
/// deep audit telemetry, Official Catalog, and outdated Docker image scans).
class DashboardAuxState {
  final InMemoryDemoSyncthingClient demoSyncthingClient =
      InMemoryDemoSyncthingClient();
  List<OfficialConfigBackupRecord> configBackups = const [];
  ConfigVaultErrorKind configVaultErrorKind = ConfigVaultErrorKind.none;
  String? configVaultErrorDetail;
  List<ConfigAuditSnapshot> auditSnapshots = const [];
  DeepAuditContextDto? deepAuditContext;
  bool isLoadingDeepAudit = false;
  String? deepAuditServerId;
  Set<String> ignoredAuditKeys = const {};
  Map<String, ConfigNoteEntry> configNotes = const {};
  Map<String, String> customAppUrls = const {};
  List<CatalogAppSummaryDto> catalogApps = const [];
  List<String> catalogCategories = const [];
  bool catalogLoaded = false;
  bool isCatalogLoading = false;
  String? catalogError;
  final Map<String, List<OutdatedAppImageDto>> outdatedImagesByApp = {};

  void clear() {
    configBackups = const [];
    configVaultErrorKind = ConfigVaultErrorKind.none;
    configVaultErrorDetail = null;
    auditSnapshots = const [];
    deepAuditContext = null;
    deepAuditServerId = null;
    isLoadingDeepAudit = false;
    ignoredAuditKeys = const {};
    configNotes = const {};
    customAppUrls = const {};
    catalogApps = const [];
    catalogCategories = const [];
    catalogLoaded = false;
    isCatalogLoading = false;
    catalogError = null;
    outdatedImagesByApp.clear();
  }
}

/// Distinguishes OS keychain lockouts from on-disk vault index tampering so
/// [ConfigVaultPage] renders the appropriate recovery workflow.
enum ConfigVaultErrorKind {
  none,
  keychainUnavailable,
  integrityMismatch,
}

/// Summary shown right after installing an audited Custom Compose app so users
/// immediately get a clickable URL and 1-click copy for generated credentials.
class AppInstallSuccessInfo {
  const AppInstallSuccessInfo({
    required this.appName,
    required this.displayName,
    this.portalUrl,
    this.credentials = const {},
    this.clientHint = '',
  });

  final String appName;
  final String displayName;
  final String? portalUrl;
  final Map<String, String> credentials;
  final String clientHint;
}

/// Shared presentation state for Health Overview, Pools, Drives, Datasets,
/// Alerts, Official Updates, and Desktop 1-Click SMB mounting.
class DashboardViewModel extends SessionScopedViewModel {
  DashboardViewModel({
    required this.sessionRepository,
    StorageAndSpacesRepository? storageRepository,
    AppsAndCatalogRepository? appsRepository,
    DashboardSnapshotRepository? snapshotRepository,
    FilesAndBackupRepository? filesRepository,
    this.osBridge = const OsBridgeService(),
    this.filePickerBridge = const NativePlatformFilePickerBridge(),
    this.appFingerprintDetector = const AppFingerprintDetector(),
    this.syncthingPeerBackupUseCase = const SyncthingPeerBackupUseCase(),
    this.catalogSchemaExtractor = const CatalogSchemaExtractor(),
    this.composeAdapter = const ComposeAdapterAndLinter(),
    ExternalAppStoreService? externalStoreService,
    UiPreferencesStore? prefsStore,
    this.pulseMetricsViewModel,
    DashboardRefreshPreset initialRefreshPreset =
        DashboardRefreshPreset.balanced,
    bool? enableDemoPeriodicTimers,
  })  : storageRepository = storageRepository ??
            StorageAndSpacesRepository(sessionRepository: sessionRepository),
        externalStoreService = externalStoreService ?? ExternalAppStoreService(),
        prefsStore = prefsStore ?? InMemoryUiPreferencesStore(),
        _refreshPreset = initialRefreshPreset,
        _enableDemoPeriodicTimers = enableDemoPeriodicTimers ??
            !Platform.environment.containsKey('FLUTTER_TEST') {
    this.appsRepository = appsRepository ??
        AppsAndCatalogRepository(sessionRepository: sessionRepository, storageRepository: this.storageRepository);
    this.snapshotRepository = snapshotRepository ??
        DashboardSnapshotRepository(sessionRepository: sessionRepository, storageRepository: this.storageRepository, appsRepository: this.appsRepository);
    this.filesRepository = filesRepository ??
        FilesAndBackupRepository(sessionRepository: sessionRepository, storageRepository: this.storageRepository, snapshotRepository: this.snapshotRepository);
  }

  final PulseMetricsViewModel? pulseMetricsViewModel;
  final UiPreferencesStore prefsStore;

  final SessionRepository sessionRepository;
  final StorageAndSpacesRepository storageRepository;
  late final AppsAndCatalogRepository appsRepository;
  late final DashboardSnapshotRepository snapshotRepository;
  late final FilesAndBackupRepository filesRepository;
  final OsBridgeService osBridge;
  final PlatformFilePickerBridge filePickerBridge;
  final AppFingerprintDetector appFingerprintDetector;
  final SyncthingPeerBackupUseCase syncthingPeerBackupUseCase;
  final CatalogSchemaExtractor catalogSchemaExtractor;
  final ComposeAdapterAndLinter composeAdapter;
  final ExternalAppStoreService externalStoreService;
  final bool _enableDemoPeriodicTimers;
  final DashboardAuxState auxState = DashboardAuxState();

  /// Exposes safe notification for sibling extension files.
  void notifyStateChanged() => notifyListeners();

  DashboardSnapshot? _snapshot;
  DashboardSnapshot? get snapshot => _snapshot;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isCheckingUpdate = false;
  bool get isCheckingUpdate => _isCheckingUpdate;

  Future<void>? _refreshInFlight;
  Future<void>? _pulseInFlight;
  StreamSubscription<Map<String, dynamic>>? _alertSub;
  Timer? _alertDebounceTimer;
  Timer? _pulseRefreshTimer;
  Timer? _fullRefreshTimer;

  DashboardRefreshPreset _refreshPreset;
  DashboardRefreshPreset get refreshPreset => _refreshPreset;

  bool _isAppBackgrounded = false;
  bool get isAppBackgrounded => _isAppBackgrounded;

  DateTime? _lastPulseUpdatedAt;
  DateTime? get lastPulseUpdatedAt => _lastPulseUpdatedAt ?? _snapshot?.fetchedAt;

  DateTime? _lastFullRefreshedAt;
  DateTime? get lastFullRefreshedAt =>
      _lastFullRefreshedAt ?? _snapshot?.fetchedAt;

  bool get hasActiveAutoRefreshTimers =>
      _pulseRefreshTimer != null || _fullRefreshTimer != null;

  String? _error;
  String? get error => _error;

  bool get supportsOneClickSmbMount => osBridge.supportsOneClickSmbMount;
  PoolWizardUseCase get poolWizard => storageRepository.poolWizardUseCase;
  ShareSpaceUseCase get shareSpaceUseCase =>
      storageRepository.shareSpaceUseCase;
  SnapshotTimeMachineUseCase get timeMachineUseCase =>
      storageRepository.timeMachineUseCase;
  DiskReplacementUseCase get diskReplacementUseCase =>
      storageRepository.diskReplacementUseCase;
  CuratedAppsUseCase get curatedAppsUseCase =>
      appsRepository.curatedAppsUseCase;
  ConfigAuditUseCase get configAuditUseCase =>
      filesRepository.configAuditUseCase;
  SessionAccessMode get accessMode => sessionRepository.accessMode;
  bool get isReadOnlySession => sessionRepository.isReadOnlySession;
  bool get canUnlockFullAdmin => sessionRepository.canUnlockFullAdmin;

  /// TrueNAS restricts `config.save` (which exports secretseed/keys) to
  /// Full Admin accounts — both server-enforced `READONLY_ADMIN` and
  /// client-enforced Read-Only Inspection sessions must unlock Full Admin
  /// before exporting raw config archives.
  bool get canDownloadOfficialConfigBackup =>
      accessMode == SessionAccessMode.fullAdmin;

  /// Shared cross-form-factor capability matrix so Desktop and Mobile UIs
  /// enforce identical read-only and guardrail constraints from one source.
  bool get canCreatePool =>
      !isReadOnlySession && (_snapshot?.unusedDisks.isNotEmpty ?? false);
  bool get canWipeUnusedDisks => !isReadOnlySession;
  bool get canManageFamilyMembers => !isReadOnlySession;
  bool get canCreateSharedSpace =>
      !isReadOnlySession && (_snapshot?.pools.isNotEmpty ?? false);
  bool canEditSpace(DatasetSpaceSummary space) =>
      !isReadOnlySession && !space.guardrail.isReadOnly;
  bool get canControlSystemPower => !isReadOnlySession && _snapshot != null;

  List<OfficialConfigBackupRecord> get configBackups => auxState.configBackups;
  ConfigVaultErrorKind get configVaultErrorKind =>
      auxState.configVaultErrorKind;
  String? get configVaultErrorDetail => auxState.configVaultErrorDetail;
  DeepAuditContextDto? get deepAuditContext => auxState.deepAuditContext;
  bool get isLoadingDeepAudit => auxState.isLoadingDeepAudit;
  Set<String> get ignoredAuditKeys => auxState.ignoredAuditKeys;
  bool isAuditKeyIgnored(String targetKey) =>
      auxState.ignoredAuditKeys.contains(targetKey);
  List<ConfigAuditSnapshot> get auditSnapshots => auxState.auditSnapshots;
  Map<String, ConfigNoteEntry> get configNotes => auxState.configNotes;
  Map<String, String> get customAppUrls => auxState.customAppUrls;

  // --- Official Catalog & Outdated Image Session Cache ---
  List<CatalogAppSummaryDto> get catalogApps => auxState.catalogApps;
  List<String> get catalogCategories => auxState.catalogCategories;
  bool get isCatalogLoaded => auxState.catalogLoaded;
  bool get isCatalogLoading => auxState.isCatalogLoading;
  String? get catalogError => auxState.catalogError;
  List<OutdatedAppImageDto> outdatedImagesFor(String appName) =>
      auxState.outdatedImagesByApp[appName] ?? const [];

  AppInstallSuccessInfo? _recentInstallSuccess;
  AppInstallSuccessInfo? get recentInstallSuccess => _recentInstallSuccess;

  void setRecentInstallSuccess(AppInstallSuccessInfo info) {
    _recentInstallSuccess = info;
    notifyListeners();
  }

  void dismissRecentInstallSuccess() {
    if (_recentInstallSuccess == null) return;
    _recentInstallSuccess = null;
    notifyListeners();
  }

  DashboardSnapshot? _cachedFaultyDisksSnapshot;
  List<FaultyDiskCandidate> _cachedFaultyDisks = const [];

  DashboardSnapshot? _cachedHealthSnapshot;
  int _cachedHealthScrutinyRevision = -1;
  SystemHealthReport? _cachedHealthReport;

  DashboardSnapshot? _cachedAuditSnapshot;
  DeepAuditContextDto? _cachedAuditDeepContext;
  List<ConfigAuditSnapshot>? _cachedAuditHistory;
  bool _cachedAuditCheckingUpdate = false;
  ({
    ConfigAuditSnapshot liveAudit,
    List<ConfigDiffItem> timelineDiffs,
    List<ConfigDiffItem> baselineItems,
  })? _cachedAuditReport;

  /// All faulty, degraded, or missing member drives detected across active pools.
  /// Memoized by [DashboardSnapshot] identity to avoid repeated topology scans.
  List<FaultyDiskCandidate> get faultyDisks {
    final snap = _snapshot;
    if (snap == null) return const [];
    if (identical(_cachedFaultyDisksSnapshot, snap)) {
      return _cachedFaultyDisks;
    }
    _cachedFaultyDisksSnapshot = snap;
    _cachedFaultyDisks = diskReplacementUseCase.findFaultyDisks(
      pools: snap.pools,
      allDisks: snap.disks,
    );
    return _cachedFaultyDisks;
  }

  /// Memoized Layer-1 + Layer-2 [SystemHealthReport] keyed by snapshot identity
  /// and [ScrutinyViewModel.revision] so multiple widgets in the same build
  /// never re-run full SMART/thermal/topology evaluation.
  SystemHealthReport evaluateHealthReport(ScrutinyViewModel? scrutinyVm) {
    final snap = _snapshot;
    if (snap == null) {
      return const SystemHealthReport(
        overallHealth: OverallHealthLevel.healthy,
        poolsByName: {},
        diskAssessmentsByDevice: {},
        totalPhysicalDisks: 0,
        healthyDiskCount: 0,
        attentionDiskCount: 0,
        criticalDiskCount: 0,
      );
    }
    final rev = scrutinyVm?.revision ?? -1;
    if (identical(_cachedHealthSnapshot, snap) &&
        _cachedHealthScrutinyRevision == rev &&
        _cachedHealthReport != null) {
      return _cachedHealthReport!;
    }
    final report = const SystemHealthAggregator().evaluate(
      snapshot: snap,
      matchScrutinySummary: scrutinyVm != null
          ? (dev, disk) =>
              scrutinyVm.matchSummaryForDisk(deviceName: dev, disk: disk)
          : null,
      lookupScrutinyDetails: scrutinyVm?.cachedDetailsFor,
    );
    _cachedHealthSnapshot = snap;
    _cachedHealthScrutinyRevision = rev;
    _cachedHealthReport = report;
    return report;
  }

  /// Memoized live security audit snapshot, timeline diffs, and 21-point
  /// baseline checklist so `ConfigVaultPage.build()` does not recompute
  /// synchronously on unrelated scroll/filter rebuilds.
  ({
    ConfigAuditSnapshot liveAudit,
    List<ConfigDiffItem> timelineDiffs,
    List<ConfigDiffItem> baselineItems,
  })? get liveAuditReport {
    final snap = _snapshot;
    if (snap == null) return null;
    final updatePending = _isCheckingUpdate && snap.officialUpdate == null;
    if (identical(_cachedAuditSnapshot, snap) &&
        identical(_cachedAuditDeepContext, auxState.deepAuditContext) &&
        identical(_cachedAuditHistory, auxState.auditSnapshots) &&
        _cachedAuditCheckingUpdate == updatePending &&
        _cachedAuditReport != null) {
      return _cachedAuditReport!;
    }
    final liveAudit = configAuditUseCase.captureSnapshot(
      snap,
      snapshotTasks: snap.snapshotTasks,
      services: snap.services,
      deepAudit: auxState.deepAuditContext,
    );
    final timelineDiffs = auxState.auditSnapshots.isNotEmpty
        ? configAuditUseCase.diffSnapshots(
            previous: auxState.auditSnapshots.first,
            current: liveAudit,
          )
        : const <ConfigDiffItem>[];
    final baselineItems = configAuditUseCase.evaluateBaselineChecklist(
      liveAudit,
      updateCheckPending: updatePending,
    );
    final report = (
      liveAudit: liveAudit,
      timelineDiffs: timelineDiffs,
      baselineItems: baselineItems,
    );
    _cachedAuditSnapshot = snap;
    _cachedAuditDeepContext = auxState.deepAuditContext;
    _cachedAuditHistory = auxState.auditSnapshots;
    _cachedAuditCheckingUpdate = updatePending;
    _cachedAuditReport = report;
    return report;
  }

  FaultyDiskCandidate? firstFaultyDiskForPool(int poolId) {
    for (final f in faultyDisks) {
      if (f.poolId == poolId) return f;
    }
    return null;
  }

  /// Returns ALL faulty disk candidates belonging to [poolId] (e.g. multiple
  /// degraded drives in RAIDZ2 or a faulted Special Metadata / SLOG member).
  List<FaultyDiskCandidate> faultyDisksForPool(int poolId) {
    return faultyDisks
        .where((f) => f.poolId == poolId)
        .toList(growable: false);
  }

  /// Refreshes the dashboard snapshot with a single-flight deduplication lock
  /// so concurrent triggers (e.g. `app.dart` listener + Onboarding completion)
  /// coalesce into one RPC pass instead of doubling concurrency.
  Future<void> refresh({
    bool forceUpdateCheck = false,
    bool forceRefresh = false,
  }) {
    if (!sessionRepository.isConnected) return Future.value();
    final active = _refreshInFlight;
    if (active != null && !forceUpdateCheck && !forceRefresh) {
      return active;
    }
    final gen = sessionGeneration;
    Future<void> run() async {
      if (active != null) {
        try {
          await active;
        } catch (_) {}
      }
      if (!sessionRepository.isConnected) {
        if (_isLoading && isCurrentGeneration(gen)) {
          _isLoading = false;
          safeNotifyListeners();
        }
        return;
      }
      await _runRefresh(forceUpdateCheck: forceUpdateCheck);
    }

    final future = run();
    _refreshInFlight = future;
    future.whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    });
    return future;
  }

  Future<void> _runRefresh({required bool forceUpdateCheck}) async {
    final gen = sessionGeneration;
    _isLoading = true;
    _error = null;
    safeNotifyListeners();

    try {
      // Load core NAS health immediately (~200ms) without blocking on the
      // external TrueNAS update check (~1.7s on production servers).
      final fetched = await snapshotRepository.fetchDashboardSnapshot(
        includeOfficialUpdate: false,
      );
      if (!isCurrentGeneration(gen)) return;
      try {
        await reloadConfigVault(
          serverIdOverride: fetched.serverProfile.id,
          notify: false,
        );
      } catch (_) {
        // Keep local vault I/O failures non-fatal to live NAS telemetry,
        // realtime subscriptions, and update polling.
      }
      if (!isCurrentGeneration(gen)) return;
      _snapshot = fetched;
      final now = DateTime.now();
      _lastFullRefreshedAt = now;
      _lastPulseUpdatedAt = now;
      pulseMetricsViewModel?.updatePulse(fetched.systemPulse, updatedAt: now);
      _ensureRealtimeListeners();
      unawaited(_refreshOfficialUpdateAsync(forceRefresh: forceUpdateCheck));
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _error = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _isLoading = false;
        safeNotifyListeners();
      }
    }
  }

  /// Lazily loads ACL metadata for a non-SMB dataset when inspected in detail.
  Future<DatasetSpaceSummary?> hydrateDatasetAcl(String datasetId) async {
    final gen = sessionGeneration;
    final snap = _snapshot;
    if (snap == null) return null;
    final idx = snap.datasets.indexWhere((d) => d.dataset.id == datasetId);
    if (idx < 0) return null;
    final current = snap.datasets[idx];
    if (current.acl != null) return current;
    final hydrated = await storageRepository.hydrateDatasetAcl(
      summary: current,
      localUsers: snap.localUsers,
    );
    if (!isCurrentGeneration(gen)) return null;
    final liveSnap = _snapshot;
    if (liveSnap == null) return null;
    final liveIdx = liveSnap.datasets.indexWhere((d) => d.dataset.id == datasetId);
    if (liveIdx < 0) return hydrated;
    final updatedList = List<DatasetSpaceSummary>.from(liveSnap.datasets);
    updatedList[liveIdx] = hydrated;
    _snapshot = DashboardSnapshot(
      serverProfile: liveSnap.serverProfile,
      endpoint: liveSnap.endpoint,
      systemInfo: liveSnap.systemInfo,
      adapterName: liveSnap.adapterName,
      pools: liveSnap.pools,
      disks: liveSnap.disks,
      datasets: updatedList,
      alerts: liveSnap.alerts,
      localUsers: liveSnap.localUsers,
      officialUpdate: liveSnap.officialUpdate,
      dockerStatus: liveSnap.dockerStatus,
      installedApps: liveSnap.installedApps,
      usedAppPorts: liveSnap.usedAppPorts,
      services: liveSnap.services,
      snapshotTasks: liveSnap.snapshotTasks,
      zvols: liveSnap.zvols,
      allSmbShares: liveSnap.allSmbShares,
      scrubTasks: liveSnap.scrubTasks,
      upsStatus: liveSnap.upsStatus,
      replications: liveSnap.replications,
      cloudSyncs: liveSnap.cloudSyncs,
      vms: liveSnap.vms,
      securityPosture: liveSnap.securityPosture,
      systemPulse: liveSnap.systemPulse,
      fetchedAt: liveSnap.fetchedAt,
    );
    notifyListeners();
    return hydrated;
  }

  /// Triggers a read-only official TrueNAS update check (`update.available_versions`).
  Future<void> checkOfficialUpdate({bool forceRefresh = true}) =>
      _refreshOfficialUpdateAsync(forceRefresh: forceRefresh);

  Future<void> _refreshOfficialUpdateAsync({bool forceRefresh = false}) async {
    final gen = sessionGeneration;
    _isCheckingUpdate = true;
    safeNotifyListeners();
    try {
      final update = await snapshotRepository.fetchOfficialUpdateCached(
        forceRefresh: forceRefresh,
      );
      if (!isCurrentGeneration(gen)) return;
      if (_snapshot != null && update != null) {
        _snapshot = _snapshot!.copyWith(officialUpdate: update);
      }
    } catch (_) {
      // Graceful single-card degradation when offline or check fails.
    } finally {
      if (isCurrentGeneration(gen)) {
        _isCheckingUpdate = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> dismissAlert(String uuid) async {
    await snapshotRepository.dismissAlert(uuid);
    await refresh();
  }

  Future<void> dismissAllAlerts() async {
    final active = _snapshot?.activeAlerts ?? const <AlertDto>[];
    if (active.isEmpty || isReadOnlySession) return;
    await snapshotRepository.dismissAllAlerts(active.map((a) => a.uuid));
    await refresh();
  }

  Future<List<Map<String, dynamic>>> fetchRecentJobs({int limit = 25}) =>
      snapshotRepository.fetchRecentJobs(limit: limit);

  Future<void> abortJob(int jobId) => snapshotRepository.abortJob(jobId);

  ExecutionPlan? buildOfficialUpdatePlan() {
    final update = _snapshot?.officialUpdate;
    if (update == null || !update.isAvailable) return null;
    return snapshotRepository.buildOfficialUpdatePlan(update);
  }

  Stream<TrueNasJobProgress> startOfficialUpdate({bool reboot = false}) {
    return snapshotRepository.runOfficialUpdate(reboot: reboot);
  }

  /// Lightweight fast-tier telemetry refresh (1 single `reporting.get_data`
  /// RPC) updating ONLY System Pulse (CPU sparkline, RAM/ARC, NIC throughput)
  /// without disturbing pools, disks, shares, apps, or VMs.
  Future<void> refreshPulseOnly() async {
    final snap = _snapshot;
    if (snap == null ||
        !sessionRepository.isConnected ||
        _isAppBackgrounded ||
        _refreshInFlight != null ||
        _pulseInFlight != null) {
      return;
    }
    final gen = sessionGeneration;
    Future<void> run() async {
      try {
        final nextPulse = await snapshotRepository.fetchLiveSystemPulse(
          fallbackSystemInfo: snap.systemInfo,
          incremental: true,
        );
        if (!isCurrentGeneration(gen)) return;
        if (nextPulse != null && _snapshot != null) {
          final now = DateTime.now();
          _snapshot = _snapshot!.copyWith(systemPulse: nextPulse);
          _lastPulseUpdatedAt = now;
          final pulseVm = pulseMetricsViewModel;
          if (pulseVm != null) {
            // Isolate high-frequency 5s/15s telemetry repaints strictly to
            // PulseMetricsViewModel listeners (SystemPulseCard) without
            // triggering full rebuilds across all 6 navigation tabs.
            pulseVm.updatePulse(nextPulse, updatedAt: now);
          } else {
            notifyListeners();
          }
        }
      } catch (_) {
        // Transient pulse telemetry failure should never break the dashboard.
      }
    }

    final future = run();
    _pulseInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_pulseInFlight, future)) {
        _pulseInFlight = null;
      }
    }
  }

  /// Updates the user's two-tier auto-refresh cadence and immediately reschedules
  /// active foreground timers (or stops them cleanly when switching to `manual`).
  void setRefreshPreset(DashboardRefreshPreset preset) {
    if (_refreshPreset == preset) return;
    _refreshPreset = preset;
    _reschedulePeriodicTimers();
    notifyListeners();
  }

  /// Called when the app moves to background (`paused` / `hidden`): immediately
  /// pauses periodic polling timers so Android/desktop never waste battery or
  /// fire RPCs into a suspended OS socket.
  void onAppPaused() {
    if (_isAppBackgrounded) return;
    _isAppBackgrounded = true;
    _cancelPeriodicTimers();
  }

  /// Called when the app returns to foreground (`resumed`): restarts foreground
  /// timers and triggers an immediate catch-up sync if telemetry went stale.
  void onAppResumed() {
    if (!_isAppBackgrounded) return;
    _isAppBackgrounded = false;
    _reschedulePeriodicTimers();
    if (!sessionRepository.isConnected || _snapshot == null) return;
    final fullAge = _lastFullRefreshedAt == null
        ? const Duration(hours: 1)
        : DateTime.now().difference(_lastFullRefreshedAt!);
    final fullThreshold =
        _refreshPreset.fullInterval ?? const Duration(seconds: 60);
    if (_refreshPreset.isAutomatic && fullAge >= fullThreshold) {
      unawaited(refresh());
    } else if (_refreshPreset.isAutomatic) {
      unawaited(refreshPulseOnly());
    }
  }

  /// Called when an interrupted session automatically reconnects: resets stale
  /// `core.subscribe` listeners bound to the previous socket, immediately marks
  /// the refreshing indicator synchronously so UI does not show stale metrics
  /// without feedback, and refreshes telemetry & alerts without wiping the screen.
  Future<void> onSessionReconnected() {
    _stopRealtimeListeners();
    if (sessionRepository.isConnected && !_isLoading) {
      _isLoading = true;
      _error = null;
      safeNotifyListeners();
    }
    return refresh(forceRefresh: true);
  }

  void _ensureRealtimeListeners() {
    final snap = _snapshot;
    if (sessionRepository.client == null ||
        snap == null ||
        !sessionRepository.isConnected) {
      return;
    }

    // Subscribe to real-time TrueNAS alert push events (`core.subscribe('alert.list')`).
    // Stays active even in `manual` polling mode so critical alerts arrive promptly.
    _alertSub ??= snapshotRepository.subscribeAlerts().listen(
      (_) {
        _alertDebounceTimer?.cancel();
        _alertDebounceTimer = Timer(const Duration(milliseconds: 800), () {
          if (sessionRepository.isConnected && !_isAppBackgrounded) {
            unawaited(refresh());
          }
        });
      },
      onError: (_) {},
    );

    _reschedulePeriodicTimers();
  }

  void _reschedulePeriodicTimers() {
    _cancelPeriodicTimers();
    final snap = _snapshot;
    if (snap == null || !sessionRepository.isConnected || _isAppBackgrounded) {
      return;
    }
    if (snap.serverProfile.isDemo && !_enableDemoPeriodicTimers) return;

    final pulseEvery = _refreshPreset.pulseInterval;
    if (pulseEvery != null) {
      _pulseRefreshTimer = Timer.periodic(pulseEvery, (_) {
        if (sessionRepository.isConnected &&
            !_isAppBackgrounded &&
            _refreshInFlight == null &&
            _pulseInFlight == null) {
          unawaited(refreshPulseOnly());
        }
      });
    }

    final fullEvery = _refreshPreset.fullInterval;
    if (fullEvery != null) {
      _fullRefreshTimer = Timer.periodic(fullEvery, (_) {
        if (sessionRepository.isConnected &&
            !_isAppBackgrounded &&
            _refreshInFlight == null) {
          unawaited(refresh());
        }
      });
    }
  }

  void _cancelPeriodicTimers() {
    _pulseRefreshTimer?.cancel();
    _pulseRefreshTimer = null;
    _fullRefreshTimer?.cancel();
    _fullRefreshTimer = null;
  }

  void _stopRealtimeListeners() {
    _alertSub?.cancel();
    _alertSub = null;
    _alertDebounceTimer?.cancel();
    _alertDebounceTimer = null;
    _cancelPeriodicTimers();
  }

  /// Exposed for cache-eviction regression tests verifying [onClearState]
  /// releases all memoized snapshot/health/audit references.
  @visibleForTesting
  bool get hasMemoizedSnapshotCaches =>
      _cachedFaultyDisksSnapshot != null ||
      _cachedHealthSnapshot != null ||
      _cachedHealthReport != null ||
      _cachedAuditSnapshot != null ||
      _cachedAuditDeepContext != null ||
      _cachedAuditHistory != null ||
      _cachedAuditReport != null;

  @override
  void onClearState() {
    _stopRealtimeListeners();
    _refreshInFlight = null;
    _pulseInFlight = null;
    _snapshot = null;
    _error = null;
    _isLoading = false;
    _isCheckingUpdate = false;
    _lastPulseUpdatedAt = null;
    _lastFullRefreshedAt = null;
    _cachedFaultyDisksSnapshot = null;
    _cachedFaultyDisks = const [];
    _cachedHealthSnapshot = null;
    _cachedHealthScrutinyRevision = -1;
    _cachedHealthReport = null;
    _cachedAuditSnapshot = null;
    _cachedAuditDeepContext = null;
    _cachedAuditHistory = null;
    _cachedAuditCheckingUpdate = false;
    _cachedAuditReport = null;
    pulseMetricsViewModel?.clear();
    auxState.clear();
    _recentInstallSuccess = null;
  }

  @override
  void dispose() {
    _stopRealtimeListeners();
    super.dispose();
  }
}
