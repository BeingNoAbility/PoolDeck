import 'dart:io';

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/use_cases/alert_destination_resolver.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/accounts/users_and_groups_view.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/connection/truenas_install_resources.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_horizontal_scroller.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_markdown_view.dart';
import 'package:pooldeck/ui/ops/network_ops_view.dart';
import 'package:pooldeck/ui/ops/services_ops_view.dart';
import 'package:pooldeck/ui/ops/system_general_and_keys_view.dart';
import 'package:pooldeck/ui/ops/tls_certificates_and_acme_card.dart';
import 'package:pooldeck/ui/protection/data_protection_hub_view.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/sharing/nfs_and_block_shares_view.dart';
import 'package:pooldeck/ui/sharing/shared_space_components.dart';
import 'package:pooldeck/ui/virtualization/lxc_containers_section.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../fakes/strict_demo_server.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream.empty();
}

class _FakeExternalStoreService extends ExternalAppStoreService {
  _FakeExternalStoreService() : super(inMemoryOnly: true);

  final List<ExternalAppStoreSource> fakeSources = [];
  final List<ExternalStoreAppEntry> fakeApps = [];

  @override
  List<ExternalAppStoreSource> get sources => List.unmodifiable(fakeSources);

  @override
  List<ExternalStoreAppEntry> get allCachedApps => List.unmodifiable(fakeApps);
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 60,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
}

