import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/adapters/truenas_session_client.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/demo/in_memory_demo_rpc_transport.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/connection/connection_profile_edit_sheets.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/session_connection_status_banner.dart';
import 'package:pooldeck/ui/core/widgets/tofu_trust_dialog.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../fakes/fake_truenas_server.dart';
import '../fakes/strict_demo_server.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _GatedSaveVault extends InMemorySecureVaultService {
  Completer<void>? saveEntered;
  Completer<void>? releaseSave;

  @override
  Future<void> saveProfile(NasServerProfile profile) async {
    if (saveEntered != null && !saveEntered!.isCompleted) {
      saveEntered!.complete();
    }
    if (releaseSave != null) {
      await releaseSave!.future;
    }
    await super.saveProfile(profile);
  }
}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream.empty();
}

Future<void> _waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!predicate() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Widget _wrapTestApp({
  required Widget child,
  List<SingleChildWidget> providers = const [],
  Locale locale = const Locale('zh'),
}) {
  final app = MaterialApp(
    locale: locale,
    theme: PoolDeckTheme.light(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (ctx, w) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(disableAnimations: true),
      child: w!,
    ),
    home: Scaffold(body: child),
  );
  if (providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('Track A: Staging Auth Handshake, AUTH-01, PRIV-04, TOFU & Hygiene', () {
    test(
      '1. detachLiveTransportForHandoff + adoptLiveTransport hand off live WebSocket and InMemoryDemoRpcTransport without re-listening single-subscription streams',
      () async {
        // Part A: Real dart:io WebSocket handoff (Server A -> Server B)
        final serverA = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'server-a',
        ).server;
        final serverB = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          hostname: 'server-b',
        ).server;
        await serverA.start();
        await serverB.start();
        addTearDown(serverA.stop);
        addTearDown(serverB.stop);

        final primaryRpc =
            TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final stagingRpc =
            TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(primaryRpc.dispose);
        addTearDown(stagingRpc.dispose);

        await primaryRpc.connect(serverA.wsUri);
        expect(await primaryRpc.call('auth.login_with_api_key', ['1-demo-pooldeck-key']), isTrue);
        primaryRpc.setIncompatibleLocks(const {
          'app.delete': ['Server A schema mismatch'],
        });
        expect(serverA.activeClientCount, 1);

        // Open & authenticate staging client on Server B
        await stagingRpc.connect(serverB.wsUri);
        expect(await stagingRpc.call('auth.login_with_api_key', ['1-demo-pooldeck-key']), isTrue);
        expect(await stagingRpc.call('system.version'), 'TrueNAS-27.0.0');
        expect(serverB.activeClientCount, 1);

        // Detach live transport (pauses single-sub stream; NEVER cancels socket)
        final handoff = stagingRpc.detachLiveTransportForHandoff();
        expect(stagingRpc.isDisposed, isTrue);
        expect(stagingRpc.isConnected, isFalse);
        expect(serverB.activeClientCount, 1);

        // Adopt onto primaryRpc -> closes Server A, clears locks, rebinds callbacks & resumes
        await primaryRpc.adoptLiveTransport(handoff, readOnlyEnforced: false);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        // Disposing stagingRpc after handoff MUST be a safe no-op for Server B!
        await stagingRpc.dispose();
        expect(primaryRpc.isConnected, isTrue);
        expect(primaryRpc.connectedUri, serverB.wsUri);
        expect(primaryRpc.incompatibleLockedMethods, isEmpty);
        expect(primaryRpc.readOnlyEnforced, isFalse);
        expect(serverA.activeClientCount, 0);
        expect(serverB.activeClientCount, 1);

        // Adopted real dart:io WebSocket continues processing RPCs cleanly!
        expect(await primaryRpc.call('core.ping'), 'pong');
        expect(await primaryRpc.call('system.version'), 'TrueNAS-27.0.0');

        // Part B: InMemoryDemoRpcTransport handoff works identically
        final memServer =
            createStrictDemoServer(versionString: 'TrueNAS-27.0.0').server;
        addTearDown(memServer.stop);
        final memStaging = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(memStaging.dispose);

        await memStaging.connectWithTransport(
          InMemoryDemoRpcTransport(memServer),
          displayUri: Uri.parse('memory://demo.pooldeck.local/api/current'),
        );
        expect(
          await memStaging.call('auth.login_with_api_key', ['1-demo-pooldeck-key']),
          isTrue,
        );
        final memHandoff = memStaging.detachLiveTransportForHandoff();
        expect(memStaging.isDisposed, isTrue);

        await primaryRpc.adoptLiveTransport(memHandoff, readOnlyEnforced: true);
        await memStaging.dispose();
        expect(primaryRpc.isConnected, isTrue);
        expect(primaryRpc.readOnlyEnforced, isTrue);
        expect(await primaryRpc.call('core.ping'), 'pong');
        expect(await primaryRpc.call('system.version'), 'TrueNAS-27.0.0');
      },
    );

    test(
      '2. STAG-01: Failed staging switch revokes minted API key on stagingRpc, disposes staging WS, and preserves live Server A & incompatible locks',
      () async {
        final serverA = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'server-a-healthy',
        ).server;
        var apiKeyCreateCalls = 0;
        final revokedKeyIds = <int>[];
        final serverB = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          hostname: 'server-b-fail-negotiate',
          onBeforeDispatch: (method, params, {required isReadOnlySession}) {
            if (method == 'api_key.create') {
              apiKeyCreateCalls++;
            } else if (method == 'api_key.delete' && params.isNotEmpty) {
              final id = (params.first as num?)?.toInt();
              if (id != null) revokedKeyIds.add(id);
            } else if (method == 'system.version') {
              return (code: -32000, message: 'Simulated system.version failure');
            }
            return null;
          },
        ).server;
        await serverA.start();
        await serverB.start();
        addTearDown(serverA.stop);
        addTearDown(serverB.stop);

        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final vault = _GatedSaveVault();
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
        addTearDown(() async {
          connVm.dispose();
          await repo.disconnect();
          await rpc.dispose();
        });

        final profileA = NasServerProfile(
          id: 'stag01-srv-a',
          name: 'Healthy Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
        );
        final profileB = NasServerProfile(
          id: 'stag01-srv-b',
          name: 'Failing Server B',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: false,
          username: serverB.validUsername,
        );

        expect(
          await connVm.connectServer(
            profile: profileA,
            apiKey: '1-demo-pooldeck-key',
          ),
          isTrue,
        );
        rpc.setIncompatibleLocks(const {
          'app.delete': ['Locked on A'],
        });
        expect(serverA.activeClientCount, 1);

        // Attempt switch to Server B with password + issueDeviceApiKey ->
        // api_key.create succeeds, then system.version fails!
        final switched = await connVm.connectServer(
          profile: profileB,
          username: serverB.validUsername,
          password: serverB.validPassword,
          credentialMode: CredentialPersistenceMode.issueDeviceApiKey,
        );
        expect(switched, isFalse);
        expect(connVm.errorMessage, isNotNull);

        // STAG-01: minted API key MUST be revoked before disposing stagingRpc!
        await _waitUntil(() => serverB.activeClientCount == 0);
        expect(apiKeyCreateCalls, 1);
        expect(
          revokedKeyIds,
          isNotEmpty,
          reason: 'STAG-01 must revoke provisionedApiKeyId on staging failure',
        );
        expect(
          serverB.activeClientCount,
          0,
          reason: 'Staging WebSocket to Server B must be closed & disposed',
        );

        // Healthy Server A MUST remain 100% live & untouched!
        expect(connVm.isConnected, isTrue);
        expect(connVm.hasActiveSession, isTrue);
        expect(connVm.sessionPhase, SessionPhase.connected);
        expect(connVm.activeProfile?.id, 'stag01-srv-a');
        expect(rpc.incompatibleLockedMethods, contains('app.delete'));
        expect(serverA.activeClientCount, 1);
        expect(await rpc.call('core.ping'), 'pong');

        // Also verify stale-epoch disconnect mid-staging (after api_key.create)
        // revokes minted key, disposes stagingRpc, and never resurrects session!
        final staleRevokedIds = <int>[];
        final serverC = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          hostname: 'server-c-stale',
          onBeforeDispatch: (method, params, {required isReadOnlySession}) {
            if (method == 'api_key.delete' && params.isNotEmpty) {
              final id = (params.first as num?)?.toInt();
              if (id != null) staleRevokedIds.add(id);
            }
            return null;
          },
        ).server;
        await serverC.start();
        addTearDown(serverC.stop);
        final profileC = NasServerProfile(
          id: 'stag01-srv-c',
          name: 'Stale Server C',
          lanHost: '127.0.0.1',
          lanPort: serverC.port,
          useTls: false,
          username: serverC.validUsername,
        );
        vault.saveEntered = Completer<void>();
        vault.releaseSave = Completer<void>();
        final inFlightSwitch = connVm.connectServer(
          profile: profileC,
          username: serverC.validUsername,
          password: serverC.validPassword,
          credentialMode: CredentialPersistenceMode.issueDeviceApiKey,
        );
        await vault.saveEntered!.future;
        await connVm.disconnect();
        vault.releaseSave!.complete();
        expect(await inFlightSwitch, isFalse);
        await _waitUntil(() => serverC.activeClientCount == 0);
        expect(connVm.isConnected, isFalse);
        expect(serverC.activeClientCount, 0);
        expect(
          staleRevokedIds,
          isNotEmpty,
          reason: 'Stale staging connect must revoke minted API key before disposing stagingRpc',
        );
      },
    );

    test(
      '3. STAG-02: TwoFactorRequiredException immediately closes half-authenticated staging WS while keeping Server A live; fresh staging completes OTP switch',
      () async {
        final serverA = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'server-a-2fa',
        ).server;
        final serverB = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          hostname: 'server-b-2fa',
          requireTwoFactor: true,
          validOtpCode: '654321',
        ).server;
        await serverA.start();
        await serverB.start();
        addTearDown(serverA.stop);
        addTearDown(serverB.stop);

        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final vault = _GatedSaveVault();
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
        addTearDown(() async {
          connVm.dispose();
          await repo.disconnect();
          await rpc.dispose();
        });

        final profileA = NasServerProfile(
          id: 'stag02-srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
        );
        final profileB = NasServerProfile(
          id: 'stag02-srv-b',
          name: 'Server B (2FA)',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: false,
          username: serverB.validUsername,
        );

        expect(
          await connVm.connectServer(
            profile: profileA,
            apiKey: '1-demo-pooldeck-key',
          ),
          isTrue,
        );
        expect(serverA.activeClientCount, 1);

        // Step 1: Switch to Server B without OTP -> hits TwoFactorRequiredException
        expect(
          await connVm.connectServer(
            profile: profileB,
            username: serverB.validUsername,
            password: serverB.validPassword,
            credentialMode: CredentialPersistenceMode.sessionOnly,
          ),
          isFalse,
        );
        await Future<void>.delayed(const Duration(milliseconds: 40));

        // STAG-02: half-authenticated staging socket closed immediately; Server A live!
        expect(connVm.pendingTwoFactorChallenge, isTrue);
        expect(connVm.pendingTwoFactorUsername, serverB.validUsername);
        expect(
          serverB.activeClientCount,
          0,
          reason: 'STAG-02 must close half-authenticated Server B WS immediately on OTP_REQUIRED',
        );
        expect(serverA.activeClientCount, 1);
        expect(connVm.isConnected, isTrue);
        expect(connVm.activeProfile?.id, 'stag02-srv-a');
        expect(await rpc.call('core.ping'), 'pong');

        // Step 2: Wrong OTP opens fresh staging, fails cleanly, keeps Server A live!
        expect(await connVm.submitTwoFactorCode('000000'), isFalse);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(connVm.pendingTwoFactorChallenge, isTrue);
        expect(serverB.activeClientCount, 0);
        expect(serverA.activeClientCount, 1);
        expect(connVm.activeProfile?.id, 'stag02-srv-a');

        // Step 3: Valid OTP opens fresh staging, completes auth & atomically hands off!
        expect(await connVm.submitTwoFactorCode('654321'), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(connVm.isConnected, isTrue);
        expect(connVm.pendingTwoFactorChallenge, isFalse);
        expect(connVm.activeProfile?.id, 'stag02-srv-b');
        expect(serverA.activeClientCount, 0);
        expect(serverB.activeClientCount, 1);
        expect(await rpc.call('system.version'), 'TrueNAS-27.0.0');
      },
    );

    test(
      '4. STAG-03: Failed same-server privilege elevation leaves main readOnlyEnforced, incompatibleLockedMethods, and live RO session 100% untouched',
      () async {
        final strict = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          hostname: 'server-v27-stag03',
        );
        final server = strict.server;
        await server.start();
        addTearDown(server.stop);

        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final vault = _GatedSaveVault();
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
        addTearDown(() async {
          connVm.dispose();
          await repo.disconnect();
          await rpc.dispose();
        });

        final profile = NasServerProfile(
          id: 'stag03-v27',
          name: 'TrueNAS 27 Staging Guard',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          username: server.validUsername,
          lastKnownServerVersion: 'TrueNAS-27.0.0',
        );

        expect(
          await connVm.connectServer(
            profile: profile,
            apiKey: '1-demo-pooldeck-key',
            readOnlyMode: false,
          ),
          isTrue,
        );
        expect(await connVm.setClientReadOnly(true), isTrue);
        expect(connVm.isReadOnlySession, isTrue);
        expect(connVm.isServerDowngradedReadOnly, isTrue);
        expect(rpc.readOnlyEnforced, isTrue);

        rpc.setIncompatibleLocks(const {
          'pool.dataset.delete': ['Locked before elevation'],
        });

        // Revoke API key so same-server elevation staging handshake fails auth!
        server.revokeApiKeyForTest();

        final unlocked = await connVm.setClientReadOnly(false);
        expect(unlocked, isFalse);
        expect(connVm.errorMessage, isNotNull);

        // STAG-03: Original Read-Only session, readOnlyEnforced & locks untouched!
        expect(connVm.isConnected, isTrue);
        expect(connVm.sessionPhase, SessionPhase.connected);
        expect(connVm.isReadOnlySession, isTrue);
        expect(connVm.isServerDowngradedReadOnly, isTrue);
        expect(rpc.readOnlyEnforced, isTrue);
        expect(rpc.incompatibleLockedMethods, contains('pool.dataset.delete'));
        expect(connVm.isSessionLockedReadOnly(profile.id), isTrue);
        expect(await rpc.call('core.ping'), 'pong');
      },
    );

    testWidgets(
      '5. AUTH-01: Revoked API key triggers 0-retry stop-loss on auto-reconnect, surfaces [Update Credentials] banner opening EditServerProfileSheet, and clears via clearError/updateSavedProfile',
      (tester) async {
        var authAttempts = 0;
        final server = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'auth01-nas',
          onBeforeDispatch: (method, params, {required isReadOnlySession}) {
            if (method == 'auth.login_with_api_key' ||
                (method == 'auth.login_ex' &&
                    params.isNotEmpty &&
                    params.first is Map &&
                    (params.first as Map)['mechanism'] == 'API_KEY_PLAIN')) {
              authAttempts++;
            }
            return null;
          },
        ).server;
        await tester.runAsync(() => server.start());
        addTearDown(() async => tester.runAsync(() => server.stop()));

        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final vault = _GatedSaveVault();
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
        addTearDown(() async {
          connVm.dispose();
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
          });
        });

        final profile = NasServerProfile(
          id: 'auth01-profile',
          name: 'Auth01 NAS',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          username: server.validUsername,
        );

        await tester.runAsync(() async {
          expect(
            await connVm.connectServer(
              profile: profile,
              apiKey: '1-demo-pooldeck-key',
              credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
            ),
            isTrue,
          );
        });

        // Revoke API key on TrueNAS and drop socket
        authAttempts = 0;
        server.revokeApiKeyForTest();
        await tester.runAsync(() async {
          await server.disconnectAllClients();
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await connVm.triggerReconnectNow();
        });

        // AUTH-01: 0 retries scheduled, error + authFailedProfileId populated
        expect(connVm.isConnected, isFalse);
        expect(connVm.isReconnecting, isFalse);
        expect(connVm.reconnectAttempt, 0);
        expect(connVm.authFailedProfileId, 'auth01-profile');
        expect(connVm.hasReconnectAuthFailure, isTrue);
        expect(connVm.errorMessage, isNotNull);
        final attemptsAfterFirstReject = authAttempts;
        expect(attemptsAfterFirstReject, greaterThan(0));

        // Advancing time MUST NOT fire any retry timer (0-retry stop-loss!)
        await tester.pump(const Duration(seconds: 5));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        expect(
          authAttempts,
          attemptsAfterFirstReject,
          reason: 'AUTH-01 must stop with 0 retries after TrueNasAuthException',
        );

        // Banner renders bannerAuthFailedTitle + errorMessage + [Update Credentials]
        final l10nZh = AppLocalizationsZh();
        await tester.pumpWidget(
          _wrapTestApp(
            locale: const Locale('zh'),
            providers: [
              ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
            ],
            child: const SessionConnectionStatusBanner(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('session_connection_status_banner')), findsOneWidget);
        expect(find.textContaining(l10nZh.bannerAuthFailedTitle), findsOneWidget);
        expect(find.textContaining(connVm.errorMessage!), findsOneWidget);
        expect(find.text(l10nZh.bannerUpdateCredentialsAction), findsOneWidget);
        expect(find.byKey(const Key('session_banner_update_credentials_btn')), findsOneWidget);

        // Tapping [Update Credentials] opens EditServerProfileSheet
        await tester.tap(find.byKey(const Key('session_banner_update_credentials_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(EditServerProfileSheet), findsOneWidget);
        Navigator.of(tester.element(find.byType(EditServerProfileSheet))).pop();
        await tester.pumpAndSettle();

        // updateSavedProfile clears BOTH errorMessage & authFailedProfileId
        await tester.runAsync(() async {
          await connVm.updateSavedProfile(
            original: profile,
            name: profile.name,
            lanHost: profile.lanHost,
            lanPort: profile.lanPort,
            useTls: false,
            defaultReadOnly: false,
            username: profile.username,
          );
        });
        expect(connVm.errorMessage, isNull);
        expect(connVm.authFailedProfileId, isNull);
        expect(connVm.hasReconnectAuthFailure, isFalse);

        // Re-trigger auth failure and verify clearError() clears both fields too
        await tester.runAsync(() => connVm.triggerReconnectNow());
        expect(connVm.hasReconnectAuthFailure, isTrue);
        connVm.clearError();
        expect(connVm.errorMessage, isNull);
        expect(connVm.authFailedProfileId, isNull);
        expect(connVm.hasReconnectAuthFailure, isFalse);
      },
    );

    test(
      '6. PRIV-04: Manual RO lock persists in RAM across A->B->A server switches without poisoning defaultReadOnly on disk; cold restart honors disk false; verified unlock/disconnect/delete clear lock',
      () async {
        final serverA = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          hostname: 'priv04-a-v27',
        ).server;
        final serverB = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'priv04-b-v25',
        ).server;
        await serverA.start();
        await serverB.start();
        addTearDown(serverA.stop);
        addTearDown(serverB.stop);

        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final vault = _GatedSaveVault();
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
        addTearDown(() async {
          connVm.dispose();
          await repo.disconnect();
          await rpc.dispose();
        });

        final profileA = NasServerProfile(
          id: 'priv04-a',
          name: 'Server A (27.0)',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          defaultReadOnly: false,
          username: serverA.validUsername,
          lastKnownServerVersion: 'TrueNAS-27.0.0',
        );
        final profileB = NasServerProfile(
          id: 'priv04-b',
          name: 'Server B (25.10)',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: false,
          defaultReadOnly: false,
          username: serverB.validUsername,
          lastKnownServerVersion: 'TrueNAS-25.10.7',
        );

        // Save both profiles with stored API keys
        expect(
          await connVm.connectServer(
            profile: profileB,
            apiKey: '1-demo-pooldeck-key',
            readOnlyMode: false,
            credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          ),
          isTrue,
        );
        expect(
          await connVm.connectServer(
            profile: profileA,
            apiKey: '1-demo-pooldeck-key',
            readOnlyMode: false,
            credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          ),
          isTrue,
        );
        expect(connVm.accessMode, SessionAccessMode.fullAdmin);

        // Manually lock Server A to Read-Only
        expect(await connVm.setClientReadOnly(true), isTrue);
        expect(connVm.isReadOnlySession, isTrue);
        expect(connVm.isServerDowngradedReadOnly, isTrue);
        expect(connVm.isSessionLockedReadOnly('priv04-a'), isTrue);

        // Switch A -> B: Server B opens in Full Admin
        final savedB = connVm.savedProfiles.firstWhere((p) => p.id == 'priv04-b');
        expect(await connVm.switchToSavedProfile(savedB), isTrue);
        expect(connVm.activeProfile?.id, 'priv04-b');
        expect(connVm.accessMode, SessionAccessMode.fullAdmin);
        expect(connVm.isReadOnlySession, isFalse);

        // Switch B -> A: Server A MUST stay locked in Read-Only (PRIV-04)!
        final savedA = connVm.savedProfiles.firstWhere((p) => p.id == 'priv04-a');
        expect(await connVm.switchToSavedProfile(savedA), isTrue);
        expect(connVm.activeProfile?.id, 'priv04-a');
        expect(connVm.isReadOnlySession, isTrue);
        expect(connVm.isServerDowngradedReadOnly, isTrue);
        expect(rpc.readOnlyEnforced, isTrue);

        // Disk profile defaultReadOnly MUST remain false (zero disk poisoning!)
        final diskA =
            (await vault.loadProfiles()).firstWhere((p) => p.id == 'priv04-a');
        expect(
          diskA.defaultReadOnly,
          isFalse,
          reason: 'PRIV-04 switch lock MUST NEVER poison defaultReadOnly on disk',
        );

        // Cold restart (fresh ConnectionViewModel) reads same disk vault -> Full Admin!
        final coldRpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final coldRepo = SessionRepository(
          rpcClient: coldRpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(probe: (_, _, _) async => true),
          configVaultService: InMemoryConfigVaultService(),
        );
        final coldVm = ConnectionViewModel(
          repository: coldRepo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );
        addTearDown(() async {
          coldVm.dispose();
          await coldRepo.disconnect();
          await coldRpc.dispose();
        });
        await coldVm.initialize();
        final coldSavedA = coldVm.savedProfiles.firstWhere((p) => p.id == 'priv04-a');
        expect(coldSavedA.defaultReadOnly, isFalse);
        expect(await coldVm.switchToSavedProfile(coldSavedA), isTrue);
        expect(coldVm.accessMode, SessionAccessMode.fullAdmin);
        expect(coldVm.isReadOnlySession, isFalse);
        await coldVm.disconnect();

        // Verified Full Admin unlock on original connVm clears in-memory lock
        expect(await connVm.setClientReadOnly(false), isTrue);
        expect(connVm.accessMode, SessionAccessMode.fullAdmin);
        expect(connVm.isSessionLockedReadOnly('priv04-a'), isFalse);

        // Switch A -> B -> A now stays Full Admin
        expect(await connVm.switchToSavedProfile(savedB), isTrue);
        expect(await connVm.switchToSavedProfile(savedA), isTrue);
        expect(connVm.accessMode, SessionAccessMode.fullAdmin);

        // Re-lock A, then deleteSavedProfile / disconnect clears in-memory lock
        expect(await connVm.setClientReadOnly(true), isTrue);
        expect(connVm.isSessionLockedReadOnly('priv04-a'), isTrue);
        await connVm.deleteSavedProfile('priv04-a');
        expect(connVm.isSessionLockedReadOnly('priv04-a'), isFalse);
      },
    );

    testWidgets(
      '7. ChallengeOrigin threading suppresses red background TOFU banner for manualConnect while showing it for serverSwitch and autoReconnect',
      (tester) async {
        final certA = await tester.runAsync(() => SelfSignedTestCert.generate());
        final certB = await tester.runAsync(() => SelfSignedTestCert.generate());
        addTearDown(() async {
          await tester.runAsync(() async {
            await certA!.dispose();
            await certB!.dispose();
          });
        });

        final serverA = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'origin-a',
          securityContext: certA!.securityContext,
        ).server;
        final serverB = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          hostname: 'origin-b',
          securityContext: certB!.securityContext,
        ).server;
        await tester.runAsync(() async {
          await serverA.start();
          await serverB.start();
        });
        addTearDown(() async {
          await tester.runAsync(() async {
            await serverA.stop();
            await serverB.stop();
          });
        });

        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final vault = _GatedSaveVault();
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
        addTearDown(() async {
          connVm.dispose();
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
          });
        });

        final profileA = NasServerProfile(
          id: 'origin-a',
          name: 'Origin A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: true,
          username: serverA.validUsername,
        );
        final profileB = NasServerProfile(
          id: 'origin-b',
          name: 'Origin B',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: true,
          username: serverB.validUsername,
        );

        await tester.runAsync(() async {
          // Connect to A (manualConnect TOFU -> approve)
          expect(
            await connVm.connectServer(
              profile: profileA,
              apiKey: '1-demo-pooldeck-key',
              credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
            ),
            isFalse,
          );
          expect(connVm.pendingCertChallenge?.origin, ChallengeOrigin.manualConnect);
          expect(await connVm.acceptPendingCertificateAndRetry(), isTrue);

          // Save profile B with an API key so switchToSavedProfile can attempt switch
          await vault.saveProfile(profileB);
          await vault.saveApiKey(profileB.id, '1-demo-pooldeck-key');
          await connVm.refreshSavedProfiles();
        });

        await tester.pumpWidget(
          _wrapTestApp(
            locale: const Locale('en'),
            providers: [
              ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
            ],
            child: const SessionConnectionStatusBanner(),
          ),
        );
        await tester.pumpAndSettle();

        // A. Manual connect to untrusted Server B -> ChallengeOrigin.manualConnect
        //    Banner MUST stay suppressed (zero background red flash)!
        await tester.runAsync(() async {
          expect(
            await connVm.connectServer(
              profile: profileB,
              apiKey: '1-demo-pooldeck-key',
            ),
            isFalse,
          );
        });
        expect(connVm.pendingCertChallenge?.origin, ChallengeOrigin.manualConnect);
        await tester.pump();
        expect(
          find.byKey(const Key('session_connection_status_banner')),
          findsNothing,
          reason: 'manualConnect TOFU challenge must NOT trigger red background banner',
        );
        connVm.dismissPendingCertificate();
        await tester.pump();

        // B. switchToSavedProfile to untrusted Server B -> ChallengeOrigin.serverSwitch
        //    Banner MUST surface with Verify Cert button!
        await tester.runAsync(() async {
          expect(await connVm.switchToSavedProfile(profileB), isFalse);
        });
        expect(connVm.pendingCertChallenge?.origin, ChallengeOrigin.serverSwitch);
        await tester.pump();
        expect(
          find.byKey(const Key('session_connection_status_banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('session_banner_verify_tofu_btn')),
          findsOneWidget,
        );
        connVm.dismissPendingCertificate();
        await tester.pumpAndSettle();

        // C. Auto-reconnect hitting mismatched TLS pin -> ChallengeOrigin.autoReconnect
        //    Banner MUST surface with Verify Cert button!
        await tester.runAsync(() async {
          await vault.savePinnedFingerprint(
            TofuCertVerifier.serverKeyFor(profileA.lanWsUri),
            'FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF:FF',
          );
          await serverA.disconnectAllClients();
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await connVm.triggerReconnectNow();
        });
        expect(connVm.pendingCertChallenge?.origin, ChallengeOrigin.autoReconnect);
        await tester.pump();
        expect(
          find.byKey(const Key('session_connection_status_banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('session_banner_verify_tofu_btn')),
          findsOneWidget,
        );
        connVm.dismissPendingCertificate();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      '8. TofuTrustDialog displays MITM risk warning on mismatch and copies fingerprints with localized confirmation feedback',
      (tester) async {
        String? lastCopied;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            lastCopied = args['text'] as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        const oldFp = 'AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99';
        const newFp = '11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00';
        final cert = TofuCertificateInfo(
          host: 'nas.local',
          port: 443,
          sha256Fingerprint: newFp,
          subject: 'CN=nas.local',
          issuer: 'CN=nas.local',
          startValidity: DateTime.utc(2025, 1, 1),
          endValidity: DateTime.utc(2030, 1, 1),
        );

        final l10nZh = AppLocalizationsZh();
        await tester.pumpWidget(
          _wrapTestApp(
            locale: const Locale('zh'),
            child: TofuTrustDialog(
              certificate: cert,
              previousFingerprint: oldFp,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Mismatch MITM risk warning visible
        expect(find.byKey(const Key('tofu_mismatch_mitm_risk_text')), findsOneWidget);
        expect(find.text(l10nZh.tofuMismatchMitmRisk), findsOneWidget);

        // Copy buttons present for BOTH previous and new fingerprints
        expect(find.text(l10nZh.devOpsCopyFingerprint), findsNWidgets(2));

        // Tap copy new fingerprint -> clipboard + feedback text
        final copyNewBtn = find.byKey(const Key('tofu_copy_new_fingerprint_btn'));
        await tester.ensureVisible(copyNewBtn);
        await tester.pumpAndSettle();
        await tester.tap(copyNewBtn);
        await tester.pumpAndSettle();
        expect(lastCopied, newFp);
        expect(find.text(l10nZh.tofuFingerprintCopied), findsOneWidget);

        // Tap copy previous fingerprint -> clipboard updated
        final copyPrevBtn =
            find.byKey(const Key('tofu_copy_previous_fingerprint_btn'));
        await tester.ensureVisible(copyPrevBtn);
        await tester.pumpAndSettle();
        await tester.tap(copyPrevBtn);
        await tester.pumpAndSettle();
        expect(lastCopied, oldFp);
        expect(find.text(l10nZh.tofuFingerprintCopied), findsOneWidget);

        // First-use dialog (no mismatch) omits MITM warning but retains copy button
        await tester.pumpWidget(
          _wrapTestApp(
            locale: const Locale('en'),
            child: TofuTrustDialog(certificate: cert),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tofu_mismatch_mitm_risk_text')), findsNothing);
        expect(find.byKey(const Key('tofu_copy_new_fingerprint_btn')), findsOneWidget);
      },
    );

    test(
      '9a. TrueNasSessionClient.buildDeviceApiKeyName deduplicates PoolDeck-PoolDeck-* prefix and TrueNasJobRunner default initialGrace is 350ms',
      () async {
        // Prefix deduplication
        final fromDefault =
            TrueNasSessionClient.buildDeviceApiKeyName('PoolDeck', suffix: 12345);
        expect(fromDefault, startsWith('PoolDeck-'));
        expect(fromDefault.toLowerCase(), isNot(contains('pooldeck-pooldeck')));
        expect(fromDefault, endsWith('-12345'));

        final fromLower =
            TrueNasSessionClient.buildDeviceApiKeyName('pooldeck', suffix: 23456);
        expect(fromLower.toLowerCase(), isNot(contains('pooldeck-pooldeck')));

        final fromPrefixed = TrueNasSessionClient.buildDeviceApiKeyName(
          'PoolDeck-MacMini',
          suffix: 34567,
        );
        expect(fromPrefixed, 'PoolDeck-MacMini-34567');

        final fromEmpty =
            TrueNasSessionClient.buildDeviceApiKeyName('', suffix: 45678);
        expect(fromEmpty, startsWith('PoolDeck-'));
        expect(fromEmpty, isNot('PoolDeck--45678'));

        final fromCustom =
            TrueNasSessionClient.buildDeviceApiKeyName('MyWorkstation', suffix: 56789);
        expect(fromCustom, 'PoolDeck-MyWorkstation-56789');

        // 350ms default initialGrace on dispatchBackgroundJob
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        server.listen((req) async {
          final ws = await WebSocketTransformer.upgrade(req);
          addTearDown(() => ws.close());
          ws.listen((raw) {
            final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
            final id = msg['id'];
            final method = msg['method'];
            if (method == 'core.subscribe') {
              ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 'sub-350'}));
            } else if (method == 'pool.scrub') {
              ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 901}));
            } else if (method == 'core.get_jobs') {
              ws.add(jsonEncode({
                'jsonrpc': '2.0',
                'id': id,
                'result': [
                  {
                    'id': 901,
                    'method': 'pool.scrub',
                    'state': 'RUNNING',
                    'progress': {'percent': 5},
                  },
                ],
              }));
            }
          });
        });

        final client = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(client.dispose);
        await client.connect(Uri.parse('ws://127.0.0.1:${server.port}/api/current'));

        final runner = TrueNasJobRunner(client);
        final sw = Stopwatch()..start();
        final jobId = await runner.dispatchBackgroundJob('pool.scrub', ['tank']);
        sw.stop();

        expect(jobId, 901);
        expect(
          sw.elapsedMilliseconds,
          lessThan(900),
          reason: 'Default initialGrace must be 350ms (well under 900ms)',
        );
      },
    );

    testWidgets(
      '9b. ConfigVaultAuditCard displays auditBaselineApplicableCount (applicable/21) in both ZH and EN',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tempDir = Directory.systemTemp.createTempSync('pooldeck_track_a_audit_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final server = createStrictDemoServer(
          versionString: 'TrueNAS-25.10.7',
          appsPoolConfigured: true,
        ).server;
        await tester.runAsync(() => server.start());
        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final vault = InMemorySecureVaultService();
        final configVault = LocalFileConfigVaultService(
          rootDirectory: tempDir,
          masterKeyProvider: vault.getOrCreateVaultMasterKey,
        );
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: configVault,
        );
        final prefsStore = InMemoryUiPreferencesStore();
        final prefsVm = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: prefsStore,
        );
        final dashVm = DashboardViewModel(
          sessionRepository: repo,
          prefsStore: prefsStore,
        );
        addTearDown(() async {
          dashVm.dispose();
          prefsVm.dispose();
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        await tester.runAsync(() async {
          await repo.connect(
            profile: NasServerProfile(
              id: 'audit-count-srv',
              name: 'Audit Count NAS',
              lanHost: '127.0.0.1',
              lanPort: server.port,
              useTls: false,
              isDemo: true,
            ),
            apiKey: '1-demo-pooldeck-key',
          );
          await dashVm.refresh();
          await dashVm.loadDeepAuditContext();
        });

        final applicable = dashVm.liveAuditReport!.baselineItems.length;
        expect(applicable, greaterThan(0));
        final total = applicable > 21 ? applicable : 21;

        // Verify ZH label: 家用安全基线（适用 X/21 项）
        final l10nZh = AppLocalizationsZh();
        await tester.pumpWidget(
          _wrapTestApp(
            locale: const Locale('zh'),
            providers: [
              ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
              ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
            ],
            child: const ConfigVaultPage(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('config_vault_audit_tabs')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text(l10nZh.auditBaselineApplicableCount(applicable, total)),
          findsOneWidget,
        );

        // Verify EN label: Home Baseline (X/21)
        final l10nEn = AppLocalizationsEn();
        await tester.pumpWidget(
          _wrapTestApp(
            locale: const Locale('en'),
            providers: [
              ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
              ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
            ],
            child: const ConfigVaultPage(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('config_vault_audit_tabs')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text(l10nEn.auditBaselineApplicableCount(applicable, total)),
          findsOneWidget,
        );
      },
    );
  });
}
