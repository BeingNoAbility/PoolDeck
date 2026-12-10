import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/storage/smart_self_tests_card.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<SystemOpsViewModel?>(context, listen: false)
          ?.loadGeneralAndKeys();
      Provider.of<NetworkAndAutomationViewModel?>(context, listen: false)
          ?.loadAutomation();
    });
  }

  Future<void> _applySelected(CarePackAssessment assessment) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = _useCase.buildExecutionPlan(
      assessment: assessment,
      selectedIds: _selected,
      isZh: isZh,
    );
    if (plan.steps.isEmpty) return;

    final opsVm = context.read<SystemOpsViewModel>();
    final netAutoVm = context.read<NetworkAndAutomationViewModel>();

    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        setState(() => _applying = true);
        try {
          if (_selected.contains(CarePackItemId.timezoneAndHttps)) {
            if (assessment.needsTimezoneUpdate || assessment.needsHttpsRedirect) {
              await opsVm.executeUpdateSystemGeneral({
                if (assessment.needsTimezoneUpdate)
                  'timezone': assessment.recommendedTimezone,
                if (assessment.needsHttpsRedirect) 'ui_httpsredirect': true,
              });
            }
            if (assessment.needsNtpServer) {
              await opsVm.executeSaveNtpServer(
                payload: {
                  'address': assessment.recommendedNtpAddress,
                  'iburst': true,
                  'prefer': true,
                  'force': false,
                },
              );
            }
          }
          if (_selected.contains(CarePackItemId.poolScrub)) {
            for (final pool in assessment.poolsNeedingScrub) {
              await opsVm.executeSaveScrubTask(
                spec: _useCase.buildRecommendedScrubSpec(pool),
              );
            }
          }
          if (_selected.contains(CarePackItemId.ssdAutoTrim)) {
            for (final pool in assessment.poolsNeedingAutoTrim) {
              await opsVm.executeUpdatePoolAutoTrim(
                poolId: pool.id,
                enable: true,
              );
            }
          }
          if (_selected.contains(CarePackItemId.smartSelfTests) &&
              assessment.needsSmartSchedules) {
            final okShort = await netAutoVm.saveCronJob(
              payload: _useCase.buildRecommendedSmartPayload(
                mode: SmartTestMode.short,
                isZh: isZh,
              ),
            );
            if (!okShort) {
              throw Exception(
                netAutoVm.lastActionError ?? 'Failed to save weekly SMART Short test schedule',
              );
            }
            final okLong = await netAutoVm.saveCronJob(
              payload: _useCase.buildRecommendedSmartPayload(
                mode: SmartTestMode.long,
                isZh: isZh,
              ),
            );
            if (!okLong) {
              throw Exception(
                netAutoVm.lastActionError ?? 'Failed to save monthly SMART Long test schedule',
              );
            }
          }
        } finally {
          if (mounted) setState(() => _applying = false);
        }
      },
      successMessage: isZh
          ? '一键系统护航已全部生效！以后将静默自动养护您的 NAS。'
          : 'Recommended Care Pack applied! Auto-maintenance is now active.',
    );
    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final dash = context.watch<DashboardViewModel>();
    final opsVm = context.watch<SystemOpsViewModel>();
    final netAutoVm = context.watch<NetworkAndAutomationViewModel>();
    final snap = dash.snapshot;

    if (snap == null) {
      return const SizedBox.shrink();
    }

    final assessment = _useCase.assess(
      snapshot: snap,
      generalConfig: opsVm.generalConfig,
      ntpServers: opsVm.ntpServers,
      cronJobs: netAutoVm.cronJobs,
      isZh: isZh,
    );

    if (!_initializedSelection &&
        (opsVm.generalLoaded || netAutoVm.automationLoaded || !opsVm.loadingGeneral)) {
      _initializedSelection = true;
      for (final item in assessment.pendingItems) {
        _selected.add(item.id);
      }
    }

    final canSubmit = !dash.isReadOnlySession &&
        !_applying &&
        _selected.any(
          (id) => assessment.pendingItems.any((item) => item.id == id),
        );

    return PoolDeckSheetScaffold(
      title: isZh ? '一键开启推荐系统护航包' : 'One-Click Recommended Care Pack',
      subtitle: isZh
          ? '将 4 项“配一次管三年”的自动养护与安全基线一次打通，日常静默护航'
          : 'Apply 4 set-and-forget maintenance & security baselines in one previewed batch',
      icon: Icons.health_and_safety_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '稍后再说' : 'Close'),
        ),
        if (!assessment.isFullyCovered)
          FilledButton.icon(
            key: const Key('care_pack_apply_btn'),
            onPressed: canSubmit ? () => _applySelected(assessment) : null,
            icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
            label: Text(
              isZh
                  ? '预览并一键开启 (${_selected.length})'
                  : 'Preview & Apply (${_selected.length})',
            ),
          ),
      ],
      body: Column(
        key: const Key('recommended_care_pack_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (dash.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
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
                      isZh
                          ? '全部 4 项基础自动养护均已就绪！您无需任何日常手动操作。'
                          : 'All 4 core maintenance safeguards are already active!',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final item in assessment.items) ...[
            Container(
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
                  onChanged: (item.alreadyConfigured || dash.isReadOnlySession)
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
                          isZh ? item.titleZh : item.titleEn,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      SoftBadgePill(
                        label: item.alreadyConfigured
                            ? (isZh ? '已开启' : 'Active')
                            : (isZh ? '推荐开启' : 'Recommended'),
                        color: item.alreadyConfigured
                            ? colors.healthy
                            : colors.attention,
                      ),
                    ],
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      isZh ? item.detailZh : item.detailEn,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          const SmartSelfTestsCard(),
        ],
      ),
    );
  }
}

