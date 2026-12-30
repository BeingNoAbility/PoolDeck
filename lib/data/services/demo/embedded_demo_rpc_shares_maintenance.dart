
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

extension DemoRpcSharesMaintenanceExtension on EmbeddedDemoTrueNasServer {
  bool tryHandleSharesAndMaintenanceRpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    if (_tryHandleShareAclAndServiceRpc(method, params, replyOk, replyErr)) {
      return true;
    }
    if (_tryHandleSnapshotAndDiskRpc(method, params, replyOk)) {
      return true;
    }
    return _tryHandleDatasetLockAndMailRpc(method, params, replyOk);
  }

  bool _tryHandleShareAclAndServiceRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'sharing.smb.presets':
        replyOk({
          'DEFAULT_SHARE': {'verbose_name': 'Default share parameters'},
          'TIMEMACHINE_SHARE': {'verbose_name': 'Multi-user time machine'},
          'MULTIPROTOCOL_SHARE': {'verbose_name': 'Multi-protocol (NFSv3/SMB) shares'},
          'PRIVATE_DATASETS': {'verbose_name': 'Private SMB Datasets and Shares'},
        });
      case 'sharing.smb.getacl':
        final arg = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : const <String, dynamic>{};
        final name = arg['share_name']?.toString() ?? '';
        replyOk({
          'share_name': name,
          'share_acl': List<Map<String, dynamic>>.from(
            state.smbShareAcls[name] ??
                [
                  {'ae_who_sid': 'S-1-1-0', 'ae_who_str': 'Everyone', 'ae_perm': 'FULL', 'ae_type': 'ALLOWED'},
                ],
          ),
        });
      case 'sharing.smb.setacl':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final name = arg['share_name']?.toString() ?? '';
        final rawAcl =
            arg['share_acl'] is List ? arg['share_acl'] as List : const [];
        state.smbShareAcls[name] = rawAcl
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        replyOk({'share_name': name, 'share_acl': state.smbShareAcls[name]});
      case 'filesystem.getacl':
        final path = params.isNotEmpty ? params.first.toString() : '';
        replyOk(
          state.acls[path] ??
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
        state.acls[path] = {
          'path': path,
          'acltype': payload['acltype']?.toString() ?? 'NFS4',
          'trivial': false,
          'acl': payload['dacl'] ?? const [],
        };
        replyOk(
          state.completeInstantJob(
            'filesystem.setacl',
            'Applied standard family permissions.',
            result: null,
          ),
        );
      case 'service.query':
        replyOk(List<Map<String, dynamic>>.from(state.services));
      case 'core.download':
        final dlMethod =
            params.isNotEmpty ? params.first.toString() : 'config.save';
        if (simulateReadOnlyUser && dlMethod == 'config.save') {
          replyErr(-32001, '[EACCES] config.save requires FULL_ADMIN role.');
          return true;
        }
        final jobId = state.completeInstantJob(dlMethod, 'Download ready', result: null);
        if (dlMethod == 'filesystem.get') {
          final args = params.length >= 2 && params[1] is List
              ? params[1] as List
              : const [];
          final targetPath = args.isNotEmpty ? args.first.toString().trim() : '';
          final bytes = state.demoFiles[targetPath];
          if (bytes == null) {
            state.jobs.remove(jobId);
            replyErr(-32001, '[ENOENT] File not found: $targetPath');
            return true;
          }
          state.downloadPayloadsByJobId[jobId] = bytes;
        }
        replyOk([jobId, '/_download/$jobId?auth_token=demo-token-$jobId']);
      case 'service.update':
        if (params.length >= 2 && params[1] is Map) {
          final target = params.first;
          final patch = params[1] as Map;
          for (final s in state.services) {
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
          for (final s in state.services) {
            if (s['service'] == name) {
              s['state'] = verb == 'STOP' ? 'STOPPED' : 'RUNNING';
            }
          }
        }
        replyOk(state.completeInstantJob('service.control', 'Service state updated.'));
      default:
        return false;
    }
    return true;
  }

  bool _tryHandleSnapshotAndDiskRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    switch (method) {
      case 'pool.snapshottask.run':
        final tid = (params.first as num).toInt();
        final target = state.snapshotTasks.cast<Map<String, dynamic>?>().firstWhere(
              (t) => t != null && t['id'] == tid,
              orElse: () => null,
            );
        final ds = target?['dataset']?.toString() ?? 'tank/photos';
        final stamp = 'auto-${DateTime.now().millisecondsSinceEpoch}';
        state.snapshots.insert(0, {
          'id': '$ds@$stamp',
          'dataset': ds,
          'snapshot_name': stamp,
          'properties': {
            'used': {'parsed': 0},
            'referenced': {'parsed': 2400000000000},
            'creation': {
              'parsed': {r'$date': DateTime.now().millisecondsSinceEpoch},
            },
            'createtxg': {'parsed': 10000 + state.snapshots.length},
          },
        });
        replyOk(
          state.completeInstantJob(
            'pool.snapshottask.run',
            'Snapshot task #$tid completed.',
          ),
        );
      case 'pool.snapshot.query':
        replyOk(_handleSnapshotQuery(params));
      case 'pool.update':
        final pid = (params.first as num).toInt();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        for (final p in state.pools) {
          if (p['id'] == pid && patch.containsKey('autotrim')) {
            p['autotrim'] = {
              'value': patch['autotrim'].toString().toLowerCase(),
            };
          }
        }
        replyOk(state.completeInstantJob('pool.update', 'Pool updated'));
      case 'disk.update':
        final diskKey = params.first.toString();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedDisk;
        for (final d in state.disks) {
          if (d['identifier'] == diskKey || d['name'] == diskKey) {
            for (final k in const ['hddstandby', 'advpowermgmt', 'description']) {
              if (patch.containsKey(k)) d[k] = patch[k];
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
        for (final ds in state.datasets) {
          if (ds['id'] == dsId || ds['name'] == dsId) {
            for (final k in const ['comments', 'compression', 'recordsize', 'atime', 'sync']) {
              if (patch.containsKey(k)) ds[k] = {'value': patch[k].toString()};
            }
            for (final k in const ['quota', 'refquota']) {
              if (patch.containsKey(k)) {
                ds[k] = {'parsed': (patch[k] as num?)?.toInt() ?? 0};
              }
            }
            updatedDs = ds;
            break;
          }
        }
        replyOk(updatedDs ?? true);
      default:
        return false;
    }
    return true;
  }

  List<Map<String, dynamic>> _handleSnapshotQuery(List<dynamic> params) {
    var snaps = <Map<String, dynamic>>[
      for (final s in state.snapshots) Map<String, dynamic>.from(s),
    ];
    if (params.isNotEmpty && params.first is List) {
      for (final f in params.first as List) {
        if (f is List && f.length == 3 && f[0] == 'dataset' && f[1] == '=') {
          snaps = snaps.where((s) => s['dataset'] == f[2]).toList();
        }
      }
    }
    final opts = params.length >= 2 && params[1] is Map
        ? Map<String, dynamic>.from(params[1] as Map)
        : const <String, dynamic>{};
    final orderBy = opts['order_by'];
    if (orderBy is List && orderBy.contains('-id')) {
      snaps.sort(
        (a, b) => (b['id']?.toString() ?? '')
            .compareTo(a['id']?.toString() ?? ''),
      );
    }
    final lim = (opts['limit'] as num?)?.toInt();
    if (lim != null && lim > 0 && snaps.length > lim) {
      snaps = snaps.take(lim).toList();
    }
    if (!isV27OrNewer) return snaps;
    final extra = opts['extra'];
    final requestedProps = (extra is Map && extra['properties'] is List)
        ? (extra['properties'] as List)
            .map((p) => p.toString().trim().toLowerCase())
            .toSet()
        : const <String>{};
    return [
      for (var i = 0; i < snaps.length; i++)
        _filterV27SnapshotProperties(
          snaps[i],
          requestedProps,
          fallbackTxg: 10000 - i,
        ),
    ];
  }

  Map<String, dynamic> _filterV27SnapshotProperties(
    Map<String, dynamic> snap,
    Set<String> requestedProps, {
    required int fallbackTxg,
  }) {
    final copy = Map<String, dynamic>.from(snap);
    final rawProps = snap['properties'] is Map
        ? Map<String, dynamic>.from(snap['properties'] as Map)
        : const <String, dynamic>{};
    final filtered = <String, dynamic>{};
    for (final entry in rawProps.entries) {
      if (requestedProps.contains(entry.key.toLowerCase())) {
        filtered[entry.key] = entry.value;
      }
    }
    if (requestedProps.contains('createtxg') &&
        !filtered.containsKey('createtxg')) {
      filtered['createtxg'] = {'parsed': fallbackTxg};
    }
    copy['properties'] = filtered;
    return copy;
  }

  bool _tryHandleDatasetLockAndMailRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    switch (method) {
      case 'pool.dataset.unlock':
        final dsId = params.first.toString();
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final dsList =
            opts['datasets'] is List ? opts['datasets'] as List : const [];
        String providedPass = '';
        String providedKey = '';
        if (dsList.isNotEmpty && dsList.first is Map) {
          final firstEntry = dsList.first as Map;
          providedPass = firstEntry['passphrase']?.toString() ?? '';
          providedKey = firstEntry['key']?.toString() ?? '';
        }
        if (dsId == 'tank/PrivateVault' &&
            providedPass != 'demo-unlock-123' &&
            providedKey.isEmpty) {
          final jobId = state.nextJobId++;
          state.jobs[jobId] = {
            'id': jobId,
            'method': 'pool.dataset.unlock',
            'state': 'FAILED',
            'progress': {'percent': 100, 'description': 'Invalid passphrase'},
            'result': null,
            'error':
                'Failed to unlock tank/PrivateVault: incorrect passphrase (hint: demo-unlock-123).',
          };
          replyOk(jobId);
        } else {
          for (final ds in state.datasets) {
            if (ds['id'] == dsId || ds['name'] == dsId) {
              ds['locked'] = false;
              ds['key_loaded'] = true;
            }
          }
          replyOk(
            state.completeInstantJob(
              'pool.dataset.unlock',
              'Dataset unlocked',
              result: {'unlocked': [dsId], 'failed': {}},
            ),
          );
        }
      case 'pool.dataset.lock':
        final dsId = params.first.toString();
        for (final ds in state.datasets) {
          if (ds['id'] == dsId || ds['name'] == dsId) {
            ds['locked'] = true;
            ds['key_loaded'] = false;
          }
        }
        replyOk(state.completeInstantJob('pool.dataset.lock', 'Dataset locked'));
      case 'mail.send':
        final server = state.mailConfig['outgoingserver']?.toString().trim() ?? '';
        if (server.isEmpty) {
          final jobId = state.nextJobId++;
          state.jobs[jobId] = {
            'id': jobId,
            'method': 'mail.send',
            'state': 'FAILED',
            'progress': {'percent': 100, 'description': 'SMTP not configured'},
            'result': null,
            'error': 'Outgoing SMTP server is not configured yet.',
          };
          replyOk(jobId);
        } else {
          replyOk(state.completeInstantJob('mail.send', 'Test email delivered'));
        }
      case 'alertservice.test':
        replyOk(true);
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
      default:
        return false;
    }
    return true;
  }
}
