import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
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
    required this.titleZh,
    required this.titleEn,
    required this.detailZh,
    required this.detailEn,
    required this.alreadyConfigured,
    this.targetPoolIds = const [],
    this.targetPoolNames = const [],
  });

  final CarePackItemId id;
  final String titleZh;
  final String titleEn;
  final String detailZh;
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
/// ("配一次、管三年" set-and-forget baseline maintenance):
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
    required bool isZh,
    String? localTimezone,
  }) {
    final targetTz = (localTimezone != null && localTimezone.trim().isNotEmpty)
        ? localTimezone.trim()
        : (isZh ? 'Asia/Shanghai' : 'UTC');
    final targetNtp = isZh ? 'ntp.aliyun.com' : 'time.cloudflare.com';

    final needsTz = generalConfig.timezone.trim().isEmpty ||
        (generalConfig.timezone.trim() == 'UTC' && targetTz != 'UTC');
    final needsHttps = !generalConfig.uiHttpsRedirect;
    final needsNtp = ntpServers.isEmpty;
    final generalDone = !needsTz && !needsHttps && !needsNtp;

    final poolsNeedingScrub = <PoolDto>[];
    final poolsNeedingTrim = <PoolDto>[];
    for (final summary in snapshot.pools) {
      final pool = summary.dto;
      final existingScrub = snapshot.scrubTaskForPool(pool.name);
      if (existingScrub == null || !existingScrub.enabled) {
        poolsNeedingScrub.add(pool);
      }
      final memberDisks = snapshot.physicalDisks
          .where((d) => d.pool == pool.name)
          .toList(growable: false);
      final isAllSsd = memberDisks.isNotEmpty &&
          memberDisks.every((d) => d.type.toUpperCase() == 'SSD');
      if (isAllSsd && pool.autoTrim.toUpperCase() != 'ON') {
        poolsNeedingTrim.add(pool);
      }
    }

    final smartTasks = _smartUc.extractSmartTasks(cronJobs);
    final needsSmart =
        snapshot.physicalDisks.isNotEmpty && smartTasks.where((t) => t.enabled).isEmpty;

    final items = <CarePackRecommendation>[
      CarePackRecommendation(
        id: CarePackItemId.timezoneAndHttps,
        titleZh: '时区校时与 HTTPS 强制加密',
        titleEn: 'Timezone, NTP & Force HTTPS',
        detailZh: generalDone
            ? '已配置时区 ${generalConfig.timezone}、NTP 校时与强制 HTTPS 跳转'
            : '自动同步时区（$targetTz）、校时服务器（$targetNtp）并开启管理端强制 HTTPS 加密',
        detailEn: generalDone
            ? 'Timezone (${generalConfig.timezone}), NTP & Force HTTPS are active'
            : 'Set timezone ($targetTz), NTP ($targetNtp) & enforce WebUI HTTPS redirect',
        alreadyConfigured: generalDone,
      ),
      CarePackRecommendation(
        id: CarePackItemId.poolScrub,
        titleZh: '存储池月度数据健康校验',
        titleEn: 'Monthly Pool Data Integrity Scrub',
        detailZh: poolsNeedingScrub.isEmpty
            ? '全部存储池均已开启定期自动校验'
            : '为 ${poolsNeedingScrub.map((p) => p.name).join("、")} 开启每月 1 日凌晨自动静默校验，防静默数据损坏',
        detailEn: poolsNeedingScrub.isEmpty
            ? 'All storage pools have scheduled integrity scrubs enabled'
            : 'Schedule monthly Scrub (1st at 02:00) for ${poolsNeedingScrub.map((p) => p.name).join(", ")}',
        alreadyConfigured: poolsNeedingScrub.isEmpty,
        targetPoolIds: poolsNeedingScrub.map((p) => p.id).toList(growable: false),
        targetPoolNames:
            poolsNeedingScrub.map((p) => p.name).toList(growable: false),
      ),
      CarePackRecommendation(
        id: CarePackItemId.ssdAutoTrim,
        titleZh: '固态硬盘池自动性能优化 (Auto-TRIM)',
        titleEn: 'All-SSD Pool Auto-TRIM Optimization',
        detailZh: poolsNeedingTrim.isEmpty
            ? '全固态存储池已就绪（或当前为机械盘池无需开启）'
            : '为全固态池 ${poolsNeedingTrim.map((p) => p.name).join("、")} 开启 Auto-TRIM 延长闪存寿命',
        detailEn: poolsNeedingTrim.isEmpty
            ? 'All SSD pools already have Auto-TRIM enabled (or HDD pools detected)'
            : 'Enable Auto-TRIM on all-SSD pool(s): ${poolsNeedingTrim.map((p) => p.name).join(", ")}',
        alreadyConfigured: poolsNeedingTrim.isEmpty,
        targetPoolIds: poolsNeedingTrim.map((p) => p.id).toList(growable: false),
        targetPoolNames:
            poolsNeedingTrim.map((p) => p.name).toList(growable: false),
      ),
      CarePackRecommendation(
        id: CarePackItemId.smartSelfTests,
        titleZh: '硬盘定期体检（每周快检 + 每月深检）',
        titleEn: 'Scheduled Disk Self-Tests (Weekly Short + Monthly Long)',
        detailZh: needsSmart
            ? '通过官方定时任务与 smartctl 按序列号每周日快检、每月 15 日错峰深检，提前发现坏道'
            : '已配置 ${smartTasks.length} 项定时硬盘体检计划',
        detailEn: needsSmart
            ? 'Schedule serial-pinned weekly Short & monthly Long SMART tests (offset from Scrub)'
            : '${smartTasks.length} scheduled S.M.A.R.T. self-test(s) active',
        alreadyConfigured: !needsSmart,
      ),
    ];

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

  /// Builds a single transparent [ExecutionPlan] summarizing all selected
  /// care-pack actions across official verified TrueNAS RPCs.
  ExecutionPlan buildExecutionPlan({
    required CarePackAssessment assessment,
    required Set<CarePackItemId> selectedIds,
    required bool isZh,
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
            plainTitle: isZh
                ? '同步系统时区（${assessment.recommendedTimezone}）并强制管理端 HTTPS 加密'
                : 'Apply system timezone (${assessment.recommendedTimezone}) & enforce HTTPS redirect',
            rpcMethod: 'system.general.update',
            rpcParamsPreview: [patch],
          ),
        );
      }
      if (assessment.needsNtpServer) {
        steps.add(
          ExecutionStep(
            plainTitle: isZh
                ? '添加推荐 NTP 自动校时服务器：${assessment.recommendedNtpAddress}'
                : 'Add recommended NTP time server: ${assessment.recommendedNtpAddress}',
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
            plainTitle: isZh
                ? '为存储池「${pool.name}」开启每月 1 日 02:00 自动数据健康校验'
                : 'Enable monthly data integrity Scrub (1st 02:00) for pool "${pool.name}"',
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
            plainTitle: isZh
                ? '为全固态池「${pool.name}」开启自动 TRIM 优化'
                : 'Enable Auto-TRIM for all-SSD pool "${pool.name}"',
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
        isZh: isZh,
      );
      final longPayload = buildRecommendedSmartPayload(
        mode: SmartTestMode.long,
        isZh: isZh,
      );
      steps.add(
        ExecutionStep(
          plainTitle: isZh
              ? '创建每周日 02:00 硬盘快速自检（S.M.A.R.T. Short）'
              : 'Schedule weekly Sunday 02:00 Quick Disk Self-Test (SMART Short)',
          rpcMethod: 'cronjob.create',
          rpcParamsPreview: [shortPayload],
        ),
      );
      steps.add(
        ExecutionStep(
          plainTitle: isZh
              ? '创建每月 15 日 03:00 硬盘深度全检（S.M.A.R.T. Long，避开月初校验）'
              : 'Schedule monthly 15th 03:00 Deep Disk Self-Test (SMART Long)',
          rpcMethod: 'cronjob.create',
          rpcParamsPreview: [longPayload],
        ),
      );
    }

    return ExecutionPlan(
      title: isZh ? '一键开启推荐系统护航包' : 'Apply Recommended Care Pack',
      summary: isZh
          ? '将一次性配置 ${steps.length} 项低频自动养护策略（配完后静默自动运行，日常无需手动操心）。'
          : 'Applies ${steps.length} set-and-forget maintenance safeguard(s) via official TrueNAS APIs.',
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
    required bool isZh,
  }) =>
      _smartUc.buildCronPayload(
        mode: mode,
        scope: SmartTestTargetScope.allDisks,
        schedule: _smartUc.recommendSchedule(mode),
        customLabel: mode == SmartTestMode.short
            ? (isZh ? '每周快速体检' : 'Weekly Quick Self-Test')
            : (isZh ? '每月深度全检' : 'Monthly Deep Self-Test'),
        enabled: true,
        hideStdout: true,
        hideStderr: false,
      );
}
