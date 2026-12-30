import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';

export 'pooldeck_security_and_dry_run_dialogs.dart';
export 'pooldeck_job_progress_dialog.dart';
export 'pooldeck_onboarding_and_session_widgets.dart';
export 'pooldeck_write_scope.dart';


/// Confirmation dialog required before removing any saved TrueNAS server
/// profile (preventing accidental one-tap deletion of credentials & pins).
Future<bool> confirmDeleteServerProfileDialog(
  BuildContext context,
  NasServerProfile profile,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) {
      final l10n = AppLocalizations.of(dialogCtx);
      final colors = dialogCtx.semanticColors;
      return AlertDialog(
        key: const Key('confirm_delete_server_dialog'),
        title: Text(l10n.pdUiDelete((profile.name).toString())),
        content: SingleChildScrollView(
          child: Text(l10n.pdUiRemovesThisSavedServerProfile),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l10n.tofuCancel),
          ),
          FilledButton(
            key: const Key('confirm_delete_server_btn'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.criticalFill,
              foregroundColor: colors.onCriticalFill,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(l10n.vaultDelete),
          ),
        ],
      );
    },
  );
  return result == true;
}

/// Rounded squircle icon container used across cards, wizards, and empty states.
class SquircleIconBadge extends StatelessWidget {
  const SquircleIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.backgroundColor,
    this.size = 42,
    this.iconSize,
    this.borderRadius,
  });

  final IconData icon;
  final Color color;
  final Color? backgroundColor;
  final double size;
  final double? iconSize;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? (size * 0.31);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        icon,
        color: color,
        size: iconSize ?? (size * 0.52),
      ),
    );
  }
}

/// Surface card adapting to Simple (18px warm soft shadow) and Pro (12px crisp
/// 1px border) visual density with subtle desktop hover lift.
class PoolDeckHoverCard extends StatefulWidget {
  const PoolDeckHoverCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.borderColor,
    this.borderRadius,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final double? borderRadius;
  final Color? backgroundColor;

  @override
  State<PoolDeckHoverCard> createState() => _PoolDeckHoverCardState();
}

class _PoolDeckHoverCardState extends State<PoolDeckHoverCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final isCompactPro = context.isCompactProTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final surface = widget.backgroundColor ??
        theme.cardTheme.color ??
        theme.colorScheme.surface;
    final defaultBorder = widget.borderColor ?? colors.cardBorder;
    final activeBorder = _hovered
        ? theme.colorScheme.primary.withValues(alpha: 0.42)
        : defaultBorder;
    final radius = BorderRadius.circular(
      widget.borderRadius ?? context.poolDeckCardRadius,
    );

    final inner = widget.padding != null
        ? Padding(padding: widget.padding!, child: widget.child)
        : widget.child;

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration:
            disableAnimations ? Duration.zero : const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        transform: (!disableAnimations && _hovered && widget.onTap != null)
            ? Matrix4.translationValues(0, -1.5, 0)
            : Matrix4.identity(),
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: activeBorder),
          boxShadow: isCompactPro
              ? (_hovered && widget.onTap != null
                  ? [
                      BoxShadow(
                        color: colors.cardShadow,
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null)
              : [
                  BoxShadow(
                    color: colors.cardShadow,
                    blurRadius: _hovered ? 18 : 10,
                    offset: Offset(0, _hovered ? 6 : 3),
                  ),
                ],
        ),
        child: Material(
          color: surface,
          surfaceTintColor: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: widget.onTap != null
              ? InkWell(
                  borderRadius: radius,
                  onTap: widget.onTap,
                  child: inner,
                )
              : inner,
        ),
      ),
    );
  }
}

/// Constrains single-column desktop forms and settings views to a comfortable
/// reading width (default 920px, left-aligned) so inputs never stretch across
/// ultra-wide monitors.
class PoolDeckFormConstrainedBody extends StatelessWidget {
  const PoolDeckFormConstrainedBody({
    super.key,
    required this.child,
    this.maxWidth = 920,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Renders static, non-interactive metadata segments with crisp inline spacing
/// and zero orphan trailing dots across narrow or wide viewports.
class PoolDeckMetaDotRow extends StatelessWidget {
  const PoolDeckMetaDotRow({
    super.key,
    required this.items,
  });

  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return Wrap(
      spacing: 6,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final item in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: colors.cardBorder.withValues(alpha: 0.7),
              ),
            ),
            child: item,
          ),
      ],
    );
  }
}

