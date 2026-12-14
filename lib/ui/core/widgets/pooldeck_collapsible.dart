import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';

/// Marks descendants as living inside a [PoolDeckCollapsibleCard] so nested
/// [PoolDeckCollapsibleRow] items render in clean divider-separated flat mode
/// instead of creating multi-layer nested rounded cards.
class _PoolDeckCollapsibleScope extends InheritedWidget {
  const _PoolDeckCollapsibleScope({
    required this.insideCard,
    required super.child,
  });

  final bool insideCard;

  static bool isInsideCard(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_PoolDeckCollapsibleScope>()
            ?.insideCard ??
        false;
  }

  @override
  bool updateShouldNotify(_PoolDeckCollapsibleScope oldWidget) =>
      insideCard != oldWidget.insideCard;
}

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
    this.borderRadius,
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
  final double? borderRadius;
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
    final isCompactPro = context.isCompactProTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final effectiveRadius =
        widget.borderRadius ?? (widget.embedded ? 10.0 : context.poolDeckCardRadius);
    final radius = BorderRadius.circular(effectiveRadius);
    final accent = widget.accentColor ?? theme.colorScheme.primary;
    final surface = widget.embedded
        ? theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.7)
        : (theme.cardTheme.color ?? theme.colorScheme.surface);

    final effectiveHeaderPad = widget.headerPadding ??
        EdgeInsets.symmetric(
          horizontal: widget.embedded ? 12 : 16,
          vertical: widget.embedded ? 9 : (isCompactPro ? 11 : 13),
        );
    final effectiveContentPad = widget.contentPadding ??
        EdgeInsets.fromLTRB(
          widget.embedded ? 12 : 16,
          0,
          widget.embedded ? 12 : 16,
          widget.embedded ? 10 : 14,
        );

    final scopedChild = _PoolDeckCollapsibleScope(
      insideCard: true,
      child: widget.child,
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: _isExpanded && !widget.embedded
              ? accent.withValues(alpha: 0.28)
              : colors.cardBorder,
        ),
        boxShadow: (widget.embedded || isCompactPro)
            ? null
            : [
                BoxShadow(
                  color: colors.cardShadow,
                  blurRadius: 10,
                  offset: const Offset(0, 3),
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
                        size: widget.embedded ? 28 : (isCompactPro ? 32 : 36),
                        iconSize: widget.embedded ? 15 : (isCompactPro ? 17 : 19),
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
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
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
                      const SizedBox(height: 10),
                      scopedChild,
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
                      const SizedBox(height: 10),
                      scopedChild,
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
/// Audit domains, System Services, Network Interfaces, Protection Tasks, and
/// Config Diff timelines.
///
/// Guarantees a deterministic horizontal alignment contract:
/// `[icon] [Expanded title]  [responsive right-aligned summaryHint] [statusTag] [inlineTrailingActions...] [flush-right ▾]`
///
/// When rendered inside a [PoolDeckCollapsibleCard], automatically switches to
/// flat divider-separated styling (unless [flat] is explicitly set to `false`)
/// to prevent multi-layer nested rounded cards.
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
    this.inlineTrailingActions = const <Widget>[],
    this.flat,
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

  /// Optional inline controls (e.g. Pro Mode service switches, Run Now icons)
  /// pinned directly before the trailing expand chevron.
  final List<Widget> inlineTrailingActions;

  /// When `true`, renders with a flat 1px bottom divider instead of an outer
  /// rounded border box. Defaults to `true` when nested inside
  /// [PoolDeckCollapsibleCard] and `false` when rendered standalone.
  final bool? flat;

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
    final isCompactPro = context.isCompactProTheme;
    final useFlat = widget.flat ?? _PoolDeckCollapsibleScope.isInsideCard(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 160);
    final effectiveAccent = widget.dimmed
        ? theme.colorScheme.onSurfaceVariant
        : widget.accentColor;

    final rowRadius = BorderRadius.circular(useFlat ? 8 : (isCompactPro ? 10 : 12));
    final rowSurface = _isExpanded
        ? theme.colorScheme.surfaceContainerLowest
        : (useFlat ? Colors.transparent : theme.colorScheme.surface);
    final hasSummaryHint =
        widget.summaryHint != null && widget.summaryHint!.isNotEmpty;
    final hasStatusLabel =
        widget.statusLabel != null && widget.statusLabel!.isNotEmpty;

    final headerContent = InkWell(
      key: widget.rowKey,
      borderRadius: rowRadius,
      onTap: _toggle,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: useFlat ? 8 : 12,
          vertical: isCompactPro ? 8 : 10,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final rowWidth = constraints.maxWidth;
            // Estimate non-title budget so narrow phone cards gracefully tuck
            // summaryHint under title instead of overflowing or pinching text.
            final showInlineActions =
                widget.inlineTrailingActions.isNotEmpty && rowWidth >= 420.0;
            final actionsBudget =
                showInlineActions ? widget.inlineTrailingActions.length * 40.0 : 0.0;
            final statusBudget = hasStatusLabel ? 104.0 : 0.0;
            final inlineHintBudget =
                rowWidth - 150.0 - statusBudget - actionsBudget;
            final showHintInline = hasSummaryHint && inlineHintBudget >= 88.0;
            final hintMaxWidth = showHintInline
                ? (rowWidth >= 680
                    ? (rowWidth * 0.44).clamp(220.0, 380.0)
                    : inlineHintBudget.clamp(88.0, 240.0))
                : 0.0;

            return Row(
              children: [
                Icon(widget.icon, size: 17, color: effectiveAccent),
                const SizedBox(width: 9),
                // Single Expanded child guarantees flush-right alignment of
                // summaryHint, statusLabel, inline actions, and chevron.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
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
                      if (hasSummaryHint && !showHintInline) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.summaryHint!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (showHintInline) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: hintMaxWidth),
                    child: Text(
                      widget.summaryHint!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
                if (hasStatusLabel) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 118),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: effectiveAccent.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(6),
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
                if (showInlineActions) ...[
                  const SizedBox(width: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: widget.inlineTrailingActions,
                  ),
                ],
                const SizedBox(width: 6),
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
            );
          },
        ),
      ),
    );

    final expandedSection = disableAnimations
        ? (_isExpanded
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                  useFlat ? 10 : 12,
                  0,
                  useFlat ? 10 : 12,
                  12,
                ),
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
            : const SizedBox.shrink())
        : AnimatedCrossFade(
            duration: duration,
            sizeCurve: Curves.easeOutCubic,
            firstChild: const SizedBox(width: double.infinity, height: 0),
            secondChild: Padding(
              padding: EdgeInsets.fromLTRB(
                useFlat ? 10 : 12,
                0,
                useFlat ? 10 : 12,
                12,
              ),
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
          );

    if (useFlat) {
      return Container(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: _isExpanded
                  ? effectiveAccent.withValues(alpha: 0.30)
                  : colors.cardBorder.withValues(alpha: 0.65),
            ),
          ),
        ),
        child: Material(
          color: rowSurface,
          borderRadius: _isExpanded ? rowRadius : BorderRadius.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              headerContent,
              expandedSection,
            ],
          ),
        ),
      );
    }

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
            headerContent,
            expandedSection,
          ],
        ),
      ),
    );
  }
}
