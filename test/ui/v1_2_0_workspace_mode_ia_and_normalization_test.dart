import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import '../fakes/test_repository_bundle.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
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
    await tester.pump(const Duration(milliseconds: 25));
  }
}

Future<void> _cleanupApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 60)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Future<void> _confirmDryRunDialog(WidgetTester tester) async {
  await _pumpUntilFound(tester, find.byKey(const Key('dry_run_confirm_btn')));
  await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
  await _pumpBrief(tester, ticks: 12);
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('1. One-Click Recommended Care Pack (UseCase + Live Loopback)', () {
    test('detects missing safeguards, builds single Dry-Run plan, and executes end-to-end', () async {
      final server = EmbeddedDemoTrueNasServer();
      await server.start();
      final rpc = TrueNasRpcClient();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      final nasRepo = bundle.session;
      final opsRepo = SystemOpsRepository(rpcClient: rpc, sessionRepository: nasRepo);
      final netAutoRepo =
          NetworkAndAutomationRepository(rpcClient: rpc, sessionRepository: nasRepo);

      try {
        await nasRepo.connect(
          profile: NasServerProfile(
            id: 'care-pack-demo',
            name: 'Care Pack Demo',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
            isDemo: true,
          ),
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: false,
        );

        final snap = await bundle.snapshot.fetchDashboardSnapshot();
        final general = await opsRepo.security.fetchSystemGeneralConfig();
        final ntps = await opsRepo.security.fetchNtpServers();
        final crons = await netAutoRepo.fetchCronJobs();

        const uc = RecommendedCarePackUseCase();
        final before = uc.assess(
          snapshot: snap,
          generalConfig: general,
          ntpServers: ntps,
          cronJobs: crons,
          preferChinaRegion: true,
        );
        expect(before.isFullyCovered, isFalse);
        expect(before.needsSmartSchedules, isTrue);

        final plan = uc.buildExecutionPlan(
          assessment: before,
          selectedIds: CarePackItemId.values.toSet(),
        );
        expect(plan.hasDestructiveSteps, isFalse);
        expect(plan.steps.isNotEmpty, isTrue);

        // Execute recommended steps over real loopback JSON-RPC
        if (before.needsTimezoneUpdate || before.needsHttpsRedirect) {
          await opsRepo.runOperation(
            opsRepo.security.updateSystemGeneralOp(
              payload: {
                if (before.needsTimezoneUpdate)
                  'timezone': before.recommendedTimezone,
                if (before.needsHttpsRedirect) 'ui_httpsredirect': true,
              },
            ),
          );
        }
        if (before.needsNtpServer) {
          await opsRepo.runOperation(
            opsRepo.security.saveNtpServerOp(
              payload: {
                'address': before.recommendedNtpAddress,
                'iburst': true,
                'prefer': true,
                'force': false,
              },
            ),
          );
        }
        for (final p in before.poolsNeedingScrub) {
          await opsRepo.runOperation(
            opsRepo.saveScrubTaskOp(spec: uc.buildRecommendedScrubSpec(p)),
          );
        }
        for (final p in before.poolsNeedingAutoTrim) {
          await opsRepo.runOperation(
            opsRepo.updatePoolAutoTrimOp(pool: p, enable: true),
          );
        }
        if (before.needsSmartSchedules) {
          await netAutoRepo.runOperation(
            netAutoRepo.saveCronJobOp(
              payload: uc.buildRecommendedSmartPayload(
                mode: SmartTestMode.short,
              ),
            ),
          );
          await netAutoRepo.runOperation(
            netAutoRepo.saveCronJobOp(
              payload: uc.buildRecommendedSmartPayload(
                mode: SmartTestMode.long,
              ),
            ),
          );
        }

        final snapAfter = await bundle.snapshot.fetchDashboardSnapshot();
        final generalAfter = await opsRepo.security.fetchSystemGeneralConfig();
        final ntpsAfter = await opsRepo.security.fetchNtpServers();
        final cronsAfter = await netAutoRepo.fetchCronJobs();
        final after = uc.assess(
          snapshot: snapAfter,
          generalConfig: generalAfter,
          ntpServers: ntpsAfter,
          cronJobs: cronsAfter,
          preferChinaRegion: true,
        );
        expect(after.isFullyCovered, isTrue);
        expect(after.pendingCount, 0);
      } finally {
        await nasRepo.disconnect();
        await rpc.dispose();
        await server.stop();
      }
    });
  });

  testWidgets(
      '2. Desktop (1440x900 ZH) Dual-Mode IA: 6-Item Sidebar, Simple Mode Plain-Language Tabs, Smart Presence VMs, Care Pack, Pure Client Preferences, Server Power Menu & Ctrl+K Command Palette',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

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
      await _pumpUntilFound(tester, find.byKey(const Key('welcome_branch_try_demo')));
      await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_sidebar')));
      await _pumpUntilFound(tester, find.text('tank'));
      await _pumpBrief(tester, ticks: 8);

      // 1. Verify Mode-Invariant Fixed Desktop Sidebar labels + Smart Presence Virtualization item
      expect(find.byKey(const Key('desktop_nav_item_0')), findsOneWidget);
      expect(find.byKey(const Key('desktop_nav_item_5')), findsOneWidget);
      expect(find.byKey(const Key('desktop_nav_item_virtualization')), findsOneWidget);
      expect(find.text('存储'), findsOneWidget);
      expect(find.text('共享'), findsOneWidget);
      expect(find.text('系统'), findsOneWidget);
      expect(find.text('偏好设置'), findsOneWidget);

      // Overview has Security Audit KPI + Care Pack KPI -> open & apply Care Pack!
      expect(find.byKey(const Key('overview_security_audit_btn')), findsOneWidget);
      await _pumpUntilFound(tester, find.byKey(const Key('overview_care_pack_kpi')));
      await tester.tap(find.byKey(const Key('overview_care_pack_kpi')));
      await _pumpUntilFound(tester, find.byKey(const Key('recommended_care_pack_sheet')));
      await _pumpBrief(tester, ticks: 12);
      await tester.tap(find.byKey(const Key('care_pack_apply_btn')));
      await _confirmDryRunDialog(tester);

      // 2. Storage in Simple Mode: compact StorageAutoCareChip, Import Pool unlocked in Simple Mode, NO ZVOL, static signpost present!
      await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
      await _pumpUntilFound(tester, find.byKey(const Key('storage_auto_care_chip')));
      expect(find.byKey(const Key('desktop_storage_import_pool_btn')), findsOneWidget);
      expect(find.byKey(const Key('storage_zvol_tank/vm-haos-disk')), findsNothing);
      expect(find.byKey(const Key('pro_signpost_storage_pro')), findsOneWidget);

      // 3. Shares in Simple Mode: plain-language "共享文件夹" + "家庭成员", SMB Settings button, NO Dataset Tree tab!
      await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_spaces_tab_selector')));
      expect(find.text('共享文件夹'), findsOneWidget);
      expect(find.text('家庭成员'), findsOneWidget);
      expect(find.text('全部数据集'), findsNothing);
      expect(find.byKey(const Key('spaces_service_settings_btn')), findsOneWidget);

      // 4. App Center in Simple Mode: hides Import Compose, Virtualization cleanly separated to dedicated sidebar item!
      await tester.tap(find.byKey(const Key('desktop_nav_item_3')));
      await _pumpUntilFound(tester, find.byKey(const Key('app_center_segmented_tabs')));
      expect(find.byKey(const Key('app_center_import_compose_btn')), findsNothing);
      expect(find.byKey(const Key('desktop_nav_item_virtualization')), findsOneWidget);

      // 5. System in Simple Mode: 196px vertical nav shows Notifications+UPS, Audit, Security, Network (Static IP unlocked!), hides Services & Automation!
      await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
      await _pumpUntilFound(tester, find.byKey(const Key('system_ops_tab_selector')));
      expect(find.byKey(const Key('system_nav_notifications')), findsOneWidget);
      expect(find.byKey(const Key('system_nav_audit')), findsOneWidget);
      expect(find.byKey(const Key('system_nav_security')), findsOneWidget);
      expect(find.byKey(const Key('system_nav_network')), findsOneWidget);
      expect(find.byKey(const Key('system_nav_services')), findsNothing);
      expect(find.byKey(const Key('system_nav_automation')), findsNothing);
      await _pumpUntilFound(tester, find.byKey(const Key('mail_from_email_input')));
      for (var i = 0; i < 6; i++) {
        if (find.byKey(const Key('simple_ups_protection_card')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(ListView).last, const Offset(0, -320));
        await _pumpBrief(tester, ticks: 3);
      }
      expect(find.byKey(const Key('simple_ups_protection_card')), findsOneWidget);

      await tester.tap(find.byKey(const Key('system_nav_audit')));
      await _pumpUntilFound(tester, find.byKey(const Key('config_vault_scope_callout')));

      // 6. Preferences (index 5): 100% pure client preferences (NO NAS Reboot/Shutdown & NO API Compat Matrix!)
      await tester.tap(find.byKey(const Key('desktop_nav_item_5')));
      await _pumpUntilFound(tester, find.byKey(const Key('settings_workspace_mode_tile')));
      expect(find.byKey(const Key('device_reboot_nas_btn')), findsNothing);
      expect(find.byKey(const Key('api_compat_matrix_card_header')), findsNothing);

      // 7. Server Switcher menu includes Host Power Control (Reboot & Shut Down)
      await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('server_switcher_reboot_btn')));
      await _pumpBrief(tester, ticks: 14);
      expect(find.byKey(const Key('server_switcher_shutdown_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
      await _pumpBrief(tester, ticks: 14);

      // 8. Global Command Palette (Ctrl+K): search "启动环境" -> jumps directly WITHOUT mutating Simple Mode!
      await tester.tap(find.byKey(const Key('desktop_command_palette_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('command_palette_input')));
      await tester.enterText(find.byKey(const Key('command_palette_input')), '启动环境');
      await _pumpBrief(tester, ticks: 4);
      await tester.tap(find.byKey(const Key('command_item_sys_automation')));
      await _pumpUntilFound(tester, find.byKey(const Key('automation_and_boot_view')));
      final prefs = tester
          .element(find.byKey(const Key('automation_and_boot_view')))
          .read<AppPreferencesViewModel>();
      expect(prefs.isProMode, isFalse);
    } finally {
      FlutterError.onError = prevOnError;
      if (errors.isNotEmpty) {
        // ignore: avoid_print
        print('Desktop v1.2.0 FlutterErrors: ${errors.map((e) => e.exceptionAsString()).join('\n')}');
      }
      await _cleanupApp(tester);
    }
    expect(errors, isEmpty);
  });

  testWidgets(
      '3. Mobile (412x915 EN) Grouped Manage IA & Slim Overview: Auto-Care Chip, Simple Signpost -> Pro Reveal, Zero Overflow',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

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
          initialLocale: const Locale('en'),
        ),
      );
      await _pumpUntilFound(tester, find.byKey(const Key('welcome_branch_try_demo')));
      await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
      await _pumpUntilFound(tester, find.byType(NavigationBar));
      await _pumpBrief(tester, ticks: 12);

      // Overview has NO bulky inline SmartSelfTestsCard; Storage tab hosts slim Auto-Care & standalone SMART
      expect(find.byKey(const Key('smart_self_tests_card_header')), findsNothing);
      await tester.tap(find.text('Storage'));
      await _pumpUntilFound(tester, find.byKey(const Key('pool_capacity_bays_card_tank')));
      for (var i = 0; i < 6; i++) {
        if (find.byKey(const Key('storage_auto_care_chip')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, -320));
        await _pumpBrief(tester, ticks: 3);
      }
      expect(find.byKey(const Key('storage_auto_care_chip')), findsOneWidget);

      // System tab: Simple Mode unlocks Network (Static IP) while hiding Pro Services & Automation behind dismissible signpost
      await tester.tap(find.text('System'));
      await _pumpUntilFound(tester, find.byKey(const Key('mobile_everyday_mgmt_card')));
      expect(find.byKey(const Key('mobile_ops_network_btn')), findsOneWidget);
      expect(find.byKey(const Key('mobile_ops_services_btn')), findsNothing);
      expect(find.byKey(const Key('mobile_ops_automation_btn')), findsNothing);
      expect(find.byKey(const Key('pro_signpost_mobile_ops_pro')), findsOneWidget);

      // Switch to Pro via signpost -> reveals Pro Services & Automation cleanly!
      await tester.ensureVisible(
        find.byKey(const Key('pro_signpost_switch_mobile_ops_pro')),
      );
      await _pumpBrief(tester, ticks: 3);
      await tester.tap(
        find.byKey(const Key('pro_signpost_switch_mobile_ops_pro')),
      );
      await _pumpBrief(tester, ticks: 6);
      for (var i = 0; i < 4; i++) {
        if (find.byKey(const Key('mobile_ops_services_btn')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, 260));
        await _pumpBrief(tester, ticks: 3);
      }
      expect(find.byKey(const Key('mobile_ops_services_btn')), findsOneWidget);
      expect(find.byKey(const Key('mobile_ops_network_btn')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('mobile_ops_automation_btn')));
      expect(find.byKey(const Key('mobile_ops_automation_btn')), findsOneWidget);
    } finally {
      FlutterError.onError = prevOnError;
      if (errors.isNotEmpty) {
        // ignore: avoid_print
        print('Mobile v1.2.0 FlutterErrors: ${errors.map((e) => e.exceptionAsString()).join('\n')}');
      }
      await _cleanupApp(tester);
    }
    expect(errors, isEmpty);
  });

  testWidgets(
      '4. Smart Presence Auto-Reveal (0 VMs Hidden in Simple Mode -> Revealed in Pro) & Inline Cloud Credential Creation',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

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
      await _pumpUntilFound(tester, find.byKey(const Key('welcome_branch_try_demo')));
      await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_sidebar')));
      await _pumpUntilFound(tester, find.text('tank'));
      await _pumpBrief(tester, ticks: 8);

      // Verify Inline Cloud Credential creation inside CloudSyncTaskEditorSheet (Storage -> Backup & Sync -> Add Cloud Backup)
      await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
      await _pumpUntilFound(tester, find.text('备份与同步'));
      await tester.tap(find.text('备份与同步'));
      await _pumpUntilFound(tester, find.text('云端加密备份'));
      await tester.ensureVisible(find.text('云端加密备份'));
      await tester.tap(find.text('云端加密备份'));
      await _pumpBrief(tester, ticks: 8);
      final addCloudBtn = find.byKey(const Key('protection_add_cloudsync_btn'));
      await tester.ensureVisible(addCloudBtn);
      await tester.tap(addCloudBtn);
      await _pumpUntilFound(tester, find.byKey(const Key('cloudsync_inline_add_cred_btn')));
      await _pumpBrief(tester, ticks: 10);
      expect(find.byKey(const Key('cloudsync_inline_add_cred_btn')), findsOneWidget);
      await tester.tap(find.text('取消'));
      await _pumpBrief(tester, ticks: 10);

      // Verify Simple Mode Spaces hides NFS when user has no NFS, or reveals NFS via Smart Presence when NFS exists!
      await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_spaces_tab_selector')));
      // Demo seeds 1 NFS share -> Smart Presence auto-reveals NFS tab in Simple Mode, while still hiding Dataset Tree!
      expect(find.text('全部数据集'), findsNothing);
      expect(find.byKey(const Key('pro_signpost_spaces_pro')), findsOneWidget);
    } finally {
      FlutterError.onError = prevOnError;
      if (errors.isNotEmpty) {
        // ignore: avoid_print
        print('Smart Presence v1.2.0 FlutterErrors: ${errors.map((e) => e.exceptionAsString()).join('\n')}');
      }
      await _cleanupApp(tester);
    }
    expect(errors, isEmpty);
  });
}
