import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

part 'pooldeck_collapsible_row.dart';

String _resolveScopedPersistKey(BuildContext context, String persistKey) {
  String serverId = 'global';
  try {
    final conn = Provider.of<ConnectionViewModel?>(context, listen: false);
    final id = conn?.activeProfile?.id;
    if (id != null && id.isNotEmpty) {
      serverId = id;
    }
  } catch (_) {}
  return '$serverId::$persistKey';
}

AppPreferencesViewModel? _maybeReadPrefs(BuildContext context) {
  try {
    return Provider.of<AppPreferencesViewModel?>(context, listen: false);
  } catch (_) {
    return null;
  }
}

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
    this.persistKey,
    this.rememberExpansion = true,
    this.forceExpandWhenAlerting = false,
    this.subtitle,
    this.summaryText,
    this.leadingIcon,
    this.leadingWidget,
    this.accentColor,
    this.accentBackgroundColor,
    this.trailingBadge,
    this.inlineHeaderActions = const <Widget>[],
    this.initiallyExpanded = false,
    this.expanded,
    this.onExpansionChanged,
    this.embedded = false,
    this.borderRadius,
    this.headerPadding,
    this.contentPadding,
  });

  final Key? headerKey;

  /// Optional persistence identifier (scoped automatically by active `serverId`).
  /// When omitted and [rememberExpansion] is `true`, automatically derives a
  /// stable key from [headerKey] when it is a `ValueKey<String>`.
  final String? persistKey;

  /// Whether user expand/collapse toggles are persisted per server.
  final bool rememberExpansion;

  String? get effectivePersistKey {
    if (!rememberExpansion) return null;
    if (persistKey != null && persistKey!.isNotEmpty) return persistKey;
    final hk = headerKey;
    if (hk is ValueKey<String> && hk.value.isNotEmpty) return hk.value;
    return null;
  }

  /// Safety override: when `true`, expands the card to surface critical faults
  /// unless the user explicitly collapses it during this session.
  final bool forceExpandWhenAlerting;

  final String title;
  final String? subtitle;
  final String? summaryText;
  final IconData? leadingIcon;
  final Widget? leadingWidget;
  final Color? accentColor;
  final Color? accentBackgroundColor;
  final Widget? trailingBadge;

  /// Optional compact quick-action buttons pinned directly before the chevron
  /// so collapsed cards still expose high-frequency 1-tap actions.
  final List<Widget> inlineHeaderActions;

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
  String? _loadedScopedKey;
  int _loadedEpoch = -1;
  bool _userOverrodeThisMount = false;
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
      setState(() {
        _userOverrodeThisMount = false;
        _hydratePersistedState();
      });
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
    if (widget.forceExpandWhenAlerting && !_userOverrodeThisMount) {
      _localExpanded = true;
    } else if (saved != null) {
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
  void didUpdateWidget(covariant PoolDeckCollapsibleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded != null && widget.expanded != oldWidget.expanded) {
      _localExpanded = widget.expanded!;
    } else if (widget.effectivePersistKey != oldWidget.effectivePersistKey) {
      _loadedScopedKey = null;
      _userOverrodeThisMount = false;
      _hydratePersistedState();
    } else if (widget.forceExpandWhenAlerting &&
        !oldWidget.forceExpandWhenAlerting &&
        !_userOverrodeThisMount) {
      _localExpanded = true;
    }
  }

  void _toggle() {
    final next = !_isExpanded;
    _userOverrodeThisMount = true;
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
            Semantics(
              button: true,
              expanded: _isExpanded,
              label: widget.title,
              child: InkWell(
                key: widget.headerKey,
                onTap: _toggle,
                child: Padding(
                padding: effectiveHeaderPad,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final narrowHeader = constraints.maxWidth < 460;
                    final hasBadge = widget.trailingBadge != null;
                    final titleWidget = Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    );
                    return Row(
                      children: [
                        if (widget.leadingWidget != null) ...[
                          widget.leadingWidget!,
                          SizedBox(width: narrowHeader ? 8 : 10),
                        ] else if (widget.leadingIcon != null) ...[
                          SquircleIconBadge(
                            icon: widget.leadingIcon!,
                            color: accent,
                            backgroundColor: widget.accentBackgroundColor,
                            size: widget.embedded
                                ? 28
                                : (isCompactPro ? 32 : 36),
                            iconSize: widget.embedded
                                ? 15
                                : (isCompactPro ? 17 : 19),
                          ),
                          SizedBox(width: narrowHeader ? 8 : 10),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (narrowHeader && hasBadge)
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 3,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    titleWidget,
                                    widget.trailingBadge!,
                                  ],
                                )
                              else
                                titleWidget,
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
                        if (!narrowHeader && hasBadge) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 0,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: constraints.maxWidth * 0.42,
                              ),
                              child: widget.trailingBadge!,
                            ),
                          ),
                        ],
                        if (widget.inlineHeaderActions.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: widget.inlineHeaderActions,
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 1,
                            height: 16,
                            color: colors.cardBorder,
                          ),
                          const SizedBox(width: 4),
                        ],
                        SizedBox(width: narrowHeader ? 2 : 6),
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
                    );
                  },
                ),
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
              AnimatedSize(
                duration: duration,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _isExpanded
                    ? Padding(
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
                    : const SizedBox(width: double.infinity, height: 0),
              ),
          ],
        ),
      ),
    );
  }
}

