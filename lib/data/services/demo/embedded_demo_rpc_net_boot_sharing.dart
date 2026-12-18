
import 'package:pooldeck/data/services/demo/embedded_demo_catalog_and_jobs.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

extension DemoRpcNetBootSharingExtension on EmbeddedDemoTrueNasServer {
  bool tryHandleNetBootAndSharingRpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    if (_tryHandleInterfaceRpc(method, params, replyOk)) return true;
    if (_tryHandleBootAndBlockRpc(method, params, replyOk)) return true;
    if (_tryHandlePoolOpsRpc(method, params, replyOk)) return true;
    return _tryHandleSnapshotAndReplaceRpc(method, params, replyOk, replyErr);
  }

  bool _tryHandleInterfaceRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    switch (method) {
      case 'interface.query':
        replyOk(DemoServerState.cloneListOfMaps(state.stagedInterfaces));
      case 'interface.choices':
        replyOk({
          for (final nic in state.stagedInterfaces)
            nic['name'].toString(): nic['name'].toString(),
        });
      case 'interface.bridge_members_choices':
        replyOk({
          for (final nic in state.stagedInterfaces.where((n) => n['type'] == 'PHYSICAL'))
            nic['name'].toString(): nic['name'].toString(),
        });
      case 'interface.websocket_interface':
        replyOk('enp1s0');
      case 'interface.websocket_local_ip':
        replyOk('192.168.1.50');
      case 'interface.has_pending_changes':
        replyOk(state.hasPendingNetworkChanges);
      case 'interface.checkin_waiting':
        if (state.networkCheckinDeadline == null) {
          replyOk(null);
        } else {
          final rem = state.networkCheckinDeadline!
                  .difference(DateTime.now())
                  .inMilliseconds /
              1000.0;
          if (rem <= 0) {
            state.stagedInterfaces =
                DemoServerState.cloneListOfMaps(state.committedInterfaces);
            state.hasPendingNetworkChanges = false;
            state.networkCheckinDeadline = null;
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
        state.stagedInterfaces.add(createdNic);
        state.hasPendingNetworkChanges = true;
        replyOk(createdNic);
      case 'interface.update':
        final nicId = params.first.toString();
        final patch = Map<String, dynamic>.from(params[1] as Map);
        Map<String, dynamic>? updatedNic;
        for (final n in state.stagedInterfaces) {
          if (n['id'] == nicId || n['name'] == nicId) {
            n.addAll(patch);
            if (patch.containsKey('aliases') && n['state'] is Map) {
              (n['state'] as Map)['aliases'] = patch['aliases'];
            }
            updatedNic = n;
            break;
          }
        }
        state.hasPendingNetworkChanges = true;
        replyOk(updatedNic ?? true);
      case 'interface.delete':
        final nicId = params.first.toString();
        state.stagedInterfaces
            .removeWhere((n) => n['id'] == nicId || n['name'] == nicId);
        state.hasPendingNetworkChanges = true;
        replyOk(nicId);
      case 'interface.commit':
        final opts = params.isNotEmpty && params.first is Map
            ? Map<String, dynamic>.from(params.first as Map)
            : const <String, dynamic>{};
        final rollback = opts['rollback'] as bool? ?? true;
        final timeoutSec = (opts['checkin_timeout'] as num?)?.toInt() ?? 60;
        if (rollback) {
          state.networkCheckinDeadline =
              DateTime.now().add(Duration(seconds: timeoutSec));
        } else {
          state.committedInterfaces =
              DemoServerState.cloneListOfMaps(state.stagedInterfaces);
          state.hasPendingNetworkChanges = false;
          state.networkCheckinDeadline = null;
        }
        replyOk(null);
      case 'interface.checkin':
        state.committedInterfaces =
            DemoServerState.cloneListOfMaps(state.stagedInterfaces);
        state.hasPendingNetworkChanges = false;
        state.networkCheckinDeadline = null;
        replyOk(null);
      case 'interface.rollback':
        state.stagedInterfaces =
            DemoServerState.cloneListOfMaps(state.committedInterfaces);
        state.hasPendingNetworkChanges = false;
        state.networkCheckinDeadline = null;
        replyOk(null);
      default:
        return false;
    }
    return true;
  }

  bool _tryHandleBootAndBlockRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    switch (method) {
      case 'network.general.summary':
        replyOk({
          'ips': {
            'enp1s0': {'IPV4': ['192.168.1.50/24']},
          },
          'default_routes': [state.networkGlobalConfig['ipv4gateway'] ?? '192.168.1.1'],
          'nameservers': [
            if ((state.networkGlobalConfig['nameserver1']?.toString() ?? '').isNotEmpty)
              state.networkGlobalConfig['nameserver1'],
            if ((state.networkGlobalConfig['nameserver2']?.toString() ?? '').isNotEmpty)
              state.networkGlobalConfig['nameserver2'],
          ],
        });
      case 'cronjob.run':
        final cid = (params.first as num).toInt();
        replyOk(
          state.completeInstantJob(
            'cronjob.run',
            'Cron job #$cid completed.',
            result: null,
          ),
        );
      case 'boot.environment.query':
        replyOk(List<Map<String, dynamic>>.from(state.bootEnvs));
      case 'boot.environment.activate':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final targetId = arg['id']?.toString() ?? '';
        for (final b in state.bootEnvs) {
          b['activated'] = (b['id'] == targetId);
        }
        replyOk(true);
      case 'boot.environment.keep':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final targetId = arg['id']?.toString() ?? '';
        final val = arg['value'] == true;
        for (final b in state.bootEnvs) {
          if (b['id'] == targetId) b['keep'] = val;
        }
        replyOk(true);
      case 'boot.environment.clone':
        final arg = Map<String, dynamic>.from(params.first as Map);
        final targetName = arg['target']?.toString() ?? 'boot-clone';
        state.bootEnvs.add({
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
        state.bootEnvs.removeWhere(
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
              {'type': 'DISK', 'children': [{'disk': 'nvme0n1p3'}]},
            ],
          },
        });
      case 'boot.scrub':
        replyOk(
          state.completeInstantJob(
            'boot.scrub',
            'boot-pool scrub finished.',
            result: null,
          ),
        );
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
      default:
        return false;
    }
    return true;
  }

  bool _tryHandlePoolOpsRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    switch (method) {
      case 'pool.import_find':
        replyOk(
          state.completeInstantJob(
            'pool.import_find',
            'Scanned importable pools',
            result: List<Map<String, dynamic>>.from(state.importablePools),
          ),
        );
      case 'pool.import_pool':
        _handlePoolImportRpc(params, replyOk);
      case 'pool.expand':
        final pid = (params.first as num).toInt();
        for (final p in state.pools) {
          if (p['id'] == pid) {
            p['size'] = ((p['size'] as num?)?.toInt() ?? 0) + 2000000000000;
            p['free'] = ((p['free'] as num?)?.toInt() ?? 0) + 2000000000000;
          }
        }
        replyOk(state.completeInstantJob('pool.expand', 'Expanded pool #$pid capacity.'));
      case 'pool.attach':
        final pid = (params.first as num).toInt();
        final opts = Map<String, dynamic>.from(params[1] as Map);
        final vdevGuid = opts['target_vdev']?.toString() ?? '';
        final newDisk = opts['new_disk']?.toString() ?? '';
        for (final p in state.pools) {
          if (p['id'] == pid) {
            final dataVdevs = ((p['topology'] as Map)['data'] as List);
            for (final v in dataVdevs) {
              if (v['guid'] == vdevGuid || dataVdevs.length == 1) {
                v['type'] = 'MIRROR';
                (v['children'] as List).add({
                  'guid': 'guid-attached-$newDisk',
                  'name': '${newDisk}p1',
                  'status': 'ONLINE',
                  'disk': newDisk,
                });
                break;
              }
            }
            for (final d in state.disks) {
              if (d['name'] == newDisk) d['pool'] = p['name'];
            }
          }
        }
        replyOk(state.completeInstantJob('pool.attach', 'Attached $newDisk to pool #$pid.'));
      case 'pool.export':
        final pid = (params.first as num).toInt();
        final opts = params.length > 1 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final destroy = opts['destroy'] == true;
        final exported = state.pools.cast<Map<String, dynamic>?>().firstWhere(
              (p) => p != null && p['id'] == pid,
              orElse: () => null,
            );
        if (exported != null) {
          state.pools.removeWhere((p) => p['id'] == pid);
          if (!destroy) {
            state.importablePools.add({
              'guid': 'exported-pool-$pid',
              'name': exported['name'],
              'status': 'ONLINE',
              'hostname': hostname,
              'vdev_summary': 'Exported ZFS Pool',
            });
          }
        }
        replyOk(state.completeInstantJob('pool.export', 'Exported pool #$pid.'));
      case 'pool.is_upgraded':
        final pid = (params.first as num).toInt();
        replyOk(state.poolUpgradedState[pid] ?? true);
      case 'pool.upgrade':
        final pid = (params.first as num).toInt();
        state.poolUpgradedState[pid] = true;
        replyOk(true);
      default:
        return false;
    }
    return true;
  }

  void _handlePoolImportRpc(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    final arg = Map<String, dynamic>.from(params.first as Map);
    final guid = arg['guid']?.toString() ?? '';
    final found = state.importablePools
        .cast<Map<String, dynamic>?>()
        .firstWhere((p) => p != null && p['guid'] == guid, orElse: () => null);
    if (found != null) {
      state.importablePools.removeWhere((p) => p['guid'] == guid);
      final importedId = state.nextPoolId++;
      state.pools.add({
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
      state.poolUpgradedState[importedId] = false;
    }
    replyOk(state.completeInstantJob('pool.import_pool', 'Imported pool cleanly.'));
  }

  bool _tryHandleSnapshotAndReplaceRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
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
        state.snapshots.insert(0, snap);
        replyOk(snap);
      case 'pool.snapshot.clone':
        final payload = Map<String, dynamic>.from(params.first as Map);
        final dst = payload['dataset_dst'].toString();
        final poolName = dst.split('/').first;
        state.datasets.add({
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
        final beforeLen = state.snapshots.length;
        state.snapshots.removeWhere((s) => s['id']?.toString() == snapId);
        if (state.snapshots.length == beforeLen) {
          replyErr(2, 'Snapshot "$snapId" does not exist');
        } else {
          replyOk(true);
        }
      case 'pool.offline':
        final poolId = (params.first as num).toInt();
        final label = (params[1] as Map)['label'].toString();
        for (final p in state.pools) {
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
        _handlePoolReplaceRpc(params, replyOk);
      default:
        return false;
    }
    return true;
  }

  void _handlePoolReplaceRpc(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    final poolId = (params.first as num).toInt();
    final opts = Map<String, dynamic>.from(params[1] as Map);
    final label = opts['label'].toString();
    final newDiskRef = opts['disk'].toString();
    final matchedDisk = state.disks.cast<Map<String, dynamic>?>().firstWhere(
          (d) =>
              d != null &&
              (d['identifier'] == newDiskRef || d['name'] == newDiskRef),
          orElse: () => null,
        );
    final newDiskName = matchedDisk?['name']?.toString() ?? newDiskRef;
    for (final p in state.pools) {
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
        if (matchedDisk != null) matchedDisk['pool'] = p['name'];
      }
    }
    final jobId = state.nextJobId++;
    state.jobs[jobId] = {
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
    simulateJobLifecycle(
      jobId,
      method: 'pool.replace',
      midDesc: 'Rebuilding redundant blocks onto $newDiskName...',
      doneDesc: 'Drive replacement complete — pool is ONLINE and healthy!',
    );
  }
}
