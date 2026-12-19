import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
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
      'v0.3 Desktop 2FA Onboarding prompts OTP, shows Ops strip, L2ARC/ZVOL Storage, Dual Spaces View, and Custom App URL',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final twoFaServer = EmbeddedDemoTrueNasServer(
      requireTwoFactor: true,
      validOtpCode: '246810',
    );
    await tester.runAsync(twoFaServer.start);
    addTearDown(() => tester.runAsync(twoFaServer.stop));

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

    // Skip first-launch wizard to reveal the Desktop manual connection form
    await tester.tap(find.byKey(const Key('welcome_skip_btn')));
    await tester.pumpAndSettle();

    // 1. Enter manual server details with TLS disabled (local loopback 2FA demo)
    await tester.enterText(
      find.byKey(const Key('connection_host_field')),
      '127.0.0.1:${twoFaServer.port}',
    );
    // Expand collapsed Remote/HTTPS section on Desktop and disable HTTPS/WSS
    await tester.tap(find.byKey(const Key('connection_advanced_endpoint_toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('desktop_password_field')),
      twoFaServer.validPassword,
    );
    await tester.pumpAndSettle();

    final connectBtn = find.text('Connect to NAS');
    await tester.ensureVisible(connectBtn);
    await tester.tap(connectBtn);

    // 2. TwoFactorOtpDialog appears! Enter 6-digit OTP code.
    await pumpAcrossLoopback(
      tester,
      () => find.byKey(const Key('otp_code_input')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const Key('otp_code_input')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('otp_code_input')), '246810');
    await tester.tap(find.byKey(const Key('otp_submit_btn')));

    // 3. Arrives on lean Bento Overview with System Pulse & Pool summary
    await pumpAcrossLoopback(
      tester,
      () =>
          find.byKey(const Key('system_pulse_card')).evaluate().isNotEmpty &&
          find.text('tank').evaluate().isNotEmpty,
    );
    expect(find.byKey(const Key('system_pulse_card')), findsOneWidget);
    expect(find.byKey(const Key('pool_summary_tile_tank')), findsOneWidget);

    // 4. Storage page shows friendly topology pill (with L2ARC bay badge) + Scrub badge;
    //    switching to Pro Mode reveals ZVOL block volumes & All Datasets tree!
    await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('read cache'), findsWidgets);
    expect(find.text('L2ARC'), findsWidgets);
    expect(find.textContaining('Scrub:'), findsOneWidget);
    // In Simple Mode, Datasets & ZVOLs tab stays tucked away until Pro Mode:
    expect(find.byKey(const Key('storage_zvol_tank/vm-haos-disk')), findsNothing);
    await tester.tap(find.byKey(const Key('workspace_mode_pro')));
    await tester.pumpAndSettle();
    // Datasets & ZVOLs now live cleanly under Storage -> Datasets & ZVOLs tab!
    await tester.tap(find.text('Datasets & ZVOLs'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('storage_zvol_tank/vm-haos-disk')), findsOneWidget);
    expect(find.text('tank/app-configs'), findsOneWidget);

    // 5. Shares page defaults to Shared-First (excludes ZVOL & unshared POSIX)
    await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
    await tester.pumpAndSettle();
    expect(find.text('tank/vm-haos-disk'), findsNothing);
    expect(find.text('tank/app-configs'), findsNothing);

    // 6. Apps expands default-collapsed Jellyfin card and binds a local custom reverse-proxy URL
    await tester.tap(find.byKey(const Key('desktop_nav_item_3')));
    await tester.pumpAndSettle();
    final jellyHeader = find.byKey(const Key('app_card_header_jellyfin'));
    await tester.ensureVisible(jellyHeader);
    await tester.tap(jellyHeader);
    await tester.pumpAndSettle();
    final bindBtn = find.byKey(const Key('app_bind_url_jellyfin'));
    await tester.ensureVisible(bindBtn);
    await tester.tap(bindBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('custom_app_url_input')),
      'https://cinema.home.arpa',
    );
    await tester.tap(find.byKey(const Key('custom_app_url_save_btn')));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Saved local access URL').evaluate().isNotEmpty,
    );
    expect(find.textContaining('Saved local access URL'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets(
      'v0.3 serverReadOnly disables official config.save download while allowing declarative JSON audit',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final roServer = EmbeddedDemoTrueNasServer(simulateReadOnlyUser: true);
    await tester.runAsync(roServer.start);
    addTearDown(() => tester.runAsync(roServer.stop));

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

    await tester.tap(find.byKey(const Key('welcome_skip_btn')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('connection_host_field')),
      '127.0.0.1:${roServer.port}',
    );
    await tester.tap(find.byKey(const Key('connection_advanced_endpoint_toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('desktop_password_field')),
      roServer.validPassword,
    );
    // Onboarding defaults to Read-Only Inspection; verify label is visible.
    expect(find.text('Read-Only'), findsOneWidget);
    await tester.pumpAndSettle();

    final connectBtn = find.text('Connect to NAS');
    await tester.ensureVisible(connectBtn);
    await tester.tap(connectBtn);

    await pumpAcrossLoopback(
      tester,
      () =>
          find.text('TrueNAS Read-Only Role').evaluate().isNotEmpty &&
          find.text('tank').evaluate().isNotEmpty,
    );
    expect(find.text('TrueNAS Read-Only Role'), findsOneWidget);

    await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Audit & Backup'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('config_server_ro_notice')), findsOneWidget);
    final dlBtn = tester.widget<FilledButton>(
      find.byKey(const Key('config_download_backup_btn')),
    );
    expect(dlBtn.onPressed, isNull);

    // Declarative JSON Audit Snapshot STILL works for serverReadOnly!
    await tester.tap(find.byKey(const Key('config_capture_audit_btn')));
    await pumpAcrossLoopback(
      tester,
      () => find.textContaining('Captured declarative audit snapshot').evaluate().isNotEmpty,
    );
    expect(find.textContaining('Captured declarative audit snapshot'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });
}
