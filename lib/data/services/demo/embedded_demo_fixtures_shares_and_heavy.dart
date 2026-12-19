import 'dart:convert';
import 'dart:typed_data';

import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

const String _kDemoPhotosReadmeMd = '''
# Family Photos Archive

Shared ZFS dataset (`tank/photos`) with automated daily snapshots.

## Checklist

- [x] Daily ZFS snapshots enabled (14-day retention)
- [ ] Review `2026-Kyoto-Trip` RAW exports

| Folder | Purpose | Quota |
| :--- | :---: | ---: |
| `2026-Kyoto-Trip` | Travel photos & 4K clips | 2 TB |
| `Family-Portraits` | Edited portraits | 500 GB |

Reference: [TrueNAS Storage Docs](https://www.truenas.com/docs/)
''';

extension DemoFixturesSharesAndHeavyExtension on EmbeddedDemoTrueNasServer {
  void seedSharesAppsAndOpsFixtures() {
    _seedSharesAndAclFixtures();
    _seedSnapshotsAndAppsFixtures();
    _seedDemoFilesFixtures();
    _seedServicesAndOpsConfigFixtures();
    _seedSystemGeneralAndKeysFixtures();
  }

  void _seedSharesAndAclFixtures() {
    state.smbShares
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'FamilyPhotos',
          'path': '/mnt/tank/photos',
          'comment': '[PoolDeck] Family Photos',
          'enabled': true,
          'purpose': 'DEFAULT_SHARE',
        },
        {
          'id': 2,
          'name': 'CorpAD',
          'path': '/mnt/pro-vault/corp-ad',
          'comment': 'Legacy AD share',
          'enabled': true,
          'purpose': 'DEFAULT_SHARE',
        },
      ]);

    state.acls
      ..clear()
      ..addAll({
        '/mnt/tank/app-configs': {
          'path': '/mnt/tank/app-configs',
          'acltype': 'POSIX1E',
          'trivial': true,
          'acl': [
            {'tag': 'USER_OBJ', 'type': 'ALLOW'},
            {'tag': 'GROUP_OBJ', 'type': 'ALLOW'},
            {'tag': 'OTHER', 'type': 'ALLOW'},
          ],
        },
        '/mnt/tank/photos': {
          'path': '/mnt/tank/photos',
          'acltype': 'NFS4',
          'trivial': false,
          'acl': [
            {
              'tag': 'owner@',
              'type': 'ALLOW',
              'perms': {'BASIC': 'FULL_CONTROL'},
              'flags': {'BASIC': 'INHERIT'},
            },
            {
              'tag': 'GROUP',
              'id': 544,
              'type': 'ALLOW',
              'perms': {'BASIC': 'FULL_CONTROL'},
              'flags': {'BASIC': 'INHERIT'},
            },
            {
              'tag': 'USER',
              'id': 3001,
              'type': 'ALLOW',
              'perms': {'BASIC': 'MODIFY'},
              'flags': {'BASIC': 'INHERIT'},
            },
            {
              'tag': 'USER',
              'id': 3002,
              'type': 'ALLOW',
              'perms': {'BASIC': 'READ'},
              'flags': {'BASIC': 'INHERIT'},
            },
          ],
        },
        '/mnt/pro-vault/corp-ad': {
          'path': '/mnt/pro-vault/corp-ad',
          'acltype': 'NFS4',
          'trivial': false,
          'acl': [
            {
              'tag': 'USER',
              'id': 100500,
              'who': r'CORP\domain-admins',
              'type': 'ALLOW',
            },
            {
              'tag': 'GROUP',
              'id': 100513,
              'who': r'CORP\contractors',
              'type': 'DENY',
            },
          ],
        },
      });

  }

  void _seedSnapshotsAndAppsFixtures() {
    state.snapshots
      ..clear()
      ..addAll([
        {
          'id': 'tank/photos@auto-2026-12-08_03-00',
          'dataset': 'tank/photos',
          'snapshot_name': 'auto-2026-12-08_03-00',
          'properties': {
            'used': {'parsed': 125000000},
            'referenced': {'parsed': 2400000000000},
            'creation': {
              'parsed': {
                r'$date': DateTime.now()
                    .subtract(const Duration(hours: 6))
                    .millisecondsSinceEpoch,
              },
            },
          },
        },
        {
          'id': 'tank/photos@auto-2026-12-07_03-00',
          'dataset': 'tank/photos',
          'snapshot_name': 'auto-2026-12-07_03-00',
          'properties': {
            'used': {'parsed': 340000000},
            'referenced': {'parsed': 2390000000000},
            'creation': {
              'parsed': {
                r'$date': DateTime.now()
                    .subtract(const Duration(days: 1, hours: 6))
                    .millisecondsSinceEpoch,
              },
            },
          },
        },
      ]);

    state.snapshotTasks
      ..clear()
      ..addAll([
        {
          'id': 1,
          'dataset': 'tank/photos',
          'recursive': true,
          'lifetime_value': 14,
          'lifetime_unit': 'DAY',
          'enabled': true,
          'naming_schema': 'auto-%Y-%m-%d_%H-%M',
        },
      ]);

    state.dockerPool = appsPoolConfigured ? 'tank' : null;
    state.apps.clear();
    state.appRollbackVersions.clear();
    state.upToDateImageApps.clear();
    if (appsPoolConfigured) {
      state.apps.add({
        'id': 'jellyfin',
        'name': 'jellyfin',
        'state': 'RUNNING',
        'custom_app': true,
        'human_version': '10.10.7',
        'upgrade_available': false,
        'portals': {'Web UI': 'http://127.0.0.1:8096'},
        'active_workloads': {
          'container_details': [
            {'image': 'jellyfin/jellyfin:10.10.7'},
          ],
          'used_ports': [
            {
              'host_ports': [
                {'host_port': 8096},
              ],
            },
          ],
        },
      });
      if (isV27OrNewer) {
        state.apps.add({
          'id': 'immich',
          'name': 'immich',
          'state': 'RUNNING',
          'custom_app': false,
          'human_version': '1.132.0',
          'upgrade_available': true,
          'portals': {'Web UI': 'http://127.0.0.1:2283'},
          'active_workloads': {
            'container_details': [
              {'image': 'ghcr.io/immich-app/immich-server:v1.132.0'},
            ],
            'used_ports': [
              {
                'host_ports': [
                  {'host_port': 2283},
                ],
              },
            ],
          },
        });
      }
    }

  }

  void _seedDemoFilesFixtures() {
    // Seed crisp in-memory gradient PNG & UTF-8 text files for File Browser preview/download.
    final samplePng = DemoServerState.generateDemoLandscapePng(width: 240, height: 150);
    state.demoFiles
      ..clear()
      ..addAll({
        '/mnt/tank/photos/cover.jpg': samplePng,
        '/mnt/tank/photos/README-Backup.pdf': Uint8List.fromList(
          utf8.encode('%PDF-1.4\nPoolDeck Demo Backup Guide\n'),
        ),
        '/mnt/tank/photos/README.md': Uint8List.fromList(
          utf8.encode(_kDemoPhotosReadmeMd),
        ),
        '/mnt/tank/photos/notes.txt': Uint8List.fromList(
          utf8.encode('PoolDeck Demo Notes\nFamily photos verified & backed up.\n'),
        ),
        '/mnt/tank/photos/2026-Kyoto-Trip/IMG_2041.HEIC': samplePng,
        '/mnt/tank/photos/2026-Kyoto-Trip/Arashiyama_4K.mp4': Uint8List.fromList(
          utf8.encode('DEMO-MP4-HEADER'),
        ),
        '/mnt/tank/app-configs/notes.txt': Uint8List.fromList(
          utf8.encode('App configs checklist:\n- UID 568 apps access verified\n'),
        ),
      });
    state.demoDirs
      ..clear()
      ..addAll({
        '/mnt/tank/photos/2026-Kyoto-Trip',
        '/mnt/tank/photos/Family-Portraits',
        '/mnt/tank/app-configs/Archive',
      });
    state.downloadPayloadsByJobId.clear();

  }

  void _seedServicesAndOpsConfigFixtures() {
    // Stateful Daily Operations fixtures
    state.services
      ..clear()
      ..addAll([
        {'id': 4, 'service': 'cifs', 'enable': true, 'state': 'RUNNING'},
        {'id': 6, 'service': 'ssh', 'enable': false, 'state': 'STOPPED'},
        {'id': 9, 'service': 'nfs', 'enable': false, 'state': 'STOPPED'},
        {'id': 11, 'service': 'ftp', 'enable': false, 'state': 'STOPPED'},
        {'id': 12, 'service': 'smartd', 'enable': true, 'state': 'RUNNING'},
        {'id': 14, 'service': 'ups', 'enable': true, 'state': 'RUNNING'},
        {'id': 15, 'service': 'iscsitarget', 'enable': false, 'state': 'STOPPED'},
        {'id': 16, 'service': 'nvmet', 'enable': false, 'state': 'STOPPED'},
      ]);
    state.scrubTasks
      ..clear()
      ..addAll([
        {
          'id': 1,
          'pool': 1,
          'pool_name': 'tank',
          'description': 'Monthly integrity check',
          'threshold': 35,
          'enabled': true,
          'schedule': {
            'minute': '00',
            'hour': '02',
            'dom': '15',
            'month': '*',
            'dow': '*',
          },
        },
      ]);
    state.mailConfig = {
      'fromemail': '',
      'fromname': 'TrueNAS Demo',
      'outgoingserver': '',
      'port': 587,
      'security': 'TLS',
      'smtp': true,
      'user': '',
      'pass': '',
    };
    state.alertServices
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'Home Email Alert',
          'type': 'Mail',
          'enabled': true,
          'level': 'WARNING',
          'attributes': {'email': ''},
        },
      ]);
    state.alertClasses = {
      'classes': <String, dynamic>{},
    };
    state.upsConfig = {
      'mode': 'MASTER',
      'identifier': 'ups',
      'driver': 'usbhid-ups\$3:APC Back-UPS USB',
      'port': 'auto',
      'description': 'Home UPS',
      'shutdown': 'LOWBATT',
      'shutdowntimer': 30,
      'remotehost': '',
      'remoteport': 3493,
      'monuser': 'upsmon',
      'monpwd': 'demo-ups-secret',
      'powerdown': true,
    };
  }

  void _seedSystemGeneralAndKeysFixtures() {
    state.sshConfig = {
      'passwordauth': false,
      'rootlogin': false,
      'tcpport': 22,
      'tcpfwd': false,
      'sftp_log_level': 'ERROR',
      'bindiface': <String>[],
    };
    state.smbConfig = {
      'netbiosname': 'truenas-demo',
      'workgroup': 'WORKGROUP',
      'description': 'PoolDeck Demo NAS',
      'enable_smb1': false,
      'aapl_extensions': true,
      'multichannel': false,
      'localmaster': true,
    };
    state.nfsConfig = {
      'protocols': ['NFSV3', 'NFSV4'],
      'allow_nonroot': false,
      'v4_krb': false,
      'mountd_port': null,
      'bindip': <String>[],
    };
    state.ftpConfig = {
      'port': 21,
      'clients': 32,
      'ipconnections': 0,
      'timeout': 600,
      'tls': false,
      'onlyanonymous': false,
      'onlylocal': true,
    };
    state.twoFactorConfig = {
      'enabled': requireTwoFactor,
      'window': 1,
      'services': {'ssh': false},
    };
    state.systemGeneralConfig = {
      'timezone': 'Asia/Shanghai',
      'language': 'en',
      'kbdmap': 'us',
      'ui_port': 80,
      'ui_httpsport': 443,
      'ui_httpsredirect': true,
      'ui_certificate': {'id': 1, 'name': 'truenas_default'},
      'crash_reporting': false,
    };
    state.ntpServers
      ..clear()
      ..addAll([
        {
          'id': 1,
          'address': '0.debian.pool.ntp.org',
          'burst': false,
          'iburst': true,
          'prefer': false,
          'minpoll': 6,
          'maxpoll': 10,
        },
        {
          'id': 2,
          'address': 'ntp.aliyun.com',
          'burst': false,
          'iburst': true,
          'prefer': true,
          'minpoll': 6,
          'maxpoll': 10,
        },
      ]);
    state.apiKeyRecords
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'PoolDeck Demo Key',
          'username': validUsername,
          'created_at': {
            r'$date': DateTime.now()
                .subtract(const Duration(days: 7))
                .millisecondsSinceEpoch,
          },
          'revoked': false,
          'local': true,
        },
      ]);

  }

  /// Appends a realistic heavy homelab / enterprise topology on top of the
  /// baseline demo fixtures: 24 disks, 100 datasets, 500 snapshots, 60 shares
  /// (45 SMB + 15 NFS), 40 Docker apps, 10 VMs, and 8 LXC containers.
  void seedHeavyPowerUserTopology() {
    _seedHeavyDisksAndDatasets();
    _seedHeavySharesAndSnapshots();
    _seedHeavyWorkloads();
  }

  void _seedHeavyDisksAndDatasets() {
    // 1. Expand disks to 24 physical bays (adding 16 drives: sdg..sdv)
    for (var i = 0; i < 16; i++) {
      final dev = 'sd${String.fromCharCode(0x67 + i)}'; // sdg..sdv
      final isNvme = i >= 12;
      final name = isNvme ? 'nvme${i - 10}n1' : dev;
      state.disks.add({
        'identifier': '{serial_lunid}SCALE-DRV-${i + 9}',
        'name': name,
        'devname': name,
        'serial': 'SCALE-DRV-${(i + 9).toString().padLeft(3, '0')}',
        'model': isNvme ? 'Samsung PM9A3 3.84TB' : 'Seagate Exos X20 20TB',
        'size': isNvme ? 3840755982336 : 20000588955648,
        'type': isNvme ? 'SSD' : 'HDD',
        'pool': i < 8 ? 'tank' : (i < 12 ? 'pro-vault' : null),
        'hddstandby': 'ALWAYS ON',
        'advpowermgmt': 'DISABLED',
      });
    }

    // 2. Expand filesystem datasets to >=100 (105 total incl. root & ZVOL)
    var dsIdx = 1;
    while (state.datasets.length < 105) {
      final pool = dsIdx % 3 == 0 ? 'pro-vault' : 'tank';
      final id = '$pool/scale-ds-${dsIdx.toString().padLeft(3, '0')}';
      final mount = '/mnt/$id';
      final managed = dsIdx % 2 == 0;
      state.datasets.add({
        'id': id,
        'name': id,
        'pool': pool,
        'type': 'FILESYSTEM',
        'mountpoint': mount,
        'used': {'parsed': 1024 * 1024 * 1024 * (dsIdx % 20 + 1)},
        'available': {'parsed': 4000000000000},
        'comments': {'value': managed ? '[PoolDeck] Scale Space #$dsIdx' : 'Scale Dataset #$dsIdx'},
        if (isV27OrNewer)
          'user_properties': {
            'comments': {'value': managed ? '[PoolDeck] Scale Space #$dsIdx' : 'Scale Dataset #$dsIdx'},
          },
        'acltype': {'value': 'NFSV4'},
        'aclmode': {'value': 'RESTRICTED'},
        'encrypted': false,
        'locked': false,
        'compression': {'value': 'LZ4'},
        'recordsize': {'value': '128K'},
      });
      state.acls[mount] = {
        'path': mount,
        'acltype': 'NFS4',
        'trivial': true,
        'acl': const [],
      };
      dsIdx++;
    }

  }

  void _seedHeavySharesAndSnapshots() {
    // 3. Expand SMB + NFS shares to 60 total (45 SMB + 15 NFS)
    var smbId = 100;
    while (state.smbShares.length < 45) {
      final ds = state.datasets[smbId % state.datasets.length];
      final name = 'ScaleShare_${smbId - 99}';
      state.smbShares.add({
        'id': smbId,
        'name': name,
        'path': ds['mountpoint'],
        'comment': '[PoolDeck] Scale SMB $name',
        'enabled': true,
        'purpose': 'DEFAULT_SHARE',
        'browsable': true,
        'readonly': false,
        'access_based_share_enumeration': true,
      });
      smbId++;
    }
    var nfsId = 100;
    while (state.nfsShares.length < 15) {
      final ds = state.datasets[(nfsId + 10) % state.datasets.length];
      state.nfsShares.add({
        'id': nfsId,
        'path': ds['mountpoint'],
        'comment': 'Scale NFS #$nfsId',
        'enabled': true,
        'ro': nfsId % 3 == 0,
        'networks': const ['10.0.0.0/24'],
        'hosts': const <String>[],
      });
      nfsId++;
    }

    // 4. Expand snapshots to 500 total
    final baseEpochMs = DateTime(2026, 12, 1).millisecondsSinceEpoch;
    var snapIdx = 1;
    while (state.snapshots.length < 500) {
      final ds = state.datasets[snapIdx % 10]['id'] as String;
      final snapName = 'auto-scale-${snapIdx.toString().padLeft(4, '0')}';
      state.snapshots.add({
        'id': '$ds@$snapName',
        'name': '$ds@$snapName',
        'dataset': ds,
        'snapshot_name': snapName,
        'properties': {
          'used': {'parsed': 1024 * 1024 * (snapIdx % 50 + 1)},
          'referenced': {'parsed': 500 * 1024 * 1024},
          'creation': {'parsed': {r'$date': baseEpochMs - snapIdx * 3600000}},
        },
      });
      snapIdx++;
    }
  }

  void _seedHeavyWorkloads() {
    // 5. Expand installed Docker apps to 40 total
    var appIdx = 1;
    while (state.apps.length < 40) {
      final name = 'scale-app-${appIdx.toString().padLeft(2, '0')}';
      final running = appIdx % 4 != 0;
      state.apps.add({
        'id': name,
        'name': name,
        'state': running ? 'RUNNING' : 'STOPPED',
        'version': '1.${appIdx % 9}.0',
        'human_version': '1.${appIdx % 9}.0',
        'upgrade_available': appIdx % 5 == 0,
        'custom_app': appIdx % 3 == 0,
        'active_workloads': {
          'containers': running ? 1 : 0,
          'used_ports': [
            {
              'container_port': 8080,
              'protocol': 'tcp',
              'host_ports': [
                {'host_port': 31000 + appIdx, 'host_ip': '0.0.0.0'},
              ],
            },
          ],
        },
        'metadata': {
          'title': 'Scale Service $appIdx',
          'train': 'community',
          'app_version': '1.${appIdx % 9}.0',
        },
        'portals': {'Web UI': 'http://127.0.0.1:${31000 + appIdx}'},
      });
      appIdx++;
    }

    // 6. Expand VMs to 10 total
    var vmId = 100;
    while (state.vms.length < 10) {
      final running = vmId % 2 == 0;
      state.vms.add({
        'id': vmId,
        'name': 'scale-vm-${vmId - 99}',
        'description': 'Power-user stress VM #$vmId',
        'vcpus': 2,
        'cores': 2,
        'threads': 1,
        'memory': 2048,
        'bootloader': 'UEFI',
        'autostart': running,
        'status': {
          'state': running ? 'RUNNING' : 'STOPPED',
          'pid': running ? 20000 + vmId : null,
          'domain_state': running ? 'RUNNING' : null,
        },
        'devices': const <Map<String, dynamic>>[],
      });
      vmId++;
    }

    // 7. Expand LXC containers to 8 total
    var lxcId = 10;
    while (state.lxcContainers.length < 8) {
      final running = lxcId % 2 == 0;
      state.lxcContainers.add({
        'id': lxcId,
        'uuid': '6a1c8e20-2222-4000-8000-${lxcId.toString().padLeft(12, '0')}',
        'name': 'scale-lxc-$lxcId',
        'description': 'Scale LXC Container #$lxcId',
        'cpuset': '0-1',
        'memory': 1024,
        'autostart': running,
        'time': 'UTC',
        'shutdown_timeout': 60,
        'dataset': 'tank/ix-containers/scale-lxc-$lxcId',
        'init': '/sbin/init',
        'default_network': 'br0',
        'devices': const <Map<String, dynamic>>[],
        'status': {
          'state': running ? 'RUNNING' : 'STOPPED',
          'pid': running ? 30000 + lxcId : null,
          'domain_state': running ? 'RUNNING' : null,
        },
      });
      lxcId++;
    }
  }
}