class _DashedRoundedBorderPainter extends CustomPainter {
  const _DashedRoundedBorderPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;
  static const double _strokeWidth = 1.2;
  static const double _dashWidth = 4.0;
  static const double _dashGap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(_strokeWidth / 2),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + _dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += _dashWidth + _dashGap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class ConnectionBadgePill extends StatelessWidget {
  const ConnectionBadgePill({
    super.key,
    required this.endpointType,
    this.compact = false,
  });

  final ActiveEndpointType endpointType;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;

    final (label, color, bg, icon) = switch (endpointType) {
      ActiveEndpointType.lan => (
          l10n.connBadgeLan,
          colors.healthy,
          colors.healthyContainer,
          Icons.wifi_rounded,
        ),
      ActiveEndpointType.remote => (
          l10n.connBadgeRemote,
          Theme.of(context).colorScheme.primary,
          Theme.of(context).colorScheme.primaryContainer,
          Icons.vpn_lock_rounded,
        ),
      ActiveEndpointType.demo => (
          l10n.connBadgeDemo,
          colors.sandbox,
          colors.sandboxContainer,
          Icons.science_rounded,
        ),
    };

    final isDemo = endpointType == ActiveEndpointType.demo;
    final pillRadius = isDemo ? 8.0 : 999.0;
    final content = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(pillRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 13 : 15, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
    if (!isDemo) return content;
    return CustomPaint(
      foregroundPainter: _DashedRoundedBorderPainter(
        color: color.withValues(alpha: 0.65),
        radius: pillRadius,
      ),
      child: content,
    );
  }
}

class HealthStatusBanner extends StatelessWidget {
  const HealthStatusBanner({
    super.key,
    required this.level,
    required this.alertCount,
    this.driveCriticalCount = 0,
    this.driveAttentionCount = 0,
    this.hasNoPools = false,
    this.isOfflineStale = false,
    this.trailing,
    this.onTapAlerts,
  });

  final OverallHealthLevel level;
  final int alertCount;
  final int driveCriticalCount;
  final int driveAttentionCount;
  final bool hasNoPools;
  final bool isOfflineStale;
  final Widget? trailing;
  final VoidCallback? onTapAlerts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final theme = Theme.of(context);

    final (title, subtitle, accentColor, icon) = isOfflineStale
        ? (
            l10n.healthOfflineStaleTitle,
            l10n.healthOfflineStaleSubtitle,
            colors.neutralBadge,
            Icons.cloud_off_rounded,
          )
        : switch (level) {
            OverallHealthLevel.healthy => (
                l10n.healthAllGoodTitle,
                alertCount > 0
                    ? l10n.healthAllGoodWithInfoSubtitle(alertCount)
                    : l10n.healthAllGoodSubtitle,
                colors.healthy,
                Icons.verified_user_rounded,
              ),
            OverallHealthLevel.attention when hasNoPools && alertCount == 0 => (
                AppLocalizations.of(context).pdUiReadyToSetUpYour,
                AppLocalizations.of(context).pdUiFollowThe3StepSetup,
                theme.colorScheme.primary,
                Icons.rocket_launch_rounded,
              ),
            OverallHealthLevel.attention => (
                l10n.healthAttentionTitle,
                alertCount > 0
                    ? l10n.healthAttentionSubtitle(alertCount)
                    : (driveAttentionCount > 0
                        ? (AppLocalizations.of(context).pdUiDriveSReportedSmartOr(
                            (driveAttentionCount).toString(),
                          ))
                        : l10n.healthAttentionSubtitle(1)),
                colors.attention,
                Icons.warning_amber_rounded,
              ),
            OverallHealthLevel.critical => (
                l10n.healthCriticalTitle,
                driveCriticalCount > 0 && alertCount == 0
                    ? (AppLocalizations.of(context).pdUiDriveSReportedCriticalSmart(
                        (driveCriticalCount).toString(),
                      ))
                    : l10n.healthCriticalSubtitle,
                colors.critical,
                Icons.gpp_maybe_rounded,
              ),
          };

    final canTapAlerts = !isOfflineStale && onTapAlerts != null && alertCount > 0;
    final surface = isOfflineStale
        ? colors.neutralBadgeContainer.withValues(alpha: 0.55)
        : (theme.cardTheme.color ?? theme.colorScheme.surface);
    final radius = BorderRadius.circular(context.isCompactProTheme ? 10 : 12);

    final innerContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: LayoutBuilder(
        builder: (ctx, outerConstraints) => _buildBannerContent(
          ctx,
          outerConstraints: outerConstraints,
          theme: theme,
          title: title,
          subtitle: subtitle,
          accentColor: accentColor,
          icon: icon,
          canTapAlerts: canTapAlerts,
        ),
      ),
    );

