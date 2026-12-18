import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';

enum CarePackItemId {
  timezoneAndHttps,
  poolScrub,
  ssdAutoTrim,
  smartSelfTests,
}

class CarePackRecommendation {
  const CarePackRecommendation({
    required this.id,
    required this.titleMessage,
    required this.detailMessage,
    required this.titleEn,
    required this.detailEn,
    required this.alreadyConfigured,
    this.targetPoolIds = const [],
    this.targetPoolNames = const [],
  });

  final CarePackItemId id;
  final LocalizedMessage titleMessage;
  final LocalizedMessage detailMessage;
  final String titleEn;
  final String detailEn;
  final bool alreadyConfigured;
  final List<int> targetPoolIds;
  final List<String> targetPoolNames;
}

class CarePackAssessment {
  const CarePackAssessment({
    required this.items,
    required this.recommendedTimezone,
    required this.recommendedNtpAddress,
    required this.needsTimezoneUpdate,
    required this.needsHttpsRedirect,
    required this.needsNtpServer,
    required this.poolsNeedingScrub,
    required this.poolsNeedingAutoTrim,
    required this.needsSmartSchedules,
  });

  final List<CarePackRecommendation> items;
  final String recommendedTimezone;
  final String recommendedNtpAddress;
  final bool needsTimezoneUpdate;
  final bool needsHttpsRedirect;
  final bool needsNtpServer;
  final List<PoolDto> poolsNeedingScrub;
  final List<PoolDto> poolsNeedingAutoTrim;
  final bool needsSmartSchedules;

  int get completedCount => items.where((i) => i.alreadyConfigured).length;
  int get totalCount => items.length;
  int get pendingCount => items.where((i) => !i.alreadyConfigured).length;
  bool get isFullyCovered => pendingCount == 0;

  List<CarePackRecommendation> get pendingItems =>
      items.where((i) => !i.alreadyConfigured).toList(growable: false);
}

/// Pure-Dart domain orchestrator for PoolDeck's One-Click Recommended Care Pack
/// (Set-and-forget baseline maintenance):
/// 1. Timezone + Recommended NTP + Force WebUI HTTPS Redirect
/// 2. Monthly ZFS Scrub on every storage pool missing a schedule
/// 3. SSD Auto-TRIM on all-SSD/NVMe pools
/// 4. Weekly Short + Monthly Long S.M.A.R.T. Disk Self-Tests (offset from Scrub)
class RecommendedCarePackUseCase {
  const RecommendedCarePackUseCase();

  static const _smartUc = SmartTestScheduleUseCase();

  CarePackAssessment assess({
    required DashboardSnapshot snapshot,
    required SystemGeneralConfigDto generalConfig,
    required List<NtpServerDto> ntpServers,
    required List<CronJobFullDto> cronJobs,
    required bool preferChinaRegion,
    String? localTimezone,
  }) {
    final targetTz = (localTimezone != null && localTimezone.trim().isNotEmpty)
        ? localTimezone.trim()
        : (preferChinaRegion ? 'Asia/Shanghai' : 'UTC');
    final targetNtp =
        preferChinaRegion ? 'ntp.aliyun.com' : 'time.cloudflare.com';

    final needsTz = generalConfig.timezone.trim().isEmpty ||
        (generalConfig.timezone.trim() == 'UTC' && targetTz != 'UTC');
    final needsHttps = !generalConfig.uiHttpsRedirect;
    final needsNtp = ntpServers.isEmpty;
    final generalDone = !needsTz && !needsHttps && !needsNtp;

    final poolFindings = _findPoolsNeedingMaintenance(snapshot);
    final poolsNeedingScrub = poolFindings.needingScrub;
    final poolsNeedingTrim = poolFindings.needingTrim;

    final smartTasks = _smartUc.extractSmartTasks(cronJobs);
    final needsSmart =
        snapshot.physicalDisks.isNotEmpty && smartTasks.where((t) => t.enabled).isEmpty;

    final items = _buildRecommendationItems(
      generalConfig: generalConfig,
      generalDone: generalDone,
      targetTz: targetTz,
      targetNtp: targetNtp,
      poolsNeedingScrub: poolsNeedingScrub,
      poolsNeedingTrim: poolsNeedingTrim,
      smartTaskCount: smartTasks.length,
      needsSmart: needsSmart,
    );

    return CarePackAssessment(
      items: List.unmodifiable(items),
      recommendedTimezone: targetTz,
      recommendedNtpAddress: targetNtp,
      needsTimezoneUpdate: needsTz,
      needsHttpsRedirect: needsHttps,
      needsNtpServer: needsNtp,
      poolsNeedingScrub: List.unmodifiable(poolsNeedingScrub),
      poolsNeedingAutoTrim: List.unmodifiable(poolsNeedingTrim),
      needsSmartSchedules: needsSmart,
    );
  }

