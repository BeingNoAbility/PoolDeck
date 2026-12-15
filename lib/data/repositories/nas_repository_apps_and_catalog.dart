part of 'nas_repository.dart';

mixin _NasRepositoryAppsAndCatalog on _NasRepositoryBase {
  Stream<TrueNasJobProgress> deployCustomComposeApp({
    required String appName,
    required String composeYaml,
    String? grantServiceUidMountPath,
    List<String> grantAclMountPaths = const [],
    int? serviceRunAsUid,
    int? serviceRunAsGid,
  }) async* {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    final allAclPaths = <String>{
      if (grantServiceUidMountPath != null &&
          grantServiceUidMountPath.startsWith('/mnt/'))
        grantServiceUidMountPath,
      for (final p in grantAclMountPaths)
        if (p.trim().startsWith('/mnt/')) p.trim(),
    };
    final effectiveUid = serviceRunAsUid ?? (grantAclMountPaths.isNotEmpty ? 568 : null);
    if (effectiveUid != null && allAclPaths.isNotEmpty) {
      for (final p in allAclPaths) {
        yield TrueNasJobProgress(
          jobId: 0,
          method: 'filesystem.setacl',
          state: 'RUNNING',
          percent: 15,
          description:
              'Granting app service account (UID $effectiveUid) access to $p...',
        );
        await grantServiceUidAccessToSpace(
          mountPath: p,
          uid: effectiveUid,
          gid: serviceRunAsGid ?? effectiveUid,
        );
      }
    }
    yield* adapter.createCustomComposeApp(
      appName: appName,
      composeYaml: composeYaml,
    );
  }

  Stream<TrueNasJobProgress> startApp(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.startApp(appName);
  }

  Stream<TrueNasJobProgress> stopApp(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.stopApp(appName);
  }

  Stream<TrueNasJobProgress> redeployApp(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.redeployApp(appName);
  }

  Stream<TrueNasJobProgress> upgradeApp(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.upgradeApp(appName);
  }

  ExecutionPlan planUpgradeAppsBulk(List<String> appNames) {
    final clean = appNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final joined = clean.join(', ');
    return ExecutionPlan(
      title: 'Bulk Upgrade ${clean.length} TrueNAS Apps',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanBulkUpgradeTitle,
        {'p0': '${clean.length}'},
      ),
      summary:
          'Sequentially upgrades $joined via official TrueNAS 27.0+ app.upgrade_bulk job with a single consolidated status alert.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanBulkUpgradeSummary,
        {'p0': joined},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Upgrade ${clean.length} application(s): $joined',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanBulkUpgradeStep,
            {'p0': '${clean.length}', 'p1': joined},
          ),
          rpcMethod: 'app.upgrade_bulk',
          rpcParamsPreview: [
            [
              for (final name in clean)
                {
                  'app_name': name,
                  'options': const {'app_version': 'latest'},
                },
            ],
          ],
        ),
      ],
      warnings: const [
        'Each app briefly restarts while pulling its latest container image; persistent volumes stay intact.',
      ],
    );
  }

  Stream<TrueNasJobProgress> upgradeAppsBulk(List<String> appNames) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.upgradeAppsBulk(appNames);
  }

  Future<List<String>> fetchAppContainerIds(String appName) async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchAppContainerIds(appName);
  }

  // --- Official TrueNAS Catalog, Full App Lifecycle & Container Logs ---

  Future<List<String>> fetchAppCategories() async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchAppCategories();
  }

  Future<List<CatalogAppSummaryDto>> fetchCatalogApps() async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.fetchCatalogApps();
  }

  Future<CatalogAppDetailsDto> fetchCatalogAppDetails({
    required String appName,
    String train = 'stable',
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.fetchCatalogAppDetails(appName: appName, train: train);
  }

  Stream<TrueNasJobProgress> syncOfficialCatalog() {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.syncCatalog();
  }

  Future<Map<String, dynamic>> fetchAppGpuChoices() async {
    final adapter = _adapter;
    if (adapter == null) return const {};
    return adapter.fetchAppGpuChoices();
  }

  /// Installs an official TrueNAS Catalog app, automatically granting non-root
  /// `apps` (`UID 568`) inherited NFSv4 access to any mounted PoolDeck spaces.
  Stream<TrueNasJobProgress> installCatalogApp({
    required String appName,
    required String catalogApp,
    String train = 'stable',
    String version = 'latest',
    required Map<String, dynamic> values,
    List<String> grantAclMountPaths = const [],
  }) async* {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    for (final rawPath in grantAclMountPaths) {
      final path = rawPath.trim();
      if (!path.startsWith('/mnt/')) continue;
      yield TrueNasJobProgress(
        jobId: 0,
        method: 'filesystem.setacl',
        state: 'RUNNING',
        percent: 12,
        description:
            'Granting app service account (UID 568) access to $path...',
      );
      await grantServiceUidAccessToSpace(mountPath: path, uid: 568, gid: 568);
    }
    yield* adapter.createCatalogApp(
      appName: appName,
      catalogApp: catalogApp,
      train: train,
      version: version,
      values: values,
    );
  }

  Future<AppUpgradeSummaryDto?> fetchAppUpgradeSummary(
    String appName, {
    String appVersion = 'latest',
  }) async {
    final adapter = _adapter;
    if (adapter == null) return null;
    return adapter.fetchAppUpgradeSummary(appName, appVersion: appVersion);
  }

  Future<List<String>> fetchAppRollbackVersions(String appName) async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchAppRollbackVersions(appName);
  }

  Stream<TrueNasJobProgress> rollbackApp({
    required String appName,
    required String appVersion,
    bool rollbackSnapshot = true,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.rollbackApp(
      appName: appName,
      appVersion: appVersion,
      rollbackSnapshot: rollbackSnapshot,
    );
  }

  Stream<TrueNasJobProgress> convertAppToCustom(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.convertAppToCustom(appName);
  }

  Future<Map<String, dynamic>> fetchAppConfig(String appName) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.fetchAppConfig(appName);
  }

  Stream<TrueNasJobProgress> updateAppConfig({
    required String appName,
    required Map<String, dynamic> payload,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.updateAppConfig(appName: appName, payload: payload);
  }

  Future<List<OutdatedAppImageDto>> fetchOutdatedAppImages(
    String appName,
  ) async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchOutdatedAppImages(appName);
  }

  Stream<TrueNasJobProgress> pullAppImagesAndRedeploy(
    String appName, {
    bool redeploy = true,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.pullAppImages(appName, redeploy: redeploy);
  }

  Future<List<ContainerInfoDto>> fetchAppContainers(String appName) async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchAppContainers(appName);
  }

  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.subscribeContainerLogs(
      appName: appName,
      containerId: containerId,
      tailLines: tailLines,
    );
  }

  Stream<TrueNasJobProgress> deleteApp(
    String appName, {
    bool removeImages = false,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.deleteApp(appName, removeImages: removeImages);
  }

}
