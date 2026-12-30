import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Semantic health, hardware bay-role, guardrail, sandbox, and Pro-mode color
/// tokens for PoolDeck.
///
/// Color roles are strictly separated to avoid semantic collisions:
/// - [healthy], [attention], [critical]: system health & operational risk ONLY.
/// - [neutralBadge]: count badges and neutral metadata tags.
/// - [guardrail]: read-only protection lock & RBAC-restricted states (Slate).
/// - [sandbox]: built-in demo sandbox indicator (burnt sienna, dashed border).
/// - [proBadge]: Pro Mode badges & auto-reveal banners (Indigo outline).
/// - [protected]: ZFS Special / Dedup hardware bay roles ONLY (Violet).
/// - [baySlogFg]: high-contrast foreground for ZFS SLOG bay badges.
@immutable
class PoolDeckSemanticColors extends ThemeExtension<PoolDeckSemanticColors> {
  const PoolDeckSemanticColors({
    required this.healthy,
    required this.healthyContainer,
    required this.healthyFill,
    required this.onHealthyFill,
    required this.attention,
    required this.attentionContainer,
    required this.attentionFill,
    required this.onAttentionFill,
    required this.critical,
    required this.criticalContainer,
    required this.criticalFill,
    required this.onCriticalFill,
    required this.protected,
    required this.protectedContainer,
    required this.neutralBadge,
    required this.neutralBadgeContainer,
    required this.guardrail,
    required this.guardrailContainer,
    required this.sandbox,
    required this.sandboxContainer,
    required this.proBadge,
    required this.proBadgeContainer,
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
    required this.baySlogFg,
    required this.baySpareTint,
    required this.skeletonBase,
    required this.skeletonHighlight,
    required this.sidebarSurface,
    required this.sidebarSelectedBg,
    required this.terminalBackground,
    required this.terminalForeground,
    required this.terminalError,
  });

  final Color healthy;
  final Color healthyContainer;
  final Color healthyFill;
  final Color onHealthyFill;
  final Color attention;
  final Color attentionContainer;
  final Color attentionFill;
  final Color onAttentionFill;
  final Color critical;
  final Color criticalContainer;
  final Color criticalFill;
  final Color onCriticalFill;
  final Color protected;
  final Color protectedContainer;
  final Color neutralBadge;
  final Color neutralBadgeContainer;
  final Color guardrail;
  final Color guardrailContainer;
  final Color sandbox;
  final Color sandboxContainer;
  final Color proBadge;
  final Color proBadgeContainer;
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
  final Color baySlogFg;
  final Color baySpareTint;
  final Color skeletonBase;
  final Color skeletonHighlight;
  final Color sidebarSurface;
  final Color sidebarSelectedBg;
  final Color terminalBackground;
  final Color terminalForeground;
  final Color terminalError;

  /// Resolves a WCAG 2.2 AA (>= 4.5:1) soft container background for semantic
  /// foreground tokens, avoiding low-contrast translucent fills (especially
  /// light-mode amber alpha overlays).
  Color softContainerFor(Color foreground, {double fallbackAlpha = 0.12}) {
    if (foreground == healthy) return healthyContainer;
    if (foreground == attention) return attentionContainer;
    if (foreground == critical) return criticalContainer;
    if (foreground == protected) return protectedContainer;
    if (foreground == neutralBadge) return neutralBadgeContainer;
    if (foreground == guardrail) return guardrailContainer;
    if (foreground == sandbox) return sandboxContainer;
    if (foreground == proBadge) return proBadgeContainer;
    return foreground.withValues(alpha: fallbackAlpha);
  }

