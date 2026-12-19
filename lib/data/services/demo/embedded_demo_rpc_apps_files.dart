
import 'package:pooldeck/data/services/demo/embedded_demo_catalog_and_jobs.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';

const String _kDemoAppUpgradeChangelog = '''
### v1.9.0 Upgrade Highlights

- **Security**: Updated base container image and OpenSSL dependencies.
- **Reliability**: Faster startup checks for `app.upgrade` deployments.
- Review [TrueNAS Apps Docs](https://www.truenas.com/docs/) before applying.
''';

extension DemoRpcAppsFilesExtension on EmbeddedDemoTrueNasServer {
  bool tryHandleAppsAndFilesRpc(
    DemoPeerChannel socket,
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    if (_tryHandleDockerAndCatalogRpc(method, params, replyOk, replyErr)) {
      return true;
    }
    if (_tryHandleAppLifecycleRpc(method, params, replyOk, replyErr)) {
      return true;
    }
    if (_tryHandleAppMutationRpc(method, params, replyOk, replyErr)) {
      return true;
    }
    return _tryHandleFilesAndReportingRpc(method, params, replyOk, replyErr);
  }

  bool _tryHandleDockerAndCatalogRpc(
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
          'pool': state.dockerPool,
          'dataset': state.dockerPool != null ? '${state.dockerPool}/ix-apps' : null,
          'nvidia': false,
        });
      case 'docker.status':
        replyOk({
          'status': state.dockerPool != null ? 'RUNNING' : 'UNCONFIGURED',
          'description': state.dockerPool != null
              ? 'Docker service is running'
              : 'Application(s) are not configured',
        });
      case 'docker.update':
        final payload = Map<String, dynamic>.from(params.first as Map);
        state.dockerPool = payload['pool']?.toString();
        final jobId = state.nextJobId++;
        state.jobs[jobId] = {
          'id': jobId,
          'method': 'docker.update',
          'state': 'RUNNING',
          'progress': {
            'percent': 35,
            'description': 'Initializing Docker Apps engine on "${state.dockerPool}"...',
          },
          'result': null,
          'error': null,
        };
        replyOk(jobId);
        simulateJobLifecycle(
          jobId,
          method: 'docker.update',
          midDesc: 'Starting container runtime...',
          doneDesc: 'Docker Apps engine is ready on "${state.dockerPool}".',
        );
      case 'app.query':
        replyOk(List<Map<String, dynamic>>.from(state.apps));
      case 'app.used_ports':
        final used = <Map<String, dynamic>>[];
        for (final app in state.apps) {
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
        final installedCatalogNames = state.apps
            .map((a) => (a['metadata'] is Map ? (a['metadata'] as Map)['name'] : null) ?? a['name'])
            .map((e) => e.toString())
            .toSet();
        replyOk(buildDemoCatalogApps(installedCatalogNames));
      case 'catalog.get_app_details':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final train = opts['train']?.toString() ?? 'stable';
        final catalogEntry = buildDemoCatalogApps(const {})
            .where((a) => a['name'] == appName)
            .firstOrNull;
        if (catalogEntry != null && catalogEntry['train'] != train) {
          replyErr(
            -32000,
            '[ENOENT] Unable to locate "$appName" at /mnt/.ix-apps/truenas_catalog/trains/$train/$appName',
          );
          break;
        }
        replyOk(buildDemoCatalogDetails(appName, train: train));
      case 'catalog.sync':
        replyOk(
          state.completeInstantJob(
            'catalog.sync',
            'Official TrueNAS catalog synced.',
            result: null,
          ),
        );
      case 'app.gpu_choices':
        replyOk(<String, dynamic>{});
      default:
        return false;
    }
    return true;
  }

  bool _tryHandleAppLifecycleRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'app.create':
        _handleAppCreateRpc(params, replyOk, replyErr);
      case 'app.upgrade_summary':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final existing = state.apps.cast<Map<String, dynamic>?>().firstWhere(
              (a) => a != null && a['name'] == appName,
              orElse: () => null,
            );
        final curVer = existing?['human_version']?.toString() ?? '1.0.0';
        replyOk({
          'latest_version': '1.9.0',
          'latest_human_version': '$curVer -> 1.9.0',
          'upgrade_version': '1.9.0',
          'upgrade_human_version': '1.9.0',
          'changelog': _kDemoAppUpgradeChangelog,
          'available_versions_for_upgrade': [
            {'version': '1.9.0', 'human_version': '1.9.0'},
          ],
        });
      case 'app.rollback_versions':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        replyOk(List<String>.from(state.appRollbackVersions[appName] ?? const <String>[]));
      case 'app.rollback':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final opts = params.length >= 2 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final targetVer = opts['app_version']?.toString() ?? '1.0.0';
        for (final app in state.apps) {
          if (app['name'] == appName) {
            app['human_version'] = targetVer;
            app['upgrade_available'] = true;
            app['state'] = 'RUNNING';
          }
        }
        replyOk(
          state.completeInstantJob(
            'app.rollback',
            'Rolled back "$appName" to $targetVer.',
            result: null,
          ),
        );
      case 'app.convert_to_custom':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        for (final app in state.apps) {
          if (app['name'] == appName) {
            app['custom_app'] = true;
            app['upgrade_available'] = false;
            app['human_version'] = 'custom-compose';
            state.appConfigs[appName] = <String, dynamic>{
              'custom_compose_config_string':
                  'services:\n  $appName:\n    image: $appName/$appName:1.0\n    restart: unless-stopped\n',
            };
          }
        }
        state.appRollbackVersions.remove(appName);
        replyOk(
          state.completeInstantJob(
            'app.convert_to_custom',
            'Converted "$appName" to Custom Compose.',
            result: null,
          ),
        );
      case 'app.outdated_docker_images':
        _handleOutdatedDockerImagesRpc(params, replyOk, replyErr);
      case 'app.pull_images':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        state.upToDateImageApps.add(appName);
        for (final app in state.apps) {
          if (app['name'] == appName) app['state'] = 'RUNNING';
        }
        replyOk(
          state.completeInstantJob(
            'app.pull_images',
            'Pulled latest container images for "$appName".',
            result: null,
          ),
        );
      case 'app.start':
        final appName = params.first.toString();
        for (final app in state.apps) {
          if (app['name'] == appName) app['state'] = 'RUNNING';
        }
        replyOk(
          state.completeInstantJob('app.start', 'Started "$appName".', result: null),
        );
      case 'app.stop':
        final appName = params.first.toString();
        for (final app in state.apps) {
          if (app['name'] == appName) app['state'] = 'STOPPED';
        }
        replyOk(
          state.completeInstantJob('app.stop', 'Stopped "$appName".', result: null),
        );
      default:
        return false;
    }
    return true;
  }

  void _handleOutdatedDockerImagesRpc(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    if (params.isEmpty || params.first.toString().trim().isEmpty) {
      replyErr(-32602, '[EINVAL] app_name: Field required');
      return;
    }
    final appName = params.first.toString();
    if (state.upToDateImageApps.contains(appName)) {
      replyOk(<String, dynamic>{});
      return;
    }
    final existing = state.apps.cast<Map<String, dynamic>?>().firstWhere(
          (a) => a != null && a['name'] == appName,
          orElse: () => null,
        );
    final out = <String, dynamic>{};
    if (existing != null && existing['custom_app'] == true) {
      final aw = existing['active_workloads'];
      if (aw is Map && aw['container_details'] is List) {
        for (final c in (aw['container_details'] as List).whereType<Map>()) {
          final img = c['image']?.toString() ?? '';
          if (img.isNotEmpty) out[img] = true;
        }
      }
    }
    replyOk(out);
  }

  void _handleAppCreateRpc(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    final payload = Map<String, dynamic>.from(params.first as Map);
    final appName = payload['app_name'].toString();
    final isCustom = payload['custom_app'] as bool? ?? true;
    final hostPorts = <int>[];
    final images = <String>[];
    var humanVersion = 'custom-compose';
    String? catalogAppName;
    String? train;

    if (!isCustom) {
      catalogAppName = payload['catalog_app']?.toString() ?? appName;
      train = payload['train']?.toString() ?? 'stable';
      final catalogEntry = buildDemoCatalogApps(const {})
          .where((a) => a['name'] == catalogAppName)
          .firstOrNull;
      if (catalogEntry != null && catalogEntry['train'] != train) {
        replyErr(
          -32000,
          '[ENOENT] Unable to locate "$catalogAppName" at /mnt/.ix-apps/truenas_catalog/trains/$train/$catalogAppName',
        );
        return;
      }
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
      state.appRollbackVersions[appName] = ['1.1.0', '1.0.5'];
    } else {
      final yaml = payload['custom_compose_config_string']?.toString() ?? '';
      hostPorts.addAll(
        RegExp(r'["\x27]?(\d{2,5}):\d{2,5}["\x27]?')
            .allMatches(yaml)
            .map((m) => int.tryParse(m.group(1) ?? ''))
            .whereType<int>(),
      );
      images.addAll(
        RegExp(r'image:\s*([^\s#]+)')
            .allMatches(yaml)
            .map((m) => m.group(1)?.trim() ?? '')
            .where((s) => s.isNotEmpty),
      );
    }

    final primaryPort = hostPorts.isNotEmpty ? hostPorts.first : null;
    state.apps.removeWhere((a) => a['name'] == appName);
    final appRecord = <String, dynamic>{
      'id': appName,
      'name': appName,
      'state': 'RUNNING',
      'custom_app': isCustom,
      'human_version': humanVersion,
      'upgrade_available': !isCustom,
      if (!isCustom)
        'metadata': {'name': catalogAppName, 'train': train, 'icon': ''},
      'portals': primaryPort != null
          ? {'Web UI': 'http://127.0.0.1:$primaryPort'}
          : const <String, String>{},
      'active_workloads': {
        'container_details': images.map((img) => {'image': img}).toList(),
        'used_ports': [
          {'host_ports': hostPorts.map((p) => {'host_port': p}).toList()},
        ],
      },
    };
    state.apps.add(appRecord);
    state.appConfigs[appName] = isCustom
        ? <String, dynamic>{
            'custom_compose_config_string':
                payload['custom_compose_config_string']?.toString() ?? '',
          }
        : Map<String, dynamic>.from(
            payload['values'] is Map
                ? payload['values'] as Map
                : const <String, dynamic>{},
          );
    final jobId = state.nextJobId++;
    state.jobs[jobId] = {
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
    simulateJobLifecycle(
      jobId,
      method: 'app.create',
      midDesc: isCustom
          ? 'Starting Docker Compose stack "$appName"...'
          : 'Deploying official TrueNAS app "$appName"...',
      doneDesc: 'App "$appName" is running!',
      result: appRecord,
    );
  }

  bool _tryHandleAppMutationRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
      case 'app.config':
        final appName = params.isNotEmpty ? params.first.toString() : '';
        final existing = state.appConfigs[appName];
        if (existing != null) {
          replyOk(Map<String, dynamic>.from(existing));
        } else {
          final found = state.apps.where((a) => a['name'] == appName).firstOrNull;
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
        _handleAppUpdateRpc(params, replyOk);
      case 'app.redeploy':
        final appName = params.first.toString();
        for (final app in state.apps) {
          if (app['name'] == appName) app['state'] = 'RUNNING';
        }
        replyOk(
          state.completeInstantJob(
            'app.redeploy',
            'Restarted "$appName".',
            result: null,
          ),
        );
      case 'app.upgrade':
        final appName = params.first.toString();
        for (final app in state.apps) {
          if (app['name'] == appName) {
            app['upgrade_available'] = false;
            app['state'] = 'RUNNING';
          }
        }
        replyOk(
          state.completeInstantJob(
            'app.upgrade',
            'Upgraded "$appName".',
            result: null,
          ),
        );
      case 'app.upgrade_bulk':
        _handleAppUpgradeBulkRpc(params, replyOk, replyErr);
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
      case 'app.delete':
        final appName = params.first.toString();
        final opts = params.length > 1 && params[1] is Map
            ? Map<String, dynamic>.from(params[1] as Map)
            : const <String, dynamic>{};
        final existing = state.apps.where((a) => a['name'] == appName).firstOrNull;
        final isCustom = existing?['custom_app'] == true;
        if (opts['force_remove_custom_app'] == true && !isCustom) {
          final jobId = state.nextJobId++;
          state.jobs[jobId] = {
            'id': jobId,
            'method': 'app.delete',
            'state': 'FAILED',
            'progress': {'percent': 0, 'description': ''},
            'result': null,
            'error':
                '[EINVAL] `force_remove_custom_app` flag is only valid for a custom app',
          };
          replyOk(jobId);
          return true;
        }
        state.apps.removeWhere((a) => a['name'] == appName);
        replyOk(
          state.completeInstantJob('app.delete', 'Removed "$appName".', result: null),
        );
      default:
        return false;
    }
    return true;
  }

  void _handleAppUpdateRpc(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    final appName = params.isNotEmpty ? params.first.toString() : '';
    final updatePayload = params.length >= 2 && params[1] is Map
        ? Map<String, dynamic>.from(params[1] as Map)
        : const <String, dynamic>{};
    final nextYaml = updatePayload['custom_compose_config_string']?.toString();
    if (nextYaml != null && nextYaml.trim().isNotEmpty) {
      state.appConfigs[appName] = <String, dynamic>{
        'custom_compose_config_string': nextYaml,
      };
      final hostPorts = RegExp(r'["\x27]?(\d{2,5}):\d{2,5}["\x27]?')
          .allMatches(nextYaml)
          .map((m) => int.tryParse(m.group(1) ?? ''))
          .whereType<int>()
          .toList();
      final images = RegExp(r'image:\s*([^\s#]+)')
          .allMatches(nextYaml)
          .map((m) => m.group(1)?.trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
      for (final app in state.apps) {
        if (app['name'] == appName) {
          app['state'] = 'RUNNING';
          app['active_workloads'] = {
            'container_details': images.map((img) => {'image': img}).toList(),
            'used_ports': [
              {'host_ports': hostPorts.map((p) => {'host_port': p}).toList()},
            ],
          };
        }
      }
    } else if (updatePayload['values'] is Map) {
      state.appConfigs[appName] =
          Map<String, dynamic>.from(updatePayload['values'] as Map);
    }
    replyOk(
      state.completeInstantJob(
        'app.update',
        'Updated configuration for "$appName".',
        result: null,
      ),
    );
  }

  void _handleAppUpgradeBulkRpc(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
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
      for (final app in state.apps) {
        if (app['name'] == name) {
          app['upgrade_available'] = false;
          app['state'] = 'RUNNING';
          matched = Map<String, dynamic>.from(app);
        }
      }
      results.add({'app_name': name, 'error': null, 'result': matched});
    }
    lastBulkUpgradeCount = upgradedNames.length;
    replyOk(
      state.completeInstantJob(
        'app.upgrade_bulk',
        'Upgraded ${upgradedNames.length} app(s).',
        result: results,
      ),
    );
  }

  bool _tryHandleFilesAndReportingRpc(
    String method,
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  ) {
    switch (method) {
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
        if (state.demoFiles.containsKey(target)) {
          final bytes = state.demoFiles[target]!;
          replyOk({
            'realpath': target,
            'type': 'FILE',
            'size': bytes.length,
            'mtime': DateTime.now().millisecondsSinceEpoch / 1000.0,
            'user': 'root',
            'group': 'root',
            'acl': true,
          });
        } else if (state.demoDirs.contains(target) ||
            state.datasets.any((d) => d['mountpoint'] == target)) {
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
        state.demoDirs.add(dirPath);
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
        _handleListdirRpc(params, replyOk);
      case 'reporting.get_data':
        replyOk(_buildDemoReportingData());
      case 'pool.scrub':
        final poolId = params.isNotEmpty ? params.first : 1;
        replyOk(
          state.completeInstantJob('pool.scrub', 'Scrub started for pool #$poolId.'),
        );
      case 'system.reboot':
        replyOk(null);
      case 'system.shutdown':
        replyOk(null);
      default:
        return false;
    }
    return true;
  }

  void _handleListdirRpc(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
  ) {
    final rawDirPath = params.isNotEmpty ? params.first.toString() : '/mnt';
    final dirPath = rawDirPath.endsWith('/') && rawDirPath.length > 1
        ? rawDirPath.substring(0, rawDirPath.length - 1)
        : rawDirPath;
    final entriesByName = <String, Map<String, dynamic>>{};
    final prefix = '$dirPath/';
    for (final d in state.demoDirs) {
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
    for (final f in state.demoFiles.entries) {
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
  }

  List<Map<String, dynamic>> _buildDemoReportingData() {
    // Match real TrueNAS 25.10 wire shape: NO inline `units` field; memory
    // and arcsize in Bytes; interfaces in Kilobits/s (with idle enp0s5 and
    // active enp1s0 so multi-NIC active-interface selection is always tested).
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    const cpuSamples = [12, 16, 14, 21, 19, 26, 22, 18, 15, 20, 17, 14];
    const gib = 1024.0 * 1024.0 * 1024.0;
    return [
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
          [nowSec - 30, 102400.0, 33600.0],
          [nowSec, 147200.0, 48800.0],
        ],
      },
    ];
  }
}
