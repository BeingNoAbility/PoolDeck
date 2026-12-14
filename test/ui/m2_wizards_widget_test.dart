import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/ui/router/app_router.dart';

class _NoopDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream.empty();
}

class _LoopbackHttpOverrides extends HttpOverrides {}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  Future<void> pumpAcrossLoopback(
    WidgetTester tester,
    bool Function() predicate,
  ) async {
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (predicate()) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pumpAndSettle();
  }

  testWidgets(
      'M2 Desktop Wizards create pool with mixed-drive warning and 4-in-1 shared space with Family Card',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: UiFormFactor.desktop,
        vaultServiceOverride: InMemorySecureVaultService(),
        discoveryServiceOverride: _NoopDiscoveryService(),
        initialLocale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Connect to stateful Demo NAS via First-Launch Welcome Card
    await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
    await pumpAcrossLoopback(
      tester,
      () => find.byKey(const Key('desktop_nav_item_1')).evaluate().isNotEmpty &&
          find.text('tank').evaluate().isNotEmpty,
    );
    // Navigate to Storage page where Create Pool lives
    await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
    await pumpAcrossLoopback(
      tester,
      () => find.byKey(const Key('desktop_storage_create_pool_btn')).evaluate().isNotEmpty,
    );

    // 2. Open Pool Creation Wizard -> should pre-select 3 mixed drives (8TB+8TB+4TB) and show bottleneck warning!
    await tester.tap(find.byKey(const Key('desktop_storage_create_pool_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Guided Storage Pool Wizard'), findsOneWidget);

    // v0.5 smart pre-selection picks the 2 matched 8TB drives (zero waste).
    // Manually add the 4TB drive (`sdh`) to verify mixed-drive warning & optimal switch!
    await tester.tap(find.byKey(const Key('pool_disk_chip_sdh')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mixed drive sizes detected'), findsOneWidget);
    expect(
      find.byKey(const Key('pool_wizard_apply_optimal_btn')),
      findsOneWidget,
    );

    // Single unified destructive wipe ack inside final Dry-Run preview dialog.
    await tester.tap(find.byKey(const Key('pool_wizard_submit_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Create Storage Pool "family-pool"'), findsOneWidget);

    await tester.tap(find.byKey(const Key('dry_run_destructive_ack_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('OK').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('OK'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('Guided Storage Pool Wizard').evaluate().isEmpty &&
          find.text('family-pool').evaluate().isNotEmpty,
    );
    expect(find.text('family-pool'), findsWidgets);

    // 3. Navigate to Spaces -> Verify live Family Permission Matrix on FamilyPhotos
    await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
    await tester.pumpAndSettle();
    expect(find.text('Alice (Mom)'), findsOneWidget);
    expect(find.text('Bob (Dad)'), findsOneWidget);
    expect(find.byKey(const Key('desktop_save_acl_btn')), findsOneWidget);

    // 4. Create new 4-in-1 Shared Space "HomeMovies"
    await tester.tap(find.byKey(const Key('desktop_create_space_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('space_wizard_name_field')),
      'HomeMovies',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('space_wizard_submit_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('5 TrueNAS actions'), findsOneWidget);

    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.text('OK').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('OK'));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Share With Family: HomeMovies').evaluate().isNotEmpty,
    );

    // Family Connection Card opens automatically after creation!
    expect(find.textContaining('Share With Family: HomeMovies'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.text('HomeMovies'), findsOneWidget);

    // Clean teardown
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });
}
