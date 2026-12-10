import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';

/// Unified PoolDeck Design System collapsible container (L2 / L3 folding tier).
///
/// Enforces the PoolDeck folding rule: even when collapsed, the header ALWAYS
/// surfaces a high-density summary ([summaryText] / [trailingBadge]) so users
/// can scan system posture at a glance without tap fatigue.
///
/// Supports both uncontrolled ([initiallyExpanded]) and controlled ([expanded])
/// usage (e.g. parent "Expand all / Collapse all" toolbars).
class PoolDeckCollapsibleCard extends StatefulWidget {
  const PoolDeckCollapsibleCard({
    super.key,
    required this.title,
    required this.child,
    this.headerKey,
    this.subtitle,
    this.summaryText,
    this.leadingIcon,
    this.leadingWidget,
    this.accentColor,
    this.accentBackgroundColor,
    this.trailingBadge,
    this.initiallyExpanded = false,
    this.expanded,
    this.onExpansionChanged,
    this.embedded = false,
    this.borderRadius = 18,
    this.headerPadding,
    this.contentPadding,
  });

  final Key? headerKey;
  final String title;
  final String? subtitle;
  final String? summaryText;
  final IconData? leadingIcon;
  final Widget? leadingWidget;
  final Color? accentColor;
  final Color? accentBackgroundColor;
  final Widget? trailingBadge;
  final bool initiallyExpanded;
  final bool? expanded;
  final ValueChanged<bool>? onExpansionChanged;
  final bool embedded;
  final double borderRadius;
  final EdgeInsetsGeometry? headerPadding;
  final EdgeInsetsGeometry? contentPadding;
  final Widget child;

  @override
  State<PoolDeckCollapsibleCard> createState() =>
      _PoolDeckCollapsibleCardState();
}

class _PoolDeckCollapsibleCardState extends State<PoolDeckCollapsibleCard> {
  late bool _localExpanded = widget.expanded ?? widget.initiallyExpanded;

  bool get _isExpanded => widget.expanded ?? _localExpanded;

  @override
  void didUpdateWidget(covariant PoolDeckCollapsibleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded != null && widget.expanded != oldWidget.expanded) {
      _localExpanded = widget.expanded!;
    }
  }

  void _toggle() {
    final next = !_isExpanded;
    if (widget.expanded == null) {
      setState(() => _localExpanded = next);
    }
    widget.onExpansionChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final radius = BorderRadius.circular(widget.borderRadius);
    final accent = widget.accentColor ?? theme.colorScheme.primary;
    final surface = widget.embedded
        ? theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.7)
        : (theme.cardTheme.color ?? theme.colorScheme.surface);

    final effectiveHeaderPad = widget.headerPadding ??
        EdgeInsets.symmetric(
          horizontal: widget.embedded ? 12 : 16,
          vertical: widget.embedded ? 10 : 13,
        );
    final effectiveContentPad = widget.contentPadding ??
        EdgeInsets.fromLTRB(
          widget.embedded ? 12 : 16,
          0,
          widget.embedded ? 12 : 16,
          widget.embedded ? 12 : 16,
        );

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: _isExpanded && !widget.embedded
              ? accent.withValues(alpha: 0.30)
              : colors.cardBorder,
        ),
        boxShadow: widget.embedded
            ? null
            : [
                BoxShadow(
                  color: colors.cardShadow,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: surface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: widget.headerKey,
              onTap: _toggle,
              child: Padding(
                padding: effectiveHeaderPad,
                child: Row(
                  children: [
                    if (widget.leadingWidget != null) ...[
                      widget.leadingWidget!,
                      const SizedBox(width: 10),
                    ] else if (widget.leadingIcon != null) ...[
                      SquircleIconBadge(
                        icon: widget.leadingIcon!,
                        color: accent,
                        backgroundColor: widget.accentBackgroundColor,
                        size: widget.embedded ? 30 : 36,
                        iconSize: widget.embedded ? 16 : 19,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: (widget.embedded
                                    ? theme.textTheme.titleSmall
                                    : theme.textTheme.titleSmall)
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if ((widget.summaryText != null &&
                                  widget.summaryText!.isNotEmpty) ||
                              (widget.subtitle != null &&
                                  widget.subtitle!.isNotEmpty)) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.summaryText ?? widget.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (widget.trailingBadge != null) ...[
                      const SizedBox(width: 8),
                      widget.trailingBadge!,
                    ],
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: _isExpanded ? 0.5 : 0.0,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (disableAnimations)
              if (_isExpanded)
                Padding(
                  padding: effectiveContentPad,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(
                        height: 1,
                        color: colors.cardBorder.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 12),
                      widget.child,
                    ],
                  ),
                )
              else
                const SizedBox.shrink()
            else
              AnimatedCrossFade(
                duration: duration,
                sizeCurve: Curves.easeOutCubic,
                firstChild: const SizedBox(width: double.infinity, height: 0),
                secondChild: Padding(
                  padding: effectiveContentPad,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(
                        height: 1,
                        color: colors.cardBorder.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 12),
                      widget.child,
                    ],
                  ),
                ),
                crossFadeState: _isExpanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
              ),
          ],
        ),
      ),
    );
  }
}

