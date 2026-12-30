import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/files_and_backup_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/apps/app_update_check_service.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/app_runtime_info.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/app_version_comparator.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:provider/provider.dart';

import '../../tool/arch_guard/check_architecture.dart' as arch_guard;
import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _ExpiredFakeX509Cert implements X509Certificate {
  _ExpiredFakeX509Cert({required this.der});

  @override
  final Uint8List der;

  @override
  String get pem => '';

  @override
  Uint8List get sha1 => Uint8List(20);

  @override
  String get subject => 'CN=truenas.local';

  @override
  String get issuer => 'CN=truenas.local';

  @override
  DateTime get startValidity => DateTime.utc(2022, 1, 1);

  @override
  DateTime get endValidity => DateTime.utc(2024, 1, 1);
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  List<File> allDartFilesIn(String dirPath) {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return const [];
    return dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
  }

  group('Phase 4.3 — Static Security & Platform Manifest Gates (<0.5s)', () {
    test('1. AndroidManifest disables allowBackup & configures extraction rules',
        () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android:allowBackup="false"'));
      expect(
        manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      expect(
        manifest,
        contains('android:fullBackupContent="@xml/backup_rules"'),
      );
      expect(
        File('android/app/src/main/res/xml/data_extraction_rules.xml')
            .existsSync(),
        isTrue,
      );
      expect(
        File('android/app/src/main/res/xml/backup_rules.xml').existsSync(),
        isTrue,
      );
    });

    test('2. Android network_security_config blocks global cleartext traffic',
        () {
      final cfg = File(
        'android/app/src/main/res/xml/network_security_config.xml',
      ).readAsStringSync();
      expect(cfg, contains('<base-config cleartextTrafficPermitted="false">'));
      expect(
        cfg,
        isNot(contains('<base-config cleartextTrafficPermitted="true">')),
      );
      expect(cfg, contains('127.0.0.1'));
      expect(cfg, contains('localhost'));
    });

    test('3. MainActivity extends FlutterFragmentActivity with SAF & FLAG_SECURE',
        () {
      final kt = File(
        'android/app/src/main/kotlin/io/github/beingnoability/pooldeck/MainActivity.kt',
      ).readAsStringSync();
      expect(kt, contains('package io.github.beingnoability.pooldeck'));
      expect(kt, contains('FlutterFragmentActivity()'));
      expect(kt, contains('ACTION_CREATE_DOCUMENT'));
      expect(kt, contains('ACTION_OPEN_DOCUMENT'));
      expect(kt, contains('FLAG_SECURE'));
      expect(
        kt,
        contains('io.github.beingnoability.pooldeck/platform_security'),
      );
      expect(
        Directory('android/app/src/main/kotlin/io/github/pooldeck').existsSync(),
        isFalse,
        reason: 'Legacy io.github.pooldeck Kotlin package tree must be removed',
      );
    });

    test(
        '3b. All platforms & lib/ use unified io.github.beingnoability.pooldeck with zero legacy IDs',
        () {
      const targetFiles = [
        'android/app/build.gradle.kts',
        'android/app/proguard-rules.pro',
        'android/app/src/main/kotlin/io/github/beingnoability/pooldeck/MainActivity.kt',
        'lib/data/services/os_bridge/android_saf_export_bridge.dart',
        'linux/CMakeLists.txt',
        'macos/Runner/Configs/AppInfo.xcconfig',
        'macos/Runner.xcodeproj/project.pbxproj',
        'ios/Runner.xcodeproj/project.pbxproj',
        'windows/runner/Runner.rc',
      ];
      for (final path in targetFiles) {
        final content = File(path).readAsStringSync();
        expect(
          content,
          isNot(contains('io.github.pooldeck.pooldeck')),
          reason: 'Legacy package ID still present in $path',
        );
        expect(
          content,
          isNot(contains('io.github.pooldeck/')),
          reason: 'Legacy channel ID still present in $path',
        );
      }

      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains(r'android:label="${appName}"'));
      expect(
        manifest,
        contains('android:enableOnBackInvokedCallback="true"'),
      );

      final adaptiveIcon = File(
        'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
      ).readAsStringSync();
      expect(
        adaptiveIcon,
        contains('<monochrome android:drawable="@drawable/ic_launcher_monochrome" />'),
      );
      expect(
        File('android/app/src/main/res/drawable/ic_launcher_monochrome.xml')
            .existsSync(),
        isTrue,
      );

      expect(File('PRIVACY.md').existsSync(), isTrue);
      expect(
        File('lib/ui/mobile/mobile_apps_and_device_pages.dart')
            .readAsStringSync(),
        contains('PoolDeckPrivacyPolicyTile'),
      );
      expect(
        File('lib/ui/desktop/desktop_storage_apps_settings_pages.dart')
            .readAsStringSync(),
        contains('PoolDeckPrivacyPolicyTile'),
      );
    });

    test('4. lib/ contains zero unconditional badCertificateCallback bypasses',
        () {
      final badPattern = RegExp(
        r'badCertificateCallback\s*=\s*\([^)]*\)\s*=>\s*true',
      );
      for (final file in allDartFilesIn('lib')) {
        final content = file.readAsStringSync();
        expect(
          badPattern.hasMatch(content),
          isFalse,
          reason: 'Unsafe badCertificateCallback => true in ${file.path}',
        );
      }
    });

    test('5. lib/ never uses unslashed startsWith(_rootPath)', () {
      final unslashed = RegExp(r'startsWith\s*\(\s*_rootPath\s*\)');
      for (final file in allDartFilesIn('lib')) {
        final content = file.readAsStringSync();
        expect(
          unslashed.hasMatch(content),
          isFalse,
          reason:
              'Missing trailing slash on _rootPath prefix check in ${file.path}',
        );
      }
    });

    test(
        '6. lib/ never opens AddFamilyMemberDialog or CreateSpaceWizardDialog via untyped showPoolDeckActionSheet<bool>',
        () {
      final untypedPattern = RegExp(
        r'showPoolDeckActionSheet<bool>\s*\([\s\S]{0,220}?(AddFamilyMemberDialog|CreateSpaceWizardDialog)',
      );
      for (final file in allDartFilesIn('lib')) {
        final content = file.readAsStringSync();
        expect(
          untypedPattern.hasMatch(content),
          isFalse,
          reason: 'Untyped showPoolDeckActionSheet<bool> in ${file.path}',
        );
      }
    });

    test('7. isUsingVolatileFallback is actively consumed in lib/ui/', () {
      var found = false;
      for (final file in allDartFilesIn('lib/ui')) {
        if (file.readAsStringSync().contains('isUsingVolatileFallback')) {
          found = true;
          break;
        }
      }
      expect(
        found,
        isTrue,
        reason: 'isUsingVolatileFallback must be rendered & guarded in lib/ui/',
      );
    });

    test('8. v0.6 external_app_store_service enforces ZIP Slip guard, bomb cap, and 0 default stores', () {
      final src = File('lib/data/services/apps/external_app_store_service.dart')
          .readAsStringSync();
      expect(src, contains('isSafeArchiveEntryPath'));
      expect(src, contains('kMaxDecompressedBytes'));
      expect(src, contains('kMaxDownloadBytes'));
      expect(ExternalAppStoreService.defaultEnabledSources, isEmpty);
    });

    test('9. v0.6 FilesAndBackupRepository.isWithinRootBoundary strictly enforces trailing-slash & traversal bounds', () {
      expect(
        FilesAndBackupRepository.isWithinRootBoundary(
          targetPath: '/mnt/tank/photo/a.jpg',
          rootBoundary: '/mnt/tank/photo',
        ),
        isTrue,
      );
      expect(
        FilesAndBackupRepository.isWithinRootBoundary(
          targetPath: '/mnt/tank/photo2/secret.jpg',
          rootBoundary: '/mnt/tank/photo',
        ),
        isFalse,
      );
      expect(
        FilesAndBackupRepository.isWithinRootBoundary(
          targetPath: '/mnt/tank/photo/../corp/secret.jpg',
          rootBoundary: '/mnt/tank/photo',
        ),
        isFalse,
      );
      expect(
        FilesAndBackupRepository.isWithinRootBoundary(
          targetPath: '/etc/passwd',
          rootBoundary: '/mnt/tank/photo',
        ),
        isFalse,
      );
    });

    test('10. v0.6.1 lib/ contains zero ad-hoc _splitHostPort duplicates (must use EndpointAddress)', () {
      final splitPattern = RegExp(r'\b_splitHostPort\s*\(');
      for (final file in allDartFilesIn('lib')) {
        final content = file.readAsStringSync();
        expect(
          splitPattern.hasMatch(content),
          isFalse,
          reason:
              'Ad-hoc _splitHostPort found in ${file.path}; use EndpointAddress instead.',
        );
      }
    });

    test('11. v0.6.1 all 3 app deployment wizards enforce DatasetWritePolicy & PoolDeckStorageMountPicker', () {
      String readLibraryWithParts(String libraryPath) {
        final mainFile = File(libraryPath);
        final mainSrc = mainFile.readAsStringSync();
        final buf = StringBuffer(mainSrc);
        final partRegex = RegExp(r"^part\s+'([^']+)';", multiLine: true);
        for (final match in partRegex.allMatches(mainSrc)) {
          final rel = match.group(1)!;
          final partFile = File('${mainFile.parent.path}/$rel');
          if (partFile.existsSync()) {
            buf.writeln(partFile.readAsStringSync());
          }
        }
        return buf.toString();
      }

      const wizardPaths = [
        'lib/ui/apps/official_catalog_install_sheet.dart',
        'lib/ui/apps/install_curated_app_dialog.dart',
        'lib/ui/apps/compose_import_and_adapt_sheet.dart',
      ];
      for (final path in wizardPaths) {
        final src = readLibraryWithParts(path);
        expect(
          src,
          contains('DatasetWritePolicy'),
          reason: '$path must delegate storage safety checks to DatasetWritePolicy',
        );
        expect(
          src,
          contains('PoolDeckStorageMountPicker'),
          reason: '$path must render protected-aware PoolDeckStorageMountPicker',
        );
      }
      final repoSrc =
          readLibraryWithParts('lib/data/repositories/storage_and_spaces_repository.dart');
      expect(
        repoSrc,
        contains('DatasetWritePolicy.assertAclPathsAllowed'),
        reason: 'StorageAndSpacesRepository must hard-gate ACL mutations via DatasetWritePolicy',
      );
    });

    test(
        '12. v0.7.0 KeychainSecureVaultService refuses password persistence under volatile fallback',
        () async {
      final src =
          File('lib/data/services/os_bridge/secure_vault_service.dart')
              .readAsStringSync();
      expect(
        src,
        contains(
          'OS Keychain is unavailable; refusing to persist password without hardware keychain.',
        ),
      );
      expect(
        src,
        contains(
          'OS Keychain write failed; refusing to persist password in fallback storage.',
        ),
      );

      final volatileVault = InMemorySecureVaultService()
        ..simulateVolatileFallback = true;
      await expectLater(
        volatileVault.savePassword('srv-volatile', 'secret'),
        throwsA(isA<StateError>()),
      );
      expect(await volatileVault.getSavedPassword('srv-volatile'), isNull);
    });

    test(
        '13. v0.7.0 all 7 deep-audit RPC methods are strictly read-only and whitelisted in kReadOnlyAllowedMethods',
        () {
      const deepAuditMethods = <String>[
        'certificate.query',
        'system.general.config',
        'alertservice.query',
        'interface.query',
        'cronjob.query',
        'initshutdownscript.query',
        'sharing.nfs.query',
      ];
      for (final m in deepAuditMethods) {
        expect(
          TrueNasRpcClient.kReadOnlyAllowedMethods.contains(m),
          isTrue,
          reason: '$m must be explicitly whitelisted in kReadOnlyAllowedMethods',
        );
        expect(
          m.endsWith('.query') || m.endsWith('.config'),
          isTrue,
          reason: '$m must be strictly read-only',
        );
      }
    });

    test(
        '14. v0.7.1 app.config & disk thermal RPCs are whitelisted read-only while app.update stays write-locked',
        () {
      const readOnlyTelemetryAndInspect = <String>[
        'app.config',
        'disk.temperature_agg',
        'disk.temperature_alerts',
      ];
      for (final m in readOnlyTelemetryAndInspect) {
        expect(
          TrueNasRpcClient.kReadOnlyAllowedMethods.contains(m),
          isTrue,
          reason: '$m must be allowed in Read-Only Inspection Mode',
        );
      }
      expect(
        TrueNasRpcClient.kReadOnlyAllowedMethods.contains('app.update'),
        isFalse,
        reason: 'app.update mutates apps and must NEVER be in kReadOnlyAllowedMethods',
      );
      final editSheetSrc =
          File('lib/ui/apps/installed_app_edit_sheet.dart')
              .readAsStringSync();
      expect(editSheetSrc, contains('DatasetWritePolicy'));
      expect(editSheetSrc, contains('ComposeAdapterAndLinter'));
      expect(editSheetSrc, contains('PoolDeckActionRunner'));
    });
  });

  group('Phase 4.2 — Runtime Crypto, Volatile Fallback, UNC & Expired Cert TOFU',
      () {
    test(
        'ConfigVault uses PDV2 with AAD, rejects cross-record tamper, rejects plaintext fallback, and blocks volatile encryption',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('pooldeck_sec_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final key = List<int>.generate(32, (i) => i + 11);
      var volatile = false;
      final vault = LocalFileConfigVaultService(
        rootDirectory: tempDir,
        masterKeyProvider: () async => key,
        isVolatileKeyProvider: () => volatile,
      );

      final plaintext = utf8.encode('truenas-secretseed-and-pool-keys-payload');
      final rec = await vault.saveOfficialBackupBytes(
        serverId: 'srv-1',
        hostname: 'nas.local',
        truenasVersion: 'TrueNAS-25.10.7',
        filename: 'truenas-config.tar',
        bytes: plaintext,
        includesSecretSeed: true,
        includesPoolKeys: true,
      );
      expect(rec.isEncrypted, isTrue);

      // Verify PDV2 magic header on disk (not plaintext!)
      final rawOnDisk = await File(rec.localPath).readAsBytes();
      expect(utf8.decode(rawOnDisk.sublist(0, 4)), 'PDV2');
      expect(rawOnDisk, isNot(equals(plaintext)));

      // Legitimate decrypt succeeds
      final decrypted = await vault.readOfficialBackupBytes(
        serverId: 'srv-1',
        backupId: rec.id,
      );
      expect(decrypted, equals(plaintext));

      // Cross-record ciphertext substitution MUST fail MAC verification due to AAD!
      final rec2 = await vault.saveOfficialBackupBytes(
        serverId: 'srv-1',
        hostname: 'nas.local',
        truenasVersion: 'TrueNAS-25.10.7',
        filename: 'truenas-config-2.tar',
        bytes: utf8.encode('other-payload'),
        includesSecretSeed: true,
        includesPoolKeys: true,
      );
      await File(rec2.localPath).writeAsBytes(rawOnDisk, flush: true);
      await expectLater(
        vault.readOfficialBackupBytes(serverId: 'srv-1', backupId: rec2.id),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );

      // Overwriting an encrypted archive with plaintext MUST throw (no silent fallback!)
      await File(rec.localPath).writeAsBytes(utf8.encode('plain-text-tamper'));
      await expectLater(
        vault.readOfficialBackupBytes(serverId: 'srv-1', backupId: rec.id),
        throwsA(isA<StateError>()),
      );

      // Volatile fallback MUST hard-block encrypted backup creation BEFORE calling masterKeyProvider
      var keyProviderCalledWhileVolatile = false;
      final guardedVault = LocalFileConfigVaultService(
        rootDirectory: tempDir,
        masterKeyProvider: () async {
          keyProviderCalledWhileVolatile = true;
          return List<int>.filled(32, 0x42);
        },
        isVolatileKeyProvider: () => true,
      );
      await expectLater(
        guardedVault.saveOfficialBackupBytes(
          serverId: 'srv-1',
          hostname: 'nas.local',
          truenasVersion: 'TrueNAS-25.10.7',
          filename: 'blocked.tar',
          bytes: plaintext,
          includesSecretSeed: true,
          includesPoolKeys: true,
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        keyProviderCalledWhileVolatile,
        isFalse,
        reason: 'Must reject volatile encryption before attempting to load master key.',
      );
      volatile = true;

      // Fail-Closed [SEC-02]: Even plain non-secret DB backups MUST refuse
      // writing an unsigned backups.json while OS Keychain is volatile (UI
      // routes users to direct file download/export instead of bricking vault).
      await expectLater(
        vault.saveOfficialBackupBytes(
          serverId: 'srv-1',
          hostname: 'nas.local',
          truenasVersion: 'TrueNAS-25.10.7',
          filename: 'plain.db',
          bytes: utf8.encode('sqlite-db'),
          includesSecretSeed: false,
          includesPoolKeys: false,
        ),
        throwsA(isA<ConfigVaultKeychainUnavailableException>()),
      );
    });

    test('TofuCertVerifier enforces port defaults, uppercase fingerprint normalization & empty pinned SecurityContext', () {
      expect(
        TofuCertVerifier.serverKeyFor(Uri.parse('wss://NAS.Local/api/current')),
        'nas.local:443',
      );
      expect(
        TofuCertVerifier.serverKeyFor(Uri.parse('https://nas.local/api/summary')),
        'nas.local:443',
      );
      expect(
        TofuCertVerifier.serverKeyFor(Uri.parse('ws://nas.local/api/current')),
        'nas.local:80',
      );
      expect(
        TofuCertVerifier.normalizeFingerprint('  aa:bb:cc:dd  '),
        'AA:BB:CC:DD',
      );
      final verifierCode = File(
        'lib/data/services/transport/tofu_cert_verifier.dart',
      )
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(
        verifierCode,
        contains('HttpClient(context: SecurityContext(withTrustedRoots: false))'),
        reason: 'Pinned TOFU clients must disable OS root CAs so rogue CAs cannot bypass active pins.',
      );
    });

    test('SMB UNC target validator blocks command & path injection payloads',
        () {
      expect(
        OsBridgeService.isValidUncTarget(host: '10.0.0.5', shareName: 'Photos'),
        isTrue,
      );
      expect(
        OsBridgeService.isValidUncTarget(
          host: 'nas.home.lan',
          shareName: 'Family Backup (2026)',
        ),
        isTrue,
      );
      expect(
        OsBridgeService.isValidUncTarget(
          host: '10.0.0.5 & calc.exe',
          shareName: 'Photos',
        ),
        isFalse,
      );
      expect(
        OsBridgeService.isValidUncTarget(
          host: '10.0.0.5',
          shareName: r'Photos\..\..\Windows',
        ),
        isFalse,
      );
      expect(
        OsBridgeService.isValidUncTarget(
          host: '10.0.0.5',
          shareName: 'Photos" /select,C:\\Windows',
        ),
        isFalse,
      );
    });

    testWidgets(
        'Expired TrueNAS built-in self-signed cert still passes TOFU pinning and displays amber notice in TofuTrustDialog',
        (tester) async {
      final expiredX509 = _ExpiredFakeX509Cert(
        der: Uint8List.fromList(utf8.encode('truenas-expired-self-signed-der')),
      );
      const verifier = TofuCertVerifier();
      TofuCertificateInfo? rejectedInfo;

      // 1. First connection (unpinned): rejected with full expired cert metadata
      final unpinnedAllowed = verifier.verifyCallback(
        cert: expiredX509,
        host: 'nas.local',
        port: 443,
        pinnedFingerprint: null,
        onRejected: (info) => rejectedInfo = info,
      );
      expect(unpinnedAllowed, isFalse);
      expect(rejectedInfo, isNotNull);
      expect(rejectedInfo!.endValidity.isBefore(DateTime.now().toUtc()), isTrue);

      // 2. Once user pins the SHA-256 fingerprint, expired built-in cert seamlessly passes TLS
      final pinnedAllowed = verifier.verifyCallback(
        cert: expiredX509,
        host: 'nas.local',
        port: 443,
        pinnedFingerprint: rejectedInfo!.sha256Fingerprint,
        onRejected: (_) => fail('Pinned expired cert should be allowed'),
      );
      expect(pinnedAllowed, isTrue);

      // 3. Verify TofuTrustDialog renders the friendly expired-cert amber notice in ZH
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          theme: PoolDeckTheme.light(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TofuTrustDialog(certificate: rejectedInfo!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tofu_expired_cert_notice')), findsOneWidget);
      expect(find.textContaining('证书已过期提醒'), findsOneWidget);
    });

    test(
        'v0.6.1 SessionRepository hard-blocks filesystem.setacl on protected CorpAD dataset AND nested subdirectory',
        () async {
      final server = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await server.start();
      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final repo = bundle.session;
      addTearDown(() async {
        await repo.disconnect();
        await rpc.dispose();
        await server.stop();
      });

      final profile = NasServerProfile(
        id: 'sec-acl-gate',
        name: 'Demo Sec Gate',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
        isDemo: true,
      );
      await repo.connect(profile: profile, apiKey: '1-demo-pooldeck-key');

      // Layer 2 (before snapshot cache is populated): live NFS4 DENY ACL check blocks it!
      await expectLater(
        () => bundle.storage.grantServiceUidAccessToSpace(
          mountPath: '/mnt/pro-vault/corp-ad',
          uid: 568,
        ),
        throwsA(isA<ProtectedDatasetAclException>()),
      );

      // Layer 1 (after snapshot cache is populated): cached DatasetWritePolicy blocks exact AND nested child path!
      await bundle.snapshot.fetchDashboardSnapshot();
      await expectLater(
        () => bundle.storage.grantServiceUidAccessToSpace(
          mountPath: '/mnt/pro-vault/corp-ad',
          uid: 568,
        ),
        throwsA(isA<ProtectedDatasetAclException>()),
      );
      await expectLater(
        () => bundle.storage.grantServiceUidAccessToSpace(
          mountPath: '/mnt/pro-vault/corp-ad/hr-docs',
          uid: 568,
        ),
        throwsA(isA<ProtectedDatasetAclException>()),
      );

      // Unprotected writable space succeeds cleanly
      await bundle.storage.grantServiceUidAccessToSpace(
        mountPath: '/mnt/tank/photos',
        uid: 568,
      );
    });

    test(
        '15. v0.8.0 Read-Only whitelist strictly excludes ALL mutating/trigger RPCs & secret redactor masks credentials',
        () {
      const forbiddenSuffixes = [
        '.create',
        '.update',
        '.delete',
        '.start',
        '.stop',
        '.restart',
        '.reload',
        '.unlock',
        '.lock',
        '.send',
        '.test',
        '.wipe',
        '.replace',
        '.offline',
        '.rollback',
        '.clone',
        '.reboot',
        '.shutdown',
        '.renew_2fa_secret',
        '.unset_2fa_secret',
        '.ui_restart',
      ];
      for (final method in TrueNasRpcClient.kReadOnlyAllowedMethods) {
        for (final bad in forbiddenSuffixes) {
          expect(
            method.endsWith(bad),
            isFalse,
            reason:
                'Mutating or trigger RPC "$method" must NEVER be in kReadOnlyAllowedMethods!',
          );
        }
      }

      // Verify Dry-Run secret redactor masks every sensitive credential field
      final redacted = SystemOpsRepository.redactSensitivePreview({
        'user': 'alerts@example.com',
        'pass': 'super-secret-smtp-code',
        'attributes': {
          'bot_token': '999999:AAH-real-telegram-token',
          'email': 'admin@example.com',
        },
        'datasets': [
          {'name': 'tank/PrivateVault', 'passphrase': 'my-vault-passphrase'},
          {'name': 'tank/HexVault', 'key': '0123456789abcdef'},
        ],
        'monpwd': 'ups-secret-pw',
      }) as Map<String, dynamic>;

      expect(redacted['user'], 'alerts@example.com');
      expect(redacted['pass'], '••••••');
      expect((redacted['attributes'] as Map)['bot_token'], '••••••');
      expect((redacted['attributes'] as Map)['email'], 'admin@example.com');
      expect(((redacted['datasets'] as List)[0] as Map)['passphrase'], '••••••');
      expect(((redacted['datasets'] as List)[1] as Map)['key'], '••••••');
      expect(redacted['monpwd'], '••••••');
    });

    test(
        '16. v0.9.0 Read-Only whitelist strictly excludes ALL 42 new mutating/trigger/verify/keygen RPCs & masks Cloud/SSH secrets',
        () {
      const v090MutatingOrTriggerMethods = <String>[
        'pool.snapshottask.update',
        'pool.snapshottask.run',
        'cloudsync.credentials.create',
        'cloudsync.credentials.update',
        'cloudsync.credentials.delete',
        'cloudsync.credentials.verify',
        'cloudsync.create',
        'cloudsync.update',
        'cloudsync.delete',
        'cloudsync.sync',
        'cloudsync.abort',
        'cloud_backup.create',
        'cloud_backup.update',
        'cloud_backup.delete',
        'cloud_backup.sync',
        'cloud_backup.abort',
        'replication.create',
        'replication.update',
        'replication.delete',
        'replication.run',
        'keychaincredential.create',
        'keychaincredential.update',
        'keychaincredential.delete',
        'keychaincredential.generate_ssh_key_pair',
        'keychaincredential.remote_ssh_host_key_scan',
        'keychaincredential.setup_ssh_connection',
        'rsynctask.create',
        'rsynctask.update',
        'rsynctask.delete',
        'rsynctask.run',
        'sharing.smb.update',
        'sharing.smb.setacl',
        'sharing.nfs.create',
        'sharing.nfs.update',
        'sharing.nfs.delete',
        'group.create',
        'group.update',
        'group.delete',
        'pool.expand',
        'pool.import_pool',
        'pool.export',
        'pool.attach',
        'pool.upgrade',
      ];
      for (final m in v090MutatingOrTriggerMethods) {
        expect(
          TrueNasRpcClient.kReadOnlyAllowedMethods.contains(m),
          isFalse,
          reason: 'v0.9.0 write/trigger RPC "$m" must NOT be in kReadOnlyAllowedMethods!',
        );
      }

      final redacted = SystemOpsRepository.redactSensitivePreview({
        'provider': {
          'type': 'S3',
          'access_key_id': 'AKIA-PUBLIC-ID',
          'secret_access_key': 'super-secret-s3-key',
          'aws_secret_access_key': 'super-secret-aws-key',
          'application_key': 'b2-app-secret',
        },
        'encryption_password': 'rclone-enc-password',
        'encryption_salt': 'rclone-enc-salt',
        'attributes': {
          'public_key': 'ssh-ed25519 AAAA...',
          'private_key': '-----BEGIN OPENSSH PRIVATE KEY-----',
          'pass_phrase': 'ssh-passphrase',
        },
      }) as Map<String, dynamic>;

      final prov = redacted['provider'] as Map<String, dynamic>;
      expect(prov['access_key_id'], 'AKIA-PUBLIC-ID');
      expect(prov['secret_access_key'], '••••••');
      expect(prov['aws_secret_access_key'], '••••••');
      expect(prov['application_key'], '••••••');
      expect(redacted['encryption_password'], '••••••');
      expect(redacted['encryption_salt'], '••••••');
      final attrs = redacted['attributes'] as Map<String, dynamic>;
      expect(attrs['public_key'], 'ssh-ed25519 AAAA...');
      expect(attrs['private_key'], '••••••');
      expect(attrs['pass_phrase'], '••••••');
    });

    test(
        '17. v1.0.0 Read-Only whitelist isolates all 37 write/privileged RPCs (incl. NETWORK_INTERFACE_WRITE), allows 21 reads, and enforces VM/BootEnv/ConfigUpload red lines',
        () async {
      const v100ReadOnlyMethods = <String>[
        'vm.status',
        'vm.supports_virtualization',
        'vm.get_available_memory',
        'vm.maximum_supported_vcpus',
        'vm.bootloader_options',
        'vm.cpu_model_choices',
        'vm.device.query',
        'vm.device.disk_choices',
        'vm.device.nic_attach_choices',
        'vm.get_display_devices',
        'vm.get_display_web_uri',
        'virt.instance.query',
        'interface.choices',
        'interface.bridge_members_choices',
        'interface.websocket_interface',
        'interface.websocket_local_ip',
        'network.configuration.config',
        'network.general.summary',
        'staticroute.query',
        'boot.environment.query',
        'boot.get_state',
      ];
      expect(v100ReadOnlyMethods.length, 21);
      for (final m in v100ReadOnlyMethods) {
        expect(
          TrueNasRpcClient.kReadOnlyAllowedMethods.contains(m),
          isTrue,
          reason: 'v1.0.0 read-only RPC "$m" must be in kReadOnlyAllowedMethods',
        );
      }

      const v100MutatingMethods = <String>[
        'vm.create',
        'vm.update',
        'vm.delete',
        'vm.start',
        'vm.stop',
        'vm.restart',
        'vm.poweroff',
        'vm.clone',
        'vm.random_mac',
        'vm.device.create',
        'vm.device.update',
        'vm.device.delete',
        'interface.create',
        'interface.update',
        'interface.delete',
        'interface.commit',
        'interface.checkin',
        'interface.rollback',
        // Officially require NETWORK_INTERFACE_WRITE on TrueNAS 25.10.7 & 27.0.0
        // (removed from READONLY_ADMIN whitelist in v1.4.1 official RBAC audit).
        'interface.has_pending_changes',
        'interface.checkin_waiting',
        'network.configuration.update',
        'staticroute.create',
        'staticroute.update',
        'staticroute.delete',
        'cronjob.create',
        'cronjob.update',
        'cronjob.delete',
        'cronjob.run',
        'initshutdownscript.create',
        'initshutdownscript.update',
        'initshutdownscript.delete',
        'boot.environment.activate',
        'boot.environment.clone',
        'boot.environment.destroy',
        'boot.environment.keep',
        'boot.scrub',
        'config.upload',
      ];
      expect(v100MutatingMethods.length, 37);
      for (final m in v100MutatingMethods) {
        expect(
          TrueNasRpcClient.kReadOnlyAllowedMethods.contains(m),
          isFalse,
          reason: 'v1.0.0 write/power/commit/restore RPC "$m" must NEVER be in kReadOnlyAllowedMethods!',
        );
      }

      // Red Line 1: vm.delete plan defaults zvols=false
      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final nasRepo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final virtRepo = VirtualizationRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      final netAutoRepo = NetworkAndAutomationRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      addTearDown(() async {
        await rpc.dispose();
      });

      final deletePlan = virtRepo
          .deleteVmOp(vm: const VirtualMachineDto(id: 7, name: 'TestVM'))
          .toExecutionPlan();
      final deleteParams = deletePlan.steps.first.rpcParamsPreview;
      expect((deleteParams[1] as Map)['zvols'], isFalse);

      // Red Line 2: boot.environment.destroy refuses active, activated, or kept boot envs
      const activeEnv = BootEnvironmentDto(
        id: '25.10.7',
        realname: '25.10.7',
        active: true,
      );
      const nextBootEnv = BootEnvironmentDto(
        id: '25.10.8',
        realname: '25.10.8',
        activated: true,
      );
      const keptEnv = BootEnvironmentDto(
        id: '25.10.6',
        realname: '25.10.6',
        keep: true,
      );
      expect(activeEnv.canSafelyDelete, isFalse);
      expect(nextBootEnv.canSafelyDelete, isFalse);
      expect(keptEnv.canSafelyDelete, isFalse);

      await expectLater(
        () => netAutoRepo.runOperation(
          netAutoRepo.destroyBootEnvOp(env: activeEnv),
        ),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        () => netAutoRepo.runOperation(
          netAutoRepo.destroyBootEnvOp(env: keptEnv),
        ),
        throwsA(isA<StateError>()),
      );

      // Red Line 3: config.upload refuses read-only session
      final server = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await server.start();
      addTearDown(() async {
        await nasRepo.disconnect();
        await server.stop();
      });
      final gate17Bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      final gate17Session = gate17Bundle.session;
      addTearDown(gate17Session.disconnect);
      await gate17Session.connect(
        profile: NasServerProfile(
          id: 'gate17-ro',
          name: 'Gate17 RO',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
        readOnlyMode: true,
      );
      await expectLater(
        () => gate17Bundle.files.uploadOfficialConfigBackup(
          bytes: Uint8List.fromList([1, 2, 3, 4]),
          filename: 'backup.tar',
        ),
        throwsA(isA<ReadOnlySessionException>()),
      );
    });

    test(
        '18. v1.1.0 Read-Only whitelist isolates 6 new write RPCs, SMART command rejects shell injection, transport enforces API schema locks, and TLS active cert cannot be deleted',
        () async {
      const v110ReadOnly = <String>[
        'core.get_methods',
        'certificate.get_instance',
        'certificate.acme_server_choices',
        'system.general.ui_certificate_choices',
        'acme.dns.authenticator.query',
        'acme.dns.authenticator.authenticator_schemas',
      ];
      for (final m in v110ReadOnly) {
        expect(
          TrueNasRpcClient.kReadOnlyAllowedMethods.contains(m),
          isTrue,
          reason: 'v1.1.0 read-only RPC "$m" must be in kReadOnlyAllowedMethods',
        );
      }

      const v110Writes = <String>[
        'certificate.create',
        'certificate.update',
        'certificate.delete',
        'acme.dns.authenticator.create',
        'acme.dns.authenticator.update',
        'acme.dns.authenticator.delete',
      ];
      for (final m in v110Writes) {
        expect(
          TrueNasRpcClient.kReadOnlyAllowedMethods.contains(m),
          isFalse,
          reason: 'v1.1.0 write RPC "$m" must NEVER be in kReadOnlyAllowedMethods!',
        );
      }

      // Red Line 1: SMART command generator rejects shell metacharacters
      const smartUseCase = SmartTestScheduleUseCase();
      for (final badSerial in [
        'WD123;rm -rf /',
        'WD123|cat /etc/shadow',
        r'$(whoami)',
        '`id`',
        'WD 123',
        '../sda',
      ]) {
        expect(
          () => smartUseCase.buildSmartctlCommand(
            mode: SmartTestMode.short,
            scope: SmartTestTargetScope.selectedSerials,
            serials: [badSerial],
          ),
          throwsArgumentError,
          reason: 'Unsafe serial "$badSerial" must be rejected',
        );
      }

      // Red Line 2: Transport layer enforces runtime API schema incompatibility locks
      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      rpc.setIncompatibleLocks({
        'vm.create': ['New required parameter "hypervisor" on TrueNAS-28.0'],
      });
      await expectLater(
        () => rpc.call('vm.create', [{'name': 'test'}]),
        throwsA(isA<ApiSchemaIncompatibleException>()),
      );

      // Red Line 3: ACME tokens are redacted in Dry-Run previews & active TLS cert cannot be deleted
      final redacted = SystemOpsRepository.redactSensitivePreview({
        'name': 'CF-Home',
        'authenticator': 'cloudflare',
        'attributes': {
          'cloudflare_email': 'admin@example.com',
          'api_token': 'cf-secret-token-xyz',
          'cloudflare_api_token': 'cf-secret-2',
          'application_secret': 'ovh-secret',
          'consumer_key': 'ovh-consumer',
        },
      }) as Map<String, dynamic>;
      final attrs = redacted['attributes'] as Map<String, dynamic>;
      expect(attrs['cloudflare_email'], 'admin@example.com');
      expect(attrs['api_token'], '••••••');
      expect(attrs['cloudflare_api_token'], '••••••');
      expect(attrs['application_secret'], '••••••');
      expect(attrs['consumer_key'], '••••••');

      final nasRepo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      final opsRepo = SystemOpsRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      await expectLater(
        () => opsRepo.runOperation(
          opsRepo.security.deleteCertificateOp(
            cert: const TlsCertificateDto(id: 1, name: 'default'),
            activeUiCertificateId: 1,
          ),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test(
        '19. v1.2.0 WorkspaceMode defaults to Simple with workspace_mode persistence, Care Pack emits zero destructive steps & verified 274 contracts, and canonical audit route mapping stays intact',
        () async {
      // 1. Default Simple Mode + workspace_mode persistence (in UiPreferencesStore, NOT Keychain)
      final vault = InMemorySecureVaultService();
      final prefsStore = InMemoryUiPreferencesStore();
      final prefs = AppPreferencesViewModel(
        vaultService: vault,
        prefsStore: prefsStore,
      );
      expect(prefs.workspaceMode, WorkspaceMode.simple);
      expect(prefs.isProMode, isFalse);

      await prefsStore.setString('workspace_mode', 'pro', immediate: true);
      final restored = AppPreferencesViewModel(
        vaultService: vault,
        prefsStore: prefsStore,
      );
      await restored.initialize();
      expect(restored.workspaceMode, WorkspaceMode.pro);
      expect(restored.isProMode, isTrue);

      restored.dismissSignpost('storage_pro');
      expect(restored.isSignpostDismissed('storage_pro'), isTrue);

      // 2. RecommendedCarePackUseCase: non-destructive & strictly within required_methods.json
      final contractsJson = jsonDecode(
        File('tool/api_contract_test/required_methods.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final requiredMethods = (contractsJson['required_methods'] as List)
          .map((e) => (e as Map<String, dynamic>)['name'].toString())
          .toSet();

      final server = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await server.start();
      final rpc = TrueNasRpcClient();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
      );
      final nasRepo = bundle.session;
      addTearDown(() async {
        await nasRepo.disconnect();
        await rpc.dispose();
        await server.stop();
      });
      await nasRepo.connect(
        profile: NasServerProfile(
          id: 'gate19-care',
          name: 'Gate19 Care',
          lanHost: '127.0.0.1',
          lanPort: server.port,
          useTls: false,
          isDemo: true,
        ),
        apiKey: '1-demo-pooldeck-key',
        readOnlyMode: true,
      );
      final snap = await bundle.snapshot.fetchDashboardSnapshot();
      const careUc = RecommendedCarePackUseCase();
      final assessment = careUc.assess(
        snapshot: snap,
        generalConfig: const SystemGeneralConfigDto(
          timezone: 'UTC',
          uiHttpsRedirect: false,
        ),
        ntpServers: const [],
        cronJobs: const [],
        preferChinaRegion: true,
      );
      expect(assessment.isFullyCovered, isFalse);
      expect(assessment.pendingCount, greaterThanOrEqualTo(2));

      final plan = careUc.buildExecutionPlan(
        assessment: assessment,
        selectedIds: CarePackItemId.values.toSet(),
      );
      expect(plan.hasDestructiveSteps, isFalse);
      expect(plan.steps.length, greaterThanOrEqualTo(4));
      for (final step in plan.steps) {
        expect(
          requiredMethods.contains(step.rpcMethod),
          isTrue,
          reason:
              'Care Pack RPC "${step.rpcMethod}" must be in required_methods.json',
        );
      }

      // 3. Canonical /system?tab=audit <-> /device/config-vault mapping (no legacy /config-vault redirect)
      final routerSource = File('lib/ui/router/app_router.dart').readAsStringSync();
      expect(routerSource.contains("path: '/config-vault'"), isFalse);
      expect(routerSource.contains("'/device/config-vault'"), isTrue);
    });

    test(
        '20. AG-11 hash-suffix guard blocks underscore & camelCase hex codemod suffixes while allowing pure-digit times & semantic names',
        () {
      const syntheticKeys = <String>{
        'opsHourly',
        'opsHourlyd936',
        'opsHourly000a',
        'opsHourly1a2b',
        'opsHourlydead',
        'opsHourlyd936ab',
        'opsHourly_d936',
        'opsHourly_1234',
        'opsHourly_1234ab',
        'opsHourly_123',
        'opsDaily',
        'opsDaily0300',
        'opsHourly0300',
        'opsHourlySummary',
        'opsHourlyFeed',
        'vaultSavedOfficialBackupSha256',
        'opsClockToleranceWindowRecommended1',
        'abcd',
      };

      // Forbidden hash-suffixed keys (underscore case-insensitive + camelCase 4-6 hex with [a-f])
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourlyd936', syntheticKeys), isTrue);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly000a', syntheticKeys), isTrue);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly1a2b', syntheticKeys), isTrue);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourlydead', syntheticKeys), isTrue);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourlyd936ab', syntheticKeys), isTrue);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly_d936', syntheticKeys), isTrue);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly_D936', syntheticKeys), isTrue);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly_1234', syntheticKeys), isTrue);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly_1234ab', syntheticKeys), isTrue);

      // Legitimate keys & boundary inputs that MUST NOT be flagged
      expect(arch_guard.isForbiddenHashSuffixedArbKey('', syntheticKeys), isFalse);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('@opsHourlyd936', {'@opsHourly'}), isFalse);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('abcd', syntheticKeys), isFalse);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly', syntheticKeys), isFalse);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly_123', syntheticKeys), isFalse);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsDaily0300', syntheticKeys), isFalse);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourly0300', syntheticKeys), isFalse);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourlySummary', syntheticKeys), isFalse);
      expect(arch_guard.isForbiddenHashSuffixedArbKey('opsHourlyFeed', syntheticKeys), isFalse);
      expect(
        arch_guard.isForbiddenHashSuffixedArbKey('vaultSavedOfficialBackupSha256', syntheticKeys),
        isFalse,
      );
      expect(
        arch_guard.isForbiddenHashSuffixedArbKey(
          'opsClockToleranceWindowRecommended1',
          syntheticKeys,
        ),
        isFalse,
      );

      // Real app_en.arb parity: 0 current keys flagged, synthetic regression caught
      final realEnMap = jsonDecode(
        File('lib/l10n/app_en.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final realKeys = realEnMap.keys.where((k) => !k.startsWith('@')).toSet();
      for (final k in realKeys) {
        expect(
          arch_guard.isForbiddenHashSuffixedArbKey(k, realKeys),
          isFalse,
          reason: 'Unexpected hash-suffix flag on real ARB key "$k"',
        );
      }
      expect(
        arch_guard.isForbiddenHashSuffixedArbKey(
          'opsHourlyd936',
          {...realKeys, 'opsHourlyd936'},
        ),
        isTrue,
      );

      // End-to-end AG-11 file check against temporary mutated ARB pair:
      // verifies camelCase, uppercase underscore, and single-locale hash keys emit AG-11 violations
      // while pure-digit times & semantic names emit zero hash-suffix violations.
      final tmpDir = Directory.systemTemp.createTempSync('pooldeck_ag11_test_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      final tmpEn = File('${tmpDir.path}/app_en.arb')
        ..writeAsStringSync(
          jsonEncode(<String, dynamic>{
            '@@locale': 'en',
            'opsHourly': 'Hourly',
            'opsHourlyd936': 'Hourly duplicate',
            'opsHourly_D936': 'Hourly underscore uppercase',
            'opsDaily': 'Daily',
            'opsDaily0300': 'Daily at 03:00',
            'opsHourlyFeed': 'Hourly feed',
            'vaultSavedOfficialBackupSha256': 'SHA-256 verified',
          }),
        );
      final tmpZh = File('${tmpDir.path}/app_zh.arb')
        ..writeAsStringSync(
          jsonEncode(<String, dynamic>{
            '@@locale': 'zh',
            'opsHourly': '每小时',
            'opsHourlyd936': '每小时重复',
            'opsHourly_D936': '每小时下划线大写',
            'opsHourly1a2b': '仅中文单边哈希键',
            'opsDaily': '每天',
            'opsDaily0300': '每天 03:00',
            'opsHourlyFeed': '每小时订阅',
            'vaultSavedOfficialBackupSha256': 'SHA-256 已校验',
          }),
        );
      final violations = <arch_guard.GuardViolation>[];
      arch_guard.checkArbIntegrityAndReuse(
        const <File>[],
        violations,
        enFile: tmpEn,
        zhFile: tmpZh,
      );
      final hashViolations = violations
          .where((v) => v.ruleId == 'AG-11' && v.message.contains('Hash-suffixed ARB key'))
          .toList();
      expect(
        hashViolations.map((v) => v.message).toList(),
        unorderedEquals(<String>[
          'Hash-suffixed ARB key "opsHourlyd936" is forbidden; use a semantic key name.',
          'Hash-suffixed ARB key "opsHourly_D936" is forbidden; use a semantic key name.',
          'Hash-suffixed ARB key "opsHourly1a2b" is forbidden; use a semantic key name.',
        ]),
      );
      expect(
        hashViolations
            .firstWhere((v) => v.message.contains('"opsHourly1a2b"'))
            .filePath,
        'lib/l10n/app_zh.arb',
      );
    });

    test('24. AST guardrail gate actively catches AG-01 build() literal-count loophole, AG-20 transport_models inheritance, and AG-12(b) local variable compile-error guard', () {
      // AG-01: Oversized Widget build() with 10+ ListLiterals & collection-if must NOT bypass 160-LOC limit
      final hugeBuildBody = StringBuffer()
        ..writeln('class _HugeWidget {')
        ..writeln('  Widget build(BuildContext context) {')
        ..writeln('    return Column(children: [');
      for (var i = 0; i < 170; i++) {
        hugeBuildBody.writeln('      if (true) ...[const SizedBox(height: $i)],');
      }
      hugeBuildBody
        ..writeln('    ]);')
        ..writeln('  }')
        ..writeln('}');
      final ag01Violations = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_huge_widget.dart',
        content: hugeBuildBody.toString(),
      );
      expect(
        ag01Violations.any((v) => v.ruleId == 'AG-01' && v.message.contains('Widget build()')),
        isTrue,
        reason: 'AG-01 must never exempt oversized Widget build() via literal-count heuristic',
      );

      // AG-20: TrueNasJobFailedException in lib/domain/models/transport_models.dart must be caught
      final ag20Violations = arch_guard.checkLibSourceForTesting(
        path: 'lib/domain/models/transport_models.dart',
        content: 'class TrueNasJobFailedException extends TrueNasConnectionException {}',
      );
      expect(
        ag20Violations.any((v) => v.ruleId == 'AG-20'),
        isTrue,
        reason: 'AG-20 must detect TrueNasJobFailedException extending TrueNasConnectionException in transport_models.dart',
      );

      // AG-06: BorderRadius.circular(18) inside ternary / parenthesized expressions must be caught
      final ag06TernaryViolations = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_ternary_radius.dart',
        content: '''
class _FakeBanner {
  Object build(bool compact) => BorderRadius.circular(compact ? 18 : 22);
  Object buildElse(bool compact) => BorderRadius.circular(compact ? 16 : (18.0));
}
''',
      );
      expect(
        ag06TernaryViolations.where((v) => v.ruleId == 'AG-06').length,
        2,
        reason: 'AG-06 must catch banned radius 18 inside ConditionalExpression / ParenthesizedExpression',
      );
      final ag06CleanViolations = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_clean_radius.dart',
        content:
            'Object build(bool compact) => BorderRadius.circular(compact ? 16 : 22);',
      );
      expect(
        ag06CleanViolations.where((v) => v.ruleId == 'AG-06'),
        isEmpty,
      );

      // AG-12(b): Local VariableDeclaration isGenuineTestFailure containing Compilation failed must be caught
      final ag12Violations = <arch_guard.GuardViolation>[];
      arch_guard.checkMutationRunnerSource(
        "void f(String out) { final isGenuineTestFailure = out.contains('Compilation failed'); }",
        ag12Violations,
      );
      expect(
        ag12Violations.any((v) => v.ruleId == 'AG-12'),
        isTrue,
        reason: 'AG-12(b) must detect VariableDeclaration isGenuineTestFailure counting Compilation failed as kill',
      );
    });

    test('25. AG-24 catches direct DryRunPreviewDialog write bypasses and biometric-less setClientReadOnly unlocks in lib/ui/', () {
      // Direct DryRunPreviewDialog without readOnlyPreview: true -> flagged
      final directDryRun = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_wizard.dart',
        content: 'Object f(Object p) => DryRunPreviewDialog(plan: p);',
      );
      expect(directDryRun.where((v) => v.ruleId == 'AG-24').length, 1);

      // DryRunPreviewDialog with readOnlyPreview: true -> allowed
      final roDryRun = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_audit_viewer.dart',
        content:
            'Object f(Object p) => DryRunPreviewDialog(plan: p, readOnlyPreview: true);',
      );
      expect(roDryRun.where((v) => v.ruleId == 'AG-24'), isEmpty);

      // DryRunPreviewDialog inside pooldeck_action_runner.dart -> allowed
      final runnerDryRun = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/core/controllers/pooldeck_action_runner.dart',
        content: 'Object f(Object p) => DryRunPreviewDialog(plan: p);',
      );
      expect(runnerDryRun.where((v) => v.ruleId == 'AG-24'), isEmpty);

      // setClientReadOnly(false) and variable setClientReadOnly(flag) in lib/ui/ -> flagged
      final unlockBypass = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_palette.dart',
        content: '''
void a(dynamic conn, bool locking) {
  conn.setClientReadOnly(false);
  conn.setClientReadOnly(locking);
  conn.setClientReadOnly(true);
}
''',
      );
      expect(unlockBypass.where((v) => v.ruleId == 'AG-24').length, 2);

      // Allowed inside session_access_policy.dart and connection_view_model.dart
      final allowedPolicy = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/core/controllers/session_access_policy.dart',
        content: 'void f(dynamic conn) { conn.setClientReadOnly(false); }',
      );
      expect(allowedPolicy.where((v) => v.ruleId == 'AG-24'), isEmpty);

      final allowedConnVm = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/shared_view_models/connection_view_model.dart',
        content: 'void f(dynamic repo) { repo.setClientReadOnly(false); }',
      );
      expect(allowedConnVm.where((v) => v.ruleId == 'AG-24'), isEmpty);
    });

    test('26. AG-25 enforces disabled-state color hygiene across buttons, outlined borders, menus & chips', () {
      // AG-25(a): hardcoded child colors & TextButton.styleFrom(iconColor:) without disabledIconColor
      final ag25aBad = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_disabled_buttons.dart',
        content: '''
Object buildBad(bool ok, bool busy, dynamic colors, dynamic theme, dynamic run) => Column(
  children: [
    IconButton(
      tooltip: 'Delete',
      onPressed: ok ? () {} : null,
      icon: Icon(Icons.delete, color: colors.critical),
    ),
    IconButton.filled(
      tooltip: 'Delete 2',
      onPressed: (ok ? () {} : (null)),
      icon: Icon(Icons.delete, color: colors.critical),
    ),
    TextButton.icon(
      onPressed: ok ? () {} : null,
      icon: Icon(Icons.delete, color: colors.critical),
      label: Text('Del', style: TextStyle(color: colors.critical)),
    ),
    OutlinedButton.icon(
      onPressed: ok ? () {} : null,
      icon: const Icon(Icons.delete),
      label: Text('Del', style: theme.textTheme.bodySmall?.copyWith(color: colors.critical)),
    ),
    FilledButton.tonalIcon(
      onPressed: busy ? null : run,
      icon: Icon(Icons.science, color: colors.sandbox),
      label: const Text('Demo'),
    ),
    FilledButton.tonal(
      onPressed: busy ? null : run,
      child: Text('X', style: TextStyle(color: colors.critical)),
    ),
    ElevatedButton.icon(
      onPressed: busy ? null : run,
      icon: Icon(Icons.add, color: colors.critical),
      label: const Text('Add'),
    ),
    TextButton.icon(
      style: TextButton.styleFrom(iconColor: colors.critical),
      onPressed: ok ? () {} : null,
      icon: const Icon(Icons.delete),
      label: const Text('Del'),
    ),
  ],
);
''',
      );
      expect(ag25aBad.where((v) => v.ruleId == 'AG-25').length, 9);

      final ag25aGood = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_clean_buttons.dart',
        content: '''
Object buildGood(bool ok, bool busy, dynamic colors, dynamic theme, dynamic run) => Column(
  children: [
    IconButton(
      tooltip: 'Delete',
      color: colors.critical,
      onPressed: ok ? () {} : null,
      icon: const Icon(Icons.delete),
    ),
    TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: colors.critical),
      onPressed: ok ? () {} : null,
      icon: const Icon(Icons.delete),
      label: const Text('Del'),
    ),
    TextButton.icon(
      style: TextButton.styleFrom(
        iconColor: colors.critical,
        disabledIconColor: theme.disabledColor,
      ),
      onPressed: ok ? () {} : null,
      icon: const Icon(Icons.delete),
      label: const Text('Del'),
    ),
    FilledButton.tonalIcon(
      style: FilledButton.styleFrom(iconColor: colors.sandbox),
      onPressed: busy ? null : run,
      icon: const Icon(Icons.science),
      label: const Text('Demo'),
    ),
    IconButton(
      tooltip: 'Open',
      onPressed: () {},
      icon: Icon(Icons.open_in_new, color: theme.colorScheme.primary),
    ),
  ],
);
''',
      );
      expect(ag25aGood.where((v) => v.ruleId == 'AG-25'), isEmpty);

      // AG-25(b): disableable OutlinedButton static side vs gated side / explicit disabledForegroundColor
      final ag25bBad = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_bad_outlined.dart',
        content: '''
Object f(bool busy, dynamic colors, dynamic run) => OutlinedButton(
  style: OutlinedButton.styleFrom(side: BorderSide(color: colors.cardBorder)),
  onPressed: busy ? null : run,
  child: const Icon(Icons.refresh),
);
''',
      );
      expect(ag25bBad.where((v) => v.ruleId == 'AG-25').length, 1);

      final ag25bGood = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_good_outlined.dart',
        content: '''
Object f(bool busy, bool isRo, dynamic colors, dynamic guardrailColor, dynamic run) => Column(
  children: [
    OutlinedButton(
      style: OutlinedButton.styleFrom(
        side: busy ? null : BorderSide(color: colors.cardBorder),
      ),
      onPressed: busy ? null : run,
      child: const Icon(Icons.refresh),
    ),
    OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        disabledForegroundColor: guardrailColor,
        side: BorderSide(color: guardrailColor),
      ),
      onPressed: isRo ? null : run,
      icon: const Icon(Icons.lock),
      label: const Text('RO'),
    ),
  ],
);
''',
      );
      expect(ag25bGood.where((v) => v.ruleId == 'AG-25'), isEmpty);

      // AG-25(c): disableable PopupMenuItem with ListTile or unconditional color
      final ag25cBad = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_bad_menu.dart',
        content: '''
Object f(bool canDelete, dynamic colors) => Column(
  children: [
    PopupMenuItem<String>(
      enabled: canDelete,
      child: ListTile(leading: const Icon(Icons.delete), title: const Text('Del')),
    ),
    PopupMenuItem<String>(
      enabled: canDelete,
      child: Row(
        children: [
          Icon(Icons.delete, color: colors.critical),
          Text('Del', style: TextStyle(color: colors.critical)),
        ],
      ),
    ),
  ],
);
''',
      );
      expect(ag25cBad.where((v) => v.ruleId == 'AG-25').length, 3);

      final ag25cGood = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_good_menu.dart',
        content: '''
Object f(bool canDelete, dynamic colors) => Column(
  children: [
    PopupMenuItem<String>(
      enabled: canDelete,
      child: Row(
        children: [
          Icon(Icons.delete, color: canDelete ? colors.critical : null),
          Text('Del', style: TextStyle(color: canDelete ? colors.critical : null)),
        ],
      ),
    ),
    PopupMenuItem<String>(
      value: 'open',
      child: ListTile(title: const Text('Open')),
    ),
    PopupMenuItem<String>(
      enabled: true,
      child: ListTile(title: const Text('Always On')),
    ),
  ],
);
''',
      );
      expect(ag25cGood.where((v) => v.ruleId == 'AG-25'), isEmpty);

      // AG-25(d): disableable ActionChip / FilterChip child color
      final ag25dBad = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_bad_chip.dart',
        content: '''
Object f(bool busy, dynamic colors, dynamic s, dynamic run, dynamic onSel) => Column(
  children: [
    ActionChip(
      avatar: Icon(Icons.science, color: colors.sandbox),
      label: const Text('Demo'),
      onPressed: busy ? null : run,
    ),
    FilterChip(
      label: Text('A', style: s.copyWith(color: colors.critical)),
      selected: true,
      onSelected: busy ? null : onSel,
    ),
  ],
);
''',
      );
      expect(ag25dBad.where((v) => v.ruleId == 'AG-25').length, 2);

      final ag25dGood = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/fake_good_chip.dart',
        content: '''
Object f(bool busy, dynamic colors, dynamic run) => Column(
  children: [
    ActionChip(
      avatar: Icon(Icons.science, color: busy ? null : colors.sandbox),
      label: const Text('Demo'),
      onPressed: busy ? null : run,
    ),
    ActionChip(
      avatar: Icon(Icons.science, color: colors.sandbox),
      label: const Text('Demo'),
      onPressed: () {},
    ),
  ],
);
''',
      );
      expect(ag25dGood.where((v) => v.ruleId == 'AG-25'), isEmpty);

      // AG-25(e): Theme files (`lib/ui/core/theme/**`) reject static button borders
      // and SegmentedButtonThemeData backgroundColor resolvers missing WidgetState.disabled.
      final ag25eBad = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/core/theme/fake_bad_theme.dart',
        content: '''
Object buildTheme(dynamic borderColor, dynamic selectedBg, dynamic unselectedBg) => [
  OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      side: BorderSide(color: borderColor),
    ),
  ),
  SegmentedButtonThemeData(
    style: ButtonStyle(
      side: WidgetStatePropertyAll(BorderSide(color: borderColor)),
      backgroundColor: WidgetStateProperty.resolveWith((s) =>
        s.contains(WidgetState.selected) ? selectedBg : unselectedBg),
    ),
  ),
  SegmentedButtonThemeData(
    style: ButtonStyle(
      side: const WidgetStatePropertyAll(BorderSide()),
      backgroundColor: WidgetStatePropertyAll(selectedBg),
    ),
  ),
];
''',
      );
      expect(ag25eBad.where((v) => v.ruleId == 'AG-25').length, 5);

      final ag25eGood = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/core/theme/fake_good_theme.dart',
        content: '''
Object buildTheme(dynamic borderColor, dynamic disabledBorder, dynamic selectedBg, dynamic unselectedBg, dynamic disabledBg) => [
  OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(padding: EdgeInsets.zero).copyWith(
      side: WidgetStateProperty.resolveWith((states) => BorderSide(
        color: states.contains(WidgetState.disabled) ? disabledBorder : borderColor,
      )),
    ),
  ),
  SegmentedButtonThemeData(
    style: ButtonStyle(
      side: WidgetStateProperty.resolveWith((s) => BorderSide(
        color: s.contains(WidgetState.disabled) ? disabledBorder : borderColor,
      )),
      backgroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return disabledBg;
        return s.contains(WidgetState.selected) ? selectedBg : unselectedBg;
      }),
    ),
  ),
];
''',
      );
      expect(ag25eGood.where((v) => v.ruleId == 'AG-25'), isEmpty);

      // Call-site always-enabled OutlinedButton outside lib/ui/core/theme/ has zero false positives.
      final ag25eCallSiteOk = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/desktop/fake_shell.dart',
        content: '''
Object buildToolbar(dynamic colors, VoidCallback onTap) => OutlinedButton.icon(
  style: OutlinedButton.styleFrom(side: BorderSide(color: colors.cardBorder)),
  onPressed: onTap,
  icon: const Icon(Icons.search),
  label: const Text('Search'),
);
''',
      );
      expect(ag25eCallSiteOk.where((v) => v.ruleId == 'AG-25'), isEmpty);
    });

    test('26b. AG-26 bans any SnackBar with non-null action: missing explicit persist: false', () {
      final ag26Bad = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/core/fake_snackbar.dart',
        content: '''
Object buildSticky(bool cond) => [
  SnackBar(
    content: const Text('Sticky 1'),
    action: SnackBarAction(label: 'View', onPressed: () {}),
  ),
  SnackBar(
    content: const Text('Sticky 2'),
    persist: true,
    action: SnackBarAction(label: 'View', onPressed: () {}),
  ),
  SnackBar(
    content: const Text('Sticky conditional'),
    action: cond ? SnackBarAction(label: 'View', onPressed: () {}) : null,
  ),
];
''',
      );
      expect(ag26Bad.where((v) => v.ruleId == 'AG-26').length, 3);

      final ag26Good = arch_guard.checkLibSourceForTesting(
        path: 'lib/ui/core/fake_snackbar.dart',
        content: '''
Object buildAutoDismiss(bool cond) => [
  SnackBar(
    content: const Text('Auto dismiss'),
    persist: false,
    duration: const Duration(seconds: 4),
    action: SnackBarAction(label: 'View', onPressed: () {}),
  ),
  SnackBar(
    content: const Text('Conditional auto dismiss'),
    persist: false,
    action: cond ? SnackBarAction(label: 'View', onPressed: () {}) : null,
  ),
  const SnackBar(
    content: Text('No action'),
  ),
  const SnackBar(
    content: Text('Explicit null action'),
    action: null,
  ),
];
''',
      );
      expect(ag26Good.where((v) => v.ruleId == 'AG-26'), isEmpty);
    });

    test(
        '27. SEC-01 macOS entitlements omit app-sandbox (keeping user-selected RW) and KeychainSecureVaultService defaults Data Protection Keychain false',
        () {
      String stripXmlComments(String xml) =>
          xml.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

      final releaseEnt =
          File('macos/Runner/Release.entitlements').readAsStringSync();
      final releaseActive = stripXmlComments(releaseEnt);
      expect(releaseActive, isNot(contains('com.apple.security.app-sandbox')));
      expect(
        releaseActive,
        contains('<key>com.apple.security.files.user-selected.read-write</key>'),
      );
      expect(
        releaseActive,
        contains('<key>com.apple.security.network.client</key>'),
      );

      final debugEnt =
          File('macos/Runner/DebugProfile.entitlements').readAsStringSync();
      final debugActive = stripXmlComments(debugEnt);
      expect(debugActive, isNot(contains('com.apple.security.app-sandbox')));
      expect(
        debugActive,
        contains('<key>com.apple.security.network.client</key>'),
      );
      expect(
        debugActive,
        contains('<key>com.apple.security.network.server</key>'),
      );

      expect(
        KeychainSecureVaultService.defaultMacOsUseDataProtectionKeychain,
        isFalse,
      );
      expect(
        KeychainSecureVaultService
            .defaultMacOsOptions.usesDataProtectionKeychain,
        isFalse,
      );
    });

    test(
        '28. SEC-05 macOS Info.plist declares NSLocalNetworkUsageDescription and NSBonjourServices (_http._tcp & _smb._tcp)',
        () {
      final plist = File('macos/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('<key>NSLocalNetworkUsageDescription</key>'));
      expect(plist, contains('<key>NSBonjourServices</key>'));
      expect(plist, contains('<string>_http._tcp</string>'));
      expect(plist, contains('<string>_smb._tcp</string>'));
    });

    test('29. SEC-06 Android MainActivity uses truncate mode ("wt") for SAF export',
        () {
      final kt = File(
        'android/app/src/main/kotlin/io/github/beingnoability/pooldeck/MainActivity.kt',
      ).readAsStringSync();
      expect(kt, contains('openOutputStream(uri, "wt")'));
      expect(
        RegExp(r'openOutputStream\s*\(\s*uri\s*\)').hasMatch(kt),
        isFalse,
        reason: 'SAF export must always specify "wt" mode to prevent stale trailing bytes',
      );
    });

    test(
        '30. SEC-07 release.yml scopes top-level permissions to contents: read (write only in publish_release) and wires POOLDECK_DIST_CHANNEL',
        () {
      final yml = File('.github/workflows/release.yml')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');
      // Top-level permissions must be read-only.
      expect(
        RegExp(r'^permissions:\r?\n  contents: read\b', multiLine: true)
            .hasMatch(yml),
        isTrue,
      );
      // `contents: write` may appear ONLY once across the entire workflow (inside publish_release).
      final writeMatches = RegExp(r'contents:\s*write').allMatches(yml).toList();
      expect(writeMatches.length, 1);
      final publishIdx = yml.indexOf('  publish_release:');
      expect(publishIdx, greaterThan(0));
      expect(writeMatches.single.start, greaterThan(publishIdx));

      // Play build defines POOLDECK_DIST_CHANNEL=play; all 4 GitHub targets define POOLDECK_DIST_CHANNEL=github.
      final playJobStart = yml.indexOf('  package_android_play:');
      final winJobStart = yml.indexOf('  package_windows:');
      expect(playJobStart, greaterThan(0));
      expect(winJobStart, greaterThan(playJobStart));
      final playJobBlock = yml.substring(playJobStart, winJobStart);
      expect(
        playJobBlock,
        contains('--dart-define=POOLDECK_DIST_CHANNEL=play'),
      );
      expect(
        playJobBlock,
        isNot(contains('--dart-define=POOLDECK_DIST_CHANNEL=github')),
      );
      expect(
        RegExp(r'--dart-define=POOLDECK_DIST_CHANNEL=play')
            .allMatches(yml)
            .length,
        1,
      );
      expect(
        RegExp(r'--dart-define=POOLDECK_DIST_CHANNEL=github')
            .allMatches(yml)
            .length,
        4,
      );
    });

    testWidgets(
        '31. FEAT-01 PoolDeckApp wires AppRuntimeInfoProvider & AppUpdateChecker into MultiProvider with override support',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Default wiring without overrides (non-Play compile-time default).
      expect(kPoolDeckIsPlayBuild, isFalse);
      final defaultVault = InMemorySecureVaultService();
      final defaultPrefs = InMemoryUiPreferencesStore();
      await defaultPrefs.setString('welcome_guide_completed_v1', 'true', immediate: true);
      await tester.pumpWidget(
        PoolDeckApp(
          formFactorOverride: UiFormFactor.desktop,
          vaultServiceOverride: defaultVault,
          prefsStoreOverride: defaultPrefs,
        ),
      );
      await tester.pumpAndSettle();

      final defaultCtx = tester.element(find.byType(Navigator).first);
      final defaultRuntimeProvider =
          Provider.of<AppRuntimeInfoProvider>(defaultCtx, listen: false);
      final defaultChecker =
          Provider.of<AppUpdateChecker>(defaultCtx, listen: false);
      expect(defaultRuntimeProvider, isA<AppRuntimeInfoProvider>());
      expect(defaultChecker, isA<HttpAppUpdateCheckService>());

      // 2. Deterministic override injection via PoolDeckApp constructor parameters.
      const fakeInfo = AppRuntimeInfo(
        version: '1.7.4',
        buildNumber: '74',
        distributionChannel: 'github',
      );
      const fakeProvider = StaticAppRuntimeInfoProvider(fakeInfo);
      const fakeChecker = PlayManagedUpdateChecker();
      final overridePrefs = InMemoryUiPreferencesStore();
      await overridePrefs.setString('welcome_guide_completed_v1', 'true', immediate: true);

      await tester.pumpWidget(
        PoolDeckApp(
          key: const ValueKey('override_app'),
          formFactorOverride: UiFormFactor.desktop,
          vaultServiceOverride: InMemorySecureVaultService(),
          prefsStoreOverride: overridePrefs,
          runtimeInfoProvider: fakeProvider,
          updateChecker: fakeChecker,
        ),
      );
      await tester.pumpAndSettle();

      final overrideCtx = tester.element(find.byType(Navigator).first);
      expect(
        Provider.of<AppRuntimeInfoProvider>(overrideCtx, listen: false),
        same(fakeProvider),
      );
      expect(
        Provider.of<AppUpdateChecker>(overrideCtx, listen: false),
        same(fakeChecker),
      );
      expect(find.textContaining('v1.7.4 (74)'), findsOneWidget);
    });
  });
}
