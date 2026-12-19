import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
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
    for (var i = 0; i < 80; i++) {
      await tester.pump();
      if (predicate()) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pumpAndSettle();
  }

  testWidgets(
      'v0.2 Desktop Read-Only Inspection login disables writes, unlocks cleanly, and runs Config Vault backup + audit + note',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: UiFormFactor.desktop,
        vaultServiceOverride: InMemorySecureVaultService(),
        configVaultServiceOverride: InMemoryConfigVaultService(),
        discoveryServiceOverride: _NoopDiscoveryService(),
        initialLocale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Skip the first-launch wizard, toggle Full Admin -> Read-Only, then launch Demo!
    await tester.tap(find.byKey(const Key('welcome_skip_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read-Only'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('desktop_demo_connect_btn')));
    await pumpAcrossLoopback(
      tester,
      () =>
          find.byKey(const Key('readonly_status_pill')).evaluate().isNotEmpty &&
          find.text('tank').evaluate().isNotEmpty,
    );

    // Navigate to Storage to verify write button is disabled under Read-Only!
    await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('readonly_status_pill')), findsOneWidget);
    final createPoolBtn = tester.widget<FilledButton>(
      find.byKey(const Key('desktop_storage_create_pool_btn')),
    );
    expect(createPoolBtn.onPressed, isNull);

    // 3. Unlock to Full Management via Topbar Pill
    await tester.tap(find.byKey(const Key('readonly_status_pill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lock_readonly_btn')), findsOneWidget);
    final unlockedBtn = tester.widget<FilledButton>(
      find.byKey(const Key('desktop_storage_create_pool_btn')),
    );
    expect(unlockedBtn.onPressed, isNotNull);

    // 4. Open Audit & Config Backup under System -> Security & Audit
    await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('system_nav_audit')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('config_download_backup_btn')));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Saved official backup').evaluate().isNotEmpty,
    );
    expect(find.textContaining('Saved official backup'), findsOneWidget);

    await tester.tap(find.byKey(const Key('config_capture_audit_btn')));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Captured declarative audit snapshot').evaluate().isNotEmpty,
    );

    final noteBtn = find.byKey(const Key('config_add_pool_note_btn'));
    await tester.scrollUntilVisible(
      noteBtn,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(noteBtn);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('config_note_input')),
      'Main family RAIDZ1 archive',
    );
    await tester.tap(find.byKey(const Key('config_note_save_btn')));
    await pumpAcrossLoopback(
      tester,
      () => find.text('Main family RAIDZ1 archive').evaluate().isNotEmpty,
    );
    expect(find.text('Main family RAIDZ1 archive'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets(
      'v0.2 Mobile Cloud Services detects existing Jellyfin and pairs Syncthing Encrypted Friend Vault',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: UiFormFactor.mobile,
        vaultServiceOverride: InMemorySecureVaultService(),
        configVaultServiceOverride: InMemoryConfigVaultService(),
        discoveryServiceOverride: _NoopDiscoveryService(),
        initialLocale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
    await pumpAcrossLoopback(
      tester,
      () =>
          find.text('Apps').evaluate().isNotEmpty &&
          find.text('tank').evaluate().isNotEmpty,
    );

    // 1. Navigate to Mobile Apps tab -> switch to Curated Scenarios -> verify existing Jellyfin detected via fingerprint
    await tester.tap(find.text('Apps'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_center_tab_scenarios')));
    await tester.pumpAndSettle();

    final mediaChip = find.text('Media & Downloads');
    await tester.ensureVisible(mediaChip);
    await tester.tap(mediaChip);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detected_badge_jellyfin')), findsOneWidget);

    final peerChip = find.text('Encrypted Friend Backup');
    await tester.ensureVisible(peerChip);
    await tester.tap(peerChip);
    await tester.pumpAndSettle();

    // 2. Open Syncthing Encrypted Friend Pairing dialog
    await tester.tap(find.byKey(const Key('mobile_open_syncthing_pair_btn')));
    await pumpAcrossLoopback(
      tester,
      () => find.byKey(const Key('syncthing_my_device_id')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const Key('syncthing_my_device_id')), findsOneWidget);

    // Fill friend Device ID, nickname & generate encryption passphrase
    final peerInput = find.byKey(const Key('syncthing_peer_id_input'));
    await tester.ensureVisible(peerInput);
    await tester.enterText(
      peerInput,
      'MFZWI3D-BONSGYC-YLTPOEB-2GSZ3LO-OR2W45L-UNFXW4Z-LNEB2WO-4D2OMQA',
    );
    final nameInput = find.byKey(const Key('syncthing_peer_name_input'));
    await tester.ensureVisible(nameInput);
    await tester.enterText(nameInput, 'Alex NAS');

    final genPassBtn = find.byKey(const Key('syncthing_gen_pass_btn'));
    await tester.ensureVisible(genPassBtn);
    // Let the mobile bottom-sheet scrollable finish settling after ensureVisible
    // (v0.5 added the HTTPS TOFU toggle & Shared Folder ID row above this button).
    await tester.pumpAndSettle();
    await tester.tap(genPassBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('syncthing_pair_submit_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pair Encrypted Off-site Backup'), findsOneWidget);

    await tester.tap(find.text('Run Now'));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Encrypted peer vault configured').evaluate().isNotEmpty,
    );
    expect(find.textContaining('Encrypted peer vault configured'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });
}
