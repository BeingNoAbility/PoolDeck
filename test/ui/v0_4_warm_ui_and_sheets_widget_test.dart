import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/router/app_router.dart';

class _NoopDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream.empty();
}

class _LoopbackHttpOverrides extends HttpOverrides {}

Future<void> _connectDemoAndWait(
  WidgetTester tester, {
  required Key demoBtnKey,
}) async {
  final demoBtn = find.byKey(demoBtnKey);
  expect(demoBtn, findsOneWidget);
  await tester.tap(demoBtn);
  for (var i = 0; i < 80; i++) {
    await tester.pump();
    if (find.byKey(const Key('pool_summary_tile_tank')).evaluate().isNotEmpty) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  await tester.pumpAndSettle();
}

Future<void> _teardownPoolDeckApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  testWidgets(
      'v0.4 Desktop Warm UI renders Pool Ring + Drive Bays, collapses sidebar, supports Ctrl+2 shortcut, and opens Right Side Sheet -> centered DryRun modal',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: UiFormFactor.desktop,
        vaultServiceOverride: InMemorySecureVaultService(),
        discoveryServiceOverride: _NoopDiscoveryService(),
        initialLocale: const Locale('en'),
        initialThemeMode: ThemeMode.light,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Warm Onboarding Brand Hero with 3 trust pills
    expect(find.text('Official API'), findsOneWidget);
    expect(find.text('Local Direct'), findsOneWidget);
    expect(find.text('Read-Only Mode'), findsOneWidget);

    await _connectDemoAndWait(
      tester,
      demoBtnKey: const Key('welcome_branch_try_demo'),
    );

    // 2. Compact Pool Summary Tiles on Overview + Full Bays on Storage
    expect(find.byType(PoolCapacityRing), findsWidgets);
    expect(find.byKey(const Key('pool_summary_tile_tank')), findsOneWidget);
    expect(find.byKey(const Key('pool_summary_tile_pro-vault')), findsOneWidget);

    // 3. Collapsible Soft Sidebar (204px <-> 76px icon rail)
    final sidebarFinder = find.byKey(const Key('desktop_sidebar'));
    expect(tester.getSize(sidebarFinder).width, closeTo(204, 1));

    await tester.tap(find.byKey(const Key('desktop_sidebar_toggle_btn')));
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebarFinder).width, closeTo(76, 1));

    await tester.tap(find.byKey(const Key('desktop_sidebar_toggle_btn')));
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebarFinder).width, closeTo(204, 1));

    // 4. Desktop Keyboard Shortcut Ctrl+2 switches to Storage branch (full Bays & Tray)
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pool_capacity_bays_card_tank')), findsOneWidget);
    expect(find.byKey(const Key('drive_bay_slot_sdb')), findsOneWidget);
    expect(find.byKey(const Key('unused_drive_bays_tray')), findsOneWidget);
    expect(
      find.byKey(const Key('desktop_storage_create_pool_btn')),
      findsOneWidget,
    );

    // 5. Right-Hand Side Sheet wizard -> centered DryRunPreviewDialog confirmation
    await tester.tap(find.byKey(const Key('desktop_storage_create_pool_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pooldeck_desktop_side_sheet')), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.enterText(
      find.byKey(const Key('pool_wizard_name_field')),
      'warm-media',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pool_wizard_submit_btn')));
    await tester.pumpAndSettle();

    // High-focus Dry-Run Confirmation renders as centered AlertDialog on top of Side Sheet
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    // Dismiss Side Sheet cleanly via close button
    await tester.tap(find.byKey(const Key('sheet_close_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pooldeck_desktop_side_sheet')), findsNothing);

    await _teardownPoolDeckApp(tester);
  });

  testWidgets(
      'v0.4 Mobile 390x844 Warm Dark UI renders Pool Ring + Horizontal Bays and opens Bottom Sheet wizard without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: UiFormFactor.mobile,
        vaultServiceOverride: InMemorySecureVaultService(),
        discoveryServiceOverride: _NoopDiscoveryService(),
        initialLocale: const Locale('zh'),
        initialThemeMode: ThemeMode.dark,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('官方接口'), findsOneWidget);
    await _connectDemoAndWait(
      tester,
      demoBtnKey: const Key('welcome_branch_try_demo'),
    );

    expect(find.byType(PoolCapacityRing), findsWidgets);
    expect(find.byKey(const Key('pool_summary_tile_tank')), findsOneWidget);

    // Switch to Mobile Storage tab for full Drive Bays & Create Pool Bottom Sheet
    await tester.tap(find.text('存储'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pool_capacity_bays_card_tank')), findsOneWidget);
    final storageListScrollable = find.descendant(
      of: find.byType(ListView).first,
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('unused_drive_bays_tray')),
      250,
      scrollable: storageListScrollable,
    );
    expect(find.byKey(const Key('unused_drive_bays_tray')), findsOneWidget);

    // Open Pool Creation Wizard -> renders as Mobile rounded ModalBottomSheet
    final createPoolBtn = find.byKey(const Key('mobile_storage_create_pool_btn'));
    await tester.scrollUntilVisible(
      createPoolBtn,
      -300,
      scrollable: storageListScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(createPoolBtn);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pooldeck_mobile_bottom_sheet')), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.byKey(const Key('sheet_close_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pooldeck_mobile_bottom_sheet')), findsNothing);

    await _teardownPoolDeckApp(tester);
  });
}
