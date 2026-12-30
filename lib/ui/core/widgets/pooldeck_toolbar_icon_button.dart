import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';

/// Unified PoolDeck secondary toolbar icon button:
/// - Visual 34×34px rounded-rect (`controlRadius`, `cardBorder`) replacing
///   visually inconsistent circular `IconButton.outlined`.
/// - Touch-accessible minimum tap area (`>= 44dp` when [ensureMobileTouchTarget]
///   is enabled) and full [Semantics] + [Tooltip].
class PoolDeckToolbarIconButton extends StatelessWidget {
  const PoolDeckToolbarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.activeColor,
    this.activeBackgroundColor,
    this.badgeCount,
    this.showPulseDot = false,
    this.isLoading = false,
    this.ensureMobileTouchTarget = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final Color? activeColor;
  final Color? activeBackgroundColor;
  final int? badgeCount;
  final bool showPulseDot;
  final bool isLoading;
  final bool ensureMobileTouchTarget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final radius = BorderRadius.circular(context.poolDeckControlRadius);
    final fg = active
        ? (activeColor ?? theme.colorScheme.primary)
        : (onPressed == null
            ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.42)
            : theme.colorScheme.onSurfaceVariant);
    final bg = active
        ? (activeBackgroundColor ??
            (activeColor ?? theme.colorScheme.primary).withValues(alpha: 0.14))
        : (theme.cardTheme.color ?? theme.colorScheme.surface);
    final border = active
        ? (activeColor ?? theme.colorScheme.primary).withValues(alpha: 0.42)
        : colors.cardBorder;

    final box = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(color: border),
      ),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (isLoading)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            )
          else
            Icon(icon, size: 18, color: fg),
          if (badgeCount != null && badgeCount! > 0)
            Positioned(
              top: -4,
              right: -4,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.25,
                child: Container(
                  key: const Key('toolbar_icon_alert_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: colors.criticalFill,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeCount! > 99 ? '99+' : '$badgeCount',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      color: colors.onCriticalFill,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            )
          else if (showPulseDot)
            Positioned(
              top: 5,
              right: 5,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );

    final tapBox = ensureMobileTouchTarget
        ? ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Center(child: box),
          )
        : box;

    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onPressed,
            child: tapBox,
          ),
        ),
      ),
    );
  }
}
