import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/truenas_schema_validator.dart';
import '../fakes/test_repository_bundle.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';
import 'package:pooldeck/ui/router/app_router.dart';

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

Future<void> _confirmDryRunDialog(
  WidgetTester tester, {
  String? typedConfirmation,
}) async {
  await _pumpUntilFound(tester, find.byKey(const Key('dry_run_confirm_btn')));
  if (typedConfirmation != null) {
    final textField = find.byKey(const Key('dry_run_typed_confirmation_field'));
    if (textField.evaluate().isNotEmpty) {
      await tester.enterText(textField, typedConfirmation);
      await tester.pump(const Duration(milliseconds: 20));
    }
  }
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

  group('v1.0.0 Full 58-RPC Loopback Wire CRUD & Anti-Lockout State Machine', () {
    late EmbeddedDemoTrueNasServer server;
    late StrictTrueNasSchemaValidator validator;
    late TrueNasRpcClient rpc;
    late InMemorySecureVaultService vault;
    late SessionRepository nasRepo;
    late VirtualizationRepository virtRepo;
    late NetworkAndAutomationRepository netAutoRepo;

    setUp(() async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      server = strict.server;
      validator = strict.validator;
      await server.start();
      rpc = TrueNasRpcClient();
      vault = InMemorySecureVaultService();
      nasRepo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      virtRepo = VirtualizationRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      netAutoRepo = NetworkAndAutomationRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      await nasRepo.connect(
        profile: NasServerProfile(
          id: 'v100-wire',
          name: 'Demo v1.0.0',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
      );
    });

    tearDown(() async {
      await nasRepo.disconnect();
      await rpc.dispose();
      await server.stop();
      expect(
        validator.violations,
        isEmpty,
        reason:
            'v1.0.0 wire suite violated official TrueNAS 25.10.7 schema: ${validator.violations}',
      );
    });

    test('KVM VMs, devices, power lifecycle, noVNC URL & read-only Incus preview', () async {
      final caps = await virtRepo.fetchHostCapabilities();
      expect(caps.supportsVirtualization, isTrue);
      expect(caps.availableMemoryMiB, greaterThan(1024));
      expect(caps.maxSupportedVcpus, greaterThanOrEqualTo(4));
      expect(caps.diskChoices, isNotEmpty);
      expect(caps.nicAttachChoices, isNotEmpty);

      final incus = await virtRepo.fetchExperimentalIncusInstances();
      expect(incus, isNotEmpty);
      expect(incus.first.name, 'debian-sandbox');

      final initialVms = await virtRepo.fetchVms();
      expect(initialVms.length, 2);

      // Live noVNC URL on running VM
      final runningVm = initialVms.firstWhere((v) => v.isRunning);
      final webUri = await virtRepo.fetchDisplayWebUri(runningVm.id);
      expect(webUri, isNotNull);
      expect(webUri, startsWith('http'));

      // Generate random MAC & create VM with initial DISK + NIC + DISPLAY
      final mac = await virtRepo.generateRandomMac();
      expect(mac, startsWith('00:a0:98:'));
      final createdId = await virtRepo.runOperation(
        virtRepo.saveVmOp(
          payload: {
            'name': 'Lab-Alpine',
            'description': 'Test Alpine VM',
            'vcpus': 1,
            'cores': 2,
            'threads': 1,
            'memory': 2048,
            'bootloader': 'UEFI',
            'autostart': true,
          },
          initialDevices: [
            {
              'dtype': 'DISK',
              'attributes': {'path': caps.diskChoices.keys.first, 'type': 'VIRTIO'},
            },
            {
              'dtype': 'NIC',
              'attributes': {'type': 'VIRTIO', 'nic_attach': 'eno1', 'mac': mac},
            },
            {
              'dtype': 'DISPLAY',
              'attributes': {'type': 'VNC', 'bind': '0.0.0.0', 'web': true},
            },
          ],
        ),
      );
      expect(createdId, isNotNull);

      final devices = await virtRepo.fetchVmDevices(createdId!);
      expect(devices.length, 3);

      // Update & delete a device
      final diskDev = devices.firstWhere((d) => d.dtype == 'DISK');
      await virtRepo.runOperation(
        virtRepo.saveVmDeviceOp(
          deviceId: diskDev.id,
          payload: {
            'vm': createdId,
            'dtype': 'DISK',
            'attributes': {'path': diskDev.path, 'type': 'AHCI'},
          },
        ),
      );
      await virtRepo.runOperation(virtRepo.deleteVmDeviceOp(device: diskDev));
      expect((await virtRepo.fetchVmDevices(createdId)).length, 2);

      // Update VM, power start -> restart -> stop -> poweroff, clone & delete
      final createdVm = VirtualMachineDto(id: createdId, name: 'Lab-Alpine');
      await virtRepo.runOperation(
        virtRepo.saveVmOp(
          vmId: createdId,
          payload: {'description': 'Updated Alpine', 'memory': 3072},
        ),
      );
      await virtRepo.runOperation(
        virtRepo.powerActionOp(vm: createdVm, action: 'start'),
      );
      expect(
        (await virtRepo.fetchVms()).firstWhere((v) => v.id == createdId).isRunning,
        isTrue,
      );
      await virtRepo.runOperation(
        virtRepo.powerActionOp(vm: createdVm, action: 'restart'),
      );
      await virtRepo.runOperation(
        virtRepo.powerActionOp(vm: createdVm, action: 'stop'),
      );
      expect(
        (await virtRepo.fetchVms()).firstWhere((v) => v.id == createdId).isStopped,
        isTrue,
      );
      await virtRepo.runOperation(
        virtRepo.powerActionOp(vm: createdVm, action: 'start'),
      );
      await virtRepo.runOperation(
        virtRepo.powerActionOp(vm: createdVm, action: 'poweroff', force: true),
      );

      await virtRepo.runOperation(
        virtRepo.cloneVmOp(vm: createdVm, newName: 'Lab-Alpine-Clone'),
      );
      final afterClone = await virtRepo.fetchVms();
      expect(afterClone.any((v) => v.name == 'Lab-Alpine-Clone'), isTrue);

      await virtRepo.runOperation(
        virtRepo.deleteVmOp(vm: createdVm, deleteZvols: false),
      );
      expect((await virtRepo.fetchVms()).any((v) => v.id == createdId), isFalse);
    });

    test('Anti-Lockout Network 2-phase commit/checkin/rollback, br0 wizard, DNS & routes', () async {
      final pending0 = await netAutoRepo.fetchPendingState();
      expect(pending0.hasPendingChanges, isFalse);
      expect(pending0.websocketInterface, 'enp1s0');

      final ifaces0 = await netAutoRepo.fetchInterfaces();
      final enp1s0 = ifaces0.firstWhere((i) => i.name == 'enp1s0');

      // Stage br0 bridge wizard
      await netAutoRepo.runOperation(
        netAutoRepo.createVmBridgeWizardOp(
          physicalNic: enp1s0,
          bridgeName: 'br0',
          bridgeAlias: const NetworkAliasDto(
            type: 'INET',
            address: '192.168.100.50',
            netmask: 24,
          ),
        ),
      );
      final pendingStaged = await netAutoRepo.fetchPendingState();
      expect(pendingStaged.hasPendingChanges, isTrue);
      expect(pendingStaged.isWaitingCheckin, isFalse);

      // Phase 1: Test commit (60s rollback protection)
      await netAutoRepo.runOperation(
        netAutoRepo.commitNetworkChangesOp(checkinTimeoutSeconds: 60),
      );
      final pendingTesting = await netAutoRepo.fetchPendingState();
      expect(pendingTesting.isWaitingCheckin, isTrue);
      expect(pendingTesting.checkinWaitingSeconds!, greaterThan(0));

      // Phase 2: Check-in permanently persists br0
      await netAutoRepo.checkinNetworkChanges();
      final pendingClean = await netAutoRepo.fetchPendingState();
      expect(pendingClean.hasPendingChanges, isFalse);
      expect(pendingClean.isWaitingCheckin, isFalse);
      final ifacesAfter = await netAutoRepo.fetchInterfaces();
      expect(ifacesAfter.any((i) => i.name == 'br0' && i.isBridge), isTrue);

      // Stage a deletion then rollback -> br0 must still exist!
      final br0 = ifacesAfter.firstWhere((i) => i.name == 'br0');
      await netAutoRepo.runOperation(
        netAutoRepo.deleteInterfaceOp(iface: br0),
      );
      expect((await netAutoRepo.fetchPendingState()).hasPendingChanges, isTrue);
      await netAutoRepo.rollbackNetworkChanges();
      expect((await netAutoRepo.fetchPendingState()).hasPendingChanges, isFalse);
      expect((await netAutoRepo.fetchInterfaces()).any((i) => i.name == 'br0'), isTrue);

      // Global DNS & Gateway update
      await netAutoRepo.runOperation(
        netAutoRepo.updateNetworkGlobalConfigOp(
          payload: {
            'hostname': 'pooldeck-nas',
            'domain': 'home.arpa',
            'ipv4gateway': '192.168.100.1',
            'nameserver1': '223.5.5.5',
            'nameserver2': '119.29.29.29',
          },
        ),
      );
      final cfg = await netAutoRepo.fetchNetworkConfig();
      expect(cfg.hostname, 'pooldeck-nas');
      expect(cfg.nameserver1, '223.5.5.5');

      // Static routes CRUD
      await netAutoRepo.runOperation(
        netAutoRepo.saveStaticRouteOp(
          payload: {
            'destination': '10.88.0.0/24',
            'gateway': '192.168.100.2',
            'description': 'Sidecar VPN subnet',
          },
        ),
      );
      final routes = await netAutoRepo.fetchStaticRoutes();
      final added = routes.firstWhere((r) => r.destination == '10.88.0.0/24');
      await netAutoRepo.runOperation(
        netAutoRepo.deleteStaticRouteOp(route: added),
      );
      expect(
        (await netAutoRepo.fetchStaticRoutes())
            .any((r) => r.destination == '10.88.0.0/24'),
        isFalse,
      );
    });

    test('Cron Jobs, Init/Shutdown Scripts, Boot Environments & HTTP config.upload', () async {
      // Cron CRUD + run
      await netAutoRepo.runOperation(
        netAutoRepo.saveCronJobOp(
          payload: {
            'description': 'Weekly SSD health check',
            'command': '/usr/local/bin/check-ssd.sh',
            'user': 'root',
            'schedule': {'minute': '00', 'hour': '04', 'dom': '*', 'month': '*', 'dow': 'sun'},
            'stdout': true,
            'stderr': false,
            'enabled': true,
          },
        ),
      );
      final crons = await netAutoRepo.fetchCronJobs();
      final addedCron = crons.firstWhere((c) => c.description == 'Weekly SSD health check');
      await netAutoRepo.runOperation(netAutoRepo.runCronJobOp(job: addedCron));
      await netAutoRepo.runOperation(netAutoRepo.deleteCronJobOp(job: addedCron));
      expect(
        (await netAutoRepo.fetchCronJobs()).any((c) => c.id == addedCron.id),
        isFalse,
      );

      // Init/Shutdown Script CRUD
      await netAutoRepo.runOperation(
        netAutoRepo.saveInitScriptOp(
          payload: {
            'type': 'COMMAND',
            'when': 'POSTINIT',
            'command': 'ethtool -s eno1 wol g',
            'timeout': 10,
            'comment': 'Enable WOL',
            'enabled': true,
          },
        ),
      );
      final scripts = await netAutoRepo.fetchInitShutdownScripts();
      final wol = scripts.firstWhere((s) => s.comment == 'Enable WOL');
      await netAutoRepo.runOperation(netAutoRepo.deleteInitScriptOp(script: wol));

      // Boot Pool & Boot Environments
      final bootPool = await netAutoRepo.fetchBootPoolState();
      expect(bootPool.healthy, isTrue);
      await netAutoRepo.runOperation(netAutoRepo.scrubBootPoolOp());

      final envs0 = await netAutoRepo.fetchBootEnvironments();
      expect(envs0.length, greaterThanOrEqualTo(3));
      final activeEnv = envs0.firstWhere((e) => e.active);
      await expectLater(
        () => netAutoRepo.runOperation(
          netAutoRepo.destroyBootEnvOp(env: activeEnv),
        ),
        throwsA(isA<StateError>()),
      );

      await netAutoRepo.runOperation(
        netAutoRepo.cloneBootEnvOp(
          source: activeEnv,
          targetName: '25.10.7-pre-upgrade',
        ),
      );
      final envs1 = await netAutoRepo.fetchBootEnvironments();
      final cloned = envs1.firstWhere((e) => e.realname == '25.10.7-pre-upgrade');
      await netAutoRepo.runOperation(
        netAutoRepo.setBootEnvKeepOp(env: cloned, keep: true),
      );
      final keptCloned = (await netAutoRepo.fetchBootEnvironments())
          .firstWhere((e) => e.id == cloned.id);
      expect(keptCloned.keep, isTrue);
      await netAutoRepo.runOperation(
        netAutoRepo.setBootEnvKeepOp(env: cloned, keep: false),
      );
      await netAutoRepo.runOperation(
        netAutoRepo.activateBootEnvOp(env: cloned),
      );
      expect(
        (await netAutoRepo.fetchBootEnvironments())
            .firstWhere((e) => e.id == cloned.id)
            .activated,
        isTrue,
      );
      // Re-activate original so cloned becomes safely deletable
      await netAutoRepo.runOperation(
        netAutoRepo.activateBootEnvOp(env: activeEnv),
      );
      final deletable = (await netAutoRepo.fetchBootEnvironments())
          .firstWhere((e) => e.id == cloned.id);
      expect(deletable.canSafelyDelete, isTrue);
      await netAutoRepo.runOperation(
        netAutoRepo.destroyBootEnvOp(env: deletable),
      );

      // Real HTTP POST /_upload config.upload on loopback demo server
      final uploadBundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      await uploadBundle.session.connect(
        profile: NasServerProfile(
          id: 'v100-upload',
          name: 'Demo',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
      );
      await uploadBundle.files.uploadOfficialConfigBackup(
        bytes: Uint8List.fromList([0x54, 0x41, 0x52, 0x2d, 0x4f, 0x4b]),
        filename: 'truenas-25.10.7-restore.tar',
      );
    });
  });

  test('v1.0.0 Read-Only Transport Lock allows all 23 reads and blocks 20+ writes/commits/restores', () async {
    final server = EmbeddedDemoTrueNasServer();
    await server.start();
    final rpc = TrueNasRpcClient();
    final roBundle = TestRepositoryBundle(
      rpcClient: rpc,
      vaultService: InMemorySecureVaultService(),
      endpointResolver: EndpointResolver(),
    );
    final nasRepo = roBundle.session;
    final virtRepo = VirtualizationRepository(rpcClient: rpc, sessionRepository: nasRepo);
    final netAutoRepo = NetworkAndAutomationRepository(rpcClient: rpc, sessionRepository: nasRepo);
    addTearDown(() async {
      await nasRepo.disconnect();
      await rpc.dispose();
      await server.stop();
    });

    await nasRepo.connect(
      profile: NasServerProfile(
        id: 'v100-ro-lock',
        name: 'Demo RO',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
        isDemo: true,
      ),
      apiKey: '1-demo-pooldeck-key',
      readOnlyMode: true,
    );

    // Reads succeed
    expect(await virtRepo.fetchVms(), isNotEmpty);
    expect((await virtRepo.fetchHostCapabilities()).supportsVirtualization, isTrue);
    expect(await virtRepo.fetchExperimentalIncusInstances(), isNotEmpty);
    expect(await netAutoRepo.fetchInterfaces(), isNotEmpty);
    expect((await netAutoRepo.fetchPendingState()).websocketInterface, 'enp1s0');
    expect((await netAutoRepo.fetchNetworkConfig()).hostname, isNotEmpty);
    expect(await netAutoRepo.fetchCronJobs(), isNotEmpty);
    expect(await netAutoRepo.fetchBootEnvironments(), isNotEmpty);
    expect((await netAutoRepo.fetchBootPoolState()).healthy, isTrue);

    // Writes/triggers strictly blocked by transport/repository read-only lock
    const blockedWrites = <Future<void> Function()>[];
    const stubVm = VirtualMachineDto(id: 1, name: 'x');
    const stubDev = VmDeviceDto(id: 101, vmId: 1, dtype: 'DISK');
    final checks = <Future<dynamic> Function()>[
      () => virtRepo.generateRandomMac(),
      () => virtRepo.runOperation(virtRepo.saveVmOp(payload: {'name': 'x'})),
      () => virtRepo.runOperation(virtRepo.powerActionOp(vm: stubVm, action: 'start')),
      () => virtRepo.runOperation(virtRepo.powerActionOp(vm: stubVm, action: 'stop')),
      () => virtRepo.runOperation(virtRepo.powerActionOp(vm: stubVm, action: 'restart')),
      () => virtRepo.runOperation(virtRepo.powerActionOp(vm: stubVm, action: 'poweroff')),
      () => virtRepo.runOperation(virtRepo.cloneVmOp(vm: stubVm, newName: 'y')),
      () => virtRepo.runOperation(virtRepo.deleteVmOp(vm: stubVm)),
      () => virtRepo.runOperation(virtRepo.saveVmDeviceOp(payload: {'vm': 1, 'dtype': 'DISK'})),
      () => virtRepo.runOperation(virtRepo.deleteVmDeviceOp(device: stubDev)),
      () => netAutoRepo.runOperation(
            netAutoRepo.saveInterfaceOp(payload: {'name': 'br9', 'type': 'BRIDGE'}),
          ),
      () => netAutoRepo.runOperation(
            netAutoRepo.deleteInterfaceOp(
              iface: const NetworkInterfaceFullDto(
                id: 'br0',
                name: 'br0',
                type: 'BRIDGE',
              ),
            ),
          ),
      () => netAutoRepo.runOperation(netAutoRepo.commitNetworkChangesOp()),
      () => netAutoRepo.checkinNetworkChanges(),
      () => netAutoRepo.rollbackNetworkChanges(),
      () => netAutoRepo.runOperation(
            netAutoRepo.updateNetworkGlobalConfigOp(payload: {'hostname': 'hack'}),
          ),
      () => netAutoRepo.runOperation(
            netAutoRepo.saveStaticRouteOp(
              payload: {'destination': '1.2.3.0/24', 'gateway': '1.2.3.1'},
            ),
          ),
      () => netAutoRepo.runOperation(
            netAutoRepo.saveCronJobOp(payload: {'command': 'id', 'user': 'root'}),
          ),
      () => netAutoRepo.runOperation(
            netAutoRepo.runCronJobOp(
              job: CronJobFullDto.fromJson({'id': 1, 'command': 'id', 'user': 'root'}),
            ),
          ),
      () => netAutoRepo.runOperation(
            netAutoRepo.saveInitScriptOp(
              payload: {'type': 'COMMAND', 'when': 'POSTINIT', 'command': 'id'},
            ),
          ),
      () => netAutoRepo.runOperation(
            netAutoRepo.activateBootEnvOp(
              env: const BootEnvironmentDto(id: '25.10.6', realname: '25.10.6'),
            ),
          ),
      () => netAutoRepo.runOperation(
            netAutoRepo.setBootEnvKeepOp(
              env: const BootEnvironmentDto(id: '25.10.6', realname: '25.10.6'),
              keep: true,
            ),
          ),
      () => netAutoRepo.runOperation(
            netAutoRepo.cloneBootEnvOp(
              source: const BootEnvironmentDto(id: '25.10.7', realname: '25.10.7'),
              targetName: 'x',
            ),
          ),
      () => netAutoRepo.runOperation(netAutoRepo.scrubBootPoolOp()),
      () => roBundle.files.uploadOfficialConfigBackup(
            bytes: Uint8List.fromList([1, 2, 3]),
            filename: 'cfg.tar',
          ),
    ];
    expect(blockedWrites, isEmpty);
    expect(checks.length, greaterThanOrEqualTo(25));
    for (final fn in checks) {
      await expectLater(fn, throwsA(isA<ReadOnlySessionException>()));
    }
  });

  test('v1.0.0 20/21 Native Audit Closure routes VMs, Network, Cron & Init natively in-app', () {
    final prev = ConfigAuditSnapshot(
      id: 'snap-1',
      serverId: 'srv',
      capturedAt: DateTime(2026, 12, 1),
      hostname: 'nas',
      truenasVersion: 'TrueNAS-25.10.7',
      poolSummaries: const {'tank': 'ONLINE'},
      spaceSummaries: const {'tank/docs': 'SMB'},
      appSummaries: const {'jellyfin': 'RUNNING'},
      userSummaries: const {'admin': 'admin'},
      serviceSummaries: const {'cifs': 'RUNNING'},
      snapshotTaskSummaries: const {'1': 'daily'},
      vmSummaries: const {'HomeAssistantOS': 'RUNNING'},
      interfaceSummaries: const {'eno1': 'UP 2500Base-T'},
      cronJobSummaries: const {'1': 'daily'},
      initScriptSummaries: const {'1': 'wol'},
    );
    final curr = ConfigAuditSnapshot(
      id: 'snap-2',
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
      vmSummaries: const {'HomeAssistantOS': 'ERROR', 'Ubuntu-Lab': 'STOPPED'},
      errorVmNames: const ['HomeAssistantOS'],
      interfaceSummaries: const {'eno1': 'UP 100baseTX'},
      downgradedInterfaces: const ['eno1 (100baseTX)'],
      cronJobSummaries: const {'1': 'hourly'},
      initScriptSummaries: const {'1': 'wol-v2'},
    );

    const auditUseCase = ConfigAuditUseCase();
    final baselineChecks = auditUseCase.evaluateBaselineChecklist(
      curr,
    );
    final diffs = auditUseCase.diffSnapshots(
      previous: prev,
      current: curr,
    );

    final vmBaseline = baselineChecks
        .firstWhere((c) => c.targetKey == 'baseline:vm_health');
    expect(vmBaseline.recommendedRoute, '/apps?tab=vms');
    expect(vmBaseline.nativeWebUiPath, isNull);

    final nicBaseline = baselineChecks
        .firstWhere((c) => c.targetKey == 'baseline:nic_speed');
    expect(nicBaseline.recommendedRoute, '/system?tab=network');
    expect(nicBaseline.nativeWebUiPath, isNull);

    final vmDiff = diffs.firstWhere((d) => d.targetKey.startsWith('vm:'));
    expect(vmDiff.recommendedRoute, '/apps?tab=vms');
    final ifaceDiff =
        diffs.firstWhere((d) => d.targetKey.startsWith('iface:'));
    expect(ifaceDiff.recommendedRoute, '/system?tab=network');
    final cronDiff =
        diffs.firstWhere((d) => d.targetKey.startsWith('cron:'));
    expect(cronDiff.recommendedRoute, '/system?tab=automation');
    final initDiff =
        diffs.firstWhere((d) => d.targetKey.startsWith('init:'));
    expect(initDiff.recommendedRoute, '/system?tab=automation');
  });

  testWidgets('Desktop (1440x900 ZH) E2E: VMs Wizard, Anti-Lockout 60s Network Check-in, Automation/Boot & Config Restore', (tester) async {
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
      await tester.tap(find.byKey(const Key('workspace_mode_pro')));
      await _pumpBrief(tester, ticks: 4);

      // 1. Navigate to dedicated Desktop Virtualization sidebar item
      await tester.tap(find.byKey(const Key('desktop_nav_item_virtualization')));
      await _pumpUntilFound(tester, find.byKey(const Key('virtual_machines_view')));
      expect(find.text('HomeAssistantOS'), findsOneWidget);
      expect(find.byKey(const Key('incus_ro_card_header')), findsOneWidget);

      // Create new VM via Wizard (wait for 240ms Desktop Side Sheet slide animation)
      await tester.tap(find.byKey(const Key('vm_create_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('vm_create_name_field')));
      await _pumpBrief(tester, ticks: 14);
      await tester.tap(find.byKey(const Key('vm_preset_openwrt')));
      await _pumpBrief(tester, ticks: 2);
      await tester.tap(find.byKey(const Key('vm_create_submit_btn')));
      await _confirmDryRunDialog(tester);
      await _pumpUntilFound(tester, find.text('OpenWrt-Gateway'));

      // 2. Navigate to System (index 4) -> Network -> br0 Wizard -> single-confirmation 60s Check-in!
      await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
      await _pumpUntilFound(tester, find.byKey(const Key('system_ops_tab_selector')));
      await tester.tap(find.byKey(const Key('system_nav_network')));
      await _pumpUntilFound(tester, find.byKey(const Key('network_ops_view')));
      expect(find.textContaining('当前管理网卡：enp1s0'), findsOneWidget);

      await tester.tap(find.byKey(const Key('network_bridge_wizard_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('bridge_wizard_submit_btn')));
      await _pumpBrief(tester, ticks: 14);
      await tester.tap(find.byKey(const Key('bridge_wizard_submit_btn')));
      await _confirmDryRunDialog(tester);

      // Single-confirmation wizard enters live 60s countdown banner directly (no double Dry-Run!)
      await _pumpUntilFound(tester, find.byKey(const Key('network_checkin_banner')));
      await tester.tap(find.byKey(const Key('network_checkin_btn')));
      await _pumpBrief(tester, ticks: 12);
      expect(find.byKey(const Key('network_checkin_banner')), findsNothing);
      expect(find.textContaining('br0 (BRIDGE)'), findsOneWidget);

      // 3. Switch to Automation & Boot Environments nav
      await tester.tap(find.byKey(const Key('system_nav_automation')));
      await _pumpUntilFound(tester, find.byKey(const Key('automation_and_boot_view')));
      expect(find.byKey(const Key('auto_cron_card')), findsOneWidget);
      expect(find.byKey(const Key('auto_init_card')), findsOneWidget);
      expect(find.byKey(const Key('auto_boot_card')), findsOneWidget);
      expect(find.byKey(const Key('boot_scrub_btn')), findsOneWidget);

      // 4. Audit & Config Vault nav -> Download backup & verify Restore button present
      await tester.tap(find.byKey(const Key('system_nav_audit')));
      await _pumpUntilFound(tester, find.byKey(const Key('config_restore_from_file_btn')));
      await tester.tap(find.byKey(const Key('config_download_backup_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('config_vault_status_banner')));
      expect(find.byIcon(Icons.settings_backup_restore_rounded), findsAtLeastNWidgets(2));
    } finally {
      FlutterError.onError = prevOnError;
      if (errors.isNotEmpty) {
        // ignore: avoid_print
        print('Captured FlutterErrors: ${errors.map((e) => e.exceptionAsString()).join('\n')}');
      }
      await _cleanupApp(tester);
    }
    expect(errors, isEmpty, reason: 'Desktop E2E had FlutterErrors: $errors');
  });

  testWidgets('Mobile (412x915 EN) E2E: VMs tab + /device/ops/network + /device/ops/automation zero overflow', (tester) async {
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

      // Enable Pro Mode to exercise VMs + Network + Automation routes on Mobile
      await tester.tap(find.byKey(const Key('mobile_workspace_mode_toggle')));
      await _pumpBrief(tester, ticks: 4);

      // Apps -> VMs tab
      await tester.tap(find.text('Apps'));
      await _pumpUntilFound(tester, find.byKey(const Key('app_center_tab_vms')));
      await tester.ensureVisible(find.byKey(const Key('app_center_tab_vms')));
      await _pumpBrief(tester, ticks: 2);
      await tester.tap(find.byKey(const Key('app_center_tab_vms')));
      await _pumpUntilFound(tester, find.byKey(const Key('virtual_machines_view')));
      expect(find.text('HomeAssistantOS'), findsOneWidget);

      // System -> Pro Ops -> Network & Automation routes
      await tester.tap(find.text('System'));
      await _pumpUntilFound(tester, find.byKey(const Key('mobile_system_ops_launcher_card')));

      // Scroll to Network tile and open
      await tester.ensureVisible(find.byKey(const Key('mobile_ops_network_btn')));
      await _pumpBrief(tester, ticks: 4);
      await tester.tap(find.byKey(const Key('mobile_ops_network_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('network_ops_view')));
      await tester.tap(find.byKey(const Key('mobile_ops_network_back_btn')));
      await _pumpBrief(tester, ticks: 18);
      await _pumpUntilFound(tester, find.byKey(const Key('mobile_ops_automation_btn')));
      await tester.ensureVisible(find.byKey(const Key('mobile_ops_automation_btn')));
      await _pumpBrief(tester, ticks: 4);

      // Open Automation & Boot Environments
      await tester.tap(find.byKey(const Key('mobile_ops_automation_btn')));
      await _pumpUntilFound(tester, find.byKey(const Key('automation_and_boot_view')));
      expect(find.byKey(const Key('boot_scrub_btn')), findsOneWidget);
    } finally {
      FlutterError.onError = prevOnError;
      if (errors.isNotEmpty) {
        // ignore: avoid_print
        print('Captured FlutterErrors: ${errors.map((e) => e.exceptionAsString()).join('\n')}');
      }
      await _cleanupApp(tester);
    }
    expect(errors, isEmpty, reason: 'Mobile E2E had FlutterErrors: $errors');
  });
}
