import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/services/demo/truenas_schema_validator.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';

/// Internal peer channel abstraction allowing [EmbeddedDemoTrueNasServer] to
/// serve both real TCP WebSockets (for loopback TLS/integration tests) and pure
/// in-memory Dart streams (for zero-port macOS App Sandbox Demo mode).
abstract interface class _DemoPeerChannel {
  void send(String frame);
  Future<void> close();
}

class _WebSocketDemoPeer implements _DemoPeerChannel {
  _WebSocketDemoPeer(this.socket);
  final WebSocket socket;

  @override
  void send(String frame) => socket.add(frame);

  @override
  Future<void> close() => socket.close();
}

/// Handle returned by [EmbeddedDemoTrueNasServer.attachInMemoryClient] for
/// zero-socket bidirectional JSON-RPC 2.0 messaging.
class DemoInMemorySession {
  DemoInMemorySession._({
    required this.serverToClientFrames,
    required void Function(String frame) onClientFrame,
    required Future<void> Function() onClose,
  })  : _clientFrameHandler = onClientFrame,
        _closeHandler = onClose;

  final Stream<String> serverToClientFrames;
  final void Function(String frame) _clientFrameHandler;
  final Future<void> Function() _closeHandler;

  void sendFromClient(String frame) => _clientFrameHandler(frame);

  Future<void> close() => _closeHandler();
}

class _InMemoryDemoPeer implements _DemoPeerChannel {
  _InMemoryDemoPeer(this._controller, this._onClose);

  final StreamController<String> _controller;
  final void Function() _onClose;
  bool _closed = false;

