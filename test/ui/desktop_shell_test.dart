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

  testWidgets(
      'DesktopShell renders Sidebar + Bento Dashboard + Master-Detail Spaces with Guardrails',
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
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PoolDeck'), findsWidgets);
    final demoBtn = find.byKey(const Key('desktop_demo_connect_btn'));
    expect(demoBtn, findsOneWidget);

    await tester.tap(demoBtn);
    for (var i = 0; i < 40; i++) {
      await tester.pump();
      if (find.text('tank').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pumpAndSettle();

    // Verify Desktop Sidebar (no Mobile NavigationBar) + Bento pools & drives
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Demo Sandbox'), findsOneWidget);
    expect(find.text('tank'), findsOneWidget);
    expect(find.text('pro-vault'), findsOneWidget);
    expect(find.text('Read-Only Protected'), findsWidgets);

    // Toggle Progressive Disclosure ("Show Technical Details")
    await tester.tap(find.text('Show Technical Details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ZFS Storage Pool'), findsWidgets);

    // Navigate via Sidebar to Spaces Master-Detail Inspector
    await tester.tap(find.text('Spaces'));
    await tester.pumpAndSettle();

    expect(find.text('FamilyPhotos'), findsWidgets);
    expect(find.text('CorpAD'), findsOneWidget);

    // Select protected CorpAD dataset and verify read-only warning & reasons
    await tester.ensureVisible(find.text('CorpAD'));
    await tester.tap(find.text('CorpAD'));
    await tester.pumpAndSettle();
    expect(find.textContaining('DENY'), findsOneWidget);
    expect(find.text('Open in Native WebUI'), findsOneWidget);

    // Cleanly unmount & flush WebSocket internal close timers in FakeAsync.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });
}
