import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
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
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';

part 'dashboard_view_model_actions.dart';
part 'dashboard_view_model_vault_and_files.dart';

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
abstract class _DashboardViewModelBase extends ChangeNotifier {
  _DashboardViewModelBase({
    required this.repository,
    this.osBridge = const OsBridgeService(),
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
  })  : externalStoreService = externalStoreService ?? ExternalAppStoreService(),
        prefsStore = prefsStore ?? InMemoryUiPreferencesStore(),
        _refreshPreset = initialRefreshPreset,
        _enableDemoPeriodicTimers = enableDemoPeriodicTimers ??
            !Platform.environment.containsKey('FLUTTER_TEST');

  final PulseMetricsViewModel? pulseMetricsViewModel;
  final UiPreferencesStore prefsStore;

  final NasRepository repository;
  final OsBridgeService osBridge;
  final AppFingerprintDetector appFingerprintDetector;
  final SyncthingPeerBackupUseCase syncthingPeerBackupUseCase;
  final CatalogSchemaExtractor catalogSchemaExtractor;
  final ComposeAdapterAndLinter composeAdapter;
  final ExternalAppStoreService externalStoreService;
  final bool _enableDemoPeriodicTimers;
  final InMemoryDemoSyncthingClient _demoSyncthingClient =
      InMemoryDemoSyncthingClient();

  DashboardSnapshot? _snapshot;
  DashboardSnapshot? get snapshot => _snapshot;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isCheckingUpdate = false;
  bool get isCheckingUpdate => _isCheckingUpdate;

  Future<void>? _refreshInFlight;
  Future<void>? _pulseInFlight;
  int _sessionGeneration = 0;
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
  PoolWizardUseCase get poolWizard => repository.poolWizardUseCase;
  ShareSpaceUseCase get shareSpaceUseCase => repository.shareSpaceUseCase;
  SnapshotTimeMachineUseCase get timeMachineUseCase =>
      repository.timeMachineUseCase;
  DiskReplacementUseCase get diskReplacementUseCase =>
      repository.diskReplacementUseCase;
  CuratedAppsUseCase get curatedAppsUseCase => repository.curatedAppsUseCase;
  ConfigAuditUseCase get configAuditUseCase => repository.configAuditUseCase;
  SessionAccessMode get accessMode => repository.accessMode;
  bool get isReadOnlySession => repository.isReadOnlySession;
  bool get canUnlockFullAdmin => repository.canUnlockFullAdmin;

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

  List<OfficialConfigBackupRecord> _configBackups = const [];
  List<OfficialConfigBackupRecord> get configBackups => _configBackups;

  List<ConfigAuditSnapshot> _auditSnapshots = const [];
  DeepAuditContextDto? _deepAuditContext;
  DeepAuditContextDto? get deepAuditContext => _deepAuditContext;
  bool _isLoadingDeepAudit = false;
  bool get isLoadingDeepAudit => _isLoadingDeepAudit;
  String? _deepAuditServerId;
  Set<String> _ignoredAuditKeys = const {};
  Set<String> get ignoredAuditKeys => _ignoredAuditKeys;
  bool isAuditKeyIgnored(String targetKey) =>
      _ignoredAuditKeys.contains(targetKey);
  List<ConfigAuditSnapshot> get auditSnapshots => _auditSnapshots;

  Map<String, ConfigNoteEntry> _configNotes = const {};
  Map<String, ConfigNoteEntry> get configNotes => _configNotes;

  Map<String, String> _customAppUrls = const {};
  Map<String, String> get customAppUrls => _customAppUrls;

  // --- Official Catalog & Outdated Image Session Cache ---
  List<CatalogAppSummaryDto> _catalogApps = const [];
  List<CatalogAppSummaryDto> get catalogApps => _catalogApps;

  List<String> _catalogCategories = const [];
  List<String> get catalogCategories => _catalogCategories;

  bool _catalogLoaded = false;
  bool get isCatalogLoaded => _catalogLoaded;

  bool _isCatalogLoading = false;
  bool get isCatalogLoading => _isCatalogLoading;

  String? _catalogError;
  String? get catalogError => _catalogError;

