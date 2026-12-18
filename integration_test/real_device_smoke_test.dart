import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/repositories/dashboard_snapshot_repository.dart';
import 'package:pooldeck/data/repositories/files_and_backup_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/platform_file_picker_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/ui/apps/app_deployment_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

const String _screenshotDir = String.fromEnvironment('SCREENSHOT_DIR');
const bool _useDriverScreenshots =
    bool.fromEnvironment('USE_DRIVER_SCREENSHOTS');
const String _testLocale = String.fromEnvironment('TEST_LOCALE');
const bool _skipPluginAudit = bool.fromEnvironment('SKIP_PLUGIN_AUDIT');
const bool _skipDemoWalkthrough = bool.fromEnvironment('SKIP_DEMO_WALKTHROUGH');
const String _liveUri = String.fromEnvironment('LIVE_TRUENAS_URI');
const String _liveUser = String.fromEnvironment('LIVE_TRUENAS_USER');
const String _livePass = String.fromEnvironment('LIVE_TRUENAS_PASS');
const bool _liveReadOnly = bool.fromEnvironment('LIVE_TRUENAS_READONLY');
const bool _liveRunUi = bool.fromEnvironment('LIVE_RUN_UI_WALKTHROUGH');
const bool _liveBgResume = bool.fromEnvironment('LIVE_TEST_BG_RESUME');
const String _liveScrutinyUrl = String.fromEnvironment('LIVE_SCRUTINY_URL');
const bool _forceMobileViewport =
    bool.fromEnvironment('FORCE_MOBILE_VIEWPORT');

