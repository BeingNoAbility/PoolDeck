import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';

/// Compact read-only / RBAC / API-guard notice banner shown inside ops panels
/// and action sheets when write access is restricted for the current session.
class OpsReadOnlyNoticeBanner extends StatelessWidget {
  const OpsReadOnlyNoticeBanner({
    super.key,
    this.decision,
    this.requiredRpcMethods = const [],
  });

  final AccessDecision? decision;
  final Iterable<String> requiredRpcMethods;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final evaluated = decision ??
        SessionAccessPolicy.of(context)
            .evaluateWrite(requiredMethods: requiredRpcMethods);
    final effective = evaluated.isLocked
        ? evaluated
        : const AccessDecision.locked(AccessLockReason.clientReadOnly);

    final (bgColor, borderColor, iconColor) = switch (effective.lockReason!) {
      AccessLockReason.clientReadOnly => (
          theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
          theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          theme.colorScheme.primary,
        ),
      AccessLockReason.serverReadOnly || AccessLockReason.serverRbacDenied => (
          colors.guardrailContainer.withValues(alpha: 0.65),
          colors.guardrail.withValues(alpha: 0.35),
          colors.guardrail,
        ),
      AccessLockReason.apiIncompatible => (
          colors.criticalContainer.withValues(alpha: 0.65),
          colors.critical.withValues(alpha: 0.45),
          colors.critical,
        ),
    };

    return Container(
      key: const Key('ops_readonly_notice_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            effective.icon,
            size: 18,
            color: iconColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              effective.localizedBannerMessage(l10n),
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact rounded status pill used on collapsible headers & status cards.
class SoftBadgePill extends StatelessWidget {
  const SoftBadgePill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final effectiveColor =
        color == theme.colorScheme.outline ? colors.neutralBadge : color;
    final bgColor = colors.softContainerFor(effectiveColor, fallbackAlpha: 0.14);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: effectiveColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: effectiveColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: effectiveColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
