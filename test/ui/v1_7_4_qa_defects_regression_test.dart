import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

import '../fakes/fake_truenas_server.dart';
import '../fakes/strict_demo_server.dart';

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 2),
  }) =>
      const Stream.empty();
}

class _LoopbackHttpOverrides extends HttpOverrides {}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int maxTries = 120,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.pump(const Duration(milliseconds: 25));
    if (predicate()) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  // Finish any 240ms side-sheet / dialog slide-in transition.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _pumpFrames(WidgetTester tester, {int count = 6}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<void> _teardownApp(WidgetTester tester) async {
  // Disconnect inside runAsync so WebSocket close completes on the real event
  // loop without leaving 5-second _WebSocketImpl.close() FakeTimers behind.
  if (find.byType(Navigator).evaluate().isNotEmpty) {
    final conn = _readConnVm(tester);
    await tester.runAsync(conn.disconnect);
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pump(const Duration(seconds: 6));
  await tester.pump(const Duration(seconds: 6));
}

ConnectionViewModel _readConnVm(WidgetTester tester) {
  final ctx = tester.element(find.byType(Navigator).first);
  return Provider.of<ConnectionViewModel>(ctx, listen: false);
}

Future<InMemorySecureVaultService> _seedVaultWithProfiles({
  required NasServerProfile profileA,
  String? apiKeyA,
  NasServerProfile? profileB,
  String? passwordB,
}) async {
  final vault = InMemorySecureVaultService();
  await vault.saveProfile(profileA);
  if (apiKeyA != null) {
    await vault.saveApiKey(profileA.id, apiKeyA);
  }
  if (profileB != null) {
    await vault.saveProfile(profileB);
    if (passwordB != null) {
      await vault.savePassword(profileB.id, passwordB);
    }
  }
  return vault;
}

