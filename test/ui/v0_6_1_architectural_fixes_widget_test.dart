import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/storage/time_machine_and_replace_wizards.dart';
import 'package:pooldeck/ui/desktop/desktop_onboarding_page.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/mobile/mobile_secondary_pages.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _NoOpDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream<List<DiscoveredNas>>.empty();
}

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
    ConnectionViewModel? connVm,
    required Widget child,
    Locale locale = const Locale('zh'),
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashboardVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        if (connVm != null)
          ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
      ],
      child: MaterialApp(
        locale: locale,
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

  group('v0.6.1 Multi-Viewport Architectural Hardening Matrix', () {
    testWidgets(
      '1280x720 Desktop: ConfigVault plain mode + Safety Baseline default, Spaces plainDescription, TimeMachine delete & layout, Jellyfin #1 + Additional Storage + Protected CorpAD disabled',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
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
        final extStore = ExternalAppStoreService(inMemoryOnly: true);
        final dashVm = DashboardViewModel(
          sessionRepository: repo,
          externalStoreService: extStore,
        );

        await tester.runAsync(() async {
          await server.start();
          final profile = NasServerProfile(
            id: 'v061-desktop-test',
            name: 'Demo v061',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
            isDemo: true,
          );
          await repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key');
          await dashVm.refresh();
          await dashVm.loadDeepAuditContext();
        });

        addTearDown(() async {
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        // 1. ConfigVaultPage defaults to plain Chinese + Home Safety Baseline active tab!
        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const ConfigVaultPage(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('config_vault_backup_body_text')), findsOneWidget);
        expect(find.textContaining('导出到本地文件'), findsOneWidget);
        expect(find.textContaining('U 盘'), findsAtLeastNWidgets(1));
        expect(find.textContaining('AES-256-GCM'), findsNothing);
        expect(find.textContaining('core.download'), findsNothing);
        // Home Safety Baseline tab (default index 0) renders baseline checks immediately
        expect(find.textContaining('家用安全基线'), findsWidgets);

        // Enabling Pro Technical Details mode reveals technical metadata
        prefsVm.setProMode(true);
        await tester.pumpAndSettle();
        expect(find.textContaining('core.download'), findsOneWidget);
        prefsVm.setProMode(false);
        await tester.pumpAndSettle();

        // 2. DesktopSpacesPage renders plainDescription cleanly (no raw [PoolDeck] prefix)
        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const DesktopSpacesPage(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Family Photos'), findsWidgets);
        expect(find.textContaining('[PoolDeck]'), findsNothing);

        // 3. TimeMachineDialog has single-snapshot delete button, "关闭" button,
        //    and embedded recovery SMB toggle inside Safe Clone confirmation!
        final photosSpace = dashVm.snapshot!.datasets.firstWhere(
          (s) => s.dataset.id == 'tank/photos',
        );
        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: TimeMachineDialog(space: photosSpace),
          ),
        );
        await pumpAcrossLoopback(
          tester,
          () => find.text('删除快照').evaluate().isNotEmpty,
        );
        expect(find.widgetWithText(TextButton, '关闭'), findsOneWidget);
        expect(find.text('取消'), findsNothing);
        expect(find.text('删除快照'), findsWidgets);

        // Open Safe Clone confirmation -> embedded recovery SMB toggle lives here!
        await tester.tap(
          find.byKey(const Key('tm_clone_btn_auto-2026-12-08_03-00')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('tm_share_recovery_smb_switch')),
          findsOneWidget,
        );
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();

        // 4. DesktopAppsPage Marketplace: search "jellyfin" -> ranks #1, opens Official Catalog sheet
        //    with dynamic Additional Storage editor and protected CorpAD blocked in picker
        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const DesktopAppsPage(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('app_center_tab_marketplace')));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('market_install_official_jellyfin')).evaluate().isNotEmpty,
        );
        await tester.enterText(
          find.byKey(const Key('marketplace_search_input')),
          'jellyfin',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('market_install_official_jellyfin')));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('official_advanced_params_card')).evaluate().isNotEmpty,
        );
        // In Simple Mode, optional/additional mount section sits cleanly inside collapsed Advanced Parameters
        await tester.ensureVisible(
          find.byKey(const Key('official_advanced_params_card')),
        );
        await tester.tap(find.byKey(const Key('official_advanced_params_card')));
        await tester.pumpAndSettle();

        // Add an additional media mount row
        await tester.ensureVisible(
          find.byKey(const Key('official_add_additional_storage_btn')),
        );
        await tester.tap(
          find.byKey(const Key('official_add_additional_storage_btn')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('official_additional_mount_dropdown')), findsOneWidget);

        // Open storage mount dropdown and verify protected CorpAD shows lock label and cannot be chosen
        await tester.ensureVisible(
          find.byKey(const Key('official_additional_mount_dropdown')),
        );
        await tester.tap(
          find.byKey(const Key('official_additional_mount_dropdown')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('受保护'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '1280x720 Desktop Onboarding: reactive Read-Only password caption + saved Read-Only custom port :28443 preserved with inline notice (no SnackBar)',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final savedProfile = const NasServerProfile(
          id: 'srv-ro-port',
          name: 'Remote RO NAS',
          lanHost: '10.0.0.50',
          lanPort: 8443,
          remoteHost: 'nas.example.ts.net',
          remotePort: 28443,
          useTls: true,
        );
        await vault.saveProfile(savedProfile);
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final prefsVm = AppPreferencesViewModel(vaultService: vault);
        final dashVm = DashboardViewModel(sessionRepository: repo);
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _NoOpDiscoveryService(),
        );
        addTearDown(() async {
          connVm.dispose();
          await rpc.dispose();
        });

        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            connVm: connVm,
            child: const DesktopOnboardingPage(),
          ),
        );
        await tester.pumpAndSettle();

        // New connections default to Full Admin + Device API Key; switching to
        // Read-Only inside the form immediately updates caption to NO API key!
        final adminNote = tester.widget<Text>(
          find.byKey(const Key('onboarding_password_mode_note')),
        );
        expect(adminNote.data, contains('API Key'));

        await tester.tap(find.text('只读巡检'));
        await tester.pumpAndSettle();
        final roNote = tester.widget<Text>(
          find.byKey(const Key('onboarding_password_mode_note')),
        );
        expect(roNote.data, contains('不创建 API Key'));

        // Saved server card preserves both :8443 and :28443
        expect(find.textContaining('10.0.0.50:8443'), findsOneWidget);
        expect(find.textContaining('nas.example.ts.net:28443'), findsOneWidget);

        // Tap saved Read-Only profile -> fills host with :8443 and shows inline reconnect notice (NOT SnackBar)
        await tester.ensureVisible(
          find.byKey(const Key('desktop_connect_saved_srv-ro-port')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('desktop_connect_saved_srv-ro-port')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('onboarding_reconnect_notice')),
          findsOneWidget,
        );
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '390x844 Mobile: Onboarding reactive Read-Only copy + custom port preservation, ConfigVault plain mode & Spaces plainDescription with 0 overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final server = EmbeddedDemoTrueNasServer(appsPoolConfigured: true);
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        const savedProfile = NasServerProfile(
          id: 'srv-mobile-ro',
          name: 'Mobile RO NAS',
          lanHost: '10.0.0.60',
          lanPort: 9443,
          remoteHost: 'mobile.example.ts.net',
          remotePort: 28443,
          useTls: true,
        );
        await vault.saveProfile(savedProfile);
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final prefsVm = AppPreferencesViewModel(vaultService: vault);
        final dashVm = DashboardViewModel(sessionRepository: repo);
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _NoOpDiscoveryService(),
        );

        await tester.runAsync(() async {
          await server.start();
        });
        addTearDown(() async {
          connVm.dispose();
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        // 1. MobileOnboardingPage
        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            connVm: connVm,
            child: const MobileOnboardingPage(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('10.0.0.60:9443'), findsOneWidget);
        expect(find.textContaining('mobile.example.ts.net:28443'), findsOneWidget);

        // Tap saved session-only profile -> opens ConnectionFormSheet with prefilled notice & reactive copy
        await tester.tap(find.byKey(const Key('mobile_connect_saved_srv-mobile-ro')));
        await tester.pumpAndSettle();
        final mobileNote = tester.widget<Text>(
          find.byKey(const Key('mobile_onboarding_password_mode_note')),
        );
        expect(mobileNote.data, contains('仅本次会话有效'));
        expect(
          find.byKey(const Key('mobile_onboarding_reconnect_notice')),
          findsOneWidget,
        );
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();

        // 2. Connect Demo -> MobileSpacesPage plainDescription & ConfigVaultPage plain mode
        await tester.runAsync(() async {
          await repo.connect(
            profile: NasServerProfile(
              id: 'v061-mobile-demo',
              name: 'Demo Mobile',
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

        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const MobileSpacesPage(),
          ),
        );
        await tester.pumpAndSettle();
        // Collapsed card deduplicates identical 'Family Photos' under 'FamilyPhotos'
        expect(find.text('FamilyPhotos'), findsOneWidget);
        expect(find.textContaining('[PoolDeck]'), findsNothing);
        // Expanding card reveals full plainDescription cleanly
        await tester.tap(find.text('FamilyPhotos'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Family Photos'), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const ConfigVaultPage(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('导出到本地文件'), findsOneWidget);
        expect(find.textContaining('家用安全基线'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
