part of 'data_protection_repository.dart';

mixin _DataProtectionRepositoryReplicationAndRsync on _DataProtectionRepositoryBase {
  // ═══════════════════════════════════════════════════════════════════════════
  // 5. SSH Keychain (`keychaincredential.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<KeychainCredentialDto>> fetchKeychainCredentials() async {
    final raw = await rpcClient.call('keychaincredential.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => KeychainCredentialDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<({String privateKey, String publicKey})> generateSshKeyPair() async {
    _requireWritable('keychaincredential.generate_ssh_key_pair');
    final raw = await rpcClient.call('keychaincredential.generate_ssh_key_pair');
    if (raw is Map) {
      return (
        privateKey: raw['private_key']?.toString() ?? '',
        publicKey: raw['public_key']?.toString() ?? '',
      );
    }
    return (privateKey: '', publicKey: '');
  }

  Future<String> scanRemoteSshHostKey({
    required String host,
    int port = 22,
  }) async {
    _requireWritable('keychaincredential.remote_ssh_host_key_scan');
    final raw = await rpcClient.call(
      'keychaincredential.remote_ssh_host_key_scan',
      [
        {'host': host.trim(), 'port': port},
      ],
    );
    return raw?.toString() ?? '';
  }

  ExecutionPlan planSaveKeychainCredential({
    int? credentialId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = credentialId != null;
    final name = payload['name']?.toString() ?? 'SSH Credential';
    final redacted = SystemOpsRepository.redactSensitivePreview(payload);
    return ExecutionPlan(
      title: (isEdit ? 'Update SSH Keychain Credential' : 'Create SSH Keychain Credential'),
          titleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateSshKeychainCredential) : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateSshKeychainCredential)),
      summary: 'Saves "$name" for ZFS Replication and Rsync SSH transport (private keys are redacted).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanSavesForZfsReplicationAnd, {'p0': (name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update keychain #$credentialId' : 'Create keychain "$name"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateKeychain, {'p0': (credentialId).toString()}) : LocalizedMessage(StoragePlanL10nKey.protPlanCreateKeychain, {'p0': (name).toString()})),
          rpcMethod:
              isEdit ? 'keychaincredential.update' : 'keychaincredential.create',
          rpcParamsPreview: isEdit ? [credentialId, redacted] : [redacted],
        ),
      ],
    );
  }

  Future<void> saveKeychainCredential({
    int? credentialId,
    required Map<String, dynamic> payload,
  }) async {
    if (credentialId != null) {
      _requireWritable('keychaincredential.update');
      await rpcClient.call('keychaincredential.update', [credentialId, payload]);
    } else {
      _requireWritable('keychaincredential.create');
      await rpcClient.call('keychaincredential.create', [payload]);
    }
  }

  ExecutionPlan planDeleteKeychainCredential({
    required KeychainCredentialDto credential,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete SSH Keychain Credential',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteSshKeychainCredential),
      summary: 'Removes "${credential.name}" (ensure no replication or rsync tasks depend on it).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanRemovesEnsureNoReplicationOr, {'p0': (credential.name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete keychain credential #${credential.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteKeychainCredential, {'p0': (credential.id).toString()}),
          rpcMethod: 'keychaincredential.delete',
          rpcParamsPreview: [credential.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteKeychainCredential(int credentialId) async {
    _requireWritable('keychaincredential.delete');
    await rpcClient.call('keychaincredential.delete', [credentialId]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 6. ZFS Replication Tasks (`replication.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<ReplicationTaskDto>> fetchReplicationTasks() async {
    final raw = await rpcClient.call('replication.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => ReplicationTaskDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }


  ExecutionPlan planSaveReplicationTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = DataProtectionRepository.normalizeReplicationPayload(payload);
    final isEdit = taskId != null;
    final name = normalized['name']?.toString() ?? 'ZFS Replication';
    return ExecutionPlan(
      title: (isEdit ? 'Update ZFS Replication Task' : 'Create ZFS Replication Task'),
          titleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateZfsReplicationTask) : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateZfsReplicationTask)),
      summary: 'Configures "$name" for incremental ZFS snapshot replication (local pool-to-pool or remote SSH).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanConfiguresForIncrementalZfsSnapshot, {'p0': (name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update replication #$taskId' : 'Create replication "$name"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateReplication, {'p0': (taskId).toString()}) : LocalizedMessage(StoragePlanL10nKey.protPlanCreateReplication, {'p0': (name).toString()})),
          rpcMethod: isEdit ? 'replication.update' : 'replication.create',
          rpcParamsPreview: isEdit ? [taskId, normalized] : [normalized],
        ),
      ],
    );
  }

  Future<void> saveReplicationTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) async {
    final normalized = DataProtectionRepository.normalizeReplicationPayload(payload);
    if (taskId != null) {
      _requireWritable('replication.update');
      await rpcClient.call('replication.update', [taskId, normalized]);
    } else {
      _requireWritable('replication.create');
      await rpcClient.call('replication.create', [normalized]);
    }
  }

  ExecutionPlan planRunReplicationTask({
    required ReplicationTaskDto task,
    required bool isZh,
  }) {
    final args = nasRepository.activeDialect.buildReplicationRunArgs(task.id);
    return ExecutionPlan(
      title: 'Run ZFS Replication Now',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunZfsReplicationNow),
      summary: 'Immediately runs "${task.name}" replicating snapshots to ${task.targetDataset}.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanImmediatelyRunsReplicatingSnapshotsTo, {'p0': (task.name).toString(), 'p1': (task.targetDataset).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Run replication #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanRunReplication, {'p0': (task.id).toString()}),
          rpcMethod: 'replication.run',
          rpcParamsPreview: args,
        ),
      ],
    );
  }

  Future<void> runReplicationTask(int taskId) async {
    _requireWritable('replication.run');
    final args = nasRepository.activeDialect.buildReplicationRunArgs(taskId);
    await _jobRunner.dispatchBackgroundJob('replication.run', args);
  }

  ExecutionPlan planDeleteReplicationTask({
    required ReplicationTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete ZFS Replication Task',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteZfsReplicationTask),
      summary: 'Deletes replication task "${task.name}" (source and target datasets remain untouched).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeletesReplicationTaskSourceAnd, {'p0': (task.name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete replication #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteReplication, {'p0': (task.id).toString()}),
          rpcMethod: 'replication.delete',
          rpcParamsPreview: [task.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteReplicationTask(int taskId) async {
    _requireWritable('replication.delete');
    await rpcClient.call('replication.delete', [taskId]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 7. Rsync Tasks (`rsynctask.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<RsyncTaskDto>> fetchRsyncTasks() async {
    final raw = await rpcClient.call('rsynctask.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => RsyncTaskDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }


  ExecutionPlan planSaveRsyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = DataProtectionRepository.normalizeRsyncTaskPayload(payload);
    final isEdit = taskId != null;
    final title = normalized['desc']?.toString().trim().isNotEmpty == true
        ? normalized['desc'].toString()
        : (normalized['path']?.toString() ?? 'Rsync');
    return ExecutionPlan(
      title: (isEdit ? 'Update Rsync Task' : 'Create Rsync Task'),
          titleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateRsyncTask) : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateRsyncTask)),
      summary: 'Configures file-level incremental Rsync task "$title".',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanConfiguresFileLevelIncrementalRsync, {'p0': (title).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update rsync task #$taskId' : 'Create rsync task "$title"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateRsyncTask3186, {'p0': (taskId).toString()}) : LocalizedMessage(StoragePlanL10nKey.protPlanCreateRsyncTask2cea, {'p0': (title).toString()})),
          rpcMethod: isEdit ? 'rsynctask.update' : 'rsynctask.create',
          rpcParamsPreview: isEdit ? [taskId, normalized] : [normalized],
        ),
      ],
    );
  }

  Future<void> saveRsyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) async {
    final normalized = DataProtectionRepository.normalizeRsyncTaskPayload(payload);
    if (taskId != null) {
      _requireWritable('rsynctask.update');
      await rpcClient.call('rsynctask.update', [taskId, normalized]);
    } else {
      _requireWritable('rsynctask.create');
      await rpcClient.call('rsynctask.create', [normalized]);
    }
  }

  ExecutionPlan planRunRsyncTask({
    required RsyncTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Run Rsync Task Now',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunRsyncTaskNow),
      summary: 'Immediately runs Rsync task "${task.displayTitle}".',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanImmediatelyRunsRsyncTask, {'p0': (task.displayTitle).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Run rsync task #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanRunRsyncTask, {'p0': (task.id).toString()}),
          rpcMethod: 'rsynctask.run',
          rpcParamsPreview: [task.id],
        ),
      ],
    );
  }

  Future<void> runRsyncTask(int taskId) async {
    _requireWritable('rsynctask.run');
    await _jobRunner.dispatchBackgroundJob('rsynctask.run', [taskId]);
  }

  ExecutionPlan planDeleteRsyncTask({
    required RsyncTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Rsync Task',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteRsyncTask),
      summary: 'Deletes Rsync task "${task.displayTitle}" (synced files are kept).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeletesRsyncTaskSyncedFiles, {'p0': (task.displayTitle).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete rsync task #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteRsyncTask90fc, {'p0': (task.id).toString()}),
          rpcMethod: 'rsynctask.delete',
          rpcParamsPreview: [task.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteRsyncTask(int taskId) async {
    _requireWritable('rsynctask.delete');
    await rpcClient.call('rsynctask.delete', [taskId]);
  }
}
