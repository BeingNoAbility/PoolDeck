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
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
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
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';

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
class DashboardViewModel extends ChangeNotifier {
  DashboardViewModel({
    required this.repository,
    this.osBridge = const OsBridgeService(),
    this.appFingerprintDetector = const AppFingerprintDetector(),
    this.syncthingPeerBackupUseCase = const SyncthingPeerBackupUseCase(),
    this.catalogSchemaExtractor = const CatalogSchemaExtractor(),
    this.composeAdapter = const ComposeAdapterAndLinter(),
    ExternalAppStoreService? externalStoreService,
    this.pulseMetricsViewModel,
    DashboardRefreshPreset initialRefreshPreset =
        DashboardRefreshPreset.balanced,
    bool? enableDemoPeriodicTimers,
  })  : externalStoreService = externalStoreService ?? ExternalAppStoreService(),
        _refreshPreset = initialRefreshPreset,
        _enableDemoPeriodicTimers = enableDemoPeriodicTimers ??
            !Platform.environment.containsKey('FLUTTER_TEST');

  final PulseMetricsViewModel? pulseMetricsViewModel;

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

  // --- v0.6 Official Catalog & Outdated Image Session Cache ---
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

  ExecutionPlan? buildOfficialUpdatePlan() {
    final update = _snapshot?.officialUpdate;
    if (update == null || !update.isAvailable) return null;
    return repository.buildOfficialUpdatePlan(update);
  }

  Stream<TrueNasJobProgress> startOfficialUpdate({bool reboot = false}) {
    return repository.runOfficialUpdate(reboot: reboot);
  }

  Future<bool> openNativeWebUi([Uri? overrideUri]) {
    final target = overrideUri ?? _snapshot?.endpoint.nativeWebUiUri;
    if (target == null) return Future.value(false);
    return osBridge.openNativeWebUi(target);
  }

  /// Launches the OS SMB mounter using an authorized family SMB username
  /// (never `truenas_admin`, which TrueNAS disables for SMB logins by default).
  Future<bool> mountSmbShare(
    String shareName, {
    DatasetSpaceSummary? space,
  }) {
    final host = _snapshot?.endpoint.displayHost;
    if (host == null) return Future.value(false);
    String? smbUsername;
    final members = _snapshot?.familyMembers ?? const <NasUserDto>[];
    if (space != null) {
      for (final m in members) {
        final level = space.familyAccess[m.uid];
        if (level != null && level != FamilyAccessLevel.hidden) {
          smbUsername = m.username;
          break;
        }
      }
    }
    smbUsername ??= members.firstOrNull?.username;
    return osBridge.mountSmbShare(
      host: host.split(':').first,
      shareName: shareName,
      username: smbUsername,
    );
  }

  // --- M2 Write Commands ---

  Stream<TrueNasJobProgress> createPool({
    required String name,
    required PoolRedundancyProfile profile,
    required List<DiskDto> selectedDisks,
  }) {
    return repository.createPool(
      name: name,
      profile: profile,
      selectedDisks: selectedDisks,
    );
  }

  Stream<TrueNasJobProgress> wipeDisk(String diskName) {
    return repository.wipeDisk(diskName);
  }

  Future<NasUserDto> createFamilyMember({
    required String username,
    required String fullName,
    required String password,
  }) async {
    final user = await repository.createFamilyMember(
      username: username,
      fullName: fullName,
      password: password,
    );
    await refresh(forceRefresh: true);
    return user;
  }

  Future<void> updateFamilyMemberPassword({
    required int userId,
    required String newPassword,
  }) async {
    await repository.updateFamilyUserPassword(
      userId: userId,
      newPassword: newPassword,
    );
  }

  Future<void> deleteFamilyMember(int userId) async {
    await repository.deleteFamilyUser(userId);
    await refresh(forceRefresh: true);
  }

  Future<void> deleteManagedSpace(DatasetSpaceSummary space) async {
    await repository.deleteManagedSpace(space);
    await refresh(forceRefresh: true);
  }

