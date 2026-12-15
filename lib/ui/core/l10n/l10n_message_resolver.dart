import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/config_audit_l10n_resolver.dart';
import 'package:pooldeck/ui/core/l10n/domain_model_l10n_resolver.dart';
import 'package:pooldeck/ui/core/l10n/ops_plan_l10n_resolver.dart';
import 'package:pooldeck/ui/core/l10n/storage_plan_l10n_resolver.dart';
import 'package:pooldeck/ui/core/l10n/use_case_plan_l10n_resolver.dart';

export 'package:pooldeck/ui/core/l10n/wire_status_l10n_resolver.dart';

/// Exhaustive Dart 3 resolver translating pure-Dart [LocalizedMessage] tokens,
/// [ExecutionPlan]s, [ConfigDiffItem]s, and [PoolSummary] topology descriptors
/// directly against generated [AppLocalizations] (`app_en.arb` / `app_zh.arb`).
extension PoolDeckL10nResolver on AppLocalizations {
  /// Resolves a single pure-Dart [LocalizedMessage] via exhaustive switch over
  /// the sealed [L10nKey] hierarchy.
  String resolveMessage(LocalizedMessage msg) {
    final key = msg.key;
    if (key == null) return msg.literalText ?? '';
    return switch (key) {
      DomainModelL10nKey k => resolveDomainModelL10n(this, k, msg.args),
      ConfigAuditL10nKey k => resolveConfigAuditL10n(this, k, msg.args),
      UseCasePlanL10nKey k => resolveUseCasePlanL10n(this, k, msg.args),
      OpsPlanL10nKey k => resolveOpsPlanL10n(this, k, msg.args),
      StoragePlanL10nKey k => resolveStoragePlanL10n(this, k, msg.args),
    };
  }

  /// Resolves a list of pure-Dart [LocalizedMessage]s.
  List<String> resolveMessages(List<LocalizedMessage> messages) {
    return messages.map(resolveMessage).toList(growable: false);
  }

  /// Resolves an [ExecutionPlan] using its typed [LocalizedMessage] fields
  /// (zero regex translation). Falls back to canonical English strings only for
  /// ad-hoc plans that did not supply a message token.
  ExecutionPlan resolvePlan(ExecutionPlan plan) {
    return ExecutionPlan(
      title: plan.titleMessage != null
          ? resolveMessage(plan.titleMessage!)
          : plan.title,
      summary: plan.summaryMessage != null
          ? resolveMessage(plan.summaryMessage!)
          : plan.summary,
      titleMessage: plan.titleMessage,
      summaryMessage: plan.summaryMessage,
      warnings: plan.warningMessages.isNotEmpty
          ? plan.warningMessages.map(resolveMessage).toList(growable: false)
          : plan.warnings,
      warningMessages: plan.warningMessages,
      steps: plan.steps
          .map(
            (s) => ExecutionStep(
              plainTitle: s.plainTitleMessage != null
                  ? resolveMessage(s.plainTitleMessage!)
                  : s.plainTitle,
              plainTitleMessage: s.plainTitleMessage,
              rpcMethod: s.rpcMethod,
              rpcParamsPreview: s.rpcParamsPreview,
              isDestructive: s.isDestructive,
              isJob: s.isJob,
            ),
          )
          .toList(growable: false),
    );
  }

  /// Resolves a [ConfigDiffItem]'s title, summary, before/after, and details.
  ConfigDiffItem resolveConfigDiffItem(ConfigDiffItem item) {
    return ConfigDiffItem(
      section: item.section,
      domain: item.domain,
      targetKey: item.targetKey,
      title: item.titleMessage != null
          ? resolveMessage(item.titleMessage!)
          : item.title,
      changeType: item.changeType,
      summaryValue: item.summaryMessage != null
          ? resolveMessage(item.summaryMessage!)
          : item.summaryValue,
      details: item.detailMessages.isNotEmpty
          ? item.detailMessages.map(resolveMessage).toList(growable: false)
          : item.details,
      beforeValue: item.beforeMessage != null
          ? resolveMessage(item.beforeMessage!)
          : item.beforeValue,
      afterValue: item.afterMessage != null
          ? resolveMessage(item.afterMessage!)
          : item.afterValue,
      titleMessage: item.titleMessage,
      summaryMessage: item.summaryMessage,
      detailMessages: item.detailMessages,
      beforeMessage: item.beforeMessage,
      afterMessage: item.afterMessage,
      recommendedRoute: item.recommendedRoute,
      nativeWebUiPath: item.nativeWebUiPath,
    );
  }

  /// Resolves a [PoolSummary]'s friendly topology descriptor (plus extras).
  String resolvePoolTopology(
    PoolSummary pool, {
    bool showTechnical = false,
  }) {
    final parts = pool
        .topologyFriendlyMessages(showTechnical: showTechnical)
        .map(resolveMessage)
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) return pool.topologyPlainLabel;
    return parts.join(' ');
  }

  /// Formats a shareable [FamilyConnectionCard] in the active ARB locale.
  String formatFamilyConnectionCard(FamilyConnectionCard card) {
    final userHint = (card.suggestedUsername != null &&
            card.suggestedUsername!.trim().isNotEmpty)
        ? card.suggestedUsername!.trim()
        : familyCardDefaultUserHint;
    final lanHost = card.lanHost;
    final remoteHost = card.remoteHost;
    final buffer = StringBuffer()
      ..writeln(familyCardHeaderShare(card.shareName))
      ..writeln(familyCardHeaderAccount(userHint))
      ..writeln('')
      ..writeln(familyCardSectionLan)
      ..writeln(familyCardLineWinLan(card.windowsPath))
      ..writeln(familyCardLineMacLan(card.macOsUri))
      ..writeln(familyCardLineIosLan(card.macOsUri))
      ..writeln(familyCardLineAndroidLan(lanHost, card.shareName));
    if (card.remoteWindowsPath != null &&
        card.remoteMacOsUri != null &&
        remoteHost != null) {
      buffer
        ..writeln('')
        ..writeln(familyCardSectionRemote)
        ..writeln(familyCardLineWinRemote(card.remoteWindowsPath!))
        ..writeln(familyCardLineMacRemote(card.remoteMacOsUri!))
        ..writeln(familyCardLineAndroidRemote(remoteHost, card.shareName));
    }
    return buffer.toString().trimRight();
  }
}
