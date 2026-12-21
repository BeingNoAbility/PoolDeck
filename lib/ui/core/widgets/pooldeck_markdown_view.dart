import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/pooldeck_markdown_parser.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_horizontal_scroller.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

enum _MarkdownLinkFeedback {
  copiedFallback,
  manualFallback,
}

/// Security-hardened, Material 3 themed Flutter Markdown renderer backed by
/// [PoolDeckMarkdownParser] (`package:markdown` CommonMark + GFM).
///
/// Design & safety invariants:
/// - Zero remote image loads, zero HTML execution, strict `http`/`https` link
///   allowlist with clipboard & manual-copy double-failure fallbacks.
/// - Safe inside `AlertDialog`'s `IntrinsicWidth` (never uses `ListView` or
///   `LayoutBuilder`).
/// - Attaches [TapGestureRecognizer] directly onto every leaf [TextSpan] inside
///   links so nested formatting (`[[NAS-1] **Fix**](url)`, ``[`zfs`](url)``)
///   remains 100% clickable under [SelectionArea].
class PoolDeckMarkdownView extends StatefulWidget {
  const PoolDeckMarkdownView({
    super.key,
    required this.data,
    this.selectable = true,
    this.onOpenUrl,
    this.compact = false,
  });

  final String data;
  final bool selectable;

  /// Optional external URL launcher override. Defaults to
  /// [DashboardViewModel.openExternalUrl] when available in the widget tree.
  final Future<bool> Function(Uri uri)? onOpenUrl;
  final bool compact;

  @override
  State<PoolDeckMarkdownView> createState() => _PoolDeckMarkdownViewState();
}

class _PoolDeckMarkdownViewState extends State<PoolDeckMarkdownView> {
  late MarkdownDocument _document;
  final Map<MdLinkInline, TapGestureRecognizer> _recognizers =
      Map<MdLinkInline, TapGestureRecognizer>.identity();
  _MarkdownLinkFeedback? _feedback;
  Uri? _manualFallbackUri;
  int _actionSeq = 0;

  @override
  void initState() {
    super.initState();
    _parseAndBind(widget.data);
  }

