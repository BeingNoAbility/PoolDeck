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
      'MobileShell connects to Demo NAS, shows guardrails, and previews official update RPC',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      PoolDeckApp(
        formFactorOverride: UiFormFactor.mobile,
        vaultServiceOverride: InMemorySecureVaultService(),
        discoveryServiceOverride: _NoopDiscoveryService(),
        initialLocale: const Locale('zh'),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Mobile Onboarding renders in Chinese with single clean Welcome Card
    expect(find.text('你好，PoolDeck'), findsOneWidget);
    final demoBtn = find.byKey(const Key('welcome_branch_try_demo'));
    expect(demoBtn, findsOneWidget);

    // Connect to local real JSON-RPC Demo NAS (pump FakeAsync microtasks across loopback I/O steps)
    await tester.tap(demoBtn);
    for (var i = 0; i < 60; i++) {
      await tester.pump();
      if (find.text('tank').evaluate().isNotEmpty &&
          find.byKey(const Key('mobile_preview_update_btn')).evaluate().isNotEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pumpAndSettle();

    // Verify Mobile 5-Tab Bottom Navigation Bar + Server Switcher + Pools + Guardrail
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const Key('mobile_server_switcher_btn')), findsOneWidget);
    expect(find.byKey(const Key('mobile_workspace_mode_toggle')), findsOneWidget);
    expect(find.text('tank'), findsWidgets);
    expect(find.text('pro-vault'), findsWidgets);
    expect(find.text('只读安全保护'), findsWidgets);

    // Open Dry-Run Update Preview and verify exact JSON-RPC inspection
    final previewBtn = find.byKey(const Key('mobile_preview_update_btn'));
    await tester.ensureVisible(previewBtn);
    await tester.tap(previewBtn);
    await tester.pumpAndSettle();

    expect(find.textContaining('update.run'), findsNothing);
    await tester.tap(find.textContaining('执行前预览底层操作'));
    await tester.pumpAndSettle();
    expect(find.textContaining('update.run'), findsOneWidget);

    // Close preview dialog and navigate to Shares tab
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('共享'));
    await tester.pumpAndSettle();

    expect(find.text('FamilyPhotos'), findsOneWidget);
    expect(find.text('CorpAD'), findsOneWidget);
    expect(find.text('PoolDeck 托管'), findsOneWidget);

    // Cleanly unmount & flush WebSocket internal close timers in FakeAsync.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 30));
  });
}
