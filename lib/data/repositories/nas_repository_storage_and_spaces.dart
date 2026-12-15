part of 'nas_repository.dart';

mixin _NasRepositoryStorageAndSpaces on _NasRepositoryBase {
  @override
  Future<void> dismissAlert(String uuid) async {
    final adapter = _adapter;
    if (adapter == null) return;
    await adapter.dismissAlert(uuid);
  }

  ExecutionPlan buildOfficialUpdatePlan(
    UpdateAvailabilityDto update, {
    bool reboot = false,
  }) {
    final newVersion = update.newVersion ?? 'Latest';
    return ExecutionPlan(
      title: 'Apply Official TrueNAS Update ($newVersion)',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpdateTitle,
        {'p0': newVersion},
      ),
      summary:
          'Download and stage the official update directly via TrueNAS middleware without modifying any system partitions.',
      summaryMessage: const LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpdateSummary,
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Download & stage official TrueNAS update package',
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
      warnings: const [
        'Active SMB transfers may briefly pause if you later choose to reboot into the new boot environment.',
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanUpdateWarn),
      ],
    );
  }

  Stream<TrueNasJobProgress> runOfficialUpdate({bool reboot = false}) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.startOfficialUpdate(reboot: reboot);
  }

  // --- M2 Orchestrated Write Operations ---

  Stream<TrueNasJobProgress> createPool({
    required String name,
    required PoolRedundancyProfile profile,
    required List<DiskDto> selectedDisks,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.createPool(
      name: name.trim(),
      vdevType: profile.rpcVdevType,
      diskNames: selectedDisks.map((d) => d.name).toList(),
    );
  }

  Stream<TrueNasJobProgress> wipeDisk(String diskName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.wipeDisk(diskName);
  }

  Future<NasUserDto> createFamilyMember({
    required String username,
    required String fullName,
    required String password,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.createFamilyUser(
      username: username.trim().toLowerCase(),
      fullName: fullName.trim(),
      password: password,
    );
  }

  /// Runs the 4-in-1 Shared Space wizard and yields user-friendly progress updates.
  Stream<TrueNasJobProgress> createSharedSpace(ShareSpaceRequest req) async* {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }

    yield TrueNasJobProgress(
      jobId: 1,
      method: 'pool.dataset.create',
      state: 'RUNNING',
      percent: 15,
      description: 'Creating dataset "${req.fullDatasetName}"...',
    );
    final createdDs = await adapter.createDataset(
      fullName: req.fullDatasetName,
      comments: req.managedComment,
      quotaBytes: req.quotaBytes,
    );
    final targetPath =
        createdDs.mountpoint.isNotEmpty ? createdDs.mountpoint : req.mountpoint;

    yield const TrueNasJobProgress(
      jobId: 2,
      method: 'filesystem.setacl',
      state: 'RUNNING',
      percent: 45,
      description: 'Applying Family Permission Matrix (NFSv4 ACL)...',
    );
    final dacl = shareSpaceUseCase.aclCompiler.compileNfs4Dacl(req.accessByUid);
    await for (final aclProgress in adapter.setFilesystemAcl(
      path: targetPath,
      dacl: dacl,
    )) {
      if (aclProgress.isFailed) {
        throw TrueNasConnectionException(
          'ACL update failed: ${aclProgress.error ?? aclProgress.state}',
        );
      }
    }

    yield TrueNasJobProgress(
      jobId: 3,
      method: 'sharing.smb.create',
      state: 'RUNNING',
      percent: 70,
      description: 'Publishing SMB folder "${req.spaceName.trim()}"...',
    );
    await adapter.createSmbShare(
      name: req.spaceName.trim(),
      path: targetPath,
      comment: req.managedComment,
    );

    yield const TrueNasJobProgress(
      jobId: 4,
      method: 'service.control',
      state: 'RUNNING',
      percent: 85,
      description: 'Ensuring Windows/Mac file sharing service is running...',
    );
    await adapter.ensureSmbServiceRunning();

    if (req.enableDailySnapshots) {
      yield const TrueNasJobProgress(
        jobId: 5,
        method: 'pool.snapshottask.create',
        state: 'RUNNING',
        percent: 95,
        description: 'Enabling daily Time-Machine snapshots...',
      );
      await adapter.createDailySnapshotTask(
        dataset: req.fullDatasetName,
        retentionDays: req.snapshotRetentionDays,
      );
    }

    yield TrueNasJobProgress(
      jobId: 5,
      method: 'share_space.create',
      state: 'SUCCESS',
      percent: 100,
      description: 'Shared space "${req.spaceName.trim()}" is ready to use!',
    );
  }

  /// Updates the Family Permission Matrix on a non-read-only Shared Space.
  ///
  /// Re-fetches the live ACL immediately before writing so concurrent edits or
  /// non-family app/service ACEs (e.g. `USER/GROUP 568 apps`) are never
  /// silently overwritten.
  Stream<TrueNasJobProgress> updateSpacePermissions({
    required DatasetSpaceSummary space,
    required Map<int, FamilyAccessLevel> accessByUid,
    bool recursive = true,
  }) async* {
    final adapter = _adapter;
    final endpoint = _activeEndpoint;
    if (adapter == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (space.guardrail.isReadOnly) {
      throw StateError(
        'Refused to modify read-only protected space "${space.dataset.name}".',
      );
    }

    // Re-read live ACL & re-evaluate guardrails right before writing to guard
    // against concurrent external changes or newly added app/service ACLs.
    final liveAcl = space.dataset.mountpoint.isNotEmpty
        ? await adapter.fetchAcl(space.dataset.mountpoint)
        : space.acl;
    final managedFamilyUids = <int>{
      ...space.familyAccess.keys,
      ...accessByUid.keys,
    };
    if (liveAcl != null) {
      final liveGuard = guardrailEvaluator.evaluateDataset(
        dataset: space.dataset,
        acl: liveAcl,
        smbShare: space.smbShare,
        baseWebUiUri: endpoint.nativeWebUiUri,
        familyUserUids: managedFamilyUids,
      );
      if (liveGuard.isReadOnly) {
        throw StateError(
          'ACL on "${space.dataset.name}" changed externally and is now read-only protected: ${liveGuard.reasons.join('; ')}',
        );
      }
    }

    final dacl = shareSpaceUseCase.aclCompiler.compileNfs4Dacl(
      accessByUid,
      existingAcl: liveAcl ?? space.acl,
      managedFamilyUids: managedFamilyUids,
    );
    yield* adapter.setFilesystemAcl(
      path: space.dataset.mountpoint,
      dacl: dacl,
      recursive: recursive,
    );
  }

  Future<void> updateFamilyUserPassword({
    required int userId,
    required String newPassword,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.updateFamilyUserPassword(
      userId: userId,
      newPassword: newPassword,
    );
  }

  Future<void> deleteFamilyUser(int userId) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.deleteFamilyUser(userId);
  }

  /// Safely deletes a PoolDeck-managed space or Time Machine temporary recovery
  /// clone without leaving orphaned ZFS datasets or dangling snapshot tasks:
  /// 1. Cleans up automatic `pool.snapshottask` schedules targeting this dataset
  /// 2. Unpublishes attached SMB shares (required by TrueNAS before dataset destroy)
  /// 3. Destroys the dataset with `recursive: true` so child Time-Machine
  ///    snapshots never abort deletion mid-way.
  Future<void> deleteManagedSpace(DatasetSpaceSummary space) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (!shareSpaceUseCase.canSafelyDeleteSpace(space)) {
      throw StateError(
        'Refused to delete external non-PoolDeck dataset "${space.dataset.id}".',
      );
    }
    try {
      final tasks = await adapter.fetchSnapshotTasks();
      for (final task in tasks) {
        if (task.dataset == space.dataset.id) {
          await adapter.deleteSnapshotTask(task.id);
        }
      }
    } catch (_) {
      // Proceed even if snapshot task inspection is unsupported.
    }
    for (final share in space.smbShares) {
      await adapter.deleteSmbShare(share.id);
    }
    await adapter.deleteDataset(space.dataset.id, recursive: true);
  }

  // --- M3 Time Machine Snapshots & Faulty Disk Replacement ---

  Future<SnapshotTimeMachineState> fetchDatasetTimeMachine(
    String dataset, {
    int snapshotLimit = 100,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    final results = await Future.wait<dynamic>([
      adapter.fetchSnapshots(dataset: dataset, limit: snapshotLimit),
      adapter.fetchSnapshotTasks(),
    ]);
    final snapshots = results[0] as List<SnapshotDto>;
    final allTasks = results[1] as List<SnapshotTaskDto>;
    final resolved = timeMachineUseCase.resolveTasksForDataset(
      dataset: dataset,
      allTasks: allTasks,
    );
    return SnapshotTimeMachineState(
      dataset: dataset,
      snapshots: snapshots,
      tasks: resolved.directTasks,
      inheritedTasks: resolved.inheritedTasks,
      activePreset: timeMachineUseCase.detectActivePreset(
        resolved.directTasks,
        inheritedTasks: resolved.inheritedTasks,
      ),
    );
  }

  Future<SnapshotDto> createManualSnapshot({
    required String dataset,
    required String name,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.createManualSnapshot(dataset: dataset, name: name);
  }

  Future<void> applyTimeMachinePreset({
    required String dataset,
    required TimeMachinePreset preset,
    required List<SnapshotTaskDto> existingTasks,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    // Atomic ordering: create replacement snapshot schedules FIRST before
    // deleting old tasks so a mid-flight network error never leaves a dataset
    // completely unprotected with 0 snapshot schedules.
    for (final spec in timeMachineUseCase.specsForPreset(preset)) {
      await adapter.createScheduledSnapshotTask(
        dataset: dataset,
        lifetimeValue: spec.lifetimeValue,
        lifetimeUnit: spec.lifetimeUnit,
        schedule: spec.schedule,
      );
    }
    for (final task in existingTasks) {
      await adapter.deleteSnapshotTask(task.id);
    }
  }

  Future<String> cloneSnapshotToRecoverySpace({
    required SnapshotDto snapshot,
    required String targetDataset,
    String? recoveryShareName,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.cloneSnapshot(
      snapshotId: snapshot.id,
      destinationDataset: targetDataset,
    );
    if (recoveryShareName != null && recoveryShareName.trim().isNotEmpty) {
      await adapter.createSmbShare(
        name: recoveryShareName.trim(),
        path: '/mnt/$targetDataset',
        comment: '[PoolDeck] Temporary snapshot recovery folder',
      );
      await adapter.ensureSmbServiceRunning();
    }
    return targetDataset;
  }

  Future<void> rollbackSnapshot({
    required String snapshotId,
    bool force = true,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.rollbackSnapshot(snapshotId: snapshotId, force: force);
  }

  Future<void> deleteSnapshot(String snapshotId) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.deleteSnapshot(snapshotId);
  }

  Future<void> offlinePoolDisk({
    required int poolId,
    required String label,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.offlinePoolDisk(poolId: poolId, label: label);
  }

  Stream<TrueNasJobProgress> replacePoolDisk({
    required int poolId,
    required String label,
    required String newDiskIdentifier,
    bool force = false,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.replacePoolDisk(
      poolId: poolId,
      label: label,
      newDiskIdentifier: newDiskIdentifier,
      force: force,
    );
  }

  // --- M4 Docker Apps Engine, Curated Templates & Tailscale Remote Endpoint ---

  Stream<TrueNasJobProgress> configureAppsPool(String poolName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.configureAppsPool(poolName);
  }

  /// App-Space Storage Access Contract: non-destructively grants a curated
  /// non-root container's service UID/GID (e.g. Syncthing `apps` 568:568)
  /// inherited NFSv4 `MODIFY` access to a mounted shared space while preserving
  /// 100% of existing family and system ACEs.
  @override
  Future<void> grantServiceUidAccessToSpace({
    required String mountPath,
    required int uid,
    int? gid,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    final normalized = DatasetWritePolicy.normalizeMountPath(mountPath);
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on invalid mount path "$normalized".',
      );
    }
    // Defense-in-depth Layer 1: enforce DatasetWritePolicy against live snapshot.
    DatasetWritePolicy.assertAclPathsAllowed(
      paths: [normalized],
      datasets: _lastDatasetSummaries,
    );

    final liveAcl = await adapter.fetchAcl(normalized);
    if (liveAcl == null) return;
    final aclTypeUpper = liveAcl.aclType.toUpperCase();
    if (aclTypeUpper != 'NFS4') {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on non-NFSv4 ($aclTypeUpper) dataset "$normalized".',
      );
    }
    // Defense-in-depth Layer 2: even without a cached snapshot, refuse to touch
    // any live ACL containing explicit DENY ACEs or external directory UIDs.
    final hasDangerousComplexAce = liveAcl.entries.any(
      (e) =>
          e.type.toUpperCase() == 'DENY' ||
          (e.id != null && e.id! >= 100000) ||
          ((e.who ?? '').contains('\\')),
    );
    if (hasDangerousComplexAce) {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on "$normalized": complex native ACL (DENY / directory identity) detected.',
      );
    }

    final effectiveGid = gid ?? uid;
    final hasUidAce = liveAcl.entries.any(
      (e) =>
          e.tag.toUpperCase() == 'USER' &&
          e.id == uid &&
          e.type.toUpperCase() == 'ALLOW',
    );
    final hasGidAce = liveAcl.entries.any(
      (e) =>
          e.tag.toUpperCase() == 'GROUP' &&
          e.id == effectiveGid &&
          e.type.toUpperCase() == 'ALLOW',
    );
    if (hasUidAce && hasGidAce) return;

    final merged = liveAcl.entries.map((e) => e.toSetAclEntry()).toList();
    if (!hasUidAce) {
      merged.add({
        'tag': 'USER',
        'id': uid,
        'perms': {'BASIC': 'MODIFY'},
        'flags': {'BASIC': 'INHERIT'},
        'type': 'ALLOW',
      });
    }
    if (!hasGidAce) {
      merged.add({
        'tag': 'GROUP',
        'id': effectiveGid,
        'perms': {'BASIC': 'MODIFY'},
        'flags': {'BASIC': 'INHERIT'},
        'type': 'ALLOW',
      });
    }

    await for (final progress in adapter.setFilesystemAcl(
      path: normalized,
      dacl: merged,
      aclType: 'NFS4',
      recursive: true,
    )) {
      if (progress.isFailed) {
        throw TrueNasConnectionException(
          'Failed to grant app UID $uid access to "$normalized": '
          '${progress.error ?? progress.state}',
        );
      }
    }
  }

}
