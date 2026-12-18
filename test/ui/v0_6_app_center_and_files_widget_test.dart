import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
import 'package:pooldeck/ui/mobile/mobile_secondary_pages.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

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

  Widget wrapWithProviders({
    required DashboardViewModel dashboardVm,
    required AppPreferencesViewModel prefsVm,
    required Widget child,
    Locale locale = const Locale('zh'),
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashboardVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: PoolDeckTheme.light(),
        home: Scaffold(body: child),
      ),
    );
  }

  group('v0.6 Multi-Viewport App Center, Compose Adapter, Live Logs & File Browser Matrix', () {
    testWidgets(
      '1280x720 Desktop: Official Catalog install -> Live Logs -> Rollback -> Convert to Custom -> Compose Import w/ Red Linter -> External ZIP Store',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final server = EmbeddedDemoTrueNasServer(appsPoolConfigured: true);
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final prefsVm = AppPreferencesViewModel(vaultService: vault);
        final extStore = ExternalAppStoreService(inMemoryOnly: true);
        final dashVm = DashboardViewModel(
          sessionRepository: repo,
          externalStoreService: extStore,
        );

        await tester.runAsync(() async {
          await server.start();
          final profile = NasServerProfile(
            id: 'v06-desktop-test',
            name: 'Demo v06',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
            isDemo: true,
          );
          await repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key');
          await dashVm.refresh();
        });

        addTearDown(() async {
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const DesktopAppsPage(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Pre-installed jellyfin exists -> smart default lands on "我的应用"
        expect(find.byKey(const Key('app_state_jellyfin')), findsOneWidget);

        // 2. Expand jellyfin card -> open Live Container Logs stream -> verify live lines stream in!
        await tester.tap(find.byKey(const Key('app_card_header_jellyfin')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('app_logs_jellyfin')));
        await pumpAcrossLoopback(
          tester,
          () =>
              find.textContaining('Container runtime started').evaluate().isNotEmpty &&
              find.textContaining('healthcheck OK').evaluate().isNotEmpty,
        );
        expect(find.textContaining('Container runtime started'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('live_logs_filter_input')),
          'healthcheck',
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('healthcheck OK'), findsOneWidget);
        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();

        // 3. Switch to Marketplace -> search qBittorrent -> Official Catalog light install
        await tester.tap(find.byKey(const Key('app_center_tab_marketplace')));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('market_install_official_qbittorrent')).evaluate().isNotEmpty,
        );
        await tester.enterText(
          find.byKey(const Key('marketplace_search_input')),
          'qbittorrent',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('market_install_official_qbittorrent')));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('official_app_install_submit_btn')).evaluate().isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('official_app_install_submit_btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('安装 TrueNAS 官方应用'), findsOneWidget);
        await tester.tap(find.text('确认执行'));
        await pumpAcrossLoopback(
          tester,
          () => find.text('确定').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('确定'));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('official_app_install_submit_btn')).evaluate().isEmpty,
        );

        // 4. Switch back to My Apps -> expand qbittorrent -> rollback -> convert to Custom Compose
        await tester.tap(find.byKey(const Key('app_center_tab_installed')));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('app_card_header_qbittorrent')).evaluate().isNotEmpty,
        );
        final qbitHeader = find.byKey(const Key('app_card_header_qbittorrent'));
        await tester.ensureVisible(qbitHeader);
        await tester.tap(qbitHeader);
        await tester.pumpAndSettle();
        final rbBtn = find.byKey(const Key('app_rollback_qbittorrent'));
        await tester.ensureVisible(rbBtn);
        await tester.tap(rbBtn);
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('rollback_version_1.1.0')).evaluate().isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('rollback_version_1.1.0')));
        await tester.pumpAndSettle();
        expect(find.textContaining('回滚官方应用'), findsOneWidget);
        await tester.tap(find.byKey(const Key('dry_run_destructive_ack_checkbox')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
        await pumpAcrossLoopback(
          tester,
          () => find.text('确定').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('确定'));
        await tester.pumpAndSettle();

        final convBtn = find.byKey(const Key('app_convert_custom_qbittorrent'));
        await tester.ensureVisible(convBtn);
        await tester.tap(convBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('不可逆'), findsOneWidget);
        await tester.tap(find.byKey(const Key('dry_run_destructive_ack_checkbox')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
        await pumpAcrossLoopback(
          tester,
          () => find.text('确定').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('确定'));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('app_convert_custom_qbittorrent')).evaluate().isEmpty,
        );

        // 5. Switch to Pro Mode via the in-page Simple-Mode signpost to reveal Import Compose & External Store Manager
        expect(find.byKey(const Key('app_center_import_compose_btn')), findsNothing);
        final switchProBtn = find.byKey(const Key('pro_signpost_switch_apps_pro'));
        await tester.ensureVisible(switchProBtn);
        await tester.tap(switchProBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('app_center_import_compose_btn')));
        await tester.pumpAndSettle();
        const dirtyYaml = r'''
services:
  tool:
    image: alpine/tool:latest
    privileged: true
    ports:
      - "8096:80"
    environment:
      - PUID=1000
      - PGID=1000
    volumes:
      - /DATA/AppData/$AppID/config:/config
''';
        await tester.enterText(
          find.byKey(const Key('compose_yaml_input')),
          dirtyYaml,
        );
        await tester.tap(find.byKey(const Key('compose_analyze_btn')));
        await tester.pumpAndSettle();

        // Red risk detected -> deploy button disabled until checkbox ticked!
        final deployBtnBefore = tester.widget<FilledButton>(
          find.byKey(const Key('compose_deploy_submit_btn')),
        );
        expect(deployBtnBefore.onPressed, isNull);
        final checkbox = find.byKey(const Key('compose_high_risk_confirm_checkbox'));
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();
        final deployBtnAfter = tester.widget<FilledButton>(
          find.byKey(const Key('compose_deploy_submit_btn')),
        );
        expect(deployBtnAfter.onPressed, isNotNull);
        await tester.tap(find.byKey(const Key('compose_deploy_submit_btn')));
        await tester.pumpAndSettle();
        final ackBox = find.byKey(const Key('dry_run_destructive_ack_checkbox'));
        await tester.ensureVisible(ackBox);
        await tester.tap(ackBox);
        await tester.pumpAndSettle();
        final confirmBtn = find.byKey(const Key('dry_run_confirm_btn'));
        await tester.ensureVisible(confirmBtn);
        await tester.tap(confirmBtn);
        await pumpAcrossLoopback(
          tester,
          () => find.text('确定').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('确定'));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('compose_deploy_submit_btn')).evaluate().isEmpty,
        );
        expect(find.byKey(const Key('app_state_tool')), findsOneWidget);

        // 6. Add in-memory x-casaos ZIP store -> 0ms offline search in Marketplace
        final zipArch = Archive();
        final sampleYaml = utf8.encode('''
name: uptime-kuma
services:
  uptime-kuma:
    image: louislam/uptime-kuma:1
    ports:
      - "3001:3001"
x-casaos:
  title:
    en_us: Uptime Kuma
    zh_cn: 网站监控 Kuma
  tagline:
    zh_cn: 轻量自托管在线状态监控
  category: Utilities
''');
        zipArch.addFile(
          ArchiveFile('Store/Apps/uptime-kuma/docker-compose.yml', sampleYaml.length, sampleYaml),
        );
        final zipArch2 = Archive();
        final sampleYaml2 = utf8.encode(r'''
name: uptime-kuma
services:
  uptime-kuma:
    image: louislam/uptime-kuma:1
    ports:
      - "3002:3001"
    environment:
      OPENAI_ACCESS_TOKEN: ${OPENAI_ACCESS_TOKEN}
x-casaos:
  title:
    en_us: Uptime Kuma Mirror
    zh_cn: 网站监控 Kuma (源2)
  tagline:
    zh_cn: 同名应用跨源隔离验证
  category: Social
''');
        zipArch2.addFile(
          ArchiveFile('Store/Apps/uptime-kuma/docker-compose.yml', sampleYaml2.length, sampleYaml2),
        );
        await tester.runAsync(() async {
          await dashVm.addOrSyncExternalStore(
            id: 'local-zip',
            name: '测试社区源',
            zipUrl: 'https://example.com/test.zip',
            overrideZipBytes: ZipEncoder().encode(zipArch),
          );
          await dashVm.addOrSyncExternalStore(
            id: 'local-zip-2',
            name: '测试社区源二',
            zipUrl: 'https://example.com/test2.zip',
            overrideZipBytes: ZipEncoder().encode(zipArch2),
          );
        });
        await tester.tap(find.byKey(const Key('app_center_tab_marketplace')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('marketplace_search_input')),
          'Kuma',
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('market_install_ext_local-zip_uptime-kuma')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('market_install_ext_local-zip-2_uptime-kuma')),
          findsOneWidget,
        );
        // Verify Social category renders in Chinese, and opening the second card
        // surfaces the unresolved placeholder banner + one-tap YAML editor button.
        expect(find.textContaining('社交与社区'), findsWidgets);
        await tester.tap(
          find.byKey(const Key('market_install_ext_local-zip-2_uptime-kuma')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('compose_unresolved_vars_notice')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('compose_unresolved_vars_notice')),
            matching: find.textContaining('OPENAI_ACCESS_TOKEN'),
          ),
          findsOneWidget,
        );
        final openYamlBtn =
            find.byKey(const Key('compose_open_yaml_for_vars_btn'));
        await tester.ensureVisible(openYamlBtn);
        await tester.tap(openYamlBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('compose_final_yaml_preview')),
          findsOneWidget,
        );
        await tester.tap(find.text('取消').last);
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      },
    );

    testWidgets(
      '390x844 Mobile: Zero-overflow 3-tab App Center + File Browser RO preview vs Full-Admin mkdir & upload',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final server = EmbeddedDemoTrueNasServer(appsPoolConfigured: true);
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final prefsVm = AppPreferencesViewModel(vaultService: vault);
        final dashVm = DashboardViewModel(
          sessionRepository: repo,
          externalStoreService: ExternalAppStoreService(inMemoryOnly: true),
        );

        await tester.runAsync(() async {
          await server.start();
          final profile = NasServerProfile(
            id: 'v06-mobile-test',
            name: 'Demo Mobile v06',
            lanHost: '127.0.0.1',
            lanPort: server.port,
            useTls: false,
            isDemo: true,
          );
          await repo.connect(
            profile: profile,
            apiKey: '1-demo-pooldeck-key',
            readOnlyMode: true,
          );
          await dashVm.refresh();
        });

        addTearDown(() async {
          await tester.runAsync(() async {
            await repo.disconnect();
            await rpc.dispose();
            await server.stop();
          });
        });

        // 1. Verify all 3 Mobile App Center tabs render cleanly at 390x844
        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: const MobileAppsPage(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('app_center_tab_scenarios')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('app_center_tab_marketplace')));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('marketplace_search_input')).evaluate().isNotEmpty,
        );
        expect(tester.takeException(), isNull);

        // 2. File Browser in READ-ONLY mode: upload/mkdir hidden, image & text preview WORK!
        final photosSpace = dashVm.snapshot!.datasets
            .firstWhere((d) => d.dataset.id == 'tank/photos');
        await tester.pumpWidget(
          wrapWithProviders(
            dashboardVm: dashVm,
            prefsVm: prefsVm,
            child: SpaceFileBrowserSheet(space: photosSpace),
          ),
        );
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('file_browser_entry_cover.jpg')).evaluate().isNotEmpty,
        );
        expect(find.byKey(const Key('file_browser_mkdir_btn')), findsNothing);
        expect(find.byKey(const Key('file_browser_upload_btn')), findsNothing);

        // Tap cover.jpg -> InteractiveViewer Image Preview opens cleanly!
        await tester.tap(find.byKey(const Key('file_browser_entry_cover.jpg')));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('file_preview_image_dialog')).evaluate().isNotEmpty,
        );
        expect(find.byType(InteractiveViewer), findsOneWidget);
        await tester.tap(find.text('关闭').last);
        await tester.pumpAndSettle();

        // Tap notes.txt -> UTF-8 Text Preview opens cleanly!
        final notesRow = find.byKey(const Key('file_browser_entry_notes.txt'));
        await tester.ensureVisible(notesRow);
        await tester.tap(notesRow);
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('file_preview_text_dialog')).evaluate().isNotEmpty,
        );
        expect(find.textContaining('PoolDeck Demo Notes'), findsOneWidget);
        await tester.tap(find.text('关闭').last);
        await tester.pumpAndSettle();

        // 3. Unlock Full Admin -> mkdir & upload become available and succeed!
        repo.setClientReadOnly(false);
        dashVm.notifySessionChanged();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('file_browser_mkdir_btn')), findsOneWidget);
        expect(find.byKey(const Key('file_browser_upload_btn')), findsOneWidget);

        await tester.tap(find.byKey(const Key('file_browser_mkdir_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('mkdir_name_input')),
          'Vacation-2026',
        );
        await tester.tap(find.byKey(const Key('mkdir_confirm_btn')));
        await pumpAcrossLoopback(
          tester,
          () => find.byKey(const Key('file_browser_entry_Vacation-2026')).evaluate().isNotEmpty,
        );
        expect(find.byKey(const Key('file_browser_entry_Vacation-2026')), findsOneWidget);

        // Upload a temporary real file through /_upload -> verify it shows up!
        final tmpFile = File('${Directory.systemTemp.path}/v06_widget_upload.txt');
        await tester.runAsync(() async {
          await tmpFile.writeAsString('Uploaded from PoolDeck v0.6!');
        });
        addTearDown(() async {
          if (await tmpFile.exists()) await tmpFile.delete();
        });
        await tester.tap(find.byKey(const Key('file_browser_upload_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('upload_local_path_input')),
          tmpFile.path,
        );
        await tester.tap(find.byKey(const Key('upload_confirm_btn')));
        // Wait across loopback I/O for upload SnackBar + post-upload `_loadDir`
        // WITHOUT letting FakeAsync `pumpAndSettle` starve the in-flight socket.
        var sawUploadSnackBar = false;
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 25));
          if (find.textContaining('已上传').evaluate().isNotEmpty) {
            sawUploadSnackBar = true;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          if (sawUploadSnackBar &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty) {
            // Give `_loadDir` one extra loopback round-trip to settle cleanly.
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await tester.pump();
            if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
              break;
            }
          }
        }
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('file_browser_entry_v06_widget_upload.txt')),
          200,
          scrollable: find.descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          ).first,
        );
        expect(find.byKey(const Key('file_browser_entry_v06_widget_upload.txt')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      },
    );
  });
}
