import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';

/// Supported `smartctl -t <mode>` drive self-test types.
enum SmartTestMode {
  short,
  long,
  conveyance;

  String get cliArg => name; // short, long, conveyance
  String get tagCode => name.toUpperCase(); // SHORT, LONG, CONVEYANCE
  bool get supportsNvme => this != SmartTestMode.conveyance;

  String localizedTitle({required bool isZh}) => switch (this) {
        SmartTestMode.short => isZh ? '短检 (Short)' : 'Short Self-Test',
        SmartTestMode.long => isZh ? '长检 (Long)' : 'Long Self-Test',
        SmartTestMode.conveyance =>
          isZh ? '运输检测 (Conveyance)' : 'Conveyance Test',
      };

  String localizedBadge({required bool isZh}) => switch (this) {
        SmartTestMode.short => isZh ? '短检 SHORT' : 'SHORT',
        SmartTestMode.long => isZh ? '长检 LONG' : 'LONG',
        SmartTestMode.conveyance => isZh ? '运输 CONVEYANCE' : 'CONVEYANCE',
      };

  String localizedDescription({required bool isZh}) => switch (this) {
        SmartTestMode.short => isZh
            ? '耗时约 2~5 分钟，快速检测电路、磁头与关键扇区，推荐每周自动执行。'
            : '2–5 minutes. Quick electrical & mechanical health check; recommended weekly.',
        SmartTestMode.long => isZh
            ? '耗时数小时，逐扇区全盘深度扫描潜伏坏道，推荐每月执行（建议错开 Scrub 日期）。'
            : 'Hours-long full surface scan for latent bad sectors; recommended monthly offset from Scrub.',
        SmartTestMode.conveyance => isZh
            ? '耗时约 5~15 分钟，专用于新购或快递到手的 ATA/SATA 机械硬盘开箱验盘（自动跳过 NVMe/USB）。'
            : '5–15 minutes. Detects shipping damage on new ATA/SATA HDDs (automatically skips NVMe/USB).',
      };
}

/// Which physical drives a scheduled S.M.A.R.T. self-test targets.
enum SmartTestTargetScope {
  allDisks,
  allHddOnly,
  selectedSerials;

  String localizedLabel({required bool isZh}) => switch (this) {
        SmartTestTargetScope.allDisks =>
          isZh ? '全部兼容硬盘（排除 USB）' : 'All compatible drives (excl. USB)',
        SmartTestTargetScope.allHddOnly =>
          isZh ? '仅机械硬盘 (HDD，自动跳过 SSD/NVMe)' : 'Mechanical HDDs only (skip SSD/NVMe)',
        SmartTestTargetScope.selectedSerials =>
          isZh ? '按序列号精准指定盘位（无视盘符漂移）' : 'Specific drives by serial (drift-proof)',
      };
}

/// First-class S.M.A.R.T. Self-Test schedule mapped 1:1 onto an official
/// TrueNAS Cron Job (`cronjob.*`), including auto-detection of legacy tasks
/// migrated by TrueNAS 25.10 during upgrade.
class SmartTestTaskDto {
  const SmartTestTaskDto({
    required this.cronJob,
    required this.mode,
    required this.scope,
    this.selectedSerials = const [],
    this.customLabel = '',
    this.isLegacyMigrated = false,
  });

  final CronJobFullDto cronJob;
  final SmartTestMode mode;
  final SmartTestTargetScope scope;
  final List<String> selectedSerials;
  final String customLabel;
  final bool isLegacyMigrated;

  int get id => cronJob.id;
  bool get enabled => cronJob.enabled;
  CronScheduleDto get schedule => cronJob.schedule;
  String get command => cronJob.command;

  String displayTitle({required bool isZh}) {
    if (customLabel.trim().isNotEmpty) return customLabel.trim();
    return mode.localizedTitle(isZh: isZh);
  }

  String targetSummary({required bool isZh}) {
    switch (scope) {
      case SmartTestTargetScope.allDisks:
        return isZh ? '全部兼容盘' : 'All compatible disks';
      case SmartTestTargetScope.allHddOnly:
        return isZh ? '仅机械硬盘 (HDD)' : 'HDDs only';
      case SmartTestTargetScope.selectedSerials:
        if (selectedSerials.isEmpty) {
          return isZh ? '指定盘位' : 'Selected disks';
        }
        final tail = selectedSerials.map((s) => s.length > 6 ? '…${s.substring(s.length - 6)}' : s).join(', ');
        return isZh
            ? '${selectedSerials.length} 块盘 ($tail)'
            : '${selectedSerials.length} drive(s) ($tail)';
    }
  }
}
