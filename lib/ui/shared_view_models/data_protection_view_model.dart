import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

/// Lazy-loaded ViewModel for the 3-2-1 Data Protection Hub.
///
/// Decoupled from [DashboardViewModel] so initial overview boot has zero extra
/// RPC overhead; loads all 5 protection pipelines + Cloud/SSH credential vaults
/// on demand when the user opens Data Protection Hub.
class DataProtectionViewModel extends ChangeNotifier {
  DataProtectionViewModel({
    required this.repository,
    required this.dashboardViewModel,
  });

  final DataProtectionRepository repository;
  final DashboardViewModel dashboardViewModel;

  bool _loading = false;
  bool _loaded = false;
  bool _busy = false;
  bool _disposed = false;
  String? _loadError;
  String? _lastActionError;

  List<SnapshotTaskDto> _snapshotTasks = const [];
  List<CloudSyncProviderDto> _cloudProviders = const [];
  List<CloudSyncCredentialDto> _cloudCredentials = const [];
  List<CloudSyncTaskDto> _cloudSyncTasks = const [];
  List<CloudBackupTaskDto> _cloudBackupTasks = const [];
  List<KeychainCredentialDto> _keychainCredentials = const [];
  List<ReplicationTaskDto> _replicationTasks = const [];
  List<RsyncTaskDto> _rsyncTasks = const [];

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  // --- Getters ---
  bool get isReadOnlySession => repository.isReadOnlySession;
  bool get loading => _loading;
  bool get loaded => _loaded;
  bool get isBusy => _busy;
  String? get loadError => _loadError;
  String? get lastActionError => _lastActionError;

  List<SnapshotTaskDto> get snapshotTasks => _snapshotTasks;
  List<CloudSyncProviderDto> get cloudProviders => _cloudProviders;
  List<CloudSyncCredentialDto> get cloudCredentials => _cloudCredentials;
  List<CloudSyncTaskDto> get cloudSyncTasks => _cloudSyncTasks;
  List<CloudBackupTaskDto> get cloudBackupTasks => _cloudBackupTasks;
  List<KeychainCredentialDto> get keychainCredentials => _keychainCredentials;
  List<ReplicationTaskDto> get replicationTasks => _replicationTasks;
  List<RsyncTaskDto> get rsyncTasks => _rsyncTasks;

  // 3-2-1 posture summary counts
  int get activeLocalSnapshotCount =>
      _snapshotTasks.where((t) => t.enabled).length;
  int get activeOffsiteCloudCount =>
      _cloudSyncTasks.where((t) => t.enabled).length +
      _cloudBackupTasks.where((t) => t.enabled).length;
  int get activeReplicationAndRsyncCount =>
      _replicationTasks.where((t) => t.enabled).length +
      _rsyncTasks.where((t) => t.enabled).length;

  int _sessionGeneration = 0;

  /// Refreshes read-only lock state in UI without wiping cached server data.
  void notifySessionChanged() => notifyListeners();

  void clear() {
    _sessionGeneration++;
    _loaded = false;
    _loading = false;
    _busy = false;
    _loadError = null;
    _lastActionError = null;
    _snapshotTasks = const [];
    _cloudProviders = const [];
    _cloudCredentials = const [];
    _cloudSyncTasks = const [];
    _cloudBackupTasks = const [];
    _keychainCredentials = const [];
    _replicationTasks = const [];
    _rsyncTasks = const [];
    _safeNotify();
  }

