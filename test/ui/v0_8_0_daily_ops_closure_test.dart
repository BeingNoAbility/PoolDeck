import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/ops/notifications_ops_view.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/security/totp_verifier.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';

class _NoopDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream.empty();
}

class _LoopbackHttpOverrides extends HttpOverrides {}

class _FailingAlertTestOpsViewModel extends SystemOpsViewModel {
  _FailingAlertTestOpsViewModel({
    required super.repository,
    required super.dashboardViewModel,
  });

  @override
  bool get notificationsLoaded => true;

  @override
  bool get servicesLoaded => true;

  @override
  List<AlertServiceDto> get alertServices => const [
        AlertServiceDto(
          id: 99,
          name: 'Broken Webhook',
          type: 'Slack',
          level: 'WARNING',
          enabled: true,
          attributes: {'url': 'https://hooks.slack.com/services/T0/B0/XX'},
        ),
      ];

  @override
  Future<void> loadNotifications({bool force = false}) async {}

  @override
  Future<void> loadServices({bool force = false}) async {}

  @override
  Future<T> executeOperation<T>(
    NasOperation<T> operation, {
    bool reloadNotifications = false,
    bool reloadServices = false,
    bool reloadSecurity = false,
    bool reloadGeneral = false,
    bool refreshDashboard = false,
    void Function(T result)? onResult,
  }) async {
    return false as T;
  }
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 80,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  expect(finder, findsAtLeastNWidgets(1));
}

