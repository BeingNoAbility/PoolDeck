import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';

void main() {
  const tb = 1000 * 1000 * 1000 * 1000;

  DiskDto disk(String name, int tbSize) => DiskDto(
        name: name,
        serial: 'SN-$name',
        model: 'TestDrive',
        sizeBytes: tbSize * tb,
        type: 'HDD',
        isUnused: true,
      );

  group('PoolWizardUseCase', () {
    const wizard = PoolWizardUseCase();

    test('recommends safest redundancy profile by drive count', () {
      expect(
        wizard.recommendProfile([disk('sda', 4)]),
        equals(PoolRedundancyProfile.stripe),
      );
      expect(
        wizard.recommendProfile([disk('sda', 4), disk('sdb', 4)]),
        equals(PoolRedundancyProfile.mirror),
      );
      expect(
        wizard.recommendProfile([disk('sda', 4), disk('sdb', 4), disk('sdc', 4)]),
        equals(PoolRedundancyProfile.raidz1),
      );
      expect(
        wizard.recommendProfile([
          disk('sda', 4),
          disk('sdb', 4),
          disk('sdc', 4),
          disk('sdd', 4),
          disk('sde', 4),
          disk('sdf', 4),
        ]),
        equals(PoolRedundancyProfile.raidz2),
      );
    });

    test('calculates RAIDZ1 capacity and detects mixed-drive bottleneck loss', () {
      final disks = [disk('sda', 8), disk('sdb', 8), disk('sdc', 4)];
      final est = wizard.calculate(
        poolName: 'family-pool',
        selectedDisks: disks,
        profile: PoolRedundancyProfile.raidz1,
      );

      expect(est.isValid, isTrue);
      expect(est.hasMixedSizes, isTrue);
      expect(est.smallestDiskBytes, equals(4 * tb));
      expect(est.usableBytes, equals(8 * tb)); // (3 - 1) * 4TB
      expect(est.redundancyBytes, equals(4 * tb));
      expect(est.wastedMixedBytes, equals(8 * tb)); // (8-4) + (8-4)
      expect(est.faultToleranceDisks, equals(1));
    });

    test('rejects reserved names, duplicate pools, and insufficient drives', () {
      final twoDisks = [disk('sda', 4), disk('sdb', 4)];

      expect(
        wizard
            .calculate(
              poolName: 'mirror',
              selectedDisks: twoDisks,
              profile: PoolRedundancyProfile.mirror,
            )
            .isValid,
        isFalse,
      );
      expect(
        wizard
            .calculate(
              poolName: 'tank',
              selectedDisks: twoDisks,
              profile: PoolRedundancyProfile.mirror,
              existingPoolNames: const {'tank'},
            )
            .isValid,
        isFalse,
      );
      expect(
        wizard
            .calculate(
              poolName: 'home',
              selectedDisks: twoDisks,
              profile: PoolRedundancyProfile.raidz1,
            )
            .isValid,
        isFalse,
      );
    });

    test('builds transparent destructive ExecutionPlan for pool.create', () {
      final plan = wizard.buildExecutionPlan(
        poolName: 'homelab',
        selectedDisks: [disk('sda', 4), disk('sdb', 4), disk('sdc', 4)],
        profile: PoolRedundancyProfile.raidz1,
      );
      expect(plan.hasDestructiveSteps, isTrue);
      expect(plan.steps.single.rpcMethod, equals('pool.create'));
      expect(plan.warnings, isNotEmpty);
    });
  });

  group('FamilyAclCompiler & ShareSpaceUseCase', () {
    const compiler = FamilyAclCompiler();
    const useCase = ShareSpaceUseCase();

    const users = [
      NasUserDto(id: 1, uid: 3001, username: 'alice', fullName: 'Alice', smb: true),
      NasUserDto(id: 2, uid: 3002, username: 'bob', fullName: 'Bob', smb: true),
      NasUserDto(id: 3, uid: 3003, username: 'charlie', fullName: 'Charlie', smb: true),
    ];

    test('round-trips Hidden / ReadOnly / ReadWrite through NFSv4 DACL cleanly',
        () {
      const desired = {
        3001: FamilyAccessLevel.readWrite,
        3002: FamilyAccessLevel.readOnly,
        3003: FamilyAccessLevel.hidden,
      };

      final dacl = compiler.compileNfs4Dacl(desired);
      // Preserves admin safety entries (owner@ and GROUP 544) & omits hidden uid 3003
      expect(dacl.any((e) => e['tag'] == 'owner@'), isTrue);
      expect(dacl.any((e) => e['tag'] == 'GROUP' && e['id'] == 544), isTrue);
      expect(dacl.any((e) => e['tag'] == 'USER' && e['id'] == 3003), isFalse);

      final parsedAcl = FilesystemAclDto.fromJson({
        'path': '/mnt/tank/photos',
        'acltype': 'NFS4',
        'trivial': false,
        'acl': dacl,
      });

      final decoded = compiler.decodeFromAcl(acl: parsedAcl, familyUsers: users);
      expect(decoded[3001], equals(FamilyAccessLevel.readWrite));
      expect(decoded[3002], equals(FamilyAccessLevel.readOnly));
      expect(decoded[3003], equals(FamilyAccessLevel.hidden));
    });

    test('builds 5-step 4-in-1 ExecutionPlan with daily snapshot task', () {
      const req = ShareSpaceRequest(
        poolName: 'tank',
        spaceName: 'Family Photos',
        description: 'All mobile camera uploads',
        accessByUid: {3001: FamilyAccessLevel.readWrite},
        enableDailySnapshots: true,
      );

      expect(useCase.validate(req), isNull);
      expect(req.fullDatasetName, equals('tank/family-photos'));
      expect(req.managedComment, startsWith('[PoolDeck]'));

      final plan = useCase.buildCreatePlan(req);
      expect(
        plan.steps.map((s) => s.rpcMethod).toList(),
        equals([
          'pool.dataset.create',
          'filesystem.setacl',
          'sharing.smb.create',
          'service.control',
          'pool.snapshottask.create',
        ]),
      );
    });

    test('refuses permission update on Read-Only Protected space', () {
      final protectedSpace = DatasetSpaceSummary(
        dataset: const DatasetDto(
          id: 'pro-vault/corp',
          name: 'pro-vault/corp',
          pool: 'pro-vault',
          mountpoint: '/mnt/pro-vault/corp',
          comments: '',
          usedBytes: 0,
          availableBytes: 1000,
          aclType: 'NFSV4',
          aclMode: 'RESTRICTED',
        ),
        guardrail: GuardrailAssessment(
          status: GuardrailStatus.readOnlyProtected,
          reasons: const ['Contains explicit DENY ACL rule'],
          nativeWebUiUri: Uri.parse('https://192.168.1.50/datasets'),
        ),
      );

      expect(
        () => useCase.buildUpdatePermissionsPlan(
          space: protectedSpace,
          accessByUid: const {3001: FamilyAccessLevel.readWrite},
        ),
        throwsStateError,
      );
    });

    test('generates bilingual FamilyConnectionCard with LAN and Remote paths', () {
      const profile = NasServerProfile(
        id: 'home',
        name: 'Home NAS',
        lanHost: '192.168.1.50',
        remoteHost: 'nas.tail888.ts.net',
      );
      final zhCard = useCase.buildFamilyConnectionCard(
        shareName: 'FamilyPhotos',
        profile: profile,
        suggestedUsername: 'alice',
        isChinese: true,
      );
      expect(zhCard.windowsPath, equals(r'\\192.168.1.50\FamilyPhotos'));
      expect(zhCard.remoteMacOsUri, equals('smb://nas.tail888.ts.net/FamilyPhotos'));
      expect(zhCard.shareableText, contains('alice'));
      expect(zhCard.shareableText, contains('192.168.1.50'));
      expect(zhCard.shareableText, contains('nas.tail888.ts.net'));
    });
  });
}
