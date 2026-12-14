import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/global_jobs_and_alerts_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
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

    final opsVm = Provider.of<SystemOpsViewModel?>(context);
    final netAutoVm = Provider.of<NetworkAndAutomationViewModel?>(context);
    final care = (opsVm != null && netAutoVm != null)
        ? const RecommendedCarePackUseCase().assess(
            snapshot: snapshot,
            generalConfig: opsVm.generalConfig,
            ntpServers: opsVm.ntpServers,
            cronJobs: netAutoVm.cronJobs,
            isZh: isZh,
          )
        : null;
    final showChecklist = !prefs.onboardingChecklistDismissed &&
        (snapshot.pools.isEmpty ||
            snapshot.datasets.isEmpty ||
            (snapshot.familyMembers.isEmpty && snapshot.allSmbShares.isEmpty));
    final hasUpdate = snapshot.officialUpdate?.isAvailable == true;
    final updateVer = snapshot.officialUpdate?.newVersion ?? '';

    Widget compactKpi({
      Key? key,
      required IconData icon,
      required Color accent,
      required String label,
      required String value,
      VoidCallback? onTap,
    }) {
      return PoolDeckHoverCard(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, size: 18, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: vm.refresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          HealthStatusBanner(
            level: snapshot.overallHealth,
            alertCount: snapshot.activeAlerts.length,
            hasNoPools: snapshot.pools.isEmpty,
            onTapAlerts: snapshot.activeAlerts.isNotEmpty
                ? () => GlobalAlertsDrawerSheet.show(context)
                : null,
          ),
          const JustInTimeBiometricPromptBanner(),
          if (showChecklist) ...[
            const SizedBox(height: 10),
            BeginnerOnboardingChecklistCard(
              hasPool: snapshot.pools.isNotEmpty,
              hasFamilyMember: snapshot.familyMembers.isNotEmpty,
              hasSharedSpace: snapshot.allSmbShares.isNotEmpty,
              isReadOnly: vm.isReadOnlySession,
              hasUnusedDisks: snapshot.unusedDisks.isNotEmpty,
              onDismiss: prefs.dismissOnboardingChecklist,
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

          // Compact 2x2 KPI grid replacing stacked Care Pack + Audit + 140px Update card
          if (snapshot.pools.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: compactKpi(
                    key: const Key('mobile_care_pack_kpi'),
                    icon: Icons.health_and_safety_outlined,
                    accent: (care?.isFullyCovered ?? false)
                        ? colors.healthy
                        : theme.colorScheme.primary,
                    label: isZh ? '自动养护' : 'Auto-Care',
                    value: (care?.isFullyCovered ?? false)
                        ? (isZh ? '已就绪' : 'Ready')
                        : (isZh
                            ? '${care?.pendingCount ?? 1} 项待开'
                            : '${care?.pendingCount ?? 1} pending'),
                    onTap: () => RecommendedCarePackSheet.show(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: compactKpi(
                    key: const Key('mobile_overview_audit_btn'),
                    icon: Icons.verified_user_outlined,
                    accent: theme.colorScheme.primary,
                    label: isZh ? '安全体检' : 'Audit',
                    value: isZh ? '21 项基线' : '21 Checks',
                    onTap: () => context.push('/device/config-vault'),
                  ),
                ),
              ],
            ),
            if (hasUpdate) ...[
              const SizedBox(height: 8),
              compactKpi(
                key: const Key('mobile_preview_update_btn'),
                icon: Icons.system_update_alt_rounded,
                accent: colors.attention,
                label: isZh ? '官方系统更新（可随时启动环境回滚）' : 'Official Update (Safe Rollback)',
                value: isZh ? '预览并升级至 $updateVer' : 'Preview & Update $updateVer',
                onTap: vm.isReadOnlySession
                    ? null
                    : () => _previewAndRunUpdate(context, vm, prefs.isProMode),
              ),
            ],
          ],
          if (snapshot.hasOpsProtectionStripData) ...[
            const SizedBox(height: 10),
            OpsProtectionSummaryStrip(snapshot: snapshot),
          ],
          const SizedBox(height: 12),

          // Compact Storage Pool Summary Tiles (full bays + SMART live in `/storage`)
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
              if (snapshot.pools.isNotEmpty)
                TextButton(
                  key: const Key('mobile_overview_open_storage_btn'),
                  onPressed: () => context.go('/storage'),
                  child: Text(isZh ? '盘位与 SMART ›' : 'Bays & SMART ›'),
                )
              else if (!showChecklist && snapshot.unusedDisks.isNotEmpty)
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
          const SizedBox(height: 6),
          if (snapshot.pools.isEmpty)
            PoolDeckHoverCard(
              padding: const EdgeInsets.all(16),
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
                  if (!showChecklist && snapshot.unusedDisks.isNotEmpty) ...[
                    const SizedBox(height: 10),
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
              PoolSummaryTile(
                pool: pool,
                faultyCandidates: vm.faultyDisksForPool(pool.dto.id),
                isProMode: prefs.isProMode,
                onTap: () => context.go(
                  '/storage?pool=${Uri.encodeQueryComponent(pool.dto.name)}',
                ),
              ),
              const SizedBox(height: 10),
            ],
          if (snapshot.unusedDisks.isNotEmpty) ...[
            PoolDeckHoverCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              onTap: () => context.go('/storage'),
              child: Row(
                children: [
                  Icon(
                    Icons.album_outlined,
                    size: 18,
                    color: colors.neutralBadge,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isZh
                          ? '${snapshot.unusedDisks.length} 块空闲硬盘可用，前往「存储」管理'
                          : '${snapshot.unusedDisks.length} unused drive(s) — manage in Storage',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Active Alerts
          Text(
            l10n.dashboardAlertsTitle,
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
