
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

extension DemoRpcVirtV27Extension on EmbeddedDemoTrueNasServer {
  bool tryHandleVirtAndV27Rpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    if (_tryHandleVmRpc(method, params, replyOk)) return true;
    return _tryHandleV27ContainerAndSearchRpc(method, params, replyOk, replyErr);
  }

  bool _tryHandleVmRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    switch (method) {
      case 'vm.status':
        final vid = (params.first as num).toInt();
        final found = state.vms.cast<Map<String, dynamic>?>().firstWhere(
              (v) => v != null && v['id'] == vid,
              orElse: () => null,
            );
        replyOk(found?['status'] ?? {'state': 'STOPPED'});
      case 'vm.supports_virtualization':
        replyOk(true);
      case 'vm.get_available_memory':
        replyOk(25769803776);
      case 'vm.maximum_supported_vcpus':
        replyOk(16);
      case 'vm.bootloader_options':
        replyOk({'UEFI': 'UEFI', 'UEFI_CSM': 'UEFI-CSM'});
      case 'vm.cpu_model_choices':
        replyOk({'Haswell': 'Haswell', 'EPYC': 'EPYC', 'Skylake-Client': 'Skylake'});
      case 'vm.random_mac':
        final suffix =
            (state.vmDeviceTable.nextId++ % 250).toRadixString(16).padLeft(2, '0');
        replyOk('00:a0:98:7a:3c:$suffix');
      case 'vm.clone':
        final vid = (params.first as num).toInt();
        final newName = params.length > 1 && params[1] != null
            ? params[1].toString()
            : 'vm-clone-${state.vmTable.nextId}';
        final src = state.vms.cast<Map<String, dynamic>?>().firstWhere(
              (v) => v != null && v['id'] == vid,
              orElse: () => null,
            );
        if (src != null) {
          final cloneId = state.vmTable.nextId++;
          state.vms.add({
            ...src,
            'id': cloneId,
            'name': newName,
            'status': {'state': 'STOPPED', 'pid': null},
          });
          for (final d in state.vmDevices.where((d) => d['vm'] == vid).toList()) {
            state.vmDevices.add({
              ...d,
              'id': state.vmDeviceTable.nextId++,
              'vm': cloneId,
            });
          }
        }
        replyOk(true);
      case 'vm.start':
        final vid = (params.first as num).toInt();
        for (final v in state.vms) {
          if (v['id'] == vid) v['status'] = {'state': 'RUNNING', 'pid': 5000 + vid};
        }
        replyOk(true);
      case 'vm.stop':
      case 'vm.poweroff':
        final vid = (params.first as num).toInt();
        for (final v in state.vms) {
          if (v['id'] == vid) v['status'] = {'state': 'STOPPED', 'pid': null};
        }
        replyOk(state.completeInstantJob(method, 'VM #$vid stopped.'));
      case 'vm.restart':
        final vid = (params.first as num).toInt();
        for (final v in state.vms) {
          if (v['id'] == vid) v['status'] = {'state': 'RUNNING', 'pid': 6000 + vid};
        }
        replyOk(state.completeInstantJob('vm.restart', 'VM #$vid restarted.'));
      case 'vm.device.disk_choices':
        replyOk({
          '/dev/zvol/tank/vm-haos-disk': 'tank/vm-haos-disk (32 GiB)',
        });
      case 'vm.device.nic_attach_choices':
        if (isV27OrNewer) {
          final bridges = state.stagedInterfaces
              .where((nic) => nic['type']?.toString().toUpperCase() == 'BRIDGE')
              .map((nic) => nic['name']?.toString() ?? '')
              .where((name) => name.isNotEmpty)
              .toList(growable: false);
          replyOk({
            'BRIDGE': bridges,
            'MACVLAN': const ['enp0s4', 'enp0s5'],
          });
        } else {
          replyOk({
            for (final nic in state.stagedInterfaces)
              nic['name'].toString(): '${nic['name']} (${nic['type']})',
          });
        }
      case 'vm.get_display_devices':
        final vid = (params.first as num).toInt();
        replyOk(
          state.vmDevices
              .where((d) {
                if (d['vm'] != vid) return false;
                final attrs = d['attributes'];
                final dtype =
                    (attrs is Map ? attrs['dtype'] : null) ?? d['dtype'];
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
        replyOk(List<Map<String, dynamic>>.from(state.experimentalInstances));
      default:
        return false;
    }
    return true;
  }

  bool _tryHandleV27ContainerAndSearchRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    bool requireV27() {
      if (!isV27OrNewer) {
        replyErr(-32601, 'Method "$method" does not exist');
        return false;
      }
      return true;
    }

    switch (method) {
      case 'container.device.query':
        if (!requireV27()) return true;
        final allDevs = <Map<String, dynamic>>[];
        for (final c in state.lxcContainers) {
          final devs = c['devices'];
          if (devs is List) {
            for (final d in devs.whereType<Map>()) {
              allDevs.add(Map<String, dynamic>.from(d));
            }
          }
        }
        replyOk(allDevs);
      case 'container.pool_choices':
        if (!requireV27()) return true;
        replyOk([for (final p in state.pools) p['name'].toString()]);
      case 'container.start':
        if (!requireV27()) return true;
        final cid = (params.first as num).toInt();
        for (final c in state.lxcContainers) {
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
        if (!requireV27()) return true;
        final cid = (params.first as num).toInt();
        for (final c in state.lxcContainers) {
          if (c['id'] == cid) {
            c['status'] = {
              'state': 'STOPPED',
              'pid': null,
              'domain_state': null,
            };
            break;
          }
        }
        replyOk(
          state.completeInstantJob(
            'container.stop',
            'Container stopped.',
            result: null,
          ),
        );
      case 'lxc.bridge_choices':
        if (!requireV27()) return true;
        replyOk({'[AUTO]': '[AUTO]', 'br0': 'br0'});
      case 'truesearch.status':
        if (!requireV27()) return true;
        replyOk({
          'running': state.webShareConfig['search'] != false,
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
              'entries': state.demoFiles.length,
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
        if (!requireV27()) return true;
        replyOk(_runDemoTrueSearchQuery(params));
      case 'webshare.bindip_choices':
        if (!requireV27()) return true;
        replyOk({'0.0.0.0': '0.0.0.0'});
      case 's3.bindip_choices':
        if (!requireV27()) return true;
        replyOk({'0.0.0.0': '0.0.0.0', '127.0.0.1': '127.0.0.1'});
      case 'sharing.s3.recoverable_buckets':
        if (!requireV27()) return true;
        replyOk(const <Map<String, dynamic>>[]);
      default:
        return false;
    }
    return true;
  }

  List<Map<String, dynamic>> _runDemoTrueSearchQuery(List<dynamic> params) {
    final req = params.isNotEmpty && params.first is Map
        ? Map<String, dynamic>.from(params.first as Map)
        : const <String, dynamic>{};
    final rootPath = req['path']?.toString() ?? '/mnt';
    final rawFilters =
        req['query-filters'] is List ? req['query-filters'] as List : const [];
    var needle = '';
    for (final f in rawFilters) {
      if (f is List && f.length >= 3 && f[0] == 'name') {
        needle = f[2].toString().replaceAll('(?i)', '').toLowerCase();
      }
    }
    final hits = <Map<String, dynamic>>[];
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final entry in state.demoFiles.entries) {
      if (!entry.key.startsWith(rootPath)) continue;
      final name = entry.key.split('/').last;
      if (needle.isNotEmpty && !name.toLowerCase().contains(needle)) continue;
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
    return hits;
  }
}
