part of 'embedded_demo_truenas_server.dart';

extension _EmbeddedDemoRpcNetBootSharing on EmbeddedDemoTrueNasServer {
  bool _tryHandleNetBootAndSharingRpc(
    _DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'interface.query':
        replyOk(EmbeddedDemoTrueNasServer._cloneListOfMaps(_stagedInterfaces));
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
            _stagedInterfaces = EmbeddedDemoTrueNasServer._cloneListOfMaps(_committedInterfaces);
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
          _committedInterfaces = EmbeddedDemoTrueNasServer._cloneListOfMaps(_stagedInterfaces);
          _hasPendingNetworkChanges = false;
          _networkCheckinDeadline = null;
        }
        replyOk(null);
      case 'interface.checkin':
        _committedInterfaces = EmbeddedDemoTrueNasServer._cloneListOfMaps(_stagedInterfaces);
        _hasPendingNetworkChanges = false;
        _networkCheckinDeadline = null;
        replyOk(null);
      case 'interface.rollback':
        _stagedInterfaces = EmbeddedDemoTrueNasServer._cloneListOfMaps(_committedInterfaces);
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
      default:
        return false;
    }
    return true;
  }
}
