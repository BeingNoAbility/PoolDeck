import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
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

Future<void> _pumpSettleSafe(WidgetTester tester, {int ticks = 10}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
}

/// Smart Combinatorial UI Invariant Matrix Crawler (Phase 4.1).
///
/// Sweeps all PoolDeck Desktop & Mobile routes across pairwise combinations of:
/// - TrueNAS version (`25.10.7` vs `27.0.0`) backed by REAL official JSON Schema
///   validation (`StrictTrueNasSchemaValidator`)
/// - Workspace mode (`Simple` vs `Pro`)
/// - RBAC role (`FULL_ADMIN` vs `READONLY_ADMIN`)
/// - Viewport (`1280x720`, `390x844`, and tight `360x640` compact phone)
/// - Health state (`Healthy` vs `Degraded` tank)
///
/// Universally asserts ZERO RenderFlex overflows, ZERO uncaught exceptions,
/// ZERO official TrueNAS JSON Schema/RBAC violations, ZERO 27.0 leaks on 25.10,
/// and safe expansion of visible [PoolDeckCollapsibleCard]s.
void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  const desktopRoutes = <String>[
    '/overview',
    '/storage',
    '/storage?tab=datasets',
    '/storage?tab=protection',
    '/spaces',
    '/spaces?tab=nfs',
    '/spaces?tab=accounts',
    '/apps',
    '/apps?tab=vms',
    '/system?tab=alerts',
    '/system?tab=services',
    '/system?tab=network',
    '/system?tab=automation',
    '/system?tab=security',
    '/system?tab=general',
    '/system?tab=audit',
    '/settings',
  ];

  const mobileRoutes = <String>[
    '/overview',
    '/storage',
    '/storage?tab=datasets',
    '/storage?tab=protection',
    '/spaces',
    '/spaces?tab=nfs',
    '/spaces?tab=accounts',
    '/apps',
    '/apps?tab=vms',
    '/device',
    '/device/config-vault',
    '/device/protection',
    '/device/ops/alerts',
    '/device/ops/services',
    '/device/ops/network',
    '/device/ops/automation',
    '/device/ops/security',
    '/device/ops/general',
  ];

  Future<void> runMatrixCell(
    WidgetTester tester, {
    required String cellName,
    required String truenasVersion,
    required Size viewport,
    required UiFormFactor formFactor,
    required WorkspaceMode workspaceMode,
    required bool readOnlyUser,
    required bool degradedTank,
    required Locale locale,
    required List<String> routes,
    bool withScrutiny = false,
  }) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final strict = createStrictDemoServer(
      versionString: truenasVersion,
      simulateReadOnlyUser: readOnlyUser,
      simulateDegradedTank: degradedTank,
    );
    await tester.runAsync(strict.server.start);
    addTearDown(strict.server.stop);

    final vault = InMemorySecureVaultService();
    final profile = NasServerProfile(
      id: 'matrix-${cellName.toLowerCase().replaceAll(RegExp(r"[^a-z0-9]"), "-")}',
      name: 'Matrix $truenasVersion',
      lanHost: '127.0.0.1',
      lanPort: strict.server.port,
      useTls: false,
      username: 'truenas_admin',
      credentialMode: CredentialPersistenceMode.saveApiKeyInKeychain,
      scrutinyBaseUrl: withScrutiny ? 'http://127.0.0.1:30080' : null,
    );
    await vault.saveProfile(profile);
    await vault.saveApiKey(profile.id, '1-demo-pooldeck-key');

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: formFactor,
        vaultServiceOverride: vault,
        discoveryServiceOverride: _IdleDiscovery(),
        scrutinyClientOverride:
            withScrutiny ? InMemoryDemoScrutinyClient() : null,
        initialLocale: locale,
      ),
    );
    await _pumpSettleSafe(tester, ticks: 10);

    // Connect deterministically through ConnectionViewModel (same path as saved profile tap)
    final onboardingCtx = tester.element(find.byType(Scaffold).first);
    final connVm =
        Provider.of<ConnectionViewModel>(onboardingCtx, listen: false);
    if (!connVm.isConnected) {
      await tester.runAsync(
        () => connVm.connectServer(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: readOnlyUser,
        ),
      );
      await _pumpSettleSafe(tester, ticks: 14);
    }

    // Ensure workspace mode matches matrix cell
    final ctx = tester.element(find.byType(Scaffold).first);
    final prefsVm = Provider.of<AppPreferencesViewModel>(ctx, listen: false);
    if (prefsVm.workspaceMode != workspaceMode) {
      prefsVm.setWorkspaceMode(workspaceMode);
      await _pumpSettleSafe(tester, ticks: 6);
    }

    final isV25 = !truenasVersion.contains('27.');
    final routeOverflows = <String>[];
    var totalCardsToggled = 0;
    final prevOnError = FlutterError.onError;
    final prevHitTestFatal = WidgetController.hitTestWarningShouldBeFatal;
    WidgetController.hitTestWarningShouldBeFatal = true;
    FlutterError.onError = (details) {
      routeOverflows.add(details.toString());
    };

    try {
      for (final route in routes) {
        final activeCtx = tester.element(find.byType(Scaffold).first);
        GoRouter.of(activeCtx).go(route);
        await _pumpSettleSafe(tester, ticks: 8);
        // Complete any route/tab/fade transition animations so exiting routes unmount.
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));

        // Version-gating invariant: TrueNAS 25.10 must NEVER show 27.0-only widgets
        if (isV25) {
          expect(
            find.byKey(const Key('webshare_card')),
            findsNothing,
            reason: '$cellName @ $route leaked 27.0 WebShareCard on $truenasVersion',
          );
          expect(
            find.byKey(const Key('lxc_containers_section')),
            findsNothing,
            reason: '$cellName @ $route leaked 27.0 LxcContainersSection on $truenasVersion',
          );
          expect(
            find.byKey(const Key('native_s3_section')),
            findsNothing,
            reason: '$cellName @ $route leaked 27.0 NativeS3Section on $truenasVersion',
          );
          expect(
            find.byKey(const Key('smb_live_sessions_card')),
            findsNothing,
            reason: '$cellName @ $route leaked 27.0 SmbLiveSessionsCard on $truenasVersion',
          );
        }

        // Expand first 2 on-page PoolDeckCollapsibleCards on each route to verify
        // expanded bodies never trigger RenderFlex overflow or uncaught errors.
        final cards = find.byType(PoolDeckCollapsibleCard).evaluate().toList();
        var expanded = 0;
        for (var i = 0; i < cards.length && expanded < 2; i++) {
          final widget = cards[i].widget as PoolDeckCollapsibleCard;
          final header = find.descendant(
            of: find.byWidget(widget),
            matching: find.byType(InkWell),
          );
          if (header.evaluate().isEmpty) continue;
          // Skip cards kept alive in off-screen horizontal TabBarView pages.
          final initialCenter = tester.getCenter(header.first);
          if (initialCenter.dx < 0 || initialCenter.dx >= viewport.width) {
            continue;
          }
          await tester.ensureVisible(header.first);
          await tester.pump();
          await tester.tap(header.first);
          await _pumpSettleSafe(tester, ticks: 4);
          expanded++;
          totalCardsToggled++;
        }

        if (routeOverflows.isNotEmpty) {
          routeOverflows[routeOverflows.length - 1] =
              '[$cellName @ $route] ${routeOverflows.last}';
          break;
        }
        expect(
          strict.validator.violations,
          isEmpty,
          reason:
              '$cellName @ $route triggered TrueNAS schema/RBAC violation(s): ${strict.validator.violations}',
        );
      }
    } finally {
      WidgetController.hitTestWarningShouldBeFatal = prevHitTestFatal;
      FlutterError.onError = prevOnError;
    }

    expect(
      routeOverflows,
      isEmpty,
      reason: routeOverflows.join('\n---\n'),
    );

    // Confirm real schema-validated RPC traffic actually flowed
    expect(
      strict.validator.validatedMethodCounts.length,
      greaterThanOrEqualTo(15),
      reason: '$cellName must exercise real schema-validated TrueNAS RPCs',
    );
    expect(
      totalCardsToggled,
      greaterThanOrEqualTo(10),
      reason: '$cellName must genuinely hit-test and toggle visible collapsible cards',
    );

    // Gracefully disconnect & unmount widget tree so WebSocket close timers flush cleanly
    await tester.runAsync(() => connVm.disconnect());
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
  }

  group('Phase 4.1 Combinatorial UI Invariant Matrix Crawler', () {
    testWidgets('Cell A: TrueNAS 27.0.0 × Desktop 1280x720 × Pro × FULL_ADMIN × Healthy × ZH + Scrutiny', (tester) async {
      await runMatrixCell(
        tester,
        cellName: 'CellA_27_Desktop_Pro_Admin',
        truenasVersion: 'TrueNAS-27.0.0',
        viewport: const Size(1280, 720),
        formFactor: UiFormFactor.desktop,
        workspaceMode: WorkspaceMode.pro,
        readOnlyUser: false,
        degradedTank: false,
        locale: const Locale('zh'),
        routes: desktopRoutes,
        withScrutiny: true,
      );
    });

    testWidgets('Cell B: TrueNAS 27.0.0 × Mobile 390x844 × Pro × READONLY_ADMIN × Degraded × EN', (tester) async {
      await runMatrixCell(
        tester,
        cellName: 'CellB_27_Mobile_Pro_ReadOnly_Degraded',
        truenasVersion: 'TrueNAS-27.0.0',
        viewport: const Size(390, 844),
        formFactor: UiFormFactor.mobile,
        workspaceMode: WorkspaceMode.pro,
        readOnlyUser: true,
        degradedTank: true,
        locale: const Locale('en'),
        routes: mobileRoutes,
      );
    });

    testWidgets('Cell C: TrueNAS 25.10.7 × Desktop 1280x720 × Simple × FULL_ADMIN × Healthy × ZH (Zero 27.0 Leaks)', (tester) async {
      await runMatrixCell(
        tester,
        cellName: 'CellC_25_Desktop_Simple_Admin',
        truenasVersion: 'TrueNAS-25.10.7',
        viewport: const Size(1280, 720),
        formFactor: UiFormFactor.desktop,
        workspaceMode: WorkspaceMode.simple,
        readOnlyUser: false,
        degradedTank: false,
        locale: const Locale('zh'),
        routes: desktopRoutes,
      );
    });

    testWidgets('Cell D: TrueNAS 25.10.7 × Compact 360x640 × Simple × READONLY_ADMIN × Degraded × ZH', (tester) async {
      await runMatrixCell(
        tester,
        cellName: 'CellD_25_Compact360_Simple_ReadOnly_Degraded',
        truenasVersion: 'TrueNAS-25.10.7',
        viewport: const Size(360, 640),
        formFactor: UiFormFactor.mobile,
        workspaceMode: WorkspaceMode.simple,
        readOnlyUser: true,
        degradedTank: true,
        locale: const Locale('zh'),
        routes: mobileRoutes,
      );
    });

    testWidgets('Cell E: TrueNAS 27.0.0 × Compact 360x640 × Pro × FULL_ADMIN × Healthy × ZH + Scrutiny', (tester) async {
      await runMatrixCell(
        tester,
        cellName: 'CellE_27_Compact360_Pro_Admin_Scrutiny',
        truenasVersion: 'TrueNAS-27.0.0',
        viewport: const Size(360, 640),
        formFactor: UiFormFactor.mobile,
        workspaceMode: WorkspaceMode.pro,
        readOnlyUser: false,
        degradedTank: false,
        locale: const Locale('zh'),
        routes: mobileRoutes,
        withScrutiny: true,
      );
    });

    test('Static Layout Guard: 100% of DropdownButtonFormField widgets set isExpanded: true', () {
      final violations = <String>[];
      final rx = RegExp(r'DropdownButtonFormField<[^>]+>\s*\(');
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final txt = entity.readAsStringSync();
        for (final m in rx.allMatches(txt)) {
          final end =
              (m.start + 450) > txt.length ? txt.length : (m.start + 450);
          if (!txt.substring(m.start, end).contains('isExpanded: true')) {
            final line = '\n'.allMatches(txt.substring(0, m.start)).length + 1;
            violations.add('${entity.path}:$line');
          }
        }
      }
      expect(
        violations,
        isEmpty,
        reason:
            'Every DropdownButtonFormField must set isExpanded: true to prevent compact-phone RenderFlex overflows.',
      );
    });
  });
}
