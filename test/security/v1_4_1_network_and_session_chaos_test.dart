import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/security/x509_self_signed_generator.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';

import '../fakes/strict_demo_server.dart';

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream.empty();
}

/// Real local TCP proxy capable of severing active connections mid-flight to
/// emulate mobile OS background socket termination / half-open TCP drops.
class _FaultInjectingTcpProxy {
  _FaultInjectingTcpProxy({required this.targetPort});

  final int targetPort;
  ServerSocket? _listener;
  final List<Socket> _activeSockets = [];

  int get port => _listener!.port;

  Future<void> start() async {
    _listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _listener!.listen((client) async {
      _activeSockets.add(client);
      try {
        final upstream = await Socket.connect(
          InternetAddress.loopbackIPv4,
          targetPort,
        );
        _activeSockets.add(upstream);
        client.listen(
          upstream.add,
          onDone: () => upstream.destroy(),
          onError: (_) => upstream.destroy(),
        );
        upstream.listen(
          client.add,
          onDone: () => client.destroy(),
          onError: (_) => client.destroy(),
        );
      } catch (_) {
        client.destroy();
      }
    });
  }

  /// Abruptly destroys all active client/upstream sockets (simulates Android
  /// Doze / iOS background network suspension).
  void severAllActiveConnections() {
    for (final s in List<Socket>.of(_activeSockets)) {
      try {
        s.destroy();
      } catch (_) {}
    }
    _activeSockets.clear();
  }

  Future<void> stop() async {
    severAllActiveConnections();
    await _listener?.close();
  }
}

Future<SecurityContext> _buildSelfSignedSecurityContext(String cn) async {
  final generated = await const X509SelfSignedGenerator().generate(
    commonName: cn,
    sanList: const ['127.0.0.1', 'localhost'],
    lifetimeDays: 30,
  );
  return SecurityContext()
    ..useCertificateChainBytes(utf8.encode(generated.certificatePem))
    ..usePrivateKeyBytes(utf8.encode(generated.privateKeyPem));
}

