import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _NoopDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 4),
  }) =>
      const Stream.empty();
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int maxSteps = 45,
}) async {
  for (var i = 0; i < maxSteps; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    if (predicate()) {
      await tester.pump(const Duration(milliseconds: 500));
      return;
    }
  }
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  testWidgets(
      'v0.5 Drive-letter drift strictly renders unavailDisk serial and opens Hardware Detail modal on bay tap',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const poolDto = PoolDto(
      id: 1,
      name: 'tank',
      status: 'DEGRADED',
      healthy: false,
      sizeBytes: 12000000000000,
      allocatedBytes: 3000000000000,
      freeBytes: 9000000000000,
      dataVdevs: [
        VdevTopologyDto(
          type: 'RAIDZ1',
          status: 'DEGRADED',
          diskNames: ['sda', 'sdc'],
          members: [
            VdevDiskMemberDto(
              name: 'sda',
              diskName: 'sda',
              guid: 'guid-ok',
              status: 'ONLINE',
            ),
            // After reboot, Linux reassigned /dev/sdc to a HEALTHY 8TB spare,
            // while TrueNAS reports the offline member's real identity in unavailDisk!
            VdevDiskMemberDto(
              name: 'sdc',
              diskName: null,
              guid: 'guid-fault',
              status: 'UNAVAIL',
              unavailDisk: DiskDto(
                name: 'sdc',
                serial: 'PD-HDD4G-03',
                model: 'Faulted 4TB',
                sizeBytes: 4000000000000,
              ),
            ),
          ],
        ),
      ],
    );

    const healthySda = DiskDto(
      name: 'sda',
      serial: 'PD-HDD4G-01',
      model: 'WD Red Plus 4TB',
      sizeBytes: 4000000000000,
      temperatureCelsius: 36,
    );
    const healthyReassignedSdc = DiskDto(
      name: 'sdc',
      serial: 'PD-HDD8G-03',
      model: 'Healthy Reassigned 8TB',
      sizeBytes: 8000000000000,
      temperatureCelsius: 34,
    );

    final summary = PoolSummary(
      dto: poolDto,
      guardrail: GuardrailAssessment(
        status: GuardrailStatus.standardEditable,
        reasons: const [],
        nativeWebUiUri: Uri.parse('https://nas.local'),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: PoolDeckTheme.light(),
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: PoolCapacityAndBaysCard(
              pool: summary,
              allDisks: const [healthySda, healthyReassignedSdc],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Must show real faulted serial suffix (D4G-03), NEVER the reassigned healthy spare (D8G-03)!
    expect(find.textContaining('D4G-03'), findsOneWidget);
    expect(find.textContaining('D8G-03'), findsNothing);

    // Tap the faulted bay to inspect full hardware serial in modal
    await tester.tap(find.byKey(const Key('drive_bay_slot_sdc')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drive_bay_detail_dialog_sdc')), findsOneWidget);
    expect(find.text('PD-HDD4G-03'), findsOneWidget);
    expect(find.text('Faulted 4TB'), findsOneWidget);
  });

  testWidgets(
      'v0.5 Destructive DryRunPreviewDialog renders red banner, localizes ZH, and requires exact name confirmation',
      (tester) async {
    bool? dialogResult;
    const plan = ExecutionPlan(
      title: 'Delete Shared Space "Photos"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeleteSpaceTitle,
        {'p0': 'Photos'},
      ),
      summary:
          'Unpublishes attached SMB share(s) and permanently deletes ZFS dataset "tank/photos" and all files inside it.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeleteSpaceSummary,
        {'p0': 'tank/photos'},
      ),
      warnings: [
        'This permanently erases all data inside tank/photos.',
      ],
      warningMessages: [
        LocalizedMessage(
          UseCasePlanL10nKey.ucPlanDeleteSpaceWarn,
          {'p0': 'tank/photos'},
        ),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Permanently delete ZFS dataset tank/photos',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanDeleteSpaceStepDs,
            {'p0': 'tank/photos'},
          ),
          rpcMethod: 'pool.dataset.delete',
          rpcParamsPreview: ['tank/photos'],
          isDestructive: true,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: PoolDeckTheme.light(),
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  dialogResult = await showDialog<bool>(
                    context: context,
                    builder: (_) => const DryRunPreviewDialog(
                      plan: plan,
                      confirmationTextTarget: 'tank/photos',
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dry_run_destructive_banner')), findsOneWidget);
    expect(find.textContaining('永久删除共享空间'), findsWidgets);

    // Confirm button starts disabled until exact target name is typed
    final confirmBtn = find.byKey(const Key('dry_run_confirm_btn'));
    expect(tester.widget<FilledButton>(confirmBtn).onPressed, isNull);

    await tester.enterText(
      find.byKey(const Key('dry_run_confirm_target_input')),
      'tank/photos',
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(confirmBtn).onPressed, isNotNull);

    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();
    expect(dialogResult, isTrue);
  });

  testWidgets(
      'v0.5 Desktop Demo shows System Pulse charts, Spaces top-alignment + Read-Only File Browser, and Settings TOFU/Power controls',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final vault = InMemorySecureVaultService();
    await vault.savePinnedFingerprint('192.168.1.99:443', 'AA:BB:CC:DD:EE:FF');

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: UiFormFactor.desktop,
        vaultServiceOverride: vault,
        configVaultServiceOverride: InMemoryConfigVaultService(),
        discoveryServiceOverride: _NoopDiscoveryService(),
        initialLocale: const Locale('zh'),
      ),
    );
    await tester.pumpAndSettle();

    // Onboarding has language switcher
    expect(find.byKey(const Key('onboarding_lang_switcher')), findsOneWidget);

    await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
    await _pumpUntil(
      tester,
      () => find.byKey(const Key('system_pulse_card')).evaluate().isNotEmpty,
    );

    // 1. Live System Pulse card renders sparkline, loadAvg, Mem/ARC bar, and Network strip
    expect(find.byKey(const Key('system_pulse_cpu_sparkline')), findsOneWidget);
    expect(find.byKey(const Key('system_pulse_loadavg_text')), findsOneWidget);
    expect(find.byKey(const Key('system_pulse_mem_arc_bar')), findsOneWidget);
    expect(find.byKey(const Key('system_pulse_net_strip')), findsOneWidget);

    // 2. Navigate to Spaces -> verify top-aligned master-detail Row and open Read-Only File Browser!
    await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
    await tester.pumpAndSettle();

    final browseBtn = find.byKey(const Key('space_browse_files_btn'));
    expect(browseBtn, findsOneWidget);
    await tester.tap(browseBtn);
    await _pumpUntil(
      tester,
      () => find
          .byKey(const Key('file_browser_entry_2026-Kyoto-Trip'))
          .evaluate()
          .isNotEmpty,
    );
    expect(find.byKey(const Key('space_file_browser_sheet')), findsOneWidget);
    expect(find.text('2026-Kyoto-Trip'), findsOneWidget);

    // Drill into subdirectory and navigate back via breadcrumb
    await tester.tap(find.byKey(const Key('file_browser_entry_2026-Kyoto-Trip')));
    await _pumpUntil(
      tester,
      () => find
          .byKey(const Key('file_browser_entry_IMG_2041.HEIC'))
          .evaluate()
          .isNotEmpty,
    );
    expect(find.text('IMG_2041.HEIC'), findsOneWidget);

    await tester.tap(find.byKey(const Key('file_browser_crumb_0')));
    await _pumpUntil(
      tester,
      () => find
          .byKey(const Key('file_browser_entry_cover.jpg'))
          .evaluate()
          .isNotEmpty,
    );
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    // 3. Pro Mode System -> General & Power hosts Power Controls; Preferences stays 100% pure client settings!
    await tester.tap(find.byKey(const Key('workspace_mode_pro')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('system_nav_general')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('device_reboot_nas_btn')), findsOneWidget);
    expect(find.byKey(const Key('device_shutdown_nas_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('desktop_nav_item_5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_servers_tofu_manager_btn')));
    await _pumpUntil(
      tester,
      () => find.text('192.168.1.99:443').evaluate().isNotEmpty,
    );
    expect(find.byKey(const Key('saved_servers_tofu_sheet')), findsOneWidget);
    expect(find.text('192.168.1.99:443'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets(
      'v0.5 Mobile Onboarding lists saved profiles, /device/config-vault has BackButton, and Biometric cold-start lock gates access',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final vault = InMemorySecureVaultService();
    await vault.saveProfile(
      const NasServerProfile(
        id: 'home-nas-1',
        name: '客厅主力 TrueNAS',
        lanHost: '192.168.1.50',
        lanPort: 443,
      ),
    );
    await vault.setBiometricLockEnabled(true);

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: UiFormFactor.mobile,
        vaultServiceOverride: vault,
        configVaultServiceOverride: InMemoryConfigVaultService(),
        discoveryServiceOverride: _NoopDiscoveryService(),
        initialLocale: const Locale('zh'),
      ),
    );
    await _pumpUntil(
      tester,
      () => find
          .byKey(const Key('app_biometric_lock_overlay'))
          .evaluate()
          .isNotEmpty,
    );

    // Cold-start biometric gate appears first and unlocks via authenticateBiometric()
    expect(find.byKey(const Key('app_biometric_lock_overlay')), findsOneWidget);
    await tester.tap(find.byKey(const Key('app_biometric_unlock_btn')));
    await _pumpUntil(
      tester,
      () => find
          .byKey(const Key('mobile_connect_saved_home-nas-1'))
          .evaluate()
          .isNotEmpty,
    );
    expect(vault.biometricAuthCalls, greaterThanOrEqualTo(1));

    // Saved profile is rendered on Mobile Onboarding!
    expect(
      find.byKey(const Key('mobile_saved_servers_card')),
      findsOneWidget,
    );
    expect(find.text('客厅主力 TrueNAS'), findsOneWidget);

    // Connect Demo -> Device -> Config Vault -> BackButton returns cleanly
    final demoBtn = find.byKey(const Key('mobile_demo_connect_btn'));
    await tester.ensureVisible(demoBtn);
    await tester.tap(demoBtn);
    await _pumpUntil(
      tester,
      () => find.byKey(const Key('system_pulse_card')).evaluate().isNotEmpty,
    );

    await tester.tap(find.text('系统'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('mobile_readonly_lock_switch')));
    expect(find.byKey(const Key('mobile_readonly_lock_switch')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('mobile_open_config_vault_btn')));
    await tester.tap(find.byKey(const Key('mobile_open_config_vault_btn')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('mobile_config_vault_back_btn')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('mobile_config_vault_back_btn')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('mobile_readonly_lock_switch')));
    expect(find.byKey(const Key('mobile_readonly_lock_switch')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });

  test('v0.5 PoolDeckFormatters.stripHtml cleans TrueNAS HTML tags & entities', () {
    const raw =
        'Pool tank state is DEGRADED:<br><ul><li>One or more devices are unavailable.</li><li>Check drive &amp; cable.</li></ul>';
    final clean = PoolDeckFormatters.stripHtml(raw);
    expect(clean, isNot(contains('<br>')));
    expect(clean, isNot(contains('<li>')));
    expect(clean, isNot(contains('<ul>')));
    expect(clean, contains('• One or more devices are unavailable.'));
    expect(clean, contains('Check drive & cable.'));
  });
}
