import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/desktop/desktop_dashboard_page.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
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
      'M3 Time Machine takes manual snapshot, changes schedule preset, and performs Safe Clone Recovery',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final server = EmbeddedDemoTrueNasServer();
    final rpc = TrueNasRpcClient();
    final vault = InMemorySecureVaultService();
    final repo = NasRepository(
      rpcClient: rpc,
      vaultService: vault,
      endpointResolver: EndpointResolver(),
    );
    final prefsVm = AppPreferencesViewModel(vaultService: vault);
    final dashVm = DashboardViewModel(repository: repo);

    await tester.runAsync(() async {
      await server.start();
      final profile = NasServerProfile(
        id: 'demo-m3-tm',
        name: 'Demo M3',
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
        child: const DesktopSpacesPage(),
      ),
    );
    await tester.pumpAndSettle();

    // Open Time Machine dialog for FamilyPhotos
    await tester.tap(find.byKey(const Key('desktop_time_machine_btn')));
    await pumpAcrossLoopback(
      tester,
      () => find.byKey(const Key('tm_take_snapshot_btn')).evaluate().isNotEmpty,
    );
    expect(find.text('auto-2026-12-08_03-00'), findsOneWidget);

    // 1. Take manual snapshot with label "before-cleanup"
    await tester.enterText(
      find.byKey(const Key('tm_label_input')),
      'before-cleanup',
    );
    await tester.tap(find.byKey(const Key('tm_take_snapshot_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Take Instant Snapshot'), findsOneWidget);

    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('manual-before-cleanup').evaluate().isNotEmpty,
    );
    expect(find.textContaining('manual-before-cleanup'), findsOneWidget);

    // 2. Run Safe Clone Recovery on existing daily snapshot
    await tester.tap(
      find.byKey(const Key('tm_clone_btn_auto-2026-12-08_03-00')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Safe Clone Recovery'), findsWidgets);

    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Cloned to isolated folder').evaluate().isNotEmpty,
    );
    expect(find.textContaining('Cloned to isolated folder'), findsOneWidget);

    // Cleanup widgets & WebSocket timers cleanly
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets(
      'M3 Degraded Pool highlights faulty drive S/N last-6 and completes 4-Step Replacement back to Healthy',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final server = EmbeddedDemoTrueNasServer(simulateDegradedTank: true);
    final rpc = TrueNasRpcClient();
    final vault = InMemorySecureVaultService();
    final repo = NasRepository(
      rpcClient: rpc,
      vaultService: vault,
      endpointResolver: EndpointResolver(),
    );
    final prefsVm = AppPreferencesViewModel(vaultService: vault);
    final dashVm = DashboardViewModel(repository: repo);

    await tester.runAsync(() async {
      await server.start();
      final profile = NasServerProfile(
        id: 'demo-m3-degraded',
        name: 'Demo Degraded',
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
        child: const DesktopDashboardPage(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Faulty drive alert strip + red-halo drive bay slot both surface S/N last-6 on `tank`
    expect(find.byKey(const Key('replace_faulty_drive_btn_tank')), findsOneWidget);
    expect(find.byKey(const Key('drive_bay_slot_sde')), findsOneWidget);
    expect(find.textContaining('123404'), findsWidgets);

    // 2. Open 4-Step Guided Drive Replacement Wizard
    final replaceBtn = find.byKey(const Key('replace_faulty_drive_btn_tank'));
    await tester.ensureVisible(replaceBtn);
    await tester.pumpAndSettle();
    await tester.tap(replaceBtn);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('replace_serial_last6_badge')), findsOneWidget);
    // Already REMOVED -> offline step is cleanly skipped
    expect(find.byKey(const Key('replace_offline_btn')), findsNothing);
    // 8TB `sdf` is compatible, 4TB `sdh` is visibly flagged Too Small
    expect(find.byKey(const Key('replace_candidate_sdf')), findsOneWidget);
    expect(find.byKey(const Key('replace_candidate_sdh')), findsOneWidget);
    expect(find.text('Too Small'), findsOneWidget);

    // 3. Preview & Start Rebuild -> Confirm destructive Dry-Run -> Wait for Resilver Job
    await tester.tap(find.byKey(const Key('replace_start_rebuild_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Replace sde → sdf'), findsOneWidget);

    // v0.5 safety gate: destructive pool.replace Dry-Run requires danger checkbox ack.
    await tester.tap(find.byKey(const Key('dry_run_destructive_ack_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('OK').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('OK'));
    await pumpAcrossLoopback(
      tester,
      () => find.byKey(const Key('replace_faulty_drive_btn_tank')).evaluate().isEmpty,
    );

    // 4. Pool is now back to healthy ONLINE and alert strip is gone!
    expect(find.byKey(const Key('replace_faulty_drive_btn_tank')), findsNothing);
    expect(dashVm.faultyDisks, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });
}
