import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';

void main() {
  group('SnapshotTimeMachineUseCase', () {
    const useCase = SnapshotTimeMachineUseCase();

    test('detects standard presets and preserves custom TrueNAS schedules', () {
      expect(useCase.detectActivePreset(const []), TimeMachinePreset.off);

      expect(
        useCase.detectActivePreset(const [
          SnapshotTaskDto(
            id: 1,
            dataset: 'tank/photos',
            recursive: true,
            lifetimeValue: 7,
            lifetimeUnit: 'DAY',
            enabled: true,
          ),
        ]),
        TimeMachinePreset.light7Days,
      );

      expect(
        useCase.detectActivePreset(const [
          SnapshotTaskDto(
            id: 2,
            dataset: 'tank/photos',
            recursive: true,
            lifetimeValue: 14,
            lifetimeUnit: 'DAY',
            enabled: true,
          ),
        ]),
        TimeMachinePreset.daily14Days,
      );

      expect(
        useCase.detectActivePreset(const [
          SnapshotTaskDto(
            id: 3,
            dataset: 'tank/photos',
            recursive: true,
            lifetimeValue: 24,
            lifetimeUnit: 'HOUR',
            enabled: true,
          ),
          SnapshotTaskDto(
            id: 4,
            dataset: 'tank/photos',
            recursive: true,
            lifetimeValue: 30,
            lifetimeUnit: 'DAY',
            enabled: true,
          ),
        ]),
        TimeMachinePreset.intensiveHourly,
      );

      expect(
        useCase.detectActivePreset(const [
          SnapshotTaskDto(
            id: 5,
            dataset: 'tank/photos',
            recursive: true,
            lifetimeValue: 6,
            lifetimeUnit: 'MONTH',
            enabled: true,
          ),
        ]),
        TimeMachinePreset.custom,
      );
    });

    test('builds non-destructive Safe Clone plan and destructive Rollback plan', () {
      const snap = SnapshotDto(
        id: 'tank/photos@auto-2026-12-08_03-00',
        dataset: 'tank/photos',
        snapshotName: 'auto-2026-12-08_03-00',
      );
      final fixedTime = DateTime(2026, 12, 8, 14, 5, 9);

      final cloneDst = useCase.generateSafeCloneDatasetName(snap, now: fixedTime);
      expect(cloneDst, equals('tank/photos-restore-20261208-140509'));

      final safePlan = useCase.buildSafeCloneRecoveryPlan(
        snapshot: snap,
        targetDataset: cloneDst,
        recoveryShareName: useCase.generateRecoveryShareName(cloneDst),
      );
      expect(safePlan.hasDestructiveSteps, isFalse);
      expect(safePlan.steps.length, equals(2));
      expect(safePlan.steps.first.rpcMethod, equals('pool.snapshot.clone'));
      expect(safePlan.steps.last.rpcMethod, equals('sharing.smb.create'));

      final rollbackPlan = useCase.buildRollbackPlan(snapshot: snap);
      expect(rollbackPlan.hasDestructiveSteps, isTrue);
      expect(rollbackPlan.steps.single.rpcMethod, equals('pool.snapshot.rollback'));
      expect(rollbackPlan.warnings.length, greaterThanOrEqualTo(2));
    });

    test('sanitizes manual snapshot labels safely for ZFS', () {
      final name = useCase.generateManualSnapshotName(
        label: 'Before Cleanup!! 2026',
        now: DateTime(2026, 12, 8, 9, 30, 0),
      );
      expect(name, equals('manual-before-cleanup-2026-20261208-093000'));
    });
  });

  group('DiskReplacementUseCase', () {
    const useCase = DiskReplacementUseCase();

    test('extracts REMOVED drive metadata from unavail_disk and filters undersized spares', () {
      const removedMember = VdevDiskMemberDto(
        guid: '1100481515849442405',
        name: '1100481515849442405',
        status: 'REMOVED',
        diskName: null,
        unavailDisk: DiskDto(
          name: 'sde',
          serial: 'PD-HDD4G-03',
          model: 'QEMU HARDDISK',
          sizeBytes: 4294967296,
          type: 'HDD',
          bus: 'SCSI',
        ),
      );

      final pool = PoolSummary(
        dto: const PoolDto(
          id: 1,
          name: 'tank',
          status: 'DEGRADED',
          healthy: false,
          sizeBytes: 8589934592,
          allocatedBytes: 1048576,
          freeBytes: 8588886016,
          dataVdevs: [
            VdevTopologyDto(
              type: 'RAIDZ1',
              status: 'DEGRADED',
              diskNames: ['sda', 'sdb', 'sde'],
              members: [
                VdevDiskMemberDto(
                  guid: 'g1',
                  name: 'sda1',
                  status: 'ONLINE',
                  diskName: 'sda',
                ),
                VdevDiskMemberDto(
                  guid: 'g2',
                  name: 'sdb1',
                  status: 'ONLINE',
                  diskName: 'sdb',
                ),
                removedMember,
              ],
            ),
          ],
        ),
        guardrail: GuardrailAssessment(
          status: GuardrailStatus.standardEditable,
          reasons: const [],
          nativeWebUiUri: Uri.parse('https://127.0.0.1/ui/storage'),
        ),
      );

      final faulty = useCase.findFaultyDisks(
        pools: [pool],
        allDisks: const [
          DiskDto(
            name: 'sda',
            serial: 'PD-HDD4G-01',
            model: 'QEMU HARDDISK',
            sizeBytes: 4294967296,
            pool: 'tank',
          ),
          DiskDto(
            name: 'sdb',
            serial: 'PD-HDD4G-02',
            model: 'QEMU HARDDISK',
            sizeBytes: 4294967296,
            pool: 'tank',
          ),
        ],
      );

      expect(faulty.length, equals(1));
      final target = faulty.first;
      expect(target.displayDeviceName, equals('sde'));
      expect(target.serialLast6, equals('D4G-03'));
      expect(target.requiredMinBytes, equals(4294967296));
      expect(target.needsOfflineFirst, isFalse);

      final options = useCase.evaluateReplacementDisks(
        target: target,
        unusedDisks: const [
          DiskDto(
            name: 'sdx',
            serial: 'SMALL-2G',
            model: 'Tiny 2G',
            sizeBytes: 2147483648,
            isUnused: true,
          ),
          DiskDto(
            name: 'sdz',
            serial: 'PD-HDD8G-03',
            model: 'Big 8G',
            sizeBytes: 8589934592,
            isUnused: true,
          ),
          DiskDto(
            name: 'sdy',
            serial: 'PD-HDD4G-04',
            model: 'Exact 4G',
            sizeBytes: 4294967296,
            isUnused: true,
          ),
        ],
      );

      // Exact-size match comes first, then larger eligible, then undersized ineligible
      expect(options[0].disk.name, equals('sdy'));
      expect(options[0].isEligible, isTrue);
      expect(options[0].extraUnusedBytes, equals(0));

      expect(options[1].disk.name, equals('sdz'));
      expect(options[1].isEligible, isTrue);
      expect(options[1].extraUnusedBytes, equals(4294967296));

      expect(options[2].disk.name, equals('sdx'));
      expect(options[2].isEligible, isFalse);
      expect(options[2].ineligibleReason, contains('Too small'));

      final replacePlan = useCase.buildReplaceDiskPlan(
        target: target,
        replacementDisk: options[0].disk,
      );
      expect(replacePlan.hasDestructiveSteps, isTrue);
      expect(replacePlan.steps.single.rpcMethod, equals('pool.replace'));
      expect(replacePlan.steps.single.rpcParamsPreview[0], equals(1));
      expect(
        (replacePlan.steps.single.rpcParamsPreview[1] as Map)['label'],
        equals('1100481515849442405'),
      );
    });
  });
}
