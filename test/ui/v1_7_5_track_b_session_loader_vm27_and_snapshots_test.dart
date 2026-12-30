import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/adapters/truenas_virt_choices_parser.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/snapshot_time_machine_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/apps/compose_import_and_adapt_sheet.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
import 'package:pooldeck/ui/mobile/mobile_shell.dart';
import 'package:pooldeck/ui/ops/network_ops_view.dart';
import 'package:pooldeck/ui/ops/security_2fa_ops_view.dart';
import 'package:pooldeck/ui/protection/data_protection_hub_view.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/sharing/native_s3_section.dart';
import 'package:pooldeck/ui/sharing/webshare_card.dart';
import 'package:pooldeck/ui/storage/space_and_family_wizards.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/storage/time_machine_dialog.dart';
import 'package:pooldeck/ui/virtualization/lxc_containers_section.dart';
import 'package:pooldeck/ui/virtualization/virtual_machines_view.dart';
import 'package:pooldeck/ui/virtualization/vm_editors.dart';
import 'package:provider/provider.dart';

import '../fakes/strict_demo_server.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({Duration duration = Duration.zero}) =>
      const Stream.empty();
}

class _FailingSmbOsBridge extends OsBridgeService {
  const _FailingSmbOsBridge();

  @override
  bool get supportsOneClickSmbMount => true;

  @override
  Future<bool> mountSmbShare({
    required String host,
    required String shareName,
    String? username,
  }) async =>
      false;
}

class _TrackBHarness {
  _TrackBHarness({
    required this.server25,
    required this.server27,
    required this.rpc,
    required this.vault,
    required this.sessionRepo,
    required this.connVm,
    required this.dashVm,
    required this.prefsVm,
    required this.virtVm,
    required this.sharingVm,
    required this.dpVm,
    required this.netAutoVm,
    required this.opsVm,
  });

  final EmbeddedDemoTrueNasServer server25;
  final EmbeddedDemoTrueNasServer server27;
  final TrueNasRpcClient rpc;
  final InMemorySecureVaultService vault;
  final SessionRepository sessionRepo;
  final ConnectionViewModel connVm;
  final DashboardViewModel dashVm;
  final AppPreferencesViewModel prefsVm;
  final VirtualizationViewModel virtVm;
  final SharingAndPoolViewModel sharingVm;
  final DataProtectionViewModel dpVm;
  final NetworkAndAutomationViewModel netAutoVm;
  final SystemOpsViewModel opsVm;

