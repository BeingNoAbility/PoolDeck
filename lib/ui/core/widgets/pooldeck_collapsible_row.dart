part of 'pooldeck_collapsible.dart';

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
    this.persistKey,
    this.rememberExpansion = true,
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
  final String? persistKey;
  final bool rememberExpansion;

  String? get effectivePersistKey {
    if (!rememberExpansion) return null;
    if (persistKey != null && persistKey!.isNotEmpty) return persistKey;
    final rk = rowKey;
    if (rk is ValueKey<String> && rk.value.isNotEmpty) return rk.value;
    return null;
  }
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
  String? _loadedScopedKey;
  int _loadedEpoch = -1;
  AppPreferencesViewModel? _boundPrefs;
  ConnectionViewModel? _boundConn;

  bool get _isExpanded => widget.expanded ?? _localExpanded;

  void _bindReactiveScopes() {
    final nextPrefs = _maybeReadPrefs(context);
    if (!identical(_boundPrefs, nextPrefs)) {
      _boundPrefs?.removeListener(_onScopeChanged);
      _boundPrefs = nextPrefs;
      _boundPrefs?.addListener(_onScopeChanged);
    }
    ConnectionViewModel? nextConn;
    try {
      nextConn = Provider.of<ConnectionViewModel?>(context, listen: false);
    } catch (_) {
      nextConn = null;
    }
    if (!identical(_boundConn, nextConn)) {
      _boundConn?.removeListener(_onScopeChanged);
      _boundConn = nextConn;
      _boundConn?.addListener(_onScopeChanged);
    }
  }

  void _onScopeChanged() {
    if (!mounted || widget.expanded != null) return;
    final key = widget.effectivePersistKey;
    if (key == null || key.isEmpty) return;
    final scopedKey = _resolveScopedPersistKey(context, key);
    final epoch = _boundPrefs?.cardExpansionEpoch ?? 0;
    if (scopedKey != _loadedScopedKey || epoch != _loadedEpoch) {
      setState(_hydratePersistedState);
    }
  }

  void _hydratePersistedState() {
    if (widget.expanded != null) return;
    final key = widget.effectivePersistKey;
    if (key == null || key.isEmpty) return;
    final scopedKey = _resolveScopedPersistKey(context, key);
    final epoch = _boundPrefs?.cardExpansionEpoch ?? 0;
    if (_loadedScopedKey == scopedKey && _loadedEpoch == epoch) return;
    _loadedScopedKey = scopedKey;
    _loadedEpoch = epoch;
    final saved = _boundPrefs?.getCardExpanded(scopedKey);
    if (saved != null) {
      _localExpanded = saved;
    } else {
      _localExpanded = widget.initiallyExpanded;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindReactiveScopes();
    _hydratePersistedState();
  }

  @override
  void dispose() {
    _boundPrefs?.removeListener(_onScopeChanged);
    _boundConn?.removeListener(_onScopeChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PoolDeckCollapsibleRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded != null && widget.expanded != oldWidget.expanded) {
      _localExpanded = widget.expanded!;
    } else if (widget.effectivePersistKey != oldWidget.effectivePersistKey) {
      _loadedScopedKey = null;
      _hydratePersistedState();
    }
  }

  void _toggle() {
    final next = !_isExpanded;
    if (widget.expanded == null) {
      setState(() => _localExpanded = next);
    }
    final key = widget.effectivePersistKey;
    if (key != null && key.isNotEmpty) {
      final scopedKey = _resolveScopedPersistKey(context, key);
      _maybeReadPrefs(context)?.setCardExpanded(scopedKey, next);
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

    final headerContent = Semantics(
      button: true,
      expanded: _isExpanded,
      label: widget.title,
      child: InkWell(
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
                showInlineActions ? widget.inlineTrailingActions.length * 36.0 : 0.0;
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
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: effectiveAccent,
                          fontFeatures: const [FontFeature.tabularFigures()],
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
                  const SizedBox(width: 6),
                  Container(
                    width: 1,
                    height: 16,
                    color: colors.cardBorder,
                  ),
                  const SizedBox(width: 4),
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
        : AnimatedSize(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _isExpanded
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
                : const SizedBox(width: double.infinity, height: 0),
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
