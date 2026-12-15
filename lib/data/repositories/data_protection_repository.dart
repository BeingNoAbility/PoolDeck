import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

part 'data_protection_repository_replication_and_rsync.dart';

/// Modular repository for the 3-2-1 Data Protection Hub:
/// - Periodic Snapshot Tasks (`pool.snapshottask.*`)
/// - Cloud Sync & Credentials (`cloudsync.*`, `cloudsync.credentials.*`)
/// - Encrypted Deduplicated Cloud Backup / Restic (`cloud_backup.*`)
/// - ZFS Replication (`replication.*`) & SSH Keychain (`keychaincredential.*`)
/// - Rsync Synchronization Tasks (`rsynctask.*`)
///
/// Shares the active [TrueNasRpcClient] & Read-Only session guard owned by
/// [NasRepository] while keeping initial Dashboard boot overhead at zero.
abstract class _DataProtectionRepositoryBase {
  _DataProtectionRepositoryBase({
    required this.rpcClient,
    required this.nasRepository,
  });

  final TrueNasRpcClient rpcClient;
  final NasRepository nasRepository;

  bool get isReadOnlySession => nasRepository.isReadOnlySession;
  bool get isConnected => nasRepository.isConnected;

  void _requireWritable(String action) {
    if (isReadOnlySession) {
      throw ReadOnlySessionException(action);
    }
  }

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. Periodic Snapshot Tasks (`pool.snapshottask.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<SnapshotTaskDto>> fetchSnapshotTasks() async {
    final raw = await rpcClient.call('pool.snapshottask.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => SnapshotTaskDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveSnapshotTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = taskId != null;
    final dataset = payload['dataset']?.toString() ?? '';
    return ExecutionPlan(
      title: (isEdit ? 'Update Periodic Snapshot Task' : 'Create Periodic Snapshot Task'),
          titleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdatePeriodicSnapshotTask) : const LocalizedMessage(StoragePlanL10nKey.protPlanCreatePeriodicSnapshotTask)),
      summary: 'Configures automatic ZFS snapshot retention and schedule for $dataset.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanConfiguresAutomaticZfsSnapshotRetentio, {'p0': (dataset).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update snapshot task #$taskId' : 'Create snapshot task'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateSnapshotTask, {'p0': (taskId).toString()}) : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateSnapshotTask)),
          rpcMethod: isEdit ? 'pool.snapshottask.update' : 'pool.snapshottask.create',
          rpcParamsPreview: isEdit ? [taskId, payload] : [payload],
        ),
      ],
    );
  }

  Future<void> saveSnapshotTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) async {
    if (taskId != null) {
      _requireWritable('pool.snapshottask.update');
      await rpcClient.call('pool.snapshottask.update', [taskId, payload]);
    } else {
      _requireWritable('pool.snapshottask.create');
      await rpcClient.call('pool.snapshottask.create', [payload]);
    }
  }

  ExecutionPlan planRunSnapshotTask({
    required SnapshotTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Run Periodic Snapshot Now',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunPeriodicSnapshotNow),
      summary: 'Immediately triggers snapshot task #${task.id} on ${task.dataset} (zero downtime).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanImmediatelyTriggersSnapshotTaskOn, {'p0': (task.id).toString(), 'p1': (task.dataset).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Trigger snapshot task #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanTriggerSnapshotTask, {'p0': (task.id).toString()}),
          rpcMethod: 'pool.snapshottask.run',
          rpcParamsPreview: [task.id],
        ),
      ],
    );
  }

  Future<void> runSnapshotTask(int taskId) async {
    _requireWritable('pool.snapshottask.run');
    await _jobRunner.awaitShortJob('pool.snapshottask.run', [taskId]);
  }

  ExecutionPlan planDeleteSnapshotTask({
    required SnapshotTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Periodic Snapshot Task',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeletePeriodicSnapshotTask),
      summary: 'Stops automated snapshot scheduling for ${task.dataset} (existing snapshots remain).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanStopsAutomatedSnapshotSchedulingFor, {'p0': (task.dataset).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete snapshot task #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteSnapshotTask, {'p0': (task.id).toString()}),
          rpcMethod: 'pool.snapshottask.delete',
          rpcParamsPreview: [task.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteSnapshotTask(int taskId) async {
    _requireWritable('pool.snapshottask.delete');
    await rpcClient.call('pool.snapshottask.delete', [taskId]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. Cloud Credentials & Providers (`cloudsync.providers`, `cloudsync.credentials.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<CloudSyncProviderDto>> fetchCloudProviders() async {
    final raw = await rpcClient.call('cloudsync.providers');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => CloudSyncProviderDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<List<CloudSyncCredentialDto>> fetchCloudCredentials() async {
    final raw = await rpcClient.call('cloudsync.credentials.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => CloudSyncCredentialDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<({bool valid, String message})> verifyCloudCredential(
    Map<String, dynamic> payload,
  ) async {
    _requireWritable('cloudsync.credentials.verify');
    // TrueNAS 25.10 `cloudsync.credentials.verify` takes the inner `provider`
    // object directly (e.g. `{"type": "S3", ...}`), not `{name, provider}`.
    final providerPayload = payload['provider'] is Map
        ? Map<String, dynamic>.from(payload['provider'] as Map)
        : Map<String, dynamic>.from(payload);
    final raw =
        await rpcClient.call('cloudsync.credentials.verify', [providerPayload]);
    if (raw is Map) {
      final valid = raw['valid'] as bool? ?? true;
      final excerpt = raw['excerpt']?.toString() ?? raw['error']?.toString() ?? '';
      return (valid: valid, message: excerpt);
    }
    return (valid: true, message: '');
  }

  ExecutionPlan planSaveCloudCredential({
    int? credentialId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = credentialId != null;
    final name = payload['name']?.toString() ?? 'Cloud Credential';
    final redacted = SystemOpsRepository.redactSensitivePreview(payload);
    return ExecutionPlan(
      title: (isEdit ? 'Update Cloud Storage Credential' : 'Add Cloud Storage Credential'),
          titleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudStorageCredential) : const LocalizedMessage(StoragePlanL10nKey.protPlanAddCloudStorageCredential)),
      summary: 'Saves cloud credential "$name". Secret keys are redacted from previews and encrypted by TrueNAS.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanSavesCloudCredentialSecretKeys, {'p0': (name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update cloud credential #$credentialId' : 'Create cloud credential "$name"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudCredential, {'p0': (credentialId).toString()}) : LocalizedMessage(StoragePlanL10nKey.protPlanCreateCloudCredential, {'p0': (name).toString()})),
          rpcMethod: isEdit
              ? 'cloudsync.credentials.update'
              : 'cloudsync.credentials.create',
          rpcParamsPreview: isEdit ? [credentialId, redacted] : [redacted],
        ),
      ],
    );
  }