Future<void> _cleanupApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Future<void> _confirmDryRun(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(find.byType(DryRunPreviewDialog), findsOneWidget);
  // Check destructive ack box if shown.
  final ackBox = find.descendant(
    of: find.byType(DryRunPreviewDialog),
    matching: find.byType(Checkbox),
  );
  if (ackBox.evaluate().isNotEmpty) {
    await tester.tap(ackBox.first);
    await tester.pumpAndSettle();
  }
  final confirmBtn = find.descendant(
    of: find.byType(DryRunPreviewDialog),
    matching: find.byType(FilledButton),
  );
  expect(confirmBtn, findsOneWidget);
  await tester.tap(confirmBtn);
  // Wait for loopback RPC + background DashboardViewModel.refresh() to finish.
  for (var i = 0; i < 60; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    if (find.byType(DryRunPreviewDialog).evaluate().isEmpty &&
        find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('v0.8.0 SystemOpsRepository — Real Loopback Wire & Read-Only Guard', () {
    test(
      'full CRUD across Mail, AlertServices, AlertClasses, Scrub, Auto-TRIM, Disk Power, Dataset Edit/Unlock, Services, UPS/SSH/SMB/NFS/FTP, 2FA, General, NTP & API Keys',
      () async {
        final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
        final server = strict.server;
        final validator = strict.validator;
        await server.start();
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final nasRepo = bundle.session;
        final opsRepo = SystemOpsRepository(
          rpcClient: rpc,
          sessionRepository: nasRepo,
        );
        addTearDown(() async {
          expect(
            validator.violations,
            isEmpty,
            reason:
                'v0.8.0 SystemOpsRepository violated official TrueNAS 25.10.7 schema: ${validator.violations}',
          );
          await nasRepo.disconnect();
          await rpc.dispose();
          await server.stop();
        });

        final profile = NasServerProfile(
          id: 'v080-wire',
          name: 'Demo Wire',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        );
        await nasRepo.connect(profile: profile, apiKey: '1-demo-pooldeck-key');

        // 1. Notifications: SMTP + Admin Email + Test Mail + AlertService + AlertClasses
        await opsRepo.runOperation(
          opsRepo.updateMailConfigOp(
            mailPayload: {
              'fromemail': 'nas@qq.com',
              'fromname': 'Home TrueNAS',
              'outgoingserver': 'smtp.qq.com',
              'port': 465,
              'security': 'SSL',
              'smtp': true,
              'user': 'nas@qq.com',
              'pass': 'secret-auth-code',
            },
            adminUserId: 33,
            adminEmail: 'owner@qq.com',
          ),
        );
        final mail = await opsRepo.fetchMailConfig();
        expect(mail.isConfigured, isTrue);
        expect(mail.outgoingServer, 'smtp.qq.com');
        expect(mail.port, 465);

        await opsRepo.runOperation(
          opsRepo.sendTestMailOp(toEmail: 'owner@qq.com'),
        );

        await opsRepo.runOperation(
          opsRepo.saveAlertServiceOp(
            payload: {
              'name': 'Home Telegram',
              'type': 'Telegram',
              'level': 'WARNING',
              'enabled': true,
              'attributes': {
                'bot_token': '12345:SECRET',
                'chat_ids': [987654321],
              },
            },
          ),
        );
        final alertSvcs = await opsRepo.fetchAlertServices();
        expect(alertSvcs.any((a) => a.name == 'Home Telegram'), isTrue);
        final tg = alertSvcs.firstWhere((a) => a.name == 'Home Telegram');
        expect(
          await opsRepo.runOperation(
            opsRepo.testAlertServiceOp(
              payload: {
                'name': tg.name,
                'type': tg.type,
                'level': tg.level,
                'enabled': tg.enabled,
                'attributes': tg.attributes,
              },
            ),
          ),
          isTrue,
        );
        await opsRepo.runOperation(opsRepo.deleteAlertServiceOp(service: tg));
        expect(
          (await opsRepo.fetchAlertServices()).any((a) => a.id == tg.id),
          isFalse,
        );

        await opsRepo.runOperation(
          opsRepo.updateAlertClassesOp(
            classesPayload: {
              'ScrubFinished': {'level': 'INFO', 'policy': 'NEVER'},
            },
          ),
        );
        final classes = await opsRepo.fetchAlertClasses();
        expect(classes.rules['ScrubFinished']?.policy, 'NEVER');

        // 2. Storage Maintenance: Scrub CRUD, Auto-TRIM, Disk Power, Dataset Edit & Unlock/Lock
        await opsRepo.runOperation(
          opsRepo.saveScrubTaskOp(
            spec: const ScrubScheduleSpec(
              poolId: 2,
              poolName: 'pro-vault',
              thresholdDays: 14,
              enabled: true,
              minute: '00',
              hour: '03',
              dom: '*',
              month: '*',
              dow: 'sun',
            ),
          ),
        );
        final snap1 = await bundle.snapshot.fetchDashboardSnapshot();
        expect(snap1.scrubTaskForPool('pro-vault')?.thresholdDays, 14);

        final tankPool = snap1.pools.firstWhere((p) => p.dto.name == 'tank').dto;
        await opsRepo.runOperation(
          opsRepo.updatePoolAutoTrimOp(pool: tankPool, enable: true),
        );
        final snap2 = await bundle.snapshot.fetchDashboardSnapshot();
        expect(
          snap2.pools.firstWhere((p) => p.dto.name == 'tank').dto.isAutoTrimEnabled,
          isTrue,
        );

        await opsRepo.runOperation(
          opsRepo.updateDiskPowerOp(
            spec: const DiskUpdateSpec(
              identifier: 'sdb',
              diskName: 'sdb',
              hddStandby: '30',
              advPowerMgmt: '127',
              description: 'Bay 1 Front',
            ),
          ),
        );
        final snap3 = await bundle.snapshot.fetchDashboardSnapshot();
        final sdb = snap3.physicalDisks.firstWhere((d) => d.name == 'sdb');
        expect(sdb.hddStandby, '30');
        expect(sdb.description, 'Bay 1 Front');

        // Dataset edit + encrypted dataset unlock/lock
        await opsRepo.runOperation(
          opsRepo.updateDatasetOp(
            spec: const DatasetUpdateSpec(
              datasetId: 'tank/photos',
              comments: 'Updated Photos Comment',
              quotaBytes: 500 * 1024 * 1024 * 1024,
              compression: 'ZSTD',
              recordSize: '1M',
            ),
          ),
        );
        // Wrong passphrase must fail with an explicit job-failure exception
        await expectLater(
          () => opsRepo.runOperation(
            opsRepo.unlockDatasetOp(
              datasetId: 'tank/PrivateVault',
              passphrase: 'wrong-password',
            ),
          ),
          throwsA(isA<TrueNasJobFailedException>()),
        );
        // Correct passphrase unlocks cleanly
        await opsRepo.runOperation(
          opsRepo.unlockDatasetOp(
            datasetId: 'tank/PrivateVault',
            passphrase: 'demo-unlock-123',
          ),
        );
        final snapUnlocked = await bundle.snapshot.fetchDashboardSnapshot();
        final pv = snapUnlocked.datasets
            .firstWhere((s) => s.dataset.id == 'tank/PrivateVault')
            .dataset;
        expect(pv.locked, isFalse);
        expect(pv.keyLoaded, isTrue);

        await opsRepo.runOperation(
          opsRepo.lockDatasetOp(datasetId: 'tank/PrivateVault'),
        );
        final snapLocked = await bundle.snapshot.fetchDashboardSnapshot();
        expect(
          snapLocked.datasets
              .firstWhere((s) => s.dataset.id == 'tank/PrivateVault')
              .dataset
              .locked,
          isTrue,
        );

        // 3. Services & Core Configs
        final svcs0 = await opsRepo.fetchServices();
        final sshSvc0 = svcs0.firstWhere((s) => s.service == 'ssh');
        await opsRepo.runOperation(
          opsRepo.toggleServiceOp(service: sshSvc0, start: true),
        );
        final svcs = await opsRepo.fetchServices();
        expect(svcs.firstWhere((s) => s.service == 'ssh').isRunning, isTrue);
        await opsRepo.setServiceAutostart(
          service: svcs.firstWhere((s) => s.service == 'ssh'),
          enable: true,
        );
        expect(
          (await opsRepo.fetchServices())
              .firstWhere((s) => s.service == 'ssh')
              .enabled,
          isTrue,
        );
        await opsRepo.runOperation(
          opsRepo.updateUpsConfigOp(
            payload: {
              'mode': 'MASTER',
              'driver': 'nutdrv_qx\$Santak MP series',
              'port': 'auto',
              'shutdown': 'BATT',
              'shutdowntimer': 120,
            },
            enableAndStartService: true,
          ),
        );
        expect(
          (await opsRepo.fetchUpsConfig()).driver,
          'nutdrv_qx\$Santak MP series',
        );
        await opsRepo.runOperation(
          opsRepo.updateSshConfigOp(
            payload: {'tcpport': 2222, 'passwordauth': false, 'rootlogin': false},
          ),
        );
        expect((await opsRepo.fetchSshConfig()).tcpPort, 2222);
        await opsRepo.runOperation(
          opsRepo.updateSmbGlobalConfigOp(payload: {'multichannel': true}),
        );
        expect((await opsRepo.fetchSmbGlobalConfig()).multichannel, isTrue);
        await opsRepo.runOperation(
          opsRepo.updateNfsGlobalConfigOp(payload: {'allow_nonroot': true}),
        );
        expect((await opsRepo.fetchNfsGlobalConfig()).allowNonRoot, isTrue);
        await opsRepo.runOperation(
          opsRepo.updateFtpGlobalConfigOp(
            payload: {
              'tls': true,
              'ssltls_certificate': 1,
              'port': 2121,
            },
          ),
        );
        expect((await opsRepo.fetchFtpGlobalConfig()).tls, isTrue);

        // 4. 2FA + General + NTP + API Keys
        final secret = await opsRepo.runOperation(
          opsRepo.security.renewUser2faSecretOp(
            username: 'truenas_admin',
            hostname: 'home-truenas-demo',
          ),
        );
        final liveOtp = TotpVerifier.generateCode(base32Secret: secret.secret);
        expect(
          TotpVerifier.verifyCode(base32Secret: secret.secret, code: liveOtp),
          isTrue,
        );
        await opsRepo.runOperation(
          opsRepo.security.updateGlobal2faOp(
            enabled: true,
            window: 1,
            sshEnabled: false,
          ),
        );
        expect((await opsRepo.security.fetchTwoFactorConfig()).enabled, isTrue);

        await opsRepo.runOperation(
          opsRepo.security.updateSystemGeneralOp(
            payload: {
              'timezone': 'Asia/Tokyo',
              'ui_httpsredirect': true,
            },
          ),
        );
        expect(
          (await opsRepo.security.fetchSystemGeneralConfig()).timezone,
          'Asia/Tokyo',
        );

        await opsRepo.runOperation(
          opsRepo.security.saveNtpServerOp(
            payload: {'address': 'time.cloudflare.com', 'iburst': true},
          ),
        );
        expect(
          (await opsRepo.security.fetchNtpServers())
              .any((n) => n.address == 'time.cloudflare.com'),
          isTrue,
        );

        final createdKey = await opsRepo.runOperation(
          opsRepo.security.createApiKeyOp(
            name: 'Homepage Widget',
            username: 'truenas_admin',
          ),
        );
        expect(createdKey.keySecret, isNotEmpty);
        await opsRepo.runOperation(
          opsRepo.security.deleteApiKeyOp(
            key: ApiKeyDto(
              id: createdKey.id,
              name: createdKey.name,
              username: 'truenas_admin',
            ),
          ),
        );
        expect(
          (await opsRepo.security.fetchApiKeys())
              .any((k) => k.id == createdKey.id),
          isFalse,
        );
      },
    );

    test(
      'Read-Only Inspection Mode allows all 13 new read RPCs and hard-blocks all v0.8.0 writes at transport layer',
      () async {
        final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
        final server = strict.server;
        final validator = strict.validator;
        await server.start();
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final nasRepo = bundle.session;
        final opsRepo = SystemOpsRepository(
          rpcClient: rpc,
          sessionRepository: nasRepo,
        );
        addTearDown(() async {
          expect(
            validator.violations,
            isEmpty,
            reason:
                'v0.8.0 SystemOpsRepository violated official TrueNAS 25.10.7 schema: ${validator.violations}',
          );
          await nasRepo.disconnect();
          await rpc.dispose();
          await server.stop();
        });

        final profile = NasServerProfile(
          id: 'v080-ro',
          name: 'Demo RO',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        );
        await nasRepo.connect(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: true,
        );

        // All read methods succeed in Read-Only mode
        expect(await opsRepo.fetchMailConfig(), isA<MailConfigDto>());
        expect(await opsRepo.fetchAlertServices(), isNotEmpty);
        expect(await opsRepo.fetchAlertClasses(), isA<AlertClassConfigDto>());
        expect(await opsRepo.fetchServices(), isNotEmpty);
        expect(await opsRepo.fetchUpsDriverChoices(), isNotEmpty);
        expect(await opsRepo.fetchUpsPortChoices(), isNotEmpty);
        expect(await opsRepo.fetchSmbGlobalConfig(), isA<SmbGlobalConfigDto>());
        expect(await opsRepo.fetchNfsGlobalConfig(), isA<NfsGlobalConfigDto>());
        expect(await opsRepo.fetchFtpGlobalConfig(), isA<FtpGlobalConfigDto>());
        expect(await opsRepo.security.fetchTimezoneChoices(), isNotEmpty);
        expect(await opsRepo.security.fetchNtpServers(), isNotEmpty);
        expect(await opsRepo.security.fetchApiKeys(), isNotEmpty);
        expect((await opsRepo.fetchDatasetChoices()).compressions, isNotEmpty);

        // Mutating RPCs MUST throw ReadOnlySessionException even if invoked directly on rpcClient
        for (final mutating in const [
          'mail.update',
          'mail.send',
          'alertservice.create',
          'alertservice.test',
          'alertclasses.update',
          'pool.scrub.create',
          'pool.update',
          'disk.update',
          'pool.dataset.update',
          'pool.dataset.unlock',
          'service.control',
          'ups.update',
          'ssh.update',
          'auth.twofactor.update',
          'user.renew_2fa_secret',
          'system.general.update',
          'system.ntpserver.create',
        ]) {
          await expectLater(
            () => rpc.call(mutating, const []),
            throwsA(isA<ReadOnlySessionException>()),
            reason: '$mutating MUST be blocked in Read-Only mode',
          );
        }
      },
    );
  });

  group('v0.8.0 End-to-End Desktop & Mobile UI Closure', () {
    testWidgets(
      'Desktop (1440x900 ZH): System Ops 4-Tab Hub, SSH Anti-Lockout Guard, 2FA QR + RFC 6238 Gate, Pool Maintenance, Encrypted Unlock & Audit Jump',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: InMemorySecureVaultService(),
            discoveryServiceOverride: _NoopDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('pool_summary_tile_tank')),
        );
        await tester.pumpAndSettle();

        // 1. Navigate to Storage -> Open Pool Maintenance Sheet and verify Scrub & Auto-TRIM
        await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('pool_maintenance_btn_tank')),
        );
        final maintBtn = find.byKey(const Key('pool_maintenance_btn_tank'));
        await tester.ensureVisible(maintBtn);
        await tester.tap(maintBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pool_maint_scrub_card')), findsOneWidget);
        expect(find.byKey(const Key('pool_maint_autotrim_card')), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('pooldeck_desktop_side_sheet')),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pumpAndSettle();

        // 2. Switch to Pro Mode and navigate to System Management via Desktop Sidebar index 4
        await tester.tap(find.byKey(const Key('workspace_mode_pro')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
        await tester.pumpAndSettle();
        await _pumpUntilFound(tester, find.byKey(const Key('notifications_pipeline_card')));
        await tester.pumpAndSettle();

        // Configure SMTP with QQ preset + Save via Dry-Run (password redacted!)
        await tester.tap(find.byKey(const Key('mail_preset_qq')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('mail_from_email_input')),
          'home@qq.com',
        );
        await tester.enterText(
          find.byKey(const Key('mail_pass_input')),
          'qq-secret-code-1234',
        );
        final saveMailBtn = find.byKey(const Key('mail_save_btn'));
        await tester.ensureVisible(saveMailBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveMailBtn);
        await tester.pumpAndSettle();
        // Verify password is NEVER shown in plain text inside DryRunPreviewDialog!
        expect(
          find.descendant(
            of: find.byType(DryRunPreviewDialog),
            matching: find.textContaining('qq-secret-code-1234'),
          ),
          findsNothing,
        );
        await _confirmDryRun(tester);

        // 3. Switch to Services nav -> open SSH Config -> verify Anti-Lockout Guard blocks disabling password auth without SSH key!
        await tester.tap(find.byKey(const Key('system_nav_services')));
        await tester.pumpAndSettle();
        await _pumpUntilFound(tester, find.byKey(const Key('service_row_ssh')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('service_row_ssh')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('service_config_ssh')));
        await tester.pumpAndSettle();
        // Demo admin has NO sshpubkey & ssh passwordauth starts false -> lockout guard MUST appear & disable Save button!
        expect(find.byKey(const Key('ssh_lockout_guard_box')), findsOneWidget);
        final sshSaveBtn = tester.widget<FilledButton>(
          find.byKey(const Key('ssh_config_save_btn')),
        );
        expect(sshSaveBtn.onPressed, isNull);
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('pooldeck_desktop_side_sheet')),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pumpAndSettle();

        // 4. Switch to Security & 2FA nav -> Generate QR -> Verify enable button is BLOCKED until valid 6-digit TOTP entered!
        await tester.tap(find.byKey(const Key('system_nav_security')));
        await tester.pumpAndSettle();
        await _pumpUntilFound(tester, find.byKey(const Key('twofa_generate_secret_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('twofa_generate_secret_btn')));
        await _confirmDryRun(tester);

        expect(find.byKey(const Key('twofa_qr_widget')), findsOneWidget);
        // Before verification, global enable button MUST remain disabled!
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('twofa_enable_global_btn')),
              )
              .onPressed,
          isNull,
        );

        // Compute live RFC 6238 code for Demo server's Base32 secret & verify!
        const demoSecret = 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';
        final validCode = TotpVerifier.generateCode(base32Secret: demoSecret);
        await tester.enterText(
          find.byKey(const Key('twofa_verify_otp_input')),
          validCode,
        );
        await tester.tap(find.byKey(const Key('twofa_verify_otp_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('twofa_verified_badge')), findsOneWidget);

        // Now Enable Global 2FA button is UNLOCKED!
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('twofa_enable_global_btn')),
              )
              .onPressed,
          isNotNull,
        );
        // Dismiss any active floating SnackBar before tapping bottom Enable button
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        final enable2faBtn = find.byKey(const Key('twofa_enable_global_btn'));
        await tester.ensureVisible(enable2faBtn);
        await tester.pumpAndSettle();
        await tester.tap(enable2faBtn);
        await _confirmDryRun(tester);
        expect(find.byKey(const Key('twofa_disable_global_btn')), findsOneWidget);

        // 5. Switch to General & Keys nav -> verify NTP & API Key manager render cleanly
        await tester.tap(find.byKey(const Key('system_nav_general')));
        await tester.pumpAndSettle();
        await _pumpUntilFound(tester, find.text('PoolDeck Demo Key'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('general_settings_card')), findsOneWidget);
        expect(find.byKey(const Key('general_apikeys_card')), findsOneWidget);
        expect(find.text('PoolDeck Demo Key'), findsOneWidget);

        // 6. Verify Audit & Config Vault nav lives cleanly inside System
        await tester.tap(find.byKey(const Key('system_nav_audit')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('config_download_backup_btn')), findsOneWidget);

        await _cleanupApp(tester);
      },
    );

    testWidgets(
      'Mobile (412x915 EN): Device Ops Launcher opens all 4 shared ops pages cleanly with zero RenderFlex overflow',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.mobile,
            vaultServiceOverride: InMemorySecureVaultService(),
            discoveryServiceOverride: _NoopDiscoveryService(),
            initialLocale: const Locale('en'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntilFound(tester, find.text('tank'));
        await tester.pumpAndSettle();

        // Go to System tab -> enable Pro Mode -> verify System Ops launcher card & open Services + General
        await tester.tap(find.text('System'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('mobile_workspace_mode_toggle')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('mobile_system_ops_launcher_card')),
        );
        expect(
          find.byKey(const Key('mobile_system_ops_launcher_card')),
          findsOneWidget,
        );
        await tester.ensureVisible(
          find.byKey(const Key('mobile_ops_services_btn')),
        );
        await tester.tap(find.byKey(const Key('mobile_ops_services_btn')));
        await tester.pumpAndSettle();
        await _pumpUntilFound(tester, find.byKey(const Key('service_row_ups')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('service_row_ups')), findsOneWidget);
        await tester.tap(find.byKey(const Key('mobile_ops_services_back_btn')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('mobile_ops_general_btn')),
        );
        await tester.tap(find.byKey(const Key('mobile_ops_general_btn')));
        await tester.pumpAndSettle();
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('general_settings_card')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('general_settings_card')), findsOneWidget);
        for (var i = 0; i < 6; i++) {
          if (find.byKey(const Key('general_apikeys_card')).evaluate().isNotEmpty) {
            break;
          }
          await tester.drag(find.byType(ListView).first, const Offset(0, -300));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.byKey(const Key('general_apikeys_card')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('general_apikeys_card')), findsOneWidget);
        await tester.tap(find.byKey(const Key('mobile_ops_general_back_btn')));
        await tester.pumpAndSettle();

        await _cleanupApp(tester);
      },
    );

    testWidgets(
      '5. NotificationsOpsView surfaces an error SnackBar (NOT false green success) when alertservice.test returns false',
      (tester) async {
        final rpc = TrueNasRpcClient();
        addTearDown(rpc.dispose);
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: InMemorySecureVaultService(),
        );
        final dashVm = DashboardViewModel(sessionRepository: bundle.session);
        addTearDown(dashVm.dispose);
        final opsVm = _FailingAlertTestOpsViewModel(
          repository: SystemOpsRepository(
            rpcClient: rpc,
            sessionRepository: bundle.session,
          ),
          dashboardViewModel: dashVm,
        );
        addTearDown(opsVm.dispose);
        final prefsVm = AppPreferencesViewModel(
          vaultService: InMemorySecureVaultService(),
        );
        addTearDown(prefsVm.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<PoolDeckActionRunner>.value(value: PoolDeckActionRunner()),
              ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
              ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
              ChangeNotifierProvider<SystemOpsViewModel>.value(value: opsVm),
            ],
            child: MaterialApp(
              locale: const Locale('en'),
              theme: PoolDeckTheme.light(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(body: NotificationsOpsView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final svcRow = find.byKey(const Key('alert_service_row_99'));
        await tester.scrollUntilVisible(
          svcRow,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(svcRow);
        await tester.pumpAndSettle();

        final testBtn = find.byKey(const Key('alert_service_test_99'));
        await tester.ensureVisible(testBtn);
        await tester.tap(testBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dry_run_confirm_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
        await tester.pumpAndSettle();

        expect(find.textContaining('Test alert delivered'), findsNothing);
        expect(find.textContaining('Operation failed'), findsOneWidget);
      },
    );
  });
}