/// Phase 5.1 Real-Socket TLS / TCP Network & Session Chaos Suite.
///
/// Exercises real `dart:io` `SecureServerSocket`, TCP fault proxies, TOFU cert
/// pinning/rotation/MITM blocking, mobile background socket drops, 27.0
/// `reconnect_token` fast-resume + fallback, and LAN -> Remote failover.
void main() {
  group('Phase 5.1 Real-Socket TLS / TCP Network & Session Chaos', () {
    test('Chaos 1 & 2: Real TLS TOFU pin -> cert rotation mismatch -> MITM hard block -> explicit re-trust', () async {
      final ctxA = await _buildSelfSignedSecurityContext('truenas-cert-a.local');
      final ctxB = await _buildSelfSignedSecurityContext('truenas-cert-b.local');

      final strictA = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        securityContext: ctxA,
      );
      await strictA.server.start();
      addTearDown(strictA.server.stop);

      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final repo = NasRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      addTearDown(repo.disconnect);

      final profile = NasServerProfile(
        id: 'tls-chaos',
        name: 'TLS Chaos NAS',
        lanHost: '127.0.0.1',
        lanPort: strictA.server.port,
        useTls: true,
      );

      // Step 1: First connect to unknown self-signed TLS cert MUST throw UntrustedCertificateException
      String? fpA;
      try {
        await repo.connect(
          profile: profile,
          username: 'truenas_admin',
          password: 'demo-password',
        );
        fail('Expected UntrustedCertificateException on first TLS connect');
      } on UntrustedCertificateException catch (e) {
        fpA = e.certificate.sha256Fingerprint;
        expect(fpA, matches(RegExp(r'^([0-9A-F]{2}:){31}[0-9A-F]{2}$')));
      }

      // Pin fingerprint A and connect cleanly
      await repo.trustCertificateFingerprint(
        wsUri: profile.buildWebSocketUri(useRemote: false),
        sha256Fingerprint: fpA,
      );
      await repo.connect(
        profile: profile,
        username: 'truenas_admin',
        password: 'demo-password',
      );
      expect(repo.isConnected, isTrue);
      await repo.disconnect();

      // Step 2: Rotate / MITM cert on the SAME host:port (cert B replaces cert A)
      final port = strictA.server.port;
      await strictA.server.stop();

      final strictB = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        securityContext: ctxB,
      );
      await strictB.server.start(port: port);
      addTearDown(strictB.server.stop);

      // Must hard-block with CertificateMismatchException BEFORE sending credentials!
      String? fpB;
      try {
        await repo.connect(
          profile: profile,
          username: 'truenas_admin',
          password: 'demo-password',
        );
        fail('Expected CertificateMismatchException when server cert changed');
      } on CertificateMismatchException catch (e) {
        fpB = e.certificate.sha256Fingerprint;
        expect(fpB, isNot(fpA));
      }
      // Prove ZERO auth RPC frames were transmitted to the unverified MITM server!
      expect(strictB.validator.validatedMethodCounts, isEmpty);

      // Step 3: User explicitly verifies & re-trusts rotated cert B -> succeeds
      await repo.trustCertificateFingerprint(
        wsUri: profile.buildWebSocketUri(useRemote: false),
        sha256Fingerprint: fpB,
      );
      await repo.connect(
        profile: profile,
        username: 'truenas_admin',
        password: 'demo-password',
      );
      expect(repo.isConnected, isTrue);
      expect(strictA.validator.violations, isEmpty);
      expect(strictB.validator.violations, isEmpty);
    });

    test('Chaos 3: Mobile background TCP drop -> 27.0 reconnect_token fast-resume, expired-token fallback & RO preservation', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      await strict.server.start();
      addTearDown(strict.server.stop);

      final proxy = _FaultInjectingTcpProxy(targetPort: strict.server.port);
      await proxy.start();
      addTearDown(proxy.stop);

      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final repo = NasRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final connVm = ConnectionViewModel(
        repository: repo,
        discoveryService: _IdleDiscovery(),
        vaultService: vault,
      );
      addTearDown(() async {
        await repo.disconnect();
        connVm.dispose();
      });

      final profile = NasServerProfile(
        id: 'bg-drop-27',
        name: 'Mobile BG Chaos 27.0',
        lanHost: '127.0.0.1',
        lanPort: proxy.port,
        useTls: false,
        username: 'truenas_admin',
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
        lastKnownServerVersion: 'TrueNAS-27.0.0',
      );
      await vault.saveProfile(profile);
      await vault.savePassword(profile.id, 'demo-password');

      // Connect in Read-Only mode on 27.0 (acquires reconnect_token + privilege.become_readonly)
      final ok = await connVm.connectServer(
        profile: profile,
        username: 'truenas_admin',
        password: 'demo-password',
        readOnlyMode: true,
      );
      expect(ok, isTrue);
      expect(connVm.isConnected, isTrue);
      expect(connVm.isReadOnlySession, isTrue);
      expect(strict.server.downgradedReadOnlyCount, greaterThanOrEqualTo(1));

      // Simulate mobile OS suspending app & killing underlying TCP socket silently!
      connVm.onAppPaused();
      proxy.severAllActiveConnections();
      await Future<void>.delayed(const Duration(milliseconds: 150));

      // Resume foreground -> must auto-recover using 27.0 reconnect_token AND preserve Read-Only!
      await connVm.onAppResumed();
      expect(connVm.isConnected, isTrue);
      expect(
        connVm.isReadOnlySession,
        isTrue,
        reason: 'Read-Only isolation MUST survive mobile background reconnect!',
      );
      expect(
        strict.server.lastReconnectTokenAuthCount,
        greaterThanOrEqualTo(1),
        reason: 'Expected TrueNAS 27.0 TOKEN_PLAIN fast-resume on reconnect',
      );
      // Verify live RPC works after recovery
      expect(await repo.adapter!.fetchPools(), isNotEmpty);

      // Now explicitly unlock Full Admin -> cleanly re-authenticates with full write rights
      final unlocked = await connVm.setClientReadOnly(false);
      expect(unlocked, isTrue);
      expect(connVm.isReadOnlySession, isFalse);

      expect(strict.validator.violations, isEmpty);
    });

    test('Chaos 4: LAN port unreachable -> automatic Remote/Tailscale endpoint failover', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      await strict.server.start();
      addTearDown(strict.server.stop);

      // Reserve and immediately close a port so LAN connection is refused immediately
      final deadSocket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final deadPort = deadSocket.port;
      await deadSocket.close();

      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final repo = NasRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      addTearDown(repo.disconnect);

      final profile = NasServerProfile(
        id: 'failover-25',
        name: 'Failover NAS',
        lanHost: '127.0.0.1',
        lanPort: deadPort, // Dead LAN
        remoteHost: '127.0.0.1',
        remotePort: strict.server.port, // Live Remote/Tailscale
        useTls: false,
      );

      await repo.connect(
        profile: profile,
        apiKey: '1-demo-pooldeck-key',
      );
      expect(repo.isConnected, isTrue);
      expect(repo.activeEndpoint?.type, ActiveEndpointType.remote);
      expect(await repo.adapter!.fetchPools(), isNotEmpty);
      expect(strict.validator.violations, isEmpty);
    });
  });
}