    return Container(
      key: const Key('health_status_banner'),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: radius,
        border: Border.all(
          color: (isOfflineStale || level == OverallHealthLevel.healthy)
              ? colors.cardBorder
              : accentColor.withValues(alpha: 0.32),
        ),
      ),
      child: canTapAlerts
          ? Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('health_status_banner_alerts_tap'),
                borderRadius: radius,
                onTap: onTapAlerts,
                child: innerContent,
              ),
            )
          : innerContent,
    );
  }

  Widget _buildBannerContent(
    BuildContext ctx, {
    required BoxConstraints outerConstraints,
    required ThemeData theme,
    required String title,
    required String subtitle,
    required Color accentColor,
    required IconData icon,
    required bool canTapAlerts,
  }) {
    final isNarrow = outerConstraints.maxWidth < 380;
    final alertPill = canTapAlerts
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: accentColor.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    AppLocalizations.of(ctx)
                        .pdUiViewAlertS((alertCount).toString()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 14, color: accentColor),
              ],
            ),
          )
        : null;

    final headerRow = Row(
      children: [
        Container(
          width: 4,
          height: 24,
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        Icon(icon, color: accentColor, size: 19),
        const SizedBox(width: 9),
        Expanded(
          child: LayoutBuilder(
            builder: (_, c) => _buildTitleSubtitle(
              theme: theme,
              title: title,
              subtitle: subtitle,
              inlineSub: c.maxWidth >= 480,
            ),
          ),
        ),
        if (!isNarrow && alertPill != null) ...[
          const SizedBox(width: 8),
          alertPill,
        ],
        if (!isNarrow && trailing != null) ...[
          const SizedBox(width: 10),
          trailing!,
        ],
      ],
    );

    if (!isNarrow || (alertPill == null && trailing == null)) return headerRow;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        headerRow,
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [?alertPill, ?trailing],
        ),
      ],
    );
  }

  Widget _buildTitleSubtitle({
    required ThemeData theme,
    required String title,
    required String subtitle,
    required bool inlineSub,
  }) {
    if (inlineSub) {
      return Row(
        children: [
          Flexible(
            flex: 0,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.1,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class CapacityBreakdownBar extends StatelessWidget {
  const CapacityBreakdownBar({
    super.key,
    required this.ratio,
    required this.label,
    this.isWarning = false,
  });

  final double ratio;
  final String label;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final clamped = ratio.clamp(0.0, 1.0);
    final colors = context.semanticColors;
    final barColor = isWarning || clamped > 0.85
        ? colors.attention
        : Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${(clamped * 100).round()}%',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: barColor,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: clamped,
            minHeight: 8,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
      ],
    );
  }
}

class GuardrailBadge extends StatelessWidget {
  const GuardrailBadge({
    super.key,
    required this.assessment,
    this.hideStandardEditable = false,
  });

  final GuardrailAssessment assessment;
  final bool hideStandardEditable;

  @override
  Widget build(BuildContext context) {
    if (hideStandardEditable &&
        assessment.status == GuardrailStatus.standardEditable) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final isReadOnlySession = SessionAccessPolicy.of(context).isReadOnlySession;

    final (label, fg, bg, icon) = switch (assessment.status) {
      GuardrailStatus.managed => (
          l10n.guardrailManagedLabel,
          colors.healthy,
          colors.healthyContainer,
          Icons.check_circle_outline_rounded,
        ),
      GuardrailStatus.standardEditable => isReadOnlySession
          ? (
              l10n.guardrailSessionReadOnlyLabel,
              colors.neutralBadge,
              colors.neutralBadgeContainer,
              Icons.visibility_outlined,
            )
          : (
              l10n.guardrailEditableLabel,
              colors.neutralBadge,
              colors.neutralBadgeContainer,
              Icons.tune_rounded,
            ),
      GuardrailStatus.readOnlyProtected => (
          l10n.guardrailReadOnlyLabel,
          colors.guardrail,
          colors.guardrailContainer,
          Icons.shield_outlined,
        ),
    };

    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: assessment.isReadOnly
            ? Border.all(color: fg.withValues(alpha: 0.25))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );

    if (assessment.isReadOnly) {
      final resolvedReasons = l10n.resolveMessages(assessment.reasonMessages);
      return Tooltip(
        message: resolvedReasons.isNotEmpty
            ? '${l10n.guardrailReadOnlyTooltip}\n• ${resolvedReasons.join('\n• ')}'
            : l10n.guardrailReadOnlyTooltip,
        child: badge,
      );
    }
    return badge;
  }
}

