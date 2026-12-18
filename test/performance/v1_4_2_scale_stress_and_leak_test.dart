import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream.empty();
}

Future<void> _pumpSettleSafe(WidgetTester tester, {int ticks = 10}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
}

/// Phase 5 — Heavy Power-User Scale Stress, Lazy Virtualization & Leak-Regression Suite.
///
/// Exercises PoolDeck against a heavy homelab/enterprise topology:
///   24 physical disks, 2 pools, 100 datasets, 500 snapshots, 60 SMB/NFS shares,
///   40 installed Docker apps, 10 VMs, and 8 LXC containers — all backed by
///   `StrictTrueNasSchemaValidator` (`TrueNAS-27.0.0`).
void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('Phase 5 — Heavy Power-User Scale Stress & Leak-Regression', () {
    test('Scale 1: Full-stack heavy topology (24 disks / 100 DS / 500 snaps / 60 shares / 40 apps / 10 VMs / 8 LXC) decodes within budget & 0 schema violations', () async {
      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        scalePreset: DemoScalePreset.heavyPowerUser,
      );
      await strict.server.start();
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final repo = bundle.session;
      addTearDown(repo.disconnect);

      final profile = NasServerProfile(
        id: 'scale-heavy-27',
        name: 'Heavy Power-User NAS',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
      );

      final sw = Stopwatch()..start();
      await repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key');
      final snapshot = await bundle.snapshot.fetchDashboardSnapshot();
      final rawSnapshots = await rpc.call('pool.snapshot.query') as List<dynamic>;
      final snapshots = rawSnapshots
          .whereType<Map>()
          .map((m) => SnapshotDto.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false);
      final sharingRepo = SharingAndPoolRepository(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      final nfsShares = await sharingRepo.fetchNfsShares();
      final virtRepo = VirtualizationRepository(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      final vms = await virtRepo.fetchVms();
      final lxc = await virtRepo.fetchLxcContainers();
      sw.stop();

      expect(snapshot.disks.length, greaterThanOrEqualTo(24));
      expect(snapshot.datasets.length, greaterThanOrEqualTo(100));
      expect(snapshots.length, greaterThanOrEqualTo(500));
      expect(
        snapshot.allSmbShares.length + nfsShares.length,
        greaterThanOrEqualTo(60),
      );
      expect(snapshot.installedApps.length, greaterThanOrEqualTo(40));
      expect(vms.length, greaterThanOrEqualTo(10));
      expect(lxc.length, greaterThanOrEqualTo(8));

      expect(strict.validator.violations, isEmpty);
      expect(rpc.pendingRequestCount, 0);
      expect(
        sw.elapsedMilliseconds,
        lessThan(10000),
        reason: 'Heavy topology connect + full fetch exceeded 10s budget',
      );
    });

    testWidgets('Scale 2a: Desktop (1280x720) renders heavy topology with 0 overflows & proves lazy virtualization', (tester) async {
      final tmpVault = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('pooldeck_scale_ui_'),
      ))!;
      addTearDown(() async {
        if (tmpVault.existsSync()) await tmpVault.delete(recursive: true);
      });

      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        scalePreset: DemoScalePreset.heavyPowerUser,
      );
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final uiErrors = <String>[];
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) => uiErrors.add(details.exceptionAsString());

      try {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: LocalFileConfigVaultService(
              rootDirectory: tmpVault,
            ),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );
        await _pumpSettleSafe(tester, ticks: 6);

        final ctx = tester.element(find.byType(Scaffold).first);
        final prefsVm = ctx.read<AppPreferencesViewModel>();
        prefsVm.setProMode(true);
        prefsVm.setRefreshPreset(DashboardRefreshPreset.manual);
        final connVm = ctx.read<ConnectionViewModel>();

        await tester.runAsync(() async {
          await connVm.connectServer(
            profile: NasServerProfile(
              id: 'scale-ui-27',
              name: 'Heavy UI NAS',
              lanHost: '127.0.0.1',
              lanPort: strict.server.port,
              useTls: false,
            ),
            apiKey: '1-demo-pooldeck-key',
          );
        });
        await _pumpSettleSafe(tester, ticks: 14);

        final dashVm =
            tester.element(find.byType(Scaffold).first).read<DashboardViewModel>();
        expect(dashVm.snapshot?.datasets.length, greaterThanOrEqualTo(100));
        expect(dashVm.snapshot?.installedApps.length, greaterThanOrEqualTo(40));

        final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
        for (final route in const [
          '/overview',
          '/storage',
          '/spaces',
          '/apps',
          '/apps?tab=vms',
          '/system?tab=services',
        ]) {
          router.go(route);
          await _pumpSettleSafe(tester, ticks: 10);
        }

        // Verify lazy virtualization on /spaces: out of 45+ SMB shares
        // (`ScaleShare_*`), only viewport/visible rows should be inflated in
        // the widget tree (strictly >= 1 and << 45).
        router.go('/spaces');
        await _pumpSettleSafe(tester, ticks: 10);
        final renderedScaleLabels = find
            .byWidgetPredicate(
              (w) => w is Text && (w.data ?? '').contains('ScaleShare_'),
            )
            .evaluate()
            .length;
        expect(
          renderedScaleLabels,
          inInclusiveRange(1, 35),
          reason:
              'Expected lazy virtualization (1..35 rendered share rows out of 45) instead of 0 or eager full render (rendered=$renderedScaleLabels)',
        );

        expect(uiErrors, isEmpty, reason: 'Scale UI errors: $uiErrors');
        expect(strict.validator.violations, isEmpty);

        await tester.runAsync(connVm.disconnect);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 6));
      } finally {
        FlutterError.onError = origOnError;
      }
    });

    testWidgets('Scale 2b: Mobile (390x844) renders heavy topology across all tabs with 0 overflows & 0 schema violations', (tester) async {
      final tmpVault = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('pooldeck_scale_mob_'),
      ))!;
      addTearDown(() async {
        if (tmpVault.existsSync()) await tmpVault.delete(recursive: true);
      });

      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        scalePreset: DemoScalePreset.heavyPowerUser,
      );
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final uiErrors = <String>[];
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) => uiErrors.add(details.exceptionAsString());

      try {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.mobile,
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: LocalFileConfigVaultService(
              rootDirectory: tmpVault,
            ),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );
        await _pumpSettleSafe(tester, ticks: 6);

        final ctx = tester.element(find.byType(Scaffold).first);
        final prefsVm = ctx.read<AppPreferencesViewModel>();
        prefsVm.setProMode(true);
        prefsVm.setRefreshPreset(DashboardRefreshPreset.manual);
        final connVm = ctx.read<ConnectionViewModel>();

        await tester.runAsync(() async {
          await connVm.connectServer(
            profile: NasServerProfile(
              id: 'scale-mob-27',
              name: 'Heavy Mobile NAS',
              lanHost: '127.0.0.1',
              lanPort: strict.server.port,
              useTls: false,
            ),
            apiKey: '1-demo-pooldeck-key',
          );
        });
        await _pumpSettleSafe(tester, ticks: 14);

        final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
        for (final route in const ['/overview', '/spaces', '/apps', '/device']) {
          router.go(route);
          await _pumpSettleSafe(tester, ticks: 10);
        }

        expect(uiErrors, isEmpty, reason: 'Mobile scale UI errors: $uiErrors');
        expect(strict.validator.violations, isEmpty);

        await tester.runAsync(connVm.disconnect);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 6));
      } finally {
        FlutterError.onError = origOnError;
      }
    });

    test('Scale 3: 30 consecutive Multi-Server Switch & Pause/Resume cycles have 0 RPC leaks, 0 listener growth & 0 cross-server state bleed', () async {
      final serverHeavy27 = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        hostname: 'heavy-27',
        scalePreset: DemoScalePreset.heavyPowerUser,
      );
      final serverStd25 = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        hostname: 'std-25',
        scalePreset: DemoScalePreset.standard,
      );
      await serverHeavy27.server.start();
      await serverStd25.server.start();
      addTearDown(serverHeavy27.server.stop);
      addTearDown(serverStd25.server.stop);

      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final connVm = ConnectionViewModel(
        repository: repo,
        vaultService: vault,
        discoveryService: _IdleDiscovery(),
      );
      final dashVm = DashboardViewModel(sessionRepository: repo);
      addTearDown(dashVm.dispose);
      addTearDown(connVm.dispose);

      // Track per-cycle notification count so any leaked internal listener
      // attached during connect/refresh/disconnect surfaces immediately as
      // monotonic notification growth across the 30 cycles.
      var dashNotifyCount = 0;
      void dashListener() => dashNotifyCount++;
      dashVm.addListener(dashListener);
      final cycleNotifyDeltas = <int>[];

      final profileA = NasServerProfile(
        id: 'srv-heavy-27',
        name: 'Heavy 27',
        lanHost: '127.0.0.1',
        lanPort: serverHeavy27.server.port,
        useTls: false,
      );
      final profileB = NasServerProfile(
        id: 'srv-std-25',
        name: 'Standard 25',
        lanHost: '127.0.0.1',
        lanPort: serverStd25.server.port,
        useTls: false,
      );

      for (var cycle = 0; cycle < 30; cycle++) {
        final beforeCycleNotifies = dashNotifyCount;
        final useHeavy = cycle.isEven;
        final target = useHeavy ? profileA : profileB;
        await connVm.connectServer(
          profile: target,
          apiKey: '1-demo-pooldeck-key',
        );
        expect(connVm.isConnected, isTrue);

        // Simulate mobile pause/resume mid-session on every 5th cycle
        if (cycle % 5 == 0) {
          connVm.onAppPaused();
          await connVm.onAppResumed();
          expect(connVm.isConnected, isTrue);
        }

        await dashVm.refresh();
        final snap = dashVm.snapshot!;
        if (useHeavy) {
          expect(snap.systemInfo.hostname, 'heavy-27');
          expect(snap.datasets.length, greaterThanOrEqualTo(100));
          expect(repo.capabilities.supportsNativeS3, isTrue);
        } else {
          expect(snap.systemInfo.hostname, 'std-25');
          expect(snap.datasets.length, lessThan(25));
          expect(repo.capabilities.supportsNativeS3, isFalse);
        }

        await connVm.disconnect();
        dashVm.clear();
        expect(rpc.pendingRequestCount, 0);
        expect(rpc.inFlightCount, 0);
        expect(dashVm.snapshot, isNull);
        cycleNotifyDeltas.add(dashNotifyCount - beforeCycleNotifies);
      }

      dashVm.removeListener(dashListener);
      expect(dashNotifyCount, greaterThan(0));
      // Late cycles must not emit more notifications per cycle than early cycles
      // (a leaked subscription/listener would grow O(cycle)).
      final earlySum = cycleNotifyDeltas.take(10).reduce((a, b) => a + b);
      final lateSum = cycleNotifyDeltas.skip(20).reduce((a, b) => a + b);
      expect(
        lateSum,
        lessThanOrEqualTo(earlySum + 5),
        reason: 'Detected monotonic ChangeNotifier growth across 30 cycles: '
            'early10=$earlySum, late10=$lateSum',
      );
      expect(serverHeavy27.validator.violations, isEmpty);
      expect(serverStd25.validator.violations, isEmpty);
    });
  });
}
