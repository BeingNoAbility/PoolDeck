import 'dart:async';
import 'dart:io';

import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

extension DashboardViewModelActions on DashboardViewModel {
  Future<bool> openNativeWebUi([Uri? overrideUri]) {
    final target = overrideUri ?? snapshot?.endpoint.nativeWebUiUri;
    if (target == null) return Future.value(false);
    return osBridge.openNativeWebUi(target);
  }

  /// Opens a validated external HTTP/HTTPS link (e.g. official TrueNAS docs or
  /// tutorial search) in the user's system browser via [osBridge].
  Future<bool> openExternalUrl(Uri uri) => osBridge.openNativeWebUi(uri);

  /// Launches the OS SMB mounter using an authorized family SMB username
  /// (never `truenas_admin`, which TrueNAS disables for SMB logins by default).
  Future<bool> mountSmbShare(
    String shareName, {
    DatasetSpaceSummary? space,
  }) {
    final host = snapshot?.endpoint.displayHost;
    if (host == null) return Future.value(false);
    String? smbUsername;
    final members = snapshot?.familyMembers ?? const <NasUserDto>[];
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
      host: EndpointAddress.extractHost(host),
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
    return storageRepository.createPool(
      name: name,
      profile: profile,
      selectedDisks: selectedDisks,
    );
  }

  Stream<TrueNasJobProgress> wipeDisk(String diskName) {
    return storageRepository.wipeDisk(diskName);
  }

