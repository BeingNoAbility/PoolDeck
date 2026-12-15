import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/global_activity_center_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_toolbar_icon_button.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Persistent top-bar triggers for **Activity Center (Alerts & Background Jobs)**:
/// - Mobile (`compact: true`): merges Alerts & Jobs into a single `>= 44dp`
///   touch-target Activity Bell button so the 390px AppBar stays uncluttered.
/// - Desktop (`compact: false`): preserves two dedicated toolbar buttons opening
///   the 2-tab Activity Center pre-focused on Jobs (`tab=1`) or Alerts (`tab=0`).
class GlobalJobsAndAlertsActions extends StatelessWidget {
  const GlobalJobsAndAlertsActions({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final alertCount = context.select<DashboardViewModel, int>(
      (vm) => vm.snapshot?.activeAlerts.length ?? 0,
    );
    final hasCritical = context.select<DashboardViewModel, bool>(
      (vm) =>
          vm.snapshot?.activeAlerts.any(
            (a) =>
                a.level.toUpperCase() == 'CRITICAL' ||
                a.level.toUpperCase() == 'ALERT' ||
                a.level.toUpperCase() == 'ERROR',
          ) ??
          false,
    );
    final hasRunningScan = context.select<DashboardViewModel, bool>(
      (vm) =>
          vm.snapshot?.pools.any(
            (p) =>
                p.dto.scan != null &&
                p.dto.scan!.state.toUpperCase() == 'SCANNING',
          ) ??
          false,
    );

    if (compact) {
      return PoolDeckToolbarIconButton(
        key: const Key('global_alerts_drawer_btn'),
        icon: alertCount > 0
            ? Icons.notifications_active_rounded
            : Icons.notifications_none_rounded,
        tooltip: AppLocalizations.of(context).alrtActivityCenterAlertsJobs,
        active: alertCount > 0,
        activeColor: hasCritical ? colors.critical : colors.attention,
        badgeCount: alertCount > 0 ? alertCount : null,
        showPulseDot: alertCount == 0 && hasRunningScan,
        ensureMobileTouchTarget: true,
        onPressed: () => GlobalActivityCenterSheet.show(context, initialTab: 0),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PoolDeckToolbarIconButton(
          key: const Key('global_jobs_drawer_btn'),
          icon: Icons.playlist_play_rounded,
          tooltip: AppLocalizations.of(context).alrtBackgroundJobsQueue,
          showPulseDot: hasRunningScan,
          onPressed: () =>
              GlobalActivityCenterSheet.show(context, initialTab: 1),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: AppLocalizations.of(context).alrtSystemAlerts,
          child: SizedBox(
            height: 34,
            child: OutlinedButton(
              key: const Key('global_alerts_drawer_btn'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(34, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(
                  color: alertCount > 0
                      ? (hasCritical ? colors.critical : colors.attention)
                          .withValues(alpha: 0.45)
                      : colors.cardBorder,
                ),
                foregroundColor: alertCount > 0
                    ? (hasCritical ? colors.critical : colors.attention)
                    : theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: () =>
                  GlobalActivityCenterSheet.show(context, initialTab: 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    alertCount > 0
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded,
                    size: 16,
                  ),
                  if (alertCount > 0) ...[
                    const SizedBox(width: 5),
                    Text(
                      '$alertCount',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Convenience wrapper opening the unified Activity Center focused on Alerts.
class GlobalAlertsDrawerSheet {
  const GlobalAlertsDrawerSheet._();

  static Future<void> show(BuildContext context) {
    return GlobalActivityCenterSheet.show(context, initialTab: 0);
  }
}

/// Convenience wrapper opening the unified Activity Center focused on Jobs.
class GlobalJobsDrawerSheet {
  const GlobalJobsDrawerSheet._();

  static Future<void> show(BuildContext context) {
    return GlobalActivityCenterSheet.show(context, initialTab: 1);
  }
}