  Stream<TrueNasJobProgress> createSharedSpace(ShareSpaceRequest request) {
    return repository.createSharedSpace(request);
  }

  Stream<TrueNasJobProgress> updateSpacePermissions({
    required DatasetSpaceSummary space,
    required Map<int, FamilyAccessLevel> accessByUid,
  }) {
    return repository.updateSpacePermissions(
      space: space,
      accessByUid: accessByUid,
    );
  }

  FamilyConnectionCard? buildFamilyConnectionCard({
    required String shareName,
    String? suggestedUsername,
    required bool isChinese,
  }) {
    final profile = _snapshot?.serverProfile;
    if (profile == null) return null;
    return shareSpaceUseCase.buildFamilyConnectionCard(
      shareName: shareName,
      profile: profile,
      suggestedUsername: suggestedUsername,
      isChinese: isChinese,
    );
  }

  // --- M3 Time Machine & Disk Replacement Commands ---

  Future<SnapshotTimeMachineState> fetchDatasetTimeMachine(String dataset) {
    return repository.fetchDatasetTimeMachine(dataset);
  }

  Future<SnapshotDto> createManualSnapshot({
    required String dataset,
    required String name,
  }) {
    return repository.createManualSnapshot(dataset: dataset, name: name);
  }

  Future<void> applyTimeMachinePreset({
    required String dataset,
    required TimeMachinePreset preset,
    required List<SnapshotTaskDto> existingTasks,
  }) {
    return repository.applyTimeMachinePreset(
      dataset: dataset,
      preset: preset,
      existingTasks: existingTasks,
    );
  }

  Future<String> cloneSnapshotToRecoverySpace({
    required SnapshotDto snapshot,
    required String targetDataset,
    String? recoveryShareName,
  }) async {
    final dst = await repository.cloneSnapshotToRecoverySpace(
      snapshot: snapshot,
      targetDataset: targetDataset,
      recoveryShareName: recoveryShareName,
    );
    await refresh();
    return dst;
  }

  Future<void> rollbackSnapshot({
    required String snapshotId,
    bool force = true,
  }) async {
    await repository.rollbackSnapshot(snapshotId: snapshotId, force: force);
    await refresh();
  }

  Future<void> deleteSnapshot(String snapshotId) async {
    await repository.deleteSnapshot(snapshotId);
    await refresh();
  }

  Future<void> offlinePoolDisk({
    required int poolId,
    required String label,
  }) async {
    await repository.offlinePoolDisk(poolId: poolId, label: label);
    await refresh();
  }

  Stream<TrueNasJobProgress> replacePoolDisk({
    required int poolId,
    required String label,
    required String newDiskIdentifier,
    bool force = false,
  }) {
    return repository.replacePoolDisk(
      poolId: poolId,
      label: label,
      newDiskIdentifier: newDiskIdentifier,
      force: force,
    );
  }

  // --- M4 Curated Apps & Tailscale Remote Commands ---

  Stream<TrueNasJobProgress> configureAppsPool(String poolName) {
    return repository.configureAppsPool(poolName);
  }

  Stream<TrueNasJobProgress> deployCustomComposeApp({
    required String appName,
    required String composeYaml,
    String? grantServiceUidMountPath,
    int? serviceRunAsUid,
    int? serviceRunAsGid,
  }) {
    return repository.deployCustomComposeApp(
      appName: appName,
      composeYaml: composeYaml,
      grantServiceUidMountPath: grantServiceUidMountPath,
      serviceRunAsUid: serviceRunAsUid,
      serviceRunAsGid: serviceRunAsGid,
    );
  }

  Stream<TrueNasJobProgress> startApp(String appName) {
    return repository.startApp(appName);
  }

  Stream<TrueNasJobProgress> stopApp(String appName) {
    return repository.stopApp(appName);
  }

  Stream<TrueNasJobProgress> redeployApp(String appName) {
    return repository.redeployApp(appName);
  }

