import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';

import '../../fakes/strict_demo_server.dart';
import '../../fakes/test_repository_bundle.dart';

void main() {
  group('v0.3 2FA (TOTP) Login Flow & Server RBAC Boundaries', () {
    test('handles OTP_REQUIRED challenge via auth.login_ex_continue in both Full & Read-Only modes', () async {
      final server = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        requireTwoFactor: true,
        validOtpCode: '654321',
        throwOnViolation: true,
      ).server;
      await server.start();
      addTearDown(server.stop);

      final rpc = TrueNasRpcClient();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      addTearDown(rpc.dispose);

      final profile = NasServerProfile(
        id: '2fa-test',
        name: '2FA Test NAS',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
      );

      // 1. Password without OTP raises TwoFactorRequiredException
      await expectLater(
        () => repo.connect(
          profile: profile,
          username: server.validUsername,
          password: server.validPassword,
          readOnlyMode: true,
        ),
        throwsA(isA<TwoFactorRequiredException>()),
      );

      // 2. Wrong OTP fails with TrueNasAuthException
      await expectLater(
        () => repo.connect(
          profile: profile,
          username: server.validUsername,
          password: server.validPassword,
          otpToken: '000000',
          readOnlyMode: true,
        ),
        throwsA(isA<TrueNasAuthException>()),
      );

      // 3. Valid OTP completes zero-write Read-Only Inspection login!
      await repo.connect(
        profile: profile,
        username: server.validUsername,
        password: server.validPassword,
        otpToken: '654321',
        readOnlyMode: true,
      );
      expect(repo.isConnected, isTrue);
      expect(repo.accessMode, equals(SessionAccessMode.clientReadOnly));

      // 4. Valid OTP also completes Full Admin login & mints API key!
      await repo.disconnect();
      await repo.connect(
        profile: profile,
        username: server.validUsername,
        password: server.validPassword,
        otpToken: '654321',
        readOnlyMode: false,
      );
      expect(repo.accessMode, equals(SessionAccessMode.fullAdmin));
    });

    test('serverReadOnly blocks config.save download and excludes READONLY_ADMIN from familyMembers', () async {
      final server = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        simulateReadOnlyUser: true,
        throwOnViolation: true,
      ).server;
      await server.start();
      addTearDown(server.stop);

      final rpc = TrueNasRpcClient();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final repo = bundle.session;
      addTearDown(rpc.dispose);

      final profile = NasServerProfile(
        id: 'ro-rbac-test',
        name: 'RO RBAC NAS',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
      );

      await repo.connect(
        profile: profile,
        username: server.validUsername,
        password: server.validPassword,
        readOnlyMode: true,
      );
      expect(repo.accessMode, equals(SessionAccessMode.serverReadOnly));

      final snap = await bundle.snapshot.fetchDashboardSnapshot(includeOfficialUpdate: false);
      expect(snap.officialUpdate, isNull);
      expect(snap.zvols.map((z) => z.name), contains('tank/vm-haos-disk'));
      expect(
        snap.datasets.map((d) => d.dataset.name),
        isNot(contains('tank/vm-haos-disk')),
      );

      // Official config.save download is cleanly rejected for serverReadOnly
      await expectLater(
        () => bundle.files.downloadOfficialConfigBackup(currentSnapshot: snap),
        throwsA(isA<TrueNasAuthException>()),
      );

      // Background update fetch populates cache
      final update = await bundle.snapshot.fetchOfficialUpdateCached();
      expect(update?.isAvailable, isTrue);

      // Verify READONLY_ADMIN & SHARING_ADMIN are excluded from familyMembers
      const roUser = NasUserDto(
        id: 99,
        uid: 3099,
        username: 'auditor',
        fullName: 'Auditor',
        smb: true,
        roles: ['READONLY_ADMIN'],
      );
      const shareAdmin = NasUserDto(
        id: 100,
        uid: 3100,
        username: 'sharer',
        fullName: 'Share Admin',
        smb: true,
        roles: ['SHARING_ADMIN'],
      );
      expect(roUser.isPrivilegedAccount, isTrue);
      expect(shareAdmin.isPrivilegedAccount, isTrue);
    });
  });

  group('v0.3 Guardrail Accuracy (Expanded NFSv4 Flags, POSIX & ZVOL)', () {
    const evaluator = GuardrailEvaluator();
    final baseUri = Uri.parse('https://nas.local');

    test('does NOT falsely lock standard NFSv4 datasets with 5-key expanded flags', () {
      final acl = FilesystemAclDto.fromJson({
        'path': '/mnt/tank/media',
        'acltype': 'NFS4',
        'trivial': false,
        'acl': [
          {
            'tag': 'owner@',
            'type': 'ALLOW',
            'perms': {'READ_DATA': true, 'WRITE_DATA': true, 'WRITE_ACL': true},
            'flags': {
              'FILE_INHERIT': true,
              'DIRECTORY_INHERIT': true,
              'NO_PROPAGATE_INHERIT': false,
              'INHERIT_ONLY': false,
              'INHERITED': false,
            },
          },
        ],
      });
      expect(acl.entries.single.hasAdvancedFlags, isFalse);
      expect(acl.entries.single.basicPerm, equals('FULL_CONTROL'));

      const ds = DatasetDto(
        id: 'tank/media',
        name: 'tank/media',
        pool: 'tank',
        mountpoint: '/mnt/tank/media',
        comments: '',
        usedBytes: 100,
        availableBytes: 1000,
        aclType: 'NFSV4',
        aclMode: 'RESTRICTED',
      );
      final assessment = evaluator.evaluateDataset(
        dataset: ds,
        acl: acl,
        baseWebUiUri: baseUri,
      );
      expect(assessment.status, equals(GuardrailStatus.standardEditable));

      // Truly non-standard INHERIT_ONLY=true flag IS still flagged!
      final advEntry = AclEntryDto.fromJson({
        'tag': 'USER',
        'id': 3001,
        'type': 'ALLOW',
        'flags': {
          'FILE_INHERIT': true,
          'DIRECTORY_INHERIT': false,
          'NO_PROPAGATE_INHERIT': false,
          'INHERIT_ONLY': true,
          'INHERITED': false,
        },
      });
      expect(advEntry.hasAdvancedFlags, isTrue);
    });

    test('protects POSIX datasets and VOLUME ZVOLs as readOnlyProtected', () {
      const posixDs = DatasetDto(
        id: 'tank/app-configs',
        name: 'tank/app-configs',
        pool: 'tank',
        mountpoint: '/mnt/tank/app-configs',
        comments: '',
        usedBytes: 100,
        availableBytes: 1000,
        aclType: 'POSIX',
        aclMode: 'DISCARD',
      );
      const trivialPosixAcl = FilesystemAclDto(
        path: '/mnt/tank/app-configs',
        aclType: 'POSIX1E',
        trivial: true,
      );
      final posixRes = evaluator.evaluateDataset(
        dataset: posixDs,
        acl: trivialPosixAcl,
        baseWebUiUri: baseUri,
      );
      expect(posixRes.isReadOnly, isTrue);
      expect(posixRes.reasons.first, contains('POSIX'));

      const zvol = DatasetDto(
        id: 'tank/vm-disk',
        name: 'tank/vm-disk',
        pool: 'tank',
        mountpoint: '',
        comments: '',
        usedBytes: 1000,
        availableBytes: 9000,
        aclType: 'OFF',
        aclMode: 'DISCARD',
        type: 'VOLUME',
      );
      final zvolRes = evaluator.evaluateDataset(
        dataset: zvol,
        baseWebUiUri: baseUri,
      );
      expect(zvolRes.isReadOnly, isTrue);
      expect(zvolRes.reasons.first, contains('ZVOL'));
    });
  });

  group('v0.3 Recursive Pool Snapshot Inheritance', () {
    const tm = SnapshotTimeMachineUseCase();

    test('inherits recursive root-pool snapshot tasks and respects exclude list', () {
      final allTasks = [
        SnapshotTaskDto.fromJson({
          'id': 1,
          'dataset': 'tank',
          'recursive': true,
          'lifetime_value': 2,
          'lifetime_unit': 'WEEK',
          'enabled': true,
          'exclude': ['tank/scratch', 'tank/temp'],
          'schedule': {'minute': '0', 'hour': '0', 'dom': '*', 'dow': '*'},
        }),
        SnapshotTaskDto.fromJson({
          'id': 2,
          'dataset': 'tank/docs',
          'recursive': true,
          'lifetime_value': 2,
          'lifetime_unit': 'HOUR',
          'enabled': true,
          'schedule': {'minute': '*/5', 'hour': '*', 'dom': '*', 'dow': '*'},
        }),
      ];

      // Regular child inherits root-pool recursive task!
      final photos = tm.resolveTasksForDataset(
        dataset: 'tank/media/photos',
        allTasks: allTasks,
      );
      expect(photos.directTasks, isEmpty);
      expect(photos.inheritedTasks, hasLength(1));
      expect(photos.inheritedTasks.first.dataset, equals('tank'));
      expect(
        tm.detectActivePreset(
          photos.directTasks,
          inheritedTasks: photos.inheritedTasks,
        ),
        equals(TimeMachinePreset.custom),
      );

      // Excluded dataset and its descendants do NOT inherit!
      final excludedChild = tm.resolveTasksForDataset(
        dataset: 'tank/scratch/downloads',
        allTasks: allTasks,
      );
      expect(excludedChild.effectiveTasks, isEmpty);
      expect(
        tm.detectActivePreset(
          excludedChild.directTasks,
          inheritedTasks: excludedChild.inheritedTasks,
        ),
        equals(TimeMachinePreset.off),
      );

      // Direct + inherited both captured
      final docs = tm.resolveTasksForDataset(
        dataset: 'tank/docs',
        allTasks: allTasks,
      );
      expect(docs.directTasks, hasLength(1));
      expect(docs.inheritedTasks, hasLength(1));
    });
  });

  group('v0.3 Multi-Service App Fingerprinting, Modern Immich & Smart Baseline', () {
    test('detects multiple services in one Compose stack and community image forks', () {
      const detector = AppFingerprintDetector();
      const opsStack = InstalledAppDto(
        id: 'ops-suite',
        name: 'ops-suite',
        state: 'RUNNING',
        customApp: true,
        containerImages: [
          'caddy:alpine',
          'netdata/netdata:stable',
          'amir20/dozzle:latest',
          'portainer/portainer-ce:latest',
          'ghcr.io/analogj/scrutiny:latest-omnibus',
        ],
      );
      const jellyfinFork = InstalledAppDto(
        id: 'media-box',
        name: 'media-box',
        state: 'RUNNING',
        customApp: true,
        containerImages: ['nyanmisaka/jellyfin:latest'],
      );
      const wgApp = InstalledAppDto(
        id: 'vpn-home',
        name: 'vpn-home',
        state: 'RUNNING',
        customApp: true,
        containerImages: ['ghcr.io/wg-easy/wg-easy:15'],
      );

      final opsMatches = detector.detectMatchesForApp(opsStack);
      expect(opsMatches.length, equals(5));
      expect(
        opsMatches.map((m) => m.fingerprintId),
        containsAll(['caddy', 'netdata', 'dozzle', 'portainer', 'scrutiny']),
      );

      final jfMatch = detector.detectSingle(jellyfinFork);
      expect(jfMatch?.fingerprintId, equals('jellyfin'));
      expect(jfMatch?.matchedByImage, isTrue);

      final wgMatch = detector.detectSingle(wgApp);
      expect(wgMatch?.fingerprintId, equals('wireguard'));
      expect(wgMatch?.category, equals(CloudServiceCategory.remoteAccess));
    });

    test('Immich template supports optional Intel OpenVINO iGPU + modern Postgres/Valkey', () {
      const appsUc = CuratedAppsUseCase();
      final res = appsUc.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.immich,
          appName: 'immich',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 2283,
          enableHardwareTranscoding: true,
        ),
        deterministicSecretOverride: 'SecretPass123',
      );
      expect(res.isValid, isTrue);
      expect(res.composeYaml, contains('-openvino'));
      expect(res.composeYaml, contains('/dev/dri:/dev/dri'));
      expect(res.composeYaml, contains('valkey/valkey:8-alpine'));
      expect(res.composeYaml, contains('postgres:16-vectorchord'));
      expect(res.redactedPreviewYaml, isNot(contains('SecretPass123')));
    });

    test('ConfigAuditUseCase suppresses remote false-warning and checks 2FA/SSH/Scrub/UPS', () {
      const auditUc = ConfigAuditUseCase();
      final snap = DashboardSnapshot(
        serverProfile: const NasServerProfile(
          id: 'srv1',
          name: 'HomeNAS',
          lanHost: '192.168.1.50',
        ),
        endpoint: ResolvedEndpoint(
          wsUri: Uri.parse('wss://192.168.1.50/api/current'),
          nativeWebUiUri: Uri.parse('https://192.168.1.50/'),
          type: ActiveEndpointType.lan,
          displayHost: '192.168.1.50',
        ),
        systemInfo: const SystemInfoDto(
          hostname: 'homenas',
          version: '25.10.8',
          uptimeSeconds: 86400,
          physMemBytes: 64000000000,
          cores: 16,
          cpuModel: 'x86_64',
        ),
        adapterName: 'V25',
        pools: [
          PoolSummary(
            dto: const PoolDto(
              id: 1,
              name: 'tank',
              status: 'ONLINE',
              healthy: true,
              sizeBytes: 1000000,
              allocatedBytes: 400000,
              freeBytes: 600000,
              dataVdevs: [
                VdevTopologyDto(
                  type: 'RAIDZ2',
                  status: 'ONLINE',
                  diskNames: ['sda', 'sdb', 'sdc', 'sdd'],
                ),
              ],
              cacheVdevs: [
                VdevTopologyDto(
                  type: 'DISK',
                  status: 'ONLINE',
                  diskNames: ['nvme0n1'],
                ),
              ],
            ),
            guardrail: GuardrailAssessment(
              status: GuardrailStatus.standardEditable,
              reasons: const [],
              nativeWebUiUri: Uri.parse('https://192.168.1.50/storage'),
            ),
          ),
        ],
        disks: const [
          DiskDto(name: 'sda', serial: 'S1', model: 'HDD', sizeBytes: 1000),
          DiskDto(name: 'sr0', serial: '', model: 'EmptySlot', sizeBytes: 0, isUnused: true),
        ],
        datasets: const [],
        alerts: const [],
        installedApps: const [
          InstalledAppDto(
            id: 'vpn',
            name: 'vpn',
            state: 'RUNNING',
            customApp: true,
            containerImages: ['tailscale/tailscale:latest'],
          ),
        ],
        services: const [
          ServiceStatusDto(id: 1, service: 'ssh', enabled: true, state: 'RUNNING'),
        ],
        scrubTasks: const [
          ScrubTaskDto(id: 1, poolName: 'tank', thresholdDays: 21, enabled: true),
        ],
        upsStatus: const UpsStatusDto(configured: true, mode: 'MASTER'),
        securityPosture: const SecurityPostureDto(
          twoFactorGlobalEnabled: true,
          sshPasswordAuthEnabled: false,
        ),
        fetchedAt: DateTime.now(),
      );

      // Phantom 0-byte disk excluded cleanly
      expect(snap.physicalDisks, hasLength(1));
      expect(snap.unusedDisks, isEmpty);
      expect(snap.pools.single.topologyPlainLabel, equals('RAIDZ2 (4) + L2ARC (1)'));

      final captured = auditUc.captureSnapshot(snap, services: snap.services);
      final checks = auditUc.evaluateBaselineChecklist(captured);
      final byKey = {for (final c in checks) c.targetKey: c};

      expect(byKey['baseline:remote']?.changeType, equals(ConfigDiffType.baselineOk));
      expect(byKey['baseline:remote']?.afterValue, contains('Tailscale'));
      expect(byKey['baseline:scrub']?.changeType, equals(ConfigDiffType.baselineOk));
      expect(byKey['baseline:2fa']?.changeType, equals(ConfigDiffType.baselineOk));
      expect(byKey['baseline:ssh']?.changeType, equals(ConfigDiffType.baselineOk));
      expect(byKey['baseline:ups']?.changeType, equals(ConfigDiffType.baselineOk));
    });

    test('LocalFileConfigVaultService persists and deletes custom app URLs locally', () async {
      final tmp = await Directory.systemTemp.createTemp('pooldeck_v03_vault_');
      addTearDown(() => tmp.delete(recursive: true));

      final vault = LocalFileConfigVaultService(rootDirectory: tmp);
      await vault.saveCustomAppUrl(
        serverId: 'srv-a',
        appName: 'immich',
        url: 'https://photos.home.arpa',
      );
      expect(
        (await vault.loadCustomAppUrls('srv-a'))['immich'],
        equals('https://photos.home.arpa'),
      );
      await vault.deleteCustomAppUrl(serverId: 'srv-a', appName: 'immich');
      expect((await vault.loadCustomAppUrls('srv-a')).containsKey('immich'), isFalse);
    });
  });
}
