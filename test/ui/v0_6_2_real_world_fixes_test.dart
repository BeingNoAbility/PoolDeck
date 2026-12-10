import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_v25.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/mobile/mobile_secondary_pages.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _NoOpDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream<List<DiscoveredNas>>.empty();
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  Widget wrapApp({
    required DashboardViewModel dashboardVm,
    required AppPreferencesViewModel prefsVm,
    ConnectionViewModel? connVm,
    required Widget child,
    Locale locale = const Locale('zh'),
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashboardVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        if (connVm != null)
          ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: PoolDeckTheme.light(),
        home: Scaffold(body: child),
      ),
    );
  }

  group('v0.6.2 real-world TrueNAS production fixes', () {
    test(
      'Read-Only password session recovers seamlessly after background socket drop & wipes volatile credentials on disconnect',
      () async {
        final server = EmbeddedDemoTrueNasServer(
          validUsername: 'audit_ro',
          validPassword: 'ro-test-password',
          simulateReadOnlyUser: true,
        );
        await server.start();
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = NasRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _NoOpDiscoveryService(),
        );
        addTearDown(() async {
          connVm.dispose();
          await repo.disconnect();
          await rpc.dispose();
          await server.stop();
        });

        final profile = NasServerProfile(
          id: 'nas-ro-live-test',
          name: 'Lab RO NAS',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          defaultReadOnly: true,
          username: 'audit_ro',
        );

        // Even if caller leaves readOnlyMode: false for a server-side READONLY_ADMIN,
        // login MUST succeed cleanly without failing on `api_key.create`!
        final ok = await connVm.connectServer(
          profile: profile,
          username: 'audit_ro',
          password: 'ro-test-password',
          readOnlyMode: false,
        );
        expect(ok, isTrue);
        expect(connVm.isConnected, isTrue);
        expect(connVm.accessMode, SessionAccessMode.serverReadOnly);
        expect(await vault.getApiKey(profile.id), isNull);
        expect(connVm.hasVolatilePasswordSession, isTrue);
        expect(connVm.canAutoReconnect, isTrue);

        // Simulate Android backgrounding + OS killing the TCP socket
        connVm.onAppPaused();
        await server.disconnectAllClients();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(connVm.isConnected, isFalse);

        // Foreground resume MUST immediately reconnect using volatile RAM-only credentials
        await connVm.onAppResumed();
        expect(connVm.isConnected, isTrue);
        expect(connVm.sessionPhase, SessionPhase.connected);
        expect(connVm.accessMode, SessionAccessMode.serverReadOnly);
        expect(await vault.getApiKey(profile.id), isNull);

        // Explicit sign out MUST wipe volatile RAM-only credentials immediately
        await connVm.disconnect();
        expect(connVm.hasVolatilePasswordSession, isFalse);
        expect(connVm.canAutoReconnect, isFalse);
      },
    );

    test(
      'VmSummaryDto computes sockets * cores * threads and parses domainState + pid; ConfigAuditUseCase defaults to snap tasks/services',
      () async {
        final vmRunning = VmSummaryDto.fromJson({
          'id': 1,
          'name': 'RouterVM',
          'vcpus': 1,
          'cores': 3,
          'threads': 2,
          'memory': 4096,
          'autostart': true,
          'status': {
            'state': 'RUNNING',
            'pid': 12345,
            'domain_state': 'RUNNING',
          },
        });
        expect(vmRunning.vcpus, 6);
        expect(vmRunning.isRunning, isTrue);
        expect(vmRunning.pid, 12345);
        expect(vmRunning.domainState, 'RUNNING');
        expect(vmRunning.isStoppedDomainError, isFalse);

        final vmStoppedErr = VmSummaryDto.fromJson({
          'id': 2,
          'name': 'LabWinVM',
          'vcpus': 1,
          'cores': 4,
          'threads': 2,
          'memory': 8192,
          'autostart': false,
          'status': {
            'state': 'ERROR',
            'pid': null,
            'domain_state': 'ERROR',
          },
        });
        expect(vmStoppedErr.vcpus, 8);
        expect(vmStoppedErr.hasError, isTrue);
        expect(vmStoppedErr.pid, isNull);
        expect(vmStoppedErr.domainState, 'ERROR');
        expect(vmStoppedErr.isStoppedDomainError, isTrue);

        // ConfigAuditUseCase.captureSnapshot should use snap.snapshotTasks & snap.services by default
        final server = EmbeddedDemoTrueNasServer();
        await server.start();
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = NasRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        addTearDown(() async {
          await repo.disconnect();
          await rpc.dispose();
          await server.stop();
        });

        await repo.connect(
          profile: NasServerProfile(
            id: 'audit-defaults-test',
            name: 'Audit Test NAS',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
            isDemo: true,
          ),
          apiKey: '1-demo-pooldeck-key',
        );
        final snap = await repo.fetchDashboardSnapshot();
        final audit = const ConfigAuditUseCase().captureSnapshot(snap);
        expect(audit.snapshotTaskSummaries.length, snap.snapshotTasks.length);
        expect(audit.serviceSummaries, isNotEmpty);
      },
    );

    test(
      'disk.temperatures ignores 0.0 / non-sensor readings instead of rendering 0°C',
      () async {
        // Verify TrueNasAdapterV25 temperature filtering directly over loopback
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        server.listen((req) async {
          final ws = await WebSocketTransformer.upgrade(req);
          addTearDown(() => ws.close());
          ws.listen((raw) {
            final msg = jsonDecode(raw as String) as Map<String, dynamic>;
            final id = msg['id'];
            final method = msg['method'] as String?;
            if (method == 'disk.query') {
              ws.add(jsonEncode({
                'jsonrpc': '2.0',
                'id': id,
                'result': [
                  {
                    'identifier': '{uuid}d1',
                    'name': 'sda',
                    'serial': 'SN-SENSOR',
                    'model': 'NVMe Drive',
                    'size': 1000000000000,
                    'type': 'SSD',
                  },
                  {
                    'identifier': '{uuid}d2',
                    'name': 'sdb',
                    'serial': 'SN-NOSENSOR',
                    'model': 'USB Encl Drive',
                    'size': 2000000000000,
                    'type': 'HDD',
                  },
                ],
              }));
            } else if (method == 'disk.details') {
              ws.add(jsonEncode({
                'jsonrpc': '2.0',
                'id': id,
                'result': {'unused': [], 'used': []},
              }));
            } else if (method == 'disk.temperatures') {
              ws.add(jsonEncode({
                'jsonrpc': '2.0',
                'id': id,
                'result': {
                  'sda': 38.4,
                  'sdb': 0.0,
                },
              }));
            }
          });
        });

        final rpc = TrueNasRpcClient();
        addTearDown(rpc.dispose);
        await rpc.connect(
          Uri(
            scheme: 'ws',
            host: '127.0.0.1',
            port: server.port,
            path: '/api/current',
          ),
        );
        final adapter = TrueNasAdapterV25(
          rpcClient: rpc,
          version: TrueNasVersion.minimumSupported,
        );
        final disks = await adapter.fetchDisks();
        final sda = disks.firstWhere((d) => d.name == 'sda');
        final sdb = disks.firstWhere((d) => d.name == 'sdb');
        expect(sda.temperatureCelsius, 38);
        expect(sdb.temperatureCelsius, isNull);
      },
    );

    testWidgets(
      '390x844 MobileOnboardingPage skips cold auto-reconnect for password-only profile and scrolls+focuses password on tap',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        await vault.saveProfile(
          NasServerProfile(
            id: 'srv-ro-nopass',
            name: 'Read-Only Saved NAS',
            lanHost: '10.0.0.77',
            lanPort: 443,
            useTls: true,
            defaultReadOnly: true,
            username: 'audit_ro',
            lastConnectedAt: DateTime.now(),
          ),
        );
        final repo = NasRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final prefsVm = AppPreferencesViewModel(vaultService: vault);
        prefsVm.setAutoReconnectLastServer(true);
        final dashVm = DashboardViewModel(repository: repo);
        final connVm = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _NoOpDiscoveryService(),
        );
        addTearDown(() async {
          connVm.dispose();
          await rpc.dispose();
        });

        await tester.pumpWidget(
          wrapApp(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            connVm: connVm,
            child: const MobileOnboardingPage(),
          ),
        );
        await tester.pumpAndSettle();

        // Cold launch must NOT auto-trigger reconnect notice for a session-only saved profile
        expect(
          find.byKey(const Key('mobile_onboarding_reconnect_notice')),
          findsNothing,
        );
        expect(find.text('10.0.0.77 • 每次输密'), findsOneWidget);

        // Tapping Connect opens ConnectionFormSheet with prefilled notice and focused password field
        await tester.tap(
          find.byKey(const Key('mobile_connect_saved_srv-ro-nopass')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('mobile_onboarding_reconnect_notice')),
          findsOneWidget,
        );
        final passwordField = tester.widget<TextField>(
          find.byKey(const Key('mobile_password_field')),
        );
        expect(passwordField.focusNode?.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Subdirectory SMB shares appear as first-class Shared Spaces on Desktop & Mobile and browse strictly rooted at subfolder path',
      (tester) async {
        final server = EmbeddedDemoTrueNasServer();
        server.addDemoDirectory('/mnt/tank/photos/Trips');
        server.addDemoDirectory('/mnt/tank/photos/Archive/2026');
        server.addDemoFile(
          '/mnt/tank/photos/Trips/itinerary.txt',
          utf8.encode('Trip plan OK'),
        );
        server.addDemoFile(
          '/mnt/tank/photos/Archive/2026/summary.txt',
          utf8.encode('Nested archive OK'),
        );
        server.addDemoSmbShare({
          'id': 31,
          'name': 'TripPhotos',
          'path': '/mnt/tank/photos/Trips',
          'comment': 'Subfolder share for trips',
          'enabled': true,
          'purpose': 'DEFAULT_SHARE',
        });
        server.addDemoSmbShare({
          'id': 32,
          'name': 'Archive2026',
          'path': '/mnt/tank/photos/Archive/2026',
          'comment': 'Two-level nested share',
          'enabled': true,
          'purpose': 'DEFAULT_SHARE',
        });

        await tester.runAsync(() async {
          await server.start();
        });
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = NasRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final prefsVm = AppPreferencesViewModel(vaultService: vault);
        final dashVm = DashboardViewModel(repository: repo);
        addTearDown(() async {
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        await tester.runAsync(() async {
          await repo.connect(
            profile: NasServerProfile(
              id: 'subdir-share-test',
              name: 'Subdir Test NAS',
              lanHost: '127.0.0.1',
              lanPort: server.port,
              useTls: false,
              isDemo: true,
            ),
            apiKey: '1-demo-pooldeck-key',
          );
          await dashVm.refresh();
        });

        final snap = dashVm.snapshot!;
        final sharedNames =
            snap.sharedSpaceItems.map((i) => i.displayName).toList();
        expect(
          sharedNames,
          containsAll(['FamilyPhotos', 'TripPhotos', 'Archive2026', 'CorpAD']),
        );
        final tripItem = snap.sharedSpaceItems
            .firstWhere((i) => i.displayName == 'TripPhotos');
        expect(tripItem.isSubdirectoryShare, isTrue);
        expect(tripItem.browsePath, '/mnt/tank/photos/Trips');

        // 1. Desktop Spaces (1280x800)
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          wrapApp(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const DesktopSpacesPage(),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('desktop_subdir_space_tile_TripPhotos')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('desktop_subdir_space_tile_Archive2026')),
          findsOneWidget,
        );

        // Select subdirectory share -> hides Delete Space, shows subdir info card, browses subfolder
        await tester.tap(
          find.byKey(const Key('desktop_subdir_space_tile_TripPhotos')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('desktop_subdir_share_info_card')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('desktop_delete_space_btn')), findsNothing);

        await tester.tap(find.byKey(const Key('space_browse_files_btn')));
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          if (find
              .byKey(const Key('file_browser_entry_itinerary.txt'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('file_browser_entry_itinerary.txt')),
          findsOneWidget,
        );
        // Must NOT allow going above the subfolder root
        expect(find.byKey(const Key('file_browser_up_btn')), findsNothing);
        expect(tester.takeException(), isNull);

        // Close file browser sheet before mounting Mobile view
        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();

        // 2. Mobile Spaces (390x844)
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpWidget(
          wrapApp(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const MobileSpacesPage(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('mobile_subdir_space_card_TripPhotos')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(const Key('mobile_subdir_space_card_TripPhotos')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'OpsProtectionSummaryStrip names error VM and opens transparent VmOverviewSheet with diagnostic hint',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final vault = InMemorySecureVaultService();
        final rpc = TrueNasRpcClient();
        final repo = NasRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final prefsVm = AppPreferencesViewModel(vaultService: vault);
        final dashVm = DashboardViewModel(repository: repo);
        addTearDown(rpc.dispose);

        final snap = DashboardSnapshot(
          serverProfile: const NasServerProfile(
            id: 'vm-ui-test',
            name: 'VM Test NAS',
            lanHost: '10.0.0.10',
          ),
          endpoint: ResolvedEndpoint(
            wsUri: Uri.parse('wss://10.0.0.10:443/api/current'),
            nativeWebUiUri: Uri.parse('https://10.0.0.10:443'),
            displayHost: '10.0.0.10',
            type: ActiveEndpointType.lan,
          ),
          systemInfo: const SystemInfoDto(
            hostname: 'lab-nas',
            version: 'TrueNAS-25.10.8',
            uptimeSeconds: 3600,
            physMemBytes: 32 * 1024 * 1024 * 1024,
            cpuModel: 'Test CPU',
            cores: 8,
            loadAvg: [0.2, 0.2, 0.2],
          ),
          adapterName: 'v25',
          pools: const [],
          disks: const [],
          datasets: const [],
          alerts: const [],
          vms: const [
            VmSummaryDto(
              id: 1,
              name: 'RouterVM',
              status: 'RUNNING',
              vcpus: 4,
              memoryMiB: 2048,
              autostart: true,
              domainState: 'RUNNING',
              pid: 4321,
            ),
            VmSummaryDto(
              id: 2,
              name: 'DevBox',
              status: 'ERROR',
              vcpus: 6,
              memoryMiB: 8192,
              autostart: false,
              domainState: 'ERROR',
              pid: null,
            ),
          ],
          fetchedAt: DateTime.now(),
        );

        await tester.pumpWidget(
          wrapApp(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: OpsProtectionSummaryStrip(
                snapshot: snap,
                onOpenNativeWebUi: ([_]) async => true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('虚拟机状态异常：DevBox'), findsOneWidget);

        await tester.tap(find.byKey(const Key('ops_vm_error_chip')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('vm_overview_sheet')), findsOneWidget);
        expect(find.byKey(const Key('vm_overview_error_hint')), findsOneWidget);
        expect(find.byKey(const Key('vm_overview_item_RouterVM')), findsOneWidget);
        expect(find.byKey(const Key('vm_overview_item_DevBox')), findsOneWidget);
        expect(find.textContaining('6 vCPU'), findsOneWidget);
        expect(find.textContaining('PID 4321'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
