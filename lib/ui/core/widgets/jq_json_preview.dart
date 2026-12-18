import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/theme/palette_tokens.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

export 'package:pooldeck/ui/core/theme/palette_tokens.dart'
    show JqJsonColorPalette;

/// Pure, zero-dependency `jq`-style JSON pretty-printer and O(N) lexical
/// syntax highlighter.
class JqJsonFormatter {
  const JqJsonFormatter._();

  static const _indentEncoder = JsonEncoder.withIndent('  ', _safeToEncodable);

  static Object? _safeToEncodable(dynamic nonEncodable) {
    if (nonEncodable is Set) return nonEncodable.toList(growable: false);
    if (nonEncodable is DateTime) return nonEncodable.toIso8601String();
    if (nonEncodable is Uri) return nonEncodable.toString();
    return nonEncodable.toString();
  }

  /// Formats any Dart JSON-like object into `jq`-style 2-space indented JSON,
  /// collapsing empty objects/arrays (`{}` / `[]`) cleanly on a single line.
  static String format(dynamic value) {
    final encoded = _indentEncoder.convert(value);
    return encoded
        .replaceAll(RegExp(r'\{\s+\}'), '{}')
        .replaceAll(RegExp(r'\[\s+\]'), '[]');
  }

  /// Tokenizes valid or near-valid JSON text in a single linear O(N) pass and
  /// produces syntax-highlighted [TextSpan] children with `jq` color semantics.
  static TextSpan buildHighlightedSpan(
    String formattedJson, {
    required Brightness brightness,
    TextStyle? baseStyle,
  }) {
    final palette = JqJsonColorPalette.of(brightness);
    final effectiveBase = baseStyle ??
        TextStyle(
          fontFamily: 'monospace',
          fontFamilyFallback: kPoolDeckMonoFontFallback,
          fontSize: 11.5,
          height: 1.45,
          color: palette.punctuation,
        );

    final spans = <InlineSpan>[];
    final len = formattedJson.length;
    var i = 0;

    void addSpan(String text, Color color, {FontWeight? weight, FontStyle? fontStyle}) {
      spans.add(
        TextSpan(
          text: text,
          style: effectiveBase.copyWith(
            color: color,
            fontWeight: weight,
            fontStyle: fontStyle,
          ),
        ),
      );
    }

    while (i < len) {
      final ch = formattedJson.codeUnitAt(i);
      if (_isWhitespace(ch)) {
        final end = _scanWhile(formattedJson, i, _isWhitespace);
        spans.add(
          TextSpan(
            text: formattedJson.substring(i, end),
            style: effectiveBase,
          ),
        );
        i = end;
        continue;
      }
      if (ch == 0x22) {
        final end = _scanQuotedString(formattedJson, i);
        final isKey = _isFollowedByColon(formattedJson, end);
        addSpan(
          formattedJson.substring(i, end),
          isKey ? palette.key : palette.string,
          weight: isKey ? FontWeight.w700 : null,
        );
        i = end;
        continue;
      }
      if (_isPunctuation(ch)) {
        addSpan(
          formattedJson.substring(i, i + 1),
          palette.punctuation,
          weight: (ch == 0x7B || ch == 0x7D || ch == 0x5B || ch == 0x5D)
              ? FontWeight.w700
              : null,
        );
        i++;
        continue;
      }
      if (ch == 0x2D || (ch >= 0x30 && ch <= 0x39)) {
        final end = _scanWhile(formattedJson, i + 1, _isNumberBody);
        addSpan(
          formattedJson.substring(i, end),
          palette.number,
          weight: FontWeight.w600,
        );
        i = end;
        continue;
      }
      if (formattedJson.startsWith('true', i)) {
        addSpan('true', palette.boolean, weight: FontWeight.w700);
        i += 4;
      } else if (formattedJson.startsWith('false', i)) {
        addSpan('false', palette.boolean, weight: FontWeight.w700);
        i += 5;
      } else if (formattedJson.startsWith('null', i)) {
        addSpan(
          'null',
          palette.nullValue,
          weight: FontWeight.w700,
          fontStyle: FontStyle.italic,
        );
        i += 4;
      } else {
        addSpan(formattedJson[i], palette.punctuation);
        i++;
      }
    }
    return TextSpan(style: effectiveBase, children: spans);
  }

  static bool _isWhitespace(int c) =>
      c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09;

  static bool _isPunctuation(int c) =>
      c == 0x7B || c == 0x7D || c == 0x5B || c == 0x5D || c == 0x3A || c == 0x2C;

  static bool _isNumberBody(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      c == 0x2E ||
      c == 0x65 ||
      c == 0x45 ||
      c == 0x2B ||
      c == 0x2D;

  static int _scanWhile(String s, int start, bool Function(int) pred) {
    var i = start;
    while (i < s.length && pred(s.codeUnitAt(i))) {
      i++;
    }
    return i;
  }

  static int _scanQuotedString(String s, int start) {
    var i = start + 1;
    while (i < s.length) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C && i + 1 < s.length) {
        i += 2;
        continue;
      }
      i++;
      if (c == 0x22) break;
    }
    return i;
  }

  static bool _isFollowedByColon(String s, int afterQuote) {
    var look = afterQuote;
    while (look < s.length &&
        (s.codeUnitAt(look) == 0x20 || s.codeUnitAt(look) == 0x09)) {
      look++;
    }
    return look < s.length && s.codeUnitAt(look) == 0x3A;
  }
}

