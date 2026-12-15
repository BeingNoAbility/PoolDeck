import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/domain/use_cases/catalog_search_ranker.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/ui/core/catalog_category_presenter.dart';

void main() {
  group('CatalogSearchRanker — Relevance Ranking', () {
    test('ranks exact match "jellyfin" #1 ahead of 15+ alphabetically earlier apps mentioning Jellyfin', () {
      final apps = <CatalogSearchCandidate<String>>[
        for (var i = 0; i < 15; i++)
          CatalogSearchCandidate(
            payload: 'addon-${i.toString().padLeft(2, '0')}',
            identifier: 'addon-${i.toString().padLeft(2, '0')}',
            title: 'Addon Tool $i',
            subtitle: 'Helper companion for Jellyfin media server',
            category: 'media',
            isOfficial: true,
          ),
        const CatalogSearchCandidate(
          payload: 'jellyfin-vue',
          identifier: 'jellyfin-vue',
          title: 'Jellyfin Vue',
          subtitle: 'Modern web client for Jellyfin',
          category: 'media',
          isOfficial: true,
        ),
        const CatalogSearchCandidate(
          payload: 'jellyfin',
          identifier: 'jellyfin',
          title: 'Jellyfin',
          subtitle: 'Free Software Media System',
          category: 'media',
          isOfficial: true,
        ),
      ];

      final ranked = CatalogSearchRanker.rank(apps, 'jellyfin');
      expect(ranked.first, 'jellyfin');
      expect(ranked[1], 'jellyfin-vue');
      expect(ranked.length, 17);
    });

    test('supports localized Chinese category matching', () {
      final apps = [
        const CatalogSearchCandidate(
          payload: 'immich',
          identifier: 'immich',
          title: 'Immich',
          subtitle: 'Self-hosted photo backup',
          category: 'photos',
          localizedCategory: '相册影像',
          isOfficial: true,
        ),
        const CatalogSearchCandidate(
          payload: 'nginx',
          identifier: 'nginx',
          title: 'Nginx',
          subtitle: 'Web server',
          category: 'web',
          localizedCategory: '网页服务',
          isOfficial: true,
        ),
      ];
      final ranked = CatalogSearchRanker.rank(apps, '相册');
      expect(ranked, ['immich']);
    });
  });

  group('CatalogSchemaExtractor — Multi-Mount Additional Storage', () {
    test('compiles multiple additional_storage entries and rejects duplicate container paths', () {
      const extractor = CatalogSchemaExtractor();
      final details = CatalogAppDetailsDto(
        summary: const CatalogAppSummaryDto(
          name: 'jellyfin',
          title: 'Jellyfin',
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
                variable: 'additional_storage',
                label: 'Additional Storage',
                type: 'list',
              ),
            ],
          ),
        ],
        defaultValues: const {
          'storage': {'additional_storage': <dynamic>[]},
        },
      );
      final plan = extractor.extract(details);
      expect(plan.supportsAdditionalHostMount, isTrue);

      final ok = extractor.buildValues(
        plan: plan,
        appName: 'jellyfin',
        additionalMounts: const [
          CatalogAdditionalMount(
            hostPath: '/mnt/tank/movies',
            mountPath: '/media/movies',
            readOnly: true,
          ),
          CatalogAdditionalMount(
            hostPath: '/mnt/tank/photos',
            mountPath: '/media/photos',
            readOnly: false,
          ),
        ],
      );
      expect(ok.isValid, isTrue);
      final addList = (ok.values['storage'] as Map)['additional_storage'] as List;
      expect(addList.length, 2);
      // Only RW mount requests automatic UID 568 ACL grant
      expect(ok.grantAclMountPaths, ['/mnt/tank/photos']);

      final dup = extractor.buildValues(
        plan: plan,
        appName: 'jellyfin',
        additionalMounts: const [
          CatalogAdditionalMount(hostPath: '/mnt/tank/a', mountPath: '/media'),
          CatalogAdditionalMount(hostPath: '/mnt/tank/b', mountPath: '/media'),
        ],
      );
      expect(dup.isValid, isFalse);
      expect(dup.validationError, contains('Duplicate container mount path'));
    });
  });

  group('ComposeAdapterAndLinter — TrueNAS Reserved Port Guard', () {
    test('flags port 80 and 443 as reservedTrueNasPort and suggests 8080/8443', () {
      const linter = ComposeAdapterAndLinter();
      const yaml = '''
services:
  web:
    image: nginx:1.27-alpine
    ports:
      - "80:80"
      - "443:443"
''';
      final res = linter.analyze(yaml);
      expect(res.isValidYaml, isTrue);
      expect(res.portCandidates.length, 2);
      expect(res.portCandidates[0].hasConflict, isTrue);
      expect(res.portCandidates[0].suggestedPort, 8080);
      expect(res.portCandidates[1].hasConflict, isTrue);
      expect(res.portCandidates[1].suggestedPort, 8443);
      expect(
        res.risks.where((r) => r.code == ComposeRiskCode.reservedTrueNasPort).length,
        2,
      );
    });
  });

  group('CatalogCategoryPresenter — Pure-Local Bilingual Taxonomy', () {
    test('maps all 20 official TrueNAS 25.10 categories to localized ZH labels & distinct colors', () {
      const liveTrueNasCategories = [
        'ai',
        'authentication',
        'backup',
        'cameras',
        'custom',
        'database',
        'development',
        'financial',
        'fitness',
        'games',
        'health',
        'home-automation',
        'management',
        'media',
        'monitoring',
        'networking',
        'productivity',
        'security',
        'storage',
        'utilities',
      ];
      final l10nZh = AppLocalizationsZh();
      for (final cat in liveTrueNasCategories) {
        final zh = CatalogCategoryPresenter.localizedLabel(cat, l10nZh);
        expect(
          RegExp(r'[\u4E00-\u9FFF]').hasMatch(zh),
          isTrue,
          reason: 'TrueNAS category "$cat" must map to Chinese label, got "$zh"',
        );
      }
      expect(CatalogCategoryPresenter.localizedLabel('media', l10nZh), '影音娱乐');
      expect(CatalogCategoryPresenter.localizedLabel('authentication', l10nZh), '身份认证');
      expect(CatalogCategoryPresenter.localizedLabel('financial', l10nZh), '记账财务');
      expect(CatalogCategoryPresenter.localizedLabel('cameras', l10nZh), '安防监控');
      expect(
        CatalogCategoryPresenter.resolve('media').color,
        isNot(equals(CatalogCategoryPresenter.resolve('security').color)),
      );
    });
  });
}
