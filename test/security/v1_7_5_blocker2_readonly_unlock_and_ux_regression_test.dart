import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/config_vault/config_vault_access_cards.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_profile_helper.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/storage/time_machine_dialog.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream.empty();
}

Future<void> _pumpAppReady(WidgetTester tester, {int ticks = 18}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int maxTicks = 160,
}) async {
  for (var i = 0; i < maxTicks; i++) {
    if (predicate()) break;
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _teardownPoolDeckApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Widget _wrapTestScaffold({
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

  group('Blocker #2: TrueNAS 27 become_readonly token trap, zero-flash unlock & UX regressions', () {
    test(
      '1. EmbeddedDemoTrueNasServer models real TrueNAS 27 become_readonly tainting, single_use consumption & API_KEY_PLAIN recovery',
      () async {
        final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
        await strict.server.start();
        addTearDown(strict.server.stop);

        // WS1: API_KEY_PLAIN with reconnect_token -> FULL_ADMIN, then become_readonly()
        final ws1 = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(ws1.dispose);
        await ws1.connect(strict.server.wsUri);
        final login1 = await ws1.call('auth.login_ex', [
          {
            'mechanism': 'API_KEY_PLAIN',
            'username': 'truenas_admin',
            'api_key': '1-demo-pooldeck-key',
            'login_options': {'user_info': true, 'reconnect_token': true},
          },
        ]) as Map<String, dynamic>;
        expect(login1['response_type'], 'SUCCESS');
        final t1 = login1['reconnect_token'] as String;
        expect(t1, isNotEmpty);

        final me1Before = await ws1.call('auth.me') as Map<String, dynamic>;
        final roles1Before =
            ((me1Before['privilege'] as Map)['roles'] as Map)[r'$set'] as List;
        expect(roles1Before, contains('FULL_ADMIN'));

        // Call privilege.become_readonly -> taints T1 in place!
        await ws1.call('privilege.become_readonly');
        final me1After = await ws1.call('auth.me') as Map<String, dynamic>;
        final roles1After =
            ((me1After['privilege'] as Map)['roles'] as Map)[r'$set'] as List;
        expect(roles1After, equals(['READONLY_ADMIN']));

        // WS2: TOKEN_PLAIN(T1) succeeds, inherits READONLY_ADMIN, consumes T1, and rotates tainted T2!
        final ws2 = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(ws2.dispose);
        await ws2.connect(strict.server.wsUri);
        final login2 = await ws2.call('auth.login_ex', [
          {
            'mechanism': 'TOKEN_PLAIN',
            'token': t1,
            'login_options': {'user_info': true, 'reconnect_token': true},
          },
        ]) as Map<String, dynamic>;
        expect(login2['response_type'], 'SUCCESS');
        final t2 = login2['reconnect_token'] as String;
        final me2 = await ws2.call('auth.me') as Map<String, dynamic>;
        final roles2 =
            ((me2['privilege'] as Map)['roles'] as Map)[r'$set'] as List;
        expect(roles2, equals(['READONLY_ADMIN']));

        // WS3: Reusing T1 returns EXPIRED (single_use = true), and rotated T2 is also tainted READONLY_ADMIN
        final ws3 = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(ws3.dispose);
        await ws3.connect(strict.server.wsUri);
        final reuseT1 = await ws3.call('auth.login_ex', [
          {
            'mechanism': 'TOKEN_PLAIN',
            'token': t1,
            'login_options': {'user_info': true},
          },
        ]) as Map<String, dynamic>;
        expect(reuseT1['response_type'], 'EXPIRED');

        final loginT2 = await ws3.call('auth.login_ex', [
          {
            'mechanism': 'TOKEN_PLAIN',
            'token': t2,
            'login_options': {'user_info': true},
          },
        ]) as Map<String, dynamic>;
        expect(loginT2['response_type'], 'SUCCESS');
        final me3 = await ws3.call('auth.me') as Map<String, dynamic>;
        final roles3 =
            ((me3['privilege'] as Map)['roles'] as Map)[r'$set'] as List;
        expect(roles3, equals(['READONLY_ADMIN']));

        // WS4: Fresh API_KEY_PLAIN with the same API key cleanly restores FULL_ADMIN
        final ws4 = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(ws4.dispose);
        await ws4.connect(strict.server.wsUri);
        final login4 = await ws4.call('auth.login_ex', [
          {
            'mechanism': 'API_KEY_PLAIN',
            'username': 'truenas_admin',
            'api_key': '1-demo-pooldeck-key',
            'login_options': {'user_info': true},
          },
        ]) as Map<String, dynamic>;
        expect(login4['response_type'], 'SUCCESS');
        final me4 = await ws4.call('auth.me') as Map<String, dynamic>;
        final roles4 =
            ((me4['privilege'] as Map)['roles'] as Map)[r'$set'] as List;
        expect(roles4, contains('FULL_ADMIN'));
        expect(strict.validator.violations, isEmpty);
      },
    );

    test(
      '2. Full 4-step TrueNAS 27 lifecycle: zero token mint in RO, lock->unlock x2 stays fullAdmin, zero disconnected flash, zero write-leak window, disk defaultReadOnly unpoisoned across reconnect & cold restart',
      () async {
        // Sub-check A (guards PRIV-01): connecting in readOnlyMode: true on 27.0
        // MUST NOT request a reconnect_token from the server at all.
        final roServer = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
        await roServer.server.start();
        addTearDown(roServer.server.stop);
        final roVault = InMemorySecureVaultService();
        final roRpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(roRpc.dispose);
        final roRepo = SessionRepository(
          rpcClient: roRpc,
          vaultService: roVault,
          endpointResolver: EndpointResolver(),
        );
        addTearDown(roRepo.disconnect);
        await roRepo.connect(
          profile: NasServerProfile(
            id: 'ro-no-token-27',
            name: 'RO 27',
            lanHost: '127.0.0.1',
            lanPort: roServer.server.port,
            useTls: false,
            username: 'truenas_admin',
            lastKnownServerVersion: 'TrueNAS-27.0.0',
          ),
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: true,
        );
        expect(roRepo.accessMode, SessionAccessMode.clientReadOnly);
        expect(roRepo.isServerDowngradedReadOnly, isTrue);
        expect(roRepo.activeSession?.reconnectToken, isNull);
        expect(
          roServer.server.state.reconnectTokens,
          isEmpty,
          reason: 'Read-Only connect on 27.0 must not mint doomed reconnect_token',
        );

        // Sub-check B: Full 4-step lifecycle + zero-flash + zero write-leak + cold restart
        var observeElevationReadOnlyFlags = false;
        final observedReadOnlyDuringElevation = <String, bool>{};
        late TrueNasRpcClient rpc;
        final strict = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          onBeforeDispatch: (method, params, {required isReadOnlySession}) {
            if (observeElevationReadOnlyFlags &&
                (method == 'auth.login_ex' ||
                    method == 'auth.me' ||
                    method == 'system.version')) {
              observedReadOnlyDuringElevation[method] = rpc.readOnlyEnforced;
            }
            return null;
          },
        );
        final server = strict.server;
        final validator = strict.validator;
        await server.start();
        addTearDown(server.stop);

        final vault = InMemorySecureVaultService();
        rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(rpc.dispose);
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );
        addTearDown(() async {
          await repo.disconnect();
          connVm.dispose();
        });

        final profile = NasServerProfile(
          id: 'lifecycle-27',
          name: 'TrueNAS 27 Primary',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          defaultReadOnly: false,
          username: 'truenas_admin',
          lastKnownServerVersion: 'TrueNAS-27.0.0',
        );

        // Step 1: Connect in Full Admin
        expect(
          await connVm.connectServer(
            profile: profile,
            apiKey: '1-demo-pooldeck-key',
            readOnlyMode: false,
          ),
          isTrue,
        );
        expect(connVm.accessMode, SessionAccessMode.fullAdmin);
        expect(connVm.hasVolatileReconnectToken, isTrue);

        // Step 2 & 3 (repeated x2 within token TTL): Lock -> Unlock
        for (var cycle = 1; cycle <= 2; cycle++) {
          expect(await connVm.setClientReadOnly(true), isTrue);
          expect(connVm.accessMode, SessionAccessMode.clientReadOnly);
          expect(connVm.isServerDowngradedReadOnly, isTrue);
          expect(connVm.hasVolatileReconnectToken, isFalse);
          expect(repo.activeSession?.reconnectToken, isNull);

          final observedPhases = <SessionPhase>[];
          var sawElevatingTrue = false;
          void listener() {
            observedPhases.add(connVm.sessionPhase);
            if (connVm.isElevatingPrivilege) sawElevatingTrue = true;
          }

          connVm.addListener(listener);
          observedReadOnlyDuringElevation.clear();
          observeElevationReadOnlyFlags = true;
          final unlocked = await connVm.setClientReadOnly(false);
          observeElevationReadOnlyFlags = false;
          connVm.removeListener(listener);

          expect(unlocked, isTrue, reason: 'Cycle $cycle unlock must succeed');
          expect(connVm.accessMode, SessionAccessMode.fullAdmin);
          expect(connVm.isServerDowngradedReadOnly, isFalse);
          expect(connVm.isElevatingPrivilege, isFalse);
          expect(connVm.hasVolatileReconnectToken, isTrue);
          expect(sawElevatingTrue, isTrue);
          expect(
            observedPhases,
            everyElement(equals(SessionPhase.connected)),
            reason: 'Cycle $cycle elevation must never flash disconnected/reconnecting',
          );
          expect(
            observedReadOnlyDuringElevation['auth.login_ex'],
            isTrue,
            reason: 'rpcClient.readOnlyEnforced must stay true during auth.login_ex',
          );
          expect(
            observedReadOnlyDuringElevation['auth.me'],
            isTrue,
            reason: 'rpcClient.readOnlyEnforced must stay true during auth.me',
          );
          expect(
            observedReadOnlyDuringElevation['system.version'],
            isTrue,
            reason: 'rpcClient.readOnlyEnforced must stay true until _applyPrivilegeMode',
          );
          expect(rpc.readOnlyEnforced, isFalse);
        }

        // Step 4 (guards PRIV-02): Lock -> transparent disconnect/reconnect -> disk defaultReadOnly stays false!
        expect(await connVm.setClientReadOnly(true), isTrue);
        await server.disconnectAllClients();
        await Future<void>.delayed(const Duration(milliseconds: 80));
        await connVm.triggerReconnectNow();
        expect(connVm.isConnected, isTrue);
        expect(connVm.accessMode, SessionAccessMode.clientReadOnly);
        expect(connVm.isServerDowngradedReadOnly, isTrue);

        final savedAfterRoReconnect =
            (await vault.loadProfiles()).firstWhere((p) => p.id == profile.id);
        expect(
          savedAfterRoReconnect.defaultReadOnly,
          isFalse,
          reason: 'Transparent reconnect during temporary RO lock MUST NOT poison defaultReadOnly on disk!',
        );

        // Step 5: Cold restart (fresh RpcClient + SessionRepository + ConnectionViewModel)
        await connVm.disconnect();
        final coldRpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(coldRpc.dispose);
        final coldRepo = SessionRepository(
          rpcClient: coldRpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final coldConnVm = ConnectionViewModel(
          repository: coldRepo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );
        addTearDown(() async {
          await coldRepo.disconnect();
          coldConnVm.dispose();
        });
        await coldConnVm.initialize();
        final persisted = coldConnVm.savedProfiles
            .firstWhere((p) => p.id == profile.id);
        expect(persisted.defaultReadOnly, isFalse);
        expect(await coldConnVm.switchToSavedProfile(persisted), isTrue);
        expect(coldConnVm.accessMode, SessionAccessMode.fullAdmin);
        expect(coldConnVm.isReadOnlySession, isFalse);
        expect(validator.violations, isEmpty);
      },
    );

    test(
      '3. reconnectWithBestCredential discards tainted TOKEN_PLAIN landing on serverReadOnly and recovers via primary credential',
      () async {
        final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
        await strict.server.start();
        addTearDown(strict.server.stop);

        // Mint a real reconnect_token then taint it via privilege.become_readonly
        final taintRpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(taintRpc.dispose);
        await taintRpc.connect(strict.server.wsUri);
        final loginRes = await taintRpc.call('auth.login_ex', [
          {
            'mechanism': 'API_KEY_PLAIN',
            'username': 'truenas_admin',
            'api_key': '1-demo-pooldeck-key',
            'login_options': {'user_info': true, 'reconnect_token': true},
          },
        ]) as Map<String, dynamic>;
        final taintedToken = loginRes['reconnect_token'] as String;
        await taintRpc.call('privilege.become_readonly');
        await taintRpc.disconnect();

        final vault = InMemorySecureVaultService();
        final profile = NasServerProfile(
          id: 'tainted-fallback-27',
          name: 'Tainted Fallback 27',
          lanHost: '127.0.0.1',
          lanPort: strict.server.port,
          useTls: false,
          defaultReadOnly: false,
          username: 'truenas_admin',
          lastKnownServerVersion: 'TrueNAS-27.0.0',
        );
        await vault.saveProfile(profile);
        await vault.saveApiKey(profile.id, '1-demo-pooldeck-key');

        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        addTearDown(rpc.dispose);
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        addTearDown(repo.disconnect);

        final res = await ConnectionProfileHelper.reconnectWithBestCredential(
          repository: repo,
          vaultService: vault,
          profile: profile,
          readOnlyMode: false,
          volatileReconnectToken: taintedToken,
          volatileSessionApiKey: null,
          volatileSessionUsername: null,
          volatileSessionPassword: null,
        );
        expect(res.connected, isTrue);
        expect(strict.server.lastReconnectTokenAuthCount, 1);
        expect(
          repo.accessMode,
          SessionAccessMode.fullAdmin,
          reason: 'Fallback to primary API key must rescue tainted TOKEN_PLAIN from false serverReadOnly',
        );
        expect(res.nextReconnectToken, isNotNull);
        expect(strict.validator.violations, isEmpty);
      },
    );

    testWidgets(
      '4. sessionOnly + 2FA privilege elevation triggers TwoFactorOtpDialog cleanly without swallowing or false error toast',
      (tester) async {
        final strict = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          requireTwoFactor: true,
          validOtpCode: '654321',
        );
        await tester.runAsync(() => strict.server.start());
        addTearDown(() async => tester.runAsync(() => strict.server.stop()));

        final vault = InMemorySecureVaultService();
        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );
        addTearDown(() async {
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
          });
          connVm.dispose();
        });

        final profile = NasServerProfile(
          id: 'session-only-2fa-27',
          name: '2FA NAS 27',
          lanHost: '127.0.0.1',
          lanPort: strict.server.port,
          useTls: false,
          username: 'truenas_admin',
          credentialMode: CredentialPersistenceMode.sessionOnly,
          lastKnownServerVersion: 'TrueNAS-27.0.0',
        );

        await tester.runAsync(
          () => connVm.connectServer(
            profile: profile,
            username: 'truenas_admin',
            password: 'demo-password',
            otpToken: '654321',
            readOnlyMode: false,
            credentialMode: CredentialPersistenceMode.sessionOnly,
          ),
        );
        expect(connVm.isConnected, isTrue);
        expect(connVm.accessMode, SessionAccessMode.fullAdmin);
        expect(connVm.hasVolatilePasswordSession, isTrue);

        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: [
              ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
            ],
            child: const Column(
              children: [
                SessionConnectionStatusBanner(),
                ReadOnlyModePill(),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Lock via ReadOnlyModePill -> engages become_readonly & shows locked toast
        await tester.tap(find.byKey(const Key('lock_readonly_btn')));
        await _pumpAppReady(tester, ticks: 10);
        expect(connVm.accessMode, SessionAccessMode.clientReadOnly);
        expect(connVm.isServerDowngradedReadOnly, isTrue);
        expect(find.text('已切换至只读安全模式。'), findsOneWidget);

        // Unlock -> hits OTP_REQUIRED -> must open TwoFactorOtpDialog and NOT show false error toast!
        await tester.tap(find.byKey(const Key('readonly_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
        await _pumpAppReady(tester, ticks: 12);

        expect(connVm.pendingTwoFactorChallenge, isTrue);
        // STAG-02 + STAG-03: Staging elevation keeps the original Read-Only
        // session 100% live (`SessionPhase.connected`) while still surfacing
        // TwoFactorOtpDialog cleanly in SessionConnectionStatusBanner!
        expect(connVm.isConnected, isTrue);
        expect(connVm.isReadOnlySession, isTrue);
        expect(rpc.readOnlyEnforced, isTrue);
        expect(connVm.sessionPhase, SessionPhase.connected);
        expect(find.byKey(const Key('otp_code_input')), findsOneWidget);
        expect(
          find.text(
            AppLocalizationsZh().vaultServerEnforcedReadOnlySession,
          ),
          findsNothing,
        );

        // Enter valid OTP -> restores FULL_ADMIN
        await tester.enterText(find.byKey(const Key('otp_code_input')), '654321');
        await tester.tap(find.byKey(const Key('otp_submit_btn')));
        await _pumpAppReady(tester, ticks: 14);

        expect(connVm.isConnected, isTrue);
        expect(connVm.accessMode, SessionAccessMode.fullAdmin);
        expect(connVm.pendingTwoFactorChallenge, isFalse);
        await _teardownPoolDeckApp(tester);
      },
    );

    testWidgets(
      '5. ReadOnlyModePill serverReadOnly tap short-circuits cleanly (desktop & compact) and 3-way unlock feedback avoids hardcoded English',
      (tester) async {
        // Part A: True serverReadOnly user (`readonly_viewer`)
        final roServer = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          simulateReadOnlyUser: true,
        );
        await tester.runAsync(() => roServer.server.start());
        addTearDown(() async => tester.runAsync(() => roServer.server.stop()));

        final roVault = InMemorySecureVaultService();
        final roRpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final roRepo = SessionRepository(
          rpcClient: roRpc,
          vaultService: roVault,
          endpointResolver: EndpointResolver(),
        );
        final roConn = ConnectionViewModel(
          repository: roRepo,
          vaultService: roVault,
          discoveryService: _IdleDiscovery(),
        );
        addTearDown(() async {
          await tester.runAsync(() async {
            await roRepo.disconnect();
            await roRpc.dispose();
          });
          roConn.dispose();
        });

        await tester.runAsync(
          () => roConn.connectServer(
            profile: NasServerProfile(
              id: 'agent-ro-27',
              name: 'Agent RO 27',
              lanHost: '127.0.0.1',
              lanPort: roServer.server.port,
              useTls: false,
            ),
            apiKey: '1-demo-pooldeck-key',
          ),
        );
        expect(roConn.accessMode, SessionAccessMode.serverReadOnly);
        expect(roConn.canUnlockFullAdmin, isFalse);

        for (final isCompact in const [false, true]) {
          await tester.pumpWidget(
            _wrapTestScaffold(
              providers: [
                ChangeNotifierProvider<ConnectionViewModel>.value(value: roConn),
              ],
              child: ReadOnlyModePill(compact: isCompact),
            ),
          );
          await tester.pumpAndSettle();

          final pill = find.byKey(const Key('readonly_status_pill'));
          expect(pill, findsOneWidget);
          await tester.tap(pill);
          await tester.pumpAndSettle();

          expect(
            find.text(AppLocalizationsZh().shortcutServerReadOnlyCannotUnlock),
            findsOneWidget,
          );
          expect(find.byKey(const Key('confirm_unlock_admin_btn')), findsNothing);
          expect(roConn.accessMode, SessionAccessMode.serverReadOnly);
          expect(roConn.canUnlockFullAdmin, isFalse);
        }

        // Part B: Unlock success toast + missing-credential localized fallback (no hardcoded English!)
        final adminServer = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
        await tester.runAsync(() => adminServer.server.start());
        addTearDown(() async => tester.runAsync(() => adminServer.server.stop()));

        final adminVault = InMemorySecureVaultService();
        final adminRpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final adminRepo = SessionRepository(
          rpcClient: adminRpc,
          vaultService: adminVault,
          endpointResolver: EndpointResolver(),
        );
        final adminConn = ConnectionViewModel(
          repository: adminRepo,
          vaultService: adminVault,
          discoveryService: _IdleDiscovery(),
        );
        addTearDown(() async {
          await tester.runAsync(() async {
            await adminRepo.disconnect();
            await adminRpc.dispose();
          });
          adminConn.dispose();
        });

        final adminProfile = NasServerProfile(
          id: 'admin-feedback-27',
          name: 'Admin 27',
          lanHost: '127.0.0.1',
          lanPort: adminServer.server.port,
          useTls: false,
          username: 'truenas_admin',
          lastKnownServerVersion: 'TrueNAS-27.0.0',
        );
        await tester.runAsync(
          () => adminConn.connectServer(
            profile: adminProfile,
            apiKey: '1-demo-pooldeck-key',
          ),
        );

        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: [
              ChangeNotifierProvider<ConnectionViewModel>.value(value: adminConn),
            ],
            child: const ReadOnlyModePill(),
          ),
        );
        await tester.pumpAndSettle();

        // Lock -> unlock with saved API key -> displays readOnlyUnlockedNotice
        await tester.tap(find.byKey(const Key('lock_readonly_btn')));
        await _pumpUntil(
          tester,
          () => adminConn.accessMode == SessionAccessMode.clientReadOnly &&
              find.byKey(const Key('readonly_status_pill')).evaluate().isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('readonly_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
        await _pumpUntil(
          tester,
          () => adminConn.accessMode == SessionAccessMode.fullAdmin &&
              find.text(AppLocalizationsZh().readOnlyUnlockedNotice).evaluate().isNotEmpty,
        );
        expect(adminConn.accessMode, SessionAccessMode.fullAdmin);
        expect(
          find.text(AppLocalizationsZh().readOnlyUnlockedNotice),
          findsOneWidget,
        );

        // Lock again, delete persisted API key so fallback == null -> localized ZH notice, errorMessage stays null!
        await tester.tap(find.byKey(const Key('lock_readonly_btn')));
        await _pumpUntil(
          tester,
          () => adminConn.accessMode == SessionAccessMode.clientReadOnly &&
              find.byKey(const Key('readonly_status_pill')).evaluate().isNotEmpty,
        );
        await tester.runAsync(() => adminVault.deleteApiKey(adminProfile.id));

        await tester.tap(find.byKey(const Key('readonly_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
        await _pumpUntil(
          tester,
          () => find.text(AppLocalizationsZh().vaultServerEnforcedReadOnlySession)
              .evaluate()
              .isNotEmpty,
        );

        expect(adminConn.errorMessage, isNull);
        expect(
          find.text(AppLocalizationsZh().vaultServerEnforcedReadOnlySession),
          findsOneWidget,
        );

        // Save a revoked API key -> branch (c): conn.errorMessage != null -> localized formatUserError (NOT vaultServerEnforcedReadOnlySession!)
        await tester.runAsync(
          () => adminVault.saveApiKey(adminProfile.id, '1-revoked-bad-key'),
        );
        await tester.tap(find.byKey(const Key('readonly_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
        await _pumpUntil(
          tester,
          () => adminConn.errorMessage != null &&
              !adminConn.isElevatingPrivilege &&
              find.text(AppLocalizationsZh().vaultServerEnforcedReadOnlySession)
                  .evaluate()
                  .isEmpty &&
              find.byType(SnackBar).evaluate().isNotEmpty,
        );

        expect(adminConn.errorMessage, isNotNull);
        expect(
          find.text(AppLocalizationsZh().vaultServerEnforcedReadOnlySession),
          findsNothing,
        );
        expect(find.byType(SnackBar), findsOneWidget);
        await _teardownPoolDeckApp(tester);
      },
    );

    testWidgets(
      '6. PoolDeckApp bidirectional privilege switch (lock & unlock) re-hydrates Auto-Care VMs so Overview never stalls on Detecting...',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
        await tester.runAsync(() => strict.server.start());
        addTearDown(() async => tester.runAsync(() => strict.server.stop()));

        final vault = InMemorySecureVaultService();
        final profile = NasServerProfile(
          id: 'autocare-27',
          name: 'AutoCare 27',
          lanHost: '127.0.0.1',
          lanPort: strict.server.port,
          useTls: false,
          username: 'truenas_admin',
          lastKnownServerVersion: 'TrueNAS-27.0.0',
        );
        await vault.saveProfile(profile);
        await vault.saveApiKey(profile.id, '1-demo-pooldeck-key');

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: vault,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('zh'),
          ),
        );
        await _pumpAppReady(tester, ticks: 8);

        final ctx = tester.element(find.byType(Scaffold).first);
        final connVm = ctx.read<ConnectionViewModel>();
        final opsVm = ctx.read<SystemOpsViewModel>();
        final netVm = ctx.read<NetworkAndAutomationViewModel>();

        await tester.runAsync(
          () => connVm.connectServer(
            profile: profile,
            apiKey: '1-demo-pooldeck-key',
            readOnlyMode: false,
          ),
        );
        await _pumpUntil(
          tester,
          () => opsVm.generalLoaded && netVm.automationLoaded,
        );

        expect(opsVm.generalLoaded, isTrue);
        expect(netVm.automationLoaded, isTrue);

        // Direction 1: FULL_ADMIN -> become_readonly (lock)
        await tester.tap(find.byKey(const Key('lock_readonly_btn')));
        await _pumpUntil(
          tester,
          () => connVm.accessMode == SessionAccessMode.clientReadOnly &&
              connVm.isServerDowngradedReadOnly &&
              opsVm.generalLoaded &&
              netVm.automationLoaded,
        );
        expect(connVm.accessMode, SessionAccessMode.clientReadOnly);
        expect(connVm.isServerDowngradedReadOnly, isTrue);
        expect(
          opsVm.generalLoaded,
          isTrue,
          reason: 'Auto-Care general baseline must re-hydrate after locking to become_readonly',
        );
        expect(
          netVm.automationLoaded,
          isTrue,
          reason: 'Auto-Care automation baseline must re-hydrate after locking to become_readonly',
        );

        // Direction 2: become_readonly -> FULL_ADMIN (unlock)
        await tester.tap(find.byKey(const Key('readonly_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
        await _pumpUntil(
          tester,
          () => connVm.accessMode == SessionAccessMode.fullAdmin &&
              !connVm.isServerDowngradedReadOnly &&
              opsVm.generalLoaded &&
              netVm.automationLoaded,
        );
        expect(connVm.accessMode, SessionAccessMode.fullAdmin);
        expect(connVm.isServerDowngradedReadOnly, isFalse);
        expect(
          opsVm.generalLoaded,
          isTrue,
          reason: 'Auto-Care general baseline must re-hydrate after unlocking to FULL_ADMIN',
        );
        expect(
          netVm.automationLoaded,
          isTrue,
          reason: 'Auto-Care automation baseline must re-hydrate after unlocking to FULL_ADMIN',
        );

        await _teardownPoolDeckApp(tester);
      },
    );

    test(
      '7a. TrueNasJobRunner.dispatchBackgroundJob completes within ~600ms default grace (not 3000ms)',
      () async {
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
              ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 'sub-scrub'}));
            } else if (method == 'pool.scrub') {
              ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 271}));
            } else if (method == 'core.get_jobs') {
              ws.add(jsonEncode({
                'jsonrpc': '2.0',
                'id': id,
                'result': [
                  {
                    'id': 271,
                    'method': 'pool.scrub',
                    'state': 'RUNNING',
                    'progress': {'percent': 1},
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

        expect(jobId, 271);
        expect(
          sw.elapsedMilliseconds,
          lessThan(1600),
          reason: 'Default initialGrace must be ~600ms instead of 3000ms',
        );
      },
    );

    testWidgets(
      '7b. PoolDeckActionRunner.showBackgroundJobSnackBar uses 5s floating persist:false toast & TimeMachineDialog renders inline banner + Pro View RPC',
      (tester) async {
        // Verify 5s showBackgroundJobSnackBar properties
        final actionRunner = PoolDeckActionRunner();
        await tester.pumpWidget(
          _wrapTestScaffold(
            child: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('trigger_bg_toast'),
                onPressed: () => actionRunner.showBackgroundJobSnackBar(
                  messenger: ScaffoldMessenger.maybeOf(ctx),
                  rootNav: Navigator.of(ctx, rootNavigator: true),
                  l10n: AppLocalizations.of(ctx),
                  message: 'Scrub started',
                ),
                child: const Text('Go'),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('trigger_bg_toast')));
        await tester.pumpAndSettle();

        final bar = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(bar.duration, const Duration(seconds: 5));
        expect(bar.persist, isFalse);
        expect(bar.showCloseIcon, isTrue);
        expect(bar.behavior, SnackBarBehavior.floating);

        // Verify TimeMachineDialog inline banner + Pro Mode [View RPC] + dismiss + zero root SnackBar
        final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
        await tester.runAsync(() => strict.server.start());
        addTearDown(() async => tester.runAsync(() => strict.server.stop()));

        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore();
        final prefsVm = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: prefsStore,
        );
        prefsVm.setProMode(true);
        prefsVm.setAlwaysPreviewLowRiskRpc(false);

        final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final dashVm = DashboardViewModel(
          sessionRepository: bundle.session,
          storageRepository: bundle.storage,
          appsRepository: bundle.apps,
          snapshotRepository: bundle.snapshot,
          filesRepository: bundle.files,
        );
        addTearDown(() async {
          await tester.runAsync(() async {
            await bundle.session.disconnect();
            await rpc.dispose();
          });
          dashVm.dispose();
          prefsVm.dispose();
        });

        await tester.runAsync(() async {
          await bundle.session.connect(
            profile: NasServerProfile(
              id: 'tm-inline-27',
              name: 'TM 27',
              lanHost: '127.0.0.1',
              lanPort: strict.server.port,
              useTls: false,
            ),
            apiKey: '1-demo-pooldeck-key',
          );
          await dashVm.refresh();
        });
        final space = dashVm.snapshot!.datasets.first;

        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: [
              ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
              ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
            ],
            child: TimeMachineDialog(space: space),
          ),
        );
        await _pumpAppReady(tester, ticks: 12);

        await tester.enterText(find.byKey(const Key('tm_label_input')), 'inline-check');
        await tester.tap(find.byKey(const Key('tm_take_snapshot_btn')));
        await _pumpAppReady(tester, ticks: 14);

        // Inline green banner appears immediately with NO obscured root SnackBar!
        expect(find.byKey(const Key('tm_inline_success_banner')), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byKey(const Key('tm_banner_view_rpc_btn')), findsOneWidget);

        // Tapping [View RPC] opens read-only DryRunPreviewDialog
        await tester.tap(find.byKey(const Key('tm_banner_view_rpc_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(DryRunPreviewDialog), findsOneWidget);
        await tester.tap(find.text(AppLocalizationsZh().uiClose).last);
        await tester.pumpAndSettle();

        // Tapping inline × dismisses the banner
        await tester.tap(find.byKey(const Key('tm_banner_dismiss_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tm_inline_success_banner')), findsNothing);

        // Apply preset -> inline banner also appears inside sheet
        await tester.tap(find.byKey(const Key('tm_preset_hourly')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tm_save_preset_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(AppLocalizationsZh().dryRunConfirm));
        await _pumpAppReady(tester, ticks: 14);
        expect(find.byKey(const Key('tm_inline_success_banner')), findsOneWidget);
        expect(
          find.text(
            AppLocalizationsZh().tmPolicySavedNotice(
              AppLocalizationsZh().timeMachinePresetHourly,
            ),
          ),
          findsOneWidget,
        );
        await _teardownPoolDeckApp(tester);
      },
    );
  });
}