  @override
  void didUpdateWidget(covariant PoolDeckMarkdownView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.data != oldWidget.data) {
      _disposeRecognizers();
      _parseAndBind(widget.data);
      _feedback = null;
      _manualFallbackUri = null;
      _actionSeq++;
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _parseAndBind(String raw) {
    _document = PoolDeckMarkdownParser.parse(raw);
    _registerBlockRecognizers(_document.blocks);
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _registerBlockRecognizers(List<MarkdownBlock> blocks) {
    for (final block in blocks) {
      switch (block) {
        case MdHeadingBlock(:final inlines):
        case MdParagraphBlock(:final inlines):
          _registerInlineRecognizers(inlines);
        case MdListBlock(:final items):
          for (final item in items) {
            _registerBlockRecognizers(item.blocks);
          }
        case MdQuoteBlock(blocks: final inner):
          _registerBlockRecognizers(inner);
        case MdTableBlock(:final headers, :final rows):
          for (final cell in headers) {
            _registerInlineRecognizers(cell);
          }
          for (final row in rows) {
            for (final cell in row) {
              _registerInlineRecognizers(cell);
            }
          }
        case MdCodeBlock():
        case MdDividerBlock():
          break;
      }
    }
  }

  void _registerInlineRecognizers(List<MdInline> inlines) {
    for (final inline in inlines) {
      switch (inline) {
        case MdLinkInline(:final label, :final uri):
          _recognizers.putIfAbsent(
            inline,
            () => TapGestureRecognizer()..onTap = () => _handleLinkTap(uri),
          );
          _registerInlineRecognizers(label);
        case MdStyledInline(:final children):
          _registerInlineRecognizers(children);
        case MdTextInline():
        case MdCodeInline():
          break;
      }
    }
  }

  Future<bool> _copyToClipboard(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _handleLinkTap(Uri uri) async {
    if (!PoolDeckMarkdownParser.isSafeHttpUri(uri)) return;
    final seq = ++_actionSeq;
    var opened = false;
    try {
      if (widget.onOpenUrl != null) {
        opened = await widget.onOpenUrl!(uri);
      } else {
        final dashVm = Provider.of<DashboardViewModel?>(context, listen: false);
        if (dashVm != null) {
          opened = await dashVm.openExternalUrl(uri);
        }
      }
    } catch (_) {
      opened = false;
    }
    if (!mounted || seq != _actionSeq) return;
    if (!opened) {
      final copied = await _copyToClipboard(uri.toString());
      if (!mounted || seq != _actionSeq) return;
      setState(() {
        if (copied) {
          _feedback = _MarkdownLinkFeedback.copiedFallback;
          _manualFallbackUri = null;
        } else {
          _feedback = _MarkdownLinkFeedback.manualFallback;
          _manualFallbackUri = uri;
        }
      });
    } else if (_feedback != null || _manualFallbackUri != null) {
      setState(() {
        _feedback = null;
        _manualFallbackUri = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final bodyStyle = _baseBodyStyle(theme);

    final renderedBlocks = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _buildBlockList(
        _document.blocks,
        theme: theme,
        colors: colors,
        baseStyle: bodyStyle,
      ),
    );

    final body = widget.selectable
        ? SelectionArea(child: renderedBlocks)
        : renderedBlocks;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        body,
        if (_document.isTruncated) ...[
          SizedBox(height: widget.compact ? 8 : 10),
          _buildTruncatedNotice(l10n, theme, colors),
        ],
        if (_feedback != null) ...[
          SizedBox(height: widget.compact ? 8 : 10),
          _buildFeedbackBanner(l10n, theme, colors),
        ],
      ],
    );
  }

  TextStyle _baseBodyStyle(ThemeData theme) {
    final base =
        widget.compact ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium;
    return (base ?? TextStyle(fontSize: widget.compact ? 12.5 : 13.5)).copyWith(
      color: theme.colorScheme.onSurface,
      height: 1.45,
    );
  }

  List<Widget> _buildBlockList(
    List<MarkdownBlock> blocks, {
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required TextStyle baseStyle,
  }) {
    final gap = widget.compact ? 6.0 : 9.0;
    final widgets = <Widget>[];
    for (var i = 0; i < blocks.length; i++) {
      if (i > 0) {
        final topPad = blocks[i] is MdHeadingBlock ? gap + 4.0 : gap;
        widgets.add(SizedBox(height: topPad));
      }
      widgets.add(
        _buildBlock(
          blocks[i],
          theme: theme,
          colors: colors,
          baseStyle: baseStyle,
        ),
      );
    }
    return widgets;
  }

  Widget _buildBlock(
    MarkdownBlock block, {
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required TextStyle baseStyle,
  }) =>
      switch (block) {
        MdHeadingBlock() => _buildHeading(block, theme, baseStyle),
        MdParagraphBlock() => Text.rich(
            TextSpan(
              style: baseStyle,
              children: _buildInlineSpans(
                block.inlines,
                baseStyle: baseStyle,
                theme: theme,
              ),
            ),
          ),
        MdCodeBlock() => _buildCodeBlock(block, theme, colors),
        MdListBlock() => _buildListBlock(block, theme, colors, baseStyle),
        MdQuoteBlock() => _buildQuoteBlock(block, theme, colors, baseStyle),
        MdTableBlock() => _buildTableBlock(block, theme, colors, baseStyle),
        MdDividerBlock() => Divider(
            height: widget.compact ? 10 : 14,
            thickness: 1,
            color: colors.cardBorder,
          ),
      };

  Widget _buildHeading(
    MdHeadingBlock block,
    ThemeData theme,
    TextStyle baseStyle,
  ) {
    final size = switch (block.level) {
      1 => widget.compact ? 16.0 : 18.0,
      2 => widget.compact ? 14.5 : 16.0,
      3 => widget.compact ? 13.5 : 14.5,
      4 => widget.compact ? 12.5 : 13.5,
      _ => widget.compact ? 12.0 : 12.5,
    };
    final headingStyle = baseStyle.copyWith(
      fontSize: size,
      fontWeight: block.level <= 2 ? FontWeight.w800 : FontWeight.w700,
      height: 1.3,
      color: block.level >= 5
          ? theme.colorScheme.onSurfaceVariant
          : theme.colorScheme.onSurface,
    );
    return Text.rich(
      TextSpan(
        style: headingStyle,
        children: _buildInlineSpans(
          block.inlines,
          baseStyle: headingStyle,
          theme: theme,
        ),
      ),
    );
  }

  Widget _buildCodeBlock(
    MdCodeBlock block,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final codeStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: kPoolDeckMonoFontFallback,
      fontSize: widget.compact ? 11.5 : 12.0,
      height: 1.45,
      color: theme.colorScheme.onSurface,
    );
    final hasLang = block.language != null && block.language!.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasLang)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
              child: Text(
                block.language!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: kPoolDeckMonoFontFallback,
                  fontSize: 11.0,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          PoolDeckHorizontalScroller(
            showScrollButtons: false,
            enableMouseWheelScroll: false,
            showScrollbar: true,
            padding: EdgeInsets.fromLTRB(
              10,
              hasLang ? 4 : 8,
              10,
              8,
            ),
            child: Text(block.code, style: codeStyle),
          ),
        ],
      ),
    );
  }

  Widget _buildListBlock(
    MdListBlock block,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    TextStyle baseStyle,
  ) {
    final itemGap = widget.compact ? 4.0 : 5.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < block.items.length; i++) ...[
          if (i > 0) SizedBox(height: itemGap),
          _buildListItemRow(
            block.items[i],
            index: block.startIndex + i,
            ordered: block.ordered,
            theme: theme,
            colors: colors,
            baseStyle: baseStyle,
          ),
        ],
      ],
    );
  }

  Widget _buildListItemRow(
    MdListItem item, {
    required int index,
    required bool ordered,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required TextStyle baseStyle,
  }) {
    final Widget marker;
    if (item.checked != null) {
      marker = Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(
          item.checked!
              ? Icons.check_box_rounded
              : Icons.check_box_outline_blank_rounded,
          size: 16,
          color: item.checked!
              ? colors.healthy
              : theme.colorScheme.onSurfaceVariant,
        ),
      );
    } else if (ordered) {
      marker = Text(
        '$index.',
        softWrap: false,
        style: baseStyle.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    } else {
      marker = Text(
        '•',
        softWrap: false,
        style: baseStyle.copyWith(
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.primary,
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: ordered ? 24 : 18),
          child: Align(alignment: Alignment.topLeft, child: marker),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _buildBlockList(
              item.blocks,
              theme: theme,
              colors: colors,
              baseStyle: baseStyle,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuoteBlock(
    MdQuoteBlock block,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    TextStyle baseStyle,
  ) {
    final quoteStyle = baseStyle.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? 10 : 12,
          vertical: widget.compact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          border: Border(
            left: BorderSide(
              color: theme.colorScheme.primary.withValues(alpha: 0.65),
              width: 3,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _buildBlockList(
            block.blocks,
            theme: theme,
            colors: colors,
            baseStyle: quoteStyle,
          ),
        ),
      ),
    );
  }

  Widget _buildTableBlock(
    MdTableBlock block,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    TextStyle baseStyle,
  ) {
    final headerStyle = baseStyle.copyWith(fontWeight: FontWeight.w700);
    return PoolDeckHorizontalScroller(
      showScrollButtons: false,
      enableMouseWheelScroll: false,
      showScrollbar: true,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder.symmetric(
            inside: BorderSide(color: colors.cardBorder),
          ),
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.6),
              ),
              children: [
                for (var c = 0; c < block.headers.length; c++)
                  _buildTableCell(
                    block.headers[c],
                    alignment: block.alignments[c],
                    style: headerStyle,
                    theme: theme,
                  ),
              ],
            ),
            for (var r = 0; r < block.rows.length; r++)
              TableRow(
                decoration: r.isOdd
                    ? BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.22),
                      )
                    : null,
                children: [
                  for (var c = 0; c < block.headers.length; c++)
                    _buildTableCell(
                      block.rows[r][c],
                      alignment: block.alignments[c],
                      style: baseStyle,
                      theme: theme,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTableCell(
    List<MdInline> inlines, {
    required MdTableAlignment alignment,
    required TextStyle style,
    required ThemeData theme,
  }) {
    final textAlign = switch (alignment) {
      MdTableAlignment.left => TextAlign.left,
      MdTableAlignment.center => TextAlign.center,
      MdTableAlignment.right => TextAlign.right,
    };
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 8 : 10,
        vertical: widget.compact ? 5 : 7,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: Text.rich(
          TextSpan(
            style: style,
            children: _buildInlineSpans(
              inlines,
              baseStyle: style,
              theme: theme,
            ),
          ),
          textAlign: textAlign,
        ),
      ),
    );
  }

  List<InlineSpan> _buildInlineSpans(
    List<MdInline> inlines, {
    required TextStyle baseStyle,
    required ThemeData theme,
    TapGestureRecognizer? activeRecognizer,
  }) {
    final spans = <InlineSpan>[];
    for (final inline in inlines) {
      switch (inline) {
        case MdTextInline(:final text):
          spans.add(
            TextSpan(
              text: text,
              style: baseStyle,
              recognizer: activeRecognizer,
            ),
          );
        case MdCodeInline(:final code):
          final codeSize = ((baseStyle.fontSize ?? 13.0) - 0.5).clamp(11.0, 18.0);
          spans.add(
            TextSpan(
              text: code,
              style: baseStyle.copyWith(
                fontFamily: 'monospace',
                fontFamilyFallback: kPoolDeckMonoFontFallback,
                fontSize: codeSize,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                color: activeRecognizer != null
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurface,
              ),
              recognizer: activeRecognizer,
            ),
          );
        case MdStyledInline(
            :final children,
            :final bold,
            :final italic,
            :final strikethrough,
          ):
          var styled = baseStyle;
          if (bold) styled = styled.copyWith(fontWeight: FontWeight.w700);
          if (italic) styled = styled.copyWith(fontStyle: FontStyle.italic);
          if (strikethrough) {
            final combined = styled.decoration != null
                ? TextDecoration.combine(
                    [styled.decoration!, TextDecoration.lineThrough],
                  )
                : TextDecoration.lineThrough;
            styled = styled.copyWith(decoration: combined);
          }
          spans.addAll(
            _buildInlineSpans(
              children,
              baseStyle: styled,
              theme: theme,
              activeRecognizer: activeRecognizer,
            ),
          );
        case MdLinkInline(:final label):
          final recognizer = _recognizers[inline] ?? activeRecognizer;
          final linkDecoration = baseStyle.decoration != null
              ? TextDecoration.combine(
                  [baseStyle.decoration!, TextDecoration.underline],
                )
              : TextDecoration.underline;
          final linkStyle = baseStyle.copyWith(
            color: theme.colorScheme.primary,
            decoration: linkDecoration,
            decorationColor: theme.colorScheme.primary.withValues(alpha: 0.7),
          );
          spans.addAll(
            _buildInlineSpans(
              label,
              baseStyle: linkStyle,
              theme: theme,
              activeRecognizer: recognizer,
            ),
          );
      }
    }
    return spans;
  }

  Widget _buildTruncatedNotice(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final limitKb = (PoolDeckMarkdownParser.kMaxRenderedChars ~/ 1024).toString();
    return Container(
      key: const Key('markdown_truncated_notice'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.neutralBadgeContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 16,
              color: colors.neutralBadge,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.mdPreviewTruncatedNotice(limitKb),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.neutralBadge,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedbackBanner(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final isManual = _feedback == _MarkdownLinkFeedback.manualFallback;
    final accent = isManual ? colors.attention : colors.healthy;
    final bg = isManual ? colors.attentionContainer : colors.healthyContainer;
    final message = isManual
        ? l10n.onbManualCopyFallback
        : l10n.onbLinkCopiedFallback;
    final manualUrl = isManual ? _manualFallbackUri?.toString() : null;

    return Container(
      key: const Key('markdown_link_feedback_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              isManual
                  ? Icons.info_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 16,
              color: accent,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (manualUrl != null && manualUrl.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  SelectableText(
                    manualUrl,
                    key: const Key('markdown_manual_fallback_text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
