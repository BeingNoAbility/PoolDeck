import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';
import 'package:pooldeck/ui/core/widgets/jq_json_preview.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:provider/provider.dart';

import '../fakes/strict_demo_server.dart';

class _TestLoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({Duration duration = Duration.zero}) =>
      const Stream.empty();
}

class _FakeScrutinyClient implements ScrutinyRestClient {
  _FakeScrutinyClient({
    required this.summaries,
    required this.detailsByKey,
  });

  final List<ScrutinyDeviceSummaryDto> summaries;
  final Map<String, ScrutinySmartDetailsDto> detailsByKey;

  @override
  Future<List<ScrutinyDeviceSummaryDto>> fetchSummary() async => summaries;

  @override
  Future<ScrutinySmartDetailsDto?> fetchDeviceDetails(
    ScrutinyDeviceSummaryDto summary, {
    String durationKey = 'forever',
  }) async =>
      detailsByKey[summary.detailKey];
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 80,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
    if (finder.evaluate().isNotEmpty) return;
  }
  expect(finder, findsAtLeastNWidgets(1));
}

Future<void> _pumpBrief(WidgetTester tester, {int ticks = 8}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
}

Future<void> _cleanupApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Widget _wrapTestScaffold({
  required Widget child,
  AppPreferencesViewModel? prefsVm,
  ConnectionViewModel? connVm,
  DashboardViewModel? dashVm,
  ScrutinyViewModel? scrutinyVm,
  Locale locale = const Locale('zh'),
}) {
  final providers = <ChangeNotifierProvider<ChangeNotifier>>[
    if (prefsVm != null)
      ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
    if (connVm != null)
      ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
    if (dashVm != null)
      ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
    if (scrutinyVm != null)
      ChangeNotifierProvider<ScrutinyViewModel>.value(value: scrutinyVm),
  ];

  final app = MaterialApp(
    locale: locale,
    theme: PoolDeckTheme.light(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  if (providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _TestLoopbackHttpOverrides();
  });

  group('v1.5.1 — Fold-State Memory, Swipeable Mobile Sub-Tabs, High-Density Cards & Desktop Bento', () {
    testWidgets(
      '1. PoolDeckCollapsibleCard & Row persist expand/collapse state across rebuilds and isolate per serverId',
      (tester) async {
        final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore();
        final prefs = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: prefsStore,
        );
        final rpc = TrueNasRpcClient();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final conn = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscoveryService(),
        );
        AppPreferencesViewModel? reloadedPrefs;

        try {
          await tester.runAsync(() async {
            await strict.server.start();
            await prefs.initialize();
            await repo.connect(
              profile: NasServerProfile(
                id: 'server-alpha',
                name: 'Alpha NAS',
                lanHost: '127.0.0.1',
                lanPort: strict.server.port,
                useTls: false,
                username: 'truenas_admin',
              ),
              username: 'truenas_admin',
              password: 'demo-password',
            );
          });

          await tester.pumpWidget(
            _wrapTestScaffold(
              prefsVm: prefs,
              connVm: conn,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: const [
                  PoolDeckCollapsibleCard(
                    headerKey: Key('mem_card_header'),
                    persistKey: 'sample_card',
                    initiallyExpanded: false,
                    title: 'Storage Card',
                    summaryText: 'Summary',
                    child: Text('CARD_BODY_VISIBLE'),
                  ),
                  SizedBox(height: 12),
                  PoolDeckCollapsibleRow(
                    rowKey: Key('mem_row_header'),
                    persistKey: 'sample_row',
                    title: 'Service Row',
                    icon: Icons.dns_rounded,
                    accentColor: Colors.blue,
                    initiallyExpanded: false,
                    expandedBody: Text('ROW_BODY_VISIBLE'),
                  ),
                ],
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('CARD_BODY_VISIBLE'), findsNothing);
          expect(find.text('ROW_BODY_VISIBLE'), findsNothing);

          // Expand both card and row on server-alpha
          await tester.tap(find.byKey(const Key('mem_card_header')));
          await tester.tap(find.byKey(const Key('mem_row_header')));
          await tester.pumpAndSettle();
          expect(find.text('CARD_BODY_VISIBLE'), findsOneWidget);
          expect(find.text('ROW_BODY_VISIBLE'), findsOneWidget);

          // Advance FakeAsync past 350ms debounce & flush vault write
          await tester.pump(const Duration(milliseconds: 450));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );

          // Reload fresh AppPreferencesViewModel from store and rebuild full widget tree
          reloadedPrefs = AppPreferencesViewModel(
            vaultService: vault,
            prefsStore: prefsStore,
          );
          await tester.runAsync(reloadedPrefs.initialize);

          await tester.pumpWidget(
            _wrapTestScaffold(
              prefsVm: reloadedPrefs,
              connVm: conn,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: const [
                  PoolDeckCollapsibleCard(
                    key: ValueKey('reloaded_card'),
                    headerKey: Key('mem_card_header'),
                    persistKey: 'sample_card',
                    initiallyExpanded: false,
                    title: 'Storage Card',
                    summaryText: 'Summary',
                    child: Text('CARD_BODY_VISIBLE'),
                  ),
                  SizedBox(height: 12),
                  PoolDeckCollapsibleRow(
                    key: ValueKey('reloaded_row'),
                    rowKey: Key('mem_row_header'),
                    persistKey: 'sample_row',
                    title: 'Service Row',
                    icon: Icons.dns_rounded,
                    accentColor: Colors.blue,
                    initiallyExpanded: false,
                    expandedBody: Text('ROW_BODY_VISIBLE'),
                  ),
                ],
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('CARD_BODY_VISIBLE'), findsOneWidget);
          expect(find.text('ROW_BODY_VISIBLE'), findsOneWidget);

          // Connect to a different serverId -> server-beta starts cleanly collapsed
          await tester.runAsync(() async {
            await repo.disconnect();
            await repo.connect(
              profile: NasServerProfile(
                id: 'server-beta',
                name: 'Beta NAS',
                lanHost: '127.0.0.1',
                lanPort: strict.server.port,
                useTls: false,
                username: 'truenas_admin',
              ),
              username: 'truenas_admin',
              password: 'demo-password',
            );
          });
          await tester.pumpWidget(
            _wrapTestScaffold(
              prefsVm: reloadedPrefs,
              connVm: conn,
              child: const SingleChildScrollView(
                child: PoolDeckCollapsibleCard(
                  key: ValueKey('beta_instance'),
                  headerKey: Key('mem_card_header'),
                  persistKey: 'sample_card',
                  initiallyExpanded: false,
                  title: 'Storage Card',
                  summaryText: 'Summary',
                  child: Text('CARD_BODY_VISIBLE'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('CARD_BODY_VISIBLE'), findsNothing);

          // forceExpandWhenAlerting surfaces critical pool faults immediately
          await tester.pumpWidget(
            _wrapTestScaffold(
              prefsVm: reloadedPrefs,
              connVm: conn,
              child: const SingleChildScrollView(
                child: PoolDeckCollapsibleCard(
                  key: ValueKey('beta_alert_instance'),
                  headerKey: Key('mem_card_header'),
                  persistKey: 'sample_card',
                  initiallyExpanded: false,
                  forceExpandWhenAlerting: true,
                  title: 'Storage Card',
                  summaryText: 'CRITICAL',
                  child: Text('CARD_BODY_VISIBLE'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('CARD_BODY_VISIBLE'), findsOneWidget);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(() async {
            prefs.dispose();
            reloadedPrefs?.dispose();
            conn.dispose();
            await repo.disconnect();
            await rpc.dispose();
            await strict.server.stop();
          });
          await tester.pump(const Duration(seconds: 30));
        }
      },
    );

    testWidgets(
      '2. Mobile 390x844 horizontal swipe switches sub-tabs across Storage, Spaces & Apps with 0 overflows',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final uiErrors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          uiErrors.add(details.exceptionAsString());
        };

        try {
          await tester.pumpWidget(
            PoolDeckApp(
              vaultServiceOverride: InMemorySecureVaultService(),
              discoveryServiceOverride: _IdleDiscoveryService(),
              initialLocale: const Locale('zh'),
            ),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('welcome_branch_try_demo')),
          );
          await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
          await _pumpUntilFound(tester, find.byType(NavigationBar));
          await _pumpBrief(tester, ticks: 10);

          // Switch to Pro Mode so all sub-tabs exist in Storage, Spaces & Apps
          await tester.tap(find.text('系统'));
          await _pumpBrief(tester, ticks: 8);
          final proBtn = find.byKey(const Key('workspace_mode_pro'));
          await tester.scrollUntilVisible(
            proBtn,
            240,
            scrollable: find.byType(Scrollable).first,
          );
          expect(proBtn, findsOneWidget);
          await tester.tap(proBtn);
          await _pumpBrief(tester, ticks: 8);

          // A. Storage tab: swipe left from Pools -> Datasets -> Protection
          await tester.tap(find.text('存储'));
          await _pumpBrief(tester, ticks: 8);
          expect(
            find.byKey(const Key('mobile_storage_swipe_pages')),
            findsOneWidget,
          );
          await tester.drag(
            find.byKey(const Key('mobile_storage_swipe_pages')),
            const Offset(-320, 0),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('storage_datasets_and_zvols_view')),
            findsOneWidget,
          );
          await tester.drag(
            find.byKey(const Key('mobile_storage_swipe_pages')),
            const Offset(-320, 0),
          );
          await _pumpBrief(tester, ticks: 10);
          expect(find.textContaining('3-2-1'), findsWidgets);

          // B. Spaces tab: swipe left from SMB -> NFS/Block -> Accounts
          await tester.tap(find.text('共享'));
          await _pumpBrief(tester, ticks: 8);
          expect(
            find.byKey(const Key('mobile_spaces_swipe_pages')),
            findsOneWidget,
          );
          await tester.drag(
            find.byKey(const Key('mobile_spaces_swipe_pages')),
            const Offset(-320, 0),
          );
          await _pumpBrief(tester, ticks: 8);
          await tester.drag(
            find.byKey(const Key('mobile_spaces_swipe_pages')),
            const Offset(-320, 0),
          );
          await _pumpBrief(tester, ticks: 8);

          // C. Apps tab: swipe left from Installed -> Scenarios -> back right
          await tester.tap(find.text('应用'));
          await _pumpBrief(tester, ticks: 8);
          expect(
            find.byKey(const Key('mobile_apps_swipe_pages')),
            findsOneWidget,
          );
          await tester.drag(
            find.byKey(const Key('mobile_apps_swipe_pages')),
            const Offset(-320, 0),
          );
          await _pumpBrief(tester, ticks: 8);
          await tester.drag(
            find.byKey(const Key('mobile_apps_swipe_pages')),
            const Offset(320, 0),
          );
          await _pumpBrief(tester, ticks: 8);
        } finally {
          FlutterError.onError = prevOnError;
          await _cleanupApp(tester);
        }
        expect(uiErrors, isEmpty, reason: 'Mobile swipe tabs UI errors: $uiErrors');
      },
    );

    testWidgets(
      '3. Heavy 40-app high-density list defaults collapsed with search/filter & inline quick actions (real strict wire)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final uiErrors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          uiErrors.add(details.exceptionAsString());
        };

        final strict = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          scalePreset: DemoScalePreset.heavyPowerUser,
        );
        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore();
        final prefs = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: prefsStore,
        );
        final rpc = TrueNasRpcClient();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final dashVm = DashboardViewModel(sessionRepository: repo);

        try {
          await tester.runAsync(() async {
            await strict.server.start();
            await prefs.initialize();
            await repo.connect(
              profile: NasServerProfile(
                id: 'dense-apps-nas',
                name: 'Dense Apps NAS',
                lanHost: '127.0.0.1',
                lanPort: strict.server.port,
                useTls: false,
                username: 'truenas_admin',
              ),
              username: 'truenas_admin',
              password: 'demo-password',
            );
            await dashVm.refresh(forceRefresh: true);
          });

          final installed = dashVm.snapshot!.installedApps;
          expect(installed.length, greaterThanOrEqualTo(25));
          final firstApp = installed.first;
          final targetApp = installed[12];

          await tester.pumpWidget(
            _wrapTestScaffold(
              prefsVm: prefs,
              dashVm: dashVm,
              child: const AppCenterHub(isCompactMobile: true),
            ),
          );
          await _pumpBrief(tester, ticks: 8);

          // Dense toolbar appears for >= 4 apps
          expect(
            find.byKey(const Key('installed_apps_search_field')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('installed_apps_filter_running')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('installed_apps_filter_stopped')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('installed_apps_filter_upgradable')),
            findsOneWidget,
          );

          // Default collapsed on mobile: state visible, dangerous Stop toggle hidden
          // to prevent thumb mis-taps on running apps, expanded logs hidden
          expect(find.byKey(Key('app_state_${firstApp.name}')), findsOneWidget);
          expect(find.byKey(Key('app_toggle_${firstApp.name}')), findsNothing);
          expect(find.byKey(Key('app_logs_${firstApp.name}')), findsNothing);

          // Search narrows 40 apps cleanly
          await tester.enterText(
            find.byKey(const Key('installed_apps_search_field')),
            targetApp.name,
          );
          await tester.pumpAndSettle();
          expect(find.byKey(Key('app_state_${targetApp.name}')), findsOneWidget);

          // Tap header to expand -> reveals stop/start toggle & live logs button
          await tester.tap(find.byKey(Key('app_card_header_${targetApp.name}')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(Key('app_toggle_${targetApp.name}')),
            findsOneWidget,
          );
          expect(find.byKey(Key('app_logs_${targetApp.name}')), findsOneWidget);
        } finally {
          FlutterError.onError = prevOnError;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(() async {
            prefs.dispose();
            dashVm.dispose();
            await repo.disconnect();
            await rpc.dispose();
            await strict.server.stop();
          });
          await tester.pump(const Duration(seconds: 30));
        }

        expect(uiErrors, isEmpty, reason: '40-app mobile density errors: $uiErrors');
        expect(strict.validator.violations, isEmpty);
      },
    );

    testWidgets(
      '4. Mobile 2-column compact drive bay grid renders cleanly with 0 overflow & shows Scrutiny SMART 199 anomaly box',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final uiErrors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          uiErrors.add(details.exceptionAsString());
        };

        final strict = createStrictDemoServer(
          versionString: 'TrueNAS-27.0.0',
          scalePreset: DemoScalePreset.heavyPowerUser,
        );
        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore();
        final prefs = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: prefsStore,
        );
        final rpc = TrueNasRpcClient();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final dashVm = DashboardViewModel(sessionRepository: repo);
        ScrutinyViewModel? scrutinyVm;

        try {
          await tester.runAsync(() async {
            await strict.server.start();
            await prefs.initialize();
            await repo.connect(
              profile: NasServerProfile(
                id: 'bays-nas',
                name: 'Bays NAS',
                lanHost: '127.0.0.1',
                lanPort: strict.server.port,
                useTls: false,
                username: 'truenas_admin',
              ),
              username: 'truenas_admin',
              password: 'demo-password',
            );
            await dashVm.refresh(forceRefresh: true);
          });

          final snap = dashVm.snapshot!;
          final pool = snap.pools.first;
          final memberDisks = pool.dto.dataVdevs.expand((v) => v.diskNames).toList();
          expect(memberDisks.length, greaterThanOrEqualTo(4));
          final thirdDev = memberDisks[2];
          final thirdDisk = snap.disks.firstWhere((d) => d.name == thirdDev);

          final warnSummary = ScrutinyDeviceSummaryDto(
            detailKey: 'crc-warn-key',
            wwn: '0x5001',
            deviceName: thirdDisk.name,
            serialNumber: thirdDisk.serial,
            modelName: thirdDisk.model,
            firmware: '1.0',
            protocol: 'ATA',
            deviceStatusBitmask: 2,
            powerOnHours: 14200,
            temperatureCelsius: 36,
          );
          final warnDetails = ScrutinySmartDetailsDto(
            summary: warnSummary,
            temperatureCelsius: 36,
            powerOnHours: 14200,
            anomalousAttributes: const [
              ScrutinyAnomalousAttributeDto(
                id: '199',
                status: 4,
                value: 200,
                rawValue: 35,
                statusReason: 'Observed Failure Rate > 20%',
              ),
            ],
          );

          scrutinyVm = ScrutinyViewModel(
            sessionRepository: repo,
            clientOverride: _FakeScrutinyClient(
              summaries: [warnSummary],
              detailsByKey: {'crc-warn-key': warnDetails},
            ),
          );
          await tester.runAsync(() async {
            await scrutinyVm!.refreshSummary();
            await Future<void>.delayed(const Duration(milliseconds: 50));
          });

          await tester.pumpWidget(
            _wrapTestScaffold(
              prefsVm: prefs,
              dashVm: dashVm,
              scrutinyVm: scrutinyVm,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  PoolCapacityAndBaysCard(
                    pool: pool,
                    allDisks: snap.disks,
                    compact: true,
                    expandBaysByDefault: true,
                  ),
                ],
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Drives laid out in 2-column grid (first 2 share top Y, 3rd sits on row 2)
          final r0 = tester.getRect(find.byKey(Key('drive_bay_slot_${memberDisks[0]}')));
          final r1 = tester.getRect(find.byKey(Key('drive_bay_slot_${memberDisks[1]}')));
          final r2 = tester.getRect(find.byKey(Key('drive_bay_slot_$thirdDev')));
          expect((r0.top - r1.top).abs(), lessThan(2.0));
          expect(r2.top, greaterThan(r0.bottom - 1.0));

          // Tapping the Scrutiny-warned drive opens detail sheet showing SMART 199 anomaly box
          await tester.tap(find.byKey(Key('drive_bay_slot_$thirdDev')));
          await _pumpBrief(tester, ticks: 8);
          expect(
            find.byKey(const Key('scrutiny_anomalous_attrs_box')),
            findsOneWidget,
          );
          expect(find.textContaining('199'), findsWidgets);
        } finally {
          FlutterError.onError = prevOnError;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(() async {
            prefs.dispose();
            dashVm.dispose();
            scrutinyVm?.dispose();
            await repo.disconnect();
            await rpc.dispose();
            await strict.server.stop();
          });
          await tester.pump(const Duration(seconds: 30));
        }

        expect(uiErrors, isEmpty, reason: 'Mobile 2-col bay grid errors: $uiErrors');
      },
    );

    testWidgets(
      '5. Desktop Overview Bento renders Drive Health Matrix & Workloads cards with 0 overflows at 1280x800 and 1440x900',
      (tester) async {
        final uiErrors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          uiErrors.add(details.exceptionAsString());
        };

        try {
          for (final size in const [Size(1280, 800), Size(1440, 900)]) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            await tester.pumpWidget(
              PoolDeckApp(
                key: ValueKey('bento_${size.width}'),
                vaultServiceOverride: InMemorySecureVaultService(),
                discoveryServiceOverride: _IdleDiscoveryService(),
                initialLocale: const Locale('zh'),
              ),
            );
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('welcome_branch_try_demo')),
            );
            await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('overview_drive_matrix_card')),
            );
            await _pumpBrief(tester, ticks: 8);

            expect(
              find.byKey(const Key('overview_drive_matrix_card')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('overview_workloads_card')),
              findsOneWidget,
            );

            // Tap a real drive brick (sdb — demo server drives start at sdb) -> opens Drive Hardware Detail sheet
            final firstBrick = find.byKey(const Key('overview_drive_brick_sdb'));
            expect(firstBrick, findsOneWidget);
            await tester.ensureVisible(firstBrick);
            await tester.tap(firstBrick);
            await _pumpBrief(tester, ticks: 8);
            expect(
              find.byKey(const Key('drive_native_health_card')),
              findsOneWidget,
            );
            await tester.tap(find.text('关闭'));
            await tester.pumpAndSettle();

            await _cleanupApp(tester);
          }
        } finally {
          FlutterError.onError = prevOnError;
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          await _cleanupApp(tester);
        }

        expect(uiErrors, isEmpty, reason: 'Desktop Bento UI errors: $uiErrors');
      },
    );

    testWidgets(
      '6. DryRunPreviewDialog renders jq-style 2-space indented & syntax-highlighted JSON-RPC previews with 0 overflow',
      (tester) async {
        // A. Pure jq formatter & O(N) tokenizer checks (keys, strings w/ escaped quotes, numbers, booleans, null, empty {})
        final formatted = JqJsonFormatter.format([
          {
            'name': 'tank "main"',
            'port': 8096,
            'enabled': true,
            'comment': null,
            'emptyMap': <String, dynamic>{},
            'emptyList': <dynamic>[],
          },
        ]);
        expect(formatted, contains('\n  {\n    "name": "tank \\"main\\"",'));
        expect(formatted, contains('"emptyMap": {}'));
        expect(formatted, contains('"emptyList": []'));

        for (final brightness in Brightness.values) {
          final palette = JqJsonColorPalette.of(brightness);
          final span = JqJsonFormatter.buildHighlightedSpan(
            formatted,
            brightness: brightness,
          );
          expect(span.toPlainText(), equals(formatted));
          final children = span.children!.whereType<TextSpan>().toList();
          expect(
            children.any((s) => s.text == '"name"' && s.style?.color == palette.key),
            isTrue,
          );
          expect(
            children.any(
              (s) => s.text == '"tank \\"main\\""' && s.style?.color == palette.string,
            ),
            isTrue,
          );
          expect(
            children.any((s) => s.text == '8096' && s.style?.color == palette.number),
            isTrue,
          );
          expect(
            children.any((s) => s.text == 'true' && s.style?.color == palette.boolean),
            isTrue,
          );
          expect(
            children.any((s) => s.text == 'null' && s.style?.color == palette.nullValue),
            isTrue,
          );
        }

        // B. DryRunPreviewDialog widget check on 360x640 narrow phone (Dark theme) -> 0 overflow
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final uiErrors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (d) => uiErrors.add(d.exceptionAsString());

        const samplePlan = ExecutionPlan(
          titleMessage: LocalizedMessage.literal('创建 ZFS 存储池'),
          summaryMessage: LocalizedMessage.literal('使用 2 块盘创建镜像池'),
          steps: [
            ExecutionStep(
              plainTitleMessage: LocalizedMessage.literal('安全快速擦除空盘'),
              rpcMethod: 'disk.wipe',
              rpcParamsPreview: ['sdb', 'QUICK', true],
              isDestructive: true,
              isJob: true,
            ),
            ExecutionStep(
              plainTitleMessage: LocalizedMessage.literal('创建存储池 tank'),
              rpcMethod: 'pool.create',
              rpcParamsPreview: [
                {
                  'name': 'tank',
                  'topology': {
                    'data': [
                      {
                        'type': 'MIRROR',
                        'disks': ['sda', 'sdb'],
                      },
                    ],
                  },
                },
              ],
              isJob: true,
            ),
          ],
        );

        try {
          await tester.pumpWidget(
            MaterialApp(
              locale: const Locale('zh'),
              theme: PoolDeckTheme.dark(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: DryRunPreviewDialog(
                  plan: samplePlan,
                  initiallyExpanded: true,
                  readOnlyPreview: true,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('dry_run_step_jq_0')), findsOneWidget);
          expect(find.byKey(const Key('dry_run_step_jq_1')), findsOneWidget);
          expect(find.byKey(const Key('dry_run_step_copy_0')), findsOneWidget);
          expect(find.byKey(const Key('dry_run_copy_all_btn')), findsOneWidget);
          expect(find.text('disk.wipe'), findsOneWidget);
          expect(find.text('pool.create'), findsOneWidget);
          expect(find.text('JOB'), findsNWidgets(2));
          expect(find.textContaining('"topology": {'), findsOneWidget);
        } finally {
          FlutterError.onError = prevOnError;
        }
        expect(uiErrors, isEmpty, reason: 'jq DryRunPreviewDialog errors: $uiErrors');
      },
    );
  });
}
