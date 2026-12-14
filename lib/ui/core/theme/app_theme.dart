import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Semantic health, guardrail, bay-role, and soft gradient colors aligned with
/// PoolDeck's warm consumer personal-cloud aesthetic (fnOS / ZSpace inspired).
@immutable
class PoolDeckSemanticColors extends ThemeExtension<PoolDeckSemanticColors> {
  const PoolDeckSemanticColors({
    required this.healthy,
    required this.healthyContainer,
    required this.attention,
    required this.attentionContainer,
    required this.critical,
    required this.criticalContainer,
    required this.protected,
    required this.protectedContainer,
    required this.cardBorder,
    required this.cardShadow,
    required this.heroGradientStart,
    required this.heroGradientEnd,
    required this.attentionGradientStart,
    required this.attentionGradientEnd,
    required this.criticalGradientStart,
    required this.criticalGradientEnd,
    required this.baySurface,
    required this.bayL2arcTint,
    required this.baySlogTint,
    required this.baySpareTint,
    required this.skeletonBase,
    required this.skeletonHighlight,
  });

  final Color healthy;
  final Color healthyContainer;
  final Color attention;
  final Color attentionContainer;
  final Color critical;
  final Color criticalContainer;
  final Color protected;
  final Color protectedContainer;
  final Color cardBorder;
  final Color cardShadow;
  final Color heroGradientStart;
  final Color heroGradientEnd;
  final Color attentionGradientStart;
  final Color attentionGradientEnd;
  final Color criticalGradientStart;
  final Color criticalGradientEnd;
  final Color baySurface;
  final Color bayL2arcTint;
  final Color baySlogTint;
  final Color baySpareTint;
  final Color skeletonBase;
  final Color skeletonHighlight;

  static const light = PoolDeckSemanticColors(
    // WCAG 2.1 AA (>= 4.5:1) foreground tokens against soft containers & white cards
    healthy: Color(0xFF047857),
    healthyContainer: Color(0xFFE6F9F2),
    attention: Color(0xFFB45309),
    attentionContainer: Color(0xFFFEF3C7),
    critical: Color(0xFFBE123C),
    criticalContainer: Color(0xFFFFE4E6),
    protected: Color(0xFF7C3AED),
    protectedContainer: Color(0xFFF3E8FF),
    cardBorder: Color(0xFFE2E8F0),
    cardShadow: Color(0x0D0F172A),
    heroGradientStart: Color(0xFF0EA5E9),
    heroGradientEnd: Color(0xFF0D9488),
    attentionGradientStart: Color(0xFFF59E0B),
    attentionGradientEnd: Color(0xFFEA580C),
    criticalGradientStart: Color(0xFFF43F5E),
    criticalGradientEnd: Color(0xFFBE123C),
    baySurface: Color(0xFFF8FAFC),
    bayL2arcTint: Color(0xFFE0F2FE),
    baySlogTint: Color(0xFFE0E7FF),
    baySpareTint: Color(0xFFCCFBF1),
    skeletonBase: Color(0xFFE8EEF5),
    skeletonHighlight: Color(0xFFF4F7FB),
  );

  static const dark = PoolDeckSemanticColors(
    healthy: Color(0xFF34D399),
    healthyContainer: Color(0xFF0F2D27),
    attention: Color(0xFFFBBF24),
    attentionContainer: Color(0xFF35260C),
    critical: Color(0xFFFB7185),
    criticalContainer: Color(0xFF3A1320),
    protected: Color(0xFFC084FC),
    protectedContainer: Color(0xFF2B1B42),
    cardBorder: Color(0xFF25344E),
    cardShadow: Color(0x40000000),
    heroGradientStart: Color(0xFF0284C7),
    heroGradientEnd: Color(0xFF0F766E),
    attentionGradientStart: Color(0xFFB45309),
    attentionGradientEnd: Color(0xFFC2410C),
    criticalGradientStart: Color(0xFFBE123C),
    criticalGradientEnd: Color(0xFF9F1239),
    baySurface: Color(0xFF1A253B),
    bayL2arcTint: Color(0xFF132E47),
    baySlogTint: Color(0xFF1E264A),
    baySpareTint: Color(0xFF123332),
    skeletonBase: Color(0xFF1B273D),
    skeletonHighlight: Color(0xFF24334F),
  );

  @override
  PoolDeckSemanticColors copyWith({
    Color? healthy,
    Color? healthyContainer,
    Color? attention,
    Color? attentionContainer,
    Color? critical,
    Color? criticalContainer,
    Color? protected,
    Color? protectedContainer,
    Color? cardBorder,
    Color? cardShadow,
    Color? heroGradientStart,
    Color? heroGradientEnd,
    Color? attentionGradientStart,
    Color? attentionGradientEnd,
    Color? criticalGradientStart,
    Color? criticalGradientEnd,
    Color? baySurface,
    Color? bayL2arcTint,
    Color? baySlogTint,
    Color? baySpareTint,
    Color? skeletonBase,
    Color? skeletonHighlight,
  }) {
    return PoolDeckSemanticColors(
      healthy: healthy ?? this.healthy,
      healthyContainer: healthyContainer ?? this.healthyContainer,
      attention: attention ?? this.attention,
      attentionContainer: attentionContainer ?? this.attentionContainer,
      critical: critical ?? this.critical,
      criticalContainer: criticalContainer ?? this.criticalContainer,
      protected: protected ?? this.protected,
      protectedContainer: protectedContainer ?? this.protectedContainer,
      cardBorder: cardBorder ?? this.cardBorder,
      cardShadow: cardShadow ?? this.cardShadow,
      heroGradientStart: heroGradientStart ?? this.heroGradientStart,
      heroGradientEnd: heroGradientEnd ?? this.heroGradientEnd,
      attentionGradientStart:
          attentionGradientStart ?? this.attentionGradientStart,
      attentionGradientEnd: attentionGradientEnd ?? this.attentionGradientEnd,
      criticalGradientStart:
          criticalGradientStart ?? this.criticalGradientStart,
      criticalGradientEnd: criticalGradientEnd ?? this.criticalGradientEnd,
      baySurface: baySurface ?? this.baySurface,
      bayL2arcTint: bayL2arcTint ?? this.bayL2arcTint,
      baySlogTint: baySlogTint ?? this.baySlogTint,
      baySpareTint: baySpareTint ?? this.baySpareTint,
      skeletonBase: skeletonBase ?? this.skeletonBase,
      skeletonHighlight: skeletonHighlight ?? this.skeletonHighlight,
    );
  }

