part of 'dashboard_view_model.dart';

mixin _DashboardViewModelActions on _DashboardViewModelBase {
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

  // --- Opt-In Third-Party External App Stores ---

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

}
