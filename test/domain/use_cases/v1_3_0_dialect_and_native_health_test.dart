import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';

void main() {
  group('1. TrueNasApiDialect Routing & ServerCapabilities', () {
    test('routes 25.10, 26.x, 27.0, and future 28.0-BETA accurately and rejects 25.04', () {
      expect(
        TrueNasVersion.parse('TrueNAS-SCALE-25.04.2').isSupported,
        isFalse,
      );

      final d2510 =
          TrueNasApiDialectFactory.forVersionString('TrueNAS-25.10.7');
      expect(d2510, isA<TrueNasDialectV2510>());
      expect(d2510.id, 'v25_10');
      final caps2510 = d2510.buildCapabilities(
        TrueNasVersion.parse('TrueNAS-25.10.7'),
      );
      expect(caps2510.supportsBulkAppUpgrade, isFalse);
      expect(caps2510.supportsSmbStatus, isFalse);
      expect(caps2510.supportsPrivilegeBecomeReadOnly, isFalse);

      final d26 = TrueNasApiDialectFactory.forVersionString('TrueNAS-26.04.0');
      expect(d26.id, 'v25_10');

      final d270 = TrueNasApiDialectFactory.forVersionString('TrueNAS-27.0.0');
      expect(d270, isA<TrueNasDialectV270>());
      expect(d270.id, 'v27_0');
      final caps270 = d270.buildCapabilities(
        TrueNasVersion.parse('TrueNAS-27.0.0'),
      );
      expect(caps270.supportsDatasetUserProperties, isTrue);
      expect(caps270.supportsSmbMinimumProtocol, isTrue);
      expect(caps270.supportsReplicationRunOptions, isTrue);
      expect(caps270.supportsPrivilegeBecomeReadOnly, isTrue);
      expect(caps270.supportsReconnectToken, isTrue);
      expect(caps270.supportsBulkAppUpgrade, isTrue);
      expect(caps270.supportsSmbStatus, isTrue);

      // Future unreleased versions inherit V270 + keep exact TrueNasVersion
      final v28 = TrueNasVersion.parse('TrueNAS-28.0.0-BETA.1');
      final d28 = TrueNasApiDialectFactory.forVersion(v28);
      expect(d28.id, 'v27_0');
      final caps28 = d28.buildCapabilities(v28);
      expect(caps28.version.major, 28);
      expect(caps28.version.minor, 0);
    });

    test('refineWithLiveMethods disables optional features missing on custom server', () {
      final v27 = TrueNasVersion.parse('TrueNAS-27.0.0');
      final refined = TrueNasApiDialectFactory.v270.buildCapabilities(
        v27,
        liveMethodNames: const {
          'system.version',
          'pool.query',
          'smb.status',
          // Omit app.upgrade_bulk and privilege.become_readonly
        },
      );
      expect(refined.supportsSmbStatus, isTrue);
      expect(refined.supportsBulkAppUpgrade, isFalse);
      expect(refined.supportsPrivilegeBecomeReadOnly, isFalse);
    });
  });

  group('2. TrueNAS 27.0.0 Breaking Compatibility Fixes', () {
    test('DatasetDto reads user_properties.comments on 27.0+ and preserves [PoolDeck] marker', () {
      const v27 = TrueNasDialectV270();
      final dto = DatasetDto.fromJson(
        const {
          'id': 'tank/photos',
          'name': 'tank/photos',
          'pool': 'tank',
          'type': 'FILESYSTEM',
          'mountpoint': '/mnt/tank/photos',
          'used': {'parsed': 1024},
          'available': {'parsed': 4096},
          'user_properties': {
            'comments': {'value': '[PoolDeck] Family Photo Album'},
          },
        },
        dialect: v27,
      );
      expect(dto.comments, '[PoolDeck] Family Photo Album');
      expect(dto.comments.startsWith('[PoolDeck]'), isTrue);

      // Fallback to top-level comments when user_properties is absent
      final legacyDto = DatasetDto.fromJson(
        const {
          'id': 'tank/legacy',
          'name': 'tank/legacy',
          'pool': 'tank',
          'type': 'FILESYSTEM',
          'comments': {'value': '[PoolDeck] Legacy Space'},
        },
        dialect: v27,
      );
      expect(legacyDto.comments, '[PoolDeck] Legacy Space');
      expect(legacyDto.comments.startsWith('[PoolDeck]'), isTrue);
    });

    test('SMB config & update payload translate cleanly between enable_smb1 (25.x) and minimum_protocol (27.0+)', () {
      final cfg25 = SmbGlobalConfigDto.fromJson(const {
        'id': 1,
        'netbiosname': 'truenas',
        'workgroup': 'WORKGROUP',
        'description': 'NAS',
        'enable_smb1': false,
        'aapl_extensions': true,
        'multichannel': false,
      });
      expect(cfg25.usesMinimumProtocol, isFalse);
      expect(cfg25.enableSmb1, isFalse);
      expect(cfg25.minimumProtocol, 'SMB2');

      final cfg27 = SmbGlobalConfigDto.fromJson(const {
        'id': 1,
        'netbiosname': 'truenas',
        'workgroup': 'WORKGROUP',
        'description': 'NAS 27',
        'minimum_protocol': 'SMB3',
        'aapl_extensions': true,
        'multichannel': true,
      });
      expect(cfg27.usesMinimumProtocol, isTrue);
      expect(cfg27.minimumProtocol, 'SMB3');
      expect(cfg27.enableSmb1, isFalse);

      final payload25 = TrueNasApiDialectFactory.v2510.buildSmbUpdatePayload(
        netbiosName: 'truenas',
        workgroup: 'WORKGROUP',
        description: 'NAS',
        appleExtensions: true,
        multichannel: false,
        minimumProtocol: 'SMB1',
      );
      expect(payload25['enable_smb1'], isTrue);
      expect(payload25.containsKey('minimum_protocol'), isFalse);

      final payload27 = TrueNasApiDialectFactory.v270.buildSmbUpdatePayload(
        netbiosName: 'truenas',
        workgroup: 'WORKGROUP',
        description: 'NAS',
        appleExtensions: true,
        multichannel: true,
        minimumProtocol: 'SMB3',
      );
      expect(payload27['minimum_protocol'], 'SMB3');
      expect(payload27.containsKey('enable_smb1'), isFalse);
    });

    test('replication.run args adapt between 1-arg (25.x) and 2-arg [id, {}] (27.0+)', () {
      expect(
        TrueNasApiDialectFactory.v2510.buildReplicationRunArgs(7),
        equals([7]),
      );
      expect(
        TrueNasApiDialectFactory.v270.buildReplicationRunArgs(7),
        equals([7, const <String, dynamic>{}]),
      );
    });

    test('VmSummaryDto normalizes null and empty status.domain_state safely', () {
      final vmNull = VmSummaryDto.fromJson(const {
        'id': 1,
        'name': 'ubuntu',
        'vcpus': 2,
        'cores': 2,
        'threads': 1,
        'memory': 4096,
        'status': {'state': 'STOPPED', 'domain_state': null, 'pid': null},
      });
      expect(vmNull.domainState, isNull);
      expect(vmNull.vcpus, 4);

      final vmEmpty = VmSummaryDto.fromJson(const {
        'id': 2,
        'name': 'debian',
        'vcpus': 1,
        'memory': 2048,
        'status': {'state': 'RUNNING', 'domain_state': '   ', 'pid': 1234},
      });
      expect(vmEmpty.domainState, isNull);
      expect(vmEmpty.isRunning, isTrue);
    });
  });

  group('3. Dialect-Aware API Compatibility Diff against Dual Fixtures', () {
    const diffUc = ApiCompatibilityDiffUseCase();

    Map<String, dynamic> loadFixture(String path) {
      final raw = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
      return Map<String, dynamic>.from(raw['methods'] as Map);
    }

    test('25.10.7 fixture passes V2510 with 0 incompatibilities & 0 locks', () {
      final methods = loadFixture(
        'test/fixtures/truenas_25_10_7_contracts_schema.json',
      );
      final summary = diffUc.evaluate(
        serverVersion: 'TrueNAS-25.10.7',
        liveMethods: methods,
        contracts: TrueNasApiDialectFactory.v2510.expectedContracts,
      );
      expect(summary.incompatibleCount, 0);
      expect(summary.incompatibleWriteLocks, isEmpty);
    });

    test('27.0.0 fixture passes V270 with 0 incompatibilities, while V2510 detects real smb.update drift', () {
      final methods27 = loadFixture(
        'test/fixtures/truenas_27_0_0_contracts_schema.json',
      );
      final summary27 = diffUc.evaluate(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: methods27,
        contracts: TrueNasApiDialectFactory.v270.expectedContracts,
      );
      expect(summary27.incompatibleCount, 0);
      expect(summary27.incompatibleWriteLocks, isEmpty);

      // Sanity proof: evaluating 27.0 against old V2510 catches smb.update enable_smb1 removal
      final mismatch = diffUc.evaluate(
        serverVersion: 'TrueNAS-27.0.0',
        liveMethods: methods27,
        contracts: TrueNasApiDialectFactory.v2510.expectedContracts,
      );
      expect(mismatch.isMethodLocked('smb.update'), isTrue);
    });

    test('contract fingerprint encodes dialect id & RBAC scope to prevent stale cache collisions', () {
      final fp25 = computePoolDeckContractFingerprint(
        TrueNasApiDialectFactory.v2510.expectedContracts,
        'full_admin',
        'v25_10',
      );
      final fp27 = computePoolDeckContractFingerprint(
        TrueNasApiDialectFactory.v270.expectedContracts,
        'full_admin',
        'v27_0',
      );
      final fp27Ro = computePoolDeckContractFingerprint(
        TrueNasApiDialectFactory.v270.expectedContracts,
        'rbac_restricted',
        'v27_0',
      );
      expect(fp25, startsWith('v3-v25_10-full_admin-'));
      expect(fp27, startsWith('v3-v27_0-full_admin-'));
      expect(fp27Ro, startsWith('v3-v27_0-rbac_restricted-'));
      expect(fp25, isNot(equals(fp27)));
      expect(fp27, isNot(equals(fp27Ro)));
    });
  });

  group('4. Layer-1 DiskNativeHealthEvaluator (Word-Boundary Correlation & Tiers)', () {
    const evaluator = DiskNativeHealthEvaluator();

    DiskDto makeDisk({
      String name = 'sda',
      String serial = 'WD-WCC7K123456',
      int? temp = 34,
    }) {
      return DiskDto(
        name: name,
        serial: serial,
        model: 'WD Red Plus 8TB',
        sizeBytes: 8 * 1024 * 1024 * 1024 * 1024,
        temperatureCelsius: temp,
      );
    }

    test('healthy drive with no errors/alerts evaluates to healthy', () {
      final res = evaluator.evaluate(
        deviceName: 'sda',
        disk: makeDisk(temp: 35),
      );
      expect(res.tier, DiskNativeHealthTier.healthy);
      expect(res.hasZfsErrors, isFalse);
      expect(res.hasAlerts, isFalse);
      expect(
        AppLocalizationsZh().resolveMessage(res.shortBadgeMessage),
        '原生健康',
      );
    });

    test('strict word-boundary prevents sda from matching sdaa, while matching /dev/sda and serial', () {
      const sdaaAlert = AlertDto(
        uuid: 'a1',
        level: 'CRITICAL',
        formatted: 'Device: /dev/sdaa [SAT], 2 Currently unreadable (pending) sectors.',
        klass: 'SMART',
        dismissed: false,
      );
      const dismissedSdaAlert = AlertDto(
        uuid: 'a2',
        level: 'CRITICAL',
        formatted: 'Device: /dev/sda [SAT], SMART self-test failed.',
        klass: 'SMART',
        dismissed: true,
      );
      const serialAlert = AlertDto(
        uuid: 'a3',
        level: 'WARNING',
        formatted: 'Drive serial WD-WCC7K123456 reported 4 reallocated sectors.',
        klass: 'SMART',
        dismissed: false,
      );

      final sdaWithoutSerialMatch = evaluator.evaluate(
        deviceName: 'sda',
        disk: makeDisk(name: 'sda', serial: 'OTHER-SERIAL99'),
        activeAlerts: const [sdaaAlert, dismissedSdaAlert],
      );
      expect(sdaWithoutSerialMatch.tier, DiskNativeHealthTier.healthy);
      expect(sdaWithoutSerialMatch.matchedAlerts, isEmpty);

      final sdaaSummary = evaluator.evaluate(
        deviceName: 'sdaa',
        disk: makeDisk(name: 'sdaa', serial: 'DIFF-999999'),
        activeAlerts: const [sdaaAlert],
      );
      expect(sdaaSummary.tier, DiskNativeHealthTier.critical);
      expect(sdaaSummary.hasSmartAlert, isTrue);
      expect(
        AppLocalizationsZh().resolveMessage(sdaaSummary.shortBadgeMessage),
        'SMART 告警',
      );

      final serialMatched = evaluator.evaluate(
        deviceName: 'sdb',
        disk: makeDisk(name: 'sdb', serial: 'WD-WCC7K123456'),
        activeAlerts: const [serialAlert],
      );
      expect(serialMatched.tier, DiskNativeHealthTier.attention);
      expect(serialMatched.hasSmartAlert, isTrue);
      expect(serialMatched.matchedAlerts.length, 1);
    });

    test('ZFS errors, warm/critical thermals, and faulted status escalate accurately', () {
      final zfsErr = evaluator.evaluate(
        deviceName: 'sdc',
        checksumErrors: 3,
        disk: makeDisk(name: 'sdc', temp: 36),
      );
      expect(zfsErr.tier, DiskNativeHealthTier.attention);
      expect(zfsErr.totalZfsErrors, 3);
      expect(
        AppLocalizationsEn().resolveMessage(zfsErr.shortBadgeMessage),
        'I/O Errors',
      );

      final warm = evaluator.evaluate(
        deviceName: 'sdd',
        disk: makeDisk(name: 'sdd', temp: 47),
      );
      expect(warm.tier, DiskNativeHealthTier.attention);
      expect(warm.isThermalWarm, isTrue);
      expect(warm.isThermalCritical, isFalse);

      final hot = evaluator.evaluate(
        deviceName: 'sde',
        disk: makeDisk(name: 'sde', temp: 54),
      );
      expect(hot.tier, DiskNativeHealthTier.critical);
      expect(hot.isThermalCritical, isTrue);

      final faulted = evaluator.evaluate(
        deviceName: 'sdf',
        vdevStatus: 'FAULTED',
        disk: makeDisk(name: 'sdf', temp: 33),
      );
      expect(faulted.tier, DiskNativeHealthTier.critical);
      expect(faulted.isFaultedOrUnavailable, isTrue);
    });

    test('applies media-aware thermal thresholds for HDD (45/52), SATA SSD (55/65), and NVMe (65/75)', () {
      // SATA SSD at 54°C is healthy (would falsely alert under old 45/52 HDD thresholds)
      const sataSsd54 = DiskDto(
        name: 'sdg',
        serial: 'SSD-SN-01',
        model: 'Samsung 870 EVO',
        sizeBytes: 2 * 1024 * 1024 * 1024 * 1024,
        type: 'SSD',
        bus: 'SATA',
        temperatureCelsius: 54,
      );
      final ssdOk = evaluator.evaluate(deviceName: 'sdg', disk: sataSsd54);
      expect(ssdOk.tier, DiskNativeHealthTier.healthy);
      expect(ssdOk.thermalThresholds.warmC, 55);
      expect(ssdOk.thermalThresholds.criticalC, 65);

      final ssdWarm = evaluator.evaluate(
        deviceName: 'sdg',
        disk: sataSsd54.copyWith(temperatureCelsius: 55),
      );
      expect(ssdWarm.tier, DiskNativeHealthTier.attention);
      expect(ssdWarm.isThermalWarm, isTrue);

      final ssdCrit = evaluator.evaluate(
        deviceName: 'sdg',
        disk: sataSsd54.copyWith(temperatureCelsius: 65),
      );
      expect(ssdCrit.tier, DiskNativeHealthTier.critical);
      expect(ssdCrit.isThermalCritical, isTrue);

      // NVMe at 60°C and 64°C is healthy; warms at 65°C and escalates critical at 75°C
      const nvme64 = DiskDto(
        name: 'nvme0n1',
        serial: 'NVME-SN-01',
        model: 'WD Black SN850X',
        sizeBytes: 2 * 1024 * 1024 * 1024 * 1024,
        type: 'SSD',
        bus: 'NVME',
        subsystem: 'nvme',
        temperatureCelsius: 64,
      );
      final nvmeOk = evaluator.evaluate(deviceName: 'nvme0n1', disk: nvme64);
      expect(nvmeOk.tier, DiskNativeHealthTier.healthy);
      expect(nvmeOk.thermalThresholds.warmC, 65);
      expect(nvmeOk.thermalThresholds.criticalC, 75);

      final nvmeWarm = evaluator.evaluate(
        deviceName: 'nvme0n1',
        disk: nvme64.copyWith(temperatureCelsius: 65),
      );
      expect(nvmeWarm.tier, DiskNativeHealthTier.attention);
      expect(nvmeWarm.isThermalWarm, isTrue);

      final nvmeCrit = evaluator.evaluate(
        deviceName: 'nvme0n1',
        disk: nvme64.copyWith(temperatureCelsius: 75),
      );
      expect(nvmeCrit.tier, DiskNativeHealthTier.critical);
      expect(nvmeCrit.isThermalCritical, isTrue);
    });
  });

  group('5. AppPreferencesViewModel Welcome Guide & Biometric Prompt Persistence', () {
    test('persists hasCompletedWelcomeGuide & biometricPromptDismissed across restarts', () async {
      final vault = InMemorySecureVaultService();
      final prefsStore = InMemoryUiPreferencesStore();
      final prefs1 = AppPreferencesViewModel(
        vaultService: vault,
        prefsStore: prefsStore,
      );
      await prefs1.initialize();
      expect(prefs1.hasCompletedWelcomeGuide, isFalse);
      expect(prefs1.biometricPromptDismissed, isFalse);

      prefs1.completeWelcomeGuide();
      prefs1.dismissBiometricPrompt();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(prefs1.hasCompletedWelcomeGuide, isTrue);
      expect(prefs1.biometricPromptDismissed, isTrue);

      final prefs2 = AppPreferencesViewModel(
        vaultService: vault,
        prefsStore: prefsStore,
      );
      await prefs2.initialize();
      expect(prefs2.hasCompletedWelcomeGuide, isTrue);
      expect(prefs2.biometricPromptDismissed, isTrue);

      prefs2.resetWelcomeGuide();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final prefs3 = AppPreferencesViewModel(
        vaultService: vault,
        prefsStore: prefsStore,
      );
      await prefs3.initialize();
      expect(prefs3.hasCompletedWelcomeGuide, isFalse);
    });
  });
}