Widget _buildTestAppRoot({
  required GlobalKey boundaryKey,
  required Locale? initialLocale,
}) {
  final app = PoolDeckApp(
    formFactorOverride: _forceMobileViewport ? UiFormFactor.mobile : null,
    filePickerBridgeOverride: const ManualPathFallbackFilePickerBridge(),
    initialLocale: initialLocale,
  );
  if (!_forceMobileViewport) {
    return RepaintBoundary(key: boundaryKey, child: app);
  }
  return Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xFF0F172A),
      child: Center(
        child: SizedBox(
          width: 390,
          height: 844,
          child: RepaintBoundary(
            key: boundaryKey,
            child: Builder(
              builder: (ctx) => MediaQuery(
                data: MediaQueryData.fromView(View.of(ctx)).copyWith(
                  size: const Size(390, 844),
                  padding: EdgeInsets.zero,
                  viewPadding: EdgeInsets.zero,
                ),
                child: app,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Locale? _resolveInitialLocale() {
  if (_testLocale == 'zh') return const Locale('zh');
  if (_testLocale == 'en') return const Locale('en');
  return null;
}

Future<void> _captureBoundaryPng(
  WidgetTester tester,
  IntegrationTestWidgetsFlutterBinding binding,
  GlobalKey boundaryKey,
  String name, {
  double pixelRatio = 1.5,
}) async {
  // Never use unbounded pumpAndSettle on real devices where mDNS scan or
  // live status spinners animate continuously.
  await _safePumpSettle(
    tester,
    steps: 6,
    step: const Duration(milliseconds: 80),
  );
  if (_useDriverScreenshots) {
    await binding.takeScreenshot(name);
    debugPrint('[REAL_DEVICE] Driver screenshot captured: $name');
    return;
  }
  if (_screenshotDir.isEmpty) return;
  if (Platform.isAndroid) {
    // Ensure Android provisions the app's external files directory before
    // writing screenshots even when Test 1 (plugin audit) is skipped.
    await LocalFileConfigVaultService.resolveDefaultExportDirectory();
  }
  final renderObj = boundaryKey.currentContext?.findRenderObject();
  if (renderObj is! RenderRepaintBoundary) return;
  final image = await renderObj.toImage(pixelRatio: pixelRatio);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  if (byteData == null) return;
  final dir = Directory(_screenshotDir);
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final out = File('${dir.path}${Platform.pathSeparator}$name.png');
  await out.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
  debugPrint('[REAL_DEVICE] Captured screenshot: ${out.path}');
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 25),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 150));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $finder');
}

Future<void> _safePumpSettle(
  WidgetTester tester, {
  int steps = 8,
  Duration step = const Duration(milliseconds: 120),
}) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(step);
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    '1. Real OS plugins audit (Keychain/Keystore, ConfigVault, mDNS, url_launcher, local_auth)',
    (tester) async {
      debugPrint('[REAL_DEVICE] OS=${Platform.operatingSystem} '
          'version=${Platform.operatingSystemVersion}');

      // A. Real Keychain / Android Keystore via flutter_secure_storage
      final vault = KeychainSecureVaultService();
      const testId = '__pooldeck_selftest__';
      await vault.saveApiKey(testId, 'selftest-secret-value-01');
      expect(await vault.getApiKey(testId), 'selftest-secret-value-01');
      await vault.savePassword(testId, 'selftest-keychain-pwd-01');
      expect(await vault.getSavedPassword(testId), 'selftest-keychain-pwd-01');
      expect(
        vault.isUsingVolatileFallback,
        isFalse,
        reason:
            'Real OS Keychain/Keystore should work without falling back to volatile memory',
      );
      await vault.savePinnedFingerprint('selftest.local:443', 'aa:bb:cc:dd');
      final pins = await vault.listPinnedFingerprints();
      expect(
        pins['selftest.local:443'],
        TofuCertVerifier.normalizeFingerprint('aa:bb:cc:dd'),
      );
      await vault.removePinnedFingerprint('selftest.local:443');
      await vault.deleteApiKey(testId);
      await vault.deletePassword(testId);
      expect(await vault.getApiKey(testId), isNull);
      expect(await vault.getSavedPassword(testId), isNull);

      final masterKey = await vault.getOrCreateVaultMasterKey();
      expect(masterKey.length, 32);
      debugPrint(
        '[REAL_DEVICE] SecureVault OK (volatileFallback=${vault.isUsingVolatileFallback})',
      );

      // B. Real local_auth probe (checks FlutterFragmentActivity + biometric API)
      final canBio = await vault.canCheckBiometrics();
      debugPrint('[REAL_DEVICE] local_auth canCheckBiometrics=$canBio');
      if (Platform.isAndroid && !canBio) {
        try {
          await LocalAuthentication().authenticate(
            localizedReason: 'PoolDeck real-device self-test',
          );
        } catch (e) {
          final msg = e.toString();
          expect(
            msg,
            isNot(contains('no_fragment_activity')),
            reason:
                'MainActivity must extend FlutterFragmentActivity for local_auth',
          );
          debugPrint('[REAL_DEVICE] local_auth non-enrolled result: $msg');
        }
      }

      // B2. Default export directory must resolve to a non-empty writable path
      final exportDirPath =
          await LocalFileConfigVaultService.resolveDefaultExportDirectory();
      debugPrint('[REAL_DEVICE] Default export dir: $exportDirPath');
      expect(exportDirPath, isNotEmpty);

      // C. Real LocalFileConfigVaultService (PDV2 AAD encryption + POSIX 0600)
      final configVault = LocalFileConfigVaultService(
        masterKeyProvider: vault.getOrCreateVaultMasterKey,
      );
      final payload = utf8.encode('REAL_DEVICE_TRUENAS_SECRET_TEST_ARCHIVE');
      final saved = await configVault.saveOfficialBackupBytes(
        serverId: testId,
        hostname: 'selftest-nas',
        truenasVersion: 'TrueNAS-25.10',
        filename: 'selftest.tar',
        bytes: payload,
        includesSecretSeed: true,
        includesPoolKeys: true,
        note: 'real-device-selftest',
      );
      final diskFile = File(saved.localPath);
      expect(diskFile.existsSync(), isTrue);
      final rawDisk = await diskFile.readAsBytes();
      expect(utf8.decode(rawDisk.sublist(0, 4)), 'PDV2');
      expect(
        String.fromCharCodes(rawDisk),
        isNot(contains('REAL_DEVICE_TRUENAS')),
      );
      final decrypted = await configVault.readOfficialBackupBytes(
        serverId: testId,
        backupId: saved.id,
      );
      expect(decrypted, payload);

      // C2. Verify opt-in FLAG_SECURE platform channel works cleanly (OFF by default)
      final flagResult = await AndroidPlatformSecurityBridge.setFlagSecure(false);
      debugPrint(
        '[REAL_DEVICE] AndroidPlatformSecurityBridge.setFlagSecure(false) -> $flagResult',
      );
      if (Platform.isAndroid) {
        expect(
          flagResult,
          isTrue,
          reason: 'Android platform_security MethodChannel must respond',
        );
      }

      if (Platform.isLinux || Platform.isMacOS) {
        final stat = diskFile.statSync();
        final perms = stat.mode & 0x1ff;
        debugPrint(
          '[REAL_DEVICE] Backup file POSIX perms: 0${perms.toRadixString(8)}',
        );
        expect(
          perms,
          0x180,
          reason: 'Expected 0600 permissions on encrypted backup',
        );
      }

      await configVault.deleteBackup(serverId: testId, backupId: saved.id);
      expect(diskFile.existsSync(), isFalse);
      debugPrint('[REAL_DEVICE] ConfigVault OK');

      // D. Real mDNS discovery scan (must start/stop without crashing)
      final mdns = MdnsDiscoveryService();
      final discovered = <DiscoveredNas>[];
      await for (final batch
          in mdns.scan(duration: const Duration(seconds: 2))) {
        discovered
          ..clear()
          ..addAll(batch);
      }
      debugPrint(
        '[REAL_DEVICE] mDNS scan completed cleanly (found ${discovered.length} services)',
      );

      // E. Timezone detection
      final tz = detectLocalIanaTimezone();
      debugPrint('[REAL_DEVICE] detectLocalIanaTimezone=$tz');
      expect(tz, isNotEmpty);

      // F. url_launcher capability check for Native WebUI escape hatch
      final canOpenHttps = await canLaunchUrl(Uri.parse('https://truenas.com'));
      debugPrint(
        '[REAL_DEVICE] canLaunchUrl(https://truenas.com)=$canOpenHttps',
      );
      expect(
        canOpenHttps,
        isTrue,
        reason:
            'url_launcher must resolve https:// intents for Native TrueNAS WebUI',
      );
    },
    skip: _skipPluginAudit,
  );

  testWidgets(
    '2. Full real-device v1.5.0 UI walkthrough (Demo NAS + all tabs + drawers + zero FlutterErrors)',
    (tester) async {
      final recordedErrors = <FlutterErrorDetails>[];
      final prevOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        recordedErrors.add(details);
        debugPrint(
          '[REAL_DEVICE][FLUTTER_ERROR] ${details.exceptionAsString()}',
        );
      };

      try {
        if (_useDriverScreenshots && Platform.isAndroid) {
          await binding.convertFlutterSurfaceToImage();
        }
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          _buildTestAppRoot(
            boundaryKey: boundaryKey,
            initialLocale: _resolveInitialLocale(),
          ),
        );
        await _safePumpSettle(tester, steps: 10);

        final welcomeDemo = find.byKey(const Key('welcome_branch_try_demo'));
        final desktopDemo = find.byKey(const Key('desktop_demo_connect_btn'));
        final mobileDemo = find.byKey(const Key('mobile_demo_connect_btn'));

        final demoBtn = welcomeDemo.evaluate().isNotEmpty
            ? welcomeDemo
            : (desktopDemo.evaluate().isNotEmpty ? desktopDemo : mobileDemo);
        expect(demoBtn, findsAtLeastNWidgets(1));

        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          '01_onboarding',
          pixelRatio: Platform.isLinux ? 2.0 : 1.5,
        );

        await tester.ensureVisible(demoBtn.first);
        await tester.tap(demoBtn.first);
        await _safePumpSettle(tester, steps: 14);

        final isDesktop =
            find.byKey(const Key('desktop_sidebar')).evaluate().isNotEmpty;
        debugPrint('[REAL_DEVICE] Connected Demo NAS (isDesktop=$isDesktop)');

        if (isDesktop) {
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('system_pulse_card')),
          );

          // Dismiss JIT biometric banner if present so README screenshots stay crisp
          final dismissBio = find.byKey(const Key('jit_biometric_dismiss_btn'));
          if (dismissBio.evaluate().isNotEmpty) {
            await tester.tap(dismissBio);
            await _safePumpSettle(tester, steps: 4);
          }

          // Ensure Pro Mode baseline for showcasing full capabilities on Desktop
          final proBtn = find.byKey(const Key('workspace_mode_pro'));
          if (proBtn.evaluate().isNotEmpty) {
            await tester.tap(proBtn);
            await _safePumpSettle(tester, steps: 8);
          }

          // 1. Overview (Light + Dark + jq Dry-Run) + Global Jobs & Alerts Drawers + Ctrl+K Command Palette
          final shellCtx = tester.element(find.byKey(const Key('desktop_sidebar')));
          final prefsVm = shellCtx.read<AppPreferencesViewModel>();
          final dashVm = shellCtx.read<DashboardViewModel>();

          // Deterministic Light Mode capture first
          prefsVm.setThemeMode(ThemeMode.light);
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'desktop_overview',
            pixelRatio: 2.0,
          );

          // Dark Mode Overview screenshot capture
          prefsVm.setThemeMode(ThemeMode.dark);
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'desktop_overview_dark',
            pixelRatio: 2.0,
          );
          prefsVm.setThemeMode(ThemeMode.light);
          await _safePumpSettle(tester, steps: 6);

          // jq Dry-Run Preview dialog capture
          final firstPool = dashVm.snapshot?.pools.firstOrNull;
          if (firstPool != null && shellCtx.mounted) {
            final scrubPlan = dashVm.buildPoolScrubPlan(firstPool.dto);
            unawaited(
              showDialog<bool>(
                context: shellCtx,
                builder: (_) => DryRunPreviewDialog(
                  plan: scrubPlan,
                  initiallyExpanded: true,
                ),
              ),
            );
            await _safePumpSettle(tester, steps: 8);
            await _captureBoundaryPng(
              tester,
              binding,
              boundaryKey,
              'desktop_dry_run_jq',
              pixelRatio: 2.0,
            );
            if (shellCtx.mounted) {
              Navigator.of(shellCtx, rootNavigator: true).maybePop(false);
            }
            await _safePumpSettle(tester, steps: 6);
          }

          final jobsBtn = find.byKey(const Key('global_jobs_drawer_btn'));
          if (jobsBtn.evaluate().isNotEmpty) {
            await tester.tap(jobsBtn);
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('global_jobs_drawer_body')),
            );
            await _safePumpSettle(tester, steps: 5);
            await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
            await _safePumpSettle(tester, steps: 5);
          }
          final alertsBtn = find.byKey(const Key('global_alerts_drawer_btn'));
          if (alertsBtn.evaluate().isNotEmpty) {
            await tester.tap(alertsBtn);
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('global_alerts_drawer_body')),
            );
            await _safePumpSettle(tester, steps: 5);
            await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
            await _safePumpSettle(tester, steps: 5);
          }

          final cmdBtn = find.byKey(const Key('desktop_command_palette_btn'));
          if (cmdBtn.evaluate().isNotEmpty) {
            await tester.tap(cmdBtn);
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('command_palette_dialog')),
            );
            await _safePumpSettle(tester, steps: 6);
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
            await _safePumpSettle(tester, steps: 3);
            await _captureBoundaryPng(
              tester,
              binding,
              boundaryKey,
              'desktop_command_palette',
              pixelRatio: 2.0,
            );
            Navigator.of(
              tester.element(find.byKey(const Key('command_palette_dialog'))),
            ).pop();
            await _safePumpSettle(tester, steps: 5);
          }

          // 2. Storage (Pools & Bays + Datasets & ZVOLs + 3-2-1 Protection)
          await tester.tap(find.byKey(const Key('desktop_nav_item_1')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('pool_capacity_bays_card_tank')),
          );
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'desktop_storage',
            pixelRatio: 2.0,
          );

          final protTab = find.textContaining('Data Protection');
          final protTabZh = find.textContaining('数据保护');
          final targetProt =
              protTab.evaluate().isNotEmpty ? protTab : protTabZh;
          if (targetProt.evaluate().isNotEmpty) {
            await tester.tap(targetProt.first);
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('protection_321_posture_strip')),
            );
            await _safePumpSettle(tester, steps: 8);
            await _captureBoundaryPng(
              tester,
              binding,
              boundaryKey,
              'desktop_protection',
              pixelRatio: 2.0,
            );
          }

          // 3. Shares + File Browser + Users & Groups
          await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('desktop_spaces_tab_selector')),
          );
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'desktop_spaces',
            pixelRatio: 2.0,
          );

          final browseBtn = find.byKey(const Key('space_browse_files_btn'));
          if (browseBtn.evaluate().isNotEmpty) {
            await tester.ensureVisible(browseBtn.first);
            await tester.tap(browseBtn.first);
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('space_file_browser_sheet')),
            );
            await _safePumpSettle(tester, steps: 6);
            Navigator.of(
              tester.element(find.byKey(const Key('space_file_browser_sheet'))),
            ).pop();
            await _safePumpSettle(tester, steps: 5);
          }

          // 4. App Center (show Curated Home Scenarios grid for rich showcase)
          await tester.tap(find.byKey(const Key('desktop_nav_item_3')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('app_center_segmented_tabs')),
          );
          await _safePumpSettle(tester, steps: 6);
          final curatedTabEn = find.text('Curated');
          final curatedTabZh = find.text('精选场景');
          final curatedTarget =
              curatedTabEn.evaluate().isNotEmpty ? curatedTabEn : curatedTabZh;
          if (curatedTarget.evaluate().isNotEmpty) {
            await tester.tap(curatedTarget.first);
            await _safePumpSettle(tester, steps: 8);
          }
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'desktop_apps',
            pixelRatio: 2.0,
          );

          // 5. Dedicated Virtualization (/virtualization)
          final virtNav = find.byKey(const Key('desktop_nav_item_virtualization'));
          if (virtNav.evaluate().isNotEmpty) {
            await tester.tap(virtNav);
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('virtual_machines_view')),
            );
            await _safePumpSettle(tester, steps: 8);
            await _captureBoundaryPng(
              tester,
              binding,
              boundaryKey,
              'desktop_virtualization',
              pixelRatio: 2.0,
            );
          }

          // 6. System Operations (198px 4-group vertical rail + Network + Audit + General)
          await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('system_ops_tab_selector')),
          );
          await _safePumpSettle(tester, steps: 8);
          expect(find.byKey(const Key('system_nav_notifications')), findsOneWidget);
          expect(find.byKey(const Key('system_nav_network')), findsOneWidget);
          expect(find.byKey(const Key('system_nav_services')), findsOneWidget);
          expect(find.byKey(const Key('system_nav_general')), findsOneWidget);

          await tester.tap(find.byKey(const Key('system_nav_network')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('network_ops_view')),
          );
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'desktop_system_pro',
            pixelRatio: 2.0,
          );

          await tester.tap(find.byKey(const Key('system_nav_audit')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('config_download_backup_btn')),
          );
          await tester.ensureVisible(
            find.byKey(const Key('config_download_backup_btn')),
          );
          await tester.tap(find.byKey(const Key('config_download_backup_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('config_vault_status_banner')),
          );
          expect(find.byKey(const Key('config_vault_error_banner')), findsNothing);

          await tester.tap(find.byKey(const Key('system_nav_general')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('general_settings_card')),
          );

          // 7. Client Preferences (/settings) — must NEVER show API Compat Matrix
          await tester.tap(find.byKey(const Key('desktop_nav_item_5')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('settings_workspace_mode_tile')),
          );
          expect(
            find.byKey(const Key('api_compat_matrix_card_header')),
            findsNothing,
          );
        } else {
          // Mobile 5-tab Shell (0=Overview, 1=Storage, 2=Shares, 3=Apps, 4=System)
          await _pumpUntilFound(tester, find.byType(NavigationBar));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('pool_summary_tile_tank')),
          );
          await _safePumpSettle(tester, steps: 10);

          final dismissBio = find.byKey(const Key('jit_biometric_dismiss_btn'));
          if (dismissBio.evaluate().isNotEmpty) {
            await tester.tap(dismissBio);
            await _safePumpSettle(tester, steps: 4);
          }

          final navDestinations = find.byType(NavigationDestination);
          expect(navDestinations, findsNWidgets(5));
          expect(
            find.byKey(const Key('mobile_workspace_mode_toggle')),
            findsOneWidget,
          );
          expect(find.byIcon(Icons.auto_awesome_outlined), findsNothing);

          final mobCtx = tester.element(find.byType(NavigationBar));
          final mobPrefs = mobCtx.read<AppPreferencesViewModel>();
          mobPrefs.setThemeMode(ThemeMode.light);
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'mobile_01_overview',
          );

          mobPrefs.setThemeMode(ThemeMode.dark);
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'mobile_01_overview_dark',
          );
          mobPrefs.setThemeMode(ThemeMode.light);
          await _safePumpSettle(tester, steps: 6);

          // Tab 1: Dedicated Mobile Storage Page
          await tester.tap(navDestinations.at(1));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('pool_capacity_bays_card_tank')),
          );
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'mobile_02_storage',
          );

          // Tab 2: Shares + File Browser
          await tester.tap(navDestinations.at(2));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('mobile_spaces_tab_selector')),
          );
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'mobile_03_spaces',
          );

          // Tab 3: Apps + Virtualization
          await tester.tap(navDestinations.at(3));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('app_center_segmented_tabs')),
          );
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'mobile_04_apps',
          );

          // Tab 4: System + Config Vault + TOFU Sheet
          await tester.tap(navDestinations.at(4));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('mobile_everyday_mgmt_card')),
          );
          await _safePumpSettle(tester, steps: 8);
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'mobile_05_system',
          );

          final openVaultBtn =
              find.byKey(const Key('mobile_open_config_vault_btn'));
          await tester.ensureVisible(openVaultBtn);
          await tester.tap(openVaultBtn);
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('config_download_backup_btn')),
          );
          await tester.ensureVisible(
            find.byKey(const Key('config_download_backup_btn')),
          );
          await tester.tap(find.byKey(const Key('config_download_backup_btn')));
          final dlDeadline = DateTime.now().add(const Duration(seconds: 15));
          while (DateTime.now().isBefore(dlDeadline)) {
            await tester.pump(const Duration(milliseconds: 200));
            if (find
                    .byKey(const Key('config_vault_status_banner'))
                    .evaluate()
                    .isNotEmpty ||
                find
                    .byKey(const Key('config_vault_error_banner'))
                    .evaluate()
                    .isNotEmpty) {
              break;
            }
          }
          expect(
            find.byKey(const Key('config_vault_status_banner')),
            findsOneWidget,
          );
          expect(find.byType(AppBar), findsOneWidget);
          await tester.tap(find.byKey(const Key('mobile_config_vault_back_btn')));
          await _safePumpSettle(tester, steps: 6);
        }

        expect(
          recordedErrors,
          isEmpty,
          reason:
              'Zero FlutterErrors/RenderFlex overflows expected; got: ${recordedErrors.map((e) => e.exceptionAsString()).join('\n')}',
        );
      } finally {
        FlutterError.onError = prevOnError;
      }
    },
    skip: _skipDemoWalkthrough,
  );

  testWidgets(
    '3. Live TrueNAS real-device Protocol, RBAC, Pulse & API Compatibility E2E',
    (tester) async {
      final uri = Uri.parse(_liveUri);
      final vault = KeychainSecureVaultService();
      final rpc = TrueNasRpcClient();
      final configVault = LocalFileConfigVaultService(
        masterKeyProvider: vault.getOrCreateVaultMasterKey,
      );
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: configVault,
      );
      final storageRepo = StorageAndSpacesRepository(sessionRepository: repo);
      final appsRepo = AppsAndCatalogRepository(
        sessionRepository: repo,
        storageRepository: storageRepo,
      );
      final snapshotRepo = DashboardSnapshotRepository(
        sessionRepository: repo,
        storageRepository: storageRepo,
        appsRepository: appsRepo,
      );
      final filesRepo = FilesAndBackupRepository(
        sessionRepository: repo,
        storageRepository: storageRepo,
        snapshotRepository: snapshotRepo,
      );
      final serverKey = TofuCertVerifier.serverKeyFor(uri);
      const profileId = '__live_real_device_selftest__';

      try {
        await vault.removePinnedFingerprint(serverKey);
        final profile = NasServerProfile(
          id: profileId,
          name: 'RealDevice Live TrueNAS',
          lanHost: uri.host,
          lanPort: uri.port,
          useTls: uri.scheme == 'wss',
        );

        var tofuPrompts = 0;
        String? pinnedFp;
        try {
          await repo.connect(
            profile: profile,
            username: _liveUser,
            password: _livePass,
            readOnlyMode: _liveReadOnly,
          );
        } on UntrustedCertificateException catch (e) {
          tofuPrompts++;
          pinnedFp = e.certificate.sha256Fingerprint;
          await repo.trustCertificateFingerprint(
            wsUri: e.wsUri ?? uri,
            sha256Fingerprint: pinnedFp,
          );
          await repo.connect(
            profile: profile,
            username: _liveUser,
            password: _livePass,
            readOnlyMode: _liveReadOnly,
          );
        }
        expect(
          tofuPrompts,
          1,
          reason: 'First live TLS connect must prompt TOFU',
        );
        expect(pinnedFp, isNotNull);

        // Verify TOFU fingerprint persisted into real OS Keychain/Keystore
        final storedPin = await vault.getPinnedFingerprint(serverKey);
        expect(storedPin, TofuCertVerifier.normalizeFingerprint(pinnedFp!));

        // 1. Live API Compatibility Matrix (must have ZERO false-positive incompatibilities!)
        final compatVm = ApiCompatibilityViewModel(
          rpcClient: rpc,
          sessionRepository: repo,
        );
        addTearDown(compatVm.dispose);
        await compatVm.inspectConnectedServer(force: true);
        debugPrint(
          '[REAL_DEVICE][LIVE] API Compat server=${compatVm.summary.serverVersion} '
          'compatible=${compatVm.summary.compatibleCount} '
          'rbacRestricted=${compatVm.summary.rbacRestrictedCount} '
          'incompatible=${compatVm.summary.incompatibleCount} '
          'locks=${compatVm.summary.incompatibleWriteLocks}',
        );
        expect(compatVm.summary.isInspected, isTrue);
        expect(
          compatVm.summary.incompatibleWriteLocks,
          isEmpty,
          reason:
              'Zero incompatible write locks expected (readOnly=$_liveReadOnly); '
              'got ${compatVm.summary.incompatibleWriteLocks}',
        );

        // 2. Full Dashboard Snapshot + 3-Segment Memory Invariant + Real SMB/VM/Apps
        final snap = await snapshotRepo.fetchDashboardSnapshot();
        debugPrint(
          '[REAL_DEVICE][LIVE] version=${snap.systemInfo.version} '
          'accessMode=${repo.accessMode} '
          'pools=${snap.pools.length} disks=${snap.physicalDisks.length} '
          'smbShares=${snap.allSmbShares.length} apps=${snap.installedApps.length} '
          'vms=${snap.vms.length} alerts=${snap.activeAlerts.length}',
        );
        expect(snap.systemInfo.version, isNotEmpty);

        if (_liveReadOnly) {
          expect(repo.isReadOnlySession, isTrue);
          // Transport-layer write barrier must reject any write RPC before hitting network
          await expectLater(
            () => rpc.call('pool.scrub', [1, 'START']),
            throwsA(isA<ReadOnlySessionException>()),
          );
        }

        // Verify 3-segment Memory distribution sums cleanly to ~100%
        final pulse = snap.systemPulse;
        if (pulse != null &&
            (pulse.memTotalBytes > 0 || snap.systemInfo.physMemBytes > 0)) {
          final mem = pulse.resolveMemoryBreakdown(snap.systemInfo.physMemBytes);
          if (mem.totalBytes > 0) {
            final servicesRatio = mem.servicesBytes / mem.totalBytes;
            final arcRatio = mem.arcBytes / mem.totalBytes;
            final freeRatio = mem.freeBytes / mem.totalBytes;
            final totalRatio = servicesRatio + arcRatio + freeRatio;
            debugPrint(
              '[REAL_DEVICE][LIVE] RAM breakdown: services=${(servicesRatio * 100).toStringAsFixed(1)}% '
              'arc=${(arcRatio * 100).toStringAsFixed(1)}% '
              'free=${(freeRatio * 100).toStringAsFixed(1)}% '
              '(sum=${(totalRatio * 100).toStringAsFixed(2)}%)',
            );
            expect(totalRatio, closeTo(1.0, 0.02));
            expect(mem.servicesBytes, greaterThanOrEqualTo(0));
            expect(mem.arcBytes, greaterThanOrEqualTo(0));
            expect(mem.freeBytes, greaterThanOrEqualTo(0));
          }
        }

        // Verify File Browser read on first pool
        if (snap.pools.isNotEmpty) {
          final browsePath = '/mnt/${snap.pools.first.dto.name}';
          final mntEntries = await filesRepo.listDirectory(browsePath);
          debugPrint(
            '[REAL_DEVICE][LIVE] FileBrowser $browsePath -> ${mntEntries.length} entries',
          );
          expect(mntEntries, isA<List<dynamic>>());
        }

        // Verify Official Catalog read (skip failure if offline/airgapped)
        try {
          final availApps = await appsRepo.fetchCatalogApps();
          debugPrint(
            '[REAL_DEVICE][LIVE] Official catalog apps=${availApps.length}',
          );
        } catch (e) {
          debugPrint('[REAL_DEVICE][LIVE] Catalog read note: $e');
        }

        // Full-admin only: verify encrypted official config backup download & decrypt
        if (!_liveReadOnly &&
            repo.accessMode == SessionAccessMode.fullAdmin) {
          final backup = await filesRepo.downloadOfficialConfigBackup(
            currentSnapshot: snap,
            includeSecretSeed: true,
            includePoolKeys: true,
            note: 'real-device-live-e2e',
          );
          expect(backup.isEncrypted, isTrue);
          expect(backup.sizeBytes, greaterThan(100));
          final decrypted = await configVault.readOfficialBackupBytes(
            serverId: profileId,
            backupId: backup.id,
          );
          expect(decrypted.length, backup.sizeBytes);
          await configVault.deleteBackup(
            serverId: profileId,
            backupId: backup.id,
          );
          debugPrint('[REAL_DEVICE][LIVE] Encrypted ConfigVault round-trip OK');
        }

        debugPrint(
          '[REAL_DEVICE][LIVE] ALL PROTOCOL CHECKS PASSED on ${Platform.operatingSystem}!',
        );
      } finally {
        await repo.disconnect();
        await vault.removePinnedFingerprint(serverKey);
        await vault.deleteProfile(profileId);
        await rpc.dispose();
      }
    },
    skip: _liveUri.isEmpty || _liveUser.isEmpty || _livePass.isEmpty,
  );

  testWidgets(
    '4. Live TrueNAS Real-Device Full UI Walkthrough + Background Resume Recovery (0 FlutterErrors)',
    (tester) async {
      final recordedErrors = <FlutterErrorDetails>[];
      final prevOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        recordedErrors.add(details);
        debugPrint(
          '[REAL_DEVICE][LIVE_UI][FLUTTER_ERROR] ${details.exceptionAsString()}',
        );
      };

      final uri = Uri.parse(_liveUri);
      final vault = KeychainSecureVaultService();
      final serverKey = TofuCertVerifier.serverKeyFor(uri);
      const profileId = '__live_ui_walkthrough__';

      try {
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          _buildTestAppRoot(
            boundaryKey: boundaryKey,
            initialLocale: _resolveInitialLocale() ?? const Locale('zh'),
          ),
        );
        await _safePumpSettle(tester, steps: 10);

        final rootCtx = tester.element(find.byType(Scaffold).first);
        final connVm = rootCtx.read<ConnectionViewModel>();
        final dashVm = rootCtx.read<DashboardViewModel>();
        final prefsVm = rootCtx.read<AppPreferencesViewModel>();
        final apiCompatVm = rootCtx.read<ApiCompatibilityViewModel>();
        final scrutinyVm = rootCtx.read<ScrutinyViewModel>();

        final profile = NasServerProfile(
          id: profileId,
          name: 'Live Audit NAS',
          lanHost: uri.host,
          lanPort: uri.port,
          useTls: uri.scheme == 'wss',
        );

        // Trust TOFU cert cleanly via ConnectionViewModel
        await vault.removePinnedFingerprint(serverKey);
        var ok = await connVm.connectServer(
          profile: profile,
          username: _liveUser,
          password: _livePass,
          readOnlyMode: _liveReadOnly,
          credentialMode: CredentialPersistenceMode.sessionOnly,
        );
        if (!ok && connVm.pendingCertChallenge != null) {
          ok = await connVm.acceptPendingCertificateAndRetry();
        }
        expect(ok, isTrue, reason: 'Live connect failed: ${connVm.errorMessage}');

        // Wait for live snapshot hydration
        final snapDeadline = DateTime.now().add(const Duration(seconds: 30));
        while (DateTime.now().isBefore(snapDeadline)) {
          await tester.pump(const Duration(milliseconds: 200));
          if (dashVm.snapshot != null && !dashVm.isLoading) break;
        }
        expect(dashVm.snapshot, isNotNull);
        await _safePumpSettle(tester, steps: 10);

        // Wait for API compat inspection
        final compatDeadline = DateTime.now().add(const Duration(seconds: 20));
        while (DateTime.now().isBefore(compatDeadline)) {
          await tester.pump(const Duration(milliseconds: 200));
          if (apiCompatVm.summary.isInspected) break;
        }
        expect(apiCompatVm.summary.incompatibleWriteLocks, isEmpty);

        final isDesktop =
            find.byKey(const Key('desktop_sidebar')).evaluate().isNotEmpty;
        debugPrint(
          '[REAL_DEVICE][LIVE_UI] Hydrated live UI (isDesktop=$isDesktop, '
          'version=${dashVm.snapshot!.systemInfo.version}, '
          'pools=${dashVm.snapshot!.pools.length}, '
          'disks=${dashVm.snapshot!.physicalDisks.length}, '
          'apps=${dashVm.snapshot!.installedApps.length}, '
          'shares=${dashVm.snapshot!.allSmbShares.length}, '
          'vms=${dashVm.snapshot!.vms.length})',
        );

        // Live Scrutiny Layer-2 verification (opt-in via --dart-define=LIVE_SCRUTINY_URL)
        if (_liveScrutinyUrl.isNotEmpty) {
          final linked = await scrutinyVm.saveCustomEndpoint(
            _liveScrutinyUrl,
            installedApps: dashVm.snapshot!.installedApps,
          );
          expect(
            linked.ok,
            isTrue,
            reason: 'Live Scrutiny link failed: ${linked.error ?? scrutinyVm.lastError}',
          );
          // Wait up to 8s for bounded background per-drive detail prefetch to hydrate
          final prefetchDeadline = DateTime.now().add(const Duration(seconds: 8));
          final physDisks = dashVm.snapshot!.physicalDisks;
          while (DateTime.now().isBefore(prefetchDeadline)) {
            await tester.pump(const Duration(milliseconds: 200));
            var matched = 0;
            var hydrated = 0;
            for (final d in physDisks) {
              final s = scrutinyVm.matchSummaryForDisk(deviceName: d.name, disk: d);
              if (s != null) {
                matched++;
                if (scrutinyVm.cachedDetailsFor(s) != null) hydrated++;
              }
            }
            if (matched > 0 && hydrated == matched) break;
          }

          var nvmeChecked = 0;
          var ataAnomalousCount = 0;
          var attentionOrCritCount = 0;
          const evaluator = DiskNativeHealthEvaluator();
          for (final d in physDisks) {
            final s = scrutinyVm.matchSummaryForDisk(deviceName: d.name, disk: d);
            if (s == null) continue;
            final details = scrutinyVm.cachedDetailsFor(s);
            if (details == null) {
              debugPrint(
                '[REAL_DEVICE][LIVE_UI][SCRUTINY_MISS] disk=${d.name} serial=${d.serial} '
                'summaryDev=${s.deviceName} detailKey=${s.detailKey} '
                'loading=${scrutinyVm.isLoadingDetails(s)} err=${scrutinyVm.lastError}',
              );
            }
            expect(
              details,
              isNotNull,
              reason:
                  'Background prefetch must hydrate details without manual tap '
                  '(missing ${d.name}/${s.detailKey})',
            );
            if (s.isNvme) {
              nvmeChecked++;
              expect(
                details!.nvmeAvailableSpare,
                isNot(equals(0)),
                reason:
                    'Healthy NVMe available_spare must not misread transformed_value=0',
              );
            }
            if (details!.anomalousAttributes.isNotEmpty) {
              ataAnomalousCount++;
            }
            final eval = evaluator.evaluate(
              deviceName: d.name,
              disk: d,
              activeAlerts: dashVm.snapshot!.activeAlerts,
              scrutinySummary: s,
              scrutinyDetails: details,
            );
            if (eval.tier != DiskNativeHealthTier.healthy) {
              attentionOrCritCount++;
            }
          }
          expect(scrutinyVm.trackedDriveCount, greaterThan(0));
          expect(
            connVm.activeProfile?.scrutinyBaseUrl,
            isNotNull,
            reason: 'Active profile must retain saved Scrutiny URL immediately',
          );
          debugPrint(
            '[REAL_DEVICE][LIVE_SCRUTINY] Linked & prefetched '
            'tracked=${scrutinyVm.trackedDriveCount}, nvmeChecked=$nvmeChecked, '
            'anomalousDrives=$ataAnomalousCount, nonHealthyBays=$attentionOrCritCount',
          );
        }

        // Verify Desktop Bento Overview cards right on initial overview
        if (isDesktop && dashVm.snapshot!.pools.isNotEmpty) {
          expect(
            find.byKey(const Key('overview_drive_matrix_card')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('overview_workloads_card')),
            findsOneWidget,
          );
        }

        // Capture live production Overview & Storage screenshots into ephemeral SCREENSHOT_DIR
        prefsVm.setThemeMode(ThemeMode.light);
        await _safePumpSettle(tester, steps: 8);
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          isDesktop ? 'live_desktop_overview' : 'live_mobile_overview',
          pixelRatio: isDesktop ? 2.0 : 1.5,
        );
        if (isDesktop) {
          final storageNav = find.byKey(const Key('desktop_nav_item_1'));
          if (storageNav.evaluate().isNotEmpty) {
            await tester.tap(storageNav);
            await _safePumpSettle(tester, steps: 8);
            await _captureBoundaryPng(
              tester,
              binding,
              boundaryKey,
              'live_desktop_storage',
              pixelRatio: 2.0,
            );
            await tester.tap(find.byKey(const Key('desktop_nav_item_0')));
            await _safePumpSettle(tester, steps: 6);
          }
        } else {
          final navDest = find.byType(NavigationDestination);
          if (navDest.evaluate().length >= 2) {
            await tester.tap(navDest.at(1));
            await _safePumpSettle(tester, steps: 8);
            await _captureBoundaryPng(
              tester,
              binding,
              boundaryKey,
              'live_mobile_storage',
              pixelRatio: 1.5,
            );
            await tester.tap(navDest.at(0));
            await _safePumpSettle(tester, steps: 6);
          }
        }

        // Traverse both Simple Mode and Pro Mode across all primary tabs
        for (final proMode in const [false, true]) {
          prefsVm.setProMode(proMode);
          await _safePumpSettle(tester, steps: 8);

          if (isDesktop) {
            for (var idx = 0; idx <= 5; idx++) {
              final nav = find.byKey(Key('desktop_nav_item_$idx'));
              if (nav.evaluate().isNotEmpty) {
                await tester.tap(nav);
                await _safePumpSettle(tester, steps: 8);
              }
            }
            final virtNav =
                find.byKey(const Key('desktop_nav_item_virtualization'));
            if (virtNav.evaluate().isNotEmpty) {
              await tester.tap(virtNav);
              await _safePumpSettle(tester, steps: 8);
            }
            // Open System Ops 4-group tabs in Pro Mode
            if (proMode) {
              // Verify live Global Jobs & Alerts drawers on real TrueNAS
              final jobsBtn = find.byKey(const Key('global_jobs_drawer_btn'));
              if (jobsBtn.evaluate().isNotEmpty) {
                await tester.tap(jobsBtn);
                await _pumpUntilFound(
                  tester,
                  find.byKey(const Key('global_jobs_drawer_body')),
                );
                await _safePumpSettle(tester, steps: 5);
                await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
                await _safePumpSettle(tester, steps: 5);
              }
              final alertsBtn =
                  find.byKey(const Key('global_alerts_drawer_btn'));
              if (alertsBtn.evaluate().isNotEmpty) {
                await tester.tap(alertsBtn);
                await _pumpUntilFound(
                  tester,
                  find.byKey(const Key('global_alerts_drawer_body')),
                );
                await _safePumpSettle(tester, steps: 5);
                await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
                await _safePumpSettle(tester, steps: 5);
              }

              // Verify Ctrl+K live asset search with keyboard navigation
              final cmdBtn =
                  find.byKey(const Key('desktop_command_palette_btn'));
              if (cmdBtn.evaluate().isNotEmpty) {
                await tester.tap(cmdBtn);
                await _pumpUntilFound(
                  tester,
                  find.byKey(const Key('command_palette_dialog')),
                );
                await _safePumpSettle(tester, steps: 5);
                final searchField = find.descendant(
                  of: find.byKey(const Key('command_palette_dialog')),
                  matching: find.byType(TextField),
                );
                if (searchField.evaluate().isNotEmpty &&
                    dashVm.snapshot!.pools.isNotEmpty) {
                  await tester.enterText(
                    searchField.first,
                    dashVm.snapshot!.pools.first.dto.name,
                  );
                  await _safePumpSettle(tester, steps: 5);
                }
                await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
                await _safePumpSettle(tester, steps: 3);
                Navigator.of(
                  tester.element(
                    find.byKey(const Key('command_palette_dialog')),
                  ),
                ).pop();
                await _safePumpSettle(tester, steps: 5);
              }

              // On TrueNAS 27.0+, verify dedicated LXC & WebShare/Native S3 UI surfaces
              if (connVm.repository.capabilities.supportsLxcContainers) {
                if (virtNav.evaluate().isNotEmpty) {
                  await tester.tap(virtNav);
                  await _safePumpSettle(tester, steps: 8);
                  expect(
                    find.byKey(const Key('lxc_containers_section')),
                    findsOneWidget,
                    reason:
                        'TrueNAS 27.0+ Virtualization page must render LXC section',
                  );
                }
              }
              if (connVm.repository.capabilities.supportsWebShare ||
                  connVm.repository.capabilities.supportsNativeS3) {
                await tester.tap(find.byKey(const Key('desktop_nav_item_2')));
                await _safePumpSettle(tester, steps: 8);
                if (connVm.repository.capabilities.supportsWebShare) {
                  final scrollable = find.byType(Scrollable);
                  if (scrollable.evaluate().isNotEmpty &&
                      find.byKey(const Key('webshare_card')).evaluate().isEmpty) {
                    await tester.scrollUntilVisible(
                      find.byKey(const Key('webshare_card')),
                      300,
                      scrollable: scrollable.last,
                    );
                    await _safePumpSettle(tester, steps: 4);
                  }
                  expect(
                    find.byKey(const Key('webshare_card')),
                    findsOneWidget,
                  );
                }
                final tabSelector =
                    find.byKey(const Key('desktop_spaces_tab_selector'));
                if (connVm.repository.capabilities.supportsNativeS3 &&
                    tabSelector.evaluate().isNotEmpty) {
                  final protLabels = find.descendant(
                    of: tabSelector,
                    matching: find.byType(Text),
                  );
                  if (protLabels.evaluate().length >= 2) {
                    await tester.tap(protLabels.at(1));
                    await _safePumpSettle(tester, steps: 8);
                    final scrollable = find.byType(Scrollable);
                    if (scrollable.evaluate().isNotEmpty &&
                        find
                            .byKey(const Key('native_s3_section'))
                            .evaluate()
                            .isEmpty) {
                      await tester.scrollUntilVisible(
                        find.byKey(const Key('native_s3_section')),
                        300,
                        scrollable: scrollable.last,
                      );
                      await _safePumpSettle(tester, steps: 4);
                    }
                    expect(
                      find.byKey(const Key('native_s3_section')),
                      findsOneWidget,
                    );
                  }
                }
              }

              await tester.tap(find.byKey(const Key('desktop_nav_item_4')));
              await _safePumpSettle(tester, steps: 6);
              for (final tabKey in const [
                'system_nav_notifications',
                'system_nav_audit',
                'system_nav_security',
                'system_nav_network',
                'system_nav_services',
                'system_nav_automation',
                'system_nav_general',
              ]) {
                final item = find.byKey(Key(tabKey));
                if (item.evaluate().isNotEmpty) {
                  await tester.tap(item);
                  await _safePumpSettle(tester, steps: 6);
                }
              }
            }
          } else {
            final navDestinations = find.byType(NavigationDestination);
            expect(navDestinations, findsNWidgets(5));
            for (var idx = 0; idx < 5; idx++) {
              await tester.tap(navDestinations.at(idx));
              await _safePumpSettle(tester, steps: 8);
            }
            if (proMode) {
              // Verify Mobile swipeable sub-tabs across Storage, Spaces & Apps
              await tester.tap(navDestinations.at(1));
              await _safePumpSettle(tester, steps: 6);
              if (find.byKey(const Key('mobile_storage_swipe_pages')).evaluate().isNotEmpty) {
                await tester.drag(
                  find.byKey(const Key('mobile_storage_swipe_pages')),
                  const Offset(-280, 0),
                );
                await _safePumpSettle(tester, steps: 6);
                await tester.drag(
                  find.byKey(const Key('mobile_storage_swipe_pages')),
                  const Offset(280, 0),
                );
                await _safePumpSettle(tester, steps: 6);
              }
              await tester.tap(navDestinations.at(2));
              await _safePumpSettle(tester, steps: 6);
              if (find.byKey(const Key('mobile_spaces_swipe_pages')).evaluate().isNotEmpty) {
                await tester.drag(
                  find.byKey(const Key('mobile_spaces_swipe_pages')),
                  const Offset(-280, 0),
                );
                await _safePumpSettle(tester, steps: 6);
                await tester.drag(
                  find.byKey(const Key('mobile_spaces_swipe_pages')),
                  const Offset(280, 0),
                );
                await _safePumpSettle(tester, steps: 6);
              }
              await tester.tap(navDestinations.at(3));
              await _safePumpSettle(tester, steps: 6);
              if (dashVm.snapshot!.installedApps.length >= 4) {
                expect(
                  find.byKey(const Key('installed_apps_search_field')),
                  findsOneWidget,
                );
              }
              if (find.byKey(const Key('mobile_apps_swipe_pages')).evaluate().isNotEmpty) {
                await tester.drag(
                  find.byKey(const Key('mobile_apps_swipe_pages')),
                  const Offset(-280, 0),
                );
                await _safePumpSettle(tester, steps: 6);
                await tester.drag(
                  find.byKey(const Key('mobile_apps_swipe_pages')),
                  const Offset(280, 0),
                );
                await _safePumpSettle(tester, steps: 6);
              }

              // Verify Mobile Global Jobs/Alerts drawers on live TrueNAS
              final jobsBtn = find.byKey(const Key('global_jobs_drawer_btn'));
              if (jobsBtn.evaluate().isNotEmpty) {
                await tester.tap(jobsBtn);
                await _pumpUntilFound(
                  tester,
                  find.byKey(const Key('global_jobs_drawer_body')),
                );
                await _safePumpSettle(tester, steps: 5);
                await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
                await _safePumpSettle(tester, steps: 5);
              }
              final alertsBtn =
                  find.byKey(const Key('global_alerts_drawer_btn'));
              if (alertsBtn.evaluate().isNotEmpty) {
                await tester.tap(alertsBtn);
                await _pumpUntilFound(
                  tester,
                  find.byKey(const Key('global_alerts_drawer_body')),
                );
                await _safePumpSettle(tester, steps: 5);
                await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
                await _safePumpSettle(tester, steps: 5);
              }
            }
          }
        }

        // Full-admin real-device operational semantics verification:
        // 1. Local Read-Only Lock toggle with ZERO cache flicker (+ 27.0 server downgrade & transparent re-auth!)
        // 2. Live ZFS Snapshot create + independent RPC query + delete
        // 3. Edit saved server profile persisted in real OS Keychain/Keystore
        if (!_liveReadOnly &&
            connVm.repository.accessMode == SessionAccessMode.fullAdmin) {
          final snapBeforeLock = dashVm.snapshot;
          expect(snapBeforeLock, isNotNull);

          final lockedOk = await connVm.setClientReadOnly(true);
          await _safePumpSettle(tester, steps: 6);
          expect(lockedOk, isTrue);
          expect(connVm.isReadOnlySession, isTrue);
          expect(
            dashVm.snapshot,
            isNotNull,
            reason:
                'Toggling local read-only lock must NOT drop cached snapshot',
          );
          if (connVm.repository.capabilities.supportsPrivilegeBecomeReadOnly) {
            expect(
              connVm.repository.isServerDowngradedReadOnly,
              isTrue,
              reason:
                  'TrueNAS 27.0+ local read-only lock must invoke server-side privilege.become_readonly',
            );
          }

          final unlockedOk = await connVm.setClientReadOnly(false);
          await _safePumpSettle(tester, steps: 10);
          expect(
            unlockedOk,
            isTrue,
            reason:
                'Unlocking local read-only lock failed (err=${connVm.errorMessage})',
          );
          expect(connVm.isReadOnlySession, isFalse);
          expect(dashVm.snapshot, isNotNull);
          debugPrint(
            '[REAL_DEVICE][LIVE_UI] Read-only lock toggle round-trip OK '
            '(supportsBecomeRO=${connVm.repository.capabilities.supportsPrivilegeBecomeReadOnly})',
          );

          // Live ZFS Snapshot create -> verify -> delete via Repository
          if (dashVm.snapshot!.pools.isNotEmpty) {
            final poolName = dashVm.snapshot!.pools.first.dto.name;
            final snapTag =
                'pd_realdev_${DateTime.now().millisecondsSinceEpoch}';
            final createdSnap = await dashVm.createManualSnapshot(
              dataset: poolName,
              name: snapTag,
            );
            expect(createdSnap.id, contains(snapTag));
            final tmAfterCreate =
                await dashVm.fetchDatasetTimeMachine(poolName);
            expect(
              tmAfterCreate.snapshots.any((s) => s.id == createdSnap.id),
              isTrue,
              reason: 'Created snapshot must be verified via independent RPC',
            );
            await dashVm.deleteSnapshot(createdSnap.id);
            final tmAfterDelete =
                await dashVm.fetchDatasetTimeMachine(poolName);
            expect(
              tmAfterDelete.snapshots.any((s) => s.id == createdSnap.id),
              isFalse,
              reason: 'Deleted snapshot must be absent via independent RPC',
            );
            debugPrint(
              '[REAL_DEVICE][LIVE_UI] Live ZFS snapshot create/verify/delete OK ($poolName@$snapTag)',
            );
          }

          // Edit saved server profile round-trip in real OS Keychain/Keystore
          final edited = await connVm.updateSavedProfile(
            original: profile,
            name: 'Live Audit NAS Edited',
            lanHost: profile.lanHost,
            lanPort: profile.lanPort,
            useTls: profile.useTls,
            defaultReadOnly: false,
            username: _liveUser,
          );
          expect(edited.name, 'Live Audit NAS Edited');
          debugPrint('[REAL_DEVICE][LIVE_UI] Edit saved profile round-trip OK');
        }

        // Background pause -> resume recovery verification (canonical Flutter lifecycle sequence)
        if (_liveBgResume) {
          debugPrint('[REAL_DEVICE][LIVE_UI] Testing background pause -> resume...');
          binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
          // Do not call tester.pump() while paused: LiveTestWidgetsFlutterBinding
          // suspends vsync frames during AppLifecycleState.paused.
          await Future<void>.delayed(const Duration(seconds: 3));
          binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await _safePumpSettle(tester, steps: 16);
          expect(
            connVm.isConnected,
            isTrue,
            reason:
                'Session must stay connected or recover cleanly after pause -> resume (phase=${connVm.sessionPhase}, err=${connVm.errorMessage})',
          );
          expect(dashVm.snapshot, isNotNull);
          if (_liveScrutinyUrl.isNotEmpty) {
            expect(
              connVm.activeProfile?.scrutinyBaseUrl,
              isNotNull,
              reason:
                  'Background pause -> resume reconnect must preserve persisted Scrutiny URL',
            );
          }
          debugPrint(
            '[REAL_DEVICE][LIVE_UI] Background resume OK (phase=${connVm.sessionPhase}, connected=${connVm.isConnected}, scrutinyRetained=${connVm.activeProfile?.scrutinyBaseUrl != null})',
          );
        }

        // Verify disconnect -> reconnect with stale profile still retains saved Scrutiny URL
        if (_liveScrutinyUrl.isNotEmpty) {
          await connVm.disconnect();
          await _safePumpSettle(tester, steps: 5);
          var reOk = await connVm.connectServer(
            profile: profile, // stale profile without scrutinyBaseUrl!
            username: _liveUser,
            password: _livePass,
            readOnlyMode: _liveReadOnly,
            credentialMode: CredentialPersistenceMode.sessionOnly,
          );
          if (!reOk && connVm.pendingCertChallenge != null) {
            reOk = await connVm.acceptPendingCertificateAndRetry();
          }
          expect(reOk, isTrue, reason: 'Reconnect failed: ${connVm.errorMessage}');
          await _safePumpSettle(tester, steps: 8);
          expect(
            connVm.activeProfile?.scrutinyBaseUrl,
            isNotNull,
            reason:
                'Reconnect passing stale profile must merge persisted Scrutiny URL from vault',
          );
          debugPrint(
            '[REAL_DEVICE][LIVE_SCRUTINY] Disconnect -> stale-profile reconnect retained Scrutiny URL OK!',
          );
        }

        await connVm.disconnect();
        await _safePumpSettle(tester, steps: 5);

        expect(
          recordedErrors,
          isEmpty,
          reason:
              'Live UI walkthrough produced FlutterErrors: ${recordedErrors.map((e) => e.exceptionAsString()).join('\n')}',
        );
      } finally {
        FlutterError.onError = prevOnError;
        await vault.removePinnedFingerprint(serverKey);
        await vault.deleteProfile(profileId);
      }
    },
    skip: !_liveRunUi || _liveUri.isEmpty || _liveUser.isEmpty || _livePass.isEmpty,
  );
}
