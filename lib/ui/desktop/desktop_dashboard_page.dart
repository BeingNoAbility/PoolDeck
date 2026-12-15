import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/domain/use_cases/system_health_aggregator.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/global_jobs_and_alerts_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/desktop/desktop_drive_health_matrix_card.dart';
import 'package:pooldeck/ui/desktop/desktop_workloads_and_protection_card.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

/// Desktop Bento Health Overview uniting a 44px semantic status bar, 4-card KPI
/// strip, compact Pool Summary tiles (linking straight to `/storage`), System
/// Pulse, and Active Alerts cleanly above the fold.
class DesktopDashboardPage extends StatefulWidget {
  const DesktopDashboardPage({super.key});

  @override
  State<DesktopDashboardPage> createState() => _DesktopDashboardPageState();
}

class _DesktopDashboardPageState extends State<DesktopDashboardPage> {

  Future<void> _previewAndRunUpdate(
    BuildContext context,
    DashboardViewModel vm,
    bool showTech,
  ) async {
    final plan = vm.buildOfficialUpdatePlan();
    if (plan == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.startOfficialUpdate(reboot: false),
      ),
    );
    if (context.mounted) await vm.refresh();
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
    final snapshot = vm.snapshot;
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    if (vm.isLoading && snapshot == null) {
      return const PoolDeckDashboardSkeleton();
    }
    if (snapshot == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (vm.error != null && vm.error!.isNotEmpty) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Text(
                    vm.error!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.critical,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: () => vm.refresh(forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: Text(l10n.dashboardRefresh),
              ),
            ],
          ),
        ),
      );
    }

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final showChecklist = !prefs.onboardingChecklistDismissed &&
        (snapshot.pools.isEmpty ||
            snapshot.datasets.isEmpty ||
            (snapshot.familyMembers.isEmpty && snapshot.allSmbShares.isEmpty));
    final hasUpdate = snapshot.officialUpdate?.isAvailable == true;
    final updateVer = snapshot.officialUpdate?.newVersion ?? '';

    Widget kpiCard({
      Key? key,
      required IconData icon,
      required Color accent,
      required String label,
      required String value,
      required String subtitle,
      VoidCallback? onTap,
    }) {
      return PoolDeckHoverCard(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        onTap: onTap,
        child: Row(
          children: [
            SquircleIconBadge(
              icon: icon,
              color: accent,
              size: 34,
              iconSize: 17,
              borderRadius: 9,
            ),
            const SizedBox(width: 10),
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
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.1,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Scoped 44px Semantic Health Status Bar (isolated Scrutiny watch)
          Consumer<ScrutinyViewModel?>(
            builder: (ctx, scrutinyVm, _) {
              final healthReport = const SystemHealthAggregator().evaluate(
                snapshot: snapshot,
                matchScrutinySummary: scrutinyVm != null
                    ? (dev, disk) => scrutinyVm.matchSummaryForDisk(
                          deviceName: dev,
                          disk: disk,
                        )
                    : null,
                lookupScrutinyDetails: scrutinyVm?.cachedDetailsFor,
              );
              return HealthStatusBanner(
                level: healthReport.overallHealth,
                alertCount: snapshot.activeAlerts.length,
                driveCriticalCount: healthReport.criticalDiskCount,
                driveAttentionCount: healthReport.attentionDiskCount,
                hasNoPools: snapshot.pools.isEmpty,
                onTapAlerts: snapshot.activeAlerts.isNotEmpty
                    ? () => GlobalAlertsDrawerSheet.show(ctx)
                    : null,
              );
            },
          ),
          const JustInTimeBiometricPromptBanner(),

          // 2. Dismissible 0->1 Onboarding Checklist (strictly 1 primary Create Pool CTA)
          if (showChecklist) ...[
            const SizedBox(height: 14),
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
                      final unlockReason = AppLocalizations.of(context)
                          .deskAuthenticateToUnlockFullManagement;
                      final vault = vm.repository.vaultService;
                      if (await vault.isBiometricLockEnabled()) {
                        final ok =
                            await vault.authenticateBiometric(unlockReason);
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

          // 3. Compact 4-Card KPI Summary Strip (<= 76px) replacing 4 stacked banners
          if (snapshot.pools.isNotEmpty) ...[
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (ctx, c) {
                final fourCol = c.maxWidth >= 860;
                final cards = <Widget>[
                  Consumer2<SystemOpsViewModel?,
                      NetworkAndAutomationViewModel?>(
                    builder: (kCtx, opsVm, netAutoVm, _) {
                      final careHydrated =
                          (opsVm?.hasLoadedGeneral ?? false) &&
                              (netAutoVm?.hasLoadedAutomation ?? false);
                      final careAssessment =
                          (careHydrated && opsVm != null && netAutoVm != null)
                              ? const RecommendedCarePackUseCase().assess(
                                  snapshot: snapshot,
                                  generalConfig: opsVm.generalConfig,
                                  ntpServers: opsVm.ntpServers,
                                  cronJobs: netAutoVm.cronJobs,
                                  isZh: isZh,
                                )
                              : null;
                      return kpiCard(
                        key: const Key('overview_care_pack_kpi'),
                        icon: Icons.health_and_safety_outlined,
                        accent: !careHydrated
                            ? theme.colorScheme.onSurfaceVariant
                            : (careAssessment?.isFullyCovered ?? false)
                                ? colors.healthy
                                : theme.colorScheme.primary,
                        label: l10n.deskAutoCare,
                        value: !careHydrated
                            ? l10n.deskChecking
                            : (careAssessment?.isFullyCovered ?? false)
                                ? l10n.deskAllReady
                                : l10n.deskPending(
                                    (careAssessment?.pendingCount ?? 1)
                                        .toString(),
                                  ),
                        subtitle: l10n.deskScrubTrimSmart,
                        onTap: () => RecommendedCarePackSheet.show(kCtx),
                      );
                    },
                  ),
                  kpiCard(
                    key: const Key('overview_security_audit_btn'),
                    icon: Icons.verified_user_outlined,
                    accent: theme.colorScheme.primary,
                    label: AppLocalizations.of(context).deskSecurityBackup,
                    value: AppLocalizations.of(context).desk21CheckAudit,
                    subtitle: AppLocalizations.of(context).deskAuditConfigVault,
                    onTap: () => context.go('/system?tab=audit'),
                  ),
                  kpiCard(
                    key: const Key('overview_shares_apps_kpi'),
                    icon: Icons.folder_shared_outlined,
                    accent: theme.colorScheme.secondary,
                    label: AppLocalizations.of(context).deskSharesApps,
                    value: AppLocalizations.of(context).deskSharesAppsc5fa((snapshot.allSmbShares.length).toString(), (snapshot.installedApps.length).toString()),
                    subtitle: snapshot.vms.isNotEmpty
                        ? (AppLocalizations.of(context).deskVmsActive((snapshot.vms.where((v) => v.isRunning).length).toString(), (snapshot.vms.length).toString()))
                        : (AppLocalizations.of(context).deskManageSharedSpaces),
                    onTap: () => context.go('/spaces'),
                  ),
                  kpiCard(
                    key: hasUpdate
                        ? const Key('desktop_preview_update_btn')
                        : (vm.isCheckingUpdate
                            ? const Key('desktop_checking_update_pill')
                            : const Key('overview_version_kpi')),
                    icon: hasUpdate
                        ? Icons.system_update_alt_rounded
                        : Icons.verified_outlined,
                    accent: hasUpdate ? colors.attention : colors.healthy,
                    label: AppLocalizations.of(context).deskTruenasOs,
                    value: hasUpdate
                        ? (AppLocalizations.of(context).deskUpdate((updateVer).toString()))
                        : (vm.isCheckingUpdate
                            ? (AppLocalizations.of(context).deskChecking820d)
                            : (AppLocalizations.of(context).deskUpToDate)),
                    subtitle: hasUpdate
                        ? (AppLocalizations.of(context).deskSafeBootEnvRollback)
                        : snapshot.systemInfo.version,
                    onTap: hasUpdate && !vm.isReadOnlySession
                        ? () => _previewAndRunUpdate(
                              context,
                              vm,
                              prefs.isProMode,
                            )
                        : () => context.go('/system?tab=automation'),
                  ),
                ];

                if (fourCol) {
                  return Row(
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(child: cards[i]),
                      ],
                    ],
                  );
                }
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: cards[0]),
                        const SizedBox(width: 10),
                        Expanded(child: cards[1]),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: cards[2]),
                        const SizedBox(width: 10),
                        Expanded(child: cards[3]),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 2),

          // 4. Main Bento Workspace: Left 7/11 Compact Storage Pool Summary Tiles | Right 4/11 System Pulse & Alerts
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            l10n.dashboardPoolsTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (snapshot.pools.isNotEmpty)
                                TextButton.icon(
                                  key: const Key('overview_open_storage_btn'),
                                  onPressed: () => context.go('/storage'),
                                  icon: const Icon(Icons.dns_outlined, size: 16),
                                  label: Text(
                                    AppLocalizations.of(context).deskBaysSmart,
                                  ),
                                ),
                              if (snapshot.pools.isNotEmpty &&
                                  snapshot.unusedDisks.isNotEmpty)
                                OutlinedButton.icon(
                                  key: const Key('desktop_create_pool_btn'),
                                  onPressed: vm.isReadOnlySession
                                      ? null
                                      : () => _openCreatePoolSheet(context),
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                  label: Text(l10n.poolCreateAction),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (snapshot.pools.isEmpty)
                      PoolDeckHoverCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                SquircleIconBadge(
                                  icon: Icons.storage_rounded,
                                  color: theme.colorScheme.primary,
                                  size: 38,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    l10n.dashboardNoPoolsTitle,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              l10n.dashboardNoPoolsBody(
                                snapshot.unusedDisks.length,
                              ),
                              style: theme.textTheme.bodySmall,
                            ),
                            // Strictly 1 Create Pool CTA on empty Overview:
                            // only render here when checklist is dismissed.
                            if (!showChecklist &&
                                snapshot.unusedDisks.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                key: const Key('desktop_create_pool_btn'),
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
                      Consumer<ScrutinyViewModel?>(
                        builder: (pCtx, scrutinyVm, _) {
                          final poolHealth =
                              const SystemHealthAggregator().evaluate(
                            snapshot: snapshot,
                            matchScrutinySummary: scrutinyVm != null
                                ? (dev, disk) => scrutinyVm.matchSummaryForDisk(
                                      deviceName: dev,
                                      disk: disk,
                                    )
                                : null,
                            lookupScrutinyDetails:
                                scrutinyVm?.cachedDetailsFor,
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final pool in snapshot.pools) ...[
                                PoolSummaryTile(
                                  pool: pool,
                                  verdict:
                                      poolHealth.verdictForPool(pool.dto.name),
                                  faultyCandidates:
                                      vm.faultyDisksForPool(pool.dto.id),
                                  isProMode: prefs.isProMode,
                                  onTap: () => pCtx.go(
                                    '/storage?pool=${Uri.encodeQueryComponent(pool.dto.name)}',
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                          );
                        },
                      ),
                    if (snapshot.unusedDisks.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      PoolDeckHoverCard(
                        key: const Key('overview_unused_disks_summary'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        onTap: () => context.go('/storage'),
                        child: Row(
                          children: [
                            SquircleIconBadge(
                              icon: Icons.album_outlined,
                              color: colors.neutralBadge,
                              backgroundColor: colors.neutralBadgeContainer,
                              size: 32,
                              iconSize: 16,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                AppLocalizations.of(context).deskUnusedDriveSReadyOpen((snapshot.unusedDisks.length).toString()),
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
                    ],
                    if (snapshot.physicalDisks.isNotEmpty ||
                        snapshot.pools.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      DesktopDriveHealthMatrixCard(snapshot: snapshot),
                    ],
                    if (snapshot.pools.isNotEmpty ||
                        snapshot.installedApps.isNotEmpty ||
                        snapshot.vms.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      DesktopWorkloadsAndProtectionCard(
                        snapshot: snapshot,
                        vm: vm,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.dashboardSystemCardTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Consumer<PulseMetricsViewModel?>(
                      builder: (_, pulseVm, _) {
                        final livePulse = pulseVm?.pulse ?? snapshot.systemPulse;
                        final liveSnapshot = livePulse == snapshot.systemPulse
                            ? snapshot
                            : snapshot.copyWith(systemPulse: livePulse);
                        return SystemPulseCard(
                          snapshot: liveSnapshot,
                          isProMode: prefs.isProMode,
                          refreshPreset: prefs.refreshPreset,
                          lastUpdatedAt:
                              pulseVm?.lastUpdatedAt ?? vm.lastPulseUpdatedAt,
                          onRefreshPresetChanged: (p) {
                            prefs.setRefreshPreset(p);
                            vm.setRefreshPreset(p);
                          },
                          onManualRefresh: () => vm.refresh(forceRefresh: true),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.dashboardAlertsTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (snapshot.activeAlerts.isEmpty)
                      PoolDeckHoverCard(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            SquircleIconBadge(
                              icon: Icons.check_circle_outline_rounded,
                              color: colors.healthy,
                              backgroundColor: colors.healthyContainer,
                              size: 36,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.dashboardNoAlerts,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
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
                              key: Key('alert_card_${alert.uuid}'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              backgroundColor: isCritical
                                  ? colors.criticalContainer
                                      .withValues(alpha: 0.45)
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
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cleanMsg,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: isCritical
                                                ? colors.critical
                                                : null,
                                            fontWeight: isCritical
                                                ? FontWeight.w600
                                                : null,
                                          ),
                                        ),
                                        if (prefs.isProMode)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 3),
                                            child: Text(
                                              '${alert.level} • ${alert.klass}',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  TextButton(
                                    key: Key('alert_dismiss_btn_${alert.uuid}'),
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
                        const SizedBox(height: 10),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

