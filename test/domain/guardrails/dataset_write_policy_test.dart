import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';

void main() {
  final webUi = Uri.parse('https://nas.local');

  DatasetSpaceSummary makeSpace({
    required String id,
    required String mountpoint,
    required bool isProtected,
    String? smbName,
  }) {
    return DatasetSpaceSummary(
      dataset: DatasetDto(
        id: id,
        name: id,
        pool: id.split('/').first,
        mountpoint: mountpoint,
        type: 'FILESYSTEM',
        usedBytes: 1024,
        availableBytes: 1024 * 1024,
        comments: isProtected ? '' : '[PoolDeck] Family space',
        aclType: 'NFSV4',
        aclMode: 'RESTRICTED',
        isEncrypted: false,
        locked: false,
      ),
      smbShare: smbName == null
          ? null
          : SmbShareDto(
              id: 1,
              name: smbName,
              path: mountpoint,
              comment: isProtected ? '' : '[PoolDeck]',
              enabled: true,
              purpose: 'DEFAULT_SHARE',
              browsable: true,
            ),
      guardrail: GuardrailAssessment(
        status: isProtected
            ? GuardrailStatus.readOnlyProtected
            : GuardrailStatus.managed,
        reasons: isProtected
            ? const ['Contains explicit DENY ACL entry']
            : const [],
        reasonCodes: isProtected ? const [DenyAceReason()] : const [],
        nativeWebUiUri: webUi,
      ),
    );
  }

  final writablePhotos = makeSpace(
    id: 'tank/photos',
    mountpoint: '/mnt/tank/photos',
    isProtected: false,
    smbName: 'FamilyPhotos',
  );
  final protectedCorp = makeSpace(
    id: 'pro-vault/corp-legacy',
    mountpoint: '/mnt/pro-vault/corp-legacy',
    isProtected: true,
    smbName: 'CorpLegacy',
  );
  final siblingDataset = makeSpace(
    id: 'pro-vault/corp-legacy2',
    mountpoint: '/mnt/pro-vault/corp-legacy2',
    isProtected: false,
    smbName: 'CorpPublic',
  );

  group('DatasetWritePolicy — Single Source of Truth', () {
    test('blocks exact protected dataset AND nested subdirectories, never sibling prefix', () {
      final datasets = [protectedCorp, writablePhotos, siblingDataset];

      final direct = DatasetWritePolicy.evaluateMountPath(
        path: '/mnt/pro-vault/corp-legacy',
        datasets: datasets,
      );
      expect(direct.isProtected, isTrue);
      expect(direct.canAutoGrantAcl, isFalse);

      final nested = DatasetWritePolicy.evaluateMountPath(
        path: '/mnt/pro-vault/corp-legacy/finance/2026',
        datasets: datasets,
      );
      expect(nested.isProtected, isTrue);
      expect(nested.canAutoGrantAcl, isFalse);

      // Trailing-slash boundary prevents sibling prefix confusion EVEN when
      // the sibling dataset itself is not in the dataset list
      expect(
        DatasetWritePolicy.isSameOrDescendantPath(
          '/mnt/pro-vault/corp-legacy2',
          '/mnt/pro-vault/corp-legacy',
        ),
        isFalse,
      );
      final siblingOnlyProtectedInList = DatasetWritePolicy.evaluateMountPath(
        path: '/mnt/pro-vault/corp-legacy2/docs',
        datasets: [protectedCorp],
      );
      expect(siblingOnlyProtectedInList.isProtected, isFalse);
      expect(siblingOnlyProtectedInList.canAutoGrantAcl, isTrue);

      final sibling = DatasetWritePolicy.evaluateMountPath(
        path: '/mnt/pro-vault/corp-legacy2/docs',
        datasets: datasets,
      );
      expect(sibling.isProtected, isFalse);
      expect(sibling.canAutoGrantAcl, isTrue);
    });

    test('writableSpaces excludes system internal ix-apps and .system datasets even when not marked read-only', () {
      final ixApps = makeSpace(
        id: 'tank/ix-apps',
        mountpoint: '/mnt/tank/ix-apps',
        isProtected: false,
      );
      final dotSystem = makeSpace(
        id: 'tank/.system',
        mountpoint: '/mnt/tank/.system',
        isProtected: false,
      );
      final writable = DatasetWritePolicy.writableSpaces([
        writablePhotos,
        ixApps,
        dotSystem,
        protectedCorp,
      ]);
      expect(writable.map((e) => e.dataset.id).toList(), ['tank/photos']);
    });

    test('defaultWritableSpace NEVER falls back to a protected dataset', () {
      expect(
        DatasetWritePolicy.defaultWritableSpace([protectedCorp]),
        isNull,
      );
      expect(
        DatasetWritePolicy.defaultWritableSpace([protectedCorp, writablePhotos])
            ?.dataset
            .id,
        'tank/photos',
      );
    });

    test('assertAclPathsAllowed throws ProtectedDatasetAclException on protected or traversal paths', () {
      final datasets = [protectedCorp, writablePhotos];

      expect(
        () => DatasetWritePolicy.assertAclPathsAllowed(
          paths: ['/mnt/pro-vault/corp-legacy'],
          datasets: datasets,
        ),
        throwsA(isA<ProtectedDatasetAclException>()),
      );

      expect(
        () => DatasetWritePolicy.assertAclPathsAllowed(
          paths: ['/mnt/tank/photos/../corp-legacy'],
          datasets: datasets,
        ),
        throwsA(isA<ProtectedDatasetAclException>()),
      );

      expect(
        () => DatasetWritePolicy.assertAclPathsAllowed(
          paths: ['/etc/passwd'],
          datasets: datasets,
        ),
        throwsA(isA<ProtectedDatasetAclException>()),
      );

      final ok = DatasetWritePolicy.assertAclPathsAllowed(
        paths: ['/mnt/tank/photos/', '/mnt/tank/photos'],
        datasets: datasets,
      );
      expect(ok, ['/mnt/tank/photos']);
    });

    test('CatalogSchemaExtractor refuses RW mount on protected dataset but permits RO mount with zero setacl', () {
      const extractor = CatalogSchemaExtractor();
      final details = CatalogAppDetailsDto(
        summary: const CatalogAppSummaryDto(
          name: 'immich',
          title: 'Immich',
          train: 'community',
        ),
        latestVersionKey: '1.0.0',
        questions: const [
          CatalogQuestionDto(
            variable: 'storage',
            label: 'Storage',
            type: 'dict',
            attrs: [
              CatalogQuestionDto(
                variable: 'data',
                label: 'Data Storage',
                type: 'dict',
                attrs: [
                  CatalogQuestionDto(
                    variable: 'type',
                    label: 'Type',
                    type: 'string',
                    defaultValue: 'ix_volume',
                  ),
                ],
              ),
              CatalogQuestionDto(
                variable: 'additional_storage',
                label: 'Additional Storage',
                type: 'list',
              ),
            ],
          ),
        ],
        defaultValues: const {
          'storage': {
            'data': {'type': 'ix_volume'},
            'additional_storage': <dynamic>[],
          },
        },
      );
      final plan = extractor.extract(details);
      final datasets = [protectedCorp, writablePhotos];

      // Primary RW slot pointing to protected CorpLegacy MUST be blocked
      final blockedPrimary = extractor.buildValues(
        plan: plan,
        appName: 'immich',
        storageHostPaths: const {'data': '/mnt/pro-vault/corp-legacy'},
        datasets: datasets,
      );
      expect(blockedPrimary.isValid, isFalse);
      expect(blockedPrimary.grantAclMountPaths, isEmpty);

      // Additional RW mount pointing to protected CorpLegacy MUST be blocked
      final blockedAddRw = extractor.buildValues(
        plan: plan,
        appName: 'immich',
        storageHostPaths: const {'data': '/mnt/tank/photos'},
        additionalMounts: const [
          CatalogAdditionalMount(
            hostPath: '/mnt/pro-vault/corp-legacy',
            mountPath: '/legacy',
            readOnly: false,
          ),
        ],
        datasets: datasets,
      );
      expect(blockedAddRw.isValid, isFalse);

      // Additional READ-ONLY mount on protected CorpLegacy succeeds with ZERO setacl on CorpLegacy
      final allowedAddRo = extractor.buildValues(
        plan: plan,
        appName: 'immich',
        storageHostPaths: const {'data': '/mnt/tank/photos'},
        additionalMounts: const [
          CatalogAdditionalMount(
            hostPath: '/mnt/pro-vault/corp-legacy',
            mountPath: '/legacy-ro',
            readOnly: true,
          ),
        ],
        datasets: datasets,
      );
      expect(allowedAddRo.isValid, isTrue);
      expect(allowedAddRo.grantAclMountPaths, ['/mnt/tank/photos']);
      expect(
        allowedAddRo.grantAclMountPaths,
        isNot(contains('/mnt/pro-vault/corp-legacy')),
      );
    });
  });
}