  static const light = PoolDeckSemanticColors(
    // WCAG 2.1 AA (>= 4.5:1) foreground tokens against soft containers & white cards
    healthy: Color(0xFF047857),
    healthyContainer: Color(0xFFE6F9F2),
    healthyFill: Color(0xFF047857),
    onHealthyFill: Color(0xFFFFFFFF),
    attention: Color(0xFFB45309),
    attentionContainer: Color(0xFFFEF3C7),
    attentionFill: Color(0xFFB45309),
    onAttentionFill: Color(0xFFFFFFFF),
    critical: Color(0xFFBE123C),
    criticalContainer: Color(0xFFFFE4E6),
    criticalFill: Color(0xFFBE123C),
    onCriticalFill: Color(0xFFFFFFFF),
    protected: Color(0xFF6D28D9),
    protectedContainer: Color(0xFFF3E8FF),
    neutralBadge: Color(0xFF475569),
    neutralBadgeContainer: Color(0xFFF1F5F9),
    guardrail: Color(0xFF334155),
    guardrailContainer: Color(0xFFE2E8F0),
    // Distinct warm terracotta sandbox hue (visually separated from amber attention)
    sandbox: Color(0xFF9A3412),
    sandboxContainer: Color(0xFFFFF7ED),
    proBadge: Color(0xFF4338CA),
    proBadgeContainer: Color(0xFFEEF2FF),
    cardBorder: Color(0xFFE2E8F0),
    cardShadow: Color(0x0D0F172A),
    heroGradientStart: Color(0xFF0369A1),
    heroGradientEnd: Color(0xFF0F766E),
    attentionGradientStart: Color(0xFFB45309),
    attentionGradientEnd: Color(0xFFC2410C),
    criticalGradientStart: Color(0xFFBE123C),
    criticalGradientEnd: Color(0xFF9F1239),
    baySurface: Color(0xFFF8FAFC),
    bayL2arcTint: Color(0xFFE0F2FE),
    baySlogTint: Color(0xFFE0E7FF),
    baySlogFg: Color(0xFF4338CA),
    baySpareTint: Color(0xFFCCFBF1),
    skeletonBase: Color(0xFFE8EEF5),
    skeletonHighlight: Color(0xFFF4F7FB),
    sidebarSurface: Color(0xFFFAFCFF),
    sidebarSelectedBg: Color(0xFFE0F2FE),
    terminalBackground: Color(0xFF0B1120),
    terminalForeground: Color(0xFFE2E8F0),
    terminalError: Color(0xFFFCA5A5),
  );

  static const dark = PoolDeckSemanticColors(
    healthy: Color(0xFF34D399),
    healthyContainer: Color(0xFF0F2D27),
    healthyFill: Color(0xFF34D399),
    onHealthyFill: Color(0xFF0C1322),
    attention: Color(0xFFFBBF24),
    attentionContainer: Color(0xFF35260C),
    attentionFill: Color(0xFFFBBF24),
    onAttentionFill: Color(0xFF0C1322),
    critical: Color(0xFFFB7185),
    criticalContainer: Color(0xFF3A1320),
    criticalFill: Color(0xFFBE123C),
    onCriticalFill: Color(0xFFFFFFFF),
    protected: Color(0xFFC084FC),
    protectedContainer: Color(0xFF2B1B42),
    neutralBadge: Color(0xFF94A3B8),
    neutralBadgeContainer: Color(0xFF1E293B),
    guardrail: Color(0xFFCBD5E1),
    guardrailContainer: Color(0xFF1E293B),
    sandbox: Color(0xFFFB923C),
    sandboxContainer: Color(0xFF2A170B),
    proBadge: Color(0xFF818CF8),
    proBadgeContainer: Color(0xFF1E1B4B),
    cardBorder: Color(0xFF25344E),
    cardShadow: Color(0x40000000),
    heroGradientStart: Color(0xFF0369A1),
    heroGradientEnd: Color(0xFF0F766E),
    attentionGradientStart: Color(0xFFB45309),
    attentionGradientEnd: Color(0xFFC2410C),
    criticalGradientStart: Color(0xFFBE123C),
    criticalGradientEnd: Color(0xFF9F1239),
    baySurface: Color(0xFF1A253B),
    bayL2arcTint: Color(0xFF132E47),
    baySlogTint: Color(0xFF1E264A),
    baySlogFg: Color(0xFFA5B4FC),
    baySpareTint: Color(0xFF123332),
    skeletonBase: Color(0xFF1B273D),
    skeletonHighlight: Color(0xFF24334F),
    sidebarSurface: Color(0xFF101829),
    sidebarSelectedBg: Color(0xFF16324F),
    terminalBackground: Color(0xFF080D1A),
    terminalForeground: Color(0xFFE2E8F0),
    terminalError: Color(0xFFFCA5A5),
  );