  Future<NasUserDto> createFamilyMember({
    required String username,
    required String fullName,
    required String password,
  }) async {
    final user = await storageRepository.createFamilyMember(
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
    await storageRepository.updateFamilyUserPassword(
      userId: userId,
      newPassword: newPassword,
    );
  }

  Future<void> deleteFamilyMember(int userId) async {
    await storageRepository.deleteFamilyUser(userId);
    await refresh(forceRefresh: true);
  }

  Future<void> deleteManagedSpace(DatasetSpaceSummary space) async {
    await storageRepository.deleteManagedSpace(space);
    await refresh(forceRefresh: true);
  }

  Stream<TrueNasJobProgress> createSharedSpace(ShareSpaceRequest request) {
    return storageRepository.createSharedSpace(request);
  }

  Stream<TrueNasJobProgress> updateSpacePermissions({
    required DatasetSpaceSummary space,
    required Map<int, FamilyAccessLevel> accessByUid,
  }) {
    return storageRepository.updateSpacePermissions(
      space: space,
      accessByUid: accessByUid,
    );
  }

  FamilyConnectionCard? buildFamilyConnectionCard({
    required String shareName,
    String? suggestedUsername,
  }) {
    final profile = snapshot?.serverProfile;
    if (profile == null) return null;
    return shareSpaceUseCase.buildFamilyConnectionCard(
      shareName: shareName,
      profile: profile,
      suggestedUsername: suggestedUsername,
    );
  }

  // --- M3 Time Machine & Disk Replacement Commands ---

  Future<SnapshotTimeMachineState> fetchDatasetTimeMachine(String dataset) {
    return storageRepository.timeMachine.fetchDatasetTimeMachine(dataset);
  }

  Future<SnapshotDto> createManualSnapshot({
    required String dataset,
    required String name,
  }) {
    return storageRepository.timeMachine.createManualSnapshot(dataset: dataset, name: name);
  }

  Future<void> applyTimeMachinePreset({
    required String dataset,
    required TimeMachinePreset preset,
    required List<SnapshotTaskDto> existingTasks,
  }) {
    return storageRepository.timeMachine.applyTimeMachinePreset(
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
    final dst = await storageRepository.timeMachine.cloneSnapshotToRecoverySpace(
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
    await storageRepository.timeMachine.rollbackSnapshot(snapshotId: snapshotId, force: force);
    await refresh();
  }

  Future<void> deleteSnapshot(String snapshotId) async {
    await storageRepository.timeMachine.deleteSnapshot(snapshotId);
    await refresh();
  }

  Future<void> offlinePoolDisk({
    required int poolId,
    required String label,
  }) async {
    await storageRepository.offlinePoolDisk(poolId: poolId, label: label);
    await refresh();
  }

  Stream<TrueNasJobProgress> replacePoolDisk({
    required int poolId,
    required String label,
    required String newDiskIdentifier,
    bool force = false,
  }) {
    return storageRepository.replacePoolDisk(
      poolId: poolId,
      label: label,
      newDiskIdentifier: newDiskIdentifier,
      force: force,
    );
  }

  // --- M4 Curated Apps & Tailscale Remote Commands ---

  Stream<TrueNasJobProgress> configureAppsPool(String poolName) {
    return appsRepository.configureAppsPool(poolName);
  }

  Stream<TrueNasJobProgress> deployCustomComposeApp({
    required String appName,
    required String composeYaml,
    String? grantServiceUidMountPath,
    int? serviceRunAsUid,
    int? serviceRunAsGid,
    String? persistSyncthingApiKeyOnSuccess,
  }) async* {
    var persistedKey = false;
    await for (final progress in appsRepository.deployCustomComposeApp(
      appName: appName,
      composeYaml: composeYaml,
      grantServiceUidMountPath: grantServiceUidMountPath,
      serviceRunAsUid: serviceRunAsUid,
      serviceRunAsGid: serviceRunAsGid,
    )) {
      if (!persistedKey &&
          progress.isSuccess &&
          persistSyncthingApiKeyOnSuccess != null &&
          persistSyncthingApiKeyOnSuccess.isNotEmpty) {
        persistedKey = true;
        await saveSyncthingApiKey(persistSyncthingApiKeyOnSuccess);
      }
      yield progress;
    }
  }

  Stream<TrueNasJobProgress> startApp(String appName) {
    return appsRepository.startApp(appName);
  }

  Stream<TrueNasJobProgress> stopApp(String appName) {
    return appsRepository.stopApp(appName);
  }

  Stream<TrueNasJobProgress> redeployApp(String appName) {
    return appsRepository.redeployApp(appName);
  }

  bool get supportsBulkAppUpgrade =>
      sessionRepository.capabilities.supportsBulkAppUpgrade;

  Stream<TrueNasJobProgress> upgradeApp(String appName) {
    return appsRepository.upgradeApp(appName);
  }

  ExecutionPlan planUpgradeAppsBulk(List<String> appNames) {
    return appsRepository.planUpgradeAppsBulk(appNames);
  }

  Stream<TrueNasJobProgress> upgradeAppsBulk(List<String> appNames) {
    return appsRepository.upgradeAppsBulk(appNames);
  }

  Future<List<String>> fetchAppContainerIds(String appName) {
    return appsRepository.fetchAppContainerIds(appName);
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
        message: unwrapPoolDeckErrorMessage(e),
      );
    }
  }

  Stream<TrueNasJobProgress> deleteApp(
    String appName, {
    bool removeImages = false,
    bool forceRemoveCustomApp = false,
  }) {
    return appsRepository.deleteApp(
      appName,
      removeImages: removeImages,
      forceRemoveCustomApp: forceRemoveCustomApp,
    );
  }

  Future<void> saveRemoteEndpoint({
    required String remoteHost,
    int remotePort = 443,
  }) async {
    await sessionRepository.updateActiveRemoteEndpoint(
      remoteHost: remoteHost,
      remotePort: remotePort,
    );
    await refresh(forceRefresh: true);
  }


  Future<CatalogLightFormPlan> fetchOfficialCatalogFormPlan({
    required String appName,
    String? train,
  }) async {
    // Prefer the live train reported by `app.available` (e.g. `community` for
    // jellyfin/immich/qbittorrent, `stable` for syncthing) so train promotions
    // upstream in TrueNAS never break direct installs.
    String resolvedTrain = train?.trim() ?? '';
    for (final item in auxState.catalogApps) {
      if (item.name == appName) {
        resolvedTrain = item.train;
        break;
      }
    }
    if (resolvedTrain.isEmpty) resolvedTrain = 'community';

    Future<CatalogAppDetailsDto> fetchDetails() async {
      try {
        return await appsRepository.fetchCatalogAppDetails(
          appName: appName,
          train: resolvedTrain,
        );
      } catch (_) {
        final altTrain = resolvedTrain == 'community' ? 'stable' : 'community';
        return appsRepository.fetchCatalogAppDetails(
          appName: appName,
          train: altTrain,
        );
      }
    }

    final results = await Future.wait<dynamic>([
      fetchDetails(),
      appsRepository.fetchAppGpuChoices(),
    ]);
    final details = results[0] as CatalogAppDetailsDto;
    final gpus = results[1] as Map<String, dynamic>;
    return catalogSchemaExtractor.extract(
      details,
      nativeWebUiUri: snapshot?.endpoint.nativeWebUiUri,
      usedPorts: snapshot?.usedAppPorts ?? const {},
      gpuChoices: gpus,
    );
  }

  Stream<TrueNasJobProgress> syncOfficialCatalog() async* {
    await for (final p in appsRepository.syncOfficialCatalog()) {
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
    return appsRepository.installCatalogApp(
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
      appsRepository.fetchAppUpgradeSummary(appName, appVersion: appVersion);

  Future<List<String>> fetchAppRollbackVersions(String appName) =>
      appsRepository.fetchAppRollbackVersions(appName);

  Stream<TrueNasJobProgress> rollbackApp({
    required String appName,
    required String appVersion,
    bool rollbackSnapshot = true,
  }) =>
      appsRepository.rollbackApp(
        appName: appName,
        appVersion: appVersion,
        rollbackSnapshot: rollbackSnapshot,
      );

  Stream<TrueNasJobProgress> convertAppToCustom(String appName) =>
      appsRepository.convertAppToCustom(appName);

  Future<Map<String, dynamic>> fetchAppConfig(String appName) =>
      appsRepository.fetchAppConfig(appName);

  Future<DiskThermalStatsDto?> fetchDiskThermalStats(String diskName) =>
      storageRepository.fetchDiskThermalStats(diskName);

  Stream<TrueNasJobProgress> updateAppConfig({
    required String appName,
    required Map<String, dynamic> payload,
  }) =>
      appsRepository.updateAppConfig(appName: appName, payload: payload);

  Future<List<OutdatedAppImageDto>> checkOutdatedAppImages(
    String appName,
  ) async {
    final gen = sessionGeneration;
    final outdated = await appsRepository.fetchOutdatedAppImages(appName);
    if (!isCurrentGeneration(gen)) return outdated;
    auxState.outdatedImagesByApp[appName] = outdated;
    safeNotifyListeners();
    return outdated;
  }

  Stream<TrueNasJobProgress> pullAppImagesAndRedeploy(
    String appName, {
    bool redeploy = true,
  }) async* {
    await for (final p in appsRepository.pullAppImagesAndRedeploy(
      appName,
      redeploy: redeploy,
    )) {
      yield p;
      if (p.isSuccess) {
        auxState.outdatedImagesByApp.remove(appName);
        notifyStateChanged();
      }
    }
  }

  Future<List<ContainerInfoDto>> fetchAppContainers(String appName) =>
      appsRepository.fetchAppContainers(appName);

  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  }) =>
      appsRepository.subscribeContainerLogs(
        appName: appName,
        containerId: containerId,
        tailLines: tailLines,
      );

  // --- Opt-In Third-Party External App Stores ---

  List<ExternalAppStoreSource> get externalStoreSources =>
      externalStoreService.sources;

  List<ExternalStoreAppEntry> get externalStoreApps =>
      externalStoreService.allCachedApps;

  Future<void> loadExternalStoresCache() async {
    await externalStoreService.loadLocalCache();
    notifyStateChanged();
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
    notifyStateChanged();
    return synced;
  }

  Future<void> removeExternalStore(String sourceId) async {
    await externalStoreService.removeSource(sourceId);
    notifyStateChanged();
  }

  Stream<TrueNasJobProgress> deployAdaptedComposeApp({
    required String appName,
    required String composeYaml,
    List<String> grantAclMountPaths = const [],
  }) {
    return appsRepository.deployCustomComposeApp(
      appName: appName,
      composeYaml: composeYaml,
      grantAclMountPaths: grantAclMountPaths,
    );
  }

  SingleRpcCommand<void> scrubPoolOp(PoolDto pool) =>
      storageRepository.scrubPoolOp(pool);

  Future<T> runStorageOperation<T>(NasOperation<T> op) =>
      storageRepository.runOperation(op);

  ExecutionPlan buildPoolScrubPlan(PoolDto pool) =>
      storageRepository.buildPoolScrubPlan(pool);

  Stream<TrueNasJobProgress> startPoolScrub(int poolId) =>
      storageRepository.startPoolScrub(poolId);

  ExecutionPlan buildRebootSystemPlan(String hostname) =>
      snapshotRepository.buildRebootSystemPlan(hostname);

  Future<void> rebootSystem() => snapshotRepository.rebootSystem();

  ExecutionPlan buildShutdownSystemPlan(String hostname) =>
      snapshotRepository.buildShutdownSystemPlan(hostname);

  Future<void> shutdownSystem() => snapshotRepository.shutdownSystem();

}
