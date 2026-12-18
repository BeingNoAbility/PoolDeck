import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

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
    final demoBtn = find.byKey(const Key('welcome_branch_try_demo'));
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

    // Verify Desktop Sidebar (no Mobile NavigationBar) + Bento pools & drive matrix
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Demo Sandbox'), findsOneWidget);
    expect(find.text('tank'), findsAtLeastNWidgets(1));
    expect(find.text('pro-vault'), findsAtLeastNWidgets(1));
    expect(find.byKey(const Key('overview_drive_matrix_card')), findsOneWidget);
    expect(find.byKey(const Key('overview_workloads_card')), findsOneWidget);
    expect(find.text('Read-Only Protected'), findsWidgets);

    // Toggle Workspace Mode ("Simple" -> "Pro") and verify Pro nav expansion
    await tester.tap(find.byKey(const Key('workspace_mode_pro')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('desktop_nav_item_virtualization')), findsOneWidget);

    // Navigate via Sidebar to Shares Master-Detail Inspector
    await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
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

  testWidgets(
      'SessionConnectionStatusBanner shows dismissible upgrade notice for TrueNAS < 25.10 without blocking login',
      (tester) async {
    final server = EmbeddedDemoTrueNasServer(
      versionString: 'TrueNAS-SCALE-25.04.2',
    );
    await tester.runAsync(server.start);
    addTearDown(() => tester.runAsync(server.stop));

    final rpc = TrueNasRpcClient();
    final vault = InMemorySecureVaultService();
    final repo = SessionRepository(
      rpcClient: rpc,
      vaultService: vault,
      endpointResolver: EndpointResolver(),
    );
    final conn = ConnectionViewModel(
      repository: repo,
      vaultService: vault,
      discoveryService: _NoopDiscoveryService(),
    );
    addTearDown(() async {
      conn.dispose();
      await tester.runAsync(rpc.dispose);
    });

    await tester.runAsync(
      () => conn.connectServer(
        profile: NasServerProfile(
          id: 'legacy-2504',
          name: 'Legacy NAS',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
        ),
        apiKey: '1-demo-pooldeck-key',
      ),
    );
    expect(conn.isConnected, isTrue);
    expect(repo.capabilities.isBelowRecommendedVersion, isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider<ConnectionViewModel>.value(
        value: conn,
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: PoolDeckTheme.light(),
          home: const Scaffold(body: SessionConnectionStatusBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('legacy_truenas_version_notice_banner')), findsOneWidget);
    expect(find.textContaining('25.04.2'), findsOneWidget);
    expect(find.textContaining('25.10'), findsOneWidget);

    await tester.tap(find.byKey(const Key('legacy_version_notice_dismiss_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('legacy_truenas_version_notice_banner')), findsNothing);
  });
}
