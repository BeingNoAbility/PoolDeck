import 'package:flutter/gestures.dart'
    show GestureBinding, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Zero-`LayoutBuilder` horizontal scroll container that makes wide single-row
/// strips (segmented tabs, breadcrumbs, narrow ops tabs) and wide Markdown code
/// blocks / GFM tables cleanly discoverable and scrollable on Desktop & Mobile.
///
/// - In header mode (`showScrollButtons: true`, `showScrollbar: false`):
///   renders `Row(mainAxisSize: MainAxisSize.min)` with optional compact `<`/`>`
///   arrows on `>= 600px` viewports only when the content actually overflows
///   (zero overlap with sibling chips/segments, shrinks cleanly inside `Wrap`,
///   and never mounts `< 44dp` targets on `< 600px` mobile viewports).
///   When `enableMouseWheelScroll: true`, vertical wheel events over an
///   overflowing strip convert to horizontal scroll via
///   `GestureBinding.instance.pointerSignalResolver`.
/// - In selection-safe scrollbar mode (`showScrollbar: true`,
///   `showScrollButtons: false`): renders a Material `Scrollbar` with a 12px
///   bottom gutter so desktop thumbs never paint over the last code line or
///   bottom GFM table row while preserving `SelectionArea` mouse drag.
class PoolDeckHorizontalScroller extends StatefulWidget {
  const PoolDeckHorizontalScroller({
    super.key,
    required this.child,
    this.padding,
    this.showScrollButtons = true,
    this.enableMouseWheelScroll = true,
    this.showScrollbar = false,
    this.autoScrollToEnd = false,
    this.autoScrollTrigger,
    this.scrollStep = 220,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool showScrollButtons;
  final bool enableMouseWheelScroll;
  final bool showScrollbar;
  final bool autoScrollToEnd;
  final Object? autoScrollTrigger;
  final double scrollStep;

  @override
  State<PoolDeckHorizontalScroller> createState() =>
      _PoolDeckHorizontalScrollerState();
}

class _PoolDeckHorizontalScrollerState
    extends State<PoolDeckHorizontalScroller> {
  static const double _kArrowBtnWidth = 28.0;

  final ScrollController _ctrl = ScrollController();
  bool _canScrollLeft = false;
  bool _canScrollRight = false;
  bool _hasOverflow = false;
  bool _syncScheduled = false;
  bool _pendingScrollToEnd = false;
  int _lastRenderedBtnCount = 0;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onScrollChanged);
    if (widget.autoScrollToEnd) {
      _scheduleScrollToEnd();
    } else {
      _scheduleMetricsSync();
    }
  }