  @override
  void send(String frame) {
    if (!_closed && !_controller.isClosed) {
      // Deliver asynchronously on a microtask so callers see realistic async
      // JSON-RPC frame ordering matching WebSocket behavior.
      scheduleMicrotask(() {
        if (!_closed && !_controller.isClosed) {
          _controller.add(frame);
        }
      });
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _onClose();
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}

/// Optional data-scale preset for [EmbeddedDemoTrueNasServer].
///
/// Production in-app Demo mode always uses [standard]; tests can select
/// [heavyPowerUser] to stress-test 24 disks, 100 datasets, 500 snapshots,
/// 60 SMB/NFS shares, 40 Docker apps, 10 VMs, and 8 LXC containers.
enum DemoScalePreset {
  standard,
  heavyPowerUser,
}

/// Real in-process JSON-RPC 2.0 WebSocket server emulating TrueNAS 25.10
/// (Goldeye) or 27.0+ with full stateful persistence in memory.
///
/// Used both for PoolDeck's zero-risk "Try Built-in Demo NAS" experience and
/// for deterministic automated integration tests (including optional self-signed
/// TLS via [securityContext]).
class EmbeddedDemoTrueNasServer {
  EmbeddedDemoTrueNasServer({
    this.versionString = 'TrueNAS-25.10.7',
    this.hostname = 'home-truenas-demo',
    this.validUsername = 'truenas_admin',
    this.validPassword = 'demo-password',
    this.validApiKeys = const {'1-demo-pooldeck-key'},
    this.securityContext,
    this.simulateDegradedTank = false,
    this.appsPoolConfigured = true,
    this.simulateReadOnlyUser = false,
    this.requireTwoFactor = false,
    this.validOtpCode = '123456',
    this.simulatedMethodSchemaOverrides = const {},
    this.simulatedRemovedMethods = const {},
    this.strictSchemaValidator,
    this.scalePreset = DemoScalePreset.standard,
  }) {
    _apiKeys.addAll(validApiKeys);
    _resetFixtures();
  }

  final String versionString;
  final String hostname;
  final String validUsername;
  final String validPassword;
  final Set<String> validApiKeys;
  final SecurityContext? securityContext;
  final bool simulateDegradedTank;
  final bool appsPoolConfigured;
  final bool simulateReadOnlyUser;
  final bool requireTwoFactor;
  final String validOtpCode;
  final Map<String, dynamic> simulatedMethodSchemaOverrides;
  final Set<String> simulatedRemovedMethods;

  /// Optional official TrueNAS JSON Schema validator injected by tests to
  /// eliminate "mock mirrors bug" false greens. Left `null` in production
  /// in-app Demo mode so schema JSON fixtures add zero bytes to app bundles.
  final StrictTrueNasSchemaValidator? strictSchemaValidator;
  final DemoScalePreset scalePreset;

  final Set<String> _apiKeys = {};
  final Set<String> _ephemeralAuthTokens = {};
  final Set<String> _reconnectTokens = {};
  final Set<_DemoPeerChannel> _downgradedReadOnlySockets = {};
  int _nextTokenSeq = 1;

  bool get isV27OrNewer =>
      TrueNasVersion.tryParse(versionString)?.isAtLeast(27, 0) ?? false;

  int get downgradedReadOnlyCount => _downgradedReadOnlySockets.length;
  int lastBulkUpgradeCount = 0;
  int lastReconnectTokenAuthCount = 0;
  final List<Map<String, dynamic>> _alerts = [];
  final List<Map<String, dynamic>> _pools = [];
  final List<Map<String, dynamic>> _disks = [];
  final List<Map<String, dynamic>> _datasets = [];
  final List<Map<String, dynamic>> _smbShares = [];
  final List<Map<String, dynamic>> _users = [];
  final List<Map<String, dynamic>> _snapshots = [];
  final List<Map<String, dynamic>> _snapshotTasks = [];
  final List<Map<String, dynamic>> _apps = [];
  String? _dockerPool;
  final Map<String, Map<String, dynamic>> _acls = {};
  final Map<int, Map<String, dynamic>> _jobs = {};
  final Map<String, Uint8List> _demoFiles = {};
  final Set<String> _demoDirs = {};
  final Map<int, List<int>> _downloadPayloadsByJobId = {};
  final Map<String, List<String>> _appRollbackVersions = {};
  final Map<String, Map<String, dynamic>> _appConfigs = {};
  final Set<String> _upToDateImageApps = {};
  final List<Map<String, dynamic>> _services = [];
  final List<Map<String, dynamic>> _scrubTasks = [];
  final List<Map<String, dynamic>> _alertServices = [];
  final List<Map<String, dynamic>> _ntpServers = [];
  final List<Map<String, dynamic>> _apiKeyRecords = [];
  // Stateful collections (Data Protection, Sharing, Accounts, Pool Lifecycle)
  final List<Map<String, dynamic>> _cloudCredentials = [];
  final List<Map<String, dynamic>> _cloudSyncTasks = [];
  final List<Map<String, dynamic>> _cloudBackupTasks = [];
  final List<Map<String, dynamic>> _keychainCredentials = [];
  final List<Map<String, dynamic>> _replicationTasks = [];
  final List<Map<String, dynamic>> _rsyncTasks = [];
  final Map<String, List<Map<String, dynamic>>> _smbShareAcls = {};
  final List<Map<String, dynamic>> _nfsShares = [];
  final List<Map<String, dynamic>> _groups = [];
  final List<Map<String, dynamic>> _importablePools = [];
  final Map<int, bool> _poolUpgradedState = {};
  // Stateful collections (VMs, Incus RO, Anti-Lockout Network, Cron/Init, Boot Envs)
  final List<Map<String, dynamic>> _vms = [];
  final List<Map<String, dynamic>> _vmDevices = [];
  final List<Map<String, dynamic>> _experimentalInstances = [];
  List<Map<String, dynamic>> _committedInterfaces = [];
  List<Map<String, dynamic>> _stagedInterfaces = [];
  bool _hasPendingNetworkChanges = false;
  DateTime? _networkCheckinDeadline;
  Map<String, dynamic> _networkGlobalConfig = {};
  final List<Map<String, dynamic>> _staticRoutes = [];
  final List<Map<String, dynamic>> _cronJobs = [];
  final List<Map<String, dynamic>> _initScripts = [];
  final List<Map<String, dynamic>> _bootEnvs = [];
  int _nextVmId = 10;
  int _nextVmDeviceId = 100;
  int _nextRouteId = 10;
  int _nextCronId = 10;
  int _nextInitScriptId = 10;
  int _configUploadCount = 0;
  // Stateful collections (TLS Certificates & ACME DNS Authenticators)
  final List<Map<String, dynamic>> _certificates = [];
  final List<Map<String, dynamic>> _acmeAuthenticators = [];
  int _nextCertId = 10;
  int _nextAcmeId = 10;
  // TrueNAS 27.0+ stateful collections (LXC Containers, WebShare, Native S3)
  final List<Map<String, dynamic>> _lxcContainers = [];
  Map<String, dynamic> _lxcConfig = {};
  Map<String, dynamic> _webShareConfig = {};
  final List<Map<String, dynamic>> _webShares = [];
  Map<String, dynamic> _s3Config = {};
  final List<Map<String, dynamic>> _s3Buckets = [];
  final List<Map<String, dynamic>> _s3AccessKeys = [];
  int _nextWebShareId = 10;
  int _nextS3BucketId = 10;
  int _nextS3KeyId = 10;
  Map<String, dynamic> _mailConfig = {};
  Map<String, dynamic> _alertClasses = {};
  Map<String, dynamic> _upsConfig = {};
  Map<String, dynamic> _sshConfig = {};
  Map<String, dynamic> _smbConfig = {};
  Map<String, dynamic> _nfsConfig = {};
  Map<String, dynamic> _ftpConfig = {};
  Map<String, dynamic> _twoFactorConfig = {};
  Map<String, dynamic> _systemGeneralConfig = {};
  int _nextScrubId = 10;
  int _nextAlertServiceId = 10;
  int _nextNtpId = 10;
  int _nextApiKeyId = 10;
  int _nextCloudCredId = 10;
  int _nextCloudSyncId = 10;
  int _nextCloudBackupId = 10;
  int _nextKeychainId = 10;
  int _nextReplicationId = 10;
  int _nextRsyncId = 10;
  int _nextNfsId = 10;
  int _nextGroupId = 50;
  int _nextGid = 3100;
  final Set<_DemoPeerChannel> _clients = {};
  final Map<_DemoPeerChannel, Set<String>> _subscriptions = {};
  final Map<String, String> _subIdToCollection = {};
  int _nextSubId = 1;
  int _nextJobId = 100;
  int _nextPoolId = 10;
  int _nextUserId = 40;
  int _nextUid = 3000;
  int _nextShareId = 10;

  HttpServer? _server;

  int get port => _server?.port ?? 0;
  bool get isRunning => _server != null;
  bool get isTls => securityContext != null;

  Uri get wsUri => Uri(
        scheme: isTls ? 'wss' : 'ws',
        host: '127.0.0.1',
        port: port,
        path: '/api/current',
      );

  void _resetFixtures() {
    _alerts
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

    _pools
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

    _disks
      ..clear()
      ..addAll([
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
      ]);

    _users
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

    _datasets
      ..clear()
      ..addAll([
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
      ]);

    _smbShares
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

    _acls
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

    _snapshots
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

    _snapshotTasks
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

    _dockerPool = appsPoolConfigured ? 'tank' : null;
    _apps.clear();
    _appRollbackVersions.clear();
    _upToDateImageApps.clear();
    if (appsPoolConfigured) {
      _apps.add({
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
        _apps.add({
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

    // Seed crisp in-memory gradient PNG & UTF-8 text files for File Browser preview/download.
    final samplePng = _generateDemoLandscapePng(width: 240, height: 150);
    _demoFiles
      ..clear()
      ..addAll({
        '/mnt/tank/photos/cover.jpg': samplePng,
        '/mnt/tank/photos/README-Backup.pdf': Uint8List.fromList(
          utf8.encode('%PDF-1.4\nPoolDeck Demo Backup Guide\n'),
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
    _demoDirs
      ..clear()
      ..addAll({
        '/mnt/tank/photos/2026-Kyoto-Trip',
        '/mnt/tank/photos/Family-Portraits',
        '/mnt/tank/app-configs/Archive',
      });
    _downloadPayloadsByJobId.clear();

    // Stateful Daily Operations fixtures
    _services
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
    _scrubTasks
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
    _mailConfig = {
      'fromemail': '',
      'fromname': 'TrueNAS Demo',
      'outgoingserver': '',
      'port': 587,
      'security': 'TLS',
      'smtp': true,
      'user': '',
      'pass': '',
    };
    _alertServices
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
    _alertClasses = {
      'classes': <String, dynamic>{},
    };
    _upsConfig = {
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
    _sshConfig = {
      'passwordauth': false,
      'rootlogin': false,
      'tcpport': 22,
      'tcpfwd': false,
      'sftp_log_level': 'ERROR',
      'bindiface': <String>[],
    };
    _smbConfig = {
      'netbiosname': 'truenas-demo',
      'workgroup': 'WORKGROUP',
      'description': 'PoolDeck Demo NAS',
      'enable_smb1': false,
      'aapl_extensions': true,
      'multichannel': false,
      'localmaster': true,
    };
    _nfsConfig = {
      'protocols': ['NFSV3', 'NFSV4'],
      'allow_nonroot': false,
      'v4_krb': false,
      'mountd_port': null,
      'bindip': <String>[],
    };
    _ftpConfig = {
      'port': 21,
      'clients': 32,
      'ipconnections': 0,
      'timeout': 600,
      'tls': false,
      'onlyanonymous': false,
      'onlylocal': true,
    };
    _twoFactorConfig = {
      'enabled': requireTwoFactor,
      'window': 1,
      'services': {'ssh': false},
    };
    _systemGeneralConfig = {
      'timezone': 'Asia/Shanghai',
      'language': 'en',
      'kbdmap': 'us',
      'ui_port': 80,
      'ui_httpsport': 443,
      'ui_httpsredirect': true,
      'ui_certificate': {'id': 1, 'name': 'truenas_default'},
      'crash_reporting': false,
    };
    _ntpServers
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
    _apiKeyRecords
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

    // Data Protection, Sharing & Accounts fixtures
    _cloudCredentials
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
    _cloudSyncTasks.clear();
    _cloudBackupTasks
      ..clear()
      ..addAll([
        {
          'id': 1,
          'description': 'Encrypted Photos Restic Offsite',
          'path': '/mnt/tank/photos',
          'credentials': _cloudCredentials.first,
          'attributes': {'bucket': 'family-restic-vault', 'folder': 'photos'},
          'keep_last': 14,
          'schedule': {'minute': '30', 'hour': '02', 'dom': '*', 'month': '*', 'dow': '*'},
          'enabled': true,
          'state': {'state': 'FINISHED'},
        },
      ]);
    _keychainCredentials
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
    _replicationTasks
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
    _rsyncTasks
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
    _smbShareAcls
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
    _nfsShares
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
    _groups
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
    _importablePools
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
    _poolUpgradedState
      ..clear()
      ..addAll({
        1: false, // tank has pending ZFS feature flag upgrades for demo
        2: true,
      });

    // Virtualization, Networking & Automation fixtures
    _vms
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
    _vmDevices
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
    _experimentalInstances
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
    _committedInterfaces = [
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
    _stagedInterfaces = _cloneListOfMaps(_committedInterfaces);
    _hasPendingNetworkChanges = false;
    _networkCheckinDeadline = null;
    _networkGlobalConfig = {
      'hostname': hostname,
      'domain': 'local',
      'ipv4gateway': '192.168.1.1',
      'ipv6gateway': '',
      'nameserver1': '223.5.5.5',
      'nameserver2': '1.1.1.1',
      'nameserver3': '',
      'httpproxy': '',
    };
    _staticRoutes
      ..clear()
      ..addAll([
        {
          'id': 1,
          'destination': '10.88.0.0/16',
          'gateway': '192.168.1.2',
          'description': 'Lab Subnet Gateway',
        },
      ]);
    _cronJobs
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
    _initScripts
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
    _bootEnvs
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

    // TLS Certificates & ACME DNS Authenticators fixtures
    final now = DateTime.now();
    _certificates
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
    _acmeAuthenticators
      ..clear()
      ..addAll([
        {
          'id': 1,
          'name': 'Cloudflare-HomeDNS',
          'authenticator': 'cloudflare',
          'attributes': {'cloudflare_email': 'admin@home.arpa', 'api_key': '••••••'},
        },
      ]);

    // TrueNAS 27.0+ fixtures (LXC Containers, WebShare, Native S3)
    _lxcConfig = {
      'id': 1,
      'preferred_pool': 'tank',
      'bridge': 'br0',
      'v4_network': '10.66.0.1/24',
      'v6_network': 'fd42:66::1/64',
    };
    _lxcContainers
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
    _webShareConfig = {
      'id': 1,
      'bindip': ['0.0.0.0'],
      'search': true,
      'passkey': 'ENABLED',
      'groups': ['truenas_webshare'],
      'mcp_enabled': false,
      'mcp_allowed_groups': ['truenas_webshare'],
      'mcp_allow_write': false,
    };
    _webShares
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
    _s3Config = {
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
    _s3Buckets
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
    _s3AccessKeys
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
    if (scalePreset == DemoScalePreset.heavyPowerUser) {
      _seedHeavyPowerUserTopology();
    }
  }

  /// Appends a realistic heavy homelab / enterprise topology on top of the
  /// baseline demo fixtures: 24 disks, 100 datasets, 500 snapshots, 60 shares
  /// (45 SMB + 15 NFS), 40 Docker apps, 10 VMs, and 8 LXC containers.
  void _seedHeavyPowerUserTopology() {
    // 1. Expand disks to 24 physical bays (adding 16 drives: sdg..sdv)
    for (var i = 0; i < 16; i++) {
      final dev = 'sd${String.fromCharCode(0x67 + i)}'; // sdg..sdv
      final isNvme = i >= 12;
      final name = isNvme ? 'nvme${i - 10}n1' : dev;
      _disks.add({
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
    while (_datasets.length < 105) {
      final pool = dsIdx % 3 == 0 ? 'pro-vault' : 'tank';
      final id = '$pool/scale-ds-${dsIdx.toString().padLeft(3, '0')}';
      final mount = '/mnt/$id';
      final managed = dsIdx % 2 == 0;
      _datasets.add({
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
      _acls[mount] = {
        'path': mount,
        'acltype': 'NFS4',
        'trivial': true,
        'acl': const [],
      };
      dsIdx++;
    }

    // 3. Expand SMB + NFS shares to 60 total (45 SMB + 15 NFS)
    var smbId = 100;
    while (_smbShares.length < 45) {
      final ds = _datasets[smbId % _datasets.length];
      final name = 'ScaleShare_${smbId - 99}';
      _smbShares.add({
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
    while (_nfsShares.length < 15) {
      final ds = _datasets[(nfsId + 10) % _datasets.length];
      _nfsShares.add({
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
    while (_snapshots.length < 500) {
      final ds = _datasets[snapIdx % 10]['id'] as String;
      final snapName = 'auto-scale-${snapIdx.toString().padLeft(4, '0')}';
      _snapshots.add({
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

    // 5. Expand installed Docker apps to 40 total
    var appIdx = 1;
    while (_apps.length < 40) {
      final name = 'scale-app-${appIdx.toString().padLeft(2, '0')}';
      final running = appIdx % 4 != 0;
      _apps.add({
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
    while (_vms.length < 10) {
      final running = vmId % 2 == 0;
      _vms.add({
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
    while (_lxcContainers.length < 8) {
      final running = lxcId % 2 == 0;
      _lxcContainers.add({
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

  static List<Map<String, dynamic>> _cloneListOfMaps(
    List<Map<String, dynamic>> src,
  ) =>
      src
          .map((m) => jsonDecode(jsonEncode(m)) as Map<String, dynamic>)
          .toList();

  Future<void> start({int port = 0}) async {
    if (_server != null) return;
    if (securityContext != null) {
      _server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        port,
        securityContext!,
      );
    } else {
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    }

    _server!.listen((HttpRequest request) async {
      if (request.uri.path == '/api/current' &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        // Closed via `_clients` in `stop()` / `disconnectAllClients()`.
        // ignore: close_sinks
        final socket = await WebSocketTransformer.upgrade(request);
        final peer = _WebSocketDemoPeer(socket);
        _clients.add(peer);
        _subscriptions[peer] = {};
        var isAuthenticated = false;
        var awaitingOtp = false;

        socket.listen(
          (dynamic raw) {
            if (raw is! String) return;
            _handleFrame(
              peer,
              raw,
              isAuthenticated: () => isAuthenticated,
              markAuthenticated: () {
                isAuthenticated = true;
                awaitingOtp = false;
              },
              isAwaitingOtp: () => awaitingOtp,
              markAwaitingOtp: () => awaitingOtp = true,
            );
          },
          onDone: () {
            _clients.remove(peer);
            _subscriptions.remove(peer);
          },
          onError: (_) {
            _clients.remove(peer);
            _subscriptions.remove(peer);
          },
        );
      } else if (request.uri.path.startsWith('/_download/')) {
        final payload = handleInMemoryDownload(request.uri.path);
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.binary
          ..add(payload);
        await request.response.close();
      } else if (request.uri.path == '/_upload' && request.method == 'POST') {
        await _handleHttpUpload(request);
      } else {
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.text
          ..write('PoolDeck Embedded TrueNAS Demo Server ($versionString)');
        await request.response.close();
      }
    });
  }

  /// Attaches a pure in-memory JSON-RPC client directly to this server's state
  /// machine WITHOUT binding any TCP port or starting an [HttpServer].
  DemoInMemorySession attachInMemoryClient() {
    // Closed via `_InMemoryDemoPeer.close()` and `stop()`.
    // ignore: close_sinks
    final controller = StreamController<String>();
    var isAuthenticated = false;
    var awaitingOtp = false;
    late final _InMemoryDemoPeer peer;
    peer = _InMemoryDemoPeer(controller, () {
      _clients.remove(peer);
      _subscriptions.remove(peer);
    });
    _clients.add(peer);
    _subscriptions[peer] = {};

    return DemoInMemorySession._(
      serverToClientFrames: controller.stream,
      onClientFrame: (raw) {
        _handleFrame(
          peer,
          raw,
          isAuthenticated: () => isAuthenticated,
          markAuthenticated: () {
            isAuthenticated = true;
            awaitingOtp = false;
          },
          isAwaitingOtp: () => awaitingOtp,
          markAwaitingOtp: () => awaitingOtp = true,
        );
      },
      onClose: () => peer.close(),
    );
  }

  /// Serves a `core.download` archive/file directly in memory for
  /// `InMemoryDemoRpcTransport` (zero HTTP sockets).
  List<int> handleInMemoryDownload(String relativePath) {
    final pathOnly = Uri.tryParse(relativePath)?.path ?? relativePath;
    final normalized = pathOnly.startsWith('/_download/')
        ? pathOnly.substring('/_download/'.length)
        : pathOnly;
    final jobId = int.tryParse(normalized.split('/').first);
    final customPayload =
        jobId != null ? _downloadPayloadsByJobId[jobId] : null;
    return customPayload ??
        utf8.encode(
          'POOLDECK-DEMO-TRUENAS-CONFIG-ARCHIVE|version=$versionString|host=$hostname',
        );
  }

  /// Handles `filesystem.put` / `config.upload` directly in memory for
  /// `InMemoryDemoRpcTransport` (zero HTTP sockets).
  Map<String, dynamic> handleInMemoryUpload({
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    required List<int> bytes,
  }) {
    if (simulateReadOnlyUser) {
      throw StateError('[EACCES] Read-only account cannot upload');
    }
    final fileBytes = Uint8List.fromList(bytes);
    if (rpcMethod == 'config.upload') {
      _configUploadCount++;
      final jobId = _nextJobId++;
      _jobs[jobId] = {
        'id': jobId,
        'method': 'config.upload',
        'state': 'SUCCESS',
        'progress': {
          'percent': 100,
          'description':
              'Uploaded TrueNAS config archive (${fileBytes.length} bytes, count=$_configUploadCount).',
        },
        'result': null,
        'error': null,
      };
      return {'job_id': jobId};
    }
    if (rpcMethod != 'filesystem.put' || rpcParams.isEmpty) {
      throw ArgumentError('Unsupported upload method: $rpcMethod');
    }
    final targetPath = rpcParams.first.toString().trim();
    if (!DatasetWritePolicy.isSafeMntPath(targetPath)) {
      throw ArgumentError('Path must stay inside /mnt/');
    }
    _demoFiles[targetPath] = fileBytes;
    final jobId = _nextJobId++;
    _jobs[jobId] = {
      'id': jobId,
      'method': 'filesystem.put',
      'state': 'SUCCESS',
      'progress': {'percent': 100, 'description': 'Uploaded $targetPath'},
      'result': true,
      'error': null,
    };
    return {'job_id': jobId};
  }

  Future<void> _handleHttpUpload(HttpRequest request) async {
    final auth = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final bearer = auth.startsWith('Bearer ') ? auth.substring(7).trim() : '';
    final queryToken = request.uri.queryParameters['auth_token']?.trim() ?? '';
    final tokenAuthed =
        queryToken.isNotEmpty && _ephemeralAuthTokens.remove(queryToken);
    if (!tokenAuthed && !_apiKeys.contains(bearer)) {
      request.response
        ..statusCode = HttpStatus.unauthorized
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'message': 'Invalid API key or auth token'}));
      await request.response.close();
      return;
    }
    if (simulateReadOnlyUser) {
      request.response
        ..statusCode = HttpStatus.forbidden
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'message': '[EACCES] Read-only account cannot upload'}));
      await request.response.close();
      return;
    }

    final contentType = request.headers.contentType;
    final boundary = contentType?.parameters['boundary'];
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request) {
      builder.add(chunk);
    }
    final rawBytes = builder.takeBytes();
    if (boundary == null || boundary.isEmpty) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..write('Missing multipart boundary');
      await request.response.close();
      return;
    }

    String? dataJsonStr;
    Uint8List? fileBytes;
    final delim = utf8.encode('--$boundary');
    final parts = _splitMultipart(rawBytes, delim);
    for (final part in parts) {
      final headerEnd = _indexOfSequence(part, const [13, 10, 13, 10]);
      if (headerEnd < 0) continue;
      final headerText = utf8.decode(part.sublist(0, headerEnd), allowMalformed: true);
      var body = part.sublist(headerEnd + 4);
      if (body.length >= 2 &&
          body[body.length - 2] == 13 &&
          body[body.length - 1] == 10) {
        body = body.sublist(0, body.length - 2);
      }
      if (headerText.contains('name="data"')) {
        dataJsonStr = utf8.decode(body, allowMalformed: true).trim();
      } else if (headerText.contains('name="file"')) {
        fileBytes = Uint8List.fromList(body);
      }
    }

    if (dataJsonStr == null || fileBytes == null) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..write('Expected multipart fields "data" and "file"');
      await request.response.close();
      return;
    }

    final decoded = jsonDecode(dataJsonStr) as Map<String, dynamic>;
    final rpcMethod = decoded['method']?.toString() ?? '';
    final rpcParams = (decoded['params'] is List) ? decoded['params'] as List : const [];
    if (rpcMethod == 'config.upload') {
      _configUploadCount++;
      final jobId = _nextJobId++;
      _jobs[jobId] = {
        'id': jobId,
        'method': 'config.upload',
        'state': 'SUCCESS',
        'progress': {
          'percent': 100,
          'description':
              'Uploaded TrueNAS config archive (${fileBytes.length} bytes, count=$_configUploadCount).',
        },
        'result': null,
        'error': null,
      };
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'job_id': jobId}));
      await request.response.close();
      return;
    }
    if (rpcMethod != 'filesystem.put' || rpcParams.isEmpty) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..write('Unsupported upload method: $rpcMethod');
      await request.response.close();
      return;
    }
    final targetPath = rpcParams.first.toString().trim();
    if (!DatasetWritePolicy.isSafeMntPath(targetPath)) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..write('Path must stay inside /mnt/');
      await request.response.close();
      return;
    }

    _demoFiles[targetPath] = fileBytes;
    final jobId = _nextJobId++;
    _jobs[jobId] = {
      'id': jobId,
      'method': 'filesystem.put',
      'state': 'SUCCESS',
      'progress': {'percent': 100, 'description': 'Uploaded $targetPath'},
      'result': true,
      'error': null,
    };
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'job_id': jobId}));
    await request.response.close();
  }

  static List<Uint8List> _splitMultipart(Uint8List data, List<int> delim) {
    final out = <Uint8List>[];
    var start = _indexOfSequence(data, delim, 0);
    while (start >= 0) {
      var partStart = start + delim.length;
      if (partStart + 1 < data.length &&
          data[partStart] == 45 &&
          data[partStart + 1] == 45) {
        break; // closing `--`
      }
      if (partStart + 1 < data.length &&
          data[partStart] == 13 &&
          data[partStart + 1] == 10) {
        partStart += 2;
      }
      final next = _indexOfSequence(data, delim, partStart);
      if (next < 0) break;
      out.add(Uint8List.sublistView(data, partStart, next));
      start = next;
    }
    return out;
  }

  static int _indexOfSequence(List<int> haystack, List<int> needle, [int start = 0]) {
    if (needle.isEmpty || haystack.length - start < needle.length) return -1;
    outer:
    for (var i = start; i <= haystack.length - needle.length; i++) {
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) continue outer;
      }
      return i;
    }
    return -1;
  }

  Future<void> stop() async {
    for (final client in List.of(_clients)) {
      try {
        await client.close();
      } catch (_) {}
    }
    _clients.clear();
    _subscriptions.clear();
    await _server?.close(force: true);
    _server = null;
  }

  /// Drops all active client WebSocket connections without stopping the server,
  /// simulating mobile OS background suspension or transient LAN disconnects.
  Future<void> disconnectAllClients() async {
    for (final client in List.of(_clients)) {
      try {
        await client.close();
      } catch (_) {}
    }
    _clients.clear();
    _subscriptions.clear();
    _downgradedReadOnlySockets.clear();
  }

  /// Injects an additional SMB share (e.g. a subdirectory share) for tests.
  void addDemoSmbShare(Map<String, dynamic> share) {
    _smbShares.add(Map<String, dynamic>.from(share));
  }

  /// Injects a virtual directory & optional file into the demo filesystem.
  void addDemoDirectory(String dirPath) {
    _demoDirs.add(dirPath);
  }

  void addDemoFile(String filePath, List<int> bytes) {
    _demoFiles[filePath] = Uint8List.fromList(bytes);
  }

  void _send(_DemoPeerChannel socket, Map<String, dynamic> payload) {
    try {
      socket.send(jsonEncode(payload));
    } catch (_) {}
  }

  void _broadcastCollectionUpdate(
    String collection,
    Map<String, dynamic> fields,
  ) {
    final msg = {
      'jsonrpc': '2.0',
      'method': 'collection_update',
      'params': {
        'collection': collection,
        'msg': 'changed',
        'fields': fields,
      },
    };
    for (final client in List.of(_clients)) {
      if (_subscriptions[client]?.contains(collection) ?? false) {
        _send(client, msg);
      }
    }
  }

  void _handleFrame(
    _DemoPeerChannel socket,
    String raw, {
    required bool Function() isAuthenticated,
    required void Function() markAuthenticated,
    required bool Function() isAwaitingOtp,
    required void Function() markAwaitingOtp,
  }) {
    final Map<String, dynamic> req;
    try {
      req = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return;
    }

    final id = req['id'];
    final method = req['method']?.toString() ?? '';
    final params = (req['params'] is List) ? req['params'] as List : const [];

    void replyOk(dynamic result) =>
        _send(socket, {'jsonrpc': '2.0', 'id': id, 'result': result});

    void replyErr(int code, String message) => _send(socket, {
          'jsonrpc': '2.0',
          'id': id,
          'error': {'code': code, 'message': message},
        });

    // Unauthenticated methods permitted before login (matches real TrueNAS 25.10!)
    const unauthMethods = <String>{
      'core.ping',
      'auth.login_with_api_key',
      'auth.login_ex',
      'auth.login_ex_continue',
    };
    if (unauthMethods.contains(method) && strictSchemaValidator != null) {
      final violation = strictSchemaValidator!.validateCall(
        method: method,
        params: params,
        isReadOnlySession: false,
        simulatedRemovedMethods: simulatedRemovedMethods,
      );
      if (violation != null) {
        replyErr(violation.code, violation.toString());
        return;
      }
    }

    switch (method) {
      case 'core.ping':
        replyOk('pong');
        return;
      case 'auth.login_with_api_key':
        final key = params.isNotEmpty ? params.first.toString() : '';
        if (_apiKeys.contains(key)) {
          markAuthenticated();
          replyOk(true);
        } else {
          replyOk(false);
        }
        return;
      case 'auth.login_ex':
        final payload =
            params.isNotEmpty && params.first is Map ? params.first as Map : {};
        final mech = payload['mechanism']?.toString();
        final loginOpts = payload['login_options'] is Map
            ? payload['login_options'] as Map
            : const <dynamic, dynamic>{};
        final wantsReconnectToken = loginOpts['reconnect_token'] == true;
        if (wantsReconnectToken && !isV27OrNewer) {
          replyErr(
            -32602,
            '[EINVAL] auth_login_ex.login_options: Additional properties are not allowed (reconnect_token)',
          );
          return;
        }
        Map<String, dynamic> buildSuccessResp() {
          final resp = <String, dynamic>{'response_type': 'SUCCESS'};
          if (isV27OrNewer && wantsReconnectToken) {
            final rt = 'v27-rt-${_nextTokenSeq++}';
            _reconnectTokens.add(rt);
            resp['reconnect_token'] = rt;
          }
          return resp;
        }

        if (mech == 'PASSWORD_PLAIN') {
          final ok = payload['username'] == validUsername &&
              payload['password'] == validPassword;
          if (!ok) {
            replyOk({'response_type': 'AUTH_ERR'});
            return;
          }
          if (requireTwoFactor) {
            markAwaitingOtp();
            replyOk({'response_type': 'OTP_REQUIRED'});
            return;
          }
          markAuthenticated();
          _downgradedReadOnlySockets.remove(socket);
          replyOk(buildSuccessResp());
          return;
        }
        if (mech == 'API_KEY_PLAIN') {
          final ok = _apiKeys.contains(payload['api_key']?.toString());
          if (ok) {
            markAuthenticated();
            _downgradedReadOnlySockets.remove(socket);
            replyOk(buildSuccessResp());
          } else {
            replyOk({'response_type': 'AUTH_ERR'});
          }
          return;
        }
        if (mech == 'TOKEN_PLAIN' && isV27OrNewer) {
          final token = payload['token']?.toString() ?? '';
          if (_reconnectTokens.contains(token)) {
            lastReconnectTokenAuthCount++;
            markAuthenticated();
            _downgradedReadOnlySockets.remove(socket);
            replyOk(buildSuccessResp());
          } else {
            replyOk({'response_type': 'EXPIRED'});
          }
          return;
        }
        replyErr(-32602, 'Unsupported auth mechanism: $mech');
        return;
      case 'auth.login_ex_continue':
        final payload =
            params.isNotEmpty && params.first is Map ? params.first as Map : {};
        final mech = payload['mechanism']?.toString();
        final otp = payload['otp_token']?.toString().trim() ?? '';
        final loginOpts = payload['login_options'] is Map
            ? payload['login_options'] as Map
            : const <dynamic, dynamic>{};
        final wantsReconnectToken = loginOpts['reconnect_token'] == true;
        if (isAwaitingOtp() && mech == 'OTP_TOKEN' && otp == validOtpCode) {
          markAuthenticated();
          _downgradedReadOnlySockets.remove(socket);
          final resp = <String, dynamic>{'response_type': 'SUCCESS'};
          if (isV27OrNewer && wantsReconnectToken) {
            final rt = 'v27-rt-${_nextTokenSeq++}';
            _reconnectTokens.add(rt);
            resp['reconnect_token'] = rt;
          }
          replyOk(resp);
        } else {
          replyOk({'response_type': 'AUTH_ERR'});
        }
        return;
    }

    if (!isAuthenticated()) {
      replyErr(-32001, 'Not authenticated');
      return;
    }

    if (strictSchemaValidator != null) {
      final effectiveReadOnly =
          simulateReadOnlyUser || _downgradedReadOnlySockets.contains(socket);
      final violation = strictSchemaValidator!.validateCall(
        method: method,
        params: params,
        isReadOnlySession: effectiveReadOnly,
        simulatedRemovedMethods: simulatedRemovedMethods,
      );
      if (violation != null) {
        replyErr(violation.code, violation.toString());
        return;
      }
    }

    switch (method) {
      case 'system.version':
        replyOk(versionString);
      case 'privilege.become_readonly':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "privilege.become_readonly" does not exist');
        } else {
          _downgradedReadOnlySockets.add(socket);
          replyOk(null);
        }
      case 'auth.me':
        final socketReadOnly =
            simulateReadOnlyUser || _downgradedReadOnlySockets.contains(socket);
        replyOk({
          'pw_name': validUsername,
          'pw_gecos': socketReadOnly
              ? 'TrueNAS Read-Only Auditor'
              : 'TrueNAS Administrator',
          'privilege': {
            'roles': {
              r'$set': socketReadOnly
                  ? ['READONLY_ADMIN']
                  : ['FULL_ADMIN'],
            },
          },
        });
      case 'auth.generate_token':
        final tok =
            'demo-tok-${_nextTokenSeq++}-${DateTime.now().microsecondsSinceEpoch}';
        _ephemeralAuthTokens.add(tok);
        replyOk(tok);
      case 'api_key.query':
      case 'api_key.my_keys':
        replyOk(List<Map<String, dynamic>>.from(_apiKeyRecords));
      case 'api_key.create':
        final payload = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : <String, dynamic>{};
        final newId = _nextApiKeyId++;
        final keyName = payload['name']?.toString() ?? 'PoolDeck';
        final keyUser = payload['username']?.toString() ?? validUsername;
        final minted =
            '1-minted-$newId-${DateTime.now().millisecondsSinceEpoch}-pooldeck';
        _apiKeys.add(minted);
        _apiKeyRecords.add({
          'id': newId,
          'name': keyName,
          'username': keyUser,
          'created_at': {r'$date': DateTime.now().millisecondsSinceEpoch},
          'revoked': false,
          'local': true,
        });
        replyOk({
          'id': newId,
          'name': keyName,
          'key': minted,
        });
      case 'api_key.delete':
        final keyId = params.isNotEmpty ? (params.first as num?)?.toInt() : null;
        if (keyId != null) {
          _apiKeyRecords.removeWhere((k) => k['id'] == keyId);
        }
        replyOk(true);
      case 'core.subscribe':
        if (params.isNotEmpty) {
          final eventName = params.first.toString();
          _subscriptions[socket]?.add(eventName);
          final subId = 'demo-sub-${_nextSubId++}';
          _subIdToCollection[subId] = eventName;
          replyOk(subId);
          if (eventName.startsWith('app.container_log_follow:')) {
            _emitSimulatedContainerLogs(socket, eventName);
          }
        } else {
          replyOk(true);
        }
      case 'core.unsubscribe':
        if (params.isNotEmpty) {
          final key = params.first.toString();
          final mapped = _subIdToCollection.remove(key) ?? key;
          _subscriptions[socket]?.remove(mapped);
          _subscriptions[socket]?.remove(key);
        }
        replyOk(true);
      case 'core.get_jobs':
        var jobs = _jobs.values.toList();
        if (params.isNotEmpty && params.first is List) {
          final filters = params.first as List;
          for (final f in filters) {
            if (f is List && f.length == 3 && f[0] == 'id' && f[1] == '=') {
              jobs = jobs.where((j) => j['id'] == f[2]).toList();
            }
          }
        }
        replyOk(jobs);
      case 'system.info':
        replyOk({
          'hostname': hostname,
          'version': versionString,
          'uptime_seconds': 1842310.0,
          'physmem': 34359738368,
          'cores': 8,
          'model': 'Intel(R) Core(TM) i5-12400',
          'loadavg': [0.24, 0.31, 0.28],
        });
      case 'alert.list':
        replyOk(List<Map<String, dynamic>>.from(_alerts));
      case 'alert.dismiss':
        final uuid = params.isNotEmpty ? params.first.toString() : '';
        for (final alert in _alerts) {
          if (alert['uuid'] == uuid) {
            alert['dismissed'] = true;
            _broadcastCollectionUpdate('alert.list', alert);
          }
        }
        replyOk(null);
      case 'update.available_versions':
        replyOk([
          {
            'train': 'TrueNAS-SCALE-Goldeye',
            'version': {
              'version': '25.10.8',
              'release_notes':
                  'Security updates, ZFS performance improvements, and Docker Compose stability fixes.',
            },
          },
        ]);
      case 'update.run':
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'update.run',
          'state': 'RUNNING',
          'progress': {
            'percent': 15,
            'description': 'Downloading official TrueNAS 25.10.8 update package...',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
        _simulateJobLifecycle(
          jobId,
          method: 'update.run',
          midDesc: 'Verifying checksum & preparing new boot environment...',
          doneDesc: 'Official TrueNAS 25.10.8 update staged cleanly.',
        );
      case 'pool.query':
        replyOk(List<Map<String, dynamic>>.from(_pools));
      case 'pool.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final poolName = payload['name'].toString();
        final dataVdevs =
            ((payload['topology'] as Map)['data'] as List).cast<Map>();
        final firstVdev = dataVdevs.first;
        final vdevType = firstVdev['type'].toString();
        final diskNames = (firstVdev['disks'] as List).map((e) => e.toString()).toList();
        var minDiskSize = 4000000000000;
        for (final d in _disks) {
          if (diskNames.contains(d['name'])) {
            d['pool'] = poolName;
            final sz = (d['size'] as num).toInt();
            if (sz < minDiskSize) minDiskSize = sz;
          }
        }
        final usable = switch (vdevType) {
          'MIRROR' => minDiskSize,
          'RAIDZ1' => minDiskSize * (diskNames.length - 1),
          'RAIDZ2' => minDiskSize * (diskNames.length - 2),
          _ => minDiskSize * diskNames.length,
        };
        final newPool = {
          'id': _nextPoolId++,
          'name': poolName,
          'status': 'ONLINE',
          'healthy': true,
          'size': usable,
          'allocated': 1048576,
          'free': usable - 1048576,
          'topology': {
            'data': [
              {
                'type': vdevType,
                'status': 'ONLINE',
                'children': diskNames.map((n) => {'disk': n}).toList(),
              },
            ],
            'special': [],
            'dedup': [],
            'cache': [],
            'log': [],
          },
        };
        _pools.add(newPool);
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'pool.create',
          'state': 'RUNNING',
          'progress': {
            'percent': 40,
            'description': 'Formatting drives and creating ZFS pool "$poolName"...',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
        _simulateJobLifecycle(
          jobId,
          method: 'pool.create',
          midDesc: 'Mounting ZFS pool "$poolName"...',
          doneDesc: 'Storage pool "$poolName" is online and ready.',
          result: newPool,
        );
      case 'disk.query':
        replyOk(List<Map<String, dynamic>>.from(_disks));
      case 'disk.details':
        final used = _disks
            .where((d) =>
                d['pool'] != null ||
                (d['exported_zpool']?.toString().isNotEmpty ?? false))
            .map((d) => {
                  ...d,
                  'imported_zpool': d['pool'],
                  'exported_zpool': d['exported_zpool'],
                })
            .toList();
        final unused = _disks
            .where((d) =>
                d['pool'] == null &&
                !(d['exported_zpool']?.toString().isNotEmpty ?? false))
            .map((d) => {
                  ...d,
                  'imported_zpool': null,
                  'exported_zpool': null,
                })
            .toList();
        replyOk({'used': used, 'unused': unused});
      case 'disk.get_unused':
        replyOk(_disks
            .where((d) =>
                d['pool'] == null &&
                !(d['exported_zpool']?.toString().isNotEmpty ?? false))
            .toList());
      case 'disk.wipe':
        final dev = params.isNotEmpty ? params.first.toString() : 'sdx';
        for (final d in _disks) {
          if (d['name'] == dev) {
            d['exported_zpool'] = null;
          }
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'disk.wipe',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Quick-wiped unused drive $dev cleanly.',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'disk.temperatures':
        replyOk({
          'sdb': 36,
          'sdc': 37,
          'sdd': 38,
          'sde': 46,
          'sdf': 31,
          'sdg': 32,
          'sdh': 33,
          'nvme0n1': 42,
        });
      case 'disk.temperature_agg':
        final baseTemps = <String, int>{
          'sdb': 36,
          'sdc': 37,
          'sdd': 38,
          'sde': 46,
          'sdf': 31,
          'sdg': 32,
          'sdh': 33,
          'nvme0n1': 42,
        };
        final requested = params.isNotEmpty && params.first is List
            ? (params.first as List).map((e) => e.toString()).toList()
            : baseTemps.keys.toList();
        final agg = <String, Map<String, num>>{};
        for (final name in requested) {
          final base = baseTemps[name];
          if (base != null) {
            agg[name] = {
              'min': base - 3,
              'avg': base - 0.5,
              'max': base + 3,
            };
          }
        }
        replyOk(agg);
      case 'disk.temperature_alerts':
        final requested = params.isNotEmpty && params.first is List
            ? (params.first as List).map((e) => e.toString()).toSet()
            : <String>{};
        final alerts = <Map<String, dynamic>>[];
        if (requested.contains('sde')) {
          alerts.add({
            'disk': 'sde',
            'message': 'Drive sde reached 46°C (warm range — check bay airflow).',
          });
        }
        replyOk(alerts);
      case 'user.query':
        replyOk(List<Map<String, dynamic>>.from(_users));
      case 'user.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final newId = _nextUserId++;
        final newUid = _nextUid++;
        _users.add({
          'id': newId,
          'uid': newUid,
          'username': payload['username'].toString(),
          'full_name': payload['full_name'].toString(),
          'smb': payload['smb'] as bool? ?? true,
          'builtin': false,
          'locked': false,
          'roles': const <String>[],
        });
        replyOk(newId);
      case 'user.update':
        if (params.length >= 2 && params[1] is Map) {
          final targetId = (params.first as num?)?.toInt();
          final patch = Map<String, dynamic>.from(params[1] as Map);
          for (final u in _users) {
            if (u['id'] == targetId) {
              if (patch.containsKey('email')) u['email'] = patch['email'];
              if (patch.containsKey('sshpubkey')) {
                u['sshpubkey'] = patch['sshpubkey'];
              }
              if (patch.containsKey('full_name')) {
                u['full_name'] = patch['full_name'];
              }
              if (patch.containsKey('locked')) u['locked'] = patch['locked'];
              if (patch.containsKey('shell')) u['shell'] = patch['shell'];
              if (patch.containsKey('smb')) u['smb'] = patch['smb'];
              if (patch.containsKey('groups')) u['groups'] = patch['groups'];
            }
          }
        }
        replyOk(params.isNotEmpty ? params.first : true);
      case 'user.shell_choices':
        replyOk({
          '/usr/sbin/nologin': 'nologin',
          '/usr/bin/bash': 'bash',
          '/usr/bin/zsh': 'zsh',
          '/usr/bin/sh': 'sh',
        });
      case 'user.renew_2fa_secret':
        final uname = params.isNotEmpty ? params.first.toString() : validUsername;
        // Standard RFC 4648 Base32 demo secret (160-bit) compatible with RFC 6238 TOTP.
        const demoSecret = 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';
        for (final u in _users) {
          if (u['username'] == uname) {
            u['twofactor_auth_configured'] = true;
          }
        }
        replyOk({
          'secret': demoSecret,
          'interval': 30,
          'otp_digits': 6,
          'provisioning_uri':
              'otpauth://totp/TrueNAS%20($hostname):$uname?secret=$demoSecret&issuer=TrueNAS%20($hostname)&algorithm=SHA1&digits=6&period=30',
        });
      case 'user.unset_2fa_secret':
        final uname = params.isNotEmpty ? params.first.toString() : validUsername;
        for (final u in _users) {
          if (u['username'] == uname) {
            u['twofactor_auth_configured'] = false;
          }
        }
        replyOk(true);
      case 'user.delete':
        final targetId = params.isNotEmpty ? params.first : null;
        _users.removeWhere((u) => u['id'] == targetId);
        replyOk(true);
      case 'pool.dataset.query':
        replyOk(_datasets.map(_formatDatasetForVersion).toList());
      case 'pool.dataset.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final fullName = payload['name'].toString();
        final poolName = fullName.split('/').first;
        final mountpoint = '/mnt/$fullName';
        final ds = {
          'id': fullName,
          'name': fullName,
          'pool': poolName,
          'mountpoint': mountpoint,
          'comments': {'value': payload['comments']?.toString() ?? ''},
          'used': {'parsed': 262144},
          'available': {'parsed': 12000000000000},
          'acltype': {'value': 'NFSV4'},
          'aclmode': {'value': 'RESTRICTED'},
          'encrypted': false,
        };
        _datasets.add(ds);
        _acls[mountpoint] = {
          'path': mountpoint,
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
          ],
        };
        replyOk(_formatDatasetForVersion(ds));
      case 'pool.dataset.delete':
        final dsId = params.isNotEmpty ? params.first.toString() : '';
        final opts = params.length > 1 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final recursive = opts['recursive'] == true;
        final childSnaps = _snapshots
            .where((s) => s['dataset']?.toString() == dsId)
            .toList();
        if (!recursive && childSnaps.isNotEmpty) {
          replyErr(
            -32001,
            "[EFAULT] Failed to delete dataset: cannot destroy '$dsId': "
            "filesystem has children (${childSnaps.first['id']})",
          );
          break;
        }
        if (recursive) {
          _snapshots.removeWhere((s) => s['dataset']?.toString() == dsId);
          _datasets.removeWhere(
            (d) =>
                d['id'] == dsId ||
                (d['id']?.toString().startsWith('$dsId/') ?? false),
          );
        } else {
          _datasets.removeWhere((d) => d['id'] == dsId);
        }
        replyOk(true);
      case 'sharing.smb.query':
        replyOk(List<Map<String, dynamic>>.from(_smbShares));
      case 'sharing.smb.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final share = {
          'id': _nextShareId++,
          'name': payload['name'].toString(),
          'path': payload['path'].toString(),
          'comment': payload['comment']?.toString() ?? '',
          'enabled': payload['enabled'] as bool? ?? true,
          'purpose': payload['purpose']?.toString() ?? 'DEFAULT_SHARE',
        };
        _smbShares.add(share);
        replyOk(share);
      case 'sharing.smb.delete':
        final shareId = params.isNotEmpty ? params.first : null;
        _smbShares.removeWhere((s) => s['id'] == shareId);
        replyOk(true);
      case 'sharing.smb.update':
        final shareId = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedShare;
        for (final s in _smbShares) {
          if (s['id'] == shareId) {
            s.addAll(patch);
            updatedShare = s;
            break;
          }
        }
        replyOk(updatedShare ?? true);
      case 'sharing.smb.presets':
        replyOk({
          'DEFAULT_SHARE': {'verbose_name': 'Default share parameters'},
          'TIMEMACHINE_SHARE': {'verbose_name': 'Multi-user time machine'},
          'MULTIPROTOCOL_SHARE': {
            'verbose_name': 'Multi-protocol (NFSv3/SMB) shares',
          },
          'PRIVATE_DATASETS': {
            'verbose_name': 'Private SMB Datasets and Shares',
          },
        });
      case 'sharing.smb.getacl':
        final arg = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : const <String, dynamic>{};
        final name = arg['share_name']?.toString() ?? '';
        replyOk({
          'share_name': name,
          'share_acl': List<Map<String, dynamic>>.from(
            _smbShareAcls[name] ??
                [
                  {
                    'ae_who_sid': 'S-1-1-0',
                    'ae_who_str': 'Everyone',
                    'ae_perm': 'FULL',
                    'ae_type': 'ALLOWED',
                  },
                ],
          ),
        });
      case 'sharing.smb.setacl':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final name = arg['share_name']?.toString() ?? '';
        final rawAcl = arg['share_acl'] is List ? arg['share_acl'] as List : const [];
        _smbShareAcls[name] = rawAcl
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        replyOk({'share_name': name, 'share_acl': _smbShareAcls[name]});
      case 'filesystem.getacl':
        final path = params.isNotEmpty ? params.first.toString() : '';
        replyOk(
          _acls[path] ??
              {
                'path': path,
                'acltype': 'NFS4',
                'trivial': true,
                'acl': [
                  {'tag': 'owner@', 'type': 'ALLOW'},
                ],
              },
        );
      case 'filesystem.setacl':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final path = payload['path'].toString();
        _acls[path] = {
          'path': path,
          'acltype': payload['acltype']?.toString() ?? 'NFS4',
          'trivial': false,
          'acl': payload['dacl'] ?? const [],
        };
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'filesystem.setacl',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Applied standard family permissions.',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'service.query':
        replyOk(List<Map<String, dynamic>>.from(_services));
      case 'core.download':
        final dlMethod = params.isNotEmpty ? params.first.toString() : 'config.save';
        if (simulateReadOnlyUser && dlMethod == 'config.save') {
          replyErr(-32001, '[EACCES] config.save requires FULL_ADMIN role.');
          return;
        }
        final jobId = _nextJobId++;
        if (dlMethod == 'filesystem.get') {
          final args = params.length >= 2 && params[1] is List
              ? params[1] as List
              : const [];
          final targetPath = args.isNotEmpty ? args.first.toString().trim() : '';
          final bytes = _demoFiles[targetPath];
          if (bytes == null) {
            replyErr(-32001, '[ENOENT] File not found: $targetPath');
            return;
          }
          _downloadPayloadsByJobId[jobId] = bytes;
        }
        _jobs[jobId] = {
          'id': jobId,
          'method': dlMethod,
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Download ready'},
          'result': null,
          'error': null,
        };
        replyOk([jobId, '/_download/$jobId?auth_token=demo-token-$jobId']);
      case 'service.update':
        if (params.length >= 2 && params[1] is Map) {
          final target = params.first;
          final patch = params[1] as Map;
          for (final s in _services) {
            if (s['id'] == target || s['service'] == target) {
              if (patch.containsKey('enable')) {
                s['enable'] = patch['enable'] == true;
              }
            }
          }
        }
        replyOk(true);
      case 'service.control':
        if (params.length >= 2) {
          final verb = params[0].toString().toUpperCase();
          final name = params[1].toString();
          for (final s in _services) {
            if (s['service'] == name) {
              s['state'] = verb == 'STOP' ? 'STOPPED' : 'RUNNING';
            }
          }
        }
        final svcJobId = _nextJobId++;
        _jobs[svcJobId] = {
          'id': svcJobId,
          'method': 'service.control',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Service state updated.',
          },
          'result': true,
          'error': null,
        };
        replyOk(svcJobId);
      case 'pool.snapshottask.query':
        var tasks = List<Map<String, dynamic>>.from(_snapshotTasks);
        if (params.isNotEmpty && params.first is List) {
          for (final f in params.first as List) {
            if (f is List && f.length == 3 && f[0] == 'dataset' && f[1] == '=') {
              tasks = tasks.where((t) => t['dataset'] == f[2]).toList();
            }
          }
        }
        replyOk(tasks);
      case 'pool.snapshottask.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final task = {'id': _snapshotTasks.length + 10, ...payload};
        _snapshotTasks.add(task);
        replyOk(task);
      case 'pool.snapshottask.update':
        final tid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedSnapTask;
        for (final t in _snapshotTasks) {
          if (t['id'] == tid) {
            t.addAll(patch);
            updatedSnapTask = t;
            break;
          }
        }
        replyOk(updatedSnapTask ?? true);
      case 'pool.snapshottask.run':
        final tid = (params.first as num).toInt();
        final target = _snapshotTasks.cast<Map<String, dynamic>?>().firstWhere(
              (t) => t != null && t['id'] == tid,
              orElse: () => null,
            );
        final ds = target?['dataset']?.toString() ?? 'tank/photos';
        final stamp = 'auto-${DateTime.now().millisecondsSinceEpoch}';
        _snapshots.insert(0, {
          'id': '$ds@$stamp',
          'dataset': ds,
          'snapshot_name': stamp,
          'properties': {
            'used': {'parsed': 0},
            'referenced': {'parsed': 2400000000000},
            'creation': {
              'parsed': {r'$date': DateTime.now().millisecondsSinceEpoch},
            },
          },
        });
        final snapJobId = _nextJobId++;
        _jobs[snapJobId] = {
          'id': snapJobId,
          'method': 'pool.snapshottask.run',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Snapshot task #$tid completed.'},
          'result': true,
          'error': null,
        };
        replyOk(snapJobId);
      case 'pool.snapshottask.delete':
        final tid = params.isNotEmpty ? (params.first as num).toInt() : -1;
        _snapshotTasks.removeWhere((t) => t['id'] == tid);
        replyOk(true);
      case 'pool.snapshot.query':
        var snaps = List<Map<String, dynamic>>.from(_snapshots);
        if (params.isNotEmpty && params.first is List) {
          for (final f in params.first as List) {
            if (f is List && f.length == 3 && f[0] == 'dataset' && f[1] == '=') {
              snaps = snaps.where((s) => s['dataset'] == f[2]).toList();
            }
          }
        }
        if (params.length >= 2 && params[1] is Map) {
          final opts = params[1] as Map;
          final lim = (opts['limit'] as num?)?.toInt();
          if (lim != null && lim > 0 && snaps.length > lim) {
            snaps = snaps.take(lim).toList();
          }
        }
        replyOk(snaps);
      case 'pool.scrub.query':
        replyOk(List<Map<String, dynamic>>.from(_scrubTasks));
      case 'pool.scrub.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final poolId = (payload['pool'] as num?)?.toInt() ?? 1;
        var poolName = 'tank';
        for (final p in _pools) {
          if (p['id'] == poolId) {
            poolName = p['name']?.toString() ?? poolName;
            break;
          }
        }
        final created = {
          'id': _nextScrubId++,
          'pool': poolId,
          'pool_name': poolName,
          'description': payload['description']?.toString() ?? '',
          'threshold': (payload['threshold'] as num?)?.toInt() ?? 35,
          'enabled': payload['enabled'] as bool? ?? true,
          'schedule': payload['schedule'] is Map
              ? Map<String, dynamic>.from(payload['schedule'] as Map)
              : {'minute': '00', 'hour': '03', 'dom': '1', 'month': '*', 'dow': '*'},
        };
        _scrubTasks.add(created);
        replyOk(created);
      case 'pool.scrub.update':
        final sid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final s in _scrubTasks) {
          if (s['id'] == sid) {
            s.addAll(patch);
            updated = s;
            break;
          }
        }
        replyOk(updated ?? true);
      case 'pool.scrub.delete':
        final sid = (params.first as num).toInt();
        _scrubTasks.removeWhere((s) => s['id'] == sid);
        replyOk(true);
      case 'pool.update':
        final pid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        for (final p in _pools) {
          if (p['id'] == pid) {
            if (patch.containsKey('autotrim')) {
              p['autotrim'] = {'value': patch['autotrim'].toString().toLowerCase()};
            }
          }
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'pool.update',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Pool updated'},
          'result': true,
          'error': null,
        };
        replyOk(jobId);
      case 'disk.update':
        final diskKey = params.first.toString();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedDisk;
        for (final d in _disks) {
          if (d['identifier'] == diskKey || d['name'] == diskKey) {
            if (patch.containsKey('hddstandby')) {
              d['hddstandby'] = patch['hddstandby'];
            }
            if (patch.containsKey('advpowermgmt')) {
              d['advpowermgmt'] = patch['advpowermgmt'];
            }
            if (patch.containsKey('description')) {
              d['description'] = patch['description'];
            }
            updatedDisk = d;
          }
        }
        replyOk(updatedDisk ?? true);
      case 'pool.dataset.compression_choices':
        replyOk({
          'LZ4': 'LZ4',
          'ZSTD': 'ZSTD',
          'ZSTD-FAST': 'ZSTD-FAST',
          'OFF': 'OFF',
          'GZIP': 'GZIP',
        });
      case 'pool.dataset.recordsize_choices':
        replyOk({
          '16K': '16K',
          '32K': '32K',
          '64K': '64K',
          '128K': '128K',
          '256K': '256K',
          '512K': '512K',
          '1M': '1M',
        });
      case 'pool.dataset.update':
        final dsId = params.first.toString();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedDs;
        for (final ds in _datasets) {
          if (ds['id'] == dsId || ds['name'] == dsId) {
            if (patch.containsKey('comments')) {
              ds['comments'] = {'value': patch['comments'].toString()};
            }
            if (patch.containsKey('quota')) {
              ds['quota'] = {'parsed': (patch['quota'] as num?)?.toInt() ?? 0};
            }
            if (patch.containsKey('refquota')) {
              ds['refquota'] = {'parsed': (patch['refquota'] as num?)?.toInt() ?? 0};
            }
            if (patch.containsKey('compression')) {
              ds['compression'] = {'value': patch['compression'].toString()};
            }
            if (patch.containsKey('recordsize')) {
              ds['recordsize'] = {'value': patch['recordsize'].toString()};
            }
            if (patch.containsKey('atime')) {
              ds['atime'] = {'value': patch['atime'].toString()};
            }
            if (patch.containsKey('sync')) {
              ds['sync'] = {'value': patch['sync'].toString()};
            }
            updatedDs = ds;
            break;
          }
        }
        replyOk(updatedDs ?? true);
      case 'pool.dataset.unlock':
        final dsId = params.first.toString();
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final dsList = opts['datasets'] is List ? opts['datasets'] as List : const [];
        String providedPass = '';
        String providedKey = '';
        if (dsList.isNotEmpty && dsList.first is Map) {
          final firstEntry = dsList.first as Map;
          providedPass = firstEntry['passphrase']?.toString() ?? '';
          providedKey = firstEntry['key']?.toString() ?? '';
        }
        final jobId = _nextJobId++;
        if (dsId == 'tank/PrivateVault' &&
            providedPass != 'demo-unlock-123' &&
            providedKey.isEmpty) {
          _jobs[jobId] = {
            'id': jobId,
            'method': 'pool.dataset.unlock',
            'state': 'FAILED',
            'progress': {'percent': 100, 'description': 'Invalid passphrase'},
            'result': null,
            'error': 'Failed to unlock tank/PrivateVault: incorrect passphrase (hint: demo-unlock-123).',
          };
        } else {
          for (final ds in _datasets) {
            if (ds['id'] == dsId || ds['name'] == dsId) {
              ds['locked'] = false;
              ds['key_loaded'] = true;
            }
          }
          _jobs[jobId] = {
            'id': jobId,
            'method': 'pool.dataset.unlock',
            'state': 'SUCCESS',
            'progress': {'percent': 100, 'description': 'Dataset unlocked'},
            'result': {'unlocked': [dsId], 'failed': {}},
            'error': null,
          };
        }
        replyOk(jobId);
      case 'pool.dataset.lock':
        final dsId = params.first.toString();
        for (final ds in _datasets) {
          if (ds['id'] == dsId || ds['name'] == dsId) {
            ds['locked'] = true;
            ds['key_loaded'] = false;
          }
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'pool.dataset.lock',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Dataset locked'},
          'result': true,
          'error': null,
        };
        replyOk(jobId);
      case 'mail.config':
        replyOk(Map<String, dynamic>.from(_mailConfig));
      case 'mail.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _mailConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_mailConfig));
      case 'mail.send':
        final jobId = _nextJobId++;
        final server = _mailConfig['outgoingserver']?.toString().trim() ?? '';
        if (server.isEmpty) {
          _jobs[jobId] = {
            'id': jobId,
            'method': 'mail.send',
            'state': 'FAILED',
            'progress': {'percent': 100, 'description': 'SMTP not configured'},
            'result': null,
            'error': 'Outgoing SMTP server is not configured yet.',
          };
        } else {
          _jobs[jobId] = {
            'id': jobId,
            'method': 'mail.send',
            'state': 'SUCCESS',
            'progress': {'percent': 100, 'description': 'Test email delivered'},
            'result': true,
            'error': null,
          };
        }
        replyOk(jobId);
      case 'alertclasses.config':
        replyOk(Map<String, dynamic>.from(_alertClasses));
      case 'alertclasses.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _alertClasses = patch;
        replyOk(Map<String, dynamic>.from(_alertClasses));
      case 'alertservice.query':
        replyOk(List<Map<String, dynamic>>.from(_alertServices));
      case 'alertservice.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final created = {'id': _nextAlertServiceId++, ...payload};
        _alertServices.add(created);
        replyOk(created);
      case 'alertservice.update':
        final aid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final a in _alertServices) {
          if (a['id'] == aid) {
            a.addAll(patch);
            updated = a;
            break;
          }
        }
        replyOk(updated ?? true);
      case 'alertservice.delete':
        final aid = (params.first as num).toInt();
        _alertServices.removeWhere((a) => a['id'] == aid);
        replyOk(true);
      case 'alertservice.test':
        replyOk(true);
      case 'ups.config':
        replyOk(Map<String, dynamic>.from(_upsConfig));
      case 'ups.driver_choices':
        replyOk({
          'usbhid-ups\$3:APC Back-UPS USB':
              'APC / CyberPower / Eaton USB HID (usbhid-ups)',
          'blazer_usb\$Santak Blazer':
              'Santak / Powercom Blazer USB (blazer_usb)',
          'nutdrv_qx\$Santak MP series':
              'Santak / Voltronic QX USB (nutdrv_qx)',
          'snmp-ups\$Generic SNMP': 'Generic Network SNMP UPS (snmp-ups)',
          'dummy-ups\$Dummy NUT': 'Dummy / Remote NUT Driver (dummy-ups)',
        });
      case 'ups.port_choices':
        replyOk(['auto', '/dev/ttyS0', '/dev/ttyUSB0']);
      case 'ups.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        final mode = (patch['mode'] ?? _upsConfig['mode'])?.toString() ?? 'MASTER';
        final driver = patch['driver']?.toString();
        const validDrivers = {
          'usbhid-ups\$3:APC Back-UPS USB',
          'blazer_usb\$Santak Blazer',
          'nutdrv_qx\$Santak MP series',
          'snmp-ups\$Generic SNMP',
          'dummy-ups\$Dummy NUT',
        };
        if (mode == 'MASTER' &&
            driver != null &&
            driver.isNotEmpty &&
            !validDrivers.contains(driver)) {
          replyErr(
            -32602,
            "[EINVAL] ups_update.driver: Driver selected does not match local machine's driver list",
          );
          return;
        }
        _upsConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_upsConfig));
      case 'replication.query':
        replyOk(List<Map<String, dynamic>>.from(_replicationTasks));
      case 'replication.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final dir = (payload['direction']?.toString() ?? 'PUSH').toUpperCase();
        final periodic = payload['periodic_snapshot_tasks'] is List
            ? (payload['periodic_snapshot_tasks'] as List)
            : const [];
        final alsoSchemas = payload['also_include_naming_schema'] is List
            ? (payload['also_include_naming_schema'] as List)
            : const [];
        final nameRegex = payload['name_regex']?.toString().trim() ?? '';
        if (dir == 'PUSH' &&
            periodic.isEmpty &&
            alsoSchemas.isEmpty &&
            nameRegex.isEmpty) {
          replyErr(
            -32602,
            '[EINVAL] replication_create.periodic_snapshot_tasks: You must bind a periodic snapshot task or provide "also_include_naming_schema" or "name_regex"',
          );
          return;
        }
        if (periodic.isNotEmpty && payload['schedule'] != null) {
          replyErr(
            -32602,
            '[EINVAL] replication_create.schedule: Schedule cannot be set when periodic_snapshot_tasks is bound',
          );
          return;
        }
        final created = {
          'id': _nextReplicationId++,
          'state': {'state': 'PENDING'},
          ...payload,
        };
        _replicationTasks.add(created);
        replyOk(created);
      case 'replication.update':
        final rid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedRepl;
        for (final r in _replicationTasks) {
          if (r['id'] == rid) {
            r.addAll(patch);
            updatedRepl = r;
            break;
          }
        }
        replyOk(updatedRepl ?? true);
      case 'replication.delete':
        final rid = (params.first as num).toInt();
        _replicationTasks.removeWhere((r) => r['id'] == rid);
        replyOk(true);
      case 'replication.run':
        if (isV27OrNewer && (params.length < 2 || params[1] is! Map)) {
          replyErr(
            -32602,
            '[EINVAL] replication.run requires 2 arguments (id, options) on TrueNAS 27.0+',
          );
          return;
        }
        final rid = (params.first as num).toInt();
        for (final r in _replicationTasks) {
          if (r['id'] == rid) r['state'] = {'state': 'FINISHED'};
        }
        final rJob = _nextJobId++;
        _jobs[rJob] = {
          'id': rJob,
          'method': 'replication.run',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Replication #$rid finished.'},
          'result': true,
          'error': null,
        };
        replyOk(rJob);
      case 'cloudsync.providers':
        replyOk([
          {'name': 'S3', 'title': 'Amazon S3 / S3-Compatible (Aliyun OSS, MinIO, R2)', 'buckets': true},
          {'name': 'B2', 'title': 'Backblaze B2', 'buckets': true},
          {'name': 'WEBDAV', 'title': 'WebDAV (Nextcloud / Jianguoyun)', 'buckets': false},
          {'name': 'SFTP', 'title': 'SFTP / SSH Remote Server', 'buckets': false},
          {'name': 'ONEDRIVE', 'title': 'Microsoft OneDrive', 'buckets': false},
          {'name': 'GCS', 'title': 'Google Cloud Storage', 'buckets': true},
        ]);
      case 'cloudsync.credentials.query':
        replyOk(List<Map<String, dynamic>>.from(_cloudCredentials));
      case 'cloudsync.credentials.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final created = {'id': _nextCloudCredId++, ...payload};
        _cloudCredentials.add(created);
        replyOk(created);
      case 'cloudsync.credentials.update':
        final cid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedCred;
        for (final c in _cloudCredentials) {
          if (c['id'] == cid) {
            c.addAll(patch);
            updatedCred = c;
            break;
          }
        }
        replyOk(updatedCred ?? true);
      case 'cloudsync.credentials.delete':
        final cid = (params.first as num).toInt();
        _cloudCredentials.removeWhere((c) => c['id'] == cid);
        replyOk(true);
      case 'cloudsync.credentials.verify':
        replyOk({'valid': true, 'excerpt': 'Connection verified OK (Demo).'});
      case 'cloudsync.query':
        replyOk(List<Map<String, dynamic>>.from(_cloudSyncTasks));
      case 'cloudsync.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final credId = (payload['credentials'] as num?)?.toInt();
        final matchedCred = _cloudCredentials.cast<Map<String, dynamic>?>().firstWhere(
              (c) => c != null && c['id'] == credId,
              orElse: () => null,
            );
        final created = {
          'id': _nextCloudSyncId++,
          'state': {'state': 'PENDING'},
          ...payload,
          'credentials': ?matchedCred,
        };
        _cloudSyncTasks.add(created);
        replyOk(created);
      case 'cloudsync.update':
        final tid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedSync;
        for (final t in _cloudSyncTasks) {
          if (t['id'] == tid) {
            t.addAll(patch);
            updatedSync = t;
            break;
          }
        }
        replyOk(updatedSync ?? true);
      case 'cloudsync.delete':
        final tid = (params.first as num).toInt();
        _cloudSyncTasks.removeWhere((t) => t['id'] == tid);
        replyOk(true);
      case 'cloudsync.sync':
        final tid = (params.first as num).toInt();
        for (final t in _cloudSyncTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'FINISHED'};
        }
        final cJob = _nextJobId++;
        _jobs[cJob] = {
          'id': cJob,
          'method': 'cloudsync.sync',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Cloud Sync #$tid completed.'},
          'result': true,
          'error': null,
        };
        replyOk(cJob);
      case 'cloudsync.abort':
        final tid = (params.first as num).toInt();
        for (final t in _cloudSyncTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'ABORTED'};
        }
        replyOk(true);
      case 'cloud_backup.query':
        replyOk(List<Map<String, dynamic>>.from(_cloudBackupTasks));
      case 'cloud_backup.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final credId = (payload['credentials'] as num?)?.toInt();
        final matchedCred = _cloudCredentials.cast<Map<String, dynamic>?>().firstWhere(
              (c) => c != null && c['id'] == credId,
              orElse: () => null,
            );
        final created = {
          'id': _nextCloudBackupId++,
          'state': {'state': 'PENDING'},
          ...payload,
          'credentials': ?matchedCred,
        };
        _cloudBackupTasks.add(created);
        replyOk(created);
      case 'cloud_backup.update':
        final tid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedCb;
        for (final t in _cloudBackupTasks) {
          if (t['id'] == tid) {
            t.addAll(patch);
            updatedCb = t;
            break;
          }
        }
        replyOk(updatedCb ?? true);
      case 'cloud_backup.delete':
        final tid = (params.first as num).toInt();
        _cloudBackupTasks.removeWhere((t) => t['id'] == tid);
        replyOk(true);
      case 'cloud_backup.sync':
        final tid = (params.first as num).toInt();
        for (final t in _cloudBackupTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'FINISHED'};
        }
        final cbJob = _nextJobId++;
        _jobs[cbJob] = {
          'id': cbJob,
          'method': 'cloud_backup.sync',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Encrypted Cloud Backup #$tid finished.'},
          'result': true,
          'error': null,
        };
        replyOk(cbJob);
      case 'cloud_backup.abort':
        final tid = (params.first as num).toInt();
        for (final t in _cloudBackupTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'ABORTED'};
        }
        replyOk(true);
      case 'keychaincredential.query':
        replyOk(List<Map<String, dynamic>>.from(_keychainCredentials));
      case 'keychaincredential.create':
      case 'keychaincredential.setup_ssh_connection':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final created = {'id': _nextKeychainId++, ...payload};
        _keychainCredentials.add(created);
        replyOk(created);
      case 'keychaincredential.update':
        final kid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedKc;
        for (final k in _keychainCredentials) {
          if (k['id'] == kid) {
            k.addAll(patch);
            updatedKc = k;
            break;
          }
        }
        replyOk(updatedKc ?? true);
      case 'keychaincredential.delete':
        final kid = (params.first as num).toInt();
        _keychainCredentials.removeWhere((k) => k['id'] == kid);
        replyOk(true);
      case 'keychaincredential.generate_ssh_key_pair':
        replyOk({
          'private_key':
              '-----BEGIN OPENSSH PRIVATE KEY-----\nDEMO-GENERATED-ED25519-PRIVATE-KEY\n-----END OPENSSH PRIVATE KEY-----',
          'public_key':
              'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGeneratedByPoolDeckDemoKeyPair pooldeck@demo',
        });
      case 'keychaincredential.remote_ssh_host_key_scan':
        final arg = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : const <String, dynamic>{};
        final host = arg['host']?.toString() ?? '192.168.1.99';
        replyOk('$host ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDemoScannedHostKey');
      case 'rsynctask.query':
        replyOk(List<Map<String, dynamic>>.from(_rsyncTasks));
      case 'rsynctask.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        if (payload.containsKey('ssh_connect_mode')) {
          replyErr(
            -32602,
            '[EINVAL] rsynctask_create: Additional property ssh_connect_mode not allowed',
          );
          return;
        }
        final mode = (payload['mode']?.toString() ?? 'MODULE').toUpperCase();
        if (mode == 'SSH' &&
            payload['ssh_credentials'] == null &&
            payload['remoteport'] == null) {
          replyErr(
            -32602,
            '[EINVAL] rsync_task_create.remoteport: This field is required',
          );
          return;
        }
        final created = {
          'id': _nextRsyncId++,
          'job': {'state': 'PENDING'},
          ...payload,
        };
        _rsyncTasks.add(created);
        replyOk(created);
      case 'rsynctask.update':
        final tid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedRsync;
        for (final r in _rsyncTasks) {
          if (r['id'] == tid) {
            r.addAll(patch);
            updatedRsync = r;
            break;
          }
        }
        replyOk(updatedRsync ?? true);
      case 'rsynctask.delete':
        final tid = (params.first as num).toInt();
        _rsyncTasks.removeWhere((r) => r['id'] == tid);
        replyOk(true);
      case 'rsynctask.run':
        final tid = (params.first as num).toInt();
        for (final r in _rsyncTasks) {
          if (r['id'] == tid) r['job'] = {'state': 'FINISHED'};
        }
        final rsJob = _nextJobId++;
        _jobs[rsJob] = {
          'id': rsJob,
          'method': 'rsynctask.run',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Rsync task #$tid completed.'},
          'result': true,
          'error': null,
        };
        replyOk(rsJob);
      case 'vm.query':
        replyOk(
          _vms
              .map(
                (v) => {
                  ...v,
                  'devices': _vmDevices
                      .where((d) => d['vm'] == v['id'])
                      .toList(growable: false),
                },
              )
              .toList(growable: false),
        );
      case 'vm.status':
        final vid = (params.first as num).toInt();
        final found = _vms.cast<Map<String, dynamic>?>().firstWhere(
              (v) => v != null && v['id'] == vid,
              orElse: () => null,
            );
        replyOk(found?['status'] ?? {'state': 'STOPPED'});
      case 'vm.supports_virtualization':
        replyOk(true);
      case 'vm.get_available_memory':
        replyOk(25769803776); // 24 GiB available
      case 'vm.maximum_supported_vcpus':
        replyOk(16);
      case 'vm.bootloader_options':
        replyOk({'UEFI': 'UEFI', 'UEFI_CSM': 'UEFI-CSM'});
      case 'vm.cpu_model_choices':
        replyOk({'Haswell': 'Haswell', 'EPYC': 'EPYC', 'Skylake-Client': 'Skylake'});
      case 'vm.random_mac':
        final suffix = (_nextVmDeviceId++ % 250).toRadixString(16).padLeft(2, '0');
        replyOk('00:a0:98:7a:3c:$suffix');
      case 'vm.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final createdVm = {
          'id': _nextVmId++,
          'status': {'state': 'STOPPED', 'pid': null},
          'vcpus': 2,
          'cores': 1,
          'threads': 1,
          'memory': 2048,
          'bootloader': 'UEFI',
          'cpu_mode': 'HOST-PASSTHROUGH',
          'autostart': false,
          ...payload,
        };
        _vms.add(createdVm);
        replyOk(createdVm);
      case 'vm.update':
        final vid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedVm;
        for (final v in _vms) {
          if (v['id'] == vid) {
            v.addAll(patch);
            updatedVm = v;
            break;
          }
        }
        replyOk(updatedVm ?? true);
      case 'vm.delete':
        final vid = (params.first as num).toInt();
        _vms.removeWhere((v) => v['id'] == vid);
        _vmDevices.removeWhere((d) => d['vm'] == vid);
        replyOk(true);
      case 'vm.clone':
        final vid = (params.first as num).toInt();
        final newName = params.length > 1 && params[1] != null
            ? params[1].toString()
            : 'vm-clone-$_nextVmId';
        final src = _vms.cast<Map<String, dynamic>?>().firstWhere(
              (v) => v != null && v['id'] == vid,
              orElse: () => null,
            );
        if (src != null) {
          final cloneId = _nextVmId++;
          _vms.add({
            ...src,
            'id': cloneId,
            'name': newName,
            'status': {'state': 'STOPPED', 'pid': null},
          });
          for (final d in _vmDevices.where((d) => d['vm'] == vid).toList()) {
            _vmDevices.add({
              ...d,
              'id': _nextVmDeviceId++,
              'vm': cloneId,
            });
          }
        }
        replyOk(true);
      case 'vm.start':
        final vid = (params.first as num).toInt();
        for (final v in _vms) {
          if (v['id'] == vid) v['status'] = {'state': 'RUNNING', 'pid': 5000 + vid};
        }
        replyOk(true);
      case 'vm.stop':
      case 'vm.poweroff':
        final vid = (params.first as num).toInt();
        for (final v in _vms) {
          if (v['id'] == vid) v['status'] = {'state': 'STOPPED', 'pid': null};
        }
        final stopJob = _nextJobId++;
        _jobs[stopJob] = {
          'id': stopJob,
          'method': method,
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'VM #$vid stopped.'},
          'result': true,
          'error': null,
        };
        replyOk(stopJob);
      case 'vm.restart':
        final vid = (params.first as num).toInt();
        for (final v in _vms) {
          if (v['id'] == vid) v['status'] = {'state': 'RUNNING', 'pid': 6000 + vid};
        }
        final rstJob = _nextJobId++;
        _jobs[rstJob] = {
          'id': rstJob,
          'method': 'vm.restart',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'VM #$vid restarted.'},
          'result': true,
          'error': null,
        };
        replyOk(rstJob);
      case 'vm.device.query':
        var list = List<Map<String, dynamic>>.from(_vmDevices);
        if (params.isNotEmpty && params.first is List) {
          for (final f in params.first as List) {
            if (f is List && f.length == 3 && f[0] == 'vm' && f[1] == '=') {
              list = list.where((d) => d['vm'] == f[2]).toList();
            }
          }
        }
        replyOk(list);
      case 'vm.device.disk_choices':
        replyOk({
          '/dev/zvol/tank/vm-haos-disk': 'tank/vm-haos-disk (32 GiB)',
        });
      case 'vm.device.nic_attach_choices':
        replyOk({
          for (final nic in _stagedInterfaces)
            nic['name'].toString(): '${nic['name']} (${nic['type']})',
        });
      case 'vm.device.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final createdDev = {'id': _nextVmDeviceId++, 'order': 1005, ...payload};
        _vmDevices.add(createdDev);
        replyOk(createdDev);
      case 'vm.device.update':
        final did = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedDev;
        for (final d in _vmDevices) {
          if (d['id'] == did) {
            d.addAll(patch);
            updatedDev = d;
            break;
          }
        }
        replyOk(updatedDev ?? true);
      case 'vm.device.delete':
        final did = (params.first as num).toInt();
        _vmDevices.removeWhere((d) => d['id'] == did);
        replyOk(true);
      case 'vm.get_display_devices':
        final vid = (params.first as num).toInt();
        replyOk(
          _vmDevices
              .where((d) {
                if (d['vm'] != vid) return false;
                final attrs = d['attributes'];
                final dtype = (attrs is Map ? attrs['dtype'] : null) ?? d['dtype'];
                return dtype?.toString().toUpperCase() == 'DISPLAY';
              })
              .toList(growable: false),
        );
      case 'vm.get_display_web_uri':
        final vid = (params.first as num).toInt();
        final host = params.length > 1 && params[1] != null
            ? params[1].toString()
            : '127.0.0.1';
        replyOk({
          '12': {
            'error': null,
            'uri': 'http://$host:590$vid/vnc.html?autoconnect=1',
          },
        });
      case 'virt.instance.query':
        replyOk(List<Map<String, dynamic>>.from(_experimentalInstances));
      case 'container.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.query" does not exist');
          return;
        }
        replyOk(_cloneListOfMaps(_lxcContainers));
      case 'container.device.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.device.query" does not exist');
          return;
        }
        final allDevs = <Map<String, dynamic>>[];
        for (final c in _lxcContainers) {
          final devs = c['devices'];
          if (devs is List) {
            for (final d in devs.whereType<Map>()) {
              allDevs.add(Map<String, dynamic>.from(d));
            }
          }
        }
        replyOk(allDevs);
      case 'container.pool_choices':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.pool_choices" does not exist');
          return;
        }
        replyOk([for (final p in _pools) p['name'].toString()]);
      case 'container.start':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.start" does not exist');
          return;
        }
        final cid = (params.first as num).toInt();
        for (final c in _lxcContainers) {
          if (c['id'] == cid) {
            c['status'] = {
              'state': 'RUNNING',
              'pid': 20000 + cid,
              'domain_state': 'RUNNING',
            };
            break;
          }
        }
        replyOk(null);
      case 'container.stop':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.stop" does not exist');
          return;
        }
        final cid = (params.first as num).toInt();
        for (final c in _lxcContainers) {
          if (c['id'] == cid) {
            c['status'] = {
              'state': 'STOPPED',
              'pid': null,
              'domain_state': null,
            };
            break;
          }
        }
        final stopJobId = _nextJobId++;
        _jobs[stopJobId] = {
          'id': stopJobId,
          'method': 'container.stop',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Container stopped.'},
          'result': null,
          'error': null,
        };
        replyOk(stopJobId);
      case 'container.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.update" does not exist');
          return;
        }
        final cid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedContainer;
        for (final c in _lxcContainers) {
          if (c['id'] == cid) {
            c.addAll(patch);
            updatedContainer = Map<String, dynamic>.from(c);
            break;
          }
        }
        replyOk(updatedContainer);
      case 'container.delete':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.delete" does not exist');
          return;
        }
        final cid = (params.first as num).toInt();
        _lxcContainers.removeWhere((c) => c['id'] == cid);
        final delJobId = _nextJobId++;
        _jobs[delJobId] = {
          'id': delJobId,
          'method': 'container.delete',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Container deleted.'},
          'result': null,
          'error': null,
        };
        replyOk(delJobId);
      case 'lxc.config':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "lxc.config" does not exist');
          return;
        }
        replyOk(Map<String, dynamic>.from(_lxcConfig));
      case 'lxc.bridge_choices':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "lxc.bridge_choices" does not exist');
          return;
        }
        replyOk({'br0': 'br0'});
      case 'lxc.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "lxc.update" does not exist');
          return;
        }
        final patch = Map<String, dynamic>.from(params.first as Map);
        _lxcConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_lxcConfig));
      case 'truesearch.status':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "truesearch.status" does not exist');
          return;
        }
        replyOk({
          'running': _webShareConfig['search'] != false,
          'index_bytes': 18432000,
          'free_bytes': 42949672960,
          'space_low': false,
          'datasets': [
            {
              'dataset': 'tank/photos',
              'path': '/mnt/tank/photos',
              'state': 'READY',
              'reason': null,
              'served': true,
              'entries': _demoFiles.length,
              'watching': true,
              'last_full_pass': DateTime.now()
                  .subtract(const Duration(minutes: 15))
                  .toUtc()
                  .toIso8601String(),
              'last_directory_pass': DateTime.now()
                  .subtract(const Duration(minutes: 2))
                  .toUtc()
                  .toIso8601String(),
              'index_size': 18432000,
            },
          ],
        });
      case 'truesearch.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "truesearch.query" does not exist');
          return;
        }
        final req = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : const <String, dynamic>{};
        final rootPath = req['path']?.toString() ?? '/mnt';
        final rawFilters = req['query-filters'] is List
            ? req['query-filters'] as List
            : const [];
        var needle = '';
        for (final f in rawFilters) {
          if (f is List && f.length >= 3 && f[0] == 'name') {
            needle = f[2].toString().replaceAll('(?i)', '').toLowerCase();
          }
        }
        final hits = <Map<String, dynamic>>[];
        final nowIso = DateTime.now().toUtc().toIso8601String();
        for (final entry in _demoFiles.entries) {
          if (!entry.key.startsWith(rootPath)) continue;
          final name = entry.key.split('/').last;
          if (needle.isNotEmpty && !name.toLowerCase().contains(needle)) {
            continue;
          }
          hits.add({
            'path': entry.key,
            'name': name,
            'type': 'FILE',
            'size': entry.value.length,
            'mode': 33188,
            'uid': 0,
            'gid': 0,
            'mtime': nowIso,
            'btime': nowIso,
            'atime': nowIso,
            'inode': entry.key.hashCode.abs(),
            'handle': null,
          });
        }
        replyOk(hits);
      case 'webshare.config':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "webshare.config" does not exist');
          return;
        }
        replyOk(Map<String, dynamic>.from(_webShareConfig));
      case 'webshare.bindip_choices':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "webshare.bindip_choices" does not exist');
          return;
        }
        replyOk({'0.0.0.0': '0.0.0.0'});
      case 'webshare.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "webshare.update" does not exist');
          return;
        }
        final patch = Map<String, dynamic>.from(params.first as Map);
        _webShareConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_webShareConfig));
      case 'sharing.webshare.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.webshare.query" does not exist');
          return;
        }
        replyOk(_cloneListOfMaps(_webShares));
      case 'sharing.webshare.create':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.webshare.create" does not exist');
          return;
        }
        final payload = Map<String, dynamic>.from(params.first as Map);
        final pathStr = payload['path']?.toString() ?? '/mnt/tank';
        final createdWs = <String, dynamic>{
          'id': _nextWebShareId++,
          'name': payload['name']?.toString() ?? 'WebShare',
          'path': pathStr,
          'dataset': pathStr.startsWith('/mnt/')
              ? pathStr.substring(5)
              : null,
          'enabled': payload['enabled'] as bool? ?? true,
          'is_home_base': payload['is_home_base'] as bool? ?? false,
        };
        _webShares.add(createdWs);
        replyOk(Map<String, dynamic>.from(createdWs));
      case 'sharing.webshare.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.webshare.update" does not exist');
          return;
        }
        final wid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedWs;
        for (final w in _webShares) {
          if (w['id'] == wid) {
            w.addAll(patch);
            updatedWs = Map<String, dynamic>.from(w);
            break;
          }
        }
        replyOk(updatedWs);
      case 'sharing.webshare.delete':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.webshare.delete" does not exist');
          return;
        }
        final wid = (params.first as num).toInt();
        _webShares.removeWhere((w) => w['id'] == wid);
        replyOk(null);
      case 's3.config':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.config" does not exist');
          return;
        }
        replyOk(Map<String, dynamic>.from(_s3Config));
      case 's3.bindip_choices':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.bindip_choices" does not exist');
          return;
        }
        replyOk({'0.0.0.0': '0.0.0.0', '127.0.0.1': '127.0.0.1'});
      case 's3.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.update" does not exist');
          return;
        }
        final patch = Map<String, dynamic>.from(params.first as Map);
        _s3Config.addAll(patch);
        replyOk(Map<String, dynamic>.from(_s3Config));
      case 's3.accesskey.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.accesskey.query" does not exist');
          return;
        }
        replyOk(_cloneListOfMaps(_s3AccessKeys));
      case 's3.accesskey.create':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.accesskey.create" does not exist');
          return;
        }
        final payload = Map<String, dynamic>.from(params.first as Map);
        final kid = _nextS3KeyId++;
        final keyIdStr = payload['access_key']?.toString() ??
            'PDMOCKKEY${kid.toString().padLeft(8, '0')}';
        final stored = <String, dynamic>{
          'id': kid,
          'name': payload['name']?.toString() ?? 'S3 Key',
          'username': payload['username']?.toString() ?? 'truenas_admin',
          'user_identifier': 950,
          'local': true,
          'access_key': keyIdStr,
          'enabled': payload['enabled'] as bool? ?? true,
          'expires_at': payload['expires_at'],
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'last_used_at': null,
          'manage_buckets': payload['manage_buckets'] as bool? ?? false,
          'status': payload['enabled'] == false ? 'DISABLED' : 'ENABLED',
        };
        _s3AccessKeys.add(stored);
        replyOk({
          ...stored,
          'secret': 'pd_s3_demo_secret_${kid}_one_time_only',
        });
      case 's3.accesskey.delete':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.accesskey.delete" does not exist');
          return;
        }
        final kid = (params.first as num).toInt();
        _s3AccessKeys.removeWhere((k) => k['id'] == kid);
        replyOk(true);
      case 'sharing.s3.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.s3.query" does not exist');
          return;
        }
        replyOk(_cloneListOfMaps(_s3Buckets));
      case 'sharing.s3.recoverable_buckets':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.s3.recoverable_buckets" does not exist');
          return;
        }
        replyOk(const <Map<String, dynamic>>[]);
      case 'sharing.s3.create':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.s3.create" does not exist');
          return;
        }
        final payload = Map<String, dynamic>.from(params.first as Map);
        final name = payload['name']?.toString() ?? 'bucket';
        final layout = payload['layout']?.toString() ?? 'BUCKET';
        final ds = payload['dataset']?.toString() ??
            '${_s3Config['managed_root_dataset'] ?? 'tank/s3'}/$name';
        final createdBucket = <String, dynamic>{
          'id': _nextS3BucketId++,
          'name': name,
          'dataset': ds,
          'layout': layout,
          'enabled': payload['enabled'] as bool? ?? true,
          'owner': payload['owner']?.toString() ?? 'truenas_admin',
          'owner_uid': 950,
          'grants': payload['grants'] ?? const <Map<String, dynamic>>[],
          'permissions_model': layout == 'DATASET' ? 'MULTIPROTOCOL' : 'S3',
        };
        _s3Buckets.add(createdBucket);
        replyOk(Map<String, dynamic>.from(createdBucket));
      case 'sharing.s3.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.s3.update" does not exist');
          return;
        }
        final bid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedBucket;
        for (final b in _s3Buckets) {
          if (b['id'] == bid) {
            b.addAll(patch);
            updatedBucket = Map<String, dynamic>.from(b);
            break;
          }
        }
        replyOk(updatedBucket);
      case 'sharing.s3.delete':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.s3.delete" does not exist');
          return;
        }
        final bid = (params.first as num).toInt();
        _s3Buckets.removeWhere((b) => b['id'] == bid);
        replyOk(true);
      case 'auth.twofactor.config':
        replyOk(Map<String, dynamic>.from(_twoFactorConfig));
      case 'auth.twofactor.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _twoFactorConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_twoFactorConfig));
      case 'ssh.config':
        replyOk(Map<String, dynamic>.from(_sshConfig));
      case 'ssh.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _sshConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_sshConfig));
      case 'smb.config':
        final cfg = Map<String, dynamic>.from(_smbConfig);
        if (isV27OrNewer) {
          final minProto = cfg['minimum_protocol']?.toString() ??
              (cfg['enable_smb1'] == true ? 'SMB1' : 'SMB2');
          cfg.remove('enable_smb1');
          cfg['minimum_protocol'] = minProto;
          cfg['search_protocols'] = const <String>[];
          cfg['stateful_failover'] = false;
        }
        replyOk(cfg);
      case 'smb.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        if (isV27OrNewer && patch.containsKey('enable_smb1')) {
          replyErr(
            -32602,
            '[EINVAL] smb_update: Additional properties are not allowed (enable_smb1 removed in TrueNAS 27.0)',
          );
          return;
        }
        if (!isV27OrNewer && patch.containsKey('minimum_protocol')) {
          replyErr(
            -32602,
            '[EINVAL] smb_update: Additional properties are not allowed (minimum_protocol)',
          );
          return;
        }
        _smbConfig.addAll(patch);
        final outCfg = Map<String, dynamic>.from(_smbConfig);
        if (isV27OrNewer) {
          outCfg.remove('enable_smb1');
          outCfg['minimum_protocol'] ??= 'SMB2';
        }
        replyOk(outCfg);
      case 'smb.status':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "smb.status" does not exist');
          return;
        }
        final infoLevel =
            params.isNotEmpty ? params.first.toString().toUpperCase() : 'ALL';
        if (infoLevel == 'LOCKS') {
          replyOk([
            {
              'service_path': '/mnt/tank/photos',
              'filename': '2026-Family-Trip.mp4',
              'uid': 1001,
              'username': 'family_member',
              'machine': '192.168.1.88',
              'share_mode': 'DENY_NONE',
            },
          ]);
        } else {
          replyOk([
            {
              'session_id': '4091201',
              'uid': 1001,
              'username': 'family_member',
              'hostname': '192.168.1.88',
              'remote_machine': 'MacBook-Pro',
              'session_dialect': 'SMB3_11',
              'encryption': {'cipher': 'AES-128-GCM', 'degree': 'full'},
              'share_connections': [
                {'service': 'photos', 'machine': '192.168.1.88'},
              ],
            },
          ]);
        }
      case 'nfs.config':
        replyOk(Map<String, dynamic>.from(_nfsConfig));
      case 'nfs.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _nfsConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_nfsConfig));
      case 'ftp.config':
        replyOk(Map<String, dynamic>.from(_ftpConfig));
      case 'ftp.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        final nextTls = patch['tls'] is bool
            ? patch['tls'] as bool
            : (_ftpConfig['tls'] as bool? ?? false);
        final nextCert = patch.containsKey('ssltls_certificate')
            ? patch['ssltls_certificate']
            : _ftpConfig['ssltls_certificate'];
        if (nextTls && nextCert == null) {
          replyErr(
            -32602,
            '[EINVAL] ftp_update.ssltls_certificate: Please provide a valid certificate id when TLS is enabled',
          );
          return;
        }
        _ftpConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_ftpConfig));
      case 'system.general.config':
        replyOk(Map<String, dynamic>.from(_systemGeneralConfig));
      case 'system.general.ui_certificate_choices':
        replyOk({
          for (final c in _certificates)
            c['id'].toString(): c['name'].toString(),
        });
      case 'system.general.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        if (patch['ui_certificate'] is num) {
          final targetId = (patch['ui_certificate'] as num).toInt();
          final found = _certificates
              .where((c) => c['id'] == targetId)
              .firstOrNull;
          if (found != null) {
            patch['ui_certificate'] = {
              'id': found['id'],
              'name': found['name'],
            };
          }
        }
        _systemGeneralConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_systemGeneralConfig));
      case 'system.general.timezone_choices':
        replyOk({
          'Asia/Shanghai': 'Asia/Shanghai',
          'Asia/Hong_Kong': 'Asia/Hong_Kong',
          'Asia/Tokyo': 'Asia/Tokyo',
          'Asia/Singapore': 'Asia/Singapore',
          'UTC': 'UTC',
          'America/New_York': 'America/New_York',
          'America/Los_Angeles': 'America/Los_Angeles',
          'Europe/London': 'Europe/London',
          'Europe/Berlin': 'Europe/Berlin',
        });
      case 'system.general.ui_restart':
        replyOk(true);
      case 'system.ntpserver.query':
        replyOk(List<Map<String, dynamic>>.from(_ntpServers));
      case 'system.ntpserver.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final created = {'id': _nextNtpId++, ...payload};
        _ntpServers.add(created);
        replyOk(created);
      case 'system.ntpserver.update':
        final nid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final n in _ntpServers) {
          if (n['id'] == nid) {
            n.addAll(patch);
            updated = n;
            break;
          }
        }
        replyOk(updated ?? true);
      case 'system.ntpserver.delete':
        final nid = (params.first as num).toInt();
        _ntpServers.removeWhere((n) => n['id'] == nid);
        replyOk(true);
      case 'core.get_methods':
        replyOk(
          _buildSimulatedMethodsSchema(
            socketReadOnly: simulateReadOnlyUser ||
                _downgradedReadOnlySockets.contains(socket),
          ),
        );
      case 'certificate.query':
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final select = opts['select'] is List
            ? (opts['select'] as List).map((e) => e.toString()).toSet()
            : null;
        final cloned = _cloneListOfMaps(_certificates);
        if (select != null && select.isNotEmpty) {
          replyOk(
            cloned
                .map(
                  (m) => Map<String, dynamic>.fromEntries(
                    m.entries.where((e) => select.contains(e.key)),
                  ),
                )
                .toList(),
          );
        } else {
          replyOk(cloned);
        }
      case 'certificate.get_instance':
        final cid = (params.first as num).toInt();
        final found = _certificates.where((c) => c['id'] == cid).firstOrNull;
        if (found == null) {
          replyErr(-32602, 'Certificate #$cid not found');
        } else {
          replyOk(Map<String, dynamic>.from(found));
        }
      case 'certificate.acme_server_choices':
        replyOk({
          'https://acme-v02.api.letsencrypt.org/directory':
              "Let's Encrypt Production Directory",
          'https://acme-staging-v02.api.letsencrypt.org/directory':
              "Let's Encrypt Staging Directory",
        });
      case 'certificate.create':
        final data = Map<String, dynamic>.from(params.first as Map);
        final cid = _nextCertId++;
        final createType = data['create_type']?.toString() ?? '';
        final lifetime = (data['lifetime'] as num?)?.toInt() ?? 825;
        final now = DateTime.now();
        final sanRaw = data['san'];
        final sanList = sanRaw is List
            ? sanRaw.map((e) => e.toString()).toList()
            : <String>['$hostname.local'];
        final isImported = createType == 'CERTIFICATE_CREATE_IMPORTED';
        final created = <String, dynamic>{
          'id': cid,
          'name': data['name']?.toString() ?? 'cert-$cid',
          'type': 1,
          'cert_type_existing': true,
          'issuer': createType == 'CERTIFICATE_CREATE_ACME'
              ? "Let's Encrypt"
              : 'self-signed',
          'common': data['common']?.toString() ??
              (isImported ? (data['name']?.toString() ?? sanList.first) : sanList.first),
          'SAN': sanList,
          'from': now.toUtc().toIso8601String(),
          'until': now.add(Duration(days: lifetime)).toUtc().toIso8601String(),
          'acme': createType == 'CERTIFICATE_CREATE_ACME'
              ? {'uri': data['acme_directory_uri']?.toString() ?? ''}
              : null,
          'key_length': (data['key_length'] as num?)?.toInt() ??
              (isImported ? 256 : 2048),
          'key_type': data['key_type']?.toString() ??
              (isImported ? 'EC' : 'RSA'),
        };
        _certificates.add(created);
        replyOk(Map<String, dynamic>.from(created));
      case 'certificate.update':
        final cid = (params[0] as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final c in _certificates) {
          if (c['id'] == cid) {
            c.addAll(patch);
            updated = Map<String, dynamic>.from(c);
          }
        }
        replyOk(updated ?? true);
      case 'certificate.delete':
        final cid = (params.first as num).toInt();
        final activeCert = _systemGeneralConfig['ui_certificate'];
        final activeId = activeCert is Map ? (activeCert['id'] as num?)?.toInt() : null;
        if (activeId == cid) {
          replyErr(-32000, 'Cannot delete active WebUI TLS certificate.');
        } else {
          _certificates.removeWhere((c) => c['id'] == cid);
          replyOk(true);
        }
      case 'acme.dns.authenticator.query':
        replyOk(_cloneListOfMaps(_acmeAuthenticators));
      case 'acme.dns.authenticator.authenticator_schemas':
        replyOk([
          {
            'key': 'cloudflare',
            'title': 'Cloudflare',
            'schema': ['cloudflare_email', 'api_key', 'api_token'],
          },
          {
            'key': 'route53',
            'title': 'AWS Route53',
            'schema': ['access_key_id', 'secret_access_key'],
          },
          {
            'key': 'ovh',
            'title': 'OVH',
            'schema': ['application_key', 'application_secret', 'consumer_key'],
          },
        ]);
      case 'acme.dns.authenticator.create':
        final data = Map<String, dynamic>.from(params.first as Map);
        final aid = _nextAcmeId++;
        final attrs = data['attributes'] is Map
            ? Map<String, dynamic>.from(data['attributes'] as Map)
            : <String, dynamic>{};
        final authType = attrs['authenticator']?.toString() ??
            data['authenticator']?.toString() ??
            'cloudflare';
        final item = <String, dynamic>{
          'id': aid,
          'name': data['name']?.toString() ?? 'acme-$aid',
          'attributes': {'authenticator': authType, ...attrs},
        };
        _acmeAuthenticators.add(item);
        replyOk(Map<String, dynamic>.from(item));
      case 'acme.dns.authenticator.update':
        final aid = (params[0] as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updated;
        for (final a in _acmeAuthenticators) {
          if (a['id'] == aid) {
            a.addAll(patch);
            updated = Map<String, dynamic>.from(a);
          }
        }
        replyOk(updated ?? true);
      case 'acme.dns.authenticator.delete':
        final aid = (params.first as num).toInt();
        _acmeAuthenticators.removeWhere((a) => a['id'] == aid);
        replyOk(true);
      case 'interface.query':
        replyOk(_cloneListOfMaps(_stagedInterfaces));
      case 'interface.choices':
        replyOk({
          for (final nic in _stagedInterfaces)
            nic['name'].toString(): nic['name'].toString(),
        });
      case 'interface.bridge_members_choices':
        replyOk({
          for (final nic in _stagedInterfaces.where((n) => n['type'] == 'PHYSICAL'))
            nic['name'].toString(): nic['name'].toString(),
        });
      case 'interface.websocket_interface':
        replyOk('enp1s0');
      case 'interface.websocket_local_ip':
        replyOk('192.168.1.50');
      case 'interface.has_pending_changes':
        replyOk(_hasPendingNetworkChanges);
      case 'interface.checkin_waiting':
        if (_networkCheckinDeadline == null) {
          replyOk(null);
        } else {
          final rem = _networkCheckinDeadline!
                  .difference(DateTime.now())
                  .inMilliseconds /
              1000.0;
          if (rem <= 0) {
            _stagedInterfaces = _cloneListOfMaps(_committedInterfaces);
            _hasPendingNetworkChanges = false;
            _networkCheckinDeadline = null;
            replyOk(null);
          } else {
            replyOk(rem);
          }
        }
      case 'interface.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final name = payload['name']?.toString() ?? 'br0';
        final createdNic = {
          'id': name,
          'name': name,
          'type': payload['type']?.toString() ?? 'BRIDGE',
          'description': payload['description']?.toString() ?? '',
          'ipv4_dhcp': payload['ipv4_dhcp'] as bool? ?? false,
          'ipv6_auto': payload['ipv6_auto'] as bool? ?? false,
          'mtu': (payload['mtu'] as num?)?.toInt() ?? 1500,
          'aliases': payload['aliases'] ?? <Map<String, dynamic>>[],
          'bridge_members': payload['bridge_members'] ?? <String>[],
          'state': {
            'link_state': 'LINK_STATE_UP',
            'active_media_subtype': 'Bridge',
            'aliases': payload['aliases'] ?? <Map<String, dynamic>>[],
          },
        };
        _stagedInterfaces.add(createdNic);
        _hasPendingNetworkChanges = true;
        replyOk(createdNic);
      case 'interface.update':
        final nicId = params.first.toString();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedNic;
        for (final n in _stagedInterfaces) {
          if (n['id'] == nicId || n['name'] == nicId) {
            n.addAll(patch);
            if (patch.containsKey('aliases') && n['state'] is Map) {
              (n['state'] as Map)['aliases'] = patch['aliases'];
            }
            updatedNic = n;
            break;
          }
        }
        _hasPendingNetworkChanges = true;
        replyOk(updatedNic ?? true);
      case 'interface.delete':
        final nicId = params.first.toString();
        _stagedInterfaces.removeWhere((n) => n['id'] == nicId || n['name'] == nicId);
        _hasPendingNetworkChanges = true;
        replyOk(nicId);
      case 'interface.commit':
        final opts = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : const <String, dynamic>{};
        final rollback = opts['rollback'] as bool? ?? true;
        final timeoutSec = (opts['checkin_timeout'] as num?)?.toInt() ?? 60;
        if (rollback) {
          _networkCheckinDeadline =
              DateTime.now().add(Duration(seconds: timeoutSec));
        } else {
          _committedInterfaces = _cloneListOfMaps(_stagedInterfaces);
          _hasPendingNetworkChanges = false;
          _networkCheckinDeadline = null;
        }
        replyOk(null);
      case 'interface.checkin':
        _committedInterfaces = _cloneListOfMaps(_stagedInterfaces);
        _hasPendingNetworkChanges = false;
        _networkCheckinDeadline = null;
        replyOk(null);
      case 'interface.rollback':
        _stagedInterfaces = _cloneListOfMaps(_committedInterfaces);
        _hasPendingNetworkChanges = false;
        _networkCheckinDeadline = null;
        replyOk(null);
      case 'network.configuration.config':
        replyOk(Map<String, dynamic>.from(_networkGlobalConfig));
      case 'network.configuration.update':
        final patch = Map<String, dynamic>.from(params.first as Map);
        _networkGlobalConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_networkGlobalConfig));
      case 'network.general.summary':
        replyOk({
          'ips': {
            'enp1s0': {'IPV4': ['192.168.1.50/24']},
          },
          'default_routes': [_networkGlobalConfig['ipv4gateway'] ?? '192.168.1.1'],
          'nameservers': [
            if ((_networkGlobalConfig['nameserver1']?.toString() ?? '').isNotEmpty)
              _networkGlobalConfig['nameserver1'],
            if ((_networkGlobalConfig['nameserver2']?.toString() ?? '').isNotEmpty)
              _networkGlobalConfig['nameserver2'],
          ],
        });
      case 'staticroute.query':
        replyOk(List<Map<String, dynamic>>.from(_staticRoutes));
      case 'staticroute.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final createdRoute = {'id': _nextRouteId++, ...payload};
        _staticRoutes.add(createdRoute);
        replyOk(createdRoute);
      case 'staticroute.update':
        final rid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedRoute;
        for (final r in _staticRoutes) {
          if (r['id'] == rid) {
            r.addAll(patch);
            updatedRoute = r;
            break;
          }
        }
        replyOk(updatedRoute ?? true);
      case 'staticroute.delete':
        final rid = (params.first as num).toInt();
        _staticRoutes.removeWhere((r) => r['id'] == rid);
        replyOk(true);
      case 'cronjob.query':
        replyOk(List<Map<String, dynamic>>.from(_cronJobs));
      case 'cronjob.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final createdCron = {'id': _nextCronId++, ...payload};
        _cronJobs.add(createdCron);
        replyOk(createdCron);
      case 'cronjob.update':
        final cid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedCron;
        for (final c in _cronJobs) {
          if (c['id'] == cid) {
            c.addAll(patch);
            updatedCron = c;
            break;
          }
        }
        replyOk(updatedCron ?? true);
      case 'cronjob.delete':
        final cid = (params.first as num).toInt();
        _cronJobs.removeWhere((c) => c['id'] == cid);
        replyOk(true);
      case 'cronjob.run':
        final cid = (params.first as num).toInt();
        final cj = _nextJobId++;
        _jobs[cj] = {
          'id': cj,
          'method': 'cronjob.run',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Cron job #$cid completed.'},
          'result': null,
          'error': null,
        };
        replyOk(cj);
      case 'initshutdownscript.query':
        replyOk(List<Map<String, dynamic>>.from(_initScripts));
      case 'initshutdownscript.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final createdInit = {'id': _nextInitScriptId++, ...payload};
        _initScripts.add(createdInit);
        replyOk(createdInit);
      case 'initshutdownscript.update':
        final sid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedInit;
        for (final s in _initScripts) {
          if (s['id'] == sid) {
            s.addAll(patch);
            updatedInit = s;
            break;
          }
        }
        replyOk(updatedInit ?? true);
      case 'initshutdownscript.delete':
        final sid = (params.first as num).toInt();
        _initScripts.removeWhere((s) => s['id'] == sid);
        replyOk(true);
      case 'boot.environment.query':
        replyOk(List<Map<String, dynamic>>.from(_bootEnvs));
      case 'boot.environment.activate':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final targetId = arg['id']?.toString() ?? '';
        for (final b in _bootEnvs) {
          b['activated'] = (b['id'] == targetId);
        }
        replyOk(true);
      case 'boot.environment.keep':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final targetId = arg['id']?.toString() ?? '';
        final val = arg['value'] == true;
        for (final b in _bootEnvs) {
          if (b['id'] == targetId) b['keep'] = val;
        }
        replyOk(true);
      case 'boot.environment.clone':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final targetName = arg['target']?.toString() ?? 'boot-clone';
        _bootEnvs.add({
          'id': targetName,
          'realname': targetName,
          'active': false,
          'activated': false,
          'keep': false,
          'rawspace': 104857600,
          'created': {r'$date': DateTime.now().millisecondsSinceEpoch},
          'can_activate': true,
        });
        replyOk(true);
      case 'boot.environment.destroy':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final targetId = arg['id']?.toString() ?? '';
        _bootEnvs.removeWhere(
          (b) =>
              b['id'] == targetId &&
              b['active'] != true &&
              b['activated'] != true &&
              b['keep'] != true,
        );
        replyOk(true);
      case 'boot.get_state':
        replyOk({
          'name': 'boot-pool',
          'status': 'ONLINE',
          'healthy': true,
          'size': 256060514304,
          'groups': {
            'data': [
              {
                'type': 'DISK',
                'children': [
                  {'disk': 'nvme0n1p3'},
                ],
              },
            ],
          },
        });
      case 'boot.scrub':
        final bsJob = _nextJobId++;
        _jobs[bsJob] = {
          'id': bsJob,
          'method': 'boot.scrub',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'boot-pool scrub finished.'},
          'result': null,
          'error': null,
        };
        replyOk(bsJob);
      case 'sharing.nfs.query':
        replyOk(List<Map<String, dynamic>>.from(_nfsShares));
      case 'sharing.nfs.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final created = {'id': _nextNfsId++, ...payload};
        _nfsShares.add(created);
        replyOk(created);
      case 'sharing.nfs.update':
        final nid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedNfs;
        for (final n in _nfsShares) {
          if (n['id'] == nid) {
            n.addAll(patch);
            updatedNfs = n;
            break;
          }
        }
        replyOk(updatedNfs ?? true);
      case 'sharing.nfs.delete':
        final nid = (params.first as num).toInt();
        _nfsShares.removeWhere((n) => n['id'] == nid);
        replyOk(true);
      case 'iscsi.target.query':
        replyOk([
          {'id': 1, 'name': 'iqn.2026-01.org.truenas.ctl:pve-vmstore'},
        ]);
      case 'iscsi.extent.query':
        replyOk([
          {'id': 1, 'name': 'vm-zvol-extent-01', 'type': 'DISK'},
        ]);
      case 'iscsi.global.sessions':
        replyOk([
          {
            'initiator': 'iqn.1993-08.org.debian:01:proxmox-node01',
            'initiator_addr': '192.168.1.20',
            'target': 'iqn.2026-01.org.truenas.ctl:pve-vmstore',
          },
        ]);
      case 'nvmet.subsys.query':
        replyOk([
          {'id': 1, 'name': 'nvme-fast-scratch', 'subnqn': 'nqn.2026-01.org.truenas:nvme-fast'},
        ]);
      case 'nvmet.namespace.query':
        replyOk([
          {'id': 1, 'device_path': 'zvol/pro-vault/nvme-scratch'},
        ]);
      case 'nvmet.global.sessions':
        replyOk(const <Map<String, dynamic>>[]);
      case 'group.query':
        replyOk(List<Map<String, dynamic>>.from(_groups));
      case 'group.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final gid = (payload['gid'] as num?)?.toInt() ?? _nextGid++;
        final created = {
          'id': _nextGroupId++,
          'gid': gid,
          'group': payload['name']?.toString() ?? 'group',
          'builtin': false,
          'smb': payload['smb'] as bool? ?? false,
          'users': payload['users'] is List ? payload['users'] : <int>[],
          'roles': <String>[],
        };
        _groups.add(created);
        replyOk(created['id']);
      case 'group.update':
        final grpId = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        for (final g in _groups) {
          if (g['id'] == grpId) {
            if (patch.containsKey('name')) g['group'] = patch['name'];
            if (patch.containsKey('smb')) g['smb'] = patch['smb'];
            if (patch.containsKey('users')) g['users'] = patch['users'];
          }
        }
        replyOk(grpId);
      case 'group.delete':
        final grpId = (params.first as num).toInt();
        _groups.removeWhere((g) => g['id'] == grpId && g['builtin'] != true);
        replyOk(true);
      case 'pool.import_find':
        final findJob = _nextJobId++;
        _jobs[findJob] = {
          'id': findJob,
          'method': 'pool.import_find',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Scanned importable pools'},
          'result': List<Map<String, dynamic>>.from(_importablePools),
          'error': null,
        };
        replyOk(findJob);
      case 'pool.import_pool':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final guid = arg['guid']?.toString() ?? '';
        final found = _importablePools.cast<Map<String, dynamic>?>().firstWhere(
              (p) => p != null && p['guid'] == guid,
              orElse: () => null,
            );
        if (found != null) {
          _importablePools.removeWhere((p) => p['guid'] == guid);
          final importedId = _nextPoolId++;
          _pools.add({
            'id': importedId,
            'name': found['name'],
            'status': 'ONLINE',
            'healthy': true,
            'size': 4000000000000,
            'allocated': 1200000000000,
            'free': 2800000000000,
            'topology': {
              'data': [
                {
                  'guid': 'vdev-imported-$importedId',
                  'type': 'MIRROR',
                  'status': 'ONLINE',
                  'children': [
                    {'guid': 'guid-imp-1', 'name': 'sdi1', 'status': 'ONLINE', 'disk': 'sdi'},
                    {'guid': 'guid-imp-2', 'name': 'sdj1', 'status': 'ONLINE', 'disk': 'sdj'},
                  ],
                },
              ],
              'special': [],
              'dedup': [],
              'cache': [],
              'log': [],
              'spare': [],
            },
            'autotrim': {'value': 'off'},
          });
          _poolUpgradedState[importedId] = false;
        }
        final impJob = _nextJobId++;
        _jobs[impJob] = {
          'id': impJob,
          'method': 'pool.import_pool',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Imported pool cleanly.'},
          'result': true,
          'error': null,
        };
        replyOk(impJob);
      case 'pool.expand':
        final pid = (params.first as num).toInt();
        for (final p in _pools) {
          if (p['id'] == pid) {
            p['size'] = ((p['size'] as num?)?.toInt() ?? 0) + 2000000000000;
            p['free'] = ((p['free'] as num?)?.toInt() ?? 0) + 2000000000000;
          }
        }
        final expJob = _nextJobId++;
        _jobs[expJob] = {
          'id': expJob,
          'method': 'pool.expand',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Expanded pool #$pid capacity.'},
          'result': true,
          'error': null,
        };
        replyOk(expJob);
      case 'pool.attach':
        final pid = (params.first as num).toInt();
        final opts = Map<String, dynamic>.from(params[1] as Map);
        final vdevGuid = opts['target_vdev']?.toString() ?? '';
        final newDisk = opts['new_disk']?.toString() ?? '';
        for (final p in _pools) {
          if (p['id'] == pid) {
            final dataVdevs = ((p['topology'] as Map)['data'] as List);
            for (final v in dataVdevs) {
              if (v['guid'] == vdevGuid || dataVdevs.length == 1) {
                v['type'] = 'MIRROR';
                final ch = (v['children'] as List);
                ch.add({
                  'guid': 'guid-attached-$newDisk',
                  'name': '${newDisk}p1',
                  'status': 'ONLINE',
                  'disk': newDisk,
                });
                break;
              }
            }
            for (final d in _disks) {
              if (d['name'] == newDisk) d['pool'] = p['name'];
            }
          }
        }
        final attJob = _nextJobId++;
        _jobs[attJob] = {
          'id': attJob,
          'method': 'pool.attach',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Attached $newDisk to pool #$pid.'},
          'result': true,
          'error': null,
        };
        replyOk(attJob);
      case 'pool.export':
        final pid = (params.first as num).toInt();
        final opts = params.length > 1 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final destroy = opts['destroy'] == true;
        final exported = _pools.cast<Map<String, dynamic>?>().firstWhere(
              (p) => p != null && p['id'] == pid,
              orElse: () => null,
            );
        if (exported != null) {
          _pools.removeWhere((p) => p['id'] == pid);
          if (!destroy) {
            _importablePools.add({
              'guid': 'exported-pool-$pid',
              'name': exported['name'],
              'status': 'ONLINE',
              'hostname': hostname,
              'vdev_summary': 'Exported ZFS Pool',
            });
          }
        }
        final expOutJob = _nextJobId++;
        _jobs[expOutJob] = {
          'id': expOutJob,
          'method': 'pool.export',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Exported pool #$pid.'},
          'result': true,
          'error': null,
        };
        replyOk(expOutJob);
      case 'pool.is_upgraded':
        final pid = (params.first as num).toInt();
        replyOk(_poolUpgradedState[pid] ?? true);
      case 'pool.upgrade':
        final pid = (params.first as num).toInt();
        _poolUpgradedState[pid] = true;
        replyOk(true);
      case 'pool.snapshot.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final ds = payload['dataset'].toString();
        final name = payload['name'].toString();
        final snap = {
          'id': '$ds@$name',
          'dataset': ds,
          'snapshot_name': name,
          'properties': {
            'used': {'parsed': 0},
            'referenced': {'parsed': 2400000000000},
            'creation': {
              'parsed': {r'$date': DateTime.now().millisecondsSinceEpoch},
            },
          },
        };
        _snapshots.insert(0, snap);
        replyOk(snap);
      case 'pool.snapshot.clone':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final dst = payload['dataset_dst'].toString();
        final poolName = dst.split('/').first;
        _datasets.add({
          'id': dst,
          'name': dst,
          'pool': poolName,
          'mountpoint': '/mnt/$dst',
          'comments': {'value': '[PoolDeck] Restored snapshot clone'},
          'used': {'parsed': 1024},
          'available': {'parsed': 15360000000000},
          'acltype': {'value': 'NFSV4'},
          'aclmode': {'value': 'RESTRICTED'},
          'encrypted': false,
        });
        replyOk(true);
      case 'pool.snapshot.rollback':
        replyOk(null);
      case 'pool.snapshot.delete':
        final snapId = params.isNotEmpty ? params.first.toString() : '';
        final beforeLen = _snapshots.length;
        _snapshots.removeWhere((s) => s['id']?.toString() == snapId);
        if (_snapshots.length == beforeLen) {
          replyErr(2, 'Snapshot "$snapId" does not exist');
        } else {
          replyOk(true);
        }
      case 'pool.offline':
        final poolId = (params.first as num).toInt();
        final label = (params[1] as Map)['label'].toString();
        for (final p in _pools) {
          if (p['id'] == poolId) {
            final vdevs = (p['topology'] as Map)['data'] as List;
            for (final v in vdevs) {
              for (final ch in (v['children'] as List)) {
                if (ch['guid'] == label || ch['name'] == label) {
                  ch['status'] = 'OFFLINE';
                  p['status'] = 'DEGRADED';
                  p['healthy'] = false;
                }
              }
            }
          }
        }
        replyOk(null);
      case 'pool.replace':
        final poolId = (params.first as num).toInt();
        final opts = Map<String, dynamic>.from(params[1] as Map);
        final label = opts['label'].toString();
        final newDiskRef = opts['disk'].toString();
        final matchedDisk = _disks.cast<Map<String, dynamic>?>().firstWhere(
              (d) =>
                  d != null &&
                  (d['identifier'] == newDiskRef || d['name'] == newDiskRef),
              orElse: () => null,
            );
        final newDiskName = matchedDisk?['name']?.toString() ?? newDiskRef;
        for (final p in _pools) {
          if (p['id'] == poolId) {
            final vdevs = (p['topology'] as Map)['data'] as List;
            for (final v in vdevs) {
              v['status'] = 'ONLINE';
              for (final ch in (v['children'] as List)) {
                if (ch['guid'] == label || ch['name'] == label) {
                  ch['status'] = 'ONLINE';
                  ch['disk'] = newDiskName;
                  ch['unavail_disk'] = null;
                }
              }
            }
            p['status'] = 'ONLINE';
            p['healthy'] = true;
            if (matchedDisk != null) {
              matchedDisk['pool'] = p['name'];
            }
          }
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'pool.replace',
          'state': 'RUNNING',
          'progress': {
            'percent': 30,
            'description':
                'Partitioning replacement drive $newDiskName and starting ZFS resilver...',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
        _simulateJobLifecycle(
          jobId,
          method: 'pool.replace',
          midDesc: 'Rebuilding redundant blocks onto $newDiskName...',
          doneDesc: 'Drive replacement complete — pool is ONLINE and healthy!',
        );
      case 'docker.config':
        replyOk({
          'id': 1,
          'enable_image_updates': true,
          'pool': _dockerPool,
          'dataset': _dockerPool != null ? '$_dockerPool/ix-apps' : null,
          'nvidia': false,
        });
      case 'docker.status':
        replyOk({
          'status': _dockerPool != null ? 'RUNNING' : 'UNCONFIGURED',
          'description': _dockerPool != null
              ? 'Docker service is running'
              : 'Application(s) are not configured',
        });
      case 'docker.update':
        final payload = Map<String, dynamic>.from(params.first as Map);
        _dockerPool = payload['pool']?.toString();
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'docker.update',
          'state': 'RUNNING',
          'progress': {
            'percent': 35,
            'description': 'Initializing Docker Apps engine on "$_dockerPool"...',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
        _simulateJobLifecycle(
          jobId,
          method: 'docker.update',
          midDesc: 'Starting container runtime...',
          doneDesc: 'Docker Apps engine is ready on "$_dockerPool".',
        );
      case 'app.query':
        replyOk(List<Map<String, dynamic>>.from(_apps));
      case 'app.used_ports':
        final used = <Map<String, dynamic>>[];
        for (final app in _apps) {
          final aw = app['active_workloads'];
          if (aw is Map && aw['used_ports'] is List) {
            for (final up in aw['used_ports'] as List) {
              if (up is Map && up['host_ports'] is List) {
                for (final hp in up['host_ports'] as List) {
                  if (hp is Map && hp['host_port'] is num) {
                    used.add({'port': hp['host_port']});
                  }
                }
              }
            }
          }
        }
        replyOk(used);
      case 'app.categories':
        replyOk(['media', 'storage', 'networking', 'productivity', 'utilities']);
      case 'app.available':
        final installedCatalogNames = _apps
            .map((a) => (a['metadata'] is Map ? (a['metadata'] as Map)['name'] : null) ?? a['name'])
            .map((e) => e.toString())
            .toSet();
        replyOk(_buildDemoCatalogApps(installedCatalogNames));
      case 'catalog.get_app_details':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final train = opts['train']?.toString() ?? 'stable';
        replyOk(_buildDemoCatalogDetails(appName, train: train));
      case 'catalog.sync':
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'catalog.sync',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Official TrueNAS catalog synced.'},
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.gpu_choices':
        replyOk(<String, dynamic>{});
      case 'app.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final appName = payload['app_name'].toString();
        final isCustom = payload['custom_app'] as bool? ?? true;
        final List<int> hostPorts = [];
        final List<String> images = [];
        String humanVersion = 'custom-compose';
        String? catalogAppName;
        String? train;

        if (!isCustom) {
          catalogAppName = payload['catalog_app']?.toString() ?? appName;
          train = payload['train']?.toString() ?? 'stable';
          final values = payload['values'] is Map
              ? Map<String, dynamic>.from(payload['values'] as Map)
              : const <String, dynamic>{};
          final net = values['network'];
          if (net is Map) {
            for (final v in net.values) {
              if (v is Map && v['port_number'] is num) {
                hostPorts.add((v['port_number'] as num).toInt());
              }
            }
          }
          humanVersion = switch (catalogAppName) {
            'jellyfin' => '10.10.7_1.3.27',
            'qbittorrent' => '5.3.1_1.4.25',
            'immich' => 'v1.132.3_1.14.78',
            _ => '1.2.0',
          };
          images.add('$catalogAppName/$catalogAppName:official');
          _appRollbackVersions[appName] = ['1.1.0', '1.0.5'];
        } else {
          final yaml = payload['custom_compose_config_string']?.toString() ?? '';
          final portMatches =
              RegExp(r'["\x27]?(\d{2,5}):\d{2,5}["\x27]?').allMatches(yaml);
          hostPorts.addAll(
            portMatches.map((m) => int.tryParse(m.group(1) ?? '')).whereType<int>(),
          );
          final imageMatches = RegExp(r'image:\s*([^\s#]+)').allMatches(yaml);
          images.addAll(
            imageMatches
                .map((m) => m.group(1)?.trim() ?? '')
                .where((s) => s.isNotEmpty),
          );
        }

        final primaryPort = hostPorts.isNotEmpty ? hostPorts.first : null;
        _apps.removeWhere((a) => a['name'] == appName);
        final appRecord = <String, dynamic>{
          'id': appName,
          'name': appName,
          'state': 'RUNNING',
          'custom_app': isCustom,
          'human_version': humanVersion,
          'upgrade_available': !isCustom,
          if (!isCustom)
            'metadata': {
              'name': catalogAppName,
              'train': train,
              'icon': '',
            },
          'portals': primaryPort != null
              ? {'Web UI': 'http://127.0.0.1:$primaryPort'}
              : const <String, String>{},
          'active_workloads': {
            'container_details': images.map((img) => {'image': img}).toList(),
            'used_ports': [
              {
                'host_ports': hostPorts.map((p) => {'host_port': p}).toList(),
              },
            ],
          },
        };
        _apps.add(appRecord);
        _appConfigs[appName] = isCustom
            ? <String, dynamic>{
                'custom_compose_config_string':
                    payload['custom_compose_config_string']?.toString() ?? '',
              }
            : Map<String, dynamic>.from(
                payload['values'] is Map
                    ? payload['values'] as Map
                    : const <String, dynamic>{},
              );
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.create',
          'state': 'RUNNING',
          'progress': {
            'percent': 30,
            'description': 'Pulling container image for "$appName"...',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
        _simulateJobLifecycle(
          jobId,
          method: 'app.create',
          midDesc: isCustom
              ? 'Starting Docker Compose stack "$appName"...'
              : 'Deploying official TrueNAS app "$appName"...',
          doneDesc: 'App "$appName" is running!',
          result: appRecord,
        );
      case 'app.upgrade_summary':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final existing = _apps.cast<Map<String, dynamic>?>().firstWhere(
              (a) => a != null && a['name'] == appName,
              orElse: () => null,
            );
        final curVer = existing?['human_version']?.toString() ?? '1.0.0';
        replyOk({
          'latest_version': '1.9.0',
          'latest_human_version': '$curVer -> 1.9.0',
          'upgrade_version': '1.9.0',
          'upgrade_human_version': '1.9.0',
          'changelog':
              'Upstream security updates, performance fixes, and dependency refreshes.',
          'available_versions_for_upgrade': [
            {'version': '1.9.0', 'human_version': '1.9.0'},
          ],
        });
      case 'app.rollback_versions':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        replyOk(List<String>.from(_appRollbackVersions[appName] ?? const <String>[]));
      case 'app.rollback':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final targetVer = opts['app_version']?.toString() ?? '1.0.0';
        for (final app in _apps) {
          if (app['name'] == appName) {
            app['human_version'] = targetVer;
            app['upgrade_available'] = true;
            app['state'] = 'RUNNING';
          }
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.rollback',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Rolled back "$appName" to $targetVer.',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.convert_to_custom':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        for (final app in _apps) {
          if (app['name'] == appName) {
            app['custom_app'] = true;
            app['upgrade_available'] = false;
            app['human_version'] = 'custom-compose';
            _appConfigs[appName] = <String, dynamic>{
              'custom_compose_config_string':
                  'services:\n  $appName:\n    image: $appName/$appName:1.0\n    restart: unless-stopped\n',
            };
          }
        }
        _appRollbackVersions.remove(appName);
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.convert_to_custom',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Converted "$appName" to Custom Compose.',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.outdated_docker_images':
        // Match real TrueNAS 25.10 requirement: app_name argument is required!
        if (params.isEmpty || params.first.toString().trim().isEmpty) {
          replyErr(-32602, '[EINVAL] app_name: Field required');
          return;
        }
        final appName = params.first.toString();
        if (_upToDateImageApps.contains(appName)) {
          replyOk(<String, dynamic>{});
          return;
        }
        final existing = _apps.cast<Map<String, dynamic>?>().firstWhere(
              (a) => a != null && a['name'] == appName,
              orElse: () => null,
            );
        final out = <String, dynamic>{};
        if (existing != null && existing['custom_app'] == true) {
          final aw = existing['active_workloads'];
          if (aw is Map && aw['container_details'] is List) {
            for (final c in (aw['container_details'] as List).whereType<Map>()) {
              final img = c['image']?.toString() ?? '';
              if (img.isNotEmpty) {
                out[img] = true;
              }
            }
          }
        }
        replyOk(out);
      case 'app.pull_images':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        _upToDateImageApps.add(appName);
        for (final app in _apps) {
          if (app['name'] == appName) app['state'] = 'RUNNING';
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.pull_images',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Pulled latest container images for "$appName".',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.start':
        final appName = params.first.toString();
        for (final app in _apps) {
          if (app['name'] == appName) app['state'] = 'RUNNING';
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.start',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Started "$appName".'},
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.stop':
        final appName = params.first.toString();
        for (final app in _apps) {
          if (app['name'] == appName) app['state'] = 'STOPPED';
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.stop',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Stopped "$appName".'},
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.config':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final existing = _appConfigs[appName];
        if (existing != null) {
          replyOk(Map<String, dynamic>.from(existing));
        } else {
          final found = _apps.where((a) => a['name'] == appName).firstOrNull;
          final isCustom = found?['custom_app'] as bool? ?? false;
          if (isCustom) {
            replyOk(<String, dynamic>{
              'custom_compose_config_string':
                  'services:\n  $appName:\n    image: nginx:1.27-alpine\n    restart: unless-stopped\n    ports:\n      - "18080:80"\n',
            });
          } else {
            replyOk(<String, dynamic>{
              'TZ': 'Asia/Shanghai',
              'network': {'web_port': 8096},
              'storage': {
                'config': {'type': 'ix_volume'},
                'additional_storage': [
                  {'type': 'host_path', 'mount_path': '/media', 'host_path': '/mnt/tank/photos'},
                ],
              },
              'resources': {'limits': {'cpus': 2, 'memory': 2048}},
            });
          }
        }
      case 'app.update':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final updatePayload = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final nextYaml =
            updatePayload['custom_compose_config_string']?.toString();
        if (nextYaml != null && nextYaml.trim().isNotEmpty) {
          _appConfigs[appName] = <String, dynamic>{
            'custom_compose_config_string': nextYaml,
          };
          final portMatches =
              RegExp(r'["\x27]?(\d{2,5}):\d{2,5}["\x27]?').allMatches(nextYaml);
          final hostPorts = portMatches
              .map((m) => int.tryParse(m.group(1) ?? ''))
              .whereType<int>()
              .toList();
          final imageMatches = RegExp(r'image:\s*([^\s#]+)').allMatches(nextYaml);
          final images = imageMatches
              .map((m) => m.group(1)?.trim() ?? '')
              .where((s) => s.isNotEmpty)
              .toList();
          for (final app in _apps) {
            if (app['name'] == appName) {
              app['state'] = 'RUNNING';
              app['active_workloads'] = {
                'container_details': images.map((img) => {'image': img}).toList(),
                'used_ports': [
                  {
                    'host_ports':
                        hostPorts.map((p) => {'host_port': p}).toList(),
                  },
                ],
              };
            }
          }
        } else if (updatePayload['values'] is Map) {
          _appConfigs[appName] =
              Map<String, dynamic>.from(updatePayload['values'] as Map);
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.update',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Updated configuration for "$appName".',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.redeploy':
        final appName = params.first.toString();
        for (final app in _apps) {
          if (app['name'] == appName) app['state'] = 'RUNNING';
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.redeploy',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Restarted "$appName".'},
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.upgrade':
        final appName = params.first.toString();
        for (final app in _apps) {
          if (app['name'] == appName) {
            app['upgrade_available'] = false;
            app['state'] = 'RUNNING';
          }
        }
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.upgrade',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Upgraded "$appName".'},
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'app.upgrade_bulk':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "app.upgrade_bulk" does not exist');
          return;
        }
        final reqApps = params.isNotEmpty && params.first is List
            ? params.first as List
            : const [];
        final upgradedNames = <String>[];
        final results = <Map<String, dynamic>>[];
        for (final entry in reqApps) {
          if (entry is! Map) continue;
          final name = entry['app_name']?.toString() ?? '';
          if (name.isEmpty) continue;
          upgradedNames.add(name);
          Map<String, dynamic>? matched;
          for (final app in _apps) {
            if (app['name'] == name) {
              app['upgrade_available'] = false;
              app['state'] = 'RUNNING';
              matched = Map<String, dynamic>.from(app);
            }
          }
          results.add({
            'app_name': name,
            'error': null,
            'result': matched,
          });
        }
        lastBulkUpgradeCount = upgradedNames.length;
        final bulkJobId = _nextJobId++;
        _jobs[bulkJobId] = {
          'id': bulkJobId,
          'method': 'app.upgrade_bulk',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Upgraded ${upgradedNames.length} app(s).',
          },
          'result': results,
          'error': null,
        };
        replyOk(bulkJobId);
      case 'app.container_ids':
        // Match real TrueNAS 25.10 wire shape: JSON Map keyed by container ID.
        final appName = params.isNotEmpty ? params.first.toString() : 'app';
        final cid = 'ix-$appName-$appName-1';
        replyOk({
          cid: {
            'id': cid,
            'service_name': appName,
            'state': 'running',
          },
        });
      case 'reporting.graphs':
        // Match real TrueNAS 25.10 wire shape: vertical_label + multi-NIC list.
        replyOk([
          {'name': 'cpu', 'vertical_label': '%CPU', 'identifiers': null},
          {'name': 'memory', 'vertical_label': 'Bytes', 'identifiers': null},
          {'name': 'arcsize', 'vertical_label': 'bytes', 'identifiers': null},
          {
            'name': 'interface',
            'vertical_label': 'Kilobits/s',
            'identifiers': ['enp0s5', 'enp1s0'],
          },
        ]);
      case 'filesystem.stat':
        final target = params.isNotEmpty ? params.first.toString().trim() : '';
        if (_demoFiles.containsKey(target)) {
          final bytes = _demoFiles[target]!;
          replyOk({
            'realpath': target,
            'type': 'FILE',
            'size': bytes.length,
            'mtime': DateTime.now().millisecondsSinceEpoch / 1000.0,
            'user': 'root',
            'group': 'root',
            'acl': true,
          });
        } else if (_demoDirs.contains(target) ||
            _datasets.any((d) => d['mountpoint'] == target)) {
          replyOk({
            'realpath': target,
            'type': 'DIRECTORY',
            'size': 4096,
            'mtime': DateTime.now().millisecondsSinceEpoch / 1000.0,
            'user': 'root',
            'group': 'root',
            'acl': true,
          });
        } else {
          replyErr(-32001, '[ENOENT] Path not found: $target');
        }
      case 'filesystem.mkdir':
        if (simulateReadOnlyUser) {
          replyErr(-32001, '[EACCES] Read-only user cannot create directories.');
          return;
        }
        // Match real TrueNAS 25.10 wire contract: first arg MUST be a Map
        // `{'path': '/mnt/...', 'options': {'raise_chmod_error': false}}`.
        if (params.isEmpty || params.first is! Map) {
          replyErr(
            -32602,
            '[EINVAL] filesystem.mkdir expects a dict {"path": ..., "options": ...}',
          );
          return;
        }
        final arg = Map<String, dynamic>.from(params.first as Map);
        final dirPath = arg['path']?.toString().trim() ?? '';
        if (!DatasetWritePolicy.isSafeMntPath(dirPath)) {
          replyErr(-32602, '[EINVAL] Directory must stay inside /mnt/');
          return;
        }
        _demoDirs.add(dirPath);
        final baseName = dirPath.split('/').where((s) => s.isNotEmpty).last;
        replyOk({
          'name': baseName,
          'path': dirPath,
          'realpath': dirPath,
          'type': 'DIRECTORY',
          'size': 2,
          'acl': true,
        });
      case 'filesystem.listdir':
        // Match real TrueNAS 25.10 wire shape (no `mtime` field emitted by API).
        final rawDirPath = params.isNotEmpty ? params.first.toString() : '/mnt';
        final dirPath = rawDirPath.endsWith('/') && rawDirPath.length > 1
            ? rawDirPath.substring(0, rawDirPath.length - 1)
            : rawDirPath;
        final entriesByName = <String, Map<String, dynamic>>{};
        final prefix = '$dirPath/';
        for (final d in _demoDirs) {
          if (d.startsWith(prefix)) {
            final rest = d.substring(prefix.length);
            if (rest.isNotEmpty && !rest.contains('/')) {
              entriesByName[rest] = {
                'name': rest,
                'path': d,
                'realpath': d,
                'type': 'DIRECTORY',
                'size': 4096,
              };
            }
          }
        }
        for (final f in _demoFiles.entries) {
          if (f.key.startsWith(prefix)) {
            final rest = f.key.substring(prefix.length);
            if (rest.isNotEmpty && !rest.contains('/')) {
              entriesByName[rest] = {
                'name': rest,
                'path': f.key,
                'realpath': f.key,
                'type': 'FILE',
                'size': f.value.length,
              };
            }
          }
        }
        replyOk(entriesByName.values.toList());
      case 'reporting.get_data':
        // Match real TrueNAS 25.10 wire shape: NO inline `units` field; memory
        // and arcsize in Bytes; interfaces in Kilobits/s (with idle enp0s5 and
        // active enp1s0 so multi-NIC active-interface selection is always tested).
        final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final cpuSamples = [12, 16, 14, 21, 19, 26, 22, 18, 15, 20, 17, 14];
        const gib = 1024.0 * 1024.0 * 1024.0;
        replyOk([
          {
            'name': 'cpu',
            'identifier': 'cpu',
            'aggregations': null,
            'legend': ['time', 'user', 'system', 'idle'],
            'data': [
              for (var i = 0; i < cpuSamples.length; i++)
                [
                  nowSec - (cpuSamples.length - i) * 30,
                  cpuSamples[i] * 0.7,
                  cpuSamples[i] * 0.3,
                  100.0 - cpuSamples[i],
                ],
            ],
          },
          {
            'name': 'memory',
            'identifier': 'memory',
            'aggregations': null,
            'legend': ['time', 'available'],
            'data': [
              [nowSec - 30, 12.5 * gib],
              [nowSec, 11.75 * gib],
            ],
          },
          {
            'name': 'arcsize',
            'identifier': 'arcsize',
            'aggregations': null,
            'legend': ['time', 'arc_size'],
            'data': [
              [nowSec - 30, 11.5 * gib],
              [nowSec, 12.0 * gib],
            ],
          },
          {
            'name': 'interface',
            'identifier': 'enp0s5',
            'aggregations': null,
            'legend': ['time', 'received', 'sent'],
            'data': [
              [nowSec - 30, 0.0, 0.0],
              [nowSec, 0.0, 0.0],
            ],
          },
          {
            'name': 'interface',
            'identifier': 'enp1s0',
            'aggregations': null,
            'legend': ['time', 'received', 'sent'],
            'data': [
              [nowSec - 30, 102400.0, 33600.0], // 12.8 MB/s rx, 4.2 MB/s tx
              [nowSec, 147200.0, 48800.0], // 18.4 MB/s rx, 6.1 MB/s tx
            ],
          },
        ]);
      case 'app.delete':
        final appName = params.first.toString();
        _apps.removeWhere((a) => a['name'] == appName);
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'app.delete',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Removed "$appName".'},
          'result': null,
          'error': null,
        };
        replyOk(jobId);
      case 'pool.scrub':
        final poolId = params.isNotEmpty ? params.first : 1;
        final jobId = _nextJobId++;
        _jobs[jobId] = {
          'id': jobId,
          'method': 'pool.scrub',
          'state': 'SUCCESS',
          'progress': {
            'percent': 100,
            'description': 'Scrub started for pool #$poolId.',
          },
          'result': true,
          'error': null,
        };
        replyOk(jobId);
      case 'system.reboot':
        replyOk(null);
      case 'system.shutdown':
        replyOk(null);
      default:
        replyErr(-32601, 'Method not found: $method');
    }
  }

  void _emitSimulatedContainerLogs(_DemoPeerChannel socket, String eventName) {
    final samples = [
      '[INFO] Container runtime started (TrueNAS official app stream)',
      '[INFO] Listening on configured HTTP port — healthcheck OK',
      '[INFO] Ready to serve requests',
    ];
    for (var i = 0; i < samples.length; i++) {
      Timer(Duration(milliseconds: 25 + i * 35), () {
        if (!(_subscriptions[socket]?.contains(eventName) ?? false)) return;
        _send(socket, {
          'jsonrpc': '2.0',
          'method': 'collection_update',
          'params': {
            'collection': eventName,
            'msg': 'added',
            'fields': {
              'timestamp': DateTime.now().toUtc().toIso8601String(),
              'data': samples[i],
            },
          },
        });
      });
    }
  }

  List<Map<String, dynamic>> _buildDemoCatalogApps(Set<String> installedNames) {
    return [
      {
        'name': 'immich',
        'title': 'Immich',
        'train': 'community',
        'latest_version': '1.14.78',
        'latest_app_version': 'v1.132.3',
        'latest_human_version': 'v1.132.3_1.14.78',
        'categories': ['media'],
        'tags': ['photos', 'backup'],
        'description': 'High performance self-hosted photo and video management solution.',
        'icon_url': '',
        'home': 'https://immich.app',
        'recommended': true,
        'installed': installedNames.contains('immich'),
        'healthy': true,
        'popularity_rank': 1,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'jellyfin',
        'title': 'Jellyfin',
        'train': 'community',
        'latest_version': '1.3.27',
        'latest_app_version': '10.10.7',
        'latest_human_version': '10.10.7_1.3.27',
        'categories': ['media'],
        'tags': ['media', 'movies', 'streaming'],
        'description': 'The Free Software Media System for movies, TV, and music.',
        'icon_url': '',
        'home': 'https://jellyfin.org',
        'recommended': true,
        'installed': installedNames.contains('jellyfin'),
        'healthy': true,
        'popularity_rank': 2,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'qbittorrent',
        'title': 'qBittorrent',
        'train': 'community',
        'latest_version': '1.4.25',
        'latest_app_version': '5.3.1',
        'latest_human_version': '5.3.1_1.4.25',
        'categories': ['media', 'utilities'],
        'tags': ['torrent', 'download'],
        'description': 'Free and reliable BitTorrent / PT downloader with WebUI.',
        'icon_url': '',
        'home': 'https://www.qbittorrent.org',
        'recommended': true,
        'installed': installedNames.contains('qbittorrent'),
        'healthy': true,
        'popularity_rank': 3,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'syncthing',
        'title': 'Syncthing',
        'train': 'stable',
        'latest_version': '1.2.15',
        'latest_app_version': '1.29.6',
        'latest_human_version': '1.29.6_1.2.15',
        'categories': ['storage'],
        'tags': ['sync', 'backup'],
        'description': 'Continuous encrypted peer-to-peer file synchronization.',
        'icon_url': '',
        'home': 'https://syncthing.net',
        'recommended': false,
        'installed': installedNames.contains('syncthing'),
        'healthy': true,
        'popularity_rank': 4,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'tailscale',
        'title': 'Tailscale',
        'train': 'community',
        'latest_version': '1.2.10',
        'latest_app_version': '1.82.5',
        'latest_human_version': '1.82.5_1.2.10',
        'categories': ['networking'],
        'tags': ['vpn', 'wireguard'],
        'description': 'Zero-config WireGuard mesh VPN to reach your NAS anywhere.',
        'icon_url': '',
        'home': 'https://tailscale.com',
        'recommended': false,
        'installed': installedNames.contains('tailscale'),
        'healthy': true,
        'popularity_rank': 5,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'vaultwarden',
        'title': 'Vaultwarden',
        'train': 'stable',
        'latest_version': '1.3.12',
        'latest_app_version': '1.33.2',
        'latest_human_version': '1.33.2_1.3.12',
        'categories': ['productivity'],
        'tags': ['passwords', 'security'],
        'description': 'Lightweight Bitwarden-compatible self-hosted password vault.',
        'icon_url': '',
        'home': 'https://github.com/dani-garcia/vaultwarden',
        'recommended': false,
        'installed': installedNames.contains('vaultwarden'),
        'healthy': true,
        'popularity_rank': 6,
        'risks': const <Map<String, dynamic>>[],
      },
    ];
  }

  Map<String, dynamic> _buildDemoCatalogDetails(
    String appName, {
    String train = 'stable',
  }) {
    final catalog = _buildDemoCatalogApps(const {});
    final base = catalog.firstWhere(
      (a) => a['name'] == appName,
      orElse: () => {
        'name': appName,
        'title': appName,
        'train': train,
        'latest_version': '1.0.0',
        'latest_app_version': '1.0.0',
        'latest_human_version': '1.0.0',
        'categories': ['utilities'],
        'tags': const <String>[],
        'description': 'Official TrueNAS application.',
        'icon_url': '',
        'home': '',
        'recommended': false,
        'installed': false,
        'healthy': true,
        'popularity_rank': 99,
        'risks': const <Map<String, dynamic>>[],
      },
    );
    final vk = base['latest_version']?.toString() ?? '1.0.0';
    final webPort = switch (appName) {
      'immich' => 30041,
      'jellyfin' => 30013,
      'qbittorrent' => 30024,
      'vaultwarden' => 30032,
      _ => 30100,
    };

    final appAttrs = <Map<String, dynamic>>[];
    final appDefaultValues = <String, dynamic>{};
    if (appName == 'immich') {
      appAttrs.addAll([
        {
          'variable': 'db_password',
          'label': 'Database Password',
          'description': 'PostgreSQL password for Immich',
          'schema': {'type': 'string', 'required': true, 'private': true, 'default': ''},
        },
        {
          'variable': 'redis_password',
          'label': 'Redis Password',
          'description': 'Redis password for Immich',
          'schema': {'type': 'string', 'required': true, 'private': true, 'default': ''},
        },
        {
          'variable': 'enable_ml',
          'label': 'Enable Machine Learning',
          'description': 'Enable smart search & face recognition',
          'schema': {'type': 'boolean', 'required': false, 'default': true},
        },
      ]);
      appDefaultValues.addAll({
        'db_password': '',
        'redis_password': '',
        'enable_ml': true,
      });
    }

    final storageKey = switch (appName) {
      'immich' => 'data',
      'qbittorrent' => 'downloads',
      _ => 'config',
    };
    final storageAttrs = <Map<String, dynamic>>[
      {
        'variable': storageKey,
        'label': switch (appName) {
          'immich' => 'Data Storage (Upload Location)',
          'qbittorrent' => 'Downloads Storage',
          _ => 'App Config Storage',
        },
        'schema': {
          'type': 'dict',
          'attrs': [
            {
              'variable': 'type',
              'label': 'Type',
              'schema': {
                'type': 'string',
                'required': true,
                'default': 'ix_volume',
                'enum': [
                  {'value': 'ix_volume', 'description': 'ixVolume'},
                  {'value': 'host_path', 'description': 'Host Path'},
                ],
              },
            },
            {
              'variable': 'host_path_config',
              'label': 'Host Path Configuration',
              'schema': {
                'type': 'dict',
                'show_if': [
                  ['type', '=', 'host_path'],
                ],
                'attrs': [
                  {
                    'variable': 'path',
                    'label': 'Host Path',
                    'schema': {'type': 'hostpath', 'required': true},
                  },
                ],
              },
            },
          ],
        },
      },
      {
        'variable': 'additional_storage',
        'label': 'Additional Storage',
        'schema': {'type': 'list', 'default': const <dynamic>[]},
      },
    ];

    final questions = <Map<String, dynamic>>[
      {
        'variable': 'TZ',
        'label': 'Timezone',
        'description': 'Timezone for the container',
        'schema': {'type': 'string', 'required': true, 'default': 'Etc/UTC'},
      },
      {
        'variable': appName,
        'label': '${base['title']} Configuration',
        'schema': {'type': 'dict', 'attrs': appAttrs},
      },
      {
        'variable': 'run_as',
        'label': 'Run As Context',
        'schema': {
          'type': 'dict',
          'attrs': [
            {
              'variable': 'user',
              'label': 'User ID',
              'schema': {'type': 'int', 'default': 568},
            },
            {
              'variable': 'group',
              'label': 'Group ID',
              'schema': {'type': 'int', 'default': 568},
            },
          ],
        },
      },
      {
        'variable': 'network',
        'label': 'Network Configuration',
        'schema': {
          'type': 'dict',
          'attrs': [
            {
              'variable': 'web_port',
              'label': 'WebUI Port',
              'schema': {
                'type': 'dict',
                'attrs': [
                  {
                    'variable': 'bind_mode',
                    'label': 'Port Bind Mode',
                    'schema': {'type': 'string', 'default': 'published'},
                  },
                  {
                    'variable': 'port_number',
                    'label': 'Port Number',
                    'schema': {'type': 'int', 'default': webPort, 'required': true},
                  },
                ],
              },
            },
          ],
        },
      },
      {
        'variable': 'storage',
        'label': 'Storage Configuration',
        'schema': {'type': 'dict', 'attrs': storageAttrs},
      },
      {
        'variable': 'resources',
        'label': 'Resources Configuration',
        'schema': {
          'type': 'dict',
          'attrs': [
            {
              'variable': 'limits',
              'label': 'Limits',
              'schema': {
                'type': 'dict',
                'attrs': [
                  {
                    'variable': 'cpus',
                    'label': 'CPUs',
                    'schema': {'type': 'int', 'default': 2, 'required': true},
                  },
                  {
                    'variable': 'memory',
                    'label': 'Memory (MB)',
                    'schema': {'type': 'int', 'default': 4096, 'required': true},
                  },
                ],
              },
            },
            if (appName == 'jellyfin' || appName == 'immich')
              {
                'variable': 'gpus',
                'label': 'GPU Configuration',
                'schema': {
                  'type': 'dict',
                  'attrs': [
                    {
                      'variable': 'use_all_gpus',
                      'label': 'Passthrough non-NVIDIA GPUs',
                      'schema': {'type': 'boolean', 'default': false},
                    },
                  ],
                },
              },
          ],
        },
      },
    ];

    final values = <String, dynamic>{
      'TZ': 'Etc/UTC',
      appName: appDefaultValues,
      'run_as': {'user': 568, 'group': 568},
      'network': {
        'web_port': {
          'bind_mode': 'published',
          'port_number': webPort,
          'host_ips': const <String>[],
        },
      },
      'storage': {
        storageKey: {
          'type': 'ix_volume',
          'ix_volume_config': {
            'acl_enable': false,
            'dataset_name': storageKey,
          },
        },
        'additional_storage': const <dynamic>[],
      },
      'resources': {
        'limits': {'cpus': 2, 'memory': 4096},
        if (appName == 'jellyfin' || appName == 'immich')
          'gpus': {'use_all_gpus': false},
      },
    };

    return {
      ...base,
      'versions': {
        vk: {
          'schema': {'questions': questions},
          'values': values,
        },
      },
    };
  }

  void _simulateJobLifecycle(
    int jobId, {
    required String method,
    required String midDesc,
    required String doneDesc,
    dynamic result = true,
  }) {
    Timer(const Duration(milliseconds: 200), () {
      if (!_jobs.containsKey(jobId)) return;
      _jobs[jobId] = {
        'id': jobId,
        'method': method,
        'state': 'RUNNING',
        'progress': {
          'percent': 65,
          'description': midDesc,
        },
        'result': null,
        'error': null,
      };
      _broadcastCollectionUpdate('core.get_jobs', _jobs[jobId]!);
    });
    Timer(const Duration(milliseconds: 450), () {
      if (!_jobs.containsKey(jobId)) return;
      _jobs[jobId] = {
        'id': jobId,
        'method': method,
        'state': 'SUCCESS',
        'progress': {
          'percent': 100,
          'description': doneDesc,
        },
        'result': result,
        'error': null,
      };
      _broadcastCollectionUpdate('core.get_jobs', _jobs[jobId]!);
    });
  }

  /// Generates a genuine, recognizable 240x150 warm teal-sunset landscape PNG
  /// purely in Dart (`dart:io` zlib) so Demo Mode inline image preview opens
  /// a crisp graphic instead of a 1x1 pixel dot.
  static Uint8List _generateDemoLandscapePng({
    required int width,
    required int height,
  }) {
    final raw = BytesBuilder(copy: false);
    for (var y = 0; y < height; y++) {
      raw.addByte(0); // filter type 0 (None)
      final ny = y / (height - 1);
      for (var x = 0; x < width; x++) {
        final nx = x / (width - 1);
        int r, g, b;
        // Warm sky gradient (deep twilight blue -> soft coral sunset)
        if (ny < 0.62) {
          final t = ny / 0.62;
          r = (18 + t * 224).round().clamp(0, 255);
          g = (42 + t * 124).round().clamp(0, 255);
          b = (92 + t * 48).round().clamp(0, 255);
          // Glowing sun circle at (0.72, 0.34)
          final dx = (nx - 0.72) * (width / height);
          final dy = ny - 0.34;
          if (dx * dx + dy * dy < 0.015) {
            r = 255;
            g = 232;
            b = 168;
          }
        } else {
          // Teal ocean reflection below horizon
          final t = (ny - 0.62) / 0.38;
          r = (14 + (1 - t) * 24).round().clamp(0, 255);
          g = (118 - t * 46).round().clamp(0, 255);
          b = (138 - t * 38).round().clamp(0, 255);
        }
        // Layered dark teal mountain silhouette
        final ridge1 = 0.62 - 0.22 * (1 - ((nx - 0.30).abs() * 2.5)).clamp(0.0, 1.0);
        final ridge2 = 0.62 - 0.16 * (1 - ((nx - 0.65).abs() * 2.2)).clamp(0.0, 1.0);
        if (ny >= ridge1 && ny < 0.63) {
          r = 19;
          g = 56;
          b = 74;
        } else if (ny >= ridge2 && ny < 0.63) {
          r = 28;
          g = 78;
          b = 96;
        }
        raw
          ..addByte(r)
          ..addByte(g)
          ..addByte(b);
      }
    }

    int crc32(List<int> data) {
      var crc = 0xFFFFFFFF;
      for (final byte in data) {
        crc ^= byte;
        for (var i = 0; i < 8; i++) {
          crc = (crc & 1) != 0 ? (crc >>> 1) ^ 0xEDB88320 : (crc >>> 1);
        }
      }
      return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
    }

    Uint8List chunk(String type, List<int> data) {
      final typeBytes = ascii.encode(type);
      final out = BytesBuilder(copy: false);
      final lenBd = ByteData(4)..setUint32(0, data.length);
      out
        ..add(lenBd.buffer.asUint8List())
        ..add(typeBytes)
        ..add(data);
      final crcInput = <int>[...typeBytes, ...data];
      final crcBd = ByteData(4)..setUint32(0, crc32(crcInput));
      out.add(crcBd.buffer.asUint8List());
      return out.toBytes();
    }

    final ihdr = ByteData(13)
      ..setUint32(0, width)
      ..setUint32(4, height)
      ..setUint8(8, 8) // 8-bit depth
      ..setUint8(9, 2) // RGB color type
      ..setUint8(10, 0)
      ..setUint8(11, 0)
      ..setUint8(12, 0);

    final idat = zlib.encode(raw.toBytes());
    final png = BytesBuilder(copy: false)
      ..add(const [137, 80, 78, 71, 13, 10, 26, 10])
      ..add(chunk('IHDR', ihdr.buffer.asUint8List()))
      ..add(chunk('IDAT', idat))
      ..add(chunk('IEND', const []));
    return png.toBytes();
  }

  Map<String, dynamic> _formatDatasetForVersion(Map<String, dynamic> ds) {
    final copy = Map<String, dynamic>.from(ds);
    if (isV27OrNewer) {
      final rawComments = copy.remove('comments');
      final existingUserProps = copy['user_properties'] is Map
          ? Map<String, dynamic>.from(copy['user_properties'] as Map)
          : <String, dynamic>{};
      if (rawComments != null) {
        existingUserProps['comments'] = rawComments;
      }
      copy['user_properties'] = existingUserProps;
    }
    return copy;
  }

  /// Emulates TrueNAS `core.get_methods` returning JSON Schema metadata for
  /// every PoolDeck-tracked RPC contract matching [versionString], with
  /// optional test overrides ([simulatedRemovedMethods] and
  /// [simulatedMethodSchemaOverrides]).
  Map<String, dynamic> _buildSimulatedMethodsSchema({
    bool socketReadOnly = false,
  }) {
    if (strictSchemaValidator != null) {
      return strictSchemaValidator!.buildCoreGetMethodsResponse(
        isReadOnlySession: socketReadOnly,
        removedMethods: simulatedRemovedMethods,
        schemaOverrides: simulatedMethodSchemaOverrides,
      );
    }
    final dialect = TrueNasApiDialectFactory.forVersionString(versionString);
    final result = <String, dynamic>{};
    for (final c in dialect.expectedContracts) {
      if (simulatedRemovedMethods.contains(c.method)) continue;
      if (socketReadOnly && c.isWrite) continue;
      final accepts = <dynamic>[];
      if (c.payloadArgIndex != null) {
        for (var i = 0; i < c.payloadArgIndex!; i++) {
          accepts.add({'type': 'integer'});
        }
        final props = <String, dynamic>{};
        for (final e in c.sentPayloadKeys.entries) {
          final prop = <String, dynamic>{'type': e.value};
          final enums = c.sentEnumValues[e.key];
          if (enums != null && enums.isNotEmpty) {
            prop['enum'] = enums.toList(growable: false);
          }
          props[e.key] = prop;
        }
        accepts.add({
          'type': 'object',
          'properties': props,
          'required': const <String>[],
          'additionalProperties': true,
        });
      }
      result[c.method] = <String, dynamic>{
        'accepts': accepts,
        'returns': const {'type': 'object'},
        'roles': c.isWrite ? const ['FULL_ADMIN'] : const ['READONLY_ADMIN'],
        'filterable': c.method.endsWith('.query'),
      };
    }
    // Include read-only capability probe methods used by refineWithLiveMethods.
    for (final probe in <String>[
      'disk.temperatures',
      'disk.details',
      'update.available_versions',
      if (isV27OrNewer) ...[
        'privilege.become_readonly',
        'smb.status',
        'container.query',
        'truesearch.query',
        'sharing.webshare.query',
        'sharing.s3.query',
        if (!socketReadOnly) 'app.upgrade_bulk',
      ],
    ]) {
      if (simulatedRemovedMethods.contains(probe)) continue;
      result.putIfAbsent(
        probe,
        () => <String, dynamic>{
          'accepts': const <dynamic>[],
          'returns': const {'type': 'object'},
          'roles': const ['READONLY_ADMIN'],
          'filterable': probe.endsWith('.query'),
        },
      );
    }
    for (final override in simulatedMethodSchemaOverrides.entries) {
      if (simulatedRemovedMethods.contains(override.key)) continue;
      result[override.key] = override.value;
    }
    return result;
  }
}
