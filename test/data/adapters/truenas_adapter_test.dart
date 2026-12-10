import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_factory.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_v25.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_v26.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

import '../../fakes/fake_truenas_server.dart';

void main() {
  group('TrueNasVersion & TrueNasAdapterFactory', () {
    test('parses 25.04+ and routes to V25 or V26 adapter while rejecting 24.10',
        () {
      final rpc = TrueNasRpcClient();
      const factory = TrueNasAdapterFactory();

      final v25 = factory.forVersionString(
        rpcClient: rpc,
        rawVersion: 'TrueNAS-SCALE-25.10.1',
      );
      expect(v25, isA<TrueNasAdapterV25>());
      expect(v25, isNot(isA<TrueNasAdapterV26>()));
      expect(v25.capabilities.version.shortLabel, equals('25.10.1'));

      final v26 = factory.forVersionString(
        rpcClient: rpc,
        rawVersion: 'TrueNAS-26.04.0',
      );
      expect(v26, isA<TrueNasAdapterV26>());

      expect(
        () => factory.forVersionString(
          rpcClient: rpc,
          rawVersion: 'TrueNAS-SCALE-24.10.2',
        ),
        throwsA(isA<TrueNasUnsupportedVersionException>()),
      );
    });
  });

  group('TrueNasAdapterV25 & V26 end-to-end against Fake TrueNAS', () {
    test('authenticates with password, mints API key, and fetches full data',
        () async {
      final server = EmbeddedDemoTrueNasServer(
        versionString: 'TrueNAS-SCALE-25.10.1',
      );
      await server.start();
      final rpc = TrueNasRpcClient();

      try {
        await rpc.connect(server.wsUri);
        final bootstrap = TrueNasAdapterV25(
          rpcClient: rpc,
          version: TrueNasVersion.minimumSupported,
        );
        final provisioned = await bootstrap.authenticateWithPasswordAndIssueKey(
          username: server.validUsername,
          password: server.validPassword,
          deviceLabel: 'TestLaptop',
        );
        expect(provisioned.apiKey, startsWith('1-minted-'));
        expect(provisioned.user.username, equals('truenas_admin'));
        expect(provisioned.user.roles, contains('FULL_ADMIN'));

        final adapter = await const TrueNasAdapterFactory().negotiate(rpc);
        expect(adapter, isA<TrueNasAdapterV25>());

        final info = await adapter.fetchSystemInfo();
        expect(info.hostname, equals('home-truenas-demo'));

        final pools = await adapter.fetchPools();
        expect(pools.length, equals(2));

        final disks = await adapter.fetchDisks();
        expect(disks.length, equals(8));
        expect(disks.where((d) => d.isUnused).map((d) => d.name), contains('sdf'));
        expect(disks.first.temperatureCelsius, isNotNull);

        final update = await adapter.checkOfficialUpdate();
        expect(update?.isAvailable, isTrue);
        expect(update?.newVersion, equals('25.10.8'));
      } finally {
        await rpc.dispose();
        await server.stop();
      }
    });

    test('TrueNasAdapterV26 authenticates via API_KEY_PLAIN auth.login_ex',
        () async {
      final server = EmbeddedDemoTrueNasServer(
        versionString: 'TrueNAS-26.04.0',
      );
      await server.start();
      final rpc = TrueNasRpcClient();

      try {
        await rpc.connect(server.wsUri);
        final bootstrap = TrueNasAdapterV26(
          rpcClient: rpc,
          version: TrueNasVersion.parse('26.04.0'),
        );
        final user = await bootstrap.authenticateWithApiKey(
          '1-demo-pooldeck-key',
          username: 'truenas_admin',
        );
        expect(user.username, equals('truenas_admin'));

        final adapter = await const TrueNasAdapterFactory().negotiate(rpc);
        expect(adapter, isA<TrueNasAdapterV26>());
      } finally {
        await rpc.dispose();
        await server.stop();
      }
    });
  });

  test('TrueNasVersion comparison works properly (including 27.0 / 28.0 single-digit minors)', () {
    expect(
      TrueNasVersion.parse('25.04.0').isSupported,
      isTrue,
    );
    expect(
      TrueNasVersion.parse('25.03.9').isSupported,
      isFalse,
    );
    final v27 = TrueNasVersion.parse('TrueNAS-27.0');
    expect(v27.isSupported, isTrue);
    expect(v27.shortLabel, equals('27.0.0'));
    final v28 = TrueNasVersion.parse('TrueNAS-28.0-BETA');
    expect(v28.isSupported, isTrue);
    expect(v28.major, equals(28));
    expect(v28.minor, equals(0));
    expect(v28.shortLabel, equals('28.0.0'));
  });
}
