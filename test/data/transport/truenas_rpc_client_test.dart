import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

import '../../fakes/fake_truenas_server.dart';
import '../../fakes/strict_demo_server.dart';

void main() {
  group('TrueNasRpcClient over plain WS', () {
    late EmbeddedDemoTrueNasServer server;
    late TrueNasRpcClient client;

    setUp(() async {
      server = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await server.start();
      client = TrueNasRpcClient();
    });

    tearDown(() async {
      await client.dispose();
      await server.stop();
    });

    test('connects, authenticates, calls RPCs, and streams job progress',
        () async {
      await client.connect(server.wsUri);
      expect(client.isConnected, isTrue);

      final authOk =
          await client.call('auth.login_with_api_key', ['1-demo-pooldeck-key']);
      expect(authOk, isTrue);

      final version = await client.call('system.version');
      expect(version, equals('TrueNAS-25.10.7'));

      final progressEvents = await client
          .callJob(
            'update.run',
            const [],
            const Duration(milliseconds: 100),
          )
          .toList();

      expect(progressEvents, isNotEmpty);
      expect(progressEvents.last.isSuccess, isTrue);
      expect(progressEvents.last.percent, equals(100));
    });

    test('receives real-time core.subscribe collection_update events', () async {
      await client.connect(server.wsUri);
      await client.call('auth.login_with_api_key', ['1-demo-pooldeck-key']);

      final alertEvents = <Map<String, dynamic>>[];
      final sub = client.subscribe('alert.list').listen(alertEvents.add);

      // Give subscribe frame a tick to register before dismissing an alert.
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await client.call('alert.dismiss', ['alert-scrub-01']);
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(alertEvents, isNotEmpty);
      expect(alertEvents.first['fields']['uuid'], equals('alert-scrub-01'));
      expect(alertEvents.first['fields']['dismissed'], isTrue);

      await sub.cancel();
    });
  });

  group('TrueNasRpcClient TOFU self-signed WSS TLS pinning', () {
    late SelfSignedTestCert certA;
    late SelfSignedTestCert certB;
    late EmbeddedDemoTrueNasServer tlsServer;
    late TrueNasRpcClient client;

    setUp(() async {
      certA = await SelfSignedTestCert.generate();
      certB = await SelfSignedTestCert.generate();
      tlsServer = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        securityContext: certA.securityContext,
      ).server;
      await tlsServer.start();
      client = TrueNasRpcClient();
    });

    tearDown(() async {
      await client.dispose();
      await tlsServer.stop();
      await certA.dispose();
      await certB.dispose();
    });

    test(
        'rejects untrusted self-signed cert with SHA-256 fingerprint, allows once pinned, and catches mismatch',
        () async {
      // 1. First connection without pinned fingerprint -> UntrustedCertificateException
      String? capturedFingerprint;
      try {
        await client.connect(tlsServer.wsUri);
        fail('Expected UntrustedCertificateException');
      } on UntrustedCertificateException catch (e) {
        capturedFingerprint = e.certificate.sha256Fingerprint;
        expect(capturedFingerprint, matches(RegExp(r'^([0-9A-F]{2}:){31}[0-9A-F]{2}$')));
      }

      // 2. Retry with pinned fingerprint -> succeeds over encrypted WSS!
      await client.connect(
        tlsServer.wsUri,
        pinnedCertFingerprint: capturedFingerprint,
      );
      expect(client.isConnected, isTrue);
      expect(await client.call('core.ping'), equals('pong'));
      await client.disconnect();

      // 3. Connect with a different pinned fingerprint -> CertificateMismatchException
      const wrongPin =
          '00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF';
      await expectLater(
        () => client.connect(
          tlsServer.wsUri,
          pinnedCertFingerprint: wrongPin,
        ),
        throwsA(isA<CertificateMismatchException>()),
      );
    });
  });

  group('EndpointResolver LAN/Remote failover', () {
    const profile = NasServerProfile(
      id: 'home-nas',
      name: 'Home NAS',
      lanHost: '192.168.1.50',
      lanPort: 443,
      remoteHost: 'nas.tail9999.ts.net',
      remotePort: 443,
    );

    test('prefers LAN when reachable', () async {
      final resolver = EndpointResolver(
        probe: (host, port, timeout) async => host == '192.168.1.50',
      );
      final resolved = await resolver.resolve(profile);
      expect(resolved.type, equals(ActiveEndpointType.lan));
      expect(resolved.wsUri.host, equals('192.168.1.50'));
    });

    test('fails over seamlessly to Tailscale remote when LAN is unreachable',
        () async {
      final resolver = EndpointResolver(
        probe: (host, port, timeout) async => host == 'nas.tail9999.ts.net',
      );
      final resolved = await resolver.resolve(profile);
      expect(resolved.type, equals(ActiveEndpointType.remote));
      expect(resolved.wsUri.host, equals('nas.tail9999.ts.net'));
    });

    test('short-circuits Demo sandbox profile without TCP probing', () async {
      var probeCalled = false;
      final resolver = EndpointResolver(
        probe: (host, port, timeout) async {
          probeCalled = true;
          return false;
        },
      );
      final resolved = await resolver.resolve(
        const NasServerProfile(
          id: 'demo-sandbox',
          name: 'Demo',
          lanHost: '127.0.0.1',
          lanPort: 8443,
          isDemo: true,
        ),
      );
      expect(probeCalled, isFalse);
      expect(resolved.type, equals(ActiveEndpointType.demo));
    });
  });
}