  @override
  PoolDeckSemanticColors copyWith({
    Color? healthy,
    Color? healthyContainer,
    Color? healthyFill,
    Color? onHealthyFill,
    Color? attention,
    Color? attentionContainer,
    Color? attentionFill,
    Color? onAttentionFill,
    Color? critical,
    Color? criticalContainer,
    Color? criticalFill,
    Color? onCriticalFill,
    Color? protected,
    Color? protectedContainer,
    Color? neutralBadge,
    Color? neutralBadgeContainer,
    Color? guardrail,
    Color? guardrailContainer,
    Color? sandbox,
    Color? sandboxContainer,
    Color? proBadge,
    Color? proBadgeContainer,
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
    Color? baySlogFg,
    Color? baySpareTint,
    Color? skeletonBase,
    Color? skeletonHighlight,
    Color? sidebarSurface,
    Color? sidebarSelectedBg,
    Color? terminalBackground,
    Color? terminalForeground,
    Color? terminalError,
  }) {
    return PoolDeckSemanticColors(
      healthy: healthy ?? this.healthy,
      healthyContainer: healthyContainer ?? this.healthyContainer,
      healthyFill: healthyFill ?? this.healthyFill,
      onHealthyFill: onHealthyFill ?? this.onHealthyFill,
      attention: attention ?? this.attention,
      attentionContainer: attentionContainer ?? this.attentionContainer,
      attentionFill: attentionFill ?? this.attentionFill,
      onAttentionFill: onAttentionFill ?? this.onAttentionFill,
      critical: critical ?? this.critical,
      criticalContainer: criticalContainer ?? this.criticalContainer,
      criticalFill: criticalFill ?? this.criticalFill,
      onCriticalFill: onCriticalFill ?? this.onCriticalFill,
      protected: protected ?? this.protected,
      protectedContainer: protectedContainer ?? this.protectedContainer,
      neutralBadge: neutralBadge ?? this.neutralBadge,
      neutralBadgeContainer:
          neutralBadgeContainer ?? this.neutralBadgeContainer,
      guardrail: guardrail ?? this.guardrail,
      guardrailContainer: guardrailContainer ?? this.guardrailContainer,
      sandbox: sandbox ?? this.sandbox,
      sandboxContainer: sandboxContainer ?? this.sandboxContainer,
      proBadge: proBadge ?? this.proBadge,
      proBadgeContainer: proBadgeContainer ?? this.proBadgeContainer,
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
      baySlogFg: baySlogFg ?? this.baySlogFg,
      baySpareTint: baySpareTint ?? this.baySpareTint,
      skeletonBase: skeletonBase ?? this.skeletonBase,
      skeletonHighlight: skeletonHighlight ?? this.skeletonHighlight,
      sidebarSurface: sidebarSurface ?? this.sidebarSurface,
      sidebarSelectedBg: sidebarSelectedBg ?? this.sidebarSelectedBg,
      terminalBackground: terminalBackground ?? this.terminalBackground,
      terminalForeground: terminalForeground ?? this.terminalForeground,
      terminalError: terminalError ?? this.terminalError,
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
      healthyFill: Color.lerp(healthyFill, other.healthyFill, t)!,
      onHealthyFill: Color.lerp(onHealthyFill, other.onHealthyFill, t)!,
      attention: Color.lerp(attention, other.attention, t)!,
      attentionContainer:
          Color.lerp(attentionContainer, other.attentionContainer, t)!,
      attentionFill: Color.lerp(attentionFill, other.attentionFill, t)!,
      onAttentionFill: Color.lerp(onAttentionFill, other.onAttentionFill, t)!,
      critical: Color.lerp(critical, other.critical, t)!,
      criticalContainer:
          Color.lerp(criticalContainer, other.criticalContainer, t)!,
      criticalFill: Color.lerp(criticalFill, other.criticalFill, t)!,
      onCriticalFill: Color.lerp(onCriticalFill, other.onCriticalFill, t)!,
      protected: Color.lerp(protected, other.protected, t)!,
      protectedContainer:
          Color.lerp(protectedContainer, other.protectedContainer, t)!,
      neutralBadge: Color.lerp(neutralBadge, other.neutralBadge, t)!,
      neutralBadgeContainer:
          Color.lerp(neutralBadgeContainer, other.neutralBadgeContainer, t)!,
      guardrail: Color.lerp(guardrail, other.guardrail, t)!,
      guardrailContainer:
          Color.lerp(guardrailContainer, other.guardrailContainer, t)!,
      sandbox: Color.lerp(sandbox, other.sandbox, t)!,
      sandboxContainer:
          Color.lerp(sandboxContainer, other.sandboxContainer, t)!,
      proBadge: Color.lerp(proBadge, other.proBadge, t)!,
      proBadgeContainer:
          Color.lerp(proBadgeContainer, other.proBadgeContainer, t)!,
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
      baySlogFg: Color.lerp(baySlogFg, other.baySlogFg, t)!,
      baySpareTint: Color.lerp(baySpareTint, other.baySpareTint, t)!,
      skeletonBase: Color.lerp(skeletonBase, other.skeletonBase, t)!,
      skeletonHighlight:
          Color.lerp(skeletonHighlight, other.skeletonHighlight, t)!,
      sidebarSurface: Color.lerp(sidebarSurface, other.sidebarSurface, t)!,
      sidebarSelectedBg:
          Color.lerp(sidebarSelectedBg, other.sidebarSelectedBg, t)!,
      terminalBackground:
          Color.lerp(terminalBackground, other.terminalBackground, t)!,
      terminalForeground:
          Color.lerp(terminalForeground, other.terminalForeground, t)!,
      terminalError: Color.lerp(terminalError, other.terminalError, t)!,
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

  static ThemeData light({bool compactPro = false}) => _buildTheme(
        compactPro: compactPro,
        scheme: ColorScheme.fromSeed(
          seedColor: _lightSeed,
          brightness: Brightness.light,
          surface: const Color(0xFFFFFFFF),
          primary: const Color(0xFF0369A1),
          secondary: const Color(0xFF0F766E),
        ),
        semanticColors: PoolDeckSemanticColors.light,
        scaffoldBg: const Color(0xFFF4F7FB),
        appBarBg: const Color(0xFFFAFCFF),
        navBg: const Color(0xFFFFFFFF),
        navIndicator: const Color(0xFFE0F2FE),
        navSelected: const Color(0xFF0369A1),
        navUnselected: const Color(0xFF64748B),
        cardBg: Colors.white,
        cardBorder: const Color(0xFFE2E8F0).withValues(alpha: 0.9),
        chipBorder: const Color(0xFFCBD5E1).withValues(alpha: 0.65),
        segBorder: const Color(0xFFCBD5E1),
        segSelectedBg: const Color(0xFFE0F2FE),
        segUnselectedBg: Colors.white,
        segDisabledFg: const Color(0xFF94A3B8),
        segSelectedFg: const Color(0xFF0369A1),
        segUnselectedFg: const Color(0xFF334155),
        switchDisabledThumb: const Color(0xFFCBD5E1),
        switchSelectedThumb: Colors.white,
        switchUnselectedThumb: const Color(0xFF64748B),
        switchDisabledTrack: const Color(0xFFE2E8F0),
        switchSelectedTrack: const Color(0xFF0369A1),
        switchUnselectedTrack: const Color(0xFFE2E8F0),
        switchOutline: const Color(0xFFCBD5E1),
        inputFill: const Color(0xFFF8FAFC),
        inputBorder: const Color(0xFFCBD5E1),
        inputEnabledBorder: const Color(0xFFCBD5E1).withValues(alpha: 0.8),
        inputFocusedBorder: const Color(0xFF0369A1),
        outlinedBorder: const Color(0xFFCBD5E1).withValues(alpha: 0.9),
        dividerColor: const Color(0xFFE2E8F0).withValues(alpha: 0.75),
      );

  static ThemeData dark({bool compactPro = false}) => _buildTheme(
        compactPro: compactPro,
        scheme: ColorScheme.fromSeed(
          seedColor: _darkSeed,
          brightness: Brightness.dark,
          surface: const Color(0xFF131C2E),
          primary: const Color(0xFF38BDF8),
          secondary: const Color(0xFF2DD4BF),
        ),
        semanticColors: PoolDeckSemanticColors.dark,
        scaffoldBg: const Color(0xFF0C1322),
        appBarBg: const Color(0xFF101829),
        navBg: const Color(0xFF111A2C),
        navIndicator: const Color(0xFF13334F),
        navSelected: const Color(0xFF38BDF8),
        navUnselected: const Color(0xFF94A3B8),
        cardBg: const Color(0xFF151F33),
        cardBorder: const Color(0xFF25344E),
        chipBorder: const Color(0xFF2B3C59),
        segBorder: const Color(0xFF2B3C59),
        segSelectedBg: const Color(0xFF13334F),
        segUnselectedBg: const Color(0xFF151F33),
        segDisabledFg: const Color(0xFF475569),
        segSelectedFg: const Color(0xFF7DD3FC),
        segUnselectedFg: const Color(0xFFCBD5E1),
        switchDisabledThumb: const Color(0xFF475569),
        switchSelectedThumb: const Color(0xFF0C1322),
        switchUnselectedThumb: const Color(0xFF94A3B8),
        switchDisabledTrack: const Color(0xFF1E293B),
        switchSelectedTrack: const Color(0xFF38BDF8),
        switchUnselectedTrack: const Color(0xFF1E293B),
        switchOutline: const Color(0xFF334155),
        inputFill: const Color(0xFF0F172A),
        inputBorder: const Color(0xFF334155),
        inputEnabledBorder: const Color(0xFF2B3C59),
        inputFocusedBorder: const Color(0xFF38BDF8),
        outlinedBorder: const Color(0xFF334155),
        dividerColor: const Color(0xFF24324B),
      );

  static ThemeData _buildTheme({
    required bool compactPro,
    required ColorScheme scheme,
    required PoolDeckSemanticColors semanticColors,
    required Color scaffoldBg,
    required Color appBarBg,
    required Color navBg,
    required Color navIndicator,
    required Color navSelected,
    required Color navUnselected,
    required Color cardBg,
    required Color cardBorder,
    required Color chipBorder,
    required Color segBorder,
    required Color segSelectedBg,
    required Color segUnselectedBg,
    required Color segDisabledFg,
    required Color segSelectedFg,
    required Color segUnselectedFg,
    required Color switchDisabledThumb,
    required Color switchSelectedThumb,
    required Color switchUnselectedThumb,
    required Color switchDisabledTrack,
    required Color switchSelectedTrack,
    required Color switchUnselectedTrack,
    required Color switchOutline,
    required Color inputFill,
    required Color inputBorder,
    required Color inputEnabledBorder,
    required Color inputFocusedBorder,
    required Color outlinedBorder,
    required Color dividerColor,
  }) {
    final cardRadius = compactPro ? 12.0 : 18.0;
    final controlRadius = compactPro ? 9.0 : 13.0;
    final dialogRadius = compactPro ? 16.0 : 22.0;
    final buttonPad = compactPro
        ? const EdgeInsets.symmetric(horizontal: 15, vertical: 10)
        : const EdgeInsets.symmetric(horizontal: 18, vertical: 13);
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(controlRadius),
    );
    final disabledBorderColor = scheme.onSurface.withValues(alpha: 0.12);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: _primaryFontFamily,
      fontFamilyFallback: _cjkFontFallback,
      scaffoldBackgroundColor: scaffoldBg,
      extensions: [semanticColors],
      appBarTheme: AppBarTheme(
        backgroundColor: appBarBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: _buildSystemOverlayStyle(scheme.brightness),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: navBg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: navIndicator,
        height: 74,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            overflow: TextOverflow.ellipsis,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? navSelected : navUnselected,
          );
        }),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardBg,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: cardBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(dialogRadius),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(dialogRadius)),
        ),
      ),
      snackBarTheme: _buildSnackBarTheme(
        isDark: scheme.brightness == Brightness.dark,
        controlRadius: controlRadius,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(compactPro ? 8 : 999),
        ),
        side: BorderSide(color: chipBorder),
      ),
      segmentedButtonTheme: _buildSegmentedButtonTheme(
        controlShape: controlShape,
        borderColor: segBorder,
        disabledBorderColor: disabledBorderColor,
        selectedBg: segSelectedBg,
        unselectedBg: segUnselectedBg,
        disabledSelectedBg: scheme.onSurface.withValues(alpha: 0.12),
        disabledUnselectedBg: scheme.onSurface.withValues(alpha: 0.04),
        disabledFg: segDisabledFg,
        selectedFg: segSelectedFg,
        unselectedFg: segUnselectedFg,
      ),
      switchTheme: _buildSwitchTheme(
        disabledThumb: switchDisabledThumb,
        selectedThumb: switchSelectedThumb,
        unselectedThumb: switchUnselectedThumb,
        disabledTrack: switchDisabledTrack,
        selectedTrack: switchSelectedTrack,
        unselectedTrack: switchUnselectedTrack,
        outline: switchOutline,
      ),
      iconButtonTheme: _buildIconButtonTheme(
        controlShape: controlShape,
        disabledIconColor: scheme.onSurface.withValues(alpha: 0.38),
      ),
      inputDecorationTheme: _buildInputDecorationTheme(
        controlRadius: controlRadius,
        compactPro: compactPro,
        fill: inputFill,
        border: inputBorder,
        enabledBorder: inputEnabledBorder,
        focusedBorder: inputFocusedBorder,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(padding: buttonPad, shape: controlShape),
      ),
      outlinedButtonTheme: _buildOutlinedButtonTheme(
        padding: buttonPad,
        controlShape: controlShape,
        borderColor: outlinedBorder,
        disabledBorderColor: disabledBorderColor,
      ),
      dividerTheme: DividerThemeData(color: dividerColor),
    );
  }

  /// High-contrast floating SnackBar styling for both Light and Dark modes.
  ///
  /// Deliberately omits `width:` at the Theme level so narrow 360px phones
  /// never hit Flutter's `assert(width == null || margin == null)` or clip
  /// horizontally; callers apply responsive desktop width when `screenWidth >= 720`.
  static SnackBarThemeData _buildSnackBarTheme({
    required bool isDark,
    required double controlRadius,
  }) =>
      SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        showCloseIcon: true,
        elevation: 6,
        backgroundColor: const Color(0xFF1E293B),
        contentTextStyle: TextStyle(
          color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFFFFFFFF),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor:
            isDark ? const Color(0xFF38BDF8) : const Color(0xFF7DD3FC),
        disabledActionTextColor:
            isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        closeIconColor:
            isDark ? const Color(0xFFCBD5E1) : const Color(0xFFE2E8F0),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          side: isDark
              ? const BorderSide(color: Color(0xFF334155))
              : BorderSide.none,
        ),
      );

  static SystemUiOverlayStyle _buildSystemOverlayStyle(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: iconBrightness,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: iconBrightness,
    );
  }

  static InputDecorationTheme _buildInputDecorationTheme({
    required double controlRadius,
    required bool compactPro,
    required Color fill,
    required Color border,
    required Color enabledBorder,
    required Color focusedBorder,
  }) =>
      InputDecorationTheme(
        filled: true,
        fillColor: fill,
        isDense: compactPro,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: enabledBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: focusedBorder, width: 1.6),
        ),
      );

  static OutlinedButtonThemeData _buildOutlinedButtonTheme({
    required EdgeInsets padding,
    required OutlinedBorder controlShape,
    required Color borderColor,
    required Color disabledBorderColor,
  }) =>
      OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: padding,
          shape: controlShape,
        ).copyWith(
          side: WidgetStateProperty.resolveWith<BorderSide>(
            (states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? disabledBorderColor
                  : borderColor,
            ),
          ),
        ),
      );

  static SegmentedButtonThemeData _buildSegmentedButtonTheme({
    required OutlinedBorder controlShape,
    required Color borderColor,
    required Color disabledBorderColor,
    required Color selectedBg,
    required Color unselectedBg,
    required Color disabledSelectedBg,
    required Color disabledUnselectedBg,
    required Color disabledFg,
    required Color selectedFg,
    required Color unselectedFg,
  }) =>
      SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          shape: WidgetStatePropertyAll(controlShape),
          side: WidgetStateProperty.resolveWith<BorderSide>(
            (s) => BorderSide(
              color: s.contains(WidgetState.disabled)
                  ? disabledBorderColor
                  : borderColor,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith<Color>((s) {
            if (s.contains(WidgetState.disabled)) {
              return s.contains(WidgetState.selected)
                  ? disabledSelectedBg
                  : disabledUnselectedBg;
            }
            return s.contains(WidgetState.selected) ? selectedBg : unselectedBg;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((s) {
            if (s.contains(WidgetState.disabled)) return disabledFg;
            return s.contains(WidgetState.selected) ? selectedFg : unselectedFg;
          }),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      );

  static SwitchThemeData _buildSwitchTheme({
    required Color disabledThumb,
    required Color selectedThumb,
    required Color unselectedThumb,
    required Color disabledTrack,
    required Color selectedTrack,
    required Color unselectedTrack,
    required Color outline,
  }) =>
      SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.padded,
        thumbColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return disabledThumb;
          return s.contains(WidgetState.selected)
              ? selectedThumb
              : unselectedThumb;
        }),
        trackColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return disabledTrack;
          return s.contains(WidgetState.selected)
              ? selectedTrack
              : unselectedTrack;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.transparent : outline,
        ),
      );

  /// Guards against Flutter Material 3 `ListTile.build` wrapping its subtree in
  /// `IconButtonTheme(style: existing.copyWith(foregroundColor:
  /// WidgetStatePropertyAll(onSurfaceVariant)))`, which overrides M3's 38%
  /// disabled dimming on every disabled `IconButton` inside a `ListTile`.
  /// Because `ButtonStyleButton` resolves `themeStyle.iconColor` before
  /// `themeStyle.foregroundColor`, specifying only the disabled state on
  /// `iconColor` restores uniform 38% dimming without affecting enabled or
  /// explicitly `disabledColor`-styled `IconButton`s.
  static IconButtonThemeData _buildIconButtonTheme({
    required OutlinedBorder controlShape,
    required Color disabledIconColor,
  }) =>
      IconButtonThemeData(
        style: IconButton.styleFrom(shape: controlShape).copyWith(
          iconColor: WidgetStateProperty.resolveWith<Color?>(
            (states) => states.contains(WidgetState.disabled)
                ? disabledIconColor
                : null,
          ),
        ),
      );
}

extension PoolDeckThemeContext on BuildContext {
  PoolDeckSemanticColors get semanticColors =>
      Theme.of(this).extension<PoolDeckSemanticColors>() ??
      PoolDeckSemanticColors.light;

  /// Resolves the active card border radius (12px in compact Pro mode, 18px in Simple mode).
  double get poolDeckCardRadius {
    final shape = Theme.of(this).cardTheme.shape;
    if (shape is RoundedRectangleBorder) {
      final br = shape.borderRadius;
      if (br is BorderRadius) {
        return br.topLeft.x;
      }
    }
    return 16.0;
  }

  /// Resolves the active control border radius (9px in compact Pro mode, 13px in Simple mode).
  double get poolDeckControlRadius => isCompactProTheme ? 9.0 : 13.0;

  /// True when the active theme is tightened for ProOps density.
  bool get isCompactProTheme => poolDeckCardRadius <= 13.0;
}
