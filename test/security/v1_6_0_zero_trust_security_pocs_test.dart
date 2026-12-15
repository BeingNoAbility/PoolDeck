import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_v25.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/demo/in_memory_demo_rpc_transport.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/host_path_security_policy.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({Duration duration = const Duration(seconds: 4)}) =>
      const Stream.empty();
}

class _FaultySecureStorage extends FlutterSecureStorage {
  _FaultySecureStorage({this.failReads = false});

  bool failReads;
  int writeAttempts = 0;
  final Map<String, String> backing = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failReads) throw StateError('simulated keychain read failure');
    return backing[key];
  }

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
    writeAttempts++;
    if (value == null) {
      backing.remove(key);
    } else {
      backing[key] = value;
    }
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
  }) async {
    backing.remove(key);
  }
}

class _FakeLocalAuth extends LocalAuthentication {
  _FakeLocalAuth({this.supported = true});
  final bool supported;

  @override
  Future<bool> get canCheckBiometrics async => supported;

  @override
  Future<bool> isDeviceSupported() async => supported;
}

void main() {
  group('v1.6.0 Pillar 1 — Zero-Trust Security PoC Regressions', () {
    testWidgets(
      'PoC-1: Biometric lock hard root gate mounts ZERO router/onboarding & reads ZERO API keys while locked',
      (tester) async {
        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore({
          'auto_reconnect_last_server': 'true',
          'welcome_guide_completed': 'true',
        });
        await vault.setBiometricLockEnabled(true);
        await vault.saveProfile(
          NasServerProfile(
            id: 'nas-home',
            name: 'Home NAS',
            lanHost: '192.0.2.10',
            lanPort: 443,
            lastConnectedAt: DateTime.now(),
          ),
        );
        await vault.saveApiKey('nas-home', '1-secret-api-key');

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.mobile,
            vaultServiceOverride: vault,
            prefsStoreOverride: prefsStore,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('zh'),
          ),
        );
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 80));
        }

        expect(find.byKey(const Key('app_biometric_lock_overlay')), findsOneWidget);
        expect(vault.biometricAuthCalls, 0);
        // Critical invariant: ZERO API keys read while locked!
        expect(vault.getApiKeyCalls, 0);
        // Router/onboarding must NOT even exist in the widget tree (no Offstage!)
        expect(find.byType(MobileOnboardingPage, skipOffstage: false), findsNothing);
      },
    );

    test(
      'PoC-2: Transient OS Keychain read failure Fails-Closed on biometrics and NEVER overwrites AES master key or saved profiles',
      () async {
        final vault = InMemorySecureVaultService();
        await vault.setBiometricLockEnabled(true);
        await vault.saveProfile(
          const NasServerProfile(
            id: 'nas-1',
            name: 'Primary NAS',
            lanHost: '192.0.2.20',
            lanPort: 443,
          ),
        );
        final originalKey = await vault.getOrCreateVaultMasterKey();

        // 2A: Biometric check Fails-Closed on transient read failure
        vault.simulateReadUnavailableOnce = true;
        final prefsVm = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: InMemoryUiPreferencesStore({'biometric_lock_hint': 'true'}),
        );
        await prefsVm.initialize();
        expect(prefsVm.biometricLockEnabled, isTrue);
        expect(prefsVm.biometricLockUnavailable, isTrue);

        // 2B: Master key refuses to mint/overwrite on transient read failure
        vault.simulateReadUnavailableOnce = true;
        await expectLater(
          vault.getOrCreateVaultMasterKey(),
          throwsA(isA<VaultUnavailableException>()),
        );
        // Once Keychain recovers, original key is 100% intact!
        expect(await vault.getOrCreateVaultMasterKey(), equals(originalKey));

        // 2C: saveProfile refuses to wipe existing profiles on transient read failure
        vault.simulateReadUnavailableOnce = true;
        await expectLater(
          vault.saveProfile(
            const NasServerProfile(
              id: 'nas-2',
              name: 'Second NAS',
              lanHost: '192.0.2.21',
              lanPort: 443,
            ),
          ),
          throwsA(isA<VaultUnavailableException>()),
        );
        final surviving = await vault.loadProfiles();
        expect(surviving.map((p) => p.id), equals(['nas-1']));
      },
    );

    test(
      'PoC-3: Scheduled S.M.A.R.T. commands use lsblk -dnPpo (full /dev paths) and propagate real exit codes without || true',
      () {
        const uc = SmartTestScheduleUseCase();
        for (final mode in SmartTestMode.values) {
          for (final scope in SmartTestTargetScope.values) {
            final cmd = uc.buildSmartctlCommand(
              mode: mode,
              scope: scope,
              serials: scope == SmartTestTargetScope.selectedSerials
                  ? const ['WD-ABC12345']
                  : const [],
            );
            expect(cmd, contains('lsblk -dnPpo '));
            expect(cmd, isNot(contains('lsblk -dnPo ')));
            expect(cmd, isNot(contains('|| true')));
            expect(cmd, contains('exit \$rc'));
          }
        }
      },
    );

    test(
      'PoC-4: Docker Compose linter blocks /mnt/../../ traversal, //etc/shadow, and /dev /proc /sys /run host mounts with HIGH severity',
      () {
        const linter = ComposeAdapterAndLinter();
        const hostileYaml = '''
services:
  escape:
    image: alpine:3.20
    volumes:
      - /mnt/../../:/host_root
      - /mnt/../etc:/host_etc
      - //etc/shadow:/shadow:ro
      - /run:/host_run
      - /dev:/host_dev
      - /proc/sys:/host_proc
      - /sys/fs:/host_sys
''';
        final inspection = linter.analyze(hostileYaml);
        expect(inspection.isValidYaml, isTrue);
        expect(inspection.risks.any((r) => r.isHigh), isTrue);
        expect(
          inspection.risks.where((r) => r.isHigh).length,
          greaterThanOrEqualTo(7),
        );
        expect(
          inspection.risks.any((r) => r.code == ComposeRiskCode.rawHostDevicePassthrough),
          isTrue,
        );
        expect(
          inspection.risks.any((r) => r.code == ComposeRiskCode.rootOrEtcHostMount),
          isTrue,
        );
        // Safe scoped time & GPU/VPN devices still work cleanly without high-risk noise
        expect(HostPathSecurityPolicy.isReadOnlyTimeFile('/etc/localtime'), isTrue);
        expect(HostPathSecurityPolicy.isSafeScopedVirtualDevice('/dev/dri'), isTrue);
        expect(HostPathSecurityPolicy.isDangerousHostDevicePath('/dev/dri/../sda'), isTrue);
        // Raw parent traversal is rejected even when normalized path lands inside /mnt/
        expect(HostPathSecurityPolicy.isSafeMntPath('/mnt/tank/../tank/safe'), isFalse);
        // Unsafe drive serials are rejected against shell injection
        const smartUc = SmartTestScheduleUseCase();
        expect(
          () => smartUc.buildSmartctlCommand(
            mode: SmartTestMode.short,
            scope: SmartTestTargetScope.selectedSerials,
            serials: const ['SN1; rm -rf /'],
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'PoC-5: External app store blocks forged-header ZIP bomb during streaming inflate and blocks private/loopback SSRF URIs',
      () {
        // SSRF redirect/host checks
        expect(
          ExternalAppStoreService.isAllowedStoreUri(
            Uri.parse('https://github.com/org/repo/archive/main.zip'),
          ),
          isTrue,
        );
        // Plaintext HTTP targeting a public host MUST be rejected
        expect(
          ExternalAppStoreService.isAllowedStoreUri(
            Uri.parse('http://example.com/store.zip'),
          ),
          isFalse,
        );
        expect(
          ExternalAppStoreService.isAllowedStoreUri(
            Uri.parse('http://127.0.0.1:8080/evil.zip'),
          ),
          isFalse,
        );
        expect(
          ExternalAppStoreService.isAllowedStoreUri(
            Uri.parse('https://127.0.0.1/evil.zip'),
            allowLoopbackForTests: true,
            isRedirectTarget: true,
          ),
          isFalse,
        );
        expect(
          ExternalAppStoreService.isAllowedStoreUri(
            Uri.parse('https://192.168.10.20/evil.zip'),
            isRedirectTarget: true,
          ),
          isFalse,
        );
        expect(
          ExternalAppStoreService.isAllowedStoreUri(
            Uri.parse('https://[::ffff:127.0.0.1]/evil.zip'),
            isRedirectTarget: true,
          ),
          isFalse,
        );

        // True forged-header ZIP bomb: header declares 100 bytes while actual
        // deflated payload expands to 600 KB -> MUST abort inside _BoundedOutputStream!
        final archive = Archive();
        final hugeBytes = utf8.encode(
          'services:\n  a:\n    image: alpine\n# ${'A' * (600 * 1024)}\n',
        );
        archive.addFile(
          ArchiveFile('repo/Apps/bomb/docker-compose.yml', hugeBytes.length, hugeBytes),
        );
        final forgedZip = List<int>.from(ZipEncoder().encode(archive));
        final declaredLen = hugeBytes.length;
        final origLe = <int>[
          declaredLen & 0xFF,
          (declaredLen >> 8) & 0xFF,
          (declaredLen >> 16) & 0xFF,
          (declaredLen >> 24) & 0xFF,
        ];
        final spoofLe = <int>[100, 0, 0, 0];
        var patched = 0;
        for (var i = 0; i <= forgedZip.length - 4; i++) {
          if (forgedZip[i] == origLe[0] &&
              forgedZip[i + 1] == origLe[1] &&
              forgedZip[i + 2] == origLe[2] &&
              forgedZip[i + 3] == origLe[3]) {
            forgedZip[i] = spoofLe[0];
            forgedZip[i + 1] = spoofLe[1];
            forgedZip[i + 2] = spoofLe[2];
            forgedZip[i + 3] = spoofLe[3];
            patched++;
          }
        }
        expect(patched, greaterThanOrEqualTo(2));
        expect(
          () => ExternalAppStoreService.parseZipBytes(
            zipBytes: forgedZip,
            sourceId: 'bomb',
            sourceName: 'Bomb',
          ),
          throwsA(
            isA<UnsafeExternalStoreArchiveException>().having(
              (e) => e.message,
              'message',
              contains('streaming decompression'),
            ),
          ),
        );

        // Cumulative streaming cap: two honest 300 KB entries under a 400 KB
        // total budget must abort inside _BoundedOutputStream on entry #2.
        final multiArchive = Archive();
        final entryBytes = utf8.encode(
          'services:\n  a:\n    image: alpine\n# ${'B' * (300 * 1024)}\n',
        );
        multiArchive.addFile(
          ArchiveFile('repo/Apps/app1/docker-compose.yml', entryBytes.length, entryBytes),
        );
        multiArchive.addFile(
          ArchiveFile('repo/Apps/app2/docker-compose.yml', entryBytes.length, entryBytes),
        );
        final multiZip = ZipEncoder().encode(multiArchive);
        expect(
          () => ExternalAppStoreService.parseZipBytes(
            zipBytes: multiZip,
            sourceId: 'multi',
            sourceName: 'Multi',
            maxDecompressedBytes: 400 * 1024,
          ),
          throwsA(
            isA<UnsafeExternalStoreArchiveException>().having(
              (e) => e.message,
              'message',
              contains('during streaming decompression (possible ZIP bomb)'),
            ),
          ),
        );
      },
    );

    test(
      'PoC-2b: Production KeychainSecureVaultService Fails-Closed on transient OS Keychain errors',
      () async {
        final storage = _FaultySecureStorage(failReads: true);
        final vault = KeychainSecureVaultService(
          storage: storage,
          localAuth: _FakeLocalAuth(supported: true),
        );

        // SV-01: Biometric lock Fails-Closed on VaultUnavailable
        expect(await vault.isBiometricLockEnabled(), isTrue);
        expect(vault.isUsingVolatileFallback, isTrue);

        // SV-02: saveProfile refuses to overwrite OS Keychain on read error
        final beforeWrites = storage.writeAttempts;
        await expectLater(
          vault.saveProfile(
            const NasServerProfile(
              id: 'p-1',
              name: 'NAS',
              lanHost: '10.0.0.5',
            ),
          ),
          throwsA(isA<VaultUnavailableException>()),
        );
        expect(storage.writeAttempts, beforeWrites);

        // SV-03: getOrCreateVaultMasterKey refuses to regenerate AES key on read error
        await expectLater(
          vault.getOrCreateVaultMasterKey(),
          throwsA(isA<VaultUnavailableException>()),
        );
        expect(storage.writeAttempts, beforeWrites);

        // SV-04: savePassword refuses persistence under volatile fallback
        await expectLater(
          vault.savePassword('p-1', 'secret'),
          throwsA(isA<StateError>()),
        );
      },
    );

    test(
      'PoC-6: TrueNasAdapterV25.fetchDisks Fails-Closed (isUnused=false) when disk.details fails even if disk.pool is null',
      () async {
        final demo = EmbeddedDemoTrueNasServer();
        final rpc = TrueNasRpcClient();
        await rpc.connectWithTransport(
          InMemoryDemoRpcTransport(demo),
          displayUri: Uri.parse('wss://demo.local/api/current'),
        );
        addTearDown(() async {
          await rpc.disconnect();
          await demo.stop();
        });
        await rpc.call('auth.login_ex', [
          {
            'mechanism': 'PASSWORD_PLAIN',
            'username': 'truenas_admin',
            'password': 'demo-password',
          }
        ]);
        // Force `disk.details` to fail via incompatible lock simulation
        rpc.setIncompatibleLocks({'disk.details': const ['Simulated failure']});
        final adapter = TrueNasAdapterV25(
          rpcClient: rpc,
          version: TrueNasVersion.minimumSupported,
        );
        final disks = await adapter.fetchDisks();
        expect(disks, isNotEmpty);
        expect(
          disks.every((d) => d.isUnused == false),
          isTrue,
          reason: 'When disk.details fails, NO disk may be marked wipeable/unused',
        );
      },
    );

    test('EndpointAddress.extractHost preserves IPv6 addresses cleanly', () {
      expect(EndpointAddress.extractHost('[fd00::1]:443'), 'fd00::1');
      expect(EndpointAddress.extractHost('fd00::1'), 'fd00::1');
      expect(EndpointAddress.extractHost('192.168.10.20:443'), '192.168.10.20');
      expect(EndpointAddress.extractHost('nas.local'), 'nas.local');
    });
  });
}
