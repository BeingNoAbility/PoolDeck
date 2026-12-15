import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';

/// Descriptor for a single tab item rendered inside [PoolDeckSwipeTabBar].
class PoolDeckSwipeTabItem<T> {
  const PoolDeckSwipeTabItem({
    required this.value,
    required this.label,
    this.key,
    this.badgeCount,
  });

  final T value;
  final String label;
  final Key? key;
  final int? badgeCount;
}

/// Unified single-row mobile sub-tab bar (44dp height) paired with a horizontal
/// [PageView] / [PageController].
///
/// Design invariants:
/// - Never wraps labels onto 2 lines or clips text on 390px viewports.
/// - Renders a crisp 2.5px animated primary underline that follows live
///   [pageController] swipe progress.
/// - Exposes accessible [Semantics] (`button: true`, `selected: true/false`).
class PoolDeckSwipeTabBar<T> extends StatelessWidget {
  const PoolDeckSwipeTabBar({
    super.key,
    required this.items,
    required this.selectedValue,
    required this.onSelected,
    this.pageController,
  });

  final List<PoolDeckSwipeTabItem<T>> items;
  final T selectedValue;
  final ValueChanged<T> onSelected;
  final PageController? pageController;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final selectedIndex =
        items.indexWhere((e) => e.value == selectedValue).clamp(0, items.length - 1);

    Widget buildBar(double fractionalIndex) {
      return Container(
        height: 44,
        decoration: BoxDecoration(
          color: theme.cardTheme.color ?? theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(context.poolDeckControlRadius),
          border: Border.all(color: colors.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final tabWidth = constraints.maxWidth / items.length;
            final clampedFrac =
                fractionalIndex.clamp(0.0, (items.length - 1).toDouble());
            final indicatorLeft = clampedFrac * tabWidth + 10;
            final indicatorWidth = (tabWidth - 20).clamp(16.0, tabWidth);

            return Stack(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: _SwipeTabButton<T>(
                          item: items[i],
                          selected: i == selectedIndex,
                          onTap: () => onSelected(items[i].value),
                        ),
                      ),
                  ],
                ),
                Positioned(
                  left: indicatorLeft,
                  bottom: 0,
                  width: indicatorWidth,
                  height: 2.5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(3),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
    }

    final controller = pageController;
    if (controller == null) {
      return buildBar(selectedIndex.toDouble());
    }

    return AnimatedBuilder(
      animation: controller,
      builder: (_, _) {
        final page = controller.hasClients && controller.positions.length == 1
            ? (controller.page ?? selectedIndex.toDouble())
            : selectedIndex.toDouble();
        return buildBar(page);
      },
    );
  }
}

class _SwipeTabButton<T> extends StatelessWidget {
  const _SwipeTabButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final PoolDeckSwipeTabItem<T> item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelText = item.badgeCount != null
        ? '${item.label}(${item.badgeCount})'
        : item.label;

    return Semantics(
      button: true,
      selected: selected,
      label: labelText,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: item.key,
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                labelText,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
