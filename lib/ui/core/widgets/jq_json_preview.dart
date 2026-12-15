import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';

/// Palette tokens mirroring `jq`'s terminal color semantics while maintaining
/// WCAG AA contrast across both PoolDeck Light and Dark themes.
class JqJsonColorPalette {
  const JqJsonColorPalette({
    required this.surface,
    required this.headerSurface,
    required this.border,
    required this.punctuation,
    required this.key,
    required this.string,
    required this.number,
    required this.boolean,
    required this.nullValue,
  });

  final Color surface;
  final Color headerSurface;
  final Color border;
  final Color punctuation;
  final Color key;
  final Color string;
  final Color number;
  final Color boolean;
  final Color nullValue;

  static JqJsonColorPalette of(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const JqJsonColorPalette(
        surface: Color(0xFF0B1220),
        headerSurface: Color(0xFF111B2E),
        border: Color(0xFF23324D),
        punctuation: Color(0xFF94A3B8),
        key: Color(0xFF7DD3FC), // jq bright cyan/blue object keys
        string: Color(0xFF86EFAC), // jq emerald strings
        number: Color(0xFFFCD34D), // amber numbers
        boolean: Color(0xFFC4B5FD), // violet booleans
        nullValue: Color(0xFF64748B), // dim slate null
      );
    }
    return const JqJsonColorPalette(
      surface: Color(0xFFF7F9FC),
      headerSurface: Color(0xFFEEF3F9),
      border: Color(0xFFD5DFEC),
      punctuation: Color(0xFF475569),
      key: Color(0xFF0369A1), // deep WCAG AA blue keys
      string: Color(0xFF15803D), // crisp green strings
      number: Color(0xFFB45309), // warm amber numbers
      boolean: Color(0xFF6D28D9), // deep violet booleans
      nullValue: Color(0xFF64748B), // muted slate null
    );
  }
}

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

      // Whitespace (preserve exact jq indentation & newlines)
      if (ch == 0x20 || ch == 0x0A || ch == 0x0D || ch == 0x09) {
        final start = i;
        while (i < len) {
          final c = formattedJson.codeUnitAt(i);
          if (c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09) {
            i++;
          } else {
            break;
          }
        }
        spans.add(
          TextSpan(
            text: formattedJson.substring(start, i),
            style: effectiveBase,
          ),
        );
        continue;
      }

      // String literal: distinguish object key ("foo":) from string value ("bar")
      if (ch == 0x22) {
        final start = i;
        i++; // skip opening quote
        while (i < len) {
          final c = formattedJson.codeUnitAt(i);
          if (c == 0x5C && i + 1 < len) {
            i += 2; // escaped char
            continue;
          }
          i++;
          if (c == 0x22) break;
        }
        final token = formattedJson.substring(start, i);

        // Look ahead past optional spaces to check if followed by ':'
        var look = i;
        while (look < len &&
            (formattedJson.codeUnitAt(look) == 0x20 ||
                formattedJson.codeUnitAt(look) == 0x09)) {
          look++;
        }
        final isKey = look < len && formattedJson.codeUnitAt(look) == 0x3A;
        if (isKey) {
          addSpan(token, palette.key, weight: FontWeight.w700);
        } else {
          addSpan(token, palette.string);
        }
        continue;
      }

      // Structural punctuation: { } [ ] : ,
      if (ch == 0x7B ||
          ch == 0x7D ||
          ch == 0x5B ||
          ch == 0x5D ||
          ch == 0x3A ||
          ch == 0x2C) {
        final start = i;
        i++;
        addSpan(
          formattedJson.substring(start, i),
          palette.punctuation,
          weight: (ch == 0x7B || ch == 0x7D || ch == 0x5B || ch == 0x5D)
              ? FontWeight.w700
              : null,
        );
        continue;
      }

      // Numbers: -123, 3.14, 1e-5
      if (ch == 0x2D || (ch >= 0x30 && ch <= 0x39)) {
        final start = i;
        i++;
        while (i < len) {
          final c = formattedJson.codeUnitAt(i);
          if ((c >= 0x30 && c <= 0x39) ||
              c == 0x2E ||
              c == 0x65 ||
              c == 0x45 ||
              c == 0x2B ||
              c == 0x2D) {
            i++;
          } else {
            break;
          }
        }
        addSpan(
          formattedJson.substring(start, i),
          palette.number,
          weight: FontWeight.w600,
        );
        continue;
      }

      // Booleans: true / false
      if (formattedJson.startsWith('true', i)) {
        addSpan('true', palette.boolean, weight: FontWeight.w700);
        i += 4;
        continue;
      }
      if (formattedJson.startsWith('false', i)) {
        addSpan('false', palette.boolean, weight: FontWeight.w700);
        i += 5;
        continue;
      }

      // Null
      if (formattedJson.startsWith('null', i)) {
        addSpan(
          'null',
          palette.nullValue,
          weight: FontWeight.w700,
          fontStyle: FontStyle.italic,
        );
        i += 4;
        continue;
      }

      // Fallback single character
      addSpan(formattedJson[i], palette.punctuation);
      i++;
    }

    return TextSpan(style: effectiveBase, children: spans);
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

  @override
  State<JqJsonPreview> createState() => _JqJsonPreviewState();
}

class _JqJsonPreviewState extends State<JqJsonPreview> {
  bool _copied = false;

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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    final formatted = JqJsonFormatter.format(widget.data);
    final copyPayload = widget.copyPayloadOverride ?? formatted;
    final hasHeader = widget.headerLeading != null ||
        widget.headerBadges.isNotEmpty ||
        widget.showCopyButton;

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
            Container(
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
                  if (widget.showCopyButton) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: _copied
                          ? (isZh ? '已复制' : 'Copied')
                          : (isZh ? '复制格式化 JSON' : 'Copy formatted JSON'),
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
                                _copied
                                    ? Icons.check_rounded
                                    : Icons.copy_rounded,
                                size: 13.5,
                                color: _copied
                                    ? context.semanticColors.healthy
                                    : palette.punctuation,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _copied
                                    ? (isZh ? '已复制' : 'Copied')
                                    : (isZh ? '复制' : 'Copy'),
                                style: TextStyle(
                                  fontSize: 10.5,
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
            ),
            Divider(height: 1, thickness: 1, color: palette.border),
          ],
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SelectableText.rich(highlightedSpan),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
