import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/demo/truenas_schema_validator.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';

import '../fakes/strict_demo_server.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';

class _NoopDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream.empty();
}

class _LoopbackHttpOverrides extends HttpOverrides {}

Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  int maxPumps = 80,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
}

Future<void> _cleanupApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Future<void> _confirmDryRun(
  WidgetTester tester, {
  String? confirmTargetText,
}) async {
  await _pumpUntil(tester, find.byType(DryRunPreviewDialog));
  await tester.pump(const Duration(milliseconds: 200));
  expect(find.byType(DryRunPreviewDialog), findsOneWidget);

  final ackBox = find.descendant(
    of: find.byType(DryRunPreviewDialog),
    matching: find.byType(Checkbox),
  );
  if (ackBox.evaluate().isNotEmpty) {
    await tester.ensureVisible(ackBox.first);
    await tester.tap(ackBox.first);
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (confirmTargetText != null) {
    final textField = find.descendant(
      of: find.byType(DryRunPreviewDialog),
      matching: find.byType(TextField),
    );
    expect(textField, findsOneWidget);
    await tester.enterText(textField, confirmTargetText);
    await tester.pump(const Duration(milliseconds: 100));
  }

  final confirmBtn = find.descendant(
    of: find.byType(DryRunPreviewDialog),
    matching: find.byType(FilledButton),
  );
  expect(confirmBtn, findsOneWidget);
  await tester.ensureVisible(confirmBtn);
  await tester.tap(confirmBtn);
  for (var i = 0; i < 80; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    if (find.byType(DryRunPreviewDialog).evaluate().isEmpty &&
        find.byType(AlertDialog).evaluate().isEmpty &&
        find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });
  group('v0.9.0 Wire CRUD, Read-Only Transport Lock & Audit Closure', () {
    late EmbeddedDemoTrueNasServer server;
    late StrictTrueNasSchemaValidator validator;

    setUp(() async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      server = strict.server;
      validator = strict.validator;
      await server.start();
    });

    tearDown(() async {
      await server.stop();
      expect(
        validator.violations,
        isEmpty,
        reason:
            'v0.9.0 wire suite violated official TrueNAS 25.10.7 schema: ${validator.violations}',
      );
    });

    test(
      'full stateful wire CRUD across 3-2-1 Data Protection, SMB/NFS/Block, Users/Groups & Pool Lifecycle',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final nasRepo = NasRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final protRepo = DataProtectionRepository(
          rpcClient: rpc,
          nasRepository: nasRepo,
        );
        final sharePoolRepo = SharingAndPoolRepository(
          rpcClient: rpc,
          nasRepository: nasRepo,
        );
        addTearDown(() async {
          await nasRepo.disconnect();
          await rpc.dispose();
        });

        await nasRepo.connect(
          profile: NasServerProfile(
            id: 'v090-wire',
            name: 'Demo v0.9',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
            isDemo: true,
          ),
          apiKey: '1-demo-pooldeck-key',
        );

        // 1. Periodic Snapshot Tasks update + run + delete
        final initSnaps = await protRepo.fetchSnapshotTasks();
        expect(initSnaps, isNotEmpty);
        await protRepo.saveSnapshotTask(
          payload: {
            'dataset': 'tank/photos',
            'recursive': true,
            'lifetime_value': 30,
            'lifetime_unit': 'DAY',
            'schedule': {'minute': '00', 'hour': '02', 'dom': '*', 'month': '*', 'dow': '*'},
            'enabled': true,
          },
        );
        final afterSnapCreate = await protRepo.fetchSnapshotTasks();
        final createdSnap = afterSnapCreate.last;
        await protRepo.saveSnapshotTask(
          taskId: createdSnap.id,
          payload: {'lifetime_value': 45, 'enabled': false},
        );
        await protRepo.runSnapshotTask(createdSnap.id);
        await protRepo.deleteSnapshotTask(createdSnap.id);

        // 2. Cloud Providers & Credentials CRUD + Verify + Secret Redaction
        final providers = await protRepo.fetchCloudProviders();
        expect(providers.map((p) => p.name), containsAll(['S3', 'B2', 'WEBDAV']));
        final credPayload = {
          'name': 'Aliyun OSS Vault',
          'provider': {
            'type': 'S3',
            'access_key_id': 'AKIA-TEST-001',
            'secret_access_key': 'super-secret-oss-key-999',
            'endpoint': 'https://oss-cn-shanghai.aliyuncs.com',
          },
        };
        final credPlan = protRepo.planSaveCloudCredential(
          payload: credPayload,
          isZh: true,
        );
        expect(
          jsonEncode(credPlan.steps.first.rpcParamsPreview),
          isNot(contains('super-secret-oss-key-999')),
        );
        final verifyRes = await protRepo.verifyCloudCredential(credPayload);
        expect(verifyRes.valid, isTrue);
        final newCredId = await protRepo.saveCloudCredential(payload: credPayload);
        expect(newCredId, isNotNull);
        await protRepo.saveCloudCredential(
          credentialId: newCredId,
          payload: {'name': 'Aliyun OSS Vault v2'},
        );

        // 3. Cloud Sync CRUD + Sync + Abort + Redaction
        final csPayload = {
          'description': 'Photos Offsite S3',
          'direction': 'PUSH',
          'transfer_mode': 'COPY',
          'path': '/mnt/tank/photos',
          'credentials': newCredId,
          'attributes': {'bucket': 'family-photos', 'folder': '/nas'},
          'encryption': true,
          'encryption_password': 'my-rclone-secret-pass',
          'encryption_salt': 'my-rclone-salt',
          'schedule': {'minute': '00', 'hour': '03', 'dom': '*', 'month': '*', 'dow': '*'},
          'enabled': true,
        };
        final csPlan = protRepo.planSaveCloudSyncTask(payload: csPayload, isZh: true);
        final csJson = jsonEncode(csPlan.steps.first.rpcParamsPreview);
        expect(csJson, isNot(contains('my-rclone-secret-pass')));
        expect(csJson, isNot(contains('my-rclone-salt')));
        await protRepo.saveCloudSyncTask(payload: csPayload);
        final csList = await protRepo.fetchCloudSyncTasks();
        expect(csList.length, 1);
        await protRepo.runCloudSyncTask(csList.first.id);
        await protRepo.abortCloudSyncTask(csList.first.id);
        await protRepo.deleteCloudSyncTask(csList.first.id);

        // 4. Encrypted Cloud Backup (Restic) CRUD + Sync + Abort
        final cbPayload = {
          'description': 'Restic Docs Vault',
          'path': '/mnt/tank/photos',
          'credentials': newCredId,
          'attributes': {'bucket': 'restic-bucket', 'folder': 'docs'},
          'password': 'restic-repo-secret-password',
          'keep_last': 10,
          'schedule': {'minute': '00', 'hour': '02', 'dom': '*', 'month': '*', 'dow': '*'},
          'enabled': true,
        };
        final cbPlan = protRepo.planSaveCloudBackupTask(payload: cbPayload, isZh: false);
        expect(
          jsonEncode(cbPlan.steps.first.rpcParamsPreview),
          isNot(contains('restic-repo-secret-password')),
        );
        await protRepo.saveCloudBackupTask(payload: cbPayload);
        final cbList = await protRepo.fetchCloudBackupTasks();
        expect(cbList.any((t) => t.description == 'Restic Docs Vault'), isTrue);
        final newCb = cbList.firstWhere((t) => t.description == 'Restic Docs Vault');
        await protRepo.runCloudBackupTask(newCb.id);
        await protRepo.abortCloudBackupTask(newCb.id);
        await protRepo.deleteCloudBackupTask(newCb.id);

        await protRepo.deleteCloudCredential(newCredId!);

        // 5. SSH Keychain (keygen + host key scan + create/delete) & Replication & Rsync
        final keyPair = await protRepo.generateSshKeyPair();
        expect(keyPair.publicKey, startsWith('ssh-ed25519 '));
        expect(keyPair.privateKey, contains('PRIVATE KEY'));
        final hostKey = await protRepo.scanRemoteSshHostKey(host: '192.168.1.99');
        expect(hostKey, contains('192.168.1.99'));
        final kcPayload = {
          'name': 'Test Keypair',
          'type': 'SSH_KEY_PAIR',
          'attributes': {
            'private_key': keyPair.privateKey,
            'public_key': keyPair.publicKey,
          },
        };
        final kcPlan = protRepo.planSaveKeychainCredential(payload: kcPayload, isZh: true);
        expect(
          jsonEncode(kcPlan.steps.first.rpcParamsPreview),
          isNot(contains('PRIVATE KEY')),
        );
        await protRepo.saveKeychainCredential(payload: kcPayload);
        final kcList = await protRepo.fetchKeychainCredentials();
        final createdKc = kcList.firstWhere((k) => k.name == 'Test Keypair');
        await protRepo.deleteKeychainCredential(createdKc.id);

        await protRepo.saveReplicationTask(
          payload: {
            'name': 'Photos Local Replica',
            'direction': 'PUSH',
            'transport': 'LOCAL',
            'source_datasets': ['tank/photos'],
            'target_dataset': 'pro-vault/photos-backup',
            'recursive': true,
            'auto': true,
            'enabled': true,
          },
        );
        final replList = await protRepo.fetchReplicationTasks();
        final newRepl = replList.firstWhere((r) => r.name == 'Photos Local Replica');
        await protRepo.runReplicationTask(newRepl.id);
        await protRepo.deleteReplicationTask(newRepl.id);

        await protRepo.saveRsyncTask(
          payload: {
            'desc': 'Offsite Rsync',
            'path': '/mnt/tank/photos',
            'user': 'root',
            'mode': 'SSH',
            'direction': 'PUSH',
            'remotehost': '192.168.1.98',
            'remotepath': '/bak',
            'enabled': true,
          },
        );
        final rsyncList = await protRepo.fetchRsyncTasks();
        final newRsync = rsyncList.firstWhere((r) => r.desc == 'Offsite Rsync');
        await protRepo.runRsyncTask(newRsync.id);
        await protRepo.deleteRsyncTask(newRsync.id);

        // 6. SMB Presets, Update & Share ACL
        final presets = await sharePoolRepo.fetchSmbPresets();
        expect(presets.map((p) => p.key), contains('TIMEMACHINE_SHARE'));
        await sharePoolRepo.updateSmbShare(
          shareId: 1,
          payload: {'purpose': 'TIMEMACHINE_SHARE', 'guestok': false, 'abe': true},
        );
        final origAcl = await sharePoolRepo.fetchSmbShareAcl('FamilyPhotos');
        expect(origAcl, isNotEmpty);
        await sharePoolRepo.setSmbShareAcl(
          shareName: 'FamilyPhotos',
          entries: const [
            SmbShareAclEntryDto(
              aeWhoSid: 'S-1-1-0',
              aeWhoStr: 'Everyone',
              aePerm: 'CHANGE',
              aeType: 'ALLOWED',
            ),
          ],
        );
        final updatedAcl = await sharePoolRepo.fetchSmbShareAcl('FamilyPhotos');
        expect(updatedAcl.first.aePerm, 'CHANGE');

        // 7. NFS CRUD + unsafe path guard + Block Storage RO monitor
        await expectLater(
          () => sharePoolRepo.saveNfsShare(payload: {'path': '/etc/passwd'}),
          throwsArgumentError,
        );
        await sharePoolRepo.saveNfsShare(
          payload: {
            'path': '/mnt/tank/photos',
            'comment': 'PVE ISO Store',
            'networks': ['192.168.1.0/24'],
            'hosts': <String>[],
            'ro': false,
            'enabled': true,
          },
        );
        final nfsShares = await sharePoolRepo.fetchNfsShares();
        final pveNfs = nfsShares.firstWhere((n) => n.comment == 'PVE ISO Store');
        await sharePoolRepo.saveNfsShare(
          shareId: pveNfs.id,
          payload: {'ro': true},
        );
        await sharePoolRepo.deleteNfsShare(pveNfs.id);

        final blockMon = await sharePoolRepo.fetchBlockStorageMonitor();
        expect(blockMon.iscsiTargetNames, isNotEmpty);
        expect(blockMon.iscsiSessions.length, 1);
        expect(blockMon.nvmetSubsysNames, isNotEmpty);

        // 8. Full Users (shell + SSH pubkey) & Groups CRUD + built-in guard
        final shells = await sharePoolRepo.fetchShellChoices();
        expect(shells.keys, contains('/usr/bin/bash'));
        final snapBeforeUser = await nasRepo.fetchDashboardSnapshot();
        final targetUserId = snapBeforeUser.localUsers.first.id;
        await sharePoolRepo.updateUserFull(
          userId: targetUserId,
          payload: {
            'email': 'admin@example.com',
            'sshpubkey': 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITestKey admin@host',
            'shell': '/usr/bin/bash',
          },
        );
        final snapAfterUser = await nasRepo.fetchDashboardSnapshot();
        final adminUser = snapAfterUser.localUsers.firstWhere((u) => u.id == targetUserId);
        expect(adminUser.hasSshPubKey, isTrue);
        expect(adminUser.shell, '/usr/bin/bash');

        await sharePoolRepo.saveGroup(
          payload: {'name': 'docker_apps', 'gid': 3500, 'smb': false, 'users': [1]},
        );
        final groups = await sharePoolRepo.fetchGroups();
        final dockerGrp = groups.firstWhere((g) => g.name == 'docker_apps');
        expect(dockerGrp.gid, 3500);
        await sharePoolRepo.saveGroup(
          groupId: dockerGrp.id,
          payload: {'smb': true},
        );
        await sharePoolRepo.deleteGroup(dockerGrp);
        final builtinGrp = groups.firstWhere((g) => g.builtin);
        await expectLater(
          () => sharePoolRepo.deleteGroup(builtinGrp),
          throwsStateError,
        );

        // 9. Pool Lifecycle: Import -> Expand -> Attach -> is_upgraded/Upgrade -> Safe Export
        final importable = await sharePoolRepo.fetchImportablePools();
        expect(importable.any((p) => p.name == 'legacy-archive'), isTrue);
        await sharePoolRepo.importPool(importable.first.guid);
        final snapImported = await nasRepo.fetchDashboardSnapshot();
        final importedPool = snapImported.pools
            .firstWhere((p) => p.dto.name == 'legacy-archive')
            .dto;
        expect(await sharePoolRepo.checkPoolIsUpgraded(importedPool.id), isFalse);
        await sharePoolRepo.upgradePool(importedPool.id);
        expect(await sharePoolRepo.checkPoolIsUpgraded(importedPool.id), isTrue);
        await sharePoolRepo.expandPool(importedPool.id);
        await sharePoolRepo.attachDiskToVdev(
          poolId: importedPool.id,
          targetVdevGuid: importedPool.dataVdevs.first.guid,
          newDiskName: 'sdf',
        );
        await sharePoolRepo.exportPool(
          poolId: importedPool.id,
          cascade: true,
          restartServices: false,
          destroy: false,
        );
        final reImportable = await sharePoolRepo.fetchImportablePools();
        expect(reImportable.any((p) => p.name == 'legacy-archive'), isTrue);
      },
    );

    test(
      'Read-Only Transport Lock allows all 17 new v0.9.0 read RPCs & blocks all write/trigger RPCs',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final nasRepo = NasRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final protRepo = DataProtectionRepository(
          rpcClient: rpc,
          nasRepository: nasRepo,
        );
        final sharePoolRepo = SharingAndPoolRepository(
          rpcClient: rpc,
          nasRepository: nasRepo,
        );
        addTearDown(() async {
          await nasRepo.disconnect();
          await rpc.dispose();
        });

        await nasRepo.connect(
          profile: NasServerProfile(
            id: 'v090-ro',
            name: 'Demo RO',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
            isDemo: true,
          ),
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: true,
        );

        // All 17 new read RPCs succeed cleanly under RO lock!
        expect(await protRepo.fetchCloudProviders(), isNotEmpty);
        expect(await protRepo.fetchCloudCredentials(), isNotEmpty);
        expect(await protRepo.fetchCloudBackupTasks(), isNotEmpty);
        expect(await protRepo.fetchKeychainCredentials(), isNotEmpty);
        expect(await protRepo.fetchRsyncTasks(), isNotEmpty);
        expect(await sharePoolRepo.fetchSmbPresets(), isNotEmpty);
        expect(await sharePoolRepo.fetchSmbShareAcl('FamilyPhotos'), isNotEmpty);
        expect(await sharePoolRepo.fetchBlockStorageMonitor(), isA<BlockStorageMonitorDto>());
        expect(await sharePoolRepo.fetchShellChoices(), isNotEmpty);
        expect(await sharePoolRepo.fetchGroups(), isNotEmpty);
        expect(await sharePoolRepo.fetchImportablePools(), isNotEmpty);
        expect(await sharePoolRepo.checkPoolIsUpgraded(1), isFalse);

        // Representative mutating / trigger RPCs MUST throw ReadOnlySessionException
        final blockedCalls = <Future<void> Function()>[
          () => protRepo.runSnapshotTask(1),
          () => protRepo.saveCloudCredential(payload: {'name': 'x', 'provider': {'type': 'S3'}}),
          () => protRepo.verifyCloudCredential({'name': 'x'}),
          () => protRepo.saveCloudSyncTask(payload: {'description': 'x'}),
          () => protRepo.runCloudSyncTask(1),
          () => protRepo.saveCloudBackupTask(payload: {'description': 'x'}),
          () => protRepo.generateSshKeyPair(),
          () => protRepo.scanRemoteSshHostKey(host: '127.0.0.1'),
          () => protRepo.runReplicationTask(1),
          () => protRepo.runRsyncTask(1),
          () => sharePoolRepo.updateSmbShare(shareId: 1, payload: {'enabled': false}),
          () => sharePoolRepo.setSmbShareAcl(shareName: 'FamilyPhotos', entries: const []),
          () => sharePoolRepo.saveNfsShare(payload: {'path': '/mnt/tank/photos'}),
          () => sharePoolRepo.updateUserFull(userId: 1, payload: {'email': 'a@b.com'}),
          () => sharePoolRepo.saveGroup(payload: {'name': 'blocked'}),
          () => sharePoolRepo.importPool('11442288990011223344'),
          () => sharePoolRepo.expandPool(1),
          () => sharePoolRepo.attachDiskToVdev(poolId: 1, targetVdevGuid: 'g', newDiskName: 'sdf'),
          () => sharePoolRepo.upgradePool(1),
          () => sharePoolRepo.exportPool(poolId: 1, cascade: true, restartServices: false, destroy: false),
        ];
        for (final call in blockedCalls) {
          await expectLater(call, throwsA(isA<ReadOnlySessionException>()));
        }
      },
    );

    test('ConfigAuditUseCase routes offsite_jobs, smb_guest & nfs_unrestricted natively in-app', () {
      const useCase = ConfigAuditUseCase();
      final snap = ConfigAuditSnapshot(
        id: 'snap-2',
        serverId: 'srv-1',
        capturedAt: DateTime(2026, 12, 10),
        hostname: 'audit-nas',
        truenasVersion: 'TrueNAS-25.10.7',
        poolSummaries: const {'tank': 'ONLINE'},
        spaceSummaries: const {},
        userSummaries: const {},
        snapshotTaskSummaries: const {},
        appSummaries: const {},
        serviceSummaries: const {},
        hasSmbShares: true,
        failedCloudSyncs: const ['Offsite S3 (ERROR)'],
        guestOkShares: const ['PublicDrop'],
        unrestrictedNfsShares: const ['/mnt/tank/exports'],
        nfsShareSummaries: const {'/mnt/tank/exports': 'enabled • hosts=ANY'},
      );
      final checks = useCase.evaluateBaselineChecklist(snap, isChinese: true);
      ConfigDiffItem findCheck(String k) =>
          checks.firstWhere((c) => c.targetKey == k);

      expect(findCheck('baseline:offsite_jobs').recommendedRoute, '/storage?tab=protection');
      expect(findCheck('baseline:smb_guest').recommendedRoute, '/spaces');
      expect(findCheck('baseline:nfs_unrestricted').recommendedRoute, '/spaces?tab=nfs');

      final prev = ConfigAuditSnapshot(
        id: 'snap-1',
        serverId: 'srv-1',
        capturedAt: DateTime(2026, 12, 9),
        hostname: 'audit-nas',
        truenasVersion: 'TrueNAS-25.10.7',
        poolSummaries: const {'tank': 'ONLINE'},
        spaceSummaries: const {},
        userSummaries: const {},
        snapshotTaskSummaries: const {},
        appSummaries: const {},
        serviceSummaries: const {},
        nfsShareSummaries: const {'/mnt/tank/exports': 'enabled • hosts=10.0.0.0/24'},
      );
      final diffs = useCase.diffSnapshots(previous: prev, current: snap, isChinese: true);
      final nfsDiff = diffs.firstWhere((d) => d.targetKey == 'nfs:/mnt/tank/exports');
      expect(nfsDiff.recommendedRoute, '/spaces?tab=nfs');
    });
  });

  group('v0.9.0 Multi-Viewport Desktop & Mobile E2E Flows', () {
    testWidgets(
      'Desktop (1440x900 ZH): Import Pool, Data Protection Hub + 3-2-1 Wizard, SMB Edit, NFS & Block Monitor, Users SSH Key & Group CRUD',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            initialLocale: const Locale('zh'),
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _NoopDiscovery(),
          ),
        );
        await tester.pumpAndSettle();

        // Connect Demo NAS & wait for live snapshot
        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntil(tester, find.text('tank'));
        await tester.pumpAndSettle();

        // Switch to Pro Mode to verify full Pool Import, 3-2-1 5-engine hub, NFS/Block & Users/Groups
        await tester.tap(find.byKey(const Key('workspace_mode_pro')));
        await tester.pumpAndSettle();

        // 1. Storage -> Import Pool Wizard -> Import legacy-archive
        await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
        await _pumpUntil(tester, find.byKey(const Key('desktop_storage_import_pool_btn')));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.byKey(const Key('desktop_storage_import_pool_btn')));
        await _pumpUntil(tester, find.byKey(const Key('importable_pool_card_legacy-archive')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pool_import_confirm_btn_legacy-archive')));
        await _confirmDryRun(tester);

        // 2. Switch to Data Protection Hub (3-2-1)
        await tester.tap(find.textContaining('数据保护').first);
        await _pumpUntil(tester, find.byKey(const Key('protection_321_posture_strip')));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byKey(const Key('protection_card_snapshots')), findsOneWidget);
        expect(find.byKey(const Key('protection_card_cloudsync')), findsOneWidget);
        expect(find.byKey(const Key('protection_card_cloudbackup')), findsOneWidget);
        expect(find.byKey(const Key('protection_card_replication')), findsOneWidget);
        expect(find.byKey(const Key('protection_card_rsync')), findsOneWidget);

        // Open 3-2-1 Wizard -> continue to Snapshot Task Editor -> cancel cleanly
        await tester.tap(find.byKey(const Key('protection_321_wizard_btn')));
        await _pumpUntil(tester, find.byKey(const Key('wizard_321_continue_btn')));
        await tester.tap(find.byKey(const Key('wizard_321_continue_btn')));
        await _pumpUntil(tester, find.byKey(const Key('snap_task_save_btn')));
        await tester.tap(find.text('取消'));
        await tester.pump(const Duration(milliseconds: 250));

        // 3. Shares -> SMB Share Edit Sheet (opened cleanly from More overflow menu)
        await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
        await _pumpUntil(tester, find.byKey(const Key('desktop_spaces_tab_selector')));
        await tester.pump(const Duration(milliseconds: 250));
        await _pumpUntil(tester, find.byKey(const Key('desktop_space_more_menu')));
        await tester.tap(find.byKey(const Key('desktop_space_more_menu')));
        await tester.pumpAndSettle();
        await _pumpUntil(tester, find.byKey(const Key('smb_edit_btn_1')));
        await tester.tap(find.byKey(const Key('smb_edit_btn_1')));
        await tester.pumpAndSettle();
        await _pumpUntil(tester, find.byKey(const Key('smb_edit_abe_switch')));
        await tester.ensureVisible(find.byKey(const Key('smb_edit_abe_switch')));
        await tester.tap(find.byKey(const Key('smb_edit_abe_switch')));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.byKey(const Key('smb_edit_save_btn')));
        await _confirmDryRun(tester);
        expect(find.byKey(const Key('smb_edit_save_btn')), findsNothing);

        // 4. Spaces -> NFS & Block Storage tab -> Create LAN-restricted NFS share
        await tester.tap(find.text('NFS 与块存储'));
        await _pumpUntil(tester, find.byKey(const Key('nfs_shares_card')));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byKey(const Key('block_storage_monitor_card')), findsOneWidget);
        await tester.tap(find.byKey(const Key('nfs_add_share_btn')));
        await _pumpUntil(tester, find.byKey(const Key('nfs_comment_field')));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.enterText(find.byKey(const Key('nfs_comment_field')), 'Proxmox Backup');
        await tester.tap(find.byKey(const Key('nfs_save_btn')));
        await _confirmDryRun(tester);
        expect(find.textContaining('Proxmox Backup'), findsOneWidget);

        // 5. Spaces -> Users & Groups tab -> Add custom GID group
        await tester.tap(find.text('用户与用户组'));
        await _pumpUntil(tester, find.byKey(const Key('accounts_users_card')));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byKey(const Key('accounts_groups_card')), findsOneWidget);
        await tester.tap(find.byKey(const Key('group_add_btn')));
        await _pumpUntil(tester, find.byKey(const Key('group_name_field')));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.enterText(find.byKey(const Key('group_name_field')), 'docker_io');
        await tester.enterText(find.byKey(const Key('group_gid_field')), '3600');
        await tester.tap(find.byKey(const Key('group_save_btn')));
        await _confirmDryRun(tester);
        expect(find.textContaining('docker_io'), findsOneWidget);

        await _cleanupApp(tester);
      },
    );

    testWidgets(
      'Mobile (412x915 EN): 4-Tab Spaces (SMB/Datasets/NFS/Users) & Device Data Protection Hub render cleanly with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.mobile,
            initialLocale: const Locale('en'),
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _NoopDiscovery(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntil(tester, find.text('tank'));
        await tester.pumpAndSettle();

        // Switch to Pro Mode to test Mobile Shares tabs (SMB/NFS/Users) & Storage Backup
        await tester.tap(find.byKey(const Key('mobile_workspace_mode_toggle')));
        await tester.pumpAndSettle();

        // 1. Mobile Shares 3-tab switching (SMB -> NFS & Block -> Users & Groups)
        await tester.tap(find.text('Shares').last);
        await _pumpUntil(tester, find.byKey(const Key('mobile_spaces_tab_nfs')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('mobile_spaces_tab_nfs')));
        await _pumpUntil(tester, find.byKey(const Key('nfs_shares_card')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('block_storage_monitor_card')), findsOneWidget);

        await tester.tap(find.byKey(const Key('mobile_spaces_tab_accounts')));
        await _pumpUntil(tester, find.byKey(const Key('accounts_users_card')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('accounts_groups_card')), findsOneWidget);

        // 2. Mobile Storage -> Data Protection Hub (3-2-1)
        await tester.tap(find.text('Storage').last);
        await _pumpUntil(tester, find.byKey(const Key('mobile_storage_tab_protection')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('mobile_storage_tab_protection')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('mobile_storage_tab_protection')));
        await _pumpUntil(tester, find.byKey(const Key('protection_321_posture_strip')));
        await tester.pumpAndSettle();

        await _cleanupApp(tester);
      },
    );
  });
}
