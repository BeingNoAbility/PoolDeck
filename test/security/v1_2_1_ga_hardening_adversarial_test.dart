import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/files_and_backup_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/demo/in_memory_demo_rpc_transport.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/security/x509_self_signed_generator.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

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
      expect(gradle, contains('namespace = "io.github.beingnoability.pooldeck"'));
      expect(gradle, contains('applicationId = "io.github.beingnoability.pooldeck"'));
      expect(gradle, contains('create("play")'));
      expect(gradle, contains('create("github")'));
      expect(gradle, contains('applicationIdSuffix = ".github"'));
      expect(gradle, contains('applicationIdSuffix = ".debug"'));
      expect(gradle, contains('debugSymbolLevel = "SYMBOL_TABLE"'));
      expect(gradle, contains('POOLDECK_PLAY_KEYSTORE'));
      expect(gradle, contains('play-key.properties'));
      expect(gradle, contains('androidComponents'));
      expect(gradle, contains('isMinifyEnabled = true'));
      expect(gradle, contains('isShrinkResources = true'));
      expect(gradle, contains('proguard-rules.pro'));
      expect(gradle, contains('GradleException'));
      expect(gradle, contains('allowDebugReleaseSigning'));

      final gitignore = File('.gitignore').readAsStringSync();
      expect(gitignore, contains('android/key.properties'));
      expect(gitignore, contains('android/play-key.properties'));

      expect(File('android/app/proguard-rules.pro').existsSync(), isTrue);
      expect(File('docs/RELEASE_SIGNING.md').existsSync(), isTrue);

      final releaseYml = File('.github/workflows/release.yml').readAsStringSync();
      expect(releaseYml, contains('package_android_github:'));
      expect(releaseYml, contains('package_android_play:'));
      expect(releaseYml, contains('PLAY_UPLOAD_KEYSTORE_BASE64'));
      expect(releaseYml, contains('--flavor github'));
      expect(releaseYml, contains('--flavor play'));
      expect(releaseYml, contains('apksigner'));
      expect(releaseYml, contains('verify --print-certs'));
      expect(releaseYml, contains('jarsigner -verify -verbose -certs'));
      expect(releaseYml, contains('0x4000'));
      expect(releaseYml, contains('play-store-aab'));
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

        // On cold boot while locked, underlying onboarding/router tree MUST NOT
        // even be mounted (stronger than Offstage — zero initState/keychain access).
        expect(find.byKey(const Key('desktop_demo_connect_btn')), findsNothing);
        expect(find.byKey(const Key('mobile_demo_connect_btn')), findsNothing);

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

      final idxFile = File(
        '${root.path}${Platform.pathSeparator}${LocalFileConfigVaultService.serverDirNameFor('srv-hmac')}${Platform.pathSeparator}backups.json',
      );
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

      // Stripping hmac from envelope must also be rejected with explicit missing-signature error.
      final map = jsonDecode(raw) as Map<String, dynamic>;
      map.remove('hmac');
      await idxFile.writeAsString(jsonEncode(map), flush: true);
      await expectLater(
        () => vault.loadBackups('srv-hmac'),
        throwsA(
          isA<ConfigVaultIntegrityException>().having(
            (e) => e.message,
            'message',
            contains('missing required HMAC-SHA256 signature'),
          ),
        ),
      );

      // Bare unsigned JSON list format must also be rejected strictly.
      await idxFile.writeAsString(jsonEncode(map['records']), flush: true);
      await expectLater(
        () => vault.loadBackups('srv-hmac'),
        throwsA(isA<ConfigVaultIntegrityException>()),
      );
    });

    test('Encrypted backup archive rejects legacy PDV1 header strictly (requires PDV2 with AAD)', () async {
      final root = await Directory.systemTemp.createTemp('pooldeck_sec03_pdv2_');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final vault = LocalFileConfigVaultService(rootDirectory: root);
      final rec = await vault.saveOfficialBackupBytes(
        serverId: 'srv-pdv2',
        hostname: 'nas',
        truenasVersion: '25.10.7',
        filename: 'truenas-secrets.tar',
        bytes: utf8.encode('secret-payload'),
        includesSecretSeed: true,
        includesPoolKeys: true,
      );

      // Rewrite PDV2 magic header to legacy PDV1 -> must be rejected!
      final archiveFile = File(rec.localPath);
      final bytes = (await archiveFile.readAsBytes()).toList();
      expect(utf8.decode(bytes.sublist(0, 4)), 'PDV2');
      bytes[3] = 0x31; // '1' -> PDV1
      await archiveFile.writeAsBytes(bytes, flush: true);

      await expectLater(
        () => vault.readOfficialBackupBytes(serverId: 'srv-pdv2', backupId: rec.id),
        throwsA(isA<StateError>()),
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
    late SessionRepository repo;

    setUpAll(() async {
      final decoded = jsonDecode(
        File('test/fixtures/truenas_25_10_7_contracts_schema.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      methods = Map<String, dynamic>.from(decoded['methods'] as Map);

      demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demo.start();
      repo = SessionRepository(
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
        sessionRepository: repo,
      );
      // Bare driver name must be rejected just like real TrueNAS 25.10.7!
      await expectLater(
        () => opsRepo.runOperation(
          opsRepo.updateUpsConfigOp(
            payload: {
              'mode': 'MASTER',
              'identifier': 'ups',
              'driver': 'usbhid-ups',
              'port': 'auto',
            },
            enableAndStartService: false,
          ),
        ),
        throwsA(isA<TrueNasRpcException>()),
      );

      // Composite driver$model key from ups.driver_choices succeeds
      final drivers = await opsRepo.fetchUpsDriverChoices();
      expect(drivers.keys.first, contains(r'$'));
      await opsRepo.runOperation(
        opsRepo.updateUpsConfigOp(
          payload: {
            'mode': 'MASTER',
            'identifier': 'ups',
            'driver': drivers.keys.first,
            'port': 'auto',
          },
          enableAndStartService: false,
        ),
      );
      final updatedUps = await opsRepo.fetchUpsConfig();
      expect(updatedUps.driver, drivers.keys.first);

      // FTP TLS without ssltls_certificate must be rejected
      await expectLater(
        () => opsRepo.runOperation(
          opsRepo.updateFtpGlobalConfigOp(payload: {'tls': true, 'port': 21}),
        ),
        throwsA(isA<TrueNasRpcException>()),
      );
      await opsRepo.runOperation(
        opsRepo.updateFtpGlobalConfigOp(
          payload: {
            'tls': true,
            'port': 21,
            'ssltls_certificate': 1,
          },
        ),
      );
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
        addTearDown(() => ws.close());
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
        addTearDown(() => ws.close());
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
      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demo.start();
      addTearDown(demo.stop);

      final repo = SessionRepository(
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

      // Phase 1 (ARCH-07): Unreachable Server B fails in isolated pre-flight
      // without tearing down the live Server A connection (zero split-brain).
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
      expect(repo.isConnected, isTrue);
      expect(repo.activeSession?.profile.id, 'srv-a');
      expect(await repo.rpcClient.call('core.ping'), 'pong');

      // Phase 2 (STAG-01 Staging Auth Handshake): Reachable Server B that fails
      // authentication in isolated stagingRpc MUST leave Server A 100% live and
      // dispose the staging socket cleanly (zero Server B ghost/leak)!
      final demoB = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demoB.start();
      addTearDown(demoB.stop);
      await expectLater(
        () => repo.connect(
          profile: NasServerProfile(
            id: 'srv-b-auth-fail',
            name: 'Reachable Server B (Bad Creds)',
            lanHost: '127.0.0.1',
            lanPort: demoB.port,
            useTls: false,
          ),
          username: 'truenas_admin',
          password: 'wrong-password',
        ),
        throwsA(isA<Object>()),
      );

      // Server A MUST remain 100% connected & untouched; Server B socket closed.
      expect(repo.isConnected, isTrue);
      expect(repo.activeSession?.profile.id, 'srv-a');
      expect(repo.activeProfile?.id, 'srv-a');
      expect(await repo.rpcClient.call('core.ping'), 'pong');
      expect(demoB.activeClientCount, 0);
    });

    test('uploadFileStreamToSpace uses tiered auth and enforces DatasetWritePolicy', () async {
      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demo.start();
      addTearDown(demo.stop);

      final tempDir = await Directory.systemTemp.createTemp('pooldeck_stream_');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });
      final uploadFile = File('${tempDir.path}${Platform.pathSeparator}streamed.txt');
      await uploadFile.writeAsString('hello-streamed-pooldeck-upload');

      final bundle = TestRepositoryBundle(
        rpcClient: TrueNasRpcClient(pingInterval: const Duration(seconds: 60)),
        endpointResolver: EndpointResolver(),
        vaultService: InMemorySecureVaultService(),
        configVaultService: LocalFileConfigVaultService(rootDirectory: tempDir),
      );
      final repo = bundle.session;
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
      await bundle.snapshot.fetchDashboardSnapshot();

      await bundle.files.uploadFileStreamToSpace(
        parentPath: '/mnt/tank/photos',
        filename: 'streamed.txt',
        file: uploadFile,
        rootBoundary: '/mnt/tank/photos',
      );

      // System internal dataset must be blocked at Repository layer too
      await expectLater(
        () => bundle.files.uploadFileStreamToSpace(
          parentPath: '/mnt/tank/ix-apps',
          filename: 'evil.txt',
          file: uploadFile,
          rootBoundary: '/mnt/tank/ix-apps',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('Milestone B: Zero-Port Demo, Perf Cache, Crypto SAN, Paths, SMART & Rollback', () {
    test('InMemoryDemoRpcTransport runs full connect, snapshot, upload & download with ZERO TCP ports', () async {
      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      expect(demo.isRunning, isFalse);
      expect(demo.port, 0);

      final transport = InMemoryDemoRpcTransport(demo);
      final rpc = TrueNasRpcClient(
        pingInterval: const Duration(seconds: 60),
        enableIsolateDecode: true,
      );
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        endpointResolver: EndpointResolver(),
        vaultService: InMemorySecureVaultService(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final repo = bundle.session;
      addTearDown(() async {
        await repo.disconnect();
        await rpc.dispose();
        await demo.stop();
      });

      await repo.connect(
        profile: const NasServerProfile(
          id: 'inmem-demo',
          name: 'In-Memory Demo',
          lanHost: 'demo.pooldeck.local',
          lanPort: 443,
          useTls: false,
          isDemo: true,
        ),
        username: demo.validUsername,
        password: demo.validPassword,
        customTransport: transport,
      );

      // Still zero TCP port bound!
      expect(demo.isRunning, isFalse);
      expect(demo.port, 0);

      final snap = await bundle.snapshot.fetchDashboardSnapshot();
      expect(snap.pools, isNotEmpty);

      // In-memory upload & download both work without HTTP sockets
      await bundle.files.uploadFileToSpace(
        parentPath: '/mnt/tank/photos',
        filename: 'backup..2026.tar.gz',
        bytes: Uint8List.fromList(utf8.encode('in-memory-payload')),
        rootBoundary: '/mnt/tank/photos',
      );
      final downloaded = await bundle.files.downloadSpaceFileBytes(
        remotePath: '/mnt/tank/photos/backup..2026.tar.gz',
        filename: 'backup..2026.tar.gz',
        rootBoundary: '/mnt/tank/photos',
      );
      expect(utf8.decode(downloaded), 'in-memory-payload');
    });

    test('TrueNasRpcClient decodes >64 KB frames in background Isolate without closure-capture errors', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final bigPayload = 'x' * 120000;

      server.listen((req) async {
        final ws = await WebSocketTransformer.upgrade(req);
        addTearDown(() => ws.close());
        ws.listen((raw) {
          final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
          ws.add(jsonEncode({
            'jsonrpc': '2.0',
            'id': msg['id'],
            'result': {'blob': bigPayload},
          }));
        });
      });

      final rpc = TrueNasRpcClient(
        pingInterval: const Duration(seconds: 60),
        enableIsolateDecode: true,
      );
      addTearDown(() => rpc.dispose());
      await rpc.connect(Uri.parse('ws://127.0.0.1:${server.port}/api/current'));

      final res = await rpc.call('core.get_methods') as Map<String, dynamic>;
      expect((res['blob'] as String).length, 120000);
    });

    test('ApiCompatibilityViewModel hits <50 KB version cache on reconnect (0 core.get_methods calls)', () async {
      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      final tempVaultRoot = await Directory.systemTemp.createTemp('pooldeck_compat_cache_');
      addTearDown(() async {
        await demo.stop();
        if (tempVaultRoot.existsSync()) await tempVaultRoot.delete(recursive: true);
      });

      final configVault = LocalFileConfigVaultService(rootDirectory: tempVaultRoot);
      final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
      final repo = SessionRepository(
        rpcClient: rpc,
        endpointResolver: EndpointResolver(),
        vaultService: InMemorySecureVaultService(),
        configVaultService: configVault,
      );
      addTearDown(() async {
        await repo.disconnect();
        await rpc.dispose();
      });

      // Use isDemo: false to test real-server persistent version cache
      await repo.connect(
        profile: const NasServerProfile(
          id: 'real-cached-srv',
          name: 'Cached NAS',
          lanHost: 'demo.pooldeck.local',
          lanPort: 443,
          useTls: false,
          isDemo: false,
        ),
        username: demo.validUsername,
        password: demo.validPassword,
        customTransport: InMemoryDemoRpcTransport(demo),
      );

      final vm1 = ApiCompatibilityViewModel(rpcClient: rpc, sessionRepository: repo);
      addTearDown(vm1.dispose);
      await vm1.inspectConnectedServer();
      expect(vm1.summary.isInspected, isTrue);
      expect(vm1.summary.fromCache, isFalse);

      // Verify persisted cache file is compact (< 50 KB)
      final cacheFile = File(
        '${tempVaultRoot.path}${Platform.pathSeparator}${LocalFileConfigVaultService.serverDirNameFor('real-cached-srv')}${Platform.pathSeparator}api_compat_cache.json',
      );
      expect(cacheFile.existsSync(), isTrue);
      expect(cacheFile.lengthSync(), lessThan(50 * 1024));

      // Second ViewModel reconnect on same server & version hits cache with 0B RPC!
      final vm2 = ApiCompatibilityViewModel(rpcClient: rpc, sessionRepository: repo);
      addTearDown(vm2.dispose);
      await vm2.inspectConnectedServer();
      expect(vm2.summary.isInspected, isTrue);
      expect(vm2.summary.fromCache, isTrue);
      expect(vm2.summary.totalTracked, vm1.summary.totalTracked);
    });

    test('SystemMetricsPulseDto.mergeIncremental preserves sparkline history and caps length', () {
      final baseline = SystemMetricsPulseDto(
        cpuHistory: List<double>.generate(58, (i) => i.toDouble()),
        currentCpuPercent: 20,
        memTotalBytes: 16 * 1024 * 1024 * 1024,
        memUsedBytes: 8 * 1024 * 1024 * 1024,
      );
      const delta = SystemMetricsPulseDto(
        cpuHistory: [41, 42, 43, 44],
        currentCpuPercent: 44,
        memArcBytes: 4 * 1024 * 1024 * 1024,
      );
      final merged = baseline.mergeIncremental(delta, maxHistoryPoints: 60);
      expect(merged.cpuHistory.length, 60);
      expect(merged.cpuHistory.last, 44);
      expect(merged.currentCpuPercent, 44);
      expect(merged.memUsedBytes, 8 * 1024 * 1024 * 1024);
      expect(merged.memArcBytes, 4 * 1024 * 1024 * 1024);
    });

    test('X509SelfSignedGenerator rejects non-ASCII SAN cleanly & runs in Isolate', () async {
      const gen = X509SelfSignedGenerator();
      await expectLater(
        () => gen.generate(
          commonName: 'nas.home.arpa',
          sanList: const ['家庭存储.local'],
        ),
        throwsA(isA<FormatException>()),
      );
      final ok = await gen.generate(
        commonName: 'nas.home.arpa',
        sanList: const ['192.0.2.10', '*.home.arpa'],
      );
      expect(ok.certificatePem, contains('BEGIN CERTIFICATE'));
    });

    test('certificate.query select filter excludes privatekey over the wire', () async {
      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
      final repo = SessionRepository(
        rpcClient: rpc,
        endpointResolver: EndpointResolver(),
        vaultService: InMemorySecureVaultService(),
      );
      addTearDown(() async {
        await repo.disconnect();
        await rpc.dispose();
        await demo.stop();
      });
      await repo.connect(
        profile: const NasServerProfile(
          id: 'cert-select-demo',
          name: 'Cert Demo',
          lanHost: 'demo.pooldeck.local',
          lanPort: 443,
          useTls: false,
          isDemo: true,
        ),
        username: demo.validUsername,
        password: demo.validPassword,
        customTransport: InMemoryDemoRpcTransport(demo),
      );

      final rawCerts = await rpc.call('certificate.query', const [
        <dynamic>[],
        {'select': SystemOpsRepository.kSafeCertificateSelectFields},
      ]) as List;
      expect(rawCerts, isNotEmpty);
      for (final c in rawCerts.cast<Map>()) {
        expect(c.containsKey('privatekey'), isFalse);
      }
    });

    test('Segment-based path validation allows backup..2026.tar.gz while blocking ../ traversal', () {
      expect(
        DatasetWritePolicy.isSafeMntPath('/mnt/tank/photos/backup..2026.tar.gz'),
        isTrue,
      );
      expect(
        DatasetWritePolicy.isSafeMntPath('/mnt/tank/photos/../etc/passwd'),
        isFalse,
      );
      expect(
        FilesAndBackupRepository.isWithinRootBoundary(
          targetPath: '/mnt/tank/photos/backup..2026.tar.gz',
          rootBoundary: '/mnt/tank/photos',
        ),
        isTrue,
      );
      expect(
        OsBridgeService.isValidUncTarget(
          host: '198.51.100.10',
          shareName: 'Archive..2026',
        ),
        isTrue,
      );
      expect(
        OsBridgeService.isValidUncTarget(
          host: '198.51.100.10',
          shareName: '..',
        ),
        isFalse,
      );
    });

    test('SmartTestScheduleUseCase uses lsblk -dnPpo & passes sh -n syntax check', () {
      const uc = SmartTestScheduleUseCase();
      final cmd = uc.buildSmartctlCommand(
        mode: SmartTestMode.conveyance,
        scope: SmartTestTargetScope.selectedSerials,
        serials: const ['WD-TEST123'],
      );
      expect(cmd, contains('lsblk -dnPpo'));
      expect(cmd, isNot(contains('|| true')));
      if (!Platform.isWindows) {
        final syntax = Process.runSync('sh', ['-n', '-c', cmd]);
        expect(syntax.exitCode, 0, reason: 'sh -n stderr: ${syntax.stderr}');
      }
    });

    test('executeCreateVmBridgeWizard rolls back Step 1 if Step 2 interface.create fails', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final recordedMethods = <String>[];

      server.listen((req) async {
        final ws = await WebSocketTransformer.upgrade(req);
        addTearDown(() => ws.close());
        ws.listen((raw) {
          final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
          final id = msg['id'];
          final method = msg['method']?.toString() ?? '';
          recordedMethods.add(method);
          if (method == 'interface.create') {
            ws.add(jsonEncode({
              'jsonrpc': '2.0',
              'id': id,
              'error': {'code': -32001, 'message': '[EINVAL] Invalid bridge'},
            }));
          } else {
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': true}));
          }
        });
      });

      final rpc = TrueNasRpcClient(pingInterval: const Duration(seconds: 60));
      final repo = SessionRepository(
        rpcClient: rpc,
        endpointResolver: EndpointResolver(),
        vaultService: InMemorySecureVaultService(),
      );
      addTearDown(() async {
        await rpc.dispose();
      });
      await rpc.connect(Uri.parse('ws://127.0.0.1:${server.port}/api/current'));

      final netRepo = NetworkAndAutomationRepository(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      await expectLater(
        () => netRepo.runOperation(
          netRepo.createVmBridgeWizardOp(
            physicalNic: const NetworkInterfaceFullDto(
              id: 'enp1s0',
              name: 'enp1s0',
              type: 'PHYSICAL',
              mtu: 1500,
            ),
            bridgeName: 'br0',
            bridgeAlias: const NetworkAliasDto(
              type: 'INET',
              address: '198.51.100.10',
              netmask: 24,
            ),
          ),
        ),
        throwsA(isA<TrueNasRpcException>()),
      );
      expect(
        recordedMethods,
        equals(['interface.update', 'interface.create', 'interface.rollback']),
      );
    });

    test('DiscoveredNas defaults recommendedUseTls correctly for _http._tcp:80 vs HTTPS', () {
      const http80 = DiscoveredNas(
        name: 'truenas',
        host: '198.51.100.20',
        port: 80,
        serviceType: '_http._tcp',
        isLikelyTrueNas: true,
        recommendedUseTls: false,
      );
      expect(http80.recommendedUseTls, isFalse);
      const smb443 = DiscoveredNas(
        name: 'truenas',
        host: '198.51.100.20',
        port: 443,
        serviceType: '_smb._tcp',
        isLikelyTrueNas: true,
      );
      expect(smb443.recommendedUseTls, isTrue);
    });
  });

  group('v1.2.2 Live TrueNAS READONLY_ADMIN & UX Regression Gates', () {
    test('RBAC-filtered core.get_methods (READONLY_ADMIN) marks omitted write RPCs rbacRestricted with ZERO false incompatible locks', () {
      const diff = ApiCompatibilityDiffUseCase();
      // Simulate TrueNAS 25.10.8 READONLY_ADMIN core.get_methods: ONLY read RPCs exposed.
      final roLiveMethods = <String, dynamic>{
        'pool.query': {'roles': ['POOL_READ', 'READONLY_ADMIN'], 'accepts': []},
        'disk.query': {'roles': ['DISK_READ', 'READONLY_ADMIN'], 'accepts': []},
        'certificate.query': {'roles': ['CERTIFICATE_READ', 'READONLY_ADMIN'], 'accepts': []},
        'virt.instance.query': {'roles': ['VIRT_INSTANCE_READ', 'READONLY_ADMIN'], 'accepts': []},
      };

      final summary = diff.evaluate(
        serverVersion: 'TrueNAS-25.10.8',
        liveMethods: roLiveMethods,
        callerIsFullAdmin: false,
      );

      expect(summary.isInspected, isTrue);
      expect(summary.isRbacFiltered, isTrue);
      expect(summary.incompatibleCount, 0);
      expect(summary.hasIncompatibleLocks, isFalse);
      expect(summary.incompatibleWriteLocks, isEmpty);
      expect(summary.compatibleCount, 4);
      expect(
        summary.rbacRestrictedCount,
        kPoolDeckExpectedContracts.where((c) => c.isWrite).length,
      );
    });

    test('RBAC-restricted session STILL flags genuine breaking drift on exposed methods or missing required read methods', () {
      const diff = ApiCompatibilityDiffUseCase();
      // pool.query is missing (required read!) AND sharing.smb.create is exposed
      // (e.g. SHARING_ADMIN) with a brand-new required param without default.
      final partialLiveMethods = <String, dynamic>{
        'disk.query': {'roles': ['DISK_READ'], 'accepts': []},
        'vm.query': {'roles': ['VM_READ'], 'accepts': []},
        'sharing.smb.create': {
          'roles': ['SHARING_SMB_WRITE'],
          'accepts': [
            {
              'type': 'object',
              'required': ['name', 'path', 'mandatory_v28_token'],
              'properties': {
                'name': {'type': 'string'},
                'path': {'type': 'string'},
                'mandatory_v28_token': {'type': 'string'},
              },
            },
          ],
        },
      };

      final summary = diff.evaluate(
        serverVersion: 'TrueNAS-28.0',
        liveMethods: partialLiveMethods,
        callerIsFullAdmin: false,
      );

      expect(summary.isRbacFiltered, isTrue);
      expect(summary.reportFor('pool.query')?.severity, ApiCompatSeverity.incompatible);
      expect(summary.reportFor('sharing.smb.create')?.severity, ApiCompatSeverity.incompatible);
      expect(summary.isMethodLocked('sharing.smb.create'), isTrue);
      // Unexposed write RPCs remain rbacRestricted, NOT incompatible!
      expect(summary.reportFor('pool.create')?.severity, ApiCompatSeverity.rbacRestricted);
      expect(summary.isMethodLocked('pool.create'), isFalse);
    });

    test('API compat cache fingerprint strictly isolates full_admin vs rbac_restricted scopes', () {
      final fpFull = computePoolDeckContractFingerprint(
        kPoolDeckExpectedContracts,
        'full_admin',
      );
      final fpRo = computePoolDeckContractFingerprint(
        kPoolDeckExpectedContracts,
        'rbac_restricted',
      );
      expect(fpFull, isNot(equals(fpRo)));
      expect(fpFull, startsWith('v3-v25_10-full_admin-'));
      expect(fpRo, startsWith('v3-v25_10-rbac_restricted-'));
    });

    test('VirtualizationRepository.fetchDisplayWebUriResult surfaces flat TrueNAS 25.10 error & uri cleanly', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        final ws = await WebSocketTransformer.upgrade(req);
        addTearDown(() => ws.close());
        ws.listen((raw) {
          final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
          final id = msg['id'];
          final method = msg['method'];
          if (method == 'vm.get_display_web_uri') {
            final vmId = (msg['params'] as List).first;
            if (vmId == 6) {
              ws.add(jsonEncode({
                'jsonrpc': '2.0',
                'id': id,
                'result': {
                  'error': 'Web display is not configured',
                  'uri': null,
                },
              }));
            } else {
              ws.add(jsonEncode({
                'jsonrpc': '2.0',
                'id': id,
                'result': {
                  'error': null,
                  'uri': 'https://198.51.100.10:5901/vnc.html',
                },
              }));
            }
          }
        });
      });

      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      await rpc.connect(Uri.parse('ws://127.0.0.1:${server.port}/api/current'));

      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final virtRepo = VirtualizationRepository(
        rpcClient: rpc,
        sessionRepository: repo,
      );

      final missing = await virtRepo.fetchDisplayWebUriResult(6, host: '198.51.100.10');
      expect(missing.uri, isNull);
      expect(missing.error, 'Web display is not configured');

      final ok = await virtRepo.fetchDisplayWebUriResult(7, host: '198.51.100.10');
      expect(ok.uri, 'https://198.51.100.10:5901/vnc.html');
      expect(ok.error, isNull);
    });

    testWidgets('ApiCompatibilityMatrixCard & ApiCompatLockBanner render calm RO scope without false red lock banners', (tester) async {
      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: InMemorySecureVaultService(),
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: repo,
      );
      addTearDown(compatVm.dispose);

      compatVm.applyLiveSchemaSnapshot(
        serverVersion: 'TrueNAS-25.10.8',
        liveMethods: const {
          'pool.query': {'roles': ['READONLY_ADMIN'], 'accepts': []},
          'disk.query': {'roles': ['READONLY_ADMIN'], 'accepts': []},
          'certificate.query': {'roles': ['READONLY_ADMIN'], 'accepts': []},
          'virt.instance.query': {'roles': ['READONLY_ADMIN'], 'accepts': []},
        },
        callerIsFullAdmin: false,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<ApiCompatibilityViewModel>.value(
          value: compatVm,
          child: MaterialApp(
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: PoolDeckTheme.light(),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    ApiCompatLockBanner(domain: 'network'),
                    ApiCompatLockBanner(domain: 'vms'),
                    ApiCompatibilityMatrixCard(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Zero scary red API-incompatibility banners!
      expect(find.byKey(const Key('api_compat_lock_banner')), findsNothing);
      // Calm green badge indicating RO scope is compatible.
      expect(find.text('可读接口兼容'), findsOneWidget);

      // Expand matrix card and confirm RBAC notice & RBAC filter chip appear.
      await tester.tap(find.byKey(const Key('api_compat_matrix_card_header')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('api_compat_rbac_notice_banner')), findsOneWidget);
      expect(find.byKey(const Key('api_compat_filter_rbac')), findsOneWidget);
    });

    test('SystemMetricsPulseDto.resolveMemoryBreakdown splits Apps / ZFS ARC / Free without double-counting ARC', () {
      const gib = 1024 * 1024 * 1024;
      const total = 64 * gib;
      const avail = 8 * gib; // 12.5% Free
      const arc = 32 * gib; // 50.0% ZFS ARC -> Services must be 24 GiB (37.5%), NOT 56 GiB!

      // Simulate parallel fetch where reporting.get_data finishes before system.info
      final rawPulse = SystemMetricsPulseDto.fromReportingData(
        [
          {
            'name': 'memory',
            'legend': ['time', 'available'],
            'data': [
              [1796800860, avail.toDouble()],
            ],
          },
          {
            'name': 'arcsize',
            'legend': ['time', 'size'],
            'data': [
              [1796800860, arc.toDouble()],
            ],
          },
        ],
        loadAvg: const [0.4, 0.3, 0.2],
        physMemBytes: 0,
        graphUnits: const {'memory': 'Bytes', 'arcsize': 'bytes'},
      );
      expect(rawPulse.hasLiveCharts, isTrue);

      final enriched = rawPulse.withSystemInfo(
        const SystemInfoDto(
          hostname: 'nas-test',
          version: 'TrueNAS-25.10.8',
          uptimeSeconds: 3600,
          physMemBytes: total,
          cores: 8,
          cpuModel: 'Test CPU',
          loadAvg: [0.4, 0.3, 0.2],
        ),
      );
      final b = enriched.resolveMemoryBreakdown(total);
      expect(b.totalBytes, total);
      expect(b.servicesBytes, 24 * gib);
      expect(b.arcBytes, 32 * gib);
      expect(b.freeBytes, 8 * gib);
      expect(b.servicesBytes + b.arcBytes + b.freeBytes, total);

      // Incremental refresh updating available RAM must recompute memUsedBytes consistently
      final merged = enriched.mergeIncremental(
        const SystemMetricsPulseDto(
          memAvailableBytes: 12 * gib,
          memArcBytes: 30 * gib,
        ),
      );
      expect(merged.memUsedBytes, 52 * gib);
      final bm = merged.resolveMemoryBreakdown(total);
      expect(bm.servicesBytes, 22 * gib);
      expect(bm.arcBytes, 30 * gib);
      expect(bm.freeBytes, 12 * gib);
      expect(bm.servicesBytes + bm.arcBytes + bm.freeBytes, total);

      // RRD timestamp skew where arc slightly exceeds (total - available) clamps safely
      const skewed = SystemMetricsPulseDto(
        memTotalBytes: 16 * gib,
        memAvailableBytes: 10 * gib,
        memArcBytes: 7 * gib,
      );
      final bs = skewed.resolveMemoryBreakdown(16 * gib);
      expect(bs.servicesBytes, 0);
      expect(bs.arcBytes, 6 * gib);
      expect(bs.freeBytes, 10 * gib);
      expect(bs.servicesBytes + bs.arcBytes + bs.freeBytes, 16 * gib);

      // Fallback when only memUsedBytes + memArcBytes are present (memAvailableBytes == null)
      const legacy = SystemMetricsPulseDto(
        memTotalBytes: 16 * gib,
        memUsedBytes: 12 * gib,
        memArcBytes: 4 * gib,
      );
      final bl = legacy.resolveMemoryBreakdown(16 * gib);
      expect(bl.servicesBytes, 8 * gib);
      expect(bl.arcBytes, 4 * gib);
      expect(bl.freeBytes, 4 * gib);
      expect(bl.servicesBytes + bl.arcBytes + bl.freeBytes, 16 * gib);
    });

    testWidgets('SystemPulseCard renders proportional 3-segment memory bar (System/Apps, ZFS ARC, Free) cleanly on narrow viewport', (tester) async {
      const gib = 1024 * 1024 * 1024;
      const total = 64 * gib;
      const avail = 8 * gib; // 12.5%
      const arc = 32 * gib; // 50.0%
      // Services = 24 GiB (37.5%)

      final snapshot = DashboardSnapshot(
        serverProfile: const NasServerProfile(
          id: 'mem-test',
          name: 'Test NAS',
          lanHost: '198.51.100.10',
          lanPort: 443,
          useTls: true,
        ),
        endpoint: ResolvedEndpoint(
          wsUri: Uri.parse('wss://198.51.100.10:443/api/current'),
          nativeWebUiUri: Uri.parse('https://198.51.100.10:443/'),
          type: ActiveEndpointType.lan,
          displayHost: '198.51.100.10',
        ),
        systemInfo: const SystemInfoDto(
          hostname: 'test-nas',
          version: 'TrueNAS-25.10.8',
          uptimeSeconds: 86400,
          physMemBytes: total,
          cores: 8,
          cpuModel: 'Test CPU',
          loadAvg: [0.5, 0.4, 0.3],
        ),
        pools: const [],
        disks: const [],
        datasets: const [],
        alerts: const [],
        fetchedAt: DateTime(2026, 12, 10, 12, 0),
        adapterName: 'TrueNAS 25.x',
        systemPulse: const SystemMetricsPulseDto(
          cpuHistory: [10, 15, 12, 18],
          currentCpuPercent: 18,
          memTotalBytes: total,
          memUsedBytes: total - avail,
          memAvailableBytes: avail,
          memArcBytes: arc,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: PoolDeckTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: SingleChildScrollView(
                  child: SystemPulseCard(snapshot: snapshot, compact: true),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final servicesSeg = tester.widget<Expanded>(
        find.byKey(const Key('system_pulse_mem_services_seg')),
      );
      final arcSeg = tester.widget<Expanded>(
        find.byKey(const Key('system_pulse_mem_arc_seg')),
      );
      final freeSeg = tester.widget<Expanded>(
        find.byKey(const Key('system_pulse_mem_free_seg')),
      );
      expect(servicesSeg.flex, 375);
      expect(arcSeg.flex, 500);
      expect(freeSeg.flex, 125);
      expect(servicesSeg.flex + arcSeg.flex + freeSeg.flex, 1000);

      expect(find.byKey(const Key('system_pulse_mem_services_legend')), findsOneWidget);
      expect(find.byKey(const Key('system_pulse_mem_arc_legend')), findsOneWidget);
      expect(find.byKey(const Key('system_pulse_mem_free_legend')), findsOneWidget);
      expect(find.text('系统/应用 24.0 GiB'), findsOneWidget);
      expect(find.text('ZFS ARC 32.0 GiB'), findsOneWidget);
      expect(find.text('空闲 8.0 GiB'), findsOneWidget);
    });

    test('ConnectionViewModel.updateSavedProfile edits metadata, clears remoteHost, and updates/clears credentials', () async {
      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final conn = ConnectionViewModel(
        repository: repo,
        vaultService: vault,
        discoveryService: _NoopDiscoveryService(),
      );
      addTearDown(conn.dispose);

      const original = NasServerProfile(
        id: 'nas-home-1',
        name: 'Old Name',
        lanHost: '198.51.100.10',
        lanPort: 443,
        remoteHost: 'old.tailnet.ts.net',
        remotePort: 8443,
        useTls: true,
        defaultReadOnly: true,
        username: 'old_admin',
        apiKeyId: 42,
        credentialMode: CredentialPersistenceMode.issueDeviceApiKey,
      );
      await vault.saveProfile(original);
      await vault.saveApiKey(original.id, '1-old-key');
      await conn.initialize();

      // 1. Update name, LAN port, clear remote host, keep existing API key
      final step1 = await conn.updateSavedProfile(
        original: original,
        name: 'Living Room NAS',
        lanHost: '198.51.100.20',
        lanPort: 8443,
        remoteHost: '',
        useTls: true,
        defaultReadOnly: false,
        username: 'truenas_admin',
      );
      expect(step1.id, original.id);
      expect(step1.name, 'Living Room NAS');
      expect(step1.lanHost, '198.51.100.20');
      expect(step1.lanPort, 8443);
      expect(step1.remoteHost, isNull);
      expect(step1.defaultReadOnly, isFalse);
      expect(step1.username, 'truenas_admin');
      expect(step1.apiKeyId, 42);
      expect(conn.hasSavedApiKey(original.id), isTrue);

      // 2. Switch credential to saved Keychain password (clears old API key & apiKeyId)
      final step2 = await conn.updateSavedProfile(
        original: step1,
        name: step1.name,
        lanHost: step1.lanHost,
        lanPort: step1.lanPort,
        remoteHost: 'new.example.com',
        remotePort: 9443,
        useTls: true,
        defaultReadOnly: true,
        username: 'ro_admin',
        credentialAction: ProfileCredentialEditAction.updatePassword,
        newPassword: 'StrongNewPassword!',
      );
      expect(step2.remoteHost, 'new.example.com');
      expect(step2.remotePort, 9443);
      expect(step2.apiKeyId, isNull);
      expect(step2.credentialMode, CredentialPersistenceMode.savePasswordInKeychain);
      expect(conn.hasSavedApiKey(original.id), isFalse);
      expect(conn.hasSavedPassword(original.id), isTrue);
      expect(await vault.getSavedPassword(original.id), 'StrongNewPassword!');

      // 3. Clear credentials -> sessionOnly
      final step3 = await conn.updateSavedProfile(
        original: step2,
        name: step2.name,
        lanHost: step2.lanHost,
        lanPort: step2.lanPort,
        remoteHost: step2.remoteHost,
        remotePort: step2.remotePort,
        useTls: true,
        defaultReadOnly: true,
        username: step2.username,
        credentialAction: ProfileCredentialEditAction.clearCredentials,
      );
      expect(step3.credentialMode, CredentialPersistenceMode.sessionOnly);
      expect(conn.hasStoredCredential(original.id), isFalse);
    });

    testWidgets('Mobile onboarding (360px) edits saved TrueNAS server via EditServerProfileSheet with 0 overflow', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient(enableIsolateDecode: false);
      addTearDown(rpc.dispose);
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
        configVaultService: InMemoryConfigVaultService(),
      );
      final conn = ConnectionViewModel(
        repository: repo,
        vaultService: vault,
        discoveryService: _NoopDiscoveryService(),
      );
      addTearDown(conn.dispose);
      final dash = DashboardViewModel(sessionRepository: repo);
      addTearDown(dash.dispose);
      final prefs = AppPreferencesViewModel(vaultService: vault);
      addTearDown(prefs.dispose);

      const saved = NasServerProfile(
        id: 'nas-edit-ui',
        name: 'Office NAS',
        lanHost: '198.51.100.11',
        lanPort: 443,
        remoteHost: 'office.tailnet.ts.net',
        remotePort: 443,
        useTls: true,
        defaultReadOnly: true,
        username: 'truenas_admin',
        credentialMode: CredentialPersistenceMode.sessionOnly,
      );
      await vault.saveProfile(saved);
      await conn.initialize();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ConnectionViewModel>.value(value: conn),
            ChangeNotifierProvider<DashboardViewModel>.value(value: dash),
            ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefs),
          ],
          child: MaterialApp(
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: PoolDeckTheme.light(),
            home: const MobileOnboardingPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open ⋯ overflow menu on saved server card, then tap Edit
      final moreBtn = find.byKey(const Key('mobile_saved_more_nas-edit-ui'));
      expect(moreBtn, findsOneWidget);
      await tester.tap(moreBtn);
      await tester.pumpAndSettle();
      final editBtn = find.byKey(const Key('mobile_edit_saved_nas-edit-ui'));
      expect(editBtn, findsOneWidget);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('edit_server_profile_sheet')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('edit_profile_name_input')),
        'Home Lab NAS',
      );
      await tester.enterText(
        find.byKey(const Key('edit_profile_lan_input')),
        '198.51.100.55:8443',
      );
      await tester.enterText(
        find.byKey(const Key('edit_profile_remote_input')),
        '',
      );
      await tester.tap(find.byKey(const Key('edit_profile_save_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('edit_server_profile_sheet')), findsNothing);
      expect(find.text('Home Lab NAS'), findsOneWidget);
      expect(conn.savedProfiles.single.lanHost, '198.51.100.55');
      expect(conn.savedProfiles.single.lanPort, 8443);
      expect(conn.savedProfiles.single.remoteHost, isNull);
    });
  });
}