/// Interactive `jq`-style formatted & syntax-highlighted JSON viewer with
/// crisp light/dark palettes, horizontal + vertical scroll containment,
/// selectable text, and one-click clipboard copy.
class JqJsonPreview extends StatefulWidget {
  const JqJsonPreview({
    super.key,
    required this.data,
    this.headerLeading,
    this.headerBadges = const <Widget>[],
    this.maxHeight = 260,
    this.showCopyButton = true,
    this.copyPayloadOverride,
    this.copyButtonKey,
    this.fontSize = 11.5,
    this.allowFullscreenExpand = true,
  });

  /// Arbitrary JSON-encodable Dart structure (`Map`, `List`, primitives).
  final dynamic data;

  /// Optional leading widget in the terminal-style header bar (e.g. RPC method).
  final Widget? headerLeading;

  /// Optional compact badges placed in the header bar (e.g. `JOB`, `DESTRUCTIVE`).
  final List<Widget> headerBadges;

  /// Caps vertical growth so massive Compose/ACL payloads scroll cleanly inside
  /// dialogs without pushing action buttons off-screen.
  final double maxHeight;

  final bool showCopyButton;

  /// Optional custom string copied when pressing Copy (defaults to formatted JSON).
  final String? copyPayloadOverride;

  final Key? copyButtonKey;
  final double fontSize;
  final bool allowFullscreenExpand;

  @override
  State<JqJsonPreview> createState() => _JqJsonPreviewState();
}

class _JqJsonPreviewState extends State<JqJsonPreview> {
  bool _copied = false;
  late final ScrollController _vScroll = ScrollController();
  late final ScrollController _hScroll = ScrollController();

  @override
  void dispose() {
    _vScroll.dispose();
    _hScroll.dispose();
    super.dispose();
  }

  void _openFullscreenDialog(BuildContext context, String copyPayload) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (widget.headerLeading != null)
                      Expanded(child: widget.headerLeading!)
                    else
                      Expanded(
                        child: Text(
                          AppLocalizations.of(ctx).uiJsonPayloadPreview,
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    IconButton(
                      tooltip: AppLocalizations.of(ctx).uiClose,
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: JqJsonPreview(
                    data: widget.data,
                    headerBadges: widget.headerBadges,
                    maxHeight: 620,
                    showCopyButton: widget.showCopyButton,
                    copyPayloadOverride: copyPayload,
                    fontSize: widget.fontSize,
                    allowFullscreenExpand: false,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _copyToClipboard(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (mounted) {
      setState(() => _copied = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final palette = JqJsonColorPalette.of(brightness);

    final formatted = JqJsonFormatter.format(widget.data);
    final lineCount = '\n'.allMatches(formatted).length + 1;
    final copyPayload = widget.copyPayloadOverride ?? formatted;
    final hasHeader = widget.headerLeading != null ||
        widget.headerBadges.isNotEmpty ||
        widget.showCopyButton ||
        lineCount > 1;

    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: kPoolDeckMonoFontFallback,
      fontSize: widget.fontSize,
      height: 1.45,
      color: palette.punctuation,
    );

    final highlightedSpan = JqJsonFormatter.buildHighlightedSpan(
      formatted,
      brightness: brightness,
      baseStyle: baseStyle,
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasHeader) ...[
            _buildHeaderBar(context, palette, lineCount, copyPayload),
            Divider(height: 1, thickness: 1, color: palette.border),
          ],
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: Scrollbar(
              controller: _vScroll,
              thumbVisibility: lineCount > 12,
              child: SingleChildScrollView(
                controller: _vScroll,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Scrollbar(
                  controller: _hScroll,
                  notificationPredicate: (n) => n.depth == 0,
                  child: SingleChildScrollView(
                    controller: _hScroll,
                    scrollDirection: Axis.horizontal,
                    child: SelectableText.rich(highlightedSpan),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBar(
    BuildContext context,
    JqJsonColorPalette palette,
    int lineCount,
    String copyPayload,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: palette.headerSurface,
      child: Row(
        children: [
          if (widget.headerLeading != null)
            Expanded(child: widget.headerLeading!)
          else
            const Spacer(),
          if (widget.headerBadges.isNotEmpty) ...[
            const SizedBox(width: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: widget.headerBadges,
            ),
          ],
          if (lineCount > 1) ...[
            const SizedBox(width: 6),
            Text(
              AppLocalizations.of(context).uiLines((lineCount).toString()),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: palette.punctuation,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          if (widget.allowFullscreenExpand && lineCount >= 8) ...[
            const SizedBox(width: 4),
            Tooltip(
              message: AppLocalizations.of(context).uiExpandFullscreen,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => _openFullscreenDialog(context, copyPayload),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.open_in_full_rounded,
                    size: 13.5,
                    color: palette.punctuation,
                  ),
                ),
              ),
            ),
          ],
          if (widget.showCopyButton) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: _copied
                  ? (AppLocalizations.of(context).uiCopied)
                  : (AppLocalizations.of(context).uiCopyFormattedJson),
              child: InkWell(
                key: widget.copyButtonKey,
                borderRadius: BorderRadius.circular(6),
                onTap: () => _copyToClipboard(copyPayload),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _copied ? Icons.check_rounded : Icons.copy_rounded,
                        size: 13.5,
                        color: _copied
                            ? context.semanticColors.healthy
                            : palette.punctuation,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _copied
                            ? (AppLocalizations.of(context).uiCopied)
                            : (AppLocalizations.of(context).appWizCopy),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _copied
                              ? context.semanticColors.healthy
                              : palette.punctuation,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