void main() {
  HttpOverrides? prevOverrides;

  setUpAll(() {
    prevOverrides = HttpOverrides.current;
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = prevOverrides;
  });

  group('Defect #1 [P1 ARCH-01/UX]: Desktop /settings responsive resize', () {
    testWidgets(
      'Desktop 1100x800 visiting /settings -> resize down to 390x844 produces 0 FlutterErrors and lands cleanly on /device',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = prevOnError);

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: InMemorySecureVaultService(),
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        await _pumpUntil(
          tester,
          () => find.byKey(const Key('welcome_branch_try_demo')).evaluate().isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('desktop_nav_item_5')).evaluate().isNotEmpty,
        );

        // Navigate to Desktop /settings (Branch 5) so DesktopSettingsPage mounts.
        await tester.tap(find.byKey(const Key('desktop_nav_item_5')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('settings_workspace_mode_tile'))
                  .evaluate()
                  .isNotEmpty &&
              find
                  .byKey(const Key('settings_refresh_preset_tile'))
                  .evaluate()
                  .isNotEmpty,
        );

        // Shrink window below 900dp breakpoint (keeps Branch 5 offstage at 390px).
        tester.view.physicalSize = const Size(390, 844);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('mobile_server_switcher_btn'))
                  .evaluate()
                  .isNotEmpty &&
              find
                  .byKey(const Key('mobile_disconnect_btn'))
                  .evaluate()
                  .isNotEmpty,
        );
        await _pumpFrames(tester);

        // Active route must land cleanly on /device with 0 FlutterErrors.
        final ctx =
            tester.element(find.byKey(const Key('mobile_server_switcher_btn')));
        final router = GoRouter.of(ctx);
        expect(resolveCurrentRouterUri(router).path, equals('/device'));
        expect(errors, isEmpty, reason: 'Unexpected FlutterErrors: $errors');

        // Also test 2.0x text scaling while resizing back to /settings and down.
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.physicalSize = const Size(1100, 800);
        await _pumpFrames(tester, count: 8);
        tester.view.physicalSize = const Size(390, 844);
        await _pumpFrames(tester, count: 8);
        expect(errors, isEmpty, reason: 'Unexpected 2.0x FlutterErrors: $errors');

        await _teardownApp(tester);
      },
    );
  });

  group('Defect #2 [P1 ARCH-07/SEC]: Server switch to 2FA target', () {
    testWidgets(
      'Connected A -> ServerSwitcherSheet -> 2FA B: valid OTP connects cleanly with single dialog and clears retry credentials',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final serverA = createStrictDemoServer(hostname: 'server-a').server;
        final serverB = createStrictDemoServer(
          hostname: 'server-b',
          requireTwoFactor: true,
          validOtpCode: '246810',
        ).server;
        await tester.runAsync(() async {
          await serverA.start();
          await serverB.start();
        });
        addTearDown(() => tester.runAsync(() async {
              await serverA.stop();
              await serverB.stop();
            }));

        final profileA = NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
          credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          lastConnectedAt: DateTime.now(),
        );
        final profileB = NasServerProfile(
          id: 'srv-b',
          name: 'Server B 2FA',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: false,
          username: serverB.validUsername,
          credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
        );
        final vault = await tester.runAsync(
          () => _seedVaultWithProfiles(
            profileA: profileA,
            apiKeyA: '1-demo-pooldeck-key',
            profileB: profileB,
            passwordB: serverB.validPassword,
          ),
        );

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault!,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        await _pumpUntil(
          tester,
          () => find.text('Server A').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('Server A').first);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('desktop_server_switcher_btn'))
                  .evaluate()
                  .isNotEmpty &&
              _readConnVm(tester).isConnected,
        );
        expect(_readConnVm(tester).activeProfile?.id, equals('srv-a'));

        // Open ServerSwitcherSheet and tap 2FA Server B.
        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-b'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('server_switcher_item_srv-b')));

        // Strictly ONE TwoFactorOtpDialog appears even after GoRouter redirects to /onboarding.
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('otp_code_input')).evaluate().isNotEmpty,
        );
        expect(find.byType(TwoFactorOtpDialog), findsOneWidget);

        // Submit valid OTP -> MUST connect cleanly to srv-b!
        await tester.enterText(find.byKey(const Key('otp_code_input')), '246810');
        await tester.tap(find.byKey(const Key('otp_submit_btn')));
        await _pumpUntil(
          tester,
          () => _readConnVm(tester).isConnected &&
              _readConnVm(tester).activeProfile?.id == 'srv-b',
        );

        final conn = _readConnVm(tester);
        expect(conn.isConnected, isTrue);
        expect(conn.activeProfile?.id, equals('srv-b'));
        expect(conn.pendingTwoFactorChallenge, isFalse);
        expect(conn.hasRetainedRetryCredentials, isFalse);
        expect(find.byType(TwoFactorOtpDialog), findsNothing);

        await _teardownApp(tester);
      },
    );

    testWidgets(
      'Connected A -> ServerSwitcherSheet -> 2FA B: wrong OTP shows error & re-prompts cleanly, then valid OTP succeeds; canceling wipes retry credentials',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final serverA = createStrictDemoServer(hostname: 'server-a').server;
        final serverB = createStrictDemoServer(
          hostname: 'server-b',
          requireTwoFactor: true,
          validOtpCode: '654321',
        ).server;
        await tester.runAsync(() async {
          await serverA.start();
          await serverB.start();
        });
        addTearDown(() => tester.runAsync(() async {
              await serverA.stop();
              await serverB.stop();
            }));

        final profileA = NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
          credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          lastConnectedAt: DateTime.now(),
        );
        final profileB = NasServerProfile(
          id: 'srv-b',
          name: 'Server B 2FA',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: false,
          username: serverB.validUsername,
          credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
        );
        final vault = await tester.runAsync(
          () => _seedVaultWithProfiles(
            profileA: profileA,
            apiKeyA: '1-demo-pooldeck-key',
            profileB: profileB,
            passwordB: serverB.validPassword,
          ),
        );

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault!,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        // 1. Connect A -> switch to 2FA B -> submit WRONG OTP -> error & clean re-prompt -> valid OTP connects!
        await _pumpUntil(
          tester,
          () => find.text('Server A').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('Server A').first);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('desktop_server_switcher_btn'))
                  .evaluate()
                  .isNotEmpty &&
              _readConnVm(tester).isConnected,
        );

        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-b'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('server_switcher_item_srv-b')));
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('otp_code_input')).evaluate().isNotEmpty,
        );

        // Enter WRONG OTP -> must re-prompt cleanly with visible error text!
        await tester.enterText(find.byKey(const Key('otp_code_input')), '000000');
        await tester.tap(find.byKey(const Key('otp_submit_btn')));
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('otp_error_text')).evaluate().isNotEmpty,
        );
        expect(find.byType(TwoFactorOtpDialog), findsOneWidget);
        expect(find.byKey(const Key('otp_error_text')), findsOneWidget);

        // Now enter VALID OTP -> connects cleanly!
        await tester.enterText(find.byKey(const Key('otp_code_input')), '654321');
        await tester.tap(find.byKey(const Key('otp_submit_btn')));
        await _pumpUntil(
          tester,
          () => _readConnVm(tester).isConnected &&
              _readConnVm(tester).activeProfile?.id == 'srv-b',
        );
        expect(_readConnVm(tester).activeProfile?.id, equals('srv-b'));

        // 2. Switch back to A, then switch to 2FA B and tap Cancel -> MUST clear pending challenge & retry creds!
        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-a'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('server_switcher_item_srv-a')));
        await _pumpUntil(
          tester,
          () => _readConnVm(tester).activeProfile?.id == 'srv-a',
        );

        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-b'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('server_switcher_item_srv-b')));
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('otp_code_input')).evaluate().isNotEmpty,
        );
        expect(find.byType(TwoFactorOtpDialog), findsOneWidget);

        await tester.tap(find.text(AppLocalizationsEn().tofuCancel));
        await _pumpFrames(tester, count: 8);

        // STAG-02: Canceling Server B's 2FA dialog immediately closes the
        // staging socket, wipes pending retry credentials, and preserves
        // healthy Server A live and connected.
        final conn = _readConnVm(tester);
        expect(conn.isConnected, isTrue);
        expect(conn.hasActiveSession, isTrue);
        expect(conn.activeProfile?.id, equals('srv-a'));
        expect(serverB.activeClientCount, equals(0));
        expect(conn.pendingTwoFactorChallenge, isFalse);
        expect(conn.hasRetainedRetryCredentials, isFalse);
        expect(find.byType(TwoFactorOtpDialog), findsNothing);

        await _teardownApp(tester);
      },
    );

    testWidgets(
      'Mobile 390x844 connected A -> ServerSwitcherSheet -> 2FA B completes cleanly via single dialog',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final serverA = createStrictDemoServer(hostname: 'server-a').server;
        final serverB = createStrictDemoServer(
          hostname: 'server-b',
          requireTwoFactor: true,
          validOtpCode: '135790',
        ).server;
        await tester.runAsync(() async {
          await serverA.start();
          await serverB.start();
        });
        addTearDown(() => tester.runAsync(() async {
              await serverA.stop();
              await serverB.stop();
            }));

        final profileA = NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
          credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          lastConnectedAt: DateTime.now(),
        );
        final profileB = NasServerProfile(
          id: 'srv-b',
          name: 'Server B 2FA',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: false,
          username: serverB.validUsername,
          credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
        );
        final vault = await tester.runAsync(
          () => _seedVaultWithProfiles(
            profileA: profileA,
            apiKeyA: '1-demo-pooldeck-key',
            profileB: profileB,
            passwordB: serverB.validPassword,
          ),
        );

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault!,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        await _pumpUntil(
          tester,
          () => find.text('Server A').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('Server A').first);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('mobile_server_switcher_btn'))
                  .evaluate()
                  .isNotEmpty &&
              _readConnVm(tester).isConnected,
        );

        await tester.tap(find.byKey(const Key('mobile_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-b'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('server_switcher_item_srv-b')));

        await _pumpUntil(
          tester,
          () => find.byKey(const Key('otp_code_input')).evaluate().isNotEmpty,
        );
        expect(find.byType(TwoFactorOtpDialog), findsOneWidget);

        await tester.enterText(find.byKey(const Key('otp_code_input')), '135790');
        await tester.tap(find.byKey(const Key('otp_submit_btn')));
        await _pumpUntil(
          tester,
          () => _readConnVm(tester).isConnected &&
              _readConnVm(tester).activeProfile?.id == 'srv-b',
        );

        expect(_readConnVm(tester).activeProfile?.id, equals('srv-b'));
        expect(_readConnVm(tester).pendingTwoFactorChallenge, isFalse);
        expect(_readConnVm(tester).hasRetainedRetryCredentials, isFalse);

        await _teardownApp(tester);
      },
    );
  });

  group('Defect #3 [P1 ARCH-07/SEC/UX]: Single TOFU modal ownership & QuickPasswordReconnectDialog', () {
    testWidgets(
      '(i) Connected A -> Switcher "+ Add Server" -> untrusted TLS B stacks strictly ONE TofuTrustDialog',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final certB = await tester.runAsync(SelfSignedTestCert.generate);
        addTearDown(() => tester.runAsync(certB!.dispose));

        final serverA = createStrictDemoServer(hostname: 'server-a').server;
        final serverB = createStrictDemoServer(
          hostname: 'server-b-tls',
          securityContext: certB!.securityContext,
        ).server;
        await tester.runAsync(() async {
          await serverA.start();
          await serverB.start();
        });
        addTearDown(() => tester.runAsync(() async {
              await serverA.stop();
              await serverB.stop();
            }));

        final profileA = NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
          credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          lastConnectedAt: DateTime.now(),
        );
        final vault = await tester.runAsync(
          () => _seedVaultWithProfiles(
            profileA: profileA,
            apiKeyA: '1-demo-pooldeck-key',
          ),
        );

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault!,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        await _pumpUntil(
          tester,
          () => find.text('Server A').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('Server A').first);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('desktop_server_switcher_btn'))
                  .evaluate()
                  .isNotEmpty &&
              _readConnVm(tester).isConnected,
        );

        // Open Switcher -> "+ Add Server" -> submit untrusted self-signed Server B.
        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_add_btn'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('server_switcher_add_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('connection_host_field'))
                  .evaluate()
                  .isNotEmpty,
        );

        await tester.enterText(
          find.byKey(const Key('connection_host_field')),
          '127.0.0.1:${serverB.port}',
        );
        await tester.enterText(
          find.byKey(const Key('mobile_password_field')),
          serverB.validPassword,
        );
        await _pumpFrames(tester, count: 3);

        final submitBtn = find.byKey(const Key('connection_submit_btn'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);

        await _pumpUntil(
          tester,
          () => find.byType(TofuTrustDialog).evaluate().isNotEmpty,
        );
        await _pumpFrames(tester, count: 6);

        // Strictly ONE TofuTrustDialog (never 2 stacked dialogs!).
        expect(find.byType(TofuTrustDialog), findsOneWidget);

        // Tap Trust & Connect -> switches cleanly to Server B and closes sheet!
        await tester.tap(find.text(AppLocalizationsEn().tofuTrustAndContinue));
        await _pumpUntil(
          tester,
          () =>
              _readConnVm(tester).isConnected &&
              _readConnVm(tester).activeProfile?.lanPort == serverB.port &&
              find
                  .byKey(const Key('connection_form_sheet_body'))
                  .evaluate()
                  .isEmpty,
        );

        expect(_readConnVm(tester).isConnected, isTrue);
        expect(_readConnVm(tester).activeProfile?.lanPort, equals(serverB.port));
        expect(find.byType(TofuTrustDialog), findsNothing);
        expect(
          find.byKey(const Key('connection_form_sheet_body')),
          findsNothing,
        );

        await _teardownApp(tester);
      },
    );

    testWidgets(
      '(ii) Connected A -> Switcher session-only untrusted TLS B (QuickPasswordReconnectDialog) -> Trust connects to B and auto-closes dialog with zero error',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final certB = await tester.runAsync(SelfSignedTestCert.generate);
        addTearDown(() => tester.runAsync(certB!.dispose));

        final serverA = createStrictDemoServer(hostname: 'server-a').server;
        final serverB = createStrictDemoServer(
          hostname: 'server-b-sess',
          securityContext: certB!.securityContext,
        ).server;
        await tester.runAsync(() async {
          await serverA.start();
          await serverB.start();
        });
        addTearDown(() => tester.runAsync(() async {
              await serverA.stop();
              await serverB.stop();
            }));

        final profileA = NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
          credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          lastConnectedAt: DateTime.now(),
        );
        final profileBSess = NasServerProfile(
          id: 'srv-b-sess',
          name: 'Server B Session',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: true,
          username: serverB.validUsername,
          credentialMode: CredentialPersistenceMode.sessionOnly,
        );
        final vault = await tester.runAsync(
          () => _seedVaultWithProfiles(
            profileA: profileA,
            apiKeyA: '1-demo-pooldeck-key',
            profileB: profileBSess,
          ),
        );

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault!,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        await _pumpUntil(
          tester,
          () => find.text('Server A').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('Server A').first);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('desktop_server_switcher_btn'))
                  .evaluate()
                  .isNotEmpty &&
              _readConnVm(tester).isConnected,
        );

        // Open Switcher -> tap session-only Server B -> opens QuickPasswordReconnectDialog.
        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-b-sess'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(
          find.byKey(const Key('server_switcher_item_srv-b-sess')),
        );
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('quick_password_reconnect_dialog'))
                  .evaluate()
                  .isNotEmpty,
        );

        await tester.enterText(
          find.byKey(const Key('quick_reconnect_password_input')),
          serverB.validPassword,
        );
        await tester.tap(find.text(AppLocalizationsEn().connConnect));

        await _pumpUntil(
          tester,
          () => find.byType(TofuTrustDialog).evaluate().isNotEmpty,
        );
        await _pumpFrames(tester, count: 6);

        // Strictly ONE TofuTrustDialog and NO false "Connection failed" error!
        expect(find.byType(TofuTrustDialog), findsOneWidget);
        expect(find.text('Connection failed'), findsNothing);

        // Tap Trust & Connect -> connects to srv-b-sess AND auto-closes QuickPasswordReconnectDialog!
        await tester.tap(find.text(AppLocalizationsEn().tofuTrustAndContinue));
        await _pumpUntil(
          tester,
          () =>
              _readConnVm(tester).isConnected &&
              _readConnVm(tester).activeProfile?.id == 'srv-b-sess' &&
              find
                  .byKey(const Key('quick_password_reconnect_dialog'))
                  .evaluate()
                  .isEmpty,
        );

        expect(_readConnVm(tester).isConnected, isTrue);
        expect(_readConnVm(tester).activeProfile?.id, equals('srv-b-sess'));
        expect(
          find.byKey(const Key('quick_password_reconnect_dialog')),
          findsNothing,
        );
        expect(find.byType(TofuTrustDialog), findsNothing);
        expect(find.text('Connection failed'), findsNothing);

        await _teardownApp(tester);
      },
    );

    testWidgets(
      '(iii) QuickPasswordReconnectDialog in ZH never shows hardcoded English "Connection failed"',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final serverA = createStrictDemoServer(hostname: 'server-a').server;
        final serverB = createStrictDemoServer(hostname: 'server-b').server;
        await tester.runAsync(() async {
          await serverA.start();
          await serverB.start();
        });
        addTearDown(() => tester.runAsync(() async {
              await serverA.stop();
              await serverB.stop();
            }));

        final profileA = NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
          credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          lastConnectedAt: DateTime.now(),
        );
        final profileBSess = NasServerProfile(
          id: 'srv-b-sess',
          name: 'Server B Session',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: false,
          username: serverB.validUsername,
          credentialMode: CredentialPersistenceMode.sessionOnly,
        );
        final vault = await tester.runAsync(
          () => _seedVaultWithProfiles(
            profileA: profileA,
            apiKeyA: '1-demo-pooldeck-key',
            profileB: profileBSess,
          ),
        );

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault!,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('zh'),
          ),
        );

        await _pumpUntil(
          tester,
          () => find.text('Server A').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('Server A').first);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('desktop_server_switcher_btn'))
                  .evaluate()
                  .isNotEmpty &&
              _readConnVm(tester).isConnected,
        );

        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-b-sess'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(
          find.byKey(const Key('server_switcher_item_srv-b-sess')),
        );
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('quick_password_reconnect_dialog'))
                  .evaluate()
                  .isNotEmpty,
        );

        await tester.enterText(
          find.byKey(const Key('quick_reconnect_password_input')),
          'wrong-password',
        );
        await tester.tap(find.text(AppLocalizationsZh().connConnect));
        await _pumpUntil(
          tester,
          () => _readConnVm(tester).errorMessage != null,
        );
        await _pumpFrames(tester);

        expect(find.text('Connection failed'), findsNothing);
        expect(find.textContaining('Invalid administrator'), findsNothing);

        await _teardownApp(tester);
      },
    );

    testWidgets(
      '(iv) Connected A -> QuickPasswordReconnectDialog -> untrusted TLS + 2FA B handles sequential TOFU -> 2FA cleanly and wipes _retryPassword on cancel',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final certB = await tester.runAsync(SelfSignedTestCert.generate);
        addTearDown(() => tester.runAsync(certB!.dispose));

        final serverA = createStrictDemoServer(hostname: 'server-a').server;
        final serverB = createStrictDemoServer(
          hostname: 'server-b-tls-2fa',
          securityContext: certB!.securityContext,
          requireTwoFactor: true,
          validOtpCode: '975310',
        ).server;
        await tester.runAsync(() async {
          await serverA.start();
          await serverB.start();
        });
        addTearDown(() => tester.runAsync(() async {
              await serverA.stop();
              await serverB.stop();
            }));

        final profileA = NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: serverA.port,
          useTls: false,
          username: serverA.validUsername,
          credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
          lastConnectedAt: DateTime.now(),
        );
        final profileBSess = NasServerProfile(
          id: 'srv-b-tls-2fa',
          name: 'Server B TLS 2FA',
          lanHost: '127.0.0.1',
          lanPort: serverB.port,
          useTls: true,
          username: serverB.validUsername,
          credentialMode: CredentialPersistenceMode.sessionOnly,
        );
        final vault = await tester.runAsync(
          () => _seedVaultWithProfiles(
            profileA: profileA,
            apiKeyA: '1-demo-pooldeck-key',
            profileB: profileBSess,
          ),
        );

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault!,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        await _pumpUntil(
          tester,
          () => find.text('Server A').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('Server A').first);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('desktop_server_switcher_btn'))
                  .evaluate()
                  .isNotEmpty &&
              _readConnVm(tester).isConnected,
        );

        // Open Switcher -> tap session-only TLS+2FA Server B -> enter password -> Connect.
        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-b-tls-2fa'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(
          find.byKey(const Key('server_switcher_item_srv-b-tls-2fa')),
        );
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('quick_password_reconnect_dialog'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.enterText(
          find.byKey(const Key('quick_reconnect_password_input')),
          serverB.validPassword,
        );
        await tester.tap(find.text(AppLocalizationsEn().connConnect));

        // Step 1: Strictly ONE TofuTrustDialog -> tap Trust & Connect.
        await _pumpUntil(
          tester,
          () => find.byType(TofuTrustDialog).evaluate().isNotEmpty,
        );
        expect(find.byType(TofuTrustDialog), findsOneWidget);
        await tester.tap(find.text(AppLocalizationsEn().tofuTrustAndContinue));

        // Step 2: Transitions seamlessly to strictly ONE TwoFactorOtpDialog!
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('otp_code_input')).evaluate().isNotEmpty,
        );
        expect(find.byType(TwoFactorOtpDialog), findsOneWidget);
        expect(_readConnVm(tester).hasRetainedRetryCredentials, isTrue);

        // Submit valid OTP -> connects to srv-b-tls-2fa & wipes retry creds!
        await tester.enterText(find.byKey(const Key('otp_code_input')), '975310');
        await tester.tap(find.byKey(const Key('otp_submit_btn')));
        await _pumpUntil(
          tester,
          () =>
              _readConnVm(tester).isConnected &&
              _readConnVm(tester).activeProfile?.id == 'srv-b-tls-2fa',
        );
        expect(_readConnVm(tester).isConnected, isTrue);
        expect(_readConnVm(tester).activeProfile?.id, equals('srv-b-tls-2fa'));
        expect(_readConnVm(tester).pendingTwoFactorChallenge, isFalse);
        expect(_readConnVm(tester).hasRetainedRetryCredentials, isFalse);
        expect(
          find.byKey(const Key('quick_password_reconnect_dialog')),
          findsNothing,
        );

        // Switch back to A, then attempt session-only B again and Cancel 2FA ->
        // verifies _retryPassword is wiped immediately from RAM!
        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-a'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('server_switcher_item_srv-a')));
        await _pumpUntil(
          tester,
          () => _readConnVm(tester).activeProfile?.id == 'srv-a',
        );

        await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('server_switcher_item_srv-b-tls-2fa'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.tap(
          find.byKey(const Key('server_switcher_item_srv-b-tls-2fa')),
        );
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('quick_password_reconnect_dialog'))
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.enterText(
          find.byKey(const Key('quick_reconnect_password_input')),
          serverB.validPassword,
        );
        await tester.tap(find.text(AppLocalizationsEn().connConnect));
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('otp_code_input')).evaluate().isNotEmpty,
        );
        expect(find.byType(TwoFactorOtpDialog), findsOneWidget);
        expect(_readConnVm(tester).hasRetainedRetryCredentials, isTrue);

        await tester.tap(
          find.descendant(
            of: find.byType(TwoFactorOtpDialog),
            matching: find.text(AppLocalizationsEn().tofuCancel),
          ),
        );
        await _pumpFrames(tester, count: 8);
        expect(_readConnVm(tester).isConnected, isTrue);
        expect(_readConnVm(tester).activeProfile?.id, equals('srv-a'));
        expect(_readConnVm(tester).pendingTwoFactorChallenge, isFalse);
        expect(_readConnVm(tester).hasRetainedRetryCredentials, isFalse);
        expect(find.byType(TwoFactorOtpDialog), findsNothing);

        await _teardownApp(tester);
      },
    );
  });
}
