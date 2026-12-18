import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Modular repository for the 3-2-1 Data Protection Hub:
/// - Periodic Snapshot Tasks (`pool.snapshottask.*`)
/// - Cloud Sync & Credentials (`cloudsync.*`, `cloudsync.credentials.*`)
/// - Encrypted Deduplicated Cloud Backup / Restic (`cloud_backup.*`)
/// - ZFS Replication (`replication.*`) & SSH Keychain (`keychaincredential.*`)
/// - Rsync Synchronization Tasks (`rsynctask.*`)
class DataProtectionRepository {
  DataProtectionRepository({
    required this.rpcClient,
    required this.sessionRepository,
  });

  final TrueNasRpcClient rpcClient;
  final SessionRepository sessionRepository;

  bool get isReadOnlySession => sessionRepository.isReadOnlySession;
  bool get isConnected => sessionRepository.isConnected;

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<T> runOperation<T>(NasOperation<T> operation) =>
      operation.execute(rpcClient, _jobRunner);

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

  SingleRpcCommand<void> saveSnapshotTaskOp({
    int? taskId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = taskId != null;
    final dataset = payload['dataset']?.toString() ?? '';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdatePeriodicSnapshotTask)
          : const LocalizedMessage(StoragePlanL10nKey.protPlanCreatePeriodicSnapshotTask),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.protPlanConfiguresAutomaticZfsSnapshotRetentio,
        {'p0': dataset},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateSnapshotTask, {'p0': '$taskId'})
          : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateSnapshotTask),
      rpcMethod: isEdit ? 'pool.snapshottask.update' : 'pool.snapshottask.create',
      rpcParams: isEdit ? [taskId, payload] : [payload],
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> runSnapshotTaskOp({required SnapshotTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunPeriodicSnapshotNow),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanImmediatelyTriggersSnapshotTaskOn,
          {'p0': '${task.id}', 'p1': task.dataset},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanTriggerSnapshotTask, {'p0': '${task.id}'}),
        rpcMethod: 'pool.snapshottask.run',
        rpcParams: [task.id],
        isJob: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> deleteSnapshotTaskOp({required SnapshotTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeletePeriodicSnapshotTask),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanStopsAutomatedSnapshotSchedulingFor,
          {'p0': task.dataset},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteSnapshotTask, {'p0': '${task.id}'}),
        rpcMethod: 'pool.snapshottask.delete',
        rpcParams: [task.id],
        isDestructive: true,
        parseResult: (_) {},
      );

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

  SingleRpcCommand<int?> saveCloudCredentialOp({
    int? credentialId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = credentialId != null;
    final name = payload['name']?.toString() ?? 'Cloud Credential';
    return SingleRpcCommand<int?>(
      titleMessage: isEdit
          ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudStorageCredential)
          : const LocalizedMessage(StoragePlanL10nKey.protPlanAddCloudStorageCredential),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.protPlanSavesCloudCredentialSecretKeys,
        {'p0': name},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudCredential, {'p0': '$credentialId'})
          : LocalizedMessage(StoragePlanL10nKey.protPlanCreateCloudCredential, {'p0': name}),
      rpcMethod: isEdit
          ? 'cloudsync.credentials.update'
          : 'cloudsync.credentials.create',
      rpcParams: isEdit ? [credentialId, payload] : [payload],
      redactPreview: true,
      parseResult: (raw) {
        if (isEdit) return credentialId;
        if (raw is Map) return (raw['id'] as num?)?.toInt();
        return (raw as num?)?.toInt();
      },
    );
  }

  SingleRpcCommand<void> deleteCloudCredentialOp({
    required CloudSyncCredentialDto credential,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudCredential),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanRemovesCloudCredentialEnsureNo,
          {'p0': credential.name},
        ),
        stepTitleMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanDeleteCloudCredentialStep,
          {'p0': '${credential.id}'},
        ),
        rpcMethod: 'cloudsync.credentials.delete',
        rpcParams: [credential.id],
        isDestructive: true,
        parseResult: (_) {},
      );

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

  SingleRpcCommand<void> saveCloudSyncTaskOp({
    int? taskId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = taskId != null;
    final desc = payload['description']?.toString() ?? 'Cloud Sync';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudSyncTask)
          : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateCloudSyncTask),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.protPlanConfiguresToSyncLocalFolders,
        {'p0': desc},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudSync, {'p0': '$taskId'})
          : LocalizedMessage(StoragePlanL10nKey.protPlanCreateCloudSync, {'p0': desc}),
      rpcMethod: isEdit ? 'cloudsync.update' : 'cloudsync.create',
      rpcParams: isEdit ? [taskId, payload] : [payload],
      redactPreview: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> runCloudSyncTaskOp({required CloudSyncTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunCloudSyncNow),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanImmediatelyTriggers,
          {'p0': task.description, 'p1': task.direction, 'p2': task.transferMode},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanStartCloudSync, {'p0': '${task.id}'}),
        rpcMethod: 'cloudsync.sync',
        rpcParams: [task.id],
        isBackgroundJob: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> abortCloudSyncTaskOp({required CloudSyncTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanAbortCloudSyncTask),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanSendsAnAbortRequestTo,
          {'p0': task.description},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanAbortCloudSync, {'p0': '${task.id}'}),
        rpcMethod: 'cloudsync.abort',
        rpcParams: [task.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> deleteCloudSyncTaskOp({required CloudSyncTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudSyncTask),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanDeletesCloudSyncTaskLocal,
          {'p0': task.description},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudSync, {'p0': '${task.id}'}),
        rpcMethod: 'cloudsync.delete',
        rpcParams: [task.id],
        isDestructive: true,
        parseResult: (_) {},
      );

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

  SingleRpcCommand<void> saveCloudBackupTaskOp({
    int? taskId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = taskId != null;
    final desc = payload['description']?.toString() ?? 'Cloud Backup';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateEncryptedCloudBackup)
          : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateEncryptedCloudBackup),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.protPlanConfiguresDeduplicatedEncryptedResticS,
        {'p0': desc},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateCloudBackup, {'p0': '$taskId'})
          : LocalizedMessage(StoragePlanL10nKey.protPlanCreateCloudBackup, {'p0': desc}),
      rpcMethod: isEdit ? 'cloud_backup.update' : 'cloud_backup.create',
      rpcParams: isEdit ? [taskId, payload] : [payload],
      callTimeout: const Duration(seconds: 60),
      redactPreview: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> runCloudBackupTaskOp({required CloudBackupTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunEncryptedCloudBackupNow),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanImmediatelyRunsEncryptedIncrementalBac,
          {'p0': task.description},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanStartCloudBackup, {'p0': '${task.id}'}),
        rpcMethod: 'cloud_backup.sync',
        rpcParams: [task.id],
        isBackgroundJob: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> abortCloudBackupTaskOp({required CloudBackupTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanAbortEncryptedCloudBackup),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanAbortsRunningEncryptedCloudBackup,
          {'p0': task.description},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanAbortCloudBackup, {'p0': '${task.id}'}),
        rpcMethod: 'cloud_backup.abort',
        rpcParams: [task.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> deleteCloudBackupTaskOp({required CloudBackupTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudBackupTask),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanDeletesTaskCloudResticRepository,
          {'p0': task.description},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteCloudBackup, {'p0': '${task.id}'}),
        rpcMethod: 'cloud_backup.delete',
        rpcParams: [task.id],
        isDestructive: true,
        parseResult: (_) {},
      );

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
    final raw = await rpcClient.call(
      'keychaincredential.remote_ssh_host_key_scan',
      [
        {'host': host.trim(), 'port': port},
      ],
    );
    return raw?.toString() ?? '';
  }

  SingleRpcCommand<void> saveKeychainCredentialOp({
    int? credentialId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = credentialId != null;
    final name = payload['name']?.toString() ?? 'SSH Credential';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateSshKeychainCredential)
          : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateSshKeychainCredential),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.protPlanSavesForZfsReplicationAnd,
        {'p0': name},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateKeychain, {'p0': '$credentialId'})
          : LocalizedMessage(StoragePlanL10nKey.protPlanCreateKeychain, {'p0': name}),
      rpcMethod:
          isEdit ? 'keychaincredential.update' : 'keychaincredential.create',
      rpcParams: isEdit ? [credentialId, payload] : [payload],
      redactPreview: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteKeychainCredentialOp({
    required KeychainCredentialDto credential,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteSshKeychainCredential),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanRemovesEnsureNoReplicationOr,
          {'p0': credential.name},
        ),
        stepTitleMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanDeleteKeychainCredential,
          {'p0': '${credential.id}'},
        ),
        rpcMethod: 'keychaincredential.delete',
        rpcParams: [credential.id],
        isDestructive: true,
        parseResult: (_) {},
      );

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

  SingleRpcCommand<void> saveReplicationTaskOp({
    int? taskId,
    required Map<String, dynamic> payload,
  }) {
    final normalized = normalizeReplicationPayload(payload);
    final isEdit = taskId != null;
    final name = normalized['name']?.toString() ?? 'ZFS Replication';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateZfsReplicationTask)
          : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateZfsReplicationTask),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.protPlanConfiguresForIncrementalZfsSnapshot,
        {'p0': name},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateReplication, {'p0': '$taskId'})
          : LocalizedMessage(StoragePlanL10nKey.protPlanCreateReplication, {'p0': name}),
      rpcMethod: isEdit ? 'replication.update' : 'replication.create',
      rpcParams: isEdit ? [taskId, normalized] : [normalized],
      redactPreview: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> runReplicationTaskOp({
    required ReplicationTaskDto task,
  }) {
    final args = sessionRepository.activeDialect.buildReplicationRunArgs(task.id);
    return SingleRpcCommand<void>(
      titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunZfsReplicationNow),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.protPlanImmediatelyRunsReplicatingSnapshotsTo,
        {'p0': task.name, 'p1': task.targetDataset},
      ),
      stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanRunReplication, {'p0': '${task.id}'}),
      rpcMethod: 'replication.run',
      rpcParams: args,
      isBackgroundJob: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteReplicationTaskOp({
    required ReplicationTaskDto task,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteZfsReplicationTask),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanDeletesReplicationTaskSourceAnd,
          {'p0': task.name},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteReplication, {'p0': '${task.id}'}),
        rpcMethod: 'replication.delete',
        rpcParams: [task.id],
        isDestructive: true,
        parseResult: (_) {},
      );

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

  SingleRpcCommand<void> saveRsyncTaskOp({
    int? taskId,
    required Map<String, dynamic> payload,
  }) {
    final normalized = normalizeRsyncTaskPayload(payload);
    final isEdit = taskId != null;
    final title = normalized['desc']?.toString().trim().isNotEmpty == true
        ? normalized['desc'].toString()
        : (normalized['path']?.toString() ?? 'Rsync');
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(StoragePlanL10nKey.protPlanUpdateRsyncTask)
          : const LocalizedMessage(StoragePlanL10nKey.protPlanCreateRsyncTask),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.protPlanConfiguresFileLevelIncrementalRsync,
        {'p0': title},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.protPlanUpdateRsyncTaskStep, {'p0': '$taskId'})
          : LocalizedMessage(StoragePlanL10nKey.protPlanCreateRsyncTaskStep, {'p0': title}),
      rpcMethod: isEdit ? 'rsynctask.update' : 'rsynctask.create',
      rpcParams: isEdit ? [taskId, normalized] : [normalized],
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> runRsyncTaskOp({required RsyncTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanRunRsyncTaskNow),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanImmediatelyRunsRsyncTask,
          {'p0': task.displayTitle},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanRunRsyncTask, {'p0': '${task.id}'}),
        rpcMethod: 'rsynctask.run',
        rpcParams: [task.id],
        isBackgroundJob: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> deleteRsyncTaskOp({required RsyncTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.protPlanDeleteRsyncTask),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.protPlanDeletesRsyncTaskSyncedFiles,
          {'p0': task.displayTitle},
        ),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.protPlanDeleteRsyncTaskStep, {'p0': '${task.id}'}),
        rpcMethod: 'rsynctask.delete',
        rpcParams: [task.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 8. Payload Normalizers
  // ═══════════════════════════════════════════════════════════════════════════

  /// Normalizes a `replication.create` / `replication.update` payload to match
  /// TrueNAS 25.10's strict Pydantic + cross-field validation rules.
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
  /// 25.10 (`additionalProperties: false`).
  static Map<String, dynamic> normalizeRsyncTaskPayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    out.remove('ssh_connect_mode');
    final mode = (out['mode']?.toString() ?? 'SSH').toUpperCase();
    out['mode'] = mode;
    if (mode == 'SSH') {
      out.remove('remotemodule');
      final sshCred = out['ssh_credentials'];
      if (sshCred is num && sshCred.toInt() > 0) {
        out['ssh_credentials'] = sshCred.toInt();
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
