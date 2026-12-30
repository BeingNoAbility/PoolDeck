import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pooldeck/data/services/apps/app_update_check_service.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/package_info_runtime_info_provider.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/host_path_security_policy.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/models/app_runtime_info.dart';
import 'package:pooldeck/domain/models/biometric_auth_result.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';
import 'package:pooldeck/domain/use_cases/app_version_comparator.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/apps/external_store_manager_sheet.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

import '../fakes/test_repository_bundle.dart';

class _RealLoopbackHttpOverrides extends HttpOverrides {}

class _RecordingLocalAuth extends LocalAuthentication {
  bool nextResult = true;
  Object? nextError;
  bool? lastPersistAcrossBackgrounding;
  String? lastReason;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<Object> authMessages = const <Never>[],
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async {
    lastReason = localizedReason;
    lastPersistAcrossBackgrounding = persistAcrossBackgrounding;
    if (nextError != null) {
      throw nextError!;
    }
    return nextResult;
  }
}

class _SpyTofuCertVerifier extends TofuCertVerifier {
  String? capturedExpectedHost;
  int? capturedExpectedPort;
  int createCalls = 0;

  @override
  HttpClient createHttpClient({
    required String? pinnedFingerprint,
    required Duration connectionTimeout,
    required void Function(TofuCertificateInfo info) onRejected,
    String? expectedHost,
    int? expectedPort,
    bool forceStrictNoSystemRoots = false,
  }) {
    createCalls++;
    capturedExpectedHost = expectedHost;
    capturedExpectedPort = expectedPort;
    return super.createHttpClient(
      pinnedFingerprint: pinnedFingerprint,
      connectionTimeout: connectionTimeout,
      onRejected: onRejected,
      expectedHost: expectedHost,
      expectedPort: expectedPort,
      forceStrictNoSystemRoots: forceStrictNoSystemRoots,
    );
  }
}

class _FailingSyncExternalStoreService extends ExternalAppStoreService {
  _FailingSyncExternalStoreService(this.errorToThrow)
      : super(inMemoryOnly: true);

  Object errorToThrow;

