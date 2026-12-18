import 'package:material_ui/material_ui.dart';

/// Reusable horizontal-swipe tab body for mobile sub-sections (Storage,
/// Shares, Apps).
///
/// Keeps a [PageView] bidirectionally synchronized with an external
/// [SegmentedButton] / tab chip bar, preserves per-tab scroll position via
/// [AutomaticKeepAliveClientMixin], and handles dynamic tab counts cleanly when
/// switching between Simple and Pro modes.
class PoolDeckSwipeableTabs<T> extends StatefulWidget {
  const PoolDeckSwipeableTabs({
    super.key,
    required this.values,
    required this.activeValue,
    required this.onChanged,
    required this.itemBuilder,
    this.pageViewKey,
    this.controller,
  });

  final List<T> values;
  final T activeValue;
  final ValueChanged<T> onChanged;
  final Widget Function(BuildContext context, T value) itemBuilder;
  final Key? pageViewKey;
  final PageController? controller;

  @override
  State<PoolDeckSwipeableTabs<T>> createState() =>
      _PoolDeckSwipeableTabsState<T>();
}

class _PoolDeckSwipeableTabsState<T> extends State<PoolDeckSwipeableTabs<T>> {
  late PageController _controller;
  late bool _ownsController;
  int? _programmaticTarget;

  int _resolveIndex(List<T> values, T target) {
    final idx = values.indexOf(target);
    return idx >= 0 ? idx : 0;
  }

  @override
  void initState() {
    super.initState();
    final initialIdx = _resolveIndex(widget.values, widget.activeValue);
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_controller.hasClients || widget.values.isEmpty) return;
        final target = _resolveIndex(widget.values, widget.activeValue);
        final current = (_controller.page ?? _controller.initialPage).round();
        if (current != target) {
          _programmaticTarget = target;
          _controller.jumpToPage(target);
          _programmaticTarget = null;
        }
      });
    } else {
      _controller = PageController(initialPage: initialIdx);
      _ownsController = true;
    }
  }

  @override
  void didUpdateWidget(covariant PoolDeckSwipeableTabs<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      if (_ownsController) {
        _controller.dispose();
      }
      if (widget.controller != null) {
        _controller = widget.controller!;
        _ownsController = false;
      } else {
        _controller = PageController(
          initialPage: _resolveIndex(widget.values, widget.activeValue),
        );
        _ownsController = true;
      }
    }
    if (widget.values.isEmpty) return;
    final targetIdx = _resolveIndex(widget.values, widget.activeValue);
    final valuesChanged = oldWidget.values.length != widget.values.length ||
        !_listEquals(oldWidget.values, widget.values);
    final activeChanged = oldWidget.activeValue != widget.activeValue;

    if (!valuesChanged && !activeChanged) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final currentPage = (_controller.page ?? _controller.initialPage).round();
      if (currentPage == targetIdx) return;
      final disableAnim = MediaQuery.disableAnimationsOf(context);
      if (valuesChanged || disableAnim) {
        _programmaticTarget = targetIdx;
        _controller.jumpToPage(targetIdx);
        _programmaticTarget = null;
      } else {
        _programmaticTarget = targetIdx;
        _controller
            .animateToPage(
              targetIdx,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() {
              if (mounted) _programmaticTarget = null;
            });
      }
    });
  }

  bool _listEquals(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.values.isEmpty) return const SizedBox.shrink();
    return PageView.builder(
      key: widget.pageViewKey,
      controller: _controller,
      itemCount: widget.values.length,
      onPageChanged: (idx) {
        if (idx < 0 || idx >= widget.values.length) return;
        if (_programmaticTarget != null && _programmaticTarget != idx) {
          return;
        }
        final next = widget.values[idx];
        if (next != widget.activeValue) {
          widget.onChanged(next);
        }
      },
      itemBuilder: (context, idx) {
        final value = widget.values[idx];
        return _KeepAliveTabPage(
          key: ValueKey<Object?>('swipe_tab_$value'),
          child: widget.itemBuilder(context, value),
        );
      },
    );
  }
}

class _KeepAliveTabPage extends StatefulWidget {
  const _KeepAliveTabPage({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<_KeepAliveTabPage> createState() => _KeepAliveTabPageState();
}

class _KeepAliveTabPageState extends State<_KeepAliveTabPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
