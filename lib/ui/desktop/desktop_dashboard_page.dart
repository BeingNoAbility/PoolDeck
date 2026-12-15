import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/global_jobs_and_alerts_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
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
    final opsVm = Provider.of<SystemOpsViewModel?>(context);
    final netAutoVm = Provider.of<NetworkAndAutomationViewModel?>(context);
    final scrutinyVm = Provider.of<ScrutinyViewModel?>(context);
    final dpVm = Provider.of<DataProtectionViewModel?>(context);
    final careAssessment = (opsVm != null && netAutoVm != null)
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
          // 1. Crisp 44px Semantic Health Status Bar (Alerts open Global Alerts Drawer)
          HealthStatusBanner(
            level: snapshot.overallHealth,
            alertCount: snapshot.activeAlerts.length,
            hasNoPools: snapshot.pools.isEmpty,
            onTapAlerts: snapshot.activeAlerts.isNotEmpty
                ? () => GlobalAlertsDrawerSheet.show(context)
                : null,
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

          // 3. Compact 4-Card KPI Summary Strip (<= 76px) replacing 4 stacked banners
          if (snapshot.pools.isNotEmpty) ...[
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (ctx, c) {
                final fourCol = c.maxWidth >= 860;
                final cards = <Widget>[
                  kpiCard(
                    key: const Key('overview_care_pack_kpi'),
                    icon: Icons.health_and_safety_outlined,
                    accent: (careAssessment?.isFullyCovered ?? false)
                        ? colors.healthy
                        : theme.colorScheme.primary,
                    label: isZh ? '系统自动养护' : 'Auto-Care',
                    value: (careAssessment?.isFullyCovered ?? false)
                        ? (isZh ? '全部就绪' : 'All Ready')
                        : (isZh
                            ? '${careAssessment?.pendingCount ?? 1} 项待开启'
                            : '${careAssessment?.pendingCount ?? 1} pending'),
                    subtitle: isZh ? '校验 / TRIM / 定时体检' : 'Scrub, TRIM & SMART',
                    onTap: () => RecommendedCarePackSheet.show(context),
                  ),
                  kpiCard(
                    key: const Key('overview_security_audit_btn'),
                    icon: Icons.verified_user_outlined,
                    accent: theme.colorScheme.primary,
                    label: isZh ? '安全体检与配置' : 'Security & Backup',
                    value: isZh ? '21 项安全基线' : '21-Check Audit',
                    subtitle: isZh ? '一键体检与配置备份' : 'Audit & config vault',
                    onTap: () => context.go('/system?tab=audit'),
                  ),
                  kpiCard(
                    key: const Key('overview_shares_apps_kpi'),
                    icon: Icons.folder_shared_outlined,
                    accent: theme.colorScheme.secondary,
                    label: isZh ? '共享与服务' : 'Shares & Apps',
                    value: isZh
                        ? '${snapshot.allSmbShares.length} 共享 · ${snapshot.installedApps.length} 应用'
                        : '${snapshot.allSmbShares.length} Shares · ${snapshot.installedApps.length} Apps',
                    subtitle: snapshot.vms.isNotEmpty
                        ? (isZh
                            ? '${snapshot.vms.where((v) => v.isRunning).length}/${snapshot.vms.length} 虚拟机运行中'
                            : '${snapshot.vms.where((v) => v.isRunning).length}/${snapshot.vms.length} VMs active')
                        : (isZh ? '点击管理共享空间' : 'Manage shared spaces'),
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
                    label: isZh ? 'TrueNAS 系统' : 'TrueNAS OS',
                    value: hasUpdate
                        ? (isZh ? '可升级 $updateVer' : 'Update $updateVer')
                        : (vm.isCheckingUpdate
                            ? (isZh ? '检查更新中…' : 'Checking…')
                            : (isZh ? '版本最新' : 'Up to Date')),
                    subtitle: hasUpdate
                        ? (isZh ? '升级自动建启动环境可回滚' : 'Safe Boot Env rollback')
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
          ],
          if (snapshot.hasOpsProtectionStripData) ...[
            const SizedBox(height: 10),
            OpsProtectionSummaryStrip(snapshot: snapshot),
          ],
          const SizedBox(height: 16),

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
                                    isZh ? '管理盘位与 SMART' : 'Bays & SMART',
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
                                isZh
                                    ? '检测到 ${snapshot.unusedDisks.length} 块空闲硬盘，前往「存储」建池、扩容或导入旧池'
                                    : '${snapshot.unusedDisks.length} unused drive(s) ready — open Storage to create, expand, or import',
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
                      _DesktopDriveHealthMatrixCard(
                        snapshot: snapshot,
                        scrutinyVm: scrutinyVm,
                        isZh: isZh,
                      ),
                    ],
                    if (snapshot.pools.isNotEmpty ||
                        snapshot.installedApps.isNotEmpty ||
                        snapshot.vms.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _DesktopWorkloadsAndProtectionCard(
                        snapshot: snapshot,
                        vm: vm,
                        dpVm: dpVm,
                        isZh: isZh,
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

class _MatrixDriveEntry {
  const _MatrixDriveEntry({
    required this.deviceName,
    required this.roleLabel,
    required this.poolOrGroupTag,
    required this.status,
    required this.needsReplacement,
    required this.showIoErrors,
    this.disk,
    this.readErrors = 0,
    this.writeErrors = 0,
    this.checksumErrors = 0,
  });

  final String deviceName;
  final String roleLabel;
  final String poolOrGroupTag;
  final String status;
  final bool needsReplacement;
  final bool showIoErrors;
  final DiskDto? disk;
  final int readErrors;
  final int writeErrors;
  final int checksumErrors;
}

/// Compact Bento matrix surfacing every physical drive's fused Layer-1 native
/// telemetry + Layer-2 Scrutiny SMART status on the Desktop Overview.
class _DesktopDriveHealthMatrixCard extends StatelessWidget {
  const _DesktopDriveHealthMatrixCard({
    required this.snapshot,
    required this.scrutinyVm,
    required this.isZh,
  });

  final DashboardSnapshot snapshot;
  final ScrutinyViewModel? scrutinyVm;
  final bool isZh;

  List<_MatrixDriveEntry> _collectDrives() {
    final diskByName = <String, DiskDto>{
      for (final d in snapshot.disks) d.name: d,
    };
    final diskBySerial = <String, DiskDto>{
      for (final d in snapshot.disks)
        if (d.serial.trim().isNotEmpty) d.serial.trim().toUpperCase(): d,
    };
    final seenDevices = <String>{};
    final seenSerials = <String>{};
    final entries = <_MatrixDriveEntry>[];

    void addVdevs(
      String poolName,
      List<VdevTopologyDto> vdevs,
      String roleLabel,
    ) {
      for (final vdev in vdevs) {
        if (vdev.members.isNotEmpty) {
          for (final member in vdev.members) {
            final dev = member.displayDiskName;
            final key = dev.toLowerCase();
            if (!seenDevices.add(key)) continue;
            final rawSerial = member.unavailDisk?.serial.trim().toUpperCase();
            final disk = diskByName[dev] ??
                (rawSerial != null && rawSerial.isNotEmpty
                    ? diskBySerial[rawSerial]
                    : null);
            if (disk != null && disk.serial.trim().isNotEmpty) {
              seenSerials.add(disk.serial.trim().toUpperCase());
            }
            entries.add(
              _MatrixDriveEntry(
                deviceName: dev,
                roleLabel: '$poolName · $roleLabel',
                poolOrGroupTag: poolName,
                status: member.status,
                needsReplacement: member.needsReplacement,
                showIoErrors: true,
                disk: disk,
                readErrors: member.readErrors,
                writeErrors: member.writeErrors,
                checksumErrors: member.checksumErrors,
              ),
            );
          }
        } else {
          for (final dev in vdev.diskNames) {
            final key = dev.toLowerCase();
            if (!seenDevices.add(key)) continue;
            final disk = diskByName[dev];
            if (disk != null && disk.serial.trim().isNotEmpty) {
              seenSerials.add(disk.serial.trim().toUpperCase());
            }
            entries.add(
              _MatrixDriveEntry(
                deviceName: dev,
                roleLabel: '$poolName · $roleLabel',
                poolOrGroupTag: poolName,
                status: vdev.status,
                needsReplacement: vdev.status.toUpperCase() != 'ONLINE',
                showIoErrors: true,
                disk: disk,
              ),
            );
          }
        }
      }
    }

    for (final pool in snapshot.pools) {
      final dto = pool.dto;
      addVdevs(dto.name, dto.dataVdevs, isZh ? '数据盘' : 'Data');
      addVdevs(dto.name, dto.specialVdevs, isZh ? '元数据盘' : 'Special');
      addVdevs(dto.name, dto.dedupVdevs, isZh ? '去重盘' : 'Dedup');
      addVdevs(dto.name, dto.cacheVdevs, isZh ? 'L2ARC 读缓存' : 'L2ARC');
      addVdevs(dto.name, dto.logVdevs, isZh ? 'SLOG 写日志' : 'SLOG');
      addVdevs(dto.name, dto.spareVdevs, isZh ? '热备盘' : 'Spare');
    }

    for (final disk in snapshot.physicalDisks) {
      final devKey = disk.name.toLowerCase();
      final serialKey = disk.serial.trim().toUpperCase();
      if (seenDevices.contains(devKey)) continue;
      if (serialKey.isNotEmpty && seenSerials.contains(serialKey)) continue;
      seenDevices.add(devKey);
      if (serialKey.isNotEmpty) seenSerials.add(serialKey);
      final isUnused = disk.isUnused;
      entries.add(
        _MatrixDriveEntry(
          deviceName: disk.name,
          roleLabel: disk.hasExportedZpool
              ? (isZh ? '旧池待擦除盘' : 'Exported ZFS Pool')
              : (isUnused
                  ? (isZh ? '空闲待用盘' : 'Unused Standby')
                  : (isZh ? '系统 / 引导盘' : 'Boot / System')),
          poolOrGroupTag: isUnused
              ? (isZh ? '空闲' : 'Idle')
              : (isZh ? '系统' : 'Boot'),
          status: isUnused ? 'UNASSIGNED' : 'ONLINE',
          needsReplacement: false,
          showIoErrors: false,
          disk: disk,
        ),
      );
    }

    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final entries = _collectDrives();
    if (entries.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = context.semanticColors;
    const evaluator = DiskNativeHealthEvaluator();

    var healthyCount = 0;
    var attentionCount = 0;
    var criticalCount = 0;
    int? maxTemp;

    final evaluated = <({
      _MatrixDriveEntry entry,
      DiskNativeHealthSummary health,
      int? effectiveTemp,
    })>[];

    for (final entry in entries) {
      final scSummary = scrutinyVm?.matchSummaryForDisk(
        deviceName: entry.deviceName,
        disk: entry.disk,
      );
      final scDetails = scSummary != null
          ? scrutinyVm?.cachedDetailsFor(scSummary)
          : null;
      final health = evaluator.evaluate(
        deviceName: entry.deviceName,
        vdevStatus: entry.status,
        readErrors: entry.readErrors,
        writeErrors: entry.writeErrors,
        checksumErrors: entry.checksumErrors,
        disk: entry.disk,
        activeAlerts: snapshot.activeAlerts,
        scrutinySummary: scSummary,
        scrutinyDetails: scDetails,
      );
      final effectiveTemp = health.temperatureCelsius ??
          scDetails?.temperatureCelsius ??
          scSummary?.temperatureCelsius;
      if (effectiveTemp != null &&
          effectiveTemp > 0 &&
          (maxTemp == null || effectiveTemp > maxTemp)) {
        maxTemp = effectiveTemp;
      }
      switch (health.tier) {
        case DiskNativeHealthTier.critical:
          criticalCount++;
        case DiskNativeHealthTier.attention:
          attentionCount++;
        case DiskNativeHealthTier.healthy:
          healthyCount++;
      }
      evaluated.add(
        (entry: entry, health: health, effectiveTemp: effectiveTemp),
      );
    }

    final accentColor = criticalCount > 0
        ? colors.critical
        : attentionCount > 0
            ? colors.attention
            : colors.healthy;
    final accentBg = criticalCount > 0
        ? colors.criticalContainer
        : attentionCount > 0
            ? colors.attentionContainer
            : colors.healthyContainer;

    final summaryParts = <String>[
      isZh ? '共 ${entries.length} 盘' : '${entries.length} drives',
      if (criticalCount > 0)
        (isZh ? '$criticalCount 故障' : '$criticalCount crit'),
      if (attentionCount > 0)
        (isZh ? '$attentionCount 预警' : '$attentionCount warn'),
      if (criticalCount == 0 && attentionCount == 0)
        (isZh ? '$healthyCount 正常' : '$healthyCount healthy'),
      if (maxTemp != null)
        (isZh ? '最高 $maxTemp°C' : 'max $maxTemp°C'),
      if (scrutinyVm?.isReachable == true) 'Scrutiny',
    ];

    final badgeText = criticalCount > 0
        ? (isZh ? '$criticalCount 故障' : '$criticalCount Crit')
        : attentionCount > 0
            ? (isZh ? '$attentionCount 预警' : '$attentionCount Warn')
            : (isZh
                ? '$healthyCount/${entries.length} 正常'
                : '$healthyCount/${entries.length} OK');

    return PoolDeckCollapsibleCard(
      key: const Key('overview_drive_matrix_card'),
      headerKey: const Key('overview_drive_matrix_header'),
      persistKey: 'overview_drive_matrix',
      initiallyExpanded: true,
      forceExpandWhenAlerting: criticalCount > 0,
      leadingIcon: Icons.grid_view_rounded,
      accentColor: accentColor,
      accentBackgroundColor: accentBg,
      title: isZh ? '全机硬盘健康点阵' : 'Drive Health Matrix',
      summaryText: summaryParts.join(' · '),
      headerPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      trailingBadge: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: accentBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          badgeText,
          style: TextStyle(
            color: accentColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inlineHeaderActions: [
        IconButton(
          tooltip: isZh ? '管理盘位与 SMART' : 'Open Bays & SMART',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          icon: Icon(
            Icons.open_in_new_rounded,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onPressed: () => context.go('/storage'),
        ),
      ],
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          const spacing = 6.0;
          final cols = (constraints.maxWidth / 118).floor().clamp(3, 7);
          final tileWidth =
              ((constraints.maxWidth - spacing * (cols - 1)) / cols)
                  .clamp(92.0, 220.0);
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final item in evaluated)
                _buildBrick(
                  ctx,
                  theme: theme,
                  colors: colors,
                  width: tileWidth,
                  entry: item.entry,
                  health: item.health,
                  effectiveTemp: item.effectiveTemp,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBrick(
    BuildContext context, {
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required double width,
    required _MatrixDriveEntry entry,
    required DiskNativeHealthSummary health,
    required int? effectiveTemp,
  }) {
    final (ledColor, bgColor, borderColor) = switch (health.tier) {
      DiskNativeHealthTier.critical => (
          colors.critical,
          colors.criticalContainer.withValues(alpha: 0.72),
          colors.critical.withValues(alpha: 0.65),
        ),
      DiskNativeHealthTier.attention => (
          colors.attention,
          colors.attentionContainer.withValues(alpha: 0.62),
          colors.attention.withValues(alpha: 0.65),
        ),
      DiskNativeHealthTier.healthy => (
          colors.healthy,
          theme.colorScheme.surfaceContainerLow,
          colors.cardBorder,
        ),
    };

    final subRight = switch (health.tier) {
      DiskNativeHealthTier.critical ||
      DiskNativeHealthTier.attention =>
        health.shortBadgeLabel(isZh: isZh),
      DiskNativeHealthTier.healthy => entry.poolOrGroupTag,
    };

    final tempStr =
        effectiveTemp != null && effectiveTemp > 0 ? '$effectiveTemp°C' : '—';

    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('overview_drive_brick_${entry.deviceName}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => showDriveHardwareDetailModal(
            context,
            deviceName: entry.deviceName,
            disk: entry.disk,
            roleLabel: entry.roleLabel,
            status: entry.status,
            needsReplacement: entry.needsReplacement,
            readErrors: entry.readErrors,
            writeErrors: entry.writeErrors,
            checksumErrors: entry.checksumErrors,
            showIoErrors: entry.showIoErrors,
          ),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: ledColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        entry.deviceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    if (health.tier != DiskNativeHealthTier.healthy)
                      Icon(
                        health.tier == DiskNativeHealthTier.critical
                            ? Icons.error_outline_rounded
                            : Icons.warning_amber_rounded,
                        size: 12,
                        color: ledColor,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      tempStr,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: effectiveTemp != null && effectiveTemp >= 52
                            ? colors.critical
                            : effectiveTemp != null && effectiveTemp >= 45
                                ? colors.attention
                                : theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        subRight,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: health.tier == DiskNativeHealthTier.healthy
                              ? theme.colorScheme.onSurfaceVariant
                              : ledColor,
                          fontWeight: health.tier == DiskNativeHealthTier.healthy
                              ? FontWeight.w500
                              : FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact 2-column Bento overview card summarizing running Apps/VMs with
/// one-click portal launch alongside 3-2-1 Data Protection task posture.
class _DesktopWorkloadsAndProtectionCard extends StatelessWidget {
  const _DesktopWorkloadsAndProtectionCard({
    required this.snapshot,
    required this.vm,
    required this.dpVm,
    required this.isZh,
  });

  final DashboardSnapshot snapshot;
  final DashboardViewModel vm;
  final DataProtectionViewModel? dpVm;
  final bool isZh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    final runningApps = snapshot.installedApps
        .where((a) => a.isRunning)
        .toList(growable: false)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final runningVms = snapshot.vms
        .where((v) => v.isRunning)
        .toList(growable: false);

    final snapActive = (dpVm?.loaded ?? false)
        ? dpVm!.activeLocalSnapshotCount
        : snapshot.snapshotTasks.where((t) => t.enabled).length;
    final cloudActive = (dpVm?.loaded ?? false)
        ? dpVm!.activeOffsiteCloudCount
        : snapshot.cloudSyncs.where((t) => t.enabled).length;
    final replActive = (dpVm?.loaded ?? false)
        ? dpVm!.activeReplicationAndRsyncCount
        : snapshot.replications.where((t) => t.enabled).length;
    final totalProtectionActive = snapActive + cloudActive + replActive;

    final summaryText = isZh
        ? '${runningApps.length}/${snapshot.installedApps.length} 应用运行中 · '
            '${runningVms.length}/${snapshot.vms.length} 虚拟机 · '
            '$totalProtectionActive 项保护启用'
        : '${runningApps.length}/${snapshot.installedApps.length} apps · '
            '${runningVms.length}/${snapshot.vms.length} VMs · '
            '$totalProtectionActive protection tasks active';

    Widget buildWorkloadsPane() {
      final shownApps = runningApps.take(6).toList(growable: false);
      final extraApps = runningApps.length - shownApps.length;
      final shownVms = runningVms.take(2).toList(growable: false);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isZh ? '活跃应用与虚拟机' : 'Running Apps & VMs',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => context.go('/apps'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    isZh
                        ? '全部 ${snapshot.installedApps.length} >'
                        : 'All ${snapshot.installedApps.length} >',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (shownApps.isEmpty && shownVms.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.apps_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isZh
                          ? '暂无运行中的应用或虚拟机'
                          : 'No running apps or VMs yet',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => context.go('/apps'),
                    child: Text(isZh ? '前往部署' : 'Explore'),
                  ),
                ],
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final app in shownApps)
                  Builder(
                    builder: (_) {
                      final portalUrl = vm.effectivePortalUrlFor(app);
                      return InkWell(
                        key: Key('overview_app_chip_${app.name}'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          final uri = portalUrl != null
                              ? Uri.tryParse(portalUrl)
                              : null;
                          if (uri != null) {
                            vm.openNativeWebUi(uri);
                          } else {
                            context.go('/apps');
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: colors.healthy,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 112),
                                child: Text(
                                  app.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (portalUrl != null) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 11,
                                  color: theme.colorScheme.primary,
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                for (final v in shownVms)
                  InkWell(
                    key: Key('overview_vm_chip_${v.id}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => context.go('/virtualization'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondaryContainer
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.colorScheme.secondary
                              .withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.computer_rounded,
                            size: 12,
                            color: theme.colorScheme.secondary,
                          ),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 110),
                            child: Text(
                              v.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (extraApps > 0)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => context.go('/apps'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer
                            .withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '+$extraApps',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      );
    }

    Widget protectionRow({
      required IconData icon,
      required String label,
      required int activeCount,
    }) {
      final hasActive = activeCount > 0;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Icon(
              icon,
              size: 14,
              color: hasActive
                  ? colors.healthy
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              hasActive
                  ? (isZh ? '$activeCount 启用' : '$activeCount on')
                  : (isZh ? '未配置' : 'None'),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: hasActive
                    ? colors.healthy
                    : theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    Widget buildProtectionPane() {
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => context.go('/storage?tab=protection'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isZh ? '3-2-1 保护态势' : '3-2-1 Protection',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    isZh ? '管理 >' : 'Manage >',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              protectionRow(
                icon: Icons.history_rounded,
                label: isZh ? '定期快照' : 'Local Snapshots',
                activeCount: snapActive,
              ),
              protectionRow(
                icon: Icons.cloud_upload_outlined,
                label: isZh ? '异地云备份' : 'Cloud Sync / Restic',
                activeCount: cloudActive,
              ),
              protectionRow(
                icon: Icons.sync_alt_rounded,
                label: isZh ? 'ZFS 复制 / Rsync' : 'Replication / Rsync',
                activeCount: replActive,
              ),
            ],
          ),
        ),
      );
    }

    return PoolDeckCollapsibleCard(
      key: const Key('overview_workloads_card'),
      headerKey: const Key('overview_workloads_header'),
      persistKey: 'overview_workloads_protection',
      initiallyExpanded: true,
      leadingIcon: Icons.widgets_outlined,
      accentColor: theme.colorScheme.primary,
      title: isZh ? '活跃工作负载与 3-2-1 保护' : 'Active Workloads & 3-2-1 Protection',
      summaryText: summaryText,
      headerPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      inlineHeaderActions: [
        IconButton(
          tooltip: isZh ? '前往应用中心' : 'Open Apps Center',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          icon: Icon(
            Icons.open_in_new_rounded,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onPressed: () => context.go('/apps'),
        ),
      ],
      child: LayoutBuilder(
        builder: (ctx, c) {
          if (c.maxWidth >= 460) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: buildWorkloadsPane()),
                const SizedBox(width: 12),
                Expanded(flex: 5, child: buildProtectionPane()),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildWorkloadsPane(),
              const SizedBox(height: 10),
              buildProtectionPane(),
            ],
          );
        },
      ),
    );
  }
}
