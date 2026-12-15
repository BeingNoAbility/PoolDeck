part of 'embedded_demo_truenas_server.dart';

extension _EmbeddedDemoRpcVirtV27 on EmbeddedDemoTrueNasServer {
  bool _tryHandleVirtAndV27Rpc(
    _DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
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
          return true;
        }
        replyOk(EmbeddedDemoTrueNasServer._cloneListOfMaps(_lxcContainers));
      case 'container.device.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.device.query" does not exist');
          return true;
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
          return true;
        }
        replyOk([for (final p in _pools) p['name'].toString()]);
      case 'container.start':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "container.start" does not exist');
          return true;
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
          return true;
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
          return true;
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
          return true;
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
          return true;
        }
        replyOk(Map<String, dynamic>.from(_lxcConfig));
      case 'lxc.bridge_choices':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "lxc.bridge_choices" does not exist');
          return true;
        }
        replyOk({'br0': 'br0'});
      case 'lxc.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "lxc.update" does not exist');
          return true;
        }
        final patch = Map<String, dynamic>.from(params.first as Map);
        _lxcConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_lxcConfig));
      case 'truesearch.status':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "truesearch.status" does not exist');
          return true;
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
          return true;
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
          return true;
        }
        replyOk(Map<String, dynamic>.from(_webShareConfig));
      case 'webshare.bindip_choices':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "webshare.bindip_choices" does not exist');
          return true;
        }
        replyOk({'0.0.0.0': '0.0.0.0'});
      case 'webshare.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "webshare.update" does not exist');
          return true;
        }
        final patch = Map<String, dynamic>.from(params.first as Map);
        _webShareConfig.addAll(patch);
        replyOk(Map<String, dynamic>.from(_webShareConfig));
      case 'sharing.webshare.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.webshare.query" does not exist');
          return true;
        }
        replyOk(EmbeddedDemoTrueNasServer._cloneListOfMaps(_webShares));
      case 'sharing.webshare.create':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.webshare.create" does not exist');
          return true;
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
          return true;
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
          return true;
        }
        final wid = (params.first as num).toInt();
        _webShares.removeWhere((w) => w['id'] == wid);
        replyOk(null);
      case 's3.config':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.config" does not exist');
          return true;
        }
        replyOk(Map<String, dynamic>.from(_s3Config));
      case 's3.bindip_choices':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.bindip_choices" does not exist');
          return true;
        }
        replyOk({'0.0.0.0': '0.0.0.0', '127.0.0.1': '127.0.0.1'});
      case 's3.update':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.update" does not exist');
          return true;
        }
        final patch = Map<String, dynamic>.from(params.first as Map);
        _s3Config.addAll(patch);
        replyOk(Map<String, dynamic>.from(_s3Config));
      case 's3.accesskey.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.accesskey.query" does not exist');
          return true;
        }
        replyOk(EmbeddedDemoTrueNasServer._cloneListOfMaps(_s3AccessKeys));
      case 's3.accesskey.create':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "s3.accesskey.create" does not exist');
          return true;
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
          return true;
        }
        final kid = (params.first as num).toInt();
        _s3AccessKeys.removeWhere((k) => k['id'] == kid);
        replyOk(true);
      case 'sharing.s3.query':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.s3.query" does not exist');
          return true;
        }
        replyOk(EmbeddedDemoTrueNasServer._cloneListOfMaps(_s3Buckets));
      case 'sharing.s3.recoverable_buckets':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.s3.recoverable_buckets" does not exist');
          return true;
        }
        replyOk(const <Map<String, dynamic>>[]);
      case 'sharing.s3.create':
        if (!isV27OrNewer) {
          replyErr(-32601, 'Method "sharing.s3.create" does not exist');
          return true;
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
          return true;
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
          return true;
        }
        final bid = (params.first as num).toInt();
        _s3Buckets.removeWhere((b) => b['id'] == bid);
        replyOk(true);
      default:
        return false;
    }
    return true;
  }
}
