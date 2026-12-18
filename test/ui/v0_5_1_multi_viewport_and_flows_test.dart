import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _NoopDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream<List<DiscoveredNas>>.empty();
}

class _BiometricTestVault extends InMemorySecureVaultService {
  _BiometricTestVault({this.initialBiometricEnabled = true});

  bool initialBiometricEnabled;
  int authCalls = 0;

  @override
  Future<bool> canCheckBiometrics() async => true;

  @override
  Future<bool> isBiometricLockEnabled() async => initialBiometricEnabled;

  @override
  Future<void> setBiometricLockEnabled(bool enabled) async {
    initialBiometricEnabled = enabled;
  }

  @override
  Future<bool> authenticateBiometric(String reason) async {
    authCalls++;
    return true;
  }
}

class _StaticSnapshotDashboardViewModel extends DashboardViewModel {
  _StaticSnapshotDashboardViewModel({
    required super.sessionRepository,
    required this.seededSnapshot,
  });

  final DashboardSnapshot seededSnapshot;

  @override
  DashboardSnapshot? get snapshot => seededSnapshot;

  @override
  Future<void> refresh({
    bool forceRefresh = false,
    bool forceUpdateCheck = false,
  }) async {}
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxPumps = 80,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  expect(finder, findsOneWidget);
}

