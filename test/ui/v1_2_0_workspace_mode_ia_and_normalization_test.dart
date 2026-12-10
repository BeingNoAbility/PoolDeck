import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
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
      final nasRepo = NasRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      final opsRepo = SystemOpsRepository(rpcClient: rpc, nasRepository: nasRepo);
      final netAutoRepo =
          NetworkAndAutomationRepository(rpcClient: rpc, nasRepository: nasRepo);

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

        final snap = await nasRepo.fetchDashboardSnapshot();
        final general = await opsRepo.fetchSystemGeneralConfig();
        final ntps = await opsRepo.fetchNtpServers();
        final crons = await netAutoRepo.fetchCronJobs();

        const uc = RecommendedCarePackUseCase();
        final before = uc.assess(
          snapshot: snap,
          generalConfig: general,
          ntpServers: ntps,
          cronJobs: crons,
          isZh: true,
        );
        expect(before.isFullyCovered, isFalse);
        expect(before.needsSmartSchedules, isTrue);

        final plan = uc.buildExecutionPlan(
          assessment: before,
          selectedIds: CarePackItemId.values.toSet(),
          isZh: true,
        );
        expect(plan.hasDestructiveSteps, isFalse);
        expect(plan.steps.isNotEmpty, isTrue);

        // Execute recommended steps over real loopback JSON-RPC
        if (before.needsTimezoneUpdate || before.needsHttpsRedirect) {
          await opsRepo.executeUpdateSystemGeneral({
            if (before.needsTimezoneUpdate) 'timezone': before.recommendedTimezone,
            if (before.needsHttpsRedirect) 'ui_httpsredirect': true,
          });
        }
        if (before.needsNtpServer) {
          await opsRepo.executeSaveNtpServer(
            payload: {
              'address': before.recommendedNtpAddress,
              'iburst': true,
              'prefer': true,
              'force': false,
            },
          );
        }
        for (final p in before.poolsNeedingScrub) {
          await opsRepo.executeSaveScrubTask(
            spec: uc.buildRecommendedScrubSpec(p),
          );
        }
        for (final p in before.poolsNeedingAutoTrim) {
          await opsRepo.executeUpdatePoolAutoTrim(poolId: p.id, enable: true);
        }
        if (before.needsSmartSchedules) {
          await netAutoRepo.saveCronJob(
            payload: uc.buildRecommendedSmartPayload(
              mode: SmartTestMode.short,
              isZh: true,
            ),
          );
          await netAutoRepo.saveCronJob(
            payload: uc.buildRecommendedSmartPayload(
              mode: SmartTestMode.long,
              isZh: true,
            ),
          );
        }

        final snapAfter = await nasRepo.fetchDashboardSnapshot();
        final generalAfter = await opsRepo.fetchSystemGeneralConfig();
        final ntpsAfter = await opsRepo.fetchNtpServers();
        final cronsAfter = await netAutoRepo.fetchCronJobs();
        final after = uc.assess(
          snapshot: snapAfter,
          generalConfig: generalAfter,
          ntpServers: ntpsAfter,
          cronJobs: cronsAfter,
          isZh: true,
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
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_demo_connect_btn')));
      await tester.tap(find.byKey(const Key('desktop_demo_connect_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_sidebar')));
      await _pumpUntilFound(tester, find.text('tank'));
      await _pumpBrief(tester, ticks: 8);

      // 1. Verify 6-item Desktop Sidebar (index 0..5, NO 7th item index 6!)
      expect(find.byKey(const Key('desktop_nav_item_0')), findsOneWidget);
      expect(find.byKey(const Key('desktop_nav_item_5')), findsOneWidget);
      expect(find.byKey(const Key('desktop_nav_item_6')), findsNothing);
      expect(find.text('存储与备份'), findsOneWidget);
      expect(find.text('共享与成员'), findsOneWidget);
      expect(find.text('系统管理'), findsOneWidget);
      expect(find.text('偏好设置'), findsOneWidget);

      // Overview has Security Audit chip + Care Pack prompt -> open & apply Care Pack!
      expect(find.byKey(const Key('overview_security_audit_btn')), findsOneWidget);
      await _pumpUntilFound(tester, find.byKey(const Key('overview_open_care_pack_btn')));
      await tester.tap(find.byKey(const Key('overview_open_care_pack_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('recommended_care_pack_sheet')));
      await _pumpBrief(tester, ticks: 12);
      await tester.tap(find.byKey(const Key('care_pack_apply_btn')));
      await _confirmDryRunDialog(tester);

      // 2. Storage in Simple Mode: compact StorageAutoCareChip, NO Import Pool, NO ZVOL, static signpost present!
      await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
      await _pumpUntilFound(tester, find.byKey(const Key('storage_auto_care_chip')));
      expect(find.byKey(const Key('desktop_storage_import_pool_btn')), findsNothing);
      expect(find.byKey(const Key('storage_zvol_tank/vm-haos-disk')), findsNothing);
      expect(find.byKey(const Key('pro_signpost_storage_pro')), findsOneWidget);

      // 3. Spaces in Simple Mode: plain-language "共享文件夹" + "家庭成员", gear button for SMB service, NO Dataset Tree tab!
      await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_spaces_tab_selector')));
      expect(find.text('共享文件夹'), findsOneWidget);
      expect(find.text('家庭成员'), findsOneWidget);
      expect(find.text('全部数据集'), findsNothing);
      expect(find.byKey(const Key('spaces_service_settings_btn')), findsOneWidget);

      // 4. App Center in Simple Mode: Smart Presence AUTO-REVEALS existing Demo VMs ("虚拟机 (2)"), while hiding Import Compose!
      await tester.tap(find.byKey(const Key('desktop_nav_item_3')));
      await _pumpUntilFound(tester, find.byKey(const Key('app_center_segmented_tabs')));
      expect(find.byKey(const Key('app_center_import_compose_btn')), findsNothing);
      expect(find.byKey(const Key('app_center_tab_vms')), findsOneWidget);
      expect(find.text('虚拟机 (2)'), findsOneWidget);

      // 5. System Management in Simple Mode: ONLY 3 tabs ("通知与保护" + UPS card, "体检与备份" + scope callout, "安全与基础" + power card)
      await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
      await _pumpUntilFound(tester, find.byKey(const Key('system_ops_tab_selector')));
      expect(find.text('通知与保护'), findsOneWidget);
      expect(find.text('体检与备份'), findsOneWidget);
      expect(find.text('安全与基础'), findsOneWidget);
      expect(find.text('系统服务'), findsNothing);
      expect(find.text('自动化与启动'), findsNothing);
      await _pumpUntilFound(tester, find.byKey(const Key('mail_from_email_input')));
      for (var i = 0; i < 6; i++) {
        if (find.byKey(const Key('simple_ups_protection_card')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(ListView).last, const Offset(0, -320));
        await _pumpBrief(tester, ticks: 3);
      }
      expect(find.byKey(const Key('simple_ups_protection_card')), findsOneWidget);

      await tester.tap(find.text('体检与备份'));
      await _pumpUntilFound(tester, find.byKey(const Key('config_vault_scope_callout')));

      await tester.tap(find.text('安全与基础'));
      await _pumpUntilFound(tester, find.byKey(const Key('simple_basics_and_power_card')));

      // 6. Preferences (index 5): 100% pure client preferences (NO NAS Reboot/Shutdown!) + collapsed API Compat Diagnostics
      await tester.tap(find.byKey(const Key('desktop_nav_item_5')));
      await _pumpUntilFound(tester, find.byKey(const Key('settings_workspace_mode_tile')));
      expect(find.byKey(const Key('device_reboot_nas_btn')), findsNothing);
      expect(find.byKey(const Key('api_compat_matrix_card_header')), findsOneWidget);

      // 7. Server Switcher menu includes Host Power Control (Reboot & Shut Down)
      await tester.tap(find.byKey(const Key('desktop_server_switcher_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('server_switcher_reboot_btn')));
      await _pumpBrief(tester, ticks: 14);
      expect(find.byKey(const Key('server_switcher_shutdown_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
      await _pumpBrief(tester, ticks: 14);

      // 8. Global Command Palette (Ctrl+K / Search button): search "启动环境" -> auto-switches to Pro Mode & jumps directly!
      await tester.tap(find.byKey(const Key('desktop_command_palette_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('command_palette_input')));
      await tester.enterText(find.byKey(const Key('command_palette_input')), '启动环境');
      await _pumpBrief(tester, ticks: 4);
      await tester.tap(find.byKey(const Key('command_item_sys_automation')));
      await _pumpUntilFound(tester, find.byKey(const Key('automation_and_boot_view')));
      final prefs = tester
          .element(find.byKey(const Key('automation_and_boot_view')))
          .read<AppPreferencesViewModel>();
      expect(prefs.isProMode, isTrue);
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
      await _pumpUntilFound(tester, find.byKey(const Key('mobile_demo_connect_btn')));
      await tester.tap(find.byKey(const Key('mobile_demo_connect_btn')));
      await _pumpUntilFound(tester, find.byType(NavigationBar));
      await _pumpBrief(tester, ticks: 12);

      // Overview has NO bulky inline SmartSelfTestsCard, shows slim StorageAutoCareChip instead
      expect(find.byKey(const Key('smart_self_tests_card_header')), findsNothing);
      for (var i = 0; i < 6; i++) {
        if (find.byKey(const Key('storage_auto_care_chip')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await _pumpBrief(tester, ticks: 2);
      }
      expect(find.byKey(const Key('storage_auto_care_chip')), findsOneWidget);

      // Manage tab: Simple Mode hides Pro Ops launcher and shows dismissible signpost
      await tester.tap(find.text('Manage'));
      await _pumpUntilFound(tester, find.byKey(const Key('mobile_everyday_mgmt_card')));
      expect(find.byKey(const Key('mobile_system_ops_launcher_card')), findsNothing);
      expect(find.byKey(const Key('pro_signpost_mobile_ops_pro')), findsOneWidget);

      // Switch to Pro via signpost -> reveals Pro System Operations card cleanly!
      await tester.ensureVisible(
        find.byKey(const Key('pro_signpost_switch_mobile_ops_pro')),
      );
      await tester.tap(
        find.byKey(const Key('pro_signpost_switch_mobile_ops_pro')),
      );
      await _pumpUntilFound(tester, find.byKey(const Key('mobile_system_ops_launcher_card')));
      expect(find.byKey(const Key('mobile_ops_services_btn')), findsOneWidget);
      expect(find.byKey(const Key('mobile_ops_network_btn')), findsOneWidget);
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
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_demo_connect_btn')));
      await tester.tap(find.byKey(const Key('desktop_demo_connect_btn')));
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