  final Map<String, List<OutdatedAppImageDto>> _outdatedImagesByApp = {};
  List<OutdatedAppImageDto> outdatedImagesFor(String appName) =>
      _outdatedImagesByApp[appName] ?? const [];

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

  /// All faulty, degraded, or missing member drives detected across active pools.
  List<FaultyDiskCandidate> get faultyDisks {
    final snap = _snapshot;
    if (snap == null) return const [];
    return diskReplacementUseCase.findFaultyDisks(
      pools: snap.pools,
      allDisks: snap.disks,
    );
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
    if (!repository.isConnected) return Future.value();
    final active = _refreshInFlight;
    if (active != null && !forceUpdateCheck && !forceRefresh) {
      return active;
    }
    Future<void> run() async {
      if (active != null) {
        try {
          await active;
        } catch (_) {}
      }
      if (!repository.isConnected) return;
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
    final gen = _sessionGeneration;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // Load core NAS health immediately (~200ms) without blocking on the
      // external TrueNAS update check (~1.7s on production servers).
      final fetched = await repository.fetchDashboardSnapshot(
        includeOfficialUpdate: false,
      );
      if (gen != _sessionGeneration || _disposed) return;
      try {
        await reloadConfigVault(
          serverIdOverride: fetched.serverProfile.id,
          notify: false,
        );
      } catch (_) {
        // Keep local vault I/O failures non-fatal to live NAS telemetry,
        // realtime subscriptions, and update polling.
      }
      if (gen != _sessionGeneration || _disposed) return;
      _snapshot = fetched;
      final now = DateTime.now();
      _lastFullRefreshedAt = now;
      _lastPulseUpdatedAt = now;
      pulseMetricsViewModel?.updatePulse(fetched.systemPulse, updatedAt: now);
      _ensureRealtimeListeners();
      unawaited(_refreshOfficialUpdateAsync(forceRefresh: forceUpdateCheck));
    } catch (e) {
      if (gen != _sessionGeneration || _disposed) return;
      _error = e.toString();
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Lazily loads ACL metadata for a non-SMB dataset when inspected in detail.
  Future<DatasetSpaceSummary?> hydrateDatasetAcl(String datasetId) async {
    final gen = _sessionGeneration;
    final snap = _snapshot;
    if (snap == null) return null;
    final idx = snap.datasets.indexWhere((d) => d.dataset.id == datasetId);
    if (idx < 0) return null;
    final current = snap.datasets[idx];
    if (current.acl != null) return current;
    final hydrated = await repository.hydrateDatasetAcl(
      summary: current,
      localUsers: snap.localUsers,
    );
    if (gen != _sessionGeneration || _disposed) return null;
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

  Future<void> _refreshOfficialUpdateAsync({bool forceRefresh = false}) async {
    final gen = _sessionGeneration;
    _isCheckingUpdate = true;
    notifyListeners();
    try {
      final update = await repository.fetchOfficialUpdateCached(
        forceRefresh: forceRefresh,
      );
      if (gen != _sessionGeneration || _disposed) return;
      if (_snapshot != null && update != null) {
        _snapshot = _snapshot!.copyWith(officialUpdate: update);
      }
    } catch (_) {
      // Graceful single-card degradation when offline or check fails.
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _isCheckingUpdate = false;
        notifyListeners();
      }
    }
  }

  Future<void> dismissAlert(String uuid) async {
    await repository.dismissAlert(uuid);
    await refresh();
  }

  Future<void> dismissAllAlerts() async {
    final active = _snapshot?.activeAlerts ?? const <AlertDto>[];
    if (active.isEmpty || isReadOnlySession) return;
    await repository.dismissAllAlerts(active.map((a) => a.uuid));
    await refresh();
  }

  Future<List<Map<String, dynamic>>> fetchRecentJobs({int limit = 25}) =>
      repository.fetchRecentJobs(limit: limit);

  Future<void> abortJob(int jobId) => repository.abortJob(jobId);

  ExecutionPlan? buildOfficialUpdatePlan() {
    final update = _snapshot?.officialUpdate;
    if (update == null || !update.isAvailable) return null;
    return repository.buildOfficialUpdatePlan(update);
  }

  Stream<TrueNasJobProgress> startOfficialUpdate({bool reboot = false}) {
    return repository.runOfficialUpdate(reboot: reboot);
  }

  void notifySessionChanged() {
    notifyListeners();
  }

  /// Lightweight fast-tier telemetry refresh (1 single `reporting.get_data`
  /// RPC) updating ONLY System Pulse (CPU sparkline, RAM/ARC, NIC throughput)
  /// without disturbing pools, disks, shares, apps, or VMs.
  Future<void> refreshPulseOnly() async {
    final snap = _snapshot;
    if (snap == null ||
        !repository.isConnected ||
        _isAppBackgrounded ||
        _refreshInFlight != null ||
        _pulseInFlight != null) {
      return;
    }
    final gen = _sessionGeneration;
    Future<void> run() async {
      try {
        final nextPulse = await repository.fetchLiveSystemPulse(
          fallbackSystemInfo: snap.systemInfo,
          incremental: true,
        );
        if (gen != _sessionGeneration || _disposed) return;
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
    if (!repository.isConnected || _snapshot == null) return;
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
  /// `core.subscribe` listeners bound to the previous socket and silently
  /// refreshes telemetry & alerts without wiping the visible screen.
  Future<void> onSessionReconnected() async {
    _stopRealtimeListeners();
    await refresh(forceRefresh: true);
  }

  void _ensureRealtimeListeners() {
    final adapter = repository.adapter;
    final snap = _snapshot;
    if (adapter == null || snap == null || !repository.isConnected) return;

    // Subscribe to real-time TrueNAS alert push events (`core.subscribe('alert.list')`).
    // Stays active even in `manual` polling mode so critical alerts arrive promptly.
    _alertSub ??= adapter.subscribeAlerts().listen(
      (_) {
        _alertDebounceTimer?.cancel();
        _alertDebounceTimer = Timer(const Duration(milliseconds: 800), () {
          if (repository.isConnected && !_isAppBackgrounded) {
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
    if (snap == null || !repository.isConnected || _isAppBackgrounded) return;
    if (snap.serverProfile.isDemo && !_enableDemoPeriodicTimers) return;

    final pulseEvery = _refreshPreset.pulseInterval;
    if (pulseEvery != null) {
      _pulseRefreshTimer = Timer.periodic(pulseEvery, (_) {
        if (repository.isConnected &&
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
        if (repository.isConnected &&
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

  void clear() {
    _sessionGeneration++;
    _stopRealtimeListeners();
    _refreshInFlight = null;
    _pulseInFlight = null;
    _snapshot = null;
    _error = null;
    _isLoading = false;
    _isCheckingUpdate = false;
    _lastPulseUpdatedAt = null;
    _lastFullRefreshedAt = null;
    pulseMetricsViewModel?.clear();
    _configBackups = const [];
    _auditSnapshots = const [];
    _deepAuditContext = null;
    _deepAuditServerId = null;
    _isLoadingDeepAudit = false;
    _ignoredAuditKeys = const {};
    _configNotes = const {};
    _customAppUrls = const {};
    _recentInstallSuccess = null;
    _catalogApps = const [];
    _catalogCategories = const [];
    _catalogLoaded = false;
    _isCatalogLoading = false;
    _catalogError = null;
    _outdatedImagesByApp.clear();
    notifyListeners();
  }


  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  Future<void> reloadConfigVault({
    String? serverIdOverride,
    bool notify = true,
  });

  Future<void> loadOfficialCatalog({bool forceRefresh = false});

  @override
  void dispose() {
    _disposed = true;
    _stopRealtimeListeners();
    super.dispose();
  }
}

class DashboardViewModel extends _DashboardViewModelBase
    with
        _DashboardViewModelActions,
        _DashboardViewModelVaultAndFiles {
  DashboardViewModel({
    required super.repository,
    super.osBridge,
    super.appFingerprintDetector,
    super.syncthingPeerBackupUseCase,
    super.catalogSchemaExtractor,
    super.composeAdapter,
    super.externalStoreService,
    super.prefsStore,
    super.pulseMetricsViewModel,
    super.initialRefreshPreset,
    super.enableDemoPeriodicTimers,
  });
}