/// Compact Overview prompt card offering the One-Click Care Pack once pools
/// exist and baseline safeguards still have gaps. Dismissible per session.
class RecommendedCarePackPromptCard extends StatelessWidget {
  const RecommendedCarePackPromptCard({super.key});

  static const _useCase = RecommendedCarePackUseCase();

  @override
  Widget build(BuildContext context) {
    final dash = context.watch<DashboardViewModel>();
    final opsVm = Provider.of<SystemOpsViewModel?>(context);
    final netAutoVm = Provider.of<NetworkAndAutomationViewModel?>(context);
    final prefs = context.watch<AppPreferencesViewModel>();
    final snap = dash.snapshot;
    if (snap == null || snap.pools.isEmpty || opsVm == null || netAutoVm == null) {
      return const SizedBox.shrink();
    }
    if (prefs.isSignpostDismissed('overview_care_pack')) {
      return const SizedBox.shrink();
    }

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final assessment = _useCase.assess(
      snapshot: snap,
      generalConfig: opsVm.generalConfig,
      ntpServers: opsVm.ntpServers,
      cronJobs: netAutoVm.cronJobs,
      isZh: isZh,
    );
    if (assessment.isFullyCovered) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Container(
      key: const Key('overview_care_pack_prompt'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colors.healthyContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.healthy.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SquircleIconBadge(
                icon: Icons.health_and_safety_rounded,
                color: colors.healthy,
                backgroundColor: colors.healthyContainer,
                size: 36,
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZh
                          ? '一键开启系统自动护航（还有 ${assessment.pendingCount} 项推荐未开启）'
                          : 'One-Click Auto-Care (${assessment.pendingCount} safeguard(s) recommended)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isZh
                          ? '一次配齐时区校时、HTTPS、月度数据校验、SSD 优化与定时硬盘体检，配完后静默运行'
                          : 'Set timezone, NTP, HTTPS, monthly Scrub, Auto-TRIM & SMART tests in one step',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.tonalIcon(
                key: const Key('overview_open_care_pack_btn'),
                onPressed: () => RecommendedCarePackSheet.show(context),
                icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                label: Text(isZh ? '一键配置' : 'Configure'),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: isZh ? '忽略提醒' : 'Dismiss',
                onPressed: () => prefs.dismissSignpost('overview_care_pack'),
                icon: const Icon(Icons.close_rounded, size: 17),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