  @override
  PoolDeckSemanticColors lerp(
    ThemeExtension<PoolDeckSemanticColors>? other,
    double t,
  ) {
    if (other is! PoolDeckSemanticColors) return this;
    return PoolDeckSemanticColors(
      healthy: Color.lerp(healthy, other.healthy, t)!,
      healthyContainer:
          Color.lerp(healthyContainer, other.healthyContainer, t)!,
      attention: Color.lerp(attention, other.attention, t)!,
      attentionContainer:
          Color.lerp(attentionContainer, other.attentionContainer, t)!,
      critical: Color.lerp(critical, other.critical, t)!,
      criticalContainer:
          Color.lerp(criticalContainer, other.criticalContainer, t)!,
      protected: Color.lerp(protected, other.protected, t)!,
      protectedContainer:
          Color.lerp(protectedContainer, other.protectedContainer, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      heroGradientStart:
          Color.lerp(heroGradientStart, other.heroGradientStart, t)!,
      heroGradientEnd: Color.lerp(heroGradientEnd, other.heroGradientEnd, t)!,
      attentionGradientStart:
          Color.lerp(attentionGradientStart, other.attentionGradientStart, t)!,
      attentionGradientEnd:
          Color.lerp(attentionGradientEnd, other.attentionGradientEnd, t)!,
      criticalGradientStart:
          Color.lerp(criticalGradientStart, other.criticalGradientStart, t)!,
      criticalGradientEnd:
          Color.lerp(criticalGradientEnd, other.criticalGradientEnd, t)!,
      baySurface: Color.lerp(baySurface, other.baySurface, t)!,
      bayL2arcTint: Color.lerp(bayL2arcTint, other.bayL2arcTint, t)!,
      baySlogTint: Color.lerp(baySlogTint, other.baySlogTint, t)!,
      baySpareTint: Color.lerp(baySpareTint, other.baySpareTint, t)!,
      skeletonBase: Color.lerp(skeletonBase, other.skeletonBase, t)!,
      skeletonHighlight:
          Color.lerp(skeletonHighlight, other.skeletonHighlight, t)!,
    );
  }
}

class PoolDeckTheme {
  const PoolDeckTheme._();

  static const _lightSeed = Color(0xFF0369A1);
  static const _darkSeed = Color(0xFF38BDF8);
  static const _cjkFontFallback = [
    'Noto Sans CJK SC',
    'PingFang SC',
    'Microsoft YaHei',
    'Droid Sans Fallback',
    'sans-serif',
  ];

  static String? get _primaryFontFamily =>
      (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.linux)
          ? 'Roboto'
          : null;

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _lightSeed,
      brightness: Brightness.light,
      surface: const Color(0xFFFFFFFF),
      primary: const Color(0xFF0369A1),
      secondary: const Color(0xFF0D9488),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: _primaryFontFamily,
      fontFamilyFallback: _cjkFontFallback,
      scaffoldBackgroundColor: const Color(0xFFF4F7FB),
      extensions: const [PoolDeckSemanticColors.light],
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFFAFCFF),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFFFFFFFF),
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFFE0F2FE),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? const Color(0xFF0369A1) : const Color(0xFF64748B),
          );
        }),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: const Color(0xFFE2E8F0).withValues(alpha: 0.85),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        side: BorderSide(
          color: const Color(0xFFCBD5E1).withValues(alpha: 0.65),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: const Color(0xFFCBD5E1).withValues(alpha: 0.8),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF0369A1), width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: BorderSide(
            color: const Color(0xFFCBD5E1).withValues(alpha: 0.9),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: const Color(0xFFE2E8F0).withValues(alpha: 0.7),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _darkSeed,
      brightness: Brightness.dark,
      surface: const Color(0xFF131C2E),
      primary: const Color(0xFF38BDF8),
      secondary: const Color(0xFF2DD4BF),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: _primaryFontFamily,
      fontFamilyFallback: _cjkFontFallback,
      scaffoldBackgroundColor: const Color(0xFF0C1322),
      extensions: const [PoolDeckSemanticColors.dark],
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF101829),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF111A2C),
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFF13334F),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? const Color(0xFF38BDF8) : const Color(0xFF94A3B8),
          );
        }),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: const Color(0xFF151F33),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFF25344E)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xFF151F33),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF151F33),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        side: const BorderSide(color: Color(0xFF2B3C59)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF0F172A),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF334155)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF2B3C59)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF38BDF8), width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: const BorderSide(color: Color(0xFF334155)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF24324B),
      ),
    );
  }
}

extension PoolDeckThemeContext on BuildContext {
  PoolDeckSemanticColors get semanticColors =>
      Theme.of(this).extension<PoolDeckSemanticColors>() ??
      PoolDeckSemanticColors.light;
}