  bool get supportsBulkAppUpgrade =>
      repository.capabilities.supportsBulkAppUpgrade;

  Stream<TrueNasJobProgress> upgradeApp(String appName) {
    return repository.upgradeApp(appName);
  }

  ExecutionPlan planUpgradeAppsBulk(List<String> appNames) {
    return repository.planUpgradeAppsBulk(appNames);
  }

  Stream<TrueNasJobProgress> upgradeAppsBulk(List<String> appNames) {
    return repository.upgradeAppsBulk(appNames);
  }

  Future<List<String>> fetchAppContainerIds(String appName) {
    return repository.fetchAppContainerIds(appName);
  }

  /// Lightweight TCP reachability check for validating a saved Tailscale /
  /// remote endpoint without disrupting the active TrueNAS session.
  Future<({bool reachable, int? latencyMs, String message})>
      testRemoteConnectivity({
    required String host,
    required int port,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final sock = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 4),
      );
      sw.stop();
      await sock.close();
      return (
        reachable: true,
        latencyMs: sw.elapsedMilliseconds,
        message: '$host:$port reachable (${sw.elapsedMilliseconds} ms)',
      );
    } catch (e) {
      sw.stop();
      return (
        reachable: false,
        latencyMs: null,
        message: e.toString(),
      );
    }
  }

  Stream<TrueNasJobProgress> deleteApp(
    String appName, {
    bool removeImages = false,
  }) {
    return repository.deleteApp(appName, removeImages: removeImages);
  }

  Future<void> saveRemoteEndpoint({
    required String remoteHost,
    int remotePort = 443,
  }) async {
    await repository.updateActiveRemoteEndpoint(
      remoteHost: remoteHost,
      remotePort: remotePort,
    );
    await refresh(forceRefresh: true);
  }

  // --- v0.2 Official Config Vault, Declarative Diff & Local Notes ---

  Future<void> reloadConfigVault({
    String? serverIdOverride,
    bool notify = true,
  }) async {
    final serverId = serverIdOverride ??
        _snapshot?.serverProfile.id ??
        repository.activeProfile?.id;
    if (serverId == null) return;
    final results = await Future.wait<dynamic>([
      repository.configVaultService.loadBackups(serverId),
      repository.configVaultService.loadAuditSnapshots(serverId),
      repository.configVaultService.loadNotes(serverId),
      repository.configVaultService.loadCustomAppUrls(serverId),
      repository.vaultService.getPreference('ignored_audit_$serverId'),
    ]);
    _configBackups = results[0] as List<OfficialConfigBackupRecord>;
    _auditSnapshots = results[1] as List<ConfigAuditSnapshot>;
    _configNotes = results[2] as Map<String, ConfigNoteEntry>;
    _customAppUrls = results[3] as Map<String, String>;
    final rawIgnored = results[4] as String?;
    if (rawIgnored != null && rawIgnored.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawIgnored) as List<dynamic>;
        _ignoredAuditKeys = decoded.map((e) => e.toString()).toSet();
      } catch (_) {
        _ignoredAuditKeys = const {};
      }
    } else {
      _ignoredAuditKeys = const {};
    }
    if (notify) {
      notifyListeners();
    }
  }

  /// Lazily loads extended read-only deep security & custom-config telemetry
  /// when opening Config Vault (cached per server until [forceRefresh]).
  Future<void> loadDeepAuditContext({bool forceRefresh = false}) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null || !repository.isConnected) return;
    if (!forceRefresh &&
        _deepAuditContext != null &&
        _deepAuditServerId == serverId) {
      return;
    }
    if (_isLoadingDeepAudit) return;
    final gen = _sessionGeneration;
    _isLoadingDeepAudit = true;
    notifyListeners();
    try {
      final ctx = await repository.fetchDeepAuditContext();
      if (gen != _sessionGeneration || _disposed) return;
      _deepAuditContext = ctx;
      _deepAuditServerId = serverId;
    } catch (_) {
      // Keep graceful degradation if deep endpoints are restricted.
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _isLoadingDeepAudit = false;
        notifyListeners();
      }
    }
  }

  Future<void> toggleIgnoreAuditKey(String targetKey) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    final next = Set<String>.from(_ignoredAuditKeys);
    if (!next.remove(targetKey)) {
      next.add(targetKey);
    }
    _ignoredAuditKeys = next;
    notifyListeners();
    await repository.vaultService.setPreference(
      'ignored_audit_$serverId',
      jsonEncode(next.toList()..sort()),
    );
  }

  Future<OfficialConfigBackupRecord> downloadOfficialConfigBackup({
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
    String note = '',
  }) async {
    final snap = _snapshot;
    if (snap == null) {
      throw const TrueNasConnectionException('No live snapshot available.');
    }
    final record = await repository.downloadOfficialConfigBackup(
      currentSnapshot: snap,
      includeSecretSeed: includeSecretSeed,
      includePoolKeys: includePoolKeys,
      note: note,
    );
    await reloadConfigVault();
    return record;
  }

  Future<ConfigAuditSnapshot> captureAuditSnapshot() async {
    final snap = _snapshot;
    if (snap == null) {
      throw const TrueNasConnectionException('No live snapshot available.');
    }
    if (_deepAuditContext == null) {
      await loadDeepAuditContext();
    }
    final audit = await repository.captureAndSaveAuditSnapshot(
      snap,
      deepAudit: _deepAuditContext,
    );
    await reloadConfigVault();
    return audit;
  }

  Future<void> saveConfigNote({
    required String targetKey,
    required String label,
    required String note,
  }) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    if (note.trim().isEmpty) {
      await repository.configVaultService.deleteNote(
        serverId: serverId,
        targetKey: targetKey,
      );
    } else {
      await repository.configVaultService.saveNote(
        serverId: serverId,
        entry: ConfigNoteEntry(
          targetKey: targetKey,
          label: label,
          note: note.trim(),
          updatedAt: DateTime.now(),
        ),
      );
    }
    await reloadConfigVault();
  }

  Future<void> updateBackupNote(String backupId, String note) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    await repository.configVaultService.updateBackupNote(
      serverId: serverId,
      backupId: backupId,
      note: note.trim(),
    );
    await reloadConfigVault();
  }

  Future<List<int>> readOfficialConfigBackupBytes(String backupId) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) {
      throw const TrueNasConnectionException('No active server profile.');
    }
    return repository.configVaultService.readOfficialBackupBytes(
      serverId: serverId,
      backupId: backupId,
    );
  }

  Future<File> exportOfficialConfigBackup({
    required String backupId,
    required String destinationPath,
  }) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) {
      throw const TrueNasConnectionException('No active server profile.');
    }
    return repository.configVaultService.exportOfficialBackup(
      serverId: serverId,
      backupId: backupId,
      destinationPath: destinationPath,
    );
  }

  Future<void> deleteOfficialConfigBackup(String backupId) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    await repository.configVaultService.deleteBackup(
      serverId: serverId,
      backupId: backupId,
    );
    await reloadConfigVault();
  }

  // --- v0.2 App Fingerprints & Syncthing Encrypted Friend Backup ---

  List<DetectedAppMatch> get detectedScenarioApps {
    final apps = _snapshot?.installedApps ?? const <InstalledAppDto>[];
    return appFingerprintDetector.detectAll(apps);
  }

  List<DetectedAppMatch> detectedMatchesForApp(InstalledAppDto app) =>
      appFingerprintDetector.detectMatchesForApp(app);

  /// Returns user-bound custom reverse-proxy URL first, then TrueNAS's own
  /// `portals` URL, and finally derives `http://<activeHost>:<preferredWebPort>`
  /// for Custom Compose apps (which return empty `portals: {}` on TrueNAS 25.10).
  String? effectivePortalUrlFor(InstalledAppDto app) {
    final custom = _customAppUrls[app.name]?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    final native = app.primaryPortalUrl;
    if (native != null && native.isNotEmpty) return native;
    final webPort = app.preferredWebPort;
    final rawHost = _snapshot?.endpoint.displayHost;
    if (webPort != null && rawHost != null && rawHost.isNotEmpty) {
      final parsed = EndpointAddress.tryParse(rawHost, defaultPort: webPort);
      if (parsed != null && parsed.host.isNotEmpty) {
        final formattedHost =
            parsed.host.contains(':') ? '[${parsed.host}]' : parsed.host;
        return 'http://$formattedHost:$webPort';
      }
    }
    return null;
  }

  Future<void> saveCustomAppUrl({
    required String appName,
    required String url,
  }) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      await repository.configVaultService.deleteCustomAppUrl(
        serverId: serverId,
        appName: appName,
      );
    } else {
      final normalized =
          trimmed.startsWith('http://') || trimmed.startsWith('https://')
              ? trimmed
              : 'https://$trimmed';
      await repository.configVaultService.saveCustomAppUrl(
        serverId: serverId,
        appName: appName,
        url: normalized,
      );
    }
    await reloadConfigVault();
  }

  Future<void> saveSyncthingApiKey(String apiKey) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null || apiKey.trim().isEmpty) return;
    await repository.vaultService
        .saveApiKey('syncthing_$serverId', apiKey.trim());
  }

  Future<String?> loadSyncthingApiKey() async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return null;
    return repository.vaultService.getApiKey('syncthing_$serverId');
  }

  /// Creates a [SyncthingRestClient] targeting either the live NAS Syncthing
  /// endpoint (`https://` with TOFU pinning or LAN `http://`) or the in-memory
  /// Demo client in Demo Mode.
  SyncthingRestClient buildSyncthingClient({
    required String apiKey,
    int port = 8384,
    bool useHttps = false,
    String? pinnedCertFingerprint,
  }) {
    final snap = _snapshot;
    if (snap == null || snap.serverProfile.isDemo) {
      return _demoSyncthingClient;
    }
    final host = snap.endpoint.displayHost.split(':').first;
    return HttpSyncthingRestClient(
      baseUri: Uri(
        scheme: useHttps ? 'https' : 'http',
        host: host,
        port: port,
      ),
      apiKey: apiKey,
      certVerifier: repository.rpcClient.certVerifier,
      pinnedCertFingerprint: pinnedCertFingerprint,
    );
  }

  Future<List<FileEntryDto>> listDirectory(String path) {
    return repository.listDirectory(path);
  }

  /// Whether file uploads and directory creation are permitted inside [space].
  /// Strictly requires Full Admin AND non-read-only guardrail protection.
  bool canWriteToSpaceFiles(DatasetSpaceSummary space) =>
      !isReadOnlySession && !space.guardrail.isReadOnly;

  Future<Uint8List> downloadSpaceFileBytes({
    required String remotePath,
    required String filename,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      repository.downloadSpaceFileBytes(
        remotePath: remotePath,
        filename: filename,
        rootBoundary: rootBoundary,
        maxBytes: maxBytes,
      );

  Future<void> mkdirInSpace({
    required String parentPath,
    required String folderName,
    required String rootBoundary,
  }) =>
      repository.mkdirInSpace(
        parentPath: parentPath,
        folderName: folderName,
        rootBoundary: rootBoundary,
      );

  Future<void> uploadFileToSpace({
    required String parentPath,
    required String filename,
    required Uint8List bytes,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      repository.uploadFileToSpace(
        parentPath: parentPath,
        filename: filename,
        bytes: bytes,
        rootBoundary: rootBoundary,
        maxBytes: maxBytes,
      );

  Future<void> uploadFileStreamToSpace({
    required String parentPath,
    required String filename,
    required File file,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      repository.uploadFileStreamToSpace(
        parentPath: parentPath,
        filename: filename,
        file: file,
        rootBoundary: rootBoundary,
        maxBytes: maxBytes,
      );

  // --- v0.6 Official TrueNAS Catalog & Full App Lifecycle ---

  Future<void> loadOfficialCatalog({bool forceRefresh = false}) async {
    if (_isCatalogLoading) return;
    if (_catalogLoaded && !forceRefresh) return;
    final gen = _sessionGeneration;
    _isCatalogLoading = true;
    _catalogError = null;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchCatalogApps(),
        repository.fetchAppCategories().catchError((_) => const <String>[]),
      ]);
      if (gen != _sessionGeneration || _disposed) return;
      final apps = results[0] as List<CatalogAppSummaryDto>;
      final rawCats = results[1] as List<String>;
      // Real TrueNAS 25.10 `app.categories` may return `[]` even when 570 apps
      // are available — derive sorted categories directly from apps as fallback.
      final catSet = <String>{...rawCats};
      for (final a in apps) {
        catSet.addAll(a.categories);
      }
      final sortedCats = catSet.toList()..sort();
      _catalogApps = apps;
      _catalogCategories = sortedCats;
      _catalogLoaded = true;
      _catalogError = null;
    } catch (e) {
      if (gen != _sessionGeneration || _disposed) return;
      _catalogError = e.toString();
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _isCatalogLoading = false;
        notifyListeners();
      }
    }
  }

  Future<CatalogLightFormPlan> fetchOfficialCatalogFormPlan({
    required String appName,
    String? train,
  }) async {
    // Prefer the live train reported by `app.available` (e.g. `community` for
    // jellyfin/immich/qbittorrent, `stable` for syncthing) so train promotions
    // upstream in TrueNAS never break direct installs.
    String resolvedTrain = train?.trim() ?? '';
    for (final item in _catalogApps) {
      if (item.name == appName) {
        resolvedTrain = item.train;
        break;
      }
    }
    if (resolvedTrain.isEmpty) resolvedTrain = 'community';

    Future<CatalogAppDetailsDto> fetchDetails() async {
      try {
        return await repository.fetchCatalogAppDetails(
          appName: appName,
          train: resolvedTrain,
        );
      } catch (_) {
        final altTrain = resolvedTrain == 'community' ? 'stable' : 'community';
        return repository.fetchCatalogAppDetails(
          appName: appName,
          train: altTrain,
        );
      }
    }

    final results = await Future.wait<dynamic>([
      fetchDetails(),
      repository.fetchAppGpuChoices(),
    ]);
    final details = results[0] as CatalogAppDetailsDto;
    final gpus = results[1] as Map<String, dynamic>;
    return catalogSchemaExtractor.extract(
      details,
      nativeWebUiUri: _snapshot?.endpoint.nativeWebUiUri,
      usedPorts: _snapshot?.usedAppPorts ?? const {},
      gpuChoices: gpus,
    );
  }

  Stream<TrueNasJobProgress> syncOfficialCatalog() async* {
    await for (final p in repository.syncOfficialCatalog()) {
      yield p;
      if (p.isSuccess) {
        unawaited(loadOfficialCatalog(forceRefresh: true));
      }
    }
  }

  Stream<TrueNasJobProgress> installCatalogApp({
    required String appName,
    required String catalogApp,
    String train = 'stable',
    String version = 'latest',
    required Map<String, dynamic> values,
    List<String> grantAclMountPaths = const [],
  }) {
    return repository.installCatalogApp(
      appName: appName,
      catalogApp: catalogApp,
      train: train,
      version: version,
      values: values,
      grantAclMountPaths: grantAclMountPaths,
    );
  }

  Future<AppUpgradeSummaryDto?> fetchAppUpgradeSummary(
    String appName, {
    String appVersion = 'latest',
  }) =>
      repository.fetchAppUpgradeSummary(appName, appVersion: appVersion);

  Future<List<String>> fetchAppRollbackVersions(String appName) =>
      repository.fetchAppRollbackVersions(appName);

  Stream<TrueNasJobProgress> rollbackApp({
    required String appName,
    required String appVersion,
    bool rollbackSnapshot = true,
  }) =>
      repository.rollbackApp(
        appName: appName,
        appVersion: appVersion,
        rollbackSnapshot: rollbackSnapshot,
      );

  Stream<TrueNasJobProgress> convertAppToCustom(String appName) =>
      repository.convertAppToCustom(appName);

  Future<Map<String, dynamic>> fetchAppConfig(String appName) =>
      repository.fetchAppConfig(appName);

  Future<DiskThermalStatsDto?> fetchDiskThermalStats(String diskName) =>
      repository.fetchDiskThermalStats(diskName);

  Stream<TrueNasJobProgress> updateAppConfig({
    required String appName,
    required Map<String, dynamic> payload,
  }) =>
      repository.updateAppConfig(appName: appName, payload: payload);

  Future<List<OutdatedAppImageDto>> checkOutdatedAppImages(
    String appName,
  ) async {
    final gen = _sessionGeneration;
    final outdated = await repository.fetchOutdatedAppImages(appName);
    if (gen != _sessionGeneration || _disposed) return outdated;
    _outdatedImagesByApp[appName] = outdated;
    notifyListeners();
    return outdated;
  }

  Stream<TrueNasJobProgress> pullAppImagesAndRedeploy(
    String appName, {
    bool redeploy = true,
  }) async* {
    await for (final p in repository.pullAppImagesAndRedeploy(
      appName,
      redeploy: redeploy,
    )) {
      yield p;
      if (p.isSuccess) {
        _outdatedImagesByApp.remove(appName);
        notifyListeners();
      }
    }
  }

  Future<List<ContainerInfoDto>> fetchAppContainers(String appName) =>
      repository.fetchAppContainers(appName);

  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  }) =>
      repository.subscribeContainerLogs(
        appName: appName,
        containerId: containerId,
        tailLines: tailLines,
      );

  // --- v0.6 Third-Party x-casaos External Stores (Zero Default Startup Network) ---

  List<ExternalAppStoreSource> get externalStoreSources =>
      externalStoreService.sources;

  List<ExternalStoreAppEntry> get externalStoreApps =>
      externalStoreService.allCachedApps;

  Future<void> loadExternalStoresCache() async {
    await externalStoreService.loadLocalCache();
    notifyListeners();
  }

  Future<ExternalAppStoreSource> addOrSyncExternalStore({
    required String id,
    required String name,
    required String zipUrl,
    String mirrorPrefix = '',
    List<int>? overrideZipBytes,
  }) async {
    final synced = await externalStoreService.addOrSyncSource(
      id: id,
      name: name,
      zipUrl: zipUrl,
      mirrorPrefix: mirrorPrefix,
      overrideZipBytes: overrideZipBytes,
    );
    notifyListeners();
    return synced;
  }

  Future<void> removeExternalStore(String sourceId) async {
    await externalStoreService.removeSource(sourceId);
    notifyListeners();
  }

  Stream<TrueNasJobProgress> deployAdaptedComposeApp({
    required String appName,
    required String composeYaml,
    List<String> grantAclMountPaths = const [],
  }) {
    return repository.deployCustomComposeApp(
      appName: appName,
      composeYaml: composeYaml,
      grantAclMountPaths: grantAclMountPaths,
    );
  }

  ExecutionPlan buildPoolScrubPlan(PoolDto pool) =>
      repository.buildPoolScrubPlan(pool);

  Stream<TrueNasJobProgress> startPoolScrub(int poolId) =>
      repository.startPoolScrub(poolId);

  ExecutionPlan buildRebootSystemPlan(String hostname) =>
      repository.buildRebootSystemPlan(hostname);

  Future<void> rebootSystem() => repository.rebootSystem();

  ExecutionPlan buildShutdownSystemPlan(String hostname) =>
      repository.buildShutdownSystemPlan(hostname);

  Future<void> shutdownSystem() => repository.shutdownSystem();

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

  @override
  void dispose() {
    _disposed = true;
    _stopRealtimeListeners();
    super.dispose();
  }
}
