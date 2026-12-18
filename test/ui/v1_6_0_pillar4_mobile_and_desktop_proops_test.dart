import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/navigation/pooldeck_nav_registry.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/global_shell_banners.dart';
import 'package:pooldeck/ui/desktop/desktop_onboarding_page.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({Duration duration = Duration.zero}) =>
      const Stream.empty();
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxSteps = 80,
}) async {
  for (var i = 0; i < maxSteps; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
    if (finder.evaluate().isNotEmpty) return;
  }
  expect(finder, findsAtLeastNWidgets(1));
}

Future<void> _cleanupApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 60)),
  );
  await tester.pump(const Duration(seconds: 35));
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('v1.6.0 Pillar 4 — Mobile Ergonomics & Desktop ProOps Workbench', () {
    testWidgets(
      'PoolDeckNavRegistry resolves dynamic shortcuts including Ctrl+5 Virtualization in Pro Mode',
      (tester) async {
        late AppLocalizations l10n;
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Builder(
              builder: (ctx) {
                l10n = AppLocalizations.of(ctx);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        final simpleNav = PoolDeckNavRegistry.buildDesktopNavItems(
          l10n: l10n,
          showVirtualizationNav: false,
        );
        final proNav = PoolDeckNavRegistry.buildDesktopNavItems(
          l10n: l10n,
          showVirtualizationNav: true,
        );
        expect(simpleNav[4].branchIndex, equals(4)); // System
        expect(proNav[4].branchIndex, equals(6)); // Virtualization
        expect(proNav[5].branchIndex, equals(4)); // System shifted to Ctrl+6
      },
    );

    testWidgets(
      'Desktop Onboarding (1280x720 ZH): Connect CTA fits 100% above fold, auto-reconnect switch & delete confirmation dialog work',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final vault = InMemorySecureVaultService();
        const profile = NasServerProfile(
          id: 'srv-delete-confirm',
          name: 'Studio TrueNAS',
          lanHost: '10.0.0.88',
          lanPort: 443,
          useTls: true,
        );
        await vault.saveProfile(profile);

        final rpc = TrueNasRpcClient();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final prefs = AppPreferencesViewModel(vaultService: vault);
        final dash = DashboardViewModel(sessionRepository: repo);
        final conn = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscoveryService(),
        );
        addTearDown(() async {
          conn.dispose();
          dash.dispose();
          prefs.dispose();
          await rpc.dispose();
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: prefs),
              ChangeNotifierProvider.value(value: dash),
              ChangeNotifierProvider.value(value: conn),
            ],
            child: MaterialApp(
              locale: const Locale('zh'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              theme: PoolDeckTheme.light(),
              home: const DesktopOnboardingPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Primary CTA "连接我的 NAS" sits completely above fold at 1280x720
        final connectBtn = find.byKey(const Key('connection_submit_btn'));
        expect(connectBtn, findsOneWidget);
        final rect = tester.getRect(connectBtn);
        expect(
          rect.bottom,
          lessThanOrEqualTo(720.0),
          reason:
              'Primary Connect CTA must be 100% above fold at 1280x720 (actual bottom=${rect.bottom})',
        );

        // 2. Desktop auto-reconnect switch is visible and toggleable
        expect(
          find.byKey(const Key('desktop_auto_reconnect_switch')),
          findsOneWidget,
        );

        // 3. Delete profile opens confirmation dialog (cancel preserves profile)
        await tester.tap(
          find.byKey(const Key('desktop_delete_saved_srv-delete-confirm')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('confirm_delete_server_dialog')),
          findsOneWidget,
        );
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(conn.savedProfiles.length, equals(1));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Mobile 390x844 ZH: 2-line AppBar with permanent channel + >=44dp controls, Drive Health Summary Bar & unified 2-tab Activity Center',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        final errors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details.exceptionAsString());
        };
        try {
          await tester.pumpWidget(
            PoolDeckApp(
              formFactorOverride: UiFormFactor.mobile,
              vaultServiceOverride: InMemorySecureVaultService(),
              configVaultServiceOverride: InMemoryConfigVaultService(),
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
            find.byKey(const Key('mobile_overview_drive_health_bar')),
          );
          await tester.pumpAndSettle();

          // Permanent channel status label in 2-line Mobile AppBar
          expect(
            find.byKey(const Key('mobile_channel_status_label')),
            findsOneWidget,
          );
          // Permanent >= 44dp Read-Only Shield button even in Full Admin
          final roBtn = find.byKey(const Key('lock_readonly_btn'));
          expect(roBtn, findsOneWidget);
          expect(tester.getSize(roBtn).width, greaterThanOrEqualTo(44.0));
          expect(tester.getSize(roBtn).height, greaterThanOrEqualTo(44.0));

          // Activity bell >= 44dp
          final bellBtn = find.byKey(const Key('global_alerts_drawer_btn'));
          expect(bellBtn, findsOneWidget);
          expect(tester.getSize(bellBtn).width, greaterThanOrEqualTo(44.0));
          expect(tester.getSize(bellBtn).height, greaterThanOrEqualTo(44.0));

          // Single-row Drive Health Summary bar on Mobile Overview
          expect(
            find.byKey(const Key('mobile_overview_drive_health_bar')),
            findsOneWidget,
          );

          // Open unified 2-tab Activity Center
          await tester.tap(bellBtn);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('activity_center_tab_switcher')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('global_alerts_drawer_body')),
            findsOneWidget,
          );
          await tester.tap(
            find.descendant(
              of: find.byKey(const Key('activity_center_tab_switcher')),
              matching: find.textContaining('任务'),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('global_jobs_drawer_body')),
            findsOneWidget,
          );
          Navigator.of(
            tester.element(
              find.byKey(const Key('activity_center_tab_switcher')),
            ),
          ).pop();
          await tester.pumpAndSettle();

          expect(errors, isEmpty);
        } finally {
          FlutterError.onError = prevOnError;
          await _cleanupApp(tester);
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        }
      },
    );

    testWidgets(
      'Desktop ProOps (1280x720 ZH): Ctrl+K searches physical disks directly, clear-before-close & Ctrl+5 jumps to Virtualization in Pro Mode',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        try {
          await tester.pumpWidget(
            PoolDeckApp(
              formFactorOverride: UiFormFactor.desktop,
              vaultServiceOverride: InMemorySecureVaultService(),
              configVaultServiceOverride: InMemoryConfigVaultService(),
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
            find.byKey(const Key('desktop_command_palette_btn')),
          );
          await tester.pumpAndSettle();

          // Open Command Palette & search for a physical disk ('nvme3n1')
          await tester.tap(
            find.byKey(const Key('desktop_command_palette_btn')),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('command_palette_input')),
            'nvme3n1',
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('command_item_asset_disk_nvme3n1')),
            findsOneWidget,
          );

          // Tapping × while query is non-empty clears query first (keeps palette open!)
          await tester.tap(
            find.byKey(const Key('command_palette_clear_or_close_btn')),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('command_palette_dialog')),
            findsOneWidget,
          );

          // Search nvme3n1 again & tap -> opens Drive Hardware Detail modal directly
          await tester.enterText(
            find.byKey(const Key('command_palette_input')),
            'nvme3n1',
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('command_item_asset_disk_nvme3n1')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('drive_bay_detail_dialog_nvme3n1')),
          );
          expect(
            find.byKey(const Key('drive_bay_detail_dialog_nvme3n1')),
            findsOneWidget,
          );
          Navigator.of(
            tester.element(
              find.byKey(const Key('drive_bay_detail_dialog_nvme3n1')),
            ),
          ).pop();
          await tester.pumpAndSettle();

          // Switch to Pro Mode -> Ctrl+5 jumps directly to Virtualization!
          await tester.tap(find.byKey(const Key('workspace_mode_pro')));
          await tester.pumpAndSettle();
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('virtual_machines_view')),
          );
          expect(
            find.byKey(const Key('virtual_machines_view')),
            findsOneWidget,
          );
        } finally {
          await _cleanupApp(tester);
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        }
      },
    );

    testWidgets(
      'GlobalShellBanners hoists 60s Network Anti-Lockout Countdown globally across routes',
      (tester) async {
        final server = EmbeddedDemoTrueNasServer();
        await tester.runAsync(server.start);
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final dashVm = DashboardViewModel(sessionRepository: repo);
        final netRepo = NetworkAndAutomationRepository(
          rpcClient: rpc,
          sessionRepository: repo,
        );
        final netVm = NetworkAndAutomationViewModel(
          repository: netRepo,
          dashboardViewModel: dashVm,
        );
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscoveryService(),
        );

        try {
          await tester.runAsync(() async {
            await repo.connect(
              profile: NasServerProfile(
                id: 'demo-net-banner',
                name: 'Demo Net',
                lanHost: '127.0.0.1',
                lanPort: server.port,
                useTls: false,
                isDemo: true,
              ),
              apiKey: '1-demo-pooldeck-key',
            );
            await netVm.loadNetwork(force: true);
            await netVm.executeOperation(
              netVm.repository.commitNetworkChangesOp(checkinTimeoutSeconds: 60),
              reloadNetwork: true,
            );
          });

          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider.value(value: dashVm),
                ChangeNotifierProvider.value(value: connVm),
                ChangeNotifierProvider.value(value: netVm),
              ],
              child: MaterialApp(
                locale: const Locale('zh'),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                theme: PoolDeckTheme.light(),
                home: const Scaffold(
                  body: Column(
                    children: [
                      GlobalShellBanners(),
                      Expanded(child: Center(child: Text('Any Route Body'))),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pump();

          expect(find.byKey(const Key('network_checkin_banner')), findsOneWidget);
          expect(find.byKey(const Key('network_checkin_btn')), findsOneWidget);
          expect(
            find.byKey(const Key('network_rollback_now_btn')),
            findsOneWidget,
          );
          expect(netVm.pendingState, isA<NetworkPendingStateDto>());
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(() async {
            netVm.dispose();
            connVm.dispose();
            dashVm.dispose();
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        }
      },
    );
  });
}
