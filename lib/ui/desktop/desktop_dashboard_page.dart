import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';
import 'package:provider/provider.dart';

/// Desktop Bento Health Overview uniting the warm Gradient Health Hero,
/// combined Pool Capacity Ring + Drive Bay Rack cards, Unused Bays Tray,
/// System Pulse, and Active Alerts.
class DesktopDashboardPage extends StatefulWidget {
  const DesktopDashboardPage({super.key});

  @override
  State<DesktopDashboardPage> createState() => _DesktopDashboardPageState();
}

class _DesktopDashboardPageState extends State<DesktopDashboardPage> {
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
        title: plan.title,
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
        child: FilledButton(
          onPressed: vm.refresh,
          child: Text(l10n.dashboardRefresh),
        ),
      );
    }

    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthStatusBanner(
            level: snapshot.overallHealth,
            alertCount: snapshot.activeAlerts.length,
            hasNoPools: snapshot.pools.isEmpty,
            onTapAlerts:
                snapshot.activeAlerts.isNotEmpty ? _scrollToAlerts : null,
            trailing: snapshot.officialUpdate?.isAvailable == true
                ? (snapshot.pools.isEmpty
                    // On a brand-new pool-less NAS, demote the system update CTA
                    // so Step 1 ("Create Pool") stays unmistakably the primary focus.
                    ? OutlinedButton.icon(
                        key: const Key('desktop_preview_update_btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.45),
                          ),
                        ),
                        onPressed: vm.isReadOnlySession
                            ? null
                            : () => _previewAndRunUpdate(
                                  context,
                                  vm,
                                  prefs.isProMode,
                                ),
                        icon: const Icon(
                          Icons.system_update_alt_rounded,
                          size: 16,
                        ),
                        label: Text(
                          '${l10n.dashboardPreviewUpdateAction} (${snapshot.officialUpdate!.newVersion})',
                        ),
                      )
                    : FilledButton.icon(
                        key: const Key('desktop_preview_update_btn'),
                        onPressed: vm.isReadOnlySession
                            ? null
                            : () => _previewAndRunUpdate(
                                  context,
                                  vm,
                                  prefs.isProMode,
                                ),
                        icon: const Icon(
                          Icons.system_update_alt_rounded,
                          size: 18,
                        ),
                        label: Text(
                          '${l10n.dashboardPreviewUpdateAction} (${snapshot.officialUpdate!.newVersion})',
                        ),
                      ))
                : (vm.isCheckingUpdate && snapshot.officialUpdate == null)
                    ? Container(
                        key: const Key('desktop_checking_update_pill'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isZh ? '正在检查系统更新…' : 'Checking for updates…',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    : null,
          ),
          const JustInTimeBiometricPromptBanner(),
          if (snapshot.pools.isEmpty ||
              snapshot.datasets.isEmpty ||
              (snapshot.familyMembers.isEmpty &&
                  snapshot.allSmbShares.isEmpty)) ...[
            const SizedBox(height: 16),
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
                      // Step 1 CTA promises "Switch to Full Management & Create Pool":
                      // open the Pool Creation Wizard immediately when no pool exists yet.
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
            const SizedBox(height: 16),
            OpsProtectionSummaryStrip(
              snapshot: snapshot,
              onOpenNativeWebUi: vm.openNativeWebUi,
            ),
          ],
          if (snapshot.pools.isNotEmpty) ...[
            const SizedBox(height: 14),
            const RecommendedCarePackPromptCard(),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  ActionChip(
                    key: const Key('overview_security_audit_btn'),
                    avatar: Icon(
                      Icons.verified_user_outlined,
                      size: 17,
                      color: theme.colorScheme.primary,
                    ),
                    label: Text(
                      isZh
                          ? '全机安全体检（21 项）与配置备份'
                          : '21-Check Security Audit & Config Backup',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onPressed: () => context.go('/system?tab=audit'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),

          // Main Bento Workspace: Left 7/11 Storage Rings & Drive Bays | Right 4/11 System Pulse & Alerts
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                          FilledButton.tonalIcon(
                            key: const Key('desktop_create_pool_btn'),
                            onPressed: vm.isReadOnlySession
                                ? null
                                : () => _openCreatePoolSheet(context),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(l10n.poolCreateAction),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (snapshot.pools.isEmpty)
                      PoolDeckHoverCard(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                SquircleIconBadge(
                                  icon: Icons.storage_rounded,
                                  color: theme.colorScheme.primary,
                                  size: 40,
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
                            const SizedBox(height: 10),
                            Text(
                              l10n.dashboardNoPoolsBody(
                                snapshot.unusedDisks.length,
                              ),
                            ),
                            if (snapshot.unusedDisks.isNotEmpty) ...[
                              const SizedBox(height: 14),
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
                              ? () => vm.openNativeWebUi(
                                    pool.guardrail.nativeWebUiUri,
                                  )
                              : null,
                        ),
                        const SizedBox(height: 16),
                      ],
                    if (snapshot.unusedDisks.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      UnusedDriveBaysTray(
                        unusedDisks: snapshot.unusedDisks,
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
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 22),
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
                    const SizedBox(height: 12),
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
                    const SizedBox(height: 22),
                    Text(
                      l10n.dashboardAlertsTitle,
                      key: _alertsSectionKey,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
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