  @override
  void didUpdateWidget(covariant PoolDeckHorizontalScroller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoScrollToEnd &&
        (widget.autoScrollTrigger != oldWidget.autoScrollTrigger ||
            !oldWidget.autoScrollToEnd)) {
      _scheduleScrollToEnd();
    } else {
      _scheduleMetricsSync();
    }
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onScrollChanged);
    _ctrl.dispose();
    super.dispose();
  }

  void _onScrollChanged() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _scheduleMetricsSync();
      return;
    }
    _syncMetrics();
  }

  void _scheduleMetricsSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      _syncMetrics();
    });
  }

  void _scheduleScrollToEnd() {
    _pendingScrollToEnd = true;
    _scheduleMetricsSync();
  }

  void _syncMetrics() {
    if (!mounted || !_ctrl.hasClients) return;
    final pos = _ctrl.position;
    final max = pos.maxScrollExtent;
    final rawOverflow = max - (_lastRenderedBtnCount * _kArrowBtnWidth);
    final hasOverflow = rawOverflow > 1.0;
    if (_pendingScrollToEnd && hasOverflow && pos.pixels < max - 0.5) {
      _ctrl.jumpTo(max);
    }
    final pixels = _ctrl.position.pixels;
    final left = hasOverflow && pixels > 1.0;
    final right = hasOverflow && pixels < max - 1.0;
    final showBtns = widget.showScrollButtons &&
        !(widget.showScrollbar && !widget.showScrollButtons) &&
        MediaQuery.sizeOf(context).width >= 600;
    final nextBtnCount = showBtns ? ((left ? 1 : 0) + (right ? 1 : 0)) : 0;
    final buttonsWillChange = nextBtnCount != _lastRenderedBtnCount;
    if (!buttonsWillChange) {
      _pendingScrollToEnd = false;
    } else if (_pendingScrollToEnd) {
      _scheduleMetricsSync();
    }
    if (hasOverflow != _hasOverflow ||
        left != _canScrollLeft ||
        right != _canScrollRight) {
      setState(() {
        _hasOverflow = hasOverflow;
        _canScrollLeft = left;
        _canScrollRight = right;
      });
    }
  }

  void _scrollBy(double delta) {
    _pendingScrollToEnd = false;
    if (!_ctrl.hasClients) return;
    final target =
        (_ctrl.offset + delta).clamp(0.0, _ctrl.position.maxScrollExtent);
    if ((target - _ctrl.offset).abs() < 0.5) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.jumpTo(target);
      _syncMetrics();
    } else {
      _ctrl.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (!widget.enableMouseWheelScroll ||
        !_hasOverflow ||
        event is! PointerScrollEvent ||
        !_ctrl.hasClients) {
      return;
    }
    if (event.scrollDelta.dx.abs() >= event.scrollDelta.dy.abs()) {
      return;
    }
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    final max = _ctrl.position.maxScrollExtent;
    final canAdvance =
        (dy > 0 && _ctrl.offset < max - 0.5) || (dy < 0 && _ctrl.offset > 0.5);
    if (!canAdvance) return;

    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (PointerSignalEvent _) {
        if (!mounted || !_ctrl.hasClients) return;
        _pendingScrollToEnd = false;
        final next =
            (_ctrl.offset + dy).clamp(0.0, _ctrl.position.maxScrollExtent);
        _ctrl.jumpTo(next);
      },
    );
  }

  Widget _buildArrowButton({
    required BuildContext context,
    required bool left,
  }) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return IconButton(
      key: Key(
        left ? 'horizontal_scroller_left_btn' : 'horizontal_scroller_right_btn',
      ),
      tooltip: left
          ? (l10n?.uiScrollLeft ?? 'Scroll left')
          : (l10n?.uiScrollRight ?? 'Scroll right'),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(_kArrowBtnWidth, _kArrowBtnWidth),
        fixedSize: const Size(_kArrowBtnWidth, _kArrowBtnWidth),
        padding: EdgeInsets.zero,
      ),
      visualDensity: VisualDensity.compact,
      onPressed: () =>
          _scrollBy(left ? -widget.scrollStep : widget.scrollStep),
      icon: Icon(
        left ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
        size: 18,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectivePadding = widget.showScrollbar
        ? (widget.padding ?? EdgeInsets.zero)
            .resolve(Directionality.of(context))
            .copyWith(
              bottom: (widget.padding ?? EdgeInsets.zero)
                      .resolve(Directionality.of(context))
                      .bottom +
                  12,
            )
        : widget.padding;

    Widget scrollView = SingleChildScrollView(
      controller: _ctrl,
      scrollDirection: Axis.horizontal,
      primary: false,
      padding: effectivePadding,
      child: widget.child,
    );

    if (widget.showScrollbar) {
      scrollView = Scrollbar(
        controller: _ctrl,
        thumbVisibility: _hasOverflow,
        child: scrollView,
      );
    }

    if (widget.enableMouseWheelScroll) {
      scrollView = Listener(
        onPointerSignal: _onPointerSignal,
        child: scrollView,
      );
    }

    if (widget.showScrollbar && !widget.showScrollButtons) {
      _lastRenderedBtnCount = 0;
      return NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) {
          _scheduleMetricsSync();
          return false;
        },
        child: scrollView,
      );
    }

    final showBtns =
        widget.showScrollButtons && MediaQuery.sizeOf(context).width >= 600;
    final showLeft = showBtns && _canScrollLeft;
    final showRight = showBtns && _canScrollRight;
    _lastRenderedBtnCount = (showLeft ? 1 : 0) + (showRight ? 1 : 0);

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _scheduleMetricsSync();
        return false;
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLeft) _buildArrowButton(context: context, left: true),
          Flexible(fit: FlexFit.loose, child: scrollView),
          if (showRight) _buildArrowButton(context: context, left: false),
        ],
      ),
    );
  }
}