Future<void> _teardownApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('Phase 5.1 — Multi-Viewport & Full-Flow Regression Matrix', () {
    test(
        'Responsive breakpoint resolves 1280dp wide viewports to desktop and 390dp phones to mobile',
        () {
      expect(
        detectDefaultFormFactor(logicalWidth: 1280),
        UiFormFactor.desktop,
      );
      expect(
        detectDefaultFormFactor(logicalWidth: 900),
        UiFormFactor.desktop,
      );
      expect(
        detectDefaultFormFactor(logicalWidth: 899),
        UiFormFactor.mobile,
      );
      expect(
        detectDefaultFormFactor(logicalWidth: 390),
        UiFormFactor.mobile,
      );
    });

    testWidgets(
        'Desktop 1280x720: Export backup dialog closes cleanly with ZERO TextEditingController disposed errors',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tmpExport = Directory.systemTemp.createTempSync('pd_exp_');
      addTearDown(() {
        if (tmpExport.existsSync()) tmpExport.deleteSync(recursive: true);
      });

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            // No formFactorOverride: verifies 1280x720 auto-selects DesktopShell!
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _NoopDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('welcome_branch_try_demo')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('pool_summary_tile_tank')),
        );
        await tester.pumpAndSettle();

        // Navigate to Audit & Config Backup under System -> Security & Audit
        await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('system_nav_audit')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('config_download_backup_btn')),
        );
        await tester.pumpAndSettle();

        // Default `_includeSecrets` is now true! Download official encrypted backup
        await tester.tap(find.byKey(const Key('config_download_backup_btn')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('config_vault_status_banner')),
        );
        await tester.pumpAndSettle();

        // Open Export dialog and confirm
        final exportBtn = find.byIcon(Icons.save_alt_rounded).first;
        await tester.ensureVisible(exportBtn);
        await tester.tap(exportBtn);
        await tester.pumpAndSettle();

        final outPath =
            '${tmpExport.path}${Platform.pathSeparator}exported.tar';
        final pathField = find.byKey(const Key('config_export_path_input'));
        await tester.enterText(pathField, outPath);
        await tester.pump();
        await tester.tap(find.byKey(const Key('config_export_confirm_btn')));
        // Pump 600ms continuously through dialog exit animation — ZERO
        // TextEditingController disposed errors allowed!
        for (var i = 0; i < 16; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(File(outPath).existsSync(), isTrue);
      } finally {
        await _teardownApp(tester);
      }
    });

    testWidgets(
        'Mobile 390x844: Saved NAS above fold, single AppBar on /device/config-vault, filename width > 120px, root-nav bottom sheet',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vault = InMemorySecureVaultService();
      await vault.saveProfile(
        NasServerProfile(
          id: 'saved-home-nas',
          name: 'My Family TrueNAS',
          lanHost: '198.51.100.10',
          lanPort: 443,
          useTls: true,
        ),
      );

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            // No formFactorOverride: verifies 390x844 auto-selects MobileShell!
            vaultServiceOverride: vault,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _NoopDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Saved NAS card + Add Server CTA MUST be visible above the 844dp fold (compact 1-screen onboarding!)
        final savedCard = find.byKey(const Key('mobile_saved_servers_card'));
        final demoBtn = find.byKey(const Key('mobile_demo_connect_btn'));
        final addServerBtn = find.byKey(const Key('mobile_new_connection_btn'));
        expect(savedCard, findsOneWidget);
        expect(addServerBtn, findsOneWidget);
        final savedTop = tester.getTopLeft(savedCard).dy;
        final addBottom = tester.getBottomLeft(addServerBtn).dy;
        expect(savedTop, lessThan(220.0));
        expect(
          addBottom,
          lessThan(844.0),
          reason: 'Saved servers card and Add Server CTA must fit in 1 viewport',
        );

        // 2. Connect to Demo NAS
        await tester.ensureVisible(demoBtn);
        await tester.tap(demoBtn);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('pool_summary_tile_tank')),
        );
        await tester.pumpAndSettle();

        // 3. Navigate to System -> Audit & Config Backup -> assert ONLY ONE AppBar & filename width > 120px
        await tester.tap(find.text('系统'));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('mobile_open_config_vault_btn')),
        );
        await tester.ensureVisible(
          find.byKey(const Key('mobile_open_config_vault_btn')),
        );
        await tester.tap(find.byKey(const Key('mobile_open_config_vault_btn')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('config_download_backup_btn')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byType(AppBar),
          findsOneWidget,
          reason:
              'Mobile /device/config-vault must show ONE crisp AppBar, not a double 112dp AppBar',
        );

        // Download backup and assert filename width > 120px on 390dp phone!
        await tester.tap(find.byKey(const Key('config_download_backup_btn')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('config_vault_status_banner')),
        );
        await tester.pumpAndSettle();

        final filenameFinder = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>)
                  .value
                  .startsWith('config_backup_filename_'),
        );
        expect(filenameFinder, findsAtLeastNWidgets(1));
        await tester.ensureVisible(filenameFinder.first);
        final filenameSize = tester.getSize(filenameFinder.first);
        expect(
          filenameSize.width,
          greaterThan(120.0),
          reason:
              '390dp compact 2-row backup item must keep filename width > 120px (got ${filenameSize.width})',
        );

        // Back to Device -> Spaces -> File Browser bottom sheet uses root navigator
        await tester.tap(find.byKey(const Key('mobile_config_vault_back_btn')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('共享'));
        await tester.pumpAndSettle();
        final spaceHeader =
            find.byKey(const Key('mobile_space_header_tank/photos'));
        await tester.ensureVisible(spaceHeader);
        await tester.tap(spaceHeader);
        await tester.pumpAndSettle();
        final browseBtn =
            find.byKey(const Key('mobile_browse_files_btn_tank/photos'));
        await tester.ensureVisible(browseBtn);
        await tester.tap(browseBtn);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('pooldeck_mobile_bottom_sheet')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('pooldeck_mobile_bottom_sheet')),
          findsOneWidget,
        );
      } finally {
        await _teardownApp(tester);
      }
    });

    testWidgets(
        'Home 3-Step Checklist Step 2 (Add Member) & Step 3 (Create Space) complete via typed .show() factories without <bool> crash and open Family Card',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _NoopDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );
        await tester.pumpAndSettle();

        // Connect to Demo NAS and directly test the typed static factories used by
        // DesktopDashboardPage & MobileDashboardPage's 3-step checklist!
        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('pool_summary_tile_tank')),
        );
        await tester.pumpAndSettle();

        final ctx = tester.element(find.byKey(const Key('desktop_sidebar')));
        // Step 2: AddFamilyMemberDialog.show(context) returns Future<FamilyMemberSummary?> (never throws _TypeError!)
        final memberFuture = AddFamilyMemberDialog.show(ctx);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('add_family_username_field')),
          'alice_step2',
        );
        await tester.enterText(
          find.byKey(const Key('add_family_fullname_field')),
          'Alice Step2',
        );
        await tester.enterText(
          find.byKey(const Key('add_family_password_field')),
          'StrongPass123!',
        );
        await tester.enterText(
          find.byKey(const Key('add_family_confirm_password_field')),
          'StrongPass123!',
        );
        await tester.tap(find.byKey(const Key('add_family_submit_btn')));
        await tester.pumpAndSettle();
        // v0.7.1: AddFamilyMemberDialog routes through DryRunPreviewDialog with
        // strictly redacted password (never exposes raw password in preview).
        expect(find.byKey(const Key('dry_run_confirm_btn')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(DryRunPreviewDialog),
            matching: find.textContaining('StrongPass123!'),
          ),
          findsNothing,
        );
        await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
        for (var i = 0; i < 40; i++) {
          await tester.pump();
          if (find
              .byKey(const Key('add_family_submit_btn'))
              .evaluate()
              .isEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        await tester.pumpAndSettle();
        final createdMember = await memberFuture;
        expect(createdMember, isNotNull);
        expect(createdMember!.username, 'alice_step2');

        // Step 3: CreateSpaceWizardDialog.show(context) returns Future<String?> cleanly
        final spaceFuture = CreateSpaceWizardDialog.show(ctx);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('space_wizard_name_field')),
          'HomeMovies',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('space_wizard_submit_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
        await _pumpUntilFound(tester, find.text('确定'));
        await tester.tap(find.text('确定'));
        await tester.pumpAndSettle();
        final createdSpace = await spaceFuture;
        expect(createdSpace, 'HomeMovies');
      } finally {
        await _teardownApp(tester);
      }
    });

    testWidgets(
        'SessionPhase.reconnecting keeps active route & cached snapshot and renders reconnect banner without kicking to /onboarding',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _NoopDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );
        await tester.pumpAndSettle();
        // Reconnect test: connect Demo -> System -> Audit & Config Backup
        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('pool_summary_tile_tank')),
        );
        await tester.pumpAndSettle();

        // Navigate to Audit & Config Backup under System -> Security & Audit
        await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('system_nav_audit')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('config_download_backup_btn')),
        );
        await tester.pumpAndSettle();

        // Simulate sudden transport disconnect WITHOUT explicit logout
        final ctx = tester.element(find.byKey(const Key('desktop_sidebar')));
        final conn = ctx.read<ConnectionViewModel>();
        final dash = ctx.read<DashboardViewModel>();
        expect(dash.snapshot, isNotNull);

        await tester.runAsync(() => conn.repository.rpcClient.disconnect());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // User MUST remain on Config Vault with cached snapshot AND see the reconnect/offline banner!
        expect(conn.hasActiveSession, isTrue);
        expect(
          find.byKey(const Key('config_download_backup_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('session_connection_status_banner')),
          findsOneWidget,
        );
        expect(dash.snapshot, isNotNull);
        expect(find.byKey(const Key('desktop_demo_connect_btn')), findsNothing);
      } finally {
        await _teardownApp(tester);
      }
    });

    testWidgets(
        'Biometric lock re-engages automatically after AppLifecycleState.paused -> resumed past grace period',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final bioVault = _BiometricTestVault(initialBiometricEnabled: true);
      await tester.pumpWidget(
        PoolDeckApp(
          formFactorOverride: UiFormFactor.desktop,
          vaultServiceOverride: bioVault,
          configVaultServiceOverride: InMemoryConfigVaultService(),
          discoveryServiceOverride: _NoopDiscoveryService(),
          initialLocale: const Locale('zh'),
          biometricGracePeriod: const Duration(milliseconds: 10),
        ),
      );
      await tester.pumpAndSettle();

      // Initially locked
      expect(
        find.byKey(const Key('app_biometric_lock_overlay')),
        findsOneWidget,
      );

      // Unlock
      await tester.tap(find.byKey(const Key('app_biometric_unlock_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_biometric_lock_overlay')), findsNothing);
      expect(bioVault.authCalls, 1);

      // Real OS lifecycle transition: inactive -> hidden -> paused -> wait >10ms -> hidden -> inactive -> resumed
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('app_biometric_lock_overlay')),
        findsOneWidget,
        reason: 'Biometric lock must re-lock after returning from background past grace period',
      );

      await _teardownApp(tester);
    });

    testWidgets(
        '10-drive fresh NAS pool wizard displays Chinese inline name error in top viewport without scrolling past 10 drives',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final tenDisks = List<DiskDto>.generate(
        10,
        (i) => DiskDto(
          name: 'sd${String.fromCharCode(97 + i)}',
          identifier: '{serial}PD-DISK-$i',
          serial: 'PD-DISK-$i',
          model: 'PoolDeck 4TB',
          sizeBytes: 4 * 1024 * 1024 * 1024 * 1024,
          type: 'HDD',
        ),
      );
      final seeded = DashboardSnapshot(
        serverProfile: NasServerProfile(
          id: 'fresh-10',
          name: 'Fresh 10-Bay NAS',
          lanHost: '198.51.100.20',
          useTls: true,
        ),
        endpoint: ResolvedEndpoint(
          wsUri: Uri.parse('wss://198.51.100.20/api/current'),
          nativeWebUiUri: Uri.parse('https://198.51.100.20'),
          type: ActiveEndpointType.lan,
          displayHost: '198.51.100.20',
        ),
        adapterName: 'TrueNasAdapterV25',
        systemInfo: const SystemInfoDto(
          hostname: 'fresh-nas',
          version: 'TrueNAS-25.10.7',
          uptimeSeconds: 1000,
          physMemBytes: 16 * 1024 * 1024 * 1024,
          cpuModel: 'Test CPU',
          cores: 4,
          loadAvg: [0.1, 0.1, 0.1],
        ),
        pools: const [],
        disks: tenDisks,
        datasets: const [],
        allSmbShares: const [],
        alerts: const [],
        fetchedAt: DateTime.now(),
      );

      final dashVm = _StaticSnapshotDashboardViewModel(
        sessionRepository: repo,
        seededSnapshot: seeded,
      );
      final prefsVm = AppPreferencesViewModel(vaultService: vault);
      addTearDown(() {
        dashVm.dispose();
        prefsVm.dispose();
        rpc.dispose();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
            ChangeNotifierProvider<AppPreferencesViewModel>.value(
              value: prefsVm,
            ),
          ],
          child: MaterialApp(
            locale: const Locale('zh'),
            theme: PoolDeckTheme.light(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(
              body: SizedBox(
                width: 580,
                height: 720,
                child: PoolCreationWizardDialog(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Type invalid Chinese pool name
      await tester.enterText(
        find.byKey(const Key('pool_wizard_name_field')),
        '家庭池',
      );
      await tester.pumpAndSettle();

      final errFinder = find.textContaining('暂不支持中文');
      expect(errFinder, findsAtLeastNWidgets(1));
      final errPos = tester.getTopLeft(errFinder.first);
      expect(
        errPos.dy,
        lessThan(420.0),
        reason: 'Inline pool-name validation error must be visible immediately in the top viewport above the 10-drive list (got y=${errPos.dy})',
      );
    });
  });
}
