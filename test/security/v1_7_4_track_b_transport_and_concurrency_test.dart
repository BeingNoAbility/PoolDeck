import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/demo/in_memory_demo_rpc_transport.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_profile_helper.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';

import '../fakes/fake_truenas_server.dart';
import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 2),
  }) =>
      const Stream.empty();
}

class _FakeBonsoirDiscovery implements BonsoirDiscovery {
  _FakeBonsoirDiscovery(this.type, this.initGate);

  @override
  final String type;
  final Completer<void> initGate;

  int initializeCalls = 0;
  int startCalls = 0;
  int stopCalls = 0;
  // Broadcast controller closed in test teardown via closeEvents().
  // ignore: close_sinks
  final StreamController<BonsoirDiscoveryEvent> _events =
      StreamController<BonsoirDiscoveryEvent>.broadcast();

  Future<void> closeEvents() => _events.close();

  @override
  Stream<BonsoirDiscoveryEvent>? get eventStream => _events.stream;

  @override
  Future<void> initialize() async {
    initializeCalls++;
    await initGate.future;
  }

  @override
  Future<void> start() async {
    startCalls++;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  bool get isReady => initGate.isCompleted;

  @override
  bool get isStopped => stopCalls > 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ScriptedRpcClient extends TrueNasRpcClient {
  _ScriptedRpcClient(this.handler);

  final Future<dynamic> Function(String method, List<dynamic> params) handler;
  bool connectedFlag = true;

  @override
  bool get isConnected => connectedFlag;

  @override
  Future<dynamic> call(
    String method, [
    List<dynamic> params = const [],
    Duration? timeout,
    bool bypassQueue = false,
  ]) =>
      handler(method, params);
}

class _RejectingResubscribeServer {
  _RejectingResubscribeServer({required this.rejectSecondSubscribe});

  bool rejectSecondSubscribe;
  int subscribeCount = 0;
  HttpServer? _server;
  final List<WebSocket> _sockets = [];

  Uri get wsUri => Uri(
        scheme: 'ws',
        host: '127.0.0.1',
        port: _server!.port,
        path: '/api/current',
      );

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((req) async {
      final ws = await WebSocketTransformer.upgrade(req);
      _sockets.add(ws);
      ws.listen((raw) {
        final msg = jsonDecode(raw as String) as Map<String, dynamic>;
        final id = msg['id'];
        final method = msg['method'] as String;
        if (method == 'core.subscribe') {
          subscribeCount++;
          if (rejectSecondSubscribe && subscribeCount >= 2) {
            ws.add(jsonEncode({
              'jsonrpc': '2.0',
              'id': id,
              'error': {
                'code': -32000,
                'message': 'Container instance stopped',
              },
            }));
            return;
          }
          ws.add(jsonEncode({
            'jsonrpc': '2.0',
            'id': id,
            'result': 'sub-$subscribeCount',
          }));
          return;
        }
        if (method == 'core.unsubscribe') {
          ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': true}));
          return;
        }
        ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 'pong'}));
      });
    });
  }

  void emitEvent(String collection, Map<String, dynamic> fields) {
    final frame = jsonEncode({
      'jsonrpc': '2.0',
      'method': 'collection_update',
      'params': {
        'collection': collection,
        'msg': 'changed',
        'fields': fields,
      },
    });
    for (final s in List.of(_sockets)) {
      if (s.readyState == WebSocket.open) {
        s.add(frame);
      }
    }
  }

  Future<void> dropActiveSockets() async {
    for (final s in List.of(_sockets)) {
      await s.close();
    }
    _sockets.clear();
  }

  Future<void> stop() async {
    await dropActiveSockets();
    await _server?.close(force: true);
    _server = null;
  }
}

class _StubNetworkRepo extends NetworkAndAutomationRepository {
  _StubNetworkRepo(this.pendingSecondsList, SessionRepository sessionRepo)
      : super(rpcClient: sessionRepo.rpcClient, sessionRepository: sessionRepo);

  final List<double?> pendingSecondsList;
  int loadCount = 0;

  @override
  bool get isConnected => true;

  @override
  Future<List<NetworkInterfaceFullDto>> fetchInterfaces() async => const [];

  @override
  Future<NetworkGlobalConfigDto> fetchNetworkConfig() async =>
      const NetworkGlobalConfigDto();

  @override
  Future<List<StaticRouteDto>> fetchStaticRoutes() async => const [];

  @override
  Future<Map<String, String>> fetchBridgeMemberChoices() async => const {};

  @override
  Future<NetworkPendingStateDto> fetchPendingState() async {
    final idx = loadCount < pendingSecondsList.length
        ? loadCount
        : pendingSecondsList.length - 1;
    loadCount++;
    final waiting = pendingSecondsList[idx];
    return NetworkPendingStateDto(
      hasPendingChanges: waiting != null && waiting > 0,
      checkinWaitingSeconds: waiting,
    );
  }
}

class _ControlledTokenFallbackSessionRepo extends SessionRepository {
  _ControlledTokenFallbackSessionRepo({
    required super.rpcClient,
    required super.vaultService,
    required super.endpointResolver,
    required this.onTokenConnect,
    required this.onFallbackConnect,
  });

  final Future<void> Function(String token) onTokenConnect;
  final Future<void> Function(String? apiKey) onFallbackConnect;

