import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';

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
}
