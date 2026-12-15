part of 'embedded_demo_truenas_server.dart';

extension _EmbeddedDemoRpcAppsFiles on EmbeddedDemoTrueNasServer {
  bool _tryHandleAppsAndFilesRpc(
    _DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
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
          return true;
        }
        final appName = params.first.toString();
        if (_upToDateImageApps.contains(appName)) {
          replyOk(<String, dynamic>{});
          return true;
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
          return true;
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
          return true;
        }
        // Match real TrueNAS 25.10 wire contract: first arg MUST be a Map
        // `{'path': '/mnt/...', 'options': {'raise_chmod_error': false}}`.
        if (params.isEmpty || params.first is! Map) {
          replyErr(
            -32602,
            '[EINVAL] filesystem.mkdir expects a dict {"path": ..., "options": ...}',
          );
          return true;
        }
        final arg = Map<String, dynamic>.from(params.first as Map);
        final dirPath = arg['path']?.toString().trim() ?? '';
        if (!DatasetWritePolicy.isSafeMntPath(dirPath)) {
          replyErr(-32602, '[EINVAL] Directory must stay inside /mnt/');
          return true;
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
        return false;
    }
    return true;
  }
}
