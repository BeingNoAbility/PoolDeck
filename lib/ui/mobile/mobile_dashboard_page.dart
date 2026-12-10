import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/m2_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/storage/smart_self_tests_card.dart';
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
                        conn.setClientReadOnly(false);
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
                              prefs.showTechnicalDetails,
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
                showTechnicalDetails: prefs.showTechnicalDetails,
                onRunScrub: vm.isReadOnlySession
                    ? null
                    : () => runPoolScrubFlow(
                          context,
                          vm,
                          pool.dto,
                          prefs.showTechnicalDetails,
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
                        prefs.showTechnicalDetails,
                      )
                  : null,
            ),
            const SizedBox(height: 16),
          ],

          const SmartSelfTestsCard(),
          const SizedBox(height: 16),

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
                              if (prefs.showTechnicalDetails)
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
          SystemPulseCard(
            snapshot: snapshot,
            compact: true,
            showTechnicalDetails: prefs.showTechnicalDetails,
            refreshPreset: prefs.refreshPreset,
            lastUpdatedAt: vm.lastPulseUpdatedAt,
            onRefreshPresetChanged: (p) {
              prefs.setRefreshPreset(p);
              vm.setRefreshPreset(p);
            },
            onManualRefresh: () => vm.refresh(forceRefresh: true),
          ),
        ],
        ),
      ),
    );
  }
}