  Future<int?> saveCloudCredential({
    int? credentialId,
    required Map<String, dynamic> payload,
  }) async {
    if (credentialId != null) {
      _requireWritable('cloudsync.credentials.update');
      await rpcClient.call('cloudsync.credentials.update', [credentialId, payload]);
      return credentialId;
    } else {
      _requireWritable('cloudsync.credentials.create');
      final res = await rpcClient.call('cloudsync.credentials.create', [payload]);
      if (res is Map) return (res['id'] as num?)?.toInt();
      return (res as num?)?.toInt();
    }
  }

  ExecutionPlan planDeleteCloudCredential({
    required CloudSyncCredentialDto credential,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Cloud Credential',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudCredential),
      summary: 'Removes cloud credential "${credential.name}" (ensure no tasks reference it).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanRemovesCloudCredentialEnsureNo, {'p0': (credential.name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete cloud credential #${credential.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudCredentialdcd4, {'p0': (credential.id).toString()}),
          rpcMethod: 'cloudsync.credentials.delete',
          rpcParamsPreview: [credential.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteCloudCredential(int credentialId) async {
    _requireWritable('cloudsync.credentials.delete');
    await rpcClient.call('cloudsync.credentials.delete', [credentialId]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. Cloud Sync Tasks (`cloudsync.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<CloudSyncTaskDto>> fetchCloudSyncTasks() async {
    final raw = await rpcClient.call('cloudsync.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => CloudSyncTaskDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveCloudSyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = taskId != null;
    final desc = payload['description']?.toString() ?? 'Cloud Sync';
    final redacted = SystemOpsRepository.redactSensitivePreview(payload);
    return ExecutionPlan(
      title: (isEdit ? 'Update Cloud Sync Task' : 'Create Cloud Sync Task'),
          titleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudSyncTask) : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateCloudSyncTask)),
      summary: 'Configures "$desc" to sync local folders with off-site cloud storage.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanConfiguresToSyncLocalFolders, {'p0': (desc).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update cloud sync #$taskId' : 'Create cloud sync "$desc"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudSync, {'p0': (taskId).toString()}) : LocalizedMessage(StoragePlanL10nKey.protPlanCreateCloudSync, {'p0': (desc).toString()})),
          rpcMethod: isEdit ? 'cloudsync.update' : 'cloudsync.create',
          rpcParamsPreview: isEdit ? [taskId, redacted] : [redacted],
        ),
      ],
    );
  }

  Future<void> saveCloudSyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) async {
    if (taskId != null) {
      _requireWritable('cloudsync.update');
      await rpcClient.call('cloudsync.update', [taskId, payload]);
    } else {
      _requireWritable('cloudsync.create');
      await rpcClient.call('cloudsync.create', [payload]);
    }
  }

  ExecutionPlan planRunCloudSyncTask({
    required CloudSyncTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Run Cloud Sync Now',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunCloudSyncNow),
      summary: 'Immediately triggers "${task.description}" (${task.direction} / ${task.transferMode}).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanImmediatelyTriggers, {'p0': (task.description).toString(), 'p1': (task.direction).toString(), 'p2': (task.transferMode).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Start cloud sync #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanStartCloudSync, {'p0': (task.id).toString()}),
          rpcMethod: 'cloudsync.sync',
          rpcParamsPreview: [task.id],
        ),
      ],
    );
  }

  Future<void> runCloudSyncTask(int taskId) async {
    _requireWritable('cloudsync.sync');
    await _jobRunner.dispatchBackgroundJob('cloudsync.sync', [taskId]);
  }

  ExecutionPlan planAbortCloudSyncTask({
    required CloudSyncTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Abort Cloud Sync Task',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanAbortCloudSyncTask),
      summary: 'Sends an abort request to stop running task "${task.description}".',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanSendsAnAbortRequestTo, {'p0': (task.description).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Abort cloud sync #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanAbortCloudSync, {'p0': (task.id).toString()}),
          rpcMethod: 'cloudsync.abort',
          rpcParamsPreview: [task.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> abortCloudSyncTask(int taskId) async {
    _requireWritable('cloudsync.abort');
    await rpcClient.call('cloudsync.abort', [taskId]);
  }

  ExecutionPlan planDeleteCloudSyncTask({
    required CloudSyncTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Cloud Sync Task',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudSyncTask),
      summary: 'Deletes cloud sync task "${task.description}" (local and cloud files remain intact).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeletesCloudSyncTaskLocal, {'p0': (task.description).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete cloud sync #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudSync, {'p0': (task.id).toString()}),
          rpcMethod: 'cloudsync.delete',
          rpcParamsPreview: [task.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteCloudSyncTask(int taskId) async {
    _requireWritable('cloudsync.delete');
    await rpcClient.call('cloudsync.delete', [taskId]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 4. Encrypted Deduplicated Cloud Backup / Restic (`cloud_backup.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<CloudBackupTaskDto>> fetchCloudBackupTasks() async {
    try {
      final raw = await rpcClient.call('cloud_backup.query');
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => CloudBackupTaskDto.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  ExecutionPlan planSaveCloudBackupTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = taskId != null;
    final desc = payload['description']?.toString() ?? 'Cloud Backup';
    final redacted = SystemOpsRepository.redactSensitivePreview(payload);
    return ExecutionPlan(
      title: (isEdit ? 'Update Encrypted Cloud Backup' : 'Create Encrypted Cloud Backup'),
          titleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateEncryptedCloudBackup) : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateEncryptedCloudBackup)),
      summary: 'Configures deduplicated encrypted Restic snapshots for "$desc". Store the backup password safely offline.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanConfiguresDeduplicatedEncryptedResticS, {'p0': (desc).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update cloud backup #$taskId' : 'Create cloud backup "$desc"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudBackup, {'p0': (taskId).toString()}) : LocalizedMessage(StoragePlanL10nKey.protPlanCreateCloudBackup, {'p0': (desc).toString()})),
          rpcMethod: isEdit ? 'cloud_backup.update' : 'cloud_backup.create',
          rpcParamsPreview: isEdit ? [taskId, redacted] : [redacted],
        ),
      ],
    );
  }

  Future<void> saveCloudBackupTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) async {
    if (taskId != null) {
      _requireWritable('cloud_backup.update');
      await rpcClient.call(
        'cloud_backup.update',
        [taskId, payload],
        const Duration(seconds: 60),
      );
    } else {
      _requireWritable('cloud_backup.create');
      // TrueNAS synchronously probes/initializes the remote Restic repository
      // during `cloud_backup.create`, which can exceed the default 20s timeout.
      await rpcClient.call(
        'cloud_backup.create',
        [payload],
        const Duration(seconds: 60),
      );
    }
  }

  ExecutionPlan planRunCloudBackupTask({
    required CloudBackupTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Run Encrypted Cloud Backup Now',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunEncryptedCloudBackupNow),
      summary: 'Immediately runs encrypted incremental backup "${task.description}".',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanImmediatelyRunsEncryptedIncrementalBac, {'p0': (task.description).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Start cloud backup #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanStartCloudBackup, {'p0': (task.id).toString()}),
          rpcMethod: 'cloud_backup.sync',
          rpcParamsPreview: [task.id],
        ),
      ],
    );
  }

