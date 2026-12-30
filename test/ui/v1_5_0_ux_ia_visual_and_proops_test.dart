import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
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
  int maxTries = 120,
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
    await tester.pump(const Duration(milliseconds: 25));
  }
}

Future<void> _cleanupApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('v1.5.0 UX, IA, Visual & ProOps Overhaul Regressions', () {
    testWidgets(
      '1. PoolDeckCollapsibleRow aligns right chevrons across rows and gives summaryHint > 140px on Desktop',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const longHint = '192.168.1.50/24 · MTU 1500 · 10GbE Link Up';

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            theme: PoolDeckTheme.light(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 820,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PoolDeckCollapsibleRow(
                        rowKey: const Key('geom_row_1'),
                        title: 'eno1',
                        summaryHint: longHint,
                        icon: Icons.settings_ethernet_rounded,
                        accentColor: Colors.blue,
                        expandedBody: const Text('Body 1'),
                      ),
                      PoolDeckCollapsibleRow(
                        rowKey: const Key('geom_row_2'),
                        title: 'br0 (VM Bridge Interface)',
                        summaryHint: '192.168.1.60/24 · Bridge',
                        icon: Icons.device_hub_rounded,
                        accentColor: Colors.teal,
                        expandedBody: const Text('Body 2'),
                      ),
                      PoolDeckCollapsibleRow(
                        rowKey: const Key('geom_row_3'),
                        title: 'vlan20',
                        summaryHint: '10.20.0.5/24',
                        icon: Icons.lan_outlined,
                        accentColor: Colors.indigo,
                        expandedBody: const Text('Body 3'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final chevrons = find.byIcon(Icons.keyboard_arrow_down_rounded);
        expect(chevrons, findsNWidgets(3));
        final right0 = tester.getRect(chevrons.at(0)).right;
        final right1 = tester.getRect(chevrons.at(1)).right;
        final right2 = tester.getRect(chevrons.at(2)).right;
        expect((right1 - right0).abs(), lessThanOrEqualTo(1.0));
        expect((right2 - right0).abs(), lessThanOrEqualTo(1.0));

        final hintRect = tester.getRect(find.text(longHint));
        expect(hintRect.width, greaterThan(140.0));
      },
    );

    testWidgets(
      '2. Desktop /system 198px 4-group nav (ZH & EN at 1280x800): 0 overflow, UPS never teleports, API Matrix scoped to /system?tab=general',
      (tester) async {
        for (final locale in const [Locale('zh'), Locale('en')]) {
          tester.view.physicalSize = const Size(1280, 800);
          tester.view.devicePixelRatio = 1.0;

          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = errors.add;
          try {
            await tester.pumpWidget(
              PoolDeckApp(
                formFactorOverride: UiFormFactor.desktop,
                vaultServiceOverride: InMemorySecureVaultService(),
                configVaultServiceOverride: InMemoryConfigVaultService(),
                discoveryServiceOverride: _IdleDiscoveryService(),
                initialLocale: locale,
              ),
            );
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('welcome_branch_try_demo')),
            );
            await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('pool_summary_tile_tank')),
            );
            await _pumpBrief(tester, ticks: 10);

            // Simple Mode -> /system -> UPS is inside Notifications
            await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('system_ops_tab_selector')),
            );
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('mail_from_email_input')),
            );
            for (var i = 0; i < 6; i++) {
              if (find
                  .byKey(const Key('simple_ups_protection_card'))
                  .evaluate()
                  .isNotEmpty) {
                break;
              }
              await tester.drag(find.byType(ListView).last, const Offset(0, -320));
              await _pumpBrief(tester, ticks: 3);
            }
            expect(
              find.byKey(const Key('simple_ups_protection_card')),
              findsOneWidget,
            );

            // Switch to Pro Mode -> ALL 7 nav items across 4 groups visible with 0 overflow, UPS stays in Notifications!
            await tester.tap(find.byKey(const Key('workspace_mode_pro')));
            await _pumpBrief(tester, ticks: 8);
            for (final navKey in const [
              'system_nav_notifications',
              'system_nav_audit',
              'system_nav_security',
              'system_nav_network',
              'system_nav_services',
              'system_nav_automation',
              'system_nav_general',
            ]) {
              expect(find.byKey(Key(navKey)), findsOneWidget);
            }
            expect(
              find.byKey(const Key('simple_ups_protection_card')),
              findsOneWidget,
            );

            // General tab hosts ApiCompatibilityMatrixCard; Preferences (/settings) NEVER does!
            await tester.tap(find.byKey(const Key('system_nav_general')));
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('general_settings_card')),
            );
            for (var i = 0; i < 6; i++) {
              if (find
                  .byKey(const Key('api_compat_matrix_card_header'))
                  .evaluate()
                  .isNotEmpty) {
                break;
              }
              await tester.drag(find.byType(ListView).last, const Offset(0, -350));
              await _pumpBrief(tester, ticks: 3);
            }
            expect(
              find.byKey(const Key('api_compat_matrix_card_header')),
              findsOneWidget,
            );

            await tester.tap(find.byKey(const Key('desktop_nav_item_5')));
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('settings_workspace_mode_tile')),
            );
            expect(
              find.byKey(const Key('api_compat_matrix_card_header')),
              findsNothing,
            );
          } finally {
            FlutterError.onError = prevOnError;
            await _cleanupApp(tester);
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          }
          expect(
            errors,
            isEmpty,
            reason: 'Locale ${locale.languageCode} produced FlutterErrors: $errors',
          );
        }
      },
    );

    testWidgets(
      '3. Mobile 5-tab nav at 360x800 (ZH & EN): 0 overflow, labeled mode pill (no sparkles), standalone SmartSelfTestsCard on MobileStoragePage',
      (tester) async {
        for (final locale in const [Locale('zh'), Locale('en')]) {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1.0;

          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = errors.add;
          try {
            await tester.pumpWidget(
              PoolDeckApp(
                formFactorOverride: UiFormFactor.mobile,
                vaultServiceOverride: InMemorySecureVaultService(),
                configVaultServiceOverride: InMemoryConfigVaultService(),
                discoveryServiceOverride: _IdleDiscoveryService(),
                initialLocale: locale,
              ),
            );
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('welcome_branch_try_demo')),
            );
            await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
            await _pumpUntilFound(tester, find.byType(NavigationBar));
            await _pumpBrief(tester, ticks: 10);

            // Verify all 5 bottom destinations
            final expectZh = locale.languageCode == 'zh';
            for (final label in expectZh
                ? const ['总览', '存储', '共享', '应用', '系统']
                : const ['Home', 'Storage', 'Shares', 'Apps', 'System']) {
              expect(find.text(label), findsOneWidget);
            }

            // AppBar shows labeled mode toggle and ZERO sparkles icon
            expect(
              find.byKey(const Key('mobile_workspace_mode_toggle')),
              findsOneWidget,
            );
            expect(find.text(expectZh ? '简洁' : 'Simple'), findsOneWidget);
            expect(find.byIcon(Icons.auto_awesome_outlined), findsNothing);
            expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);

            // Switch to Pro -> labeled pill changes -> MobileStoragePage renders standalone SmartSelfTestsCard
            await tester.tap(
              find.byKey(const Key('mobile_workspace_mode_toggle')),
            );
            await _pumpBrief(tester, ticks: 6);
            expect(find.text(expectZh ? '专业' : 'Pro'), findsOneWidget);

            await tester.tap(find.text(expectZh ? '存储' : 'Storage'));
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('pool_capacity_bays_card_tank')),
            );
            for (var i = 0; i < 6; i++) {
              if (find
                  .byKey(const Key('smart_self_tests_card_header'))
                  .evaluate()
                  .isNotEmpty) {
                break;
              }
              await tester.drag(find.byType(ListView).first, const Offset(0, -320));
              await _pumpBrief(tester, ticks: 3);
            }
            expect(
              find.byKey(const Key('smart_self_tests_card_header')),
              findsOneWidget,
            );
          } finally {
            FlutterError.onError = prevOnError;
            await _cleanupApp(tester);
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          }
          expect(
            errors,
            isEmpty,
            reason: 'Mobile 360x800 (${locale.languageCode}) FlutterErrors: $errors',
          );
        }
      },
    );

    testWidgets(
      '4. Desktop Overview (1280x800): PoolSummaryTile & SystemPulseCard both above fold, OpsProtectionSummaryStrip navigates in-app',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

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
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('system_pulse_card')),
          );
          await _pumpBrief(tester, ticks: 10);

          final poolRect = tester.getRect(
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          final pulseRect = tester.getRect(
            find.byKey(const Key('system_pulse_card')),
          );
          expect(poolRect.top, lessThan(800.0));
          expect(pulseRect.top, lessThan(800.0));

          // Lean Desktop Overview routes in-app via Bento Workloads & Storage tiles
          expect(
            find.byKey(const Key('overview_workloads_card')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('overview_drive_matrix_card')),
            findsOneWidget,
          );
          await tester.tap(find.byKey(const Key('pool_summary_tile_tank')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('pool_capacity_bays_card_tank')),
          );

          await tester.tap(find.byKey(const Key('desktop_nav_item_0')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('overview_workloads_card')),
          );
          await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('notifications_pipeline_card')),
          );

          await tester.tap(find.byKey(const Key('desktop_nav_item_0')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          // Switch to Pro mode so dedicated Virtualization branch is reachable
          await tester.tap(find.byKey(const Key('workspace_mode_pro')));
          await _pumpBrief(tester, ticks: 6);
          await tester.tap(
            find.byKey(const Key('desktop_nav_item_virtualization')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('virtual_machines_view')),
          );
        } finally {
          await _cleanupApp(tester);
        }
      },
    );

    testWidgets(
      '5. Unified UsersAndGroupsView CRUD & Simple Mode hygiene (zero SSH/Shell/UID leaks) + Checklist dismiss & Step 3 SMB check',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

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
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          await _pumpBrief(tester, ticks: 10);

          // Verify BeginnerOnboardingChecklistCard dismissal persists cleanly
          final ctx = tester.element(find.byKey(const Key('desktop_sidebar')));
          final dashVm = ctx.read<DashboardViewModel>();
          final prefsVm = ctx.read<AppPreferencesViewModel>();
          expect(dashVm.snapshot!.allSmbShares, isNotEmpty);
          expect(prefsVm.onboardingChecklistDismissed, isFalse);
          prefsVm.dismissOnboardingChecklist();
          expect(prefsVm.onboardingChecklistDismissed, isTrue);

          // Navigate to Shares -> Family Members (UsersAndGroupsView in Simple Mode)
          await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('desktop_spaces_tab_selector')),
          );
          await tester.tap(find.text('家庭成员'));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('accounts_users_card')),
          );
          await _pumpBrief(tester, ticks: 8);

          // Simple Mode hygiene: zero UID / SSH / Login Shell leaks in list or editor
          expect(find.textContaining('SSH 公钥'), findsNothing);
          expect(find.textContaining('Login Shell'), findsNothing);
          expect(find.byKey(const Key('accounts_show_builtin_chip')), findsNothing);

          // Find a non-admin family member row (e.g. last row; admin row safely hides delete)
          final userRows = find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key as ValueKey<String>).value.startsWith('account_user_row_'),
          );
          expect(userRows, findsAtLeastNWidgets(2));
          final rowKeyVal =
              (tester.widget(userRows.last).key as ValueKey<String>).value;
          final userId = rowKeyVal.replaceFirst('account_user_row_', '');

          await tester.ensureVisible(userRows.last);
          await tester.tap(userRows.last);
          await _pumpBrief(tester, ticks: 8);

          // Reset Password & Delete Member buttons exist cleanly inside UsersAndGroupsView
          expect(
            find.byKey(Key('account_reset_pw_btn_$userId')),
            findsOneWidget,
          );
          expect(
            find.byKey(Key('account_delete_user_btn_$userId')),
            findsOneWidget,
          );

          // Open full user edit sheet -> SSH pubkey & Shell dropdown strictly hidden in Simple Mode
          await tester.tap(find.byKey(Key('user_full_edit_btn_$userId')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('user_edit_fullname_field')),
          );
          await _pumpBrief(tester, ticks: 14);
          expect(
            find.byKey(const Key('user_edit_sshpubkey_field')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('user_edit_shell_dropdown')),
            findsNothing,
          );
          await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
          await _pumpBrief(tester, ticks: 14);

          // Open Reset Password dialog cleanly
          await tester.tap(find.byKey(Key('account_reset_pw_btn_$userId')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('account_reset_pw_field')),
          );
          expect(
            find.byKey(const Key('account_reset_pw_confirm_field')),
            findsOneWidget,
          );
          await tester.tap(find.text('取消'));
          await _pumpBrief(tester, ticks: 6);
        } finally {
          await _cleanupApp(tester);
        }
      },
    );

    testWidgets(
      '6. Ctrl+K keyboard navigation (ArrowDown + Enter), live NAS assets, Simple Mode preservation & Read-Only toggle keeps domain caches intact',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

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
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          await _pumpBrief(tester, ticks: 12);

          // Preload SystemOps & Network caches
          final ctx = tester.element(find.byKey(const Key('desktop_sidebar')));
          final connVm = ctx.read<ConnectionViewModel>();
          final opsVm = ctx.read<SystemOpsViewModel>();
          final netVm = ctx.read<NetworkAndAutomationViewModel>();
          final prefsVm = ctx.read<AppPreferencesViewModel>();
          await tester.runAsync(() async {
            await opsVm.loadServices(force: true);
            await netVm.loadNetwork(force: true);
          });
          await _pumpBrief(tester, ticks: 4);
          expect(opsVm.services, isNotEmpty);
          expect(netVm.interfaces, isNotEmpty);

          // Toggle local client Read-Only lock on SAME server -> caches MUST NOT clear!
          final servicesBefore = opsVm.services.length;
          final nicsBefore = netVm.interfaces.length;
          await tester.runAsync(() => connVm.setClientReadOnly(true));
          await _pumpBrief(tester, ticks: 6);
          expect(opsVm.services.length, servicesBefore);
          expect(netVm.interfaces.length, nicsBefore);
          await tester.runAsync(() => connVm.setClientReadOnly(false));
          await _pumpBrief(tester, ticks: 6);
          expect(opsVm.services.length, servicesBefore);

          // Open Command Palette -> live NAS pool/NIC assets appear
          await tester.tap(find.byKey(const Key('desktop_command_palette_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('command_palette_input')),
          );
          expect(
            find.byKey(const Key('command_item_asset_pool_tank')),
            findsOneWidget,
          );

          // ArrowDown moves selection off item 0, Enter executes selected item!
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await _pumpBrief(tester, ticks: 3);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await _pumpBrief(tester, ticks: 8);
          expect(find.byKey(const Key('command_palette_input')), findsNothing);

          // Re-open Palette -> filter to Pro route "启动环境" -> Enter navigates WITHOUT mutating Simple Mode!
          expect(prefsVm.isProMode, isFalse);
          await tester.tap(find.byKey(const Key('desktop_command_palette_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('command_palette_input')),
          );
          await tester.enterText(
            find.byKey(const Key('command_palette_input')),
            '启动环境',
          );
          await _pumpBrief(tester, ticks: 4);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('automation_and_boot_view')),
          );
          expect(prefsVm.isProMode, isFalse);
        } finally {
          await _cleanupApp(tester);
        }
      },
    );

    testWidgets(
      '7. 3-tier Risk-Graded Dry-Run: L1 executes directly with View-RPC SnackBar; L3 VM Delete shows single combined DryRunPreviewDialog with ZVOL checkbox',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // Part A: L1 low-risk execution skips blocking modal & opens read-only RPC preview via SnackBar
        var actionExecuted = false;
        const lowPlan = ExecutionPlan(
          titleMessage: LocalizedMessage.literal('触发定时任务'),
          summaryMessage: LocalizedMessage.literal('立即手动执行一次测试任务'),
          steps: [
            ExecutionStep(
              plainTitleMessage: LocalizedMessage.literal('立即手动执行定时任务 #1'),
              rpcMethod: 'cronjob.run',
              rpcParamsPreview: [1],
            ),
          ],
        );

        final proPrefs = AppPreferencesViewModel(
          vaultService: InMemorySecureVaultService(),
          initialWorkspaceMode: WorkspaceMode.pro,
        );
        addTearDown(proPrefs.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<AppPreferencesViewModel>.value(
            value: proPrefs,
            child: MaterialApp(
              locale: const Locale('zh'),
              theme: PoolDeckTheme.light(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: FilledButton(
                      key: const Key('trigger_l1_op_btn'),
                      onPressed: () {
                        PoolDeckActionRunner.of(ctx).runAction(
                          ctx,
                          plan: lowPlan,
                          riskTier: OperationRiskTier.low,
                          action: () async {
                            actionExecuted = true;
                          },
                          successMessage: '已触发定时任务',
                        );
                      },
                      child: const Text('Run L1'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('trigger_l1_op_btn')));
        await tester.pumpAndSettle();
        expect(actionExecuted, isTrue);
        expect(find.byType(DryRunPreviewDialog), findsNothing);
        expect(find.text('已触发定时任务'), findsOneWidget);
        expect(find.text('查看 RPC'), findsOneWidget);

        await tester.tap(find.text('查看 RPC'));
        await tester.pumpAndSettle();
        expect(find.byType(DryRunPreviewDialog), findsOneWidget);
        expect(find.textContaining('cronjob.run'), findsOneWidget);
        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();

        // Part B: L3 high-risk VM Delete opens ONE single DryRunPreviewDialog with embedded ZVOL checkbox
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
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          await _pumpBrief(tester, ticks: 10);

          await tester.tap(
            find.byKey(const Key('desktop_nav_item_virtualization')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('virtual_machines_view')),
          );
          await _pumpBrief(tester, ticks: 8);

          final firstVmHeader = find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key as ValueKey<String>).value.startsWith('vm_card_header_'),
          );
          expect(firstVmHeader, findsAtLeastNWidgets(1));
          final vmId = (tester.widget(firstVmHeader.first).key as ValueKey<String>)
              .value
              .replaceFirst('vm_card_header_', '');
          final deleteBtn = find.byKey(Key('vm_delete_btn_$vmId'));
          if (deleteBtn.hitTestable().evaluate().isEmpty) {
            await tester.tap(firstVmHeader.first);
            await _pumpBrief(tester, ticks: 14);
          }

          await tester.ensureVisible(deleteBtn);
          await _pumpBrief(tester, ticks: 4);
          await tester.tap(deleteBtn);
          await _pumpUntilFound(tester, find.byType(DryRunPreviewDialog));

          // Single combined red Dry-Run modal with embedded ZVOL delete option!
          expect(find.byType(DryRunPreviewDialog), findsOneWidget);
          expect(
            find.byKey(const Key('vm_delete_zvols_checkbox')),
            findsOneWidget,
          );
          await tester.tap(find.byKey(const Key('vm_delete_zvols_checkbox')));
          await _pumpBrief(tester, ticks: 3);
          await tester.tap(find.text('取消'));
          await _pumpBrief(tester, ticks: 6);
        } finally {
          await _cleanupApp(tester);
        }
      },
    );

    testWidgets(
      '9. GlobalAlertsDrawerSheet & GlobalJobsDrawerSheet render active alerts/jobs cleanly with 0 FlutterErrors',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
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
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          await _pumpBrief(tester, ticks: 10);

          // Open Global Alerts Drawer (Demo NAS carries active alerts — catches non-uniform Border+borderRadius regressions)
          await tester.tap(find.byKey(const Key('global_alerts_drawer_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('global_alerts_drawer_body')),
          );
          await _pumpBrief(tester, ticks: 18);
          final alertCards = find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key as ValueKey<String>).value.startsWith('drawer_alert_card_'),
          );
          expect(alertCards, findsAtLeastNWidgets(1));
          await tester.tap(find.text('关闭').last);
          await _pumpBrief(tester, ticks: 18);
          expect(find.byKey(const Key('global_alerts_drawer_body')), findsNothing);

          // Open Global Jobs Drawer
          await tester.tap(find.byKey(const Key('global_jobs_drawer_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('global_jobs_drawer_body')),
          );
          await _pumpBrief(tester, ticks: 18);
          await tester.tap(find.text('关闭').last);
          await _pumpBrief(tester, ticks: 18);
          expect(find.byKey(const Key('global_jobs_drawer_body')), findsNothing);
        } finally {
          FlutterError.onError = prevOnError;
          await _cleanupApp(tester);
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        }
        expect(
          errors,
          isEmpty,
          reason:
              'Global Alerts/Jobs drawers must render with 0 FlutterErrors: $errors',
        );
      },
    );

    test(
      '10. Static UI invariant: no BoxDecoration in lib/ combines non-uniform Border(...) with borderRadius',
      () {
        final violations = <String>[];
        final nonUniformBorderRe =
            RegExp(r'border\s*:\s*(?:const\s+)?Border\s*\(');
        final libDir = Directory('lib');
        for (final entity
            in libDir.listSync(recursive: true).whereType<File>()) {
          if (!entity.path.endsWith('.dart')) continue;
          final text = entity.readAsStringSync();
          var idx = 0;
          while (true) {
            final pos = text.indexOf('BoxDecoration(', idx);
            if (pos == -1) break;
            var depth = 0;
            var end = pos;
            for (var i = pos + 'BoxDecoration'.length; i < text.length; i++) {
              final ch = text.codeUnitAt(i);
              if (ch == 40) {
                depth++;
              } else if (ch == 41) {
                depth--;
                if (depth == 0) {
                  end = i + 1;
                  break;
                }
              }
            }
            final block = text.substring(pos, end);
            if (block.contains('borderRadius:') &&
                nonUniformBorderRe.hasMatch(block)) {
              final line = '\n'.allMatches(text.substring(0, pos)).length + 1;
              violations.add('${entity.path}:$line');
            }
            idx = pos + 'BoxDecoration('.length;
          }
        }
        expect(
          violations,
          isEmpty,
          reason:
              'Flutter asserts when BoxDecoration combines borderRadius with non-uniform Border(...); '
              'use Border.all + Clip.antiAlias + side accent strip instead. Violations: $violations',
        );
      },
    );
  });
}
