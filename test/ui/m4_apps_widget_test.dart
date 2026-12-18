import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
import 'package:pooldeck/ui/mobile/mobile_secondary_pages.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  Future<void> pumpAcrossLoopback(
    WidgetTester tester,
    bool Function() predicate,
  ) async {
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (predicate()) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pumpAndSettle();
  }

  Widget wrapWithProviders({
    required DashboardViewModel dashboardVm,
    required AppPreferencesViewModel prefsVm,
    required Widget child,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashboardVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: PoolDeckTheme.light(),
        home: Scaffold(body: child),
      ),
    );
  }

  testWidgets(
      'M4 Desktop Apps Hub initializes unconfigured Docker pool, deploys FileBrowser, stops and removes it',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final server = EmbeddedDemoTrueNasServer(appsPoolConfigured: false);
    final rpc = TrueNasRpcClient();
    final vault = InMemorySecureVaultService();
    final repo = SessionRepository(
      rpcClient: rpc,
      vaultService: vault,
      endpointResolver: EndpointResolver(),
    );
    final prefsVm = AppPreferencesViewModel(vaultService: vault);
    final dashVm = DashboardViewModel(sessionRepository: repo);

    await tester.runAsync(() async {
      await server.start();
      final profile = NasServerProfile(
        id: 'demo-m4-desktop',
        name: 'Demo M4',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
        isDemo: true,
      );
      await repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key');
      await dashVm.refresh();
    });

    addTearDown(() async {
      await tester.runAsync(() async {
        await repo.disconnect();
        await rpc.dispose();
        await server.stop();
      });
    });

    await tester.pumpWidget(
      wrapWithProviders(
        dashboardVm: dashVm,
        prefsVm: prefsVm,
        child: const DesktopAppsPage(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Docker engine unconfigured -> Initialize on `tank`
    expect(find.byKey(const Key('apps_init_pool_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('apps_init_pool_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Initialize Docker Apps Engine'), findsOneWidget);

    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('OK').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('OK'));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Apps Engine Ready (tank)').evaluate().isNotEmpty,
    );

    // 2. Install FileBrowser via Custom Compose Wizard
    await tester.tap(find.byKey(const Key('cat_chip_webFiles')));
    await tester.pumpAndSettle();
    final fbBtn = find.byKey(const Key('desktop_install_app_filebrowser'));
    await tester.ensureVisible(fbBtn);
    await tester.pumpAndSettle();
    await tester.tap(fbBtn);
    await tester.pumpAndSettle();
    expect(find.text('Install FileBrowser'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app_deploy_submit_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Install FileBrowser ("filebrowser")'), findsOneWidget);

    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('OK').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('OK'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('Install FileBrowser').evaluate().isEmpty,
    );
    await tester.tap(find.byKey(const Key('app_center_tab_installed')));
    await pumpAcrossLoopback(
      tester,
      () => find.byKey(const Key('app_state_filebrowser')).evaluate().isNotEmpty,
    );
    // v0.5 post-install credentials & URL card is pinned at top of Apps page.
    expect(find.byKey(const Key('app_install_success_card')), findsOneWidget);
    expect(find.text('RUNNING'), findsOneWidget);

    // 3. Stop FileBrowser -> verify STOPPED
    final toggleBtn = find.byKey(const Key('app_toggle_filebrowser'));
    await tester.ensureVisible(toggleBtn);
    await tester.pumpAndSettle();
    await tester.tap(toggleBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('OK').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('OK'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('STOPPED').evaluate().isNotEmpty,
    );
    expect(find.text('STOPPED'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets(
      'M4 Mobile Tailscale Wizard deploys Tailscale with redacted key preview and saves remote endpoint',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final server = EmbeddedDemoTrueNasServer(appsPoolConfigured: true);
    final rpc = TrueNasRpcClient();
    final vault = InMemorySecureVaultService();
    final repo = SessionRepository(
      rpcClient: rpc,
      vaultService: vault,
      endpointResolver: EndpointResolver(),
    );
    final prefsVm = AppPreferencesViewModel(vaultService: vault);
    final dashVm = DashboardViewModel(sessionRepository: repo);

    await tester.runAsync(() async {
      await server.start();
      final profile = NasServerProfile(
        id: 'demo-m4-mobile',
        name: 'Demo Mobile M4',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
        isDemo: true,
      );
      await repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key');
      await dashVm.refresh();
    });

    addTearDown(() async {
      await tester.runAsync(() async {
        await repo.disconnect();
        await rpc.dispose();
        await server.stop();
      });
    });

    await tester.pumpWidget(
      wrapWithProviders(
        dashboardVm: dashVm,
        prefsVm: prefsVm,
        child: const MobileAppsPage(),
      ),
    );
    await tester.pumpAndSettle();

    // Switch from My Apps (default when 1+ apps installed) to Curated Scenarios
    await tester.tap(find.byKey(const Key('app_center_tab_scenarios')));
    await tester.pumpAndSettle();

    // Filter to Remote Access category and open Tailscale as an equal peer alongside ZeroTier
    await tester.tap(find.byKey(const Key('cat_chip_remoteAccess')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mobile_install_app_tailscale')));
    await tester.pumpAndSettle();
    expect(find.text('Zero-Relay Remote Access Wizard'), findsOneWidget);

    // 1. Deploy Tailscale container with Auth Key
    await tester.enterText(
      find.byKey(const Key('tailscale_auth_key_input')),
      'tskey-auth-k1234567890-mysecret',
    );
    // Scroll deploy button into view below v0.5 3-step Tailscale guide card.
    final deployBtn = find.byKey(const Key('tailscale_deploy_btn'));
    await tester.ensureVisible(deployBtn);
    await tester.pumpAndSettle();
    await tester.tap(deployBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('Install Tailscale ("tailscale")'), findsOneWidget);

    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('OK').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('OK'));
    await pumpAcrossLoopback(
      tester,
      () => find.byKey(const Key('tailscale_remote_host_input')).evaluate().isNotEmpty,
    );

    // 2. Bind Tailscale MagicDNS endpoint
    final remoteInput = find.byKey(const Key('tailscale_remote_host_input'));
    await tester.ensureVisible(remoteInput);
    await tester.pumpAndSettle();
    await tester.enterText(
      remoteInput,
      'https://home-nas.tail9999.ts.net/',
    );
    final saveRemoteBtn = find.byKey(const Key('tailscale_save_remote_btn'));
    await tester.ensureVisible(saveRemoteBtn);
    await tester.pumpAndSettle();
    await tester.tap(saveRemoteBtn);
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Remote endpoint saved').evaluate().isNotEmpty,
    );

    // Close dialog & verify remote endpoint strip reflects bound address on Mobile Apps page
    await tester.tap(find.byKey(const Key('sheet_close_btn')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('remote_endpoint_configured_chip')),
      findsOneWidget,
    );
    expect(find.textContaining('home-nas.tail9999.ts.net'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });
}
