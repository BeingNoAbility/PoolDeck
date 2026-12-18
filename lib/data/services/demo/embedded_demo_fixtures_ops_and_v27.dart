
import 'package:pooldeck/data/services/demo/embedded_demo_fixtures_shares_and_heavy.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

extension DemoFixturesOpsAndV27Extension on EmbeddedDemoTrueNasServer {
  void seedProtectionVirtAndV27Fixtures() {
    _seedDataProtectionFixtures();
    _seedSharingAndGroupFixtures();
    _seedVirtAndInstanceFixtures();
    _seedNetworkAndBootFixtures();
    _seedCertsAndAcmeFixtures();
    _seedLxcFixtures();
    _seedWebShareAndS3Fixtures();
    if (scalePreset == DemoScalePreset.heavyPowerUser) {
      seedHeavyPowerUserTopology();
    }
  }

  void _seedDataProtectionFixtures() {
    // Data Protection, Sharing & Accounts fixtures
    state.cloudCredentials
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'Backblaze B2 Offsite',
          'provider': {
            'type': 'B2',
            'account': 'demo-b2-account-id',
            'key': 'demo-b2-secret-key',
          },
        },
        {
          'id': 2,
          'name': 'S3 Compatible Vault',
          'provider': {
            'type': 'S3',
            'access_key_id': 'AKIA-DEMO-KEY',
            'secret_access_key': 'demo-s3-secret',
            'endpoint': 'https://s3.example.invalid',
          },
        },
      ]);
    state.cloudSyncTasks.clear();
    state.cloudBackupTasks
      ..clear()
      ..addAll([
        {
          'id': 1,
          'description': 'Encrypted Photos Restic Offsite',
          'path': '/mnt/tank/photos',
          'credentials': state.cloudCredentials.first,
          'attributes': {'bucket': 'family-restic-vault', 'folder': 'photos'},
          'keep_last': 14,
          'schedule': {'minute': '30', 'hour': '02', 'dom': '*', 'month': '*', 'dow': '*'},
          'enabled': true,
          'state': {'state': 'FINISHED'},
        },
      ]);
    state.keychainCredentials
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'Offsite Backup NAS Keypair',
          'type': 'SSH_KEY_PAIR',
          'attributes': {
            'public_key': 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDemoPoolDeckReplicationKey',
            'private_key': '-----BEGIN OPENSSH PRIVATE KEY-----\nDEMO-REDACTED\n-----END OPENSSH PRIVATE KEY-----',
          },
        },
      ]);
    state.replicationTasks
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'pro-vault -> tank local backup',
          'direction': 'PUSH',
          'transport': 'LOCAL',
          'source_datasets': ['pro-vault/corp-ad'],
          'target_dataset': 'tank/backups/pro-vault',
          'recursive': true,
          'auto': true,
          'retention_policy': 'SOURCE',
          'schedule': {'minute': '00', 'hour': '04', 'dom': '*', 'month': '*', 'dow': '*'},
          'enabled': true,
          'state': {'state': 'FINISHED'},
        },
      ]);
    state.rsyncTasks
      ..clear()
      ..addAll([
        {
          'id': 1,
          'path': '/mnt/tank/photos',
          'user': 'root',
          'mode': 'SSH',
          'direction': 'PUSH',
          'remotehost': '192.168.1.99',
          'remotepath': '/backup/photos',
          'recursive': true,
          'compress': true,
          'delete': false,
          'desc': 'Nightly Photos Rsync Mirror',
          'schedule': {'minute': '15', 'hour': '03', 'dom': '*', 'month': '*', 'dow': '*'},
          'enabled': false,
          'job': {'state': 'PENDING'},
        },
      ]);
  }

  void _seedSharingAndGroupFixtures() {
    state.smbShareAcls
      ..clear()
      ..addAll({
        'FamilyPhotos': [
          {
            'ae_who_sid': 'S-1-1-0',
            'ae_who_str': 'Everyone',
            'ae_perm': 'FULL',
            'ae_type': 'ALLOWED',
          },
        ],
        'CorpAD': [
          {
            'ae_who_sid': 'S-1-1-0',
            'ae_who_str': 'Everyone',
            'ae_perm': 'READ',
            'ae_type': 'ALLOWED',
          },
        ],
      });
    state.nfsShares
      ..clear()
      ..addAll([
        {
          'id': 1,
          'path': '/mnt/tank/photos',
          'comment': 'LAN Media Players (Read-Only)',
          'networks': ['192.168.1.0/24'],
          'hosts': <String>[],
          'ro': true,
          'maproot_user': '',
          'maproot_group': '',
          'mapall_user': '',
          'mapall_group': '',
          'enabled': true,
        },
      ]);
    state.groups
      ..clear()
      ..addAll([
        {
          'id': 1,
          'gid': 544,
          'group': 'builtin_administrators',
          'builtin': true,
          'smb': true,
          'users': [1],
          'roles': ['FULL_ADMIN'],
        },
        {
          'id': 2,
          'gid': 568,
          'group': 'apps',
          'builtin': true,
          'smb': false,
          'users': <int>[],
          'roles': <String>[],
        },
        {
          'id': 10,
          'gid': 3000,
          'group': 'family',
          'builtin': false,
          'smb': true,
          'users': [2, 3],
          'roles': <String>[],
        },
        {
          'id': 11,
          'gid': 3001,
          'group': 'media',
          'builtin': false,
          'smb': true,
          'users': [2],
          'roles': <String>[],
        },
      ]);
    state.importablePools
      ..clear()
      ..addAll([
        {
          'guid': '11442288990011223344',
          'name': 'legacy-archive',
          'status': 'ONLINE',
          'hostname': 'truenas-old',
          'vdev_summary': 'MIRROR (2x 4TB HDD)',
        },
      ]);
    state.poolUpgradedState
      ..clear()
      ..addAll({
        1: false, // tank has pending ZFS feature flag upgrades for demo
        2: true,
      });

  }

  void _seedVirtAndInstanceFixtures() {
    // Virtualization, Networking & Automation fixtures
    state.vms
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'HomeAssistantOS',
          'description': 'Smart home automation controller',
          'status': {'state': 'RUNNING', 'pid': 4210},
          'vcpus': 2,
          'cores': 2,
          'threads': 1,
          'memory': 4096,
          'bootloader': 'UEFI',
          'cpu_mode': 'HOST-PASSTHROUGH',
          'autostart': true,
        },
        {
          'id': 2,
          'name': 'Ubuntu-Lab',
          'description': 'Ubuntu 24.04 LTS sandbox',
          'status': {'state': 'STOPPED', 'pid': null},
          'vcpus': 2,
          'cores': 1,
          'threads': 1,
          'memory': 2048,
          'bootloader': 'UEFI',
          'cpu_mode': 'HOST-PASSTHROUGH',
          'autostart': false,
        },
      ]);
    state.vmDevices
      ..clear()
      ..addAll([
        {
          'id': 10,
          'vm': 1,
          'dtype': 'DISK',
          'order': 1000,
          'attributes': {'path': '/dev/zvol/tank/vm-haos-disk', 'type': 'VIRTIO'},
        },
        {
          'id': 11,
          'vm': 1,
          'dtype': 'NIC',
          'order': 1001,
          'attributes': {
            'type': 'VIRTIO',
            'mac': '00:a0:98:41:22:01',
            'nic_attach': 'enp1s0',
          },
        },
        {
          'id': 12,
          'vm': 1,
          'dtype': 'DISPLAY',
          'order': 1002,
          'attributes': {
            'type': 'VNC',
            'port': 5901,
            'web': true,
            'bind': '0.0.0.0',
            'resolution': '1280x720',
          },
        },
      ]);
    state.experimentalInstances
      ..clear()
      ..addAll([
        {
          'id': 'debian-sandbox',
          'name': 'debian-sandbox',
          'type': 'CONTAINER',
          'status': 'STOPPED',
          'autostart': false,
          'cpu': '2',
          'memory': 1073741824,
        },
      ]);
  }

  void _seedNetworkAndBootFixtures() {
    _seedNetworkFixtures();
    _seedAutomationAndBootFixtures();
  }

  void _seedNetworkFixtures() {
    state.committedInterfaces = [
      {
        'id': 'enp1s0',
        'name': 'enp1s0',
        'type': 'PHYSICAL',
        'description': 'Primary 2.5GbE LAN',
        'ipv4_dhcp': false,
        'ipv6_auto': false,
        'mtu': 1500,
        'aliases': [
          {'type': 'INET', 'address': '192.168.1.50', 'netmask': 24},
        ],
        'state': {
          'link_state': 'LINK_STATE_UP',
          'active_media_subtype': '2500Base-T',
          'aliases': [
            {'type': 'INET', 'address': '192.168.1.50', 'netmask': 24},
          ],
        },
      },
      {
        'id': 'enp2s0',
        'name': 'enp2s0',
        'type': 'PHYSICAL',
        'description': 'Secondary NIC (Unplugged)',
        'ipv4_dhcp': true,
        'ipv6_auto': false,
        'mtu': 1500,
        'aliases': <Map<String, dynamic>>[],
        'state': {
          'link_state': 'LINK_STATE_DOWN',
          'active_media_subtype': '',
          'aliases': <Map<String, dynamic>>[],
        },
      },
    ];
    state.stagedInterfaces = DemoServerState.cloneListOfMaps(state.committedInterfaces);
    state.hasPendingNetworkChanges = false;
    state.networkCheckinDeadline = null;
    state.networkGlobalConfig = {
      'hostname': hostname,
      'domain': 'local',
      'ipv4gateway': '192.168.1.1',
      'ipv6gateway': '',
      'nameserver1': '223.5.5.5',
      'nameserver2': '1.1.1.1',
      'nameserver3': '',
      'httpproxy': '',
    };
    state.staticRoutes
      ..clear()
      ..addAll([
        {
          'id': 1,
          'destination': '10.88.0.0/16',
          'gateway': '192.168.1.2',
          'description': 'Lab Subnet Gateway',
        },
      ]);
  }

  void _seedAutomationAndBootFixtures() {
    state.cronJobs
      ..clear()
      ..addAll([
        {
          'id': 1,
          'description': 'Nightly ZFS health report',
          'command': '/usr/local/bin/check_zfs.sh',
          'user': 'root',
          'stdout': true,
          'stderr': false,
          'enabled': true,
          'schedule': {'minute': '00', 'hour': '03', 'dom': '*', 'month': '*', 'dow': '*'},
        },
      ]);
    state.initScripts
      ..clear()
      ..addAll([
        {
          'id': 1,
          'type': 'COMMAND',
          'command': 'ethtool -s enp1s0 wol g',
          'script': '',
          'when': 'POSTINIT',
          'timeout': 10,
          'enabled': true,
          'comment': 'Enable Wake-on-LAN',
        },
      ]);
    state.bootEnvs
      ..clear()
      ..addAll([
        {
          'id': '25.10.7',
          'realname': '25.10.7',
          'active': true,
          'activated': true,
          'keep': true,
          'rawspace': 3435973836,
          'created': {r'$date': DateTime.now().subtract(const Duration(days: 5)).millisecondsSinceEpoch},
          'can_activate': true,
        },
        {
          'id': '25.10.6',
          'realname': '25.10.6',
          'active': false,
          'activated': false,
          'keep': false,
          'rawspace': 2952790016,
          'created': {r'$date': DateTime.now().subtract(const Duration(days: 42)).millisecondsSinceEpoch},
          'can_activate': true,
        },
        {
          'id': '25.10.6',
          'realname': '25.10.6',
          'active': false,
          'activated': false,
          'keep': false,
          'rawspace': 2684354560,
          'created': {r'$date': DateTime.now().subtract(const Duration(days: 120)).millisecondsSinceEpoch},
          'can_activate': true,
        },
      ]);

  }

  void _seedCertsAndAcmeFixtures() {
    // TLS Certificates & ACME DNS Authenticators fixtures
    final now = DateTime.now();
    state.certificates
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'truenas_default',
          'type': 1,
          'cert_type_existing': true,
          'issuer': 'self-signed',
          'common': '$hostname.local',
          'SAN': ['$hostname.local', '192.168.1.50'],
          'from': now.subtract(const Duration(days: 185)).toUtc().toIso8601String(),
          'until': now.add(const Duration(days: 180)).toUtc().toIso8601String(),
          'acme': null,
          'key_length': 2048,
          'key_type': 'RSA',
        },
        {
          'id': 2,
          'name': 'homelab-expiring-cert',
          'type': 1,
          'cert_type_existing': true,
          'issuer': 'self-signed',
          'common': 'nas.home.arpa',
          'SAN': ['nas.home.arpa'],
          'from': now.subtract(const Duration(days: 350)).toUtc().toIso8601String(),
          'until': now.add(const Duration(days: 15)).toUtc().toIso8601String(),
          'acme': null,
          'key_length': 2048,
          'key_type': 'RSA',
        },
      ]);
    state.acmeAuthenticators
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'Cloudflare-HomeDNS',
          'authenticator': 'cloudflare',
          'attributes': {'cloudflare_email': 'admin@home.arpa', 'api_key': '••••••'},
        },
      ]);

  }

  void _seedLxcFixtures() {
    // TrueNAS 27.0+ fixtures (LXC Containers, WebShare, Native S3)
    state.lxcConfig = {
      'id': 1,
      'preferred_pool': 'tank',
      'bridge': 'br0',
      'v4_network': '10.66.0.1/24',
      'v6_network': 'fd42:66::1/64',
    };
    state.lxcContainers
      ..clear()
      ..addAll([
        {
          'id': 1,
          'uuid': '6a1c8e20-1111-4000-8000-000000000001',
          'name': 'ubuntu-dev',
          'description': 'Ubuntu 24.04 LXC Development Box',
          'cpuset': '0-3',
          'memory': 2048,
          'autostart': true,
          'time': 'LOCAL',
          'shutdown_timeout': 90,
          'dataset': 'tank/ix-containers/ubuntu-dev',
          'init': '/sbin/init',
          'default_network': 'br0',
          'devices': [
            {
              'id': 11,
              'attributes': {
                'dtype': 'FILESYSTEM',
                'source': '/mnt/tank/photos',
                'target': '/srv/photos',
              },
            },
            {
              'id': 12,
              'attributes': {
                'dtype': 'NIC',
                'type': 'VIRTIO',
                'nic_attach': 'br0',
              },
            },
          ],
          'status': {
            'state': 'RUNNING',
            'pid': 14210,
            'domain_state': 'RUNNING',
          },
        },
        {
          'id': 2,
          'uuid': '6a1c8e20-1111-4000-8000-000000000002',
          'name': 'debian-build',
          'description': 'Debian CI Runner',
          'cpuset': null,
          'memory': 4096,
          'autostart': false,
          'time': 'UTC',
          'shutdown_timeout': 60,
          'dataset': 'tank/ix-containers/debian-build',
          'init': '/sbin/init',
          'default_network': 'br0',
          'devices': [
            {
              'id': 21,
              'attributes': {
                'dtype': 'GPU',
                'gpu_type': 'INTEL',
                'pci_address': '0000:00:02.0',
              },
            },
          ],
          'status': {
            'state': 'STOPPED',
            'pid': null,
            'domain_state': null,
          },
        },
      ]);
  }

  void _seedWebShareAndS3Fixtures() {
    state.webShareConfig = {
      'id': 1,
      'bindip': ['0.0.0.0'],
      'search': true,
      'passkey': 'ENABLED',
      'groups': ['truenas_webshare'],
      'mcp_enabled': false,
      'mcp_allowed_groups': ['truenas_webshare'],
      'mcp_allow_write': false,
    };
    state.webShares
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'FamilyPhotosWeb',
          'path': '/mnt/tank/photos',
          'dataset': 'tank/photos',
          'enabled': true,
          'is_home_base': false,
        },
      ]);
    state.s3Config = {
      'id': 1,
      'listeners': [
        {'address': '0.0.0.0', 'port': 9000, 'tls': false},
      ],
      'servers': 2,
      'certificate': null,
      'region': 'us-east-1',
      'log_level': 'NOTICE',
      'default_audit': const <String>[],
      'managed_root_dataset': 'tank/s3',
    };
    state.s3Buckets
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'backup-archive',
          'dataset': 'tank/s3/backup-archive',
          'layout': 'BUCKET',
          'enabled': true,
          'owner': 'truenas_admin',
          'owner_uid': 950,
          'grants': const <Map<String, dynamic>>[],
          'permissions_model': 'S3',
        },
        {
          'id': 2,
          'name': 'photos-ro-overlay',
          'dataset': 'tank/photos',
          'layout': 'DATASET',
          'enabled': true,
          'owner': 'truenas_admin',
          'owner_uid': 950,
          'grants': const <Map<String, dynamic>>[],
          'permissions_model': 'MULTIPROTOCOL',
        },
      ]);
    state.s3AccessKeys
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'Restic Offsite Key',
          'username': 'truenas_admin',
          'user_identifier': 950,
          'local': true,
          'access_key': 'PDMOCKKEY00000001',
          'enabled': true,
          'expires_at': null,
          'created_at': DateTime.now()
              .subtract(const Duration(days: 12))
              .toUtc()
              .toIso8601String(),
          'last_used_at': DateTime.now()
              .subtract(const Duration(hours: 2))
              .toUtc()
              .toIso8601String(),
          'manage_buckets': false,
          'status': 'ENABLED',
        },
      ]);
  }
}
