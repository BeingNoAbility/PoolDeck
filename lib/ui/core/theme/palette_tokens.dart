import 'package:material_ui/material_ui.dart';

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
        nullValue: Color(0xFF94A3B8), // WCAG AA slate null (7.5:1 on #0B1220)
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
      nullValue: Color(0xFF475569), // WCAG AA slate null (7.1:1 on #F7F9FC)
    );
  }
}

/// Centralized accent palette for Official TrueNAS Catalog & community app
/// category badges (keeps all color tokens inside `lib/ui/core/theme/`).
abstract final class CatalogCategoryPalette {
  static const Color sky = Color(0xFF0EA5E9);
  static const Color pink = Color(0xFFEC4899);
  static const Color teal = Color(0xFF14B8A6);
  static const Color emerald = Color(0xFF10B981);
  static const Color blue = Color(0xFF3B82F6);
  static const Color indigo = Color(0xFF6366F1);
  static const Color violet = Color(0xFF8B5CF6);
  static const Color amber = Color(0xFFF59E0B);
  static const Color cyan = Color(0xFF06B6D4);
  static const Color purple = Color(0xFFA855F7);
  static const Color slate = Color(0xFF64748B);
  static const Color green = Color(0xFF22C55E);
  static const Color red = Color(0xFFEF4444);
  static const Color azure = Color(0xFF0284C7);
  static const Color orange = Color(0xFFF97316);
  static const Color ochre = Color(0xFFD97706);
  static const Color charcoal = Color(0xFF475569);
  static const Color deepTeal = Color(0xFF0D9488);
  static const Color rose = Color(0xFFF43F5E);
}
