import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/repositories/dashboard_snapshot_repository.dart';
import 'package:pooldeck/data/repositories/files_and_backup_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

/// Test-only wiring helper assembling PoolDeck's 5 peer repositories around a
/// shared [SessionRepository] without re-introducing a production god-class.
class TestRepositoryBundle {
  TestRepositoryBundle({
    required TrueNasRpcClient rpcClient,
    required SecureVaultService vaultService,
    EndpointResolver? endpointResolver,
    ConfigVaultService? configVaultService,
  }) : session = SessionRepository(
          rpcClient: rpcClient,
          vaultService: vaultService,
          endpointResolver: endpointResolver ?? EndpointResolver(),
          configVaultService: configVaultService,
        ) {
    storage = StorageAndSpacesRepository(sessionRepository: session);
    apps = AppsAndCatalogRepository(
      sessionRepository: session,
      storageRepository: storage,
    );
    snapshot = DashboardSnapshotRepository(
      sessionRepository: session,
      storageRepository: storage,
      appsRepository: apps,
    );
    files = FilesAndBackupRepository(
      sessionRepository: session,
      storageRepository: storage,
      snapshotRepository: snapshot,
    );
  }

  final SessionRepository session;
  late final StorageAndSpacesRepository storage;
  late final AppsAndCatalogRepository apps;
  late final DashboardSnapshotRepository snapshot;
  late final FilesAndBackupRepository files;
}
