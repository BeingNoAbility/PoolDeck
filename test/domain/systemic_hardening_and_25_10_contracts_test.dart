import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/security/x509_self_signed_generator.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

/// Minimal recursive JSON-Schema / Pydantic object validator tailored to
/// TrueNAS 25.10 `core.get_methods` `accepts` schemas (`$defs`, `$ref`,
/// `oneOf`/`anyOf`, `required`, `properties`, `enum`, `additionalProperties`).
List<String> _validateAgainstTrueNasSchema(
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
        return _validateAgainstTrueNasSchema(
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
      final branchErrors = <List<String>>[];
      for (final b in branches) {
        if (b is! Map) continue;
        final errs = _validateAgainstTrueNasSchema(
          value,
          Map<String, dynamic>.from(b),
          defs,
          path: path,
        );
        if (errs.isEmpty) return const [];
        branchErrors.add(errs);
      }
      return [
        '$path matched none of ${branches.length} $unionKey branches: '
            '${branchErrors.first.join("; ")}',
      ];
    }
  }

  if (schema['enum'] is List) {
    final allowed = schema['enum'] as List;
    if (!allowed.contains(value)) {
      return ['$path value "$value" not in enum $allowed'];
    }
  }
  if (schema.containsKey('const') && value != schema['const']) {
    return ['$path expected const "${schema['const']}", got "$value"'];
  }

  final type = schema['type']?.toString();
  if (type == 'null') {
    return value == null ? const [] : ['$path expected null, got $value'];
  }
  if (type == 'boolean' && value is! bool) {
    return ['$path expected boolean, got ${value.runtimeType}'];
  }
  if (type == 'integer' && value is! int) {
    return ['$path expected integer, got ${value.runtimeType}'];
  }
  if (type == 'number' && value is! num) {
    return ['$path expected number, got ${value.runtimeType}'];
  }
  if (type == 'string' && value is! String) {
    return ['$path expected string, got ${value.runtimeType}'];
  }
  if (type == 'array') {
    if (value is! List) {
      return ['$path expected array, got ${value.runtimeType}'];
    }
    return const [];
  }

  if (type == 'object' || schema['properties'] is Map) {
    if (value is! Map) {
      return ['$path expected object, got ${value.runtimeType}'];
    }
    final errors = <String>[];
    final props = schema['properties'] is Map
        ? Map<String, dynamic>.from(schema['properties'] as Map)
        : const <String, dynamic>{};
    final required = schema['required'] is List
        ? (schema['required'] as List).map((e) => e.toString()).toSet()
        : const <String>{};
    final allowExtra = schema['additionalProperties'] != false;

    for (final reqKey in required) {
      if (!value.containsKey(reqKey)) {
        errors.add('$path missing required key "$reqKey"');
      }
    }
    for (final entry in value.entries) {
      final k = entry.key.toString();
      if (!props.containsKey(k)) {
        if (!allowExtra) {
          errors.add('$path rejected unknown key "$k" (additionalProperties: false)');
        }
        continue;
      }
      final propSchema = props[k];
      if (propSchema is Map) {
        errors.addAll(
          _validateAgainstTrueNasSchema(
            entry.value,
            Map<String, dynamic>.from(propSchema),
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
  group('1. Real TrueNAS 25.10.7 Schema Contract & Pydantic Validation Gate', () {
    late Map<String, dynamic> fixtureMethods;
    late String fixtureVersion;

    setUpAll(() {
      final file = File('test/fixtures/truenas_25_10_7_contracts_schema.json');
      expect(file.existsSync(), isTrue,
          reason: 'Sanitized TrueNAS 25.10.7 contract fixture must exist.');
      final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      fixtureVersion = decoded['truenas_version']?.toString() ?? 'TrueNAS-25.10.7';
      fixtureMethods = Map<String, dynamic>.from(decoded['methods'] as Map);
    });

    List<String> validateMethodArg(
      String method,
      int argIndex,
      Map<String, dynamic> payload,
    ) {
      final meta = fixtureMethods[method] as Map<String, dynamic>?;
      expect(meta, isNotNull, reason: 'Method $method missing from fixture.');
      final accepts = meta!['accepts'] as List<dynamic>;
      final argSchema = Map<String, dynamic>.from(accepts[argIndex] as Map);
      final defs = argSchema[r'$defs'] is Map
          ? Map<String, dynamic>.from(argSchema[r'$defs'] as Map)
          : const <String, dynamic>{};
      return _validateAgainstTrueNasSchema(payload, argSchema, defs);
    }

    test('ApiCompatibilityDiffUseCase has ZERO incompatible or locked write RPCs on TrueNAS 25.10.7', () {
      const diff = ApiCompatibilityDiffUseCase();
      final report = diff.evaluate(
        serverVersion: fixtureVersion,
        liveMethods: fixtureMethods,
      );

      final locked = report.incompatibleWriteLocks;
      final incompatible = report.reports
          .where((e) => e.severity == ApiCompatSeverity.incompatible)
          .map((e) => '${e.method}: ${e.reasons.join(", ")}')
          .toList();

      expect(incompatible, isEmpty,
          reason: 'Every tracked contract must match real TrueNAS 25.10.7 schemas.');
      expect(locked, isEmpty);
      expect(report.totalTracked, greaterThanOrEqualTo(kPoolDeckExpectedContracts.length));
    });

    test('Normalized write payloads strictly pass TrueNAS 25.10.7 Pydantic schemas', () {
      // 1) ssh.update (rootlogin stripped)
      final sshPayload = SystemOpsRepository.normalizeSshUpdatePayload({
        'tcpport': 22,
        'passwordauth': true,
        'rootlogin': false,
        'sftp_log_level': 'ERROR',
      });
      expect(sshPayload.containsKey('rootlogin'), isFalse);
      expect(validateMethodArg('ssh.update', 0, sshPayload), isEmpty);

      // 2) sharing.smb.update (modern & legacy share shapes)
      final modernSmb = SharingAndPoolRepository.normalizeSmbUpdatePayload({
        'name': 'Family',
        'path': '/mnt/tank/family',
        'comment': 'Home share',
        'enabled': true,
        'purpose': 'DEFAULT_SHARE',
        'abe': true,
        'guestok': true,
        'ro': false,
        'browsable': true,
        'audit': {'enable': true},
      });
      expect(modernSmb.containsKey('abe'), isFalse);
      expect(modernSmb.containsKey('guestok'), isFalse);
      expect(modernSmb['access_based_share_enumeration'], isTrue);
      expect(validateMethodArg('sharing.smb.update', 1, modernSmb), isEmpty);

      final legacySmb = SharingAndPoolRepository.normalizeSmbUpdatePayload({
        'name': 'Public',
        'path': '/mnt/tank/public',
        'purpose': 'LEGACY_SHARE',
        'guestok': true,
        'abe': false,
      });
      expect(
        (legacySmb['options'] as Map<String, dynamic>)['guestok'],
        isTrue,
      );
      expect(validateMethodArg('sharing.smb.update', 1, legacySmb), isEmpty);

      // 3) vm.device.create (DISPLAY SPICE + NIC + DISK)
      final displayDev = VirtualizationRepository.normalizeVmDevicePayload({
        'vm': 1,
        'dtype': 'DISPLAY',
        'attributes': {'type': 'VNC', 'web': true, 'bind': '0.0.0.0'},
      });
      expect(displayDev.containsKey('dtype'), isFalse);
      final dispAttrs = displayDev['attributes'] as Map<String, dynamic>;
      expect(dispAttrs['dtype'], 'DISPLAY');
      expect(dispAttrs['type'], 'SPICE');
      expect((dispAttrs['password'] as String).length, greaterThanOrEqualTo(8));
      expect(validateMethodArg('vm.device.create', 0, displayDev), isEmpty);

      final nicDev = VirtualizationRepository.normalizeVmDevicePayload({
        'vm': 1,
        'dtype': 'NIC',
        'attributes': {'type': 'VIRTIO', 'nic_attach': 'br0'},
      });
      expect(validateMethodArg('vm.device.create', 0, nicDev), isEmpty);

      // 4) acme.dns.authenticator.create (Cloudflare, Route53, OVH)
      final cfAcme = SystemOpsRepository.normalizeAcmeAuthenticatorPayload({
        'name': 'cf_home',
        'authenticator': 'cloudflare',
        'attributes': {'api_token': 'tok-123'},
      });
      expect(cfAcme.containsKey('authenticator'), isFalse);
      expect(
        (cfAcme['attributes'] as Map<String, dynamic>)['authenticator'],
        'cloudflare',
      );
      expect(validateMethodArg('acme.dns.authenticator.create', 0, cfAcme), isEmpty);

      final ovhAcme = SystemOpsRepository.normalizeAcmeAuthenticatorPayload({
        'name': 'ovh_home',
        'authenticator': 'ovh',
        'attributes': {
          'application_key': 'ak',
          'application_secret': 'as',
          'consumer_key': 'ck',
          'endpoint': 'ovh-eu',
        },
      });
      expect(
        (ovhAcme['attributes'] as Map<String, dynamic>)['authenticator'],
        'OVH',
      );
      expect(validateMethodArg('acme.dns.authenticator.create', 0, ovhAcme), isEmpty);

      // 5) alertservice.create & alertservice.test (nested attributes.type)
      final alertPayload = SystemOpsRepository.normalizeAlertServicePayload({
        'name': 'Ops Mail',
        'type': 'Mail',
        'level': 'WARNING',
        'enabled': true,
        'attributes': {'email': 'ops@example.com'},
      });
      expect(alertPayload.containsKey('type'), isFalse);
      expect((alertPayload['attributes'] as Map<String, dynamic>)['type'], 'Mail');
      expect(validateMethodArg('alertservice.create', 0, alertPayload), isEmpty);
      expect(validateMethodArg('alertservice.test', 0, alertPayload), isEmpty);

      // 6) cloudsync.credentials.verify (inner provider map)
      expect(
        validateMethodArg('cloudsync.credentials.verify', 0, {
          'type': 'WEBDAV',
          'url': 'https://dav.example.com',
          'vendor': 'OTHER',
          'user': 'alice',
          'pass': 'secret',
        }),
        isEmpty,
      );
      expect(
        validateMethodArg('cloudsync.credentials.verify', 0, {
          'type': 'GOOGLE_CLOUD_STORAGE',
          'service_account_credentials': '{"type":"service_account"}',
        }),
        isEmpty,
      );

      // 7) certificate.create (CERTIFICATE_CREATE_IMPORTED)
      expect(
        validateMethodArg('certificate.create', 0, {
          'name': 'pooldeck_tls_test',
          'create_type': 'CERTIFICATE_CREATE_IMPORTED',
          'certificate': '-----BEGIN CERTIFICATE-----\nAA==\n-----END CERTIFICATE-----\n',
          'privatekey': '-----BEGIN PRIVATE KEY-----\nAA==\n-----END PRIVATE KEY-----\n',
        }),
        isEmpty,
      );
    });
  });

  group('2. Pure-Dart RFC 5280 ECDSA P-256 X.509 Certificate Generator', () {
    test('Generates OpenSSL-verified X.509 v3 PEM certificate and PKCS#8 key with DNS & IP SANs', () async {
      const gen = X509SelfSignedGenerator();
      final result = await gen.generate(
        commonName: 'nas.home.arpa',
        sanList: const ['nas.home.arpa', '192.168.100.10', 'fd00::10', 'DNS:backup.local'],
        lifetimeDays: 825,
      );

      expect(result.certificatePem, startsWith('-----BEGIN CERTIFICATE-----'));
      expect(result.certificatePem.trim(), endsWith('-----END CERTIFICATE-----'));
      expect(result.privateKeyPem, startsWith('-----BEGIN PRIVATE KEY-----'));
      expect(result.privateKeyPem.trim(), endsWith('-----END PRIVATE KEY-----'));
      expect(result.sanList, containsAll(['nas.home.arpa', '192.168.100.10', 'fd00::10', 'backup.local']));

      // Cryptographically verify cert + key + signature with host OpenSSL when available.
      final which = Process.runSync('which', ['openssl']);
      if (which.exitCode == 0) {
        final tmp = Directory.systemTemp.createTempSync('pooldeck_x509_test_');
        try {
          final certFile = File('${tmp.path}/cert.pem')
            ..writeAsStringSync(result.certificatePem);
          final keyFile = File('${tmp.path}/key.pem')
            ..writeAsStringSync(result.privateKeyPem);

          final keyCheck = Process.runSync('openssl', ['pkey', '-in', keyFile.path, '-check', '-noout']);
          expect(keyCheck.exitCode, 0, reason: 'OpenSSL pkey check failed: ${keyCheck.stderr}');

          final verify = Process.runSync(
            'openssl',
            ['verify', '-CAfile', certFile.path, certFile.path],
          );
          expect(verify.exitCode, 0, reason: 'OpenSSL self-signature verify failed: ${verify.stderr}');

          final text = Process.runSync(
            'openssl',
            ['x509', '-in', certFile.path, '-noout', '-text'],
          );
          expect(text.exitCode, 0);
          final out = text.stdout.toString();
          expect(out, contains('nas.home.arpa'));
          expect(out, contains('DNS:nas.home.arpa'));
          expect(out, contains('IP Address:192.168.100.10'));
          expect(out, contains('DNS:backup.local'));
          expect(out, contains('ecdsa-with-SHA256'));
        } finally {
          tmp.deleteSync(recursive: true);
        }
      }
    });
  });

  group('3. S.M.A.R.T. Cron POSIX Shell & Blank-TRAN Resilience', () {
    test('Generated shell commands pass `sh -n`, reject shell metacharacters, and survive blank lsblk TRAN column', () {
      const uc = SmartTestScheduleUseCase();
      expect(
        () => uc.buildSmartctlCommand(
          mode: SmartTestMode.short,
          scope: SmartTestTargetScope.selectedSerials,
          serials: const ["bad';rm -rf /"],
        ),
        throwsArgumentError,
      );

      for (final mode in SmartTestMode.values) {
        final allCmd = uc.buildSmartctlCommand(
          mode: mode,
          scope: SmartTestTargetScope.allDisks,
        );
        final hddCmd = uc.buildSmartctlCommand(
          mode: mode,
          scope: SmartTestTargetScope.allHddOnly,
        );
        final specCmd = uc.buildSmartctlCommand(
          mode: mode,
          scope: SmartTestTargetScope.selectedSerials,
          serials: const ['WD-WMC123401', 'S64GNX0T1122'],
        );

        if (!Platform.isWindows) {
          for (final cmd in [allCmd, hddCmd, specCmd]) {
            final res = Process.runSync('sh', ['-n', '-c', cmd]);
            expect(res.exitCode, 0, reason: 'Invalid POSIX sh for $mode: ${res.stderr}\nCMD: $cmd');
          }
        }
      }

      // Verify awk column extraction when TRAN ($4) is blank (e.g. virtio/NVMe).
      if (!Platform.isWindows) {
        const fakeLsblk =
            '/dev/sda 1 WD-AAA111 sata\n'
            '/dev/vdb 1 VIRT-BLANK-TRAN \n'
            '/dev/nvme0n1 0 NVME-222 nvme\n';
        final awkRes = Process.runSync('sh', [
          '-c',
          "printf '%s' '$fakeLsblk' | awk -v s='VIRT-BLANK-TRAN' '\$3==s && \$2==\"1\" && \$4!=\"nvme\"{print \$1; exit}'",
        ]);
        expect(awkRes.exitCode, 0);
        expect(awkRes.stdout.toString().trim(), '/dev/vdb');
      }
    });
  });

  group('4. READONLY_ADMIN Redaction & TrueNAS 25.10 DTO Resilience', () {
    test('DTOs gracefully parse redacted "********" strings, nested discriminators, and OpenSSL ctime dates', () {
      final general = SystemGeneralConfigDto.fromJson({
        'timezone': 'Asia/Shanghai',
        'ui_certificate': '********',
        'ui_httpsredirect': true,
      });
      expect(general.timezone, 'Asia/Shanghai');
      expect(general.uiCertificateId, isNull);
      expect(general.uiCertificateName, '');

      final mail = MailConfigDto.fromJson({
        'fromemail': 'nas@example.com',
        'outgoingserver': 'smtp.example.com',
        'port': '********',
        'pass': '********',
        'oauth': '********',
      });
      expect(mail.hasPassword, isTrue);
      expect(mail.port, 587);

      final alertSvc = AlertServiceDto.fromJson({
        'id': 7,
        'name': 'Slack Ops',
        'enabled': true,
        'level': 'WARNING',
        'attributes': {'type': 'Slack', 'url': 'https://hooks.slack.com/test'},
      });
      expect(alertSvc.type, 'Slack');

      final acme = AcmeDnsAuthenticatorDto.fromJson({
        'id': 3,
        'name': 'cf_prod',
        'attributes': {'authenticator': 'cloudflare', 'api_token': '********'},
      });
      expect(acme.authenticator, 'cloudflare');

      final vmDev = VmDeviceDto.fromJson({
        'id': 42,
        'vm': 1,
        'order': 1002,
        'attributes': {'dtype': 'DISPLAY', 'type': 'SPICE', 'web': true},
      });
      expect(vmDev.dtype, 'DISPLAY');

      final cert = TlsCertificateDto.fromJson({
        'id': 9,
        'name': 'truenas_default',
        'issuer': {'organization': 'PoolDeck Self-Signed'},
        'common': 'truenas.local',
        'san': ['DNS:truenas.local', 'IP:192.168.1.50'],
        'from': 'Mon Dec 10 04:00:00 2026',
        'until': 'Thu Mar 15 04:00:00 2029',
        'expired': false,
      });
      expect(cert.issuer, 'PoolDeck Self-Signed');
      expect(cert.sanList, contains('DNS:truenas.local'));
      expect(cert.validFrom, isNotNull);
      expect(cert.validUntil, isNotNull);
      expect(cert.validUntil!.year, 2029);
      expect(cert.isExpired, isFalse);
    });
  });

  group('5. RPC Transport Fast-Lane Keepalive & Ephemeral Upload Auth', () {
    test('kReadOnlyAllowedMethods permits update.available_versions (25.10+) and excludes removed 25.04 methods', () {
      expect(TrueNasRpcClient.kReadOnlyAllowedMethods, contains('update.available_versions'));
      expect(TrueNasRpcClient.kReadOnlyAllowedMethods, isNot(contains('update.check_available')));
      expect(TrueNasRpcClient.kReadOnlyAllowedMethods, isNot(contains('auth.login')));
    });

    test('probeConnectionHealth bypasses saturated RPC queue without starving', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        if (!WebSocketTransformer.isUpgradeRequest(req)) return;
        final ws = await WebSocketTransformer.upgrade(req);
        addTearDown(() => ws.close());
        ws.listen((raw) async {
          final msg = jsonDecode(raw as String) as Map<String, dynamic>;
          final id = msg['id'];
          final method = msg['method']?.toString() ?? '';
          if (method == 'core.ping') {
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': 'pong'}));
          } else if (method == 'slow.stall') {
            await Future<void>.delayed(const Duration(seconds: 2));
            ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': true}));
          }
        });
      });

      final client = TrueNasRpcClient(maxInFlight: 1);
      addTearDown(() => client.disconnect());
      await client.connect(Uri.parse('ws://127.0.0.1:${server.port}/api/current'));

      // Saturate the single concurrency slot with a slow 2s call.
      final slowFuture = client.call('slow.stall');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final sw = Stopwatch()..start();
      final healthy = await client.probeConnectionHealth(
        timeout: const Duration(milliseconds: 500),
      );
      sw.stop();

      expect(healthy, isTrue);
      expect(sw.elapsedMilliseconds, lessThan(450),
          reason: 'Ping fast-lane must not block behind saturated normal RPC slots.');

      await slowFuture;
    });

    test('uploadFileToSpace uses ephemeral auth.generate_token and mints ZERO persistent API keys', () async {
      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await demo.start();
      addTearDown(() => demo.stop());

      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(
        rpcClient: TrueNasRpcClient(),
        endpointResolver: EndpointResolver(),
        vaultService: vault,
        configVaultService: InMemoryConfigVaultService(),
      );
      final repo = bundle.session;
      addTearDown(() => repo.disconnect());

      final profile = NasServerProfile(
        id: 'upload-ephemeral-test',
        name: 'Loopback Demo',
        lanHost: '127.0.0.1',
        lanPort: demo.port,
        useTls: false,
        username: demo.validUsername,
      );
      await repo.connect(
        profile: profile,
        username: demo.validUsername,
        password: demo.validPassword,
      );

      final beforeKeys = (await repo.rpcClient.call('api_key.query')) as List;
      await bundle.files.uploadFileToSpace(
        parentPath: '/mnt/tank/photos',
        filename: 'hello.txt',
        bytes: Uint8List.fromList(utf8.encode('ephemeral token upload')),
        rootBoundary: '/mnt/tank/photos',
      );
      final afterKeys = (await repo.rpcClient.call('api_key.query')) as List;
      expect(afterKeys.length, beforeKeys.length,
          reason: 'Upload must use auth.generate_token rather than minting permanent API keys.');
    });
  });

  group('6. Vault, TOFU Pin Sharing, Atomic Backup & Unicode SMB Hardening', () {
    test('deleteProfile preserves TOFU cert pin when another profile shares the same host:port', () async {
      final vault = InMemorySecureVaultService();
      const sharedHost = '10.0.0.50';
      const p1 = NasServerProfile(
        id: 'srv-admin',
        name: 'Admin',
        lanHost: sharedHost,
        lanPort: 443,
        useTls: true,
      );
      const p2 = NasServerProfile(
        id: 'srv-ro',
        name: 'ReadOnly',
        lanHost: sharedHost,
        lanPort: 443,
        useTls: true,
      );
      await vault.saveProfile(p1);
      await vault.saveProfile(p2);
      await vault.savePinnedFingerprint('$sharedHost:443', 'AA:BB:CC');

      await vault.deleteProfile(p1.id);
      expect(await vault.getPinnedFingerprint('$sharedHost:443'), 'AA:BB:CC');

      await vault.deleteProfile(p2.id);
      expect(await vault.getPinnedFingerprint('$sharedHost:443'), isNull);
    });

    test('OsBridgeService.isValidUncTarget allows Unicode/CJK shares while rejecting injection chars', () {
      expect(OsBridgeService.isValidUncTarget(host: '192.168.1.50', shareName: '家庭照片'), isTrue);
      expect(OsBridgeService.isValidUncTarget(host: 'nas.local', shareName: 'Working Docs 2026'), isTrue);
      expect(OsBridgeService.isValidUncTarget(host: '192.168.1.50', shareName: '../etc'), isFalse);
      expect(OsBridgeService.isValidUncTarget(host: '192.168.1.50', shareName: 'share;whoami'), isFalse);
      expect(OsBridgeService.isValidUncTarget(host: '192.168.1.50', shareName: '-flag'), isFalse);
      expect(OsBridgeService.isValidUncTarget(host: '192.168.1.50', shareName: 'a/b'), isFalse);
    });

    test('LocalFileConfigVaultService atomic writes avoid collisions and leave zero .tmp files', () async {
      final tmp = Directory.systemTemp.createTempSync('pooldeck_vault_atomic_');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final vault = LocalFileConfigVaultService(rootDirectory: tmp);
      final r1 = await vault.saveOfficialBackupBytes(
        serverId: 'srv-1',
        hostname: 'nas',
        truenasVersion: '25.10.7',
        filename: 'cfg.db',
        bytes: [1, 2, 3],
        includesSecretSeed: false,
        includesPoolKeys: false,
      );
      final r2 = await vault.saveOfficialBackupBytes(
        serverId: 'srv-1',
        hostname: 'nas',
        truenasVersion: '25.10.7',
        filename: 'cfg.db',
        bytes: [4, 5, 6],
        includesSecretSeed: false,
        includesPoolKeys: false,
      );

      expect(r1.id, isNot(equals(r2.id)));
      expect(r1.localPath, isNot(equals(r2.localPath)));
      expect(await vault.readOfficialBackupBytes(serverId: 'srv-1', backupId: r1.id), [1, 2, 3]);
      expect(await vault.readOfficialBackupBytes(serverId: 'srv-1', backupId: r2.id), [4, 5, 6]);

      final strayTmps = tmp
          .listSync(recursive: true)
          .where((e) => e.path.contains('.tmp.'))
          .toList();
      expect(strayTmps, isEmpty);
    });
  });
}
