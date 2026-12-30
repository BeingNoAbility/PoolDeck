import 'dart:developer' as developer;

import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/snapshot_time_machine_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';

/// Repository owning ZFS pools, physical drives, datasets, SMB shares, ACL
/// guardrails, family accounts, shared spaces, and disk replacement workflows.
class StorageAndSpacesRepository {
  StorageAndSpacesRepository({
    required this.sessionRepository,
    this.guardrailEvaluator = const GuardrailEvaluator(),
    this.poolWizardUseCase = const PoolWizardUseCase(),
    this.shareSpaceUseCase = const ShareSpaceUseCase(),
    this.timeMachineUseCase = const SnapshotTimeMachineUseCase(),
    this.diskReplacementUseCase = const DiskReplacementUseCase(),
  }) : timeMachine = SnapshotTimeMachineRepository(
          sessionRepository: sessionRepository,
          timeMachineUseCase: timeMachineUseCase,
        );

  final SessionRepository sessionRepository;
  final GuardrailEvaluator guardrailEvaluator;
  final PoolWizardUseCase poolWizardUseCase;
  final ShareSpaceUseCase shareSpaceUseCase;
  final SnapshotTimeMachineUseCase timeMachineUseCase;
  final DiskReplacementUseCase diskReplacementUseCase;
  final SnapshotTimeMachineRepository timeMachine;

  int? _datasetSummariesSessionId;
  List<DatasetSpaceSummary> _lastDatasetSummaries = const [];

  TrueNasRpcClient get _rpc => sessionRepository.rpcClient;

  /// Session-scoped cached dataset summaries for Layer-1 write guardrails.
  List<DatasetSpaceSummary> get lastDatasetSummaries {
    final activeId = sessionRepository.activeSessionId;
    if (activeId == null || activeId != _datasetSummariesSessionId) {
      return const [];
    }
    return _lastDatasetSummaries;
  }

  void updateDatasetSummariesCache(
    int? sessionId,
    List<DatasetSpaceSummary> summaries,
  ) {
    _datasetSummariesSessionId = sessionId;
    _lastDatasetSummaries = List<DatasetSpaceSummary>.unmodifiable(summaries);
  }

  // --- Read Queries ---

  Future<List<PoolDto>> fetchPools() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('pool.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(PoolDto.fromJson)
        .toList();
  }

