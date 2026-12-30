import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/jq_json_preview.dart';

double _channelLinear(double channel) => channel <= 0.03928
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

double _relativeLuminance(Color c) {
  final r = _channelLinear(c.r);
  final g = _channelLinear(c.g);
  final b = _channelLinear(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Pillar 3 — WCAG 2.1 AA (>= 4.5:1) Design System Contrast Gate', () {
    void verifySemanticPalette(
      String label,
      PoolDeckSemanticColors c,
      Color cardSurface,
    ) {
      final pairs = <(String, Color, Color)>[
        ('healthy on healthyContainer', c.healthy, c.healthyContainer),
        ('healthy on cardSurface', c.healthy, cardSurface),
        ('onHealthyFill on healthyFill', c.onHealthyFill, c.healthyFill),
        ('attention on attentionContainer', c.attention, c.attentionContainer),
        ('attention on cardSurface', c.attention, cardSurface),
        ('onAttentionFill on attentionFill', c.onAttentionFill, c.attentionFill),
        ('critical on criticalContainer', c.critical, c.criticalContainer),
        ('critical on cardSurface', c.critical, cardSurface),
        ('onCriticalFill on criticalFill', c.onCriticalFill, c.criticalFill),
        ('white on heroGradientStart', Colors.white, c.heroGradientStart),
        ('white on heroGradientEnd', Colors.white, c.heroGradientEnd),
        ('white on attentionGradientStart', Colors.white, c.attentionGradientStart),
        ('white on attentionGradientEnd', Colors.white, c.attentionGradientEnd),
        ('white on criticalGradientStart', Colors.white, c.criticalGradientStart),
        ('white on criticalGradientEnd', Colors.white, c.criticalGradientEnd),
        ('protected on protectedContainer', c.protected, c.protectedContainer),
        ('protected on cardSurface', c.protected, cardSurface),
        (
          'neutralBadge on neutralBadgeContainer',
          c.neutralBadge,
          c.neutralBadgeContainer,
        ),
        ('guardrail on guardrailContainer', c.guardrail, c.guardrailContainer),
        ('sandbox on sandboxContainer', c.sandbox, c.sandboxContainer),
        ('proBadge on proBadgeContainer', c.proBadge, c.proBadgeContainer),
        ('baySlogFg on baySlogTint', c.baySlogFg, c.baySlogTint),
        ('terminalForeground on terminalBackground', c.terminalForeground, c.terminalBackground),
        ('terminalError on terminalBackground', c.terminalError, c.terminalBackground),
      ];

      for (final (name, fg, bg) in pairs) {
        final ratio = _contrastRatio(fg, bg);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason:
              '$label $name failed WCAG AA (>=4.5:1): got ${ratio.toStringAsFixed(2)}:1',
        );
      }

      // Ensure Sandbox hue is visually distinct from Attention warning hue.
      expect(c.sandbox, isNot(equals(c.attention)));
      expect(c.sandboxContainer, isNot(equals(c.attentionContainer)));
    }

    test('PoolDeckSemanticColors.light passes WCAG 2.1 AA for all pairs', () {
      verifySemanticPalette(
        'Light',
        PoolDeckSemanticColors.light,
        Colors.white,
      );
    });

    test('PoolDeckSemanticColors.dark passes WCAG 2.1 AA for all pairs', () {
      verifySemanticPalette(
        'Dark',
        PoolDeckSemanticColors.dark,
        const Color(0xFF151F33),
      );
    });

    test('JqJsonColorPalette light & dark pass WCAG 2.1 AA for all token colors', () {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final p = JqJsonColorPalette.of(brightness);
        final tokens = <(String, Color)>[
          ('punctuation', p.punctuation),
          ('key', p.key),
          ('string', p.string),
          ('number', p.number),
          ('boolean', p.boolean),
          ('nullValue', p.nullValue),
        ];
        for (final (name, fg) in tokens) {
          final ratio = _contrastRatio(fg, p.surface);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                'JqJsonColorPalette(${brightness.name}) $name on surface failed WCAG AA: ${ratio.toStringAsFixed(2)}:1',
          );
        }
      }
    });

    test('PoolDeckTheme defines SegmentedButtonTheme, SwitchTheme, and IconButtonTheme in Light & Dark', () {
      for (final theme in [
        PoolDeckTheme.light(compactPro: false),
        PoolDeckTheme.light(compactPro: true),
        PoolDeckTheme.dark(compactPro: false),
        PoolDeckTheme.dark(compactPro: true),
      ]) {
        expect(theme.segmentedButtonTheme.style, isNotNull);
        expect(theme.switchTheme.thumbColor, isNotNull);
        expect(theme.switchTheme.trackColor, isNotNull);
        expect(theme.iconButtonTheme.style, isNotNull);
      }
    });

    test('[UX-02] OutlinedButtonTheme and SegmentedButtonTheme dynamically dim borders & backgrounds when disabled', () {
      for (final theme in [
        PoolDeckTheme.light(compactPro: false),
        PoolDeckTheme.light(compactPro: true),
        PoolDeckTheme.dark(compactPro: false),
        PoolDeckTheme.dark(compactPro: true),
      ]) {
        final outlinedSide = theme.outlinedButtonTheme.style!.side!;
        final enabledOutlined = outlinedSide.resolve(<WidgetState>{});
        final disabledOutlined =
            outlinedSide.resolve(<WidgetState>{WidgetState.disabled});
        expect(enabledOutlined, isNotNull);
        expect(disabledOutlined, isNotNull);
        expect(disabledOutlined!.color, isNot(equals(enabledOutlined!.color)));
        expect(disabledOutlined.color.a, lessThanOrEqualTo(0.15));

        final segStyle = theme.segmentedButtonTheme.style!;
        final segSide = segStyle.side!;
        final enabledSegSide = segSide.resolve(<WidgetState>{});
        final disabledSegSide =
            segSide.resolve(<WidgetState>{WidgetState.disabled});
        expect(disabledSegSide!.color, isNot(equals(enabledSegSide!.color)));
        expect(disabledSegSide.color.a, lessThanOrEqualTo(0.15));

        final segBg = segStyle.backgroundColor!;
        final enabledSelectedBg = segBg.resolve(<WidgetState>{WidgetState.selected});
        final disabledSelectedBg = segBg.resolve(
          <WidgetState>{WidgetState.selected, WidgetState.disabled},
        );
        final enabledUnselectedBg = segBg.resolve(<WidgetState>{});
        final disabledUnselectedBg =
            segBg.resolve(<WidgetState>{WidgetState.disabled});
        expect(disabledSelectedBg, isNot(equals(enabledSelectedBg)));
        expect(disabledUnselectedBg, isNot(equals(enabledUnselectedBg)));
      }
    });

    test('[UX-05] AppBarTheme sets transparent systemNavigationBar and matching icon brightness in Light & Dark', () {
      final lightOverlay = PoolDeckTheme.light().appBarTheme.systemOverlayStyle;
      expect(lightOverlay, isNotNull);
      expect(lightOverlay!.statusBarIconBrightness, Brightness.dark);
      expect(lightOverlay.systemNavigationBarIconBrightness, Brightness.dark);
      expect(lightOverlay.systemNavigationBarColor, Colors.transparent);

      final darkOverlay = PoolDeckTheme.dark().appBarTheme.systemOverlayStyle;
      expect(darkOverlay, isNotNull);
      expect(darkOverlay!.statusBarIconBrightness, Brightness.light);
      expect(darkOverlay.systemNavigationBarIconBrightness, Brightness.light);
      expect(darkOverlay.systemNavigationBarColor, Colors.transparent);
    });

    test('[UX-01] PoolDeckSemanticColors.softContainerFor resolves >= 4.5:1 containers for all semantic tokens', () {
      for (final (label, c) in [
        ('Light', PoolDeckSemanticColors.light),
        ('Dark', PoolDeckSemanticColors.dark),
      ]) {
        for (final fg in [
          c.healthy,
          c.attention,
          c.critical,
          c.protected,
          c.neutralBadge,
          c.guardrail,
          c.sandbox,
          c.proBadge,
        ]) {
          final bg = c.softContainerFor(fg);
          final ratio = _contrastRatio(fg, bg);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: '$label softContainerFor($fg) failed WCAG AA: ${ratio.toStringAsFixed(2)}:1',
          );
        }
      }
    });
  });
}
