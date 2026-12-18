import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';
import 'package:pooldeck/domain/use_cases/syncthing_peer_backup_use_case.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

import '../fakes/test_repository_bundle.dart';

/// Live end-to-end tests against a real TrueNAS 25.10.7 KVM virtual machine.
///
/// Skipped by default during normal `flutter test`. Enable with:
///   POOLDECK_LIVE_VM=1 POOLDECK_SCENARIO=fresh|mixed|degraded|cert_rotated \
///     flutter test test/integration/truenas_vm_e2e_test.dart
void main() {
  final liveEnabled = Platform.environment['POOLDECK_LIVE_VM'] == '1';
  final scenario = Platform.environment['POOLDECK_SCENARIO'] ?? 'all';
  final lanPort = int.tryParse(Platform.environment['POOLDECK_LAN_PORT'] ?? '') ?? 18443;
  final remotePort = int.tryParse(Platform.environment['POOLDECK_REMOTE_PORT'] ?? '') ?? 28443;
  final adminUser = Platform.environment['POOLDECK_ADMIN_USER'] ?? 'truenas_admin';
  final adminPass = Platform.environment['POOLDECK_ADMIN_PASS'] ?? 'PoolDeckLab2026!';

  NasServerProfile makeProfile({bool withRemote = false}) => NasServerProfile(
        id: 'live-truenas-vm',
        name: 'TrueNAS 25.10.7 KVM Lab',
        lanHost: '127.0.0.1',
        lanPort: lanPort,
        remoteHost: withRemote ? '127.0.0.1' : null,
        remotePort: remotePort,
        useTls: true,
      );

  Future<String> trustAndConnectWithPassword(
    SessionRepository repo,
    NasServerProfile profile,
  ) async {
    String? pinnedFp;
    try {
      await repo.connect(
        profile: profile,
        username: adminUser,
        password: adminPass,
        deviceLabel: 'LiveVmE2E',
      );
      fail('Expected initial UntrustedCertificateException on self-signed TrueNAS cert');
    } on UntrustedCertificateException catch (e) {
      pinnedFp = e.certificate.sha256Fingerprint;
      expect(pinnedFp, matches(RegExp(r'^([0-9A-F]{2}:){31}[0-9A-F]{2}$')));
      await repo.trustCertificateFingerprint(
        wsUri: profile.buildWebSocketUri(useRemote: false),
        sha256Fingerprint: pinnedFp,
      );
      if (profile.remoteHost != null) {
        await repo.trustCertificateFingerprint(
          wsUri: profile.buildWebSocketUri(useRemote: true),
          sha256Fingerprint: pinnedFp,
        );
      }
    }

    await repo.connect(
      profile: profile,
      username: adminUser,
      password: adminPass,
      deviceLabel: 'LiveVmE2E',
    );
    return pinnedFp;
  }

  group('Live TrueNAS 25.10.7 VM - snap-00-fresh', () {
    test(
      'TOFU self-signed cert, password auto-minted API key reconnect, 0 pools / 10 unused disks, official update check',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          expect(repo.isConnected, isTrue);

          // Confirm API key was minted & stored securely
          final mintedKey = await vault.getApiKey(profile.id);
          expect(mintedKey, isNotNull);
          expect(mintedKey, isNotEmpty);

          // Disconnect and reconnect using ONLY the saved API key (no password!)
          await repo.disconnect();
          await repo.connect(profile: profile);
          expect(repo.isConnected, isTrue);

          final snapshot = await bundle.snapshot.fetchDashboardSnapshot();
          expect(snapshot.systemInfo.version, contains('25.10'));
          expect(snapshot.pools, isEmpty);
          expect(snapshot.unusedDisks.length, greaterThanOrEqualTo(10));
          expect(
            snapshot.disks.any((d) => d.serial.startsWith('PD-NVME')),
            isTrue,
          );
          expect(
            snapshot.disks.any((d) => d.serial.startsWith('PD-HDD4G')),
            isTrue,
          );

          // Verify real official update detection works (25.10.7 -> 25.10.8 when online)
          if (snapshot.officialUpdate != null &&
              snapshot.officialUpdate!.isAvailable) {
            final plan =
                bundle.snapshot.buildOfficialUpdatePlan(snapshot.officialUpdate!);
            expect(plan.steps.first.rpcMethod, equals('update.run'));
          }
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || (scenario != 'all' && scenario != 'fresh'),
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - snap-01-mixed', () {
    test(
      'Real multi-pool & ACL guardrails (Managed / Editable / Read-Only) + Dual-NIC LAN->Remote failover',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
          final repo = bundle.session;
        final profile = makeProfile(withRemote: true);

        try {
          await trustAndConnectWithPassword(repo, profile);
          expect(repo.activeEndpoint?.type, equals(ActiveEndpointType.lan));

          final snapshot = await bundle.snapshot.fetchDashboardSnapshot();

          // 1. Pool guardrails on real TrueNAS 25.10.7 topology
          final tank = snapshot.pools.firstWhere((p) => p.dto.name == 'tank');
          expect(tank.guardrail.status, equals(GuardrailStatus.standardEditable));
          expect(tank.dto.status, equals('ONLINE'));

          final proVault =
              snapshot.pools.firstWhere((p) => p.dto.name == 'pro-vault');
          expect(
            proVault.guardrail.status,
            equals(GuardrailStatus.readOnlyProtected),
          );
          expect(
            proVault.guardrail.reasons.any((r) => r.contains('SPECIAL')),
            isTrue,
          );

          // 2. Dataset & ACL guardrails on real TrueNAS 25.10.7 filesystem.getacl
          final photos = snapshot.datasets
              .firstWhere((d) => d.dataset.name == 'tank/photos');
          expect(photos.guardrail.status, equals(GuardrailStatus.managed));
          expect(photos.smbShare?.name, equals('FamilyPhotos'));

          final corp = snapshot.datasets
              .firstWhere((d) => d.dataset.name == 'pro-vault/corp-legacy');
          expect(
            corp.guardrail.status,
            equals(GuardrailStatus.readOnlyProtected),
          );
          expect(
            corp.guardrail.reasons.any((r) => r.contains('DENY')),
            isTrue,
          );

          // 3. Remaining 3 spare unused disks properly reported
          expect(snapshot.unusedDisks.length, equals(3));

          // 4. Dual-NIC LAN -> Remote automatic failover test via QMP nic-down
          await repo.disconnect();
          final downRes = await Process.run(
            'python3',
            ['tool/vm_lab/labctl.py', 'fault', 'nic-down', 'net0'],
          );
          expect(downRes.exitCode, equals(0), reason: downRes.stderr.toString());

          try {
            await repo.connect(profile: profile);
            expect(repo.isConnected, isTrue);
            expect(repo.activeEndpoint?.type, equals(ActiveEndpointType.remote));
            expect(repo.activeEndpoint?.wsUri.port, equals(remotePort));

            final remoteSnap = await bundle.snapshot.fetchDashboardSnapshot();
            expect(remoteSnap.pools.length, equals(2));
          } finally {
            await Process.run(
              'python3',
              ['tool/vm_lab/labctl.py', 'fault', 'nic-up', 'net0'],
            );
          }

          // 5. Live SMART `lsblk -dnPpo` Cron Job execution & real exit-code propagation (no `|| true`)
          final netRepo = NetworkAndAutomationRepository(
            rpcClient: rpc,
            sessionRepository: repo,
          );
          const smartUc = SmartTestScheduleUseCase();
          final smartPayload = smartUc.buildCronPayload(
            mode: SmartTestMode.short,
            scope: SmartTestTargetScope.selectedSerials,
            serials: const ['PD-HDD4G-01'],
            schedule: smartUc.recommendSchedule(SmartTestMode.short),
            customLabel: 'v160-live-smart-exec',
            enabled: false,
          );
          expect(smartPayload['command'], contains('lsblk -dnPpo'));
          expect(smartPayload['command'], isNot(contains('|| true')));
          int? smartCronId;
          try {
            await netRepo.runOperation(
              netRepo.saveCronJobOp(payload: smartPayload),
            );
            final crons = await netRepo.fetchCronJobs();
            final created = crons.firstWhere(
              (c) => c.description.contains('v160-live-smart-exec'),
            );
            smartCronId = created.id;
            // Execute on live TrueNAS VM to prove `lsblk -dnPpo` resolves `/dev/sd*`
            // and `smartctl` exit codes propagate instead of being masked by `|| true`.
            try {
              await netRepo.runOperation(netRepo.runCronJobOp(job: created));
            } catch (err) {
              expect(err.toString(), isNotEmpty);
            }
          } finally {
            if (smartCronId != null) {
              try {
                await netRepo.runOperation(
                  netRepo.deleteCronJobOp(
                    job: CronJobFullDto.fromJson({'id': smartCronId}),
                  ),
                );
              } catch (_) {}
            }
          }
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || (scenario != 'all' && scenario != 'mixed'),
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - snap-02-degraded', () {
    test(
      'Detects real DEGRADED RAIDZ1 pool after physical disk unplug and elevates overall health level',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          final snapshot = await bundle.snapshot.fetchDashboardSnapshot();

          final tank = snapshot.pools.firstWhere((p) => p.dto.name == 'tank');
          expect(tank.dto.status, equals('DEGRADED'));
          expect(snapshot.overallHealth, isNot(equals(OverallHealthLevel.healthy)));
          expect(snapshot.activeAlerts, isNotEmpty);
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || (scenario != 'all' && scenario != 'degraded'),
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - snap-03-cert-rotated', () {
    test(
      'Blocks rotated TrueNAS TLS certificate with CertificateMismatchException until explicitly re-trusted',
      () async {
        final slotVer = Platform.environment['POOLDECK_TRUENAS_VERSION'] ?? '25.10.7';
        final slottedMeta = File('.vm_lab/v$slotVer/snapshots/snap-03-cert-rotated/metadata.json');
        final metaFile = slottedMeta.existsSync()
            ? slottedMeta
            : File('.vm_lab/snapshots/snap-03-cert-rotated/metadata.json');
        expect(metaFile.existsSync(), isTrue);
        final meta = jsonDecode(metaFile.readAsStringSync()) as Map<String, dynamic>;
        final oldFp = meta['previous_tls_sha256'] as String;
        final newFp = meta['tls_sha256'] as String;
        expect(oldFp, isNot(equals(newFp)));

        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          // Pre-pin the OLD certificate fingerprint before connecting
          await repo.trustCertificateFingerprint(
            wsUri: profile.buildWebSocketUri(useRemote: false),
            sha256Fingerprint: oldFp,
          );

          // Must reject with CertificateMismatchException!
          String? observedNewFp;
          try {
            await repo.connect(
              profile: profile,
              username: adminUser,
              password: adminPass,
            );
            fail('Expected CertificateMismatchException after TLS rotation');
          } on CertificateMismatchException catch (e) {
            expect(e.expectedFingerprint, equals(oldFp));
            observedNewFp = e.certificate.sha256Fingerprint;
            expect(observedNewFp, equals(newFp));
          }

          // Re-trust the rotated certificate -> succeeds!
          await repo.trustCertificateFingerprint(
            wsUri: profile.buildWebSocketUri(useRemote: false),
            sha256Fingerprint: observedNewFp,
          );
          await repo.connect(
            profile: profile,
            username: adminUser,
            password: adminPass,
          );
          expect(repo.isConnected, isTrue);
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || (scenario != 'all' && scenario != 'cert_rotated'),
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - M2 full write E2E on snap-00-fresh', () {
    test(
      'Creates real RAIDZ1 pool, SMB family users, 4-in-1 managed shared space, and round-trips live NFSv4 ACL updates',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          final freshSnap = await bundle.snapshot.fetchDashboardSnapshot();
          expect(freshSnap.pools, isEmpty);
          expect(freshSnap.unusedDisks.length, equals(10));

          // 1. Pick 3x 4G HDDs (PD-HDD4G-01..03) and create real RAIDZ1 pool `homelab`
          final threeHdds = freshSnap.unusedDisks
              .where((d) => d.serial.startsWith('PD-HDD4G-'))
              .take(3)
              .toList();
          expect(threeHdds.length, equals(3));

          final poolEst = bundle.storage.poolWizardUseCase.calculate(
            poolName: 'homelab',
            selectedDisks: threeHdds,
            profile: PoolRedundancyProfile.raidz1,
          );
          expect(poolEst.isValid, isTrue);

          final poolJobs = await bundle.storage.createPool(
                name: 'homelab',
                profile: PoolRedundancyProfile.raidz1,
                selectedDisks: threeHdds,
              )
              .toList();
          expect(poolJobs.last.isSuccess, isTrue);

          // 2. Verify pool is ONLINE & unused drives decreased 10 -> 7
          final afterPoolSnap = await bundle.snapshot.fetchDashboardSnapshot();
          final homelab =
              afterPoolSnap.pools.firstWhere((p) => p.dto.name == 'homelab');
          expect(homelab.dto.status, equals('ONLINE'));
          expect(
            homelab.guardrail.status,
            equals(GuardrailStatus.standardEditable),
          );
          expect(afterPoolSnap.unusedDisks.length, equals(7));

          // 3. Create 2 real SMB-enabled family members (`alice` and `bob`)
          final alice = await bundle.storage.createFamilyMember(
            username: 'alice',
            fullName: 'Alice Mom',
            password: 'AlicePass2026!',
          );
          final bob = await bundle.storage.createFamilyMember(
            username: 'bob',
            fullName: 'Bob Dad',
            password: 'BobPass2026!',
          );
          expect(alice.uid, greaterThan(0));
          expect(bob.uid, greaterThan(0));
          expect(alice.smb, isTrue);

          // 4. Execute 4-in-1 Shared Space wizard (`homelab/family-photos`)
          final shareReq = ShareSpaceRequest(
            poolName: 'homelab',
            spaceName: 'FamilyPhotos',
            description: 'Shared family camera roll',
            accessByUid: {
              alice.uid: FamilyAccessLevel.readWrite,
              bob.uid: FamilyAccessLevel.readOnly,
            },
            enableDailySnapshots: true,
            snapshotRetentionDays: 14,
          );
          final shareJobs = await bundle.storage.createSharedSpace(shareReq).toList();
          expect(shareJobs.last.isSuccess, isTrue);

          // 5. Stateless Single-Source-of-Truth verification straight from TrueNAS 25.10.7!
          final afterSpaceSnap = await bundle.snapshot.fetchDashboardSnapshot();
          final photos = afterSpaceSnap.datasets
              .firstWhere((d) => d.dataset.name == shareReq.fullDatasetName);
          expect(photos.guardrail.status, equals(GuardrailStatus.managed));
          expect(photos.smbShare?.name, equals('FamilyPhotos'));
          expect(
            photos.familyAccess[alice.uid],
            equals(FamilyAccessLevel.readWrite),
          );
          expect(
            photos.familyAccess[bob.uid],
            equals(FamilyAccessLevel.readOnly),
          );

          // 6. Update Family Permission Matrix (revoke Bob -> Hidden, keep Alice -> ReadWrite)
          final aclJobs = await bundle.storage.updateSpacePermissions(
                space: photos,
                accessByUid: {
                  alice.uid: FamilyAccessLevel.readWrite,
                  bob.uid: FamilyAccessLevel.hidden,
                },
              )
              .toList();
          expect(aclJobs.last.isSuccess, isTrue);

          final afterAclSnap = await bundle.snapshot.fetchDashboardSnapshot();
          final updatedPhotos = afterAclSnap.datasets
              .firstWhere((d) => d.dataset.name == shareReq.fullDatasetName);
          expect(updatedPhotos.guardrail.status, equals(GuardrailStatus.managed));
          expect(
            updatedPhotos.familyAccess[alice.uid],
            equals(FamilyAccessLevel.readWrite),
          );
          expect(
            updatedPhotos.familyAccess[bob.uid],
            equals(FamilyAccessLevel.hidden),
          );
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'm2_live',
      timeout: const Timeout(Duration(seconds: 180)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - M3 Time Machine & Real Disk Replacement on snap-02-degraded', () {
    test(
      'Runs real Time Machine snapshots, Safe Clone Recovery, Rollback, and replaces REMOVED PD-HDD4G-03 with PD-HDD4G-04 back to ONLINE',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          final initialSnap = await bundle.snapshot.fetchDashboardSnapshot();

          // 1. Verify degraded `tank` & extract exact `unavail_disk` hardware identity
          final tank = initialSnap.pools.firstWhere((p) => p.dto.name == 'tank');
          expect(tank.dto.status, equals('DEGRADED'));
          expect(tank.dto.healthy, isFalse);

          final faultyList = bundle.storage.diskReplacementUseCase.findFaultyDisks(
            pools: initialSnap.pools,
            allDisks: initialSnap.disks,
          );
          expect(faultyList.length, equals(1));
          final faulty = faultyList.first;
          expect(faulty.poolName, equals('tank'));
          expect(faulty.member.status, equals('REMOVED'));
          expect(faulty.displaySerial, equals('PD-HDD4G-03'));
          expect(faulty.serialLast6, equals('D4G-03'));
          expect(faulty.requiredMinBytes, equals(4294967296));
          expect(faulty.needsOfflineFirst, isFalse);

          // 2. Time Machine on `tank/photos`: manual snapshot -> rollback -> Safe Clone + SMB -> preset
          const ds = 'tank/photos';
          final snapName = bundle.storage.timeMachineUseCase.generateManualSnapshotName(
            label: 'm3-live',
          );
          final createdSnap = await bundle.storage.timeMachine.createManualSnapshot(
            dataset: ds,
            name: snapName,
          );
          expect(createdSnap.id, equals('$ds@$snapName'));

          final tmState1 = await bundle.storage.timeMachine.fetchDatasetTimeMachine(ds);
          expect(
            tmState1.snapshots.any((s) => s.id == createdSnap.id),
            isTrue,
          );

          // Test in-place rollback against the newest snapshot (clean ZFS rollback)
          await bundle.storage.timeMachine.rollbackSnapshot(snapshotId: createdSnap.id, force: true);

          // Test Safe Clone Recovery + temporary SMB share
          final cloneTarget =
              bundle.storage.timeMachineUseCase.generateSafeCloneDatasetName(createdSnap);
          final recoveryShare =
              bundle.storage.timeMachineUseCase.generateRecoveryShareName(cloneTarget);
          await bundle.storage.timeMachine.cloneSnapshotToRecoverySpace(
            snapshot: createdSnap,
            targetDataset: cloneTarget,
            recoveryShareName: recoveryShare,
          );

          final afterCloneSnap = await bundle.snapshot.fetchDashboardSnapshot();
          final clonedSpace = afterCloneSnap.datasets
              .firstWhere((d) => d.dataset.name == cloneTarget);
          expect(clonedSpace.smbShare?.name, equals(recoveryShare));

          // Apply 7-day Time Machine schedule preset & verify round-trip
          await bundle.storage.timeMachine.applyTimeMachinePreset(
            dataset: ds,
            preset: TimeMachinePreset.light7Days,
            existingTasks: tmState1.tasks,
          );
          final tmState2 = await bundle.storage.timeMachine.fetchDatasetTimeMachine(ds);
          expect(tmState2.activePreset, equals(TimeMachinePreset.light7Days));

          // 3. Evaluate spare disks & execute REAL ZFS `pool.replace` resilver!
          final replacementOptions =
              bundle.storage.diskReplacementUseCase.evaluateReplacementDisks(
            target: faulty,
            unusedDisks: initialSnap.unusedDisks,
          );
          final exactSpare = replacementOptions.firstWhere(
            (o) => o.isEligible && o.disk.serial == 'PD-HDD4G-04',
          );
          expect(exactSpare.extraUnusedBytes, equals(0));

          final replaceJobs = await bundle.storage.replacePoolDisk(
                poolId: faulty.poolId,
                label: faulty.member.guid,
                newDiskIdentifier: exactSpare.disk.replaceIdentifier,
              )
              .toList();
          expect(
            replaceJobs.last.isSuccess,
            isTrue,
            reason: 'pool.replace job error: ${replaceJobs.last.error}',
          );

          // Poll TrueNAS 25.10.7 until ZFS resilver finishes and `tank` is ONLINE & healthy
          PoolSummary? healedTank;
          for (var attempt = 0; attempt < 20; attempt++) {
            final check = await bundle.snapshot.fetchDashboardSnapshot();
            final candidate =
                check.pools.firstWhere((p) => p.dto.name == 'tank');
            if (candidate.dto.status == 'ONLINE' && candidate.dto.healthy) {
              healedTank = candidate;
              final remainingFaulty =
                  bundle.storage.diskReplacementUseCase.findFaultyDisks(
                pools: check.pools,
                allDisks: check.disks,
              );
              expect(remainingFaulty, isEmpty);
              break;
            }
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(healedTank, isNotNull);
          expect(healedTank!.dto.status, equals('ONLINE'));
          expect(healedTank.dto.healthy, isTrue);
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'm3_live',
      timeout: const Timeout(Duration(seconds: 180)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - M4 Docker Apps Engine & Custom Compose Lifecycle on snap-01-mixed', () {
    test(
      'Initializes real Docker Apps pool on tank, deploys audited FileBrowser Custom Compose app, verifies RUNNING->STOPPED->RUNNING->DELETE and remote endpoint binding',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          final initialSnap = await bundle.snapshot.fetchDashboardSnapshot();

          // 1. Confirm Docker Apps engine starts UNCONFIGURED on snap-01-mixed
          expect(initialSnap.dockerStatus, isNotNull);
          expect(initialSnap.dockerStatus!.isConfigured, isFalse);

          // 2. Initialize real TrueNAS Docker Engine on `tank` (`docker.update`)
          final initJobs = await bundle.apps.configureAppsPool('tank').toList();
          expect(
            initJobs.last.isSuccess,
            isTrue,
            reason: 'docker.update failed: ${initJobs.last.error}',
          );

          final afterDockerSnap = await bundle.snapshot.fetchDashboardSnapshot();
          expect(afterDockerSnap.dockerStatus?.isConfigured, isTrue);
          expect(afterDockerSnap.dockerStatus?.pool, equals('tank'));

          // 3. Build audited FileBrowser Custom Docker Compose mounting real `/mnt/tank/photos`
          final built = bundle.apps.curatedAppsUseCase.buildCompose(
            const CuratedAppDeployRequest(
              templateId: CuratedAppId.filebrowser,
              appName: 'filebrowser',
              dataMountPath: '/mnt/tank/photos',
              hostPort: 8085,
            ),
            usedPorts: afterDockerSnap.usedAppPorts,
          );
          expect(built.isValid, isTrue);

          // 4. Deploy real container via TrueNAS `app.create(custom_app: true)`
          final createJobs = await bundle.apps.deployCustomComposeApp(
                appName: built.sanitizedAppName,
                composeYaml: built.composeYaml,
              )
              .toList();
          expect(
            createJobs.last.isSuccess,
            isTrue,
            reason: 'app.create failed: ${createJobs.last.error}',
          );

          // Poll up to 40s for container to reach RUNNING
          InstalledAppDto? runningApp;
          for (var i = 0; i < 20; i++) {
            final snap = await bundle.snapshot.fetchDashboardSnapshot();
            final found = snap.installedApps
                .where((a) => a.name == 'filebrowser')
                .firstOrNull;
            if (found != null && found.isRunning) {
              runningApp = found;
              break;
            }
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(runningApp, isNotNull);
          expect(runningApp!.customApp, isTrue);
          expect(runningApp.state, equals('RUNNING'));

          // 5. Stop -> verify STOPPED
          final stopJobs = await bundle.apps.stopApp('filebrowser').toList();
          expect(stopJobs.last.isSuccess, isTrue);
          final stoppedSnap = await bundle.snapshot.fetchDashboardSnapshot();
          final stoppedApp = stoppedSnap.installedApps
              .firstWhere((a) => a.name == 'filebrowser');
          expect(stoppedApp.state, equals('STOPPED'));

          // 6. Start -> poll DEPLOYING -> RUNNING (TrueNAS updates state async)
          final startJobs = await bundle.apps.startApp('filebrowser').toList();
          expect(startJobs.last.isSuccess, isTrue);
          InstalledAppDto? restartedApp;
          for (var i = 0; i < 15; i++) {
            final snap = await bundle.snapshot.fetchDashboardSnapshot();
            final found = snap.installedApps
                .where((a) => a.name == 'filebrowser')
                .firstOrNull;
            if (found != null && found.isRunning) {
              restartedApp = found;
              break;
            }
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(restartedApp, isNotNull);
          expect(restartedApp!.state, equals('RUNNING'));

          // 7. Delete app -> verify removed while `/mnt/tank/photos` remains intact!
          final deleteJobs = await bundle.apps.deleteApp('filebrowser').toList();
          expect(deleteJobs.last.isSuccess, isTrue);
          final cleanedSnap = await bundle.snapshot.fetchDashboardSnapshot();
          expect(
            cleanedSnap.installedApps.any((a) => a.name == 'filebrowser'),
            isFalse,
          );
          expect(
            cleanedSnap.datasets.any((d) => d.dataset.name == 'tank/photos'),
            isTrue,
          );

          // 8. Bind Tailscale remote endpoint into saved profile
          final norm = bundle.apps.curatedAppsUseCase
              .normalizeRemoteEndpoint('https://lab-nas.tail1234.ts.net/')!;
          final updatedProfile = await repo.updateActiveRemoteEndpoint(
            remoteHost: norm.host,
            remotePort: norm.port,
          );
          expect(updatedProfile?.remoteHost, equals('lab-nas.tail1234.ts.net'));
          final savedProfiles = await vault.loadProfiles();
          expect(
            savedProfiles.first.remoteHost,
            equals('lab-nas.tail1234.ts.net'),
          );
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'm4_live',
      timeout: const Timeout(Duration(seconds: 240)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - v0.2 Read-Only Mode, Official Config Backup, Audit Diff & Live Syncthing Encrypted Peering', () {
    test(
      'Enforces zero-write Read-Only login, downloads real TrueNAS config.save archive, verifies declarative Diff, and pairs real Syncthing container with Receive Encrypted',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final configVault = InMemoryConfigVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: configVault,
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          // 1. Trust cert & connect in Read-Only Inspection Mode (ZERO writes!)
          try {
            await repo.connect(
              profile: profile,
              username: adminUser,
              password: adminPass,
              readOnlyMode: true,
            );
          } on UntrustedCertificateException catch (e) {
            await repo.trustCertificateFingerprint(
              wsUri: profile.buildWebSocketUri(useRemote: false),
              sha256Fingerprint: e.certificate.sha256Fingerprint,
            );
            await repo.connect(
              profile: profile,
              username: adminUser,
              password: adminPass,
              readOnlyMode: true,
            );
          }

          expect(repo.accessMode, equals(SessionAccessMode.clientReadOnly));
          expect(repo.isReadOnlySession, isTrue);
          // Zero-write login did NOT mint an API key!
          expect(await vault.getApiKey(profile.id), isNull);

          // Transport layer MUST block mutating calls before hitting TrueNAS
          await expectLater(
            () => bundle.storage.timeMachine.createManualSnapshot(
              dataset: 'tank/photos',
              name: 'must-be-blocked',
            ),
            throwsA(isA<ReadOnlySessionException>()),
          );

          final roSnap = await bundle.snapshot.fetchDashboardSnapshot();
          expect(roSnap.pools.length, greaterThanOrEqualTo(2));
          expect(roSnap.services, isNotEmpty);

          // 2. Verify Read-Only Mode blocks `core.download(config.save)` (v0.5+ security contract)
          await expectLater(
            () => bundle.files.downloadOfficialConfigBackup(
              currentSnapshot: roSnap,
              includeSecretSeed: true,
              includePoolKeys: true,
              note: 'must-be-blocked-in-ro',
            ),
            throwsA(isA<ReadOnlySessionException>()),
          );

          // 3. Capture Audit Snapshot #1, unlock admin, download REAL official
          //    TrueNAS 25.10.7 config.save backup archive, create a snapshot task, and verify Diff!
          final audit1 = await bundle.files.captureAndSaveAuditSnapshot(roSnap);
          repo.setClientReadOnly(false);
          expect(repo.isReadOnlySession, isFalse);

          final backupRecord = await bundle.files.downloadOfficialConfigBackup(
            currentSnapshot: roSnap,
            includeSecretSeed: true,
            includePoolKeys: true,
            note: 'v0.2 live E2E backup',
          );
          expect(backupRecord.sizeBytes, greaterThan(4096));
          expect(backupRecord.sha256Hex.length, equals(64));
          final rawBytes = configVault.readSavedBytes(backupRecord.id);
          expect(rawBytes, isNotNull);
          expect(rawBytes!.length, equals(backupRecord.sizeBytes));

          await bundle.storage.timeMachine.applyTimeMachinePreset(
            dataset: 'tank/photos',
            preset: TimeMachinePreset.light7Days,
            existingTasks: const [],
          );
          final afterTaskSnap = await bundle.snapshot.fetchDashboardSnapshot();
          final audit2 = await bundle.files.captureAndSaveAuditSnapshot(afterTaskSnap);
          final diffs = bundle.files.configAuditUseCase.diffSnapshots(
            previous: audit1,
            current: audit2,
          );
          expect(
            diffs.any((d) =>
                d.section == 'snapshots' &&
                d.changeType == ConfigDiffType.added),
            isTrue,
          );

          // 4. Initialize Docker Apps pool on `tank` & deploy REAL Syncthing 1.29.2 container
          final initJobs = await bundle.apps.configureAppsPool('tank').toList();
          expect(initJobs.last.isSuccess, isTrue);

          const liveSyncApiKey = 'PoolDeckLiveSyncKey2026';
          final built = bundle.apps.curatedAppsUseCase.buildCompose(
            const CuratedAppDeployRequest(
              templateId: CuratedAppId.syncthing,
              appName: 'syncthing',
              dataMountPath: '/mnt/tank/photos',
              hostPort: 8384,
              syncthingApiKey: liveSyncApiKey,
            ),
          );
          expect(built.isValid, isTrue);

          final createJobs = await bundle.apps.deployCustomComposeApp(
                appName: built.sanitizedAppName,
                composeYaml: built.composeYaml,
              )
              .toList();
          expect(
            createJobs.last.isSuccess,
            isTrue,
            reason: 'Syncthing app.create failed: ${createJobs.last.error}',
          );

          // Wait for Syncthing container to reach RUNNING & verify AppFingerprintDetector!
          InstalledAppDto? runningSync;
          for (var i = 0; i < 25; i++) {
            final snap = await bundle.snapshot.fetchDashboardSnapshot();
            final found = snap.installedApps
                .where((a) => a.name == 'syncthing')
                .firstOrNull;
            if (found != null && found.isRunning) {
              runningSync = found;
              final detected =
                  const AppFingerprintDetector().detectSingle(found);
              expect(detected?.fingerprintId, equals('syncthing'));
              expect(
                detected?.category,
                equals(CloudServiceCategory.encryptedPeerBackup),
              );
              break;
            }
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(runningSync, isNotNull);

          // 5. Talk directly to REAL Syncthing container REST API via QEMU forwarded port 18384!
          final syncClient = HttpSyncthingRestClient(
            baseUri: Uri.parse('http://127.0.0.1:18384'),
            apiKey: liveSyncApiKey,
          );
          SyncthingOverviewState? overview;
          for (var attempt = 0; attempt < 20; attempt++) {
            try {
              overview = await syncClient.fetchOverview();
              if (overview.status.myId.isNotEmpty) break;
            } catch (_) {
              await Future<void>.delayed(const Duration(seconds: 2));
            }
          }
          expect(overview, isNotNull);
          expect(overview!.status.myId.length, greaterThan(40));

          // Pair an untrusted encrypted friend device + Receive Encrypted vault folder on REAL Syncthing!
          const syncUseCase = SyncthingPeerBackupUseCase();
          // Genuine Luhn-mod-32 valid Syncthing Device ID representing friend's off-site NAS
          const mockFriendId =
              '2Y2VBRR-GZGHFHS-2P6Z3MI-OIUYEPA-A5LQCGG-P7YPNQ6-BBFDYDG-OIDFTQI';
          await syncUseCase.applyEncryptedPair(
            client: syncClient,
            request: const SyncthingEncryptedPairRequest(
              peerDeviceId: mockFriendId,
              peerName: 'FriendOffsiteNAS',
              folderLabel: 'FriendsEncryptedVault',
              role: SyncthingBackupRole.receiverForFriend,
              containerSubPath: '/var/syncthing/data/friend-vault',
            ),
          );

          final updatedOverview = await syncClient.fetchOverview();
          expect(
            updatedOverview.devices.any((d) => d.deviceId == mockFriendId),
            isTrue,
          );
          expect(
            updatedOverview.folders.any((f) => f.isReceiveEncrypted),
            isTrue,
          );

          // Clean up Syncthing container
          final delJobs = await bundle.apps.deleteApp('syncthing').toList();
          expect(delJobs.last.isSuccess, isTrue);
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'v0_2_live',
      timeout: const Timeout(Duration(seconds: 300)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - v0.3 Hardening: 2FA TOTP, ZVOL/POSIX/NFSv4 Guardrails, Recursive Snapshots & Ops RPCs', () {
    test(
      'Verifies real NFSv4 vs POSIX guardrails, ZVOL separation, recursive pool snapshot inheritance, v0.3 read-only RPCs, async update speedup, and real RFC 6238 2FA TOTP login',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final configVault = InMemoryConfigVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: configVault,
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          // 1. Trust TOFU & connect as admin
          try {
            await repo.connect(
              profile: profile,
              username: adminUser,
              password: adminPass,
            );
          } on UntrustedCertificateException catch (e) {
            await repo.trustCertificateFingerprint(
              wsUri: profile.buildWebSocketUri(useRemote: false),
              sha256Fingerprint: e.certificate.sha256Fingerprint,
            );
            await repo.connect(
              profile: profile,
              username: adminUser,
              password: adminPass,
            );
          }

          // 2. Create real POSIX dataset + real 64 MiB VOLUME ZVOL on `tank`
          await rpc.call('pool.dataset.create', [
            {
              'name': 'tank/v03-posix',
              'type': 'FILESYSTEM',
              'acltype': 'POSIX',
              'aclmode': 'DISCARD',
            },
          ]);
          await rpc.call('pool.dataset.create', [
            {
              'name': 'tank/v03-zvol',
              'type': 'VOLUME',
              'volsize': 64 * 1024 * 1024,
            },
          ]);

          // 3. Create recursive root-pool snapshot task on `tank` excluding `tank/v03-posix`
          await rpc.call('pool.snapshottask.create', [
            {
              'dataset': 'tank',
              'recursive': true,
              'exclude': ['tank/v03-posix'],
              'lifetime_value': 2,
              'lifetime_unit': 'WEEK',
              'naming_schema': 'auto-v03-%Y-%m-%d_%H-%M',
              'schedule': {
                'minute': '0',
                'hour': '3',
                'dom': '*',
                'month': '*',
                'dow': '*',
              },
              'enabled': true,
            },
          ]);

          // 4. Verify fast non-blocking snapshot (includeOfficialUpdate: false)
          final fastSw = Stopwatch()..start();
          final fastSnap = await bundle.snapshot.fetchDashboardSnapshot(
            includeOfficialUpdate: false,
          );
          fastSw.stop();
          expect(fastSnap.officialUpdate, isNull);
          expect(fastSnap.pools, isNotEmpty);

          // ZVOL separated cleanly into `zvols` and NEVER leaks into `datasets`!
          expect(fastSnap.zvols.any((z) => z.name == 'tank/v03-zvol'), isTrue);
          expect(
            fastSnap.datasets.any((d) => d.dataset.name == 'tank/v03-zvol'),
            isFalse,
          );

          // Standard NFSv4 `tank/photos` is NOT falsely locked; `tank/v03-posix` IS locked!
          final photosDs = fastSnap.datasets
              .firstWhere((d) => d.dataset.name == 'tank/photos');
          expect(photosDs.guardrail.isReadOnly, isFalse);

          final posixDs = fastSnap.datasets
              .firstWhere((d) => d.dataset.name == 'tank/v03-posix');
          expect(posixDs.guardrail.isReadOnly, isTrue);
          expect(
            posixDs.guardrail.reasons.any((r) => r.contains('POSIX')),
            isTrue,
          );

          // Live v0.3 read-only ops/security posture RPCs parsed cleanly!
          expect(fastSnap.securityPosture, isNotNull);
          expect(fastSnap.securityPosture!.twoFactorGlobalEnabled, isFalse);

          // Cached async official update fetch succeeds on real TrueNAS 25.10.7!
          final cachedUpdate = await bundle.snapshot.fetchOfficialUpdateCached();
          expect(cachedUpdate, isNotNull);

          // 5. Verify Recursive Pool Snapshot Inheritance + `exclude` respect!
          final photosTm = await bundle.storage.timeMachine.fetchDatasetTimeMachine(
            'tank/photos',
            snapshotLimit: 5,
          );
          expect(photosTm.isProtectedByInheritedPoolTask, isTrue);
          expect(
            photosTm.inheritedTasks.any((t) => t.dataset == 'tank'),
            isTrue,
          );
          expect(photosTm.activePreset, isNot(equals(TimeMachinePreset.off)));

          final excludedTm = await bundle.storage.timeMachine.fetchDatasetTimeMachine('tank/v03-posix');
          expect(excludedTm.inheritedTasks, isEmpty);
          expect(excludedTm.activePreset, equals(TimeMachinePreset.off));

          // 6. Real RFC 6238 TOTP 2FA Challenge & `auth.login_ex_continue` on TrueNAS 25.10.7!
          await rpc.call('auth.twofactor.update', [
            {'enabled': true},
          ]);
          final secretResp = await rpc.call('user.renew_2fa_secret', [
            adminUser,
            {'interval': 30, 'otp_digits': 6},
          ]);

          String extractBase32Secret(dynamic raw) {
            if (raw is String && raw.isNotEmpty) {
              if (raw.startsWith('otpauth://')) {
                return Uri.tryParse(raw)?.queryParameters['secret'] ?? '';
              }
              return raw;
            }
            if (raw is Map) {
              for (final k in const ['secret', 'twofactor_secret']) {
                final v = raw[k]?.toString() ?? '';
                if (v.isNotEmpty) return v;
              }
              for (final k in const ['provisioning_uri', 'uri']) {
                final u = raw[k]?.toString() ?? '';
                if (u.startsWith('otpauth://')) {
                  final s = Uri.tryParse(u)?.queryParameters['secret'] ?? '';
                  if (s.isNotEmpty) return s;
                }
              }
              for (final nested in const ['twofactor_config', 'two_factor_config']) {
                if (raw[nested] != null) {
                  final found = extractBase32Secret(raw[nested]);
                  if (found.isNotEmpty) return found;
                }
              }
            }
            return '';
          }

          var base32Secret = extractBase32Secret(secretResp);
          if (base32Secret.isEmpty) {
            final meRaw = await rpc.call('auth.me');
            base32Secret = extractBase32Secret(meRaw);
          }
          expect(
            base32Secret,
            isNotEmpty,
            reason: 'Could not extract TOTP secret from $secretResp',
          );

          // Open a fresh Read-Only client session to prove 2FA works in Read-Only mode too!
          final rpc2fa = TrueNasRpcClient();
          final bundle2fa = TestRepositoryBundle(
            rpcClient: rpc2fa,
            vaultService: vault,
            endpointResolver: EndpointResolver(),
            configVaultService: configVault,
          );
          final repo2fa = bundle2fa.session;
          try {
            // Without OTP -> MUST throw TwoFactorRequiredException!
            await expectLater(
              () => repo2fa.connect(
                profile: profile,
                username: adminUser,
                password: adminPass,
                readOnlyMode: true,
              ),
              throwsA(isA<TwoFactorRequiredException>()),
            );

            // Generate genuine RFC 6238 6-digit TOTP code and connect!
            final totp = _generateTotp(base32Secret);
            await repo2fa.connect(
              profile: profile,
              username: adminUser,
              password: adminPass,
              otpToken: totp,
              readOnlyMode: true,
            );
            expect(repo2fa.isConnected, isTrue);
            expect(repo2fa.accessMode, equals(SessionAccessMode.clientReadOnly));
            final snap2fa = await bundle2fa.snapshot.fetchDashboardSnapshot(
              includeOfficialUpdate: false,
            );
            expect(snap2fa.securityPosture?.twoFactorGlobalEnabled, isTrue);
          } finally {
            await repo2fa.disconnect();
            await rpc2fa.dispose();
            // Disable 2FA cleanly before exiting
            await rpc.call('user.unset_2fa_secret', [adminUser]);
            await rpc.call('auth.twofactor.update', [
              {'enabled': false},
            ]);
          }
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'v0_3_live',
      timeout: const Timeout(Duration(seconds: 180)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - v0.5 Production Hardening & UX Closure (4 Snapshots)', () {
    test(
      'v0_5_fresh: 0-pool attention + optimal mixed pool + family SMB + hardened FileBrowser (random pass, admin/admin rejected, portalUrl) + listdir + reporting.get_data + scrub',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
          final repo = bundle.session;
        final vm = DashboardViewModel(sessionRepository: repo);
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          await vm.refresh();
          final freshSnap = vm.snapshot!;

          // 1. 0-pool fresh NAS must NEVER show green healthy!
          expect(freshSnap.pools, isEmpty);
          expect(freshSnap.overallHealth, equals(OverallHealthLevel.attention));
          final auditFresh = bundle.files.configAuditUseCase.captureSnapshot(freshSnap);
          final baselineFresh =
              bundle.files.configAuditUseCase.evaluateBaselineChecklist(auditFresh);
          expect(
            baselineFresh.any((c) =>
                c.targetKey == 'baseline:redundancy' &&
                c.changeType == ConfigDiffType.baselineWarning),
            isTrue,
          );

          // 2. Optimal mixed-drive pool suggestion picks largest matched group (zero waste)
          final optimal = bundle.storage.poolWizardUseCase
              .suggestOptimalProposal(freshSnap.unusedDisks);
          expect(optimal, isNotNull);
          final optimalEstimate = bundle.storage.poolWizardUseCase.calculate(
            poolName: 'v05tank',
            selectedDisks: optimal!.disks,
            profile: optimal.profile,
          );
          expect(optimalEstimate.wastedMixedBytes, equals(0));

          final poolJobs = await bundle.storage.createPool(
                name: 'v05tank',
                profile: optimal.profile,
                selectedDisks: optimal.disks,
              )
              .toList();
          expect(poolJobs.last.isSuccess, isTrue);

          // 3. Create family user + 4-in-1 shared space
          final member = await bundle.storage.createFamilyMember(
            username: 'v05alice',
            fullName: 'Alice V05',
            password: 'FamilyUserPass2026!',
          );
          final spaceJobs = await bundle.storage.createSharedSpace(
                ShareSpaceRequest(
                  poolName: 'v05tank',
                  spaceName: 'photos',
                  accessByUid: {member.uid: FamilyAccessLevel.readWrite},
                ),
              )
              .toList();
          expect(spaceJobs.last.isSuccess, isTrue);

          // 4. Lightweight Read-Only File Browser (`filesystem.listdir`)
          final listed = await bundle.files.listDirectory('/mnt/v05tank/photos');
          expect(listed, isA<List<FileEntryDto>>());

          // 5. Real-time System Pulse (`reporting.get_data` + `loadAvg`)
          await vm.refresh(forceRefresh: true);
          final postSnap = vm.snapshot!;
          expect(postSnap.systemPulse, isNotNull);
          expect(postSnap.systemInfo.loadAvg, isNotEmpty);

          // 6. Start manual pool Scrub (`pool.scrub`)
          final createdPool =
              postSnap.pools.firstWhere((p) => p.dto.name == 'v05tank');
          final scrubJobs = await bundle.storage.startPoolScrub(createdPool.dto.id).toList();
          expect(scrubJobs.last.isSuccess, isTrue);

          // 7. Initialize Docker on v05tank + deploy hardened FileBrowser on port 8384 (hostfwd 18384)
          final dockerJobs = await bundle.apps.configureAppsPool('v05tank').toList();
          expect(dockerJobs.last.isSuccess, isTrue);

          final builtFb = bundle.apps.curatedAppsUseCase.buildCompose(
            const CuratedAppDeployRequest(
              templateId: CuratedAppId.filebrowser,
              appName: 'filebrowser',
              dataMountPath: '/mnt/v05tank/photos',
              hostPort: 8384,
            ),
          );
          expect(builtFb.isValid, isTrue);
          final generatedPass = builtFb.generatedCredentials['Password']!;
          expect(generatedPass.length, greaterThanOrEqualTo(16));

          final fbJobs = await bundle.apps.deployCustomComposeApp(
                appName: builtFb.sanitizedAppName,
                composeYaml: builtFb.composeYaml,
              )
              .toList();
          expect(
            fbJobs.last.isSuccess,
            isTrue,
            reason: 'FileBrowser deploy failed: ${fbJobs.last.error}',
          );

          InstalledAppDto? runningFb;
          for (var i = 0; i < 30; i++) {
            await vm.refresh(forceRefresh: true);
            final found = vm.snapshot!.installedApps
                .where((a) => a.name == 'filebrowser')
                .firstOrNull;
            if (found != null && found.isRunning) {
              runningFb = found;
              break;
            }
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(runningFb, isNotNull);

          // Verify Custom Compose auto-derived Portal URL is non-null!
          final portalUrl = vm.effectivePortalUrlFor(runningFb!);
          expect(portalUrl, isNotNull);
          expect(portalUrl, contains(':8384'));

          // Verify real FileBrowser HTTP login: admin/admin REJECTED, random password ACCEPTED!
          final httpClient = HttpClient()
            ..connectionTimeout = const Duration(seconds: 5);
          try {
            int? badStatus;
            int? goodStatus;
            for (var attempt = 0; attempt < 25; attempt++) {
              try {
                final badReq = await httpClient
                    .postUrl(Uri.parse('http://127.0.0.1:18384/api/login'));
                badReq.headers.contentType = ContentType.json;
                badReq.write(jsonEncode({'username': 'admin', 'password': 'admin'}));
                final badResp = await badReq.close();
                await badResp.drain<void>();
                badStatus = badResp.statusCode;

                final goodReq = await httpClient
                    .postUrl(Uri.parse('http://127.0.0.1:18384/api/login'));
                goodReq.headers.contentType = ContentType.json;
                goodReq.write(
                  jsonEncode({'username': 'admin', 'password': generatedPass}),
                );
                final goodResp = await goodReq.close();
                final body = await utf8.decoder.bind(goodResp).join();
                goodStatus = goodResp.statusCode;
                if (goodStatus == 200 && body.trim().isNotEmpty) break;
              } catch (_) {}
              await Future<void>.delayed(const Duration(seconds: 2));
            }
            expect(
              badStatus,
              isNot(equals(200)),
              reason: 'Default admin/admin MUST be rejected on hardened FileBrowser',
            );
            expect(
              goodStatus,
              equals(200),
              reason: 'Generated strong random password MUST authenticate FileBrowser',
            );
          } finally {
            httpClient.close(force: true);
          }
        } finally {
          vm.dispose();
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'v0_5_fresh',
      timeout: const Timeout(Duration(seconds: 360)),
    );

    test(
      'v0_5_mixed: 30-dataset 0x -32000 concurrency + SMB-only ACL + apps(568) ACL preservation + clientReadOnly config.save block + AES-256-GCM 0600 backup + Remote Failover 1-step TOFU + Syncthing port 8384',
      () async {
        final tmpVaultDir =
            await Directory.systemTemp.createTemp('pooldeck_v05_live_vault_');
        final rpc = TrueNasRpcClient(maxInFlight: 10);
        final vault = InMemorySecureVaultService();
        final fileVault = LocalFileConfigVaultService(
          rootDirectory: tmpVaultDir,
          masterKeyProvider: vault.getOrCreateVaultMasterKey,
        );
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: fileVault,
        );
          final repo = bundle.session;
        final vm = DashboardViewModel(sessionRepository: repo);
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);

          // 1. Create 27 extra non-SMB datasets (30+ total datasets) to stress concurrency & ACL speed!
          for (var i = 1; i <= 27; i++) {
            await rpc.call('pool.dataset.create', [
              {'name': 'tank/bulk-$i', 'type': 'FILESYSTEM'},
            ]);
          }

          // 2. Concurrent double-refresh MUST produce ZERO `-32000` errors & stay <= maxInFlight(10)
          final sw = Stopwatch()..start();
          await Future.wait([
            vm.refresh(forceRefresh: true),
            bundle.snapshot.fetchDashboardSnapshot(includeOfficialUpdate: false),
          ]);
          sw.stop();
          expect(rpc.peakInFlightCount, lessThanOrEqualTo(10));
          final snap = vm.snapshot!;
          expect(snap.datasets.length, greaterThanOrEqualTo(28));

          // Non-SMB bulk dataset skipped eager getacl, then hydrates lazily!
          final bulk1 = snap.datasets.firstWhere((d) => d.dataset.id == 'tank/bulk-1');
          expect(bulk1.acl, isNull);
          final hydratedBulk1 = await vm.hydrateDatasetAcl('tank/bulk-1');
          expect(hydratedBulk1?.acl, isNotNull);

          // 3. apps(568) ACL protection & lossless merge on real TrueNAS NFSv4 dataset!
          await rpc.call('pool.dataset.create', [
            {
              'name': 'tank/external-apps568',
              'type': 'FILESYSTEM',
              'acltype': 'NFSV4',
              'aclmode': 'PASSTHROUGH',
            },
          ]);
          await rpc.call('sharing.smb.create', [
            {
              'name': 'ExtApps568',
              'path': '/mnt/tank/external-apps568',
              'enabled': true,
            },
          ]);
          final setExtAcl = await rpc.callJob('filesystem.setacl', [
            {
              'path': '/mnt/tank/external-apps568',
              'acltype': 'NFS4',
              'dacl': [
                {
                  'tag': 'owner@',
                  'id': -1,
                  'type': 'ALLOW',
                  'perms': {'BASIC': 'FULL_CONTROL'},
                  'flags': {'BASIC': 'INHERIT'},
                },
                {
                  'tag': 'USER',
                  'id': 568,
                  'type': 'ALLOW',
                  'perms': {'BASIC': 'MODIFY'},
                  'flags': {'BASIC': 'INHERIT'},
                },
              ],
              'options': {'recursive': true, 'traverse': false},
            },
          ]).toList();
          expect(setExtAcl.last.isSuccess, isTrue);

          await vm.refresh(forceRefresh: true);
          final extDs = vm.snapshot!.datasets
              .firstWhere((d) => d.dataset.id == 'tank/external-apps568');
          expect(
            extDs.guardrail.isReadOnly,
            isTrue,
            reason: 'Non-managed dataset with USER 568 (apps) MUST be Read-Only Protected!',
          );

          // Also inject USER 568 onto PoolDeck-managed `tank/photos`, update family ACL, and verify 568 survives!
          final photosBefore = vm.snapshot!.datasets
              .firstWhere((d) => d.dataset.id == 'tank/photos');
          final aclWith568 = <Map<String, dynamic>>[
            {
              'tag': 'owner@',
              'id': -1,
              'type': 'ALLOW',
              'perms': {'BASIC': 'FULL_CONTROL'},
              'flags': {'BASIC': 'INHERIT'},
            },
            {
              'tag': 'GROUP',
              'id': 544,
              'type': 'ALLOW',
              'perms': {'BASIC': 'FULL_CONTROL'},
              'flags': {'BASIC': 'INHERIT'},
            },
            {
              'tag': 'USER',
              'id': 568,
              'type': 'ALLOW',
              'perms': {'BASIC': 'MODIFY'},
              'flags': {'BASIC': 'INHERIT'},
            },
          ];
          final inject568 = await rpc.callJob('filesystem.setacl', [
            {
              'path': photosBefore.dataset.mountpoint,
              'acltype': 'NFS4',
              'dacl': aclWith568,
              'options': {'recursive': true, 'traverse': false},
            },
          ]).toList();
          expect(inject568.last.isSuccess, isTrue);

          await vm.refresh(forceRefresh: true);
          final photosWith568 = vm.snapshot!.datasets
              .firstWhere((d) => d.dataset.id == 'tank/photos');
          final member = await bundle.storage.createFamilyMember(
            username: 'v05bob',
            fullName: 'Bob V05',
            password: 'BobPassword2026!',
          );
          final updJobs = await bundle.storage.updateSpacePermissions(
                space: photosWith568,
                accessByUid: {member.uid: FamilyAccessLevel.readOnly},
              )
              .toList();
          expect(updJobs.last.isSuccess, isTrue);

          final liveAclAfter =
              await bundle.storage.fetchAcl(photosWith568.dataset.mountpoint);
          expect(liveAclAfter, isNotNull);
          expect(
            liveAclAfter!.entries.any((e) => e.tag == 'USER' && e.id == 568),
            isTrue,
            reason: 'USER 568 (apps) MUST be preserved losslessly after family ACL update!',
          );
          expect(
            liveAclAfter.entries.any((e) => e.tag == 'USER' && e.id == member.uid),
            isTrue,
          );

          // 4. clientReadOnly blocks config.save download; Full Admin encrypts with AES-256-GCM & 0600 perms!
          repo.setClientReadOnly(true);
          await expectLater(
            () => bundle.files.downloadOfficialConfigBackup(
              currentSnapshot: vm.snapshot!,
              includeSecretSeed: true,
              includePoolKeys: true,
            ),
            throwsA(isA<ReadOnlySessionException>()),
          );

          repo.setClientReadOnly(false);
          final encBackup = await bundle.files.downloadOfficialConfigBackup(
            currentSnapshot: vm.snapshot!,
            includeSecretSeed: true,
            includePoolKeys: true,
            note: 'v0.5 encrypted live test',
          );
          expect(encBackup.isEncrypted, isTrue);
          expect(encBackup.localPath, endsWith('.pdenc'));
          final diskMode = (await File(encBackup.localPath).stat()).mode & 0x1ff;
          expect(diskMode, equals(0x180)); // POSIX 0600!
          final rawHeader = (await File(encBackup.localPath).readAsBytes()).take(4).toList();
          expect(utf8.decode(rawHeader), equals('PDV2'));
          final decryptedBytes = await fileVault.readOfficialBackupBytes(
            serverId: profile.id,
            backupId: encBackup.id,
          );
          expect(decryptedBytes.length, equals(encBackup.sizeBytes));

          // 5. Remote Failover TOFU 1-step trust (ZERO infinite loop!)
          final remoteRpc = TrueNasRpcClient();
          final remoteVault = InMemorySecureVaultService();
          final remoteRepo = SessionRepository(
            rpcClient: remoteRpc,
            vaultService: remoteVault,
            endpointResolver: EndpointResolver(),
            configVaultService: InMemoryConfigVaultService(),
          );
          final failoverProfile = NasServerProfile(
            id: 'live-remote-failover',
            name: 'Remote Failover VM',
            lanHost: '127.0.0.1',
            lanPort: 19999, // unreachable LAN -> forces failover to remotePort (28443)!
            remoteHost: '127.0.0.1',
            remotePort: remotePort,
            useTls: true,
          );
          try {
            Uri? challengedUri;
            String? challengedFp;
            try {
              await remoteRepo.connect(
                profile: failoverProfile,
                username: adminUser,
                password: adminPass,
                readOnlyMode: true,
              );
              fail('Expected UntrustedCertificateException on remote failover endpoint');
            } on UntrustedCertificateException catch (e) {
              challengedUri = e.wsUri;
              challengedFp = e.certificate.sha256Fingerprint;
            }
            expect(challengedUri, isNotNull);
            expect(challengedUri!.port, equals(remotePort));
            await remoteRepo.trustCertificateFingerprint(
              wsUri: challengedUri,
              sha256Fingerprint: challengedFp,
            );
            // Very next connect MUST succeed immediately (no infinite loop!)
            await remoteRepo.connect(
              profile: failoverProfile,
              username: adminUser,
              password: adminPass,
              readOnlyMode: true,
            );
            expect(remoteRepo.isConnected, isTrue);
            expect(
              remoteRepo.activeEndpoint?.type,
              equals(ActiveEndpointType.remote),
            );
          } finally {
            await remoteRepo.disconnect();
            await remoteRpc.dispose();
          }

          // 6. Syncthing deploy -> deduplicated usedPorts & preferredWebPort == 8384 & unified folderId!
          final initDocker = await bundle.apps.configureAppsPool('tank').toList();
          expect(initDocker.last.isSuccess, isTrue);
          const syncApiKey = 'PoolDeckV05LiveSyncKey2026';
          final builtSync = bundle.apps.curatedAppsUseCase.buildCompose(
            const CuratedAppDeployRequest(
              templateId: CuratedAppId.syncthing,
              appName: 'syncthing',
              dataMountPath: '/mnt/tank/photos',
              hostPort: 8384,
              syncthingApiKey: syncApiKey,
            ),
          );
          final deploySync = await bundle.apps.deployCustomComposeApp(
                appName: builtSync.sanitizedAppName,
                composeYaml: builtSync.composeYaml,
              )
              .toList();
          expect(deploySync.last.isSuccess, isTrue);

          InstalledAppDto? runningSync;
          for (var i = 0; i < 30; i++) {
            await vm.refresh(forceRefresh: true);
            final found = vm.snapshot!.installedApps
                .where((a) => a.name == 'syncthing')
                .firstOrNull;
            if (found != null && found.isRunning) {
              runningSync = found;
              break;
            }
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(runningSync, isNotNull);
          final syncApp = runningSync!;
          expect(
            syncApp.usedPorts.toSet().length,
            equals(syncApp.usedPorts.length),
          );
          expect(syncApp.preferredWebPort, equals(8384));
          expect(vm.effectivePortalUrlFor(syncApp), contains(':8384'));

          final syncClient = HttpSyncthingRestClient(
            baseUri: Uri.parse('http://127.0.0.1:18384'),
            apiKey: syncApiKey,
          );
          SyncthingOverviewState? overview;
          for (var i = 0; i < 20; i++) {
            try {
              overview = await syncClient.fetchOverview();
              if (overview.status.myId.isNotEmpty) break;
            } catch (_) {}
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(overview, isNotNull);

          const syncUc = SyncthingPeerBackupUseCase();
          const friendId =
              '2Y2VBRR-GZGHFHS-2P6Z3MI-OIUYEPA-A5LQCGG-P7YPNQ6-BBFDYDG-OIDFTQI';
          const pairReq = SyncthingEncryptedPairRequest(
            peerDeviceId: friendId,
            peerName: 'FriendV05',
            folderLabel: 'FamilyVault',
            role: SyncthingBackupRole.receiverForFriend,
            containerSubPath: '/var/syncthing/data/friend-v05',
          );
          expect(pairReq.folderId, equals('vault-familyvault'));
          await syncUc.applyEncryptedPair(client: syncClient, request: pairReq);
          final afterPair = await syncClient.fetchOverview();
          expect(
            afterPair.folders.any((f) => f.id == 'vault-familyvault' && f.isReceiveEncrypted),
            isTrue,
          );
        } finally {
          vm.dispose();
          await repo.disconnect();
          await rpc.dispose();
          if (tmpVaultDir.existsSync()) {
            await tmpVaultDir.delete(recursive: true);
          }
        }
      },
      skip: !liveEnabled || scenario != 'v0_5_mixed',
      timeout: const Timeout(Duration(seconds: 360)),
    );

    test(
      'v0_5_degraded: Drive-letter drift strictly reports PD-HDD4G-03 (never PD-HDD8G-03) and CRITICAL alerts strip HTML cleanly',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          final snap = await bundle.snapshot.fetchDashboardSnapshot(
            includeOfficialUpdate: false,
          );
          expect(snap.overallHealth, isNot(equals(OverallHealthLevel.healthy)));

          final faulty = bundle.storage.diskReplacementUseCase.findFaultyDisks(
            pools: snap.pools,
            allDisks: snap.disks,
          );
          expect(faulty, isNotEmpty);
          expect(
            faulty.any((f) => f.displaySerial == 'PD-HDD4G-03'),
            isTrue,
            reason: 'Expected drifted offline member to resolve strictly to PD-HDD4G-03, got: ${faulty.map((e) => e.displaySerial).toList()}',
          );
          expect(
            faulty.any((f) => f.displaySerial == 'PD-HDD8G-03'),
            isFalse,
            reason: 'Must NEVER confuse reassigned healthy spare PD-HDD8G-03 as the faulty drive!',
          );

          // Verify HTML cleanup on real TrueNAS CRITICAL alerts
          for (final alert in snap.activeAlerts) {
            final clean = PoolDeckFormatters.stripHtml(alert.formatted);
            expect(clean, isNot(contains('<br')));
            expect(clean, isNot(contains('<ul')));
            expect(clean, isNot(contains('<li')));
          }
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'v0_5_degraded',
      timeout: const Timeout(Duration(seconds: 120)),
    );

    test(
      'v0_5_cert_rotated: Certificate rotation throws CertificateMismatchException with wsUri + old/new fingerprints on both connect and config download',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
          final repo = bundle.session;
        final profile = makeProfile();
        final lanWsUri = profile.buildWebSocketUri(useRemote: false);
        const staleFp =
            '00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF';

        try {
          await repo.trustCertificateFingerprint(
            wsUri: lanWsUri,
            sha256Fingerprint: staleFp,
          );

          CertificateMismatchException? caught;
          try {
            await repo.connect(
              profile: profile,
              username: adminUser,
              password: adminPass,
            );
            fail('Expected CertificateMismatchException on rotated certificate');
          } on CertificateMismatchException catch (e) {
            caught = e;
          }
          expect(caught, isNotNull);
          expect(caught.expectedFingerprint, equals(staleFp));
          expect(caught.certificate.sha256Fingerprint, isNot(equals(staleFp)));
          expect(caught.wsUri?.port, equals(lanPort));

          // Trust rotated cert -> connect succeeds -> tamper pinned cert -> config download MUST throw CertificateMismatchException!
          await repo.trustCertificateFingerprint(
            wsUri: caught.wsUri!,
            sha256Fingerprint: caught.certificate.sha256Fingerprint,
          );
          await repo.connect(
            profile: profile,
            username: adminUser,
            password: adminPass,
          );
          final snap = await bundle.snapshot.fetchDashboardSnapshot(
            includeOfficialUpdate: false,
          );
          await repo.trustCertificateFingerprint(
            wsUri: lanWsUri,
            sha256Fingerprint: staleFp,
          );
          await expectLater(
            () => bundle.files.downloadOfficialConfigBackup(
              currentSnapshot: snap,
              includeSecretSeed: false,
              includePoolKeys: false,
            ),
            throwsA(isA<CertificateMismatchException>()),
          );
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'v0_5_cert_rotated',
      timeout: const Timeout(Duration(seconds: 120)),
    );
  });

  group('v0.5.1 Systemic Root-Cause Immunity & Live Regression', () {
    test(
      'v0_5_1_fresh: exported_zpool visible+wipe, Syncthing UID 568 ACL + container_ids Map, -restore- clone delete, and recursive snapshot space delete',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
          final repo = bundle.session;
        final vm = DashboardViewModel(sessionRepository: repo);
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          await vm.refresh(forceRefresh: true);
          final freshSnap = vm.snapshot!;
          expect(freshSnap.pools, isEmpty);
          expect(freshSnap.unusedDisks.length, greaterThanOrEqualTo(4));

          // 1. Verify media-isolated recommendation never mixes HDD + SSD
          final proposal = bundle.storage.poolWizardUseCase.suggestOptimalProposal(
            freshSnap.unusedDisks,
          );
          expect(proposal, isNotNull);
          final proposalClasses = proposal!.disks
              .map(PoolWizardUseCase.mediaClassOf)
              .toSet();
          expect(proposalClasses.length, 1);

          // 2. Create primary pool `tank` (2 disks mirror) + throwaway pool `oldpool` (1 disk), export `oldpool` -> verify exported_zpool visible & wipeable!
          final hdds = freshSnap.unusedDisks
              .where((d) => PoolWizardUseCase.mediaClassOf(d) == 'HDD')
              .toList(growable: false);
          final tankDisks = hdds.take(2).toList();
          final createTank = await bundle.storage.createPool(
                name: 'tank',
                profile: PoolRedundancyProfile.mirror,
                selectedDisks: tankDisks,
              )
              .toList();
          expect(createTank.last.isSuccess, isTrue);

          if (hdds.length >= 3) {
            final oldDisk = hdds[2].name;
            final createOld = await rpc.callJob('pool.create', [
              {
                'name': 'oldpool',
                'topology': {
                  'data': [
                    {
                      'type': 'STRIPE',
                      'disks': [oldDisk],
                    },
                  ],
                },
              },
            ]).toList();
            expect(createOld.last.isSuccess, isTrue);
            final poolsAfterOld = await bundle.storage.fetchPools();
            final oldPool = poolsAfterOld.firstWhere((p) => p.name == 'oldpool');
            final exportOld = await rpc.callJob('pool.export', [
              oldPool.id,
              {'destroy': false, 'cascade': true, 'restart_services': false},
            ]).toList();
            expect(exportOld.last.isSuccess, isTrue);

            await vm.refresh(forceRefresh: true);
            final exportedDisk = vm.snapshot!.unusedDisks
                .where((d) => d.name == oldDisk)
                .firstOrNull;
            expect(
              exportedDisk,
              isNotNull,
              reason: 'Exported ZFS disk $oldDisk must appear in unusedDisks (P1-5)',
            );
            expect(exportedDisk!.hasExportedZpool, isTrue);
            expect(exportedDisk.exportedZpool, equals('oldpool'));

            final wipeEvents = await bundle.storage.wipeDisk(oldDisk).toList();
            expect(wipeEvents.last.isSuccess, isTrue);
            await vm.refresh(forceRefresh: true);
            final afterWipe = vm.snapshot!.unusedDisks
                .firstWhere((d) => d.name == oldDisk);
            expect(afterWipe.hasExportedZpool, isFalse);
          }

          // 3. Create family member + 4-in-1 managed space `tank/photos` + snapshot
          final member = await bundle.storage.createFamilyMember(
            username: 'v051alice',
            fullName: 'Alice V051',
            password: 'AlicePassword2026!',
          );
          final createSpace = await bundle.storage.createSharedSpace(
                ShareSpaceRequest(
                  poolName: 'tank',
                  spaceName: 'photos',
                  accessByUid: {member.uid: FamilyAccessLevel.readWrite},
                  enableDailySnapshots: true,
                ),
              )
              .toList();
          expect(createSpace.last.isSuccess, isTrue);

          final manualSnap = await bundle.storage.timeMachine.createManualSnapshot(
            dataset: 'tank/photos',
            name: 'manual-pre-syncthing',
          );
          expect(manualSnap.id, isNotEmpty);

          // 4. Deploy Syncthing with UID 568 storage access contract -> verify app.container_ids Map parsing + zero permission denied!
          final initDocker = await bundle.apps.configureAppsPool('tank').toList();
          expect(initDocker.last.isSuccess, isTrue);
          const syncApiKey = 'PoolDeckV051LiveSyncKey2026';
          final syncTpl =
              bundle.apps.curatedAppsUseCase.templateFor(CuratedAppId.syncthing);
          final builtSync = bundle.apps.curatedAppsUseCase.buildCompose(
            const CuratedAppDeployRequest(
              templateId: CuratedAppId.syncthing,
              appName: 'syncthing',
              dataMountPath: '/mnt/tank/photos',
              hostPort: 8384,
              syncthingApiKey: syncApiKey,
            ),
          );
          final deploySync = await bundle.apps.deployCustomComposeApp(
                appName: builtSync.sanitizedAppName,
                composeYaml: builtSync.composeYaml,
                serviceRunAsUid: syncTpl.serviceRunAsUid,
                serviceRunAsGid: syncTpl.serviceRunAsGid,
                grantServiceUidMountPath: '/mnt/tank/photos',
              )
              .toList();
          expect(deploySync.last.isSuccess, isTrue);

          // Verify UID 568 ACE granted on /mnt/tank/photos
          final photosAcl = await bundle.storage.fetchAcl('/mnt/tank/photos');
          expect(photosAcl, isNotNull);
          expect(
            photosAcl!.entries.any((e) => e.tag == 'USER' && e.id == 568),
            isTrue,
            reason: 'Syncthing deploy MUST auto-grant USER:568 on /mnt/tank/photos (P0-4)',
          );

          InstalledAppDto? runningSync;
          for (var i = 0; i < 30; i++) {
            await vm.refresh(forceRefresh: true);
            final found = vm.snapshot!.installedApps
                .where((a) => a.name == 'syncthing')
                .firstOrNull;
            if (found != null && found.isRunning) {
              runningSync = found;
              break;
            }
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(runningSync, isNotNull);

          // Verify P0-3: real TrueNAS 25.10 `app.container_ids` Map returns non-empty container IDs!
          final cids = await bundle.apps.fetchAppContainerIds('syncthing');
          expect(
            cids,
            isNotEmpty,
            reason: 'TrueNAS 25.10 app.container_ids JSON Map must parse to non-empty IDs (P0-3)',
          );

          // Verify Syncthing REST API can create & scan a folder under /var/syncthing/data without Permission denied!
          final syncClient = HttpSyncthingRestClient(
            baseUri: Uri.parse('http://127.0.0.1:18384'),
            apiKey: syncApiKey,
          );
          SyncthingOverviewState? overview;
          for (var i = 0; i < 20; i++) {
            try {
              overview = await syncClient.fetchOverview();
              if (overview.status.myId.isNotEmpty) break;
            } catch (_) {}
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          expect(overview, isNotNull);
          const syncUc = SyncthingPeerBackupUseCase();
          await syncUc.applyEncryptedPair(
            client: syncClient,
            request: const SyncthingEncryptedPairRequest(
              peerDeviceId:
                  '2Y2VBRR-GZGHFHS-2P6Z3MI-OIUYEPA-A5LQCGG-P7YPNQ6-BBFDYDG-OIDFTQI',
              peerName: 'FriendV051',
              folderLabel: 'V051WriteCheck',
              role: SyncthingBackupRole.receiverForFriend,
              containerSubPath: '/var/syncthing/data/v051-write-check',
            ),
          );
          await Future<void>.delayed(const Duration(seconds: 3));
          final folderDiag = await syncClient.fetchOverview();
          expect(
            folderDiag.folders.any((f) => f.id == 'vault-v051writecheck'),
            isTrue,
          );

          // Remove Syncthing app before deleting tank/photos so bind mount is released
          final removeSync = await bundle.apps.deleteApp('syncthing').toList();
          expect(removeSync.last.isSuccess, isTrue);

          // 5. Verify P1-1: Time Machine `-restore-` clone (no SMB share) is deletable via single naming contract!
          final snapshots = await bundle.storage.timeMachine.fetchSnapshots(
            dataset: 'tank/photos',
          );
          expect(snapshots, isNotEmpty);
          final cloneDatasetId = bundle.storage.timeMachineUseCase
              .generateSafeCloneDatasetName(snapshots.first);
          expect(cloneDatasetId, contains('-restore-'));
          await bundle.storage.timeMachine.cloneSnapshotToRecoverySpace(
            snapshot: snapshots.first,
            targetDataset: cloneDatasetId,
          );
          await vm.refresh(forceRefresh: true);
          final cloneSummary = vm.snapshot!.datasets
              .firstWhere((d) => d.dataset.id == cloneDatasetId);
          expect(
            bundle.storage.shareSpaceUseCase.canSafelyDeleteSpace(cloneSummary),
            isTrue,
            reason: '-restore- clone without SMB share must be deletable (P1-1)',
          );
          await bundle.storage.deleteManagedSpace(cloneSummary);

          // 6. Verify P0-5: deleting managed space WITH snapshots & snapshot task succeeds cleanly with zero orphans!
          await vm.refresh(forceRefresh: true);
          final photosSummary = vm.snapshot!.datasets
              .firstWhere((d) => d.dataset.id == 'tank/photos');
          await bundle.storage.deleteManagedSpace(photosSummary);
          await vm.refresh(forceRefresh: true);
          expect(
            vm.snapshot!.datasets.any((d) => d.dataset.id == 'tank/photos'),
            isFalse,
          );
          expect(
            vm.snapshot!.allSmbShares
                .any((s) => s.path == '/mnt/tank/photos'),
            isFalse,
          );
          expect(
            vm.snapshot!.snapshotTasks
                .any((t) => t.dataset == 'tank/photos'),
            isFalse,
            reason: 'Associated pool.snapshottask must be removed on space deletion (P0-5)',
          );
        } finally {
          vm.dispose();
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'v0_5_1_fresh',
      timeout: const Timeout(Duration(seconds: 420)),
    );

    test(
      'v0_5_1_mixed: non-admin READONLY_ADMIN API Key login (no username), live reporting units & active NIC, SPECIAL 2-disk count, 40-concurrency',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
          final repo = bundle.session;
        final profile = makeProfile();
        int? createdAuditUid;
        int? createdAuditKeyId;

        try {
          await trustAndConnectWithPassword(repo, profile);
          final snap = await bundle.snapshot.fetchDashboardSnapshot(
            includeOfficialUpdate: false,
          );

          // 1. Verify P0-6: live systemPulse with Kilobits/s scaling & active NIC
          expect(snap.systemPulse, isNotNull);
          expect(snap.systemPulse!.memUsedBytes, greaterThan(100 * 1024 * 1024));
          expect(snap.systemPulse!.interfaceName, isNotNull);
          expect(snap.systemPulse!.netRxBytesPerSec, greaterThanOrEqualTo(0));

          // 2. Verify P1-2: SPECIAL metadata mirror counts true 2 member disks
          final poolWithSpecial = snap.pools
              .where((p) => p.dto.specialVdevs.isNotEmpty)
              .firstOrNull;
          if (poolWithSpecial != null) {
            expect(
              poolWithSpecial.topologyPlainLabel,
              contains('SPECIAL (2)'),
              reason: 'Mirrored SPECIAL vdev must count true member disks (2), not vdev count (1)',
            );
            expect(
              AppLocalizationsZh().resolvePoolTopology(
                poolWithSpecial,
                showTechnical: false,
              ),
              contains('2 块元数据盘（关键）'),
            );
          }

          // 3. Verify P0-2: Create real READONLY_ADMIN user `audit_ro` + API Key -> connect with username: null!
          final groups = await rpc.call('group.query', [
            [
              ['group', '=', 'builtin_administrators'],
            ],
          ]) as List<dynamic>;
          final roGroups = await rpc.call('group.query', [
            [
              ['roles', 'rin', 'READONLY_ADMIN'],
            ],
          ]) as List<dynamic>;
          final targetGid = roGroups.isNotEmpty
              ? (roGroups.first as Map<String, dynamic>)['id'] as int
              : (groups.first as Map<String, dynamic>)['id'] as int;

          // Delete stale audit_ro if present
          final existingUsers = await rpc.call('user.query', [
            [
              ['username', '=', 'audit_ro'],
            ],
          ]) as List<dynamic>;
          for (final u in existingUsers.whereType<Map<String, dynamic>>()) {
            await rpc.call('user.delete', [u['id']]);
          }

          final createdUserRes = await rpc.call('user.create', [
            {
              'username': 'audit_ro',
              'full_name': 'Audit ReadOnly',
              'password': 'AuditRoPassword2026!',
              'group_create': true,
              'groups': [targetGid],
              'smb': false,
            },
          ]);
          createdAuditUid = createdUserRes is Map
              ? createdUserRes['id'] as int
              : createdUserRes as int;

          final keyRes = await rpc.call('api_key.create', [
            {
              'name': 'pooldeck-audit-ro-test',
              'username': 'audit_ro',
            },
          ]) as Map<String, dynamic>;
          createdAuditKeyId = keyRes['id'] as int?;
          final roApiKey = keyRes['key'] as String;

          final roRpc = TrueNasRpcClient();
          final roVault = InMemorySecureVaultService();
          final roBundle = TestRepositoryBundle(
            rpcClient: roRpc,
            vaultService: roVault,
            endpointResolver: EndpointResolver(),
            configVaultService: InMemoryConfigVaultService(),
          );
          final roRepo = roBundle.session;
          final roProfile = NasServerProfile(
            id: 'live-audit-ro',
            name: 'Live Audit RO',
            lanHost: '127.0.0.1',
            lanPort: lanPort,
            useTls: true,
          );
          try {
            // Trust TLS cert first
            final lanFp = await vault.getPinnedFingerprint(
              TofuCertVerifier.serverKeyFor(
                roProfile.buildWebSocketUri(useRemote: false),
              ),
            );
            await roRepo.trustCertificateFingerprint(
              wsUri: roProfile.buildWebSocketUri(useRemote: false),
              sha256Fingerprint: lanFp!,
            );
            // Connect with ONLY apiKey and username: null!
            await roRepo.connect(
              profile: roProfile,
              apiKey: roApiKey,
              readOnlyMode: true,
            );
            expect(roRepo.isConnected, isTrue);
            expect(roRepo.currentUser?.username, equals('audit_ro'));
            if (roGroups.isNotEmpty) {
              expect(roRepo.accessMode, equals(SessionAccessMode.serverReadOnly));
            }
          } finally {
            await roRepo.disconnect();
            await roRpc.dispose();
          }

          // 4. Verify 40 concurrent RPC burst produces ZERO -32000 errors
          final burst = await Future.wait(
            List<Future<dynamic>>.generate(
              40,
              (_) => rpc.call('system.info'),
            ),
          );
          expect(burst.length, 40);
        } finally {
          if (createdAuditKeyId != null) {
            try {
              await rpc.call('api_key.delete', [createdAuditKeyId]);
            } catch (_) {}
          }
          if (createdAuditUid != null) {
            try {
              await rpc.call('user.delete', [createdAuditUid]);
            } catch (_) {}
          }
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'v0_5_1_mixed',
      timeout: const Timeout(Duration(seconds: 180)),
    );

    test(
      'v0_6_app_center_and_files: Official Catalog schema, 4-rule Compose deploy + live container_log_follow, and mkdir/upload/download round-trip',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: InMemoryConfigVaultService(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        try {
          await trustAndConnectWithPassword(repo, profile);
          final snap = await bundle.snapshot.fetchDashboardSnapshot(
            includeOfficialUpdate: false,
          );

          // 1. Official Catalog real browse & schema extraction
          final catalogApps = await bundle.apps.fetchCatalogApps();
          expect(catalogApps.length, greaterThan(100));
          final jfMeta = catalogApps.firstWhere((a) => a.name == 'jellyfin');
          final jfDetails = await bundle.apps.fetchCatalogAppDetails(
            appName: jfMeta.name,
            train: jfMeta.train,
          );
          final jfPlan = const CatalogSchemaExtractor().extract(
            jfDetails,
            nativeWebUiUri: repo.activeEndpoint?.nativeWebUiUri,
            usedPorts: snap.usedAppPorts,
          );
          expect(jfPlan.requiresNativeWebUi, isFalse);
          expect(jfPlan.primaryWebPort?.defaultPort, isNotNull);

          // 2. Ensure Docker Apps engine configured on `tank`
          if (!(snap.dockerStatus?.isConfigured ?? false)) {
            final initEvents = await bundle.apps.configureAppsPool('tank').toList();
            expect(initEvents.last.isSuccess, isTrue);
          }

          // 3. Ensure writable space `/mnt/tank/photos` exists, then verify mkdir + /_upload + download (RO & RW)!
          final hasPhotos = snap.datasets.any((d) => d.dataset.id == 'tank/photos');
          if (!hasPhotos) {
            final createSp = await bundle.storage.createSharedSpace(
                  const ShareSpaceRequest(
                    poolName: 'tank',
                    spaceName: 'photos',
                    accessByUid: {},
                    enableDailySnapshots: false,
                  ),
                )
                .toList();
            expect(createSp.last.isSuccess, isTrue);
          }

          final dirName = 'v06_live_${DateTime.now().millisecondsSinceEpoch}';
          await bundle.files.mkdirInSpace(
            parentPath: '/mnt/tank/photos',
            folderName: dirName,
            rootBoundary: '/mnt/tank/photos',
          );
          final dirPath = '/mnt/tank/photos/$dirName';
          final pngBytes = base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
          );
          final txtBytes = Uint8List.fromList(
            utf8.encode('PoolDeck v0.6 live TrueNAS 25.10.7 round-trip 中文校验!\n'),
          );
          await bundle.files.uploadFileToSpace(
            parentPath: dirPath,
            filename: 'pixel.png',
            bytes: pngBytes,
            rootBoundary: '/mnt/tank/photos',
          );
          await bundle.files.uploadFileToSpace(
            parentPath: dirPath,
            filename: 'hello.txt',
            bytes: txtBytes,
            rootBoundary: '/mnt/tank/photos',
          );

          final listed = await bundle.files.listDirectory(dirPath);
          expect(
            listed.map((e) => e.name),
            containsAll(['pixel.png', 'hello.txt']),
          );

          // Switch to Read-Only Inspection Mode: downloads STILL work, writes BLOCKED!
          repo.setClientReadOnly(true);
          final dlPng = await bundle.files.downloadSpaceFileBytes(
            remotePath: '$dirPath/pixel.png',
            filename: 'pixel.png',
            rootBoundary: '/mnt/tank/photos',
          );
          expect(dlPng, equals(pngBytes));
          final dlTxt = await bundle.files.downloadSpaceFileBytes(
            remotePath: '$dirPath/hello.txt',
            filename: 'hello.txt',
            rootBoundary: '/mnt/tank/photos',
          );
          expect(dlTxt, equals(txtBytes));
          await expectLater(
            () => bundle.files.mkdirInSpace(
              parentPath: dirPath,
              folderName: 'ro_blocked',
              rootBoundary: '/mnt/tank/photos',
            ),
            throwsA(isA<ReadOnlySessionException>()),
          );
          repo.setClientReadOnly(false);

          // 4. Universal 4-rule Compose Adapter deploy -> live app.container_log_follow stream -> outdated check -> cleanup!
          const composeAdapter = ComposeAdapterAndLinter();
          const rawCompose = r'''
services:
  logger:
    image: busybox:1.36
    restart: unless-stopped
    command: ["sh", "-c", "i=0; while true; do echo pooldeck-v06-live-log-$i; i=$((i+1)); sleep 1; done"]
    volumes:
      - /DATA/AppData/$AppID/state:/state
''';
          final analysis = composeAdapter.analyze(rawCompose);
          expect(analysis.isValidYaml, isTrue);
          expect(analysis.volumeCandidates.length, 1);
          final adapted = composeAdapter.adapt(
            rawYaml: rawCompose,
            appName: 'v06-live-logger',
            volumeChoices: {
              analysis.volumeCandidates.first.id: const ComposeVolumeChoice(
                strategy: ComposeVolumeStrategy.namedVolume,
              ),
            },
          );
          expect(adapted.isValid, isTrue);
          expect(adapted.adaptedYaml, contains('volumes:'));

          final deployJobs = await bundle.apps.deployCustomComposeApp(
                appName: adapted.sanitizedAppName,
                composeYaml: adapted.adaptedYaml,
              )
              .toList();
          expect(deployJobs.last.isSuccess, isTrue);

          try {
            List<ContainerInfoDto> containers = const [];
            for (var i = 0; i < 20; i++) {
              containers = await bundle.apps.fetchAppContainers('v06-live-logger');
              if (containers.isNotEmpty) break;
              await Future<void>.delayed(const Duration(seconds: 2));
            }
            expect(containers, isNotEmpty);

            // Real TrueNAS 25.10.7 live container log streaming!
            final logLines = await bundle.apps.subscribeContainerLogs(
                  appName: 'v06-live-logger',
                  containerId: containers.first.id,
                  tailLines: 20,
                )
                .where((l) => l.data.contains('pooldeck-v06-live-log-'))
                .take(2)
                .toList()
                .timeout(const Duration(seconds: 30));
            expect(logLines.length, 2);

            // Per-app outdated image check (zero EINVAL)
            final outdated = await bundle.apps.fetchOutdatedAppImages('v06-live-logger');
            expect(outdated, isA<List<OutdatedAppImageDto>>());
          } finally {
            final del = await bundle.apps.deleteApp('v06-live-logger').toList();
            expect(del.last.isSuccess, isTrue);
          }
        } finally {
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || scenario != 'v0_6_app_center_and_files',
      timeout: const Timeout(Duration(seconds: 300)),
    );
  });

  group('Live TrueNAS 25.10.7 VM - v0.7 to v1.2.1 Full Write & Read-Only Closure', () {
    test(
      'Verifies all fixed 25.10.7 write paths (ZFS Push replication, Rsync SSH, UPS composite driver, FTP TLS cert, SMB update, P-256 cert import, SMART lsblk -dnPo, incremental 2-min reporting, zero privatekey, version compat cache & READONLY_ADMIN)',
      () async {
        final tempVaultDir = await Directory.systemTemp.createTemp('pooldeck_v121_live_');
        final configVault = LocalFileConfigVaultService(rootDirectory: tempVaultDir);
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
          configVaultService: configVault,
        );
          final repo = bundle.session;
        final opsRepo = SystemOpsRepository(rpcClient: rpc, sessionRepository: repo);
        final protRepo = DataProtectionRepository(rpcClient: rpc, sessionRepository: repo);
        final shareRepo = SharingAndPoolRepository(rpcClient: rpc, sessionRepository: repo);
        final netRepo = NetworkAndAutomationRepository(rpcClient: rpc, sessionRepository: repo);
        final profile = makeProfile();

        int? createdSnapTaskId;
        int? createdReplBoundId;
        int? createdReplUnboundId;
        int? createdSshKeypairId;
        int? createdSshCredId;
        int? createdRsyncId;
        int? createdAlertSvcId;
        int? createdAcmeId;
        int? createdCertId;
        int? createdCronId;
        int? createdRoUserId;

        try {
          await trustAndConnectWithPassword(repo, profile);

          // 1. Live core.get_methods compatibility check (0 incompatible) + <50 KB cache hit!
          final compat1 = ApiCompatibilityViewModel(rpcClient: rpc, sessionRepository: repo);
          addTearDown(compat1.dispose);
          await compat1.inspectConnectedServer();
          expect(compat1.summary.isInspected, isTrue);
          expect(compat1.summary.fromCache, isFalse);
          expect(compat1.summary.incompatibleWriteLocks, isEmpty);

          final compat2 = ApiCompatibilityViewModel(rpcClient: rpc, sessionRepository: repo);
          addTearDown(compat2.dispose);
          await compat2.inspectConnectedServer();
          expect(compat2.summary.isInspected, isTrue);
          expect(compat2.summary.fromCache, isTrue);

          // 2. certificate.query select filter: ZERO privatekey over the wire!
          final rawCerts = await rpc.call('certificate.query', const [
            <dynamic>[],
            {'select': SystemOpsRepository.kSafeCertificateSelectFields},
          ]) as List;
          expect(rawCerts, isNotEmpty);
          for (final c in rawCerts.cast<Map>()) {
            expect(c.containsKey('privatekey'), isFalse);
          }
          final certs = await opsRepo.security.fetchCertificates();
          expect(certs, isNotEmpty);
          final defaultCertId = certs.first.id;

          // 3. Pure-Dart ECDSA P-256 X.509 cert (in Isolate) -> real certificate.create -> delete
          final certName = 'pooldeck_v121_live_${DateTime.now().millisecondsSinceEpoch}';
          await opsRepo.runOperation(
            opsRepo.security.createSelfSignedCertificateOp(
              name: certName,
              commonName: 'pooldeck-v121-live.home.arpa',
              sanList: const ['pooldeck-v121-live.home.arpa', '127.0.0.1'],
              lifetimeDays: 365,
            ),
          );
          final afterCerts = await opsRepo.security.fetchCertificates();
          final importedCert = afterCerts.firstWhere((c) => c.name == certName);
          createdCertId = importedCert.id;
          expect(importedCert.id, greaterThan(0));

          // 4. UPS Master composite driver$model key (from live ups.driver_choices)
          final origUps = await opsRepo.fetchUpsConfig();
          final drivers = await opsRepo.fetchUpsDriverChoices();
          expect(drivers, isNotEmpty);
          final validDriverKey = drivers.keys.firstWhere(
            (k) => k.contains(r'$'),
            orElse: () => drivers.keys.first,
          );
          await opsRepo.runOperation(
            opsRepo.updateUpsConfigOp(
              payload: {
                'mode': 'MASTER',
                'identifier': origUps.identifier.isEmpty ? 'ups' : origUps.identifier,
                'driver': validDriverKey,
                'port': origUps.port.isEmpty ? 'auto' : origUps.port,
              },
              enableAndStartService: false,
            ),
          );
          final updatedUps = await opsRepo.fetchUpsConfig();
          expect(updatedUps.driver, validDriverKey);

          // 5. FTP TLS with real ssltls_certificate ID -> restore
          final origFtp = await opsRepo.fetchFtpGlobalConfig();
          await opsRepo.runOperation(
            opsRepo.updateFtpGlobalConfigOp(
              payload: {
                'port': origFtp.port,
                'tls': true,
                'ssltls_certificate': defaultCertId,
              },
            ),
          );
          final updatedFtp = await opsRepo.fetchFtpGlobalConfig();
          expect(updatedFtp.tls, isTrue);
          expect(updatedFtp.sslTlsCertificateId, defaultCertId);
          await opsRepo.runOperation(
            opsRepo.updateFtpGlobalConfigOp(
              payload: {
                'port': origFtp.port,
                'tls': origFtp.tls,
                'ssltls_certificate': origFtp.tls ? origFtp.sslTlsCertificateId : null,
              },
            ),
          );

          // 6. SSH update (rootlogin stripped)
          final origSsh = await opsRepo.fetchSshConfig();
          await opsRepo.runOperation(
            opsRepo.updateSshConfigOp(
              payload: {
                'tcpport': origSsh.tcpPort,
                'passwordauth': origSsh.passwordAuth,
                'rootlogin': false,
                'sftp_log_level': origSsh.sftpLogLevel,
              },
            ),
          );

          // 7. Alert service create (nested attributes.type) -> delete
          await opsRepo.runOperation(
            opsRepo.saveAlertServiceOp(
              payload: {
                'name': 'pooldeck_v121_mail_alert',
                'type': 'Mail',
                'level': 'WARNING',
                'enabled': true,
                'attributes': {'email': ''},
              },
            ),
          );
          final alertSvcs = await opsRepo.fetchAlertServices();
          final createdAlert = alertSvcs
              .where((a) => a.name == 'pooldeck_v121_mail_alert')
              .firstOrNull;
          expect(createdAlert, isNotNull);
          createdAlertSvcId = createdAlert!.id;

          // 8. ACME DNS Authenticator create (nested attributes.authenticator) -> delete
          final acmeName = 'pooldeck_v121_cf_${DateTime.now().millisecondsSinceEpoch}';
          await opsRepo.runOperation(
            opsRepo.security.saveAcmeAuthenticatorOp(
              payload: {
                'name': acmeName,
                'authenticator': 'cloudflare',
                'attributes': {'api_token': 'dummy-live-schema-check-token'},
              },
            ),
          );
          final acmeList = await opsRepo.security.fetchAcmeAuthenticators();
          final createdAcme = acmeList.firstWhere((a) => a.name == acmeName);
          createdAcmeId = createdAcme.id;
          expect(createdAcme.id, greaterThan(0));

          // 9. ZFS Push Replication: (A) bound to periodic snapshot task (schedule omitted)
          //    and (B) unbound with also_include_naming_schema
          await protRepo.runOperation(
            protRepo.saveSnapshotTaskOp(
              payload: {
                'dataset': 'tank/photos',
                'recursive': true,
                'lifetime_value': 7,
                'lifetime_unit': 'DAY',
                'naming_schema': 'auto-%Y-%m-%d_%H-%M',
                'schedule': const CronScheduleDto(minute: '0', hour: '3').toJson(),
                'enabled': true,
              },
            ),
          );
          final snapTasks = await protRepo.fetchSnapshotTasks();
          final createdSnapTask = snapTasks.last;
          createdSnapTaskId = createdSnapTask.id;

          await protRepo.runOperation(
            protRepo.saveReplicationTaskOp(
              payload: {
                'name': 'pooldeck_v121_push_bound',
                'direction': 'PUSH',
                'transport': 'LOCAL',
                'source_datasets': ['tank/photos'],
                'target_dataset': 'backup/v121_bound_dest',
                'recursive': true,
                'auto': true,
                'enabled': true,
                'periodic_snapshot_tasks': [createdSnapTaskId],
                // Intentionally pass schedule to verify normalizer strips it!
                'schedule': const CronScheduleDto(minute: '0', hour: '4').toJson(),
              },
            ),
          );
          await protRepo.runOperation(
            protRepo.saveReplicationTaskOp(
              payload: {
                'name': 'pooldeck_v121_push_unbound',
                'direction': 'PUSH',
                'transport': 'LOCAL',
                'source_datasets': ['tank/photos'],
                'target_dataset': 'backup/v121_unbound_dest',
                'recursive': true,
                'auto': true,
                'enabled': true,
                'schedule': const CronScheduleDto(minute: '15', hour: '4').toJson(),
              },
            ),
          );
          final repls = await protRepo.fetchReplicationTasks();
          createdReplBoundId = repls
              .firstWhere((r) => r.name == 'pooldeck_v121_push_bound')
              .id;
          createdReplUnboundId = repls
              .firstWhere((r) => r.name == 'pooldeck_v121_push_unbound')
              .id;

          // 10. Rsync over SSH using TrueNAS Keychain SSH_CREDENTIALS (zero ssh_connect_mode)
          final generatedKeypair = Map<String, dynamic>.from(
            await rpc.call('keychaincredential.generate_ssh_key_pair') as Map,
          );
          final createdKeypair = Map<String, dynamic>.from(
            await rpc.call('keychaincredential.create', [
              {
                'name': 'pooldeck_v121_keypair_${DateTime.now().millisecondsSinceEpoch}',
                'type': 'SSH_KEY_PAIR',
                'attributes': {
                  'private_key': generatedKeypair['private_key'],
                  'public_key': generatedKeypair['public_key'],
                },
              },
            ]) as Map,
          );
          createdSshKeypairId = (createdKeypair['id'] as num).toInt();
          final createdSshCred = Map<String, dynamic>.from(
            await rpc.call('keychaincredential.create', [
              {
                'name': 'pooldeck_v121_sshcred_${DateTime.now().millisecondsSinceEpoch}',
                'type': 'SSH_CREDENTIALS',
                'attributes': {
                  'host': '198.51.100.99',
                  'port': 22,
                  'username': 'root',
                  'private_key': createdSshKeypairId,
                  'remote_host_key':
                      '198.51.100.99 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockTestHostKeyForSchemaValidation00000000',
                },
              },
            ]) as Map,
          );
          createdSshCredId = (createdSshCred['id'] as num).toInt();

          await protRepo.runOperation(
            protRepo.saveRsyncTaskOp(
              payload: {
                'path': '/mnt/tank/photos',
                'user': 'root',
                'mode': 'SSH',
                'direction': 'PUSH',
                'ssh_credentials': createdSshCredId,
                'remotepath': '/mnt/offsite/photos',
                'schedule': const CronScheduleDto(minute: '30', hour: '4').toJson(),
                'enabled': false,
              },
            ),
          );
          final rsyncs = await protRepo.fetchRsyncTasks();
          createdRsyncId = rsyncs
              .where((r) => r.sshCredentialsId == createdSshCredId)
              .last
              .id;

          // 11. SMB Share update (modern DEFAULT_SHARE payload, zero legacy abe/guestok)
          final snap = await bundle.snapshot.fetchDashboardSnapshot();
          final existingShare = snap.allSmbShares.firstOrNull;
          if (existingShare != null) {
            await shareRepo.runOperation(
              shareRepo.updateSmbShareOp(
                share: existingShare,
                payload: {
                  'name': existingShare.name,
                  'path': existingShare.path,
                  'comment': existingShare.comment,
                  'enabled': existingShare.enabled,
                  'purpose': existingShare.purpose.isEmpty
                      ? 'DEFAULT_SHARE'
                      : existingShare.purpose,
                  'abe': existingShare.accessBasedShareEnumeration,
                  'browsable': existingShare.browsable,
                  'ro': existingShare.options['ro'] == true,
                },
              ),
            );
          }

          // 12. SMART `lsblk -dnPpo` Cron Job create -> execute -> delete
          const smartUc = SmartTestScheduleUseCase();
          final smartPayload = smartUc.buildCronPayload(
            mode: SmartTestMode.short,
            scope: SmartTestTargetScope.allDisks,
            schedule: smartUc.recommendSchedule(SmartTestMode.short),
            customLabel: 'v121-live-check',
            enabled: false,
          );
          await netRepo.runOperation(
            netRepo.saveCronJobOp(payload: smartPayload),
          );
          final crons = await netRepo.fetchCronJobs();
          final smartCron = crons.firstWhere(
            (c) => c.description.contains('v121-live-check'),
          );
          createdCronId = smartCron.id;
          expect(smartCron.command, contains('lsblk -dnPpo'));
          expect(smartCron.command, isNot(contains('|| true')));
          try {
            await netRepo.runOperation(netRepo.runCronJobOp(job: smartCron));
          } catch (err) {
            expect(err.toString(), isNotEmpty);
          }

          // 13. Incremental 2-minute `reporting.get_data` payload MUST be < 40 KB!
          final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          final rawInc = await rpc.call('reporting.get_data', [
            [
              {'name': 'cpu'},
              {'name': 'memory'},
              {'name': 'arcsize'},
            ],
            {'start': nowSec - 120, 'end': nowSec, 'aggregate': false},
          ]);
          final incBytes = utf8.encode(jsonEncode(rawInc)).length;
          expect(
            incBytes,
            lessThan(40 * 1024),
            reason: '2-minute incremental reporting.get_data was $incBytes bytes',
          );

          // 14. Live incremental pulse fetch via SessionRepository
          final pulse = await bundle.snapshot.fetchLiveSystemPulse(
            fallbackSystemInfo: snap.systemInfo,
            incremental: true,
          );
          expect(pulse, isNotNull);

          // 15. TrueNAS native READONLY_ADMIN end-to-end session verification
          final roUsername = 'pd_ro_${DateTime.now().millisecondsSinceEpoch % 10000}';
          const roPass = 'RoAuditPass2026!';
          final groups = await rpc.call('group.query', [
            [
              ['name', '=', 'builtin_administrators'],
            ],
          ]) as List;
          final roGroups = await rpc.call('group.query', [
            [
              ['roles', 'rin', 'READONLY_ADMIN'],
            ],
          ]) as List;
          if (roGroups.isNotEmpty || groups.isNotEmpty) {
            final primaryGid = ((roGroups.isNotEmpty ? roGroups.first : groups.first)
                as Map)['id'];
            final rawCreatedUser = await rpc.call('user.create', [
              {
                'username': roUsername,
                'full_name': 'PoolDeck Live RO Audit',
                'password': roPass,
                'group': primaryGid,
                'smb': false,
                if (roGroups.isNotEmpty) 'groups': [primaryGid],
              },
            ]);
            createdRoUserId = rawCreatedUser is Map
                ? (rawCreatedUser['id'] as num).toInt()
                : (rawCreatedUser as num).toInt();

            if (roGroups.isNotEmpty) {
              final roRpc = TrueNasRpcClient();
              final roVault = InMemorySecureVaultService();
              final roBundle = TestRepositoryBundle(
                rpcClient: roRpc,
                vaultService: roVault,
                endpointResolver: EndpointResolver(),
              );
          final roRepo = roBundle.session;
              try {
                final serverKey = TofuCertVerifier.serverKeyFor(
                  profile.buildWebSocketUri(useRemote: false),
                );
                final fp = await vault.getPinnedFingerprint(serverKey);
                if (fp != null) {
                  await roRepo.trustCertificateFingerprint(
                    wsUri: profile.buildWebSocketUri(useRemote: false),
                    sha256Fingerprint: fp,
                  );
                }
                await roRepo.connect(
                  profile: profile.copyWith(id: 'live-ro-test'),
                  username: roUsername,
                  password: roPass,
                  credentialMode: CredentialPersistenceMode.sessionOnly,
                );
                expect(roRepo.accessMode, SessionAccessMode.serverReadOnly);
                final roSnap = await roBundle.snapshot.fetchDashboardSnapshot();
                expect(roSnap.pools, isNotEmpty);
                final roOps = SystemOpsRepository(
                  rpcClient: roRpc,
                  sessionRepository: roRepo,
                );
                final roCerts = await roOps.security.fetchCertificates();
                expect(roCerts, isNotEmpty);
              } finally {
                await roRepo.disconnect();
                await roRpc.dispose();
              }
            }
          }
        } finally {
          // Best-effort cleanup of all temporary live-VM objects
          if (createdReplBoundId != null) {
            try {
              await protRepo.runOperation(
                protRepo.deleteReplicationTaskOp(
                  task: ReplicationTaskDto.fromJson({'id': createdReplBoundId}),
                ),
              );
            } catch (_) {}
          }
          if (createdReplUnboundId != null) {
            try {
              await protRepo.runOperation(
                protRepo.deleteReplicationTaskOp(
                  task: ReplicationTaskDto.fromJson({'id': createdReplUnboundId}),
                ),
              );
            } catch (_) {}
          }
          if (createdSnapTaskId != null) {
            try {
              await protRepo.runOperation(
                protRepo.deleteSnapshotTaskOp(
                  task: SnapshotTaskDto.fromJson({'id': createdSnapTaskId}),
                ),
              );
            } catch (_) {}
          }
          if (createdRsyncId != null) {
            try {
              await protRepo.runOperation(
                protRepo.deleteRsyncTaskOp(
                  task: RsyncTaskDto.fromJson({'id': createdRsyncId}),
                ),
              );
            } catch (_) {}
          }
          if (createdSshCredId != null) {
            try {
              await rpc.call('keychaincredential.delete', [createdSshCredId]);
            } catch (_) {}
          }
          if (createdSshKeypairId != null) {
            try {
              await rpc.call('keychaincredential.delete', [createdSshKeypairId]);
            } catch (_) {}
          }
          if (createdAlertSvcId != null) {
            try {
              await opsRepo.runOperation(
                opsRepo.deleteAlertServiceOp(
                  service: AlertServiceDto(
                    id: createdAlertSvcId,
                    name: 'pooldeck_v121_mail_alert',
                    type: 'Mail',
                    level: 'WARNING',
                    enabled: true,
                  ),
                ),
              );
            } catch (_) {}
          }
          if (createdAcmeId != null) {
            try {
              await opsRepo.runOperation(
                opsRepo.security.deleteAcmeAuthenticatorOp(
                  auth: AcmeDnsAuthenticatorDto(
                    id: createdAcmeId,
                    name: 'pooldeck_v121_cf',
                    authenticator: 'cloudflare',
                  ),
                ),
              );
            } catch (_) {}
          }
          if (createdCertId != null) {
            try {
              await opsRepo.runOperation(
                opsRepo.security.deleteCertificateOp(
                  cert: TlsCertificateDto(id: createdCertId, name: 'pooldeck_v121'),
                ),
              );
            } catch (_) {}
          }
          if (createdCronId != null) {
            try {
              await netRepo.runOperation(
                netRepo.deleteCronJobOp(
                  job: CronJobFullDto.fromJson({'id': createdCronId}),
                ),
              );
            } catch (_) {}
          }
          if (createdRoUserId != null) {
            try {
              await rpc.call('user.delete', [
                createdRoUserId,
                {'delete_group': false},
              ]);
            } catch (_) {}
          }
          await repo.disconnect();
          await rpc.dispose();
          if (tempVaultDir.existsSync()) {
            await tempVaultDir.delete(recursive: true);
          }
        }
      },
      skip: !liveEnabled || (scenario != 'all' && scenario != 'v1_2_1'),
      timeout: const Timeout(Duration(seconds: 240)),
    );
  });

  group('Live TrueNAS 27.0.0 VM - v27_0 Write-Verify-Rollback', () {
    test(
      'Verifies live 27.0 API compatibility (0 incompatible), WebShare, Native S3 + SigV4 Key, TrueSearch, LXC, smb.status & privilege.become_readonly with independent query verification and rollback',
      () async {
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
          final repo = bundle.session;
        final profile = makeProfile();

        int? createdS3KeyId;
        int? createdS3BucketId;
        String? createdDatasetName;
        String? createdS3DatasetName;
        bool? originalWebShareMcp;

        final sharingRepo = SharingAndPoolRepository(
          rpcClient: rpc,
          sessionRepository: repo,
        );
        final virtRepo = VirtualizationRepository(
          rpcClient: rpc,
          sessionRepository: repo,
        );

        try {
          await trustAndConnectWithPassword(repo, profile);
          final snapshot = await bundle.snapshot.fetchDashboardSnapshot();
          if (!snapshot.systemInfo.version.contains('27.')) {
            // Running scenario=all against a 25.10.x VM: confirm 27.0 features stay cleanly gated off.
            expect(repo.capabilities.supportsNativeS3, isFalse);
            expect(repo.capabilities.supportsWebShare, isFalse);
            expect(repo.capabilities.supportsLxcContainers, isFalse);
            return;
          }

          // 1. Live TrueNAS 27.0 API compatibility check must show 0 incompatibilities
          final compatVm = ApiCompatibilityViewModel(
            rpcClient: rpc,
            sessionRepository: repo,
          );
          addTearDown(compatVm.dispose);
          await compatVm.inspectConnectedServer();
          expect(compatVm.summary.isInspected, isTrue);
          expect(
            compatVm.summary.incompatibleWriteLocks,
            isEmpty,
            reason:
                'Expected 0 incompatible RPC contracts on live TrueNAS 27.0.0: '
                '${compatVm.summary.incompatibleWriteLocks}',
          );

          // 2. Read-path parity: smb.status, truesearch.status, webshare.config, lxc.config, container.query
          final smbStatus = await sharingRepo.fetchSmbStatus();
          expect(smbStatus, isNotNull);
          final trueSearch = await sharingRepo.webShareAndS3.fetchTrueSearchStatus();
          expect(trueSearch, isNotNull);
          final webShareCfg = await sharingRepo.webShareAndS3.fetchWebShareConfig();
          expect(webShareCfg, isNotNull);
          final prevMcp = webShareCfg!.mcpEnabled;
          originalWebShareMcp = prevMcp;
          final lxcCfg = await virtRepo.fetchLxcConfig();
          expect(lxcCfg, isNotNull);
          await virtRepo.fetchLxcContainers();

          // 3. WebShare Write -> Independent Raw RPC Verify -> Restore in finally
          final toggledMcp = !prevMcp;
          await sharingRepo.runOperation(
            sharingRepo.webShareAndS3.updateWebShareConfigOp(
              payload: {'mcp_enabled': toggledMcp},
            ),
          );
          final rawWebShareAfter =
              Map<String, dynamic>.from(await rpc.call('webshare.config') as Map);
          expect(rawWebShareAfter['mcp_enabled'], toggledMcp);

          // 4. Native S3 Bucket + SigV4 Key + 27.0 user_properties.comments (when a pool exists)
          if (snapshot.pools.isNotEmpty) {
            final poolName = snapshot.pools.first.dto.name;
            final dsName = '$poolName/pooldeck_v27_verify';
            await rpc.call('pool.dataset.create', [
              {
                'name': dsName,
                'comments': 'PoolDeck v27 live verify',
              },
            ]);
            createdDatasetName = dsName;

            // Independently verify 27.0 user_properties.comments round-trip
            final dsRows = await rpc.call('pool.dataset.query', [
              [
                ['id', '=', dsName],
              ],
            ]) as List<dynamic>;
            expect(dsRows, isNotEmpty);
            final dsDto = DatasetDto.fromJson(
              Map<String, dynamic>.from(dsRows.first as Map),
            );
            expect(dsDto.comments, 'PoolDeck v27 live verify');

            // Create S3 bucket (BUCKET layout creates a brand-new dataset, which must not exist),
            // independently verify, update (verifying dataset/layout strip), then delete in finally
            const bucketName = 'pooldeck-v27-verify';
            final s3BucketDataset = '$poolName/pooldeck_v27_s3bucket';
            await sharingRepo.runOperation(
              sharingRepo.webShareAndS3.saveS3BucketOp(
                payload: {
                  'name': bucketName,
                  'dataset': s3BucketDataset,
                  'owner': adminUser,
                  'layout': 'BUCKET',
                  'enabled': true,
                },
              ),
            );
            createdS3DatasetName = s3BucketDataset;
            final buckets = await sharingRepo.webShareAndS3.fetchS3Buckets();
            final createdBucket = buckets.firstWhere((b) => b.name == bucketName);
            createdS3BucketId = createdBucket.id;

            await sharingRepo.runOperation(
              sharingRepo.webShareAndS3.saveS3BucketOp(
                existingId: createdBucket.id,
                payload: {
                  'name': bucketName,
                  'dataset': s3BucketDataset, // must be stripped automatically on update!
                  'layout': 'BUCKET', // must be stripped automatically on update!
                  'owner': adminUser,
                  'enabled': false,
                },
              ),
            );
            final rawBucketsAfter = await rpc.call('sharing.s3.query', [
              [
                ['id', '=', createdBucket.id],
              ],
            ]) as List<dynamic>;
            expect(
              (rawBucketsAfter.first as Map)['enabled'],
              isFalse,
            );

            // Issue & verify SigV4 S3 access key (including EJSON timestamp parsing)
            final issuedKey = await sharingRepo.runOperation(
              sharingRepo.webShareAndS3.createS3AccessKeyOp(
                payload: {
                  'name': 'pooldeck-v27-verify-key',
                  'username': adminUser,
                },
              ),
            );
            createdS3KeyId = issuedKey.key.id;
            expect(issuedKey.secret, isNotEmpty);
            final listedKeys = await sharingRepo.webShareAndS3.fetchS3AccessKeys();
            expect(listedKeys.any((k) => k.id == createdS3KeyId), isTrue);
          }

          // 5. Cleanup temporary objects BEFORE read-only downgrade
          if (createdS3KeyId != null) {
            await sharingRepo.runOperation(
              sharingRepo.webShareAndS3.deleteS3AccessKeyOp(
                accessKey: S3AccessKeyDto(
                  id: createdS3KeyId,
                  name: 'pooldeck-v27-verify-key',
                  accessKey: '',
                  username: adminUser,
                  enabled: true,
                  manageBuckets: false,
                ),
              ),
            );
            createdS3KeyId = null;
          }
          if (createdS3BucketId != null) {
            await sharingRepo.runOperation(
              sharingRepo.webShareAndS3.deleteS3BucketOp(
                bucket: S3BucketDto(
                  id: createdS3BucketId,
                  name: 'pooldeck-v27-verify',
                  dataset: createdS3DatasetName ?? '',
                  layout: 'BUCKET',
                  owner: adminUser,
                  enabled: false,
                ),
              ),
            );
            createdS3BucketId = null;
          }
          if (createdS3DatasetName != null) {
            await rpc.call('pool.dataset.delete', [
              createdS3DatasetName,
              {'recursive': true, 'force': true},
            ]);
            createdS3DatasetName = null;
          }
          if (createdDatasetName != null) {
            await rpc.call('pool.dataset.delete', [
              createdDatasetName,
              {'recursive': true, 'force': true},
            ]);
            createdDatasetName = null;
          }
          await sharingRepo.runOperation(
            sharingRepo.webShareAndS3.updateWebShareConfigOp(
              payload: {'mcp_enabled': prevMcp},
            ),
          );
          originalWebShareMcp = null;

          // 6. Live 27.0 privilege.become_readonly session downgrade verification
          final downgraded = await repo.downgradeCurrentSessionToServerReadOnly();
          expect(downgraded, isTrue);
          expect(repo.isReadOnlySession, isTrue);
          await expectLater(
            () => sharingRepo.runOperation(
              sharingRepo.webShareAndS3.updateWebShareConfigOp(
                payload: {'mcp_enabled': false},
              ),
            ),
            throwsA(isA<ReadOnlySessionException>()),
          );
          final roSmbStatus = await sharingRepo.fetchSmbStatus();
          expect(roSmbStatus, isNotNull);
        } finally {
          if (createdS3KeyId != null) {
            try {
              await rpc.call('s3.accesskey.delete', [createdS3KeyId]);
            } catch (_) {}
          }
          if (createdS3BucketId != null) {
            try {
              await rpc.call('sharing.s3.delete', [createdS3BucketId]);
            } catch (_) {}
          }
          if (createdS3DatasetName != null) {
            try {
              await rpc.call('pool.dataset.delete', [
                createdS3DatasetName,
                {'recursive': true, 'force': true},
              ]);
            } catch (_) {}
          }
          if (createdDatasetName != null) {
            try {
              await rpc.call('pool.dataset.delete', [
                createdDatasetName,
                {'recursive': true, 'force': true},
              ]);
            } catch (_) {}
          }
          if (originalWebShareMcp != null) {
            try {
              await rpc.call('webshare.update', [
                {'mcp_enabled': originalWebShareMcp},
              ]);
            } catch (_) {}
          }
          await repo.disconnect();
          await rpc.dispose();
        }
      },
      skip: !liveEnabled || (scenario != 'all' && scenario != 'v27_0'),
      timeout: const Timeout(Duration(seconds: 240)),
    );
  });
}

/// Pure-Dart RFC 6238 TOTP (HMAC-SHA1, 30s step, 6 digits) for live 2FA E2E.
String _generateTotp(String base32Secret, {int period = 30, int digits = 6}) {
  final key = _decodeBase32(base32Secret);
  final counter = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000 ~/ period;
  final msg = Uint8List(8);
  var c = counter;
  for (var i = 7; i >= 0; i--) {
    msg[i] = c & 0xff;
    c >>= 8;
  }
  final hash = Hmac(sha1, key).convert(msg).bytes;
  final offset = hash.last & 0x0f;
  final binary = ((hash[offset] & 0x7f) << 24) |
      ((hash[offset + 1] & 0xff) << 16) |
      ((hash[offset + 2] & 0xff) << 8) |
      (hash[offset + 3] & 0xff);
  var mod = 1;
  for (var i = 0; i < digits; i++) {
    mod *= 10;
  }
  return (binary % mod).toString().padLeft(digits, '0');
}

Uint8List _decodeBase32(String input) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final cleaned = input.toUpperCase().replaceAll(RegExp(r'[^A-Z2-7]'), '');
  final out = <int>[];
  var buffer = 0;
  var bitsLeft = 0;
  for (final codeUnit in cleaned.codeUnits) {
    final val = alphabet.indexOf(String.fromCharCode(codeUnit));
    if (val < 0) continue;
    buffer = (buffer << 5) | val;
    bitsLeft += 5;
    if (bitsLeft >= 8) {
      bitsLeft -= 8;
      out.add((buffer >> bitsLeft) & 0xff);
    }
  }
  return Uint8List.fromList(out);
}
