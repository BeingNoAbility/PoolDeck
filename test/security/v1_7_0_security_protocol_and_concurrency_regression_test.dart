import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_http_transfer_client.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/security/x509_self_signed_generator.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/apps/app_deployment_wizards.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

/// Simulates a Dart `--obfuscate` mangled subclass of [PoolDeckException]
/// whose `toString()` emits a short random identifier like `_AK: ...`.
class _AK extends PoolDeckException {
  const _AK(super.message);

  @override
  String get errorTypeName => '_AK';
}

class _ObfuscationProbeViewModel extends SessionScopedViewModel {
  Future<void> triggerLoadError(Object error) => runSingleLoad<void>(
        isConnected: true,
        force: true,
        fetch: () async => throw error,
        apply: (_) {},
      );

  Future<bool> triggerMutationError(Object error) => runMutation(
        () async => throw error,
      );
}

class _UnavailablePinVault extends InMemorySecureVaultService {
  @override
  Future<VaultReadResult<String>> readPinnedFingerprintResult(
    String serverKey,
  ) async {
    return const VaultUnavailable<String>('Keychain locked');
  }

  @override
  Future<String?> getPinnedFingerprint(String serverKey) async {
    throw const VaultUnavailableException('Keychain locked');
  }
}

class _FailingWriteSecureStorage extends FlutterSecureStorage {
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw StateError('Simulated OS Keychain write failure');
  }
}

class _AlwaysFailSecureStorage extends FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      throw StateError('Simulated OS Keychain read unavailable');

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      throw StateError('Simulated OS Keychain write unavailable');

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      throw StateError('Simulated OS Keychain delete unavailable');
}

class _FailApiKeyWriteStorage extends FlutterSecureStorage {
  final Map<String, String> _store = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _store[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key.contains('api_key')) {
      throw StateError('Simulated Keychain failure strictly on saveApiKey');
    }
    if (value != null) _store[key] = value;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _store.remove(key);
}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream.empty();
}

class _PreListenerDropRpcClient extends TrueNasRpcClient {
  @override
  bool get isConnected => false;

  @override
  Future<dynamic> call(
    String method, [
    List<dynamic> params = const [],
    Duration? timeout,
    bool bypassQueue = false,
  ]) async =>
      777;

  @override
  Stream<Map<String, dynamic>> subscribe(String collection) =>
      const Stream<Map<String, dynamic>>.empty();
}

class _StubFailedJobRpcClient extends TrueNasRpcClient {
  @override
  Stream<TrueNasJobProgress> trackJobById(
    int jobId, {
    String methodLabel = 'job',
    Duration pollInterval = const Duration(milliseconds: 50),
    Duration? maxWait,
  }) =>
      Stream<TrueNasJobProgress>.fromIterable([
        TrueNasJobProgress(
          jobId: jobId,
          method: methodLabel,
          state: 'FAILED',
          percent: 50,
          error: 'Corrupt config archive',
        ),
      ]);
}

class _FlakyScrutinyClient implements ScrutinyRestClient {
  int detailAttempts = 0;

  static const _summary = ScrutinyDeviceSummaryDto(
    detailKey: 'wwn-flaky-1',
    wwn: 'wwn-flaky-1',
    deviceName: 'sdc',
    serialNumber: 'SN-FLAKY-001',
    modelName: 'ST16000NM001G',
    firmware: 'SN03',
    protocol: 'ATA',
    deviceStatusBitmask: 0,
    temperatureCelsius: 36,
  );

  @override
  Future<List<ScrutinyDeviceSummaryDto>> fetchSummary() async =>
      const [_summary];

  @override
  Future<ScrutinySmartDetailsDto?> fetchDeviceDetails(
    ScrutinyDeviceSummaryDto summary, {
    String durationKey = 'week',
  }) async {
    detailAttempts++;
    if (detailAttempts == 1) {
      throw const SocketException('Transient Wi-Fi packet drop');
    }
    return ScrutinySmartDetailsDto(
      summary: summary,
      powerOnHours: 12000,
      reallocatedSectors: 0,
      currentPendingSectors: 0,
      offlineUncorrectable: 0,
    );
  }
}

