import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/apps/installed_app_edit_sheet.dart';
import 'package:pooldeck/ui/config_vault/config_vault_access_cards.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/command_palette_dialog.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/ops/system_update_status_sheet.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/sharing/shared_space_components.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/virtualization/vm_edit_and_devices_sheets.dart';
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

Future<void> _pumpAppReady(WidgetTester tester, {int ticks = 15}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _teardownPoolDeckApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Widget _wrapTestScaffold({
  required Widget child,
  List<SingleChildWidget> providers = const [],
  Locale locale = const Locale('zh'),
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

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('1. SessionAccessPolicy, RBAC Cache Isolation & TrueNAS 27.0 Optional Writes', () {
    test(
        'SHARING_ADMIN classifies optional 27.0+ writes as rbacRestricted, blocks uncontracted RPCs via exposedMethods, and ignores Syncthing pseudo-RPCs',
        () {
      const diff = ApiCompatibilityDiffUseCase();
      final sharingLiveMethods = <String, dynamic>{
        'pool.query': {'roles': ['POOL_READ'], 'accepts': []},
        'disk.query': {'roles': ['DISK_READ'], 'accepts': []},
        'certificate.query': {'roles': ['CERTIFICATE_READ'], 'accepts': []},
        'sharing.smb.query': {'roles': ['SHARING_SMB_READ'], 'accepts': []},
        'sharing.smb.create': {
          'roles': ['SHARING_SMB_WRITE'],
          'accepts': [
            {
              'type': 'object',
              'properties': {
                'path': {'type': 'string'},
                'name': {'type': 'string'},
              },
            },
          ],
        },
        'sharing.smb.update': {
          'roles': ['SHARING_SMB_WRITE'],
          'accepts': [
            {'type': 'integer'},
            {
              'type': 'object',
              'properties': {
                'enabled': {'type': 'boolean'},
                'browsable': {'type': 'boolean'},
                'access_based_share_enumeration': {'type': 'boolean'},
              },
            },
          ],
        },
        'sharing.smb.setacl': {'roles': ['SHARING_SMB_WRITE'], 'accepts': []},
        'filesystem.setacl': {
          'roles': ['FILESYSTEM_FULL_CONTROL'],
          'accepts': [
            {
              'type': 'object',
              'properties': {
                'path': {'type': 'string'},
                'dacl': {'type': 'array'},
                'options': {'type': 'object'},
              },
            },
          ],
        },
      };

      final summary = diff.evaluate(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: sharingLiveMethods,
        contracts: TrueNasApiDialectFactory.v270.expectedContracts,
        callerIsFullAdmin: false,
      );

      // B1: Optional 27.0+ write contracts (e.g. container.delete, lxc.update,
      // sharing.webshare.create) must be rbacRestricted, NOT notice!
      expect(
        summary.reportFor('container.delete')?.severity,
        ApiCompatSeverity.rbacRestricted,
      );
      expect(
        summary.reportFor('sharing.webshare.create')?.severity,
        ApiCompatSeverity.rbacRestricted,
      );
      expect(summary.exposedMethods, contains('sharing.smb.create'));
      expect(summary.exposedMethods, isNot(contains('vm.restart')));

      // Serialization round-trip preserves exposedMethods for cache restore
      final restored = ApiCompatibilitySummary.fromJson(summary.toJson());
      expect(restored.exposedMethods, equals(summary.exposedMethods));

      // Policy evaluation for delegated SHARING_ADMIN
      final policy = SessionAccessPolicy(
        accessMode: SessionAccessMode.fullAdmin,
        callerIsFullAdmin: false,
        compatSummary: restored,
      );

      expect(
        policy.evaluateWrite(
          requiredMethods: const ['sharing.smb.create', 'filesystem.setacl'],
        ).isAllowed,
        isTrue,
      );

      for (final denied in const [
        'pool.create',
        'vm.create',
        'container.delete',
        'vm.restart',
        'user.create',
        'update.run',
      ]) {
        final decision = policy.evaluateWrite(requiredMethods: [denied]);
        expect(
          decision.lockReason,
          AccessLockReason.serverRbacDenied,
          reason: 'Delegated SHARING_ADMIN must deny $denied via serverRbacDenied',
        );
      }

      // B3: Syncthing pseudo-RPCs are ignored by TrueNAS RBAC matching when session allows write,
      // but remain blocked when session is serverReadOnly or clientReadOnly.
      expect(
        policy.evaluateWrite(
          requiredMethods: const ['syncthing.PUT /rest/config/devices'],
        ).isAllowed,
        isTrue,
      );
      const roPolicy = SessionAccessPolicy(
        accessMode: SessionAccessMode.serverReadOnly,
        callerIsFullAdmin: false,
      );
      expect(
        roPolicy.evaluateWrite(
          requiredMethods: const ['syncthing.PUT /rest/config/devices'],
        ).lockReason,
        AccessLockReason.serverReadOnly,
      );

      // B2: Escalated FULL_ADMIN ignores stale RBAC-filtered summary in RAM
      final postUnlockAdminPolicy = SessionAccessPolicy(
        accessMode: SessionAccessMode.fullAdmin,
        callerIsFullAdmin: true,
        isServerDowngradedReadOnly: false,
        compatSummary: summary,
      );
      expect(
        postUnlockAdminPolicy.evaluateWrite(requiredMethods: const ['pool.create']).isAllowed,
        isTrue,
      );
    });

    test(
        'computeRbacScopeFingerprint isolates READONLY_ADMIN, SHARING_ADMIN, and FULL_ADMIN cache keys deterministically',
        () {
      final fullFp = computeRbacScopeFingerprint(
        callerIsFullAdmin: true,
        roles: const ['FULL_ADMIN'],
      );
      final roFp = computeRbacScopeFingerprint(
        callerIsFullAdmin: false,
        roles: const ['READONLY_ADMIN'],
      );
      final sharingFp1 = computeRbacScopeFingerprint(
        callerIsFullAdmin: false,
        roles: const ['SHARING_ADMIN', 'FILESYSTEM_FULL_CONTROL'],
      );
      final sharingFp2 = computeRbacScopeFingerprint(
        callerIsFullAdmin: false,
        roles: const ['FILESYSTEM_FULL_CONTROL', 'SHARING_ADMIN', 'sharing_admin'],
      );

      expect(fullFp, 'full_admin');
      expect(roFp, isNot(equals(fullFp)));
      expect(roFp, isNot(equals(sharingFp1)));
      expect(sharingFp1, equals(sharingFp2));
    });

    testWidgets(
        'ApiCompatibilityMatrixCard distinguishes delegated SHARING_ADMIN scope badge from READONLY_ADMIN',
        (tester) async {
      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      addTearDown(compatVm.dispose);

      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: const {
          'pool.query': {'roles': ['POOL_READ'], 'accepts': []},
          'disk.query': {'roles': ['DISK_READ'], 'accepts': []},
          'certificate.query': {'roles': ['CERTIFICATE_READ'], 'accepts': []},
          'sharing.smb.create': {
            'roles': ['SHARING_SMB_WRITE'],
            'accepts': [
              {
                'type': 'object',
                'properties': {
                  'path': {'type': 'string'},
                  'name': {'type': 'string'},
                },
              },
            ],
          },
        },
        callerIsFullAdmin: false,
      );

      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: [
            ChangeNotifierProvider<ApiCompatibilityViewModel>.value(
              value: compatVm,
            ),
          ],
          child: const SingleChildScrollView(
            child: ApiCompatibilityMatrixCard(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('当前角色接口兼容'), findsOneWidget);
      await tester.tap(find.byKey(const Key('api_compat_matrix_card_header')));
      await tester.pumpAndSettle();
      expect(find.textContaining('分权角色账号'), findsOneWidget);
    });
  });

  group('2. serverReadOnly (READONLY_ADMIN) Full UI Closure & Overview System Update', () {
    testWidgets(
        'Desktop serverReadOnly: SpacePermissionsCard locks SegmentedButton & hides fake Synced badge; Overview Update opens SystemUpdateStatusSheet without jumping to /system; Storage Import Pool & Replace Faulty Drive disabled',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        simulateReadOnlyUser: true,
        simulateDegradedTank: true,
      );
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final vault = InMemorySecureVaultService();
      final profile = NasServerProfile(
        id: 'ro-desktop-test',
        name: 'RO Desktop NAS',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
        username: 'readonly_auditor',
        credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
      );
      await vault.saveProfile(profile);
      await vault.saveApiKey(profile.id, '1-demo-pooldeck-key');

      await tester.pumpWidget(
        PoolDeckApp(
          formFactorOverride: UiFormFactor.desktop,
          vaultServiceOverride: vault,
          discoveryServiceOverride: _IdleDiscovery(),
          initialLocale: const Locale('zh'),
        ),
      );
      await _pumpAppReady(tester, ticks: 8);

      final onboardingCtx = tester.element(find.byType(Scaffold).first);
      final connVm = onboardingCtx.read<ConnectionViewModel>();
      final dashVm = onboardingCtx.read<DashboardViewModel>();
      await tester.runAsync(
        () => connVm.connectServer(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
        ),
      );
      await _pumpAppReady(tester, ticks: 25);

      expect(connVm.accessMode, SessionAccessMode.serverReadOnly);

      // 1. Overview System Update KPI opens SystemUpdateStatusSheet (NEVER jumps to /system!)
      final updateBtn = find.byKey(const Key('desktop_preview_update_btn'));
      expect(updateBtn, findsOneWidget);
      await tester.tap(updateBtn);
      await _pumpAppReady(tester, ticks: 8);

      final updateSheet = find.byKey(const Key('system_update_status_sheet'));
      expect(updateSheet, findsOneWidget);
      expect(find.text('系统更新状态'), findsOneWidget);
      expect(find.textContaining('25.10.8'), findsWidgets);
      expect(find.byKey(const Key('system_update_release_notes_box')), findsOneWidget);
      // Accurate serverReadOnly banner — never tells RO account to unlock Full Management!
      expect(
        find.descendant(
          of: updateSheet,
          matching: find.textContaining('TrueNAS 服务端只读账号'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: updateSheet,
          matching: find.textContaining('解锁完整管理'),
        ),
        findsNothing,
      );

      // Re-check Updates button works in read-only mode
      final recheckBtn = find.byKey(const Key('system_update_recheck_btn'));
      expect(tester.widget<OutlinedButton>(recheckBtn).onPressed, isNotNull);
      await tester.tap(recheckBtn);
      await _pumpAppReady(tester, ticks: 8);

      // Close update sheet and verify route stayed on /overview (NOT /system)
      await tester.tap(find.byKey(const Key('system_update_close_btn')));
      await _pumpAppReady(tester, ticks: 6);
      final rootCtx = tester.element(find.byType(Scaffold).first);
      expect(GoRouterState.of(rootCtx).uri.path, '/overview');

      // 2. Navigate to Shared Spaces: verify FamilyPermissionMatrixEditor is locked
      //    and top-right badge shows Server Read-Only (NEVER "权限已同步"!)
      rootCtx.go('/spaces');
      await _pumpAppReady(tester, ticks: 12);

      expect(find.byKey(const Key('desktop_save_acl_btn')), findsOneWidget);
      expect(find.text('服务端只读'), findsOneWidget);
      expect(find.text('权限已同步'), findsNothing);
      final segButtons = tester
          .widgetList<SegmentedButton<FamilyAccessLevel>>(
            find.byType(SegmentedButton<FamilyAccessLevel>),
          )
          .toList();
      expect(segButtons, isNotEmpty);
      for (final seg in segButtons) {
        expect(seg.onSelectionChanged, isNull);
      }

      // 3. Navigate to Storage: Import Pool buttons & Faulty Drive Replace must be disabled
      rootCtx.go('/storage');
      await _pumpAppReady(tester, ticks: 12);

      final importBtn = find.byKey(const Key('desktop_storage_import_pool_btn'));
      expect(importBtn, findsOneWidget);
      expect(tester.widget<OutlinedButton>(importBtn).onPressed, isNull);

      final replaceBtn = find.byKey(const Key('replace_faulty_drive_btn_tank'));
      expect(replaceBtn, findsOneWidget);
      expect(tester.widget<FilledButton>(replaceBtn).onPressed, isNull);

      // Verify up-to-date overview KPI also opens SystemUpdateStatusSheet (not /system)
      rootCtx.go('/overview');
      await _pumpAppReady(tester, ticks: 8);
      final snap = dashVm.snapshot!;
      expect(snap.officialUpdate?.isAvailable, isTrue);

      await _teardownPoolDeckApp(tester);
    });

    testWidgets(
        'Mobile serverReadOnly: Overview Update KPI opens SystemUpdateStatusSheet & Mobile Import Pool is disabled',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        simulateReadOnlyUser: true,
      );
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final vault = InMemorySecureVaultService();
      final profile = NasServerProfile(
        id: 'ro-mobile-test',
        name: 'RO Mobile NAS',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
        username: 'readonly_auditor',
        credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
      );
      await vault.saveProfile(profile);
      await vault.saveApiKey(profile.id, '1-demo-pooldeck-key');

      await tester.pumpWidget(
        PoolDeckApp(
          formFactorOverride: UiFormFactor.mobile,
          vaultServiceOverride: vault,
          discoveryServiceOverride: _IdleDiscovery(),
          initialLocale: const Locale('zh'),
        ),
      );
      await _pumpAppReady(tester, ticks: 8);

      final onboardingCtx = tester.element(find.byType(Scaffold).first);
      final connVm = onboardingCtx.read<ConnectionViewModel>();
      await tester.runAsync(
        () => connVm.connectServer(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
        ),
      );
      await _pumpAppReady(tester, ticks: 25);

      // Tap mobile_preview_update_btn -> opens SystemUpdateStatusSheet instead of dead tap
      final mobileUpdateBtn = find.byKey(const Key('mobile_preview_update_btn'));
      expect(mobileUpdateBtn, findsOneWidget);
      await tester.ensureVisible(mobileUpdateBtn);
      await tester.tap(mobileUpdateBtn);
      await _pumpAppReady(tester, ticks: 8);

      expect(find.byKey(const Key('system_update_status_sheet')), findsOneWidget);
      expect(find.textContaining('TrueNAS 服务端只读账号'), findsOneWidget);
      await tester.tap(find.byKey(const Key('system_update_close_btn')));
      await _pumpAppReady(tester, ticks: 6);

      // Navigate to Mobile Storage tab and confirm mobile_import_pool_btn is disabled
      final rootCtx = tester.element(find.byType(Scaffold).first);
      rootCtx.go('/storage');
      await _pumpAppReady(tester, ticks: 12);

      final mobImport = find.byKey(const Key('mobile_import_pool_btn'));
      expect(mobImport, findsOneWidget);
      expect(tester.widget<OutlinedButton>(mobImport).onPressed, isNull);

      await _teardownPoolDeckApp(tester);
    });

    testWidgets(
        'serverReadOnly widgets: SpacePermissionsCard tap immunity, AddFamilyMemberDialog Enter-key block, Pool/Space wizards, VmDevicesSheet & InstalledAppEditSheet copy',
        (tester) async {
      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        simulateReadOnlyUser: true,
        simulateDegradedTank: true,
      );
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final profile = NasServerProfile(
        id: 'ro-widgets',
        name: 'RO Widgets',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
      );
      await tester.runAsync(
        () => repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key'),
      );
      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        enableDemoPeriodicTimers: false,
      );
      addTearDown(dashVm.dispose);
      await tester.runAsync(() => dashVm.refresh());

      final prefsVm = AppPreferencesViewModel(
        vaultService: vault,
        prefsStore: InMemoryUiPreferencesStore(),
      );
      addTearDown(prefsVm.dispose);

      final virtRepo = VirtualizationRepository(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      final virtVm = VirtualizationViewModel(
        repository: virtRepo,
        dashboardViewModel: dashVm,
      );
      addTearDown(virtVm.dispose);

      final providers = <SingleChildWidget>[
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        ChangeNotifierProvider<VirtualizationViewModel>.value(value: virtVm),
      ];

      // 1. SpacePermissionsCard: tapping SegmentedButton does NOT invoke onChanged
      var mutated = false;
      final members = [
        const NasUserDto(
          id: 2001,
          uid: 3001,
          username: 'alice',
          fullName: 'Alice',
          smb: true,
          builtin: false,
        ),
      ];
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: SpacePermissionsCard(
            vm: dashVm,
            isProMode: false,
            familyMembers: members,
            accessByUid: const {3001: FamilyAccessLevel.readOnly},
            isDirty: false,
            onSave: () {},
            onChanged: (_, _) => mutated = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('可读写'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(mutated, isFalse);
      expect(find.text('服务端只读'), findsOneWidget);
      expect(find.text('权限已同步'), findsNothing);

      // 2. AddFamilyMemberDialog: Enter key blocked + submit disabled
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const AddFamilyMemberDialog(),
        ),
      );
      await tester.pumpAndSettle();
      final addBtn = find.byKey(const Key('add_family_submit_btn'));
      expect(tester.widget<FilledButton>(addBtn).onPressed, isNull);
      final confirmField = find.byKey(const Key('add_family_confirm_password_field'));
      expect(tester.widget<TextField>(confirmField).onSubmitted, isNull);
      expect(find.textContaining('TrueNAS 服务端只读账号'), findsOneWidget);

      // 3. PoolCreationWizardDialog & CreateSpaceWizardDialog locked
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const PoolCreationWizardDialog(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('pool_wizard_submit_btn'))).onPressed,
        isNull,
      );

      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const CreateSpaceWizardDialog(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('space_wizard_submit_btn'))).onPressed,
        isNull,
      );

      // 4. VmDevicesSheet locked
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const VmDevicesSheet(
            vm: VirtualMachineDto(
              id: 1,
              name: 'ubuntu-lab',
              status: 'STOPPED',
              vcpus: 2,
              cores: 1,
              threads: 1,
              memoryMiB: 2048,
              autostart: false,
              bootloader: 'UEFI',
            ),
          ),
        ),
      );
      await _pumpAppReady(tester, ticks: 8);
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('vm_device_add_toggle_btn'))).onPressed,
        isNull,
      );

      // 5. InstalledAppEditSheet (custom app) shows inspect title & serverReadOnly copy (NEVER "解锁完整管理")
      final customApp = dashVm.snapshot!.installedApps.firstWhere(
        (a) => a.customApp,
        orElse: () => const InstalledAppDto(
          id: 'my-custom',
          name: 'my-custom',
          state: 'RUNNING',
          customApp: true,
        ),
      );
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: InstalledAppEditSheet(app: customApp),
        ),
      );
      await _pumpAppReady(tester, ticks: 10);
      expect(find.text('查看应用编排：${customApp.name}'), findsOneWidget);
      expect(find.textContaining('TrueNAS 服务端只读账号'), findsOneWidget);
      expect(find.textContaining('解锁完整管理'), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('app_edit_save_compose_btn'))).onPressed,
        isNull,
      );
    });
  });

  group('3. clientReadOnly + Biometric Lock & TrueNAS 27.0 Downgrade Closure', () {
    testWidgets(
        'Command Palette unlock enforces Biometric Lock (cannot bypass!) and ReadOnlyModePill keeps unlockable affordance on 27.0 downgrade',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final strict27 = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
      );
      await tester.runAsync(strict27.server.start);
      addTearDown(strict27.server.stop);

      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      await vault.setBiometricLockEnabled(true);
      vault.biometricAuthResult = false; // First attempt FAILS biometric!

      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final connVm = ConnectionViewModel(
        repository: repo,
        vaultService: vault,
        discoveryService: _IdleDiscovery(),
      );
      addTearDown(connVm.dispose);
      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        enableDemoPeriodicTimers: false,
      );
      addTearDown(dashVm.dispose);
      final prefsVm = AppPreferencesViewModel(
        vaultService: vault,
        prefsStore: InMemoryUiPreferencesStore(),
      );
      addTearDown(prefsVm.dispose);
      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      addTearDown(compatVm.dispose);

      final profile = NasServerProfile(
        id: 'bio-27-test',
        name: 'Bio 27 NAS',
        lanHost: '127.0.0.1',
        lanPort: strict27.server.port,
        useTls: false,
      );
      await vault.saveProfile(profile);
      await vault.saveApiKey(profile.id, '1-demo-pooldeck-key');

      await tester.runAsync(
        () => connVm.connectServer(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: true,
        ),
      );
      await tester.runAsync(() => dashVm.refresh());

      expect(connVm.accessMode, SessionAccessMode.clientReadOnly);
      expect(connVm.isServerDowngradedReadOnly, isTrue);

      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: [
            ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
            ChangeNotifierProvider<AppPreferencesViewModel>.value(
              value: prefsVm,
            ),
            ChangeNotifierProvider<ApiCompatibilityViewModel>.value(
              value: compatVm,
            ),
          ],
          child: Column(
            children: [
              const ReadOnlyModePill(),
              Builder(
                builder: (btnCtx) => FilledButton(
                  key: const Key('open_cmd_palette_btn'),
                  onPressed: () => PoolDeckCommandPalette.show(btnCtx),
                  child: const Text('Palette'),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // ReadOnlyModePill shows clientReadOnly label (unlockable!), NOT permanent serverReadOnly
      final pill = find.byKey(const Key('readonly_status_pill'));
      expect(pill, findsOneWidget);
      expect(tester.widget<OutlinedButton>(pill).onPressed, isNotNull);
      expect(find.text('安全只读中'), findsOneWidget);

      // Open Command Palette and trigger unlock while biometric fails -> MUST STAY LOCKED!
      await tester.tap(find.byKey(const Key('open_cmd_palette_btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('command_palette_input')),
        '解锁',
      );
      await tester.pumpAndSettle();
      final unlockTile =
          find.byKey(const Key('command_item_action_toggle_readonly'));
      expect(unlockTile, findsOneWidget);
      await tester.tap(unlockTile);
      await tester.pumpAndSettle();

      // Confirm dialog appears; tap confirm -> biometric runs and FAILS!
      expect(find.byKey(const Key('confirm_unlock_admin_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
      await _pumpAppReady(tester, ticks: 8);

      expect(vault.biometricAuthCalls, 1);
      expect(connVm.accessMode, SessionAccessMode.clientReadOnly);

      // Now allow biometric auth -> unlocks cleanly to fullAdmin!
      vault.biometricAuthResult = true;
      await tester.tap(pill);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
      await _pumpAppReady(tester, ticks: 12);

      expect(vault.biometricAuthCalls, 2);
      expect(connVm.accessMode, SessionAccessMode.fullAdmin);
      expect(connVm.isServerDowngradedReadOnly, isFalse);

      // Also verify ApiCompatibilityViewModel.inspectConnectedServer(force: true)
      // clears stale RBAC-filtered summary immediately on escalation to FULL_ADMIN (B2)
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: const {
          'pool.query': {'roles': ['READONLY_ADMIN'], 'accepts': []},
          'disk.query': {'roles': ['READONLY_ADMIN'], 'accepts': []},
          'certificate.query': {'roles': ['READONLY_ADMIN'], 'accepts': []},
        },
        callerIsFullAdmin: false,
      );
      expect(compatVm.summary.isRbacFiltered, isTrue);
      await tester.runAsync(() => compatVm.inspectConnectedServer(force: true));
      expect(compatVm.summary.isRbacFiltered, isFalse);
      expect(compatVm.summary.isMethodRbacRestricted('pool.create'), isFalse);

      await tester.runAsync(() => connVm.disconnect());
      await _teardownPoolDeckApp(tester);
    });

    testWidgets(
        'PoolDeckActionRunner blocks delegated SHARING_ADMIN serverRbacDenied AND apiIncompatible writes before Dry-Run opens',
        (tester) async {
      // Lightweight loopback WS server authenticating a real delegated SHARING_ADMIN user
      final openSockets = <WebSocket>[];
      final wsServer = (await tester.runAsync(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((req) async {
          final ws = await WebSocketTransformer.upgrade(req);
          openSockets.add(ws);
          ws.listen((raw) {
            final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
            final id = msg['id'];
            final method = msg['method'];
            switch (method) {
              case 'auth.login_with_api_key':
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': true}));
              case 'auth.me':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'pw_name': 'share_admin',
                    'pw_gecos': 'Share Admin',
                    'privilege': {
                      'roles': {'\$set': ['SHARING_ADMIN', 'FILESYSTEM_FULL_CONTROL']},
                    },
                  },
                }));
              case 'system.version':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': 'TrueNAS-27.0.0',
                }));
              default:
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': []}));
            }
          });
        });
        return server;
      }))!;
      addTearDown(() async {
        await tester.runAsync(() async {
          for (final ws in openSockets) {
            await ws.close();
          }
          await wsServer.close(force: true);
        });
      });

      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final profile = NasServerProfile(
        id: 'sharing-admin-runner',
        name: 'Sharing Admin NAS',
        lanHost: '127.0.0.1',
        lanPort: wsServer.port,
        useTls: false,
      );
      await tester.runAsync(
        () => repo.connect(profile: profile, apiKey: '1-sharing-admin-key'),
      );
      expect(repo.accessMode, SessionAccessMode.fullAdmin);
      expect(repo.currentUser?.isFullAdmin, isFalse);

      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        enableDemoPeriodicTimers: false,
      );
      addTearDown(dashVm.dispose);
      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      addTearDown(compatVm.dispose);
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: const {
          'pool.query': {'roles': ['POOL_READ'], 'accepts': []},
          'disk.query': {'roles': ['DISK_READ'], 'accepts': []},
          'certificate.query': {'roles': ['CERTIFICATE_READ'], 'accepts': []},
          'sharing.smb.create': {
            'roles': ['SHARING_SMB_WRITE'],
            'accepts': [
              {
                'type': 'object',
                'properties': {
                  'path': {'type': 'string'},
                  'name': {'type': 'string'},
                },
              },
            ],
          },
          // Intentionally broken schema -> triggers apiIncompatible lock!
          'sharing.smb.update': {'roles': ['SHARING_SMB_WRITE'], 'accepts': []},
          'filesystem.setacl': {
            'roles': ['FILESYSTEM_FULL_CONTROL'],
            'accepts': [
              {
                'type': 'object',
                'properties': {
                  'path': {'type': 'string'},
                  'dacl': {'type': 'array'},
                  'options': {'type': 'object'},
                },
              },
            ],
          },
        },
        callerIsFullAdmin: false,
      );

      var executed = false;
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
            ChangeNotifierProvider<ApiCompatibilityViewModel>.value(
              value: compatVm,
            ),
          ],
          child: Column(
            children: [
              Builder(
                builder: (ctx) => FilledButton(
                  key: const Key('runner_rbac_denied_btn'),
                  onPressed: () async {
                    await PoolDeckActionRunner.of(ctx).runAction(
                      ctx,
                      plan: const ExecutionPlan(
                        titleMessage: LocalizedMessage.literal('Delete LXC'),
                        summaryMessage: LocalizedMessage.literal('Delete LXC'),
                        steps: [
                          ExecutionStep(
                            plainTitleMessage:
                                LocalizedMessage.literal('Delete LXC'),
                            rpcMethod: 'container.delete',
                            rpcParamsPreview: [1],
                          ),
                        ],
                      ),
                      action: () async => executed = true,
                    );
                  },
                  child: const Text('Run RBAC Denied'),
                ),
              ),
              Builder(
                builder: (ctx) => FilledButton(
                  key: const Key('runner_api_incompat_btn'),
                  onPressed: () async {
                    await PoolDeckActionRunner.of(ctx).runAction(
                      ctx,
                      plan: const ExecutionPlan(
                        titleMessage: LocalizedMessage.literal('Update SMB'),
                        summaryMessage: LocalizedMessage.literal('Update SMB'),
                        steps: [
                          ExecutionStep(
                            plainTitleMessage:
                                LocalizedMessage.literal('Update SMB'),
                            rpcMethod: 'sharing.smb.update',
                            rpcParamsPreview: [1, {}],
                          ),
                        ],
                      ),
                      action: () async => executed = true,
                    );
                  },
                  child: const Text('Run API Incompatible'),
                ),
              ),
              Builder(
                builder: (ctx) => FilledButton(
                  key: const Key('runner_allowed_smb_btn'),
                  onPressed: () async {
                    await PoolDeckActionRunner.of(ctx).runAction(
                      ctx,
                      plan: const ExecutionPlan(
                        titleMessage: LocalizedMessage.literal('Create SMB'),
                        summaryMessage: LocalizedMessage.literal('Create SMB'),
                        steps: [
                          ExecutionStep(
                            plainTitleMessage:
                                LocalizedMessage.literal('Create SMB'),
                            rpcMethod: 'sharing.smb.create',
                            rpcParamsPreview: [{}],
                          ),
                        ],
                      ),
                      action: () async => executed = true,
                    );
                  },
                  child: const Text('Run Allowed SMB'),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. SHARING_ADMIN attempting 27.0+ optional write `container.delete` -> blocked BEFORE Dry-Run!
      await tester.tap(find.byKey(const Key('runner_rbac_denied_btn')));
      await tester.pumpAndSettle();
      expect(executed, isFalse);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);

      // 2. SHARING_ADMIN attempting schema-broken `sharing.smb.update` -> blocked by apiIncompatible!
      await tester.tap(find.byKey(const Key('runner_api_incompat_btn')));
      await tester.pumpAndSettle();
      expect(executed, isFalse);
      expect(find.textContaining('接口结构存在不兼容变更'), findsOneWidget);

      // 3. SHARING_ADMIN attempting granted & compatible `sharing.smb.create` -> opens Dry-Run Preview!
      await tester.tap(find.byKey(const Key('runner_allowed_smb_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(DryRunPreviewDialog), findsOneWidget);
      expect(find.text('Create SMB'), findsWidgets);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'Direct DryRunPreviewDialog defensive guard disables confirm on serverReadOnly and SystemUpdateStatusSheet shows up-to-date state cleanly',
        (tester) async {
      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        simulateReadOnlyUser: true,
      );
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final profile = NasServerProfile(
        id: 'direct-guard-ro',
        name: 'Direct Guard RO',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
      );
      await tester.runAsync(
        () => repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key'),
      );
      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        enableDemoPeriodicTimers: false,
      );
      addTearDown(dashVm.dispose);
      await tester.runAsync(() => dashVm.refresh());

      // 1. Even if DryRunPreviewDialog is mounted directly in serverReadOnly,
      //    confirm button stays defensively disabled and accurate RO notice shows.
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
          ],
          child: const DryRunPreviewDialog(
            plan: ExecutionPlan(
              titleMessage: LocalizedMessage.literal('Direct Bypass Test'),
              summaryMessage: LocalizedMessage.literal('Should stay locked'),
              steps: [
                ExecutionStep(
                  plainTitleMessage: LocalizedMessage.literal('Create Pool'),
                  rpcMethod: 'pool.create',
                  rpcParamsPreview: [{}],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('TrueNAS 服务端只读账号'), findsOneWidget);
      final confirmBtn = find.byKey(const Key('dry_run_confirm_btn'));
      expect(tester.widget<FilledButton>(confirmBtn).onPressed, isNull);

      // 2. SystemUpdateStatusSheet renders available update in RO mode (no Install button, has Open WebUI + Re-check)
      await tester.runAsync(() => dashVm.checkOfficialUpdate(forceRefresh: true));
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
          ],
          child: const SystemUpdateStatusSheet(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('system_update_status_sheet')), findsOneWidget);
      expect(find.textContaining('25.10.8'), findsWidgets);
      expect(find.byKey(const Key('system_update_release_notes_box')), findsOneWidget);
      expect(find.byKey(const Key('system_update_install_btn')), findsNothing);
      expect(find.byKey(const Key('system_update_open_webui_btn')), findsOneWidget);
      expect(find.byKey(const Key('system_update_close_btn')), findsOneWidget);
      expect(find.textContaining('TrueNAS 服务端只读账号'), findsOneWidget);

      // 3. SystemUpdateStatusSheet renders up-to-date state cleanly when no update is available
      final upToDateDashVm = DashboardViewModel(
        sessionRepository: repo,
        enableDemoPeriodicTimers: false,
      );
      addTearDown(upToDateDashVm.dispose);
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(
              value: upToDateDashVm,
            ),
          ],
          child: const SystemUpdateStatusSheet(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('system_update_status_sheet')), findsOneWidget);
      expect(find.text('版本最新'), findsOneWidget);
      expect(
        find.text('当前 TrueNAS 设备已运行所选更新通道的最新官方版本。'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('system_update_install_btn')), findsNothing);
      expect(find.byKey(const Key('system_update_open_webui_btn')), findsNothing);
      expect(find.byKey(const Key('system_update_close_btn')), findsOneWidget);

      await tester.runAsync(repo.disconnect);
      await _teardownPoolDeckApp(tester);
    });
  });
}
