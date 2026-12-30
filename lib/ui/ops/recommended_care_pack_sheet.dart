import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

/// Interactive One-Click Recommended Care Pack Sheet ("一键系统护航包").
///
/// Batches 4 set-and-forget maintenance configurations (Timezone/NTP/HTTPS,
/// Monthly Pool Scrub, All-SSD Auto-TRIM, Weekly Short + Monthly Long SMART
/// Self-Tests) behind a single transparent Dry-Run preview.
class RecommendedCarePackSheet extends StatefulWidget {
  const RecommendedCarePackSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 560,
      builder: (_) => const RecommendedCarePackSheet(),
    );
  }

  @override
  State<RecommendedCarePackSheet> createState() =>
      _RecommendedCarePackSheetState();
}

class _RecommendedCarePackSheetState extends State<RecommendedCarePackSheet> {
  static const _useCase = RecommendedCarePackUseCase();

  final Set<CarePackItemId> _selected = <CarePackItemId>{};
  bool _initializedSelection = false;
  bool _applying = false;

  Future<void> _applySelected(CarePackAssessment assessment) async {
    final plan = _useCase.buildExecutionPlan(
      assessment: assessment,
      selectedIds: _selected,
    );
    if (plan.steps.isEmpty) return;

    final opsVm = context.read<SystemOpsViewModel>();
    final netAutoVm = context.read<NetworkAndAutomationViewModel>();

    final ok = await PoolDeckActionRunner.of(context).runAction(context,
      plan: plan,
      action: () async {
        if (mounted) setState(() => _applying = true);
        try {
          if (_selected.contains(CarePackItemId.timezoneAndHttps)) {
            if (assessment.needsTimezoneUpdate || assessment.needsHttpsRedirect) {
              await opsVm.executeOperation(
                opsVm.repository.security.updateSystemGeneralOp(
                  payload: {
                    if (assessment.needsTimezoneUpdate)
                      'timezone': assessment.recommendedTimezone,
                    if (assessment.needsHttpsRedirect) 'ui_httpsredirect': true,
                  },
                ),
                reloadGeneral: true,
                refreshDashboard: true,
              );
            }
            if (assessment.needsNtpServer) {
              await opsVm.executeOperation(
                opsVm.repository.security.saveNtpServerOp(
                  payload: {
                    'address': assessment.recommendedNtpAddress,
                    'iburst': true,
                    'prefer': true,
                    'force': false,
                  },
                ),
                reloadGeneral: true,
              );
            }
          }
          if (_selected.contains(CarePackItemId.poolScrub)) {
            for (final pool in assessment.poolsNeedingScrub) {
              await opsVm.executeOperation(
                opsVm.repository.saveScrubTaskOp(
                  spec: _useCase.buildRecommendedScrubSpec(pool),
                ),
                refreshDashboard: true,
              );
            }
          }
          if (_selected.contains(CarePackItemId.ssdAutoTrim)) {
            for (final pool in assessment.poolsNeedingAutoTrim) {
              await opsVm.executeOperation(
                opsVm.repository.updatePoolAutoTrimOp(
                  pool: pool,
                  enable: true,
                ),
                refreshDashboard: true,
              );
            }
          }
          if (_selected.contains(CarePackItemId.smartSelfTests) &&
              assessment.needsSmartSchedules) {
            await netAutoVm.executeOperation(
              netAutoVm.repository.saveCronJobOp(
                payload: _useCase.buildRecommendedSmartPayload(
                  mode: SmartTestMode.short,
                ),
              ),
              reloadAutomation: true,
            );
            await netAutoVm.executeOperation(
              netAutoVm.repository.saveCronJobOp(
                payload: _useCase.buildRecommendedSmartPayload(
                  mode: SmartTestMode.long,
                ),
              ),
              reloadAutomation: true,
            );
          }
        } finally {
          if (mounted) setState(() => _applying = false);
        }
      },
      successMessage: AppLocalizations.of(context).opsRecommendedCarePackAppliedAuto,
    );
    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  List<String> _requiredMethodsForItem(
    CarePackAssessment assessment,
    CarePackItemId id,
  ) =>
      switch (id) {
        CarePackItemId.timezoneAndHttps => [
            if (assessment.needsTimezoneUpdate || assessment.needsHttpsRedirect)
              'system.general.update',
            if (assessment.needsNtpServer) 'system.ntpserver.create',
          ],
        CarePackItemId.poolScrub => const ['pool.scrub.create'],
        CarePackItemId.ssdAutoTrim => const ['pool.update'],
        CarePackItemId.smartSelfTests => const ['cronjob.create'],
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final dash = context.watch<DashboardViewModel>();
    final opsVm = context.watch<SystemOpsViewModel>();
    final netAutoVm = context.watch<NetworkAndAutomationViewModel>();
    final snap = dash.snapshot;

    if (snap == null) {
      return SessionScopedLoader<SystemOpsViewModel>(
        shouldLoad: (v) => !v.generalLoaded && !v.loadingGeneral,
        onLoad: (_, v) => unawaited(v.loadGeneralAndKeys()),
        child: SessionScopedLoader<NetworkAndAutomationViewModel>(
          shouldLoad: (v) => !v.automationLoaded && !v.loadingAutomation,
          onLoad: (_, v) => unawaited(v.loadAutomation()),
          child: const SizedBox.shrink(),
        ),
      );
    }

    final assessment = _useCase.assess(
      snapshot: snap,
      generalConfig: opsVm.generalConfig,
      ntpServers: opsVm.ntpServers,
      cronJobs: netAutoVm.cronJobs,
      preferChinaRegion: Localizations.localeOf(context).languageCode == 'zh',
    );

    if (!_initializedSelection &&
        (opsVm.generalLoaded || netAutoVm.automationLoaded || !opsVm.loadingGeneral)) {
      _initializedSelection = true;
      for (final item in assessment.pendingItems) {
        _selected.add(item.id);
      }
    }

    final policy = SessionAccessPolicy.of(context);
    final pendingMethods = <String>{
      for (final item in assessment.pendingItems)
        ..._requiredMethodsForItem(assessment, item.id),
    };
    final sheetRequiredMethods = pendingMethods.isNotEmpty
        ? pendingMethods.toList(growable: false)
        : const ['system.general.update', 'pool.scrub.create'];
    final selectedPending = assessment.pendingItems
        .where((item) => _selected.contains(item.id))
        .toList(growable: false);
    final selectedMethods = <String>{
      for (final item in selectedPending)
        ..._requiredMethodsForItem(assessment, item.id),
    };

    final canSubmit = !_applying &&
        selectedPending.isNotEmpty &&
        policy.canWrite(selectedMethods);

    return SessionScopedLoader<SystemOpsViewModel>(
      shouldLoad: (v) => !v.generalLoaded && !v.loadingGeneral,
      onLoad: (_, v) => unawaited(v.loadGeneralAndKeys()),
      child: SessionScopedLoader<NetworkAndAutomationViewModel>(
        shouldLoad: (v) => !v.automationLoaded && !v.loadingAutomation,
        onLoad: (_, v) => unawaited(v.loadAutomation()),
        child: PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).opsOneClickRecommendedCarePack,
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods: sheetRequiredMethods,
      subtitle: AppLocalizations.of(context).opsApply4SetAndForget,
      icon: Icons.health_and_safety_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).opsClose),
        ),
        if (!assessment.isFullyCovered)
          FilledButton.icon(
            key: const Key('care_pack_apply_btn'),
            onPressed: canSubmit ? () => _applySelected(assessment) : null,
            icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
            label: Text(
              AppLocalizations.of(context).opsPreviewApply((_selected.length).toString()),
            ),
          ),
      ],
      body: Column(
        key: const Key('recommended_care_pack_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (assessment.isFullyCovered)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: colors.healthyContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.healthy.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_rounded, color: colors.healthy, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).opsAll4CoreMaintenanceSafeguards,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final item in assessment.items)
            _buildCarePackItemTile(
              context,
              theme: theme,
              colors: colors,
              assessment: assessment,
              item: item,
              canMutate: policy.canWrite(
                _requiredMethodsForItem(assessment, item.id),
              ),
            ),
        ],
      ),
      ),
      ),
    );
  }

  Widget _buildCarePackItemTile(
    BuildContext context, {
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required CarePackAssessment assessment,
    required CarePackRecommendation item,
    required bool canMutate,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: item.alreadyConfigured
            ? colors.healthyContainer.withValues(alpha: 0.28)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: item.alreadyConfigured
              ? colors.healthy.withValues(alpha: 0.35)
              : colors.cardBorder,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: CheckboxListTile(
          key: Key('care_pack_item_${item.id.name}'),
          value: item.alreadyConfigured || _selected.contains(item.id),
          onChanged: (item.alreadyConfigured || !canMutate)
              ? null
              : (v) => setState(() {
                    if (v == true) {
                      _selected.add(item.id);
                    } else {
                      _selected.remove(item.id);
                    }
                  }),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  AppLocalizations.of(context).resolveMessage(item.titleMessage),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              SoftBadgePill(
                label: item.alreadyConfigured
                    ? (AppLocalizations.of(context).opsStatusActive)
                    : (AppLocalizations.of(context).opsRecommended),
                color: item.alreadyConfigured ? colors.healthy : colors.attention,
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              AppLocalizations.of(context).resolveMessage(item.detailMessage),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
