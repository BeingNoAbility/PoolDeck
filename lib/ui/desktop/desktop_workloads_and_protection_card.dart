import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:provider/provider.dart';

/// Compact 2-column Bento overview card summarizing running Apps/VMs with
/// one-click portal launch alongside 3-2-1 Data Protection task posture.
/// Scopes its own [DataProtectionViewModel] watch to avoid full-page rebuilds.
class DesktopWorkloadsAndProtectionCard extends StatelessWidget {
  const DesktopWorkloadsAndProtectionCard({
    super.key,
    required this.snapshot,
    required this.vm,
  });

  final DashboardSnapshot snapshot;
  final DashboardViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dpVm = Provider.of<DataProtectionViewModel?>(context);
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

    final summaryText = l10n.deskAppsVmsProtectionTasksActive(
      runningApps.length.toString(),
      snapshot.installedApps.length.toString(),
      runningVms.length.toString(),
      snapshot.vms.length.toString(),
      totalProtectionActive.toString(),
    );

    return PoolDeckCollapsibleCard(
      key: const Key('overview_workloads_card'),
      headerKey: const Key('overview_workloads_header'),
      persistKey: 'overview_workloads_protection',
      initiallyExpanded: true,
      leadingIcon: Icons.widgets_outlined,
      accentColor: theme.colorScheme.primary,
      title: l10n.deskActiveWorkloads321,
      summaryText: summaryText,
      headerPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      inlineHeaderActions: [
        IconButton(
          tooltip: l10n.deskOpenAppsCenter,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          icon: Icon(
            Icons.arrow_forward_rounded,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onPressed: () => context.go('/apps'),
        ),
      ],
      child: LayoutBuilder(
        builder: (ctx, c) {
          final workloadsPane = _buildWorkloadsPane(
            context,
            l10n: l10n,
            theme: theme,
            colors: colors,
            runningApps: runningApps,
            runningVms: runningVms,
          );
          final protectionPane = _buildProtectionPane(
            context,
            l10n: l10n,
            theme: theme,
            colors: colors,
            snapActive: snapActive,
            cloudActive: cloudActive,
            replActive: replActive,
          );
          if (c.maxWidth >= 460) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: workloadsPane),
                const SizedBox(width: 12),
                Expanded(flex: 5, child: protectionPane),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [workloadsPane, const SizedBox(height: 10), protectionPane],
          );
        },
      ),
    );
  }

  Widget _buildWorkloadsPane(
    BuildContext context, {
    required AppLocalizations l10n,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required List<dynamic> runningApps,
    required List<dynamic> runningVms,
  }) {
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
                l10n.deskRunningAppsVms,
                style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => context.go('/apps'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  l10n.deskAll(snapshot.installedApps.length.toString()),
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
                    l10n.deskNoRunningAppsOrVms,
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
                  child: Text(l10n.deskExplore),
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
                _buildAppQuickChip(context, app, theme, colors),
              for (final v in shownVms) _buildVmQuickChip(context, v, theme),
              if (extraApps > 0)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => context.go('/apps'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.55),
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

  Widget _buildAppQuickChip(
    BuildContext context,
    dynamic app,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final portalUrl = vm.effectivePortalUrlFor(app);
    return InkWell(
      key: Key('overview_app_chip_${app.name}'),
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        final uri = portalUrl != null ? Uri.tryParse(portalUrl) : null;
        if (uri != null) {
          vm.openNativeWebUi(uri);
        } else {
          context.go('/apps');
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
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
              decoration: BoxDecoration(color: colors.healthy, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 112),
              child: Text(
                app.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (portalUrl != null) ...[
              const SizedBox(width: 4),
              Icon(Icons.arrow_forward_rounded, size: 11, color: theme.colorScheme.primary),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVmQuickChip(BuildContext context, dynamic v, ThemeData theme) =>
      InkWell(
        key: Key('overview_vm_chip_${v.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => context.go('/virtualization'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: theme.colorScheme.secondary.withValues(alpha: 0.35),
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
                  style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildProtectionPane(
    BuildContext context, {
    required AppLocalizations l10n,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required int snapActive,
    required int cloudActive,
    required int replActive,
  }) =>
      InkWell(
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
                      l10n.desk321Protection,
                      style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    l10n.deskManage,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _buildProtectionRow(
                theme: theme,
                colors: colors,
                l10n: l10n,
                icon: Icons.history_rounded,
                label: l10n.deskLocalSnapshots,
                activeCount: snapActive,
              ),
              _buildProtectionRow(
                theme: theme,
                colors: colors,
                l10n: l10n,
                icon: Icons.cloud_upload_outlined,
                label: l10n.deskCloudSyncRestic,
                activeCount: cloudActive,
              ),
              _buildProtectionRow(
                theme: theme,
                colors: colors,
                l10n: l10n,
                icon: Icons.sync_alt_rounded,
                label: l10n.deskReplicationRsync,
                activeCount: replActive,
              ),
            ],
          ),
        ),
      );

  Widget _buildProtectionRow({
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required AppLocalizations l10n,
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
            color: hasActive ? colors.healthy : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            hasActive ? l10n.deskOn(activeCount.toString()) : l10n.auditCheckNone,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: hasActive ? colors.healthy : theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