  ({List<PoolDto> needingScrub, List<PoolDto> needingTrim})
      _findPoolsNeedingMaintenance(DashboardSnapshot snapshot) {
    final needingScrub = <PoolDto>[];
    final needingTrim = <PoolDto>[];
    for (final summary in snapshot.pools) {
      final pool = summary.dto;
      final existingScrub = snapshot.scrubTaskForPool(pool.name);
      if (existingScrub == null || !existingScrub.enabled) {
        needingScrub.add(pool);
      }
      final memberDisks = snapshot.physicalDisks
          .where((d) => d.pool == pool.name)
          .toList(growable: false);
      final isAllSsd = memberDisks.isNotEmpty &&
          memberDisks.every((d) => d.type.toUpperCase() == 'SSD');
      if (isAllSsd && pool.autoTrim.toUpperCase() != 'ON') {
        needingTrim.add(pool);
      }
    }
    return (needingScrub: needingScrub, needingTrim: needingTrim);
  }

  List<CarePackRecommendation> _buildRecommendationItems({
    required SystemGeneralConfigDto generalConfig,
    required bool generalDone,
    required String targetTz,
    required String targetNtp,
    required List<PoolDto> poolsNeedingScrub,
    required List<PoolDto> poolsNeedingTrim,
    required int smartTaskCount,
    required bool needsSmart,
  }) {
    final scrubNames = poolsNeedingScrub.map((p) => p.name).join(', ');
    final trimNames = poolsNeedingTrim.map((p) => p.name).join(', ');
    return [
      CarePackRecommendation(
        id: CarePackItemId.timezoneAndHttps,
        titleMessage: const LocalizedMessage(DomainModelL10nKey.carePackTzTitle),
        titleEn: 'Timezone, NTP & Force HTTPS',
        detailMessage: generalDone
            ? LocalizedMessage(
                DomainModelL10nKey.carePackTzDone,
                {'p0': generalConfig.timezone},
              )
            : LocalizedMessage(
                DomainModelL10nKey.carePackTzPending,
                {'p0': targetTz, 'p1': targetNtp},
              ),
        detailEn: generalDone
            ? 'Timezone (${generalConfig.timezone}), NTP & Force HTTPS are active'
            : 'Set timezone ($targetTz), NTP ($targetNtp) & enforce WebUI HTTPS redirect',
        alreadyConfigured: generalDone,
      ),
      CarePackRecommendation(
        id: CarePackItemId.poolScrub,
        titleMessage:
            const LocalizedMessage(DomainModelL10nKey.carePackScrubTitle),
        titleEn: 'Monthly Pool Data Integrity Scrub',
        detailMessage: poolsNeedingScrub.isEmpty
            ? const LocalizedMessage(DomainModelL10nKey.carePackScrubDone)
            : LocalizedMessage(
                DomainModelL10nKey.carePackScrubPending,
                {'p0': scrubNames},
              ),
        detailEn: poolsNeedingScrub.isEmpty
            ? 'All storage pools have scheduled integrity scrubs enabled'
            : 'Schedule monthly Scrub (1st at 02:00) for $scrubNames',
        alreadyConfigured: poolsNeedingScrub.isEmpty,
        targetPoolIds: poolsNeedingScrub.map((p) => p.id).toList(growable: false),
        targetPoolNames:
            poolsNeedingScrub.map((p) => p.name).toList(growable: false),
      ),
      CarePackRecommendation(
        id: CarePackItemId.ssdAutoTrim,
        titleMessage:
            const LocalizedMessage(DomainModelL10nKey.carePackTrimTitle),
        titleEn: 'All-SSD Pool Auto-TRIM Optimization',
        detailMessage: poolsNeedingTrim.isEmpty
            ? const LocalizedMessage(DomainModelL10nKey.carePackTrimDone)
            : LocalizedMessage(
                DomainModelL10nKey.carePackTrimPending,
                {'p0': trimNames},
              ),
        detailEn: poolsNeedingTrim.isEmpty
            ? 'All SSD pools already have Auto-TRIM enabled (or HDD pools detected)'
            : 'Enable Auto-TRIM on all-SSD pool(s): $trimNames',
        alreadyConfigured: poolsNeedingTrim.isEmpty,
        targetPoolIds: poolsNeedingTrim.map((p) => p.id).toList(growable: false),
        targetPoolNames:
            poolsNeedingTrim.map((p) => p.name).toList(growable: false),
      ),
      CarePackRecommendation(
        id: CarePackItemId.smartSelfTests,
        titleMessage:
            const LocalizedMessage(DomainModelL10nKey.carePackSmartTitle),
        titleEn: 'Scheduled Disk Self-Tests (Weekly Short + Monthly Long)',
        detailMessage: needsSmart
            ? const LocalizedMessage(DomainModelL10nKey.carePackSmartPending)
            : LocalizedMessage(
                DomainModelL10nKey.carePackSmartDone,
                {'p0': '$smartTaskCount'},
              ),
        detailEn: needsSmart
            ? 'Schedule serial-pinned weekly Short & monthly Long SMART tests (offset from Scrub)'
            : '$smartTaskCount scheduled S.M.A.R.T. self-test(s) active',
        alreadyConfigured: !needsSmart,
      ),
    ];
  }

