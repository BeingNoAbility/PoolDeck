import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

export 'package:pooldeck/ui/core/widgets/pooldeck_write_scope.dart';

/// Compile-time required permission classification for every
/// [PoolDeckSheetScaffold].
enum SheetAccessScope {
  /// Local client-only settings/profiles/links (never write-locked by NAS session).
  localClientOnly,

  /// Pure read-only inspection sheet (logs, hardware details, update status).
  readOnlyInspect,

  /// Hybrid sheet with inspectable/copyable/local tabs or sections plus write
  /// sub-forms wrapped individually in [PoolDeckWriteScope].
  inspectableWithWrites,

  /// Pure NAS write form/wizard: entire [body] is auto-wrapped in
  /// [PoolDeckWriteScope] and bannered whenever [SessionAccessPolicy] denies write.
  writeForm,
}

/// Displays an adaptive PoolDeck wizard container:
/// - Desktop (`width >= 760`): slides a rounded right-hand Side Sheet (240ms)
///   keeping the left workspace visible for context.
/// - Mobile (`width < 760`): presents a rounded 24px ModalBottomSheet with a
///   drag handle and safe keyboard inset padding.
Future<T?> showPoolDeckActionSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double desktopWidth = 540,
  bool barrierDismissible = true,
}) {
  final size = MediaQuery.sizeOf(context);
  // Align with `kPoolDeckWideLayoutBreakpoint` (900dp) so wide Android/tablets
  // and desktops use one cohesive shell + side sheet, while narrow phones use
  // mobile shell + root-navigator bottom sheet.
  final isDesktop = size.width >= kPoolDeckWideLayoutBreakpoint;

  if (!isDesktop) {
    final theme = Theme.of(context);
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      isDismissible: barrierDismissible,
      enableDrag: barrierDismissible,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor:
          theme.bottomSheetTheme.backgroundColor ?? theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final bottomInset = MediaQuery.viewInsetsOf(sheetCtx).bottom;
        final safeBottom =
            bottomInset > 0 ? 0.0 : MediaQuery.paddingOf(sheetCtx).bottom;
        final maxHeight = MediaQuery.sizeOf(sheetCtx).height * 0.88;
        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset + safeBottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: KeyedSubtree(
              key: const Key('pooldeck_mobile_bottom_sheet'),
              child: builder(sheetCtx),
            ),
          ),
        );
      },
    );
  }

  return _showDesktopSideSheet<T>(
    context: context,
    builder: builder,
    desktopWidth: desktopWidth,
    barrierDismissible: barrierDismissible,
  );
}

