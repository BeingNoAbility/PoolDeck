
import 'package:pooldeck/data/services/demo/demo_crud_table.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

extension DemoRpcProtectionExtension on EmbeddedDemoTrueNasServer {
  void initCrudAndConfigHandlers() {
    _initVmTables();
    state.crudTables = [
      ..._buildProtectionCrudTables(),
      ..._buildOpsAndSharingCrudTables(),
      state.vmTable,
      state.vmDeviceTable,
      ..._buildV27CrudTables(),
    ];
    state.configSingletons = _buildConfigSingletons();
  }

  void _initVmTables() {
    state.vmTable = DemoCrudTable(
      prefix: 'vm',
      rows: state.vms,
      onQueryRow: (v) => {
        ...v,
        'devices':
            state.vmDevices.where((d) => d['vm'] == v['id']).toList(growable: false),
      },
      onCreate: (id, payload) => {
        'id': id,
        'status': {'state': 'STOPPED', 'pid': null},
        'vcpus': 2,
        'cores': 1,
        'threads': 1,
        'memory': 2048,
        'bootloader': 'UEFI',
        'cpu_mode': 'HOST-PASSTHROUGH',
        'autostart': false,
        ...payload,
      },
      onAfterDelete: (id) => state.vmDevices.removeWhere((d) => d['vm'] == id),
    );

    state.vmDeviceTable = DemoCrudTable(
      prefix: 'vm.device',
      rows: state.vmDevices,
      nextId: 100,
      filterFields: const ['vm'],
      onCreate: (id, payload) => {'id': id, 'order': 1005, ...payload},
    );
  }

  Map<String, dynamic> _buildCloudTaskRow(int id, Map<String, dynamic> payload) {
    final credId = (payload['credentials'] as num?)?.toInt();
    final matchedCred = state.cloudCredentials
        .cast<Map<String, dynamic>?>()
        .firstWhere(
          (c) => c != null && c['id'] == credId,
          orElse: () => null,
        );
    return {
      'id': id,
      'state': {'state': 'PENDING'},
      ...payload,
      'credentials': ?matchedCred,
    };
  }

