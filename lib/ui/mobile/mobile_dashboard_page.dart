import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

class MobileDashboardPage extends StatefulWidget {
  const MobileDashboardPage({super.key});

  @override
  State<MobileDashboardPage> createState() => _MobileDashboardPageState();
}

class _MobileDashboardPageState extends State<MobileDashboardPage> {
  final GlobalKey _alertsSectionKey = GlobalKey();

  void _scrollToAlerts() {
    final target = _alertsSectionKey.currentContext;
    if (target == null) return;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    Scrollable.ensureVisible(
      target,
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      alignment: 0.08,
    );
  }

  Future<void> _previewAndRunUpdate(
    BuildContext context,
    DashboardViewModel vm,
    bool showTechByDefault,
  ) async {
    final plan = vm.buildOfficialUpdatePlan();
    if (plan == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTechByDefault,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: plan.title,
        progressStream: vm.startOfficialUpdate(reboot: false),
      ),
    );
    if (context.mounted) {
      await vm.refresh();
    }
  }

  void _openCreatePoolSheet(BuildContext context) {
    PoolCreationWizardDialog.show(context);
  }

  void _openAddMemberSheet(BuildContext context) {
    AddFamilyMemberDialog.show(context);
  }

  Future<void> _openCreateSpaceSheet(BuildContext context) async {
    final createdName = await CreateSpaceWizardDialog.show(context);
    if (createdName == null || !context.mounted) return;
    final vm = context.read<DashboardViewModel>();
    final card = vm.buildFamilyConnectionCard(
      shareName: createdName,
      isChinese: Localizations.localeOf(context).languageCode == 'zh',
    );
    if (card != null && context.mounted) {
      await FamilyConnectionCardDialog.show(context, card: card);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final snapshot = vm.snapshot;
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    if (vm.isLoading && snapshot == null) {
      return const PoolDeckDashboardSkeleton(compact: true);
    }

    if (snapshot == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(vm.error ?? 'No data loaded'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: vm.refresh,
                child: Text(l10n.dashboardRefresh),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: vm.refresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          HealthStatusBanner(
            level: snapshot.overallHealth,
            alertCount: snapshot.activeAlerts.length,
            hasNoPools: snapshot.pools.isEmpty,
            onTapAlerts:
                snapshot.activeAlerts.isNotEmpty ? _scrollToAlerts : null,
          ),
          const JustInTimeBiometricPromptBanner(),
          if (snapshot.pools.isEmpty ||
              snapshot.datasets.isEmpty ||
              (snapshot.familyMembers.isEmpty &&
                  snapshot.allSmbShares.isEmpty)) ...[
            const SizedBox(height: 12),
            BeginnerOnboardingChecklistCard(
              hasPool: snapshot.pools.isNotEmpty,
              hasFamilyMember: snapshot.familyMembers.isNotEmpty,
              hasSharedSpace: snapshot.datasets.isNotEmpty,
              isReadOnly: vm.isReadOnlySession,
              hasUnusedDisks: snapshot.unusedDisks.isNotEmpty,
              onCreatePool: () => _openCreatePoolSheet(context),
              onAddMember: () => _openAddMemberSheet(context),
              onCreateSpace: () => _openCreateSpaceSheet(context),
              onUnlockFullAdmin: vm.canUnlockFullAdmin
                  ? () async {
                      ConnectionViewModel? conn;
                      try {
                        conn = context.read<ConnectionViewModel>();
                      } catch (_) {
                        conn = null;
                      }
                      final vault = vm.repository.vaultService;
                      if (await vault.isBiometricLockEnabled()) {
                        final ok = await vault.authenticateBiometric(
                          isZh
                              ? '请验证身份以解锁完整管理模式'
                              : 'Authenticate to unlock Full Management',
                        );
                        if (!ok) return;
                      }
                      if (conn != null) {
                        await conn.setClientReadOnly(false);
                      } else {
                        vm.repository.setClientReadOnly(false);
                        vm.notifySessionChanged();
                      }
                      if (context.mounted &&
                          snapshot.pools.isEmpty &&
                          snapshot.unusedDisks.isNotEmpty) {
                        _openCreatePoolSheet(context);
                      }
                    }
                  : null,
            ),
          ],
          if (snapshot.hasOpsProtectionStripData) ...[
            const SizedBox(height: 12),
            OpsProtectionSummaryStrip(
              snapshot: snapshot,
              onOpenNativeWebUi: vm.openNativeWebUi,
            ),
          ],
          const SizedBox(height: 14),

          // Official TrueNAS Update Card
          if (snapshot.officialUpdate?.isAvailable == true) ...[
            PoolDeckHoverCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SquircleIconBadge(
                        icon: Icons.system_update_alt_rounded,
                        color: theme.colorScheme.primary,
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.dashboardUpdateAvailableTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.dashboardUpdateAvailableBody(
                      snapshot.officialUpdate!.newVersion ?? '',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    key: const Key('mobile_preview_update_btn'),
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => _previewAndRunUpdate(
                              context,
                              vm,
                              prefs.isProMode,
                            ),
                    icon: const Icon(Icons.preview_rounded, size: 18),
                    label: Text(l10n.dashboardPreviewUpdateAction),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Storage Pools + Integrated Drive Bays
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.dashboardPoolsTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (snapshot.unusedDisks.isNotEmpty)
                TextButton.icon(
                  key: const Key('mobile_create_pool_btn'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _openCreatePoolSheet(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.poolCreateAction),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (snapshot.pools.isEmpty)
            PoolDeckHoverCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.dashboardNoPoolsTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.dashboardNoPoolsBody(snapshot.unusedDisks.length),
                    style: theme.textTheme.bodySmall,
                  ),
                  if (snapshot.unusedDisks.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: vm.isReadOnlySession
                          ? null
                          : () => _openCreatePoolSheet(context),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(l10n.poolCreateAction),
                    ),
                  ],
                ],
              ),
            )
          else
            for (final pool in snapshot.pools) ...[
              PoolCapacityAndBaysCard(
                pool: pool,
                allDisks: snapshot.physicalDisks,
                scrubTask: snapshot.scrubTaskForPool(pool.dto.name),
                faultyCandidates: vm.faultyDisksForPool(pool.dto.id),
                compact: true,
                isProMode: prefs.isProMode,
                onRunScrub: vm.isReadOnlySession
                    ? null
                    : () => runPoolScrubFlow(
                          context,
                          vm,
                          pool.dto,
                          prefs.isProMode,
                        ),
                onOpenNativeWebUi: pool.guardrail.isReadOnly
                    ? () => vm.openNativeWebUi(pool.guardrail.nativeWebUiUri)
                    : null,
              ),
              const SizedBox(height: 12),
            ],

          if (snapshot.unusedDisks.isNotEmpty) ...[
            UnusedDriveBaysTray(
              unusedDisks: snapshot.unusedDisks,
              compact: true,
              onCreatePool: vm.canCreatePool
                  ? () => _openCreatePoolSheet(context)
                  : null,
              onWipeDisk: vm.canWipeUnusedDisks
                  ? (disk) => runWipeUnusedDiskFlow(
                        context,
                        vm,
                        disk,
                        prefs.isProMode,
                      )
                  : null,
            ),
            const SizedBox(height: 16),
          ],

          if (snapshot.pools.isNotEmpty) ...[
            Builder(
              builder: (ctx) {
                final isZh = Localizations.localeOf(ctx).languageCode == 'zh';
                final opsVm = Provider.of<SystemOpsViewModel?>(ctx);
                final netAutoVm =
                    Provider.of<NetworkAndAutomationViewModel?>(ctx);
                final care = (opsVm != null && netAutoVm != null)
                    ? const RecommendedCarePackUseCase().assess(
                        snapshot: snapshot,
                        generalConfig: opsVm.generalConfig,
                        ntpServers: opsVm.ntpServers,
                        cronJobs: netAutoVm.cronJobs,
                        isZh: isZh,
                      )
                    : null;
                final allDone = care?.isFullyCovered ?? false;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StorageAutoCareChip(
                      compact: true,
                      isHealthyAndConfigured: allDone,
                      summaryText: allDone
                          ? (isZh
                              ? '自动养护运行中：定期数据校验与硬盘体检已就绪'
                              : 'Auto-Care active: Scrub & disk self-tests ready')
                          : (isZh
                              ? '存储自动养护与硬盘体检（还有 ${care?.pendingCount ?? 1} 项推荐开启）'
                              : 'Storage Auto-Care & SMART Tests (${care?.pendingCount ?? 1} pending)'),
                      actionLabel: allDone
                          ? (isZh ? '查看详情' : 'Details')
                          : (isZh ? '查看 / 一键开启' : 'Configure'),
                      onTap: () => RecommendedCarePackSheet.show(ctx),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        key: const Key('mobile_overview_audit_btn'),
                        avatar: Icon(
                          Icons.verified_user_outlined,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        label: Text(
                          isZh ? '21 项安全体检与配置备份' : '21-Check Security Audit',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        onPressed: () => ctx.push('/device/config-vault'),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
          ],

          // Active Alerts
          Text(
            l10n.dashboardAlertsTitle,
            key: _alertsSectionKey,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (snapshot.activeAlerts.isEmpty)
            PoolDeckHoverCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  SquircleIconBadge(
                    icon: Icons.check_circle_outline_rounded,
                    color: colors.healthy,
                    backgroundColor: colors.healthyContainer,
                    size: 34,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(l10n.dashboardNoAlerts)),
                ],
              ),
            )
          else
            for (final alert in snapshot.activeAlerts) ...[
              Builder(
                builder: (context) {
                  final levelUpper = alert.level.toUpperCase();
                  final isCritical = levelUpper == 'CRITICAL' ||
                      levelUpper == 'ALERT' ||
                      levelUpper == 'ERROR' ||
                      levelUpper == 'EMERGENCY';
                  final isWarning = levelUpper == 'WARNING';
                  final cleanMsg =
                      PoolDeckFormatters.stripHtml(alert.formatted);
                  return PoolDeckHoverCard(
                    key: Key('mobile_alert_card_${alert.uuid}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    backgroundColor: isCritical
                        ? colors.criticalContainer.withValues(alpha: 0.45)
                        : null,
                    borderColor: isCritical
                        ? colors.critical.withValues(alpha: 0.55)
                        : isWarning
                            ? colors.attention.withValues(alpha: 0.4)
                            : null,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SquircleIconBadge(
                          icon: isCritical
                              ? Icons.error_outline_rounded
                              : isWarning
                                  ? Icons.warning_amber_rounded
                                  : Icons.info_outline_rounded,
                          color: isCritical
                              ? colors.critical
                              : isWarning
                                  ? colors.attention
                                  : theme.colorScheme.primary,
                          backgroundColor: isCritical
                              ? colors.criticalContainer
                              : isWarning
                                  ? colors.attentionContainer
                                  : null,
                          size: 34,
                          iconSize: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cleanMsg,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: isCritical ? colors.critical : null,
                                  fontWeight:
                                      isCritical ? FontWeight.w600 : null,
                                ),
                              ),
                              if (prefs.isProMode)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    '${alert.level} • ${alert.klass}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        TextButton(
                          key: Key('mobile_alert_dismiss_btn_${alert.uuid}'),
                          onPressed: vm.isReadOnlySession
                              ? null
                              : () => vm.dismissAlert(alert.uuid),
                          child: Text(l10n.alertDismiss),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
            ],

          const SizedBox(height: 10),

          // System Pulse Live Card
          Text(
            l10n.dashboardSystemCardTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Consumer<PulseMetricsViewModel?>(
            builder: (_, pulseVm, _) {
              final livePulse = pulseVm?.pulse ?? snapshot.systemPulse;
              final liveSnapshot = livePulse == snapshot.systemPulse
                  ? snapshot
                  : snapshot.copyWith(systemPulse: livePulse);
              return SystemPulseCard(
                snapshot: liveSnapshot,
                compact: true,
                isProMode: prefs.isProMode,
                refreshPreset: prefs.refreshPreset,
                lastUpdatedAt: pulseVm?.lastUpdatedAt ?? vm.lastPulseUpdatedAt,
                onRefreshPresetChanged: (p) {
                  prefs.setRefreshPreset(p);
                  vm.setRefreshPreset(p);
                },
                onManualRefresh: () => vm.refresh(forceRefresh: true),
              );
            },
          ),
        ],
        ),
      ),
    );
  }
}