  /// Builds a single transparent [ExecutionPlan] summarizing all selected
  /// care-pack actions across official verified TrueNAS RPCs.
  ExecutionPlan buildExecutionPlan({
    required CarePackAssessment assessment,
    required Set<CarePackItemId> selectedIds,
  }) {
    final steps = <ExecutionStep>[];

    if (selectedIds.contains(CarePackItemId.timezoneAndHttps)) {
      if (assessment.needsTimezoneUpdate || assessment.needsHttpsRedirect) {
        final patch = <String, dynamic>{
          if (assessment.needsTimezoneUpdate)
            'timezone': assessment.recommendedTimezone,
          if (assessment.needsHttpsRedirect) 'ui_httpsredirect': true,
        };
        steps.add(
          ExecutionStep(
            plainTitleMessage: LocalizedMessage(
              UseCasePlanL10nKey.ucPlanCarePackStepTz,
              {'p0': assessment.recommendedTimezone},
            ),
            rpcMethod: 'system.general.update',
            rpcParamsPreview: [patch],
          ),
        );
      }
      if (assessment.needsNtpServer) {
        steps.add(
          ExecutionStep(
            plainTitleMessage: LocalizedMessage(
              UseCasePlanL10nKey.ucPlanCarePackStepNtp,
              {'p0': assessment.recommendedNtpAddress},
            ),
            rpcMethod: 'system.ntpserver.create',
            rpcParamsPreview: [
              {
                'address': assessment.recommendedNtpAddress,
                'iburst': true,
                'prefer': true,
                'force': false,
              },
            ],
          ),
        );
      }
    }

    if (selectedIds.contains(CarePackItemId.poolScrub)) {
      for (final pool in assessment.poolsNeedingScrub) {
        final spec = buildRecommendedScrubSpec(pool);
        steps.add(
          ExecutionStep(
            plainTitleMessage: LocalizedMessage(
              UseCasePlanL10nKey.ucPlanCarePackStepScrub,
              {'p0': pool.name},
            ),
            rpcMethod: 'pool.scrub.create',
            rpcParamsPreview: [spec.toPayload(includePool: true)],
          ),
        );
      }
    }

    if (selectedIds.contains(CarePackItemId.ssdAutoTrim)) {
      for (final pool in assessment.poolsNeedingAutoTrim) {
        steps.add(
          ExecutionStep(
            plainTitleMessage: LocalizedMessage(
              UseCasePlanL10nKey.ucPlanCarePackStepTrim,
              {'p0': pool.name},
            ),
            rpcMethod: 'pool.update',
            rpcParamsPreview: [
              pool.id,
              {'autotrim': 'ON'},
            ],
          ),
        );
      }
    }

    if (selectedIds.contains(CarePackItemId.smartSelfTests) &&
        assessment.needsSmartSchedules) {
      final shortPayload = buildRecommendedSmartPayload(
        mode: SmartTestMode.short,
      );
      final longPayload = buildRecommendedSmartPayload(
        mode: SmartTestMode.long,
      );
      steps.add(
        ExecutionStep(
          plainTitleMessage: const LocalizedMessage(
            UseCasePlanL10nKey.ucPlanCarePackStepSmartShort,
          ),
          rpcMethod: 'cronjob.create',
          rpcParamsPreview: [shortPayload],
        ),
      );
      steps.add(
        ExecutionStep(
          plainTitleMessage: const LocalizedMessage(
            UseCasePlanL10nKey.ucPlanCarePackStepSmartLong,
          ),
          rpcMethod: 'cronjob.create',
          rpcParamsPreview: [longPayload],
        ),
      );
    }

    return ExecutionPlan(
      titleMessage: const LocalizedMessage(UseCasePlanL10nKey.ucPlanCarePackTitle),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanCarePackSummary,
        {'p0': '${steps.length}'},
      ),
      steps: List.unmodifiable(steps),
    );
  }

  ScrubScheduleSpec buildRecommendedScrubSpec(PoolDto pool) => ScrubScheduleSpec(
        poolId: pool.id,
        poolName: pool.name,
        thresholdDays: 35,
        enabled: true,
        minute: '00',
        hour: '02',
        dom: '1',
        month: '*',
        dow: '*',
        description: 'PoolDeck Monthly Integrity Scrub (${pool.name})',
      );

  Map<String, dynamic> buildRecommendedSmartPayload({
    required SmartTestMode mode,
  }) =>
      _smartUc.buildCronPayload(
        mode: mode,
        scope: SmartTestTargetScope.allDisks,
        schedule: _smartUc.recommendSchedule(mode),
        customLabel: mode == SmartTestMode.short
            ? 'Weekly Quick Self-Test'
            : 'Monthly Deep Self-Test',
        enabled: true,
        hideStdout: true,
        hideStderr: false,
      );
}