  Future<
      ({
        bool hasAuthoritative,
        Set<String> names,
        Map<String, String> exportedPools,
      })> _fetchUnusedDiskInfo() async {
    final names = <String>{};
    final exportedPools = <String, String>{};
    try {
      final rawDetails = await _rpc.call('disk.details');
      if (rawDetails is Map && rawDetails['unused'] is List) {
        for (final entry in (rawDetails['unused'] as List)
            .whereType<Map<String, dynamic>>()) {
          final name = entry['name']?.toString();
          if (name != null) names.add(name);
        }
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
    } catch (e) {
      developer.log('disk.details unavailable; fail-closed unused status.', name: 'pooldeck.storage_repo', error: e);
    }
    return (
      hasAuthoritative: false,
      names: names,
      exportedPools: exportedPools,
    );
  }

  Future<Map<String, int>> _fetchDiskTemperatures(
    List<DiskDto> allDisks,
  ) async {
    final map = <String, int>{};
    if (allDisks.isEmpty) return map;
    try {
    final rawTemps = await _rpc.call('disk.temperatures', [allDisks.map((d) => d.name).toList()]);
      if (rawTemps is Map) {
        for (final entry in rawTemps.entries) {
          if (entry.value is num) {
            final rounded = (entry.value as num).round();
            if (rounded > 0 && rounded < 120) map[entry.key.toString()] = rounded;
          }
        }
      }
    } catch (e) {
      developer.log('disk.temperatures unavailable.', name: 'pooldeck.storage_repo', error: e);
    }
    return map;
  }

  Future<List<DiskDto>> fetchDisks() async {
    sessionRepository.requireClient();
    final rawDisks = await _rpc.call('disk.query');
    final allDisks = rawDisks is List
        ? rawDisks
            .whereType<Map<String, dynamic>>()
            .map(DiskDto.fromJson)
            .toList()
        : <DiskDto>[];

    final diskExtras = await Future.wait<dynamic>([
      _fetchUnusedDiskInfo(),
      _fetchDiskTemperatures(allDisks),
    ]);
    final unusedResult = diskExtras[0] as ({
      bool hasAuthoritative,
      Set<String> names,
      Map<String, String> exportedPools,
    });
    final temps = diskExtras[1] as Map<String, int>;

    return allDisks.map((disk) {
      final exportedName =
          unusedResult.exportedPools[disk.name] ?? disk.exportedZpool;
      final hasExported = exportedName != null && exportedName.isNotEmpty;
      return disk.copyWith(
        temperatureCelsius: temps[disk.name],
        exportedZpool: exportedName,
        isUnused: unusedResult.hasAuthoritative
            ? (unusedResult.names.contains(disk.name) || hasExported)
            : false,
      );
    }).toList();
  }

  Future<DiskThermalStatsDto?> fetchDiskThermalStats(String diskName) async {
    if (sessionRepository.client == null || diskName.trim().isEmpty) {
      return null;
    }
    Future<dynamic> safeCall(String method, List<dynamic> params) async {
      try {
        return await _rpc.call(method, params);
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait<dynamic>([
      safeCall('disk.temperature_agg', [
        [diskName],
        1,
      ]),
      safeCall('disk.temperature_alerts', [
        [diskName],
      ]),
    ]);
    return DiskThermalStatsDto.fromRawResponses(
      diskName: diskName,
      rawAgg: results[0],
      rawAlerts: results[1],
    );
  }

  Future<List<DatasetDto>> fetchDatasets() async {
    final activeClient = sessionRepository.requireClient();
    final raw = await _rpc.call('pool.dataset.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map((m) => DatasetDto.fromJson(m, dialect: activeClient.dialect))
        .toList();
  }

  Future<List<SmbShareDto>> fetchSmbShares() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('sharing.smb.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SmbShareDto.fromJson)
        .toList();
  }

  Future<FilesystemAclDto?> fetchAcl(String path) async {
    if (sessionRepository.client == null) return null;
    try {
      final raw = await _rpc.call('filesystem.getacl', [path, true]);
      if (raw is Map) {
        return FilesystemAclDto.fromJson(Map<String, dynamic>.from(raw));
      }
      return null;
    } catch (_) {
      try {
        final raw = await _rpc.call('filesystem.getacl', [path]);
        if (raw is Map) {
          return FilesystemAclDto.fromJson(Map<String, dynamic>.from(raw));
        }
        return null;
      } catch (_) {
        return null;
      }
    }
  }

  Future<List<NasUserDto>> fetchLocalUsers() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('user.query', [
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

  Future<DatasetSpaceSummary> hydrateDatasetAcl({
    required DatasetSpaceSummary summary,
    required List<NasUserDto> localUsers,
  }) async {
    final endpoint = sessionRepository.activeEndpoint;
    final ds = summary.dataset;
    final mp = ds.mountpoint.trim();
    if (sessionRepository.client == null ||
        endpoint == null ||
        ds.locked ||
        mp.isEmpty ||
        mp == 'none' ||
        mp == 'legacy' ||
        !mp.startsWith('/')) {
      return summary;
    }
    final acl = await fetchAcl(mp);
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

  // --- Pools, Disks & Scrub ---

  /// Builds the single-source-of-truth background-dispatched `pool.scrub`
  /// command matching `boot.scrub` (`isBackgroundJob: true`), preserving exact
  /// `pool.scrub [poolId, 'START']` wire compatibility across TrueNAS 25.10 & 27.0.
  SingleRpcCommand<void> scrubPoolOp(PoolDto pool) => SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanPoolScrubTitle,
          {'p0': pool.name},
        ),
        summaryMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanPoolScrubSummary,
          {'p0': pool.name},
        ),
        stepTitleMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanPoolScrubStep,
          {'p0': pool.name},
        ),
        rpcMethod: 'pool.scrub',
        rpcParams: [pool.id, 'START'],
        warningMessages: const [
          LocalizedMessage(UseCasePlanL10nKey.ucPlanPoolScrubWarn),
        ],
        isBackgroundJob: true,
        parseResult: (_) {},
      );

  Future<T> runOperation<T>(NasOperation<T> op) {
    sessionRepository.requireClient();
    return op.execute(_rpc, TrueNasJobRunner(_rpc));
  }

  ExecutionPlan buildPoolScrubPlan(PoolDto pool) =>
      scrubPoolOp(pool).toExecutionPlan();

  Stream<TrueNasJobProgress> startPoolScrub(int poolId) {
    if (sessionRepository.client == null) {
      return Stream.error(const TrueNasConnectionException('Not connected.'));
    }
    return _rpc.callJob('pool.scrub', [poolId, 'START']);
  }

  Stream<TrueNasJobProgress> createPool({
    required String name,
    required PoolRedundancyProfile profile,
    required List<DiskDto> selectedDisks,
    bool encryption = false,
  }) {
    sessionRepository.requireClient();
    return _rpc.callJob('pool.create', [
      {
        'name': name.trim(),
        'encryption': encryption,
        'topology': {
          'data': [
            {
              'type': profile.rpcVdevType,
              'disks': selectedDisks.map((d) => d.name).toList(),
            },
          ],
        },
      },
    ]);
  }

  Stream<TrueNasJobProgress> wipeDisk(
    String diskName, {
    String mode = 'QUICK',
  }) {
    sessionRepository.requireClient();
    return _rpc.callJob('disk.wipe', [diskName, mode, true]);
  }

  Future<void> offlinePoolDisk({
    required int poolId,
    required String label,
  }) async {
    sessionRepository.requireClient();
    await _rpc.call('pool.offline', [
      poolId,
      {'label': label},
    ]);
  }

  Stream<TrueNasJobProgress> replacePoolDisk({
    required int poolId,
    required String label,
    required String newDiskIdentifier,
    bool force = false,
  }) {
    sessionRepository.requireClient();
    return _rpc.callJob('pool.replace', [
      poolId,
      {
        'label': label,
        'disk': newDiskIdentifier,
        'force': force,
      },
    ]);
  }

  // --- Family Members ---

  Future<NasUserDto> createFamilyMember({
    required String username,
    required String fullName,
    required String password,
  }) async {
    sessionRepository.requireClient();
    final cleanUser = username.trim().toLowerCase();
    final cleanName = fullName.trim();
    final createdId = await _rpc.call('user.create', [
      {
        'username': cleanUser,
        'full_name': cleanName,
        'password': password,
        'smb': true,
        'group_create': true,
      },
    ]);
    final users = await fetchLocalUsers();
    return users.firstWhere(
      (u) => u.id == createdId || u.username == cleanUser,
      orElse: () => NasUserDto(
        id: createdId is num ? createdId.toInt() : 0,
        uid: 0,
        username: cleanUser,
        fullName: cleanName,
        smb: true,
      ),
    );
  }

  Future<void> updateFamilyUserPassword({
    required int userId,
    required String newPassword,
  }) async {
    sessionRepository.requireClient();
    await _rpc.call('user.update', [
      userId,
      {'password': newPassword},
    ]);
  }

  Future<void> deleteFamilyUser(int userId) async {
    sessionRepository.requireClient();
    await _rpc.call('user.delete', [
      userId,
      {'delete_group': true},
    ]);
  }

  // --- Shared Spaces & ACL Guardrails ---

  Stream<TrueNasJobProgress> _setFilesystemAcl({
    required String path,
    required List<Map<String, dynamic>> dacl,
    String aclType = 'NFS4',
    bool recursive = true,
  }) {
    return _rpc.callJob('filesystem.setacl', [
      {
        'path': path,
        'acltype': aclType,
        'dacl': dacl,
        'options': {'recursive': recursive, 'traverse': false},
      },
    ]);
  }

  Future<void> _ensureSmbServiceRunning() async {
    await _rpc.call('service.update', [
      'cifs',
      {'enable': true},
    ]);
    try {
      await TrueNasJobRunner(_rpc).awaitShortJob(
        'service.control',
        const [
          'START',
          'cifs',
          {'silent': false},
        ],
      );
    } catch (e) {
      developer.log('SMB service start idempotency fallback.', name: 'pooldeck.storage_repo', error: e);
    }
  }

  Stream<TrueNasJobProgress> createSharedSpace(ShareSpaceRequest req) async* {
    final activeClient = sessionRepository.requireClient();
    yield TrueNasJobProgress(
      jobId: 1,
      method: 'pool.dataset.create',
      state: 'RUNNING',
      percent: 15,
      descriptionMessage: LocalizedMessage(
        DomainModelL10nKey.jobDescCreatingDataset,
        {'p0': req.fullDatasetName},
      ),
    );
    final rawDs = await _rpc.call('pool.dataset.create', [
      {
        'name': req.fullDatasetName,
        'share_type': 'SMB',
        'comments': req.managedComment,
        if (req.quotaBytes != null && req.quotaBytes! > 0)
          'quota': req.quotaBytes,
      },
    ]);
    final createdDs = DatasetDto.fromJson(
      Map<String, dynamic>.from(rawDs as Map),
      dialect: activeClient.dialect,
    );
    final targetPath =
        createdDs.mountpoint.isNotEmpty ? createdDs.mountpoint : req.mountpoint;

    yield const TrueNasJobProgress(
      jobId: 2,
      method: 'filesystem.setacl',
      state: 'RUNNING',
      percent: 45,
      descriptionMessage: LocalizedMessage(
        DomainModelL10nKey.jobDescApplyingPerms,
      ),
    );
    final dacl = shareSpaceUseCase.aclCompiler.compileNfs4Dacl(req.accessByUid);
    await for (final aclProgress in _setFilesystemAcl(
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
      descriptionMessage: LocalizedMessage(
        DomainModelL10nKey.jobDescPublishingSmb,
        {'p0': req.spaceName.trim()},
      ),
    );
    await _rpc.call('sharing.smb.create', [
      {
        'name': req.spaceName.trim(),
        'path': targetPath,
        'comment': req.managedComment,
        'enabled': true,
        'access_based_share_enumeration': true,
      },
    ]);

    yield const TrueNasJobProgress(
      jobId: 4,
      method: 'service.control',
      state: 'RUNNING',
      percent: 85,
      descriptionMessage: LocalizedMessage(
        DomainModelL10nKey.jobDescEnablingSmb,
      ),
    );
    await _ensureSmbServiceRunning();

    if (req.enableDailySnapshots) {
      yield const TrueNasJobProgress(
        jobId: 5,
        method: 'pool.snapshottask.create',
        state: 'RUNNING',
        percent: 95,
        descriptionMessage: LocalizedMessage(
          DomainModelL10nKey.jobDescConfiguringSnaps,
        ),
      );
      await timeMachine.createScheduledSnapshotTask(
        dataset: req.fullDatasetName,
        lifetimeValue: req.snapshotRetentionDays,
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

    yield TrueNasJobProgress(
      jobId: 5,
      method: 'share_space.create',
      state: 'SUCCESS',
      percent: 100,
      descriptionMessage: LocalizedMessage(
        DomainModelL10nKey.jobDescSpaceReady,
        {'p0': req.spaceName.trim()},
      ),
    );
  }

  Stream<TrueNasJobProgress> updateSpacePermissions({
    required DatasetSpaceSummary space,
    required Map<int, FamilyAccessLevel> accessByUid,
    bool recursive = true,
  }) async* {
    sessionRepository.requireClient();
    final endpoint = sessionRepository.activeEndpoint;
    if (endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (space.guardrail.isReadOnly) {
      throw StateError(
        'Refused to modify read-only protected space "${space.dataset.name}".',
      );
    }

    final liveAcl = space.dataset.mountpoint.isNotEmpty
        ? await fetchAcl(space.dataset.mountpoint)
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
    yield* _setFilesystemAcl(
      path: space.dataset.mountpoint,
      dacl: dacl,
      recursive: recursive,
    );
  }

  Future<void> deleteManagedSpace(DatasetSpaceSummary space) async {
    sessionRepository.requireClient();
    if (!shareSpaceUseCase.canSafelyDeleteSpace(space)) {
      throw StateError(
        'Refused to delete external non-PoolDeck dataset "${space.dataset.id}".',
      );
    }
    try {
      final tasks = await timeMachine.fetchSnapshotTasks();
      for (final task in tasks) {
        if (task.dataset == space.dataset.id) {
          await timeMachine.deleteSnapshotTask(task.id);
        }
      }
    } catch (e) {
      developer.log(
        'Optional snapshot-task cleanup before space delete skipped.',
        name: 'pooldeck.storage_repo',
        error: e,
      );
    }
    for (final share in space.smbShares) {
      await _rpc.call('sharing.smb.delete', [share.id]);
    }
    await _rpc.call('pool.dataset.delete', [
      space.dataset.id,
      {'recursive': true, 'force': false},
    ]);
  }

  Future<void> grantServiceUidAccessToSpace({
    required String mountPath,
    required int uid,
    int? gid,
  }) async {
    sessionRepository.requireClient();
    final normalized = DatasetWritePolicy.normalizeMountPath(mountPath);
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on invalid mount path "$normalized".',
      );
    }
    final cachedDatasets = lastDatasetSummaries;
    // Defense-in-depth Layer 1: enforce DatasetWritePolicy against live snapshot.
    DatasetWritePolicy.assertAclPathsAllowed(
      paths: [normalized],
      datasets: cachedDatasets,
    );

    final liveAcl = await fetchAcl(normalized);
    if (liveAcl == null) {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on "$normalized": unable to verify live ACL (fail-closed).',
      );
    }
    final aclTypeUpper = liveAcl.aclType.toUpperCase();
    if (aclTypeUpper != 'NFS4') {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on non-NFSv4 ($aclTypeUpper) dataset "$normalized".',
      );
    }
    // Defense-in-depth Layer 2: ALWAYS run GuardrailEvaluator against live ACL.
    final matchedSummary = cachedDatasets.isNotEmpty
        ? DatasetWritePolicy.evaluateMountPath(
            path: normalized,
            datasets: cachedDatasets,
          ).matchedDataset
        : null;
    final relPath =
        normalized.startsWith('/mnt/') ? normalized.substring(5) : normalized;
    final evalDataset = matchedSummary?.dataset ??
        DatasetDto(
          id: relPath,
          name: relPath,
          pool: relPath.split('/').first,
          mountpoint: normalized,
          usedBytes: 0,
          availableBytes: 0,
          aclType: liveAcl.aclType,
          aclMode: 'RESTRICTED',
          comments: '',
        );
    final liveAssessment = guardrailEvaluator.evaluateDataset(
      dataset: evalDataset,
      acl: liveAcl,
      smbShare: matchedSummary?.smbShare,
      baseWebUiUri:
          sessionRepository.activeEndpoint?.nativeWebUiUri ??
          Uri.parse('https://localhost'),
    );
    if (liveAssessment.isReadOnly) {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on "$normalized": ${liveAssessment.reasons.join('; ')}',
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
    Map<String, dynamic> modifyAce(String tag, int id) => {
          'tag': tag,
          'id': id,
          'perms': {'BASIC': 'MODIFY'},
          'flags': {'BASIC': 'INHERIT'},
          'type': 'ALLOW',
        };
    if (!hasUidAce) merged.add(modifyAce('USER', uid));
    if (!hasGidAce) merged.add(modifyAce('GROUP', effectiveGid));

    await for (final progress in _setFilesystemAcl(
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
