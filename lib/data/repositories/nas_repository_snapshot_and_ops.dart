part of 'nas_repository.dart';

mixin _NasRepositorySnapshotAndOps on _NasRepositoryBase {
  /// Fetches a complete, Single-Source-of-Truth snapshot directly from TrueNAS.
  ///
  /// Pass [includeOfficialUpdate] = `false` (used by UI `DashboardViewModel`)
  /// to render core NAS health immediately and fetch updates asynchronously.
  Future<DashboardSnapshot> fetchDashboardSnapshot({
    bool includeOfficialUpdate = false,
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to a TrueNAS server.');
    }

    final results = await Future.wait<dynamic>([
      adapter.fetchSystemInfo(),
      adapter.fetchPools(),
      adapter.fetchDisks(),
      adapter.fetchDatasets(),
      adapter.fetchSmbShares(),
      adapter.fetchAlerts(),
      includeOfficialUpdate
          ? fetchOfficialUpdateCached()
          : Future<UpdateAvailabilityDto?>.value(
              _cachedOfficialUpdateServerId == profile.id
                  ? _cachedOfficialUpdate
                  : null,
            ),
      adapter.fetchLocalUsers().catchError((_) => const <NasUserDto>[]),
      adapter
          .fetchDockerStatus()
          .then<DockerStatusDto?>((v) => v)
          .catchError((_) => null),
      adapter.fetchInstalledApps().catchError((_) => const <InstalledAppDto>[]),
      adapter.fetchUsedAppPorts().catchError((_) => const <int>{}),
      adapter.fetchServices().catchError((_) => const <ServiceStatusDto>[]),
      adapter.fetchSnapshotTasks().catchError((_) => const <SnapshotTaskDto>[]),
      adapter.fetchScrubTasks().catchError((_) => const <ScrubTaskDto>[]),
      adapter
          .fetchUpsStatus()
          .then<UpsStatusDto?>((v) => v)
          .catchError((_) => null),
      adapter
          .fetchReplications()
          .catchError((_) => const <ReplicationSummaryDto>[]),
      adapter
          .fetchCloudSyncs()
          .catchError((_) => const <CloudSyncSummaryDto>[]),
      adapter.fetchVms().catchError((_) => const <VmSummaryDto>[]),
      adapter
          .fetchSecurityPosture()
          .then<SecurityPostureDto?>((v) => v)
          .catchError((_) => null),
      adapter
          .fetchSystemPulse()
          .then<SystemMetricsPulseDto?>((v) => v)
          .catchError((_) => null),
    ]);

    final systemInfo = results[0] as SystemInfoDto;
    final rawPools = results[1] as List<PoolDto>;
    final disks = results[2] as List<DiskDto>;
    final rawDatasets = results[3] as List<DatasetDto>;
    final smbShares = results[4] as List<SmbShareDto>;
    final alerts = results[5] as List<AlertDto>;
    final officialUpdate = results[6] as UpdateAvailabilityDto?;
    final localUsers = results[7] as List<NasUserDto>;
    final dockerStatus = results[8] as DockerStatusDto?;
    final installedApps = results[9] as List<InstalledAppDto>;
    final usedAppPorts = results[10] as Set<int>;
    final services = results[11] as List<ServiceStatusDto>;
    final snapshotTasks = results[12] as List<SnapshotTaskDto>;
    final scrubTasks = results[13] as List<ScrubTaskDto>;
    final upsStatus = results[14] as UpsStatusDto?;
    final replications = results[15] as List<ReplicationSummaryDto>;
    final cloudSyncs = results[16] as List<CloudSyncSummaryDto>;
    final vms = results[17] as List<VmSummaryDto>;
    final securityPosture = results[18] as SecurityPostureDto?;
    final rawPulse = results[19] as SystemMetricsPulseDto?;
    final systemPulse = rawPulse != null
        ? rawPulse.withSystemInfo(systemInfo)
        : SystemMetricsPulseDto(
            loadAvg: systemInfo.loadAvg,
            memTotalBytes: systemInfo.physMemBytes,
          );
    final familyUsers = localUsers
        .where((u) => !u.builtin && !u.isAdmin && !u.isPrivilegedAccount)
        .toList();

    // Index root pool datasets (e.g. `tank`) so PoolSummary reports effective
    // post-parity usable capacity matching SMB & the Pool Wizard.
    final rootDatasetByPool = <String, DatasetDto>{};
    for (final ds in rawDatasets) {
      if (!ds.name.contains('/')) {
        rootDatasetByPool[ds.name] = ds;
      }
    }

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

    // Separate ZVOL block devices from filesystem datasets.
    // Keep internal `ix-apps`/`.system` datasets in read-only protected state
    // so All-Datasets Tree can isolate them cleanly into its collapsed System
    // Internal Datasets group (never exposed in Shared-First or mount pickers).
    final zvols = <DatasetDto>[];
    final filesystemDatasets = <DatasetDto>[];
    for (final ds in rawDatasets) {
      final isRootPool = !ds.name.contains('/');
      if (isRootPool) continue;
      if (ds.isZvol) {
        zvols.add(ds);
      } else {
        filesystemDatasets.add(ds);
      }
    }

    // Match every SMB share to its deepest matching filesystem mountpoint
    // (supporting exact dataset shares, multi-shares, subdirectory shares, and
    // shares placed directly beneath a pool root dataset).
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

    // Performance optimization: ONLY fetch `filesystem.getacl` eagerly for
    // datasets that back at least one SMB share, are unlocked, and have a valid
    // mounted path (not 'none'/'legacy'), using bounded concurrency (6) so
    // 30+ dataset NAS systems load in ~5ms instead of N+1 sequential calls.
    // Non-SMB datasets can load ACL lazily on demand via [hydrateDatasetAcl].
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
        chunk.map((ds) => adapter.fetchAcl(ds.mountpoint)),
      );
      for (var j = 0; j < chunk.length; j++) {
        aclByDatasetId[chunk[j].id] = fetched[j];
      }
    }

    final familyUids = familyUsers.map((u) => u.uid).toSet();
    final datasetSummaries = <DatasetSpaceSummary>[];
    for (final ds in filesystemDatasets) {
      final attachedShares = sharesByDatasetId[ds.id] ?? const <SmbShareDto>[];
      final dsMount = normMount(ds.mountpoint);
      final directShare = attachedShares.cast<SmbShareDto?>().firstWhere(
            (s) => s != null && normMount(s.path) == dsMount,
            orElse: () => attachedShares.isNotEmpty ? attachedShares.first : null,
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

    _lastDatasetSummaries = List<DatasetSpaceSummary>.unmodifiable(
      datasetSummaries,
    );

    return DashboardSnapshot(
      serverProfile: _activeProfile ?? profile,
      endpoint: _activeEndpoint ?? endpoint,
      systemInfo: systemInfo,
      adapterName: adapter.capabilities.adapterName,
      pools: poolSummaries,
      disks: disks,
      datasets: datasetSummaries,
      alerts: alerts,
      localUsers: localUsers,
      officialUpdate: officialUpdate,
      dockerStatus: dockerStatus,
      installedApps: installedApps,
      usedAppPorts: usedAppPorts,
      services: services,
      snapshotTasks: snapshotTasks,
      zvols: zvols,
      allSmbShares: smbShares,
      scrubTasks: scrubTasks,
      upsStatus: upsStatus,
      replications: replications,
      cloudSyncs: cloudSyncs,
      vms: vms,
      securityPosture: securityPosture,
      systemPulse: systemPulse,
      fetchedAt: DateTime.now(),
    );
  }

  /// Lightweight read-only telemetry poll (1 single `reporting.get_data` RPC)
  /// powering fast System Pulse updates without re-fetching pools, disks,
  /// datasets, ACLs, shares, apps, or VMs.
  Future<SystemMetricsPulseDto?> fetchLiveSystemPulse({
    SystemInfoDto? fallbackSystemInfo,
    bool incremental = true,
  }) async {
    final adapter = _adapter;
    if (adapter == null || !rpcClient.isConnected) return null;
    final rawPulse = await adapter.fetchSystemPulse(incremental: incremental);
    if (rawPulse == null) return null;
    return fallbackSystemInfo != null
        ? rawPulse.withSystemInfo(fallbackSystemInfo)
        : rawPulse;
  }

  /// Lazily loads `filesystem.getacl` for a dataset (e.g. a non-SMB dataset
  /// selected in the detail inspector) and re-evaluates its guardrail & family
  /// access map.
  Future<DatasetSpaceSummary> hydrateDatasetAcl({
    required DatasetSpaceSummary summary,
    required List<NasUserDto> localUsers,
  }) async {
    final adapter = _adapter;
    final endpoint = _activeEndpoint;
    final ds = summary.dataset;
    final mp = ds.mountpoint.trim();
    if (adapter == null ||
        endpoint == null ||
        ds.locked ||
        mp.isEmpty ||
        mp == 'none' ||
        mp == 'legacy' ||
        !mp.startsWith('/')) {
      return summary;
    }
    final acl = await adapter.fetchAcl(mp);
    final familyUsers = localUsers
        .where((u) => !u.builtin && !u.isAdmin && !u.isPrivilegedAccount)
        .toList();
    final guardrail = guardrailEvaluator.evaluateDataset(
      dataset: ds,
      acl: acl,
      smbShare: summary.smbShare,
      baseWebUiUri: endpoint.nativeWebUiUri,
      familyUserUids: familyUsers.map((u) => u.uid).toSet(),
    );
    final decodedAccess = guardrail.isReadOnly
        ? const <int, FamilyAccessLevel>{}
        : shareSpaceUseCase.aclCompiler.decodeFromAcl(
            acl: acl,
            familyUsers: familyUsers,
          );
    return DatasetSpaceSummary(
      dataset: ds,
      smbShare: summary.smbShare,
      smbShares: summary.smbShares,
      guardrail: guardrail,
      familyAccess: decodedAccess,
      acl: acl,
    );
  }


  ExecutionPlan buildPoolScrubPlan(PoolDto pool) {
    return ExecutionPlan(
      title: 'Start Storage Pool Scrub (${pool.name})',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanPoolScrubTitle,
        {'p0': pool.name},
      ),
      summary:
          'Starts an online ZFS Scrub check on pool "${pool.name}" to verify every data block checksum and automatically heal silent bit-rot using redundancy.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanPoolScrubSummary,
        {'p0': pool.name},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Start online ZFS Scrub on pool "${pool.name}"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanPoolScrubStep,
            {'p0': pool.name},
          ),
          rpcMethod: 'pool.scrub',
          rpcParamsPreview: [pool.id, 'START'],
        ),
      ],
      warnings: const [
        'Scrub runs safely in the background without taking shares offline, though disk activity may increase temporarily.',
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanPoolScrubWarn),
      ],
    );
  }

  Stream<TrueNasJobProgress> startPoolScrub(int poolId) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(const TrueNasConnectionException('Not connected.'));
    }
    return adapter.startPoolScrub(poolId);
  }

  ExecutionPlan buildRebootSystemPlan(String hostname) {
    return ExecutionPlan(
      title: 'Reboot TrueNAS Server ($hostname)',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRebootTitle,
        {'p0': hostname},
      ),
      summary:
          'Gracefully stops shares and Docker apps, flushes ZFS caches, and restarts "$hostname".',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRebootSummary,
        {'p0': hostname},
      ),
      steps: const [
        ExecutionStep(
          plainTitle: 'Reboot TrueNAS server',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanRebootStep,
          ),
          rpcMethod: 'system.reboot',
          rpcParamsPreview: ['PoolDeck admin reboot'],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'All SMB file shares, apps, and active connections will drop for 1–3 minutes while TrueNAS restarts.',
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanRebootWarn),
      ],
    );
  }

  Future<void> rebootSystem() async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected.');
    }
    await adapter.rebootSystem();
  }

  ExecutionPlan buildShutdownSystemPlan(String hostname) {
    return ExecutionPlan(
      title: 'Shut Down TrueNAS Server ($hostname)',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanShutdownTitle,
        {'p0': hostname},
      ),
      summary:
          'Gracefully stops all services and powers off "$hostname". Physical access or Wake-on-LAN / IPMI will be required to turn it back on.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanShutdownSummary,
        {'p0': hostname},
      ),
      steps: const [
        ExecutionStep(
          plainTitle: 'Power off TrueNAS server',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanShutdownStep,
          ),
          rpcMethod: 'system.shutdown',
          rpcParamsPreview: ['PoolDeck admin shutdown'],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'Once powered off, PoolDeck cannot wake the NAS remotely unless you have IPMI / Wake-on-LAN.',
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanShutdownWarn),
      ],
    );
  }

  Future<void> shutdownSystem() async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected.');
    }
    await adapter.shutdownSystem();
  }

  /// Lazily loads extended read-only system audit telemetry for Config Vault
  /// without adding latency to the primary Overview dashboard refresh.
  Future<DeepAuditContextDto> fetchDeepAuditContext() async {
    final adapter = _adapter;
    if (adapter == null) return const DeepAuditContextDto();
    return adapter.fetchDeepAuditContext();
  }

  /// Lazily loads 24h temperature aggregates & thermal alerts for a single
  /// physical drive when the user opens Drive Hardware Details.
  Future<DiskThermalStatsDto?> fetchDiskThermalStats(String diskName) async {
    final adapter = _adapter;
    if (adapter == null) return null;
    return adapter.fetchDiskThermalStats(diskName);
  }

  Future<ConfigAuditSnapshot> captureAndSaveAuditSnapshot(
    DashboardSnapshot snapshot, {
    DeepAuditContextDto? deepAudit,
  }) async {
    final effectiveDeep = deepAudit ?? await fetchDeepAuditContext();
    final audit = configAuditUseCase.captureSnapshot(
      snapshot,
      snapshotTasks: snapshot.snapshotTasks,
      services: snapshot.services,
      deepAudit: effectiveDeep,
    );
    await configVaultService.saveAuditSnapshot(audit);
    return audit;
  }

  Future<void> revokeActiveDeviceApiKey() async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final keyId = profile?.apiKeyId;
    if (adapter == null ||
        profile == null ||
        keyId == null ||
        profile.isDemo ||
        isReadOnlySession) {
      return;
    }
    try {
      await adapter.revokeApiKey(keyId);
    } catch (_) {
      // Ignore if already revoked server-side.
    }
    await vaultService.deleteApiKey(profile.id);
  }

  Future<List<Map<String, dynamic>>> fetchRecentJobs({int limit = 25}) async {
    if (!isConnected) return const [];
    final raw = await rpcClient.call(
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
    if (!isConnected || isReadOnlySession) {
      throw const TrueNasConnectionException(
        'Cannot abort jobs in Read-Only or disconnected state.',
      );
    }
    await rpcClient.call('core.job_abort', [jobId]);
  }

  Future<void> dismissAllAlerts(Iterable<String> uuids) async {
    for (final uuid in uuids) {
      await dismissAlert(uuid);
    }
  }

  Future<void> disconnect({bool revokeApiKey = false}) async {
    if (revokeApiKey) {
      await revokeActiveDeviceApiKey();
    }
    rpcClient.readOnlyEnforced = false;
    await rpcClient.disconnect();
    _clearActiveSessionState();
  }
}
