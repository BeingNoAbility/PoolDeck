
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

extension DemoFixturesCoreExtension on EmbeddedDemoTrueNasServer {
  void seedCoreStorageFixtures() {
    _seedCoreAlerts();
    _seedCorePools();
    _seedCoreDisks();
    _seedCoreUsers();
    _seedCoreDatasets();
  }

  void _seedCoreAlerts() {
    state.alerts
      ..clear()
      ..addAll([
        {
          'uuid': 'alert-scrub-01',
          'level': 'WARNING',
          'klass': 'ScrubNotice',
          'formatted':
              'Monthly data health check (ZFS scrub) on pool "tank" has not run in 35 days.',
          'dismissed': false,
          'datetime': {
            r'$date': DateTime.now()
                .subtract(const Duration(hours: 3))
                .millisecondsSinceEpoch,
          },
        },
        {
          'uuid': 'alert-smart-02',
          'level': 'NOTICE',
          'klass': 'SMART',
          'formatted':
              'Drive sde (WD Red Plus 8TB) reached 46°C during last evening backup.',
          'dismissed': false,
          'datetime': {
            r'$date': DateTime.now()
                .subtract(const Duration(hours: 8))
                .millisecondsSinceEpoch,
          },
        },
      ]);
  }

  void _seedCorePools() {
    state.pools
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'tank',
          'status': simulateDegradedTank ? 'DEGRADED' : 'ONLINE',
          'healthy': !simulateDegradedTank,
          'size': 24000000000000,
          'allocated': 8640000000000,
          'free': 15360000000000,
          'topology': {
            'data': [
              {
                'guid': 'vdev-tank-raidz1-1',
                'type': 'RAIDZ1',
                'status': simulateDegradedTank ? 'DEGRADED' : 'ONLINE',
                'children': [
                  {
                    'guid': 'guid-sdb-1001',
                    'name': 'sdb1',
                    'status': 'ONLINE',
                    'disk': 'sdb',
                  },
                  {
                    'guid': 'guid-sdc-1002',
                    'name': 'sdc1',
                    'status': 'ONLINE',
                    'disk': 'sdc',
                  },
                  {
                    'guid': 'guid-sdd-1003',
                    'name': 'sdd1',
                    'status': 'ONLINE',
                    'disk': 'sdd',
                  },
                  if (simulateDegradedTank)
                    {
                      'guid': 'guid-sde-1004',
                      'name': '492ebc1d-dead',
                      'status': 'REMOVED',
                      'disk': null,
                      'unavail_disk': {
                        'name': 'sde',
                        'serial': 'WD-WMC123404',
                        'model': 'WDC WD80EFZZ-68BTXN0',
                        'size': 8001563222016,
                        'type': 'HDD',
                        'bus': 'SATA',
                      },
                    }
                  else
                    {
                      'guid': 'guid-sde-1004',
                      'name': 'sde1',
                      'status': 'ONLINE',
                      'disk': 'sde',
                    },
                ],
              },
            ],
            'special': [],
            'dedup': [],
            'cache': [
              {
                'type': 'DISK',
                'status': 'ONLINE',
                'disk': 'nvme3n1',
                'name': 'nvme3n1',
              },
            ],
            'log': [],
            'spare': [],
          },
          'autotrim': {'value': 'off'},
        },
        {
          'id': 2,
          'name': 'pro-vault',
          'status': 'ONLINE',
          'healthy': true,
          'size': 8000000000000,
          'allocated': 3200000000000,
          'free': 4800000000000,
          'topology': {
            'data': [
              {
                'guid': 'vdev-pro-vault-mirror-1',
                'type': 'MIRROR',
                'status': 'ONLINE',
                'children': [
                  {'guid': 'guid-nvme0n1-2001', 'name': 'nvme0n1p1', 'status': 'ONLINE', 'disk': 'nvme0n1'},
                  {'guid': 'guid-nvme1n1-2002', 'name': 'nvme1n1p1', 'status': 'ONLINE', 'disk': 'nvme1n1'},
                ],
              },
            ],
            'special': [
              {
                'type': 'MIRROR',
                'status': 'ONLINE',
                'children': [
                  {'disk': 'nvme2n1'},
                ],
              },
            ],
            'dedup': [],
            'cache': [],
            'log': [],
          },
          'autotrim': {'value': 'on'},
        },
      ]);
  }

  void _seedCoreDisks() {
    state.disks
      ..clear()
      ..addAll([
        ..._seedTankAndUnusedDisks(),
        ..._seedNvmeDisks(),
      ]);
  }

  List<Map<String, dynamic>> _seedTankAndUnusedDisks() => [
        {
          'name': 'sdb',
          'serial': 'WD-WMC123401',
          'model': 'WDC WD80EFZZ-68BTXN0',
          'size': 8001563222016,
          'pool': 'tank',
          'type': 'HDD',
          'bus': 'SATA',
          'subsystem': 'scsi',
          'rotationrate': 5640,
          'transfermode': 'Auto',
          'hddstandby': 'ALWAYS ON',
          'advpowermgmt': 'DISABLED',
        },
        {
          'name': 'sdc',
          'serial': 'WD-WMC123402',
          'model': 'WDC WD80EFZZ-68BTXN0',
          'size': 8001563222016,
          'pool': 'tank',
          'type': 'HDD',
          'bus': 'SATA',
          'subsystem': 'scsi',
          'rotationrate': 5640,
          'transfermode': 'Auto',
          'hddstandby': 'ALWAYS ON',
          'advpowermgmt': 'DISABLED',
        },
        {
          'name': 'sdd',
          'serial': 'WD-WMC123403',
          'model': 'WDC WD80EFZZ-68BTXN0',
          'size': 8001563222016,
          'pool': 'tank',
          'type': 'HDD',
          'bus': 'SATA',
          'subsystem': 'scsi',
          'rotationrate': 5640,
          'transfermode': 'Auto',
          'hddstandby': 'ALWAYS ON',
          'advpowermgmt': 'DISABLED',
        },
        if (!simulateDegradedTank)
          {
            'name': 'sde',
            'serial': 'WD-WMC123404',
            'model': 'WDC WD80EFZZ-68BTXN0',
            'size': 8001563222016,
            'pool': 'tank',
            'type': 'HDD',
            'bus': 'SATA',
            'subsystem': 'scsi',
            'rotationrate': 5640,
            'transfermode': 'Auto',
            'hddstandby': 'ALWAYS ON',
            'advpowermgmt': 'DISABLED',
          },
        {
          'name': 'sdf',
          'identifier': '{serial}ST8000VN004-99A',
          'serial': 'ST8000VN004-99A',
          'model': 'Seagate IronWolf 8TB',
          'size': 8001563222016,
          'pool': null,
          'type': 'HDD',
          'bus': 'SATA',
          'subsystem': 'scsi',
          'rotationrate': 7200,
          'transfermode': 'Auto',
          'hddstandby': '30',
          'advpowermgmt': 'LEVEL_127',
        },
        {
          'name': 'sdg',
          'identifier': '{serial}ST8000VN004-99B',
          'serial': 'ST8000VN004-99B',
          'model': 'Seagate IronWolf 8TB',
          'size': 8001563222016,
          'pool': null,
          'type': 'HDD',
          'bus': 'SATA',
          'subsystem': 'scsi',
          'rotationrate': 7200,
          'transfermode': 'Auto',
          'hddstandby': '30',
          'advpowermgmt': 'LEVEL_127',
        },
        {
          'name': 'sdh',
          'identifier': '{serial}ST4000VN008-44C',
          'serial': 'ST4000VN008-44C',
          'model': 'Seagate IronWolf 4TB',
          'size': 4000787030016,
          'pool': null,
          'type': 'HDD',
          'bus': 'SATA',
          'subsystem': 'scsi',
          'rotationrate': 5900,
          'transfermode': 'Auto',
          'hddstandby': 'ALWAYS ON',
          'advpowermgmt': 'DISABLED',
        },
      ];

  List<Map<String, dynamic>> _seedNvmeDisks() => [
        {
          'name': 'nvme0n1',
          'serial': 'S64GNX0T1122',
          'model': 'Samsung 990 PRO 4TB',
          'size': 4000787030016,
          'pool': 'pro-vault',
          'type': 'SSD',
          'bus': 'NVMe',
          'subsystem': 'nvme',
          'rotationrate': null,
          'transfermode': 'Auto',
          'hddstandby': 'ALWAYS ON',
          'advpowermgmt': 'DISABLED',
        },
        {
          'name': 'nvme1n1',
          'serial': 'S64GNX0T1123',
          'model': 'Samsung 990 PRO 4TB',
          'size': 4000787030016,
          'pool': 'pro-vault',
          'type': 'SSD',
          'bus': 'NVMe',
          'subsystem': 'nvme',
          'rotationrate': null,
          'transfermode': 'Auto',
          'hddstandby': 'ALWAYS ON',
          'advpowermgmt': 'DISABLED',
        },
        {
          'name': 'nvme2n1',
          'serial': 'S64GNX0T1124',
          'model': 'Intel Optane P1600X 118GB',
          'size': 118000000000,
          'pool': 'pro-vault',
          'type': 'SSD',
          'bus': 'NVMe',
          'subsystem': 'nvme',
          'rotationrate': null,
          'transfermode': 'Auto',
          'hddstandby': 'ALWAYS ON',
          'advpowermgmt': 'DISABLED',
        },
        {
          'name': 'nvme3n1',
          'serial': 'S64GNX0T1125',
          'model': 'WD_BLACK SN850X 1TB',
          'size': 1000204886016,
          'pool': 'tank',
          'type': 'SSD',
          'bus': 'NVMe',
          'subsystem': 'nvme',
          'rotationrate': null,
          'transfermode': 'Auto',
          'hddstandby': 'ALWAYS ON',
          'advpowermgmt': 'DISABLED',
        },
      ];

  void _seedCoreUsers() {
    state.users
      ..clear()
      ..addAll([
        {
          'id': 33,
          'uid': 950,
          'username': validUsername,
          'full_name': 'Local Administrator',
          'smb': false,
          'builtin': false,
          'locked': false,
          'roles': ['FULL_ADMIN'],
          'email': '',
          'sshpubkey': '',
          'twofactor_auth_configured': requireTwoFactor,
        },
        {
          'id': 34,
          'uid': 3001,
          'username': 'alice',
          'full_name': 'Alice (Mom)',
          'smb': true,
          'builtin': false,
          'locked': false,
          'roles': [],
        },
        {
          'id': 35,
          'uid': 3002,
          'username': 'bob',
          'full_name': 'Bob (Dad)',
          'smb': true,
          'builtin': false,
          'locked': false,
          'roles': [],
        },
      ]);
  }

  void _seedCoreDatasets() {
    state.datasets
      ..clear()
      ..addAll([
        ..._seedPrimaryDatasets(),
        ..._seedAuxiliaryDatasets(),
      ]);
  }

  List<Map<String, dynamic>> _seedPrimaryDatasets() => [
        {
          'id': 'tank/photos',
          'name': 'tank/photos',
          'pool': 'tank',
          'mountpoint': '/mnt/tank/photos',
          'comments': {'value': '[PoolDeck] Family Photos'},
          'used': {'parsed': 2400000000000},
          'available': {'parsed': 15360000000000},
          'quota': {'parsed': 0},
          'refquota': {'parsed': 0},
          'compression': {'value': 'LZ4'},
          'recordsize': {'value': '128K'},
          'atime': {'value': 'OFF'},
          'sync': {'value': 'STANDARD'},
          'acltype': {'value': 'NFSV4'},
          'aclmode': {'value': 'RESTRICTED'},
          'encrypted': false,
        },
        {
          'id': 'tank/PrivateVault',
          'name': 'tank/PrivateVault',
          'pool': 'tank',
          'mountpoint': '/mnt/tank/PrivateVault',
          'comments': {'value': 'Encrypted private records (demo passphrase: demo-unlock-123)'},
          'used': {'parsed': 128000000000},
          'available': {'parsed': 15360000000000},
          'quota': {'parsed': 0},
          'refquota': {'parsed': 0},
          'compression': {'value': 'ZSTD'},
          'recordsize': {'value': '128K'},
          'atime': {'value': 'OFF'},
          'sync': {'value': 'STANDARD'},
          'acltype': {'value': 'NFSV4'},
          'aclmode': {'value': 'RESTRICTED'},
          'type': 'FILESYSTEM',
          'encrypted': true,
          'locked': true,
          'key_loaded': false,
          'encryption_root': 'tank/PrivateVault',
          'key_format': {'value': 'PASSPHRASE'},
        },
        {
          'id': 'tank/photos/2026-trips',
          'name': 'tank/photos/2026-trips',
          'pool': 'tank',
          'mountpoint': '/mnt/tank/photos/2026-trips',
          'comments': {'value': 'Family trip albums'},
          'used': {'parsed': 185000000000},
          'available': {'parsed': 15360000000000},
          'acltype': {'value': 'NFSV4'},
          'aclmode': {'value': 'RESTRICTED'},
          'encrypted': false,
        },
      ];

  List<Map<String, dynamic>> _seedAuxiliaryDatasets() => [
        if (appsPoolConfigured) ...[
          {
            'id': 'tank/ix-apps',
            'name': 'tank/ix-apps',
            'pool': 'tank',
            'mountpoint': '/mnt/.ix-apps',
            'comments': {'value': 'TrueNAS Apps System Dataset'},
            'used': {'parsed': 16000000000},
            'available': {'parsed': 15360000000000},
            'acltype': {'value': 'POSIX'},
            'aclmode': {'value': 'DISCARD'},
            'type': 'FILESYSTEM',
            'encrypted': false,
          },
          {
            'id': 'tank/ix-apps/app_configs',
            'name': 'tank/ix-apps/app_configs',
            'pool': 'tank',
            'mountpoint': '/mnt/.ix-apps/app_configs',
            'comments': {'value': ''},
            'used': {'parsed': 1200000000},
            'available': {'parsed': 15360000000000},
            'acltype': {'value': 'POSIX'},
            'aclmode': {'value': 'DISCARD'},
            'type': 'FILESYSTEM',
            'encrypted': false,
          },
        ],
        {
          'id': 'pro-vault/corp-ad',
          'name': 'pro-vault/corp-ad',
          'pool': 'pro-vault',
          'mountpoint': '/mnt/pro-vault/corp-ad',
          'comments': {'value': 'Legacy Active Directory share'},
          'used': {'parsed': 1200000000000},
          'available': {'parsed': 4800000000000},
          'acltype': {'value': 'NFSV4'},
          'aclmode': {'value': 'RESTRICTED'},
          'type': 'FILESYSTEM',
          'encrypted': true,
        },
        {
          'id': 'tank/app-configs',
          'name': 'tank/app-configs',
          'pool': 'tank',
          'mountpoint': '/mnt/tank/app-configs',
          'comments': {'value': 'Docker container config volumes'},
          'used': {'parsed': 42000000000},
          'available': {'parsed': 15360000000000},
          'acltype': {'value': 'POSIX'},
          'aclmode': {'value': 'DISCARD'},
          'type': 'FILESYSTEM',
          'encrypted': false,
        },
        {
          'id': 'tank/vm-haos-disk',
          'name': 'tank/vm-haos-disk',
          'pool': 'tank',
          'mountpoint': '',
          'comments': {'value': 'HomeAssistant VM disk'},
          'used': {'parsed': 34359738368},
          'available': {'parsed': 15360000000000},
          'acltype': {'value': 'OFF'},
          'aclmode': {'value': 'DISCARD'},
          'type': 'VOLUME',
          'encrypted': false,
        },
      ];
}
