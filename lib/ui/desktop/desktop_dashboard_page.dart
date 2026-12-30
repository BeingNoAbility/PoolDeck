import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/alert_destination_resolver.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/alert_navigation_coordinator.dart';
import 'package:pooldeck/ui/core/controllers/dashboard_action_coordinator.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/connection/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/global_jobs_and_alerts_sheets.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/desktop/desktop_drive_health_matrix_card.dart';
import 'package:pooldeck/ui/desktop/desktop_workloads_and_protection_card.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/ops/system_update_status_sheet.dart';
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
  final _alertNav = AlertNavigationCoordinator();

  Future<void> _previewAndRunUpdate(
    BuildContext context,
    DashboardViewModel vm,
    bool showTech,
  ) =>
      DashboardActionCoordinator.previewAndRunUpdate(
        context,
        vm,
        showTechnicalPreview: showTech,
      );

  void _openCreatePoolSheet(BuildContext context) =>
      DashboardActionCoordinator.openCreatePoolSheet(context);

  void _openAddMemberSheet(BuildContext context) =>
      DashboardActionCoordinator.openAddMemberSheet(context);

  Future<void> _openCreateSpaceSheet(BuildContext context) =>
      DashboardActionCoordinator.openCreateSpaceSheet(context);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final conn = Provider.of<ConnectionViewModel?>(context);
    final isOfflineStale = conn != null && !conn.isConnected;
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

    final showChecklist = !prefs.onboardingChecklistDismissed &&
        (snapshot.pools.isEmpty ||
            snapshot.datasets.isEmpty ||
            (snapshot.familyMembers.isEmpty && snapshot.allSmbShares.isEmpty));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Consumer<ScrutinyViewModel?>(
            builder: (ctx, scrutinyVm, _) {
              final healthReport = vm.evaluateHealthReport(scrutinyVm);
              return HealthStatusBanner(
                level: healthReport.overallHealth,
                alertCount: snapshot.activeAlerts.length,
                driveCriticalCount: healthReport.criticalDiskCount,
                driveAttentionCount: healthReport.attentionDiskCount,
                hasNoPools: snapshot.pools.isEmpty,
                isOfflineStale: isOfflineStale,
                onTapAlerts: snapshot.activeAlerts.isNotEmpty
                    ? () => GlobalAlertsDrawerSheet.show(ctx)
                    : null,
              );
            },
          ),
          const JustInTimeBiometricPromptBanner(),
          if (showChecklist) ...[
            const SizedBox(height: 14),
            _buildOnboardingChecklist(context, vm, prefs, snapshot),
          ],
          if (snapshot.pools.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildKpiSummaryStrip(context, l10n, vm, prefs, snapshot, theme, colors),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 7,
                child: _buildPoolsColumn(
                  context,
                  l10n: l10n,
                  vm: vm,
                  prefs: prefs,
                  snapshot: snapshot,
                  theme: theme,
                  colors: colors,
                  showChecklist: showChecklist,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 4,
                child: _buildSystemAndAlertsColumn(
                  context,
                  l10n: l10n,
                  vm: vm,
                  prefs: prefs,
                  snapshot: snapshot,
                  theme: theme,
                  colors: colors,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOnboardingChecklist(
    BuildContext context,
    DashboardViewModel vm,
    AppPreferencesViewModel prefs,
    DashboardSnapshot snapshot,
  ) =>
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
            ? () => _unlockAdminFromChecklist(context, vm, snapshot)
            : null,
      );

  Future<void> _unlockAdminFromChecklist(
    BuildContext context,
    DashboardViewModel vm,
    DashboardSnapshot snapshot,
  ) async {
    final unlocked = await UnlockFullAdminCoordinator
        .unlockWithConfirmationAndBiometrics(
      context,
      skipConfirmDialog: true,
    );
    if (unlocked &&
        context.mounted &&
        snapshot.pools.isEmpty &&
        snapshot.unusedDisks.isNotEmpty) {
      _openCreatePoolSheet(context);
    }
  }

  Widget _buildKpiCard(
    ThemeData theme, {
    Key? key,
    required IconData icon,
    required Color accent,
    required String label,
    required String value,
    required String subtitle,
    VoidCallback? onTap,
  }) =>
      PoolDeckHoverCard(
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

  Widget _buildKpiSummaryStrip(
    BuildContext context,
    AppLocalizations l10n,
    DashboardViewModel vm,
    AppPreferencesViewModel prefs,
    DashboardSnapshot snapshot,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final hasUpdate = snapshot.officialUpdate?.isAvailable == true;
    final updateVer = snapshot.officialUpdate?.newVersion ?? '';
    final canInstallUpdate = SessionAccessPolicy.of(context)
        .canWrite(const ['update.run']);
    return LayoutBuilder(
      builder: (ctx, c) {
        final cards = <Widget>[
          Consumer2<SystemOpsViewModel?, NetworkAndAutomationViewModel?>(
            builder: (kCtx, opsVm, netAutoVm, _) {
              final careHydrated = (opsVm?.hasLoadedGeneral ?? false) &&
                  (netAutoVm?.hasLoadedAutomation ?? false);
              final careAssessment =
                  (careHydrated && opsVm != null && netAutoVm != null)
                      ? const RecommendedCarePackUseCase().assess(
                          snapshot: snapshot,
                          generalConfig: opsVm.generalConfig,
                          ntpServers: opsVm.ntpServers,
                          cronJobs: netAutoVm.cronJobs,
                          preferChinaRegion:
                              Localizations.localeOf(context).languageCode ==
                                  'zh',
                        )
                      : null;
              return _buildKpiCard(
                theme,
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
                            (careAssessment?.pendingCount ?? 1).toString(),
                          ),
                subtitle: l10n.deskScrubTrimSmart,
                onTap: () => RecommendedCarePackSheet.show(kCtx),
              );
            },
          ),
          _buildKpiCard(
            theme,
            key: const Key('overview_security_audit_btn'),
            icon: Icons.verified_user_outlined,
            accent: theme.colorScheme.primary,
            label: AppLocalizations.of(context).deskSecurityBackup,
            value: AppLocalizations.of(context).desk21CheckAudit,
            subtitle: AppLocalizations.of(context).deskAuditConfigVault,
            onTap: () => context.go('/system?tab=audit'),
          ),
          _buildKpiCard(
            theme,
            key: const Key('overview_shares_apps_kpi'),
            icon: Icons.folder_shared_outlined,
            accent: theme.colorScheme.secondary,
            label: AppLocalizations.of(context).deskSharesApps,
            value: AppLocalizations.of(context).deskSharesAppsSummary(
              (snapshot.allSmbShares.length).toString(),
              (snapshot.installedApps.length).toString(),
            ),
            subtitle: snapshot.vms.isNotEmpty
                ? (AppLocalizations.of(context).deskVmsActive(
                    (snapshot.vms.where((v) => v.isRunning).length).toString(),
                    (snapshot.vms.length).toString(),
                  ))
                : (AppLocalizations.of(context).deskManageSharedSpaces),
            onTap: () => context.go('/spaces'),
          ),
          _buildKpiCard(
            theme,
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
                    ? (AppLocalizations.of(context).deskCheckingUpdates)
                    : (AppLocalizations.of(context).deskUpToDate)),
            subtitle: hasUpdate
                ? (AppLocalizations.of(context).deskSafeBootEnvRollback)
                : snapshot.systemInfo.version,
            onTap: hasUpdate && canInstallUpdate
                ? () => _previewAndRunUpdate(context, vm, prefs.isProMode)
                : () => SystemUpdateStatusSheet.show(context),
          ),
        ];

        if (c.maxWidth >= 860) {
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
            Row(children: [Expanded(child: cards[0]), const SizedBox(width: 10), Expanded(child: cards[1])]),
            const SizedBox(height: 10),
            Row(children: [Expanded(child: cards[2]), const SizedBox(width: 10), Expanded(child: cards[3])]),
          ],
        );
      },
    );
  }

  Widget _buildPoolsColumn(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required DashboardSnapshot snapshot,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required bool showChecklist,
  }) =>
      Column(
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
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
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
                        label: Text(AppLocalizations.of(context).deskBaysSmart),
                      ),
                    if (snapshot.pools.isNotEmpty && snapshot.unusedDisks.isNotEmpty)
                      OutlinedButton.icon(
                        key: const Key('desktop_create_pool_btn'),
                        onPressed: SessionAccessPolicy.of(context)
                                .canWrite(const ['pool.create'])
                            ? () => _openCreatePoolSheet(context)
                            : null,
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
            _buildEmptyPoolsCard(context, l10n, vm, snapshot, theme, showChecklist)
          else
            Consumer<ScrutinyViewModel?>(
              builder: (pCtx, scrutinyVm, _) {
                final poolHealth = vm.evaluateHealthReport(scrutinyVm);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final pool in snapshot.pools) ...[
                      PoolSummaryTile(
                        pool: pool,
                        verdict: poolHealth.verdictForPool(pool.dto.name),
                        faultyCandidates: vm.faultyDisksForPool(pool.dto.id),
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                      AppLocalizations.of(context).deskUnusedDriveSReadyOpen(
                        (snapshot.unusedDisks.length).toString(),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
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
          if (snapshot.physicalDisks.isNotEmpty || snapshot.pools.isNotEmpty) ...[
            const SizedBox(height: 12),
            DesktopDriveHealthMatrixCard(snapshot: snapshot),
          ],
          if (snapshot.pools.isNotEmpty ||
              snapshot.installedApps.isNotEmpty ||
              snapshot.vms.isNotEmpty) ...[
            const SizedBox(height: 12),
            DesktopWorkloadsAndProtectionCard(snapshot: snapshot, vm: vm),
          ],
        ],
      );

  Widget _buildEmptyPoolsCard(
    BuildContext context,
    AppLocalizations l10n,
    DashboardViewModel vm,
    DashboardSnapshot snapshot,
    ThemeData theme,
    bool showChecklist,
  ) =>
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
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              l10n.dashboardNoPoolsBody(snapshot.unusedDisks.length),
              style: theme.textTheme.bodySmall,
            ),
            if (!showChecklist && snapshot.unusedDisks.isNotEmpty) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('desktop_create_pool_btn'),
                onPressed: SessionAccessPolicy.of(context)
                        .canWrite(const ['pool.create'])
                    ? () => _openCreatePoolSheet(context)
                    : null,
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.poolCreateAction),
              ),
            ],
          ],
        ),
      );

  Widget _buildSystemAndAlertsColumn(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required DashboardSnapshot snapshot,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.dashboardSystemCardTitle,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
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
                lastUpdatedAt: pulseVm?.lastUpdatedAt ?? vm.lastPulseUpdatedAt,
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
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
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
                    child: Text(l10n.dashboardNoAlerts, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            )
          else
            for (final alert in snapshot.activeAlerts) ...[
              _buildDesktopAlertCard(l10n, vm, prefs, alert, theme, colors),
              const SizedBox(height: 10),
            ],
        ],
      );

  Widget _buildDesktopAlertCard(
    AppLocalizations l10n,
    DashboardViewModel vm,
    AppPreferencesViewModel prefs,
    AlertDto alert,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final levelUpper = alert.level.toUpperCase();
    final isCritical = levelUpper == 'CRITICAL' ||
        levelUpper == 'ALERT' ||
        levelUpper == 'ERROR' ||
        levelUpper == 'EMERGENCY';
    final isWarning = levelUpper == 'WARNING';
    final cleanMsg = l10n.localizeAlertMessage(alert);
    final destination = AlertDestinationResolver.resolve(alert);
    return PoolDeckHoverCard(
      key: Key('alert_card_${alert.uuid}'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: destination != null
          ? () => _alertNav.openDestination(context, destination)
          : null,
      backgroundColor:
          isCritical ? colors.criticalContainer.withValues(alpha: 0.45) : null,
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cleanMsg,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isCritical ? colors.critical : null,
                    fontWeight: isCritical ? FontWeight.w600 : null,
                  ),
                ),
                if (prefs.isProMode)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '${alert.level} • ${alert.klass}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (destination != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            l10n.actOpenDestination(
                              AlertNavigationCoordinator.destinationLabel(
                                l10n,
                                destination,
                              ),
                            ),
                            key: Key('alert_dest_${alert.uuid}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 12,
                          color: theme.colorScheme.primary,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            key: Key('alert_dismiss_btn_${alert.uuid}'),
            onPressed: SessionAccessPolicy.of(context)
                    .canWrite(const ['alert.dismiss'])
                ? () => vm.dismissAlert(alert.uuid)
                : null,
            child: Text(l10n.alertDismiss),
          ),
        ],
      ),
    );
  }
}

