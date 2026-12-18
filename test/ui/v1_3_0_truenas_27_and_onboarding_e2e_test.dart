import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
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
  int maxTries = 100,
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

Future<void> _pumpBrief(WidgetTester tester, {int ticks = 10}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
}

Future<void> _settleSheetAnimation(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 250));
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

  group('1. TrueNAS 27.0.0 Full-Stack Protocol, Auth & P0 Features (Live Loopback)', () {
    test('end-to-end 27.0.0 dialect: become_readonly + unlock re-auth, reconnect_token, user_properties.comments, minimum_protocol, 2-arg replication.run, bulk upgrade & smb.status', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      final server = strict.server;
      final validator = strict.validator;
      await server.start();
      addTearDown(() {
        expect(
          validator.violations,
          isEmpty,
          reason:
              'v1.3.0 27.0.0 full-stack suite violated official TrueNAS 27.0.0 schema: ${validator.violations}',
        );
      });
      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final nasRepo = bundle.session;
      final opsRepo = SystemOpsRepository(rpcClient: rpc, sessionRepository: nasRepo);
      final protectionRepo = DataProtectionRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      final sharingRepo = SharingAndPoolRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      final connVm = ConnectionViewModel(
        repository: nasRepo,
        discoveryService: _IdleDiscoveryService(),
        vaultService: vault,
      );
      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );

      addTearDown(() async {
        connVm.dispose();
        compatVm.dispose();
        await nasRepo.disconnect();
        await server.stop();
      });

      final profile = NasServerProfile(
        id: 'truenas-27-lab',
        name: 'TrueNAS 27 Lab',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
        defaultReadOnly: true,
        username: 'truenas_admin',
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );

      // 1. Connect in Read-Only mode with saved password -> engages privilege.become_readonly
      final connected = await connVm.connectServer(
        profile: profile,
        username: 'truenas_admin',
        password: 'demo-password',
        readOnlyMode: true,
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );
      expect(connected, isTrue);
      expect(nasRepo.activeDialect, isA<TrueNasDialectV270>());
      expect(nasRepo.capabilities.supportsPrivilegeBecomeReadOnly, isTrue);
      expect(nasRepo.capabilities.supportsBulkAppUpgrade, isTrue);
      expect(nasRepo.capabilities.supportsSmbStatus, isTrue);
      expect(nasRepo.capabilities.supportsSmbMinimumProtocol, isTrue);
      expect(nasRepo.activeSession?.serverDowngradedReadOnly, isTrue);
      expect(server.downgradedReadOnlyCount, greaterThanOrEqualTo(1));

      // 2. API Compatibility inspection in server-downgraded Read-Only mode must have ZERO false locks
      await compatVm.inspectConnectedServer(force: true);
      expect(compatVm.summary.isInspected, isTrue);
      expect(compatVm.summary.incompatibleCount, 0);
      expect(compatVm.summary.isRbacFiltered, isTrue);
      expect(
        compatVm.summary.reportFor('pool.create')?.severity,
        ApiCompatSeverity.rbacRestricted,
      );

      // 3. Managed spaces preserved via user_properties.comments on 27.0
      final snap = await bundle.snapshot.fetchDashboardSnapshot();
      final photosDs =
          snap.datasets.firstWhere((d) => d.dataset.name == 'tank/photos');
      expect(photosDs.dataset.comments, contains('[PoolDeck]'));
      expect(
        snap.installedApps.any((a) => a.name == 'immich' && a.upgradeAvailable),
        isTrue,
      );

      // 4. smb.status works safely in Read-Only mode (SHARING_SMB_READ)
      final smbLive = await sharingRepo.fetchSmbStatus();
      expect(smbLive, isNotNull);
      expect(smbLive!.sessions, isNotEmpty);
      expect(smbLive.openLocks, isNotEmpty);

      // 5. Unlock Full Admin transparently re-authenticates WebSocket session on 27.0+
      final unlocked = await connVm.setClientReadOnly(false);
      expect(unlocked, isTrue);
      expect(nasRepo.isReadOnlySession, isFalse);
      expect(nasRepo.activeSession?.serverDowngradedReadOnly, isFalse);

      // 6. SMB global config reads/writes minimum_protocol (never enable_smb1)
      final smbCfg = await opsRepo.fetchSmbGlobalConfig();
      expect(smbCfg.usesMinimumProtocol, isTrue);
      expect(smbCfg.minimumProtocol, 'SMB2');
      final smbPayload = opsRepo.buildSmbUpdatePayload(
        netbiosName: smbCfg.netbiosName,
        workgroup: smbCfg.workgroup,
        description: 'PoolDeck 27.0 SMB3',
        appleExtensions: true,
        multichannel: true,
        minimumProtocol: 'SMB3',
      );
      expect(smbPayload['minimum_protocol'], 'SMB3');
      expect(smbPayload.containsKey('enable_smb1'), isFalse);
      await opsRepo.runOperation(
        opsRepo.updateSmbGlobalConfigOp(payload: smbPayload),
      );
      final updatedSmb = await opsRepo.fetchSmbGlobalConfig();
      expect(updatedSmb.minimumProtocol, 'SMB3');

      // 7. replication.run sends 2-arg [id, {}] cleanly on 27.0
      final replTasks = await protectionRepo.fetchReplicationTasks();
      expect(replTasks, isNotEmpty);
      await protectionRepo.runOperation(
        protectionRepo.runReplicationTaskOp(task: replTasks.first),
      );

      // 8. app.upgrade_bulk upgrades upgradable apps cleanly
      final bulkProgress = await bundle.apps.upgradeAppsBulk(['immich']).toList();
      expect(bulkProgress.last.isSuccess, isTrue);
      expect(server.lastBulkUpgradeCount, 1);
      final snapAfterUpgrade = await bundle.snapshot.fetchDashboardSnapshot();
      expect(
        snapAfterUpgrade.installedApps
            .firstWhere((a) => a.name == 'immich')
            .upgradeAvailable,
        isFalse,
      );

      // 9. Reconnect token fast-resume: profile cached lastKnownServerVersion
      //    (TrueNAS-27.0.0), fresh login receives reconnect_token, and
      //    triggerReconnectNow() uses TOKEN_PLAIN without resending password!
      final refreshedProfile =
          (await vault.loadProfiles()).firstWhere((p) => p.id == profile.id);
      expect(refreshedProfile.lastKnownServerVersion, 'TrueNAS-27.0.0');
      final reLogin = await connVm.connectServer(
        profile: refreshedProfile,
        readOnlyMode: false,
      );
      expect(reLogin, isTrue);
      expect(nasRepo.activeSession?.reconnectToken, isNotNull);
      await connVm.triggerReconnectNow();
      expect(connVm.hasActiveSession, isTrue);
      expect(server.lastReconnectTokenAuthCount, greaterThanOrEqualTo(1));
    });
  });

  group('2. First-Launch Welcome Guide, Install Sheet & Returning-User Bypass', () {
    testWidgets('Desktop (1280x720 ZH): renders 3-branch Welcome Card, 3-step Install Guide, Skip persistence, zero overflow', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final vault = InMemorySecureVaultService();
      final prefsStore = InMemoryUiPreferencesStore();
      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: vault,
            prefsStoreOverride: prefsStore,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );

        await _pumpUntilFound(
          tester,
          find.byKey(const Key('first_launch_welcome_card')),
        );
        expect(find.byKey(const Key('welcome_skip_btn')), findsOneWidget);
        expect(
          find.byKey(const Key('welcome_workspace_mode_toggle')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('welcome_branch_have_truenas')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('welcome_branch_install_guide')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('welcome_branch_try_demo')), findsOneWidget);

        // Open 3-step TrueNAS Install Guide Sheet
        await tester.tap(find.byKey(const Key('welcome_branch_install_guide')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('truenas_install_guide_sheet')),
        );
        await _settleSheetAnimation(tester);
        expect(
          find.byKey(const Key('install_guide_try_demo_btn')),
          findsOneWidget,
        );

        // Close sheet
        await tester.tap(find.text('关闭'));
        await _settleSheetAnimation(tester);
        await _pumpBrief(tester);
        expect(
          find.byKey(const Key('truenas_install_guide_sheet')),
          findsNothing,
        );

        // Skip hides welcome card and persists flag
        await tester.tap(find.byKey(const Key('welcome_skip_btn')));
        await _pumpBrief(tester);
        expect(
          find.byKey(const Key('first_launch_welcome_card')),
          findsNothing,
        );
        expect(
          await prefsStore.getString('welcome_guide_completed'),
          'true',
        );
      } finally {
        await _cleanupApp(tester);
      }
    });

    testWidgets('Mobile (390x844 ZH): renders compact Welcome Card with zero overflow and Try Demo branch connects cleanly', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final vault = InMemorySecureVaultService();
      final prefsStore = InMemoryUiPreferencesStore();
      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.mobile,
            vaultServiceOverride: vault,
            prefsStoreOverride: prefsStore,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );

        await _pumpUntilFound(
          tester,
          find.byKey(const Key('first_launch_welcome_card')),
        );
        // Cold-start Welcome Card deduplicates standalone Add/Demo buttons:
        expect(
          find.byKey(const Key('welcome_branch_have_truenas')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('welcome_branch_try_demo')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('mobile_demo_connect_btn')), findsNothing);

        final tryDemo = find.byKey(const Key('welcome_branch_try_demo'));
        await tester.ensureVisible(tryDemo);
        await tester.tap(tryDemo);

        // Should land on Overview and mark welcome guide completed
        await _pumpUntilFound(
          tester,
          find.byType(HealthStatusBanner),
        );
        expect(
          await prefsStore.getString('welcome_guide_completed'),
          'true',
        );
        // Demo mode must NEVER show Just-in-Time biometric prompt
        expect(
          find.byKey(const Key('jit_biometric_prompt_banner')),
          findsNothing,
        );
      } finally {
        await _cleanupApp(tester);
      }
    });

    testWidgets('Returning user with saved server automatically bypasses Welcome Card', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final vault = InMemorySecureVaultService();
      final prefsStore = InMemoryUiPreferencesStore();
      await vault.saveProfile(
        const NasServerProfile(
          id: 'existing-nas',
          name: 'My Home NAS',
          lanHost: '192.0.2.50',
          lanPort: 443,
        ),
      );

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: vault,
            prefsStoreOverride: prefsStore,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );

        await _pumpBrief(tester, ticks: 12);
        expect(
          find.byKey(const Key('first_launch_welcome_card')),
          findsNothing,
        );
        expect(
          await prefsStore.getString('welcome_guide_completed'),
          'true',
        );
      } finally {
        await _cleanupApp(tester);
      }
    });
  });

  group('3. Dual-Version UI Gating (27.0.0 vs 25.10.7), Native Disk Health Badges & JIT Biometric Prompt', () {
    testWidgets('Desktop (1280x720 ZH) on TrueNAS 27.0.0: JIT Biometric banner, Native Disk Health bay badge, Upgrade All & Live SMB Sessions visible with 0 overflow', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final strict27 = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      final server27 = strict27.server;
      final validator27 = strict27.validator;
      await tester.runAsync(server27.start);
      addTearDown(() {
        expect(
          validator27.violations,
          isEmpty,
          reason:
              'v1.3.0 27.0.0 Desktop UI violated official TrueNAS 27.0.0 schema: ${validator27.violations}',
        );
      });

      final vault = InMemorySecureVaultService();
      final profile27 = NasServerProfile(
        id: 'lab-27-ui',
        name: 'TrueNAS 27.0 Lab',
        lanHost: '127.0.0.1',
        lanPort: server27.port,
        useTls: false,
        username: 'truenas_admin',
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );
      await vault.saveProfile(profile27);
      await vault.savePassword(profile27.id, 'demo-password');

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: vault,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );
        await _pumpBrief(tester, ticks: 8);

        // Connect cleanly via Provider to our live 27.0.0 loopback server
        final rootCtx = tester.element(find.byType(Navigator).first);
        final connVm = rootCtx.read<ConnectionViewModel>();
        final dashVm = rootCtx.read<DashboardViewModel>();
        final prefsVm = rootCtx.read<AppPreferencesViewModel>();
        await tester.runAsync(() async {
          final ok = await connVm.connectServer(
            profile: profile27,
            readOnlyMode: false,
          );
          expect(ok, isTrue);
          await dashVm.refresh();
        });
        rootCtx.go('/overview');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('jit_biometric_prompt_banner')),
        );

        // 1. Just-in-Time Biometric Prompt enables lock in 1 tap
        await tester.tap(find.byKey(const Key('jit_biometric_enable_btn')));
        await _pumpBrief(tester, ticks: 8);
        expect(vault.biometricAuthCalls, greaterThanOrEqualTo(1));
        expect(prefsVm.biometricLockEnabled, isTrue);
        expect(
          find.byKey(const Key('jit_biometric_prompt_banner')),
          findsNothing,
        );

        // 2. Native Disk Health badge on sde (on /storage, first pool <= 8 bays auto-expanded!)
        rootCtx.go('/storage');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('drive_bay_health_badge_sde')),
        );
        await _settleSheetAnimation(tester);
        final sdeSlot = find.byKey(const Key('drive_bay_slot_sde'));
        await tester.ensureVisible(sdeSlot);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(sdeSlot);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('drive_native_health_card')),
        );
        await _settleSheetAnimation(tester);
        expect(
          find.byKey(const Key('drive_detail_alerts_banner')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
        await _settleSheetAnimation(tester);
        await _pumpBrief(tester);

        // 3. App Center shows 27.0+ Upgrade All button
        rootCtx.go('/apps');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('apps_upgrade_all_btn')),
        );

        // 4. Shared Spaces shows 27.0+ Live SMB Sessions collapsible card
        rootCtx.go('/spaces');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('smb_live_sessions_card')),
        );

        // 5. Settings exposes Reopen Quick Start Guide button
        rootCtx.go('/settings');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('settings_reopen_welcome_guide_btn')),
        );
        await tester.ensureVisible(
          find.byKey(const Key('settings_reopen_welcome_guide_btn')),
        );
        await tester.tap(
          find.byKey(const Key('settings_reopen_welcome_guide_btn')),
        );
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('truenas_install_guide_sheet')),
        );
        await _settleSheetAnimation(tester);
        await tester.tap(find.text('关闭'));
        await _settleSheetAnimation(tester);
        await _pumpBrief(tester);
      } finally {
        await _cleanupApp(tester);
        await tester.runAsync(server27.stop);
      }
    });

    testWidgets('Desktop (1280x720 ZH) on TrueNAS 25.10.7: 27.0-only surfaces cleanly hidden with 0 locks & 0 overflow', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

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
          find.byType(HealthStatusBanner),
        );

        final rootCtx = tester.element(find.byType(Navigator).first);
        // 25.10.7 Demo: Apps must NOT show 27.0-only Upgrade All button
        rootCtx.go('/apps');
        await _pumpBrief(tester, ticks: 10);
        expect(find.byKey(const Key('apps_upgrade_all_btn')), findsNothing);

        // 25.10.7 Demo: Spaces must NOT show 27.0-only Live SMB Sessions card
        rootCtx.go('/spaces');
        await _pumpBrief(tester, ticks: 10);
        expect(find.byKey(const Key('smb_live_sessions_card')), findsNothing);
      } finally {
        await _cleanupApp(tester);
      }
    });
  });
}
