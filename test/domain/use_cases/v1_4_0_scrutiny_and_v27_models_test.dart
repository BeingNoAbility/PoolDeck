import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';

import '../../fakes/strict_demo_server.dart';

class _TestLoopbackHttpOverrides extends HttpOverrides {}

class _TestIdleDiscoveryService implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({Duration duration = Duration.zero}) =>
      const Stream.empty();
}

class _FakePrefetchScrutinyClient implements ScrutinyRestClient {
  _FakePrefetchScrutinyClient({
    required this.summaries,
    required this.detailsByKey,
  });

  final List<ScrutinyDeviceSummaryDto> summaries;
  final Map<String, ScrutinySmartDetailsDto> detailsByKey;
  final List<String> fetchedDetailKeys = [];

  @override
  Future<List<ScrutinyDeviceSummaryDto>> fetchSummary() async => summaries;

  @override
  Future<ScrutinySmartDetailsDto?> fetchDeviceDetails(
    ScrutinyDeviceSummaryDto summary, {
    String durationKey = 'forever',
  }) async {
    fetchedDetailKeys.add(summary.detailKey);
    return detailsByKey[summary.detailKey];
  }
}

void main() {
  group('1. Scrutiny Layer-2 DTO Parsing (v0.8 wwn & v1.x scrutiny_uuid)', () {
    test('parses v1.x scrutiny_uuid summary & ATA details accurately', () {
      final summary = ScrutinyDeviceSummaryDto.fromSummaryEntry(
        'uuid-key',
        const {
          'device': {
            'scrutiny_uuid': '11111111-1111-4111-8111-000000000004',
            'wwn': '0x50014ee269000004',
            'device_name': '/dev/sde',
            'serial_number': 'wd-wmc123404',
            'model_name': 'WDC WD80EFZZ',
            'firmware': '81.00A81',
            'device_protocol': 'ATA',
            'device_status': 2,
          },
          'smart': {
            'power_on_hours': 21840,
            'temp': 41,
            'collector_date': '2026-12-14T10:00:00Z',
          },
        },
      );
      expect(summary.detailKey, '11111111-1111-4111-8111-000000000004');
      expect(summary.normalizedSerial, 'WD-WMC123404');
      expect(summary.normalizedDeviceName, 'sde');
      expect(summary.healthStatus, ScrutinyHealthStatus.failedScrutiny);
      expect(summary.isScrutinyFailed, isTrue);

      final details = ScrutinySmartDetailsDto.fromDetailsResponse(
        fallbackSummary: summary,
        json: const {
          'success': true,
          'data': {
            'smart_results': [
              {
                'date': '2026-12-13T10:00:00Z',
                'power_on_hours': 21816,
                'power_cycle_count': 88,
                'attrs': {
                  '5': {'attribute_id': 5, 'raw_value': 1, 'value': 100},
                },
              },
              {
                'date': '2026-12-14T10:00:00Z',
                'power_on_hours': 21840,
                'power_cycle_count': 89,
                'attrs': {
                  '5': {'attribute_id': 5, 'raw_value': 4, 'value': 100},
                  '187': {'attribute_id': 187, 'raw_value': 0, 'value': 100},
                  '188': {'attribute_id': 188, 'raw_value': 1, 'value': 100},
                  '197': {'attribute_id': 197, 'raw_value': 2, 'value': 100},
                  '198': {'attribute_id': 198, 'raw_value': 0, 'value': 100},
                },
              },
            ],
          },
        },
      );
      expect(details.powerOnHours, 21840);
      expect(details.powerCycleCount, 89);
      expect(details.reallocatedSectors, 4);
      expect(details.currentPendingSectors, 2);
      expect(details.hasCriticalAtaDefects, isTrue);
      expect(details.hasCriticalSignal, isTrue);
    });

    test('parses v0.8 wwn-only NVMe summary & endurance details accurately', () {
      final summary = ScrutinyDeviceSummaryDto.fromSummaryEntry(
        'eui.002538b123456789',
        const {
          'device': {
            'wwn': 'eui.002538b123456789',
            'device_name': 'nvme0n1',
            'serial_number': 'S64GNX0T1122',
            'device_protocol': 'NVMe',
            'device_status': 0,
          },
          'smart': {
            'power_on_hours': 6120,
            'temp': 38,
          },
        },
      );
      expect(summary.detailKey, 'eui.002538b123456789');
      expect(summary.isNvme, isTrue);
      expect(summary.isPassed, isTrue);

      final details = ScrutinySmartDetailsDto.fromDetailsResponse(
        fallbackSummary: summary,
        json: const {
          'data': {
            'smart_results': [
              {
                'date': '2026-12-14T10:00:00Z',
                'power_on_hours': 6120,
                'total_bytes_written': 48000000000000,
                'attrs': {
                  'percentage_used': {'attribute_id': 'percentage_used', 'value': 85},
                  'available_spare': {'attribute_id': 'available_spare', 'value': 98},
                  'media_errors': {'attribute_id': 'media_errors', 'value': 0},
                  'critical_warning': {'attribute_id': 'critical_warning', 'value': 0},
                },
              },
            ],
          },
        },
      );
      expect(details.nvmePercentageUsed, 85);
      expect(details.nvmeRemainingLifePercent, 15);
      expect(details.hasElevatedNvmeWear, isTrue);
      expect(details.hasAttentionSignal, isTrue);
      expect(details.hasCriticalSignal, isFalse);
    });
  });

  group('2. Scrutiny Endpoint Security Guard & Auto-Discovery', () {
    test('allows LAN/Tailscale/loopback HTTP & any HTTPS; blocks public plaintext HTTP', () {
      expect(
        ScrutinyEndpointResolver.parseAndValidateUrl('http://192.168.1.50:30080')
            .toString(),
        'http://192.168.1.50:30080',
      );
      expect(
        ScrutinyEndpointResolver.parseAndValidateUrl('http://100.64.10.5:8080/')
            .toString(),
        'http://100.64.10.5:8080',
      );
      expect(
        ScrutinyEndpointResolver.parseAndValidateUrl('https://scrutiny.example.com/sub/')
            .toString(),
        'https://scrutiny.example.com/sub',
      );
      expect(
        () => ScrutinyEndpointResolver.parseAndValidateUrl(
          'http://scrutiny.example.com:8080',
        ),
        throwsA(isA<UnsafeScrutinyEndpointException>()),
      );
    });

    test('auto-discovers Scrutiny portal from installed apps and replaces 0.0.0.0 with NAS host', () {
      const scrutinyApp = InstalledAppDto(
        id: 'scrutiny',
        name: 'scrutiny',
        state: 'RUNNING',
        customApp: false,
        portals: {'Web UI': 'http://0.0.0.0:30080/'},
        containerImages: ['ghcr.io/analogj/scrutiny:master-omnibus'],
      );
      final resolved = ScrutinyEndpointResolver.resolveForSession(
        installedApps: const [scrutinyApp],
        nasHost: '192.168.50.10',
      );
      expect(resolved.toString(), 'http://192.168.50.10:30080');

      final overridden = ScrutinyEndpointResolver.resolveForSession(
        overrideUrl: 'https://scrutiny.home.arpa',
        installedApps: const [scrutinyApp],
        nasHost: '192.168.50.10',
      );
      expect(overridden.toString(), 'https://scrutiny.home.arpa');
    });
  });

  group('3. Layer-1 + Layer-2 Health Fusion Escalation', () {
    const evaluator = DiskNativeHealthEvaluator();
    const healthyDisk = DiskDto(
      name: 'sde',
      serial: 'WD-WMC123404',
      model: 'WDC WD80EFZZ',
      sizeBytes: 8000000000000,
      temperatureCelsius: 36,
    );

    test('escalates clean native drive when Scrutiny reports reallocated sectors', () {
      const summary = ScrutinyDeviceSummaryDto(
        detailKey: 'k1',
        wwn: '0x1',
        deviceName: 'sde',
        serialNumber: 'WD-WMC123404',
        modelName: 'WDC',
        firmware: '81.0',
        protocol: 'ATA',
        deviceStatusBitmask: 2,
        powerOnHours: 12000,
      );
      const details = ScrutinySmartDetailsDto(
        summary: summary,
        reallocatedSectors: 3,
      );

      final res = evaluator.evaluate(
        deviceName: 'sde',
        disk: healthyDisk,
        scrutinySummary: summary,
        scrutinyDetails: details,
      );
      expect(res.tier, DiskNativeHealthTier.critical);
      expect(res.hasSmartAlert, isTrue);
      expect(res.hasScrutinyTelemetry, isTrue);
    });

    test('escalates to critical from Scrutiny summary isSmartFailed alone (before lazy detail fetch)', () {
      const smartFailedOnlySummary = ScrutinyDeviceSummaryDto(
        detailKey: 'k2',
        wwn: '0x2',
        deviceName: 'sde',
        serialNumber: 'WD-WMC123404',
        modelName: 'WDC',
        firmware: '81.0',
        protocol: 'ATA',
        deviceStatusBitmask: 1, // bit 0 = SMART failed
        powerOnHours: 14000,
      );
      final res = evaluator.evaluate(
        deviceName: 'sde',
        disk: healthyDisk,
        scrutinySummary: smartFailedOnlySummary,
        scrutinyDetails: null,
      );
      expect(res.tier, DiskNativeHealthTier.critical);
      expect(res.hasSmartAlert, isTrue);
    });
  });

  group('4. TrueNAS 27.0 LXC, TrueSearch, WebShare & Native S3 DTOs', () {
    test('S3BucketDto.isValidBucketName enforces TrueNAS 27.0 DNS rules', () {
      expect(S3BucketDto.isValidBucketName('backup-archive'), isTrue);
      expect(S3BucketDto.isValidBucketName('media.2026.pool'), isTrue);
      expect(S3BucketDto.isValidBucketName('ab'), isFalse);
      expect(S3BucketDto.isValidBucketName('UpperCase'), isFalse);
      expect(S3BucketDto.isValidBucketName('bad..dots'), isFalse);
      expect(S3BucketDto.isValidBucketName('192.168.1.10'), isFalse);
      expect(S3BucketDto.isValidBucketName('-leading-dash'), isFalse);
    });

    test('parses LxcContainerDto with FILESYSTEM/GPU/NIC devices cleanly', () {
      final c = LxcContainerDto.fromJson(const {
        'id': 7,
        'uuid': 'abc-123',
        'name': 'dev-box',
        'description': 'LXC box',
        'cpuset': '0-3',
        'memory': 2048,
        'autostart': true,
        'dataset': 'tank/ix-containers/dev-box',
        'devices': [
          {
            'id': 1,
            'attributes': {
              'dtype': 'FILESYSTEM',
              'source': '/mnt/tank/data',
              'target': '/data',
            },
          },
          {
            'id': 2,
            'attributes': {
              'dtype': 'GPU',
              'gpu_type': 'INTEL',
              'pci_address': '0000:00:02.0',
            },
          },
        ],
        'status': {'state': 'RUNNING', 'pid': 4242},
      });
      expect(c.isRunning, isTrue);
      expect(c.devices.length, 2);
      expect(c.devices.first.summaryLabel(isZh: true), '/mnt/tank/data → /data');
      expect(c.devices.last.summaryLabel(isZh: false), contains('INTEL'));
    });

    test('parses TrueSearchStatusDto, WebShareConfigDto & S3AccessKeyDto', () {
      final ts = TrueSearchStatusDto.fromJson(const {
        'running': true,
        'index_bytes': 1024,
        'free_bytes': 8192,
        'space_low': false,
        'datasets': [
          {
            'dataset': 'tank/photos',
            'path': '/mnt/tank/photos',
            'state': 'READY',
            'served': true,
            'entries': 420,
            'watching': true,
          },
        ],
      });
      expect(ts.totalEntries, 420);
      expect(ts.statusForPath('/mnt/tank/photos/2026')?.isReady, isTrue);

      final ws = WebShareConfigDto.fromJson(const {
        'id': 1,
        'bindip': ['0.0.0.0'],
        'search': true,
        'passkey': 'REQUIRED',
        'groups': ['truenas_webshare'],
        'mcp_enabled': true,
        'mcp_allowed_groups': ['truenas_webshare'],
        'mcp_allow_write': false,
      });
      expect(ws.passkeyPolicy, 'REQUIRED');
      expect(ws.mcpEnabled, isTrue);
      expect(ws.mcpAllowWrite, isFalse);

      final lostKey = S3AccessKeyDto.fromJson(const {
        'id': 2,
        'name': 'Lost Key',
        'username': 'alice',
        'access_key': 'PDMOCKKEY00000002',
        'enabled': true,
        'status': 'SECRET_LOST',
      });
      expect(lostKey.isUsable, isFalse);
      expect(lostKey.status, 'SECRET_LOST');
    });
  });

  group('5. v1.5.1 Scrutiny NVMe Zero-Value Guard, Dynamic Anomalous Attrs, Prefetch & RO Persistence', () {
    test('NVMe parser reads value (never transformed_value: 0) and respects manufacturer thresh', () {
      final summary = ScrutinyDeviceSummaryDto.fromSummaryEntry(
        'nvme-uuid-1',
        const {
          'device': {
            'scrutiny_uuid': 'nvme-uuid-1',
            'wwn': 'eui.0000000000000001',
            'device_name': 'nvme0',
            'serial_number': 'MOCK-NVME-001',
            'model_name': 'Mock NVMe 1TB',
            'firmware': '1.0',
            'device_protocol': 'NVMe',
            'device_status': 0,
          },
          'smart': {
            'power_on_hours': 4200,
            'temp': 39,
          },
        },
      );

      // Mirrors real Scrutiny Go JSON where NVMe transformed_value is 0 & raw_value is null.
      final healthyDetails = ScrutinySmartDetailsDto.fromDetailsResponse(
        fallbackSummary: summary,
        json: const {
          'success': true,
          'data': {
            'smart_results': [
              {
                'date': '2026-12-15T00:00:00Z',
                'temp': 39,
                'power_on_hours': 4200,
                'attrs': {
                  'available_spare': {
                    'attribute_id': 'available_spare',
                    'value': 100,
                    'raw_value': null,
                    'transformed_value': 0,
                    'thresh': 5,
                    'status': 0,
                  },
                  'percentage_used': {
                    'attribute_id': 'percentage_used',
                    'value': 15,
                    'raw_value': null,
                    'transformed_value': 0,
                    'status': 0,
                  },
                  'media_errors': {
                    'attribute_id': 'media_errors',
                    'value': 0,
                    'raw_value': null,
                    'transformed_value': 0,
                    'status': 0,
                  },
                  'critical_warning': {
                    'attribute_id': 'critical_warning',
                    'value': 0,
                    'raw_value': null,
                    'transformed_value': 0,
                    'status': 0,
                  },
                },
              },
            ],
          },
        },
      );

      expect(healthyDetails.nvmeAvailableSpare, 100);
      expect(healthyDetails.nvmeAvailableSpareThreshold, 5);
      expect(healthyDetails.effectiveAvailableSpareThreshold, 5);
      expect(healthyDetails.nvmePercentageUsed, 15);
      expect(healthyDetails.nvmeRemainingLifePercent, 85);
      expect(healthyDetails.hasCriticalNvmeAlert, isFalse);
      expect(healthyDetails.hasAttentionSignal, isFalse);
      expect(healthyDetails.hasCriticalSignal, isFalse);

      // Verify low spare below manufacturer threshold DOES alert critical.
      final degradedDetails = ScrutinySmartDetailsDto.fromDetailsResponse(
        fallbackSummary: summary,
        json: const {
          'success': true,
          'data': {
            'smart_results': [
              {
                'date': '2026-12-15T00:00:00Z',
                'temp': 41,
                'attrs': {
                  'available_spare': {
                    'attribute_id': 'available_spare',
                    'value': 4,
                    'raw_value': null,
                    'transformed_value': 0,
                    'thresh': 5,
                    'status': 1,
                  },
                },
              },
            ],
          },
        },
      );
      expect(degradedDetails.nvmeAvailableSpare, 4);
      expect(degradedDetails.effectiveAvailableSpareThreshold, 5);
      expect(degradedDetails.hasCriticalNvmeAlert, isTrue);
      expect(degradedDetails.hasCriticalSignal, isTrue);
    });

    test('ATA temp=0 falls back to attrs[194] and SMART 199 status=4 surfaces anomalousAttributes & attention tier', () {
      final summary = ScrutinyDeviceSummaryDto.fromSummaryEntry(
        'ata-uuid-crc',
        const {
          'device': {
            'scrutiny_uuid': 'ata-uuid-crc',
            'wwn': '0x5000c50000000199',
            'device_name': '/dev/sdh',
            'serial_number': 'MOCK-ATA-199',
            'model_name': 'Mock HDD 8TB',
            'firmware': 'SC60',
            'device_protocol': 'ATA',
            'device_status': 2,
          },
          'smart': {
            'power_on_hours': 18500,
            'temp': 0,
          },
        },
      );
      expect(summary.temperatureCelsius, isNull);
      expect(summary.isScrutinyFailed, isTrue);

      final details = ScrutinySmartDetailsDto.fromDetailsResponse(
        fallbackSummary: summary,
        json: const {
          'success': true,
          'data': {
            'smart_results': [
              {
                'date': '2026-12-15T00:00:00Z',
                'temp': 0,
                'power_on_hours': 18500,
                'attrs': {
                  '5': {'attribute_id': 5, 'raw_value': 0, 'value': 100, 'status': 0},
                  '194': {'attribute_id': 194, 'raw_value': 31, 'transformed_value': 31, 'status': 0},
                  '199': {
                    'attribute_id': 199,
                    'raw_value': 35,
                    'value': 200,
                    'status': 4,
                    'status_reason':
                        'Observed Failure Rate for Non-Critical Attribute is greater than 20%',
                  },
                },
              },
            ],
          },
        },
      );

      expect(details.temperatureCelsius, 31);
      expect(details.hasCriticalAtaDefects, isFalse);
      expect(details.anomalousAttributes.length, 1);
      expect(details.anomalousAttributes.first.id, '199');
      expect(details.anomalousAttributes.first.displayValue, '35');
      expect(details.anomalousAttributes.first.statusReason, contains('20%'));
      expect(details.hasAttentionSignal, isTrue);

      const evaluator = DiskNativeHealthEvaluator();
      final eval = evaluator.evaluate(
        deviceName: 'sdh',
        disk: const DiskDto(
          name: 'sdh',
          serial: 'MOCK-ATA-199',
          model: 'Mock HDD 8TB',
          sizeBytes: 8000000000000,
        ),
        scrutinySummary: summary,
        scrutinyDetails: details,
      );
      expect(eval.tier, DiskNativeHealthTier.attention);
      expect(eval.hasSmartAlert, isTrue);
    });

    test('ScrutinyViewModel eagerly prefetches per-drive details in background so hidden SMART 05 updates bay tier immediately', () async {
      final vault = InMemorySecureVaultService();
      final repo = NasRepository(
        rpcClient: TrueNasRpcClient(),
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );

      final summaries = List.generate(6, (i) {
        return ScrutinyDeviceSummaryDto(
          detailKey: 'drv-$i',
          wwn: '0x000$i',
          deviceName: 'sd${String.fromCharCode(97 + i)}',
          serialNumber: 'MOCK-SN-00$i',
          modelName: 'Mock Disk',
          firmware: '1.0',
          protocol: 'ATA',
          deviceStatusBitmask: 0, // Summary reports 0 (passed) even for drive #3!
          powerOnHours: 10000 + i * 100,
          temperatureCelsius: 35 + i,
        );
      });
      final detailsMap = {
        for (final s in summaries)
          s.detailKey: ScrutinySmartDetailsDto(
            summary: s,
            reallocatedSectors: s.detailKey == 'drv-3' ? 9 : 0,
          ),
      };

      final fakeClient = _FakePrefetchScrutinyClient(
        summaries: summaries,
        detailsByKey: detailsMap,
      );
      final vm = ScrutinyViewModel(
        nasRepository: repo,
        clientOverride: fakeClient,
      );
      addTearDown(vm.dispose);

      final ok = await vm.refreshSummary();
      expect(ok, isTrue);
      // Allow bounded background prefetch microtasks to finish without calling loadDetails().
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(fakeClient.fetchedDetailKeys.toSet(), hasLength(6));
      final hiddenDefectSummary = summaries[3];
      final cached = vm.cachedDetailsFor(hiddenDefectSummary);
      expect(cached, isNotNull);
      expect(cached!.reallocatedSectors, 9);

      const evaluator = DiskNativeHealthEvaluator();
      final health = evaluator.evaluate(
        deviceName: 'sdd',
        disk: const DiskDto(
          name: 'sdd',
          serial: 'MOCK-SN-003',
          model: 'Mock Disk',
          sizeBytes: 8000000000000,
          temperatureCelsius: 38,
        ),
        scrutinySummary: hiddenDefectSummary,
        scrutinyDetails: cached,
      );
      expect(health.tier, DiskNativeHealthTier.critical);
    });

    test('READONLY_ADMIN reconnect preserves persisted scrutinyBaseUrl & remoteHost even when stale profile is passed', () async {
      HttpOverrides.global = _TestLoopbackHttpOverrides();
      final strict = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        simulateReadOnlyUser: true,
      );
      await strict.server.start();
      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient();
      final nasRepo = NasRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final connVm = ConnectionViewModel(
        repository: nasRepo,
        vaultService: vault,
        discoveryService: _TestIdleDiscoveryService(),
      );
      final scrutinyVm = ScrutinyViewModel(
        nasRepository: nasRepo,
        clientOverride: _FakePrefetchScrutinyClient(
          summaries: const [],
          detailsByKey: const {},
        ),
        onProfilePersisted: connVm.syncPersistedProfileMeta,
      );
      nasRepo.onProfileMetadataUpdated = connVm.syncPersistedProfileMeta;

      addTearDown(() async {
        scrutinyVm.dispose();
        connVm.dispose();
        await nasRepo.disconnect();
        await strict.server.stop();
      });

      final initialProfile = NasServerProfile(
        id: 'ro-server-1',
        name: 'RO Production Mock',
        lanHost: '127.0.0.1',
        lanPort: strict.server.port,
        useTls: false,
        username: 'truenas_admin',
      );

      await connVm.connectServer(
        profile: initialProfile,
        username: 'truenas_admin',
        password: 'demo-password',
        readOnlyMode: true,
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );
      expect(nasRepo.isReadOnlySession, isTrue);

      // Save Scrutiny endpoint & remote endpoint while in READONLY_ADMIN session.
      await scrutinyVm.saveCustomEndpoint(
        'https://scrutiny.example.test/scrutiny',
        installedApps: const [],
      );
      await nasRepo.updateActiveRemoteEndpoint(
        remoteHost: 'remote.example.test',
        remotePort: 443,
      );

      expect(
        nasRepo.activeProfile?.scrutinyBaseUrl,
        'https://scrutiny.example.test/scrutiny',
      );
      expect(nasRepo.activeProfile?.remoteHost, 'remote.example.test');

      // Simulate reconnect passing the OLD stale in-memory profile (missing scrutiny & remote).
      await nasRepo.disconnect();
      await nasRepo.connect(
        profile: initialProfile,
        username: 'truenas_admin',
        password: 'demo-password',
        readOnlyMode: true,
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );

      expect(
        nasRepo.activeProfile?.scrutinyBaseUrl,
        'https://scrutiny.example.test/scrutiny',
      );
      expect(nasRepo.activeProfile?.remoteHost, 'remote.example.test');
      expect(nasRepo.activeProfile?.remotePort, 443);

      final savedProfiles = await vault.loadProfiles();
      final saved = savedProfiles.firstWhere((p) => p.id == 'ro-server-1');
      expect(saved.scrutinyBaseUrl, 'https://scrutiny.example.test/scrutiny');
      expect(saved.remoteHost, 'remote.example.test');
      expect(saved.remotePort, 443);
    });
  });
}