  List<DemoCrudTable> _buildProtectionCrudTables() => [
      DemoCrudTable(
        prefix: 'replication',
        rows: state.replicationTasks,
        validateCreate: (payload) {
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
            return (
              code: -32602,
              message:
                  '[EINVAL] replication_create.periodic_snapshot_tasks: You must bind a periodic snapshot task or provide "also_include_naming_schema" or "name_regex"',
            );
          }
          if (periodic.isNotEmpty && payload['schedule'] != null) {
            return (
              code: -32602,
              message:
                  '[EINVAL] replication_create.schedule: Schedule cannot be set when periodic_snapshot_tasks is bound',
            );
          }
          return null;
        },
        onCreate: (id, payload) => {
          'id': id,
          'state': {'state': 'PENDING'},
          ...payload,
        },
      ),
      DemoCrudTable(prefix: 'cloudsync.credentials', rows: state.cloudCredentials),
      DemoCrudTable(
        prefix: 'cloudsync',
        rows: state.cloudSyncTasks,
        onCreate: _buildCloudTaskRow,
      ),
      DemoCrudTable(
        prefix: 'cloud_backup',
        rows: state.cloudBackupTasks,
        onCreate: _buildCloudTaskRow,
      ),
      DemoCrudTable(
        prefix: 'keychaincredential',
        rows: state.keychainCredentials,
        createAlias: 'keychaincredential.setup_ssh_connection',
      ),
      DemoCrudTable(
        prefix: 'rsynctask',
        rows: state.rsyncTasks,
        validateCreate: (payload) {
          if (payload.containsKey('ssh_connect_mode')) {
            return (
              code: -32602,
              message:
                  '[EINVAL] rsynctask_create: Additional property ssh_connect_mode not allowed',
            );
          }
          final mode = (payload['mode']?.toString() ?? 'MODULE').toUpperCase();
          if (mode == 'SSH' &&
              payload['ssh_credentials'] == null &&
              payload['remoteport'] == null) {
            return (
              code: -32602,
              message:
                  '[EINVAL] rsync_task_create.remoteport: This field is required',
            );
          }
          return null;
        },
        onCreate: (id, payload) => {
          'id': id,
          'job': {'state': 'PENDING'},
          ...payload,
        },
      ),
      DemoCrudTable(prefix: 'system.ntpserver', rows: state.ntpServers),
    ];

  List<DemoCrudTable> _buildOpsAndSharingCrudTables() => [
      DemoCrudTable(
        prefix: 'acme.dns.authenticator',
        rows: state.acmeAuthenticators,
        deepCloneOnRead: true,
        onCreate: (id, data) {
          final attrs = data['attributes'] is Map
              ? Map<String, dynamic>.from(data['attributes'] as Map)
              : <String, dynamic>{};
          final authType = attrs['authenticator']?.toString() ??
              data['authenticator']?.toString() ??
              'cloudflare';
          return {
            'id': id,
            'name': data['name']?.toString() ?? 'acme-$id',
            'attributes': {'authenticator': authType, ...attrs},
          };
        },
      ),
      DemoCrudTable(prefix: 'staticroute', rows: state.staticRoutes),
      DemoCrudTable(prefix: 'cronjob', rows: state.cronJobs),
      DemoCrudTable(prefix: 'initshutdownscript', rows: state.initScripts),
      DemoCrudTable(prefix: 'sharing.nfs', rows: state.nfsShares),
      DemoCrudTable(
        prefix: 'sharing.smb',
        rows: state.smbShares,
        onCreate: (id, payload) => {
          'id': id,
          'name': payload['name'].toString(),
          'path': payload['path'].toString(),
          'comment': payload['comment']?.toString() ?? '',
          'enabled': payload['enabled'] as bool? ?? true,
          'purpose': payload['purpose']?.toString() ?? 'DEFAULT_SHARE',
        },
      ),
      DemoCrudTable(
        prefix: 'pool.snapshottask',
        rows: state.snapshotTasks,
        filterFields: const ['dataset'],
      ),
      DemoCrudTable(
        prefix: 'pool.scrub',
        rows: state.scrubTasks,
        onCreate: (id, payload) {
          final poolId = (payload['pool'] as num?)?.toInt() ?? 1;
          var poolName = 'tank';
          for (final p in state.pools) {
            if (p['id'] == poolId) {
              poolName = p['name']?.toString() ?? poolName;
              break;
            }
          }
          return {
            'id': id,
            'pool': poolId,
            'pool_name': poolName,
            'description': payload['description']?.toString() ?? '',
            'threshold': (payload['threshold'] as num?)?.toInt() ?? 35,
            'enabled': payload['enabled'] as bool? ?? true,
            'schedule': payload['schedule'] is Map
                ? Map<String, dynamic>.from(payload['schedule'] as Map)
                : {
                    'minute': '00',
                    'hour': '03',
                    'dom': '1',
                    'month': '*',
                    'dow': '*',
                  },
          };
        },
      ),
      DemoCrudTable(prefix: 'alertservice', rows: state.alertServices),
      DemoCrudTable(
        prefix: 'group',
        rows: state.groups,
        nextId: 50,
        onCreate: (id, payload) => {
          'id': id,
          'gid': (payload['gid'] as num?)?.toInt() ?? state.nextGid++,
          'group': payload['name']?.toString() ?? 'group',
          'builtin': false,
          'smb': payload['smb'] as bool? ?? false,
          'users': payload['users'] is List ? payload['users'] : <int>[],
          'roles': <String>[],
        },
        formatCreateResult: (created) => created['id'],
        onUpdate: (g, patch) {
          if (patch.containsKey('name')) g['group'] = patch['name'];
          if (patch.containsKey('smb')) g['smb'] = patch['smb'];
          if (patch.containsKey('users')) g['users'] = patch['users'];
          return g['id'];
        },
        canDelete: (g) => g['builtin'] != true,
      ),
    ];

  List<DemoCrudTable> _buildV27CrudTables() => [
      DemoCrudTable(
        prefix: 'container',
        rows: state.lxcContainers,
        v27Only: true,
        deepCloneOnRead: true,
        allowCreate: false,
        returnNullOnMissingUpdate: true,
        customDelete: (params, replyOk, _) {
          final cid = (params.first as num).toInt();
          state.lxcContainers.removeWhere((c) => c['id'] == cid);
          replyOk(
            state.completeInstantJob(
              'container.delete',
              'Container deleted.',
              result: null,
            ),
          );
        },
      ),
      DemoCrudTable(
        prefix: 'sharing.webshare',
        rows: state.webShares,
        v27Only: true,
        deepCloneOnRead: true,
        returnNullOnMissingUpdate: true,
        deleteResult: null,
        onCreate: (id, payload) {
          final pathStr = payload['path']?.toString() ?? '/mnt/tank';
          return {
            'id': id,
            'name': payload['name']?.toString() ?? 'WebShare',
            'path': pathStr,
            'dataset': pathStr.startsWith('/mnt/') ? pathStr.substring(5) : null,
            'enabled': payload['enabled'] as bool? ?? true,
            'is_home_base': payload['is_home_base'] as bool? ?? false,
          };
        },
      ),
      DemoCrudTable(
        prefix: 's3.accesskey',
        rows: state.s3AccessKeys,
        v27Only: true,
        deepCloneOnRead: true,
        allowUpdate: false,
        onCreate: (kid, payload) {
          final keyIdStr = payload['access_key']?.toString() ??
              'PDMOCKKEY${kid.toString().padLeft(8, '0')}';
          return {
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
        },
        formatCreateResult: (stored) => {
          ...stored,
          'secret': 'pd_s3_demo_secret_${stored['id']}_one_time_only',
        },
      ),
      DemoCrudTable(
        prefix: 'sharing.s3',
        rows: state.s3Buckets,
        v27Only: true,
        deepCloneOnRead: true,
        returnNullOnMissingUpdate: true,
        onCreate: (id, payload) {
          final name = payload['name']?.toString() ?? 'bucket';
          final layout = payload['layout']?.toString() ?? 'BUCKET';
          final ds = payload['dataset']?.toString() ??
              '${state.s3Config['managed_root_dataset'] ?? 'tank/s3'}/$name';
          return {
            'id': id,
            'name': name,
            'dataset': ds,
            'layout': layout,
            'enabled': payload['enabled'] as bool? ?? true,
            'owner': payload['owner']?.toString() ?? 'truenas_admin',
            'owner_uid': 950,
            'grants': payload['grants'] ?? const <Map<String, dynamic>>[],
            'permissions_model': layout == 'DATASET' ? 'MULTIPROTOCOL' : 'S3',
          };
        },
      ),
    ];

  List<DemoConfigSingleton> _buildConfigSingletons() => [
        ..._buildServiceConfigSingletons(),
        DemoConfigSingleton(
          prefix: 'network.configuration',
          read: () => state.networkGlobalConfig,
          write: (m) => state.networkGlobalConfig = m,
        ),
        DemoConfigSingleton(
          prefix: 'mail',
          read: () => state.mailConfig,
          write: (m) => state.mailConfig = m,
        ),
        DemoConfigSingleton(
          prefix: 'alertclasses',
          read: () => state.alertClasses,
          write: (m) => state.alertClasses = m,
          replaceOnUpdate: true,
        ),
        _buildUpsConfigSingleton(),
        DemoConfigSingleton(
          prefix: 'lxc',
          read: () => state.lxcConfig,
          write: (m) => state.lxcConfig = m,
          v27Only: true,
        ),
        DemoConfigSingleton(
          prefix: 'webshare',
          read: () => state.webShareConfig,
          write: (m) => state.webShareConfig = m,
          v27Only: true,
        ),
        DemoConfigSingleton(
          prefix: 's3',
          read: () => state.s3Config,
          write: (m) => state.s3Config = m,
          v27Only: true,
        ),
      ];

  List<DemoConfigSingleton> _buildServiceConfigSingletons() => [
        DemoConfigSingleton(
          prefix: 'auth.twofactor',
          read: () => state.twoFactorConfig,
          write: (m) => state.twoFactorConfig = m,
        ),
        DemoConfigSingleton(
          prefix: 'ssh',
          read: () => state.sshConfig,
          write: (m) => state.sshConfig = m,
        ),
        DemoConfigSingleton(
          prefix: 'smb',
          read: () => state.smbConfig,
          write: (m) => state.smbConfig = m,
          onRead: (cfg) {
            if (isV27OrNewer) {
              final minProto = cfg['minimum_protocol']?.toString() ??
                  (cfg['enable_smb1'] == true ? 'SMB1' : 'SMB2');
              cfg.remove('enable_smb1');
              cfg['minimum_protocol'] = minProto;
              cfg['search_protocols'] = const <String>[];
              cfg['stateful_failover'] = false;
            }
            return cfg;
          },
          validateUpdate: (_, patch) {
            if (isV27OrNewer && patch.containsKey('enable_smb1')) {
              return (
                code: -32602,
                message:
                    '[EINVAL] smb_update: Additional properties are not allowed (enable_smb1 removed in TrueNAS 27.0)',
              );
            }
            if (!isV27OrNewer && patch.containsKey('minimum_protocol')) {
              return (
                code: -32602,
                message:
                    '[EINVAL] smb_update: Additional properties are not allowed (minimum_protocol)',
              );
            }
            return null;
          },
        ),
        DemoConfigSingleton(
          prefix: 'nfs',
          read: () => state.nfsConfig,
          write: (m) => state.nfsConfig = m,
        ),
        DemoConfigSingleton(
          prefix: 'ftp',
          read: () => state.ftpConfig,
          write: (m) => state.ftpConfig = m,
          validateUpdate: (cur, patch) {
            final nextTls = patch['tls'] is bool
                ? patch['tls'] as bool
                : (cur['tls'] as bool? ?? false);
            final nextCert = patch.containsKey('ssltls_certificate')
                ? patch['ssltls_certificate']
                : cur['ssltls_certificate'];
            if (nextTls && nextCert == null) {
              return (
                code: -32602,
                message:
                    '[EINVAL] ftp_update.ssltls_certificate: Please provide a valid certificate id when TLS is enabled',
              );
            }
            return null;
          },
        ),
      ];

  DemoConfigSingleton _buildUpsConfigSingleton() {
    const validUpsDrivers = {
      'usbhid-ups\$3:APC Back-UPS USB',
      'blazer_usb\$Santak Blazer',
      'nutdrv_qx\$Santak MP series',
      'snmp-ups\$Generic SNMP',
      'dummy-ups\$Dummy NUT',
    };
    return DemoConfigSingleton(
      prefix: 'ups',
      read: () => state.upsConfig,
      write: (m) => state.upsConfig = m,
      validateUpdate: (cur, patch) {
        final mode = (patch['mode'] ?? cur['mode'])?.toString() ?? 'MASTER';
        final driver = patch['driver']?.toString();
        if (mode == 'MASTER' &&
            driver != null &&
            driver.isNotEmpty &&
            !validUpsDrivers.contains(driver)) {
          return (
            code: -32602,
            message:
                "[EINVAL] ups_update.driver: Driver selected does not match local machine's driver list",
          );
        }
        return null;
      },
    );
  }

  bool tryHandleDataProtectionRpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'replication.run':
        if (isV27OrNewer && (params.length < 2 || params[1] is! Map)) {
          replyErr(
            -32602,
            '[EINVAL] replication.run requires 2 arguments (id, options) on TrueNAS 27.0+',
          );
          return true;
        }
        final rid = (params.first as num).toInt();
        for (final r in state.replicationTasks) {
          if (r['id'] == rid) r['state'] = {'state': 'FINISHED'};
        }
        replyOk(state.completeInstantJob('replication.run', 'Replication #$rid finished.'));
      case 'cloudsync.providers':
        replyOk([
          {'name': 'S3', 'title': 'Amazon S3 / S3-Compatible (Aliyun OSS, MinIO, R2)', 'buckets': true},
          {'name': 'B2', 'title': 'Backblaze B2', 'buckets': true},
          {'name': 'WEBDAV', 'title': 'WebDAV (Nextcloud / Jianguoyun)', 'buckets': false},
          {'name': 'SFTP', 'title': 'SFTP / SSH Remote Server', 'buckets': false},
          {'name': 'ONEDRIVE', 'title': 'Microsoft OneDrive', 'buckets': false},
          {'name': 'GCS', 'title': 'Google Cloud Storage', 'buckets': true},
        ]);
      case 'cloudsync.credentials.verify':
        replyOk({'valid': true, 'excerpt': 'Connection verified OK (Demo).'});
      case 'cloudsync.sync':
        final tid = (params.first as num).toInt();
        for (final t in state.cloudSyncTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'FINISHED'};
        }
        replyOk(state.completeInstantJob('cloudsync.sync', 'Cloud Sync #$tid completed.'));
      case 'cloudsync.abort':
        final tid = (params.first as num).toInt();
        for (final t in state.cloudSyncTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'ABORTED'};
        }
        replyOk(true);
      case 'cloud_backup.sync':
        final tid = (params.first as num).toInt();
        for (final t in state.cloudBackupTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'FINISHED'};
        }
        replyOk(state.completeInstantJob('cloud_backup.sync', 'Encrypted Cloud Backup #$tid finished.'));
      case 'cloud_backup.abort':
        final tid = (params.first as num).toInt();
        for (final t in state.cloudBackupTasks) {
          if (t['id'] == tid) t['state'] = {'state': 'ABORTED'};
        }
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
      case 'rsynctask.run':
        final tid = (params.first as num).toInt();
        for (final r in state.rsyncTasks) {
          if (r['id'] == tid) r['job'] = {'state': 'FINISHED'};
        }
        replyOk(state.completeInstantJob('rsynctask.run', 'Rsync task #$tid completed.'));
      default:
        return false;
    }
    return true;
  }
}