  Future<void> loadAll({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loading) return;
    if (_loaded && !force) return;

    final gen = _sessionGeneration;
    _loading = true;
    _loadError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchSnapshotTasks(),
        repository.fetchCloudProviders(),
        repository.fetchCloudCredentials(),
        repository.fetchCloudSyncTasks(),
        repository.fetchCloudBackupTasks(),
        repository.fetchKeychainCredentials(),
        repository.fetchReplicationTasks(),
        repository.fetchRsyncTasks(),
      ]);
      if (gen != _sessionGeneration) return;
      _snapshotTasks = results[0] as List<SnapshotTaskDto>;
      _cloudProviders = results[1] as List<CloudSyncProviderDto>;
      _cloudCredentials = results[2] as List<CloudSyncCredentialDto>;
      _cloudSyncTasks = results[3] as List<CloudSyncTaskDto>;
      _cloudBackupTasks = results[4] as List<CloudBackupTaskDto>;
      _keychainCredentials = results[5] as List<KeychainCredentialDto>;
      _replicationTasks = results[6] as List<ReplicationTaskDto>;
      _rsyncTasks = results[7] as List<RsyncTaskDto>;
      _loaded = true;
    } catch (e) {
      if (gen != _sessionGeneration) return;
      _loadError = e.toString();
    } finally {
      if (gen == _sessionGeneration) {
        _loading = false;
        _safeNotify();
      }
    }
  }

  Future<bool> _runMutation(
    Future<void> Function() action, {
    bool refreshDashboard = true,
  }) async {
    _busy = true;
    _lastActionError = null;
    _safeNotify();
    try {
      await action();
      await loadAll(force: true);
      if (refreshDashboard) {
        await dashboardViewModel.refresh();
      }
      return true;
    } catch (e) {
      _lastActionError = e.toString();
      return false;
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  // --- Snapshot Tasks ---
  ExecutionPlan planSaveSnapshotTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveSnapshotTask(
        taskId: taskId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveSnapshotTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveSnapshotTask(taskId: taskId, payload: payload),
      );

  ExecutionPlan planRunSnapshotTask({
    required SnapshotTaskDto task,
    required bool isZh,
  }) =>
      repository.planRunSnapshotTask(task: task, isZh: isZh);

  Future<bool> runSnapshotTask(int taskId) =>
      _runMutation(() => repository.runSnapshotTask(taskId));

  ExecutionPlan planDeleteSnapshotTask({
    required SnapshotTaskDto task,
    required bool isZh,
  }) =>
      repository.planDeleteSnapshotTask(task: task, isZh: isZh);

  Future<bool> deleteSnapshotTask(int taskId) =>
      _runMutation(() => repository.deleteSnapshotTask(taskId));

  // --- Cloud Credentials ---
  Future<({bool valid, String message})> verifyCloudCredential(
    Map<String, dynamic> payload,
  ) =>
      repository.verifyCloudCredential(payload);

  ExecutionPlan planSaveCloudCredential({
    int? credentialId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveCloudCredential(
        credentialId: credentialId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveCloudCredential({
    int? credentialId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveCloudCredential(
          credentialId: credentialId,
          payload: payload,
        ),
        refreshDashboard: false,
      );

  ExecutionPlan planDeleteCloudCredential({
    required CloudSyncCredentialDto credential,
    required bool isZh,
  }) =>
      repository.planDeleteCloudCredential(credential: credential, isZh: isZh);

  Future<bool> deleteCloudCredential(int credentialId) => _runMutation(
        () => repository.deleteCloudCredential(credentialId),
        refreshDashboard: false,
      );

  // --- Cloud Sync ---
  ExecutionPlan planSaveCloudSyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveCloudSyncTask(
        taskId: taskId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveCloudSyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveCloudSyncTask(taskId: taskId, payload: payload),
      );

  ExecutionPlan planRunCloudSyncTask({
    required CloudSyncTaskDto task,
    required bool isZh,
  }) =>
      repository.planRunCloudSyncTask(task: task, isZh: isZh);

  Future<bool> runCloudSyncTask(int taskId) =>
      _runMutation(() => repository.runCloudSyncTask(taskId));

  ExecutionPlan planAbortCloudSyncTask({
    required CloudSyncTaskDto task,
    required bool isZh,
  }) =>
      repository.planAbortCloudSyncTask(task: task, isZh: isZh);

  Future<bool> abortCloudSyncTask(int taskId) =>
      _runMutation(() => repository.abortCloudSyncTask(taskId));

  ExecutionPlan planDeleteCloudSyncTask({
    required CloudSyncTaskDto task,
    required bool isZh,
  }) =>
      repository.planDeleteCloudSyncTask(task: task, isZh: isZh);

  Future<bool> deleteCloudSyncTask(int taskId) =>
      _runMutation(() => repository.deleteCloudSyncTask(taskId));

  // --- Encrypted Cloud Backup / Restic ---
  ExecutionPlan planSaveCloudBackupTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveCloudBackupTask(
        taskId: taskId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveCloudBackupTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveCloudBackupTask(taskId: taskId, payload: payload),
      );

  ExecutionPlan planRunCloudBackupTask({
    required CloudBackupTaskDto task,
    required bool isZh,
  }) =>
      repository.planRunCloudBackupTask(task: task, isZh: isZh);

  Future<bool> runCloudBackupTask(int taskId) =>
      _runMutation(() => repository.runCloudBackupTask(taskId));

  ExecutionPlan planAbortCloudBackupTask({
    required CloudBackupTaskDto task,
    required bool isZh,
  }) =>
      repository.planAbortCloudBackupTask(task: task, isZh: isZh);

  Future<bool> abortCloudBackupTask(int taskId) =>
      _runMutation(() => repository.abortCloudBackupTask(taskId));

  ExecutionPlan planDeleteCloudBackupTask({
    required CloudBackupTaskDto task,
    required bool isZh,
  }) =>
      repository.planDeleteCloudBackupTask(task: task, isZh: isZh);

  Future<bool> deleteCloudBackupTask(int taskId) =>
      _runMutation(() => repository.deleteCloudBackupTask(taskId));

  // --- SSH Keychain ---
  Future<({String privateKey, String publicKey})> generateSshKeyPair() =>
      repository.generateSshKeyPair();

  Future<String> scanRemoteSshHostKey({required String host, int port = 22}) =>
      repository.scanRemoteSshHostKey(host: host, port: port);

  ExecutionPlan planSaveKeychainCredential({
    int? credentialId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveKeychainCredential(
        credentialId: credentialId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveKeychainCredential({
    int? credentialId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveKeychainCredential(
          credentialId: credentialId,
          payload: payload,
        ),
        refreshDashboard: false,
      );

  ExecutionPlan planDeleteKeychainCredential({
    required KeychainCredentialDto credential,
    required bool isZh,
  }) =>
      repository.planDeleteKeychainCredential(
        credential: credential,
        isZh: isZh,
      );

  Future<bool> deleteKeychainCredential(int credentialId) => _runMutation(
        () => repository.deleteKeychainCredential(credentialId),
        refreshDashboard: false,
      );

  // --- ZFS Replication ---
  ExecutionPlan planSaveReplicationTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveReplicationTask(
        taskId: taskId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveReplicationTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveReplicationTask(taskId: taskId, payload: payload),
      );

  ExecutionPlan planRunReplicationTask({
    required ReplicationTaskDto task,
    required bool isZh,
  }) =>
      repository.planRunReplicationTask(task: task, isZh: isZh);

  Future<bool> runReplicationTask(int taskId) =>
      _runMutation(() => repository.runReplicationTask(taskId));

  ExecutionPlan planDeleteReplicationTask({
    required ReplicationTaskDto task,
    required bool isZh,
  }) =>
      repository.planDeleteReplicationTask(task: task, isZh: isZh);

  Future<bool> deleteReplicationTask(int taskId) =>
      _runMutation(() => repository.deleteReplicationTask(taskId));

  // --- Rsync Tasks ---
  ExecutionPlan planSaveRsyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveRsyncTask(
        taskId: taskId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveRsyncTask({
    int? taskId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveRsyncTask(taskId: taskId, payload: payload),
        refreshDashboard: false,
      );

  ExecutionPlan planRunRsyncTask({
    required RsyncTaskDto task,
    required bool isZh,
  }) =>
      repository.planRunRsyncTask(task: task, isZh: isZh);

  Future<bool> runRsyncTask(int taskId) => _runMutation(
        () => repository.runRsyncTask(taskId),
        refreshDashboard: false,
      );

  ExecutionPlan planDeleteRsyncTask({
    required RsyncTaskDto task,
    required bool isZh,
  }) =>
      repository.planDeleteRsyncTask(task: task, isZh: isZh);

  Future<bool> deleteRsyncTask(int taskId) => _runMutation(
        () => repository.deleteRsyncTask(taskId),
        refreshDashboard: false,
      );
}
