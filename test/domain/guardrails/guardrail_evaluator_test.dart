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
  });
}