Future<T?> _showDesktopSideSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required double desktopWidth,
  required bool barrierDismissible,
}) {
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.56 : 0.30),
    transitionDuration:
        disableAnimations ? Duration.zero : const Duration(milliseconds: 240),
    pageBuilder: (sheetCtx, animation, secondaryAnimation) {
      final theme = Theme.of(sheetCtx);
      final colors = sheetCtx.semanticColors;
      final screenWidth = MediaQuery.sizeOf(sheetCtx).width;
      final sheetWidth = math.min(desktopWidth, screenWidth * 0.92);
      final bottomInset = MediaQuery.viewInsetsOf(sheetCtx).bottom;

      return Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Material(
            key: const Key('pooldeck_desktop_side_sheet'),
            color: theme.dialogTheme.backgroundColor ??
                theme.colorScheme.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(24),
              ),
              side: BorderSide(color: colors.cardBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: Container(
              width: sheetWidth,
              height: double.infinity,
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: colors.cardShadow,
                    blurRadius: 32,
                    offset: const Offset(-8, 0),
                  ),
                ],
              ),
              child: CallbackShortcuts(
                bindings: {
                  if (barrierDismissible)
                    const SingleActivator(LogicalKeyboardKey.escape): () {
                      final focusedCtx =
                          FocusManager.instance.primaryFocus?.context;
                      final isTextInput = focusedCtx != null &&
                          (focusedCtx.widget is EditableText ||
                              focusedCtx.findAncestorWidgetOfExactType<
                                      EditableText>() !=
                                  null);
                      if (!isTextInput) {
                        Navigator.of(sheetCtx).maybePop();
                      }
                    },
                },
                child: Focus(
                  autofocus: true,
                  child: SafeArea(
                    left: false,
                    child: builder(sheetCtx),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (disableAnimations) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1.0, 0.0),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(
          opacity: Tween<double>(begin: 0.75, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Consistent layout scaffold for all PoolDeck adaptive Action Sheets
/// (Desktop right Side Sheet & Mobile rounded Bottom Sheet).
///
/// Automatically provides a visible scrollbar and an interactive
/// "Scroll down for more options" pill whenever tall wizard content overflows
/// below the fold, plus an optional [footerHint] right above [actions].
class PoolDeckSheetScaffold extends StatefulWidget {
  const PoolDeckSheetScaffold({
    super.key,
    required this.title,
    required this.accessScope,
    this.requiredRpcMethods = const [],
    this.subtitle,
    this.icon,
    this.iconColor,
    this.iconBg,
    this.body,
    this.bodySlivers,
    required this.actions,
    this.headerTrailing,
    this.footerHint,
    this.showCloseButton = true,
    this.onClose,
    this.isBusy = false,
  })  : assert(
          body != null || bodySlivers != null,
          'Either body or bodySlivers must be provided.',
        ),
        assert(
          bodySlivers == null || accessScope != SheetAccessScope.writeForm,
          'bodySlivers cannot be used with SheetAccessScope.writeForm; use inspectableWithWrites and wrap mutable sub-forms in PoolDeckWriteScope.',
        );

  final String title;
  final SheetAccessScope accessScope;
  final Iterable<String> requiredRpcMethods;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBg;
  final Widget? body;
  final List<Widget>? bodySlivers;
  final List<Widget> actions;
  final Widget? headerTrailing;
  final Widget? footerHint;
  final bool showCloseButton;
  final VoidCallback? onClose;
  final bool isBusy;

  @override
  State<PoolDeckSheetScaffold> createState() => _PoolDeckSheetScaffoldState();
}

class _PoolDeckSheetScaffoldState extends State<PoolDeckSheetScaffold> {
  final ScrollController _scrollCtrl = ScrollController();
  bool _canScrollDown = false;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_updateScrollHint);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateScrollHint());
  }

  @override
  void didUpdateWidget(covariant PoolDeckSheetScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateScrollHint());
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_updateScrollHint);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _updateScrollHint() {
    if (!mounted || !_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final next = pos.maxScrollExtent > 16 && (pos.maxScrollExtent - pos.pixels) > 16;
    if (next != _canScrollDown) {
      setState(() => _canScrollDown = next);
    }
  }

  void _scrollToBottom() {
    if (!_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(
      _scrollCtrl.position.maxScrollExtent,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDesktop =
        MediaQuery.sizeOf(context).width >= kPoolDeckWideLayoutBreakpoint;
    final horizontalPad = isDesktop ? 24.0 : 20.0;

    final needsPolicyCheck =
        widget.accessScope == SheetAccessScope.writeForm ||
        widget.accessScope == SheetAccessScope.inspectableWithWrites;
    final accessDecision = needsPolicyCheck
        ? SessionAccessPolicy.of(context)
            .evaluateWrite(requiredMethods: widget.requiredRpcMethods)
        : const AccessDecision.allowed();

    final hasSlivers = widget.bodySlivers != null;
    final sheetSurface =
        theme.dialogTheme.backgroundColor ?? theme.colorScheme.surface;
    return PopScope(
      canPop: !widget.isBusy,
      child: Column(
        mainAxisSize:
            (isDesktop || hasSlivers) ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSheetHeader(context, theme, isDesktop, horizontalPad),
          const Divider(height: 1),
          Flexible(
            fit: (isDesktop || hasSlivers) ? FlexFit.tight : FlexFit.loose,
            child: Stack(
              children: [
                _buildScrollBody(hasSlivers, accessDecision, horizontalPad),
                if (_canScrollDown)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 18,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        key: const Key('sheet_scroll_bottom_fade'),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              sheetSurface.withValues(alpha: 0.0),
                              sheetSurface.withValues(alpha: 0.92),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_canScrollDown) _buildScrollCueRow(context, theme),
          if (widget.footerHint != null) ...[
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(horizontalPad, 10, horizontalPad, 0),
              child: widget.footerHint!,
            ),
          ],
          if (widget.actions.isNotEmpty) ...[
            if (widget.footerHint == null) const Divider(height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                12,
                horizontalPad,
                isDesktop ? 20 : 16,
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: widget.actions,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSheetHeader(
    BuildContext context,
    ThemeData theme,
    bool isDesktop,
    double horizontalPad,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        isDesktop ? 22 : 4,
        isDesktop ? 16 : 12,
        14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            SquircleIconBadge(
              icon: widget.icon!,
              color: widget.iconColor ?? theme.colorScheme.primary,
              backgroundColor: widget.iconBg,
              size: 42,
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    widget.subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.headerTrailing != null) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isDesktop ? 220 : 128),
              child: widget.headerTrailing!,
            ),
          ],
          if (widget.showCloseButton)
            IconButton(
              key: const Key('sheet_close_btn'),
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: widget.isBusy
                  ? null
                  : (widget.onClose ?? () => Navigator.of(context).maybePop()),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }

  Widget _buildScrollBody(
    bool hasSlivers,
    AccessDecision accessDecision,
    double horizontalPad,
  ) {
    final isLocked = accessDecision.isLocked;
    final lockBody =
        isLocked && widget.accessScope == SheetAccessScope.writeForm;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _updateScrollHint();
        return false;
      },
      child: Scrollbar(
        controller: _scrollCtrl,
        thumbVisibility: true,
        child: hasSlivers
            ? CustomScrollView(
                controller: _scrollCtrl,
                slivers: [
                  if (isLocked)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad,
                        14,
                        horizontalPad,
                        0,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: OpsReadOnlyNoticeBanner(decision: accessDecision),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPad,
                      18,
                      horizontalPad,
                      0,
                    ),
                    sliver: widget.bodySlivers!.first,
                  ),
                  for (final sliver in widget.bodySlivers!.skip(1))
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                      sliver: sliver,
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 18)),
                ],
              )
            : SingleChildScrollView(
                controller: _scrollCtrl,
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPad,
                  vertical: 18,
                ),
                child: isLocked
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OpsReadOnlyNoticeBanner(decision: accessDecision),
                          if (lockBody)
                            PoolDeckWriteScope(
                              locked: true,
                              child: widget.body!,
                            )
                          else
                            widget.body!,
                        ],
                      )
                    : widget.body,
              ),
      ),
    );
  }

  Widget _buildScrollCueRow(BuildContext context, ThemeData theme) {
    final l10n = AppLocalizations.of(context);
    return Tooltip(
      message: l10n.uiScrollDownForMoreOptions,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('sheet_scroll_down_pill'),
          onTap: _scrollToBottom,
          child: SizedBox(
            height: 26,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 15,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      l10n.uiScrollForMore,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
