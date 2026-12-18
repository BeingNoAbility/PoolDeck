import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/apps/installed_app_edit_sheet.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

Widget _wrapApp({
  required Widget child,
  DashboardViewModel? dashVm,
  AppPreferencesViewModel? prefsVm,
  Locale locale = const Locale('zh'),
  bool disableAnimations = true,
}) {
  final providers = <SingleChildWidget>[
    if (dashVm != null)
      ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
    if (prefsVm != null)
      ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
  ];

  Widget app = MaterialApp(
    locale: locale,
    theme: PoolDeckTheme.light(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: disableAnimations
        ? (ctx, w) => MediaQuery(
              data: MediaQuery.of(ctx).copyWith(disableAnimations: true),
              child: w!,
            )
        : null,
    home: Scaffold(body: child),
  );
  if (providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}

Future<({
  EmbeddedDemoTrueNasServer server,
  TrueNasRpcClient rpc,
  SessionRepository repo,
  DashboardViewModel dashVm,
  InMemorySecureVaultService vault,
  Directory tmpDir,
})> _connectDemo({
  SessionAccessMode accessMode = SessionAccessMode.fullAdmin,
  bool enableDemoPeriodicTimers = false,
}) async {
  final server = EmbeddedDemoTrueNasServer();
  await server.start();
  final rpc = TrueNasRpcClient();
  final vault = InMemorySecureVaultService();
  final tmpDir = Directory.systemTemp.createTempSync('pooldeck_v071_');
  final configVault = LocalFileConfigVaultService(rootDirectory: tmpDir);
  final repo = SessionRepository(
    rpcClient: rpc,
    vaultService: vault,
    configVaultService: configVault,
    endpointResolver: EndpointResolver(),
  );
  final profile = NasServerProfile(
    id: 'demo-v071',
    name: 'PoolDeck Lab NAS',
    lanHost: '127.0.0.1',
    lanPort: server.port,
    useTls: false,
    isDemo: true,
  );
  await repo.connect(
    profile: profile,
    apiKey: '1-demo-pooldeck-key',
    readOnlyMode: accessMode == SessionAccessMode.clientReadOnly,
  );
  final dashVm = DashboardViewModel(
    sessionRepository: repo,
    enableDemoPeriodicTimers: enableDemoPeriodicTimers,
  );
  await dashVm.refresh();
  return (
    server: server,
    rpc: rpc,
    repo: repo,
    dashVm: dashVm,
    vault: vault,
    tmpDir: tmpDir,
  );
}

Future<void> _disposeDemo(({
  EmbeddedDemoTrueNasServer server,
  TrueNasRpcClient rpc,
  SessionRepository repo,
  DashboardViewModel dashVm,
  InMemorySecureVaultService vault,
  Directory tmpDir,
}) ctx) async {
  ctx.dashVm.dispose();
  await ctx.repo.disconnect();
  await ctx.rpc.dispose();
  await ctx.server.stop();
  if (ctx.tmpDir.existsSync()) {
    ctx.tmpDir.deleteSync(recursive: true);
  }
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('Phase 1 — Two-Tier Auto-Refresh Engine & Lifecycle Governance', () {
    test('AppPreferencesViewModel persists all 5 DashboardRefreshPreset values',
        () async {
      final vault = InMemorySecureVaultService();
      final prefsStore = InMemoryUiPreferencesStore();
      final prefs = AppPreferencesViewModel(
        vaultService: vault,
        prefsStore: prefsStore,
      );
      await prefs.initialize();
      expect(prefs.refreshPreset, DashboardRefreshPreset.balanced);
      expect(prefs.refreshPreset.pulseInterval, const Duration(seconds: 15));
      expect(prefs.refreshPreset.fullInterval, const Duration(seconds: 60));

      for (final preset in DashboardRefreshPreset.values) {
        prefs.setRefreshPreset(preset);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        final reloaded = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: prefsStore,
        );
        await reloaded.initialize();
        expect(reloaded.refreshPreset, preset);
      }
    });

    test(
        'DashboardViewModel schedules dual timers, pauses in background, resumes in foreground, and executes lightweight refreshPulseOnly',
        () async {
      final ctx = await _connectDemo(enableDemoPeriodicTimers: true);
      addTearDown(() => _disposeDemo(ctx));

      expect(ctx.dashVm.hasActiveAutoRefreshTimers, isTrue);
      expect(ctx.dashVm.lastPulseUpdatedAt, isNotNull);
      expect(ctx.dashVm.lastFullRefreshedAt, isNotNull);

      // Pause app -> immediately cancels periodic timers (zero background drain)
      ctx.dashVm.onAppPaused();
      expect(ctx.dashVm.hasActiveAutoRefreshTimers, isFalse);

      // Resume app -> restores periodic timers cleanly
      ctx.dashVm.onAppResumed();
      expect(ctx.dashVm.hasActiveAutoRefreshTimers, isTrue);

      // Switch to manual -> cancels periodic timers completely
      ctx.dashVm.setRefreshPreset(DashboardRefreshPreset.manual);
      expect(ctx.dashVm.hasActiveAutoRefreshTimers, isFalse);

      // Switch to realtime -> restores periodic timers
      ctx.dashVm.setRefreshPreset(DashboardRefreshPreset.realtime);
      expect(ctx.dashVm.hasActiveAutoRefreshTimers, isTrue);

      // Lightweight single-RPC pulse update refreshes timestamp & pulse DTO
      final beforeTs = ctx.dashVm.lastPulseUpdatedAt!;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await ctx.dashVm.refreshPulseOnly();
      expect(ctx.dashVm.lastPulseUpdatedAt!.isAfter(beforeTs), isTrue);
      expect(ctx.dashVm.snapshot?.systemPulse, isNotNull);
    });

    testWidgets(
        'SystemPulseCard exposes quick refresh preset pill and switches presets cleanly',
        (tester) async {
      final ctx = await tester.runAsync(() => _connectDemo());
      addTearDown(() => tester.runAsync(() => _disposeDemo(ctx!)));

      var selected = DashboardRefreshPreset.balanced;
      var manualCount = 0;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return _wrapApp(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: SystemPulseCard(
                  snapshot: ctx!.dashVm.snapshot!,
                  refreshPreset: selected,
                  lastUpdatedAt: DateTime(2026, 12, 10, 14, 30, 5),
                  onRefreshPresetChanged: (p) => setState(() => selected = p),
                  onManualRefresh: () => manualCount++,
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pulse_refresh_preset_btn')), findsOneWidget);
      expect(find.textContaining('15s 自动'), findsOneWidget);
      expect(find.textContaining('14:30:05'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pulse_refresh_preset_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pulse_preset_realtime')));
      await tester.pumpAndSettle();
      expect(selected, DashboardRefreshPreset.realtime);
      expect(find.textContaining('5s 自动'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pulse_refresh_preset_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pulse_preset_refresh_now')));
      await tester.pumpAndSettle();
      expect(manualCount, 1);
    });
  });

  group('Phase 2 — Installed App Online Config / Compose Editing (app.config + app.update)', () {
    testWidgets(
        'Custom Compose app loads YAML via app.config, enforces Red high-risk linter, previews Dry-Run, and saves via app.update',
        (tester) async {
      final ctx = await tester.runAsync(() => _connectDemo());
      addTearDown(() => tester.runAsync(() => _disposeDemo(ctx!)));

      final customApp = ctx!.dashVm.snapshot!.installedApps
          .firstWhere((a) => a.customApp);
      final prefs = AppPreferencesViewModel(vaultService: ctx.vault);

      await tester.pumpWidget(
        _wrapApp(
          dashVm: ctx.dashVm,
          prefsVm: prefs,
          child: InstalledAppEditSheet(app: customApp),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump();
        if (find.byKey(const Key('app_edit_yaml_input')).evaluate().isNotEmpty) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }

      expect(find.byKey(const Key('app_edit_yaml_input')), findsOneWidget);

      // Inject a Red high-risk `privileged: true` directive -> must lock save until acknowledged
      const riskyYaml = '''
services:
  app:
    image: nginx:1.27-alpine
    privileged: true
    ports:
      - "8096:80"
''';
      await tester.enterText(
        find.byKey(const Key('app_edit_yaml_input')),
        riskyYaml,
      );
      await tester.tap(find.byKey(const Key('app_edit_lint_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app_edit_risk_box')), findsOneWidget);
      expect(
        find.byKey(const Key('app_edit_high_risk_checkbox')),
        findsOneWidget,
      );
      final saveBtnBefore = tester.widget<FilledButton>(
        find.byKey(const Key('app_edit_save_compose_btn')),
      );
      expect(saveBtnBefore.onPressed, isNull);

      // Acknowledge high-risk warning -> save unlocks -> opens Dry-Run -> updates app via app.update
      await tester.ensureVisible(
        find.byKey(const Key('app_edit_high_risk_checkbox')),
      );
      await tester.tap(find.byKey(const Key('app_edit_high_risk_checkbox')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('app_edit_save_compose_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dry_run_confirm_btn')), findsOneWidget);

      // High-risk Dry-Run or normal Dry-Run confirmation
      final ackCheck = find.byKey(const Key('dry_run_destructive_ack_checkbox'));
      if (ackCheck.evaluate().isNotEmpty) {
        await tester.tap(ackCheck);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
      for (var i = 0; i < 40; i++) {
        await tester.pump();
        if (find.byKey(const Key('job_progress_done_btn')).evaluate().isNotEmpty) {
          await tester.tap(find.byKey(const Key('job_progress_done_btn')));
          await tester.pumpAndSettle();
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }

      // Verify embedded demo server persisted updated YAML in app.config
      final updatedCfg = await tester.runAsync(
        () => ctx.dashVm.fetchAppConfig(customApp.name),
      );
      expect(
        updatedCfg?['custom_compose_config_string']?.toString(),
        contains('nginx:1.27-alpine'),
      );
    });

    testWidgets(
        'Read-Only mode inspects app.config YAML safely while locking save button',
        (tester) async {
      final ctx = await tester.runAsync(
        () => _connectDemo(accessMode: SessionAccessMode.clientReadOnly),
      );
      addTearDown(() => tester.runAsync(() => _disposeDemo(ctx!)));

      final customApp = ctx!.dashVm.snapshot!.installedApps
          .firstWhere((a) => a.customApp);
      final prefs = AppPreferencesViewModel(vaultService: ctx.vault);

      await tester.pumpWidget(
        _wrapApp(
          dashVm: ctx.dashVm,
          prefsVm: prefs,
          child: InstalledAppEditSheet(app: customApp),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump();
        if (find.byKey(const Key('app_edit_yaml_input')).evaluate().isNotEmpty) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }

      expect(find.byKey(const Key('app_edit_yaml_input')), findsOneWidget);
      // Save button MUST be present and strictly disabled in read-only mode
      final saveFinder = find.byKey(const Key('app_edit_save_compose_btn'));
      expect(saveFinder, findsOneWidget);
      expect(tester.widget<FilledButton>(saveFinder).onPressed, isNull);
    });
  });

  group('Phase 3 — TrueNAS 25.10 Disk Thermal Telemetry & Hardware Details', () {
    test(
        'DiskDto parses RPM/standby/APM and fetchDiskThermalStats reads disk.temperature_agg & disk.temperature_alerts',
        () async {
      final ctx = await _connectDemo();
      addTearDown(() => _disposeDemo(ctx));

      final sdb = ctx.dashVm.snapshot!.physicalDisks
          .firstWhere((d) => d.name == 'sdb');
      expect(sdb.rotationRate, 5640);
      expect(sdb.hddStandby, 'ALWAYS ON');
      expect(sdb.advPowerMgmt, 'DISABLED');
      expect(sdb.subsystem, 'scsi');

      final statsSdb = await ctx.dashVm.fetchDiskThermalStats('sdb');
      expect(statsSdb, isNotNull);
      expect(statsSdb!.hasRange, isTrue);
      expect(statsSdb.minC, 33.0);
      expect(statsSdb.avgC, 35.5);
      expect(statsSdb.maxC, 39.0);
      expect(statsSdb.alertMessages, isEmpty);

      final statsSde = await ctx.dashVm.fetchDiskThermalStats('sde');
      expect(statsSde, isNotNull);
      expect(statsSde!.alertMessages, isNotEmpty);
      expect(statsSde.alertMessages.first, contains('46°C'));
    });

    testWidgets(
        'Drive Hardware Details dialog displays 24h thermal range, RPM/standby params, and TrueNAS 25.10 health note',
        (tester) async {
      final ctx = await tester.runAsync(() => _connectDemo());
      addTearDown(() => tester.runAsync(() => _disposeDemo(ctx!)));

      final pool = ctx!.dashVm.snapshot!.pools.first;
      await tester.pumpWidget(
        _wrapApp(
          dashVm: ctx.dashVm,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: PoolCapacityAndBaysCard(
              pool: pool,
              allDisks: ctx.dashVm.snapshot!.physicalDisks,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First active pool (<= 8 bays) starts expanded automatically; tap sdb directly!
      final sdbSlot = find.byKey(const Key('drive_bay_slot_sdb'));
      await tester.ensureVisible(sdbSlot);
      await tester.tap(sdbSlot);
      for (var i = 0; i < 30; i++) {
        await tester.pump();
        if (find.textContaining('33.0°C').evaluate().isNotEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }

      expect(find.byKey(const Key('drive_bay_detail_dialog_sdb')), findsOneWidget);
      expect(find.byKey(const Key('drive_thermal_stats_section')), findsOneWidget);
      expect(find.textContaining('5640 RPM'), findsOneWidget);
      expect(find.textContaining('常开（不自动休眠）'), findsOneWidget);
      expect(find.textContaining('33.0°C'), findsOneWidget);
      expect(find.textContaining('39.0°C'), findsOneWidget);
      expect(find.byKey(const Key('drive_native_health_card')), findsOneWidget);
      expect(find.textContaining('Scrutiny'), findsOneWidget);
    });
  });

  group('Phase 4 — Remaining Blind-Eval Micro-UX & Consistency Closure', () {
    testWidgets(
        'HealthStatusBanner invokes onTapAlerts when alerts > 0 and hides affordance when healthy',
        (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        _wrapApp(
          child: Column(
            children: [
              HealthStatusBanner(
                level: OverallHealthLevel.attention,
                alertCount: 2,
                onTapAlerts: () => tapped++,
              ),
              const SizedBox(height: 12),
              const HealthStatusBanner(
                level: OverallHealthLevel.healthy,
                alertCount: 0,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('health_status_banner_alerts_tap')),
        findsOneWidget,
      );
      expect(find.text('查看 2 条告警'), findsOneWidget);
      await tester.tap(find.byKey(const Key('health_status_banner_alerts_tap')));
      await tester.pumpAndSettle();
      expect(tapped, 1);
    });

    test('TofuTrustDialog.formatFingerprintLines breaks cleanly on 8-byte boundaries',
        () {
      const fp =
          'AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:A1:B2:C3:D4:E5:F6:07:18:29:3A:4B:5C:6D:7E:8F:90';
      final formatted = TofuTrustDialog.formatFingerprintLines(fp);
      final lines = formatted.split('\n');
      expect(lines.length, 4);
      for (final line in lines) {
        final pairs = line.split(':');
        expect(pairs.length, 8);
        for (final p in pairs) {
          expect(p.length, 2);
        }
      }
    });

    testWidgets(
        'UnusedDriveBaysTray hides inline wipe on blank drives (tucking into detail Advanced section) while keeping inline wipe for exportedZpool drives',
        (tester) async {
      DiskDto? wipedDisk;
      const blankDisk = DiskDto(
        name: 'sdf',
        serial: 'ST8000-CLEAN',
        model: 'Seagate IronWolf 8TB',
        sizeBytes: 8001563222016,
        type: 'HDD',
        bus: 'SATA',
        isUnused: true,
      );
      const stalePoolDisk = DiskDto(
        name: 'sdi',
        serial: 'ST8000-OLDPOOL',
        model: 'Seagate IronWolf 8TB',
        sizeBytes: 8001563222016,
        type: 'HDD',
        bus: 'SATA',
        isUnused: true,
        exportedZpool: 'legacy-pool',
      );

      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapApp(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: UnusedDriveBaysTray(
              unusedDisks: const [blankDisk, stalePoolDisk],
              onWipeDisk: (d) => wipedDisk = d,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Blank drive has NO inline yellow wipe button; stale exportedZpool drive DOES
      expect(find.byKey(const Key('wipe_unused_disk_sdf')), findsNothing);
      expect(find.byKey(const Key('wipe_unused_disk_sdi')), findsOneWidget);

      // Tapping blank drive opens detail dialog -> expand collapsed Advanced Maintenance -> wipe button appears
      await tester.tap(find.byKey(const Key('unused_disk_slot_sdf')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('drive_bay_detail_dialog_sdf')), findsOneWidget);
      expect(find.byKey(const Key('wipe_unused_disk_detail_sdf')), findsNothing);

      final advHeader = find.byKey(const Key('drive_detail_advanced_header_sdf'));
      await tester.ensureVisible(advHeader);
      await tester.pumpAndSettle();
      await tester.tap(advHeader);
      await tester.pumpAndSettle();

      final detailWipeBtn = find.byKey(const Key('wipe_unused_disk_detail_sdf'));
      await tester.ensureVisible(detailWipeBtn);
      await tester.pumpAndSettle();
      await tester.tap(detailWipeBtn);
      await tester.pumpAndSettle();
      expect(wipedDisk?.name, 'sdf');
    });

    testWidgets(
        'AddFamilyMemberDialog requires DryRunPreviewDialog with masked password and aborts cleanly on cancel',
        (tester) async {
      final ctx = await tester.runAsync(() => _connectDemo());
      addTearDown(() => tester.runAsync(() => _disposeDemo(ctx!)));
      final prefs = AppPreferencesViewModel(vaultService: ctx!.vault)
        ..setProMode(true);
      final initialCount = ctx.dashVm.snapshot!.familyMembers.length;

      await tester.pumpWidget(
        _wrapApp(
          dashVm: ctx.dashVm,
          prefsVm: prefs,
          child: const AddFamilyMemberDialog(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('add_family_username_field')),
        'bob_test',
      );
      await tester.enterText(
        find.byKey(const Key('add_family_fullname_field')),
        'Bob Test',
      );
      await tester.enterText(
        find.byKey(const Key('add_family_password_field')),
        'UltraSecret99!',
      );
      await tester.enterText(
        find.byKey(const Key('add_family_confirm_password_field')),
        'UltraSecret99!',
      );
      await tester.tap(find.byKey(const Key('add_family_submit_btn')));
      await tester.pumpAndSettle();

      // Dry-Run Preview opens, shows user.create + masked password, NEVER raw password
      expect(find.byType(DryRunPreviewDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DryRunPreviewDialog),
          matching: find.textContaining('UltraSecret99!'),
        ),
        findsNothing,
      );
      // Raw JSON payload is collapsed by default; expand to inspect redacted password
      await tester.tap(find.byIcon(Icons.code_rounded));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(DryRunPreviewDialog),
          matching: find.textContaining('••••••'),
        ),
        findsOneWidget,
      );

      // Cancel Dry-Run -> member is NOT created
      await tester.tap(
        find.descendant(
          of: find.byType(DryRunPreviewDialog),
          matching: find.byType(TextButton),
        ),
      );
      await tester.pumpAndSettle();

      await tester.runAsync(() => ctx.dashVm.refresh());
      expect(ctx.dashVm.snapshot!.familyMembers.length, initialCount);
    });

    testWidgets('TofuTrustDialog renders 8-byte-pair wrapped fingerprint cleanly',
        (tester) async {
      final cert = TofuCertificateInfo(
        host: '192.0.2.10',
        port: 443,
        sha256Fingerprint:
            'AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:A1:B2:C3:D4:E5:F6:07:18:29:3A:4B:5C:6D:7E:8F:90',
        subject: 'CN=truenas.local',
        issuer: 'CN=truenas.local',
        startValidity: DateTime.utc(2025, 1, 1),
        endValidity: DateTime.utc(2030, 1, 1),
      );
      await tester.pumpWidget(
        _wrapApp(child: TofuTrustDialog(certificate: cert)),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('AA:BB:CC:DD:EE:FF:00:11\n22:33:44:55:66:77:88:99'),
        findsOneWidget,
      );
    });
  });
}
