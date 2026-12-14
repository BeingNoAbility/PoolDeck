import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_factory.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_v25.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

import '../../fakes/fake_truenas_server.dart';

void main() {
  group('TrueNasVersion, TrueNasApiDialectFactory & TrueNasAdapterFactory', () {
    test('routes 25.04 / 25.10 / 26.x / 27.0 / 28.0-BETA to versioned dialects and rejects 24.10',
        () {
      final rpc = TrueNasRpcClient();
      const factory = TrueNasAdapterFactory();

      final v2504 = factory.forVersionString(
        rpcClient: rpc,
        rawVersion: 'TrueNAS-SCALE-25.04.2',
      );
      expect(v2504.dialect, isA<TrueNasDialectV2504>());
      expect(v2504.dialect.id, equals('v25_04'));
      expect(v2504.capabilities.supportsDiskDetails, isFalse);
      expect(v2504.capabilities.supportsBulkAppUpgrade, isFalse);

      final v2510 = factory.forVersionString(
        rpcClient: rpc,
        rawVersion: 'TrueNAS-SCALE-25.10.1',
      );
      expect(v2510, isA<TrueNasAdapterV25>());
      expect(v2510.dialect, isA<TrueNasDialectV2510>());
      expect(v2510.dialect.id, equals('v25_10'));
      expect(v2510.capabilities.version.shortLabel, equals('25.10.1'));
      expect(v2510.capabilities.supportsDiskDetails, isTrue);
      expect(v2510.capabilities.supportsSmbMinimumProtocol, isFalse);
      expect(v2510.capabilities.supportsBulkAppUpgrade, isFalse);

      final v270 = factory.forVersionString(
        rpcClient: rpc,
        rawVersion: 'TrueNAS-27.0.0',
      );
      expect(v270.dialect, isA<TrueNasDialectV270>());
      expect(v270.dialect.id, equals('v27_0'));
      expect(v270.capabilities.supportsDatasetUserProperties, isTrue);
      expect(v270.capabilities.supportsSmbMinimumProtocol, isTrue);
      expect(v270.capabilities.supportsReplicationRunOptions, isTrue);
      expect(v270.capabilities.supportsPrivilegeBecomeReadOnly, isTrue);
      expect(v270.capabilities.supportsReconnectToken, isTrue);
      expect(v270.capabilities.supportsBulkAppUpgrade, isTrue);
      expect(v270.capabilities.supportsSmbStatus, isTrue);

      // Future unreleased versions gracefully fall back to the newest dialect.
      final v280 = factory.forVersionString(
        rpcClient: rpc,
        rawVersion: 'TrueNAS-28.0-BETA',
      );
      expect(v280.dialect, isA<TrueNasDialectV270>());
      expect(v280.capabilities.version.shortLabel, equals('28.0.0'));

      expect(
        () => factory.forVersionString(
          rpcClient: rpc,
          rawVersion: 'TrueNAS-SCALE-24.10.2',
        ),
        throwsA(isA<TrueNasUnsupportedVersionException>()),
      );
    });
  });

  group('TrueNasAdapter end-to-end against Embedded TrueNAS', () {
    test('authenticates with password, mints API key, and fetches full data on 25.10',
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
        expect(adapter.dialect, isA<TrueNasDialectV2510>());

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

    test('authenticates via API_KEY_PLAIN auth.login_ex and negotiates V270 dialect on 27.0.0',
        () async {
      final server = EmbeddedDemoTrueNasServer(
        versionString: 'TrueNAS-27.0.0',
      );
      await server.start();
      final rpc = TrueNasRpcClient();

      try {
        await rpc.connect(server.wsUri);
        final bootstrap = TrueNasAdapterV25(
          rpcClient: rpc,
          version: TrueNasVersion.parse('27.0.0'),
        );
        final user = await bootstrap.authenticateWithApiKey(
          '1-demo-pooldeck-key',
          username: 'truenas_admin',
        );
        expect(user.username, equals('truenas_admin'));

        final adapter = await const TrueNasAdapterFactory().negotiate(rpc);
        expect(adapter.dialect, isA<TrueNasDialectV270>());
        expect(adapter.capabilities.supportsBulkAppUpgrade, isTrue);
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
    expect(v28.shortLabel, equals('28.0.0'));
  });
}