void main() {
  group('v1.7.0 Security, Protocol, Concurrency & Hardware Engine Regressions', () {
    test('[MAIN-06] Official Catalog community train propagates into CatalogAppDetailsDto', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      await strict.server.start();
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final repo = bundle.session;
      addTearDown(repo.disconnect);
      await repo.connect(
        profile: NasServerProfile(
          id: 'cat-train-25',
          name: 'Catalog NAS',
          lanHost: '127.0.0.1',
          lanPort: strict.server.port,
          useTls: false,
        ),
        apiKey: '1-demo-pooldeck-key',
      );

      final details = await bundle.apps.fetchCatalogAppDetails(
        appName: 'qbittorrent',
        train: 'community',
      );
      expect(details.summary.train, 'community');

      // Install + delete an official catalog app (NOT custom): MUST omit
      // `force_remove_custom_app: true`, otherwise TrueNAS rejects with [EINVAL].
      await for (final p in bundle.apps.installCatalogApp(
        appName: 'qbittorrent',
        catalogApp: 'qbittorrent',
        train: details.summary.train,
        values: const {'TZ': 'UTC'},
      )) {
        expect(p.isFailed, isFalse, reason: 'install failed: ${p.error}');
      }
      await for (final p in bundle.apps.deleteApp('qbittorrent')) {
        expect(p.isFailed, isFalse, reason: 'catalog delete failed: ${p.error}');
      }
      expect(strict.validator.violations, isEmpty);
    });

    test('[SEC-01] getPinnedFingerprint fails closed (never silently degrades to null)', () async {
      final vault = _UnavailablePinVault();
      await expectLater(
        () => vault.getPinnedFingerprint('10.0.0.10:443'),
        throwsA(isA<VaultUnavailableException>()),
      );
      final res = await vault.readPinnedFingerprintResult('10.0.0.10:443');
      expect(res.isUnavailable, isTrue);
    });

    test('[SEC-02] ConfigVault enforces HMAC-always, lowercase hash dir, canonical containment & non-empty SHA-256', () async {
      final tmp = await Directory.systemTemp.createTemp('pooldeck_cv_sec02_');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });

      final volatileVault = LocalFileConfigVaultService(
        rootDirectory: tmp,
        masterKeyProvider: () async => List<int>.filled(32, 7),
        isVolatileKeyProvider: () => true,
      );
      await expectLater(
        () => volatileVault.saveOfficialBackupBytes(
          serverId: 'srv-1',
          hostname: 'nas-home',
          truenasVersion: '25.10.7',
          filename: 'config.tar',
          bytes: const [1, 2, 3, 4],
          includesSecretSeed: true,
          includesPoolKeys: true,
        ),
        throwsA(isA<ConfigVaultKeychainUnavailableException>()),
      );
      // Unencrypted backups MUST also refuse saving unsigned BEFORE writing any
      // orphan archive file to disk when OS Keychain is volatile.
      await expectLater(
        () => volatileVault.saveOfficialBackupBytes(
          serverId: 'srv-1',
          hostname: 'nas-home',
          truenasVersion: '25.10.7',
          filename: 'config-plain.tar',
          bytes: const [1, 2, 3, 4],
          includesSecretSeed: false,
          includesPoolKeys: false,
        ),
        throwsA(isA<ConfigVaultKeychainUnavailableException>()),
      );
      final volatileArchivesDir = Directory(
        '${tmp.path}/${LocalFileConfigVaultService.serverDirNameFor('srv-1')}/archives',
      );
      expect(
        volatileArchivesDir.existsSync()
            ? volatileArchivesDir.listSync().length
            : 0,
        0,
        reason: 'Volatile refusal MUST fail before writing any orphan archive file!',
      );

      final dirA = LocalFileConfigVaultService.serverDirNameFor('srv.1');
      final dirB = LocalFileConfigVaultService.serverDirNameFor('srv:1');
      final dirUpper = LocalFileConfigVaultService.serverDirNameFor('SRV.1');
      expect(dirA, isNot(equals(dirB)));
      expect(dirA, isNot(equals(dirUpper)));
      expect(dirA, equals(dirA.toLowerCase()));

      final okVault = LocalFileConfigVaultService(
        rootDirectory: tmp,
        masterKeyProvider: () async => List<int>.filled(32, 9),
      );
      final saved = await okVault.saveOfficialBackupBytes(
        serverId: 'srv-1',
        hostname: 'nas-home',
        truenasVersion: '25.10.7',
        filename: 'config.tar',
        bytes: utf8.encode('real-backup-payload'),
        includesSecretSeed: false,
        includesPoolKeys: false,
      );
      expect(saved.sha256Hex.length, 64);
      final roundTrip = await okVault.readOfficialBackupBytes(
        serverId: 'srv-1',
        backupId: saved.id,
      );
      expect(utf8.decode(roundTrip), 'real-backup-payload');

      // Symlink escape inside archives/ pointing outside vault MUST be blocked even when payload & HMAC match!
      final outsideSecret = File('${tmp.path}/outside_secret.txt');
      await outsideSecret.writeAsString('real-backup-payload');
      final archiveFile = File(saved.localPath);
      await archiveFile.delete();
      await Link(saved.localPath).create(outsideSecret.path);
      await expectLater(
        () => okVault.readOfficialBackupBytes(
          serverId: 'srv-1',
          backupId: saved.id,
        ),
        throwsA(isA<ConfigVaultIntegrityException>()),
      );
      await Link(saved.localPath).delete();
      await archiveFile.writeAsString('real-backup-payload');

      // Tampering backups.json (e.g. forged path traversal / blank sha256) triggers ConfigVaultIntegrityException
      final backupsFile = File(
        '${tmp.path}/${LocalFileConfigVaultService.serverDirNameFor('srv-1')}/backups.json',
      );
      await backupsFile.writeAsString(
        jsonEncode({
          'v': 1,
          'records': [
            {
              'id': 'forged-1',
              'serverId': 'srv-1',
              'hostname': 'nas-home',
              'truenasVersion': '25.10.7',
              'filename': 'outside.txt',
              'archiveFileName': '../outside.txt',
              'localPath': '${tmp.path}/outside.txt',
              'sizeBytes': 10,
              'sha256Hex': '',
              'includesSecretSeed': false,
              'includesPoolKeys': false,
              'createdAt': DateTime.now().toIso8601String(),
            },
          ],
        }),
      );
      await expectLater(
        () => okVault.readOfficialBackupBytes(
          serverId: 'srv-1',
          backupId: 'forged-1',
        ),
        throwsA(isA<ConfigVaultIntegrityException>()),
      );
    });

    test('[SEC-03] Compose linter catches YAML anchor bomb & all 4 container escape patterns', () {
      const linter = ComposeAdapterAndLinter();

      const yamlBomb = '''
a: &a ["x","x","x","x","x","x","x","x","x","x"]
b: &b [*a,*a,*a,*a,*a,*a,*a,*a,*a,*a]
c: &c [*b,*b,*b,*b,*b,*b,*b,*b,*b,*b]
d: &d [*c,*c,*c,*c,*c,*c,*c,*c,*c,*c]
e: &e [*d,*d,*d,*d,*d,*d,*d,*d,*d,*d]
services:
  boom:
    image: alpine:3.20
    labels: *e
''';
      final bombRes = linter.analyze(yamlBomb);
      expect(bombRes.isValidYaml, isFalse);

      const escapeYaml = r'''
services:
  evil:
    image: alpine:3.20
    cgroup: host
    device_cgroup_rules:
      - 'a *:* rwm'
    env_file:
      - /etc/shadow
    devices:
      - source: /dev/sda
        target: /dev/sda
    volumes:
      - ${SOCK:-/var/run/docker.sock}:/docker.sock
      - ../../../etc:/hostetc
      - evil_vol:/data
volumes:
  evil_vol:
    driver_opts:
      device: /etc
secrets:
  host_key:
    file: /etc/passwd
''';
      final res = linter.analyze(escapeYaml);
      expect(res.isValidYaml, isTrue);
      final highRisks = res.risks
          .where((r) => r.severity == ComposeRiskSeverity.high)
          .toList();
      expect(highRisks.length, greaterThanOrEqualTo(5));

      // Dedicated cgroup: host check so removing 'cgroup' from namespace list is caught
      final cgroupRes = linter.analyze('''
services:
  cg:
    image: alpine:3.20
    cgroup: host
''');
      expect(
        cgroupRes.risks.any((r) => r.severity == ComposeRiskSeverity.high),
        isTrue,
      );
    });

    test('[SEC-05] External store blocks trailing-dot loopback & [::], Scrutiny enforces 8 MB cap', () async {
      expect(
        ExternalAppStoreService.isAllowedStoreUri(
          Uri.parse('https://localhost./store.zip'),
        ),
        isFalse,
      );
      expect(
        ExternalAppStoreService.isAllowedStoreUri(
          Uri.parse('https://nas.local./store.zip'),
        ),
        isFalse,
      );
      expect(
        ExternalAppStoreService.isAllowedStoreUri(
          Uri.parse('https://[::]/store.zip'),
        ),
        isFalse,
      );
      expect(
        ExternalAppStoreService.isPrivateOrLoopbackAddress(
          InternetAddress('::'),
        ),
        isTrue,
      );
      expect(
        ExternalAppStoreService.isPrivateOrLoopbackAddress(
          InternetAddress('0.0.0.0'),
        ),
        isTrue,
      );
      expect(
        ExternalAppStoreService.isAllowedStoreUri(
          Uri.parse('https://github.com/IceWhaleTech/CasaOS-AppStore/archive/refs/heads/main.zip'),
        ),
        isTrue,
      );

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        final chunk = List<int>.filled(256 * 1024, 0x20);
        for (var i = 0; i < 36; i++) {
          req.response.add(chunk);
        }
        await req.response.close();
      });

      final client = HttpScrutinyRestClient(
        baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
      );
      await expectLater(
        () => client.fetchSummary(),
        throwsA(isA<HttpException>()),
      );
    });

    test('[SEC-07] OsBridgeService.openNativeWebUi rejects non-http/https schemes strictly', () async {
      const bridge = OsBridgeService();
      expect(
        await bridge.openNativeWebUi(Uri.parse('httpexploit://evil.example/a')),
        isFalse,
      );
      expect(
        await bridge.openNativeWebUi(Uri.parse('file:///etc/passwd')),
        isFalse,
      );
      expect(
        await bridge.openNativeWebUi(Uri.parse('smb://10.0.0.5/share')),
        isFalse,
      );
    });

    test('[SEC-08] Semantic preview redaction masks secret/token/key/webhook fields', () {
      final redacted = SystemOpsRepository.redactSensitivePreview({
        'bot_token': '123:abc',
        'client_secret': 'supersecret',
        'incoming_webhook': 'https://hooks.slack.com/services/T/B/X',
        'api_key': 'raw-key',
        'username': 'admin',
        'public_key': 'ssh-ed25519 AAAA...',
      });
      expect(redacted['bot_token'], '••••••');
      expect(redacted['client_secret'], '••••••');
      expect(redacted['incoming_webhook'], '••••••');
      expect(redacted['api_key'], '••••••');
      expect(redacted['username'], 'admin');
      expect(redacted['public_key'], 'ssh-ed25519 AAAA...');
    });

    test('[SEC-10/11] Concurrent subscribe coalesces & TrueNasJobFailedException is decoupled from TrueNasConnectionException', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      await strict.server.start();
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      addTearDown(repo.disconnect);
      await repo.connect(
        profile: NasServerProfile(
          id: 'sub-coalesce-25',
          name: 'Sub NAS',
          lanHost: '127.0.0.1',
          lanPort: strict.server.port,
          useTls: false,
        ),
        apiKey: '1-demo-pooldeck-key',
      );

      final sub1Done = Completer<void>();
      final sub1 = rpc.subscribe('core.get_jobs').listen(
            (_) {},
            onDone: () {
              if (!sub1Done.isCompleted) sub1Done.complete();
            },
          );
      final sub2 = rpc.subscribe('core.get_jobs').listen((_) {});
      final sub3 = rpc.subscribe('core.get_jobs').listen((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub2.cancel();
      await sub3.cancel();

      // [SEC-11] Pre-listener job disconnect error MUST be buffered and delivered
      // when caller attaches to `controller.stream` (never dropped when !controller.hasListener).
      final dropRpc = _PreListenerDropRpcClient();
      addTearDown(dropRpc.dispose);
      await expectLater(
        () async {
          await for (final _ in dropRpc.callJob('disk.wipe', const ['sdb'])) {}
        },
        throwsA(isA<TrueNasConnectionException>()),
      );

      // [SEC-11] TrueNasJobRunner.awaitJobById(allowDisconnectAsReboot: true) MUST
      // still throw TrueNasJobFailedException on explicit FAILED job (never treat as reboot!).
      final failedJobRpc = _StubFailedJobRpcClient();
      addTearDown(failedJobRpc.dispose);
      final jobRunner = TrueNasJobRunner(failedJobRpc);
      await expectLater(
        () => jobRunner.awaitJobById(
          99,
          methodLabel: 'config.upload',
          allowDisconnectAsReboot: true,
        ),
        throwsA(isA<TrueNasJobFailedException>()),
      );

      // [SEC-10] disconnect() MUST close surviving Server A subscription streams!
      await rpc.disconnect();
      expect(rpc.isConnected, isFalse);
      await sub1Done.future.timeout(const Duration(seconds: 2));
      await sub1.cancel();

      // [SEC-09] Stale connect() TimeoutException MUST NOT tear down newer active session!
      final blackhole = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final acceptedSockets = <Socket>[];
      final blackholeSub = blackhole.listen((s) => acceptedSockets.add(s));
      addTearDown(() async {
        await blackholeSub.cancel();
        for (final s in acceptedSockets) {
          s.destroy();
        }
        await blackhole.close();
      });
      final raceRpc = TrueNasRpcClient();
      addTearDown(raceRpc.dispose);
      final badFuture = raceRpc.connect(
        Uri.parse('ws://127.0.0.1:${blackhole.port}/api/current'),
        connectTimeout: const Duration(milliseconds: 180),
      );
      final badExpect = expectLater(
        badFuture,
        throwsA(isA<TrueNasConnectionException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final goodFuture = raceRpc.connect(strict.server.wsUri);
      await goodFuture;
      await badExpect;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(raceRpc.isConnected, isTrue);
      expect(await raceRpc.call('core.ping'), 'pong');

      // Runtime ApiSchemaIncompatibleException lock enforcement
      raceRpc.setIncompatibleLocks(const {
        'pool.create': ['schema mismatch'],
      });
      expect(
        () => raceRpc.assertMethodAllowed('pool.create'),
        throwsA(isA<ApiSchemaIncompatibleException>()),
      );
      await raceRpc.disconnect();

      // [SEC-12] setBiometricLockEnabled(false) MUST write authoritatively and throw on failure
      final failingVault = KeychainSecureVaultService(
        storage: _FailingWriteSecureStorage(),
      );
      await expectLater(
        () => failingVault.setBiometricLockEnabled(false),
        throwsA(isA<VaultUnavailableException>()),
      );
    });

    test('[SEC-14] TrueNAS 27.0 2FA auth.login_ex_continue omits reconnect_token under StrictTrueNasSchemaValidator', () async {
      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        requireTwoFactor: true,
      );
      await strict.server.start();
      addTearDown(strict.server.stop);

      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      addTearDown(repo.disconnect);

      final profile = NasServerProfile(
        id: 'tfa-27',
        name: '2FA 27 NAS',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
      );

      await expectLater(
        () => repo.connect(
          profile: profile,
          username: strict.server.validUsername,
          password: strict.server.validPassword,
        ),
        throwsA(isA<TwoFactorRequiredException>()),
      );
      await repo.connect(
        profile: profile,
        username: strict.server.validUsername,
        password: strict.server.validPassword,
        otpToken: '123456',
      );
      expect(repo.isConnected, isTrue);
      expect(strict.validator.violations, isEmpty);
    });

    test('[SEC-15] SHARING_ADMIN delegated admin with *_READ + *_WRITE is NOT locked as serverReadOnly', () {
      final delegated = AuthUserDto.fromJson({
        'pw_name': 'share_ops',
        'pw_uid': 1005,
        'privilege': {
          'roles': ['SHARING_READ', 'SHARING_WRITE'],
          'web_shell': false,
        },
      });
      expect(delegated.isServerReadOnly, isFalse);

      final readonlyOnly = AuthUserDto.fromJson({
        'pw_name': 'auditor',
        'pw_uid': 1006,
        'privilege': {
          'roles': ['READONLY_ADMIN'],
          'web_shell': false,
        },
      });
      expect(readonlyOnly.isServerReadOnly, isTrue);
    });

    test('[SEC-16/17/18 + MAIN-05] SMART raw-only ATA, SAS defects, REMOVED critical, recursive REPLACING vdevs, awk exclusion & Scrutiny retry', () async {
      const dummySummary = ScrutinyDeviceSummaryDto(
        detailKey: 'wwn-1',
        wwn: 'wwn-1',
        deviceName: 'sdb',
        serialNumber: 'SN-001',
        modelName: 'ST16000NM001G',
        firmware: 'SN03',
        protocol: 'ATA',
        deviceStatusBitmask: 0,
      );

      // [SEC-16] Omitting raw_value MUST yield null (never fall back to normalized value=100!)
      final ataNoRaw = ScrutinySmartDetailsDto.fromDetailsResponse(
        fallbackSummary: dummySummary,
        json: {
          'data': {
            'smart_results': [
              {
                'attrs': {
                  '5': {'value': 100, 'worst': 100, 'thresh': 10},
                  '197': {'value': 200, 'worst': 200, 'thresh': 0},
                  '198': {'value': 100, 'worst': 100, 'thresh': 0},
                },
              },
            ],
          },
        },
      );
      expect(ataNoRaw.reallocatedSectors, isNull);
      expect(ataNoRaw.currentPendingSectors, isNull);
      expect(ataNoRaw.offlineUncorrectable, isNull);
      expect(ataNoRaw.hasCriticalAtaDefects, isFalse);

      final ataWithRaw = ScrutinySmartDetailsDto.fromDetailsResponse(
        fallbackSummary: dummySummary,
        json: {
          'data': {
            'smart_results': [
              {
                'attrs': {
                  '5': {'value': 100, 'raw_value': 3},
                  '197': {'value': 200, 'raw_value': 0},
                  '198': {'value': 100, 'raw_value': 0},
                },
              },
            ],
          },
        },
      );
      expect(ataWithRaw.reallocatedSectors, 3);
      expect(ataWithRaw.currentPendingSectors, 0);
      expect(ataWithRaw.offlineUncorrectable, 0);
      expect(ataWithRaw.hasCriticalAtaDefects, isTrue);

      final sasDetails = ScrutinySmartDetailsDto.fromDetailsResponse(
        fallbackSummary: dummySummary,
        json: {
          'data': {
            'smart_results': [
              {
                'attrs': {
                  'scsi_grown_defect_list': {'raw_value': 7},
                  'scsi_error_counter_log_read_total_uncorrected_errors': {
                    'raw_value': 2,
                  },
                },
              },
            ],
          },
        },
      );
      expect(sasDetails.scsiGrownDefectList, 7);
      expect(sasDetails.scsiUncorrectedReadErrors, 2);
      expect(sasDetails.hasCriticalScsiDefects, isTrue);

      final nestedVdev = VdevTopologyDto.fromJson({
        'type': 'RAIDZ1',
        'status': 'DEGRADED',
        'children': [
          {
            'type': 'REPLACING',
            'status': 'DEGRADED',
            'children': [
              {'type': 'DISK', 'disk': 'sdb', 'status': 'OFFLINE'},
              {'type': 'DISK', 'disk': 'sdi', 'status': 'ONLINE'},
            ],
          },
        ],
      });
      expect(nestedVdev.members.map((m) => m.diskName), containsAll(['sdb', 'sdi']));

      const evaluator = DiskNativeHealthEvaluator();
      final removedHealth = evaluator.evaluate(
        deviceName: 'sdc',
        vdevStatus: 'REMOVED',
        disk: null,
      );
      expect(removedHealth.tier, DiskNativeHealthTier.critical);

      const smartUc = SmartTestScheduleUseCase();
      final cmd = smartUc.buildSmartctlCommand(
        mode: SmartTestMode.short,
        scope: SmartTestTargetScope.allDisks,
      );
      expect(cmd, contains('zd'));
      expect(cmd, contains('loop'));
      if (Platform.isLinux) {
        final awkMatch = RegExp(r"awk '([^']+)'").firstMatch(cmd);
        expect(awkMatch, isNotNull);
        final sampleLsblk = [
          'NAME="/dev/sda" TYPE="disk" TRAN="sata"',
          'NAME="/dev/nvme0n1" TYPE="disk" TRAN="nvme"',
          'NAME="/dev/sdb" TYPE="disk" TRAN="usb"',
          'NAME="/dev/zd0" TYPE="disk" TRAN=""',
          'NAME="/dev/zram0" TYPE="disk" TRAN=""',
          'NAME="/dev/loop0" TYPE="disk" TRAN=""',
          'NAME="/dev/dm-0" TYPE="disk" TRAN=""',
          'NAME="/dev/vda" TYPE="disk" TRAN="virtio"',
          'NAME="/dev/sr0" TYPE="rom" TRAN="sata"',
        ].join('\n');
        final proc = await Process.run('sh', [
          '-c',
          "printf '%s\\n' '${sampleLsblk.replaceAll("'", "'\\''")}' | awk '${awkMatch!.group(1)}'",
        ]);
        expect(proc.exitCode, 0);
        final selected = (proc.stdout as String)
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        expect(selected, equals(['/dev/sda', '/dev/nvme0n1']));
      }

      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      await strict.server.start();
      addTearDown(strict.server.stop);
      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final repo = bundle.session;
      addTearDown(repo.disconnect);
      await repo.connect(
        profile: NasServerProfile(
          id: 'scrutiny-retry',
          name: 'Retry NAS',
          lanHost: '127.0.0.1',
          lanPort: strict.server.port,
          useTls: false,
          scrutinyBaseUrl: 'http://127.0.0.1:8080',
        ),
        apiKey: '1-demo-pooldeck-key',
      );
      final snap = await bundle.snapshot.fetchDashboardSnapshot();
      final flakyClient = _FlakyScrutinyClient();
      final scrutinyVm = ScrutinyViewModel(
        sessionRepository: repo,
        clientOverride: flakyClient,
      );
      addTearDown(scrutinyVm.dispose);
      await scrutinyVm.syncForSnapshot(snap.installedApps, force: true);
      final matched = scrutinyVm.matchSummaryForDisk(
        deviceName: 'sdc',
        disk: const DiskDto(
          name: 'sdc',
          serial: 'SN-FLAKY-001',
          model: 'ST16000NM001G',
          sizeBytes: 16000000000000,
          type: 'HDD',
        ),
      );
      expect(matched, isNotNull);
      for (var i = 0; i < 30; i++) {
        if (scrutinyVm.cachedDetailsFor(matched!) != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(flakyClient.detailAttempts, greaterThanOrEqualTo(2));
      expect(scrutinyVm.cachedDetailsFor(matched!)?.powerOnHours, 12000);
    });

    test('[SEC-01/15B] Keychain-Unavailable TOFU "Trust for This Session Only" succeeds over real TLS with zero minted keys; saveApiKey failure still revokes minted key', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
      await strict.server.start();
      addTearDown(strict.server.stop);

      final generated = await const X509SelfSignedGenerator().generate(
        commonName: '127.0.0.1',
        sanList: const ['IP:127.0.0.1'],
      );
      final secCtx = SecurityContext()
        ..useCertificateChainBytes(utf8.encode(generated.certificatePem))
        ..usePrivateKeyBytes(utf8.encode(generated.privateKeyPem));
      final tlsServer = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        secCtx,
      );
      addTearDown(() => tlsServer.close(force: true));

      tlsServer.listen((HttpRequest req) async {
        final clientWs = await WebSocketTransformer.upgrade(req);
        final backendWs = await WebSocket.connect(
          'ws://127.0.0.1:${strict.server.port}/api/current',
        );
        clientWs.listen(
          (msg) => backendWs.add(msg),
          onDone: () => backendWs.close(),
        );
        backendWs.listen(
          (msg) => clientWs.add(msg),
          onDone: () => clientWs.close(),
        );
      });

      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      final brokenVault = KeychainSecureVaultService(
        storage: _AlwaysFailSecureStorage(),
      );
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: brokenVault,
        endpointResolver: EndpointResolver(),
      );
      addTearDown(repo.disconnect);
      final vm = ConnectionViewModel(
        repository: repo,
        vaultService: brokenVault,
        discoveryService: _IdleDiscovery(),
      );
      addTearDown(vm.dispose);

      final profile = NasServerProfile(
        id: 'keychain-down-tls',
        name: 'Keychain Down TLS',
        lanHost: '127.0.0.1',
        lanPort: tlsServer.port,
        useTls: true,
      );

      // Step 1: Fail-Closed TOFU triggers Keychain-Unavailable challenge with real fingerprint
      final step1 = await vm.connectServer(
        profile: profile,
        username: strict.server.validUsername,
        password: strict.server.validPassword,
      );
      expect(step1, isFalse);
      expect(vm.pendingCertChallenge, isNotNull);
      expect(vm.pendingCertChallenge!.isKeychainUnavailable, isTrue);
      expect(
        vm.pendingCertChallenge!.certificate.sha256Fingerprint,
        isNotEmpty,
      );

      // Step 2: User chooses "Trust for This Session Only" -> connects strictly in RAM
      final step2 = await vm.acceptPendingCertificateForSessionOnlyAndRetry();
      expect(step2, isTrue, reason: 'Session-only TOFU recovery failed: ${vm.errorMessage}');
      expect(vm.isConnected, isTrue);
      expect(
        repo.activeProfile?.credentialMode,
        CredentialPersistenceMode.sessionOnly,
      );
      expect(repo.activeProfile?.apiKeyId, isNull);
      await vm.disconnect();

      // Step 3: Negative security invariant — when saveApiKey throws AFTER
      // issueDeviceApiKey mints a TrueNAS key, SessionRepository MUST revoke the
      // newly minted key, disconnect, and rethrow VaultUnavailableException!
      final failKeyVault = KeychainSecureVaultService(
        storage: _FailApiKeyWriteStorage(),
      );
      final rpc2 = TrueNasRpcClient();
      addTearDown(rpc2.dispose);
      final repo2 = SessionRepository(
        rpcClient: rpc2,
        vaultService: failKeyVault,
        endpointResolver: EndpointResolver(),
      );
      addTearDown(repo2.disconnect);
      final plainProfile = NasServerProfile(
        id: 'fail-apikey-write',
        name: 'Fail API Key Write',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
      );
      final beforeDeletes =
          strict.validator.validatedMethodCounts['api_key.delete'] ?? 0;
      await expectLater(
        () => repo2.connect(
          profile: plainProfile,
          username: strict.server.validUsername,
          password: strict.server.validPassword,
          credentialMode: CredentialPersistenceMode.issueDeviceApiKey,
        ),
        throwsA(isA<VaultUnavailableException>()),
      );
      expect(repo2.isConnected, isFalse);
      expect(
        strict.validator.validatedMethodCounts['api_key.create'] ?? 0,
        greaterThan(0),
      );
      expect(
        strict.validator.validatedMethodCounts['api_key.delete'] ?? 0,
        greaterThan(beforeDeletes),
        reason: 'Minted API key MUST be revoked when Keychain saveApiKey throws!',
      );
    });

    test('[SEC-02/03] Direct secret backup export enforces 0600 POSIX permissions, DNS-rebinding SSRF is blocked, and webhook token URLs are redacted', () async {
      // 1. Direct export permission hardening (0600 on POSIX)
      final tmp = await Directory.systemTemp.createTemp('pooldeck_export_0600_');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });
      final cv = LocalFileConfigVaultService(
        rootDirectory: tmp,
        masterKeyProvider: () async => List<int>.filled(32, 3),
      );
      final exportedPath = '${tmp.path}${Platform.pathSeparator}secret_backup.tar';
      final outFile = await cv.writeExportedBackupFile(
        serverId: 'srv-direct',
        destinationPath: exportedPath,
        bytes: utf8.encode('secretseed-tar-bytes'),
        containsSecrets: true,
      );
      expect(await outFile.exists(), isTrue);
      if (!Platform.isWindows && !Platform.isAndroid) {
        final mode = (await outFile.stat()).mode & 0x1ff;
        expect(
          mode,
          equals(0x180),
          reason: 'Direct secret backup export MUST have 0600 owner-only permissions (got 0${mode.toRadixString(8)})',
        );
      }

      // 2. DNS-rebinding SSRF blocked before TCP connect via dnsLookupOverride
      for (final maliciousIp in ['127.0.0.1', '169.254.169.254', 'fc00::1']) {
        final extSvc = ExternalAppStoreService(
          inMemoryOnly: true,
          dnsLookupOverride: (_) async => [InternetAddress(maliciousIp)],
        );
        await expectLater(
          () => extSvc.addOrSyncSource(
            id: 'rebind-test',
            name: 'RebindTest',
            zipUrl: 'https://rebind.example/apps.zip',
          ),
          throwsA(isA<UnsafeExternalStoreArchiveException>()),
          reason: 'DNS resolution to $maliciousIp MUST be blocked as SSRF!',
        );
      }

      // 3. DingTalk / Telegram webhook token query params redacted in Dry-Run preview
      final redacted = SystemOpsRepository.redactSensitivePreview({
        'url': 'https://oapi.dingtalk.com/robot/send?access_token=deadbeef1234',
        'attributes': {
          'url': 'https://api.example.com/notify?token=secret999',
          'host': 'smtp.example.com',
        },
      }) as Map<String, dynamic>;
      expect(redacted['url'], equals('••••••'));
      expect((redacted['attributes'] as Map)['url'], equals('••••••'));
      expect((redacted['attributes'] as Map)['host'], equals('smtp.example.com'));
    });

    test('[W0-P0/P1] Windows icacls grants Modify (M)/(OI)(CI)(M), formatUserError resists --obfuscate, and App upgrade changelog preserves bilingual messages', () {
      // 1. Windows NTFS icacls arguments include Modify (DELETE + R + W)
      final dirArgs = LocalFileConfigVaultService.buildWindowsIcaclsArgs(
        r'C:\Users\alice\.pooldeck\config_vault',
        username: 'alice',
        isDirectory: true,
      );
      expect(dirArgs, contains('/inheritance:r'));
      expect(dirArgs, contains('/grant:r'));
      expect(dirArgs, contains('alice:(OI)(CI)(M)'));
      expect(dirArgs.join(' '), isNot(contains('(R,W)')));

      final fileArgs = LocalFileConfigVaultService.buildWindowsIcaclsArgs(
        r'C:\Users\alice\.pooldeck\config_vault\backups.json',
        username: 'alice',
      );
      expect(fileArgs, contains('alice:(M)'));
      expect(fileArgs.join(' '), isNot(contains('(R,W)')));

      // 2. formatUserError & SessionScopedViewModel unwrap PoolDeckException
      // directly (and PoolDeckException.toString() never interpolates $runtimeType)
      final zh = AppLocalizationsZh();
      final transportModelsCode = File('lib/domain/models/transport_models.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(
        transportModelsCode,
        isNot(contains(r'$runtimeType')),
        reason: 'PoolDeckException.toString() must use compile-time errorTypeName, never \$runtimeType',
      );
      expect(
        const TrueNasAuthException('Bad token').toString(),
        equals('TrueNasAuthException: Bad token'),
      );
      const obfuscated = _AK('Invalid API credentials');
      expect(obfuscated.toString(), startsWith('_AK:'));
      expect(zh.formatUserError(obfuscated), equals('Invalid API credentials'));
      expect(unwrapPoolDeckErrorMessage(obfuscated), equals('Invalid API credentials'));
      expect(zh.formatUserError(const _AK('   ')), equals(zh.opsActionFailedFallback));
      expect(
        zh.formatUserError(const FormatException('Malformed JSON payload')),
        equals('Malformed JSON payload'),
      );

      // 3. App upgrade plan with changelog preserves Chinese localized title/summary/warnings
      const app = InstalledAppDto(
        id: 'jellyfin',
        name: 'jellyfin',
        state: 'RUNNING',
        version: '1.0.0',
        upgradeAvailable: true,
        customApp: false,
      );
      final basePlan = CuratedAppsUseCase().buildUpgradeAppPlan(app);
      const summary = AppUpgradeSummaryDto(
        latestVersion: '1.1.0',
        latestHumanVersion: '10.10.0_1.1.0',
        upgradeVersion: '1.1.0',
        upgradeHumanVersion: '10.10.0_1.1.0',
        changelog: 'Fixed hardware transcoding regression.',
      );
      final enriched = InstalledAppCard.buildUpgradePlanWithSummary(
        basePlan: basePlan,
        summary: summary,
        l10n: zh,
      );
      expect(enriched.titleMessage, isNotNull);
      expect(enriched.summaryMessage, isNotNull);
      final resolvedZh = zh.resolvePlan(enriched);
      expect(resolvedZh.title, contains('升级'));
      expect(resolvedZh.summary, isNot(equals(basePlan.summary)));
      expect(
        resolvedZh.warnings.any((w) => w.contains('10.10.0_1.1.0')),
        isTrue,
      );
      expect(
        resolvedZh.warnings.any((w) => w.contains('Fixed hardware transcoding regression.')),
        isTrue,
      );
    });

    test('[W3] SingleRpcCommand redacts preview secrets & OrchestratedOperation enforces preFlightMethods before running', () async {
      final cmd = SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage.literal('Save Secret'),
        summaryMessage: const LocalizedMessage.literal('Stores credential'),
        stepTitleMessage: const LocalizedMessage.literal('Step'),
        rpcMethod: 'cloudsync.credentials.create',
        rpcParams: const [
          {
            'name': 'Vault',
            'secret_access_key': 'TOP-SECRET-VALUE-999',
            'password': 'MY-RAW-PASSWORD',
          },
        ],
        redactPreview: true,
        parseResult: (_) {},
      );
      final plan = cmd.toExecutionPlan();
      final previewJson = jsonEncode(plan.steps.single.rpcParamsPreview);
      expect(previewJson, isNot(contains('TOP-SECRET-VALUE-999')));
      expect(previewJson, isNot(contains('MY-RAW-PASSWORD')));
      expect(previewJson, contains('••••••'));

      // OrchestratedOperation preFlightMethods must abort BEFORE side effects run under RO lock
      final rpc = TrueNasRpcClient();
      addTearDown(rpc.dispose);
      rpc.readOnlyEnforced = true;
      var ranSideEffect = false;
      final orchestrated = OrchestratedOperation<void>(
        preFlightMethods: const ['certificate.create'],
        plan: const ExecutionPlan(
          titleMessage: LocalizedMessage.literal('Generate Cert'),
          summaryMessage: LocalizedMessage.literal('Generates ECDSA keypair'),
          steps: [],
        ),
        run: (_, _) async {
          ranSideEffect = true;
        },
      );
      await expectLater(
        () => orchestrated.execute(rpc, TrueNasJobRunner(rpc)),
        throwsA(isA<ReadOnlySessionException>()),
      );
      expect(ranSideEffect, isFalse);

      // TrueNasHttpTransferClient.uploadMultipart MUST independently reject
      // HTTP /_upload writes under Read-Only Inspection Mode (defense-in-depth).
      final transfer = TrueNasHttpTransferClient(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        resolvePinnedFingerprint: (_) async =>
            (pin: null, forceStrictNoRoots: false),
      );
      const profile = NasServerProfile(
        id: 'ro-http-test',
        name: 'RO HTTP Test',
        lanHost: 'nas.local',
      );
      final endpoint = ResolvedEndpoint(
        wsUri: Uri.parse('wss://nas.local/api/current'),
        type: ActiveEndpointType.lan,
        nativeWebUiUri: Uri.parse('https://nas.local'),
        displayHost: 'nas.local:443',
      );
      await expectLater(
        () => transfer.uploadMultipart(
          profile: profile,
          endpoint: endpoint,
          activeSessionApiKey: null,
          rpcMethod: 'config.upload',
          rpcParams: const [],
          filename: 'backup.tar',
          bytes: Uint8List.fromList([1, 2, 3, 4]),
        ),
        throwsA(isA<ReadOnlySessionException>()),
      );

      // SessionScopedViewModel never bakes obfuscated prefixes into loadError / lastActionError
      final probeVm = _ObfuscationProbeViewModel();
      addTearDown(probeVm.dispose);
      await probeVm.triggerLoadError(const _AK('Disk controller offline'));
      expect(probeVm.loadError, equals('Disk controller offline'));
      expect(probeVm.loadError, isNot(contains('_AK')));
      final mutOk = await probeVm.triggerMutationError(const _AK('Quota denied'));
      expect(mutOk, isFalse);
      expect(probeVm.lastActionError, equals('Quota denied'));
      expect(probeVm.lastActionError, isNot(contains('_AK')));

      // DataProtectionRepository.saveReplicationTaskOp redacts encryption_key in preview
      final dpRepo = DataProtectionRepository(
        rpcClient: rpc,
        sessionRepository: SessionRepository(
          rpcClient: rpc,
          vaultService: InMemorySecureVaultService(),
          endpointResolver: EndpointResolver(),
        ),
      );
      final replPlan = dpRepo.saveReplicationTaskOp(
        payload: {
          'name': 'Offsite Backup',
          'direction': 'PUSH',
          'transport': 'SSH',
          'source_datasets': ['tank/photos'],
          'target_dataset': 'backup/photos',
          'encryption': true,
          'encryption_key': '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        },
      ).toExecutionPlan();
      final replJson = jsonEncode(replPlan.steps.first.rpcParamsPreview);
      expect(replJson, isNot(contains('0123456789abcdef')));
      expect(replJson, contains('••••••'));
    });
  });
}
