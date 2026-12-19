import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/accounts/users_and_groups_view.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';
import 'package:pooldeck/ui/apps/installed_app_card.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/connection/server_switcher_menu.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/global_shell_banners.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_write_scope.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
import 'package:pooldeck/ui/ops/automation_and_boot_view.dart';
import 'package:pooldeck/ui/ops/dataset_edit_and_unlock_sheet.dart';
import 'package:pooldeck/ui/ops/network_ops_view.dart';
import 'package:pooldeck/ui/ops/notifications_ops_view.dart';
import 'package:pooldeck/ui/ops/pool_maintenance_sheet.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/ops/security_2fa_ops_view.dart';
import 'package:pooldeck/ui/ops/service_config_sheets.dart';
import 'package:pooldeck/ui/ops/services_ops_view.dart';
import 'package:pooldeck/ui/ops/system_general_and_keys_view.dart';
import 'package:pooldeck/ui/ops/system_update_status_sheet.dart';
import 'package:pooldeck/ui/ops/tls_certificates_and_acme_card.dart';
import 'package:pooldeck/ui/protection/data_protection_hub_view.dart';
import 'package:pooldeck/ui/protection/protection_rsync_and_wizard_editors.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/sharing/nfs_and_block_shares_view.dart';
import 'package:pooldeck/ui/sharing/webshare_card.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/storage/smart_self_tests_card.dart';
import 'package:pooldeck/ui/storage/storage_datasets_and_zvols_view.dart';
import 'package:pooldeck/ui/storage/time_machine_and_replace_wizards.dart';
import 'package:pooldeck/ui/storage/unused_bays_and_skeleton_widgets.dart';
import 'package:pooldeck/ui/virtualization/lxc_containers_section.dart';
import 'package:pooldeck/ui/virtualization/virtual_machines_view.dart';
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

  group('Adversarial Permission & Update Closure Regressions', () {
    testWidgets(
        '1. Full PoolDeckApp TrueNAS 27.0 clientReadOnly unlock automatically clears stale isRbacFiltered and re-inspects FULL_ADMIN core.get_methods',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final strict27 = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
      );
      await tester.runAsync(strict27.server.start);
      addTearDown(strict27.server.stop);

      final vault = InMemorySecureVaultService();
      final profile = NasServerProfile(
        id: 'app-v27-unlock-reinspect',
        name: 'TrueNAS 27 Unlock NAS',
        lanHost: '127.0.0.1',
        lanPort: strict27.server.port,
        useTls: false,
        username: 'truenas_admin',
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

      final ctx = tester.element(find.byType(Scaffold).first);
      final connVm = ctx.read<ConnectionViewModel>();
      final compatVm = ctx.read<ApiCompatibilityViewModel>();

      // Connect initially in clientReadOnly on TrueNAS 27.0.0 -> triggers
      // server-side privilege.become_readonly and RBAC-filtered core.get_methods.
      await tester.runAsync(
        () => connVm.connectServer(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: true,
        ),
      );
      await _pumpAppReady(tester, ticks: 25);

      expect(connVm.accessMode, SessionAccessMode.clientReadOnly);
      expect(connVm.isServerDowngradedReadOnly, isTrue);
      expect(compatVm.isInspected, isTrue);
      expect(compatVm.summary.isRbacFiltered, isTrue);
      expect(compatVm.summary.rbacRestrictedCount, greaterThan(0));

      // Unlock Full Management via ReadOnlyModePill inside full PoolDeckApp:
      // PoolDeckApp._onConnectionChanged + ApiCompatibilityViewModel must
      // AUTOMATICALLY clear stale RBAC cache & re-inspect FULL_ADMIN methods!
      final pill = find.byKey(const Key('readonly_status_pill'));
      expect(pill, findsOneWidget);
      await tester.tap(pill);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
      await _pumpAppReady(tester, ticks: 25);

      expect(connVm.accessMode, SessionAccessMode.fullAdmin);
      expect(connVm.isServerDowngradedReadOnly, isFalse);
      expect(compatVm.isInspected, isTrue);
      expect(compatVm.summary.isRbacFiltered, isFalse);
      expect(compatVm.summary.rbacRestrictedCount, 0);
      expect(compatVm.summary.isMethodRbacRestricted('pool.create'), isFalse);

      await _teardownPoolDeckApp(tester);
    });

    testWidgets(
        '2. Compact 360x640 mobile SystemUpdateStatusSheet renders long version strings & multi-screen release notes with 0 RenderFlex overflows in ZH and EN',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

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
                    'pw_name': 'readonly_auditor',
                    'pw_gecos': 'Read Only Auditor',
                    'privilege': {
                      'roles': {'\$set': ['READONLY_ADMIN']},
                    },
                  },
                }));
              case 'system.version':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': 'TrueNAS-SCALE-25.10.7-RELEASE',
                }));
              case 'system.info':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'hostname': 'compact-nas-host.local',
                    'version': 'TrueNAS-SCALE-25.10.7-RELEASE',
                    'uptime_seconds': 86400,
                    'physmem': 17179869184,
                    'cores': 4,
                  },
                }));
              case 'update.available_versions':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'version': {
                        'version': 'TrueNAS-SCALE-25.10.8-MASTER-20260401-RELEASE',
                        'release_notes': List.generate(
                          18,
                          (i) =>
                              '- Security & stability fix #$i for ZFS replication, SMB multichannel, and TrueNAS SCALE WebSocket API.',
                        ).join('\n'),
                      },
                    },
                  ],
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
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      await tester.runAsync(
        () => repo.connect(
          profile: NasServerProfile(
            id: 'compact-update-ro',
            name: 'Compact Update RO',
            lanHost: '127.0.0.1',
            lanPort: wsServer.port,
            useTls: false,
          ),
          apiKey: '1-ro-key',
        ),
      );
      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        enableDemoPeriodicTimers: false,
      );
      addTearDown(dashVm.dispose);
      await tester.runAsync(() => dashVm.refresh(forceUpdateCheck: true));
      await tester.runAsync(() => dashVm.checkOfficialUpdate(forceRefresh: true));

      for (final locale in const [Locale('zh'), Locale('en')]) {
        await tester.pumpWidget(
          _wrapTestScaffold(
            locale: locale,
            providers: [
              ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
            ],
            child: const SystemUpdateStatusSheet(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('system_update_status_sheet')), findsOneWidget);
        expect(find.byKey(const Key('system_update_release_notes_box')), findsOneWidget);
        expect(find.byKey(const Key('system_update_recheck_btn')), findsOneWidget);
        expect(find.byKey(const Key('system_update_open_webui_btn')), findsOneWidget);
        expect(find.byKey(const Key('system_update_close_btn')), findsOneWidget);
        expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      }

      await tester.runAsync(repo.disconnect);
    });

    testWidgets(
        '3. Delegated SHARING_ADMIN locks all 6 non-scaffold sheets, PoolMaintenanceSheet, RecommendedCarePackSheet, ThreeTwoOneBackupWizardSheet, CreateSpaceWizardDialog inline Add Member, DrivePowerAndLabelEditorCard, ServicesOpsView, and ConfigVaultPage',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final openSockets = <WebSocket>[];
      var serviceUpdateCalls = 0;
      final wsServer = (await tester.runAsync(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((req) async {
          final ws = await WebSocketTransformer.upgrade(req);
          openSockets.add(ws);
          ws.listen((raw) {
            final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
            final id = msg['id'];
            final method = msg['method'];
            if (method == 'service.update') serviceUpdateCalls++;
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
              case 'system.info':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'hostname': 'sharing-nas',
                    'version': 'TrueNAS-27.0.0',
                    'uptime_seconds': 3600,
                    'physmem': 17179869184,
                    'cores': 4,
                  },
                }));
              case 'pool.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'tank',
                      'status': 'ONLINE',
                      'healthy': true,
                      'autotrim': {'rawvalue': 'off'},
                      'topology': {'data': []},
                    },
                  ],
                }));
              case 'pool.dataset.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 'tank/photos',
                      'name': 'tank/photos',
                      'pool': 'tank',
                      'type': 'FILESYSTEM',
                      'mountpoint': '/mnt/tank/photos',
                      'used': {'parsed': 1024},
                      'available': {'parsed': 1024 * 1024 * 1024},
                    },
                  ],
                }));
              case 'service.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'service': 'ssh',
                      'enable': false,
                      'state': 'RUNNING',
                    },
                  ],
                }));
              case 'system.general.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'timezone': 'UTC', 'ui_httpsredirect': false},
                }));
              case 'smb.config':
              case 'nfs.config':
              case 'ftp.config':
              case 'ssh.config':
              case 'ups.config':
              case 'mail.config':
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': {}}));
              case 'pool.is_upgraded':
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': false}));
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
      await tester.runAsync(
        () => repo.connect(
          profile: NasServerProfile(
            id: 'sharing-crawl-nas',
            name: 'Sharing Crawl NAS',
            lanHost: '127.0.0.1',
            lanPort: wsServer.port,
            useTls: false,
          ),
          apiKey: '1-sharing-key',
        ),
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

      final opsVm = SystemOpsViewModel(
        repository: SystemOpsRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(opsVm.dispose);
      await tester.runAsync(() => opsVm.loadServices());

      final sharingVm = SharingAndPoolViewModel(
        repository:
            SharingAndPoolRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(sharingVm.dispose);

      final netAutoVm = NetworkAndAutomationViewModel(
        repository: NetworkAndAutomationRepository(
          rpcClient: rpc,
          sessionRepository: repo,
        ),
        dashboardViewModel: dashVm,
      );
      addTearDown(netAutoVm.dispose);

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
          'pool.dataset.create': {'roles': ['DATASET_WRITE'], 'accepts': []},
          'sharing.smb.create': {'roles': ['SHARING_SMB_WRITE'], 'accepts': []},
          'sharing.smb.update': {'roles': ['SHARING_SMB_WRITE'], 'accepts': []},
          'filesystem.setacl': {'roles': ['FILESYSTEM_FULL_CONTROL'], 'accepts': []},
        },
        callerIsFullAdmin: false,
      );

      final providers = <SingleChildWidget>[
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        ChangeNotifierProvider<SystemOpsViewModel>.value(value: opsVm),
        ChangeNotifierProvider<SharingAndPoolViewModel>.value(value: sharingVm),
        ChangeNotifierProvider<NetworkAndAutomationViewModel>.value(
          value: netAutoVm,
        ),
        ChangeNotifierProvider<ApiCompatibilityViewModel>.value(value: compatVm),
      ];

      // A. DatasetEditAndUnlockSheet (locked + unlocked) locks under SHARING_ADMIN
      const lockedDs = DatasetDto(
        id: 'tank/vault',
        name: 'tank/vault',
        pool: 'tank',
        mountpoint: '/mnt/tank/vault',
        comments: '',
        usedBytes: 1024,
        availableBytes: 102400,
        aclType: 'POSIX',
        aclMode: 'PASSTHROUGH',
        isEncrypted: true,
        locked: true,
        encryptionRoot: 'tank/vault',
      );
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const DatasetEditAndUnlockSheet(
            dataset: lockedDs,
            initialFocusUnlock: true,
          ),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('dataset_unlock_submit_btn'))).onPressed,
        isNull,
      );

      const unlockedDs = DatasetDto(
        id: 'tank/photos',
        name: 'tank/photos',
        pool: 'tank',
        mountpoint: '/mnt/tank/photos',
        comments: '',
        usedBytes: 1024,
        availableBytes: 102400,
        aclType: 'POSIX',
        aclMode: 'PASSTHROUGH',
        isEncrypted: true,
        locked: false,
        encryptionRoot: 'tank/photos',
      );
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const DatasetEditAndUnlockSheet(dataset: unlockedDs),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('dataset_lock_submit_btn'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('dataset_edit_save_btn'))).onPressed,
        isNull,
      );

      // B. All 5 service global config sheets lock under SHARING_ADMIN
      for (final entry in const <({Widget sheet, Key saveKey})>[
        (sheet: SshConfigSheet(), saveKey: Key('ssh_config_save_btn')),
        (sheet: UpsConfigSheet(), saveKey: Key('ups_config_save_btn')),
        (sheet: SmbGlobalConfigSheet(), saveKey: Key('smb_config_save_btn')),
        (sheet: NfsGlobalConfigSheet(), saveKey: Key('nfs_config_save_btn')),
        (sheet: FtpGlobalConfigSheet(), saveKey: Key('ftp_config_save_btn')),
      ]) {
        await tester.pumpWidget(
          _wrapTestScaffold(providers: providers, child: entry.sheet),
        );
        await _pumpAppReady(tester, ticks: 6);
        expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
        expect(
          tester.widget<FilledButton>(find.byKey(entry.saveKey)).onPressed,
          isNull,
        );
      }

      // C. PoolMaintenanceSheet + PoolLifecycleSectionCard lock under SHARING_ADMIN
      final poolSummary = dashVm.snapshot!.pools.first;
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: PoolMaintenanceSheet(
            pool: poolSummary,
            allDisks: const [],
          ),
        ),
      );
      await _pumpAppReady(tester, ticks: 8);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('pool_maint_scrub_save_btn'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<SwitchListTile>(find.byKey(const Key('pool_maint_autotrim_switch'))).onChanged,
        isNull,
      );
      await tester.tap(find.byKey(const Key('pool_maint_lifecycle_card')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('pool_lifecycle_expand_btn'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('pool_lifecycle_attach_btn'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('pool_lifecycle_export_btn'))).onPressed,
        isNull,
      );

      // D. RecommendedCarePackSheet locks under SHARING_ADMIN
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const RecommendedCarePackSheet(),
        ),
      );
      await _pumpAppReady(tester, ticks: 8);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('care_pack_apply_btn'))).onPressed,
        isNull,
      );

      // E. ThreeTwoOneBackupWizardSheet locks under SHARING_ADMIN
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const ThreeTwoOneBackupWizardSheet(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('wizard_321_continue_btn'))).onPressed,
        isNull,
      );

      // F. CreateSpaceWizardDialog allows space creation (dataset+smb granted)
      //    but disables inline Add Member (user.create denied!)
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const CreateSpaceWizardDialog(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('space_wizard_quick_add_family_btn')),
            )
            .onPressed,
        isNull,
      );

      // G. DrivePowerAndLabelEditorCard locks under SHARING_ADMIN
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const SingleChildScrollView(
            child: DrivePowerAndLabelEditorCard(
              deviceName: 'sda',
              disk: DiskDto(
                name: 'sda',
                serial: 'SER-001',
                model: 'TestDisk',
                sizeBytes: 4000000000000,
                type: 'HDD',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('drive_power_edit_header_sda')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('drive_power_save_btn_sda')), findsNothing);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);

      // H. ServicesOpsView disables autostart/stop/restart under SHARING_ADMIN
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const ServicesOpsView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      await tester.tap(find.byKey(const Key('service_row_ssh')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byKey(const Key('service_autostart_ssh'))).onChanged,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('service_stop_ssh'))).onPressed,
        isNull,
      );
      expect(serviceUpdateCalls, 0);

      // I. ConfigVaultPage disables download & restore under SHARING_ADMIN
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const ConfigVaultPage(),
        ),
      );
      await _pumpAppReady(tester, ticks: 8);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('config_download_backup_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('config_restore_from_file_btn')))
            .onPressed,
        isNull,
      );
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);

      await tester.runAsync(repo.disconnect);
    });

    testWidgets(
        '4. PoolDeckActionRunner.runStateful and runSystemPowerFlow beforeExecute biometric gate enforce RO block, biometric failure rejection, and dynamic stateful plan execution',
        (tester) async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      await vault.setBiometricLockEnabled(true);
      vault.biometricAuthResult = false;

      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      await tester.runAsync(
        () => repo.connect(
          profile: NasServerProfile(
            id: 'stateful-runner-test',
            name: 'Stateful Runner NAS',
            lanHost: '127.0.0.1',
            lanPort: strict.server.port,
            useTls: false,
          ),
          apiKey: '1-demo-pooldeck-key',
        ),
      );
      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        enableDemoPeriodicTimers: false,
      );
      addTearDown(dashVm.dispose);
      await tester.runAsync(() => dashVm.refresh());

      final hostname = dashVm.snapshot!.systemInfo.hostname;
      bool? capturedDeleteZvols;
      var statefulExecutions = 0;

      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
          ],
          child: Column(
            children: [
              Builder(
                builder: (ctx) => FilledButton(
                  key: const Key('trigger_power_reboot_btn'),
                  onPressed: () => runSystemPowerFlow(
                    ctx,
                    dashVm,
                    isShutdown: false,
                    showTech: false,
                  ),
                  child: const Text('Reboot'),
                ),
              ),
              Builder(
                builder: (ctx) => FilledButton(
                  key: const Key('trigger_stateful_delete_btn'),
                  onPressed: () async {
                    var deleteZvols = false;
                    await PoolDeckActionRunner.of(ctx).runStateful<bool>(
                      ctx,
                      initiallyExpanded: true,
                      confirmationTextTarget: 'vm-alpha',
                      planBuilder: (_, _) => ExecutionPlan(
                        titleMessage: const LocalizedMessage.literal('Delete VM'),
                        summaryMessage: LocalizedMessage.literal(
                          deleteZvols ? 'Delete VM + ZVOLS' : 'Delete VM only',
                        ),
                        steps: [
                          ExecutionStep(
                            plainTitleMessage:
                                const LocalizedMessage.literal('Delete VM'),
                            rpcMethod: 'vm.delete',
                            rpcParamsPreview: [
                              1,
                              {'zvols': deleteZvols},
                            ],
                            isDestructive: true,
                          ),
                        ],
                      ),
                      extraOptionsBuilder: (_, setDialogState) => CheckboxListTile(
                        key: const Key('test_stateful_zvol_checkbox'),
                        value: deleteZvols,
                        onChanged: (v) =>
                            setDialogState(() => deleteZvols = v ?? false),
                        title: const Text('Destroy ZVOLs'),
                      ),
                      action: () async {
                        statefulExecutions++;
                        capturedDeleteZvols = deleteZvols;
                        return true;
                      },
                    );
                  },
                  child: const Text('Delete Stateful'),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // A. runSystemPowerFlow with biometric FAIL -> Dry-Run confirms, beforeExecute rejects -> 0 system.reboot RPCs!
      await tester.tap(find.byKey(const Key('trigger_power_reboot_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('dry_run_confirm_target_input')),
        hostname,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
      await _pumpAppReady(tester, ticks: 6);
      expect(vault.biometricAuthCalls, 1);
      expect(strict.validator.validatedMethodCounts['system.reboot'] ?? 0, 0);

      // B. runSystemPowerFlow with biometric PASS -> executes system.reboot!
      vault.biometricAuthResult = true;
      await tester.tap(find.byKey(const Key('trigger_power_reboot_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('dry_run_confirm_target_input')),
        hostname,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
      await _pumpAppReady(tester, ticks: 6);
      expect(vault.biometricAuthCalls, 2);
      expect(strict.validator.validatedMethodCounts['system.reboot'], 1);

      // C. runStateful dynamically updates plan summary & RPC params on checkbox toggle
      await tester.tap(find.byKey(const Key('trigger_stateful_delete_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Delete VM only'), findsOneWidget);
      await tester.tap(find.byKey(const Key('test_stateful_zvol_checkbox')));
      await tester.pumpAndSettle();
      expect(find.text('Delete VM + ZVOLS'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('dry_run_confirm_target_input')),
        'vm-alpha',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
      await tester.pumpAndSettle();
      expect(statefulExecutions, 1);
      expect(capturedDeleteZvols, isTrue);

      // D. In clientReadOnly, BOTH runSystemPowerFlow and runStateful block BEFORE Dry-Run opens!
      repo.setClientReadOnly(true);
      dashVm.notifySessionChanged();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('trigger_stateful_delete_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dry_run_confirm_btn')), findsNothing);
      expect(statefulExecutions, 1);

      await tester.tap(find.byKey(const Key('trigger_power_reboot_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dry_run_confirm_btn')), findsNothing);
      expect(vault.biometricAuthCalls, 2);

      await tester.runAsync(repo.disconnect);
    });

    testWidgets(
        '5. Delegated SHARING_ADMIN displays serverRbacDenied banner & disables inline forms/buttons BEFORE click on unauthorized Pro-mode views while keeping authorized NFS & SMB controls enabled',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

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
                  'result': 'TrueNAS-25.10.7',
                }));
              case 'system.info':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'hostname': 'sharing-pro-nas',
                    'version': 'TrueNAS-25.10.7',
                    'uptime_seconds': 7200,
                    'physmem': 17179869184,
                    'cores': 4,
                  },
                }));
              case 'pool.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'tank',
                      'status': 'ONLINE',
                      'healthy': true,
                      'topology': {'data': []},
                    },
                  ],
                }));
              case 'pool.dataset.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 'tank/photos',
                      'name': 'tank/photos',
                      'pool': 'tank',
                      'type': 'FILESYSTEM',
                      'mountpoint': '/mnt/tank/photos',
                      'used': {'parsed': 1024},
                      'available': {'parsed': 1024 * 1024 * 1024},
                    },
                  ],
                }));
              case 'sharing.smb.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'Photos',
                      'path': '/mnt/tank/photos',
                      'enabled': true,
                    },
                  ],
                }));
              case 'sharing.nfs.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 10,
                      'path': '/mnt/tank/photos',
                      'comment': 'Proxmox NFS',
                      'networks': ['192.168.1.0/24'],
                      'hosts': [],
                      'ro': false,
                      'enabled': true,
                    },
                  ],
                }));
              case 'user.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1001,
                      'uid': 3001,
                      'username': 'alice',
                      'full_name': 'Alice',
                      'smb': true,
                      'builtin': false,
                      'locked': false,
                      'roles': [],
                    },
                  ],
                }));
              case 'group.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 100,
                      'gid': 3000,
                      'group': 'family',
                      'builtin': false,
                      'smb': true,
                      'users': [1001],
                      'roles': [],
                    },
                  ],
                }));
              case 'docker.status':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'status': 'RUNNING'},
                }));
              case 'docker.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'pool': 'tank'},
                }));
              case 'app.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'name': 'plex',
                      'state': 'RUNNING',
                      'version': '1.40.0',
                      'upgrade_available': true,
                      'custom_app': false,
                      'portals': {'Web UI': 'http://127.0.0.1:32400'},
                    },
                  ],
                }));
              case 'vm.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'ubuntu-vm',
                      'vcpus': 2,
                      'cores': 2,
                      'threads': 1,
                      'memory': 4096,
                      'bootloader': 'UEFI',
                      'status': {'state': 'RUNNING', 'pid': 1234},
                      'devices': [],
                    },
                  ],
                }));
              case 'vm.maximum_supported_vcpus':
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 8}));
              case 'vm.get_available_memory':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': 8 * 1024 * 1024 * 1024,
                }));
              case 'vm.flags':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'intel_vmx': true},
                }));
              case 'vm.bootloader_options':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'UEFI': 'UEFI'},
                }));
              case 'system.general.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'timezone': 'UTC',
                    'ui_httpsredirect': true,
                    'ui_port': 80,
                    'ui_httpsport': 443,
                  },
                }));
              case 'mail.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'fromemail': '',
                    'outgoingserver': '',
                    'port': 587,
                    'security': 'TLS',
                    'smtp': true,
                  },
                }));
              case 'alertclasses.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'classes': {}},
                }));
              case 'auth.twofactor.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'enabled': false, 'window': 1, 'services': {'ssh': false}},
                }));
              case 'network.configuration.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'hostname': 'sharing-pro-nas',
                    'domain': 'local',
                    'ipv4gateway': '192.168.1.1',
                    'nameserver1': '1.1.1.1',
                  },
                }));
              case 'boot.get_state':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'name': 'boot-pool', 'status': 'ONLINE', 'healthy': true},
                }));
              case 'ups.config':
              case 'smb.config':
              case 'nfs.config':
              case 'ftp.config':
              case 'ssh.config':
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': {}}));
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
      final profile = NasServerProfile(
        id: 'sharing-pro-pages',
        name: 'Sharing Pro NAS',
        lanHost: '127.0.0.1',
        lanPort: wsServer.port,
        useTls: false,
      );
      await vault.saveProfile(profile);

      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      await tester.runAsync(
        () => repo.connect(profile: profile, apiKey: '1-sharing-pro-key'),
      );

      final connVm = ConnectionViewModel(
        repository: repo,
        discoveryService: _IdleDiscovery(),
        vaultService: vault,
      );
      addTearDown(connVm.dispose);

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
      prefsVm.setProMode(true);

      final opsVm = SystemOpsViewModel(
        repository: SystemOpsRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(opsVm.dispose);
      await tester.runAsync(() async {
        await opsVm.loadNotifications(force: true);
        await opsVm.loadGeneralAndKeys(force: true);
        await opsVm.loadSecurity(force: true);
      });

      final virtVm = VirtualizationViewModel(
        repository:
            VirtualizationRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(virtVm.dispose);
      await tester.runAsync(() => virtVm.loadAll(force: true));

      final sharingVm = SharingAndPoolViewModel(
        repository:
            SharingAndPoolRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(sharingVm.dispose);
      await tester.runAsync(() async {
        await sharingVm.loadAccounts(force: true);
        await sharingVm.loadNfsAndBlock(force: true);
      });

      final netAutoVm = NetworkAndAutomationViewModel(
        repository: NetworkAndAutomationRepository(
          rpcClient: rpc,
          sessionRepository: repo,
        ),
        dashboardViewModel: dashVm,
      );
      addTearDown(netAutoVm.dispose);
      await tester.runAsync(() async {
        await netAutoVm.loadNetwork(force: true);
        await netAutoVm.loadAutomation(force: true);
      });

      final protVm = DataProtectionViewModel(
        repository:
            DataProtectionRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(protVm.dispose);
      await tester.runAsync(() => protVm.loadAll(force: true));

      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      addTearDown(compatVm.dispose);
      const sharingAdminMethods = <String, dynamic>{
        'pool.query': {'roles': ['POOL_READ'], 'accepts': []},
        'disk.query': {'roles': ['DISK_READ'], 'accepts': []},
        'certificate.query': {'roles': ['CERTIFICATE_READ'], 'accepts': []},
        'pool.dataset.create': {
          'roles': ['DATASET_WRITE'],
          'accepts': [
            {
              'type': 'object',
              'properties': {'name': {'type': 'string'}},
            },
          ],
        },
        'filesystem.setacl': {
          'roles': ['FILESYSTEM_FULL_CONTROL'],
          'accepts': [
            {
              'type': 'object',
              'properties': {'path': {'type': 'string'}},
            },
          ],
        },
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
        'sharing.nfs.create': {
          'roles': ['SHARING_NFS_WRITE'],
          'accepts': [
            {
              'type': 'object',
              'properties': {
                'path': {'type': 'string'},
                'networks': {'type': 'array'},
                'ro': {'type': 'boolean'},
              },
            },
          ],
        },
        'sharing.nfs.update': {
          'roles': ['SHARING_NFS_WRITE'],
          'accepts': [
            {'type': 'integer'},
            {
              'type': 'object',
              'properties': {
                'enabled': {'type': 'boolean'},
                'ro': {'type': 'boolean'},
                'comment': {'type': 'string'},
              },
            },
          ],
        },
        'sharing.nfs.delete': {'roles': ['SHARING_NFS_WRITE'], 'accepts': []},
      };
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-25.10.7',
        liveMethods: sharingAdminMethods,
        callerIsFullAdmin: false,
      );

      final providers = <SingleChildWidget>[
        ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        ChangeNotifierProvider<SystemOpsViewModel>.value(value: opsVm),
        ChangeNotifierProvider<VirtualizationViewModel>.value(value: virtVm),
        ChangeNotifierProvider<SharingAndPoolViewModel>.value(value: sharingVm),
        ChangeNotifierProvider<NetworkAndAutomationViewModel>.value(
          value: netAutoVm,
        ),
        ChangeNotifierProvider<DataProtectionViewModel>.value(value: protVm),
        ChangeNotifierProvider<ApiCompatibilityViewModel>.value(value: compatVm),
      ];

      // A. NotificationsOpsView: serverRbacDenied banner + PoolDeckWriteScope + disabled SMTP inputs/buttons
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const NotificationsOpsView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('mail_from_email_input')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('mail_server_input')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('mail_save_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('mail_send_test_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('simple_ups_configure_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('add_alert_service_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is PoolDeckWriteScope && w.locked == true,
        ),
        findsWidgets,
      );

      // B. SystemGeneralAndKeysView (inline general settings + host power reboot/shutdown)
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const SystemGeneralAndKeysView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('general_https_redirect_switch')),
            )
            .onChanged,
        isNull,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('general_http_port_input')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('general_settings_save_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('apikey_create_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('device_reboot_nas_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('device_shutdown_nas_btn')),
            )
            .onPressed,
        isNull,
      );

      // C. ServerSwitcherSheet (Host Power Control reboot/shutdown sheet)
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const ServerSwitcherSheet(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('server_switcher_reboot_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('server_switcher_shutdown_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('server_switcher_add_btn')),
            )
            .onPressed,
        isNotNull,
      );

      // D. VirtualMachinesView
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const SingleChildScrollView(child: VirtualMachinesView()),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('vm_create_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('vm_quick_power_btn_1')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('vm_card_header_1')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('vm_stop_btn_1')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('vm_restart_btn_1')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('vm_edit_btn_1')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('vm_delete_btn_1')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('vm_devices_btn_1')))
            .onPressed,
        isNotNull,
      );

      // E. UsersAndGroupsView
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const UsersAndGroupsView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('accounts_add_family_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('group_add_btn')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('account_user_row_1001')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('user_full_edit_btn_1001')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('account_reset_pw_btn_1001')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const Key('account_delete_user_btn_1001')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('account_group_row_100')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('group_edit_btn_100')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('group_delete_btn_100')))
            .onPressed,
        isNull,
      );

      // F. AppCenterHub + InstalledAppCard
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const AppCenterHub(
            isCompactMobile: false,
            initialTab: 'installed',
          ),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('app_center_import_compose_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('app_toggle_plex')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('app_card_header_plex')));
      await tester.pumpAndSettle();
      expect(find.byType(InstalledAppCard), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('app_restart_plex')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('app_upgrade_plex')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('app_rollback_plex')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const Key('app_convert_custom_plex')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('app_delete_plex')))
            .onPressed,
        isNull,
      );
      // Local/inspect actions on InstalledAppCard remain enabled
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('app_bind_url_plex')))
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('app_logs_plex')))
            .onPressed,
        isNotNull,
      );

      // G. Secondary Pro ops views: Security2faOpsView, NetworkOpsView, AutomationAndBootView, DataProtectionHubView
      for (final check in <({Widget view, Key disabledBtnKey})>[
        (
          view: const Security2faOpsView(),
          disabledBtnKey: const Key('twofa_generate_secret_btn'),
        ),
        (
          view: const NetworkOpsView(),
          disabledBtnKey: const Key('network_bridge_wizard_btn'),
        ),
        (
          view: const AutomationAndBootView(),
          disabledBtnKey: const Key('cron_add_btn'),
        ),
        (
          view: const DataProtectionHubView(),
          disabledBtnKey: const Key('protection_add_snapshot_btn'),
        ),
      ]) {
        await tester.pumpWidget(
          _wrapTestScaffold(providers: providers, child: check.view),
        );
        await _pumpAppReady(tester, ticks: 6);
        expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
        expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
        final btn = tester.widget<ButtonStyleButton>(
          find.byKey(check.disabledBtnKey),
        );
        expect(btn.onPressed, isNull);
      }

      // H. Positive Control: Authorized NfsAndBlockSharesView (sharing.nfs.* granted!)
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const NfsAndBlockSharesView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('nfs_add_share_btn')))
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.byKey(const Key('nfs_row_10')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('nfs_edit_btn_10')))
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('nfs_delete_btn_10')))
            .onPressed,
        isNotNull,
      );

      // I. Positive Control: DesktopSpacesPage SMB controls stay enabled when sharing.smb.* granted,
      //    while global SMB service settings button (smb.update denied) is disabled!
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const DesktopSpacesPage(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('spaces_service_settings_btn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('desktop_create_space_btn')),
            )
            .onPressed,
        isNotNull,
      );

      // J. Negative Control on NfsAndBlockSharesView when sharing.nfs.* is revoked
      final smbOnlyMethods = Map<String, dynamic>.from(sharingAdminMethods)
        ..remove('sharing.nfs.create')
        ..remove('sharing.nfs.update')
        ..remove('sharing.nfs.delete');
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-25.10.7',
        liveMethods: smbOnlyMethods,
        callerIsFullAdmin: false,
      );
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const NfsAndBlockSharesView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('nfs_add_share_btn')))
            .onPressed,
        isNull,
      );

      await tester.runAsync(repo.disconnect);
    });

    testWidgets(
        '6. TrueNAS 27.0 partial-delegation matrix: WebShareCard, NativeS3Section, LxcContainersSection, bulk upgrade, empty marketplace, SmartSelfTestsCard, TlsCertificatesAndAcmeCard, GlobalShellBanners, runDisconnectFlow, TimeMachineDialog (pool.snapshot.*), ServicesOpsView (service.control), and StorageDatasetsAndZvolsView',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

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
                    'pw_name': 'share_admin_27',
                    'pw_gecos': 'Share Admin 27',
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
              case 'system.info':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'hostname': 'sharing-27-nas',
                    'version': 'TrueNAS-27.0.0',
                    'uptime_seconds': 3600,
                    'physmem': 17179869184,
                    'cores': 4,
                  },
                }));
              case 'pool.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'tank',
                      'status': 'ONLINE',
                      'healthy': true,
                      'topology': {'data': []},
                    },
                  ],
                }));
              case 'pool.dataset.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 'tank/photos',
                      'name': 'tank/photos',
                      'pool': 'tank',
                      'type': 'FILESYSTEM',
                      'mountpoint': '/mnt/tank/photos',
                      'used': {'parsed': 1024},
                      'available': {'parsed': 1024 * 1024 * 1024},
                    },
                  ],
                }));
              case 'sharing.smb.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'Photos',
                      'path': '/mnt/tank/photos',
                      'enabled': true,
                    },
                  ],
                }));
              case 'sharing.nfs.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 10,
                      'path': '/mnt/tank/photos',
                      'comment': 'Proxmox NFS',
                      'networks': ['192.168.1.0/24'],
                      'hosts': [],
                      'ro': false,
                      'enabled': true,
                    },
                  ],
                }));
              case 'sharing.webshare.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'DocsWeb',
                      'path': '/mnt/tank/photos',
                      'enabled': true,
                      'is_home_base': false,
                    },
                  ],
                }));
              case 'webshare.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'search': true,
                    'passkey': 'ENABLED',
                    'mcp_enabled': false,
                    'mcp_allow_write': false,
                    'mcp_allowed_groups': [],
                  },
                }));
              case 'truesearch.status':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'running': true, 'total_entries': 42},
                }));
              case 'sharing.s3.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'media-bucket',
                      'dataset': 'tank/photos',
                      'owner': 'root',
                      'enabled': true,
                    },
                  ],
                }));
              case 's3.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'region': 'us-east-1',
                    'listeners': [
                      {'address': '0.0.0.0', 'port': 9000, 'tls': false},
                    ],
                  },
                }));
              case 's3.accesskey.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 7,
                      'name': 'backup-bot',
                      'access_key': 'AKIAEXAMPLE7',
                      'username': 'alice',
                      'status': 'ACTIVE',
                      'manage_buckets': false,
                    },
                  ],
                }));
              case 'container.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'debian-ct',
                      'description': 'Utility container',
                      'dataset': 'tank/ct/debian',
                      'status': {'state': 'RUNNING'},
                      'memory': 2048,
                      'autostart': true,
                      'shutdown_timeout': 30,
                      'devices': [],
                    },
                  ],
                }));
              case 'lxc.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'preferred_pool': 'tank',
                    'bridge': 'br0',
                    'v4_network': '10.66.0.1/24',
                    'v6_network': '',
                  },
                }));
              case 'docker.status':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'status': 'RUNNING'},
                }));
              case 'docker.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'pool': 'tank'},
                }));
              case 'app.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'name': 'plex',
                      'state': 'RUNNING',
                      'version': '1.40.0',
                      'upgrade_available': true,
                      'custom_app': false,
                      'portals': {'Web UI': 'http://127.0.0.1:32400'},
                    },
                  ],
                }));
              case 'app.available':
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': []}));
              case 'cronjob.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 55,
                      'description': '[PoolDeck SMART:SHORT] Weekly Disk Check',
                      'command': 'smartctl -t short /dev/sda',
                      'user': 'root',
                      'enabled': true,
                      'stdout': true,
                      'stderr': false,
                      'schedule': {
                        'minute': '00',
                        'hour': '02',
                        'dom': '*',
                        'month': '*',
                        'dow': 'sun',
                      },
                    },
                  ],
                }));
              case 'certificate.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 1,
                      'name': 'truenas_default',
                      'common': 'nas.local',
                      'issuer': 'self-signed',
                      'key_type': 'RSA',
                      'key_length': 2048,
                    },
                    {
                      'id': 2,
                      'name': 'backup_cert',
                      'common': 'backup.local',
                      'issuer': 'self-signed',
                      'key_type': 'RSA',
                      'key_length': 2048,
                    },
                  ],
                }));
              case 'acme.dns.authenticator.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {'id': 9, 'name': 'Cloudflare-DNS', 'authenticator': 'cloudflare'},
                  ],
                }));
              case 'system.general.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'timezone': 'UTC',
                    'ui_httpsredirect': true,
                    'ui_port': 80,
                    'ui_httpsport': 443,
                    'ui_certificate': {'id': 1},
                  },
                }));
              case 'interface.has_pending_changes':
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': true}));
              case 'interface.checkin_waiting':
                ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 45}));
              case 'pool.snapshot.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {
                      'id': 'tank/photos@auto-2026-01-01',
                      'dataset': 'tank/photos',
                      'snapshot_name': 'auto-2026-01-01',
                      'properties': {
                        'used': {'parsed': 4096},
                        'creation': {'parsed': 1767225600},
                      },
                    },
                  ],
                }));
              case 'service.query':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': [
                    {'id': 1, 'service': 'ssh', 'enable': true, 'state': 'RUNNING'},
                    {'id': 2, 'service': 'cifs', 'enable': true, 'state': 'RUNNING'},
                  ],
                }));
              case 'core.get_methods':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'pool.query': {'roles': ['POOL_READ'], 'accepts': []},
                    'disk.query': {'roles': ['DISK_READ'], 'accepts': []},
                    'certificate.query': {'roles': ['CERTIFICATE_READ'], 'accepts': []},
                    'sharing.webshare.query': {'roles': ['SHARING_WEBSHARE_READ'], 'accepts': []},
                    'sharing.s3.query': {'roles': ['SHARING_S3_READ'], 'accepts': []},
                    'container.query': {'roles': ['CONTAINER_READ'], 'accepts': []},
                    'smb.status': {'roles': ['SHARING_SMB_READ'], 'accepts': []},
                    'truesearch.query': {'roles': ['SHARING_WEBSHARE_READ'], 'accepts': []},
                    'pool.dataset.create': {'roles': ['DATASET_WRITE'], 'accepts': []},
                    'sharing.smb.create': {'roles': ['SHARING_SMB_WRITE'], 'accepts': []},
                    'sharing.nfs.create': {'roles': ['SHARING_NFS_WRITE'], 'accepts': []},
                    'sharing.nfs.update': {'roles': ['SHARING_NFS_WRITE'], 'accepts': []},
                    'sharing.nfs.delete': {'roles': ['SHARING_NFS_WRITE'], 'accepts': []},
                    'pool.snapshot.clone': {'roles': ['SHARING_ADMIN'], 'accepts': []},
                    'service.control': {'roles': ['SHARING_ADMIN'], 'accepts': []},
                    'service.update': {'roles': ['SHARING_ADMIN'], 'accepts': []},
                  },
                }));
              case 'boot.get_state':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'name': 'boot-pool', 'status': 'ONLINE', 'healthy': true},
                }));
              case 'auth.twofactor.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'enabled': false, 'window': 1, 'services': {'ssh': false}},
                }));
              case 'network.configuration.config':
                ws.add(jsonEncode({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'hostname': 'sharing-27-nas', 'domain': 'local'},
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
      final profile = NasServerProfile(
        id: 'sharing-27-nas',
        name: 'Sharing 27 NAS',
        lanHost: '127.0.0.1',
        lanPort: wsServer.port,
        useTls: false,
        apiKeyId: 42,
      );
      await vault.saveProfile(profile);

      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      await tester.runAsync(
        () => repo.connect(profile: profile, apiKey: '1-sharing-27-key'),
      );

      final connVm = ConnectionViewModel(
        repository: repo,
        discoveryService: _IdleDiscovery(),
        vaultService: vault,
      );
      addTearDown(connVm.dispose);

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
      prefsVm.setProMode(true);

      final opsVm = SystemOpsViewModel(
        repository: SystemOpsRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(opsVm.dispose);
      await tester.runAsync(() async {
        await opsVm.loadServices(force: true);
        await opsVm.loadGeneralAndKeys(force: true);
        await opsVm.loadSecurity(force: true);
      });

      final virtVm = VirtualizationViewModel(
        repository:
            VirtualizationRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(virtVm.dispose);
      await tester.runAsync(() => virtVm.loadAll(force: true));

      final sharingVm = SharingAndPoolViewModel(
        repository:
            SharingAndPoolRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(sharingVm.dispose);
      await tester.runAsync(() async {
        await sharingVm.loadWebShare(force: true);
        await sharingVm.loadNfsAndBlock(force: true);
        await sharingVm.loadS3(force: true);
      });

      final netAutoVm = NetworkAndAutomationViewModel(
        repository: NetworkAndAutomationRepository(
          rpcClient: rpc,
          sessionRepository: repo,
        ),
        dashboardViewModel: dashVm,
      );
      addTearDown(netAutoVm.dispose);
      await tester.runAsync(() async {
        await netAutoVm.loadNetwork(force: true);
        await netAutoVm.loadAutomation(force: true);
      });

      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      addTearDown(compatVm.dispose);

      final sharingAdmin27Methods = <String, dynamic>{
        'pool.query': {'roles': ['POOL_READ'], 'accepts': []},
        'disk.query': {'roles': ['DISK_READ'], 'accepts': []},
        'certificate.query': {'roles': ['CERTIFICATE_READ'], 'accepts': []},
        'sharing.webshare.query': {'roles': ['SHARING_WEBSHARE_READ'], 'accepts': []},
        'sharing.s3.query': {'roles': ['SHARING_S3_READ'], 'accepts': []},
        'container.query': {'roles': ['CONTAINER_READ'], 'accepts': []},
        'pool.dataset.create': {
          'roles': ['DATASET_WRITE'],
          'accepts': [
            {
              'type': 'object',
              'properties': {'name': {'type': 'string'}},
            },
          ],
        },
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
        'sharing.nfs.create': {
          'roles': ['SHARING_NFS_WRITE'],
          'accepts': [
            {
              'type': 'object',
              'properties': {
                'path': {'type': 'string'},
                'networks': {'type': 'array'},
                'ro': {'type': 'boolean'},
              },
            },
          ],
        },
        'sharing.nfs.update': {
          'roles': ['SHARING_NFS_WRITE'],
          'accepts': [
            {'type': 'integer'},
            {
              'type': 'object',
              'properties': {
                'enabled': {'type': 'boolean'},
                'ro': {'type': 'boolean'},
                'comment': {'type': 'string'},
              },
            },
          ],
        },
        'sharing.nfs.delete': {'roles': ['SHARING_NFS_WRITE'], 'accepts': []},
        'pool.snapshot.clone': {
          'roles': ['SHARING_ADMIN'],
          'accepts': [
            {
              'type': 'object',
              'properties': {
                'snapshot': {'type': 'string'},
                'dataset_dst': {'type': 'string'},
              },
            },
          ],
        },
        'service.control': {
          'roles': ['SHARING_ADMIN', 'SHARING_S3_WRITE'],
          'accepts': [
            {'type': 'string'},
            {'type': 'string'},
            {
              'type': 'object',
              'properties': {'silent': {'type': 'boolean'}},
            },
          ],
        },
        'service.update': {
          'roles': ['SHARING_ADMIN', 'SHARING_S3_WRITE'],
          'accepts': [
            {'type': 'integer'},
            {
              'type': 'object',
              'properties': {'enable': {'type': 'boolean'}},
            },
          ],
        },
      };
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: sharingAdmin27Methods,
        callerIsFullAdmin: false,
      );

      final providers = <SingleChildWidget>[
        ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        ChangeNotifierProvider<SystemOpsViewModel>.value(value: opsVm),
        ChangeNotifierProvider<VirtualizationViewModel>.value(value: virtVm),
        ChangeNotifierProvider<SharingAndPoolViewModel>.value(value: sharingVm),
        ChangeNotifierProvider<NetworkAndAutomationViewModel>.value(
          value: netAutoVm,
        ),
        ChangeNotifierProvider<ApiCompatibilityViewModel>.value(value: compatVm),
      ];

      // A. WebShareCard: displays serverRbacDenied banner & locks WebShare mutations on 27.0 SHARING_ADMIN
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const SingleChildScrollView(child: WebShareCard()),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      await tester.tap(find.byKey(const Key('webshare_card_header')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('未授予此项写入权限'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('webshare_add_btn'))).onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('webshare_global_config_btn')))
            .onPressed,
        isNull,
      );
      expect(find.byKey(const Key('webshare_edit_btn_1')), findsNothing);
      expect(find.byKey(const Key('webshare_delete_btn_1')), findsNothing);

      // B. NfsAndBlockSharesView + NativeS3Section: NFS enabled, S3 shows inline serverRbacDenied banner & locks S3 writes
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const NfsAndBlockSharesView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('nfs_add_share_btn'))).onPressed,
        isNotNull,
      );
      // Exactly 1 banner (inside NativeS3Section, NOT duplicated on NFS page)
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('s3_add_bucket_btn'))).onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('s3_global_config_btn')))
            .onPressed,
        isNull,
      );
      expect(find.byKey(const Key('s3_bucket_edit_btn_1')), findsNothing);
      expect(find.byKey(const Key('s3_bucket_delete_btn_1')), findsNothing);
      await tester.drag(
        find.byKey(const Key('nfs_and_block_view_list')),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('s3_accesskeys_card_header')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('s3_create_key_btn'))).onPressed,
        isNull,
      );
      expect(find.byKey(const Key('s3_key_delete_btn_7')), findsNothing);

      // C. LxcContainersSection: locks global config & container actions under 27.0 SHARING_ADMIN
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const SingleChildScrollView(child: LxcContainersSection()),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('lxc_global_config_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('lxc_stop_btn_1'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('lxc_kill_btn_1'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('lxc_edit_btn_1'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('lxc_delete_btn_1'))).onPressed,
        isNull,
      );

      // D. AppCenterInstalledTab (27.0 apps_upgrade_all_btn disabled) & empty Marketplace (no sync button)
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const AppCenterHub(
            isCompactMobile: false,
            initialTab: 'installed',
          ),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('apps_upgrade_all_btn')))
            .onPressed,
        isNull,
      );

      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const AppCenterHub(
            isCompactMobile: false,
            initialTab: 'marketplace',
          ),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(find.textContaining('同步官方商店'), findsNothing);

      // E. SmartSelfTestsCard: locks add/scrutiny/run/edit/delete
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const SingleChildScrollView(child: SmartSelfTestsCard()),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      await tester.tap(find.byKey(const Key('smart_self_tests_card_header')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('smart_test_add_btn'))).onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('smart_install_scrutiny_btn')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('smart_task_row_55')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('smart_task_run_55'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('smart_task_edit_55'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<TextButton>(find.byKey(const Key('smart_task_delete_55'))).onPressed,
        isNull,
      );

      // F. TlsCertificatesAndAcmeCard: locks create/add/switch/delete
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const SingleChildScrollView(child: TlsCertificatesAndAcmeCard()),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('tls_create_self_signed_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('acme_add_auth_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('acme_delete_auth_9')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('tls_cert_row_2')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('tls_switch_cert_2'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<TextButton>(find.byKey(const Key('tls_delete_cert_2'))).onPressed,
        isNull,
      );

      // G. GlobalShellBanners: active 45s anti-lockout countdown disables rollback & checkin buttons
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const GlobalShellBanners(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('network_checkin_banner')), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('network_rollback_now_btn')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('network_checkin_btn')))
            .onPressed,
        isNull,
      );

      // H. runDisconnectFlow: hides API key revoke option when api_key.delete denied, shows when granted
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: Builder(
            builder: (ctx) => FilledButton(
              key: const Key('test_open_disconnect_btn'),
              onPressed: () => runDisconnectFlow(ctx, connVm, dashVm),
              child: const Text('Disconnect'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('test_open_disconnect_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('disconnect_revoke_api_key_checkbox')), findsNothing);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: {
          ...sharingAdmin27Methods,
          'api_key.delete': {'roles': ['API_KEY_WRITE'], 'accepts': []},
        },
        callerIsFullAdmin: false,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('test_open_disconnect_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('disconnect_revoke_api_key_checkbox')), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      // Restore SHARING_ADMIN methods
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: sharingAdmin27Methods,
        callerIsFullAdmin: false,
      );

      // I. TimeMachineDialog (real pool.snapshot.* RPC regression):
      //    Under SHARING_ADMIN (pool.snapshot.clone granted, create/rollback/delete/snapshottask denied),
      //    Safe Clone MUST be enabled while snapshot create/rollback/delete/presets are disabled!
      final photosSpace = dashVm.snapshot!.datasets.first;
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: TimeMachineDialog(space: photosSpace),
        ),
      );
      await _pumpAppReady(tester, ticks: 8);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('tm_clone_btn_auto-2026-01-01')))
            .onPressed,
        isNotNull,
      );
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('tm_take_snapshot_btn'))).onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('tm_rollback_btn_auto-2026-01-01')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('tm_delete_btn_auto-2026-01-01')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<ChoiceChip>(find.byKey(const Key('tm_preset_daily14'))).onSelected,
        isNull,
      );

      // Under delegated SNAPSHOT_WRITE (pool.snapshot.* + pool.snapshottask.* granted, NO dataset/smb create):
      // ALL TimeMachine actions enabled, while StorageDatasetsAndZvolsView create space button is disabled!
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: const {
          'pool.query': {'roles': ['POOL_READ'], 'accepts': []},
          'disk.query': {'roles': ['DISK_READ'], 'accepts': []},
          'certificate.query': {'roles': ['CERTIFICATE_READ'], 'accepts': []},
          'pool.snapshot.create': {
            'roles': ['SNAPSHOT_WRITE'],
            'accepts': [
              {
                'type': 'object',
                'properties': {
                  'dataset': {'type': 'string'},
                  'name': {'type': 'string'},
                },
              },
            ],
          },
          'pool.snapshot.clone': {
            'roles': ['SNAPSHOT_WRITE'],
            'accepts': [
              {
                'type': 'object',
                'properties': {
                  'snapshot': {'type': 'string'},
                  'dataset_dst': {'type': 'string'},
                },
              },
            ],
          },
          'pool.snapshot.rollback': {
            'roles': ['SNAPSHOT_WRITE'],
            'accepts': [
              {'type': 'string'},
              {
                'type': 'object',
                'properties': {
                  'recursive': {'type': 'boolean'},
                  'force': {'type': 'boolean'},
                },
              },
            ],
          },
          'pool.snapshot.delete': {
            'roles': ['SNAPSHOT_WRITE'],
            'accepts': [
              {'type': 'string'},
              {
                'type': 'object',
                'properties': {
                  'defer': {'type': 'boolean'},
                  'recursive': {'type': 'boolean'},
                },
              },
            ],
          },
          'pool.snapshottask.create': {
            'roles': ['SNAPSHOT_TASK_WRITE'],
            'accepts': [
              {
                'type': 'object',
                'properties': {
                  'dataset': {'type': 'string'},
                  'recursive': {'type': 'boolean'},
                  'enabled': {'type': 'boolean'},
                  'lifetime_value': {'type': 'integer'},
                  'lifetime_unit': {'type': 'string'},
                  'naming_schema': {'type': 'string'},
                  'schedule': {'type': 'object'},
                },
              },
            ],
          },
          'pool.snapshottask.delete': {
            'roles': ['SNAPSHOT_TASK_WRITE'],
            'accepts': [
              {'type': 'integer'},
              {
                'type': 'object',
                'properties': {
                  'fixate_removal_date': {'type': 'boolean'},
                },
              },
            ],
          },
        },
        callerIsFullAdmin: false,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('tm_take_snapshot_btn'))).onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('tm_rollback_btn_auto-2026-01-01')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('tm_delete_btn_auto-2026-01-01')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester.widget<ChoiceChip>(find.byKey(const Key('tm_preset_daily14'))).onSelected,
        isNotNull,
      );

      // J. StorageDatasetsAndZvolsView: disabled under SNAPSHOT_WRITE (no pool.dataset.create), enabled under SHARING_ADMIN
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const StorageDatasetsAndZvolsView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('storage_create_dataset_space_btn')),
            )
            .onPressed,
        isNull,
      );

      // K. ServicesOpsView (service.control regression):
      //    Under SHARING_ADMIN / SHARING_S3_WRITE (service.control + service.update exposed, NO service.start/stop/restart),
      //    Start/Stop/Restart MUST be enabled; when service.control has breaking schema drift, disabled BEFORE click!
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: sharingAdmin27Methods,
        callerIsFullAdmin: false,
      );
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const ServicesOpsView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsNothing);
      await tester.tap(find.byKey(const Key('service_row_ssh')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('service_stop_ssh'))).onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('service_restart_ssh')))
            .onPressed,
        isNotNull,
      );

      // Simulate breaking schema drift on service.control (type mismatch on silent) -> apiIncompatible locks buttons BEFORE click
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: {
          ...sharingAdmin27Methods,
          'service.control': {
            'roles': ['SHARING_ADMIN'],
            'accepts': [
              {'type': 'string'},
              {'type': 'string'},
              {
                'type': 'object',
                'properties': {'silent': {'type': 'integer'}},
              },
            ],
          },
        },
        callerIsFullAdmin: false,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ops_readonly_notice_banner')), findsOneWidget);
      expect(
        tester.widget<OutlinedButton>(find.byKey(const Key('service_stop_ssh'))).onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('service_restart_ssh')))
            .onPressed,
        isNull,
      );

      await tester.runAsync(repo.disconnect);
    });

    testWidgets(
        '7. PoolDeckWriteScope blocks taps/text entry while preserving parent scroll, and 360x640 compact AppCenterHub & ServerSwitcherSheet produce zero overflows in ZH and EN',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final profile = NasServerProfile(
        id: 'scope-scroll-nas',
        name: 'Scope Scroll NAS',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
      );
      await vault.saveProfile(profile);

      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      await tester.runAsync(
        () => repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key'),
      );
      // Lock into clientReadOnly so all write forms are locked via PoolDeckWriteScope
      // while testing interaction immunity + compact viewport banners.
      repo.setClientReadOnly(true);

      final connVm = ConnectionViewModel(
        repository: repo,
        discoveryService: _IdleDiscovery(),
        vaultService: vault,
      );
      addTearDown(connVm.dispose);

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
      prefsVm.setProMode(true);

      final opsVm = SystemOpsViewModel(
        repository: SystemOpsRepository(rpcClient: rpc, sessionRepository: repo),
        dashboardViewModel: dashVm,
      );
      addTearDown(opsVm.dispose);
      await tester.runAsync(() async {
        await opsVm.loadNotifications(force: true);
        await opsVm.loadGeneralAndKeys(force: true);
      });

      final providers = <SingleChildWidget>[
        ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        ChangeNotifierProvider<SystemOpsViewModel>.value(value: opsVm),
      ];

      // A. NotificationsOpsView: PoolDeckWriteScope blocks ChoiceChip tap & TextField input while parent scrolls cleanly
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const NotificationsOpsView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      final serverFieldBefore = tester
          .widget<TextField>(find.byKey(const Key('mail_server_input')))
          .controller!
          .text;
      final fromFieldBefore = tester
          .widget<TextField>(find.byKey(const Key('mail_from_email_input')))
          .controller!
          .text;

      await tester.tap(
        find.byKey(const Key('mail_preset_gmail')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('mail_server_input')))
            .controller!
            .text,
        serverFieldBefore,
      );
      await tester.tap(
        find.byKey(const Key('mail_from_email_input')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('mail_from_email_input')))
            .controller!
            .text,
        fromFieldBefore,
      );

      final notifScroll = find.byType(SingleChildScrollView).first;
      await tester.drag(notifScroll, const Offset(0, -320));
      await tester.pumpAndSettle();
      final notifScrollable =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(notifScrollable.position.pixels, greaterThan(0));

      // B. SystemGeneralAndKeysView: PoolDeckWriteScope blocks SwitchListTile tap while parent scrolls cleanly
      await tester.pumpWidget(
        _wrapTestScaffold(
          providers: providers,
          child: const SystemGeneralAndKeysView(),
        ),
      );
      await _pumpAppReady(tester, ticks: 6);
      final initialRedirect = tester
          .widget<SwitchListTile>(
            find.byKey(const Key('general_https_redirect_switch')),
          )
          .value;
      await tester.tap(
        find.byKey(const Key('general_https_redirect_switch')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('general_https_redirect_switch')),
            )
            .value,
        initialRedirect,
      );
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -320),
      );
      await tester.pumpAndSettle();
      final genScrollable =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(genScrollable.position.pixels, greaterThan(0));

      // C. Compact 360x640 mobile viewport overflow matrix (ZH & EN) with notice banner visible
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;

      for (final locale in const [Locale('zh'), Locale('en')]) {
        for (final tab in const ['installed', 'scenarios', 'marketplace']) {
          await tester.pumpWidget(
            _wrapTestScaffold(
              providers: providers,
              locale: locale,
              child: AppCenterHub(
                isCompactMobile: true,
                initialTab: tab,
              ),
            ),
          );
          await _pumpAppReady(tester, ticks: 6);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow in AppCenterHub($tab, ${locale.languageCode}) at 360x640',
          );
          expect(
            find.byKey(const Key('ops_readonly_notice_banner')),
            findsOneWidget,
          );
        }

        await tester.pumpWidget(
          _wrapTestScaffold(
            providers: providers,
            locale: locale,
            child: const ServerSwitcherSheet(),
          ),
        );
        await _pumpAppReady(tester, ticks: 6);
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow in ServerSwitcherSheet(${locale.languageCode}) at 360x640',
        );
        expect(
          find.byKey(const Key('ops_readonly_notice_banner')),
          findsOneWidget,
        );
      }

      await tester.runAsync(repo.disconnect);
    });
  });
}