Future<void> _teardownApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Widget _wrapTestScaffold({
  required Widget child,
  List<SingleChildWidget> providers = const [],
  Locale locale = const Locale('en'),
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

class _SessionHarness {
  _SessionHarness({
    required this.tempDir,
    required this.server,
    required this.rpc,
    required this.vault,
    required this.prefsStore,
    required this.fakeExternalStore,
    required this.repo,
    required this.prefsVm,
    required this.pulseVm,
    required this.connVm,
    required this.dashVm,
    required this.opsVm,
    required this.protVm,
    required this.sharingVm,
    required this.virtVm,
    required this.netAutoVm,
    required this.compatVm,
  });

  final Directory tempDir;
  final EmbeddedDemoTrueNasServer server;
  final TrueNasRpcClient rpc;
  final InMemorySecureVaultService vault;
  final InMemoryUiPreferencesStore prefsStore;
  final _FakeExternalStoreService fakeExternalStore;
  final SessionRepository repo;
  final AppPreferencesViewModel prefsVm;
  final PulseMetricsViewModel pulseVm;
  final ConnectionViewModel connVm;
  final DashboardViewModel dashVm;
  final SystemOpsViewModel opsVm;
  final DataProtectionViewModel protVm;
  final SharingAndPoolViewModel sharingVm;
  final VirtualizationViewModel virtVm;
  final NetworkAndAutomationViewModel netAutoVm;
  final ApiCompatibilityViewModel compatVm;

  List<SingleChildWidget> get providers => [
        Provider<PoolDeckActionRunner>.value(value: PoolDeckActionRunner()),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        ChangeNotifierProvider<PulseMetricsViewModel>.value(value: pulseVm),
        ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
        ChangeNotifierProvider<SystemOpsViewModel>.value(value: opsVm),
        ChangeNotifierProvider<DataProtectionViewModel>.value(value: protVm),
        ChangeNotifierProvider<SharingAndPoolViewModel>.value(value: sharingVm),
        ChangeNotifierProvider<VirtualizationViewModel>.value(value: virtVm),
        ChangeNotifierProvider<NetworkAndAutomationViewModel>.value(
          value: netAutoVm,
        ),
        ChangeNotifierProvider<ApiCompatibilityViewModel>.value(
          value: compatVm,
        ),
      ];

  Future<void> dispose() async {
    await repo.disconnect();
    await rpc.dispose();
    await server.stop();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }
}

Future<_SessionHarness> _createHarness({
  bool simulateReadOnlyUser = false,
  String versionString = 'TrueNAS-27.0.0',
  bool proMode = true,
}) async {
  final tempDir = Directory.systemTemp.createTempSync('pooldeck_v173_');
  final strict = createStrictDemoServer(
    versionString: versionString,
    simulateReadOnlyUser: simulateReadOnlyUser,
    appsPoolConfigured: true,
  );
  await strict.server.start();
  final rpc = TrueNasRpcClient();
  final vault = InMemorySecureVaultService();
  final prefsStore = InMemoryUiPreferencesStore();
  final fakeExternalStore = _FakeExternalStoreService();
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
  final prefsVm = AppPreferencesViewModel(
    vaultService: vault,
    prefsStore: prefsStore,
    initialLocale: const Locale('en'),
  );
  if (proMode) {
    prefsVm.setWorkspaceMode(WorkspaceMode.pro);
  }
  final pulseVm = PulseMetricsViewModel();
  final connVm = ConnectionViewModel(
    repository: repo,
    vaultService: vault,
    discoveryService: _IdleDiscovery(),
  );
  final dashVm = DashboardViewModel(
    sessionRepository: repo,
    prefsStore: prefsStore,
    externalStoreService: fakeExternalStore,
    pulseMetricsViewModel: pulseVm,
    enableDemoPeriodicTimers: false,
  );
  final opsVm = SystemOpsViewModel(
    repository: SystemOpsRepository(rpcClient: rpc, sessionRepository: repo),
    dashboardViewModel: dashVm,
  );
  final protVm = DataProtectionViewModel(
    repository: DataProtectionRepository(
      rpcClient: rpc,
      sessionRepository: repo,
    ),
    dashboardViewModel: dashVm,
  );
  final sharingVm = SharingAndPoolViewModel(
    repository: SharingAndPoolRepository(
      rpcClient: rpc,
      sessionRepository: repo,
    ),
    dashboardViewModel: dashVm,
  );
  final virtVm = VirtualizationViewModel(
    repository: VirtualizationRepository(
      rpcClient: rpc,
      sessionRepository: repo,
    ),
    dashboardViewModel: dashVm,
  );
  final netAutoVm = NetworkAndAutomationViewModel(
    repository: NetworkAndAutomationRepository(
      rpcClient: rpc,
      sessionRepository: repo,
    ),
    dashboardViewModel: dashVm,
  );
  final compatVm = ApiCompatibilityViewModel(
    rpcClient: rpc,
    sessionRepository: repo,
  );

  final connected = await connVm.connectServer(
    profile: NasServerProfile(
      id: 'v173-test-srv',
      name: 'v173 Test NAS',
      lanHost: '127.0.0.1',
      lanPort: strict.server.port,
      useTls: false,
      isDemo: true,
    ),
    apiKey: '1-demo-pooldeck-key',
  );
  expect(connected, isTrue);
  await dashVm.refresh();
  await compatVm.inspectConnectedServer(force: true);

  return _SessionHarness(
    tempDir: tempDir,
    server: strict.server,
    rpc: rpc,
    vault: vault,
    prefsStore: prefsStore,
    fakeExternalStore: fakeExternalStore,
    repo: repo,
    prefsVm: prefsVm,
    pulseVm: pulseVm,
    connVm: connVm,
    dashVm: dashVm,
    opsVm: opsVm,
    protVm: protVm,
    sharingVm: sharingVm,
    virtVm: virtVm,
    netAutoVm: netAutoVm,
    compatVm: compatVm,
  );
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('1. Marketplace Categories Wrap, Dedupe, Pinning & Chip Ergonomics', () {
    testWidgets(
      'Marketplace shows >16 categories via collapsible Wrap, sorts by count desc, dedupes/excludes all/empty, pins selected without More (+0), and resets stale store categories cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final h = await tester.runAsync(() => _createHarness()) ??
            (throw StateError('Failed to create harness'));
        addTearDown(() => tester.runAsync(h.dispose));

        // Seed 26 distinct official categories + untrimmed duplicates for 'media'
        // (count 5 -> #1) + edge-case 'all' / '' categories.
        final apps = <CatalogAppSummaryDto>[
          for (var i = 0; i < 3; i++)
            CatalogAppSummaryDto(
              name: 'media_trimmed_$i',
              title: 'Media Trimmed $i',
              train: 'stable',
              categories: const [' Media '],
            ),
          for (var i = 0; i < 2; i++)
            CatalogAppSummaryDto(
              name: 'media_lower_$i',
              title: 'Media Lower $i',
              train: 'stable',
              categories: const ['media'],
            ),
          for (var i = 0; i < 4; i++)
            CatalogAppSummaryDto(
              name: 'alpha_$i',
              title: 'Alpha App $i',
              train: 'stable',
              categories: const ['alpha'],
            ),
          const CatalogAppSummaryDto(
            name: 'edge_all',
            title: 'Edge All',
            train: 'stable',
            categories: [' all '],
          ),
          const CatalogAppSummaryDto(
            name: 'edge_empty',
            title: 'Edge Empty',
            train: 'stable',
            categories: ['   '],
          ),
          for (var i = 1; i <= 24; i++)
            CatalogAppSummaryDto(
              name: 'app_cat_${i.toString().padLeft(2, '0')}',
              title: 'App Cat ${i.toString().padLeft(2, '0')}',
              train: 'stable',
              categories: ['cat${i.toString().padLeft(2, '0')}'],
            ),
        ];
        h.dashVm.auxState.catalogApps = apps;
        h.dashVm.auxState.catalogLoaded = true;

        h.fakeExternalStore.fakeSources.add(
          const ExternalAppStoreSource(
            id: 'ext_custom',
            name: 'Custom Store',
            zipUrl: 'https://example.invalid/store.zip',
            appCount: 1,
          ),
        );
        h.fakeExternalStore.fakeApps.add(
          const ExternalStoreAppEntry(
            sourceId: 'ext_custom',
            sourceName: 'Custom Store',
            appKey: 'only_ext_app',
            titleEn: 'Only Ext App',
            titleZh: '仅社区应用',
            taglineEn: 'Custom store exclusive',
            taglineZh: '仅社区应用',
            category: 'zz_ext_only',
            iconUrl: '',
            author: 'test',
            portMap: '',
            composeYaml: 'services: {}',
          ),
        );

        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const AppCenterHub(
              isCompactMobile: false,
              initialTab: 'marketplace',
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Total valid unique categories = media + alpha + cat01..cat24 + zz_ext_only = 27.
        // Desktop collapsedCap = 12 => hiddenCount = 15.
        expect(find.byKey(const Key('market_category_all')), findsOneWidget);
        expect(find.byKey(const Key('market_category_media')), findsOneWidget);
        expect(find.byKey(const Key('market_category_alpha')), findsOneWidget);
        expect(find.byKey(const Key('market_category_')), findsNothing);
        expect(find.byKey(const Key('market_category_cat24')), findsNothing);
        final toggleFinder =
            find.byKey(const Key('market_categories_toggle_chip'));
        expect(toggleFinder, findsOneWidget);
        expect(find.text('More (+15)'), findsOneWidget);

        // Expand -> all 27 categories (beyond old 16 cap) become visible
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('market_category_cat24')), findsOneWidget);
        expect(
          find.byKey(const Key('market_category_zz_ext_only')),
          findsOneWidget,
        );
        expect(find.text('Collapse'), findsOneWidget);

        // Select off-page category 'cat24', then collapse -> cat24 replaces slot #12
        // so hiddenCount stays 15 (NEVER More (+0)!).
        await tester.tap(find.byKey(const Key('market_category_cat24')));
        await tester.pumpAndSettle();
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('market_category_cat24')), findsOneWidget);
        expect(find.text('More (+15)'), findsOneWidget);
        expect(find.text('More (+0)'), findsNothing);

        // Expand, select external-only category 'zz_ext_only' AND external source,
        // then remove external store -> BOTH effectiveSource & effectiveCategory
        // fall back cleanly to 'all' (zero phantom empty list!).
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('market_category_zz_ext_only')));
        await tester.pumpAndSettle();
        expect(find.text('Only Ext App'), findsOneWidget);
        await tester.tap(find.byKey(const Key('market_source_ext_custom')));
        await tester.pumpAndSettle();
        expect(find.text('Only Ext App'), findsOneWidget);
        expect(find.text('Media Trimmed 0'), findsNothing);

        h.fakeExternalStore.fakeSources.clear();
        h.fakeExternalStore.fakeApps.clear();
        h.dashVm.notifyStateChanged();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('market_category_zz_ext_only')),
          findsNothing,
        );
        expect(
          tester
              .widget<ChoiceChip>(find.byKey(const Key('market_source_all')))
              .selected,
          isTrue,
        );
        final allChip = tester.widget<ChoiceChip>(
          find.byKey(const Key('market_category_all')),
        );
        expect(allChip.selected, isTrue);
        expect(find.text('Media Trimmed 0'), findsOneWidget);

        // Expand categories, then verify source chip click resets marketCategoriesExpanded = false (26 official => 26 - 12 = 14)
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();
        expect(find.text('Collapse'), findsOneWidget);
        await tester.tap(find.byKey(const Key('market_source_official')));
        await tester.pumpAndSettle();
        expect(find.text('More (+14)'), findsOneWidget);
      },
    );

    testWidgets(
      'Mobile 360x640 Marketplace wraps sources (+ Add Store), categories (cap=8), installed filters, and Pro buttons with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = prev);

        final h = await tester.runAsync(() => _createHarness()) ??
            (throw StateError('Failed to create harness'));
        addTearDown(() => tester.runAsync(h.dispose));

        h.dashVm.auxState.catalogApps = [
          for (var i = 1; i <= 15; i++)
            CatalogAppSummaryDto(
              name: 'mob_app_$i',
              title: 'Mobile App $i',
              train: 'stable',
              categories: ['cat${i.toString().padLeft(2, '0')}'],
            ),
        ];
        h.dashVm.auxState.catalogLoaded = true;

        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const AppCenterHub(
              isCompactMobile: true,
              initialTab: 'marketplace',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('market_add_store_chip')), findsOneWidget);
        expect(find.text('More (+7)'), findsOneWidget);
        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'Cold-mounting AppCenterHub(initialTab: marketplace) automatically loads official catalog without needing a tab click',
      (tester) async {
        final h = await tester.runAsync(() => _createHarness()) ??
            (throw StateError('Failed to create harness'));
        addTearDown(() => tester.runAsync(h.dispose));

        expect(h.dashVm.isCatalogLoaded, isFalse);

        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const AppCenterHub(
              isCompactMobile: false,
              initialTab: 'marketplace',
            ),
          ),
        );
        for (var i = 0; i < 30 && !h.dashVm.isCatalogLoaded; i++) {
          await tester.pump(const Duration(milliseconds: 30));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        await tester.pumpAndSettle();

        expect(
          h.dashVm.isCatalogLoaded,
          isTrue,
          reason:
              'Cold-mounting AppCenterHub directly on marketplace must invoke _scheduleTabSideEffects in initState',
        );
      },
    );
  });

  group('2. PoolDeckHorizontalScroller & Markdown Scrollbar', () {
    testWidgets(
      'Desktop >=600px shows non-overlapping < / > chevrons only on overflow & scrolls via click and mouse wheel; Mobile <600px hides chevrons',
      (tester) async {
        tester.view.physicalSize = const Size(800, 300);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Case A: Non-overflowing strip -> zero chevrons
        await tester.pumpWidget(
          _wrapTestScaffold(
            child: PoolDeckHorizontalScroller(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 2; i++)
                    SizedBox(width: 80, height: 32, child: Text('Chip $i')),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('horizontal_scroller_left_btn')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('horizontal_scroller_right_btn')),
          findsNothing,
        );

        // Case B: Overflowing strip at 800px -> right chevron only, zero overlap
        await tester.pumpWidget(
          _wrapTestScaffold(
            child: SizedBox(
              width: 300,
              child: PoolDeckHorizontalScroller(
                scrollStep: 120,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 12; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          key: Key('hscroll_chip_$i'),
                          label: Text('Tab Item $i'),
                          selected: i == 0,
                          onSelected: (_) {},
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final rightBtn = find.byKey(const Key('horizontal_scroller_right_btn'));
        final leftBtn = find.byKey(const Key('horizontal_scroller_left_btn'));
        expect(rightBtn, findsOneWidget);
        expect(leftBtn, findsNothing);

        final scrollRect =
            tester.getRect(find.byType(SingleChildScrollView).first);
        final rightRect = tester.getRect(rightBtn);
        expect(scrollRect.overlaps(rightRect), isFalse);

        await tester.tap(rightBtn);
        await tester.pumpAndSettle();
        expect(leftBtn, findsOneWidget);

        // Mouse wheel vertical scroll converts to horizontal advance
        final scrollState = tester.widget<SingleChildScrollView>(
          find.byType(SingleChildScrollView).first,
        );
        final beforeWheel = scrollState.controller!.offset;
        final center =
            tester.getCenter(find.byType(SingleChildScrollView).first);
        tester.binding.handlePointerEvent(
          PointerScrollEvent(
            position: center,
            scrollDelta: const Offset(0, 100),
          ),
        );
        await tester.pumpAndSettle();
        expect(scrollState.controller!.offset, greaterThan(beforeWheel));

        // Case B2: Widening container from overflowing (290px) to fitting (310px)
        // must unmount ghost chevrons cleanly instead of staying stuck!
        Widget buildResizable(double width) => _wrapTestScaffold(
              child: SizedBox(
                width: width,
                child: const PoolDeckHorizontalScroller(
                  key: Key('hscroll_resizable'),
                  child: SizedBox(width: 300, height: 32),
                ),
              ),
            );
        await tester.pumpWidget(buildResizable(290));
        await tester.pumpAndSettle();
        expect(rightBtn, findsOneWidget);
        expect(leftBtn, findsNothing);
        await tester.pumpWidget(buildResizable(310));
        await tester.pumpAndSettle();
        expect(rightBtn, findsNothing);
        expect(leftBtn, findsNothing);

        // Case C: Mobile <600px viewport -> hides < / > chevrons cleanly
        tester.view.physicalSize = const Size(390, 640);
        await tester.pumpWidget(
          _wrapTestScaffold(
            child: PoolDeckHorizontalScroller(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 12; i++)
                    SizedBox(width: 90, height: 32, child: Text('Item $i')),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(leftBtn, findsNothing);
        expect(rightBtn, findsNothing);
      },
    );

    testWidgets(
      'Breadcrumbs autoScrollToEnd jumps to end on trigger change, and Markdown wide code/table reserves 12px scrollbar gutter inside SelectionArea',
      (tester) async {
        tester.view.physicalSize = const Size(800, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        Widget buildCrumbs(String path) => _wrapTestScaffold(
              child: SizedBox(
                width: 240,
                child: PoolDeckHorizontalScroller(
                  autoScrollToEnd: true,
                  autoScrollTrigger: path,
                  enableMouseWheelScroll: false,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final seg in path.split('/'))
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Chip(label: Text(seg)),
                        ),
                    ],
                  ),
                ),
              ),
            );

        await tester.pumpWidget(buildCrumbs('mnt/tank/photos/2026/vacation'));
        await tester.pumpAndSettle();
        final scv1 = tester.widget<SingleChildScrollView>(
          find.byType(SingleChildScrollView).first,
        );
        expect(scv1.controller!.offset, greaterThan(0));
        expect(
          scv1.controller!.offset,
          closeTo(scv1.controller!.position.maxScrollExtent, 1.0),
        );
        expect(
          find.byKey(const Key('horizontal_scroller_right_btn')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('horizontal_scroller_left_btn')),
          findsOneWidget,
        );

        await tester.pumpWidget(
          buildCrumbs('mnt/tank/photos/2026/vacation/summer/raw_exports'),
        );
        await tester.pumpAndSettle();
        expect(
          scv1.controller!.offset,
          closeTo(scv1.controller!.position.maxScrollExtent, 1.0),
        );
        expect(
          find.byKey(const Key('horizontal_scroller_right_btn')),
          findsNothing,
        );

        await tester.pumpWidget(
          _wrapTestScaffold(
            child: const SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: PoolDeckMarkdownView(
                  data: '''
```bash
zpool status -v tank && zfs list -o name,used,avail,refer,mountpoint -r tank/very/long/dataset/path
```

| Column One | Column Two | Column Three | Column Four | Column Five |
| --- | --- | --- | --- | --- |
| value_alpha_123456 | value_beta_123456 | value_gamma_123456 | value_delta_123456 | value_epsilon_123456 |
''',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SelectionArea), findsOneWidget);
        expect(find.byType(Scrollbar), findsAtLeastNWidgets(2));
        final scrollers = tester
            .widgetList<SingleChildScrollView>(
              find.descendant(
                of: find.byType(PoolDeckHorizontalScroller),
                matching: find.byType(SingleChildScrollView),
              ),
            )
            .toList();
        expect(scrollers.length, 2);
        for (final s in scrollers) {
          final pad = s.padding!.resolve(TextDirection.ltr);
          expect(pad.bottom, greaterThanOrEqualTo(12));
        }
      },
    );
  });

  group('3. Disabled-State Color Hygiene under READONLY_ADMIN', () {
    testWidgets(
      'All disabled delete / autostart buttons and PopupMenuItems render M3 disabled gray with zero hardcoded child colors or ListTile text leaks',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final h = await tester.runAsync(
              () => _createHarness(simulateReadOnlyUser: true),
            ) ??
            (throw StateError('Failed to create RO harness'));
        addTearDown(() => tester.runAsync(h.dispose));

        h.server.state.apiKeyRecords.add({
          'id': 77,
          'name': 'secondary-admin-key',
          'username': 'truenas_admin',
          'created_at': {r'$date': DateTime.now().millisecondsSinceEpoch},
          'revoked': false,
          'local': true,
        });
        h.server.state.staticRoutes.add({
          'id': 11,
          'destination': '10.20.0.0/16',
          'gateway': '192.168.1.1',
          'description': 'Corp VPN',
        });
        h.server.state.acmeAuthenticators.add({
          'id': 12,
          'name': 'Cloudflare Prod',
          'authenticator': 'cloudflare',
        });

        await tester.runAsync(() async {
          await h.opsVm.loadGeneralAndKeys(force: true);
          await h.opsVm.loadServices(force: true);
          await h.opsVm.loadSecurity(force: true);
          await h.protVm.loadAll(force: true);
          await h.sharingVm.loadNfsAndBlock(force: true);
          await h.sharingVm.loadAccounts(force: true);
          await h.virtVm.loadAll(force: true);
          await h.netAutoVm.loadNetwork(force: true);
        });

        // 3a. API Key Manager delete button
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const SystemGeneralAndKeysView(),
          ),
        );
        await tester.pumpAndSettle();
        final apiKeyDelFinder = find.byKey(const Key('apikey_delete_77'));
        expect(apiKeyDelFinder, findsOneWidget);
        final apiKeyDelBtn = tester.widget<IconButton>(apiKeyDelFinder);
        expect(apiKeyDelBtn.onPressed, isNull);
        expect((apiKeyDelBtn.icon as Icon).color, isNull);
        expect(apiKeyDelBtn.color, isNotNull);
        final apiKeyIconElem = tester.element(
          find.descendant(of: apiKeyDelFinder, matching: find.byType(Icon)),
        );
        expect(
          IconTheme.of(apiKeyIconElem).color,
          isNot(equals(apiKeyDelBtn.color)),
        );

        // 3b. System Services inline autostart button
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const ServicesOpsView(),
          ),
        );
        await tester.pumpAndSettle();
        final autostartFinder = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>)
                  .value
                  .startsWith('service_inline_autostart_'),
        );
        expect(autostartFinder, findsAtLeastNWidgets(1));
        final autostartBtn = tester.widget<IconButton>(autostartFinder.first);
        expect(autostartBtn.onPressed, isNull);
        expect((autostartBtn.icon as Icon).color, isNull);
        final autostartIconElem = tester.element(
          find.descendant(
            of: autostartFinder.first,
            matching: find.byType(Icon),
          ),
        );
        expect(
          IconTheme.of(autostartIconElem).color,
          isNot(equals(autostartBtn.color)),
        );

        // 3c. Users & Groups delete buttons
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const UsersAndGroupsView(),
          ),
        );
        await tester.pumpAndSettle();
        final userRow = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>)
                  .value
                  .startsWith('account_user_row_'),
        );
        expect(userRow, findsAtLeastNWidgets(2));
        // Tap a non-builtin user row (the first row may be builtin `truenas_admin`)
        await tester.tap(userRow.last);
        await tester.pumpAndSettle();
        final delUserFinder = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>)
                  .value
                  .startsWith('account_delete_user_btn_'),
        );
        expect(delUserFinder, findsAtLeastNWidgets(1));
        final delUserBtn = tester.widget<TextButton>(delUserFinder.first);
        expect(delUserBtn.onPressed, isNull);
        for (final ic in tester.widgetList<Icon>(
          find.descendant(of: delUserFinder.first, matching: find.byType(Icon)),
        )) {
          expect(ic.color, isNull);
        }
        for (final t in tester.widgetList<Text>(
          find.descendant(of: delUserFinder.first, matching: find.byType(Text)),
        )) {
          expect(t.style?.color, isNull);
        }

        // 3d. NFS Share delete button
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const NfsAndBlockSharesView(),
          ),
        );
        await tester.pumpAndSettle();
        final nfsRow = find.byKey(const Key('nfs_row_1'));
        expect(nfsRow, findsOneWidget);
        await tester.tap(nfsRow);
        await tester.pumpAndSettle();
        final nfsDelFinder = find.byKey(const Key('nfs_delete_btn_1'));
        expect(nfsDelFinder, findsOneWidget);
        final nfsDelBtn = tester.widget<TextButton>(nfsDelFinder);
        expect(nfsDelBtn.onPressed, isNull);
        expect(
          tester
              .widget<Icon>(
                find.descendant(of: nfsDelFinder, matching: find.byType(Icon)),
              )
              .color,
          isNull,
        );

        // 3e. Data Protection delete button (Replication task)
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const DataProtectionHubView(
              focusSection: 'replication',
              focusTask: '1',
            ),
          ),
        );
        await tester.pumpAndSettle();
        final replDeleteBtnFinder = find.descendant(
          of: find.byKey(const Key('protection_card_replication')),
          matching: find.widgetWithText(TextButton, 'Delete'),
        );
        expect(replDeleteBtnFinder, findsAtLeastNWidgets(1));
        final replDeleteBtn =
            tester.widget<TextButton>(replDeleteBtnFinder.first);
        expect(replDeleteBtn.onPressed, isNull);
        expect(
          tester
              .widget<Icon>(
                find.descendant(
                  of: replDeleteBtnFinder.first,
                  matching: find.byType(Icon),
                ),
              )
              .color,
          isNull,
        );

        // 3f. LXC Delete button (outer section is initiallyExpanded: true; expand first card)
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const SingleChildScrollView(child: LxcContainersSection()),
          ),
        );
        await tester.pumpAndSettle();
        final lxcCard = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>)
                  .value
                  .startsWith('lxc_container_card_'),
        );
        expect(lxcCard, findsAtLeastNWidgets(1));
        await tester.tap(lxcCard.first);
        await tester.pumpAndSettle();
        final lxcDelFinder = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>).value.startsWith('lxc_delete_btn_'),
        );
        expect(lxcDelFinder, findsAtLeastNWidgets(1));
        final lxcDelBtn = tester.widget<OutlinedButton>(lxcDelFinder.first);
        expect(lxcDelBtn.onPressed, isNull);
        expect(
          tester
              .widget<Icon>(
                find.descendant(
                  of: lxcDelFinder.first,
                  matching: find.byType(Icon),
                ),
              )
              .color,
          isNull,
        );

        // 3g. Network static route delete button (scroll & expand static routes card)
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const NetworkOpsView(),
          ),
        );
        await tester.pumpAndSettle();
        final routesHeader = find.byKey(const Key('network_routes_card'));
        await tester.scrollUntilVisible(
          routesHeader,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(routesHeader);
        await tester.pumpAndSettle();
        final routeDelFinder = find.ancestor(
          of: find.byTooltip('Delete route'),
          matching: find.byType(IconButton),
        );
        expect(routeDelFinder, findsAtLeastNWidgets(1));
        final routeDelBtn = tester.widget<IconButton>(routeDelFinder.first);
        expect(routeDelBtn.onPressed, isNull);
        expect((routeDelBtn.icon as Icon).color, isNull);

        // 3h. ACME DNS authenticator delete button
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const SingleChildScrollView(
              child: TlsCertificatesAndAcmeCard(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final acmeDelFinder = find.byKey(const Key('acme_delete_auth_12'));
        expect(acmeDelFinder, findsOneWidget);
        final acmeDelBtn = tester.widget<IconButton>(acmeDelFinder);
        expect(acmeDelBtn.onPressed, isNull);
        expect((acmeDelBtn.icon as Icon).color, isNull);

        // 3i. Disabled SpaceMoreActionsMenu PopupMenuItem -> no ListTile, null child colors
        final space = h.dashVm.snapshot!.datasets.firstWhere(
          (d) => !d.guardrail.isReadOnly && d.smbShare != null,
        );
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: SpaceMoreActionsMenu(
              vm: h.dashVm,
              space: space,
              share: space.smbShare,
              snapshot: h.dashVm.snapshot,
              isSubdirectoryShare: false,
              hasSharingPoolVm: true,
              tooltip: 'More',
              timeMachineItemKey: const Key('test_tm_item'),
              familyCardItemKey: const Key('test_fc_item'),
              datasetEditItemKey: const Key('test_ds_item'),
              deleteItemKey: const Key('test_space_delete_item'),
              onOpenFamilyCard: () {},
              onDeleteSpace: () {},
              child: const Text('MoreMenuTrigger'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('MoreMenuTrigger'));
        await tester.pumpAndSettle();
        final deleteMenuItem = find.byKey(const Key('test_space_delete_item'));
        expect(deleteMenuItem, findsOneWidget);
        final menuWidget =
            tester.widget<PopupMenuItem<String>>(deleteMenuItem);
        expect(menuWidget.enabled, isFalse);
        expect(
          find.descendant(of: deleteMenuItem, matching: find.byType(ListTile)),
          findsNothing,
        );
        expect(
          tester
              .widget<Icon>(
                find.descendant(of: deleteMenuItem, matching: find.byType(Icon)),
              )
              .color,
          isNull,
        );
        expect(
          tester
              .widget<Text>(
                find.descendant(of: deleteMenuItem, matching: find.byType(Text)),
              )
              .style
              ?.color,
          isNull,
        );

        // Dismiss 3i menu route before pumping 3j on the same Navigator
        Navigator.of(tester.element(deleteMenuItem)).pop();
        await tester.pumpAndSettle();

        // 3j. Disabled Scenario PopupMenuItem ('Install New Instance') -> no ListTile
        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: h.providers,
            child: const AppCenterHub(
              isCompactMobile: false,
              initialTab: 'scenarios',
            ),
          ),
        );
        await tester.pumpAndSettle();
        final scenarioMore = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>)
                  .value
                  .startsWith('existing_app_more_'),
        );
        expect(scenarioMore, findsAtLeastNWidgets(1));
        await tester.ensureVisible(scenarioMore.first);
        await tester.pumpAndSettle();
        await tester.tap(scenarioMore.first);
        await tester.pumpAndSettle();
        final installAnotherItem = find.byWidgetPredicate(
          (w) =>
              w is PopupMenuItem<String> &&
              w.value == 'install_another',
        );
        expect(installAnotherItem, findsOneWidget);
        expect(
          tester.widget<PopupMenuItem<String>>(installAnotherItem).enabled,
          isFalse,
        );
        expect(
          find.descendant(
            of: installAnotherItem,
            matching: find.byType(ListTile),
          ),
          findsNothing,
        );
        await _teardownApp(tester);
      },
    );
  });

  group('4. Config Vault 3-State Exclusive Filter & 1-Tap Restore Auto-Expand', () {
    for (final viewport in [
      (label: 'Desktop 1280x800', size: const Size(1280, 800)),
      (label: 'Mobile 360x640', size: const Size(360, 640)),
    ]) {
      testWidgets(
        '${viewport.label}: Ignored filter isolates matching domain, auto-expands row (even with saved false persistence) for 1-tap Restore, resets cleanly to All, and disables Expand All on empty Review Only',
        (tester) async {
          tester.view.physicalSize = viewport.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final h = await tester.runAsync(() => _createHarness()) ??
              (throw StateError('Failed to create harness'));
          addTearDown(() => tester.runAsync(h.dispose));

          await tester.runAsync(() async {
            await h.dashVm.loadDeepAuditContext(forceRefresh: true);
            await h.dashVm.reloadConfigVault();
          });

          // Pre-persist collapsed=false for baseline:ups row to prove
          // Ignored view auto-expansion is never overridden by persisted state!
          h.prefsVm.setCardExpanded(
            'v173-test-srv::audit_row_baseline:ups',
            false,
          );

          await tester.pumpWidget(
            _wrapTestScaffold(
              providers: h.providers,
              child: const ConfigVaultPage(),
            ),
          );
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.byKey(const Key('audit_domain_protection')),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();

          // Verify manual collapse in All -> switching to Review Only auto-expands
          // warning domain (showing warning baseline:timemachine & hiding OK baseline:ups),
          // and re-tapping active Review Only chip is a no-op!
          final reviewOnlyChip =
              find.byKey(const Key('audit_only_warnings_chip'));
          final warningRow =
              find.byKey(const Key('audit_row_baseline:timemachine'));
          await tester.ensureVisible(
            find.byKey(const Key('audit_domain_protection')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('audit_domain_protection')));
          await tester.pumpAndSettle();
          expect(warningRow, findsNothing);
          await tester.ensureVisible(reviewOnlyChip);
          await tester.pumpAndSettle();
          await tester.tap(reviewOnlyChip);
          await tester.pumpAndSettle();
          expect(warningRow, findsOneWidget);
          expect(find.byKey(const Key('audit_row_baseline:ups')), findsNothing);
          await tester.ensureVisible(
            find.byKey(const Key('audit_domain_protection')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('audit_domain_protection')));
          await tester.pumpAndSettle();
          expect(warningRow, findsNothing);
          await tester.ensureVisible(reviewOnlyChip);
          await tester.pumpAndSettle();
          await tester.tap(reviewOnlyChip);
          await tester.pumpAndSettle();
          expect(warningRow, findsNothing);
          await tester.ensureVisible(
            find.byKey(const Key('audit_filter_all_chip')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('audit_filter_all_chip')));
          await tester.pumpAndSettle();

          // Ignore baseline:ups
          final upsRow = find.byKey(const Key('audit_row_baseline:ups'));
          await tester.ensureVisible(upsRow);
          await tester.pumpAndSettle();
          await tester.tap(upsRow);
          await tester.pumpAndSettle();

          final ignoreBtn =
              find.byKey(const Key('audit_ignore_btn_baseline:ups'));
          await tester.ensureVisible(ignoreBtn);
          await tester.pumpAndSettle();
          await tester.tap(ignoreBtn);
          await tester.pumpAndSettle();

          // Switch to Ignored (1) filter
          final ignoredChip =
              find.byKey(const Key('audit_show_ignored_chip'));
          expect(ignoredChip, findsOneWidget);
          await tester.ensureVisible(ignoredChip);
          await tester.pumpAndSettle();
          await tester.tap(ignoredChip);
          await tester.pumpAndSettle();

          // ONLY protection domain appears; all other 3 domains are hidden
          expect(
            find.byKey(const Key('audit_domain_protection')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('audit_domain_storage')), findsNothing);
          expect(find.byKey(const Key('audit_domain_security')), findsNothing);
          expect(find.byKey(const Key('audit_domain_runtime')), findsNothing);

          // Row is ALREADY auto-expanded with Restore button visible in 1 tap!
          final restoreBtn =
              find.byKey(const Key('audit_ignore_btn_baseline:ups'));
          expect(restoreBtn, findsOneWidget);
          await tester.ensureVisible(restoreBtn);
          await tester.pumpAndSettle();
          await tester.tap(restoreBtn);
          await tester.pumpAndSettle();

          // Filter reset cleanly back to All; Ignored chip disappeared
          expect(ignoredChip, findsNothing);
          final allChip = tester.widget<ChoiceChip>(
            find.byKey(const Key('audit_filter_all_chip')),
          );
          expect(allChip.selected, isTrue);
          expect(find.byKey(const Key('audit_domain_storage')), findsOneWidget);

          // Re-ignoring baseline:ups must NOT teleport back to Ignored tab!
          // (The row kept its expanded state from All view before ignoring.)
          await tester.ensureVisible(ignoreBtn);
          await tester.pumpAndSettle();
          await tester.tap(ignoreBtn);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<ChoiceChip>(
                  find.byKey(const Key('audit_filter_all_chip')),
                )
                .selected,
            isTrue,
          );

          // Ignore all remaining warnings (if any) so warnCount == 0, then
          // switch to Review Only and assert Expand All button is disabled!
          final remainingWarnings = h.dashVm.liveAuditReport!.baselineItems
              .where(
                (i) =>
                    !h.dashVm.ignoredAuditKeys.contains(i.targetKey) &&
                    i.changeType != ConfigDiffType.baselineOk,
              )
              .toList();
          for (final w in remainingWarnings) {
            await tester.runAsync(
              () => h.dashVm.toggleIgnoreAuditKey(w.targetKey),
            );
          }
          await tester.pumpAndSettle();

          await tester.ensureVisible(reviewOnlyChip);
          await tester.pumpAndSettle();
          await tester.tap(reviewOnlyChip);
          await tester.pumpAndSettle();

          final expandAllBtn = tester.widget<TextButton>(
            find.byKey(const Key('audit_expand_all_btn')),
          );
          expect(expandAllBtn.onPressed, isNull);
        },
      );
    }
  });

  group('5. Activity Center Structured Alert Routing & Task-Level Focus', () {
    test(
      'AlertDestinationResolver resolves 25+ TrueNAS classes & rejects false-positive substrings',
      () {
        AlertDto mk(
          String klass,
          String formatted, {
          String source = '',
          Object? args,
        }) =>
            AlertDto(
              uuid: 'u',
              level: 'WARNING',
              formatted: formatted,
              klass: klass,
              dismissed: false,
              source: source,
              args: args,
            );

        // AlertDto.fromJson preserves source & args + source fallback when klass is General
        final fromJsonAlert = AlertDto.fromJson({
          'uuid': 'wire-1',
          'level': 'WARNING',
          'klass': 'General',
          'source': 'VolumeStatus',
          'formatted': 'Pool status warning',
          'dismissed': false,
          'args': {'volume': 'pro-vault'},
        });
        expect(fromJsonAlert.source, 'VolumeStatus');
        expect(fromJsonAlert.args, {'volume': 'pro-vault'});
        final fromSourceDest =
            AlertDestinationResolver.resolve(fromJsonAlert)
                as RouteAlertDestination?;
        expect(fromSourceDest!.route, '/storage?tab=pools&pool=pro-vault');

        // System updates (never misrouted to /apps even when text contains "apply")
        final upd = AlertDestinationResolver.resolve(
          mk(
            'HasUpdate',
            'A new update is available. Apply it in System -> Update.',
          ),
        );
        expect(upd, isA<SheetAlertDestination>());
        expect(upd!.kind, AlertDestinationKind.systemUpdate);

        expect(
          AlertDestinationResolver.resolve(
            mk('General', 'A system update is available to apply.'),
          ),
          isA<SheetAlertDestination>(),
        );

        // App update fallback must NOT be misrouted to system update
        final fbAppUpd = AlertDestinationResolver.resolve(
          mk('General', 'An update is available for app jellyfin.'),
        );
        expect(fbAppUpd, isA<RouteAlertDestination>());
        expect(
          (fbAppUpd! as RouteAlertDestination).route,
          '/apps?tab=installed',
        );

        // Word-boundary false-positive traps -> must return null
        for (final trap in const [
          'Something happened during startup.',
          'Cannot map wrapper buffer.',
          'A certain condition occurred.',
          'Please apply the policy.',
        ]) {
          expect(
            AlertDestinationResolver.resolve(mk('General', trap)),
            isNull,
            reason: 'False-positive trap should resolve to null: "$trap"',
          );
        }

        // Data protection (even when task name mentions "pool" and "zfs" AND HTML
        // contains quoted attributes like href="..." before the real quoted task name!)
        final repl = AlertDestinationResolver.resolve(
          mk(
            'ReplicationSuccess',
            '<a href="https://docs.truenas.com/scale">Info</a> Replication <b>"pool/zfs - backup/zfs"</b> succeeded.<br/>Done.',
          ),
        ) as RouteAlertDestination?;
        expect(repl, isNotNull);
        expect(repl!.kind, AlertDestinationKind.protectionReplication);
        final replUri = Uri.parse(repl.route);
        expect(replUri.path, '/storage');
        expect(replUri.queryParameters['tab'], 'protection');
        expect(replUri.queryParameters['section'], 'replication');
        expect(replUri.queryParameters['task'], 'pool/zfs - backup/zfs');

        final cs = AlertDestinationResolver.resolve(
          mk(
            'CloudSyncTaskFailed',
            'Cloud sync failed',
            args: {'name': 'B2 Photos'},
          ),
        ) as RouteAlertDestination?;
        expect(cs!.route, contains('section=cloudsync'));
        expect(Uri.parse(cs.route).queryParameters['task'], 'B2 Photos');

        final cb = AlertDestinationResolver.resolve(
          mk(
            'CloudBackupTaskFailed',
            'Restic failed',
            args: {'description': 'Restic Vault'},
          ),
        ) as RouteAlertDestination?;
        expect(cb!.route, contains('section=cloudbackup'));

        final rs = AlertDestinationResolver.resolve(
          mk('RsyncTaskFailed', 'Rsync failed', args: {'id': 1}),
        ) as RouteAlertDestination?;
        expect(rs!.route, contains('section=rsync'));
        expect(Uri.parse(rs.route).queryParameters['task'], '1');

        final snap = AlertDestinationResolver.resolve(
          mk(
            'PeriodicSnapshotTaskFailed',
            'Snapshot failed for "tank/photos"',
          ),
        ) as RouteAlertDestination?;
        expect(snap!.route, contains('section=snapshots'));

        // BootPool BEFORE generic Pool*
        final bootPool = AlertDestinationResolver.resolve(
          mk('BootPoolStatus', 'Boot pool status is DEGRADED'),
        ) as RouteAlertDestination?;
        expect(bootPool!.route, '/system?tab=automation');

        // Real TrueNAS 25.10 VolumeStatus uses args['volume'] (including common name 'data')
        final vol = AlertDestinationResolver.resolve(
          mk(
            'VolumeStatus',
            'Pool tank state is DEGRADED',
            args: {'volume': 'tank'},
          ),
        ) as RouteAlertDestination?;
        expect(vol!.route, '/storage?tab=pools&pool=tank');

        final volData = AlertDestinationResolver.resolve(
          mk(
            'VolumeStatus',
            'Pool data state is DEGRADED',
            args: {'volume': 'data'},
          ),
        ) as RouteAlertDestination?;
        expect(volData!.route, '/storage?tab=pools&pool=data');

        // Disk / SMART / NVMe bare non-Map args must NOT leak device names as &pool=
        final smartDisk = AlertDestinationResolver.resolve(
          mk(
            'SMART',
            'Device: /dev/sda [SAT], 2 unreadable sectors.',
            args: ['/dev/sda', '2 unreadable'],
          ),
        ) as RouteAlertDestination?;
        expect(smartDisk!.route, '/storage?tab=pools');

        final nvmeDisk = AlertDestinationResolver.resolve(
          mk('NvmeSpareLow', 'NVMe spare capacity low', args: 'nvme0n1'),
        ) as RouteAlertDestination?;
        expect(nvmeDisk!.route, '/storage?tab=pools');

        final quotedStopPool = AlertDestinationResolver.resolve(
          mk('PoolStatus', 'Pool "status" check failed.'),
        ) as RouteAlertDestination?;
        expect(quotedStopPool!.route, '/storage?tab=pools');

        // Unrecognized klass falls back to structured source before returning null
        final srcFallback = AlertDestinationResolver.resolve(
          mk('BatteryLow', 'UPS battery critical', source: 'UPS'),
        ) as RouteAlertDestination?;
        expect(srcFallback!.route, '/system?tab=notifications');

        // RsyncTaskFailed with args['path'] extracts path as task hint
        final rsyncPath = AlertDestinationResolver.resolve(
          mk('RsyncTaskFailed', 'Rsync task failed', args: {'path': '/mnt/tank/docs'}),
        ) as RouteAlertDestination?;
        expect(Uri.parse(rsyncPath!.route).queryParameters['task'], '/mnt/tank/docs');

        // Reversed fallback wording ('update ... TrueNAS') still routes to System Update
        // while TrueNAS app update stays on /apps?tab=installed
        expect(
          AlertDestinationResolver.resolve(
            mk('General', 'An update is available for TrueNAS SCALE 25.10.2.'),
          ),
          isA<SheetAlertDestination>(),
        );
        expect(
          (AlertDestinationResolver.resolve(
            mk('General', 'An update is available for TrueNAS app jellyfin.'),
          )! as RouteAlertDestination)
              .route,
          '/apps?tab=installed',
        );

        // Catalog BEFORE App*
        final cat = AlertDestinationResolver.resolve(
          mk('AppCatalogSyncFailed', 'Failed to sync catalog'),
        ) as RouteAlertDestination?;
        expect(cat!.route, '/apps?tab=marketplace');

        // AppUpdate extracts validated app name; invalid error string is omitted
        final appUpd = AlertDestinationResolver.resolve(
          mk(
            'AppUpdate',
            'An update is available for "jellyfin".',
            args: {'app': 'jellyfin'},
          ),
        ) as RouteAlertDestination?;
        expect(appUpd!.route, '/apps?tab=installed&app=jellyfin');

        final appErr = AlertDestinationResolver.resolve(
          mk('AppStartFailed', 'Failed with "Connection timed out"'),
        ) as RouteAlertDestination?;
        expect(appErr!.route, '/apps?tab=installed');

        // Shares, accounts, virtualization, system ops
        expect(
          (AlertDestinationResolver.resolve(mk('ISCSIPortalIP', 'iSCSI'))!
                  as RouteAlertDestination)
              .route,
          '/spaces?tab=nfs',
        );
        expect(
          (AlertDestinationResolver.resolve(mk('NFSBlocked', 'NFS'))!
                  as RouteAlertDestination)
              .route,
          '/spaces?tab=nfs',
        );
        expect(
          (AlertDestinationResolver.resolve(mk('TimeMachineShare', 'TM'))!
                  as RouteAlertDestination)
              .route,
          '/spaces?tab=smb',
        );
        expect(
          (AlertDestinationResolver.resolve(
            mk('ActiveDirectoryDomainBind', 'AD'),
          )! as RouteAlertDestination)
              .route,
          '/spaces?tab=accounts',
        );
        expect(
          (AlertDestinationResolver.resolve(mk('VMStartFailed', 'VM'))!
                  as RouteAlertDestination)
              .route,
          '/virtualization',
        );
        expect(
          (AlertDestinationResolver.resolve(mk('NTPHealthCheck', 'NTP'))!
                  as RouteAlertDestination)
              .route,
          '/system?tab=general',
        );
        expect(
          (AlertDestinationResolver.resolve(mk('UPSOnline', 'UPS'))!
                  as RouteAlertDestination)
              .route,
          '/system?tab=notifications',
        );
        expect(
          (AlertDestinationResolver.resolve(mk('NetworkLinkDown', 'ix0 down'))!
                  as RouteAlertDestination)
              .route,
          '/system?tab=network',
        );
        expect(
          (AlertDestinationResolver.resolve(
            mk('CertificateIsExpiring', 'Cert'),
          )! as RouteAlertDestination)
              .route,
          '/system?tab=security',
        );
        expect(
          (AlertDestinationResolver.resolve(
            mk('SSHLoginFailures', 'Brute force'),
          )! as RouteAlertDestination)
              .route,
          '/system?tab=audit',
        );
        expect(
          (AlertDestinationResolver.resolve(mk('ServiceFailed', 'Service'))!
                  as RouteAlertDestination)
              .route,
          '/system?tab=services',
        );

        // Single-winner task matcher edge cases (W8)
        final tasks = [
          (
            id: 1,
            candidates: [
              'pro-vault -> tank local backup',
              'pro-vault/corp-ad -> tank/backups/pro-vault',
            ],
          ),
          (id: 2, candidates: ['tank/vol1']),
        ];
        expect(
          AlertDestinationResolver.resolveBestMatchingTaskId(
            focusTask: '1',
            tasks: tasks,
          ),
          1,
        );
        expect(
          AlertDestinationResolver.resolveBestMatchingTaskId(
            focusTask: '99',
            tasks: tasks,
          ),
          isNull,
        );
        expect(
          AlertDestinationResolver.resolveBestMatchingTaskId(
            focusTask: 'pro-vault - tank local backup',
            tasks: tasks,
          ),
          1,
        );
        expect(
          AlertDestinationResolver.resolveBestMatchingTaskId(
            focusTask: 'ta',
            tasks: tasks,
          ),
          isNull,
        );
      },
    );

    testWidgets(
      'Desktop E2E: HasUpdate alert opens SystemUpdateStatusSheet; ReplicationSuccess alert routes to Storage > Protection > Replication & expands matching task (including same-URL re-tap)',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = errors.add;
        try {
          final h = await tester.runAsync(() => _createHarness()) ??
              (throw StateError('Failed to create harness'));
          addTearDown(() => tester.runAsync(h.dispose));

          h.server.state.alerts
            ..clear()
            ..addAll([
              {
                'uuid': 'alert-has-update',
                'level': 'INFO',
                'klass': 'HasUpdate',
                'formatted':
                    'A system update is available. Go to System -> Update to apply.',
                'dismissed': false,
                'datetime': {r'$date': DateTime.now().millisecondsSinceEpoch},
              },
              {
                'uuid': 'alert-repl-ok',
                'level': 'INFO',
                'klass': 'ReplicationSuccess',
                'formatted':
                    'Replication "pro-vault - tank local backup" succeeded.',
                'dismissed': false,
                'datetime': {r'$date': DateTime.now().millisecondsSinceEpoch},
              },
            ]);
          await tester.runAsync(() => h.dashVm.refresh(forceRefresh: true));

          final router = createPoolDeckRouter(
            connectionViewModel: h.connVm,
            formFactor: UiFormFactor.desktop,
            initialLocation: '/overview',
          );
          addTearDown(router.dispose);

          await tester.pumpWidget(
            MultiProvider(
              providers: h.providers,
              child: MaterialApp.router(
                locale: const Locale('en'),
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
                routerConfig: router,
              ),
            ),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('global_alerts_drawer_btn')),
          );
          await tester.pump(const Duration(milliseconds: 200));

          // 1. Open Activity Center -> verify specific destination labels -> tap HasUpdate
          await tester.tap(find.byKey(const Key('global_alerts_drawer_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('drawer_alert_card_alert-has-update')),
          );
          expect(
            find.byKey(const Key('drawer_alert_dest_alert-has-update')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('drawer_alert_dest_alert-repl-ok')),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(const Key('drawer_alert_card_alert-has-update')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('system_update_status_sheet')),
          );
          expect(
            find.byKey(const Key('system_update_status_sheet')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('global_alerts_drawer_body')),
            findsNothing,
          );

          await tester.tap(
            find.descendant(
              of: find.byKey(const Key('system_update_status_sheet')),
              matching: find.byIcon(Icons.close_rounded),
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));

          // 2. Tap ReplicationSuccess -> Storage > Protection > Replication > repl_row_1 expanded
          await tester.tap(find.byKey(const Key('global_alerts_drawer_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('drawer_alert_card_alert-repl-ok')),
          );
          await tester.tap(
            find.byKey(const Key('drawer_alert_card_alert-repl-ok')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('repl_run_btn_1')),
          );
          expect(
            find.byKey(const Key('protection_card_replication')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('repl_run_btn_1')), findsOneWidget);

          // 3. Collapse repl_row_1 locally, re-tap SAME alert -> focusNonce re-expands!
          await tester.ensureVisible(find.byKey(const Key('repl_row_1')));
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(find.byKey(const Key('repl_row_1')));
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.byKey(const Key('repl_run_btn_1')), findsNothing);

          await tester.tap(find.byKey(const Key('global_alerts_drawer_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('drawer_alert_card_alert-repl-ok')),
          );
          await tester.tap(
            find.byKey(const Key('drawer_alert_card_alert-repl-ok')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('repl_run_btn_1')),
          );
          expect(find.byKey(const Key('repl_run_btn_1')), findsOneWidget);

          await _teardownApp(tester);
        } finally {
          FlutterError.onError = prev;
        }
        expect(errors, isEmpty, reason: 'Desktop E2E errors: $errors');
      },
    );

    testWidgets(
      'Mobile 390x844 E2E: ReplicationSuccess alert navigates to Storage > Protection & expands matching repl_row_1 without PageView interference',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = errors.add;
        try {
          final h = await tester.runAsync(() => _createHarness()) ??
              (throw StateError('Failed to create harness'));
          addTearDown(() => tester.runAsync(h.dispose));

          h.server.state.alerts
            ..clear()
            ..addAll([
              {
                'uuid': 'mob-repl-ok',
                'level': 'INFO',
                'klass': 'ReplicationSuccess',
                'formatted':
                    'Replication "pro-vault - tank local backup" succeeded.',
                'dismissed': false,
                'datetime': {r'$date': DateTime.now().millisecondsSinceEpoch},
              },
              {
                'uuid': 'mob-app-upd',
                'level': 'INFO',
                'klass': 'AppUpdate',
                'formatted': 'An update is available for "immich" application.',
                'args': {'app': 'immich'},
                'dismissed': false,
                'datetime': {r'$date': DateTime.now().millisecondsSinceEpoch},
              },
              {
                'uuid': 'mob-app-gen',
                'level': 'WARNING',
                'klass': 'DockerDaemon',
                'formatted': 'Docker engine restarted.',
                'dismissed': false,
                'datetime': {r'$date': DateTime.now().millisecondsSinceEpoch},
              },
            ]);
          await tester.runAsync(() => h.dashVm.refresh(forceRefresh: true));

          final router = createPoolDeckRouter(
            connectionViewModel: h.connVm,
            formFactor: UiFormFactor.mobile,
            initialLocation: '/overview',
          );
          addTearDown(router.dispose);

          await tester.pumpWidget(
            MultiProvider(
              providers: h.providers,
              child: MaterialApp.router(
                locale: const Locale('en'),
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
                routerConfig: router,
              ),
            ),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('global_alerts_drawer_btn')),
          );
          await tester.pump(const Duration(milliseconds: 200));

          await tester.tap(find.byKey(const Key('global_alerts_drawer_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('drawer_alert_card_mob-repl-ok')),
          );
          await tester.pump(const Duration(milliseconds: 400));
          await tester.ensureVisible(
            find.byKey(const Key('drawer_alert_card_mob-repl-ok')),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(
            find.byKey(const Key('drawer_alert_card_mob-repl-ok')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('repl_run_btn_1')),
          );
          expect(
            find.byKey(const Key('protection_card_replication')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('repl_run_btn_1')), findsOneWidget);

          // MobileAppsPage focusApp parity + clearing stale search on generic /apps?tab=installed
          await tester.tap(find.byKey(const Key('global_alerts_drawer_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('drawer_alert_card_mob-app-upd')),
          );
          await tester.pump(const Duration(milliseconds: 400));
          await tester.ensureVisible(
            find.byKey(const Key('drawer_alert_card_mob-app-upd')),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(
            find.byKey(const Key('drawer_alert_card_mob-app-upd')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('installed_apps_search_field')),
          );
          final searchField = tester.widget<TextField>(
            find.byKey(const Key('installed_apps_search_field')),
          );
          expect(searchField.controller?.text, 'immich');

          // Generic Docker alert -> clears stale 'immich' search!
          await tester.tap(find.byKey(const Key('global_alerts_drawer_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('drawer_alert_card_mob-app-gen')),
          );
          await tester.pump(const Duration(milliseconds: 400));
          await tester.ensureVisible(
            find.byKey(const Key('drawer_alert_card_mob-app-gen')),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(
            find.byKey(const Key('drawer_alert_card_mob-app-gen')),
          );
          await tester.pump(const Duration(milliseconds: 300));
          expect(searchField.controller?.text, isEmpty);

          await _teardownApp(tester);
        } finally {
          FlutterError.onError = prev;
        }
        expect(errors, isEmpty, reason: 'Mobile E2E errors: $errors');
      },
    );

    testWidgets(
      'AppCenterHub resets stale installedFilter=stopped when alert focuses a running app',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final h = await tester.runAsync(() => _createHarness()) ??
            (throw StateError('Failed to create harness'));
        addTearDown(() => tester.runAsync(h.dispose));

        for (var i = 1; i <= 3; i++) {
          h.server.state.apps.add({
            'name': 'extra-app-$i',
            'id': 'extra-app-$i',
            'state': i == 1 ? 'STOPPED' : 'RUNNING',
            'human_version': '1.0.0',
            'upgrade_available': false,
            'portals': <String, dynamic>{},
            'active_workloads': {'used_ports': <dynamic>[]},
          });
        }
        await tester.runAsync(() => h.dashVm.refresh(forceRefresh: true));

        Widget buildHub({String? tab, String? focusApp, Object? nonce}) =>
            _wrapTestScaffold(
              providers: h.providers,
              child: AppCenterHub(
                isCompactMobile: false,
                initialTab: tab,
                focusApp: focusApp,
                focusNonce: nonce,
              ),
            );

        await tester.pumpWidget(buildHub(tab: 'installed'));
        await tester.pumpAndSettle();

        final runningApp =
            h.dashVm.snapshot!.installedApps.firstWhere((a) => a.isRunning);
        await tester.tap(find.byKey(const Key('installed_apps_filter_stopped')));
        await tester.pumpAndSettle();
        expect(find.byKey(Key('app_state_${runningApp.name}')), findsNothing);

        await tester.pumpWidget(
          buildHub(tab: 'installed', focusApp: runningApp.name, nonce: 1),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(Key('app_state_${runningApp.name}')), findsOneWidget);
      },
    );

    testWidgets(
      'Rapid double-tap on HasUpdate alert under real animations opens SystemUpdateStatusSheet cleanly once',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = errors.add;
        try {
          final h = await tester.runAsync(() => _createHarness()) ??
              (throw StateError('Failed to create harness'));
          addTearDown(() => tester.runAsync(h.dispose));

          h.server.state.alerts
            ..clear()
            ..add({
              'uuid': 'upd-double-tap',
              'level': 'INFO',
              'klass': 'HasUpdate',
              'formatted': 'A system update is available.',
              'dismissed': false,
              'datetime': {r'$date': DateTime.now().millisecondsSinceEpoch},
            });
          await tester.runAsync(() => h.dashVm.refresh(forceRefresh: true));

          final router = createPoolDeckRouter(
            connectionViewModel: h.connVm,
            formFactor: UiFormFactor.desktop,
            initialLocation: '/overview',
          );
          addTearDown(router.dispose);

          await tester.pumpWidget(
            MultiProvider(
              providers: h.providers,
              child: MaterialApp.router(
                locale: const Locale('en'),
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
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('global_alerts_drawer_btn')),
          );
          await tester.tap(find.byKey(const Key('global_alerts_drawer_btn')));
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 50));
          }

          final card =
              find.byKey(const Key('drawer_alert_card_upd-double-tap'));
          expect(card, findsOneWidget);
          await tester.tap(card);
          await tester.pump(const Duration(milliseconds: 20));
          await tester.tap(card, warnIfMissed: false);
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 50));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
          }

          expect(
            find.byKey(const Key('system_update_status_sheet')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('global_alerts_drawer_body')),
            findsNothing,
          );
          await _teardownApp(tester);
        } finally {
          FlutterError.onError = prev;
        }
        expect(errors, isEmpty, reason: 'Real-animation double-tap errors: $errors');
      },
    );

    testWidgets(
      'Live PoolDeckApp window resize across 900dp preserves protection section & task query params',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore();

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault,
            prefsStoreOverride: prefsStore,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );
        final demoBtn = find.byKey(const Key('welcome_branch_try_demo'));
        await _pumpUntilFound(tester, demoBtn);
        expect(demoBtn, findsOneWidget);
        await tester.tap(demoBtn);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('global_alerts_drawer_btn')),
          maxTries: 100,
        );

        final ctx =
            tester.element(find.byKey(const Key('global_alerts_drawer_btn')));
        final targetRoute = Uri(
          path: '/storage',
          queryParameters: const {
            'tab': 'protection',
            'section': 'replication',
            'task': 'pro-vault - tank local backup',
          },
        ).toString();
        GoRouter.of(ctx).go(targetRoute);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('repl_run_btn_1')),
          maxTries: 80,
        );
        expect(find.byKey(const Key('repl_run_btn_1')), findsOneWidget);

        // Desktop -> Mobile resize across 900dp preserves `/storage?tab=protection`
        // natively inside MobileStoragePage without tearing down the router.
        tester.view.physicalSize = const Size(390, 844);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('mobile_server_switcher_btn')),
          maxTries: 80,
        );
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('repl_run_btn_1')),
          maxTries: 80,
        );
        expect(
          find.byKey(const Key('mobile_server_switcher_btn')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('repl_run_btn_1')), findsOneWidget);

        // Mobile -> Desktop resize across 900dp
        tester.view.physicalSize = const Size(1280, 800);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('desktop_storage_tab_selector')),
          maxTries: 80,
        );
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('repl_run_btn_1')),
          maxTries: 80,
        );
        expect(find.byKey(const Key('repl_run_btn_1')), findsOneWidget);

        await _teardownApp(tester);
      },
    );

    testWidgets(
      'Disabled IconButton inside ListTile.trailing resolves to M3 38% disabled gray under both AppTheme.light and AppTheme.dark',
      (tester) async {
        for (final theme in [
          PoolDeckTheme.light(compactPro: true),
          PoolDeckTheme.dark(compactPro: true),
        ]) {
          Color? resolvedDisabledIconColor;
          Color? resolvedEnabledIconColor;
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Column(
                  children: [
                    ListTile(
                      title: const Text('Disabled Trailing'),
                      trailing: IconButton(
                        color: theme
                            .extension<PoolDeckSemanticColors>()!
                            .critical,
                        onPressed: null,
                        icon: Builder(
                          builder: (ctx) {
                            resolvedDisabledIconColor =
                                IconTheme.of(ctx).color;
                            return const Icon(Icons.delete_outline_rounded);
                          },
                        ),
                      ),
                    ),
                    ListTile(
                      title: const Text('Enabled Trailing'),
                      trailing: IconButton(
                        color: theme
                            .extension<PoolDeckSemanticColors>()!
                            .critical,
                        onPressed: () {},
                        icon: Builder(
                          builder: (ctx) {
                            resolvedEnabledIconColor = IconTheme.of(ctx).color;
                            return const Icon(Icons.delete_outline_rounded);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final expectedDisabled =
              theme.colorScheme.onSurface.withValues(alpha: 0.38);
          final expectedEnabled =
              theme.extension<PoolDeckSemanticColors>()!.critical;
          expect(
            resolvedDisabledIconColor,
            equals(expectedDisabled),
            reason:
                'ListTile must NOT override disabled IconButton color to opaque onSurfaceVariant (${theme.brightness})',
          );
          expect(
            resolvedEnabledIconColor,
            equals(expectedEnabled),
            reason:
                'Enabled IconButton inside ListTile must still preserve its explicit semantic color (${theme.brightness})',
          );
        }
      },
    );

    testWidgets(
      'PoolDeckPrivacyPolicyTile opens PRIVACY.md and falls back to clipboard snackbar on launch failure',
      (tester) async {
        final openedUris = <Uri>[];
        final copiedTexts = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              final text = (call.arguments as Map?)?['text']?.toString();
              if (text != null) copiedTexts.add(text);
              return null;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null),
        );

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Column(
                children: [
                  PoolDeckPrivacyPolicyTile(
                    key: const Key('privacy_ok_tile'),
                    onOpenUrl: (uri) async {
                      openedUris.add(uri);
                      return true;
                    },
                  ),
                  PoolDeckPrivacyPolicyTile(
                    key: const Key('privacy_fail_tile'),
                    onOpenUrl: (_) async => false,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('privacy_ok_tile')));
        await tester.pumpAndSettle();
        expect(openedUris, [PoolDeckPrivacyPolicyTile.privacyPolicyUri]);

        await tester.tap(find.byKey(const Key('privacy_fail_tile')));
        await tester.pumpAndSettle();
        expect(
          copiedTexts,
          [PoolDeckPrivacyPolicyTile.privacyPolicyUri.toString()],
        );
        expect(find.byType(SnackBar), findsOneWidget);
      },
    );

    testWidgets(
      'Mobile showPoolDeckActionSheet reserves system bottom navigation bar padding when keyboard is hidden',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        tester.view.padding = const FakeViewPadding(bottom: 48);
        tester.view.viewPadding = const FakeViewPadding(bottom: 48);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  key: const Key('open_e2e_sheet_btn'),
                  onPressed: () => showPoolDeckActionSheet<void>(
                    context: ctx,
                    builder: (_) => const SizedBox(
                      key: Key('e2e_sheet_inner'),
                      height: 120,
                      child: Text('Sheet Body'),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_e2e_sheet_btn')));
        await tester.pumpAndSettle();

        final innerRect = tester.getRect(find.byKey(const Key('e2e_sheet_inner')));
        expect(
          innerRect.bottom,
          lessThanOrEqualTo(844 - 48),
          reason:
              'Mobile modal bottom sheet must clear the 48dp Android Edge-to-Edge navigation bar',
        );
      },
    );
  });
}
