import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/ui/core/controllers/onboarding_flow_coordinator.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';

import '../fakes/strict_demo_server.dart';

class _TestScopedNotifier extends SessionScopedViewModel {
  int notifyCount = 0;
  bool stateCleared = false;

  @override
  void notifyListeners() {
    notifyCount++;
    super.notifyListeners();
  }

  @override
  void onClearState() {
    stateCleared = true;
  }

  Future<bool> mutate({
    required Future<void> Function() action,
    Future<void> Function()? reload,
  }) =>
      runMutation(action, reload: reload);
}

void main() {
  group('v1.7.0 Dedicated ViewModel & SessionScopedViewModel Unit Tests', () {
    test('SessionScopedViewModel discards stale generation, runs mutations safely & blocks post-dispose notifications', () async {
      final notifier = _TestScopedNotifier();
      var onDataCalled = false;
      var onFinallyCalled = false;

      final genBefore = notifier.sessionGeneration;
      final res = await notifier.runGuarded<String>(
        () async {
          notifier.clear();
          return 'stale-server-a';
        },
        expectedGeneration: genBefore,
        onData: (_) => onDataCalled = true,
        onFinally: () => onFinallyCalled = true,
      );
      expect(res, isNull);
      expect(notifier.stateCleared, isTrue);
      expect(onDataCalled, isFalse);
      expect(onFinallyCalled, isFalse);

      final fresh = await notifier.runGuarded<String>(
        () async => 'server-b',
        onData: (_) => onDataCalled = true,
        onFinally: () => onFinallyCalled = true,
      );
      expect(fresh, 'server-b');
      expect(onDataCalled, isTrue);
      expect(onFinallyCalled, isTrue);

      var reloaded = false;
      final ok = await notifier.mutate(
        action: () async {},
        reload: () async => reloaded = true,
      );
      expect(ok, isTrue);
      expect(reloaded, isTrue);
      expect(notifier.isBusy, isFalse);

      final staleMut = await notifier.mutate(
        action: () async => notifier.clear(),
        reload: () async => fail('reload must not run after clear()'),
      );
      expect(staleMut, isFalse);

      final beforeDispose = notifier.notifyCount;
      notifier.dispose();
      expect(notifier.isDisposed, isTrue);
      notifier.safeNotifyListeners();
      expect(notifier.notifyCount, beforeDispose);
    });

    test('PulseMetricsViewModel & AppPreferencesViewModel guard post-dispose safely', () async {
      final pulseVm = PulseMetricsViewModel();
      var pulseEvents = 0;
      pulseVm.addListener(() => pulseEvents++);
      pulseVm.updatePulse(
        const SystemMetricsPulseDto(
          currentCpuPercent: 18.5,
          memUsedBytes: 8 * 1024 * 1024 * 1024,
          memTotalBytes: 32 * 1024 * 1024 * 1024,
          memArcBytes: 4 * 1024 * 1024 * 1024,
          netRxBytesPerSec: 12000,
          netTxBytesPerSec: 8000,
        ),
        updatedAt: DateTime.now(),
      );
      expect(pulseVm.pulse?.currentCpuPercent, 18.5);
      expect(pulseEvents, 1);
      pulseVm.clear();
      expect(pulseVm.pulse, isNull);
      pulseVm.dispose();

      final prefsVm = AppPreferencesViewModel(
        vaultService: InMemorySecureVaultService(),
      );
      prefsVm.setWorkspaceMode(WorkspaceMode.pro);
      expect(prefsVm.isProMode, isTrue);
      prefsVm.dispose();
      expect(() => prefsVm.setWorkspaceMode(WorkspaceMode.simple), returnsNormally);
    });

    test('All 5 domain ViewModels load cleanly against strict 27.0 demo server & survive notifySessionChanged after dispose', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      await strict.server.start();
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final nasRepo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      addTearDown(nasRepo.disconnect);

      await nasRepo.connect(
        profile: NasServerProfile(
          id: 'vm-unit-27',
          name: 'VM Unit NAS',
          lanHost: '127.0.0.1',
          lanPort: strict.server.port,
          useTls: false,
        ),
        apiKey: '1-demo-pooldeck-key',
      );

      final dashVm = DashboardViewModel(sessionRepository: nasRepo);
      addTearDown(dashVm.dispose);

      final protVm = DataProtectionViewModel(
        repository: DataProtectionRepository(
          rpcClient: rpc,
          sessionRepository: nasRepo,
        ),
        dashboardViewModel: dashVm,
      );
      final shareVm = SharingAndPoolViewModel(
        repository: SharingAndPoolRepository(
          rpcClient: rpc,
          sessionRepository: nasRepo,
        ),
        dashboardViewModel: dashVm,
      );
      final opsVm = SystemOpsViewModel(
        repository: SystemOpsRepository(
          rpcClient: rpc,
          sessionRepository: nasRepo,
        ),
        dashboardViewModel: dashVm,
      );
      final virtVm = VirtualizationViewModel(
        repository: VirtualizationRepository(
          rpcClient: rpc,
          sessionRepository: nasRepo,
        ),
        dashboardViewModel: dashVm,
      );
      final netAutoVm = NetworkAndAutomationViewModel(
        repository: NetworkAndAutomationRepository(
          rpcClient: rpc,
          sessionRepository: nasRepo,
        ),
        dashboardViewModel: dashVm,
      );

      await Future.wait([
        protVm.loadAll(force: true),
        shareVm.loadSmbPresets(force: true),
        opsVm.loadGeneralAndKeys(force: true),
        opsVm.loadServices(force: true),
        virtVm.loadAll(force: true),
        netAutoVm.loadNetwork(force: true),
        netAutoVm.loadAutomation(force: true),
      ]);

      expect(protVm.loaded, isTrue);
      expect(shareVm.smbPresets, isNotEmpty);
      expect(opsVm.generalLoaded, isTrue);
      expect(virtVm.loaded, isTrue);
      expect(netAutoVm.networkLoaded, isTrue);
      expect(strict.validator.violations, isEmpty);

      protVm.clear();
      shareVm.clear();
      opsVm.clear();
      virtVm.clear();
      netAutoVm.clear();
      expect(protVm.loaded, isFalse);
      expect(virtVm.loaded, isFalse);

      protVm.dispose();
      shareVm.dispose();
      opsVm.dispose();
      virtVm.dispose();
      netAutoVm.dispose();

      expect(protVm.notifySessionChanged, returnsNormally);
      expect(shareVm.notifySessionChanged, returnsNormally);
      expect(opsVm.notifySessionChanged, returnsNormally);
      expect(virtVm.notifySessionChanged, returnsNormally);
      expect(netAutoVm.notifySessionChanged, returnsNormally);
    });

    test(
      'Launch auto-reconnect fires once on cold start and NEVER re-triggers after manual disconnect',
      () async {
        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore();
        final profile = NasServerProfile(
          id: 'auto-reconn-nas',
          name: 'Auto Reconnect NAS',
          lanHost: '127.0.0.1',
          lanPort: 18443,
          useTls: false,
          lastConnectedAt: DateTime.utc(2026, 12, 19),
        );
        await vault.saveProfile(profile);
        await vault.saveApiKey(profile.id, '1-demo-pooldeck-key');

        final prefs = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: prefsStore,
        );
        addTearDown(prefs.dispose);
        await prefs.initialize();
        prefs.setAutoReconnectLastServer(true);

        final rpc = TrueNasRpcClient();
        final sessionRepo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final connVm = ConnectionViewModel(
          repository: sessionRepo,
          vaultService: vault,
          discoveryService: _NoopLanDiscovery(),
        );
        addTearDown(connVm.dispose);
        await connVm.initialize();

        // 1. Cold launch fires auto-reconnect exactly ONCE.
        var connectCalls = 0;
        final firstFlow = OnboardingFlowCoordinator();
        await firstFlow.maybeAutoReconnectOnLaunch(
          connVm,
          prefs,
          onConnectSaved: (_) async {
            connectCalls++;
          },
        );
        expect(connectCalls, 1);
        expect(connVm.isLaunchAutoReconnectConsumed, isTrue);

        // 2. Manual disconnect + returning to a freshly mounted Onboarding page
        //    must NOT auto-reconnect again.
        await connVm.disconnect();
        final remountedFlow = OnboardingFlowCoordinator();
        await remountedFlow.maybeAutoReconnectOnLaunch(
          connVm,
          prefs,
          onConnectSaved: (_) async {
            connectCalls++;
          },
        );
        expect(connectCalls, 1);

        // 3. Even if auto-reconnect was OFF at launch, enabling it mid-session
        //    and then manually disconnecting must NOT reconnect on /onboarding.
        final prefs2 = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: InMemoryUiPreferencesStore(),
        );
        addTearDown(prefs2.dispose);
        await prefs2.initialize();
        final connVm2 = ConnectionViewModel(
          repository: SessionRepository(
            rpcClient: TrueNasRpcClient(),
            vaultService: vault,
            endpointResolver: EndpointResolver(),
          ),
          vaultService: vault,
          discoveryService: _NoopLanDiscovery(),
        );
        addTearDown(connVm2.dispose);
        await connVm2.initialize();

        var connectCalls2 = 0;
        await OnboardingFlowCoordinator().maybeAutoReconnectOnLaunch(
          connVm2,
          prefs2,
          onConnectSaved: (_) async {
            connectCalls2++;
          },
        );
        expect(connectCalls2, 0);

        prefs2.setAutoReconnectLastServer(true);
        await connVm2.disconnect();
        await OnboardingFlowCoordinator().maybeAutoReconnectOnLaunch(
          connVm2,
          prefs2,
          onConnectSaved: (_) async {
            connectCalls2++;
          },
        );
        expect(connectCalls2, 0);
      },
    );
  });
}

class _NoopLanDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream.empty();
}
