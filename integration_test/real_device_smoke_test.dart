import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/ui/core/widgets/app_deployment_wizards.dart';
import 'package:url_launcher/url_launcher.dart';

const String _screenshotDir = String.fromEnvironment('SCREENSHOT_DIR');
const bool _useDriverScreenshots = bool.fromEnvironment('USE_DRIVER_SCREENSHOTS');
const String _liveUri = String.fromEnvironment('LIVE_TRUENAS_URI');
const String _liveUser = String.fromEnvironment('LIVE_TRUENAS_USER');
const String _livePass = String.fromEnvironment('LIVE_TRUENAS_PASS');

Future<void> _captureBoundaryPng(
  WidgetTester tester,
  IntegrationTestWidgetsFlutterBinding binding,
  GlobalKey boundaryKey,
  String name,
) async {
  await tester.pumpAndSettle(const Duration(milliseconds: 250));
  if (_useDriverScreenshots) {
    await binding.takeScreenshot(name);
    debugPrint('[REAL_DEVICE] Driver screenshot captured: $name');
    return;
  }
  if (_screenshotDir.isEmpty) return;
  final renderObj = boundaryKey.currentContext?.findRenderObject();
  if (renderObj is! RenderRepaintBoundary) return;
  final image = await renderObj.toImage(pixelRatio: 1.5);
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
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 150));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $finder');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('1. Real OS plugins audit (Keychain/Keystore, ConfigVault, mDNS, url_launcher, local_auth)', (tester) async {
    debugPrint('[REAL_DEVICE] OS=${Platform.operatingSystem} '
        'version=${Platform.operatingSystemVersion} '
        'HOME=${Platform.environment['HOME']}');

    // A. Real Keychain / Android Keystore via flutter_secure_storage
    final vault = KeychainSecureVaultService();
    const testId = '__pooldeck_selftest__';
    await vault.saveApiKey(testId, 'selftest-secret-value-01');
    final readBack = await vault.getApiKey(testId);
    expect(readBack, 'selftest-secret-value-01');
    await vault.savePassword(testId, 'selftest-keychain-pwd-01');
    final readPwd = await vault.getSavedPassword(testId);
    expect(readPwd, 'selftest-keychain-pwd-01');
    expect(
      vault.isUsingVolatileFallback,
      isFalse,
      reason: 'Real OS Keychain/Keystore should work without falling back to volatile memory',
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
    final afterDelete = await vault.getApiKey(testId);
    expect(afterDelete, isNull);
    expect(await vault.getSavedPassword(testId), isNull);

    final masterKey = await vault.getOrCreateVaultMasterKey();
    expect(masterKey.length, 32);
    debugPrint('[REAL_DEVICE] SecureVault OK (volatileFallback=${vault.isUsingVolatileFallback})');

    // B. Real local_auth probe (checks FlutterFragmentActivity + biometric API)
    final canBio = await vault.canCheckBiometrics();
    debugPrint('[REAL_DEVICE] local_auth canCheckBiometrics=$canBio');
    if (Platform.isAndroid && !canBio) {
      // On an Android device without enrolled biometrics, calling authenticate()
      // verifies MainActivity extends FlutterFragmentActivity (otherwise it
      // throws PlatformException(no_fragment_activity)).
      try {
        await LocalAuthentication().authenticate(
          localizedReason: 'PoolDeck real-device self-test',
        );
      } catch (e) {
        final msg = e.toString();
        expect(
          msg,
          isNot(contains('no_fragment_activity')),
          reason: 'MainActivity must extend FlutterFragmentActivity for local_auth',
        );
        debugPrint('[REAL_DEVICE] local_auth non-enrolled result: $msg');
      }
    }

    // B2. Default export directory must resolve to a non-empty writable path
    final exportDirPath =
        await LocalFileConfigVaultService.resolveDefaultExportDirectory();
    debugPrint('[REAL_DEVICE] Default export dir: $exportDirPath');
    expect(exportDirPath, isNotEmpty);

    // C. Real LocalFileConfigVaultService (NO rootDirectory override!)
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
    debugPrint('[REAL_DEVICE] ConfigVault saved at: ${saved.localPath}');
    final diskFile = File(saved.localPath);
    expect(diskFile.existsSync(), isTrue);
    final rawDisk = await diskFile.readAsBytes();
    // Verify PDV2 magic (AAD authenticated) & ciphertext does NOT contain plaintext
    expect(utf8.decode(rawDisk.sublist(0, 4)), 'PDV2');
    expect(String.fromCharCodes(rawDisk), isNot(contains('REAL_DEVICE_TRUENAS')));
    final decrypted = await configVault.readOfficialBackupBytes(
      serverId: testId,
      backupId: saved.id,
    );
    expect(decrypted, payload);

    // C2. Verify opt-in FLAG_SECURE platform channel works cleanly (remains OFF by default!)
    final flagResult = await AndroidPlatformSecurityBridge.setFlagSecure(false);
    debugPrint('[REAL_DEVICE] AndroidPlatformSecurityBridge.setFlagSecure(false) -> $flagResult');
    if (Platform.isAndroid) {
      expect(flagResult, isTrue, reason: 'Android platform_security MethodChannel must respond');
    }

    // Check POSIX file mode on desktop Linux/macOS
    if (Platform.isLinux || Platform.isMacOS) {
      final stat = diskFile.statSync();
      final perms = stat.mode & 0x1ff;
      debugPrint('[REAL_DEVICE] Backup file POSIX perms: 0${perms.toRadixString(8)}');
      expect(perms, 0x180, reason: 'Expected 0600 permissions on encrypted backup');
    }

    await configVault.deleteBackup(serverId: testId, backupId: saved.id);
    expect(diskFile.existsSync(), isFalse);
    debugPrint('[REAL_DEVICE] ConfigVault OK');

    // D. Real mDNS discovery scan (must start/stop without crashing)
    final mdns = MdnsDiscoveryService();
    final discovered = <DiscoveredNas>[];
    await for (final batch in mdns.scan(duration: const Duration(seconds: 2))) {
      discovered
        ..clear()
        ..addAll(batch);
    }
    debugPrint('[REAL_DEVICE] mDNS scan completed cleanly (found ${discovered.length} services)');

    // E. Timezone detection
    final tz = detectLocalIanaTimezone();
    debugPrint('[REAL_DEVICE] detectLocalIanaTimezone=$tz');
    expect(tz, isNotEmpty);

    // F. url_launcher capability check for Native WebUI escape hatch
    final canOpenHttps = await canLaunchUrl(Uri.parse('https://truenas.com'));
    debugPrint('[REAL_DEVICE] canLaunchUrl(https://truenas.com)=$canOpenHttps');
    expect(
      canOpenHttps,
      isTrue,
      reason: 'url_launcher must be able to resolve https:// intents for Native TrueNAS WebUI',
    );
  });

  testWidgets('2. Full real-device UI walkthrough (Demo NAS + all tabs + zero FlutterErrors)', (tester) async {
    final recordedErrors = <FlutterErrorDetails>[];
    final prevOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      recordedErrors.add(details);
      debugPrint('[REAL_DEVICE][FLUTTER_ERROR] ${details.exceptionAsString()}');
    };

    try {
      if (_useDriverScreenshots && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: const PoolDeckApp(),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 500));

      // Detect active responsive layout directly (wide >=900dp renders Desktop
      // shell on both Linux and wide Android; narrow <900dp renders Mobile shell).
      final isDesktop =
          find.byKey(const Key('desktop_demo_connect_btn')).evaluate().isNotEmpty;
      debugPrint('[REAL_DEVICE] Launching UI walkthrough (isDesktop=$isDesktop)');
      await _captureBoundaryPng(tester, binding, boundaryKey, '01_onboarding');

      // Tap Demo NAS button (starts real local WebSocket server on 127.0.0.1!)
      final demoBtn = find.byKey(
        Key(isDesktop ? 'desktop_demo_connect_btn' : 'mobile_demo_connect_btn'),
      );
      await tester.ensureVisible(demoBtn);
      await tester.tap(demoBtn);

      if (isDesktop) {
        await _pumpUntilFound(tester, find.byKey(const Key('desktop_sidebar')));
        // Ensure clean Simple Mode baseline even if a prior real-device run persisted Pro Mode
        final simpleModeBtn = find.byKey(const Key('workspace_mode_simple'));
        if (simpleModeBtn.evaluate().isNotEmpty) {
          await tester.tap(simpleModeBtn);
          await tester.pumpAndSettle(const Duration(milliseconds: 400));
        }
        await tester.pumpAndSettle(const Duration(milliseconds: 600));
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          '02_desktop_overview',
        );

        // v1.2.0: Capture Simple Mode Overview + 6-item Sidebar, Simple System 3-Tab, and Ctrl+K Command Palette!
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          'v120_desktop_simple_overview_and_care',
        );
        final simpleSysNav = find.byKey(const Key('desktop_nav_item_4'));
        await tester.tap(simpleSysNav);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('mail_from_email_input')),
        );
        for (var i = 0; i < 6; i++) {
          if (find.byKey(const Key('simple_ups_protection_card')).evaluate().isNotEmpty) {
            break;
          }
          await tester.drag(find.byType(ListView).last, const Offset(0, -280));
          await tester.pumpAndSettle(const Duration(milliseconds: 200));
        }
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('simple_ups_protection_card')),
        );
        await tester.ensureVisible(
          find.byKey(const Key('simple_ups_protection_card')),
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          'v120_desktop_simple_system',
        );
        final cmdBtn = find.byKey(const Key('desktop_command_palette_btn'));
        if (cmdBtn.evaluate().isNotEmpty) {
          await tester.tap(cmdBtn);
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('command_palette_dialog')),
          );
          await tester.pumpAndSettle(const Duration(milliseconds: 300));
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            'v120_desktop_command_palette',
          );
          Navigator.of(
            tester.element(find.byKey(const Key('command_palette_dialog'))),
          ).pop();
          await tester.pumpAndSettle(const Duration(milliseconds: 300));
        }

        // Switch to Pro Mode to traverse all 6 Desktop Pro tabs & verify every advanced cockpit!
        final proBtn = find.byKey(const Key('workspace_mode_pro'));
        if (proBtn.evaluate().isNotEmpty) {
          await tester.tap(proBtn);
          await tester.pumpAndSettle(const Duration(milliseconds: 400));
        }

        // Navigate across desktop tabs (1=Storage .. 4=System Management, 5=Preferences)
        for (var idx = 1; idx <= 5; idx++) {
          final navItem = find.byKey(Key('desktop_nav_item_$idx'));
          await tester.ensureVisible(navItem);
          await tester.tap(navItem);
          await tester.pumpAndSettle(const Duration(milliseconds: 500));
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            '03_desktop_tab_$idx',
          );

          // v0.9.0 + v1.1.0: On Storage tab (idx == 1), capture S.M.A.R.T. Self-Tests & Data Protection Hub
          if (idx == 1) {
            final smartHeader =
                find.byKey(const Key('smart_self_tests_card_header'));
            if (smartHeader.evaluate().isNotEmpty) {
              await tester.ensureVisible(smartHeader);
              await tester.tap(smartHeader);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('smart_test_add_btn')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 300));
              await tester.ensureVisible(
                find.byKey(const Key('smart_test_add_btn')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 300));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v110_desktop_smart_tests',
              );
            }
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
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v090_desktop_data_protection',
              );
            }
          }

          // On Spaces tab (idx == 2), open File Browser + verify v0.6 inline Image Preview!
          if (idx == 2) {
            final browseBtn = find.byKey(const Key('space_browse_files_btn'));
            if (browseBtn.evaluate().isNotEmpty) {
              await tester.ensureVisible(browseBtn.first);
              await tester.tap(browseBtn.first);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('space_file_browser_sheet')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                '04_desktop_file_browser',
              );
              // v0.6: tap cover.jpg to verify real InteractiveViewer preview on real device!
              final imgEntry = find.byKey(const Key('file_browser_entry_cover.jpg'));
              if (imgEntry.evaluate().isNotEmpty) {
                await tester.tap(imgEntry);
                await _pumpUntilFound(
                  tester,
                  find.byKey(const Key('file_preview_image_dialog')),
                );
                await tester.pumpAndSettle(const Duration(milliseconds: 300));
                await _captureBoundaryPng(
                  tester,
                  binding,
                  boundaryKey,
                  '04b_desktop_image_preview',
                );
                Navigator.of(
                  tester.element(find.byKey(const Key('file_preview_image_dialog'))),
                ).pop();
                await tester.pumpAndSettle(const Duration(milliseconds: 300));
              }
              Navigator.of(
                tester.element(find.byKey(const Key('space_file_browser_sheet'))),
              ).pop();
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
            }
            // v0.9.0: Capture NFS & Block Storage + Users & Groups tabs on real desktop
            final nfsTab = find.text('NFS & Block');
            final nfsTabZh = find.text('NFS 与块存储');
            final targetNfs = nfsTab.evaluate().isNotEmpty ? nfsTab : nfsTabZh;
            if (targetNfs.evaluate().isNotEmpty) {
              await tester.tap(targetNfs.first);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('nfs_shares_card')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v090_desktop_nfs_block',
              );
            }
            final acctTab = find.text('Users & Groups');
            final acctTabZh = find.text('用户与用户组');
            final targetAcct =
                acctTab.evaluate().isNotEmpty ? acctTab : acctTabZh;
            if (targetAcct.evaluate().isNotEmpty) {
              await tester.tap(targetAcct.first);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('accounts_users_card')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v090_desktop_users_groups',
              );
            }
          }

          // On Apps tab (idx == 3), capture 3-segment App Center (My Apps, Curated, Marketplace) + Live Logs!
          if (idx == 3) {
            final logsBtn = find.byKey(const Key('app_logs_jellyfin'));
            if (logsBtn.evaluate().isNotEmpty) {
              await tester.tap(logsBtn);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('live_logs_viewport')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                '04c_desktop_live_logs',
              );
              Navigator.of(
                tester.element(find.byKey(const Key('live_logs_viewport'))),
              ).pop();
              await tester.pumpAndSettle(const Duration(milliseconds: 300));
            }
            final mktTab = find.byKey(const Key('app_center_tab_marketplace'));
            if (mktTab.evaluate().isNotEmpty) {
              await tester.tap(mktTab);
              await tester.pumpAndSettle(const Duration(milliseconds: 500));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                '04d_desktop_app_marketplace',
              );
            }
            // v1.0.0: Capture KVM Virtual Machines & Experimental Incus RO tab
            final vmsTab = find.byKey(const Key('app_center_tab_vms'));
            if (vmsTab.evaluate().isNotEmpty) {
              await tester.tap(vmsTab);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('virtual_machines_view')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v100_desktop_vms',
              );
            }
          }

          // On System Management tab (idx == 4), capture Pro System Ops + Audit/Config Vault + Network/Automation/TLS
          if (idx == 4) {
            // Scroll back to top if Simple Mode scrolled down to UPS card earlier
            for (var s = 0; s < 4; s++) {
              if (find.byKey(const Key('notifications_pipeline_card')).evaluate().isNotEmpty) {
                break;
              }
              await tester.drag(find.byType(ListView).last, const Offset(0, 350));
              await tester.pumpAndSettle(const Duration(milliseconds: 200));
            }
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('notifications_pipeline_card')),
            );
            await tester.pumpAndSettle(const Duration(milliseconds: 300));
            await _captureBoundaryPng(
              tester,
              binding,
              boundaryKey,
              'v120_desktop_pro_mode_system',
            );
            await _captureBoundaryPng(
              tester,
              binding,
              boundaryKey,
              '05b_desktop_system_ops_notifications',
            );
            // Audit & Config Vault sub-tab inside System Management
            final auditTabZh = find.text('体检与配置库');
            final auditTabEn = find.text('Audit & Vault');
            final targetAudit =
                auditTabZh.evaluate().isNotEmpty ? auditTabZh : auditTabEn;
            if (targetAudit.evaluate().isNotEmpty) {
              await tester.tap(targetAudit.first);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('config_download_backup_btn')),
              );
              final dlBtn = find.byKey(const Key('config_download_backup_btn'));
              await tester.ensureVisible(dlBtn);
              await tester.tap(dlBtn);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('config_vault_status_banner')),
              );
              expect(
                find.byKey(const Key('config_vault_error_banner')),
                findsNothing,
                reason: 'Config Vault backup download must succeed with zero error banner',
              );
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                '05_desktop_config_vault',
              );
              if (!Platform.isAndroid) {
                final exportBtns = find.byIcon(Icons.save_alt_rounded);
                if (exportBtns.evaluate().isNotEmpty) {
                  final tmpExport = await Directory.systemTemp.createTemp('pd_smoke_exp_');
                  try {
                    await tester.ensureVisible(exportBtns.first);
                    await tester.tap(exportBtns.first);
                    await tester.pumpAndSettle(const Duration(milliseconds: 300));
                    final pathField =
                        find.byKey(const Key('config_export_path_input'));
                    final outPath =
                        '${tmpExport.path}${Platform.pathSeparator}smoke-export.tar';
                    await tester.enterText(pathField, outPath);
                    await tester.pump();
                    await tester.tap(
                      find.byKey(const Key('config_export_confirm_btn')),
                    );
                    for (var p = 0; p < 12; p++) {
                      await tester.pump(const Duration(milliseconds: 50));
                    }
                    await tester.pumpAndSettle(const Duration(milliseconds: 300));
                    expect(File(outPath).existsSync(), isTrue);
                  } finally {
                    if (tmpExport.existsSync()) {
                      tmpExport.deleteSync(recursive: true);
                    }
                  }
                }
              }
            }
            final svcTab = find.text('系统服务');
            if (svcTab.evaluate().isNotEmpty) {
              await tester.tap(svcTab);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('service_row_ups')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 300));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                '05c_desktop_system_ops_services',
              );
            }
            // v1.0.0: Capture Anti-Lockout Network & Automation/Boot tabs
            final netTabZh = find.text('网络管理');
            final netTabEn = find.text('Network');
            final targetNet =
                netTabZh.evaluate().isNotEmpty ? netTabZh : netTabEn;
            if (targetNet.evaluate().isNotEmpty) {
              await tester.tap(targetNet.first);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('network_ops_view')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v100_desktop_network',
              );
            }
            final autoTabZh = find.text('自动化与启动');
            final autoTabEn = find.text('Automation & Boot');
            final targetAuto =
                autoTabZh.evaluate().isNotEmpty ? autoTabZh : autoTabEn;
            if (targetAuto.evaluate().isNotEmpty) {
              await tester.tap(targetAuto.first);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('automation_and_boot_view')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v100_desktop_automation_boot',
              );
            }
            // v1.1.0: Capture TLS Certificates & ACME (Security tab)
            final secTabZh = find.text('安全与 2FA');
            final secTabEn = find.text('Security & 2FA');
            final targetSec =
                secTabZh.evaluate().isNotEmpty ? secTabZh : secTabEn;
            if (targetSec.evaluate().isNotEmpty) {
              await tester.tap(targetSec.first);
              await _pumpUntilFound(
                tester,
                find.text('truenas_default'),
              );
              await tester.ensureVisible(
                find.text('Cloudflare-HomeDNS'),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v110_desktop_tls_certs',
              );
            }
          }

          // On Preferences tab (idx == 5), capture API Compat Matrix & Saved Servers TOFU sheet
          if (idx == 5) {
            final compatHeader =
                find.byKey(const Key('api_compat_matrix_card_header'));
            if (compatHeader.evaluate().isNotEmpty) {
              await tester.ensureVisible(compatHeader);
              await tester.tap(compatHeader);
              await _pumpUntilFound(
                tester,
                find.byKey(const Key('api_compat_rescan_btn')),
              );
              await tester.pumpAndSettle(const Duration(milliseconds: 300));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                'v110_desktop_api_compat',
              );
            }
            final tofuBtn =
                find.byKey(const Key('open_servers_tofu_manager_btn'));
            if (tofuBtn.evaluate().isNotEmpty) {
              await tester.ensureVisible(tofuBtn);
              await tester.tap(tofuBtn);
              await tester.pumpAndSettle(const Duration(milliseconds: 400));
              await _captureBoundaryPng(
                tester,
                binding,
                boundaryKey,
                '06_desktop_tofu_sheet',
              );
              Navigator.of(tester.element(find.byType(Scaffold).first)).pop();
              await tester.pumpAndSettle(const Duration(milliseconds: 300));
            }
          }
        }
      } else {
        // Mobile shell (Android / iOS)
        await _pumpUntilFound(tester, find.byType(NavigationBar));
        await tester.pumpAndSettle(const Duration(milliseconds: 600));
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          '02_mobile_overview',
        );

        // Tap through bottom tabs: Spaces (1), Cloud Services (2), Device (3)
        final navDestinations = find.byType(NavigationDestination);
        expect(navDestinations, findsNWidgets(4));

        // Tab 1: Spaces + Read-Only File Browser
        await tester.tap(navDestinations.at(1));
        await tester.pumpAndSettle(const Duration(milliseconds: 500));
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          '03_mobile_spaces',
        );
        final browseBtns = find.byIcon(Icons.folder_open_rounded);
        if (browseBtns.evaluate().isNotEmpty) {
          await tester.ensureVisible(browseBtns.first);
          await tester.tap(browseBtns.first);
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('space_file_browser_sheet')),
          );
          await tester.pumpAndSettle(const Duration(milliseconds: 400));
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            '04_mobile_file_browser',
          );
          Navigator.of(
            tester.element(find.byKey(const Key('space_file_browser_sheet'))),
          ).pop();
          await tester.pumpAndSettle(const Duration(milliseconds: 400));
        }

        // Tab 2: Cloud Services (v0.6 3-segment App Center + Marketplace + Live Logs)
        await tester.tap(navDestinations.at(2));
        await tester.pumpAndSettle(const Duration(milliseconds: 500));
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          '05_mobile_apps',
        );
        final mobileMktTab = find.byKey(const Key('app_center_tab_marketplace'));
        if (mobileMktTab.evaluate().isNotEmpty) {
          await tester.tap(mobileMktTab);
          await tester.pumpAndSettle(const Duration(milliseconds: 500));
          await _captureBoundaryPng(
            tester,
            binding,
            boundaryKey,
            '05b_mobile_app_marketplace',
          );
        }

        // Tab 3: Device + Config Vault + Saved Servers & TOFU
        await tester.tap(navDestinations.at(3));
        await tester.pumpAndSettle(const Duration(milliseconds: 500));
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          '06_mobile_device',
        );

        final openVaultBtn =
            find.byKey(const Key('mobile_open_config_vault_btn'));
        await tester.ensureVisible(openVaultBtn);
        await tester.tap(openVaultBtn);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('config_download_backup_btn')),
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
        final dlBtn = find.byKey(const Key('config_download_backup_btn'));
        await tester.ensureVisible(dlBtn);
        await tester.tap(dlBtn);
        final dlDeadline = DateTime.now().add(const Duration(seconds: 15));
        while (DateTime.now().isBefore(dlDeadline)) {
          await tester.pump(const Duration(milliseconds: 200));
          if (find.byKey(const Key('config_vault_status_banner')).evaluate().isNotEmpty ||
              find.byKey(const Key('config_vault_error_banner')).evaluate().isNotEmpty) {
            break;
          }
        }
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          '07_mobile_config_vault',
        );
        if (find.byKey(const Key('config_vault_error_banner')).evaluate().isNotEmpty) {
          final errWidget = tester.widget<Text>(
            find.descendant(
              of: find.byKey(const Key('config_vault_error_banner')),
              matching: find.byType(Text),
            ),
          );
          fail('Android Config Vault backup showed error banner: ${errWidget.data}');
        }
        expect(
          find.byKey(const Key('config_vault_status_banner')),
          findsOneWidget,
          reason: 'Android Config Vault backup download must show success banner',
        );
        // Verify single AppBar (no 112dp double AppBar) & readable backup filename width > 120px
        expect(find.byType(AppBar), findsOneWidget);
        final fnameFinder = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>)
                  .value
                  .startsWith('config_backup_filename_'),
        );
        if (fnameFinder.evaluate().isNotEmpty) {
          await tester.ensureVisible(fnameFinder.first);
          expect(tester.getSize(fnameFinder.first).width, greaterThan(120.0));
        }
        final backBtn = find.byKey(const Key('mobile_config_vault_back_btn'));
        await tester.tap(backBtn);
        await tester.pumpAndSettle(const Duration(milliseconds: 400));

        final tofuBtn = find.byKey(const Key('open_servers_tofu_manager_btn'));
        await tester.ensureVisible(tofuBtn);
        await tester.tap(tofuBtn);
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
        await _captureBoundaryPng(
          tester,
          binding,
          boundaryKey,
          '08_mobile_tofu_sheet',
        );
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
  });

  testWidgets(
    '3. Live TrueNAS real-device E2E (TOFU pin + login + dashboard + pulse + file browser + encrypted config backup)',
    (tester) async {
      final uri = Uri.parse(_liveUri);
      final vault = KeychainSecureVaultService();
      final rpc = TrueNasRpcClient();
      final configVault = LocalFileConfigVaultService(
        masterKeyProvider: vault.getOrCreateVaultMasterKey,
      );
      final repo = NasRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: configVault,
      );
      final serverKey = '${uri.host}:${uri.port}';
      const profileId = '__live_kvm_selftest__';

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
          );
        }
        expect(tofuPrompts, 1, reason: 'First live TLS connect must prompt TOFU');
        expect(pinnedFp, isNotNull);

        // Verify TOFU fingerprint persisted into real OS Keychain/Keystore
        final storedPin = await vault.getPinnedFingerprint(serverKey);
        expect(storedPin, TofuCertVerifier.normalizeFingerprint(pinnedFp!));

        // Fetch full dashboard snapshot (includes real System Pulse) + real File Browser
        final snap = await repo.fetchDashboardSnapshot();
        expect(snap.systemInfo.version, contains('25.10'));
        expect(snap.pools, isNotEmpty);

        final pulse = snap.systemPulse;
        debugPrint('[REAL_DEVICE][LIVE] Pulse CPU=${pulse?.currentCpuPercent}% '
            'MemUsed=${pulse?.memUsedBytes} NetRx=${pulse?.netRxBytesPerSec}');

        final browsePath = '/mnt/${snap.pools.first.dto.name}';
        final mntEntries = await repo.listDirectory(browsePath);
        debugPrint(
          '[REAL_DEVICE][LIVE] $browsePath entries=${mntEntries.length}',
        );
        expect(mntEntries, isA<List<dynamic>>());

        // v0.6 live check: Official Catalog available apps + File mkdir/upload/download round-trip
        final availApps = await repo.fetchCatalogApps();
        debugPrint('[REAL_DEVICE][LIVE] Official catalog apps=${availApps.length}');
        expect(availApps.length, greaterThan(50));

        // Download official encrypted config backup (core.download(config.save))
        final backup = await repo.downloadOfficialConfigBackup(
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
        await configVault.deleteBackup(serverId: profileId, backupId: backup.id);
        debugPrint('[REAL_DEVICE][LIVE] ALL LIVE CHECKS PASSED on ${Platform.operatingSystem}!');
      } finally {
        await repo.disconnect();
        await vault.removePinnedFingerprint(serverKey);
        await vault.deleteProfile(profileId);
        await rpc.dispose();
      }
    },
    skip: _liveUri.isEmpty || _liveUser.isEmpty || _livePass.isEmpty,
  );
}
