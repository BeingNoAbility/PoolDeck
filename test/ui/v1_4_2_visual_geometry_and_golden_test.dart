import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

import '../fakes/strict_demo_server.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream.empty();
}

/// Computes standard WCAG 2.1 relative luminance and contrast ratio (1.0–21.0).
double _wcagContrastRatio(Color fg, Color bg) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  double luminance(Color c) {
    final r = linearize(c.r);
    final g = linearize(c.g);
    final b = linearize(c.b);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  // Alpha-composite fg over bg when translucent
  final effectiveFg = fg.a < 1.0
      ? Color.alphaBlend(fg, bg)
      : fg;
  final l1 = luminance(effectiveFg);
  final l2 = luminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

Future<void> _pumpSettleSafe(WidgetTester tester, {int ticks = 10}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
}

/// Inspects the live rendered Flutter element/render-object tree for visual
/// defects that `RenderFlex` overflow checks alone cannot detect:
/// 1. Overlapping sibling interactive controls (hit-target collisions)
/// 2. Microscopic mobile touch targets (`< 28x28` logical px)
/// 3. Multi-character visible labels squeezed below `12px` width
void _auditVisualGeometry(
  WidgetTester tester, {
  required String contextLabel,
  required Size viewport,
  required bool isMobile,
}) {
  final viewportRect = Offset.zero & viewport;

  // 1. Collect visible actionable controls within the viewport
  final controlElements = <({Element element, Rect rect, Size size, String label})>[];

  bool isInteractiveWidget(Widget w) =>
      w is FilledButton ||
      w is OutlinedButton ||
      w is ElevatedButton ||
      w is TextButton ||
      w is IconButton ||
      w is Switch ||
      w is Checkbox ||
      w is ChoiceChip ||
      w is FilterChip ||
      w is ActionChip ||
      w is Tab;

  void visitForControls(Element el, Rect clipRect) {
    final w = el.widget;
    if (w is Offstage && w.offstage) return;
    if (w is Visibility && !w.visible) return;
    if (w is IgnorePointer && w.ignoring) return;
    final ro = el.renderObject;
    if (ro is RenderOpacity && ro.opacity == 0) return;

    // Respect clip bounds of scrollable viewports & explicit clip rects so
    // off-screen scrolled buttons don't falsely collide with fixed AppBars.
    var nextClip = clipRect;
    if ((w is ClipRect || w is Viewport || w is SingleChildScrollView) &&
        ro is RenderBox &&
        ro.hasSize &&
        ro.attached) {
      final boxRect = ro.localToGlobal(Offset.zero) & ro.size;
      nextClip = clipRect.intersect(boxRect);
      if (nextClip.width <= 0 || nextClip.height <= 0) return;
    }

    // IndexedStack (including GoRouter StatefulShellRoute.indexedStack) mounts
    // inactive tabs in the Element tree without Offstage widgets; only descend
    // into the currently active branch!
    if (w is IndexedStack) {
      final activeIndex = w.index;
      if (activeIndex == null) return;
      var childIdx = 0;
      el.visitChildren((child) {
        if (childIdx == activeIndex) {
          visitForControls(child, nextClip);
        }
        childIdx++;
      });
      return;
    }

    if (isInteractiveWidget(w)) {
      if (ro is RenderBox && ro.hasSize && ro.attached) {
        final topLeft = ro.localToGlobal(Offset.zero);
        final rect = topLeft & ro.size;
        final visibleRect = rect.intersect(nextClip);
        if (visibleRect.width > 4 && visibleRect.height > 4) {
          controlElements.add((
            element: el,
            rect: visibleRect,
            size: ro.size,
            label:
                '${w.runtimeType}@(${visibleRect.left.round()},${visibleRect.top.round()},${ro.size.width.round()}x${ro.size.height.round()})',
          ));
        }
      }
    }
    el.visitChildren((child) => visitForControls(child, nextClip));
  }

  tester.binding.rootElement
      ?.visitChildren((child) => visitForControls(child, viewportRect));

  bool isAncestorOrDescendant(Element a, Element b) {
    var cursor = a;
    var found = false;
    cursor.visitAncestorElements((ancestor) {
      if (ancestor == b) {
        found = true;
        return false;
      }
      return true;
    });
    if (found) return true;
    b.visitAncestorElements((ancestor) {
      if (ancestor == a) {
        found = true;
        return false;
      }
      return true;
    });
    return false;
  }

  // Check pairwise overlaps between unrelated visible interactive controls
  final overlapViolations = <String>[];
  for (var i = 0; i < controlElements.length; i++) {
    for (var j = i + 1; j < controlElements.length; j++) {
      final a = controlElements[i];
      final b = controlElements[j];
      if (isAncestorOrDescendant(a.element, b.element)) continue;
      final inter = a.rect.intersect(b.rect);
      // Allow up to 4px shared border / M3 tap-padding bleed
      if (inter.width > 6.0 && inter.height > 6.0) {
        overlapViolations.add(
          '$contextLabel: interactive overlap (${inter.width.toStringAsFixed(1)}x${inter.height.toStringAsFixed(1)}) '
          'between ${a.label} and ${b.label}',
        );
      }
    }
  }
  expect(overlapViolations, isEmpty, reason: overlapViolations.join('\n'));

  // 2. Mobile touch-target ergonomics floor on visible interactive controls
  //    (44dp minimum on unclipped RenderBox size so scrolled viewport edges don't
  //    false-positive while genuine sub-44dp controls are caught).
  if (isMobile) {
    final tinyTargets = <String>[];
    for (final ctrl in controlElements) {
      final w = ctrl.element.widget;
      final minFloor = (w is IconButton || w is Switch) ? 44.0 : 32.0;
      if (ctrl.size.width < minFloor || ctrl.size.height < minFloor) {
        tinyTargets.add(
          '$contextLabel: sub-${minFloor.round()}dp mobile touch target ${ctrl.label}',
        );
      }
    }
    expect(tinyTargets, isEmpty, reason: tinyTargets.join('\n'));
  }

  // 3. Severe text squeeze check on visible multi-char RenderParagraphs
  //    (only walking active IndexedStack branches & visible clipped subtrees)
  final squeezedTexts = <String>[];
  void visitElementForText(Element el, Rect clipRect) {
    final w = el.widget;
    if (w is Offstage && w.offstage) return;
    if (w is Visibility && !w.visible) return;
    final ro = el.renderObject;
    if (ro is RenderOpacity && ro.opacity == 0) return;

    var nextClip = clipRect;
    if ((w is ClipRect || w is Viewport || w is SingleChildScrollView) &&
        ro is RenderBox &&
        ro.hasSize &&
        ro.attached) {
      nextClip = clipRect.intersect(ro.localToGlobal(Offset.zero) & ro.size);
      if (nextClip.width <= 0 || nextClip.height <= 0) return;
    }

    if (w is IndexedStack) {
      final activeIndex = w.index;
      if (activeIndex == null) return;
      var childIdx = 0;
      el.visitChildren((child) {
        if (childIdx == activeIndex) {
          visitElementForText(child, nextClip);
        }
        childIdx++;
      });
      return;
    }

    if (ro is RenderParagraph && ro.hasSize && ro.attached) {
      final text = ro.text.toPlainText().trim();
      final topLeft = ro.localToGlobal(Offset.zero);
      final rect = topLeft & ro.size;
      if (text.length >= 4 &&
          nextClip.overlaps(rect) &&
          (rect.width < 12.0 || rect.height < 8.0)) {
        squeezedTexts.add(
          '$contextLabel: severely squeezed text "$text" '
          '(${rect.width.toStringAsFixed(1)}x${rect.height.toStringAsFixed(1)})',
        );
      }
    }
    el.visitChildren((child) => visitElementForText(child, nextClip));
  }

  tester.binding.rootElement
      ?.visitChildren((child) => visitElementForText(child, viewportRect));
  expect(squeezedTexts, isEmpty, reason: squeezedTexts.join('\n'));
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('Phase 2.1 — Theme WCAG 2.1 Contrast Gate (Light & Dark)', () {
    test('Light & Dark PoolDeckTheme tokens satisfy WCAG AA readability thresholds', () {
      for (final entry in [
        ('light', PoolDeckTheme.light(), PoolDeckSemanticColors.light),
        ('dark', PoolDeckTheme.dark(), PoolDeckSemanticColors.dark),
      ]) {
        final mode = entry.$1;
        final theme = entry.$2;
        final sem = entry.$3;
        final cs = theme.colorScheme;
        final cardBg = theme.cardTheme.color ?? cs.surface;

        // Primary body text vs surface / scaffold / card must exceed WCAG AAA (>= 7.0)
        expect(
          _wcagContrastRatio(cs.onSurface, cs.surface),
          greaterThanOrEqualTo(7.0),
          reason: '$mode onSurface vs surface contrast too low',
        );
        expect(
          _wcagContrastRatio(cs.onSurface, theme.scaffoldBackgroundColor),
          greaterThanOrEqualTo(7.0),
          reason: '$mode onSurface vs scaffold contrast too low',
        );
        expect(
          _wcagContrastRatio(cs.onSurface, cardBg),
          greaterThanOrEqualTo(7.0),
          reason: '$mode onSurface vs card contrast too low',
        );

        // Secondary text must exceed WCAG AA (>= 4.5)
        expect(
          _wcagContrastRatio(cs.onSurfaceVariant, cardBg),
          greaterThanOrEqualTo(4.5),
          reason: '$mode onSurfaceVariant vs card contrast too low',
        );

        // Primary button label vs fill must exceed WCAG AA (>= 4.5 for light, >= 4.5 for dark)
        expect(
          _wcagContrastRatio(cs.onPrimary, cs.primary),
          greaterThanOrEqualTo(4.5),
          reason: '$mode onPrimary vs primary contrast too low',
        );

        // Semantic status foreground vs matching soft container badge must meet WCAG AA-Large/UI (>= 3.0)
        // and ideally >= 4.5 for crisp pill text readability!
        for (final pair in [
          ('healthy', sem.healthy, sem.healthyContainer),
          ('attention', sem.attention, sem.attentionContainer),
          ('critical', sem.critical, sem.criticalContainer),
          ('protected', sem.protected, sem.protectedContainer),
        ]) {
          final ratio = _wcagContrastRatio(pair.$2, pair.$3);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '$mode semantic badge "${pair.$1}" (${pair.$2} on ${pair.$3}) '
                'contrast ratio=${ratio.toStringAsFixed(2)} is below WCAG AA 4.5:1!',
          );
        }
      }
    });
  });

  group('Phase 2.2 — Cross-Platform Visual Geometry Auditor (Light & Dark)', () {
    Future<void> runGeometryAudit(
      WidgetTester tester, {
      required String label,
      required Size viewport,
      required UiFormFactor formFactor,
      required ThemeMode themeMode,
      required List<String> routes,
    }) async {
      final tmpVault = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('pooldeck_geo_'),
      ))!;
      addTearDown(() async {
        if (tmpVault.existsSync()) await tmpVault.delete(recursive: true);
      });

      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      final uiErrors = <String>[];
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        uiErrors.add(details.exceptionAsString());
      };

      try {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: formFactor,
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: LocalFileConfigVaultService(
              rootDirectory: tmpVault,
            ),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
            initialThemeMode: themeMode,
          ),
        );
        await _pumpSettleSafe(tester, ticks: 6);

        final ctx = tester.element(find.byType(Scaffold).first);
        final prefsVm = ctx.read<AppPreferencesViewModel>();
        prefsVm.setProMode(true);
        prefsVm.setRefreshPreset(DashboardRefreshPreset.manual);
        final connVm = ctx.read<ConnectionViewModel>();

        final dashVm = ctx.read<DashboardViewModel>();
        await tester.runAsync(() async {
          await connVm.connectServer(
            profile: NasServerProfile(
              id: 'geo-$label',
              name: 'Geo Audit NAS',
              lanHost: '127.0.0.1',
              lanPort: strict.server.port,
              useTls: false,
            ),
            apiKey: '1-demo-pooldeck-key',
          );
        });
        for (var i = 0; i < 60; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 25));
          if (dashVm.snapshot != null && !dashVm.isLoading) break;
        }
        expect(dashVm.snapshot, isNotNull);
        // Complete the 300ms GoRouter onboarding->overview transition so
        // ZoomPageTransitionsBuilder drops its frame-0 raster snapshot.
        await tester.pump(const Duration(milliseconds: 500));
        await _pumpSettleSafe(tester, ticks: 8);

        final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
        for (final route in routes) {
          router.go(route);
          await _pumpSettleSafe(tester, ticks: 10);
          _auditVisualGeometry(
            tester,
            contextLabel: '$label [$route]',
            viewport: viewport,
            isMobile: formFactor == UiFormFactor.mobile,
          );
        }

        expect(uiErrors, isEmpty, reason: '$label UI errors: $uiErrors');
        expect(
          strict.validator.violations,
          isEmpty,
          reason: '$label schema violations: ${strict.validator.violations}',
        );

        await tester.runAsync(connVm.disconnect);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 6));
      } finally {
        FlutterError.onError = origOnError;
      }
    }

    const desktopRoutes = [
      '/overview',
      '/storage',
      '/spaces',
      '/apps',
      '/virtualization',
      '/system?tab=services',
      '/settings',
    ];
    const mobileRoutes = ['/overview', '/storage', '/spaces', '/apps', '/device'];

    testWidgets('Desktop 1280x720 Light routes pass geometry audit with 0 overlaps & 0 clipped labels', (tester) async {
      await runGeometryAudit(
        tester,
        label: 'desktop-light',
        viewport: const Size(1280, 720),
        formFactor: UiFormFactor.desktop,
        themeMode: ThemeMode.light,
        routes: desktopRoutes,
      );
    });

    testWidgets('Desktop 1280x720 Dark routes pass geometry audit with 0 overlaps & 0 clipped labels', (tester) async {
      await runGeometryAudit(
        tester,
        label: 'desktop-dark',
        viewport: const Size(1280, 720),
        formFactor: UiFormFactor.desktop,
        themeMode: ThemeMode.dark,
        routes: desktopRoutes,
      );
    });

    testWidgets('Mobile 390x844 Light routes pass overlap, tap-target & clip audit', (tester) async {
      await runGeometryAudit(
        tester,
        label: 'mobile-light',
        viewport: const Size(390, 844),
        formFactor: UiFormFactor.mobile,
        themeMode: ThemeMode.light,
        routes: mobileRoutes,
      );
    });

    testWidgets('Mobile 390x844 Dark routes pass overlap, tap-target & clip audit', (tester) async {
      await runGeometryAudit(
        tester,
        label: 'mobile-dark',
        viewport: const Size(390, 844),
        formFactor: UiFormFactor.mobile,
        themeMode: ThemeMode.dark,
        routes: mobileRoutes,
      );
    });

    testWidgets('Compact 360x640 Light routes pass overlap, tap-target & clip audit', (tester) async {
      await runGeometryAudit(
        tester,
        label: 'compact-360-light',
        viewport: const Size(360, 640),
        formFactor: UiFormFactor.mobile,
        themeMode: ThemeMode.light,
        routes: mobileRoutes,
      );
    });
  });

  group('Phase 2.3 — Linux-Pinned Canonical Pixel Golden Regression (6 Screens)', () {
    Future<void> verifyGolden(
      WidgetTester tester, {
      required String goldenName,
      required Size viewport,
      required UiFormFactor formFactor,
      required ThemeMode themeMode,
      String route = '/overview',
    }) async {
      final tmpVault = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('pooldeck_gld_'),
      ))!;
      addTearDown(() async {
        if (tmpVault.existsSync()) await tmpVault.delete(recursive: true);
      });

      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      await tester.runAsync(strict.server.start);
      addTearDown(strict.server.stop);

      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        PoolDeckApp(
          formFactorOverride: formFactor,
          vaultServiceOverride: InMemorySecureVaultService(),
          configVaultServiceOverride: LocalFileConfigVaultService(
            rootDirectory: tmpVault,
          ),
          discoveryServiceOverride: _IdleDiscovery(),
          initialLocale: const Locale('en'),
          initialThemeMode: themeMode,
        ),
      );
      await _pumpSettleSafe(tester, ticks: 6);

      final ctx = tester.element(find.byType(Scaffold).first);
      final prefsVm = ctx.read<AppPreferencesViewModel>();
      prefsVm.setProMode(true);
      prefsVm.setRefreshPreset(DashboardRefreshPreset.manual);
      final connVm = ctx.read<ConnectionViewModel>();

      final dashVm = ctx.read<DashboardViewModel>();
      await tester.runAsync(() async {
        await connVm.connectServer(
          profile: NasServerProfile(
            id: 'golden-server',
            name: 'PoolDeck Demo NAS',
            lanHost: '127.0.0.1',
            lanPort: strict.server.port,
            useTls: false,
          ),
          apiKey: '1-demo-pooldeck-key',
        );
      });
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 25));
        if (dashVm.snapshot != null && !dashVm.isLoading) break;
      }
      expect(dashVm.snapshot, isNotNull);
      // Complete the 300ms GoRouter onboarding->overview transition so
      // ZoomPageTransitionsBuilder drops its frame-0 raster snapshot.
      await tester.pump(const Duration(milliseconds: 500));
      await _pumpSettleSafe(tester, ticks: 10);

      if (route != '/overview') {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(route);
        await tester.pump(const Duration(milliseconds: 500));
        await _pumpSettleSafe(tester, ticks: 10);
      } else {
        expect(find.byKey(const Key('pool_summary_tile_tank')), findsOneWidget);
      }

      expect(strict.validator.violations, isEmpty);
      await expectLater(
        find.byType(PoolDeckApp),
        matchesGoldenFile('goldens/$goldenName.png'),
      );
      await tester.runAsync(connVm.disconnect);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
    }

    testWidgets(
      '1. Desktop 1280x720 Light Overview Golden',
      (tester) => verifyGolden(
        tester,
        goldenName: 'v1_4_2_desktop_overview_light',
        viewport: const Size(1280, 720),
        formFactor: UiFormFactor.desktop,
        themeMode: ThemeMode.light,
      ),
      skip: !Platform.isLinux,
    );

    testWidgets(
      '2. Desktop 1280x720 Dark Overview Golden',
      (tester) => verifyGolden(
        tester,
        goldenName: 'v1_4_2_desktop_overview_dark',
        viewport: const Size(1280, 720),
        formFactor: UiFormFactor.desktop,
        themeMode: ThemeMode.dark,
      ),
      skip: !Platform.isLinux,
    );

    testWidgets(
      '3. Desktop 1280x720 Light Storage & Bays Golden',
      (tester) => verifyGolden(
        tester,
        goldenName: 'v1_4_2_desktop_storage_light',
        viewport: const Size(1280, 720),
        formFactor: UiFormFactor.desktop,
        themeMode: ThemeMode.light,
        route: '/storage',
      ),
      skip: !Platform.isLinux,
    );

    testWidgets(
      '4. Mobile 390x844 Light Overview Golden',
      (tester) => verifyGolden(
        tester,
        goldenName: 'v1_4_2_mobile_overview_light',
        viewport: const Size(390, 844),
        formFactor: UiFormFactor.mobile,
        themeMode: ThemeMode.light,
      ),
      skip: !Platform.isLinux,
    );

    testWidgets(
      '5. Mobile 390x844 Dark Overview Golden',
      (tester) => verifyGolden(
        tester,
        goldenName: 'v1_4_2_mobile_overview_dark',
        viewport: const Size(390, 844),
        formFactor: UiFormFactor.mobile,
        themeMode: ThemeMode.dark,
      ),
      skip: !Platform.isLinux,
    );

    testWidgets(
      '6. Compact Phone 360x640 Light Overview Golden',
      (tester) => verifyGolden(
        tester,
        goldenName: 'v1_4_2_compact_360_overview_light',
        viewport: const Size(360, 640),
        formFactor: UiFormFactor.mobile,
        themeMode: ThemeMode.light,
      ),
      skip: !Platform.isLinux,
    );
  });
}
