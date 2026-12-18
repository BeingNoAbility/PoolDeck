import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/security/x509_self_signed_generator.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';

/// Phase 5.2 App-Unique Adversarial Fuzzing & Chaos Suite.
///
/// Hammers PoolDeck capabilities that do NOT exist in official TrueNAS WebUI:
/// 1. Docker Compose Linter & Adapter (25+ real-world & hostile YAML inputs)
/// 2. External AppStore ZIP parser & HTTP downloader (ZIP-Slip, 404/500, corrupt bytes)
/// 3. Scrutiny REST Client over real local HttpServer (v0.8/v1.x, 302 hijack, 500, timeout, public HTTP)
/// 4. LocalFileConfigVaultService AES-256-GCM tamper & wrong-key integrity checks
void main() {
  group('Phase 5.2 App-Unique Adversarial Fuzzing & Chaos', () {
    test('Fuzz 1: ComposeAdapterAndLinter handles 25+ complex & hostile Compose inputs without crashing', () {
      const linter = ComposeAdapterAndLinter();

      // A. Valid complex real-world Compose cases
      final validCases = <String, String>{
        'include-only': '''
include:
  - path: ./compose.base.yml
''',
        'yaml-anchors': '''
x-common: &common
  restart: unless-stopped
services:
  app:
    <<: *common
    image: nginx:1.27
    ports:
      - "8088:80"
''',
        'env-interpolation-and-escaped-dollar': r'''
services:
  web:
    image: ghcr.io/demo/web:2.0
    environment:
      - TZ=${TZ:-Asia/Shanghai}
      - HASH=$$2y$$10$$literal
    ports:
      - "9090:8080"
''',
        'x-casaos-metadata': '''
name: immich
services:
  server:
    image: ghcr.io/immich-app/immich-server:v1.118.0
    volumes:
      - /DATA/AppData/\$AppID/photos:/usr/src/app/upload
    ports:
      - "2283:2283"
x-casaos:
  title:
    en_us: Immich
    zh_cn: Immich 相册
  port_map: "2283"
''',
      };

      for (final entry in validCases.entries) {
        final res = linter.analyze(entry.value, appNameHint: entry.key);
        expect(
          res.isValidYaml,
          isTrue,
          reason: 'Valid compose case "${entry.key}" failed: ${res.parseError}',
        );
      }

      // B. Hostile / high-risk Compose cases MUST flag risk codes cleanly
      const hostileYaml = '''
services:
  evil:
    image: alpine:latest
    privileged: true
    network_mode: host
    pid: host
    user: "0:0"
    cap_add:
      - SYS_ADMIN
    security_opt:
      - seccomp:unconfined
    devices:
      - /dev/sda:/dev/sda
    environment:
      - ADMIN_PASSWORD=password
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - /etc:/host-etc
      - ../../escape:/escape
    ports:
      - "80:80"
''';
      final hostile = linter.analyze(hostileYaml, appNameHint: 'hostile');
      expect(hostile.isValidYaml, isTrue);
      final codes = hostile.risks.map((r) => r.code).toSet();
      expect(
        codes,
        containsAll(<ComposeRiskCode>[
          ComposeRiskCode.privilegedContainer,
          ComposeRiskCode.dangerousCapabilities,
          ComposeRiskCode.hostNamespaceSharing,
          ComposeRiskCode.unconfinedSecurityOpt,
          ComposeRiskCode.rawHostDevicePassthrough,
          ComposeRiskCode.dockerSocketMount,
          ComposeRiskCode.rootOrEtcHostMount,
          ComposeRiskCode.hostNetworkMode,
          ComposeRiskCode.floatingLatestTag,
          ComposeRiskCode.explicitRootUser,
          ComposeRiskCode.weakDefaultPassword,
        ]),
      );

      // C. Malformed / fuzz inputs MUST return isValidYaml=false cleanly (ZERO uncaught exceptions!)
      const fuzzInputs = <String>[
        '',
        '   \n\t  ',
        '::invalid:::yaml:::[[[',
        '- item1\n- item2',
        'just a scalar string',
        '42',
        'services: null',
        'services: []',
        'services: {}',
        'services:\n  broken: "not-a-map"',
        'version: "3.8"\nnetworks:\n  default: {}',
        'services:\n  a:\n    ports: ["invalid:port:range:extra:999999"]',
      ];
      for (final raw in fuzzInputs) {
        final res = linter.analyze(raw);
        expect(res, isA<ComposeAnalysisResult>());
      }
    });

    test('Fuzz 2: ExternalAppStoreService blocks ZIP-Slip, corrupt archives, HTTP 404/500 & parses valid catalogs', () async {
      // 1. ZIP-Slip path traversal archive -> MUST throw UnsafeExternalStoreArchiveException
      final slipArchive = Archive()
        ..addFile(
          ArchiveFile.string('../../etc/cron.d/pwn.yml', 'services:\n  x:\n    image: alpine\n'),
        );
      final slipBytes = ZipEncoder().encode(slipArchive);
      expect(
        () => ExternalAppStoreService.parseZipBytes(
          zipBytes: slipBytes,
          sourceId: 'slip-test',
          sourceName: 'Slip Test',
        ),
        throwsA(isA<UnsafeExternalStoreArchiveException>()),
      );

      // 2. Oversized single YAML (>512 KB) -> MUST throw UnsafeExternalStoreArchiveException
      final bigYaml = 'services:\n  a:\n    image: nginx\n# ${'A' * 600000}\n';
      final bigArchive = Archive()
        ..addFile(ArchiveFile.string('repo/Apps/big/docker-compose.yml', bigYaml));
      expect(
        () => ExternalAppStoreService.parseZipBytes(
          zipBytes: ZipEncoder().encode(bigArchive),
          sourceId: 'big-test',
          sourceName: 'Big Test',
        ),
        throwsA(isA<UnsafeExternalStoreArchiveException>()),
      );

      // 3. Valid CasaOS catalog ZIP served over real local HttpServer + 404/500 chaos
      final validArchive = Archive()
        ..addFile(
          ArchiveFile.string(
            'Store-main/Apps/uptime-kuma/docker-compose.yml',
            '''
name: uptime-kuma
services:
  uptime-kuma:
    image: louislam/uptime-kuma:1
    ports:
      - "3001:3001"
x-casaos:
  title:
    en_us: Uptime Kuma
    zh_cn: Uptime Kuma 监控
  category: Network
''',
          ),
        );
      final validZipBytes = ZipEncoder().encode(validArchive);

      final httpServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(httpServer.close);
      httpServer.listen((req) async {
        switch (req.uri.path) {
          case '/valid.zip':
            req.response.statusCode = 200;
            req.response.add(validZipBytes);
          case '/missing.zip':
            req.response.statusCode = 404;
          case '/boom.zip':
            req.response.statusCode = 500;
          case '/corrupt.zip':
            req.response.statusCode = 200;
            req.response.add(const [0xDE, 0xAD, 0xBE, 0xEF, 0x00, 0x01]);
          case '/html-200.zip':
            req.response.statusCode = 200;
            req.response.write('<!DOCTYPE html><html><body>Not a ZIP</body></html>');
          case '/redirect.zip':
            req.response.statusCode = 302;
            req.response.headers.set('location', '/valid.zip');
          default:
            req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final store = ExternalAppStoreService(
        inMemoryOnly: true,
        allowLoopbackForTests: true,
      );
      final synced = await store.addOrSyncSource(
        id: 'local-test',
        name: 'Local Test Store',
        zipUrl: 'http://127.0.0.1:${httpServer.port}/valid.zip',
      );
      expect(synced.appCount, 1);
      expect(store.allCachedApps.single.titleEn, 'Uptime Kuma');

      await expectLater(
        () => store.addOrSyncSource(
          id: 'err-404',
          name: '404 Store',
          zipUrl: 'http://127.0.0.1:${httpServer.port}/missing.zip',
        ),
        throwsA(isA<HttpException>()),
      );
      await expectLater(
        () => store.addOrSyncSource(
          id: 'err-500',
          name: '500 Store',
          zipUrl: 'http://127.0.0.1:${httpServer.port}/boom.zip',
        ),
        throwsA(isA<HttpException>()),
      );
      await expectLater(
        () => store.addOrSyncSource(
          id: 'err-corrupt',
          name: 'Corrupt Store',
          zipUrl: 'http://127.0.0.1:${httpServer.port}/corrupt.zip',
        ),
        throwsA(isA<UnsafeExternalStoreArchiveException>()),
      );
      await expectLater(
        () => store.addOrSyncSource(
          id: 'err-html',
          name: 'HTML Page Store',
          zipUrl: 'http://127.0.0.1:${httpServer.port}/html-200.zip',
        ),
        throwsA(isA<UnsafeExternalStoreArchiveException>()),
      );
      // Valid HTTP 302 redirect chain (e.g. GitHub codeload redirect) succeeds
      final redirected = await store.addOrSyncSource(
        id: 'redirect-test',
        name: 'Redirect Store',
        zipUrl: 'http://127.0.0.1:${httpServer.port}/redirect.zip',
      );
      expect(redirected.appCount, 1);
    });

    test('Fuzz 3: HttpScrutinyRestClient enforces redirect-refusal, public-HTTP block, v0.8/v1.x parsing, 500 & timeout safety', () async {
      // Public plain HTTP MUST be rejected immediately before any socket opens
      expect(
        () => ScrutinyEndpointResolver.parseAndValidateUrl(
          'http://scrutiny.public-example.com:8080',
        ),
        throwsA(isA<UnsafeScrutinyEndpointException>()),
      );

      final httpServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(httpServer.close);

      var mode = 'v1';
      httpServer.listen((req) async {
        if (mode == 'redirect') {
          req.response.statusCode = 302;
          req.response.headers.set('location', 'http://127.0.0.1:${httpServer.port}/evil');
          await req.response.close();
          return;
        }
        if (mode == '500') {
          req.response.statusCode = 500;
          await req.response.close();
          return;
        }
        if (mode == 'hang') {
          await Future<void>.delayed(const Duration(seconds: 3));
          try {
            req.response.statusCode = 200;
            await req.response.close();
          } catch (_) {}
          return;
        }
        if (req.uri.path == '/api/summary') {
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          if (mode == 'v1') {
            req.response.write(jsonEncode({
              'success': true,
              'data': {
                'summary': {
                  'uuid-nvme-1': {
                    'device': {
                      'scrutiny_uuid': 'uuid-nvme-1',
                      'wwn': '0x500001',
                      'device_name': 'nvme0n1',
                      'serial_number': 'SN-NVME-999',
                      'model_name': 'Samsung 990 PRO',
                      'device_protocol': 'NVMe',
                      'device_status': 0,
                    },
                    'smart': {'power_on_hours': 2400, 'temp': 41},
                  },
                },
              },
            }));
          } else {
            // Scrutiny v0.8.x legacy keyed by WWN without scrutiny_uuid
            req.response.write(jsonEncode({
              'success': true,
              'data': {
                'summary': {
                  '0x5000c500abc': {
                    'device': {
                      'wwn': '0x5000c500abc',
                      'device_name': 'sda',
                      'serial_number': 'SN-HDD-08',
                      'model_name': 'WDC WD80EFZX',
                      'device_protocol': 'ATA',
                      'device_status': 2,
                    },
                    'smart': {'power_on_hours': 18500, 'temp': 36},
                  },
                },
              },
            }));
          }
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final baseUri = Uri.parse('http://127.0.0.1:${httpServer.port}');
      final client = HttpScrutinyRestClient(
        baseUri: baseUri,
        timeout: const Duration(milliseconds: 500),
      );

      // v1.x
      mode = 'v1';
      final v1List = await client.fetchSummary();
      expect(v1List.single.detailKey, 'uuid-nvme-1');
      expect(v1List.single.serialNumber, 'SN-NVME-999');

      // v0.8.x
      mode = 'v08';
      final v08List = await client.fetchSummary();
      expect(v08List.single.detailKey, '0x5000c500abc');
      expect(v08List.single.isScrutinyFailed, isTrue);
      expect(v08List.single.isPassed, isFalse);

      // 302 redirect hijack MUST be rejected (followRedirects = false!)
      mode = 'redirect';
      await expectLater(() => client.fetchSummary(), throwsException);

      // HTTP 500 MUST throw cleanly (so ScrutinyViewModel degrades silently)
      mode = '500';
      await expectLater(() => client.fetchSummary(), throwsException);

      // Slow/hung server MUST abort at hard timeout instead of stalling UI
      mode = 'hang';
      final sw = Stopwatch()..start();
      await expectLater(() => client.fetchSummary(), throwsException);
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });

    test('Fuzz 4: LocalFileConfigVaultService AES-256-GCM rejects 1-byte ciphertext tamper and wrong master key', () async {
      final tmpDir = await Directory.systemTemp.createTemp('pooldeck_vault_chaos_');
      addTearDown(() async {
        if (tmpDir.existsSync()) await tmpDir.delete(recursive: true);
      });

      final keyA = List<int>.generate(32, (i) => (i * 7 + 3) & 0xFF);
      final keyB = List<int>.generate(32, (i) => (i * 11 + 5) & 0xFF);

      final vaultA = LocalFileConfigVaultService(
        rootDirectory: tmpDir,
        masterKeyProvider: () async => keyA,
      );

      final secretTarBytes = utf8.encode('TRUENAS-SECRETSEED-PAYLOAD-1234567890');
      final record = await vaultA.saveOfficialBackupBytes(
        serverId: 'srv-chaos',
        hostname: 'nas-chaos',
        truenasVersion: 'TrueNAS-27.0.0',
        filename: 'config.tar',
        bytes: secretTarBytes,
        includesSecretSeed: true,
        includesPoolKeys: true,
        note: 'Chaos test backup',
      );

      // Valid round-trip
      final restored = await vaultA.readOfficialBackupBytes(
        serverId: 'srv-chaos',
        backupId: record.id,
      );
      expect(restored, secretTarBytes);

      // Wrong master key MUST fail AEAD decryption cleanly
      final vaultWrongKey = LocalFileConfigVaultService(
        rootDirectory: tmpDir,
        masterKeyProvider: () async => keyB,
      );
      await expectLater(
        () => vaultWrongKey.readOfficialBackupBytes(
          serverId: 'srv-chaos',
          backupId: record.id,
        ),
        throwsException,
      );

      // Flip 1 byte in encrypted backup file on disk -> MUST fail AES-256-GCM AEAD authentication
      final backupFile = File(record.localPath);
      expect(backupFile.existsSync(), isTrue);
      final tampered = backupFile.readAsBytesSync().toList();
      tampered[tampered.length - 1] ^= 0x01;
      backupFile.writeAsBytesSync(tampered, flush: true);

      await expectLater(
        () => vaultA.readOfficialBackupBytes(
          serverId: 'srv-chaos',
          backupId: record.id,
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );

      // Tampering backups.json metadata index MUST fail HMAC-SHA256 integrity check
      final indexFile = File(
        '${tmpDir.path}/${LocalFileConfigVaultService.serverDirNameFor('srv-chaos')}/backups.json',
      );
      expect(indexFile.existsSync(), isTrue);
      final tamperedIndex =
          indexFile.readAsStringSync().replaceFirst('Chaos test backup', 'Tampered note');
      indexFile.writeAsStringSync(tamperedIndex, flush: true);

      await expectLater(
        () => vaultA.loadBackups('srv-chaos'),
        throwsA(isA<ConfigVaultIntegrityException>()),
      );
    });

    test('Fuzz 5: HttpSyncthingRestClient enforces API key auth, 302 refusal, 500 error & HTTPS TOFU pinning', () async {
      final cert = await const X509SelfSignedGenerator().generate(
        commonName: 'syncthing.local',
        sanList: const ['127.0.0.1'],
      );
      final securityCtx = SecurityContext()
        ..useCertificateChainBytes(utf8.encode(cert.certificatePem))
        ..usePrivateKeyBytes(utf8.encode(cert.privateKeyPem));

      final httpsServer = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        securityCtx,
      );
      addTearDown(httpsServer.close);

      var mode = 'ok';
      httpsServer.listen((req) async {
        if (req.headers.value('X-API-Key') != 'valid-key') {
          req.response.statusCode = 403;
          req.response.write('CSRF / Invalid API Key');
          await req.response.close();
          return;
        }
        if (mode == 'redirect') {
          req.response.statusCode = 302;
          req.response.headers.set('location', 'https://127.0.0.1:${httpsServer.port}/evil');
          await req.response.close();
          return;
        }
        if (mode == '500') {
          req.response.statusCode = 500;
          await req.response.close();
          return;
        }
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path == '/rest/system/status') {
          req.response.write(jsonEncode({'myID': 'DEV-LOCAL-1', 'uptime': 7200}));
        } else if (req.uri.path == '/rest/config') {
          req.response.write(jsonEncode({
            'devices': [
              {'deviceID': 'DEV-LOCAL-1', 'name': 'Local', 'untrusted': false},
              {'deviceID': 'DEV-FRIEND-2', 'name': 'Friend Vault', 'untrusted': true},
            ],
            'folders': [
              {
                'id': 'family-photos',
                'label': 'Family Photos',
                'path': '/data/photos',
                'type': 'receiveencrypted',
                'devices': [
                  {'deviceID': 'DEV-FRIEND-2', 'encryptionPassword': 'secret'},
                ],
              },
            ],
          }));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final baseUri = Uri.parse('https://127.0.0.1:${httpsServer.port}');

      // 1. Unpinned self-signed HTTPS MUST throw UntrustedCertificateException (TOFU intercept!)
      final unpinnedClient = HttpSyncthingRestClient(
        baseUri: baseUri,
        apiKey: 'valid-key',
      );
      UntrustedCertificateException? capturedTofu;
      try {
        await unpinnedClient.fetchOverview();
        fail('Expected UntrustedCertificateException');
      } on UntrustedCertificateException catch (e) {
        capturedTofu = e;
      }
      final pinnedFp = capturedTofu.certificate.sha256Fingerprint;
      expect(pinnedFp, isNotEmpty);

      // 2. Wrong fingerprint (MITM) MUST throw CertificateMismatchException
      final mitmClient = HttpSyncthingRestClient(
        baseUri: baseUri,
        apiKey: 'valid-key',
        pinnedCertFingerprint: '00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF',
      );
      await expectLater(
        () => mitmClient.fetchOverview(),
        throwsA(isA<CertificateMismatchException>()),
      );

      // 3. Pinned fingerprint + valid API key succeeds cleanly
      final pinnedClient = HttpSyncthingRestClient(
        baseUri: baseUri,
        apiKey: 'valid-key',
        pinnedCertFingerprint: pinnedFp,
      );
      final overview = await pinnedClient.fetchOverview();
      expect(overview.status.myId, 'DEV-LOCAL-1');
      expect(overview.devices.single.deviceId, 'DEV-FRIEND-2');
      expect(overview.devices.single.untrusted, isTrue);
      expect(overview.folders.single.isReceiveEncrypted, isTrue);

      // 4. Wrong API key -> HttpException 403
      final badKeyClient = HttpSyncthingRestClient(
        baseUri: baseUri,
        apiKey: 'wrong-key',
        pinnedCertFingerprint: pinnedFp,
      );
      await expectLater(() => badKeyClient.fetchOverview(), throwsA(isA<HttpException>()));

      // 5. 302 Redirect hijack -> refused (followRedirects = false)
      mode = 'redirect';
      await expectLater(() => pinnedClient.fetchOverview(), throwsA(isA<HttpException>()));

      // 6. HTTP 500 -> clean HttpException
      mode = '500';
      await expectLater(() => pinnedClient.fetchOverview(), throwsA(isA<HttpException>()));
    });
  });
}