/// Compact single-line expandable item (L3 detail tier) used inside Security
/// Audit domains, Config Diff timelines, and secondary telemetry lists.
///
/// Collapsed height is strictly 1 compact line:
/// `[status icon] title`  ...  `[summary pill] [▾]`
class PoolDeckCollapsibleRow extends StatefulWidget {
  const PoolDeckCollapsibleRow({
    super.key,
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.expandedBody,
    this.rowKey,
    this.statusLabel,
    this.summaryHint,
    this.dimmed = false,
    this.initiallyExpanded = false,
    this.expanded,
    this.onExpansionChanged,
  });

  final Key? rowKey;
  final String title;
  final IconData icon;
  final Color accentColor;
  final String? statusLabel;
  final String? summaryHint;
  final bool dimmed;
  final bool initiallyExpanded;
  final bool? expanded;
  final ValueChanged<bool>? onExpansionChanged;
  final Widget expandedBody;

  @override
  State<PoolDeckCollapsibleRow> createState() => _PoolDeckCollapsibleRowState();
}

class _PoolDeckCollapsibleRowState extends State<PoolDeckCollapsibleRow> {
  late bool _localExpanded = widget.expanded ?? widget.initiallyExpanded;

  bool get _isExpanded => widget.expanded ?? _localExpanded;

  @override
  void didUpdateWidget(covariant PoolDeckCollapsibleRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded != null && widget.expanded != oldWidget.expanded) {
      _localExpanded = widget.expanded!;
    }
  }

  void _toggle() {
    final next = !_isExpanded;
    if (widget.expanded == null) {
      setState(() => _localExpanded = next);
    }
    widget.onExpansionChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 160);
    final effectiveAccent = widget.dimmed
        ? theme.colorScheme.onSurfaceVariant
        : widget.accentColor;

    final rowRadius = BorderRadius.circular(13);
    final rowSurface = _isExpanded
        ? theme.colorScheme.surfaceContainerLowest
        : theme.colorScheme.surface;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: rowRadius,
        border: Border.all(
          color: _isExpanded
              ? effectiveAccent.withValues(alpha: 0.35)
              : colors.cardBorder,
        ),
      ),
      child: Material(
        color: rowSurface,
        borderRadius: rowRadius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: widget.rowKey,
              onTap: _toggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(widget.icon, size: 17, color: effectiveAccent),
                    const SizedBox(width: 9),
                    Expanded(
                      flex: 2,
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: widget.dimmed
                              ? theme.colorScheme.onSurfaceVariant
                              : null,
                          decoration: widget.dimmed
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    if (widget.summaryHint != null &&
                        widget.summaryHint!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: Text(
                            widget.summaryHint!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (widget.statusLabel != null &&
                        widget.statusLabel!.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 110),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: effectiveAccent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            widget.statusLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: effectiveAccent,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _isExpanded ? 0.5 : 0.0,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (disableAnimations)
              if (_isExpanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(
                        height: 1,
                        color: colors.cardBorder.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 10),
                      widget.expandedBody,
                    ],
                  ),
                )
              else
                const SizedBox.shrink()
            else
              AnimatedCrossFade(
                duration: duration,
                sizeCurve: Curves.easeOutCubic,
                firstChild: const SizedBox(width: double.infinity, height: 0),
                secondChild: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(
                        height: 1,
                        color: colors.cardBorder.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 10),
                      widget.expandedBody,
                    ],
                  ),
                ),
                crossFadeState: _isExpanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
              ),
          ],
        ),
      ),
    );
  }
}
