import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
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
  int maxTries = 80,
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

Future<void> _pumpBrief(WidgetTester tester, {int ticks = 8}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
}

Future<void> _cleanupApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 60)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Future<void> _confirmDryRunDialog(WidgetTester tester) async {
  await _pumpUntilFound(tester, find.byKey(const Key('dry_run_confirm_btn')));
  final ackCheckbox = find.byKey(const Key('dry_run_destructive_ack_checkbox'));
  if (ackCheckbox.evaluate().isNotEmpty) {
    await tester.tap(ackCheckbox);
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
  await _pumpBrief(tester, ticks: 10);
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('1. Runtime API Compatibility Diff Engine (Zero False-Positives & Breaking Auto-Lock)', () {
    const diffUc = ApiCompatibilityDiffUseCase();

    test('extra return fields & extra optional input params stay COMPATIBLE (no false locks)', () {
      final liveMethods = <String, dynamic>{
        'pool.update': {
          'accepts': [
            {'type': 'integer'},
            {
              'type': 'object',
              'properties': {
                'autotrim': {
                  'type': 'string',
                  'enum': ['ON', 'OFF', 'AUTO_FUTURE'],
                },
                'new_optional_v28_flag': {'type': 'boolean'},
                'new_required_with_default': {
                  'type': 'string',
                  'default': 'safe',
                },
              },
              'required': ['new_required_with_default'],
              'additionalProperties': false,
            },
          ],
          'returns': {
            'type': 'object',
            'properties': {
              'id': {'type': 'integer'},
              'sed_min_password_length': {'type': 'integer'},
            },
          },
          'roles': ['POOL_WRITE'],
        },
      };

      final summary = diffUc.evaluate(
        serverVersion: 'TrueNAS-28.0',
        liveMethods: liveMethods,
        contracts: [
          kPoolDeckExpectedContracts.firstWhere((c) => c.method == 'pool.update'),
        ],
      );
      expect(summary.compatibleCount, 1);
      expect(summary.incompatibleCount, 0);
      expect(summary.isMethodLocked('pool.update'), isFalse);
    });

    test('missing optional method -> NOTICE; removed required method, new required param without default, type break & enum removal -> INCOMPATIBLE & LOCKED', () {
      final liveMethods = <String, dynamic>{
        // virt.instance.query intentionally omitted -> optional NOTICE
        // vm.delete intentionally omitted -> INCOMPATIBLE & LOCKED
        'vm.create': {
          'accepts': [
            {
              'type': 'object',
              'properties': {
                'name': {'type': 'string'},
                'vcpus': {'type': 'integer'},
                'cores': {'type': 'integer'},
                'threads': {'type': 'integer'},
                'memory': {'type': 'integer'},
                'bootloader': {'type': 'string'},
                'autostart': {'type': 'boolean'},
                'hypervisor_profile': {'type': 'string'},
              },
              'required': ['name', 'hypervisor_profile'],
              'additionalProperties': false,
            },
          ],
        },
        'pool.update': {
          'accepts': [
            {'type': 'integer'},
            {
              'type': 'object',
              'properties': {
                'autotrim': {
                  'type': 'string',
                  'enum': ['ENABLED', 'DISABLED'], // ON/OFF removed!
                },
              },
            },
          ],
        },
        'sharing.nfs.create': {
          'accepts': [
            {
              'type': 'object',
              'properties': {
                'path': {'type': 'array'}, // string -> array breaking change!
                'networks': {'type': 'array'},
                'ro': {'type': 'boolean'},
              },
            },
          ],
        },
      };

      final subset = kPoolDeckExpectedContracts
          .where(
            (c) => const {
              'virt.instance.query',
              'vm.delete',
              'vm.create',
              'pool.update',
              'sharing.nfs.create',
            }.contains(c.method),
          )
          .toList();

      final summary = diffUc.evaluate(
        serverVersion: 'TrueNAS-28.0',
        liveMethods: liveMethods,
        contracts: subset,
      );
      expect(
        summary.reportFor('virt.instance.query')!.severity,
        ApiCompatSeverity.notice,
      );
      expect(summary.isMethodLocked('virt.instance.query'), isFalse);

      for (final broken in ['vm.delete', 'vm.create', 'pool.update', 'sharing.nfs.create']) {
        expect(
          summary.reportFor(broken)!.severity,
          ApiCompatSeverity.incompatible,
          reason: '$broken must be marked incompatible',
        );
        expect(summary.isMethodLocked(broken), isTrue);
      }
    });

    test('live loopback core.get_methods auto-locks broken write RPCs at transport layer', () async {
      final server = EmbeddedDemoTrueNasServer(
        versionString: 'TrueNAS-28.0-BETA',
        simulatedRemovedMethods: const {'vm.delete'},
        simulatedMethodSchemaOverrides: {
          'vm.create': {
            'accepts': [
              {
                'type': 'object',
                'properties': {
                  'name': {'type': 'string'},
                  'mandatory_v28_token': {'type': 'string'},
                },
                'required': ['name', 'mandatory_v28_token'],
              },
            ],
          },
        },
      );
      await server.start();
      final rpc = TrueNasRpcClient();
      final nasRepo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      addTearDown(() async {
        compatVm.dispose();
        await nasRepo.disconnect();
        await rpc.dispose();
        await server.stop();
      });

      await nasRepo.connect(
        profile: NasServerProfile(
          id: 'v28-sim',
          name: 'TrueNAS 28 Sim',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
      );
      await compatVm.inspectConnectedServer(force: true);

      expect(compatVm.isInspected, isTrue);
      expect(compatVm.summary.serverVersion, 'TrueNAS-28.0-BETA');
      expect(compatVm.isMethodLocked('vm.create'), isTrue);
      expect(compatVm.isMethodLocked('vm.delete'), isTrue);
      expect(compatVm.isMethodLocked('cronjob.create'), isFalse);

      // Transport layer physically blocks invoking the incompatible write RPC!
      await expectLater(
        () => rpc.call('vm.create', [{'name': 'should-block'}]),
        throwsA(isA<ApiSchemaIncompatibleException>()),
      );
    });
  });

  group('2. Scheduled S.M.A.R.T. Self-Tests (Short / Long / Conveyance)', () {
    const smartUc = SmartTestScheduleUseCase();

    test('command generation, serial drift immunity, NVMe conveyance guard & legacy 25.10 migration detection', () {
      final shortCmd = smartUc.buildSmartctlCommand(
        mode: SmartTestMode.short,
        scope: SmartTestTargetScope.allDisks,
      );
      expect(shortCmd, contains('smartctl -t short'));
      expect(shortCmd, contains('lsblk'));

      final convCmd = smartUc.buildSmartctlCommand(
        mode: SmartTestMode.conveyance,
        scope: SmartTestTargetScope.allHddOnly,
      );
      expect(convCmd, contains('smartctl -t conveyance'));
      expect(convCmd, contains('lsblk -dnPpo'));
      expect(convCmd, contains(r'ROTA=\"1\"'));
      expect(convCmd, contains(r'TRAN=\"nvme\"'));

      final pinnedCmd = smartUc.buildSmartctlCommand(
        mode: SmartTestMode.long,
        scope: SmartTestTargetScope.selectedSerials,
        serials: ['WD-WMC123456', 'ST8000-ABCD'],
      );
      expect(pinnedCmd, contains('for s in WD-WMC123456 ST8000-ABCD;'));
      expect(pinnedCmd, contains('smartctl -t long'));

      // Round-trip parse
      final parsed = smartUc.parseFromCronJob(
        CronJobFullDto(
          id: 5,
          description: '[PoolDeck SMART:LONG] Main Pool Monthly',
          command: pinnedCmd,
          user: 'root',
        ),
      );
      expect(parsed, isNotNull);
      expect(parsed!.mode, SmartTestMode.long);
      expect(parsed.scope, SmartTestTargetScope.selectedSerials);
      expect(parsed.selectedSerials, ['WD-WMC123456', 'ST8000-ABCD']);
      expect(parsed.isLegacyMigrated, isFalse);

      // TrueNAS 25.10 legacy migrated cron job detection
      final migrated = smartUc.parseFromCronJob(
        const CronJobFullDto(
          id: 9,
          description: 'Migrated SMART test',
          command: 'midclt call disk.smart_test SHORT \'["*"]\'',
          user: 'root',
        ),
      );
      expect(migrated, isNotNull);
      expect(migrated!.isLegacyMigrated, isTrue);
      expect(migrated.mode, SmartTestMode.short);
    });

    test('loopback CRUD via official cronjob.* creates, runs, and deletes S.M.A.R.T. schedule', () async {
      final server = EmbeddedDemoTrueNasServer();
      await server.start();
      final rpc = TrueNasRpcClient();
      final nasRepo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      final netAutoRepo = NetworkAndAutomationRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      addTearDown(() async {
        await nasRepo.disconnect();
        await rpc.dispose();
        await server.stop();
      });

      await nasRepo.connect(
        profile: NasServerProfile(
          id: 'smart-wire',
          name: 'SMART Wire',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
      );

      final payload = smartUc.buildCronPayload(
        mode: SmartTestMode.conveyance,
        scope: SmartTestTargetScope.allHddOnly,
        schedule: smartUc.recommendSchedule(SmartTestMode.conveyance),
        customLabel: 'New HDD Check',
      );
      await netAutoRepo.runOperation(
        netAutoRepo.saveCronJobOp(payload: payload),
      );
      final smartTasks = smartUc.extractSmartTasks(
        await netAutoRepo.fetchCronJobs(),
      );
      expect(smartTasks.length, 1);
      expect(smartTasks.first.mode, SmartTestMode.conveyance);

      await netAutoRepo.runOperation(
        netAutoRepo.runCronJobOp(job: smartTasks.first.cronJob),
      );
      await netAutoRepo.runOperation(
        netAutoRepo.deleteCronJobOp(job: smartTasks.first.cronJob),
      );
      expect(
        smartUc.extractSmartTasks(await netAutoRepo.fetchCronJobs()),
        isEmpty,
      );
    });
  });

  group('3. TLS Certificates, ACME Authenticators & 21/21 Native Audit Closure', () {
    test('loopback TLS cert create/switch/delete + active cert guard + ACME CRUD + RO lock', () async {
      final server = EmbeddedDemoTrueNasServer();
      await server.start();
      final rpc = TrueNasRpcClient();
      final nasRepo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      final opsRepo = SystemOpsRepository(rpcClient: rpc, sessionRepository: nasRepo);
      addTearDown(() async {
        await nasRepo.disconnect();
        await rpc.dispose();
        await server.stop();
      });

      await nasRepo.connect(
        profile: NasServerProfile(
          id: 'tls-wire',
          name: 'TLS Wire',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
      );

      final certs0 = await opsRepo.security.fetchCertificates();
      expect(certs0.length, 2);
      expect((await opsRepo.security.fetchUiCertificateChoices()).length, 2);
      expect((await opsRepo.security.fetchAcmeServerChoices()).isNotEmpty, isTrue);

      await opsRepo.runOperation(
        opsRepo.security.createSelfSignedCertificateOp(
          name: 'pooldeck_2026_cert',
          commonName: 'nas.local',
          sanList: ['nas.local'],
          lifetimeDays: 825,
          setAsActiveWebUiCert: true,
        ),
      );
      final certs1 = await opsRepo.security.fetchCertificates();
      final created = certs1.firstWhere((c) => c.name == 'pooldeck_2026_cert');
      final gen = await opsRepo.security.fetchSystemGeneralConfig();
      expect(gen.uiCertificateId, created.id);

      // Active cert cannot be deleted; older unused cert #2 can be deleted
      await expectLater(
        () => opsRepo.runOperation(
          opsRepo.security.deleteCertificateOp(
            cert: created,
            activeUiCertificateId: gen.uiCertificateId,
          ),
        ),
        throwsA(isA<StateError>()),
      );
      final cert2 = certs1.firstWhere((c) => c.id == 2);
      await opsRepo.runOperation(
        opsRepo.security.deleteCertificateOp(
          cert: cert2,
          activeUiCertificateId: gen.uiCertificateId,
        ),
      );

      // ACME DNS authenticator CRUD
      await opsRepo.runOperation(
        opsRepo.security.saveAcmeAuthenticatorOp(
          payload: {
            'name': 'Route53-Prod',
            'authenticator': 'route53',
            'attributes': {'access_key_id': 'AKIA123', 'secret_access_key': 'sec'},
          },
        ),
      );
      final acmes = await opsRepo.security.fetchAcmeAuthenticators();
      final added = acmes.firstWhere((a) => a.name == 'Route53-Prod');
      await opsRepo.runOperation(
        opsRepo.security.deleteAcmeAuthenticatorOp(auth: added),
      );

      // Read-Only lock blocks writes while allowing reads
      nasRepo.setClientReadOnly(true);
      expect(await opsRepo.security.fetchCertificates(), isNotEmpty);
      expect(await opsRepo.security.fetchAcmeAuthenticators(), isNotEmpty);
      await expectLater(
        () => opsRepo.runOperation(
          opsRepo.security.createSelfSignedCertificateOp(
            name: 'blocked',
            commonName: 'x',
            sanList: ['x'],
          ),
        ),
        throwsA(isA<ReadOnlySessionException>()),
      );
      await expectLater(
        () => opsRepo.runOperation(
          opsRepo.security.saveAcmeAuthenticatorOp(
            payload: {'name': 'blocked', 'authenticator': 'cloudflare', 'attributes': {}},
          ),
        ),
        throwsA(isA<ReadOnlySessionException>()),
      );
    });

    test('ALL 21 / 21 Pro Security Baseline checks now close natively in-app (zero nativeWebUiPath left)', () {
      final snap = ConfigAuditSnapshot(
        id: 'snap-all',
        serverId: 'srv',
        capturedAt: DateTime(2026, 12, 10),
        hostname: 'nas',
        truenasVersion: 'TrueNAS-25.10.7',
        poolSummaries: const {'tank': 'ONLINE'},
        spaceSummaries: const {'tank/docs': 'SMB'},
        appSummaries: const {'jellyfin': 'RUNNING'},
        userSummaries: const {'admin': 'admin'},
        serviceSummaries: const {'cifs': 'RUNNING'},
        snapshotTaskSummaries: const {'1': 'daily'},
        vmSummaries: const {'HomeAssistantOS': 'RUNNING'},
        interfaceSummaries: const {'enp1s0': 'UP 2500Base-T'},
        activeCertName: 'truenas_default',
        activeCertDaysRemaining: 12,
        uiHttpsRedirect: true,
        enabledAlertServiceCount: 1,
        twoFactorEnabled: true,
        sshPasswordAuthEnabled: false,
        sshRootLoginEnabled: false,
        upsConfigured: true,
      );
      final checks = const ConfigAuditUseCase().evaluateBaselineChecklist(
        snap,
      );
      final certCheck =
          checks.firstWhere((c) => c.targetKey == 'baseline:cert_expiry');
      expect(certCheck.recommendedRoute, '/system?tab=security');
      expect(certCheck.nativeWebUiPath, isNull);

      final remainingExternal =
          checks.where((c) => c.nativeWebUiPath != null).toList();
      expect(
        remainingExternal,
        isEmpty,
        reason: 'All baseline checks should now route natively inside PoolDeck!',
      );
    });
  });

  testWidgets('4. Desktop (1440x900 ZH) E2E: SMART Wizard, TLS/ACME, API Matrix & Live UI Auto-Lock on v28.0 Drift', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final errors = <FlutterErrorDetails>[];
    final prevOnError = FlutterError.onError;
    FlutterError.onError = errors.add;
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
      await _pumpUntilFound(tester, find.byKey(const Key('welcome_branch_try_demo')));
      await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
      await _pumpUntilFound(tester, find.byKey(const Key('desktop_sidebar')));
      await _pumpUntilFound(tester, find.text('tank'));
      await _pumpBrief(tester, ticks: 6);
      await tester.tap(find.byKey(const Key('workspace_mode_pro')));
      await _pumpBrief(tester, ticks: 4);

      // 1. Storage -> Expand S.M.A.R.T. Self-Tests -> Create Conveyance/Short task
      await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
      await _pumpUntilFound(tester, find.byKey(const Key('smart_self_tests_card_header')));
      await tester.ensureVisible(find.byKey(const Key('smart_self_tests_card_header')));
      await _pumpBrief(tester, ticks: 4);
      await tester.tap(find.byKey(const Key('smart_self_tests_card_header')));
      await _pumpUntilFound(tester, find.byKey(const Key('smart_test_add_btn')));
      await _pumpBrief(tester, ticks: 10);
      await tester.ensureVisible(find.byKey(const Key('smart_test_add_btn')));
      await _pumpBrief(tester, ticks: 4);

      await tester.tap(find.byKey(const Key('smart_test_add_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('smart_mode_conveyance')));
      await _pumpBrief(tester, ticks: 14);
      await tester.tap(find.byKey(const Key('smart_mode_conveyance')));
      await _pumpBrief(tester, ticks: 2);
      expect(find.textContaining('smartctl -t conveyance'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('smart_wizard_save_btn')));
      await _pumpBrief(tester, ticks: 2);
      await tester.tap(find.byKey(const Key('smart_wizard_save_btn')));
      await _confirmDryRunDialog(tester);
      await _pumpUntilFound(tester, find.textContaining('运输 CONVEYANCE'));

      // 2. System (index 4) -> Security & 2FA -> TLS Certificates & ACME
      await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
      await _pumpUntilFound(tester, find.byKey(const Key('system_ops_tab_selector')));
      await tester.tap(find.byKey(const Key('system_nav_security')));
      await _pumpUntilFound(tester, find.byKey(const Key('tls_certs_card_header')));
      await _pumpUntilFound(tester, find.text('truenas_default'));
      expect(find.text('truenas_default'), findsOneWidget);
      expect(find.text('Cloudflare-HomeDNS'), findsOneWidget);

      // 3. System -> General & Diagnostics -> Live API Compatibility Matrix (no longer leaks in Client Preferences!)
      await tester.tap(find.byKey(const Key('system_nav_general')));
      await _pumpUntilFound(tester, find.byKey(const Key('general_settings_card')));
      await _pumpBrief(tester, ticks: 8);
      final headerEl =
          tester.element(find.byKey(const Key('api_compat_matrix_card_header')));
      ScaffoldMessenger.of(headerEl).clearSnackBars();
      final scrollableState = Scrollable.of(headerEl);
      scrollableState.position.jumpTo(scrollableState.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('api_compat_matrix_card_header')));
      await _pumpUntilFound(tester, find.byKey(const Key('api_compat_rescan_btn')));

      // 4. Simulate TrueNAS 28.0 breaking schema on vm.create -> Verify UI Auto-Lock on /virtualization!
      final compatVm = tester
          .element(find.byKey(const Key('api_compat_matrix_card_header')))
          .read<ApiCompatibilityViewModel>();
      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-28.0',
        liveMethods: {
          'vm.create': {
            'accepts': [
              {
                'type': 'object',
                'properties': {
                  'name': {'type': 'string'},
                  'new_required_v28_field': {'type': 'string'},
                },
                'required': ['name', 'new_required_v28_field'],
              },
            ],
          },
        },
      );
      await _pumpBrief(tester, ticks: 4);

      await tester.tap(find.byKey(const Key('desktop_nav_item_virtualization')));
      await _pumpUntilFound(tester, find.byKey(const Key('api_compat_lock_banner')));
      final createBtn = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('vm_create_btn')),
      );
      expect(createBtn.onPressed, isNull);
    } finally {
      FlutterError.onError = prevOnError;
      if (errors.isNotEmpty) {
        // ignore: avoid_print
        print('Desktop v1.1.0 FlutterErrors: ${errors.map((e) => e.exceptionAsString()).join('\n')}');
      }
      await _cleanupApp(tester);
    }
    expect(errors, isEmpty);
  });

  testWidgets('5. Mobile (412x915 EN) E2E: SMART card + TLS/ACME + API Matrix zero overflow', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final errors = <FlutterErrorDetails>[];
    final prevOnError = FlutterError.onError;
    FlutterError.onError = errors.add;
    try {
      await tester.pumpWidget(
        PoolDeckApp(
          formFactorOverride: UiFormFactor.mobile,
          vaultServiceOverride: InMemorySecureVaultService(),
          configVaultServiceOverride: InMemoryConfigVaultService(),
          discoveryServiceOverride: _IdleDiscoveryService(),
          initialLocale: const Locale('en'),
        ),
      );
      await _pumpUntilFound(tester, find.byKey(const Key('welcome_branch_try_demo')));
      await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
      await _pumpUntilFound(tester, find.byType(NavigationBar));
      await _pumpBrief(tester, ticks: 12);

      // Switch to Pro Mode, then verify Mobile Storage mounts standalone SmartSelfTestsCard!
      await tester.tap(find.byKey(const Key('mobile_workspace_mode_toggle')));
      await _pumpBrief(tester, ticks: 6);
      await tester.tap(find.text('Storage'));
      await _pumpUntilFound(tester, find.byKey(const Key('pool_capacity_bays_card_tank')));
      for (var i = 0; i < 6; i++) {
        if (find.byKey(const Key('smart_self_tests_card_header')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, -320));
        await _pumpBrief(tester, ticks: 3);
      }
      expect(find.byKey(const Key('smart_self_tests_card_header')), findsOneWidget);

      // System -> Security (TLS/ACME) & Pro Mode API Compat Diagnostics
      await tester.tap(find.text('System'));
      await _pumpUntilFound(tester, find.byKey(const Key('mobile_ops_security_btn')));
      await tester.tap(find.byKey(const Key('mobile_ops_security_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('tls_certs_card_header')));
      await tester.tap(find.byKey(const Key('mobile_ops_security_back_btn')));
      await _pumpBrief(tester, ticks: 18);

      await tester.ensureVisible(find.byKey(const Key('mobile_ops_general_btn')));
      await tester.tap(find.byKey(const Key('mobile_ops_general_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('general_settings_card')));
      for (var i = 0; i < 6; i++) {
        if (find.byKey(const Key('api_compat_matrix_card_header')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, -320));
        await _pumpBrief(tester, ticks: 3);
      }
      expect(find.byKey(const Key('api_compat_matrix_card_header')), findsOneWidget);
    } finally {
      FlutterError.onError = prevOnError;
      if (errors.isNotEmpty) {
        // ignore: avoid_print
        print('Mobile v1.1.0 FlutterErrors: ${errors.map((e) => e.exceptionAsString()).join('\n')}');
      }
      await _cleanupApp(tester);
    }
    expect(errors, isEmpty);
  });
}
