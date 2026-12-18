import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/connection/connection_form_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/mobile/mobile_secondary_pages.dart';
import 'package:pooldeck/ui/mobile/mobile_shell.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _NoOpDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 2),
  }) =>
      const Stream.empty();
}

Widget _wrapApp({
  required Widget child,
  DashboardViewModel? dashVm,
  ConnectionViewModel? connVm,
  AppPreferencesViewModel? prefsVm,
  bool disableAnimations = false,
}) {
  final providers = <SingleChildWidget>[
    if (dashVm != null)
      ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
    if (connVm != null)
      ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
    if (prefsVm != null)
      ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
  ];

  Widget app = MaterialApp(
    locale: const Locale('zh'),
    theme: PoolDeckTheme.light(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
  if (disableAnimations) {
    app = MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: app,
    );
  }
  if (providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('v0.7.0 Phase 1 — Unified PoolDeckCollapsibleCard & Row', () {
    testWidgets(
      'PoolDeckCollapsibleCard & PoolDeckCollapsibleRow expand/collapse, support controlled mode, and respect disableAnimations',
      (tester) async {
        bool controlledExpanded = false;
        bool? lastCardState;
        bool? lastRowState;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return _wrapApp(
                disableAnimations: true,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    PoolDeckCollapsibleCard(
                      headerKey: const Key('test_card_uncontrolled'),
                      title: '存储池托架',
                      summaryText: '4 块盘 · 最高 38°C · 0 错误',
                      initiallyExpanded: false,
                      onExpansionChanged: (v) => lastCardState = v,
                      child: const Text('展开后的硬盘托架明细'),
                    ),
                    const SizedBox(height: 12),
                    PoolDeckCollapsibleCard(
                      headerKey: const Key('test_card_controlled'),
                      title: '受控分组',
                      summaryText: '由顶部全部展开按钮控制',
                      expanded: controlledExpanded,
                      onExpansionChanged: (v) =>
                          setState(() => controlledExpanded = v),
                      child: PoolDeckCollapsibleRow(
                        rowKey: const Key('test_row_item'),
                        title: 'WebUI TLS 证书',
                        icon: Icons.verified_user_outlined,
                        accentColor: const Color(0xFF2E7D32),
                        summaryHint: '剩余 180 天',
                        statusLabel: '已达标',
                        onExpansionChanged: (v) => lastRowState = v,
                        expandedBody: const Text('证书完整链校验正常'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        // Collapsed by default: summary is visible, expanded content is omitted cleanly under disableAnimations=true (zero RenderAnimatedSize crash!)
        expect(find.text('4 块盘 · 最高 38°C · 0 错误'), findsOneWidget);
        expect(find.text('展开后的硬盘托架明细'), findsNothing);
        expect(find.byType(AnimatedCrossFade), findsNothing);

        // Tap uncontrolled card -> expands immediately with 0 framework errors
        await tester.tap(find.byKey(const Key('test_card_uncontrolled')));
        await tester.pump();
        expect(lastCardState, isTrue);
        expect(find.text('展开后的硬盘托架明细'), findsOneWidget);

        // Tap controlled card -> expands and reveals single-line row
        await tester.tap(find.byKey(const Key('test_card_controlled')));
        await tester.pump();
        expect(controlledExpanded, isTrue);
        expect(find.text('证书完整链校验正常'), findsNothing);

        // Tap single-line row -> expands detail body
        await tester.tap(find.byKey(const Key('test_row_item')));
        await tester.pump();
        expect(lastRowState, isTrue);
        expect(find.text('证书完整链校验正常'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('v0.7.0 Phase 2 — Decoupled Auth, Access Mode & Keychain Persistence',
      () {
    test(
      '3-way password persistence (Keychain password w/ zero NAS writes, Device API Key, Session-Only) & volatile API key reconnect',
      () async {
        final server = EmbeddedDemoTrueNasServer();
        await server.start();
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _NoOpDiscoveryService(),
        );
        addTearDown(() async {
          connVm.dispose();
          await repo.disconnect();
          await rpc.dispose();
          await server.stop();
        });

        // 1. Read-Only + savePasswordInKeychain -> ZERO api_key.create writes, password saved in keychain, survives disconnect & cold restart!
        final roProfile = NasServerProfile(
          id: 'srv-ro-keychain',
          name: 'RO Keychain NAS',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          username: 'truenas_admin',
          defaultReadOnly: true,
        );
        final okRo = await connVm.connectServer(
          profile: roProfile,
          username: 'truenas_admin',
          password: 'demo-password',
          readOnlyMode: true,
          credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
        );
        expect(okRo, isTrue);
        expect(repo.isReadOnlySession, isTrue);
        expect(repo.activeSessionApiKey, isNull);
        expect(await vault.getApiKey(roProfile.id), isNull);
        expect(await vault.getSavedPassword(roProfile.id), 'demo-password');
        expect(connVm.hasSavedPassword(roProfile.id), isTrue);
        expect(connVm.hasStoredCredential(roProfile.id), isTrue);

        // Disconnect (clears volatile RAM), then 1-tap reconnect via saved Keychain password!
        await connVm.disconnect();
        final okReconnect = await connVm.switchToSavedProfile(roProfile);
        expect(okReconnect, isTrue);
        expect(repo.activeSessionApiKey, isNull);
        expect(await vault.getApiKey(roProfile.id), isNull);

        // 2. Full Admin + issueDeviceApiKey -> mints device key, deletes any saved password!
        final adminProfile = NasServerProfile(
          id: 'srv-admin-key',
          name: 'Admin Device Key NAS',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          username: 'truenas_admin',
          defaultReadOnly: false,
        );
        final okAdmin = await connVm.connectServer(
          profile: adminProfile,
          username: 'truenas_admin',
          password: 'demo-password',
          readOnlyMode: false,
          credentialMode: CredentialPersistenceMode.issueDeviceApiKey,
        );
        expect(okAdmin, isTrue);
        expect(repo.activeSessionApiKey, isNotNull);
        expect(await vault.getApiKey(adminProfile.id), isNotNull);
        expect(await vault.getSavedPassword(adminProfile.id), isNull);

        // 3. Switch smoothly back to roProfile using switchToSavedProfile (via keychain password)
        final switched = await connVm.switchToSavedProfile(roProfile);
        expect(switched, isTrue);
        expect(connVm.activeProfile?.id, roProfile.id);

        // 4. API Key + sessionOnly (rememberApiKey=false) -> nothing persisted to vault, volatile RAM reconnect works, wiped on disconnect
        final volatileKeyProfile = NasServerProfile(
          id: 'srv-volatile-key',
          name: 'Volatile Key NAS',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          defaultReadOnly: true,
        );
        final okVolatile = await connVm.connectServer(
          profile: volatileKeyProfile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: true,
          credentialMode: CredentialPersistenceMode.sessionOnly,
        );
        expect(okVolatile, isTrue);
        expect(await vault.getApiKey(volatileKeyProfile.id), isNull);
        expect(await vault.getSavedPassword(volatileKeyProfile.id), isNull);
        expect(connVm.hasStoredCredential(volatileKeyProfile.id), isFalse);
        expect(connVm.hasVolatileApiKeySession, isTrue);

        await connVm.disconnect();
        expect(connVm.hasVolatileApiKeySession, isFalse);

        // Deleting profile clears both API key & password
        await connVm.deleteSavedProfile(roProfile.id);
        expect(await vault.getSavedPassword(roProfile.id), isNull);
      },
    );

    testWidgets(
      'Volatile OS Keychain disables password/API-key persistence options in ConnectionFormBody',
      (tester) async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService()
          ..simulateVolatileFallback = true;
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _NoOpDiscoveryService(),
        );
        final dashVm = DashboardViewModel(sessionRepository: repo);
        addTearDown(() async {
          connVm.dispose();
          await rpc.dispose();
        });

        await tester.pumpWidget(
          _wrapApp(
            connVm: connVm,
            dashVm: dashVm,
            child: const SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: ConnectionFormBody(
                initialReadOnlyMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Both persistent modes must be disabled under volatile fallback
        bool isModeEnabled(Key key) {
          final w = tester.widget(find.byKey(key));
          if (w is ChoiceChip) return w.onSelected != null;
          if (w is InkWell) return w.onTap != null;
          fail('Unexpected credential mode widget type: ${w.runtimeType}');
        }

        expect(isModeEnabled(const Key('cred_mode_issueDeviceApiKey')), isFalse);
        expect(
          isModeEnabled(const Key('cred_mode_savePasswordInKeychain')),
          isFalse,
        );
        expect(isModeEnabled(const Key('cred_mode_sessionOnly')), isTrue);

        // Switch to API Key tab -> remember switch is disabled & false
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('connection_auth_method_toggle')),
            matching: find.textContaining('API'),
          ),
        );
        await tester.pumpAndSettle();
        final rememberSwitch = tester.widget<SwitchListTile>(
          find.byKey(const Key('api_key_remember_switch')),
        );
        expect(rememberSwitch.value, isFalse);
        expect(rememberSwitch.onChanged, isNull);
      },
    );
  });

  group('v0.7.0 Phase 3 — Mobile 390x844 Server Switcher & Compact Onboarding',
      () {
    testWidgets(
      '390x844 Mobile: compact onboarding + ConnectionFormSheet + MobileShell ServerSwitcherSheet + QuickPasswordReconnectDialog + Disconnect with 0 overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        const sessionProfile = NasServerProfile(
          id: 'srv-session-only',
          name: 'Office RO NAS',
          lanHost: '127.0.0.1',
          lanPort: 8443,
          useTls: true,
          username: 'auditor',
          defaultReadOnly: true,
          credentialMode: CredentialPersistenceMode.sessionOnly,
        );
        await vault.saveProfile(sessionProfile);

        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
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
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _NoOpDiscoveryService(),
        );
        addTearDown(() async {
          await tester.runAsync(() async {
            await connVm.disconnect();
            connVm.dispose();
            await rpc.dispose();
          });
        });

        final router = GoRouter(
          initialLocation: '/onboarding',
          routes: [
            GoRoute(
              path: '/onboarding',
              builder: (_, _) => const MobileOnboardingPage(),
            ),
            StatefulShellRoute.indexedStack(
              builder: (_, _, navShell) =>
                  MobileShell(navigationShell: navShell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/overview',
                      builder: (_, _) =>
                          const Center(child: Text('Overview Body')),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/spaces',
                      builder: (_, _) =>
                          const Center(child: Text('Spaces Body')),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/apps',
                      builder: (_, _) =>
                          const Center(child: Text('Apps Body')),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/alerts',
                      builder: (_, _) =>
                          const Center(child: Text('Alerts Body')),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: prefsVm),
              ChangeNotifierProvider.value(value: connVm),
              ChangeNotifierProvider.value(value: dashVm),
            ],
            child: MaterialApp.router(
              locale: const Locale('zh'),
              theme: PoolDeckTheme.light(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Compact 1-screen onboarding shows saved server, primary New Connection button, and compact Demo chip
        expect(find.byKey(const Key('mobile_new_connection_btn')), findsOneWidget);
        expect(find.text('Office RO NAS'), findsOneWidget);
        expect(find.textContaining('每次输密'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tap New Connection -> opens ConnectionFormSheet cleanly with 0 overflow
        await tester.tap(find.byKey(const Key('mobile_new_connection_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('connection_form_sheet_body')), findsOneWidget);
        expect(find.byKey(const Key('cred_mode_savePasswordInKeychain')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();

        // Connect Demo so MobileShell mounts with active server
        await tester.runAsync(() async {
          await connVm.connectDemoSandbox();
          await dashVm.refresh();
        });
        router.go('/overview');
        await tester.pumpAndSettle();

        // Tap top-bar server switcher -> opens ServerSwitcherSheet
        expect(find.byKey(const Key('mobile_server_switcher_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('mobile_server_switcher_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('server_switcher_sheet')), findsOneWidget);
        expect(
          find.byKey(const Key('server_switcher_item_srv-session-only')),
          findsOneWidget,
        );

        // Tap session-only server -> opens QuickPasswordReconnectDialog in-place without leaving screen
        await tester.tap(
          find.byKey(const Key('server_switcher_item_srv-session-only')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('quick_password_reconnect_dialog')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('quick_reconnect_password_input')),
          findsOneWidget,
        );
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();

        // Re-open switcher and tap Disconnect -> returns cleanly to /onboarding
        await tester.tap(find.byKey(const Key('mobile_server_switcher_btn')));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          // Allow socket close inside disconnect to settle cleanly
        });
        await tester.tap(find.byKey(const Key('server_switcher_disconnect_btn')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        // Drain dart:io WebSocket close-handshake 5s timeout timer inside FakeAsync
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('mobile_new_connection_btn')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('v0.7.0 Phase 4 — Nested Collapsible Dataset Tree & System Group', () {
    testWidgets(
      'All-Datasets Tree folds nested parent/child cards by default, isolates ix-apps into system group, and supports Expand All on Mobile & Desktop',
      (tester) async {
        final server = EmbeddedDemoTrueNasServer(appsPoolConfigured: true);
        await tester.runAsync(() => server.start());
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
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
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        await tester.runAsync(() async {
          await repo.connect(
            profile: NasServerProfile(
              id: 'v070-tree',
              name: 'Tree Demo',
              lanHost: '127.0.0.1',
              lanPort: server.port,
              useTls: false,
              isDemo: true,
            ),
            apiKey: '1-demo-pooldeck-key',
          );
          await dashVm.refresh();
        });

        // Verify domain tree builder separates userRoots & systemRoots cleanly
        final tree = dashVm.snapshot!.datasetTree;
        expect(tree.userRoots, isNotEmpty);
        expect(
          tree.userRoots.any((n) => n.space.dataset.name == 'tank/photos'),
          isTrue,
        );
        final photosNode = tree.userRoots.firstWhere(
          (n) => n.space.dataset.name == 'tank/photos',
        );
        expect(photosNode.children, isNotEmpty);
        expect(
          photosNode.children
              .any((c) => c.space.dataset.name == 'tank/photos/2026-trips'),
          isTrue,
        );
        expect(
          tree.systemRoots.any((n) => n.space.dataset.name.contains('ix-apps')),
          isTrue,
        );

        // Mobile 390x844 All-Datasets Tree view
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapApp(
            dashVm: dashVm,
            prefsVm: prefsVm,
            child: const MobileSpacesPage(),
          ),
        );
        await tester.pumpAndSettle();

        // Switch from Shared-First to All-Datasets Tree
        await tester.tap(find.text('全部数据集'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('spaces_tree_expand_all_btn')), findsOneWidget);
        expect(
          find.byKey(const Key('dataset_tree_node_tank/photos')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('dataset_tree_system_group')), findsOneWidget);

        // Tap Expand All -> reveals nested child cards & ix-apps with 0 overflow
        await tester.tap(find.byKey(const Key('spaces_tree_expand_all_btn')));
        await tester.pumpAndSettle();
        expect(find.text('全部折叠'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('2026-trips'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('2026-trips'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Desktop 1280x720 All-Datasets Tree view
        tester.view.physicalSize = const Size(1280, 720);
        await tester.pumpWidget(
          _wrapApp(
            dashVm: dashVm,
            prefsVm: prefsVm,
            child: const DesktopSpacesPage(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('全部数据集'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('dataset_tree_node_tank/photos')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('dataset_tree_system_group')), findsOneWidget);
        await tester.tap(find.byKey(const Key('spaces_tree_expand_all_btn')));
        await tester.pumpAndSettle();
        // Allow any lazy mobile ACL hydration RPC on user non-SMB datasets to settle cleanly
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('v0.7.0 Phase 5 — De-Branded Vendor-Neutral Remote Access Flow', () {
    testWidgets(
      'RemoteAccessStatusStrip routes to equal Tailscale/ZeroTier peer cards & binds generic remote endpoint',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final server = EmbeddedDemoTrueNasServer(appsPoolConfigured: true);
        await tester.runAsync(() => server.start());
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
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
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        await tester.runAsync(() async {
          await repo.connect(
            profile: NasServerProfile(
              id: 'v070-remote',
              name: 'Remote Neutral NAS',
              lanHost: '127.0.0.1',
              lanPort: server.port,
              useTls: false,
              isDemo: true,
            ),
            apiKey: '1-demo-pooldeck-key',
          );
          await dashVm.refresh();
        });

        await tester.pumpWidget(
          _wrapApp(
            dashVm: dashVm,
            prefsVm: prefsVm,
            child: const AppCenterHub(isCompactMobile: false),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Curated Scenarios tab
        await tester.tap(find.byKey(const Key('app_center_tab_scenarios')));
        await tester.pumpAndSettle();

        // Vendor-neutral status strip present, NO branded Tailscale hero button
        expect(find.byKey(const Key('remote_access_status_strip')), findsOneWidget);
        expect(find.byKey(const Key('tailscale_hero_deploy_btn')), findsNothing);

        // Tap "选择组网方案" -> switches category to Remote Access showing Tailscale & ZeroTier as equals
        await tester.tap(find.byKey(const Key('remote_strip_pick_vpn_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Tailscale'), findsOneWidget);
        expect(find.text('ZeroTier'), findsOneWidget);

        // Tap "直接填远程地址" -> opens RemoteEndpointBindingSheet and saves custom host:port
        await tester.tap(find.byKey(const Key('remote_strip_bind_endpoint_btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('remote_endpoint_binding_sheet')),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const Key('remote_binding_host_input')),
          'nas.example.com:8443',
        );
        await tester.tap(find.byKey(const Key('remote_binding_save_btn')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('remote_endpoint_configured_chip')),
          findsOneWidget,
        );
        expect(find.textContaining('nas.example.com:8443'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('v0.7.0 Phase 6 — 4-Domain 18-Check Pro Security Audit & Custom Diff',
      () {
    test(
      'ConfigAuditUseCase evaluates 4 domains / 18 checks with concrete target details and diffs VMs, NICs, Cron, Init scripts & NFS',
      () {
        const useCase = ConfigAuditUseCase();
        final prev = ConfigAuditSnapshot(
          id: 'snap-1',
          serverId: 'srv-1',
          hostname: 'lab-nas',
          truenasVersion: 'TrueNAS-25.10.8',
          capturedAt: DateTime.utc(2026, 12, 1),
          poolSummaries: const {'tank': 'ONLINE (100 GiB / 1 TiB)'},
          spaceSummaries: const {'tank/media': 'mount=/mnt/tank/media'},
          userSummaries: const {'alice': 'uid=1001'},
          snapshotTaskSummaries: const {'tank/media': 'hourly'},
          appSummaries: const {
            'custom-proxy': 'RUNNING • img=caddy:2.9 • ports=443',
          },
          serviceSummaries: const {
            'cifs': 'RUNNING (autostart)',
            'ssh': 'RUNNING (autostart)',
          },
          vmSummaries: const {'ubuntu-lab': 'RUNNING • 4 vCPU • 8 GiB'},
          interfaceSummaries: const {'enp3s0': 'UP • 2500Mbps • 10.0.0.10/24'},
          cronJobSummaries: const {'Nightly Rsync': 'enabled • 0 3 * * *'},
          initScriptSummaries: const {'Boot Tune': 'POSTINIT • COMMAND • enabled'},
          nfsShareSummaries: const {'/mnt/tank/exports': 'enabled • hosts=10.0.0.0/24'},
        );
        final curr = ConfigAuditSnapshot(
          id: 'snap-2',
          serverId: 'srv-1',
          hostname: 'lab-nas',
          truenasVersion: 'TrueNAS-25.10.8',
          capturedAt: DateTime.utc(2026, 12, 10),
          poolSummaries: const {'tank': 'ONLINE (920 GiB / 1 TiB)'},
          spaceSummaries: const {'tank/media': 'mount=/mnt/tank/media'},
          userSummaries: const {'alice': 'uid=1001'},
          snapshotTaskSummaries: const {},
          appSummaries: const {
            'custom-proxy': 'CRASHED • img=caddy:latest • ports=80,443',
          },
          serviceSummaries: const {
            'cifs': 'RUNNING (autostart)',
            'ssh': 'RUNNING (autostart)',
          },
          vmSummaries: const {'ubuntu-lab': 'STOPPED • 8 vCPU • 16 GiB'},
          interfaceSummaries: const {'enp3s0': 'UP • 100Mbps • 10.0.0.10/24'},
          cronJobSummaries: const {
            'Nightly Rsync': 'enabled • 0 3 * * *',
            'Trim SSD': 'enabled • 0 4 * * 0',
          },
          initScriptSummaries: const {},
          nfsShareSummaries: const {'/mnt/tank/exports': 'enabled • hosts=ANY'},
          hasStripePool: true,
          hasSmbShares: true,
          scrubEnabledPoolCount: 0,
          twoFactorEnabled: false,
          sshPasswordAuthEnabled: true,
          sshRootLoginEnabled: true,
          upsConfigured: false,
          highUsagePools: const ['tank (92%)'],
          ioErrorPools: const ['tank (read=1 write=0 cksum=2)'],
          hotDisks: const ['sda (56°C)'],
          encryptedDatasetCount: 1,
          unprotectedSharedDatasets: const ['tank/media'],
          failedReplications: const ['offsite-rep (FAILED)'],
          failedCloudSyncs: const ['b2-sync (FAILED)'],
          guestOkShares: const ['PublicShare'],
          unrestrictedNfsShares: const ['/mnt/tank/exports'],
          activeCertName: 'truenas_default',
          activeCertDaysRemaining: 12,
          uiHttpsRedirect: false,
          enabledAlertServiceCount: 0,
          crashedAppNames: const ['custom-proxy'],
          latestTagApps: const ['custom-proxy'],
          errorVmNames: const ['ubuntu-lab'],
          downgradedInterfaces: const ['enp3s0 (100Mbps)'],
          updateAvailableVersion: '25.10.9',
        );

        // 1. All 4 domains & 18+ checks evaluated with rich target details
        final checks = useCase.evaluateBaselineChecklist(curr);
        expect(checks.length, greaterThanOrEqualTo(18));
        final domains = checks.map((c) => c.domain).toSet();
        expect(
          domains,
          containsAll(const {'storage', 'protection', 'security', 'runtime'}),
        );

        ConfigDiffItem findCheck(String targetKey) =>
            checks.firstWhere((c) => c.targetKey == targetKey);

        expect(
          findCheck('baseline:pool_capacity').details,
          contains('tank (92%)'),
        );
        expect(
          findCheck('baseline:disk_health').details,
          contains('sda (56°C)'),
        );
        expect(
          findCheck('baseline:timemachine').details,
          contains('tank/media'),
        );
        expect(
          findCheck('baseline:smb_guest').details,
          contains('PublicShare'),
        );
        expect(
          findCheck('baseline:cert_expiry').summaryValue,
          contains('12'),
        );
        expect(
          findCheck('baseline:ssh').changeType,
          ConfigDiffType.baselineWarning,
        );
        expect(
          findCheck('baseline:apps_runtime').details.join(' '),
          contains('custom-proxy'),
        );
        expect(
          findCheck('baseline:nic_speed').details,
          contains('enp3s0 (100Mbps)'),
        );

        // 2. Deep custom config Diff tracks VM, NIC, Cron, InitScript, NFS, App image/ports
        final diffs = useCase.diffSnapshots(
          previous: prev,
          current: curr,
        );
        final diffKeys = diffs.map((d) => d.targetKey).toSet();
        expect(diffKeys, contains('vm:ubuntu-lab'));
        expect(diffKeys, contains('iface:enp3s0'));
        expect(diffKeys, contains('cron:Trim SSD'));
        expect(diffKeys, contains('init:Boot Tune'));
        expect(diffKeys, contains('nfs:/mnt/tank/exports'));
        expect(diffKeys, contains('app:custom-proxy'));
      },
    );

    testWidgets(
      'ConfigVaultPage renders 4-domain L2 cards, single-line L3 rows, deep-audit details, and persists Ignore across VM reload',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tempDir = Directory.systemTemp.createTempSync('pooldeck_v070_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final server = EmbeddedDemoTrueNasServer(appsPoolConfigured: true);
        await tester.runAsync(() => server.start());
        final rpc = TrueNasRpcClient();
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
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        await tester.runAsync(() async {
          await repo.connect(
            profile: NasServerProfile(
              id: 'v070-audit-srv',
              name: 'Pro Audit NAS',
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

        expect(dashVm.deepAuditContext, isNotNull);
        expect(dashVm.deepAuditContext!.interfaces, isNotEmpty);
        expect(dashVm.deepAuditContext!.cronJobs, isNotEmpty);
        expect(dashVm.deepAuditContext!.initScripts, isNotEmpty);

        await tester.pumpWidget(
          _wrapApp(
            dashVm: dashVm,
            prefsVm: prefsVm,
            child: const ConfigVaultPage(),
          ),
        );
        await tester.pumpAndSettle();

        // Scroll down to Audit card & verify all 4 domain L2 cards exist
        await tester.scrollUntilVisible(
          find.byKey(const Key('audit_domain_storage')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const Key('audit_score_summary_chip')), findsOneWidget);
        expect(find.byKey(const Key('audit_domain_storage')), findsOneWidget);
        expect(find.byKey(const Key('audit_domain_protection')), findsOneWidget);
        expect(find.byKey(const Key('audit_domain_security')), findsOneWidget);
        expect(find.byKey(const Key('audit_domain_runtime')), findsOneWidget);

        // L2 rule: domain with warnings (protection -> baseline:ups) is already auto-expanded!
        // Verify collapse-all -> expand-all toggle works cleanly.
        expect(find.text('全部折叠'), findsOneWidget);
        await tester.tap(find.byKey(const Key('audit_expand_all_btn')));
        await tester.pumpAndSettle();
        expect(find.text('展开全部'), findsOneWidget);
        await tester.tap(find.byKey(const Key('audit_expand_all_btn')));
        await tester.pumpAndSettle();
        expect(find.text('全部折叠'), findsOneWidget);

        // Tap single-line row 'baseline:ups' -> expands details & Ignore button
        final upsRow = find.byKey(const Key('audit_row_baseline:ups'));
        await tester.ensureVisible(upsRow);
        await tester.pumpAndSettle();
        await tester.tap(upsRow);
        await tester.pumpAndSettle();

        final ignoreBtn =
            find.byKey(const Key('audit_ignore_btn_baseline:ups'));
        expect(ignoreBtn, findsOneWidget);
        await tester.ensureVisible(ignoreBtn);
        await tester.pumpAndSettle();
        await tester.tap(ignoreBtn);
        await tester.pumpAndSettle();

        // Ignored chip appears and persisted in SecureVaultService!
        expect(find.byKey(const Key('audit_show_ignored_chip')), findsOneWidget);
        expect(dashVm.ignoredAuditKeys, contains('baseline:ups'));

        // Simulate app restart with a fresh DashboardViewModel reading same UiPreferencesStore
        final reloadedDashVm = DashboardViewModel(
          sessionRepository: repo,
          prefsStore: prefsStore,
        );
        await tester.runAsync(() => reloadedDashVm.reloadConfigVault());
        expect(reloadedDashVm.ignoredAuditKeys, contains('baseline:ups'));
      },
    );
  });
}