  static Future<_TrackBHarness> createForWidgetTest(
    WidgetTester tester, {
    bool startOnV27 = false,
    OsBridgeService osBridge = const OsBridgeService(),
    void Function(String method, List<dynamic> params)? onRpc27,
  }) async {
    final h = (await tester.runAsync(
      () => create(
        startOnV27: startOnV27,
        osBridge: osBridge,
        onRpc27: onRpc27,
      ),
    ))!;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(h.dispose);
      await tester.pump(const Duration(seconds: 30));
    });
    return h;
  }

  static Future<_TrackBHarness> create({
    bool startOnV27 = false,
    OsBridgeService osBridge = const OsBridgeService(),
    void Function(String method, List<dynamic> params)? onRpc27,
  }) async {
    final s25 = createStrictDemoServer(
      versionString: 'TrueNAS-25.10.7',
      hostname: 'nas-25',
    ).server;
    final s27 = createStrictDemoServer(
      versionString: 'TrueNAS-27.0.0',
      hostname: 'nas-27',
      onBeforeDispatch: (method, params, {required isReadOnlySession}) {
        onRpc27?.call(method, params);
        return null;
      },
    ).server;
    await s25.start();
    await s27.start();

    final rpc = TrueNasRpcClient();
    final vault = InMemorySecureVaultService();
    final sessionRepo = SessionRepository(
      rpcClient: rpc,
      vaultService: vault,
      endpointResolver: EndpointResolver(),
      configVaultService: InMemoryConfigVaultService(),
    );
    final connVm = ConnectionViewModel(
      repository: sessionRepo,
      vaultService: vault,
      discoveryService: _IdleDiscoveryService(),
    );
    final dashVm = DashboardViewModel(
      sessionRepository: sessionRepo,
      osBridge: osBridge,
      enableDemoPeriodicTimers: false,
    );
    final prefsVm = AppPreferencesViewModel(vaultService: vault);
    final virtVm = VirtualizationViewModel(
      repository: VirtualizationRepository(
        rpcClient: rpc,
        sessionRepository: sessionRepo,
      ),
      dashboardViewModel: dashVm,
    );
    final sharingVm = SharingAndPoolViewModel(
      repository: SharingAndPoolRepository(
        rpcClient: rpc,
        sessionRepository: sessionRepo,
      ),
      dashboardViewModel: dashVm,
    );
    final dpVm = DataProtectionViewModel(
      repository: DataProtectionRepository(
        rpcClient: rpc,
        sessionRepository: sessionRepo,
      ),
      dashboardViewModel: dashVm,
    );
    final netAutoVm = NetworkAndAutomationViewModel(
      repository: NetworkAndAutomationRepository(
        rpcClient: rpc,
        sessionRepository: sessionRepo,
      ),
      dashboardViewModel: dashVm,
    );
    final opsVm = SystemOpsViewModel(
      repository: SystemOpsRepository(
        rpcClient: rpc,
        sessionRepository: sessionRepo,
      ),
      dashboardViewModel: dashVm,
    );

    final h = _TrackBHarness(
      server25: s25,
      server27: s27,
      rpc: rpc,
      vault: vault,
      sessionRepo: sessionRepo,
      connVm: connVm,
      dashVm: dashVm,
      prefsVm: prefsVm,
      virtVm: virtVm,
      sharingVm: sharingVm,
      dpVm: dpVm,
      netAutoVm: netAutoVm,
      opsVm: opsVm,
    );
    await h.connectTo(v27: startOnV27);
    return h;
  }

  Future<void> connectTo({required bool v27}) async {
    final target = v27 ? server27 : server25;
    await sessionRepo.connect(
      profile: NasServerProfile(
        id: v27 ? 'srv-27' : 'srv-25',
        name: v27 ? 'TrueNAS 27' : 'TrueNAS 25',
        lanHost: '127.0.0.1',
        lanPort: target.port,
        useTls: false,
        isDemo: true,
      ),
      apiKey: '1-demo-pooldeck-key',
    );
    dashVm.clear();
    virtVm.clear();
    sharingVm.clear();
    dpVm.clear();
    netAutoVm.clear();
    opsVm.clear();
    await dashVm.refresh(forceRefresh: true);
  }

  Widget wrap(Widget child, {Locale locale = const Locale('en')}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        ChangeNotifierProvider<VirtualizationViewModel>.value(value: virtVm),
        ChangeNotifierProvider<SharingAndPoolViewModel>.value(value: sharingVm),
        ChangeNotifierProvider<DataProtectionViewModel>.value(value: dpVm),
        ChangeNotifierProvider<NetworkAndAutomationViewModel>.value(
          value: netAutoVm,
        ),
        ChangeNotifierProvider<SystemOpsViewModel>.value(value: opsVm),
      ],
      child: MaterialApp(
        locale: locale,
        theme: PoolDeckTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
  }

  Future<void> dispose() async {
    opsVm.dispose();
    netAutoVm.dispose();
    dpVm.dispose();
    sharingVm.dispose();
    virtVm.dispose();
    prefsVm.dispose();
    dashVm.dispose();
    connVm.dispose();
    await sessionRepo.disconnect();
    await rpc.dispose();
    await server25.stop();
    await server27.stop();
  }
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxTries = 80,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
    if (condition()) return;
  }
  expect(condition(), isTrue);
}

