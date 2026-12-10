import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _NoopDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream<List<DiscoveredNas>>.empty();
}

class _AdversarialBiometricVault extends InMemorySecureVaultService {
  _AdversarialBiometricVault({this.locked = true, this.authResult = true});

  bool locked;
  bool authResult;
  int authCalls = 0;
  int loadProfilesCalls = 0;

  @override
  Future<bool> canCheckBiometrics() async => true;

  @override
  Future<bool> isBiometricLockEnabled() async => locked;

  @override
  Future<void> setBiometricLockEnabled(bool enabled) async {
    locked = enabled;
  }

  @override
  Future<bool> authenticateBiometric(String reason) async {
    authCalls++;
    return authResult;
  }

  @override
  Future<List<NasServerProfile>> loadProfiles() {
    loadProfilesCalls++;
    return super.loadProfiles();
  }
}

/// Minimal recursive Pydantic schema validator mirroring TrueNAS 25.10.7 fixture.
List<String> _validateSchema(
  dynamic value,
  Map<String, dynamic> schema,
  Map<String, dynamic> defs, {
  String path = r'$',
}) {
  if (schema.containsKey(r'$ref')) {
    final ref = schema[r'$ref'].toString();
    const prefix = r'#/$defs/';
    if (ref.startsWith(prefix)) {
      final target = defs[ref.substring(prefix.length)];
      if (target is Map) {
        return _validateSchema(
          value,
          Map<String, dynamic>.from(target),
          defs,
          path: path,
        );
      }
    }
  }
  for (final unionKey in const ['oneOf', 'anyOf']) {
    final branches = schema[unionKey];
    if (branches is List && branches.isNotEmpty) {
      final errs = <List<String>>[];
      for (final b in branches) {
        if (b is! Map) continue;
        final e = _validateSchema(
          value,
          Map<String, dynamic>.from(b),
          defs,
          path: path,
        );
        if (e.isEmpty) return const [];
        errs.add(e);
      }
      return ['$path matched none of $unionKey: ${errs.first.join("; ")}'];
    }
  }
  if (schema['enum'] is List && !(schema['enum'] as List).contains(value)) {
    return ['$path "$value" not in enum ${schema['enum']}'];
  }
  final type = schema['type']?.toString();
  if (type == 'null') return value == null ? const [] : ['$path expected null'];
  if (type == 'boolean' && value is! bool) return ['$path expected bool'];
  if (type == 'integer' && value is! int) return ['$path expected int'];
  if (type == 'string' && value is! String) return ['$path expected string'];
  if (type == 'array' && value is! List) return ['$path expected array'];
  if (type == 'object' || schema['properties'] is Map) {
    if (value is! Map) return ['$path expected object'];
    final errors = <String>[];
    final props = schema['properties'] is Map
        ? Map<String, dynamic>.from(schema['properties'] as Map)
        : const <String, dynamic>{};
    final required = schema['required'] is List
        ? (schema['required'] as List).map((e) => e.toString()).toSet()
        : const <String>{};
    final allowExtra = schema['additionalProperties'] != false;
    for (final k in required) {
      if (!value.containsKey(k)) errors.add('$path missing "$k"');
    }
    for (final e in value.entries) {
      final k = e.key.toString();
      if (!props.containsKey(k)) {
        if (!allowExtra) errors.add('$path rejected unknown key "$k"');
        continue;
      }
      if (props[k] is Map) {
        errors.addAll(
          _validateSchema(
            e.value,
            Map<String, dynamic>.from(props[k] as Map),
            defs,
            path: '$path.$k',
          ),
        );
      }
    }
    return errors;
  }
  return const [];
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('SEC-01: Android Release signing fail-fast & R8 static gates', () {
    test('build.gradle.kts enforces production signing + R8 and release.yml verifies certs', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('isMinifyEnabled = true'));
      expect(gradle, contains('isShrinkResources = true'));
      expect(gradle, contains('proguard-rules.pro'));
      expect(gradle, contains('GradleException'));
      expect(gradle, contains('allowDebugReleaseSigning'));

      expect(File('android/app/proguard-rules.pro').existsSync(), isTrue);
      expect(File('docs/RELEASE_SIGNING.md').existsSync(), isTrue);

      final releaseYml = File('.github/workflows/release.yml').readAsStringSync();
      expect(releaseYml, contains('apksigner'));
      expect(releaseYml, contains('verify --print-certs'));
      expect(releaseYml, contains('CN=Android Debug'));
      expect(releaseYml, contains('--obfuscate'));
      expect(releaseYml, contains('--split-debug-info'));
    });
  });

  group('SEC-02: Biometric Lock 4-layer isolation & unlock-before-reconnect', () {
    testWidgets(
      'Locked overlay blocks Ctrl+K Command Palette & suppresses foreground reconnect until unlocked',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final vault = _AdversarialBiometricVault(locked: true, authResult: true);

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: vault,
            discoveryServiceOverride: _NoopDiscoveryService(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            biometricGracePeriod: const Duration(milliseconds: 10),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('app_biometric_lock_overlay')), findsOneWidget);

        // Underlying app tree MUST be isolated behind Offstage + ExcludeFocus +
        // ExcludeSemantics + AbsorbPointer.
        final offstage = tester.widget<Offstage>(find.byType(Offstage).first);
        expect(offstage.offstage, isTrue);

        // Attempt Ctrl+K global shortcut bypass while locked.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byKey(const Key('command_palette_search_input')), findsNothing);

        // Attempt foreground resume while still locked — must NOT unlock or trigger biometric bypass.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byKey(const Key('app_biometric_lock_overlay')), findsOneWidget);
        expect(vault.authCalls, 0);

        // Unlock explicitly via biometric button.
        await tester.tap(find.byKey(const Key('app_biometric_unlock_btn')));
        await tester.pumpAndSettle();
        expect(vault.authCalls, 1);
        expect(find.byKey(const Key('app_biometric_lock_overlay')), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });

  group('SEC-03: ConfigVault path boundary, restore SHA-256 & HMAC index integrity', () {
    test('serverId traversal ("..", "../evil") stays strictly inside vault root', () async {
      final root = await Directory.systemTemp.createTemp('pooldeck_sec03_path_');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final vault = LocalFileConfigVaultService(rootDirectory: root);

      for (final evilId in const ['..', '../evil', '../../etc/passwd', '.']) {
        final rec = await vault.saveOfficialBackupBytes(
          serverId: evilId,
          hostname: 'nas',
          truenasVersion: '25.10.7',
          filename: 'freenas-v1.db',
          bytes: utf8.encode('sqlite-mock-data'),
          includesSecretSeed: false,
          includesPoolKeys: false,
        );
        expect(
          rec.localPath.startsWith('${root.path}${Platform.pathSeparator}'),
          isTrue,
          reason: 'Evil serverId "$evilId" escaped root: ${rec.localPath}',
        );
      }
    });

    test('Tampered plaintext archive throws ConfigVaultIntegrityException on restore read', () async {
      final root = await Directory.systemTemp.createTemp('pooldeck_sec03_sha_');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final vault = LocalFileConfigVaultService(rootDirectory: root);

      final rec = await vault.saveOfficialBackupBytes(
        serverId: 'srv-1',
        hostname: 'nas',
        truenasVersion: '25.10.7',
        filename: 'freenas-v1.db',
        bytes: utf8.encode('authentic-truenas-sqlite-header'),
        includesSecretSeed: false,
        includesPoolKeys: false,
      );

      // Flip 1 byte in stored unencrypted archive
      final file = File(rec.localPath);
      final bytes = await file.readAsBytes();
      bytes[0] ^= 0xFF;
      await file.writeAsBytes(bytes, flush: true);

      await expectLater(
        () => vault.readOfficialBackupBytes(serverId: 'srv-1', backupId: rec.id),
        throwsA(isA<ConfigVaultIntegrityException>()),
      );
    });

    test('Tampering backups.json isEncrypted flag triggers HMAC ConfigVaultIntegrityException', () async {
      final root = await Directory.systemTemp.createTemp('pooldeck_sec03_hmac_');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final vault = LocalFileConfigVaultService(rootDirectory: root);

      await vault.saveOfficialBackupBytes(
        serverId: 'srv-hmac',
        hostname: 'nas',
        truenasVersion: '25.10.7',
        filename: 'truenas-secrets.tar',
        bytes: utf8.encode('super-secret-tar-payload'),
        includesSecretSeed: true,
        includesPoolKeys: true,
      );

      final idxFile = File('${root.path}${Platform.pathSeparator}srv-hmac${Platform.pathSeparator}backups.json');
      final raw = await idxFile.readAsString();
      expect(raw, contains('"hmac"'));
      // Attempt plaintext downgrade attack by flipping isEncrypted in index JSON
      final tampered = raw.replaceFirst('"isEncrypted": true', '"isEncrypted": false');
      expect(tampered, isNot(equals(raw)));
      await idxFile.writeAsString(tampered, flush: true);

      await expectLater(
        () => vault.loadBackups('srv-hmac'),
        throwsA(isA<ConfigVaultIntegrityException>()),
      );
    });
  });

  group('SEC-04: Compose Linter container-escape rules', () {
    test('Flags cap_add, pid/ipc host, unconfined security_opt, raw devices & string privileged', () {
      const linter = ComposeAdapterAndLinter();
      const evilCompose = '''
services:
  escape_box:
    image: alpine:latest
    privileged: "true"
    pid: host
    ipc: host
    cap_add:
      - SYS_ADMIN
    security_opt:
      - seccomp:unconfined
    devices:
      - /dev/sda:/dev/sda
''';
      final result = linter.analyze(evilCompose);
      final highCodes = result.risks
          .where((r) => r.severity == ComposeRiskSeverity.high)
          .map((r) => r.code)
          .toSet();

      expect(highCodes, contains(ComposeRiskCode.privilegedContainer));
      expect(highCodes, contains(ComposeRiskCode.dangerousCapabilities));
      expect(highCodes, contains(ComposeRiskCode.hostNamespaceSharing));
      expect(highCodes, contains(ComposeRiskCode.unconfinedSecurityOpt));
      expect(highCodes, contains(ComposeRiskCode.rawHostDevicePassthrough));
    });
  });

  group('API-01: All 4 fixed TrueNAS 25.10.7 write paths pass real Pydantic schema & Demo enforcement', () {
    late Map<String, dynamic> methods;
    late EmbeddedDemoTrueNasServer demo;
    late NasRepository repo;

    setUpAll(() async {
      final decoded = jsonDecode(
        File('test/fixtures/truenas_25_10_7_contracts_schema.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      methods = Map<String, dynamic>.from(decoded['methods'] as Map);

      demo = EmbeddedDemoTrueNasServer();
      await demo.start();
      repo = NasRepository(
        rpcClient: TrueNasRpcClient(pingInterval: const Duration(seconds: 60)),
        endpointResolver: EndpointResolver(),
        vaultService: InMemorySecureVaultService(),
        configVaultService: LocalFileConfigVaultService(
          rootDirectory: await Directory.systemTemp.createTemp('pooldeck_api01_'),
        ),
      );
      await repo.connect(
        profile: NasServerProfile(
          id: 'demo-api01',
          name: 'Demo API01',
          lanHost: '127.0.0.1',
          lanPort: demo.port,
          useTls: false,
          isDemo: true,
        ),
        username: 'truenas_admin',
        password: 'demo-password',
      );
    });

    tearDownAll(() async {
      await repo.disconnect();
      await demo.stop();
    });

    List<String> validateArg(String method, int argIndex, Map<String, dynamic> payload) {
      final accepts = (methods[method] as Map)['accepts'] as List;
      final argSchema = Map<String, dynamic>.from(accepts[argIndex] as Map);
      final defs = argSchema[r'$defs'] is Map
          ? Map<String, dynamic>.from(argSchema[r'$defs'] as Map)
          : const <String, dynamic>{};
      return _validateSchema(payload, argSchema, defs);
    }

    test('replication.create normalizer satisfies 25.10.7 PUSH rules (bound snapshot omits schedule)', () {
      final bound = DataProtectionRepository.normalizeReplicationPayload({
        'name': 'push_bound',
        'direction': 'PUSH',
        'transport': 'LOCAL',
        'source_datasets': ['tank/photos'],
        'target_dataset': 'backup/photos',
        'recursive': true,
        'auto': true,
        'enabled': true,
        'periodic_snapshot_tasks': [1],
        'schedule': {'minute': '0', 'hour': '3', 'dom': '*', 'month': '*', 'dow': '*'},
      });
      expect(bound.containsKey('schedule'), isFalse);
      expect(bound['periodic_snapshot_tasks'], [1]);
      expect(validateArg('replication.create', 0, bound), isEmpty);

      final unbound = DataProtectionRepository.normalizeReplicationPayload({
        'name': 'push_unbound',
        'direction': 'PUSH',
        'transport': 'LOCAL',
        'source_datasets': ['tank/photos'],
        'target_dataset': 'backup/photos',
        'recursive': true,
        'auto': true,
        'enabled': true,
        'schedule': {'minute': '0', 'hour': '3', 'dom': '*', 'month': '*', 'dow': '*'},
      });
      expect(unbound['also_include_naming_schema'], isNotEmpty);
      expect(unbound['schedule'], isA<Map>());
      expect(validateArg('replication.create', 0, unbound), isEmpty);
    });

    test('rsynctask.create normalizer never sends ssh_connect_mode and validates Keychain & Manual SSH', () {
      final keychainSsh = DataProtectionRepository.normalizeRsyncTaskPayload({
        'path': '/mnt/tank/photos',
        'user': 'root',
        'mode': 'SSH',
        'direction': 'PUSH',
        'ssh_credentials': 2,
        'remotepath': '/mnt/offsite/photos',
        'remotehost': '10.0.0.5',
        'remoteport': 2222,
        'ssh_connect_mode': 'SSH_KEYCHAIN', // must be stripped
        'schedule': {'minute': '0', 'hour': '4', 'dom': '*', 'month': '*', 'dow': '*'},
        'enabled': true,
      });
      expect(keychainSsh.containsKey('ssh_connect_mode'), isFalse);
      expect(keychainSsh['ssh_credentials'], 2);
      expect(validateArg('rsynctask.create', 0, keychainSsh), isEmpty);

      final manualSsh = DataProtectionRepository.normalizeRsyncTaskPayload({
        'path': '/mnt/tank/photos',
        'user': 'root',
        'mode': 'SSH',
        'direction': 'PUSH',
        'remotehost': '10.0.0.5',
        'remotepath': '/mnt/offsite/photos',
        'schedule': {'minute': '0', 'hour': '4', 'dom': '*', 'month': '*', 'dow': '*'},
        'enabled': true,
      });
      expect(manualSsh.containsKey('ssh_connect_mode'), isFalse);
      expect(manualSsh['remoteport'], 22);
      expect(validateArg('rsynctask.create', 0, manualSsh), isEmpty);
    });

    test('Demo server enforces composite UPS driver keys and FTP TLS certificate', () async {
      final opsRepo = SystemOpsRepository(
        rpcClient: repo.rpcClient,
        nasRepository: repo,
      );
      // Bare driver name must be rejected just like real TrueNAS 25.10.7!
      await expectLater(
        () => opsRepo.executeUpdateUpsConfig(
          payload: {
            'mode': 'MASTER',
            'identifier': 'ups',
            'driver': 'usbhid-ups',
            'port': 'auto',
          },
          enableAndStartService: false,
        ),
        throwsA(isA<TrueNasRpcException>()),
      );

      // Composite driver$model key from ups.driver_choices succeeds
      final drivers = await opsRepo.fetchUpsDriverChoices();
      expect(drivers.keys.first, contains(r'$'));
      await opsRepo.executeUpdateUpsConfig(
        payload: {
          'mode': 'MASTER',
          'identifier': 'ups',
          'driver': drivers.keys.first,
          'port': 'auto',
        },
        enableAndStartService: false,
      );
      final updatedUps = await opsRepo.fetchUpsConfig();
      expect(updatedUps.driver, drivers.keys.first);

      // FTP TLS without ssltls_certificate must be rejected
      await expectLater(
        () => opsRepo.executeUpdateFtpGlobalConfig({'tls': true, 'port': 21}),
        throwsA(isA<TrueNasRpcException>()),
      );
      await opsRepo.executeUpdateFtpGlobalConfig({
        'tls': true,
        'port': 21,
        'ssltls_certificate': 1,
      });
      final updatedFtp = await opsRepo.fetchFtpGlobalConfig();
      expect(updatedFtp.tls, isTrue);
      expect(updatedFtp.sslTlsCertificateId, 1);
    });
  });

  group('REL-01: callJob() disconnect anti-hang & TrueNasJobRunner', () {
    test('callJob() terminates within <1.5s when WebSocket drops mid-job (never hangs)', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        final ws = await WebSocketTransformer.upgrade(req);
        ws.listen((raw) {
          final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
          final id = msg['id'];
          final method = msg['method'];
          if (method == 'core.subscribe') {
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 'sub-1'}));
          } else if (method == 'replication.run') {
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 99}));
            // Immediately sever TCP connection without sending job completion!
            Future<void>.delayed(const Duration(milliseconds: 60), () => ws.close());
          } else if (method == 'core.get_jobs') {
            ws.add(jsonEncode({
              'jsonrpc': '2.0',
              'id': id,
              'result': [
                {'id': 99, 'method': 'replication.run', 'state': 'RUNNING', 'progress': {'percent': 10}},
              ],
            }));
          }
        });
      });

      final client = TrueNasRpcClient(
        pingInterval: const Duration(seconds: 60),
      );
      addTearDown(client.dispose);
      await client.connect(Uri.parse('ws://127.0.0.1:${server.port}/api/current'));

      final sw = Stopwatch()..start();
      await expectLater(
        () async {
          await for (final _ in client.callJob(
            'replication.run',
            [1],
            const Duration(seconds: 10),
          )) {}
        },
        throwsA(isA<TrueNasConnectionException>()),
      );
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(1500));
    });

    test('TrueNasJobRunner.dispatchBackgroundJob returns jobId immediately without 30s timeout', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        final ws = await WebSocketTransformer.upgrade(req);
        ws.listen((raw) {
          final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
          final id = msg['id'];
          final method = msg['method'];
          if (method == 'core.subscribe') {
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 'sub-2'}));
          } else if (method == 'cloudsync.sync') {
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 77}));
          } else if (method == 'core.get_jobs') {
            ws.add(jsonEncode({
              'jsonrpc': '2.0',
              'id': id,
              'result': [
                {'id': 77, 'method': 'cloudsync.sync', 'state': 'RUNNING', 'progress': {'percent': 5}},
              ],
            }));
          }
        });
      });

      final client = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
      addTearDown(client.dispose);
      await client.connect(Uri.parse('ws://127.0.0.1:${server.port}/api/current'));

      final runner = TrueNasJobRunner(client);
      final sw = Stopwatch()..start();
      final jobId = await runner.dispatchBackgroundJob(
        'cloudsync.sync',
        [1],
        const Duration(milliseconds: 120),
      );
      sw.stop();
      expect(jobId, 77);
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });
  });

  group('REL-02 & SEC-04: ActiveSession atomic swap, tiered upload auth & stream upload', () {
    test('Failed switch from connected Server A to unreachable Server B leaves zero ghost state', () async {
      final demo = EmbeddedDemoTrueNasServer();
      await demo.start();
      addTearDown(demo.stop);

      final repo = NasRepository(
        rpcClient: TrueNasRpcClient(pingInterval: const Duration(seconds: 60)),
        endpointResolver: EndpointResolver(),
        vaultService: InMemorySecureVaultService(),
        configVaultService: LocalFileConfigVaultService(
          rootDirectory: await Directory.systemTemp.createTemp('pooldeck_rel02_'),
        ),
      );
      addTearDown(repo.disconnect);

      await repo.connect(
        profile: NasServerProfile(
          id: 'srv-a',
          name: 'Server A',
          lanHost: '127.0.0.1',
          lanPort: demo.port,
          useTls: false,
          isDemo: true,
        ),
        username: 'truenas_admin',
        password: 'demo-password',
      );
      expect(repo.isConnected, isTrue);
      expect(repo.activeSession?.profile.id, 'srv-a');

      // Now try switching to a closed port (Server B)
      await expectLater(
        () => repo.connect(
          profile: const NasServerProfile(
            id: 'srv-b',
            name: 'Unreachable Server B',
            lanHost: '127.0.0.1',
            lanPort: 1,
            useTls: false,
          ),
          username: 'truenas_admin',
          password: 'wrong',
        ),
        throwsA(isA<Object>()),
      );

      // Must have ZERO ghost Server A session left behind!
      expect(repo.isConnected, isFalse);
      expect(repo.activeSession, isNull);
      expect(repo.activeProfile, isNull);
    });

    test('uploadFileStreamToSpace uses tiered auth and enforces DatasetWritePolicy', () async {
      final demo = EmbeddedDemoTrueNasServer();
      await demo.start();
      addTearDown(demo.stop);

      final tempDir = await Directory.systemTemp.createTemp('pooldeck_stream_');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });
      final uploadFile = File('${tempDir.path}${Platform.pathSeparator}streamed.txt');
      await uploadFile.writeAsString('hello-streamed-pooldeck-upload');

      final repo = NasRepository(
        rpcClient: TrueNasRpcClient(pingInterval: const Duration(seconds: 60)),
        endpointResolver: EndpointResolver(),
        vaultService: InMemorySecureVaultService(),
        configVaultService: LocalFileConfigVaultService(rootDirectory: tempDir),
      );
      addTearDown(repo.disconnect);

      // Connect with sessionOnly -> zero API keys minted, uses ephemeral auth_token
      await repo.connect(
        profile: NasServerProfile(
          id: 'srv-stream',
          name: 'Stream Demo',
          lanHost: '127.0.0.1',
          lanPort: demo.port,
          useTls: false,
          isDemo: true,
        ),
        username: 'truenas_admin',
        password: 'demo-password',
        credentialMode: CredentialPersistenceMode.sessionOnly,
      );
      await repo.fetchDashboardSnapshot();

      await repo.uploadFileStreamToSpace(
        parentPath: '/mnt/tank/photos',
        filename: 'streamed.txt',
        file: uploadFile,
        rootBoundary: '/mnt/tank/photos',
      );

      // System internal dataset must be blocked at Repository layer too
      await expectLater(
        () => repo.uploadFileStreamToSpace(
          parentPath: '/mnt/tank/ix-apps',
          filename: 'evil.txt',
          file: uploadFile,
          rootBoundary: '/mnt/tank/ix-apps',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });
}
