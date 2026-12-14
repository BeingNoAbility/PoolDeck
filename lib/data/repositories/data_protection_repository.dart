import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

/// Dedicated modular repository for v0.9.0 3-2-1 Data Protection Hub:
/// - Periodic Snapshot Tasks (`pool.snapshottask.*`)
/// - Cloud Sync & Credentials (`cloudsync.*`, `cloudsync.credentials.*`)
/// - Encrypted Deduplicated Cloud Backup / Restic (`cloud_backup.*`)
/// - ZFS Replication (`replication.*`) & SSH Keychain (`keychaincredential.*`)
/// - Rsync Synchronization Tasks (`rsynctask.*`)
///
/// Shares the active [TrueNasRpcClient] & Read-Only session guard owned by
/// [NasRepository] while keeping initial Dashboard boot overhead at zero.
class DataProtectionRepository {
  DataProtectionRepository({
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
      title: isZh
          ? (isEdit ? '更新定期快照计划' : '创建定期快照计划')
          : (isEdit ? 'Update Periodic Snapshot Task' : 'Create Periodic Snapshot Task'),
      summary: isZh
          ? '为数据集 $dataset 配置自动 ZFS 快照保留与调度策略，防止误删与勒索软件。'
          : 'Configures automatic ZFS snapshot retention and schedule for $dataset.',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新定期快照 #$taskId' : '新建定期快照计划')
              : (isEdit ? 'Update snapshot task #$taskId' : 'Create snapshot task'),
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
      title: isZh ? '立即执行定期快照任务' : 'Run Periodic Snapshot Now',
      summary: isZh
          ? '将立即按任务 #${task.id} 规则对 ${task.dataset} 拍摄一次瞬时快照（零停机、秒级完成）。'
          : 'Immediately triggers snapshot task #${task.id} on ${task.dataset} (zero downtime).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '手动触发快照任务 #${task.id}' : 'Trigger snapshot task #${task.id}',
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
      title: isZh ? '删除定期快照任务' : 'Delete Periodic Snapshot Task',
      summary: isZh
          ? '停止 ${task.dataset} 的自动快照调度（已拍摄的历史快照不会被立即删除）。'
          : 'Stops automated snapshot scheduling for ${task.dataset} (existing snapshots remain).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除快照任务 #${task.id}' : 'Delete snapshot task #${task.id}',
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
      title: isZh
          ? (isEdit ? '更新云存储凭证' : '新增云存储凭证')
          : (isEdit ? 'Update Cloud Storage Credential' : 'Add Cloud Storage Credential'),
      summary: isZh
          ? '保存云端对象存储/网盘连接凭证「$name」，密钥字段仅由 TrueNAS 服务端安全加密保存。'
          : 'Saves cloud credential "$name". Secret keys are redacted from previews and encrypted by TrueNAS.',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新云凭证 #$credentialId' : '创建云凭证「$name」')
              : (isEdit ? 'Update cloud credential #$credentialId' : 'Create cloud credential "$name"'),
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
      title: isZh ? '删除云存储凭证' : 'Delete Cloud Credential',
      summary: isZh
          ? '删除云凭证「${credential.name}」（请确保没有云同步或云备份任务仍在引用它）。'
          : 'Removes cloud credential "${credential.name}" (ensure no tasks reference it).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除云凭证 #${credential.id}' : 'Delete cloud credential #${credential.id}',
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
      title: isZh
          ? (isEdit ? '更新云同步任务' : '创建云同步任务')
          : (isEdit ? 'Update Cloud Sync Task' : 'Create Cloud Sync Task'),
      summary: isZh
          ? '配置「$desc」将本地目录与云端对象存储/网盘保持定时异地同步。'
          : 'Configures "$desc" to sync local folders with off-site cloud storage.',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新云同步任务 #$taskId' : '新建云同步任务「$desc」')
              : (isEdit ? 'Update cloud sync #$taskId' : 'Create cloud sync "$desc"'),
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
      title: isZh ? '立即执行云同步' : 'Run Cloud Sync Now',
      summary: isZh
          ? '立即运行「${task.description}」（${task.direction} / ${task.transferMode}）。'
          : 'Immediately triggers "${task.description}" (${task.direction} / ${task.transferMode}).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '启动云同步任务 #${task.id}' : 'Start cloud sync #${task.id}',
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
      title: isZh ? '中止云同步任务' : 'Abort Cloud Sync Task',
      summary: isZh
          ? '发送中止指令停止正在运行的「${task.description}」。'
          : 'Sends an abort request to stop running task "${task.description}".',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '中止云同步 #${task.id}' : 'Abort cloud sync #${task.id}',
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
      title: isZh ? '删除云同步任务' : 'Delete Cloud Sync Task',
      summary: isZh
          ? '删除云同步任务「${task.description}」（不会删除本地或云端已有文件）。'
          : 'Deletes cloud sync task "${task.description}" (local and cloud files remain intact).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除云同步任务 #${task.id}' : 'Delete cloud sync #${task.id}',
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
      title: isZh
          ? (isEdit ? '更新加密云备份 (Restic)' : '创建加密云备份 (Restic)')
          : (isEdit ? 'Update Encrypted Cloud Backup' : 'Create Encrypted Cloud Backup'),
      summary: isZh
          ? '使用 Restic 对「$desc」执行去重端到端加密云端版本备份，请务必妥善离线保管备份加密密码。'
          : 'Configures deduplicated encrypted Restic snapshots for "$desc". Store the backup password safely offline.',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新加密云备份 #$taskId' : '新建加密云备份「$desc」')
              : (isEdit ? 'Update cloud backup #$taskId' : 'Create cloud backup "$desc"'),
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
      title: isZh ? '立即执行加密云备份' : 'Run Encrypted Cloud Backup Now',
      summary: isZh
          ? '立即将「${task.description}」增量加密上传至云端仓库。'
          : 'Immediately runs encrypted incremental backup "${task.description}".',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '启动加密云备份 #${task.id}' : 'Start cloud backup #${task.id}',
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
      title: isZh ? '中止加密云备份' : 'Abort Encrypted Cloud Backup',
      summary: isZh
          ? '中止正在进行的加密云备份「${task.description}」。'
          : 'Aborts running encrypted cloud backup "${task.description}".',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '中止加密云备份 #${task.id}' : 'Abort cloud backup #${task.id}',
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
      title: isZh ? '删除加密云备份任务' : 'Delete Cloud Backup Task',
      summary: isZh
          ? '删除任务「${task.description}」（云端已上传的加密快照仓库数据不会被删除）。'
          : 'Deletes task "${task.description}" (cloud Restic repository data remains intact).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除加密云备份 #${task.id}' : 'Delete cloud backup #${task.id}',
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
      title: isZh
          ? (isEdit ? '更新 SSH 密钥链凭证' : '创建 SSH 密钥链凭证')
          : (isEdit ? 'Update SSH Keychain Credential' : 'Create SSH Keychain Credential'),
      summary: isZh
          ? '保存「$name」供 ZFS 异地复制与 Rsync SSH 免密通道使用（私钥已在预览中自动脱敏）。'
          : 'Saves "$name" for ZFS Replication and Rsync SSH transport (private keys are redacted).',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新密钥链 #$credentialId' : '新建密钥链「$name」')
              : (isEdit ? 'Update keychain #$credentialId' : 'Create keychain "$name"'),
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
      title: isZh ? '删除 SSH 密钥链凭证' : 'Delete SSH Keychain Credential',
      summary: isZh
          ? '移除「${credential.name}」（请先解除依赖它的复制或 Rsync 任务）。'
          : 'Removes "${credential.name}" (ensure no replication or rsync tasks depend on it).',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? '删除密钥链凭证 #${credential.id}'
              : 'Delete keychain credential #${credential.id}',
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

  ExecutionPlan planSaveReplicationTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = normalizeReplicationPayload(payload);
    final isEdit = taskId != null;
    final name = normalized['name']?.toString() ?? 'ZFS Replication';
    return ExecutionPlan(
      title: isZh
          ? (isEdit ? '更新 ZFS 复制任务' : '创建 ZFS 复制任务')
          : (isEdit ? 'Update ZFS Replication Task' : 'Create ZFS Replication Task'),
      summary: isZh
          ? '配置「$name」执行 ZFS 块级增量快照复制（支持本机跨池或 SSH 异地 TrueNAS 容灾）。'
          : 'Configures "$name" for incremental ZFS snapshot replication (local pool-to-pool or remote SSH).',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新 ZFS 复制 #$taskId' : '新建 ZFS 复制「$name」')
              : (isEdit ? 'Update replication #$taskId' : 'Create replication "$name"'),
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
    final normalized = normalizeReplicationPayload(payload);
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
      title: isZh ? '立即运行 ZFS 复制' : 'Run ZFS Replication Now',
      summary: isZh
          ? '立即触发「${task.name}」向目标 ${task.targetDataset} 推送增量快照。'
          : 'Immediately runs "${task.name}" replicating snapshots to ${task.targetDataset}.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '运行 ZFS 复制 #${task.id}' : 'Run replication #${task.id}',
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
      title: isZh ? '删除 ZFS 复制任务' : 'Delete ZFS Replication Task',
      summary: isZh
          ? '删除复制任务「${task.name}」（源与目标数据集及已复制快照保持不变）。'
          : 'Deletes replication task "${task.name}" (source and target datasets remain untouched).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除 ZFS 复制 #${task.id}' : 'Delete replication #${task.id}',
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

  ExecutionPlan planSaveRsyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = normalizeRsyncTaskPayload(payload);
    final isEdit = taskId != null;
    final title = normalized['desc']?.toString().trim().isNotEmpty == true
        ? normalized['desc'].toString()
        : (normalized['path']?.toString() ?? 'Rsync');
    return ExecutionPlan(
      title: isZh
          ? (isEdit ? '更新 Rsync 同步任务' : '创建 Rsync 同步任务')
          : (isEdit ? 'Update Rsync Task' : 'Create Rsync Task'),
      summary: isZh
          ? '配置 Rsync 文件级增量同步「$title」（兼容其他 NAS 与 Linux 服务器）。'
          : 'Configures file-level incremental Rsync task "$title".',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新 Rsync 任务 #$taskId' : '新建 Rsync 任务「$title」')
              : (isEdit ? 'Update rsync task #$taskId' : 'Create rsync task "$title"'),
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
    final normalized = normalizeRsyncTaskPayload(payload);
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
      title: isZh ? '立即执行 Rsync 同步' : 'Run Rsync Task Now',
      summary: isZh
          ? '立即运行 Rsync「${task.displayTitle}」。'
          : 'Immediately runs Rsync task "${task.displayTitle}".',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '运行 Rsync 任务 #${task.id}' : 'Run rsync task #${task.id}',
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
      title: isZh ? '删除 Rsync 任务' : 'Delete Rsync Task',
      summary: isZh
          ? '删除 Rsync 同步任务「${task.displayTitle}」（已同步的文件保留不变）。'
          : 'Deletes Rsync task "${task.displayTitle}" (synced files are kept).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除 Rsync 任务 #${task.id}' : 'Delete rsync task #${task.id}',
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
