import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import '../fakes/strict_demo_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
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

Future<void> _settleAnimation(WidgetTester tester) async {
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

Future<void> _confirmDryRun(WidgetTester tester) async {
  await _pumpUntilFound(tester, find.byKey(const Key('dry_run_confirm_btn')));
  await _settleAnimation(tester);
  final ack = find.byKey(const Key('dry_run_destructive_ack_checkbox'));
  if (ack.evaluate().isNotEmpty) {
    await tester.tap(ack);
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
  await _pumpBrief(tester, ticks: 12);
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('1. TrueNAS 27.0.0 Full-Stack Stage 2 RPC E2E (Live Loopback)', () {
    test('TrueSearch, WebShare + MCP, LXC lifecycle & Native S3 buckets/keys operate end-to-end with 0 API compat locks', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      final server = strict.server;
      final validator = strict.validator;
      await server.start();
      addTearDown(() {
        expect(
          validator.violations,
          isEmpty,
          reason:
              'v1.4.0 27.0.0 Stage 2 RPC E2E violated official TrueNAS 27.0.0 schema: ${validator.violations}',
        );
      });
      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient();
      final nasRepo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final sharingRepo = SharingAndPoolRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      final virtRepo = VirtualizationRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );

      addTearDown(() async {
        compatVm.dispose();
        await nasRepo.disconnect();
        await server.stop();
      });

      await nasRepo.connect(
        profile: NasServerProfile(
          id: 'v27-stage2',
          name: 'TrueNAS 27 Stage2',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          username: 'truenas_admin',
        ),
        apiKey: '1-demo-pooldeck-key',
        readOnlyMode: false,
      );

      expect(nasRepo.capabilities.supportsTrueSearch, isTrue);
      expect(nasRepo.capabilities.supportsWebShare, isTrue);
      expect(nasRepo.capabilities.supportsLxcContainers, isTrue);
      expect(nasRepo.capabilities.supportsNativeS3, isTrue);

      await compatVm.inspectConnectedServer(force: true);
      expect(compatVm.summary.incompatibleCount, 0);

      // 1. TrueSearch status & recursive query
      final tsStatus = await sharingRepo.webShareAndS3.fetchTrueSearchStatus();
      expect(tsStatus?.running, isTrue);
      final hits = await sharingRepo.webShareAndS3.queryTrueSearch(
        path: '/mnt/tank/photos',
        query: 'IMG_2041',
      );
      expect(hits, isNotEmpty);
      expect(hits.first.path, contains('2026-Kyoto-Trip/IMG_2041.HEIC'));

      // 2. WebShare CRUD + AI MCP global config
      final wsBefore = await sharingRepo.webShareAndS3.fetchWebShares();
      expect(wsBefore.length, 1);
      await sharingRepo.runOperation(
        sharingRepo.webShareAndS3.saveWebShareOp(
          payload: {
            'name': 'MediaWeb',
            'path': '/mnt/tank/photos',
            'enabled': true,
            'is_home_base': false,
          },
        ),
      );
      final wsAfterCreate = await sharingRepo.webShareAndS3.fetchWebShares();
      expect(wsAfterCreate.length, 2);
      final updatedWsCfg = await sharingRepo.runOperation(
        sharingRepo.webShareAndS3.updateWebShareConfigOp(
          payload: {
            'search': true,
            'passkey': 'REQUIRED',
            'mcp_enabled': true,
            'mcp_allowed_groups': ['truenas_webshare'],
            'mcp_allow_write': false,
          },
        ),
      );
      expect(updatedWsCfg.passkeyPolicy, 'REQUIRED');
      expect(updatedWsCfg.mcpEnabled, isTrue);
      await sharingRepo.runOperation(
        sharingRepo.webShareAndS3.deleteWebShareOp(share: wsAfterCreate.last),
      );
      expect((await sharingRepo.webShareAndS3.fetchWebShares()).length, 1);

      // 3. LXC Container Day-2 lifecycle + global config
      final containers = await virtRepo.fetchLxcContainers();
      expect(containers.length, 2);
      final stopped = containers.firstWhere((c) => !c.isRunning);
      await virtRepo.runOperation(virtRepo.startContainerOp(container: stopped));
      final runningNow = (await virtRepo.fetchLxcContainers())
          .firstWhere((c) => c.id == stopped.id);
      expect(runningNow.isRunning, isTrue);

      await virtRepo.runOperation(
        virtRepo.updateContainerOp(
          container: stopped,
          payload: {'memory': 6144, 'autostart': true},
        ),
      );
      final edited = (await virtRepo.fetchLxcContainers())
          .firstWhere((c) => c.id == stopped.id);
      expect(edited.memoryMiB, 6144);
      expect(edited.autostart, isTrue);

      await virtRepo.runOperation(
        virtRepo.stopContainerOp(container: stopped, force: false),
      );
      await virtRepo.runOperation(
        virtRepo.deleteContainerOp(
          container: stopped,
          force: false,
          recursive: false,
        ),
      );
      expect((await virtRepo.fetchLxcContainers()).length, 1);

      final updatedLxcCfg = await virtRepo.runOperation(
        virtRepo.updateLxcConfigOp(
          payload: {
            'preferred_pool': 'pro-vault',
            'bridge': 'br0',
            'v4_network': '10.77.0.1/24',
          },
        ),
      );
      expect(updatedLxcCfg.preferredPool, 'pro-vault');

      // 4. Native S3 Buckets, SigV4 Access Keys (one-time secret) & Service Config
      final bucketsBefore = await sharingRepo.webShareAndS3.fetchS3Buckets();
      expect(bucketsBefore.length, 2);
      await sharingRepo.runOperation(
        sharingRepo.webShareAndS3.saveS3BucketOp(
          payload: {
            'name': 'restic-offsite-2026',
            'layout': 'BUCKET',
            'enabled': true,
            'owner': 'truenas_admin',
          },
        ),
      );
      final bucketsAfter = await sharingRepo.webShareAndS3.fetchS3Buckets();
      expect(bucketsAfter.length, 3);
      await sharingRepo.runOperation(
        sharingRepo.webShareAndS3.deleteS3BucketOp(bucket: bucketsAfter.last),
      );
      expect((await sharingRepo.webShareAndS3.fetchS3Buckets()).length, 2);

      final createdKey = await sharingRepo.runOperation(
        sharingRepo.webShareAndS3.createS3AccessKeyOp(
          payload: {
            'name': 'Mobile Backup Key',
            'username': 'truenas_admin',
            'enabled': true,
            'manage_buckets': false,
          },
        ),
      );
      expect(createdKey.secret, isNotEmpty);
      expect(createdKey.key.accessKey, startsWith('PDMOCKKEY'));
      await sharingRepo.runOperation(
        sharingRepo.webShareAndS3.deleteS3AccessKeyOp(accessKey: createdKey.key),
      );

      final updatedS3Cfg = await sharingRepo.runOperation(
        sharingRepo.webShareAndS3.updateS3ConfigOp(
          payload: {
            'region': 'ap-east-1',
            'managed_root_dataset': 'tank/s3',
            'servers': 4,
          },
        ),
      );
      expect(updatedS3Cfg.region, 'ap-east-1');
      expect(updatedS3Cfg.servers, 4);
    });
  });

  group('2. Desktop (1280x720) & Mobile (390x844) Stage 2 UI E2E (27.0.0 vs 25.10.7)', () {
    testWidgets('Desktop (1280x720 ZH) on TrueNAS 27.0.0 + Scrutiny: Layer-2 SMART/NVMe, TrueSearch, WebShare, LXC & S3 with 0 overflow', (tester) async {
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
              'v1.4.0 27.0.0 Desktop UI violated official TrueNAS 27.0.0 schema: ${validator27.violations}',
        );
      });

      final vault = InMemorySecureVaultService();
      final profile27 = NasServerProfile(
        id: 'lab-27-stage2-ui',
        name: 'TrueNAS 27.0 Stage2',
        lanHost: '127.0.0.1',
        lanPort: server27.port,
        useTls: false,
        username: 'truenas_admin',
        credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
      );
      await vault.saveProfile(profile27);
      await vault.saveApiKey(profile27.id, '1-demo-pooldeck-key');

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: vault,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscoveryService(),
            scrutinyClientOverride: InMemoryDemoScrutinyClient(),
            initialLocale: const Locale('zh'),
          ),
        );
        await _pumpBrief(tester, ticks: 8);

        final rootCtx = tester.element(find.byType(Navigator).first);
        final connVm = rootCtx.read<ConnectionViewModel>();
        final dashVm = rootCtx.read<DashboardViewModel>();
        final prefsVm = rootCtx.read<AppPreferencesViewModel>();
        prefsVm.setWorkspaceMode(WorkspaceMode.pro);

        await tester.runAsync(() async {
          final ok = await connVm.connectServer(
            profile: profile27,
            readOnlyMode: false,
          );
          expect(ok, isTrue);
          await dashVm.refresh();
        });
        rootCtx.go('/overview');
        await _pumpUntilFound(tester, find.byType(HealthStatusBanner));

        // 1. Scrutiny Layer-2 Fusion on /storage (tank/sde ATA 05/C5 & pro-vault/nvme0n1 NVMe wear)
        rootCtx.go('/storage');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('drive_bay_scrutiny_poh_sdb')),
        );

        final sdeSlot = find.byKey(const Key('drive_bay_slot_sde'));
        await tester.ensureVisible(sdeSlot);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tap(sdeSlot);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('drive_scrutiny_smart_card')),
        );
        await _settleAnimation(tester);
        expect(find.textContaining('05 重映射扇区'), findsOneWidget);
        expect(find.textContaining('C5 待映射扇区'), findsOneWidget);
        await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
        await _settleAnimation(tester);

        // Open pro-vault NVMe drive to confirm NVMe wear bar (secondary pool starts collapsed by design)
        final nvmeSlot = find.byKey(const Key('drive_bay_slot_nvme0n1'));
        if (nvmeSlot.hitTestable().evaluate().isEmpty) {
          final proTray =
              find.byKey(const Key('pool_bays_collapsible_pro-vault'));
          await tester.ensureVisible(proTray);
          await tester.pump();
          await tester.tap(proTray);
          await _settleAnimation(tester);
        }
        await _pumpUntilFound(tester, nvmeSlot.hitTestable());
        await tester.ensureVisible(nvmeSlot);
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tap(nvmeSlot);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('scrutiny_nvme_wear_bar')),
        );
        await _settleAnimation(tester);
        await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
        await _settleAnimation(tester);

        // 2. TrueSearch indexed search inside SpaceFileBrowserSheet
        final photosSpace = dashVm.snapshot!.datasets
            .firstWhere((d) => d.dataset.name == 'tank/photos');
        unawaited(SpaceFileBrowserSheet.show(rootCtx, space: photosSpace));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('truesearch_mode_toggle')),
        );
        await _settleAnimation(tester);
        await tester.tap(find.text('TrueSearch 全盘索引'));
        await _pumpBrief(tester);
        await tester.enterText(
          find.byKey(const Key('file_browser_filter_input')),
          'IMG_2041',
        );
        await tester.tap(find.byKey(const Key('truesearch_run_btn')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('file_browser_entry_IMG_2041.HEIC')),
        );
        await tester.tap(find.text('关闭'));
        await _settleAnimation(tester);

        // 3. WebShare Card on /spaces
        rootCtx.go('/spaces');
        await _pumpUntilFound(tester, find.byKey(const Key('webshare_card')));
        await tester.tap(find.byKey(const Key('webshare_card_header')));
        await _settleAnimation(tester);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('webshare_global_config_btn')),
        );

        // 4. Native S3 Section on /spaces?tab=nfs + Issue SigV4 Key -> One-Time Secret Reveal Modal
        rootCtx.go('/spaces?tab=nfs');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('native_s3_section')),
        );
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('s3_buckets_card')),
        );
        final nfsScrollable = find.descendant(
          of: find.byKey(const Key('nfs_and_block_view_list')),
          matching: find.byType(Scrollable),
        ).first;
        final keysHeader = find.byKey(const Key('s3_accesskeys_card_header'));
        await tester.scrollUntilVisible(
          keysHeader,
          250,
          scrollable: nfsScrollable,
        );
        await tester.pump();
        await tester.tap(keysHeader);
        await _settleAnimation(tester);
        final createKeyBtn = find.byKey(const Key('s3_create_key_btn'));
        await tester.scrollUntilVisible(
          createKeyBtn,
          250,
          scrollable: nfsScrollable,
        );
        await tester.pump();
        await tester.tap(createKeyBtn);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('s3_create_key_dialog')),
        );
        await tester.enterText(
          find.byKey(const Key('s3_key_name_field')),
          'E2E-Restic-Key',
        );
        await tester.tap(find.byKey(const Key('s3_key_create_submit_btn')));
        await _confirmDryRun(tester);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('s3_accesskey_secret_reveal_dialog')),
        );
        expect(find.byKey(const Key('s3_revealed_secret_key')), findsOneWidget);
        await tester.tap(find.byKey(const Key('s3_secret_reveal_done_btn')));
        await _pumpBrief(tester);

        // 5. Production LXC Containers Section on /apps?tab=vms (replaces 25.10 Incus RO)
        rootCtx.go('/apps?tab=vms');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('lxc_containers_section')),
        );
        expect(find.byKey(const Key('incus_ro_card_header')), findsNothing);
        expect(find.byKey(const Key('lxc_container_card_1')), findsOneWidget);
        expect(find.byKey(const Key('lxc_container_card_2')), findsOneWidget);
      } finally {
        await _cleanupApp(tester);
        await tester.runAsync(server27.stop);
      }
    });

    testWidgets('Mobile (390x844 ZH) on TrueNAS 25.10.7 + Scrutiny: 27.0-only surfaces cleanly hidden while Layer-2 Scrutiny works with 0 overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.mobile,
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscoveryService(),
            scrutinyClientOverride: InMemoryDemoScrutinyClient(),
            initialLocale: const Locale('zh'),
          ),
        );

        await _pumpUntilFound(
          tester,
          find.byKey(const Key('welcome_branch_try_demo')),
        );
        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntilFound(tester, find.byType(HealthStatusBanner));

        final rootCtx = tester.element(find.byType(Navigator).first);
        final prefsVm = rootCtx.read<AppPreferencesViewModel>();
        final dashVm = rootCtx.read<DashboardViewModel>();
        final sharingVm = rootCtx.read<SharingAndPoolViewModel>();
        final virtVm = rootCtx.read<VirtualizationViewModel>();
        prefsVm.setWorkspaceMode(WorkspaceMode.pro);
        await _pumpBrief(tester);

        expect(sharingVm.supportsTrueSearch, isFalse);
        expect(sharingVm.supportsWebShare, isFalse);
        expect(sharingVm.supportsNativeS3, isFalse);
        expect(virtVm.supportsLxcContainers, isFalse);

        // Scrutiny Layer-2 works seamlessly on TrueNAS 25.10.7 too (on Mobile /storage)!
        rootCtx.go('/storage');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('drive_bay_scrutiny_poh_sdb')),
        );

        // TrueSearch toggle MUST be hidden in File Browser on 25.10.7
        final photosSpace = dashVm.snapshot!.datasets
            .firstWhere((d) => d.dataset.name == 'tank/photos');
        unawaited(SpaceFileBrowserSheet.show(rootCtx, space: photosSpace));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('space_file_browser_sheet')),
        );
        await _settleAnimation(tester);
        expect(find.byKey(const Key('truesearch_mode_toggle')), findsNothing);
        await tester.tap(find.text('关闭'));
        await _settleAnimation(tester);

        // WebShare & Native S3 MUST be hidden on 25.10.7
        rootCtx.go('/spaces');
        await _pumpBrief(tester, ticks: 10);
        expect(find.byKey(const Key('webshare_card')), findsNothing);
        rootCtx.go('/spaces?tab=nfs');
        await _pumpBrief(tester, ticks: 10);
        expect(find.byKey(const Key('native_s3_section')), findsNothing);

        // LXC production section MUST be hidden on 25.10.7 (25.10 Incus RO stays visible)
        rootCtx.go('/apps?tab=vms');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('incus_ro_card_header')),
        );
        expect(find.byKey(const Key('lxc_containers_section')), findsNothing);
      } finally {
        await _cleanupApp(tester);
      }
    });
  });
}