  bool _connected = false;
  int tokenAttempts = 0;
  int fallbackAttempts = 0;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect({
    required NasServerProfile profile,
    String? username,
    String? password,
    String? otpToken,
    String? apiKey,
    String? reconnectToken,
    String deviceLabel = 'PoolDeck',
    bool readOnlyMode = false,
    CredentialPersistenceMode? credentialMode,
    RpcTransport? customTransport,
    bool isTransparentReconnect = false,
    bool isPrivilegeElevation = false,
    bool persistDefaultReadOnly = true,
  }) async {
    if (reconnectToken != null && reconnectToken.isNotEmpty) {
      tokenAttempts++;
      await onTokenConnect(reconnectToken);
      _connected = true;
      return;
    }
    fallbackAttempts++;
    await onFallbackConnect(apiKey);
    _connected = true;
  }
}

class _SlowCloseRpcTransport implements RpcTransport {
  final StreamController<String> _incoming = StreamController<String>.broadcast();
  final Completer<void> closeStarted = Completer<void>();
  final Completer<void> allowClose = Completer<void>();
  bool _closed = false;

  @override
  Stream<String> get incomingFrames => _incoming.stream;

  @override
  void sendFrame(String frame) {}

  @override
  bool get supportsInMemoryHttp => false;

  @override
  Future<List<int>>? tryDownloadPath(String relativePath) => null;

  @override
  Future<Map<String, dynamic>>? tryUploadMultipart({
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    required List<int> bytes,
  }) =>
      null;

  @override
  Future<void> close() async {
    if (!closeStarted.isCompleted) closeStarted.complete();
    await allowClose.future;
    if (!_closed) {
      _closed = true;
      await _incoming.close();
    }
  }
}