  Future<void> runCloudBackupTask(int taskId) async {
    _requireWritable('cloud_backup.sync');
    await _jobRunner.dispatchBackgroundJob('cloud_backup.sync', [taskId]);
  }

  ExecutionPlan planAbortCloudBackupTask({
    required CloudBackupTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Abort Encrypted Cloud Backup',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanAbortEncryptedCloudBackup),
      summary: 'Aborts running encrypted cloud backup "${task.description}".',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanAbortsRunningEncryptedCloudBackup, {'p0': (task.description).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Abort cloud backup #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanAbortCloudBackup, {'p0': (task.id).toString()}),
          rpcMethod: 'cloud_backup.abort',
          rpcParamsPreview: [task.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> abortCloudBackupTask(int taskId) async {
    _requireWritable('cloud_backup.abort');
    await rpcClient.call('cloud_backup.abort', [taskId]);
  }

  ExecutionPlan planDeleteCloudBackupTask({
    required CloudBackupTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Cloud Backup Task',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudBackupTask),
      summary: 'Deletes task "${task.description}" (cloud Restic repository data remains intact).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeletesTaskCloudResticRepository, {'p0': (task.description).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete cloud backup #${task.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudBackup, {'p0': (task.id).toString()}),
          rpcMethod: 'cloud_backup.delete',
          rpcParamsPreview: [task.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteCloudBackupTask(int taskId) async {
    _requireWritable('cloud_backup.delete');
    await rpcClient.call('cloud_backup.delete', [taskId]);
  }



}

class DataProtectionRepository extends _DataProtectionRepositoryBase
    with
        _DataProtectionRepositoryReplicationAndRsync {
  DataProtectionRepository({
    required super.rpcClient,
    required super.nasRepository,
  });

  /// Normalizes a `replication.create` / `replication.update` payload to match
  /// TrueNAS 25.10's strict Pydantic + cross-field validation rules:
  /// - `PUSH` requires at least one of `periodic_snapshot_tasks`,
  ///   `also_include_naming_schema`, or `name_regex`.
  /// - Binding `periodic_snapshot_tasks` is mutually exclusive with `schedule`
  ///   on TrueNAS 25.10 (`auto` runs automatically after bound snapshot tasks).
  /// - `PULL` requires `naming_schema` or `name_regex` and must not pass
  ///   `periodic_snapshot_tasks`.
  static Map<String, dynamic> normalizeReplicationPayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    out.putIfAbsent('retention_policy', () => 'SOURCE');
    final direction = (out['direction']?.toString() ?? 'PUSH').toUpperCase();
    out['direction'] = direction;

    final periodic = out['periodic_snapshot_tasks'] is List
        ? (out['periodic_snapshot_tasks'] as List)
            .whereType<num>()
            .map((e) => e.toInt())
            .toList()
        : <int>[];
    final alsoSchemas = out['also_include_naming_schema'] is List
        ? (out['also_include_naming_schema'] as List)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList()
        : <String>[];
    final pullSchemas = out['naming_schema'] is List
        ? (out['naming_schema'] as List)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList()
        : <String>[];
    final nameRegex = out['name_regex']?.toString().trim() ?? '';

    if (direction == 'PUSH') {
      out.remove('naming_schema');
      if (periodic.isNotEmpty) {
        out['periodic_snapshot_tasks'] = periodic;
        // TrueNAS 25.10 forbids `schedule` when `periodic_snapshot_tasks` is bound.
        out.remove('schedule');
      } else {
        out.remove('periodic_snapshot_tasks');
        if (alsoSchemas.isEmpty && nameRegex.isEmpty) {
          out['also_include_naming_schema'] = const ['auto-%Y-%m-%d_%H-%M'];
        } else if (alsoSchemas.isNotEmpty) {
          out['also_include_naming_schema'] = alsoSchemas;
        }
      }
    } else {
      out.remove('periodic_snapshot_tasks');
      out.remove('also_include_naming_schema');
      if (pullSchemas.isEmpty && nameRegex.isEmpty) {
        out['naming_schema'] = const ['auto-%Y-%m-%d_%H-%M'];
      } else if (pullSchemas.isNotEmpty) {
        out['naming_schema'] = pullSchemas;
      }
    }
    if (nameRegex.isEmpty) {
      out.remove('name_regex');
    } else {
      out['name_regex'] = nameRegex;
    }
    if (out['transport'] == 'LOCAL') {
      out.remove('ssh_credentials');
    }
    return out;
  }

  /// Normalizes an `rsynctask.create` / `rsynctask.update` payload for TrueNAS
  /// 25.10 (`additionalProperties: false` — note `ssh_connect_mode` does NOT
  /// exist in 25.10; Keychain SSH mode is selected by passing integer
  /// `ssh_credentials`, whereas manual SSH private-key mode requires
  /// `remoteport` defaulting to 22).
  static Map<String, dynamic> normalizeRsyncTaskPayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    out.remove('ssh_connect_mode'); // Not a valid TrueNAS 25.10 Pydantic key.
    final mode = (out['mode']?.toString() ?? 'SSH').toUpperCase();
    out['mode'] = mode;
    if (mode == 'SSH') {
      out.remove('remotemodule');
      final sshCred = out['ssh_credentials'];
      if (sshCred is num && sshCred.toInt() > 0) {
        out['ssh_credentials'] = sshCred.toInt();
        // Keychain SSH credentials carry host/port inside TrueNAS; omit blank
        // manual host/port fields so Pydantic doesn't complain.
        final host = out['remotehost']?.toString().trim() ?? '';
        if (host.isEmpty) out.remove('remotehost');
        out.remove('remoteport');
      } else {
        out['ssh_credentials'] = null;
        final port = out['remoteport'] is num
            ? (out['remoteport'] as num).toInt().clamp(1, 65535)
            : 22;
        out['remoteport'] = port;
      }
    } else {
      out.remove('remotepath');
      out.remove('remoteport');
      out.remove('ssh_credentials');
      out.remove('ssh_keyscan');
    }
    return out;
  }
}
