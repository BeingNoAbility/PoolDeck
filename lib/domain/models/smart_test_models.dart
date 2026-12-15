import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Supported `smartctl -t <mode>` drive self-test types.
enum SmartTestMode {
  short,
  long,
  conveyance;

  String get cliArg => name; // short, long, conveyance
  String get tagCode => name.toUpperCase(); // SHORT, LONG, CONVEYANCE
  bool get supportsNvme => this != SmartTestMode.conveyance;

  LocalizedMessage get titleMessage => switch (this) {
        SmartTestMode.short =>
          const LocalizedMessage(DomainModelL10nKey.smartModeShortTitle),
        SmartTestMode.long =>
          const LocalizedMessage(DomainModelL10nKey.smartModeLongTitle),
        SmartTestMode.conveyance =>
          const LocalizedMessage(DomainModelL10nKey.smartModeConveyanceTitle),
      };

  LocalizedMessage get badgeMessage => switch (this) {
        SmartTestMode.short =>
          const LocalizedMessage(DomainModelL10nKey.smartModeShortBadge),
        SmartTestMode.long =>
          const LocalizedMessage(DomainModelL10nKey.smartModeLongBadge),
        SmartTestMode.conveyance =>
          const LocalizedMessage(DomainModelL10nKey.smartModeConveyanceBadge),
      };

  LocalizedMessage get descriptionMessage => switch (this) {
        SmartTestMode.short =>
          const LocalizedMessage(DomainModelL10nKey.smartModeShortDesc),
        SmartTestMode.long =>
          const LocalizedMessage(DomainModelL10nKey.smartModeLongDesc),
        SmartTestMode.conveyance =>
          const LocalizedMessage(DomainModelL10nKey.smartModeConveyanceDesc),
      };
}

/// Which physical drives a scheduled S.M.A.R.T. self-test targets.
enum SmartTestTargetScope {
  allDisks,
  allHddOnly,
  selectedSerials;

  LocalizedMessage get labelMessage => switch (this) {
        SmartTestTargetScope.allDisks =>
          const LocalizedMessage(DomainModelL10nKey.smartScopeAllDisks),
        SmartTestTargetScope.allHddOnly =>
          const LocalizedMessage(DomainModelL10nKey.smartScopeAllHddOnly),
        SmartTestTargetScope.selectedSerials =>
          const LocalizedMessage(DomainModelL10nKey.smartScopeSelectedSerials),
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

  LocalizedMessage get displayTitleMessage {
    if (customLabel.trim().isNotEmpty) {
      return LocalizedMessage.literal(customLabel.trim());
    }
    return mode.titleMessage;
  }

  LocalizedMessage get targetSummaryMessage {
    switch (scope) {
      case SmartTestTargetScope.allDisks:
        return const LocalizedMessage(DomainModelL10nKey.smartTargetAllShort);
      case SmartTestTargetScope.allHddOnly:
        return const LocalizedMessage(DomainModelL10nKey.smartTargetHddShort);
      case SmartTestTargetScope.selectedSerials:
        if (selectedSerials.isEmpty) {
          return const LocalizedMessage(
            DomainModelL10nKey.smartTargetSelectedEmpty,
          );
        }
        final tail = selectedSerials
            .map((s) => s.length > 6 ? '…${s.substring(s.length - 6)}' : s)
            .join(', ');
        return LocalizedMessage(
          DomainModelL10nKey.smartTargetSelectedCount,
          {'p0': '${selectedSerials.length}', 'p1': tail},
        );
    }
  }
}