  @override
  Future<ExternalAppStoreSource> addOrSyncSource({
    required String id,
    required String name,
    required String zipUrl,
    String mirrorPrefix = '',
    List<int>? overrideZipBytes,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    throw errorToThrow;
  }
}

/// Builds a valid ZIP containing a single Unix symbolic link entry with real
/// raw DEFLATE compression (`method == 8`) so we test the Central Directory
/// pre-scan against a real symlink ZIP bomb payload.
Uint8List _buildUnixSymlinkZip({
  required String entryName,
  required List<int> uncompressedTargetBytes,
  bool useDeflate = true,
}) {
  final nameBytes = utf8.encode(entryName);
  final compressed = useDeflate
      ? ZLibCodec(raw: true).encode(uncompressedTargetBytes)
      : uncompressedTargetBytes;
  final method = useDeflate ? 8 : 0;
  final crc = getCrc32(uncompressedTargetBytes);

  final out = BytesBuilder();

  void writeU16(int v) {
    out.add([v & 0xff, (v >> 8) & 0xff]);
  }

  void writeU32(int v) {
    out.add([
      v & 0xff,
      (v >> 8) & 0xff,
      (v >> 16) & 0xff,
      (v >> 24) & 0xff,
    ]);
  }

  // Local File Header
  final localHeaderOffset = out.length;
  writeU32(0x04034b50); // signature
  writeU16(20); // version needed
  writeU16(0); // flags
  writeU16(method);
  writeU16(0); // mod time
  writeU16(0); // mod date
  writeU32(crc);
  writeU32(compressed.length);
  writeU32(uncompressedTargetBytes.length);
  writeU16(nameBytes.length);
  writeU16(0); // extra length
  out.add(nameBytes);
  out.add(compressed);

  // Central Directory Header
  final cdOffset = out.length;
  writeU32(0x02014b50); // signature
  writeU16((3 << 8) | 20); // versionMadeBy: Unix (3) + spec 2.0
  writeU16(20); // version needed
  writeU16(0); // flags
  writeU16(method);
  writeU16(0); // mod time
  writeU16(0); // mod date
  writeU32(crc);
  writeU32(compressed.length);
  writeU32(uncompressedTargetBytes.length);
  writeU16(nameBytes.length);
  writeU16(0); // extra length
  writeU16(0); // comment length
  writeU16(0); // disk number start
  writeU16(0); // internal file attributes
  writeU32(0xA1FF << 16); // POSIX S_IFLNK (0120777) in upper 16 bits
  writeU32(localHeaderOffset);
  out.add(nameBytes);

  final cdSize = out.length - cdOffset;

  // End of Central Directory Record
  writeU32(0x06054b50);
  writeU16(0); // this disk
  writeU16(0); // start disk
  writeU16(1); // entries on this disk
  writeU16(1); // total entries
  writeU32(cdSize);
  writeU32(cdOffset);
  writeU16(0); // comment length

  return out.toBytes();
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _RealLoopbackHttpOverrides();
  });

  group('SEC-01 & ARCH-09 — macOS Keychain & local_auth 3.x detailed mapping', () {
    test('defaults usesDataProtectionKeychain to false and strips app-sandbox from macOS entitlements', () {
      expect(
        KeychainSecureVaultService.defaultMacOsUseDataProtectionKeychain,
        isFalse,
      );
      expect(
        KeychainSecureVaultService.defaultMacOsOptions.usesDataProtectionKeychain,
        isFalse,
      );
      final vault = KeychainSecureVaultService(localAuth: _RecordingLocalAuth());
      expect(vault.macOsOptions.usesDataProtectionKeychain, isFalse);

      final releaseEnt =
          File('macos/Runner/Release.entitlements').readAsStringSync();
      expect(
        releaseEnt,
        isNot(contains('<key>com.apple.security.app-sandbox</key>')),
      );
      expect(releaseEnt, contains('com.apple.security.network.client'));
      expect(
        releaseEnt,
        contains('com.apple.security.files.user-selected.read-write'),
      );

      final debugEnt =
          File('macos/Runner/DebugProfile.entitlements').readAsStringSync();
      expect(
        debugEnt,
        isNot(contains('<key>com.apple.security.app-sandbox</key>')),
      );
      expect(debugEnt, contains('com.apple.security.network.client'));
      expect(debugEnt, contains('com.apple.security.network.server'));
    });

    test('authenticateBiometricDetailed passes persistAcrossBackgrounding: true and maps LocalAuthException Fail-Closed', () async {
      final fakeAuth = _RecordingLocalAuth();
      final vault = KeychainSecureVaultService(localAuth: fakeAuth);

      // 1. Success path
      fakeAuth.nextResult = true;
      final ok = await vault.authenticateBiometricDetailed('Unlock PoolDeck');
      expect(ok, const BiometricAuthResult.success());
      expect(fakeAuth.lastPersistAcrossBackgrounding, isTrue);
      expect(fakeAuth.lastReason, 'Unlock PoolDeck');

      // 2. Plain false return -> Fail-Closed
      fakeAuth.nextResult = false;
      expect(
        await vault.authenticateBiometric('Unlock PoolDeck'),
        isFalse,
      );
      expect(
        await vault.authenticateBiometricDetailed('Unlock PoolDeck'),
        const BiometricAuthResult.failure(BiometricAuthFailureReason.failed),
      );

      // 3. Exhaustive LocalAuthExceptionCode mappings (all Fail-Closed)
      final cases = <LocalAuthExceptionCode, BiometricAuthFailureReason>{
        LocalAuthExceptionCode.userCanceled: BiometricAuthFailureReason.canceled,
        LocalAuthExceptionCode.systemCanceled: BiometricAuthFailureReason.canceled,
        LocalAuthExceptionCode.timeout: BiometricAuthFailureReason.canceled,
        LocalAuthExceptionCode.noCredentialsSet:
            BiometricAuthFailureReason.notEnrolled,
        LocalAuthExceptionCode.noBiometricsEnrolled:
            BiometricAuthFailureReason.notEnrolled,
        LocalAuthExceptionCode.temporaryLockout:
            BiometricAuthFailureReason.lockedOut,
        LocalAuthExceptionCode.biometricLockout:
            BiometricAuthFailureReason.lockedOut,
        LocalAuthExceptionCode.noBiometricHardware:
            BiometricAuthFailureReason.unavailable,
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable:
            BiometricAuthFailureReason.unavailable,
        LocalAuthExceptionCode.uiUnavailable:
            BiometricAuthFailureReason.unavailable,
        LocalAuthExceptionCode.authInProgress: BiometricAuthFailureReason.failed,
        LocalAuthExceptionCode.userRequestedFallback:
            BiometricAuthFailureReason.failed,
        LocalAuthExceptionCode.deviceError: BiometricAuthFailureReason.failed,
        LocalAuthExceptionCode.unknownError: BiometricAuthFailureReason.failed,
      };
      for (final entry in cases.entries) {
        fakeAuth.nextError = LocalAuthException(code: entry.key);
        final res = await vault.authenticateBiometricDetailed('Verify');
        expect(res.authenticated, isFalse, reason: 'Must Fail-Closed on ${entry.key}');
        expect(res.failureReason, entry.value, reason: 'Code ${entry.key}');
      }

      // 4. Unexpected non-LocalAuthException -> Fail-Closed
      fakeAuth.nextError = StateError('unexpected platform error');
      final fallbackRes = await vault.authenticateBiometricDetailed('Verify');
      expect(fallbackRes.authenticated, isFalse);
      expect(fallbackRes.failureReason, BiometricAuthFailureReason.failed);
      expect(await vault.authenticateBiometric('Verify'), isFalse);
    });
  });

  group('SEC-03, ARCH-02, ARCH-06 & ARCH-08 — ExternalAppStoreService & Sheet', () {
    test('rejects real DEFLATE Unix symlink ZIP bomb during Central Directory pre-scan before decompression', () {
      // 256 KiB target compressed with raw DEFLATE into ~300 bytes as a Unix symlink.
      final bombZip = _buildUnixSymlinkZip(
        entryName: 'store-main/Apps/evil/link',
        uncompressedTargetBytes: List<int>.filled(256 * 1024, 0x41),
        useDeflate: true,
      );
      expect(bombZip.length, lessThan(4096));

      expect(
        () => ExternalAppStoreService.parseZipBytes(
          zipBytes: bombZip,
          sourceId: 'symlink-bomb',
          sourceName: 'Symlink Bomb',
        ),
        throwsA(
          isA<UnsafeExternalStoreArchiveException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('symbolic link'),
              contains('ARCHIVE_SYMLINK_REJECTED'),
            ),
          ),
        ),
      );

      // Even a tiny benign symlink entry must be rejected immediately.
      final tinySymlinkZip = _buildUnixSymlinkZip(
        entryName: 'store-main/Apps/evil/passwd_link',
        uncompressedTargetBytes: utf8.encode('/etc/passwd'),
        useDeflate: false,
      );
      expect(
        () => ExternalAppStoreService.parseZipBytes(
          zipBytes: tinySymlinkZip,
          sourceId: 'symlink-small',
          sourceName: 'Symlink Small',
        ),
        throwsA(
          isA<UnsafeExternalStoreArchiveException>().having(
            (e) => e.message,
            'message',
            contains('ARCHIVE_SYMLINK_REJECTED'),
          ),
        ),
      );
    });

    test('loadLocalCache uses single-flight lock so concurrent cold-start callers all see populated cache', () async {
      final tmpDir =
          await Directory.systemTemp.createTemp('pooldeck_store_sf_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final archive = Archive();
      final yamlBytes = utf8.encode('''
name: demoapp
services:
  app:
    image: nginx:1.27-alpine
''');
      archive.addFile(
        ArchiveFile(
          'repo/Apps/demoapp/docker-compose.yml',
          yamlBytes.length,
          yamlBytes,
        ),
      );
      final zipBytes = ZipEncoder().encode(archive);

      final writer = ExternalAppStoreService(storageDirectory: tmpDir);
      await writer.addOrSyncSource(
        id: 'community-one',
        name: 'Community One',
        zipUrl: 'https://example.com/one.zip',
        overrideZipBytes: zipBytes,
      );

      final coldReader = ExternalAppStoreService(storageDirectory: tmpDir);
      final countsObservedAfterAwait = <int>[];
      await Future.wait([
        for (var i = 0; i < 6; i++)
          coldReader.loadLocalCache().then((_) {
            countsObservedAfterAwait.add(coldReader.sources.length);
          }),
      ]);

      expect(countsObservedAfterAwait, everyElement(equals(1)));
      expect(coldReader.allCachedApps.length, 1);
      expect(coldReader.allCachedApps.first.appKey, 'demoapp');
    });

    testWidgets('ExternalStoreManagerSheet localizes symlink, archive security, and formatted generic errors', (tester) async {
      final failingStore = _FailingSyncExternalStoreService(
        const UnsafeExternalStoreArchiveException(
          'Blocked unsafe symbolic link entry [ARCHIVE_SYMLINK_REJECTED]: "Apps/x/link".',
        ),
      );
      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
      );
      final vm = DashboardViewModel(
        sessionRepository: bundle.session,
        snapshotRepository: bundle.snapshot,
        storageRepository: bundle.storage,
        appsRepository: bundle.apps,
        externalStoreService: failingStore,
      );
      addTearDown(() async {
        vm.dispose();
        await rpc.dispose();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<DashboardViewModel>.value(
          value: vm,
          child: MaterialApp(
            locale: const Locale('zh'),
            theme: PoolDeckTheme.light(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: ExternalStoreManagerSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final l10nZh = AppLocalizationsZh();

      // 1. Symlink rejection -> extStUnsafeSymlinkRejected
      await tester.tap(find.byKey(const Key('ext_preset_add_casaos-official')));
      await tester.pumpAndSettle();
      expect(find.text(l10nZh.extStUnsafeSymlinkRejected), findsOneWidget);

      // 2. General archive security rejection -> extStArchiveSecurityRejected
      failingStore.errorToThrow = const UnsafeExternalStoreArchiveException(
        'Blocked unsafe ZIP Slip path traversal entry: "../evil".',
      );
      await tester.tap(find.byKey(const Key('ext_preset_add_casaos-official')));
      await tester.pumpAndSettle();
      expect(find.text(l10nZh.extStArchiveSecurityRejected), findsOneWidget);

      // 3. Generic exception -> formatted via formatUserError (strips raw "Exception:")
      failingStore.errorToThrow = Exception('TLS peer reset');
      await tester.tap(find.byKey(const Key('ext_preset_add_casaos-official')));
      await tester.pumpAndSettle();
      expect(find.text('TLS peer reset'), findsOneWidget);
      expect(find.text('Exception: TLS peer reset'), findsNothing);
    });
  });

  group('SEC-04 — HostPathSecurityPolicy, Compose Analyzer & Curated Domain Policy', () {
    const adapter = ComposeAdapterAndLinter();
    const curated = CuratedAppsUseCase();

    test('HostPathSecurityPolicy blocks /data and sensitive /var/* while distinguishing /var/log:ro vs writable /var/log', () {
      for (final sensitive in const [
        '/data',
        '/data/freenas-v1.db',
        '/mnt/../../data',
        '//data/pwenc_secret',
        '/var/db',
        '/var/db/system',
        '/var/lib/docker',
        '/var/lib/docker/volumes',
        '/var/lib/ix-applications',
        '/var/backups',
        '/var/spool',
        '/var/run',
      ]) {
        expect(
          HostPathSecurityPolicy.isSensitiveHostSystemPath(sensitive),
          isTrue,
          reason: '$sensitive must be classified as sensitive host system path',
        );
      }

      // Case-sensitive CasaOS /DATA path and /var/log are NOT in sensitive root list.
      expect(
        HostPathSecurityPolicy.isSensitiveHostSystemPath('/DATA/AppData/demo'),
        isFalse,
      );
      expect(
        HostPathSecurityPolicy.isSensitiveHostSystemPath('/var/log'),
        isFalse,
      );

      expect(HostPathSecurityPolicy.isVarLogPath('/var/log'), isTrue);
      expect(HostPathSecurityPolicy.isVarLogPath('/var/log/nginx'), isTrue);
      expect(HostPathSecurityPolicy.isVarLogPath('/mnt/../../var/log'), isTrue);
      expect(HostPathSecurityPolicy.isVarLogPath('/var/logger'), isFalse);

      expect(
        HostPathSecurityPolicy.isWritableVarLogPath('/var/log', isReadOnly: false),
        isTrue,
      );
      expect(
        HostPathSecurityPolicy.isWritableVarLogPath(
          '/var/log/auth.log',
          isReadOnly: false,
        ),
        isTrue,
      );
      expect(
        HostPathSecurityPolicy.isWritableVarLogPath('/var/log', isReadOnly: true),
        isFalse,
      );
    });

    test('Compose analyzer flags /data, sensitive /var/*, writable /var/log, build:, extends:, systempaths=unconfined, and adapt() preserves all high risks', () {
      const riskyYaml = '''
include:
  - /data/freenas.yml
  - //data/override.yml
services:
  audit-target:
    image: alpine:3.20
    build:
      context: ./local-ctx
      dockerfile: Dockerfile
    extends:
      file: ../common.yml
      service: base
    security_opt:
      - systempaths=unconfined
    volumes:
      - /data/freenas-v1.db:/stolen:ro
      - /var/lib/docker:/docker-state:ro
      - /var/db:/var-db:ro
      - /var/log:/host-logs
      - type: bind
        source: /var/log/nginx
        target: /nginx-logs
''';

      final analysis = adapter.analyze(riskyYaml, appNameHint: 'risky-app');
      expect(analysis.isValidYaml, isTrue);
      expect(analysis.hasHighRisk, isTrue);

      final codes = analysis.risks.map((r) => r.code).toSet();
      expect(
        codes,
        containsAll(<ComposeRiskCode>[
          ComposeRiskCode.rootOrEtcHostMount,
          ComposeRiskCode.buildDirective,
          ComposeRiskCode.extendsDirective,
          ComposeRiskCode.unconfinedSecurityOpt,
          ComposeRiskCode.writableVarLogMount,
        ]),
      );
      expect(
        analysis.risks
            .where((r) => r.code == ComposeRiskCode.writableVarLogMount)
            .length,
        2,
      );
      expect(
        analysis.risks
            .where((r) => r.serviceName == 'include')
            .length,
        2,
      );

      // adapt() MUST preserve every high-risk finding (never silently drop them)
      final adapted = adapter.adapt(rawYaml: riskyYaml, appName: 'risky-app');
      expect(adapted.isValid, isTrue);
      expect(adapted.hasHighRisk, isTrue);
      final adaptedCodes = adapted.risks.map((r) => r.code).toSet();
      expect(
        adaptedCodes,
        containsAll(<ComposeRiskCode>[
          ComposeRiskCode.rootOrEtcHostMount,
          ComposeRiskCode.buildDirective,
          ComposeRiskCode.extendsDirective,
          ComposeRiskCode.unconfinedSecurityOpt,
          ComposeRiskCode.writableVarLogMount,
        ]),
      );

      // Verify all 3 new ComposeRiskCode titles & descriptions localize cleanly in EN & ZH
      final l10nEn = AppLocalizationsEn();
      final l10nZh = AppLocalizationsZh();
      for (final code in const [
        ComposeRiskCode.buildDirective,
        ComposeRiskCode.extendsDirective,
        ComposeRiskCode.writableVarLogMount,
      ]) {
        final finding = ComposeRiskFinding(
          code: code,
          severity: ComposeRiskSeverity.high,
          serviceName: 'audit-target',
          detail: '/var/log',
        );
        expect(l10nEn.resolveMessage(finding.titleMessage), isNotEmpty);
        expect(l10nEn.resolveMessage(finding.descriptionMessage), isNotEmpty);
        expect(l10nZh.resolveMessage(finding.titleMessage), isNotEmpty);
        expect(l10nZh.resolveMessage(finding.descriptionMessage), isNotEmpty);
      }
    });

    test('read-only /var/log:ro and long syntax read_only: true are preserved intact without named-volume rewrite', () {
      const logShipperYaml = '''
services:
  promtail:
    image: grafana/promtail:3.0.0
    volumes:
      - /var/log:/host-log:ro
      - /var/log/syslog:/host-syslog:ro,z
      - type: bind
        source: /var/log/journal
        target: /host-journal
        read_only: true
      - /DATA/AppData/promtail/positions:/positions
''';

      final analysis = adapter.analyze(logShipperYaml, appNameHint: 'promtail');
      expect(analysis.isValidYaml, isTrue);
      expect(analysis.hasHighRisk, isFalse);
      expect(
        analysis.risks.where((r) => r.code == ComposeRiskCode.writableVarLogMount),
        isEmpty,
      );
      // Only /DATA/AppData/promtail/positions should become a volume candidate
      expect(analysis.volumeCandidates.length, 1);
      expect(
        analysis.volumeCandidates.single.containerTarget,
        '/positions',
      );

      final adapted = adapter.adapt(rawYaml: logShipperYaml, appName: 'promtail');
      expect(adapted.isValid, isTrue);
      expect(adapted.hasHighRisk, isFalse);
      expect(adapted.adaptedYaml, contains('/var/log:/host-log:ro'));
      expect(adapted.adaptedYaml, contains('/var/log/syslog:/host-syslog:ro,z'));
      expect(adapted.adaptedYaml, contains('source: /var/log/journal'));
      expect(adapted.adaptedYaml, contains('read_only: true'));
      expect(adapted.adaptedYaml, isNot(contains('promtail_hostlog')));
      expect(adapted.adaptedYaml, isNot(contains('promtail_hostjournal')));
    });

    test('CuratedAppsUseCase blocks /mnt/../../data traversal and returns structured DomainModelL10nKey errors', () {
      final l10nEn = AppLocalizationsEn();
      final l10nZh = AppLocalizationsZh();

      // 1. Traversal under /mnt/ -> blocked in domain with guardrailReasonInvalidMntPath
      for (final badMount in const [
        '/mnt/../../data',
        '/mnt/tank/../etc',
        '/mnt',
        '/mnt/',
        '/data/freenas-v1.db',
        '',
      ]) {
        final res = curated.buildCompose(
          CuratedAppDeployRequest(
            templateId: CuratedAppId.filebrowser,
            appName: 'filebrowser',
            dataMountPath: badMount,
            hostPort: 8085,
          ),
        );
        expect(res.isValid, isFalse, reason: 'Must reject "$badMount"');
        expect(
          res.errorMessage?.key,
          DomainModelL10nKey.guardrailReasonInvalidMntPath,
        );
        expect(l10nEn.resolveMessage(res.errorMessage!), contains('/mnt/'));
        expect(l10nZh.resolveMessage(res.errorMessage!), contains('/mnt/'));
      }

      // 2. Empty & invalid app name
      final emptyName = curated.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: '   ',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8085,
        ),
      );
      expect(emptyName.errorMessage?.key, DomainModelL10nKey.valErrAppNameEmpty);

      final badName = curated.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'Bad_Name!',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8085,
        ),
      );
      expect(badName.errorMessage?.key, DomainModelL10nKey.valErrAppNameInvalid);

      // 3. Invalid port & port conflict
      final badPort = curated.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'filebrowser',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 80,
        ),
      );
      expect(badPort.errorMessage?.key, DomainModelL10nKey.valErrHostPortInvalid);

      final busyPort = curated.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.filebrowser,
          appName: 'filebrowser',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8085,
        ),
        usedPorts: const {8085},
      );
      expect(busyPort.errorMessage?.key, DomainModelL10nKey.valErrHostPortInUse);
      expect(l10nEn.resolveMessage(busyPort.errorMessage!), contains('8085'));
      expect(l10nZh.resolveMessage(busyPort.errorMessage!), contains('8085'));

      // 4. Tailscale & ZeroTier structured keys
      final badTs = curated.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.tailscale,
          appName: 'tailscale',
          tailscaleAuthKey: 'short',
        ),
      );
      expect(
        badTs.errorMessage?.key,
        DomainModelL10nKey.valErrTailscaleKeyInvalid,
      );

      final badZt = curated.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.zerotier,
          appName: 'zerotier',
          zeroTierNetworkId: 'zzzz',
        ),
      );
      expect(
        badZt.errorMessage?.key,
        DomainModelL10nKey.valErrZerotierIdInvalid,
      );

      // 5. buildDeployAppPlan must NOT schedule filesystem.setacl for traversal paths
      final validBuilt = curated.buildCompose(
        const CuratedAppDeployRequest(
          templateId: CuratedAppId.syncthing,
          appName: 'syncthing',
          dataMountPath: '/mnt/tank/photos',
          hostPort: 8384,
        ),
      );
      final traversalPlan = curated.buildDeployAppPlan(
        template: curated.templateFor(CuratedAppId.syncthing),
        built: validBuilt,
        dataMountPath: '/mnt/../../data',
        hostPort: 8384,
      );
      expect(
        traversalPlan.steps.where((s) => s.rpcMethod == 'filesystem.setacl'),
        isEmpty,
      );
    });
  });

  group('SEC-05, SEC-06 & SEC-07 — Platform, API Diff, Syncthing, CI & Windows icacls', () {
    test('macOS Info.plist declares local network usage & Bonjour services and MainActivity uses wt mode', () {
      final plist = File('macos/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('<key>NSLocalNetworkUsageDescription</key>'));
      expect(plist, contains('<key>NSBonjourServices</key>'));
      expect(plist, contains('<string>_http._tcp</string>'));
      expect(plist, contains('<string>_smb._tcp</string>'));

      final mainActivity = File(
        'android/app/src/main/kotlin/io/github/beingnoability/pooldeck/MainActivity.kt',
      ).readAsStringSync();
      expect(mainActivity, contains('contentResolver.openOutputStream(uri, "wt")'));
    });

    test('release.yml narrows permissions and injects POOLDECK_DIST_CHANNEL across all targets & build_release.sh', () {
      final workflow = File('.github/workflows/release.yml')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');
      expect(workflow, contains('permissions:\n  contents: read'));
      expect(
        workflow,
        contains(
          '  publish_release:\n'
          '    name: Generate SHA256SUMS & Publish GitHub Release\n'
          '    needs: [ package_linux, package_android_github, package_windows, package_macos ]\n'
          '    runs-on: ubuntu-latest\n'
          '    if: startsWith(github.ref, \'refs/tags/v\')\n'
          '    permissions:\n'
          '      contents: write',
        ),
      );
      expect(
        RegExp(r'--dart-define=POOLDECK_DIST_CHANNEL=github')
            .allMatches(workflow)
            .length,
        4,
      );
      expect(
        RegExp(r'--dart-define=POOLDECK_DIST_CHANNEL=play')
            .allMatches(workflow)
            .length,
        1,
      );

      final script = File('tool/release/build_release.sh')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');
      expect(
        RegExp(r'--dart-define=POOLDECK_DIST_CHANNEL=github')
            .allMatches(script)
            .length,
        2,
      );
      expect(
        RegExp(r'--dart-define=POOLDECK_DIST_CHANNEL=play')
            .allMatches(script)
            .length,
        1,
      );
    });

    test('ApiCompatibilityDiffUseCase validates arg count and new required keys even when sentPayloadKeys is empty (replication.run)', () {
      const diff = ApiCompatibilityDiffUseCase();
      const contract = ExpectedRpcContract(
        method: 'replication.run',
        domain: 'protection',
        isWrite: true,
        payloadArgIndex: 1,
        sentPayloadKeys: {},
      );

      // 1. Server drops payload arg index 1 -> incompatible
      final shortAccepts = diff.evaluate(
        serverVersion: 'TrueNAS-28.0',
        contracts: const [contract],
        liveMethods: const {
          'replication.run': {
            'accepts': [
              {'type': 'integer'},
            ],
            'roles': ['REPLICATION_TASK_WRITE'],
          },
        },
      );
      expect(shortAccepts.isMethodLocked('replication.run'), isTrue);
      expect(
        shortAccepts.reportFor('replication.run')!.reasons.first,
        contains('index 1'),
      );

      // 2. Server adds new required key without default -> incompatible
      final newRequired = diff.evaluate(
        serverVersion: 'TrueNAS-28.0',
        contracts: const [contract],
        liveMethods: const {
          'replication.run': {
            'accepts': [
              {'type': 'integer'},
              {
                'type': 'object',
                'properties': {
                  'confirmation_token': {'type': 'string'},
                },
                'required': ['confirmation_token'],
              },
            ],
            'roles': ['REPLICATION_TASK_WRITE'],
          },
        },
      );
      expect(newRequired.isMethodLocked('replication.run'), isTrue);
      expect(
        newRequired.reportFor('replication.run')!.reasons.first,
        contains('confirmation_token'),
      );

      // 3. Optional / defaulted properties -> compatible
      final ok = diff.evaluate(
        serverVersion: 'TrueNAS-25.10.8',
        contracts: const [contract],
        liveMethods: const {
          'replication.run': {
            'accepts': [
              {'type': 'integer'},
              {
                'type': 'object',
                'properties': {
                  'really_run': {'type': 'boolean', 'default': true},
                },
              },
            ],
            'roles': ['REPLICATION_TASK_WRITE'],
          },
        },
      );
      expect(ok.isMethodLocked('replication.run'), isFalse);
      expect(
        ok.reportFor('replication.run')!.severity,
        ApiCompatSeverity.compatible,
      );
    });

    test('HttpSyncthingRestClient passes expectedHost/expectedPort and enforces 4 MiB streaming response byte cap', () async {
      // 1. Default cap is exactly 4 MiB
      expect(HttpSyncthingRestClient.kMaxResponseBytes, 4 * 1024 * 1024);

      // 2. Verify expectedHost & expectedPort are forwarded to TofuCertVerifier
      final spyVerifier = _SpyTofuCertVerifier();
      final httpsClient = HttpSyncthingRestClient(
        baseUri: Uri.parse('https://127.0.0.1:1'),
        apiKey: 'test-key',
        certVerifier: spyVerifier,
        timeout: const Duration(milliseconds: 200),
      );
      await expectLater(httpsClient.fetchOverview(), throwsA(anything));
      expect(spyVerifier.createCalls, greaterThanOrEqualTo(1));
      expect(spyVerifier.capturedExpectedHost, '127.0.0.1');
      expect(spyVerifier.capturedExpectedPort, 1);

      // 3. Streaming response byte cap aborts oversized chunked response without Content-Length
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.chunkedTransferEncoding = true;
        final chunk = Uint8List(64 * 1024)..fillRange(0, 64 * 1024, 0x20);
        try {
          for (var i = 0; i < 80; i++) {
            req.response.add(chunk);
            await req.response.flush();
          }
          await req.response.close();
        } catch (_) {
          // Expected when client aborts oversized stream early.
        }
      });

      final cappedClient = HttpSyncthingRestClient(
        baseUri: Uri(scheme: 'http', host: '127.0.0.1', port: server.port),
        apiKey: 'test-key',
        timeout: const Duration(seconds: 5),
      );
      await expectLater(
        cappedClient.fetchFolderCompletion(folderId: 'f1', deviceId: 'd1'),
        throwsA(
          isA<HttpException>().having(
            (e) => e.message,
            'message',
            contains('safety cap'),
          ),
        ),
      );
    });

    test('Windows icacls principal qualifies USERDOMAIN\\USERNAME while keeping minimal (M) rights', () {
      expect(
        resolveWindowsConfigVaultPrincipal(
          username: 'alice',
          userDomain: 'CONTOSO',
        ),
        r'CONTOSO\alice',
      );
      expect(
        resolveWindowsConfigVaultPrincipal(
          username: 'alice',
          userDomain: '  ',
        ),
        'alice',
      );
      expect(
        resolveWindowsConfigVaultPrincipal(
          username: r'CONTOSO\alice',
          userDomain: 'CONTOSO',
        ),
        r'CONTOSO\alice',
      );

      final domainFileArgs = buildWindowsConfigVaultIcaclsArgs(
        r'C:\Users\alice\AppData\Local\pooldeck\backup.tar',
        username: 'alice',
        userDomain: 'CONTOSO',
        isDirectory: false,
      );
      expect(domainFileArgs.last, r'CONTOSO\alice:(M)');
      expect(domainFileArgs.last, isNot(contains('(F)')));

      final domainDirArgs = buildWindowsConfigVaultIcaclsArgs(
        r'C:\Users\alice\AppData\Local\pooldeck',
        username: 'alice',
        userDomain: 'CONTOSO',
        isDirectory: true,
      );
      expect(domainDirArgs.last, r'CONTOSO\alice:(OI)(CI)(M)');
      expect(domainDirArgs.last, isNot(contains('(F)')));

      final fallbackArgs = buildWindowsConfigVaultIcaclsArgs(
        r'C:\Users\alice\AppData\Local\pooldeck\backup.tar',
        username: 'alice',
        userDomain: '',
        isDirectory: false,
      );
      expect(fallbackArgs.last, 'alice:(M)');
    });
  });

  group('FEAT-01 — PackageInfoRuntimeInfoProvider, HttpAppUpdateCheckService & PRIVACY.md', () {
    test('PackageInfoRuntimeInfoProvider loads package metadata and falls back cleanly on plugin failure', () async {
      final provider = PackageInfoRuntimeInfoProvider(
        distributionChannelOverride: 'github',
        isAndroidOverride: true,
        packageInfoLoader: () async => PackageInfo(
          appName: 'PoolDeck',
          packageName: 'io.github.beingnoability.pooldeck.github',
          version: '1.7.4',
          buildNumber: '42',
          installerStore: null,
        ),
      );
      final info = await provider.load();
      expect(info.version, '1.7.4');
      expect(info.buildNumber, '42');
      expect(info.displayVersion, 'v1.7.4 (42)');
      expect(info.isPlayStoreBuild, isFalse);

      // Failure fallback keeps compile-time play channel fail-safe intact
      final fallbackProvider = PackageInfoRuntimeInfoProvider(
        distributionChannelOverride: 'play',
        isAndroidOverride: true,
        fallbackVersion: '1.7.4',
        packageInfoLoader: () async => throw StateError('plugin missing'),
      );
      final fallbackInfo = await fallbackProvider.load();
      expect(fallbackInfo.version, '1.7.4');
      expect(fallbackInfo.isPlayStoreBuild, isTrue);
    });

    test('Play Store builds return managedByPlayStore with ZERO HTTP requests and zero HttpClient creation', () async {
      var httpRequests = 0;
      var clientFactoryCalls = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        httpRequests++;
        req.response
          ..statusCode = HttpStatus.ok
          ..write('{}')
          ..close();
      });

      final service = HttpAppUpdateCheckService(
        endpointOverride: Uri(
          scheme: 'http',
          host: '127.0.0.1',
          port: server.port,
          path: '/releases/latest',
        ),
        httpClientFactory: () {
          clientFactoryCalls++;
          return HttpClient();
        },
      );

      for (final playInfo in const [
        AppRuntimeInfo(version: '1.7.3', distributionChannel: 'play'),
        AppRuntimeInfo(
          version: '1.7.3',
          isAndroid: true,
          packageName: AppRuntimeInfo.playStorePackageName,
        ),
        AppRuntimeInfo(
          version: '1.7.3',
          installerStore: AppRuntimeInfo.playInstallerStore,
        ),
      ]) {
        final result = await service.checkForUpdates(playInfo);
        expect(result.status, AppUpdateCheckStatus.managedByPlayStore);
        expect(result.isManagedByPlayStore, isTrue);
        expect(result.hasUpdate, isFalse);
      }
      expect(httpRequests, 0);
      expect(clientFactoryCalls, 0);
    });

    test('HttpAppUpdateCheckService validates 200 update, minimal headers, up-to-date, 302 reject, 429/403 rate limits, draft/prerelease reject, URL spoofing, and 32 KiB body truncation', () async {
      final redirectTarget =
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => redirectTarget.close(force: true));
      var redirectHits = 0;
      redirectTarget.listen((req) {
        redirectHits++;
        req.response
          ..statusCode = HttpStatus.ok
          ..write('{}')
          ..close();
      });

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      Map<String, String> lastHeaders = const {};
      var mode = 'update';
      server.listen((req) async {
        final captured = <String, String>{};
        req.headers.forEach((name, values) {
          captured[name.toLowerCase()] = values.join(', ');
        });
        lastHeaders = captured;

        switch (mode) {
          case 'update':
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'tag_name': 'v1.8.0',
                  'html_url':
                      'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
                  'published_at': '2026-12-30T10:00:00Z',
                  'draft': false,
                  'prerelease': false,
                  'body': '### English\n- New features\n\n### 简体中文\n- 全新功能',
                }),
              );
            await req.response.close();
          case 'same':
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'tag_name': 'v1.7.3',
                  'html_url':
                      'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.7.3',
                  'draft': false,
                  'prerelease': false,
                  'body': 'Current',
                }),
              );
            await req.response.close();
          case 'redirect':
            req.response.statusCode = HttpStatus.found;
            req.response.headers.set(
              HttpHeaders.locationHeader,
              'http://127.0.0.1:${redirectTarget.port}/hijack',
            );
            await req.response.close();
          case '429':
            req.response.statusCode = HttpStatus.tooManyRequests;
            await req.response.close();
          case '403_ratelimit':
            req.response.statusCode = HttpStatus.forbidden;
            req.response.headers.set('x-ratelimit-remaining', '0');
            await req.response.close();
          case '403_other':
            req.response.statusCode = HttpStatus.forbidden;
            req.response.headers.set('x-ratelimit-remaining', '45');
            await req.response.close();
          case 'draft':
            req.response
              ..statusCode = HttpStatus.ok
              ..write(
                jsonEncode({
                  'tag_name': 'v1.9.0',
                  'html_url':
                      'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.9.0',
                  'draft': true,
                  'prerelease': false,
                  'body': 'Draft',
                }),
              );
            await req.response.close();
          case 'prerelease':
            req.response
              ..statusCode = HttpStatus.ok
              ..write(
                jsonEncode({
                  'tag_name': 'v1.9.0-beta.1',
                  'html_url':
                      'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.9.0-beta.1',
                  'draft': false,
                  'prerelease': true,
                  'body': 'Beta',
                }),
              );
            await req.response.close();
          case 'spoof_url':
            req.response
              ..statusCode = HttpStatus.ok
              ..write(
                jsonEncode({
                  'tag_name': 'v1.8.0',
                  'html_url':
                      'https://github.com.evil.example/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
                  'draft': false,
                  'prerelease': false,
                  'body': 'Phish',
                }),
              );
            await req.response.close();
          case 'huge_body':
            final hugeBody = '${'中' * 15000}${'A' * 10000}'; // > 55 KiB UTF-8
            req.response
              ..statusCode = HttpStatus.ok
              ..write(
                jsonEncode({
                  'tag_name': 'v1.8.0',
                  'html_url':
                      'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
                  'draft': false,
                  'prerelease': false,
                  'body': hugeBody,
                }),
              );
            await req.response.close();
          case 'oversized_response':
            req.response.statusCode = HttpStatus.ok;
            req.response.headers.chunkedTransferEncoding = true;
            final pad = 'X' * (64 * 1024);
            try {
              for (var i = 0; i < 6; i++) {
                req.response.write(pad);
                await req.response.flush();
              }
              await req.response.close();
            } catch (_) {
              // Expected on client abort.
            }
        }
      });

      final service = HttpAppUpdateCheckService(
        endpointOverride: Uri(
          scheme: 'http',
          host: '127.0.0.1',
          port: server.port,
          path: '/repos/BeingNoAbility/PoolDeck/releases/latest',
        ),
      );
      const githubRuntime = AppRuntimeInfo(
        version: '1.7.3',
        distributionChannel: 'github',
      );

      // 1. 200 update available + minimal 3 headers check
      mode = 'update';
      final upd = await service.checkForUpdates(githubRuntime);
      expect(upd.status, AppUpdateCheckStatus.updateAvailable);
      expect(upd.hasUpdate, isTrue);
      expect(upd.latestRelease?.version, '1.8.0');
      expect(upd.latestRelease?.localizedReleaseNotes('zh'), contains('全新功能'));
      expect(upd.latestRelease?.localizedReleaseNotes('en'), contains('New features'));
      expect(lastHeaders['accept'], 'application/vnd.github+json');
      expect(lastHeaders['x-github-api-version'], '2022-11-28');
      expect(lastHeaders['user-agent'], 'PoolDeck');
      expect(lastHeaders.containsKey('authorization'), isFalse);
      expect(lastHeaders.containsKey('cookie'), isFalse);
      expect(lastHeaders.containsKey('accept-language'), isFalse);

      // 2. 200 same version -> upToDate
      mode = 'same';
      final same = await service.checkForUpdates(githubRuntime);
      expect(same.status, AppUpdateCheckStatus.upToDate);
      expect(same.hasUpdate, isFalse);

      // 3. 302 redirect rejected, zero hits to redirect target
      mode = 'redirect';
      final redir = await service.checkForUpdates(githubRuntime);
      expect(redir.status, AppUpdateCheckStatus.networkError);
      expect(redir.errorDetail, contains('302'));
      expect(redirectHits, 0);

      // 4. 429 & 403 x-ratelimit-remaining: 0 -> rateLimited
      mode = '429';
      expect(
        (await service.checkForUpdates(githubRuntime)).status,
        AppUpdateCheckStatus.rateLimited,
      );
      mode = '403_ratelimit';
      expect(
        (await service.checkForUpdates(githubRuntime)).status,
        AppUpdateCheckStatus.rateLimited,
      );
      mode = '403_other';
      expect(
        (await service.checkForUpdates(githubRuntime)).status,
        AppUpdateCheckStatus.networkError,
      );

      // 5. draft & prerelease rejected
      mode = 'draft';
      final draftRes = await service.checkForUpdates(githubRuntime);
      expect(draftRes.status, AppUpdateCheckStatus.networkError);
      expect(draftRes.hasUpdate, isFalse);

      mode = 'prerelease';
      final preRes = await service.checkForUpdates(githubRuntime);
      expect(preRes.status, AppUpdateCheckStatus.networkError);
      expect(preRes.hasUpdate, isFalse);

      // 6. html_url spoofing rejected
      mode = 'spoof_url';
      final spoofRes = await service.checkForUpdates(githubRuntime);
      expect(spoofRes.status, AppUpdateCheckStatus.networkError);
      expect(spoofRes.hasUpdate, isFalse);

      // 7. 32 KiB UTF-8-safe release notes truncation
      mode = 'huge_body';
      final hugeRes = await service.checkForUpdates(githubRuntime);
      expect(hugeRes.status, AppUpdateCheckStatus.updateAvailable);
      final notes = hugeRes.latestRelease!.releaseNotesMarkdown;
      expect(utf8.encode(notes).length, lessThanOrEqualTo(32 * 1024));
      expect(notes.length, lessThanOrEqualTo(32 * 1024));
      expect(notes, isNot(contains('\uFFFD')));

      // 8. 256 KiB streaming response cap
      mode = 'oversized_response';
      final overRes = await service.checkForUpdates(githubRuntime);
      expect(overRes.status, AppUpdateCheckStatus.networkError);
    });

    test('HttpAppUpdateCheckService.isAllowedReleaseUrl enforces strict origin/path allowlist (UPD-02)', () {
      expect(
        HttpAppUpdateCheckService.isAllowedReleaseUrl(
          'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
        ),
        isTrue,
      );
      expect(
        HttpAppUpdateCheckService.isAllowedReleaseUrl(
          'https://github.com/BeingNoAbility/PoolDeck/releases/latest',
        ),
        isTrue,
      );

      for (final bad in const [
        '',
        'http://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
        'https://github.com.evil.com/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
        'https://evil.com/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
        'https://github.com:443/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
        'https://github.com:8443/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
        'https://attacker@github.com/BeingNoAbility/PoolDeck/releases/tag/v1.8.0',
        'https://github.com/BeingNoAbility/PoolDeck/releases/../../Other/Repo',
        'https://github.com/BeingNoAbility/PoolDeck/releases/%2e%2e/%2e%2e/Other/Repo',
        'https://github.com/OtherOwner/PoolDeck/releases/tag/v1.8.0',
        'javascript:alert(1)',
      ]) {
        expect(
          HttpAppUpdateCheckService.isAllowedReleaseUrl(bad),
          isFalse,
          reason: 'Disallowed URL must be rejected: "$bad"',
        );
      }
    });

    test('PRIVACY.md discloses optional manual-only non-Play update check in EN and ZH', () {
      final privacy = File('PRIVACY.md').readAsStringSync();
      expect(privacy, contains('GitHub Releases API'));
      expect(privacy, contains('zero background update polling'));
      expect(privacy, contains('检查更新'));
      expect(privacy, contains('无后台静默轮询'));
    });
  });
}
