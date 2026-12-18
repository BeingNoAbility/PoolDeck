import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/domain/use_cases/syncthing_peer_backup_use_case.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

import '../../fakes/strict_demo_server.dart';
import '../../fakes/test_repository_bundle.dart';

void main() {
  group('v0.5 Phase 1 — Security, Hardware & ACL Guardrails', () {
    test('GuardrailEvaluator protects non-managed datasets with apps(568) or custom local GROUP ACEs', () {
      const eval = GuardrailEvaluator();
      const externalDataset = DatasetDto(
        id: 'tank/docker-media',
        name: 'tank/docker-media',
        pool: 'tank',
        mountpoint: '/mnt/tank/docker-media',
        comments: '',
        usedBytes: 1024,
        availableBytes: 2048,
        aclType: 'NFSV4',
        aclMode: 'RESTRICTED',
      );
      const aclWithApps568 = FilesystemAclDto(
        path: '/mnt/tank/docker-media',
        aclType: 'NFS4',
        trivial: false,
        entries: [
          AclEntryDto(tag: 'owner@', type: 'ALLOW', basicPerm: 'FULL_CONTROL'),
          AclEntryDto(tag: 'USER', id: 568, type: 'ALLOW', basicPerm: 'MODIFY'),
          AclEntryDto(tag: 'GROUP', id: 568, type: 'ALLOW', basicPerm: 'MODIFY'),
        ],
      );

      final result = eval.evaluateDataset(
        dataset: externalDataset,
        acl: aclWithApps568,
        baseWebUiUri: Uri.parse('https://nas.local'),
        familyUserUids: const {3001, 3002},
      );
      expect(result.isReadOnly, isTrue);
      expect(result.reasons.join(' '), contains('568'));

      // PoolDeck-managed datasets remain writable because FamilyAclCompiler
      // losslessly preserves non-family ACEs!
      const managedDataset = DatasetDto(
        id: 'tank/photos',
        name: 'tank/photos',
        pool: 'tank',
        mountpoint: '/mnt/tank/photos',
        comments: '[PoolDeck] Photos pooldeck:managed',
        usedBytes: 1024,
        availableBytes: 2048,
        aclType: 'NFSV4',
        aclMode: 'RESTRICTED',
      );
      final managedResult = eval.evaluateDataset(
        dataset: managedDataset,
        acl: aclWithApps568,
        baseWebUiUri: Uri.parse('https://nas.local'),
        familyUserUids: const {3001, 3002},
      );
      expect(managedResult.isReadOnly, isFalse);

      const compiler = FamilyAclCompiler();
      final merged = compiler.compileNfs4Dacl(
        const {3001: FamilyAccessLevel.readWrite},
        existingAcl: aclWithApps568,
        managedFamilyUids: const {3001, 3002},
      );
      // Preserves both USER 568 and GROUP 568 alongside owner@, GROUP 544, and USER 3001
      expect(
        merged.any((e) => e['tag'] == 'USER' && e['id'] == 568),
        isTrue,
      );
      expect(
        merged.any((e) => e['tag'] == 'GROUP' && e['id'] == 568),
        isTrue,
      );
      expect(
        merged.any((e) => e['tag'] == 'USER' && e['id'] == 3001),
        isTrue,
      );
    });

    test('DiskReplacementUseCase detects faulted Special/Log/Dedup vdevs and never mismatches drifted drive letters', () {
      const uc = DiskReplacementUseCase();
      const pool = PoolDto(
        id: 1,
        name: 'tank',
        status: 'DEGRADED',
        healthy: false,
        sizeBytes: 1000,
        allocatedBytes: 200,
        freeBytes: 800,
        dataVdevs: [
          VdevTopologyDto(
            type: 'RAIDZ1',
            status: 'DEGRADED',
            diskNames: ['sdc'],
            members: [
              // Drive letter sdc was reassigned to a HEALTHY disk after reboot!
              VdevDiskMemberDto(
                name: 'sdc',
                diskName: null,
                guid: 'guid-faulted-data',
                status: 'UNAVAIL',
                unavailDisk: DiskDto(
                  name: 'sdc',
                  serial: 'PD-HDD4G-03',
                  model: 'Faulted 4TB',
                  sizeBytes: 4000,
                ),
              ),
            ],
          ),
        ],
        specialVdevs: [
          VdevTopologyDto(
            type: 'MIRROR',
            status: 'DEGRADED',
            diskNames: ['nvme1n1'],
            members: [
              VdevDiskMemberDto(
                name: 'nvme1n1',
                diskName: 'nvme1n1',
                guid: 'guid-faulted-special',
                status: 'FAULTED',
              ),
            ],
          ),
        ],
      );
      const healthyReassignedSdc = DiskDto(
        name: 'sdc',
        serial: 'PD-HDD8G-03',
        model: 'Healthy Reassigned 8TB',
        sizeBytes: 8000,
      );
      const specialNvme = DiskDto(
        name: 'nvme1n1',
        serial: 'NVME-SPEC-99',
        model: 'Samsung PM9A3',
        sizeBytes: 1000,
      );

      final poolSummary = PoolSummary(
        dto: pool,
        guardrail: GuardrailAssessment(
          status: GuardrailStatus.readOnlyProtected,
          reasons: const ['Special metadata vdev'],
          nativeWebUiUri: Uri.parse('https://nas.local'),
        ),
      );

      final faulty = uc.findFaultyDisks(
        pools: [poolSummary],
        allDisks: const [healthyReassignedSdc, specialNvme],
      );
      expect(faulty.length, equals(2));

      final dataFault =
          faulty.firstWhere((f) => f.member.guid == 'guid-faulted-data');
      expect(dataFault.displaySerial, equals('PD-HDD4G-03'));
      expect(dataFault.displaySerial, isNot(equals('PD-HDD8G-03')));

      final specialFault =
          faulty.firstWhere((f) => f.member.guid == 'guid-faulted-special');
      expect(specialFault.displaySerial, equals('NVME-SPEC-99'));
    });

    test('LocalFileConfigVaultService encrypts secret backups with AES-256-GCM, 0600 perms, export & delete', () async {
      final tmpDir = await Directory.systemTemp.createTemp('pooldeck_v05_vault_');
      try {
        final keyVault = InMemorySecureVaultService();
        final vault = LocalFileConfigVaultService(
          rootDirectory: tmpDir,
          masterKeyProvider: keyVault.getOrCreateVaultMasterKey,
        );
        final plaintext = utf8.encode('SENSITIVE-TRUENAS-SECRETSEED-AND-POOL-KEYS');

        final rec = await vault.saveOfficialBackupBytes(
          serverId: 'nas-1',
          hostname: 'home-nas',
          truenasVersion: '25.10.7',
          filename: 'home-nas-25.10.7.tar',
          bytes: plaintext,
          includesSecretSeed: true,
          includesPoolKeys: true,
          note: 'Before upgrade',
        );
        expect(rec.isEncrypted, isTrue);
        expect(rec.localPath, endsWith('.pdenc'));

        // Raw file on disk MUST NOT contain plaintext bytes!
        final rawOnDisk = await File(rec.localPath).readAsBytes();
        expect(utf8.decode(rawOnDisk.take(4).toList()), equals('PDV2'));
        expect(
          String.fromCharCodes(rawOnDisk),
          isNot(contains('SECRETSEED')),
        );

        // Verify POSIX 0600 permissions on Linux/macOS
        if (!Platform.isWindows) {
          final mode = (await File(rec.localPath).stat()).mode & 0x1ff;
          expect(mode, equals(0x180)); // 0600 octal == 0x180
        }

        // Decrypted read & export match original plaintext byte-for-byte
        final decrypted = await vault.readOfficialBackupBytes(
          serverId: 'nas-1',
          backupId: rec.id,
        );
        expect(decrypted, equals(plaintext));

        final exportPath = '${tmpDir.path}/exported.tar';
        final exported = await vault.exportOfficialBackup(
          serverId: 'nas-1',
          backupId: rec.id,
          destinationPath: exportPath,
        );
        expect(await exported.readAsBytes(), equals(plaintext));

        // Delete removes file and index entry
        await vault.deleteBackup(serverId: 'nas-1', backupId: rec.id);
        expect(File(rec.localPath).existsSync(), isFalse);
        expect(await vault.loadBackups('nas-1'), isEmpty);
      } finally {
        await tmpDir.delete(recursive: true);
      }
    });

    test('Syncthing unified folderId matches across sender/receiver and GET-merges existing folder config', () async {
      const sender = SyncthingEncryptedPairRequest(
        peerDeviceId: 'MFZWI3D-BONSGYC-YLTPOEB-2GSZ3LO-OR2W45L-UNFXW4Z-LNEB2WO-4D2OMQA',
        peerName: 'Friend',
        folderLabel: 'FamilyPhotos-Offsite',
        role: SyncthingBackupRole.senderToFriend,
        encryptionPassword: 'StrongPassword123',
      );
      const receiver = SyncthingEncryptedPairRequest(
        peerDeviceId: 'MFZWI3D-BONSGYC-YLTPOEB-2GSZ3LO-OR2W45L-UNFXW4Z-LNEB2WO-4D2OMQA',
        peerName: 'Me',
        folderLabel: 'FamilyPhotos-Offsite',
        role: SyncthingBackupRole.receiverForFriend,
      );
      expect(sender.folderId, equals('vault-familyphotos-offsite'));
      expect(receiver.folderId, equals(sender.folderId));

      // Non-ASCII Chinese label produces deterministic non-colliding hash ID
      const zhSender = SyncthingEncryptedPairRequest(
        peerDeviceId: 'MFZWI3D-BONSGYC-YLTPOEB-2GSZ3LO-OR2W45L-UNFXW4Z-LNEB2WO-4D2OMQA',
        peerName: '好友',
        folderLabel: '家庭照片备份',
        role: SyncthingBackupRole.senderToFriend,
        encryptionPassword: 'StrongPassword123',
      );
      const zhReceiver = SyncthingEncryptedPairRequest(
        peerDeviceId: 'MFZWI3D-BONSGYC-YLTPOEB-2GSZ3LO-OR2W45L-UNFXW4Z-LNEB2WO-4D2OMQA',
        peerName: '我家',
        folderLabel: '家庭照片备份',
        role: SyncthingBackupRole.receiverForFriend,
      );
      expect(zhSender.folderId, startsWith('vault-u'));
      expect(zhReceiver.folderId, equals(zhSender.folderId));

      // Verify HTTP GET-then-merge-PUT preserves existing devices & versioning
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      Map<String, dynamic>? capturedFolderPut;
      server.listen((req) async {
        final path = req.uri.path;
        if (req.method == 'GET' && path == '/rest/system/status') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'myID': 'MY-ID-1', 'uptime': 10}));
        } else if (req.method == 'GET' &&
            path == '/rest/config/folders/vault-familyphotos-offsite') {
          req.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'id': 'vault-familyphotos-offsite',
              'label': 'Old',
              'path': '/var/syncthing/data',
              'type': 'sendonly',
              'ignorePerms': true,
              'versioning': {'type': 'simple'},
              'devices': [
                {'deviceID': 'EXISTING-PEER-9'},
              ],
            }));
        } else if (req.method == 'PUT' &&
            path == '/rest/config/folders/vault-familyphotos-offsite') {
          final body = await utf8.decoder.bind(req).join();
          capturedFolderPut =
              Map<String, dynamic>.from(jsonDecode(body) as Map);
          req.response.statusCode = HttpStatus.ok;
        } else {
          req.response.statusCode = HttpStatus.notFound;
        }
        await req.response.close();
      });

      try {
        final client = HttpSyncthingRestClient(
          baseUri: Uri(scheme: 'http', host: '127.0.0.1', port: server.port),
          apiKey: 'test-key',
        );
        await client.upsertEncryptedFolder(
          folderId: sender.folderId,
          label: sender.folderLabel,
          containerPath: sender.containerSubPath,
          peerDeviceId: 'NEW-PEER-2',
          folderType: 'sendonly',
          encryptionPassword: 'StrongPassword123',
        );
        expect(capturedFolderPut, isNotNull);
        expect(capturedFolderPut!['ignorePerms'], isTrue);
        expect(capturedFolderPut!['versioning'], equals({'type': 'simple'}));
        final devices = (capturedFolderPut!['devices'] as List)
            .map((e) => (e as Map)['deviceID'])
            .toList();
        expect(devices, containsAll(['EXISTING-PEER-9', 'MY-ID-1', 'NEW-PEER-2']));
      } finally {
        await server.close(force: true);
      }
    });

    test('CuratedAppsUseCase drops SYS_ADMIN/SYS_MODULE, uses PUID 568, hardens FileBrowser & sanitizes YAML scalars', () {
      const uc = CuratedAppsUseCase();

      final zt = uc.buildCompose(const CuratedAppDeployRequest(
        templateId: CuratedAppId.zerotier,
        appName: 'zerotier',
        zeroTierNetworkId: '8056c2e21c000001',
      ));
      expect(zt.isValid, isTrue);
      expect(zt.composeYaml, isNot(contains('SYS_ADMIN')));
      expect(zt.composeYaml, contains('NET_ADMIN'));
      expect(zt.composeYaml, contains('zerotier-cli'));

      final ts = uc.buildCompose(const CuratedAppDeployRequest(
        templateId: CuratedAppId.tailscale,
        appName: 'tailscale',
        tailscaleAuthKey: 'tskey-auth-1234567890abcdef',
        tailscaleHostname: 'my-nas#comment\$VAR',
      ));
      expect(ts.isValid, isTrue);
      expect(ts.composeYaml, isNot(contains('SYS_MODULE')));
      expect(ts.composeYaml, isNot(contains('#comment')));
      expect(ts.composeYaml, isNot(contains(r'$VAR')));

      final st = uc.buildCompose(const CuratedAppDeployRequest(
        templateId: CuratedAppId.syncthing,
        appName: 'syncthing',
        dataMountPath: '/mnt/tank/sync',
      ));
      expect(st.isValid, isTrue);
      expect(st.composeYaml, contains('PUID=568'));
      expect(st.composeYaml, contains('PGID=568'));
      expect(st.composeYaml, isNot(contains('PUID=0')));

      final fb = uc.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'filebrowser',
          dataMountPath: '/mnt/tank/photos',
        ),
        deterministicSecretOverride: 'StrongRandomPass98765432',
      );
      expect(fb.isValid, isTrue);
      expect(fb.composeYaml, contains('FB_DATABASE=/database/filebrowser.db'));
      expect(fb.composeYaml, contains('FB_CONFIG=/config/settings.json'));
      expect(fb.composeYaml, contains('StrongRandomPass98765432'));
      expect(fb.redactedPreviewYaml, isNot(contains('StrongRandomPass98765432')));
      expect(fb.generatedCredentials['Username'], equals('admin'));
      expect(fb.generatedCredentials['Password'], equals('StrongRandomPass98765432'));
    });

    test('clientReadOnly blocks downloadOfficialConfigBackup', () async {
      final server = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await server.start();
      final rpc = TrueNasRpcClient();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final repo = bundle.session;

      try {
        await repo.connect(
          profile: NasServerProfile(
            id: 'ro-bkp',
            name: 'RO',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
          ),
          username: server.validUsername,
          password: server.validPassword,
          readOnlyMode: true,
        );
        final snap = await bundle.snapshot.fetchDashboardSnapshot();
        await expectLater(
          () => bundle.files.downloadOfficialConfigBackup(currentSnapshot: snap),
          throwsA(isA<ReadOnlySessionException>()),
        );
      } finally {
        await repo.disconnect();
        await rpc.dispose();
        await server.stop();
      }
    });
  });

  group('v0.5 Phase 2 — Concurrency Semaphore, Dedup Lock & SMB-Only ACL', () {
    test('TrueNasRpcClient enforces maxInFlight semaphore and preserves RPC method name on error', () async {
      final server = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await server.start();
      final rpc = TrueNasRpcClient(maxInFlight: 4);

      try {
        await rpc.connect(server.wsUri);
        await rpc.call('auth.login_with_api_key', ['1-demo-pooldeck-key']);

        // Fire 24 simultaneous RPCs; semaphore must cap peak in-flight <= 4!
        final futures = List.generate(24, (_) => rpc.call('system.info'));
        final results = await Future.wait(futures);
        expect(results.length, equals(24));
        expect(rpc.peakInFlightCount, lessThanOrEqualTo(4));
        expect(rpc.inFlightCount, equals(0));

        // Unknown method error preserves actual method name (never 'id:N')
        await expectLater(
          () => rpc.call('nonexistent.method.v05'),
          throwsA(
            isA<TrueNasRpcException>()
                .having((e) => e.method, 'method', 'nonexistent.method.v05'),
          ),
        );
      } finally {
        await rpc.dispose();
        await server.stop();
      }
    });

    test('DashboardViewModel.refresh coalesces concurrent calls and skips getacl on non-SMB datasets', () async {
      final server = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await server.start();
      final rpc = TrueNasRpcClient(maxInFlight: 6);
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final vm = DashboardViewModel(sessionRepository: repo);

      try {
        await repo.connect(
          profile: NasServerProfile(
            id: 'dedup-test',
            name: 'Dedup',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
            isDemo: true,
          ),
          username: server.validUsername,
          password: server.validPassword,
        );

        // Concurrent double-refresh returns the exact same in-flight Future
        final f1 = vm.refresh();
        final f2 = vm.refresh();
        expect(identical(f1, f2), isTrue);
        await Future.wait([f1, f2]);

        expect(rpc.peakInFlightCount, lessThanOrEqualTo(6));
        final snap = vm.snapshot!;

        // SMB-backed dataset (`tank/photos`) has eager ACL loaded
        final photos =
            snap.datasets.firstWhere((d) => d.dataset.id == 'tank/photos');
        expect(photos.acl, isNotNull);

        // Non-SMB dataset (`tank/app-configs`) skipped eager getacl, then hydrates lazily!
        final appConfigs =
            snap.datasets.firstWhere((d) => d.dataset.id == 'tank/app-configs');
        expect(appConfigs.acl, isNull);
        final hydrated = await vm.hydrateDatasetAcl('tank/app-configs');
        expect(hydrated?.acl, isNotNull);
      } finally {
        vm.dispose();
        await repo.disconnect();
        await rpc.dispose();
        await server.stop();
      }
    });

    test('UntrustedCertificateException preserves real remote wsUri so TOFU pins remote endpoint (zero infinite loop)', () {
      final remoteUri = Uri.parse('wss://nas.tail1234.ts.net:443/api/current');
      final cert = TofuCertificateInfo(
        host: 'nas.tail1234.ts.net',
        port: 443,
        sha256Fingerprint: 'AA:BB:CC:DD',
        subject: 'CN=truenas',
        issuer: 'CN=truenas',
        startValidity: DateTime(2026),
        endValidity: DateTime(2030),
      );
      final untrusted = UntrustedCertificateException(cert, wsUri: remoteUri);
      expect(untrusted.wsUri, equals(remoteUri));

      final mismatch = CertificateMismatchException(
        certificate: cert,
        expectedFingerprint: '11:22:33:44',
        wsUri: remoteUri,
      );
      expect(mismatch.wsUri, equals(remoteUri));
      expect(mismatch.expectedFingerprint, equals('11:22:33:44'));
    });
  });
}
