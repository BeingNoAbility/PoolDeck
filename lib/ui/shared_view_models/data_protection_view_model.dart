import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

/// Lazy-loaded ViewModel for the 3-2-1 Data Protection Hub.
class DataProtectionViewModel extends SessionScopedViewModel {
  DataProtectionViewModel({
    required this.repository,
    required this.dashboardViewModel,
  });

  final DataProtectionRepository repository;
  final DashboardViewModel dashboardViewModel;

  List<SnapshotTaskDto> _snapshotTasks = const [];
  List<CloudSyncProviderDto> _cloudProviders = const [];
  List<CloudSyncCredentialDto> _cloudCredentials = const [];
  List<CloudSyncTaskDto> _cloudSyncTasks = const [];
  List<CloudBackupTaskDto> _cloudBackupTasks = const [];
  List<KeychainCredentialDto> _keychainCredentials = const [];
  List<ReplicationTaskDto> _replicationTasks = const [];
  List<RsyncTaskDto> _rsyncTasks = const [];

  bool get isReadOnlySession => repository.isReadOnlySession;

  List<SnapshotTaskDto> get snapshotTasks => _snapshotTasks;
  List<CloudSyncProviderDto> get cloudProviders => _cloudProviders;
  List<CloudSyncCredentialDto> get cloudCredentials => _cloudCredentials;
  List<CloudSyncTaskDto> get cloudSyncTasks => _cloudSyncTasks;
  List<CloudBackupTaskDto> get cloudBackupTasks => _cloudBackupTasks;
  List<KeychainCredentialDto> get keychainCredentials => _keychainCredentials;
  List<ReplicationTaskDto> get replicationTasks => _replicationTasks;
  List<RsyncTaskDto> get rsyncTasks => _rsyncTasks;

  int get activeLocalSnapshotCount =>
      _snapshotTasks.where((t) => t.enabled).length;
  int get activeOffsiteCloudCount =>
      _cloudSyncTasks.where((t) => t.enabled).length +
      _cloudBackupTasks.where((t) => t.enabled).length;
  int get activeReplicationAndRsyncCount =>
      _replicationTasks.where((t) => t.enabled).length +
      _rsyncTasks.where((t) => t.enabled).length;

  @override
  void onClearState() {
    _snapshotTasks = const [];
    _cloudProviders = const [];
    _cloudCredentials = const [];
    _cloudSyncTasks = const [];
    _cloudBackupTasks = const [];
    _keychainCredentials = const [];
    _replicationTasks = const [];
    _rsyncTasks = const [];
  }

  Future<void> loadAll({bool force = false}) => runSingleLoad<List<dynamic>>(
        isConnected: repository.isConnected,
        force: force,
        fetch: () => Future.wait<dynamic>([
          repository.fetchSnapshotTasks(),
          repository.fetchCloudProviders(),
          repository.fetchCloudCredentials(),
          repository.fetchCloudSyncTasks(),
          repository.fetchCloudBackupTasks(),
          repository.fetchKeychainCredentials(),
          repository.fetchReplicationTasks(),
          repository.fetchRsyncTasks(),
        ]),
        apply: (results) {
          _snapshotTasks = results[0] as List<SnapshotTaskDto>;
          _cloudProviders = results[1] as List<CloudSyncProviderDto>;
          _cloudCredentials = results[2] as List<CloudSyncCredentialDto>;
          _cloudSyncTasks = results[3] as List<CloudSyncTaskDto>;
          _cloudBackupTasks = results[4] as List<CloudBackupTaskDto>;
          _keychainCredentials = results[5] as List<KeychainCredentialDto>;
          _replicationTasks = results[6] as List<ReplicationTaskDto>;
          _rsyncTasks = results[7] as List<RsyncTaskDto>;
        },
      );

  /// Executes any data-protection [NasOperation] with busy/error tracking,
  /// session-generation fencing, and automatic cache reload.
  Future<T> executeOperation<T>(
    NasOperation<T> operation, {
    bool refreshDashboard = true,
  }) =>
      executeNasOperation<T>(
        operation,
        dispatch: repository.runOperation,
        reload: () async {
          await loadAll(force: true);
          if (refreshDashboard) {
            await dashboardViewModel.refresh();
          }
        },
      );

  Future<({bool valid, String message})> verifyCloudCredential(
    Map<String, dynamic> payload,
  ) =>
      repository.verifyCloudCredential(payload);

  Future<({String privateKey, String publicKey})> generateSshKeyPair() =>
      repository.generateSshKeyPair();

  Future<String> scanRemoteSshHostKey({required String host, int port = 22}) =>
      repository.scanRemoteSshHostKey(host: host, port: port);
}
