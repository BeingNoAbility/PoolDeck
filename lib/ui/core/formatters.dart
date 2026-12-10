/// Safe cross-platform monospace fallback list preventing glyph missing-box
/// artifacts (e.g. tofu squares) on Linux/headless renderers.
const List<String> kPoolDeckMonoFontFallback = [
  'Roboto',
  'DejaVu Sans Mono',
  'Noto Sans CJK SC',
  'Droid Sans Fallback',
  'sans-serif',
];

/// Human-friendly byte, uptime, HTML cleanup, and serial number formatters.
class PoolDeckFormatters {
  const PoolDeckFormatters._();

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
    var value = bytes.toDouble();
    var unitIdx = 0;
    while (value >= 1000 && unitIdx < units.length - 1) {
      value /= 1000;
      unitIdx++;
    }
    final digits = value >= 100 ? 0 : (value >= 10 ? 1 : 2);
    return '${value.toStringAsFixed(digits)} ${units[unitIdx]}';
  }

  static String formatGiB(int bytes, {int? decimals}) {
    if (bytes <= 0) return '0 GiB';
    final gib = bytes / (1024 * 1024 * 1024);
    final places = decimals ?? (gib >= 10 ? 0 : 1);
    return '${gib.toStringAsFixed(places)} GiB';
  }

  static String formatUptime(double seconds, {required bool isChinese}) {
    final totalMinutes = (seconds / 60).floor();
    final days = totalMinutes ~/ (60 * 24);
    final hours = (totalMinutes % (60 * 24)) ~/ 60;
    final minutes = totalMinutes % 60;
    if (isChinese) {
      if (days > 0) return '$days 天 $hours 小时';
      if (hours > 0) return '$hours 小时 $minutes 分钟';
      return '$minutes 分钟';
    }
    if (days > 0) return '${days}d ${hours}h';
    if (hours > 0) return '${hours}h ${minutes}m';
    return '${minutes}m';
  }

  static String shortSerial(String serial) {
    if (serial.length <= 6) return serial;
    return '…${serial.substring(serial.length - 6)}';
  }

  /// Strips raw HTML tags (e.g. `<br>`, `<ul>`, `<li>`, `<p>`) commonly emitted
  /// inside TrueNAS alert messages into clean, readable multi-line plain text.
  static String stripHtml(String raw) {
    if (!raw.contains('<') && !raw.contains('&')) return raw.trim();
    var text = raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n• ')
        .replaceAll(RegExp(r'</li\s*>', caseSensitive: false), '')
        .replaceAll(RegExp(r'</?(ul|ol|p|div|b|strong|i|em|code|pre|span|a)[^>]*>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return text.trim();
  }
}
