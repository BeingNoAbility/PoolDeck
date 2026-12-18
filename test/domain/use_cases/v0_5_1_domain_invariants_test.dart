import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';

import '../../fakes/strict_demo_server.dart';
import '../../fakes/test_repository_bundle.dart';

/// Executable cross-module domain invariants (Root Cause #4 immunity).
void main() {
  group('Invariant 1: Non-truenas_admin API Key Auth (audit_ro fallback)', () {
    test('authenticateWithApiKey succeeds with null username AND falls back when stale default username is passed', () async {
      final demo = createStrictDemoServer(
        versionString: 'TrueNAS-25.10.7',
        validUsername: 'audit_ro',
        validApiKeys: const {'4-audit-ro-readonly-key'},
        simulateReadOnlyUser: true,
      ).server;
      await demo.start();
      addTearDown(demo.stop);

      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      addTearDown(() async {
        await repo.disconnect();
        await rpc.dispose();
      });

      final profile = NasServerProfile(
        id: 'audit-ro-nas',
        name: 'Audit NAS',
        lanHost: '127.0.0.1',
        lanPort: demo.port,
        useTls: false,
      );

      // Case A: username == null (new API key onboarding flow)
      await repo.connect(
        profile: profile,
        apiKey: '4-audit-ro-readonly-key',
      );
      expect(repo.isConnected, isTrue);
      expect(repo.accessMode, SessionAccessMode.serverReadOnly);
      await repo.disconnect();

      // Case B: even if a legacy caller passes stale 'truenas_admin', adapter
      // falls back to user-agnostic `auth.login_with_api_key` cleanly.
      await repo.connect(
        profile: profile,
        username: 'truenas_admin',
        apiKey: '4-audit-ro-readonly-key',
      );
      expect(repo.isConnected, isTrue);
      expect(repo.accessMode, SessionAccessMode.serverReadOnly);
    });
  });

  group('Invariant 2: App-Space Storage Access Contract (Syncthing UID 568)', () {
    test('Deploying Syncthing grants UID/GID 568 NFSv4 ACE while keeping managed space editable', () async {
      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demo.start();
      addTearDown(demo.stop);

      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final repo = bundle.session;
      addTearDown(() async {
        await repo.disconnect();
        await rpc.dispose();
      });

      final profile = NasServerProfile(
        id: 'syncthing-acl-nas',
        name: 'Demo',
        lanHost: '127.0.0.1',
        lanPort: demo.port,
        useTls: false,
      );
      await repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key');

      const appsUc = CuratedAppsUseCase();
      final syncthingTemplate = appsUc.templateFor(CuratedAppId.syncthing);
      expect(syncthingTemplate.serviceRunAsUid, 568);
      expect(syncthingTemplate.serviceRunAsGid, 568);

      final built = appsUc.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.syncthing,
          appName: 'syncthing',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8384,
        ),
      );
      expect(built.isValid, isTrue);

      final plan = appsUc.buildDeployAppPlan(
        template: syncthingTemplate,
        built: built,
        dataMountPath: '/mnt/tank/photos',
        hostPort: 8384,
      );
      expect(
        plan.steps.any((s) => s.rpcMethod == 'filesystem.setacl'),
        isTrue,
        reason: 'Dry-run plan must disclose UID 568 ACL grant step',
      );

      // Execute deploy with service UID contract
      final progressEvents = await bundle.apps
          .deployCustomComposeApp(
            appName: built.sanitizedAppName,
            composeYaml: built.composeYaml,
            grantServiceUidMountPath: '/mnt/tank/photos',
            serviceRunAsUid: syncthingTemplate.serviceRunAsUid,
            serviceRunAsGid: syncthingTemplate.serviceRunAsGid,
          )
          .toList();
      expect(progressEvents.last.isSuccess, isTrue);

      // Verify UID 568 & GID 568 were appended and managed guardrail stays editable
      final snap = await bundle.snapshot.fetchDashboardSnapshot();
      final photos = snap.datasets.firstWhere((d) => d.dataset.id == 'tank/photos');
      expect(photos.guardrail.status, GuardrailStatus.managed);
      expect(
        photos.acl?.entries.any((e) => e.tag == 'USER' && e.id == 568),
        isTrue,
      );
      expect(
        photos.acl?.entries.any((e) => e.tag == 'GROUP' && e.id == 568),
        isTrue,
      );
    });

    test('FileBrowser Compose keeps generated password out of environment block', () {
      const appsUc = CuratedAppsUseCase();
      final built = appsUc.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'filebrowser',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8085,
        ),
        deterministicSecretOverride: 'StrongTestPass123!',
      );
      expect(built.isValid, isTrue);
      expect(built.composeYaml, isNot(contains('FB_INIT_PASSWORD=')));
      expect(built.composeYaml, contains('unset _INIT_PW'));
      expect(built.redactedPreviewYaml, isNot(contains('StrongTestPass123!')));
    });
  });

  group('Invariant 3: Destructive Delete Ordering with Child Snapshots & Tasks', () {
    test('deleteManagedSpace cleanly removes snapshot tasks, SMB share, and dataset with child snapshots', () async {
      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demo.start();
      addTearDown(demo.stop);

      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final repo = bundle.session;
      addTearDown(() async {
        await repo.disconnect();
        await rpc.dispose();
      });

      await repo.connect(
        profile: NasServerProfile(
          id: 'del-snap-nas',
          name: 'Demo',
          lanHost: '127.0.0.1',
          lanPort: demo.port,
          useTls: false,
        ),
        apiKey: '1-demo-pooldeck-key',
      );

      // Create a managed space with daily snapshots enabled + take a manual snapshot
      await bundle.storage
          .createSharedSpace(
            const ShareSpaceRequest(
              poolName: 'tank',
              spaceName: 'TempSnapSpace',
              description: 'Test',
              accessByUid: {3000: FamilyAccessLevel.readWrite},
              enableDailySnapshots: true,
            ),
          )
          .drain<void>();
      await bundle.storage.timeMachine.createManualSnapshot(
        dataset: 'tank/tempsnapspace',
        name: 'manual-before-delete',
      );

      final snapBefore = await bundle.snapshot.fetchDashboardSnapshot();
      final target = snapBefore.datasets
          .firstWhere((d) => d.dataset.id == 'tank/tempsnapspace');
      expect(
        snapBefore.snapshotTasks.any((t) => t.dataset == 'tank/tempsnapspace'),
        isTrue,
      );

      // Must succeed cleanly with zero orphaned datasets or dangling tasks!
      await bundle.storage.deleteManagedSpace(target);

      final snapAfter = await bundle.snapshot.fetchDashboardSnapshot();
      expect(
        snapAfter.datasets.any((d) => d.dataset.id == 'tank/tempsnapspace'),
        isFalse,
      );
      expect(
        snapAfter.snapshotTasks.any((t) => t.dataset == 'tank/tempsnapspace'),
        isFalse,
      );
    });
  });

  group('Invariant 4: ZFS Physics (Media-Class Isolation & SPECIAL Criticality/Disk Count)', () {
    test('suggestOptimalProposal NEVER mixes HDD and NVMe SSD of identical capacity', () {
      const wizard = PoolWizardUseCase();
      const fourG = 4 * 1024 * 1024 * 1024;
      final mixedMedia = <DiskDto>[
        const DiskDto(
          name: 'sda',
          serial: 'H1',
          model: 'HDD 4G',
          sizeBytes: fourG,
          identifier: '{serial}H1',
          type: 'HDD',
          bus: 'SATA',
          isUnused: true,
        ),
        const DiskDto(
          name: 'sdb',
          serial: 'H2',
          model: 'HDD 4G',
          sizeBytes: fourG,
          identifier: '{serial}H2',
          type: 'HDD',
          bus: 'SATA',
          isUnused: true,
        ),
        const DiskDto(
          name: 'sdc',
          serial: 'H3',
          model: 'HDD 4G',
          sizeBytes: fourG,
          identifier: '{serial}H3',
          type: 'HDD',
          bus: 'SATA',
          isUnused: true,
        ),
        const DiskDto(
          name: 'nvme0n1',
          serial: 'N1',
          model: 'NVMe 4G',
          sizeBytes: fourG,
          identifier: '{serial}N1',
          type: 'SSD',
          bus: 'NVME',
          isUnused: true,
        ),
        const DiskDto(
          name: 'nvme1n1',
          serial: 'N2',
          model: 'NVMe 4G',
          sizeBytes: fourG,
          identifier: '{serial}N2',
          type: 'SSD',
          bus: 'NVME',
          isUnused: true,
        ),
        // Second-hand exported ZFS disk must be excluded from pre-selection until wiped!
        const DiskDto(
          name: 'sde',
          serial: 'OLD1',
          model: 'Salvage 8G',
          sizeBytes: fourG * 2,
          identifier: '{serial}OLD1',
          type: 'HDD',
          bus: 'SATA',
          isUnused: true,
          exportedZpool: 'old_salvage_pool',
        ),
      ];

      final proposal = wizard.suggestOptimalProposal(mixedMedia);
      expect(proposal, isNotNull);
      final classes =
          proposal!.disks.map(PoolWizardUseCase.mediaClassOf).toSet();
      expect(
        classes.length,
        1,
        reason: 'Optimal proposal must NEVER mix HDD and NVMe/SSD drives',
      );
      expect(proposal.disks.map((d) => d.name), containsAll(['sda', 'sdb', 'sdc']));
      expect(proposal.disks.any((d) => d.hasExportedZpool), isFalse);

      expect(wizard.suggestDefaultPoolName({'family-pool'}), 'family-pool-2');
    });

    test('PoolSummary counts real SPECIAL mirror disks (2, not 1) and separates critical metadata from read cache', () {
      final proVault = PoolDto(
        id: 2,
        name: 'pro-vault',
        status: 'ONLINE',
        healthy: true,
        sizeBytes: 16 * 1024 * 1024 * 1024,
        allocatedBytes: 1024,
        freeBytes: 15 * 1024 * 1024 * 1024,
        dataVdevs: const [
          VdevTopologyDto(
            type: 'MIRROR',
            status: 'ONLINE',
            diskNames: ['sde', 'sdf'],
            members: [
              VdevDiskMemberDto(guid: '1', name: 'sde', status: 'ONLINE', diskName: 'sde'),
              VdevDiskMemberDto(guid: '2', name: 'sdf', status: 'ONLINE', diskName: 'sdf'),
            ],
          ),
        ],
        specialVdevs: const [
          VdevTopologyDto(
            type: 'MIRROR',
            status: 'ONLINE',
            diskNames: ['nvme0n1', 'nvme1n1'],
            members: [
              VdevDiskMemberDto(guid: '3', name: 'nvme0n1', status: 'ONLINE', diskName: 'nvme0n1'),
              VdevDiskMemberDto(guid: '4', name: 'nvme1n1', status: 'ONLINE', diskName: 'nvme1n1'),
            ],
          ),
        ],
        cacheVdevs: const [
          VdevTopologyDto(
            type: 'DISK',
            status: 'ONLINE',
            diskNames: ['nvme2n1'],
            members: [
              VdevDiskMemberDto(guid: '5', name: 'nvme2n1', status: 'ONLINE', diskName: 'nvme2n1'),
            ],
          ),
        ],
      );

      final summary = PoolSummary(
        dto: proVault,
        guardrail: GuardrailAssessment(
          status: GuardrailStatus.readOnlyProtected,
          reasons: const [],
          nativeWebUiUri: Uri.parse('https://127.0.0.1/storage'),
        ),
      );

      expect(summary.topologyPlainLabel, 'MIRROR (2) + SPECIAL (2) + L2ARC (1)');
      final friendlyZh = AppLocalizationsZh().resolvePoolTopology(
        summary,
        showTechnical: false,
      );
      expect(friendlyZh, contains('2 块元数据盘（关键）'));
      expect(friendlyZh, contains('1 块读缓存盘'));
      expect(friendlyZh, isNot(contains('加速盘')));
    });
  });
}
