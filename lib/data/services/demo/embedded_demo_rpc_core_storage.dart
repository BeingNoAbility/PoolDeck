
import 'package:pooldeck/data/services/demo/embedded_demo_catalog_and_jobs.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

const String _kDemoSystemUpdateReleaseNotes = '''
### TrueNAS 25.10.8 Highlights

- **Security**: Updated OpenSSL, Samba, and ZFS kernel packages.
- **Storage**: Improved `pool.dataset.query` latency on large ARC pools.
- **Apps**: Docker Compose stability and `app.upgrade` rollback hardening.

| Component | Change |
| :--- | :--- |
| ZFS | ARC prefetch latency tuning |
| Docker | Compose v2 rollback guard |

See the [TrueNAS Documentation](https://www.truenas.com/docs/) for complete notes.
''';

extension DemoRpcCoreStorageExtension on EmbeddedDemoTrueNasServer {
  bool tryHandleCoreAndStorageRpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    if (_tryHandleAuthAndCoreRpc(socket, method, params, replyOk, replyErr)) {
      return true;
    }
    if (_tryHandleSystemAndPoolsRpc(method, params, replyOk, replyErr)) {
      return true;
    }
    if (_tryHandleDisksRpc(method, params, replyOk)) {
      return true;
    }
    if (_tryHandleUsersRpc(method, params, replyOk)) {
      return true;
    }
    return _tryHandleDatasetsRpc(method, params, replyOk, replyErr);
  }

  bool _tryHandleAuthAndCoreRpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'system.version':
        replyOk(versionString);
      case 'privilege.become_readonly':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "privilege.become_readonly" does not exist');
        } else {
          state.downgradedReadOnlySockets.add(socket);
          // Model real TrueNAS 27 in-place mutation of `root_credentials`:
          // taint every reconnect_token previously minted by this session.
          for (final entry in state.reconnectTokenOwners.entries) {
            if (entry.value == socket) {
              state.taintedReadOnlyReconnectTokens.add(entry.key);
            }
          }
          replyOk(null);
        }
      case 'auth.me':
        final socketReadOnly =
            simulateReadOnlyUser || state.downgradedReadOnlySockets.contains(socket);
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
            'demo-tok-${state.nextTokenSeq++}-${DateTime.now().microsecondsSinceEpoch}';
        state.ephemeralAuthTokens.add(tok);
        replyOk(tok);
      case 'api_key.query':
      case 'api_key.my_keys':
        replyOk(List<Map<String, dynamic>>.from(state.apiKeyRecords));
      case 'api_key.create':
        final payload = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : <String, dynamic>{};
        final newId = state.nextApiKeyId++;
        final keyName = payload['name']?.toString() ?? 'PoolDeck';
        final keyUser = payload['username']?.toString() ?? validUsername;
        final minted =
            '1-minted-$newId-${DateTime.now().millisecondsSinceEpoch}-pooldeck';
        state.apiKeys.add(minted);
        state.apiKeyRecords.add({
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
          state.apiKeyRecords.removeWhere((k) => k['id'] == keyId);
        }
        replyOk(true);
      case 'core.subscribe':
        if (params.isNotEmpty) {
          final eventName = params.first.toString();
          state.subscriptions[socket]?.add(eventName);
          final subId = 'demo-sub-${state.nextSubId++}';
          state.subIdToCollection[subId] = eventName;
          replyOk(subId);
          if (eventName.startsWith('app.container_log_follow:')) {
            emitSimulatedContainerLogs(socket, eventName);
          }
        } else {
          replyOk(true);
        }
      case 'core.unsubscribe':
        if (params.isNotEmpty) {
          final key = params.first.toString();
          final mapped = state.subIdToCollection.remove(key) ?? key;
          state.subscriptions[socket]?.remove(mapped);
          state.subscriptions[socket]?.remove(key);
        }
        replyOk(true);
      case 'core.get_jobs':
        var jobs = state.jobs.values.toList();
        if (params.isNotEmpty && params.first is List) {
          final filters = params.first as List;
          for (final f in filters) {
            if (f is List && f.length == 3 && f[0] == 'id' && f[1] == '=') {
              jobs = jobs.where((j) => j['id'] == f[2]).toList();
            }
          }
        }
        replyOk(jobs);
      case 'core.job_abort':
        final jobId = params.isNotEmpty && params.first is num
            ? (params.first as num).toInt()
            : -1;
        final existingJob = state.jobs[jobId];
        if (existingJob != null) {
          existingJob['state'] = 'ABORTED';
          existingJob['error'] = 'Aborted by user';
          broadcastCollectionUpdate('core.get_jobs', existingJob);
        }
        replyOk(null);
      default:
        return false;
    }
    return true;
  }

  bool _tryHandleSystemAndPoolsRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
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
        replyOk(List<Map<String, dynamic>>.from(state.alerts));
      case 'alert.dismiss':
        final uuid = params.isNotEmpty ? params.first.toString() : '';
        for (final alert in state.alerts) {
          if (alert['uuid'] == uuid) {
            alert['dismissed'] = true;
            broadcastCollectionUpdate('alert.list', alert);
          }
        }
        replyOk(null);
      case 'update.available_versions':
        replyOk([
          {
            'train': 'TrueNAS-SCALE-Goldeye',
            'version': {
              'version': '25.10.8',
              'release_notes': _kDemoSystemUpdateReleaseNotes,
            },
          },
        ]);
      case 'update.run':
        final jobId = state.nextJobId++;
        state.jobs[jobId] = {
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
        simulateJobLifecycle(
          jobId,
          method: 'update.run',
          midDesc: 'Verifying checksum & preparing new boot environment...',
          doneDesc: 'Official TrueNAS 25.10.8 update staged cleanly.',
        );
      case 'pool.query':
        replyOk(List<Map<String, dynamic>>.from(state.pools));
      case 'pool.create':
        _handlePoolCreateRpc(params, replyOk);
      default:
        return false;
    }
    return true;
  }

  void _handlePoolCreateRpc(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    final payload = Map<String, dynamic>.from(params.first as Map);
    final poolName = payload['name'].toString();
    final dataVdevs =
        ((payload['topology'] as Map)['data'] as List).cast<Map>();
    final firstVdev = dataVdevs.first;
    final vdevType = firstVdev['type'].toString();
    final diskNames =
        (firstVdev['disks'] as List).map((e) => e.toString()).toList();
    var minDiskSize = 4000000000000;
    for (final d in state.disks) {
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
      'id': state.nextPoolId++,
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
    state.pools.add(newPool);
    final jobId = state.nextJobId++;
    state.jobs[jobId] = {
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
    simulateJobLifecycle(
      jobId,
      method: 'pool.create',
      midDesc: 'Mounting ZFS pool "$poolName"...',
      doneDesc: 'Storage pool "$poolName" is online and ready.',
      result: newPool,
    );
  }

  bool _tryHandleDisksRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    switch (method) {
      case 'disk.query':
        replyOk(List<Map<String, dynamic>>.from(state.disks));
      case 'disk.details':
        final used = state.disks
            .where((d) =>
                d['pool'] != null ||
                (d['exported_zpool']?.toString().isNotEmpty ?? false))
            .map((d) => {
                  ...d,
                  'imported_zpool': d['pool'],
                  'exported_zpool': d['exported_zpool'],
                })
            .toList();
        final unused = state.disks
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
        replyOk(state.disks
            .where((d) =>
                d['pool'] == null &&
                !(d['exported_zpool']?.toString().isNotEmpty ?? false))
            .toList());
      case 'disk.wipe':
        final dev = params.isNotEmpty ? params.first.toString() : 'sdx';
        for (final d in state.disks) {
          if (d['name'] == dev) {
            d['exported_zpool'] = null;
          }
        }
        replyOk(
          state.completeInstantJob(
            'disk.wipe',
            'Quick-wiped unused drive $dev cleanly.',
            result: null,
          ),
        );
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
          'nvme1n1': 41,
          'nvme2n1': 39,
          'nvme3n1': 44,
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
          'nvme1n1': 41,
          'nvme2n1': 39,
          'nvme3n1': 44,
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
      default:
        return false;
    }
    return true;
  }

  bool _tryHandleUsersRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    switch (method) {
      case 'user.query':
        replyOk(List<Map<String, dynamic>>.from(state.users));
      case 'user.create':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final newId = state.nextUserId++;
        final newUid = state.nextUid++;
        state.users.add({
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
          for (final u in state.users) {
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
        for (final u in state.users) {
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
        for (final u in state.users) {
          if (u['username'] == uname) {
            u['twofactor_auth_configured'] = false;
          }
        }
        replyOk(true);
      case 'user.delete':
        final targetId = params.isNotEmpty ? params.first : null;
        state.users.removeWhere((u) => u['id'] == targetId);
        replyOk(true);
      default:
        return false;
    }
    return true;
  }

  bool _tryHandleDatasetsRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'pool.dataset.query':
        replyOk(state.datasets.map(formatDatasetForVersion).toList());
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
        state.datasets.add(ds);
        state.acls[mountpoint] = {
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
        replyOk(formatDatasetForVersion(ds));
      case 'pool.dataset.delete':
        final dsId = params.isNotEmpty ? params.first.toString() : '';
        final opts = params.length > 1 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final recursive = opts['recursive'] == true;
        final childSnaps = state.snapshots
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
          state.snapshots.removeWhere((s) => s['dataset']?.toString() == dsId);
          state.datasets.removeWhere(
            (d) =>
                d['id'] == dsId ||
                (d['id']?.toString().startsWith('$dsId/') ?? false),
          );
        } else {
          state.datasets.removeWhere((d) => d['id'] == dsId);
        }
        replyOk(true);
      default:
        return false;
    }
    return true;
  }
}