Future<void> _pumpBrief(WidgetTester tester, {int ticks = 8}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('Track B — parseNicAttachChoices & isAutoLxcBridgeKey', () {
    test('parses 25.10 flat map, 27.0 grouped BRIDGE-first + MACVLAN, and [AUTO] sentinel', () {
      final flat = parseNicAttachChoices({
        'enp0s4': 'enp0s4',
        'br0': 'br0 (BRIDGE)',
      });
      expect(flat, {'enp0s4': 'enp0s4', 'br0': 'br0 (BRIDGE)'});

      final v27MacvlanOnly = parseNicAttachChoices({
        'BRIDGE': <String>[],
        'MACVLAN': ['enp0s4', 'enp0s5'],
      });
      expect(v27MacvlanOnly.keys.toList(), ['enp0s4', 'enp0s5']);
      expect(v27MacvlanOnly['enp0s4'], 'enp0s4 (MACVLAN)');
      expect(v27MacvlanOnly['enp0s5'], 'enp0s5 (MACVLAN)');

      final v27BridgeFirst = parseNicAttachChoices({
        'MACVLAN': ['enp0s4', 'enp0s5'],
        'BRIDGE': ['br0', 'br1'],
      });
      expect(v27BridgeFirst.keys.toList(), ['br0', 'br1', 'enp0s4', 'enp0s5']);
      expect(v27BridgeFirst['br0'], 'br0 (Bridge)');
      expect(v27BridgeFirst['enp0s4'], 'enp0s4 (MACVLAN)');

      expect(isAutoLxcBridgeKey('[AUTO]'), isTrue);
      expect(isAutoLxcBridgeKey(' [auto] '), isTrue);
      expect(isAutoLxcBridgeKey('br0'), isFalse);
    });
  });

  group('Track B — Multi-Server Switch SessionScopedLoader & VM 27.0 UI', () {
    testWidgets(
      'SessionScopedLoader reloads VirtualMachinesView, DataProtectionHubView, WebShareCard & NativeS3Section across 25.10 <-> 27.0 switches',
      (tester) async {
        final h = await _TrackBHarness.createForWidgetTest(
          tester,
          startOnV27: false,
        );

        await tester.pumpWidget(
          h.wrap(
            const SingleChildScrollView(
              child: Column(
                children: [
                  VirtualMachinesView(),
                  WebShareCard(),
                  NativeS3Section(),
                ],
              ),
            ),
          ),
        );

        await _pumpUntil(tester, () => h.virtVm.loaded);
        expect(find.byKey(const Key('vm_refresh_btn')), findsOneWidget);
        expect(find.byKey(const Key('lxc_containers_section')), findsNothing);
        expect(find.byKey(const Key('webshare_card')), findsNothing);
        expect(find.byKey(const Key('native_s3_section')), findsNothing);
        expect(h.virtVm.capabilities.nicAttachChoices.keys, contains('enp1s0'));

        // Live server switch 25.10 -> 27.0 while views stay mounted.
        await tester.runAsync(() => h.connectTo(v27: true));
        await _pumpUntil(
          tester,
          () => h.virtVm.loaded && h.sharingVm.webShareLoaded && h.sharingVm.s3Loaded,
        );

        expect(find.byKey(const Key('lxc_containers_section')), findsOneWidget);
        expect(find.byKey(const Key('webshare_card')), findsOneWidget);
        expect(find.byKey(const Key('native_s3_section')), findsOneWidget);
        expect(
          h.virtVm.capabilities.nicAttachChoices,
          {'enp0s4': 'enp0s4 (MACVLAN)', 'enp0s5': 'enp0s5 (MACVLAN)'},
        );

        // Tap manual refresh fallback button on VirtualMachinesView.
        await tester.tap(find.byKey(const Key('vm_refresh_btn')));
        await _pumpUntil(tester, () => h.virtVm.loaded && !h.virtVm.loading);

        // Verify DataProtectionHubView also reloads on session switch.
        await tester.pumpWidget(h.wrap(const DataProtectionHubView()));
        await _pumpUntil(tester, () => h.dpVm.loaded);
        final genBefore = h.dpVm.sessionGeneration;
        await tester.runAsync(() => h.connectTo(v27: false));
        await _pumpUntil(
          tester,
          () => h.dpVm.sessionGeneration > genBefore && h.dpVm.loaded,
        );
      },
    );

    testWidgets(
      'VmCreateWizardSheet submits real NIC key (enp0s4) & LxcGlobalConfigSheet localizes [AUTO]',
      (tester) async {
        final h = await _TrackBHarness.createForWidgetTest(
          tester,
          startOnV27: true,
        );

        await tester.runAsync(() => h.virtVm.loadAll(force: true));
        expect(h.virtVm.lxcBridgeChoices.keys, contains('[AUTO]'));

        await tester.pumpWidget(h.wrap(const VmCreateWizardSheet()));
        await _pumpBrief(tester);

        expect(find.text('enp0s4 (MACVLAN)'), findsOneWidget);
        await tester.tap(find.byKey(const Key('vm_create_submit_btn')));
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('dry_run_confirm_btn')).evaluate().isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
        await _pumpUntil(
          tester,
          () => h.server27.state.vmDevices.any(
            (d) =>
                (d['attributes'] as Map?)?['dtype'] == 'NIC' &&
                (d['attributes'] as Map?)?['nic_attach'] == 'enp0s4',
          ),
        );

        // Verify LXC global config sheet renders localized label instead of raw [AUTO].
        await tester.pumpWidget(
          h.wrap(LxcGlobalConfigSheet(initial: h.virtVm.lxcConfig!)),
        );
        await _pumpBrief(tester);
        await tester.tap(find.byKey(const Key('lxc_bridge_dropdown')));
        await _pumpBrief(tester);
        expect(find.text('Automatic (Managed Bridge)'), findsWidgets);
        expect(find.text('[AUTO]'), findsNothing);
      },
    );
  });

  group('Track B — Reconnect Capability Snapshots & Sync Refresh State', () {
    test(
      'VirtualizationViewModel & SharingAndPoolViewModel preserve 27.0 capabilities across transient disconnect until clear(); DashboardViewModel.onSessionReconnected sets isLoading synchronously',
      () async {
        final h = await _TrackBHarness.create(startOnV27: true);
        addTearDown(h.dispose);

        await h.virtVm.loadAll(force: true);
        await h.sharingVm.loadSmbStatus(force: true);
        await h.sharingVm.loadWebShare(force: true);
        await h.sharingVm.loadS3(force: true);

        expect(h.virtVm.supportsLxcContainers, isTrue);
        expect(h.sharingVm.supportsSmbStatus, isTrue);
        expect(h.sharingVm.supportsTrueSearch, isTrue);
        expect(h.sharingVm.supportsWebShare, isTrue);
        expect(h.sharingVm.supportsNativeS3, isTrue);

        // Transient disconnect resets sessionRepository capabilities to 25.10 baseline.
        await h.sessionRepo.disconnect();
        expect(h.sessionRepo.capabilities.supportsLxcContainers, isFalse);

        // Loaded ViewModels hold snapshotted capabilities (no LXC -> Incus flicker!).
        expect(h.virtVm.supportsLxcContainers, isTrue);
        expect(h.sharingVm.supportsSmbStatus, isTrue);
        expect(h.sharingVm.supportsTrueSearch, isTrue);
        expect(h.sharingVm.supportsWebShare, isTrue);
        expect(h.sharingVm.supportsNativeS3, isTrue);

        // Explicit clear() (server switch) drops snapshots cleanly.
        h.virtVm.clear();
        h.sharingVm.clear();
        expect(h.virtVm.supportsLxcContainers, isFalse);
        expect(h.sharingVm.supportsWebShare, isFalse);

        // Reconnect and verify DashboardViewModel.onSessionReconnected marks
        // isLoading synchronously on the same turn before any await finishes.
        await h.connectTo(v27: true);
        expect(h.dashVm.isLoading, isFalse);
        final reconnectFuture = h.dashVm.onSessionReconnected();
        expect(h.dashVm.isLoading, isTrue);
        await reconnectFuture;
        expect(h.dashVm.isLoading, isFalse);
      },
    );
  });

  group('Track B — TrueNAS 27.0 Snapshots (extra.properties, Sort, ASCII Notice)', () {
    test(
      'pool.snapshot.query sends extra.properties, omits -id truncation, parses all creation formats, and sorts createdAt DESC -> createtxg DESC',
      () async {
        Map<String, dynamic>? capturedQueryOpts;
        final h = await _TrackBHarness.create(
          startOnV27: true,
          onRpc27: (method, params) {
            if (method == 'pool.snapshot.query' &&
                params.length >= 2 &&
                params[1] is Map) {
              capturedQueryOpts = Map<String, dynamic>.from(params[1] as Map);
            }
          },
        );
        addTearDown(h.dispose);

        // Seed snapshots where newer auto-* loses lexicographical -id sort to older manual-*.
        h.server27.state.snapshots
          ..clear()
          ..addAll([
            {
              'id': 'tank/photos@manual-2026-01-01',
              'dataset': 'tank/photos',
              'snapshot_name': 'manual-2026-01-01',
              'properties': {
                'creation': {'rawvalue': '1767225600'}, // 2026-01-01
                'createtxg': {'rawvalue': '100'},
                'used': {'parsed': 1024},
                'referenced': {'parsed': 4096},
              },
            },
            {
              'id': 'tank/photos@manual-2026-01-02',
              'dataset': 'tank/photos',
              'snapshot_name': 'manual-2026-01-02',
              'properties': {
                'creation': {'parsed': '2026-01-02T00:00:00Z'},
                'createtxg': {'parsed': 150},
                'used': {'parsed': 2048},
                'referenced': {'parsed': 4096},
              },
            },
            {
              'id': 'tank/photos@auto-2026-12-30_10-00',
              'dataset': 'tank/photos',
              'snapshot_name': 'auto-2026-12-30_10-00',
              'properties': {
                'creation': {
                  'parsed': {r'$date': 1798624800000},
                },
                'createtxg': {'parsed': 500},
                'used': {'parsed': 512},
                'referenced': {'parsed': 4096},
              },
            },
          ]);

        // SNAP-01 server fidelity check: omitting extra.properties omits creation on 27.0!
        final rawWithoutExtra =
            await h.rpc.call('pool.snapshot.query', [
              [
                ['dataset', '=', 'tank/photos'],
              ],
              const <String, dynamic>{},
            ]) as List;
        final propsWithoutExtra =
            (rawWithoutExtra.first as Map)['properties'] as Map;
        expect(propsWithoutExtra.containsKey('creation'), isFalse);

        // Repository query sends extra.properties and no -id order_by.
        final repo = SnapshotTimeMachineRepository(
          sessionRepository: h.sessionRepo,
        );
        final fetched = await repo.fetchSnapshots(
          dataset: 'tank/photos',
          limit: 2,
        );

        expect(capturedQueryOpts, isNotNull);
        expect(capturedQueryOpts!.containsKey('order_by'), isFalse);
        final extraProps =
            ((capturedQueryOpts!['extra'] as Map)['properties'] as List)
                .cast<String>();
        expect(
          extraProps,
          containsAll(['creation', 'used', 'referenced', 'createtxg']),
        );

        // Newest auto-* snapshot must appear first and never be truncated by manual-*.
        expect(fetched.length, 2);
        expect(fetched.first.snapshotName, 'auto-2026-12-30_10-00');
        expect(fetched.first.createdAt, isNotNull);
        expect(fetched.first.createTxg, 500);
        expect(fetched[1].snapshotName, 'manual-2026-01-02');

        // Tie-breaker check: equal createdAt sorts by createTxg DESC then id DESC.
        final ts = DateTime.utc(2026, 6, 1, 12, 0);
        const uc = SnapshotTimeMachineUseCase();
        final sorted = uc.sortSnapshotsDescending([
          SnapshotDto(id: 'a@1', dataset: 'a', snapshotName: '1', createdAt: ts, createTxg: 10),
          SnapshotDto(id: 'a@2', dataset: 'a', snapshotName: '2', createdAt: ts, createTxg: 25),
        ]);
        expect(sorted.first.snapshotName, '2');
      },
    );

    testWidgets('TimeMachineDialog shows ASCII hint and inline non-ASCII notice for Chinese input', (tester) async {
      final h = await _TrackBHarness.createForWidgetTest(
        tester,
        startOnV27: true,
      );

      final space = h.dashVm.snapshot!.datasets.first;
      await tester.pumpWidget(h.wrap(TimeMachineDialog(space: space)));
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('tm_label_input')).evaluate().isNotEmpty,
      );

      final field = tester.widget<TextField>(find.byKey(const Key('tm_label_input')));
      expect(field.decoration?.hintText, 'Optional English note (e.g. before-cleanup)');
      expect(find.byKey(const Key('tm_label_non_ascii_notice')), findsNothing);

      await tester.enterText(find.byKey(const Key('tm_label_input')), 'before-cleanup');
      await tester.pump();
      expect(find.byKey(const Key('tm_label_non_ascii_notice')), findsNothing);

      await tester.enterText(find.byKey(const Key('tm_label_input')), '整理前备份');
      await tester.pump();
      expect(find.byKey(const Key('tm_label_non_ascii_notice')), findsOneWidget);
    });
  });

  group('Track B — Runtime Ergonomics (FileBrowser, Linux SMB, Compose, MobileShell, 2FA, Network, ConfigVault)', () {
    testWidgets('SpaceFileBrowserSheet unfocuses after New Folder sub-dialog closes', (tester) async {
      final h = await _TrackBHarness.createForWidgetTest(
        tester,
        startOnV27: true,
      );

      final writableSpace = h.dashVm.snapshot!.datasets
          .firstWhere((d) => !d.guardrail.isReadOnly);

      await tester.pumpWidget(
        h.wrap(SpaceFileBrowserSheet(space: writableSpace)),
      );
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('file_browser_mkdir_btn')).evaluate().isNotEmpty,
      );

      // Focus filter field first, then open and cancel New Folder dialog.
      await tester.tap(find.byKey(const Key('file_browser_filter_input')));
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, isNotNull);

      await tester.tap(find.byKey(const Key('file_browser_mkdir_btn')));
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('mkdir_name_input')).evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Cancel'));
      await _pumpBrief(tester);

      // Primary focus must not remain stuck on any editable text input.
      final focusedContext = FocusManager.instance.primaryFocus?.context;
      final focusedOnEditable = focusedContext != null &&
          focusedContext.findAncestorWidgetOfExactType<EditableText>() != null;
      expect(focusedOnEditable, isFalse);
    });

    test('OsBridgeService Linux SMB mount enforces timeout and stderr checks', () async {
      final hangingBridge = OsBridgeService(
        linuxMountTimeout: const Duration(milliseconds: 40),
        processRunner: (_, _) => Future<ProcessResult>.delayed(
          const Duration(seconds: 2),
          () => ProcessResult(1, 0, '', ''),
        ),
      );
      expect(await hangingBridge.runLinuxSmbOpen('smb://10.0.0.5/photos'), isFalse);

      final stderrFailBridge = OsBridgeService(
        linuxMountTimeout: const Duration(seconds: 1),
        processRunner: (_, _) async => ProcessResult(
          1,
          0,
          '',
          'gio: smb://10.0.0.5/photos: Operation not supported',
        ),
      );
      expect(await stderrFailBridge.runLinuxSmbOpen('smb://10.0.0.5/photos'), isFalse);

      final okBridge = OsBridgeService(
        linuxMountTimeout: const Duration(seconds: 1),
        processRunner: (exe, _) async =>
            ProcessResult(1, exe == 'gio' ? 0 : 1, '', ''),
      );
      expect(await okBridge.runLinuxSmbOpen('smb://10.0.0.5/photos'), isTrue);
    });

    testWidgets('DesktopSpacesPage automatically opens FamilyConnectionCardDialog when SMB mount fails', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final h = await _TrackBHarness.createForWidgetTest(
        tester,
        startOnV27: false,
        osBridge: const _FailingSmbOsBridge(),
      );

      await tester.pumpWidget(h.wrap(const DesktopSpacesPage()));
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('desktop_mount_smb_btn')).evaluate().isNotEmpty,
      );

      await tester.tap(find.byKey(const Key('desktop_mount_smb_btn')));
      await _pumpUntil(
        tester,
        () => find.byType(FamilyConnectionCardDialog).evaluate().isNotEmpty,
      );

      expect(find.byType(FamilyConnectionCardDialog), findsOneWidget);
    });

    testWidgets('ComposeImportAndAdaptSheet auto-updates app name on new YAML unless user customized it', (tester) async {
      final h = await _TrackBHarness.createForWidgetTest(
        tester,
        startOnV27: false,
      );

      await tester.pumpWidget(h.wrap(const ComposeImportAndAdaptSheet()));
      await _pumpBrief(tester);

      const yamlA = 'services:\n  redis:\n    image: redis:7\n';
      const yamlB = 'services:\n  nginx:\n    image: nginx:alpine\n';
      const yamlC = 'services:\n  caddy:\n    image: caddy:2\n';

      await tester.enterText(find.byKey(const Key('compose_yaml_input')), yamlA);
      await tester.tap(find.byKey(const Key('compose_analyze_btn')));
      await _pumpBrief(tester);
      expect(
        tester.widget<TextField>(find.byKey(const Key('compose_app_name_input'))).controller?.text,
        'redis',
      );

      // Re-parse with a brand new YAML -> auto-updates app name to nginx.
      await tester.enterText(find.byKey(const Key('compose_yaml_input')), yamlB);
      await tester.tap(find.byKey(const Key('compose_analyze_btn')));
      await _pumpBrief(tester);
      expect(
        tester.widget<TextField>(find.byKey(const Key('compose_app_name_input'))).controller?.text,
        'nginx',
      );

      // Customize app name manually -> subsequent YAML paste preserves it.
      await tester.enterText(
        find.byKey(const Key('compose_app_name_input')),
        'my-custom-app',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('compose_yaml_input')), yamlC);
      await tester.tap(find.byKey(const Key('compose_analyze_btn')));
      await _pumpBrief(tester);
      expect(
        tester.widget<TextField>(find.byKey(const Key('compose_app_name_input'))).controller?.text,
        'my-custom-app',
      );
    });

    testWidgets('MobileShell PopScope returns to Overview tab on Android back from non-Overview tabs', (tester) async {
      final h = await _TrackBHarness.createForWidgetTest(
        tester,
        startOnV27: false,
      );

      final router = GoRouter(
        initialLocation: '/shares',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => MobileShell(navigationShell: shell),
            branches: [
              StatefulShellBranch(routes: [
                GoRoute(path: '/home', builder: (_, _) => const Text('HOME_TAB')),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/storage', builder: (_, _) => const Text('STORAGE_TAB')),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/shares', builder: (_, _) => const Text('SHARES_TAB')),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/apps', builder: (_, _) => const Text('APPS_TAB')),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/ops', builder: (_, _) => const Text('OPS_TAB')),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/settings', builder: (_, _) => const Text('SETTINGS_TAB')),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/virt', builder: (_, _) => const Text('VIRT_TAB')),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/device', builder: (_, _) => const Text('DEVICE_TAB')),
              ]),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ConnectionViewModel>.value(value: h.connVm),
            ChangeNotifierProvider<DashboardViewModel>.value(value: h.dashVm),
            ChangeNotifierProvider<AppPreferencesViewModel>.value(value: h.prefsVm),
          ],
          child: MaterialApp.router(
            theme: PoolDeckTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await _pumpBrief(tester);
      expect(find.text('SHARES_TAB'), findsOneWidget);

      final popScopeBefore = tester.widget<PopScope<dynamic>>(
        find.byKey(const Key('mobile_shell_pop_scope')),
      );
      expect(popScopeBefore.canPop, isFalse);

      // Simulate Android back press via PopScope / system pop route.
      await tester.binding.handlePopRoute();
      await _pumpBrief(tester);

      expect(find.text('HOME_TAB'), findsOneWidget);
      final popScopeAfter = tester.widget<PopScope<dynamic>>(
        find.byKey(const Key('mobile_shell_pop_scope')),
      );
      expect(popScopeAfter.canPop, isTrue);
    });

    testWidgets(
      'Security2faOpsView renders Step 2 placeholder, NetworkOpsView maps Unknown Other, and ConfigVaultPage adds bottom safe padding',
      (tester) async {
        final h = await _TrackBHarness.createForWidgetTest(
          tester,
          startOnV27: false,
        );

        // 1. 2FA Step 2 muted placeholder before generating personal secret.
        await tester.pumpWidget(h.wrap(const Security2faOpsView()));
        await _pumpUntil(tester, () => h.opsVm.securityLoaded);
        expect(find.byKey(const Key('twofa_step2_placeholder')), findsOneWidget);
        expect(
          find.text('Step 2: Scan QR Code & Verify 6-Digit Code'),
          findsOneWidget,
        );

        // 2. NetworkOpsView maps raw "Unknown Other" active media to localized Unknown.
        h.server25.state.stagedInterfaces.add({
          'id': 'enp9s0',
          'name': 'enp9s0',
          'type': 'PHYSICAL',
          'description': 'VirtIO NIC',
          'ipv4_dhcp': true,
          'ipv6_auto': false,
          'mtu': 1500,
          'aliases': <Map<String, dynamic>>[],
          'state': {
            'link_state': 'LINK_STATE_UP',
            'active_media_subtype': 'Unknown Other',
            'aliases': <Map<String, dynamic>>[],
          },
        });
        await tester.pumpWidget(h.wrap(const NetworkOpsView()));
        await _pumpUntil(tester, () => h.netAutoVm.networkLoaded);
        expect(find.text('Unknown Other'), findsNothing);
        expect(find.text('Unknown'), findsWidgets);

        // 3. ConfigVaultPage bottom safe padding = MediaQuery.padding.bottom + 24.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(padding: EdgeInsets.only(bottom: 34)),
            child: h.wrap(const ConfigVaultPage()),
          ),
        );
        await _pumpUntil(tester, () => h.dashVm.deepAuditContext != null);
        final listView = tester.widget<ListView>(find.byType(ListView).first);
        expect(listView.padding, const EdgeInsets.fromLTRB(20, 20, 20, 58));
      },
    );
  });
}
