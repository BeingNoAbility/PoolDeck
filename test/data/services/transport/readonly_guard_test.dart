import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';

import '../../../fakes/strict_demo_server.dart';
import '../../../fakes/test_repository_bundle.dart';

void main() {
  group('Transport-Layer Read-Only Guardrail & RBAC Detection', () {
    test('TrueNasRpcClient whitelist blocks all write RPCs when enforced', () {
      final client = TrueNasRpcClient()..readOnlyEnforced = true;

      // Read-only methods pass (including v0.6 catalog/file inspection)
      expect(() => client.assertMethodAllowed('pool.query'), returnsNormally);
      expect(() => client.assertMethodAllowed('disk.details'), returnsNormally);
      expect(() => client.assertMethodAllowed('service.query'), returnsNormally);
      expect(() => client.assertMethodAllowed('app.available'), returnsNormally);
      expect(
        () => client.assertMethodAllowed('catalog.get_app_details'),
        returnsNormally,
      );
      expect(() => client.assertMethodAllowed('filesystem.stat'), returnsNormally);
      // v0.6: read-only file preview/download strictly under `/mnt/` is allowed
      expect(
        () => client.assertMethodAllowed(
          'core.download',
          ['filesystem.get', ['/mnt/tank/photos/cover.jpg'], 'cover.jpg', false],
        ),
        returnsNormally,
      );

      // v0.5 security hardening: core.download(config.save) AND non-/mnt/
      // filesystem.get paths are strictly blocked in Read-Only Inspection Mode!
      expect(
        () => client.assertMethodAllowed('core.download', ['config.save']),
        throwsA(isA<ReadOnlySessionException>()),
      );
      expect(
        () => client.assertMethodAllowed(
          'core.download',
          ['filesystem.get', ['/etc/passwd'], 'passwd', false],
        ),
        throwsA(isA<ReadOnlySessionException>()),
      );
      expect(
        () => client.assertMethodAllowed(
          'core.download',
          ['filesystem.get', ['/mnt/tank/../../etc/shadow'], 'shadow', false],
        ),
        throwsA(isA<ReadOnlySessionException>()),
      );

      // Mutating methods are blocked before hitting the socket
      for (final writeMethod in const [
        'api_key.create',
        'pool.create',
        'pool.replace',
        'pool.dataset.create',
        'filesystem.setacl',
        'filesystem.mkdir',
        'sharing.smb.create',
        'pool.snapshot.rollback',
        'docker.update',
        'app.create',
        'app.delete',
        'app.rollback',
        'app.convert_to_custom',
        'app.pull_images',
        'catalog.sync',
      ]) {
        expect(
          () => client.assertMethodAllowed(writeMethod),
          throwsA(isA<ReadOnlySessionException>()),
          reason: '$writeMethod must be blocked in Read-Only Inspection Mode',
        );
      }
    });

    test('Client Read-Only login skips api_key.create, blocks writes, and supports unlocking', () async {
      final server = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await server.start();
      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final repo = bundle.session;

      try {
        final profile = NasServerProfile(
          id: 'ro-client-test',
          name: 'RO Test',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
        );

        await repo.connect(
          profile: profile,
          username: server.validUsername,
          password: server.validPassword,
          readOnlyMode: true,
        );

        expect(repo.accessMode, equals(SessionAccessMode.clientReadOnly));
        expect(repo.isReadOnlySession, isTrue);
        expect(repo.canUnlockFullAdmin, isTrue);
        // Zero-write guarantee: no API key was minted or saved during RO password login!
        expect(await vault.getApiKey(profile.id), isNull);

        // Full read-only dashboard snapshot succeeds cleanly
        final snap = await bundle.snapshot.fetchDashboardSnapshot();
        expect(snap.pools.length, equals(2));
        expect(snap.services, isNotEmpty);

        // Mutating RPCs throw ReadOnlySessionException before leaving client
        await expectLater(
          () => bundle.storage.timeMachine.createManualSnapshot(dataset: 'tank/photos', name: 'blocked'),
          throwsA(isA<ReadOnlySessionException>()),
        );
        await expectLater(
          bundle.storage
              .createPool(
                name: 'blocked',
                profile: PoolRedundancyProfile.mirror,
                selectedDisks: snap.unusedDisks.take(2).toList(),
              )
              .toList(),
          throwsA(isA<ReadOnlySessionException>()),
        );

        // Unlock client Read-Only -> writes are permitted again
        repo.setClientReadOnly(false);
        expect(repo.accessMode, equals(SessionAccessMode.fullAdmin));
        final created = await bundle.storage.timeMachine.createManualSnapshot(
          dataset: 'tank/photos',
          name: 'allowed-after-unlock',
        );
        expect(created.snapshotName, equals('allowed-after-unlock'));
      } finally {
        await repo.disconnect();
        await rpc.dispose();
        await server.stop();
      }
    });

    test('Server READONLY_ADMIN RBAC role locks session permanently (cannot unlock client-side)', () async {
      final server = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        simulateReadOnlyUser: true,
      ).server;
      await server.start();
      final rpc = TrueNasRpcClient();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );

      try {
        final profile = NasServerProfile(
          id: 'ro-server-rbac',
          name: 'RBAC RO',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
        );

        // Even if caller passes readOnlyMode: false with an API key,
        // `auth.me` returning READONLY_ADMIN forces serverReadOnly mode!
        await repo.connect(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: false,
        );

        expect(repo.accessMode, equals(SessionAccessMode.serverReadOnly));
        expect(repo.isReadOnlySession, isTrue);
        expect(repo.canUnlockFullAdmin, isFalse);

        // Attempting to unlock client-side must remain locked!
        repo.setClientReadOnly(false);
        expect(repo.accessMode, equals(SessionAccessMode.serverReadOnly));
        expect(rpc.readOnlyEnforced, isTrue);
      } finally {
        await repo.disconnect();
        await rpc.dispose();
        await server.stop();
      }
    });
  });
}
