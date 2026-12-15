part of 'embedded_demo_truenas_server.dart';

extension _EmbeddedDemoRpcSharesMaintenance on EmbeddedDemoTrueNasServer {
  bool _tryHandleSharesAndMaintenanceRpc(
    _DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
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
          return true;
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
            return true;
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
          return true;
        }
        _upsConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_upsConfig));
      default:
        return false;
    }
    return true;
  }
}