void main() {
  group('SEC-02: WebSocket 302 redirect downgrade defense', () {
    test(
      'TOFU-pinned wss:// returning 302 Location: http://127.0.0.1:<port>/api/current FAILS and cleartext server receives 0 requests / 0 frames',
      () async {
        final cert = await SelfSignedTestCert.generate();
        final cleartextServer =
            await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        var cleartextRequests = 0;
        var cleartextFrames = 0;
        final cleartextSockets = <WebSocket>[];
        cleartextServer.listen((req) async {
          cleartextRequests++;
          if (WebSocketTransformer.isUpgradeRequest(req)) {
            // Closed in finally block via cleartextSockets.
            // ignore: close_sinks
            final ws = await WebSocketTransformer.upgrade(req);
            cleartextSockets.add(ws);
            ws.listen((_) => cleartextFrames++);
          } else {
            req.response
              ..statusCode = HttpStatus.ok
              ..write('cleartext');
            await req.response.close();
          }
        });

        final tlsServer = await HttpServer.bindSecure(
          InternetAddress.loopbackIPv4,
          0,
          cert.securityContext,
        );
        var tlsRequests = 0;
        tlsServer.listen((req) async {
          tlsRequests++;
          req.response
            ..statusCode = HttpStatus.movedTemporarily
            ..headers.set(
              HttpHeaders.locationHeader,
              'http://127.0.0.1:${cleartextServer.port}/api/current',
            );
          await req.response.close();
        });

        final client = TrueNasRpcClient();
        final wssUri = Uri(
          scheme: 'wss',
          host: '127.0.0.1',
          port: tlsServer.port,
          path: '/api/current',
        );

        try {
          // 1. Discover TOFU fingerprint via untrusted rejection.
          late String pin;
          try {
            await client.connect(wssUri);
            fail('Expected UntrustedCertificateException');
          } on UntrustedCertificateException catch (e) {
            pin = e.certificate.sha256Fingerprint;
          }

          // 2. Connect with pinned fingerprint -> TLS succeeds, server answers 302 -> HTTP downgrade!
          await expectLater(
            () => client.connect(wssUri, pinnedCertFingerprint: pin),
            throwsA(isA<TrueNasConnectionException>()),
          );

          await Future<void>.delayed(const Duration(milliseconds: 80));
          expect(tlsRequests, greaterThanOrEqualTo(1));
          expect(cleartextRequests, equals(0));
          expect(cleartextFrames, equals(0));
          expect(client.isConnected, isFalse);
        } finally {
          for (final ws in cleartextSockets) {
            await ws.close();
          }
          await client.dispose();
          await tlsServer.close(force: true);
          await cleartextServer.close(force: true);
          await cert.dispose();
        }
      },
    );

    test(
      'NoRedirectHttpClient disables redirects on openUrl, getUrl, and postUrl',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((req) async {
          req.response
            ..statusCode = HttpStatus.movedTemporarily
            ..headers.set(HttpHeaders.locationHeader, '/target');
          await req.response.close();
        });

        final inner = HttpClient();
        final wrapped = NoRedirectHttpClient(inner);
        try {
          final uri = Uri.parse('http://127.0.0.1:${server.port}/start');
          for (final req in [
            await wrapped.openUrl('GET', uri),
            await wrapped.getUrl(uri),
            await wrapped.postUrl(uri),
          ]) {
            expect(req.followRedirects, isFalse);
            expect(req.maxRedirects, equals(0));
            final resp = await req.close();
            await resp.drain<void>();
            expect(resp.statusCode, equals(HttpStatus.movedTemporarily));
          }
        } finally {
          wrapped.close(force: true);
          await server.close(force: true);
        }
      },
    );
  });

  group('ARCH-03: Logout vs in-flight auto-reconnect epoch guard', () {
    test(
      'explicit disconnect() during suspended EndpointResolver.probe aborts auto-reconnect with zero zombie session or volatile token',
      () async {
        final demo = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
        await demo.server.start();

        var holdProbe = false;
        final probeEntered = Completer<void>();
        final probeRelease = Completer<void>();
        final resolver = EndpointResolver(
          probe: (host, port, timeout) async {
            if (holdProbe) {
              if (!probeEntered.isCompleted) probeEntered.complete();
              await probeRelease.future;
            }
            return true;
          },
        );

        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: resolver,
          configVaultService: InMemoryConfigVaultService(),
        );
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );

        final profile = NasServerProfile(
          id: 'nas-epoch-test',
          name: 'Epoch Test NAS',
          lanHost: '127.0.0.1',
          lanPort: demo.server.port,
          useTls: false,
          username: demo.server.validUsername,
        );

        try {
          final connected = await connVm.connectServer(
            profile: profile,
            apiKey: '1-demo-pooldeck-key',
          );
          expect(connected, isTrue);
          expect(connVm.isConnected, isTrue);
          expect(connVm.hasVolatileReconnectToken, isTrue);

          // Simulate a dropped connection, then hold the reconnect probe.
          holdProbe = true;
          await demo.server.disconnectAllClients();
          await Future<void>.delayed(const Duration(milliseconds: 60));

          final reconnectFuture = connVm.triggerReconnectNow();
          await probeEntered.future;

          // User explicitly signs out while reconnect probe is in flight.
          await connVm.disconnect();

          // Now release the suspended probe and let the in-flight reconnect settle.
          probeRelease.complete();
          await reconnectFuture;
          await Future<void>.delayed(const Duration(milliseconds: 60));

          expect(connVm.isConnected, isFalse);
          expect(connVm.hasActiveSession, isFalse);
          expect(connVm.hasVolatileReconnectToken, isFalse);
          expect(connVm.sessionPhase, equals(SessionPhase.unauthenticated));
          expect(repo.activeSession, isNull);
          expect(rpc.isConnected, isFalse);
        } finally {
          connVm.dispose();
          await rpc.dispose();
          await demo.server.stop();
        }
      },
    );
  });

  group('ARCH-04: Subscription preservation on transparent reconnect & RPC-04 isolation', () {
    test(
      'transparent same-server reconnect preserves active subscriptions, keeps incompatible locks, avoids spurious disconnected, and delivers post-reconnect events',
      () async {
        final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
        await demo.server.start();

        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(probe: (_, _, _) async => true),
          configVaultService: InMemoryConfigVaultService(),
        );
        final profile = NasServerProfile(
          id: 'nas-sub-preserve',
          name: 'Sub Preserve NAS',
          lanHost: '127.0.0.1',
          lanPort: demo.server.port,
          useTls: false,
          username: demo.server.validUsername,
        );

        final received = <Map<String, dynamic>>[];
        final stateHistory = <RpcConnectionState>[];
        final stateSub = rpc.stateStream.listen(stateHistory.add);

        try {
          await repo.connect(
            profile: profile,
            apiKey: '1-demo-pooldeck-key',
          );
          rpc.setIncompatibleLocks(const {
            'app.delete': ['Removed in test schema'],
          });

          final sub = rpc.subscribe('alert.list').listen(received.add);
          await Future<void>.delayed(const Duration(milliseconds: 60));

          // Simulate transient drop and transparent reconnect.
          stateHistory.clear();
          await demo.server.disconnectAllClients();
          await Future<void>.delayed(const Duration(milliseconds: 60));

          await repo.connect(
            profile: profile,
            apiKey: '1-demo-pooldeck-key',
            isTransparentReconnect: true,
          );
          await Future<void>.delayed(const Duration(milliseconds: 80));

          // Must NOT emit spurious `disconnected` or clear incompatible locks.
          expect(stateHistory, isNot(contains(RpcConnectionState.disconnected)));
          expect(rpc.incompatibleLockedMethods, contains('app.delete'));

          // Post-reconnect server push MUST reach the ORIGINAL listener!
          await rpc.call('alert.dismiss', ['alert-scrub-01']);
          await Future<void>.delayed(const Duration(milliseconds: 80));

          expect(received, isNotEmpty);
          expect(received.last['fields']['uuid'], equals('alert-scrub-01'));
          expect(received.last['fields']['dismissed'], isTrue);

          // Cross-server switch (RPC-04): connecting to Server B closes Server A's stream.
          final doneCompleter = Completer<void>();
          sub.onDone(() {
            if (!doneCompleter.isCompleted) doneCompleter.complete();
          });
          final demoB = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
          await demoB.server.start();
          try {
            await repo.connect(
              profile: NasServerProfile(
                id: 'nas-server-b',
                name: 'Server B',
                lanHost: '127.0.0.1',
                lanPort: demoB.server.port,
                useTls: false,
                username: demoB.server.validUsername,
              ),
              apiKey: '1-demo-pooldeck-key',
            );
            await doneCompleter.future.timeout(const Duration(seconds: 2));
          } finally {
            await demoB.server.stop();
          }
          await sub.cancel();
        } finally {
          await stateSub.cancel();
          await rpc.dispose();
          await demo.server.stop();
        }
      },
    );

    test(
      'resubscribeAllActive delivers error and closes StreamController when server rejects resubscription',
      () async {
        final server = _RejectingResubscribeServer(rejectSecondSubscribe: true);
        await server.start();
        final rpc = TrueNasRpcClient();

        try {
          await rpc.connect(server.wsUri);
          final errors = <Object>[];
          final done = Completer<void>();
          final sub = rpc.subscribe('app.container_log_follow:test').listen(
                (_) {},
                onError: errors.add,
                onDone: () {
                  if (!done.isCompleted) done.complete();
                },
              );
          await Future<void>.delayed(const Duration(milliseconds: 60));
          expect(server.subscribeCount, equals(1));

          await server.dropActiveSockets();
          await Future<void>.delayed(const Duration(milliseconds: 60));

          await rpc.connect(server.wsUri, preserveSubscriptions: true);
          await rpc.resubscribeAllActive();
          await done.future.timeout(const Duration(seconds: 2));

          expect(errors, hasLength(1));
          expect(errors.single, isA<TrueNasRpcException>());
          await sub.cancel();
        } finally {
          await rpc.dispose();
          await server.stop();
        }
      },
    );
  });

  group('ARCH-07: Non-destructive Server A -> Server B switch & TOFU isolation', () {
    test(
      'Server B untrusted TLS cert, failed auth, and 2FA OTP_REQUIRED all preserve live Server A via Staging Auth Handshake (STAG-01/02)',
      () async {
        final certA = await SelfSignedTestCert.generate();
        final certB = await SelfSignedTestCert.generate();
        final serverA = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'server-a',
          securityContext: certA.securityContext,
        ).server;
        final serverB = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'server-b',
          securityContext: certB.securityContext,
          requireTwoFactor: true,
        ).server;
        await serverA.start();
        await serverB.start();

        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(probe: (_, _, _) async => true),
          configVaultService: InMemoryConfigVaultService(),
        );
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );

        final profileA = NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: true,
          username: serverA.validUsername,
        );
        final profileB = NasServerProfile(
          id: 'srv-b',
          name: 'Server B',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: true,
          username: serverB.validUsername,
        );

        try {
          // 1. Connect to Server A (approve TOFU).
          expect(
            await connVm.connectServer(
              profile: profileA,
              apiKey: '1-demo-pooldeck-key',
            ),
            isFalse,
          );
          expect(connVm.pendingCertChallenge, isNotNull);
          expect(await connVm.acceptPendingCertificateAndRetry(), isTrue);
          expect(connVm.isConnected, isTrue);
          expect(connVm.activeProfile?.id, equals('srv-a'));

          // 2. Switch to Server B (untrusted self-signed cert) -> TOFU challenge surfaces,
          //    Server A MUST stay 100% connected and responsive!
          expect(
            await connVm.connectServer(
              profile: profileB,
              username: serverB.validUsername,
              password: serverB.validPassword,
            ),
            isFalse,
          );
          expect(connVm.pendingCertChallenge, isNotNull);
          expect(connVm.pendingCertChallenge!.wsUri.port, equals(serverB.port));
          expect(connVm.isConnected, isTrue);
          expect(connVm.activeProfile?.id, equals('srv-a'));
          expect(await rpc.call('core.ping'), equals('pong'));

          // 3. Cancel Server B TOFU -> Server A stays untouched!
          connVm.dismissPendingCertificate();
          expect(connVm.pendingCertChallenge, isNull);
          expect(connVm.isConnected, isTrue);
          expect(connVm.activeProfile?.id, equals('srv-a'));
          expect(await rpc.call('core.ping'), equals('pong'));

          // 4. Pin Server B cert, then attempt switch with wrong password ->
          //    Staging Auth Handshake (STAG-01) fails on isolated stagingRpc,
          //    leaving Server A 100% live & untouched!
          expect(
            await connVm.connectServer(
              profile: profileB,
              username: serverB.validUsername,
              password: 'wrong-password',
            ),
            isFalse,
          );
          final pinB = connVm.pendingCertChallenge!.certificate.sha256Fingerprint;
          await repo.trustCertificateFingerprint(
            wsUri: profileB.lanWsUri,
            sha256Fingerprint: pinB,
          );
          connVm.dismissPendingCertificate();

          expect(
            await connVm.connectServer(
              profile: profileB,
              username: serverB.validUsername,
              password: 'wrong-password',
            ),
            isFalse,
          );
          expect(connVm.isConnected, isTrue);
          expect(connVm.hasActiveSession, isTrue);
          expect(connVm.activeProfile?.id, equals('srv-a'));
          expect(connVm.sessionPhase, equals(SessionPhase.connected));
          expect(connVm.errorMessage, isNotNull);
          expect(await rpc.call('core.ping'), equals('pong'));
          expect(serverB.activeClientCount, equals(0));

          // 5. Switch from live A to B (pinned) with valid password hitting 2FA ->
          //    STAG-02 closes half-authenticated B socket immediately, preserves
          //    pendingTwoFactorUsername for B, and keeps Server A 100% live!
          expect(
            await connVm.connectServer(
              profile: profileB,
              username: serverB.validUsername,
              password: serverB.validPassword,
            ),
            isFalse,
          );
          expect(connVm.pendingTwoFactorChallenge, isTrue);
          expect(connVm.isConnected, isTrue);
          expect(connVm.hasActiveSession, isTrue);
          expect(connVm.activeProfile?.id, equals('srv-a'));
          expect(await rpc.call('core.ping'), equals('pong'));
          expect(serverB.activeClientCount, equals(0));
        } finally {
          connVm.dispose();
          await rpc.dispose();
          await serverA.stop();
          await serverB.stop();
          await certA.dispose();
          await certB.dispose();
        }
      },
    );
  });

  group('ARCH-05 & ARCH-08: ApiCompatibilityViewModel bidirectional race & error safety', () {
    test(
      'stale slow core.get_methods response never overwrites newer force inspect or onClearState, and non-map payload emits no runtimeType',
      () async {
        final slowGate = Completer<Map<String, dynamic>>();
        var getMethodsCalls = 0;

        late final _ScriptedRpcClient rpc;
        rpc = _ScriptedRpcClient((method, params) async {
          if (method == 'system.version') return 'TrueNAS-25.10.7';
          if (method == 'core.get_methods') {
            getMethodsCalls++;
            if (getMethodsCalls == 1) {
              return slowGate.future;
            }
            if (getMethodsCalls == 2) {
              // Fast newer inspect: complete healthy schema (zero locks).
              return <String, dynamic>{
                'pool.create': {'accepts': const <dynamic>[]},
                'pool.dataset.create': {'accepts': const <dynamic>[]},
              };
            }
            return <dynamic>['unexpected-list-payload'];
          }
          return null;
        });

        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
        // Establish active session using in-memory demo transport so isConnected is true.
        final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
        final compatVm = ApiCompatibilityViewModel(
          rpcClient: rpc,
          sessionRepository: repo,
        );
        final realRpc = TrueNasRpcClient();
        final realRepo = SessionRepository(
          rpcClient: realRpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
        await realRepo.connect(
          profile: const NasServerProfile(
            id: 'compat-demo',
            name: 'Compat Demo',
            lanHost: 'demo.pooldeck.local',
            lanPort: 443,
            useTls: false,
            isDemo: true,
          ),
          username: demo.server.validUsername,
          password: demo.server.validPassword,
          customTransport: InMemoryDemoRpcTransport(demo.server),
        );

        final vm = ApiCompatibilityViewModel(
          rpcClient: rpc,
          sessionRepository: realRepo,
        );

        try {
          // Kick off slow inspect #1 (will eventually return empty broken map).
          final inspect1 = vm.inspectConnectedServer();
          await Future<void>.delayed(const Duration(milliseconds: 20));

          // Kick off fast inspect #2 (`force: true`) which resolves first.
          await vm.inspectConnectedServer(force: true);
          expect(vm.isInspected, isTrue);
          expect(vm.inspecting, isFalse);
          final summaryAfter2 = vm.summary;

          // Now release slow inspect #1 with an empty schema -> MUST NOT overwrite #2!
          slowGate.complete(<String, dynamic>{});
          await inspect1;

          expect(vm.summary.inspectedAt, equals(summaryAfter2.inspectedAt));
          expect(vm.inspecting, isFalse);

          // Non-map response payload MUST NOT leak `.runtimeType` (ARCH-08).
          await vm.inspectConnectedServer(force: true);
          expect(vm.isInspected, isFalse);
          expect(vm.summary.inspectionError, isNotNull);
          expect(vm.summary.inspectionError, isNot(contains('List<dynamic>')));
          expect(vm.summary.inspectionError, isNot(contains('runtimeType')));
        } finally {
          vm.dispose();
          compatVm.dispose();
          await realRpc.dispose();
          await rpc.dispose();
          await demo.server.stop();
        }
      },
    );
  });

  group('ARCH-06: LocalFileUiPreferencesStore cold-start single-flight lock', () {
    test(
      'concurrent cold-start setString + getString/loadAll coalesce on one disk read without losing the write',
      () async {
        final tmpDir = await Directory.systemTemp.createTemp('pooldeck_prefs_');
        final prefsFile = File(
          '${tmpDir.path}${Platform.pathSeparator}pooldeck_ui_prefs_v1.json',
        );
        await prefsFile.writeAsString(
          jsonEncode({'existing_key': 'from_disk'}),
          flush: true,
        );

        final store = LocalFileUiPreferencesStore(
          directoryOverride: tmpDir,
          debounceDuration: Duration.zero,
        );
        try {
          // Fire concurrent write + multiple reads simultaneously before cache is populated.
          final results = await Future.wait<dynamic>([
            store.setString('theme_mode', 'dark', immediate: true),
            store.getString('existing_key'),
            store.loadAll(),
            store.setString('locale', 'zh', immediate: true),
            store.getString('theme_mode'),
          ]);

          expect(results[1], equals('from_disk'));
          expect(await store.getString('theme_mode'), equals('dark'));
          expect(await store.getString('locale'), equals('zh'));
          expect(await store.getString('existing_key'), equals('from_disk'));

          await store.flush();
          final persisted =
              jsonDecode(await prefsFile.readAsString()) as Map<String, dynamic>;
          expect(persisted['theme_mode'], equals('dark'));
          expect(persisted['locale'], equals('zh'));
          expect(persisted['existing_key'], equals('from_disk'));
        } finally {
          store.dispose();
          await tmpDir.delete(recursive: true);
        }
      },
    );
  });

  group('ARCH-09 & ARCH-10: Isolate decode, mDNS cancel, TOKEN_PLAIN fallback, Dashboard cache clear, Wall-clock timer', () {
    test(
      'TrueNasRpcClient(enableIsolateDecode: true) decodes >64 KiB JSON-RPC payload on worker isolate',
      () async {
        final largePayload = 'x' * 75000;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final sockets = <WebSocket>[];
        server.listen((req) async {
          // Closed in finally block via sockets.
          // ignore: close_sinks
          final ws = await WebSocketTransformer.upgrade(req);
          sockets.add(ws);
          ws.listen((raw) {
            final msg = jsonDecode(raw as String) as Map<String, dynamic>;
            ws.add(jsonEncode({
              'jsonrpc': '2.0',
              'id': msg['id'],
              'result': {'blob': largePayload, 'length': largePayload.length},
            }));
          });
        });

        final client = TrueNasRpcClient(enableIsolateDecode: true);
        try {
          await client.connect(
            Uri(
              scheme: 'ws',
              host: '127.0.0.1',
              port: server.port,
              path: '/api/current',
            ),
          );
          final result = await client.call('system.version') as Map<String, dynamic>;
          expect(result['length'], equals(75000));
          expect(result['blob'], equals(largePayload));
        } finally {
          for (final ws in sockets) {
            await ws.close();
          }
          await client.dispose();
          await server.close(force: true);
        }
      },
    );

    test(
      'MdnsDiscoveryService checks controller.isClosed after initialize() and stops without calling start()',
      () async {
        final initGates = <Completer<void>>[];
        final fakes = <_FakeBonsoirDiscovery>[];
        final service = MdnsDiscoveryService(
          discoveryFactory: (type) {
            final gate = Completer<void>();
            initGates.add(gate);
            final fake = _FakeBonsoirDiscovery(type, gate);
            fakes.add(fake);
            return fake;
          },
        );

        final sub = service
            .scan(duration: const Duration(seconds: 5))
            .listen((_) {});
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(fakes, hasLength(2));
        expect(fakes.every((f) => f.initializeCalls == 1), isTrue);

        // Cancel stream BEFORE initialize() resolves.
        await sub.cancel();

        // Now resolve initialize() -> MUST NOT call start(), MUST call stop()!
        for (final g in initGates) {
          g.complete();
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));

        for (final fake in fakes) {
          expect(fake.startCalls, equals(0));
          expect(fake.stopCalls, greaterThanOrEqualTo(1));
          await fake.closeEvents();
        }
      },
    );

    test(
      'TOKEN_PLAIN fallback clears token and retries API key on TrueNasRpcException, but never swallows TLS/TOFU or connection errors',
      () async {
        const profile = NasServerProfile(
          id: 'token-fallback-nas',
          name: 'Token NAS',
          lanHost: '192.0.2.55',
          lanPort: 443,
          useTls: true,
        );
        final vault = InMemorySecureVaultService();
        await vault.saveApiKey(profile.id, '1-saved-api-key');

        // Case 1: TrueNasRpcException on TOKEN_PLAIN -> clears token and falls back to saved API key.
        final rpc1 = TrueNasRpcClient();
        final repo1 = _ControlledTokenFallbackSessionRepo(
          rpcClient: rpc1,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          onTokenConnect: (_) async {
            throw TrueNasRpcException(
              method: 'auth.login_ex',
              error: const JsonRpcError(
                code: -32602,
                message: 'TOKEN_PLAIN rejected',
              ),
            );
          },
          onFallbackConnect: (apiKey) async {
            expect(apiKey, equals('1-saved-api-key'));
          },
        );
        final res1 = await ConnectionProfileHelper.reconnectWithBestCredential(
          repository: repo1,
          vaultService: vault,
          profile: profile,
          readOnlyMode: false,
          volatileReconnectToken: 'expired-token',
          volatileSessionApiKey: null,
          volatileSessionUsername: null,
          volatileSessionPassword: null,
        );
        expect(res1.connected, isTrue);
        expect(repo1.tokenAttempts, equals(1));
        expect(repo1.fallbackAttempts, equals(1));
        await rpc1.dispose();

        // Case 2: UntrustedCertificateException / TrueNasConnectionException MUST NOT be swallowed!
        for (final fatalError in <Object>[
          UntrustedCertificateException(
            TofuCertificateInfo(
              host: '192.0.2.55',
              port: 443,
              sha256Fingerprint: 'AA:BB:CC',
              subject: 'CN=nas',
              issuer: 'CN=nas',
              startValidity: DateTime.utc(2025),
              endValidity: DateTime.utc(2030),
            ),
          ),
          const TrueNasConnectionException('TLS handshake failed'),
        ]) {
          final rpc2 = TrueNasRpcClient();
          final repo2 = _ControlledTokenFallbackSessionRepo(
            rpcClient: rpc2,
            vaultService: vault,
            endpointResolver: EndpointResolver(),
            onTokenConnect: (_) async => throw fatalError,
            onFallbackConnect: (_) async {
              fail('Fallback credential must NEVER run after TLS/connection failure');
            },
          );
          await expectLater(
            () => ConnectionProfileHelper.reconnectWithBestCredential(
              repository: repo2,
              vaultService: vault,
              profile: profile,
              readOnlyMode: false,
              volatileReconnectToken: 'still-valid-token',
              volatileSessionApiKey: null,
              volatileSessionUsername: null,
              volatileSessionPassword: null,
            ),
            throwsA(same(fatalError)),
          );
          expect(repo2.tokenAttempts, equals(1));
          expect(repo2.fallbackAttempts, equals(0));
          await rpc2.dispose();
        }
      },
    );

    test(
      'DashboardViewModel.onClearState() clears all 4 memoized snapshot/health/audit caches',
      () async {
        final demo = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          simulateDegradedTank: true,
        );
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          configVaultService: InMemoryConfigVaultService(),
        );
        final dashVm = DashboardViewModel(
          sessionRepository: bundle.session,
          storageRepository: bundle.storage,
          appsRepository: bundle.apps,
          snapshotRepository: bundle.snapshot,
          filesRepository: bundle.files,
        );

        try {
          await bundle.session.connect(
            profile: const NasServerProfile(
              id: 'cache-clear-demo',
              name: 'Demo',
              lanHost: 'demo.pooldeck.local',
              lanPort: 443,
              useTls: false,
              isDemo: true,
            ),
            username: demo.server.validUsername,
            password: demo.server.validPassword,
            customTransport: InMemoryDemoRpcTransport(demo.server),
          );
          await dashVm.refresh(forceRefresh: true);

          // Populate all 4 memoization caches.
          expect(dashVm.faultyDisks, isNotEmpty);
          expect(dashVm.evaluateHealthReport(null).totalPhysicalDisks, greaterThan(0));
          expect(dashVm.liveAuditReport, isNotNull);
          expect(dashVm.hasMemoizedSnapshotCaches, isTrue);

          // Clear session -> every memoization cache MUST be released.
          dashVm.clear();
          expect(dashVm.snapshot, isNull);
          expect(dashVm.hasMemoizedSnapshotCaches, isFalse);
        } finally {
          dashVm.dispose();
          await rpc.dispose();
          await demo.server.stop();
        }
      },
    );

    test(
      'NetworkAndAutomationViewModel 60s rollback countdown tracks wall-clock deadline across background sleep',
      () async {
        var fakeNow = DateTime.utc(2026, 6, 1, 12, 0, 0);
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          configVaultService: InMemoryConfigVaultService(),
        );
        final dashVm = DashboardViewModel(
          sessionRepository: bundle.session,
          storageRepository: bundle.storage,
          appsRepository: bundle.apps,
          snapshotRepository: bundle.snapshot,
          filesRepository: bundle.files,
        );
        final stubRepo = _StubNetworkRepo([60.0, null], bundle.session);
        final netVm = NetworkAndAutomationViewModel(
          repository: stubRepo,
          dashboardViewModel: dashVm,
          clock: () => fakeNow,
        );

        try {
          await netVm.loadNetwork(force: true);
          expect(netVm.checkinCountdownSeconds, equals(60));
          expect(
            netVm.rollbackDeadline,
            equals(DateTime.utc(2026, 6, 1, 12, 1, 0)),
          );

          // Simulate 45 seconds of OS background sleep without firing 45 ticks.
          fakeNow = fakeNow.add(const Duration(seconds: 45));
          expect(netVm.checkinCountdownSeconds, equals(15));

          // Simulate passing the deadline -> remaining reaches 0 immediately.
          fakeNow = fakeNow.add(const Duration(seconds: 20));
          expect(netVm.checkinCountdownSeconds, equals(0));

          // Clear state clears deadline.
          netVm.clear();
          expect(netVm.rollbackDeadline, isNull);
          expect(netVm.checkinCountdownSeconds, isNull);
        } finally {
          netVm.dispose();
          dashVm.dispose();
          await rpc.dispose();
        }
      },
    );
  });

  group('Defect #4 [P2 ARCH-07]: _connectDeferred intent epoch vs passive drop', () {
    test(
      'Passive drop on Server A during deferred Server B handshake does NOT cancel Server B',
      () async {
        final serverA = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final socketsA = <WebSocket>[];
        serverA.listen((req) async {
          final ws = await WebSocketTransformer.upgrade(req);
          socketsA.add(ws);
          ws.listen((raw) {
            final msg = jsonDecode(raw as String) as Map<String, dynamic>;
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': msg['id'], 'result': 'pong-a'}));
          });
        });

        final handshakeReceivedB = Completer<void>();
        final allowUpgradeB = Completer<void>();
        final serverB = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final socketsB = <WebSocket>[];
        serverB.listen((req) async {
          if (!handshakeReceivedB.isCompleted) handshakeReceivedB.complete();
          await allowUpgradeB.future;
          final ws = await WebSocketTransformer.upgrade(req);
          socketsB.add(ws);
          ws.listen((raw) {
            final msg = jsonDecode(raw as String) as Map<String, dynamic>;
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': msg['id'], 'result': 'pong-b'}));
          });
        });

        final uriA = Uri(scheme: 'ws', host: '127.0.0.1', port: serverA.port, path: '/api/current');
        final uriB = Uri(scheme: 'ws', host: '127.0.0.1', port: serverB.port, path: '/api/current');
        final rpc = TrueNasRpcClient();

        try {
          await rpc.connect(uriA);
          expect(rpc.isConnected, isTrue);
          expect(await rpc.call('core.ping'), equals('pong-a'));

          final switchFuture = rpc.connect(
            uriB,
            deferDisconnectUntilConnected: true,
          );
          await handshakeReceivedB.future.timeout(const Duration(seconds: 5));

          // Passively drop Server A socket mid-handshake (bumps _transportEpoch only!).
          for (final s in List.of(socketsA)) {
            await s.close();
          }
          await Future<void>.delayed(const Duration(milliseconds: 60));

          allowUpgradeB.complete();
          await switchFuture;

          expect(rpc.isConnected, isTrue);
          expect(rpc.connectedUri, equals(uriB));
          expect(await rpc.call('core.ping'), equals('pong-b'));
        } finally {
          if (!allowUpgradeB.isCompleted) allowUpgradeB.complete();
          await rpc.dispose();
          for (final s in [...socketsA, ...socketsB]) {
            await s.close();
          }
          await serverA.close(force: true);
          await serverB.close(force: true);
        }
      },
    );

    test(
      'Explicit disconnect() during deferred Server B handshake aborts cleanly and closes B socket',
      () async {
        final serverA = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final socketsA = <WebSocket>[];
        serverA.listen((req) async {
          final ws = await WebSocketTransformer.upgrade(req);
          socketsA.add(ws);
          ws.listen((_) {});
        });

        final handshakeReceivedB = Completer<void>();
        final allowUpgradeB = Completer<void>();
        final socketBClosed = Completer<void>();
        final serverB = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final socketsB = <WebSocket>[];
        serverB.listen((req) async {
          if (!handshakeReceivedB.isCompleted) handshakeReceivedB.complete();
          await allowUpgradeB.future;
          final ws = await WebSocketTransformer.upgrade(req);
          socketsB.add(ws);
          ws.listen(
            (_) {},
            onDone: () {
              if (!socketBClosed.isCompleted) socketBClosed.complete();
            },
          );
        });

        final uriA = Uri(scheme: 'ws', host: '127.0.0.1', port: serverA.port, path: '/api/current');
        final uriB = Uri(scheme: 'ws', host: '127.0.0.1', port: serverB.port, path: '/api/current');
        final rpc = TrueNasRpcClient();

        try {
          await rpc.connect(uriA);
          expect(rpc.isConnected, isTrue);

          final switchFuture = rpc.connect(
            uriB,
            deferDisconnectUntilConnected: true,
          );
          await handshakeReceivedB.future.timeout(const Duration(seconds: 5));

          // Explicit disconnect during handshake MUST supersede and close B!
          await rpc.disconnect();
          allowUpgradeB.complete();
          await switchFuture;

          await socketBClosed.future.timeout(const Duration(seconds: 5));
          expect(rpc.isConnected, isFalse);
          expect(rpc.connectedUri, isNull);
        } finally {
          if (!allowUpgradeB.isCompleted) allowUpgradeB.complete();
          await rpc.dispose();
          for (final s in [...socketsA, ...socketsB]) {
            await s.close();
          }
          await serverA.close(force: true);
          await serverB.close(force: true);
        }
      },
    );

    test(
      'Explicit disconnect() during _connectDeferred internal swap window aborts cleanly and closes B socket (ARCH-03)',
      () async {
        final socketBClosed = Completer<void>();
        final serverB = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final socketsB = <WebSocket>[];
        serverB.listen((req) async {
          final ws = await WebSocketTransformer.upgrade(req);
          socketsB.add(ws);
          ws.listen(
            (_) {},
            onDone: () {
              if (!socketBClosed.isCompleted) socketBClosed.complete();
            },
          );
        });

        final slowTransportA = _SlowCloseRpcTransport();
        final uriA = Uri(scheme: 'memory', host: 'server-a', path: '/api/current');
        final uriB = Uri(scheme: 'ws', host: '127.0.0.1', port: serverB.port, path: '/api/current');
        final rpc = TrueNasRpcClient();

        try {
          await rpc.connectWithTransport(slowTransportA, displayUri: uriA);
          expect(rpc.isConnected, isTrue);

          // Start deferred switch -> B connects immediately, then pauses inside `await disconnect()` closing A!
          final switchFuture = rpc.connect(
            uriB,
            deferDisconnectUntilConnected: true,
          );
          await slowTransportA.closeStarted.future.timeout(const Duration(seconds: 5));

          // Concurrent explicit disconnect during the swap window MUST abort attaching B!
          final externalDisconnect = rpc.disconnect();
          slowTransportA.allowClose.complete();
          await Future.wait([switchFuture, externalDisconnect]);

          await socketBClosed.future.timeout(const Duration(seconds: 5));
          expect(rpc.isConnected, isFalse);
          expect(rpc.connectedUri, isNull);
        } finally {
          if (!slowTransportA.allowClose.isCompleted) {
            slowTransportA.allowClose.complete();
          }
          await rpc.dispose();
          for (final s in socketsB) {
            await s.close();
          }
          await serverB.close(force: true);
        }
      },
    );
  });
}
