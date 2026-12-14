import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';

void main() {
  const evaluator = GuardrailEvaluator();
  final baseUri = Uri.parse('https://192.168.1.50');

  group('GuardrailEvaluator - Pools', () {
    test('marks standard uniform RAIDZ1 pool as standardEditable', () {
      const pool = PoolDto(
        id: 1,
        name: 'tank',
        status: 'ONLINE',
        healthy: true,
        sizeBytes: 24000000000000,
        allocatedBytes: 8000000000000,
        freeBytes: 16000000000000,
        dataVdevs: [
          VdevTopologyDto(
            type: 'RAIDZ1',
            status: 'ONLINE',
            diskNames: ['sdb', 'sdc', 'sdd', 'sde'],
          ),
        ],
      );

      final result = evaluator.evaluatePool(pool: pool, baseWebUiUri: baseUri);
      expect(result.status, equals(GuardrailStatus.standardEditable));
      expect(result.isReadOnly, isFalse);
      expect(result.reasons, isEmpty);
    });

    test('enforces readOnlyProtected on pools with SPECIAL / DEDUP / dRAID / mixed vdevs',
        () {
      const exoticPool = PoolDto(
        id: 2,
        name: 'pro-vault',
        status: 'ONLINE',
        healthy: true,
        sizeBytes: 8000000000000,
        allocatedBytes: 3000000000000,
        freeBytes: 5000000000000,
        dataVdevs: [
          VdevTopologyDto(
            type: 'MIRROR',
            status: 'ONLINE',
            diskNames: ['nvme0n1', 'nvme1n1'],
          ),
          VdevTopologyDto(
            type: 'DRAID1',
            status: 'ONLINE',
            diskNames: ['sda', 'sdb', 'sdc', 'sdd'],
          ),
        ],
        specialVdevs: [
          VdevTopologyDto(
            type: 'MIRROR',
            status: 'ONLINE',
            diskNames: ['nvme2n1'],
          ),
        ],
      );

      final result =
          evaluator.evaluatePool(pool: exoticPool, baseWebUiUri: baseUri);
      expect(result.status, equals(GuardrailStatus.readOnlyProtected));
      expect(result.isReadOnly, isTrue);
      expect(result.reasons.length, greaterThanOrEqualTo(3));
      expect(result.nativeWebUiUri.path, equals('/storage'));
    });

    test('enforces readOnlyProtected on pool with ONLY a DEDUP vdev', () {
      const dedupPool = PoolDto(
        id: 3,
        name: 'dedup-tank',
        status: 'ONLINE',
        healthy: true,
        sizeBytes: 8000000000000,
        allocatedBytes: 1000000000000,
        freeBytes: 7000000000000,
        dataVdevs: [
          VdevTopologyDto(
            type: 'MIRROR',
            status: 'ONLINE',
            diskNames: ['sda', 'sdb'],
          ),
        ],
        dedupVdevs: [
          VdevTopologyDto(
            type: 'MIRROR',
            status: 'ONLINE',
            diskNames: ['nvme0n1', 'nvme1n1'],
          ),
        ],
      );
      final res = evaluator.evaluatePool(pool: dedupPool, baseWebUiUri: baseUri);
      expect(res.status, equals(GuardrailStatus.readOnlyProtected));
      expect(res.isReadOnly, isTrue);
    });
  });

  group('GuardrailEvaluator - Datasets & ACLs', () {
    const cleanDataset = DatasetDto(
      id: 'tank/photos',
      name: 'tank/photos',
      pool: 'tank',
      mountpoint: '/mnt/tank/photos',
      comments: '[PoolDeck] Family Photos',
      usedBytes: 1000,
      availableBytes: 9000,
      aclType: 'NFSV4',
      aclMode: 'RESTRICTED',
    );

    test('recognizes [PoolDeck]-tagged clean dataset as managed', () {
      const trivialAcl = FilesystemAclDto(
        path: '/mnt/tank/photos',
        aclType: 'NFS4',
        trivial: true,
        entries: [
          AclEntryDto(tag: 'owner@', type: 'ALLOW'),
        ],
      );

      final result = evaluator.evaluateDataset(
        dataset: cleanDataset,
        acl: trivialAcl,
        baseWebUiUri: baseUri,
      );
      expect(result.status, equals(GuardrailStatus.managed));
      expect(result.isReadOnly, isFalse);
    });

    test('protects dataset with DENY rules or AD/LDAP identities in read-only mode',
        () {
      const enterpriseAcl = FilesystemAclDto(
        path: '/mnt/pro-vault/corp-ad',
        aclType: 'NFS4',
        trivial: false,
        entries: [
          AclEntryDto(
            tag: 'USER',
            type: 'ALLOW',
            id: 100500,
            who: r'CORP\domain-admins',
          ),
          AclEntryDto(
            tag: 'GROUP',
            type: 'DENY',
            id: 100513,
            who: r'CORP\contractors',
          ),
        ],
      );

      final result = evaluator.evaluateDataset(
        dataset: cleanDataset,
        acl: enterpriseAcl,
        baseWebUiUri: baseUri,
      );
      expect(result.status, equals(GuardrailStatus.readOnlyProtected));
      expect(result.isReadOnly, isTrue);
      expect(
        result.reasons.any((r) => r.contains('DENY')),
        isTrue,
      );
      expect(
        result.reasons.any((r) => r.contains('AD/LDAP')),
        isTrue,
      );
      expect(result.nativeWebUiUri.path, equals('/datasets'));
    });

    test('protects isolated locked dataset, POSIX ACL dataset, and high directory UID >= 100000 independently', () {
      // 1. Isolated encrypted locked dataset
      const lockedDs = DatasetDto(
        id: 'tank/vault',
        name: 'tank/vault',
        pool: 'tank',
        mountpoint: '/mnt/tank/vault',
        comments: '[PoolDeck] Vault',
        usedBytes: 1000,
        availableBytes: 9000,
        aclType: 'NFSV4',
        aclMode: 'RESTRICTED',
        isEncrypted: true,
        locked: true,
      );
      final lockedRes = evaluator.evaluateDataset(
        dataset: lockedDs,
        baseWebUiUri: baseUri,
      );
      expect(lockedRes.isReadOnly, isTrue);

      // 2. Isolated POSIX ACL dataset
      const posixDs = DatasetDto(
        id: 'tank/linux-posix',
        name: 'tank/linux-posix',
        pool: 'tank',
        mountpoint: '/mnt/tank/linux-posix',
        comments: '[PoolDeck] Linux',
        usedBytes: 1000,
        availableBytes: 9000,
        aclType: 'POSIX',
        aclMode: 'PASSTHROUGH',
      );
      final posixRes = evaluator.evaluateDataset(
        dataset: posixDs,
        baseWebUiUri: baseUri,
      );
      expect(posixRes.isReadOnly, isTrue);

      // 3. Isolated directory-mapped UID >= 100000 without domain backslash/at-sign
      const dirUidAcl = FilesystemAclDto(
        path: '/mnt/tank/photos',
        aclType: 'NFS4',
        trivial: false,
        entries: [
          AclEntryDto(tag: 'USER', type: 'ALLOW', id: 100512),
        ],
      );
      final dirUidRes = evaluator.evaluateDataset(
        dataset: cleanDataset,
        acl: dirUidAcl,
        baseWebUiUri: baseUri,
      );
      expect(dirUidRes.isReadOnly, isTrue);
    });
  });
}
