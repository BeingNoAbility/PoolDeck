/// Pure-Dart plain-text sanitizer for TrueNAS middleware alert messages.
///
/// Converts simple HTML markup (`<br>`, `<p>`, `<ul>`, `<li>`, etc.) and named
/// or numeric HTML character entities into readable plain text without ever
/// invoking an HTML renderer (zero XSS surface).
abstract final class AlertTextSanitizer {
  static final RegExp _lineEndingRe = RegExp(r'\r\n?');
  static final RegExp _inlineBlockTagRe = RegExp(
    r'<(?:br\s*/?|/?(?:p|div|li|tr|h[1-6]|ul|ol)(?:\s[^>]*)?)>',
    caseSensitive: false,
  );
  static final RegExp _multilineBreakTagRe = RegExp(
    r'<(?:br\s*/?|/?(?:p|div|tr|h[1-6])(?:\s[^>]*)?|/li\s*)>',
    caseSensitive: false,
  );
  static final RegExp _listContainerTagRe = RegExp(
    r'</?(?:ul|ol)(?:\s[^>]*)?>',
    caseSensitive: false,
  );
  static final RegExp _listItemOpenRe = RegExp(
    r'\n?<li(?:\s[^>]*)?>',
    caseSensitive: false,
  );
  static final RegExp _htmlTagRe = RegExp(r'<[^>]+>');
  static final RegExp _wsCollapseRe = RegExp(r'\s+');
  static final RegExp _lineTrimRe = RegExp(r'[ \t]+\n|\n[ \t]+');
  static final RegExp _excessBlankLinesRe = RegExp(r'\n{3,}');
  static final RegExp _numericHexEntityRe = RegExp(
    r'&#x([0-9a-fA-F]+);',
    caseSensitive: false,
  );
  static final RegExp _numericDecEntityRe = RegExp(r'&#(\d+);');

  static String _stripAllTags(String text) => text.replaceAll(_htmlTagRe, '');

  static String _decodeHtmlEntities(String text) {
    if (!text.contains('&')) return text;
    var out = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
    out = out.replaceAllMapped(_numericHexEntityRe, (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return _safeCodePoint(code) ?? m.group(0)!;
    });
    out = out.replaceAllMapped(_numericDecEntityRe, (m) {
      final code = int.tryParse(m.group(1)!);
      return _safeCodePoint(code) ?? m.group(0)!;
    });
    return out.replaceAll('&amp;', '&');
  }

  static String? _safeCodePoint(int? code) {
    if (code == null || code <= 0 || code > 0x10FFFF) return null;
    if (code >= 0xD800 && code <= 0xDFFF) return null;
    if (code == 0xA0) return ' ';
    if (code < 0x20 && code != 0x09 && code != 0x0A && code != 0x0D) {
      return null;
    }
    return String.fromCharCode(code);
  }

  /// Converts raw TrueNAS alert text into single-line plain text suitable for
  /// compact summaries, identifier extraction, and word-boundary alert routing.
  static String toPlainInline(String raw) {
    if (raw.isEmpty) return '';
    if (!raw.contains('<') && !raw.contains('&')) {
      return raw.replaceAll(_wsCollapseRe, ' ').trim();
    }
    final stripped = _stripAllTags(raw.replaceAll(_inlineBlockTagRe, ' '));
    return _decodeHtmlEntities(stripped).replaceAll(_wsCollapseRe, ' ').trim();
  }

  /// Converts raw TrueNAS alert text into readable multi-line plain text:
  /// `<br>`/`</p>`/`</li>` become newlines, `<li>` becomes `\n• `, remaining
  /// HTML tags are stripped, named/numeric entities are decoded, and excess
  /// blank lines are collapsed.
  static String toPlainMultiline(String raw) {
    if (raw.isEmpty) return '';
    var text = raw.replaceAll(_lineEndingRe, '\n');
    if (!text.contains('<') && !text.contains('&')) {
      return text
          .replaceAll(_lineTrimRe, '\n')
          .replaceAll(_excessBlankLinesRe, '\n\n')
          .trim();
    }
    text = text
        .replaceAll(_listContainerTagRe, '')
        .replaceAll(_multilineBreakTagRe, '\n')
        .replaceAll(_listItemOpenRe, '\n• ');
    text = _stripAllTags(text);
    text = _decodeHtmlEntities(text);
    text = text
        .replaceAll(_lineTrimRe, '\n')
        .replaceAll(_excessBlankLinesRe, '\n\n');
    return text.trim();
  }
}
