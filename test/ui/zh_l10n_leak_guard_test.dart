import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';

/// Permanent zero-English-leak & naming-contract gate (Root Cause #2 immunity).
///
/// Fails CI immediately if any new AuthFailureCode, ValidationFailureCode,
/// GuardrailReasonCode, ExecutionPlan, or clone-naming rule drifts out of sync
/// with Chinese localization or single-source naming markers.
void main() {
  const forbiddenZhLeaks = <String>[
    'Invalid administrator',
    'API key authentication rejected',
    'All existing data on',
    'Create RAIDZ',
    'Create MIRROR',
    'Create protected ZFS',
    'Apply Family Permission',
    'Publish SMB network',
    'Ensure Windows/Mac',
    'Enable daily Time-Machine',
    'Uses POSIX/Linux',
    'Pool name must start',
    'Use letters, numbers, spaces',
    'App name must be lowercase',
    'Weekday ',
    'Day 15 at',
  ];

  void assertNoZhLeak(String text, {required String context}) {
    for (final leak in forbiddenZhLeaks) {
      expect(
        text,
        isNot(contains(leak)),
        reason: 'English leak "$leak" found in ZH output for $context: $text',
      );
    }
    // Must contain at least one CJK character
    expect(
      RegExp(r'[\u4e00-\u9fff]').hasMatch(text),
      isTrue,
      reason: 'Expected Chinese characters in ZH output for $context: $text',
    );
  }

  final l10nZh = AppLocalizationsZh();

  test('All AuthFailureCode & ValidationFailureCode enum values localize cleanly to ZH', () {
    for (final code in AuthFailureCode.values) {
      final zh = l10nZh.resolveMessage(
        DomainMessageLocalizer.authFailureMessage(
          code,
          version: 'TrueNAS-24.10.2',
        ),
      );
      assertNoZhLeak(zh, context: 'AuthFailureCode.$code');
    }

    for (final code in ValidationFailureCode.values) {
      final zh = l10nZh.resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          code,
          detail: 'FamilyPhotos',
        ),
      );
      assertNoZhLeak(zh, context: 'ValidationFailureCode.$code');
    }
  });

  test('Connection error classifier maps invalid creds & TrueNAS 24.10 unsupported version', () {
    final wrongPass = l10nZh.localizeConnectionError(
      'TrueNasAuthException: Invalid administrator credentials.',
    );
    assertNoZhLeak(wrongPass, context: 'wrongPass');
    expect(wrongPass, contains('账号或密码不正确'));

    final oldVersion = l10nZh.localizeConnectionError(
      'TrueNasUnsupportedVersionException: TrueNAS version 24.10.2 does not expose a compatible 25.10+ JSON-RPC interface',
    );
    assertNoZhLeak(oldVersion, context: 'oldVersion');
    expect(oldVersion, contains('24.10.2'));
    expect(oldVersion, contains('25.10'));

    final oldEndpoint = l10nZh.localizeConnectionError(
      'WebSocket handshake to wss://nas/api/current failed with HTTP 404',
    );
    assertNoZhLeak(oldEndpoint, context: 'oldEndpoint');
    expect(oldEndpoint, contains('25.10'));
  });

  test('All GuardrailReasonCode sealed subtypes localize exhaustively to ZH', () {
    const allCodes = <GuardrailReasonCode>[
      SpecialVdevReason(),
      DedupVdevReason(),
      DraidTopologyReason('DRAID1'),
      MixedDataVdevTypesReason(['MIRROR', 'RAIDZ1']),
      BlockZvolReason(),
      EncryptedLockedReason(),
      PosixAclReason(),
      ComplexAceCountReason(18),
      DenyAceReason(),
      CustomInheritanceFlagsReason(),
      ExternalDirectoryIdentityReason('CORP\\alice'),
      DirectoryServiceUidReason(100512),
      ExternalServiceGroupReason(568, isApps: true),
      ExternalServiceUserReason(568, isApps: true),
    ];

    for (final code in allCodes) {
      final zh = l10nZh.resolveMessage(code.toMessage());
      assertNoZhLeak(zh, context: '${code.runtimeType}');
    }
  });

  test('Pool creation, 4-in-1 Space creation, and Curated App plans have zero ZH leaks', () {
    const poolWizard = PoolWizardUseCase();
    final disks = [
      const DiskDto(
        name: 'sda',
        serial: 'S1',
        model: 'HDD',
        sizeBytes: 4 * 1024 * 1024 * 1024,
        identifier: '{serial}S1',
        type: 'HDD',
        isUnused: true,
      ),
      const DiskDto(
        name: 'sdb',
        serial: 'S2',
        model: 'HDD',
        sizeBytes: 8 * 1024 * 1024 * 1024,
        identifier: '{serial}S2',
        type: 'HDD',
        isUnused: true,
      ),
      const DiskDto(
        name: 'sdc',
        serial: 'S3',
        model: 'HDD',
        sizeBytes: 8 * 1024 * 1024 * 1024,
        identifier: '{serial}S3',
        type: 'HDD',
        isUnused: true,
      ),
    ];

    final poolPlan = l10nZh.resolvePlan(
      poolWizard.buildExecutionPlan(
        poolName: 'family-pool',
        selectedDisks: disks,
        profile: PoolRedundancyProfile.raidz1,
      ),
    );
    assertNoZhLeak(poolPlan.title, context: 'poolPlan.title');
    assertNoZhLeak(poolPlan.summary, context: 'poolPlan.summary');
    for (final w in poolPlan.warnings) {
      assertNoZhLeak(w, context: 'poolPlan.warning');
    }
    for (final s in poolPlan.steps) {
      assertNoZhLeak(s.plainTitle, context: 'poolPlan.step');
    }

    // Pool name validation error localization
    final poolChineseEst = poolWizard.calculate(
      poolName: '家庭相册',
      selectedDisks: disks,
      profile: PoolRedundancyProfile.raidz1,
    );
    expect(poolChineseEst.validationError, isNotNull);
    assertNoZhLeak(
      l10nZh.localizeValidationError(
        poolChineseEst.validationError!,
      ),
      context: 'poolChineseValidation',
    );

    // 4-in-1 Space creation plan
    const shareUseCase = ShareSpaceUseCase();
    final spacePlan = l10nZh.resolvePlan(
      shareUseCase.buildCreatePlan(
        const ShareSpaceRequest(
          poolName: 'family-pool',
          spaceName: 'FamilyPhotos',
          description: 'Family photos',
          accessByUid: {3000: FamilyAccessLevel.readWrite},
          enableDailySnapshots: true,
          snapshotRetentionDays: 14,
        ),
      ),
    );
    assertNoZhLeak(spacePlan.title, context: 'spacePlan.title');
    assertNoZhLeak(spacePlan.summary, context: 'spacePlan.summary');
    for (final s in spacePlan.steps) {
      assertNoZhLeak(s.plainTitle, context: 'spacePlan.step');
    }

    // Space Chinese name validation localization
    final spaceErr = shareUseCase.validate(
      const ShareSpaceRequest(
        poolName: 'family-pool',
        spaceName: '家庭照片',
        description: '',
        accessByUid: {},
      ),
    );
    expect(spaceErr, isNotNull);
    assertNoZhLeak(
      l10nZh.localizeValidationError(spaceErr!),
      context: 'spaceChineseValidation',
    );

    // Curated App client hints all localize cleanly
    for (final tmpl in CuratedAppsUseCase.catalog) {
      final hint = l10nZh.localizeCuratedClientHint(
        tmpl.id.name,
        tmpl.officialClientHint,
      );
      assertNoZhLeak(hint, context: 'curatedClientHint.${tmpl.id}');
    }

    // Scrub schedules localize cleanly
    assertNoZhLeak(
      l10nZh.formatScrubSchedule('Day 15 at 02:00'),
      context: 'scrub.day15',
    );
    assertNoZhLeak(
      l10nZh.formatScrubSchedule('Weekday 7 at 00:00'),
      context: 'scrub.weekday7',
    );
  });

  test('Single naming contract: Time Machine -restore- clone without SMB is always deletable', () {
    const tm = SnapshotTimeMachineUseCase();
    const shareUseCase = ShareSpaceUseCase();

    final cloneName = tm.generateSafeCloneDatasetName(
      SnapshotDto(
        id: 'tank/photos@manual-20261209-100000',
        dataset: 'tank/photos',
        snapshotName: 'manual-20261209-100000',
        createdAt: DateTime(2026, 12, 9, 10, 0, 0),
      ),
      now: DateTime(2026, 12, 9, 10, 5, 0),
    );
    expect(isPoolDeckRestoreCloneDatasetName(cloneName), isTrue);
    expect(isPoolDeckRestoreCloneDatasetName('tank/photos-other-20261209'), isFalse);

    final summary = DatasetSpaceSummary(
      dataset: DatasetDto(
        id: cloneName,
        name: cloneName,
        pool: 'tank',
        mountpoint: '/mnt/$cloneName',
        usedBytes: 1024,
        availableBytes: 1024 * 1024,
        aclType: 'POSIX',
        aclMode: 'PASSTHROUGH',
        comments: '', // No [PoolDeck] marker & no SMB share!
      ),
      smbShare: null,
      guardrail: GuardrailAssessment(
        status: GuardrailStatus.readOnlyProtected,
        reasonCodes: const [PosixAclReason()],
        reasons: [const PosixAclReason().toEnglish()],
        nativeWebUiUri: Uri.parse('https://127.0.0.1/datasets'),
      ),
    );
    expect(shareUseCase.canSafelyDeleteSpace(summary), isTrue);
  });

  test('v0.6 ComposeRiskCode, Catalog lifecycle plans, and Compose deploy plans have zero ZH leaks', () {
    for (final code in ComposeRiskCode.values) {
      final finding = ComposeRiskFinding(
        code: code,
        severity: ComposeRiskSeverity.high,
        serviceName: 'app',
        detail: '/etc',
      );
      assertNoZhLeak(
        l10nZh.resolveMessage(finding.titleMessage),
        context: 'ComposeRiskCode.$code.title',
      );
      assertNoZhLeak(
        l10nZh.resolveMessage(finding.descriptionMessage),
        context: 'ComposeRiskCode.$code.desc',
      );
    }

    const extractor = CatalogSchemaExtractor();
    final plans = [
      extractor.buildInstallPlan(
        summary: const CatalogAppSummaryDto(
          name: 'jellyfin',
          title: 'Jellyfin',
          train: 'community',
        ),
        built: const CatalogValuesBuildResult(
          appName: 'jellyfin',
          values: {},
          grantAclMountPaths: ['/mnt/tank/photos'],
        ),
        webPort: 30013,
      ),
      extractor.buildRollbackPlan(appName: 'jellyfin', targetVersion: '1.3.20'),
      extractor.buildConvertToCustomPlan('jellyfin'),
      extractor.buildPullImagesPlan(
        appName: 'jellyfin',
        outdatedImages: const [OutdatedAppImageDto(imageName: 'jellyfin/jellyfin:10.10.7')],
      ),
      const ComposeAdapterAndLinter().buildDeployPlan(
        adapted: const AdaptedComposeResult(
          isValid: true,
          sanitizedAppName: 'openlist',
          adaptedYaml: 'services:\n  app:\n    image: openlistteam/openlist:v4.0.0\n',
          grantAclMountPaths: ['/mnt/tank/photos'],
        ),
        displayTitle: 'OpenList',
      ),
    ];

    for (final rawPlan in plans) {
      final zh = l10nZh.resolvePlan(rawPlan);
      assertNoZhLeak(zh.title, context: 'v06Plan.title:${rawPlan.title}');
      assertNoZhLeak(zh.summary, context: 'v06Plan.summary:${rawPlan.title}');
      for (final w in zh.warnings) {
        assertNoZhLeak(w, context: 'v06Plan.warning:${rawPlan.title}');
      }
      for (final s in zh.steps) {
        assertNoZhLeak(s.plainTitle, context: 'v06Plan.step:${rawPlan.title}');
      }
    }
  });

  group('v0.6.1 Static Copy-Hygiene & Zero-Leak Gates', () {
    test('ARB localization files contain zero raw Markdown backticks', () {
      for (final path in const ['lib/l10n/app_zh.arb', 'lib/l10n/app_en.arb']) {
        final content = File(path).readAsStringSync();
        expect(
          content.contains('`'),
          isFalse,
          reason: 'Raw Markdown backtick found in $path — plain text widgets render backticks literally.',
        );
      }
    });

    test('lib/ui contains zero bare const Text(\'OK\') or hardcoded ①②③④ step numbers', () {
      final uiDir = Directory('lib/ui');
      final bareOk = RegExp(r"const\s+Text\s*\(\s*'OK'\s*\)");
      final circledNums = RegExp(r"['\x22][①②③④⑤]");
      for (final file in uiDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        final src = file.readAsStringSync();
        expect(
          bareOk.hasMatch(src),
          isFalse,
          reason: "Bare const Text('OK') found in ${file.path} — use localized Close/Done.",
        );
        expect(
          circledNums.hasMatch(src),
          isFalse,
          reason:
              'Hardcoded circled step number (①②③④) found in ${file.path} — compute sequential numbers dynamically so conditional sections never skip.',
        );
      }
    });

    test('All v0.6.1 job descriptions, update warnings & curated warnings localize to ZH', () {
      final jobZh = l10nZh.resolveJobProgressDescription(
        const TrueNasJobProgress(
          jobId: 1,
          method: 'share_space.create',
          state: 'SUCCESS',
          percent: 100,
          descriptionMessage: LocalizedMessage(
            DomainModelL10nKey.jobDescSpaceReady,
            {'p0': 'FamilyPhotos'},
          ),
        ),
      );
      assertNoZhLeak(jobZh, context: 'job.readySpace');
      expect(jobZh, contains('FamilyPhotos'));
      for (final msg in const [
        LocalizedMessage(DomainModelL10nKey.jobDescCreatingDataset, {'p0': 'tank/photos'}),
        LocalizedMessage(DomainModelL10nKey.jobDescApplyingPerms),
        LocalizedMessage(DomainModelL10nKey.jobDescPublishingSmb, {'p0': 'Photos'}),
        LocalizedMessage(DomainModelL10nKey.jobDescEnablingSmb),
        LocalizedMessage(DomainModelL10nKey.jobDescConfiguringSnaps),
        LocalizedMessage(DomainModelL10nKey.jobDescGrantingAcl, {'p0': '568', 'p1': '/mnt/tank/photos'}),
      ]) {
        assertNoZhLeak(
          l10nZh.resolveJobProgressDescription(
            TrueNasJobProgress(
              jobId: 1,
              method: 'test',
              state: 'RUNNING',
              percent: 50,
              descriptionMessage: msg,
            ),
          ),
          context: 'job.${msg.key}',
        );
      }

      final fbHint = l10nZh.localizeCuratedClientHint(
        'filebrowser',
        'fallback',
      );
      expect(fbHint, isNot(contains('下方')));

      final curated = const CuratedAppsUseCase();
      final built = curated.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'filebrowser',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8085,
        ),
      );
      final plan = curated.buildDeployAppPlan(
        template: curated.templateFor(CuratedAppId.filebrowser),
        built: built,
        dataMountPath: '/mnt/tank/photos',
        hostPort: 8085,
      );
      final zhPlan = l10nZh.resolvePlan(plan);
      for (final w in zhPlan.warnings) {
        assertNoZhLeak(w, context: 'filebrowser.warning');
        expect(w, isNot(contains('Mounted folder:')));
        expect(w, isNot(contains('Access port:')));
      }
    });
  });
}
