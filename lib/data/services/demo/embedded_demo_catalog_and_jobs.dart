import 'dart:async';

import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

extension DemoCatalogAndJobsExtension on EmbeddedDemoTrueNasServer {
  void emitSimulatedContainerLogs(DemoPeerChannel socket, String eventName) {
    final samples = [
      '[INFO] Container runtime started (TrueNAS official app stream)',
      '[INFO] Listening on configured HTTP port — healthcheck OK',
      '[INFO] Ready to serve requests',
    ];
    for (var i = 0; i < samples.length; i++) {
      Timer(Duration(milliseconds: 25 + i * 35), () {
        if (!(state.subscriptions[socket]?.contains(eventName) ?? false)) return;
        sendFrame(socket, {
          'jsonrpc': '2.0',
          'method': 'collection_update',
          'params': {
            'collection': eventName,
            'msg': 'added',
            'fields': {
              'timestamp': DateTime.now().toUtc().toIso8601String(),
              'data': samples[i],
            },
          },
        });
      });
    }
  }

  List<Map<String, dynamic>> buildDemoCatalogApps(Set<String> installedNames) {
    return [
      {
        'name': 'immich',
        'title': 'Immich',
        'train': 'community',
        'latest_version': '1.14.78',
        'latest_app_version': 'v1.132.3',
        'latest_human_version': 'v1.132.3_1.14.78',
        'categories': ['media'],
        'tags': ['photos', 'backup'],
        'description': 'High performance self-hosted photo and video management solution.',
        'icon_url': '',
        'home': 'https://immich.app',
        'recommended': true,
        'installed': installedNames.contains('immich'),
        'healthy': true,
        'popularity_rank': 1,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'jellyfin',
        'title': 'Jellyfin',
        'train': 'community',
        'latest_version': '1.3.27',
        'latest_app_version': '10.10.7',
        'latest_human_version': '10.10.7_1.3.27',
        'categories': ['media'],
        'tags': ['media', 'movies', 'streaming'],
        'description': 'The Free Software Media System for movies, TV, and music.',
        'icon_url': '',
        'home': 'https://jellyfin.org',
        'recommended': true,
        'installed': installedNames.contains('jellyfin'),
        'healthy': true,
        'popularity_rank': 2,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'qbittorrent',
        'title': 'qBittorrent',
        'train': 'community',
        'latest_version': '1.4.25',
        'latest_app_version': '5.3.1',
        'latest_human_version': '5.3.1_1.4.25',
        'categories': ['media', 'utilities'],
        'tags': ['torrent', 'download'],
        'description': 'Free and reliable BitTorrent / PT downloader with WebUI.',
        'icon_url': '',
        'home': 'https://www.qbittorrent.org',
        'recommended': true,
        'installed': installedNames.contains('qbittorrent'),
        'healthy': true,
        'popularity_rank': 3,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'syncthing',
        'title': 'Syncthing',
        'train': 'stable',
        'latest_version': '1.2.15',
        'latest_app_version': '1.29.6',
        'latest_human_version': '1.29.6_1.2.15',
        'categories': ['storage'],
        'tags': ['sync', 'backup'],
        'description': 'Continuous encrypted peer-to-peer file synchronization.',
        'icon_url': '',
        'home': 'https://syncthing.net',
        'recommended': false,
        'installed': installedNames.contains('syncthing'),
        'healthy': true,
        'popularity_rank': 4,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'tailscale',
        'title': 'Tailscale',
        'train': 'community',
        'latest_version': '1.2.10',
        'latest_app_version': '1.82.5',
        'latest_human_version': '1.82.5_1.2.10',
        'categories': ['networking'],
        'tags': ['vpn', 'wireguard'],
        'description': 'Zero-config WireGuard mesh VPN to reach your NAS anywhere.',
        'icon_url': '',
        'home': 'https://tailscale.com',
        'recommended': false,
        'installed': installedNames.contains('tailscale'),
        'healthy': true,
        'popularity_rank': 5,
        'risks': const <Map<String, dynamic>>[],
      },
      {
        'name': 'vaultwarden',
        'title': 'Vaultwarden',
        'train': 'stable',
        'latest_version': '1.3.12',
        'latest_app_version': '1.33.2',
        'latest_human_version': '1.33.2_1.3.12',
        'categories': ['productivity'],
        'tags': ['passwords', 'security'],
        'description': 'Lightweight Bitwarden-compatible self-hosted password vault.',
        'icon_url': '',
        'home': 'https://github.com/dani-garcia/vaultwarden',
        'recommended': false,
        'installed': installedNames.contains('vaultwarden'),
        'healthy': true,
        'popularity_rank': 6,
        'risks': const <Map<String, dynamic>>[],
      },
    ];
  }

  Map<String, dynamic> buildDemoCatalogDetails(
    String appName, {
    String train = 'stable',
  }) {
    final catalog = buildDemoCatalogApps(const {});
    final base = catalog.firstWhere(
      (a) => a['name'] == appName,
      orElse: () => {
        'name': appName,
        'title': appName,
        'train': train,
        'latest_version': '1.0.0',
        'latest_app_version': '1.0.0',
        'latest_human_version': '1.0.0',
        'categories': ['utilities'],
        'tags': const <String>[],
        'description': 'Official TrueNAS application.',
        'icon_url': '',
        'home': '',
        'recommended': false,
        'installed': false,
        'healthy': true,
        'popularity_rank': 99,
        'risks': const <Map<String, dynamic>>[],
      },
    );
    final vk = base['latest_version']?.toString() ?? '1.0.0';
    final webPort = switch (appName) {
      'immich' => 30041,
      'jellyfin' => 30013,
      'qbittorrent' => 30024,
      'vaultwarden' => 30032,
      _ => 30100,
    };

    final appAttrs = <Map<String, dynamic>>[];
    final appDefaultValues = <String, dynamic>{};
    if (appName == 'immich') {
      appAttrs.addAll([
        {
          'variable': 'db_password',
          'label': 'Database Password',
          'description': 'PostgreSQL password for Immich',
          'schema': {'type': 'string', 'required': true, 'private': true, 'default': ''},
        },
        {
          'variable': 'redis_password',
          'label': 'Redis Password',
          'description': 'Redis password for Immich',
          'schema': {'type': 'string', 'required': true, 'private': true, 'default': ''},
        },
        {
          'variable': 'enable_ml',
          'label': 'Enable Machine Learning',
          'description': 'Enable smart search & face recognition',
          'schema': {'type': 'boolean', 'required': false, 'default': true},
        },
      ]);
      appDefaultValues.addAll({
        'db_password': '',
        'redis_password': '',
        'enable_ml': true,
      });
    }

    final storageKey = switch (appName) {
      'immich' => 'data',
      'qbittorrent' => 'downloads',
      _ => 'config',
    };
    final questions = _buildDemoCatalogQuestions(
      appName: appName,
      title: base['title']?.toString() ?? appName,
      webPort: webPort,
      storageKey: storageKey,
      appAttrs: appAttrs,
    );
    final values = _buildDemoCatalogDefaultValues(
      appName: appName,
      webPort: webPort,
      storageKey: storageKey,
      appDefaultValues: appDefaultValues,
    );

    // Match real TrueNAS `catalog.get_app_details`: response payload omits `train`.
    final detailBase = Map<String, dynamic>.from(base)..remove('train');
    return {
      ...detailBase,
      'versions': {
        vk: {
          'schema': {'questions': questions},
          'values': values,
        },
      },
    };
  }

  List<Map<String, dynamic>> _buildDemoCatalogStorageAttrs(
    String appName,
    String storageKey,
  ) =>
      [
        {
          'variable': storageKey,
          'label': switch (appName) {
            'immich' => 'Data Storage (Upload Location)',
            'qbittorrent' => 'Downloads Storage',
            _ => 'App Config Storage',
          },
          'schema': {
            'type': 'dict',
            'attrs': [
              {
                'variable': 'type',
                'label': 'Type',
                'schema': {
                  'type': 'string',
                  'required': true,
                  'default': 'ix_volume',
                  'enum': [
                    {'value': 'ix_volume', 'description': 'ixVolume'},
                    {'value': 'host_path', 'description': 'Host Path'},
                  ],
                },
              },
              {
                'variable': 'host_path_config',
                'label': 'Host Path Configuration',
                'schema': {
                  'type': 'dict',
                  'show_if': [
                    ['type', '=', 'host_path'],
                  ],
                  'attrs': [
                    {
                      'variable': 'path',
                      'label': 'Host Path',
                      'schema': {'type': 'hostpath', 'required': true},
                    },
                  ],
                },
              },
            ],
          },
        },
        {
          'variable': 'additional_storage',
          'label': 'Additional Storage',
          'schema': {'type': 'list', 'default': const <dynamic>[]},
        },
      ];

  List<Map<String, dynamic>> _buildDemoCatalogQuestions({
    required String appName,
    required String title,
    required int webPort,
    required String storageKey,
    required List<Map<String, dynamic>> appAttrs,
  }) =>
      [
        {
          'variable': 'TZ',
          'label': 'Timezone',
          'description': 'Timezone for the container',
          'schema': {'type': 'string', 'required': true, 'default': 'Etc/UTC'},
        },
        {
          'variable': appName,
          'label': '$title Configuration',
          'schema': {'type': 'dict', 'attrs': appAttrs},
        },
        {
          'variable': 'run_as',
          'label': 'Run As Context',
          'schema': {
            'type': 'dict',
            'attrs': [
              {
                'variable': 'user',
                'label': 'User ID',
                'schema': {'type': 'int', 'default': 568},
              },
              {
                'variable': 'group',
                'label': 'Group ID',
                'schema': {'type': 'int', 'default': 568},
              },
            ],
          },
        },
        {
          'variable': 'network',
          'label': 'Network Configuration',
          'schema': {
            'type': 'dict',
            'attrs': [
              {
                'variable': 'web_port',
                'label': 'WebUI Port',
                'schema': {
                  'type': 'dict',
                  'attrs': [
                    {
                      'variable': 'bind_mode',
                      'label': 'Port Bind Mode',
                      'schema': {'type': 'string', 'default': 'published'},
                    },
                    {
                      'variable': 'port_number',
                      'label': 'Port Number',
                      'schema': {
                        'type': 'int',
                        'default': webPort,
                        'required': true,
                      },
                    },
                  ],
                },
              },
            ],
          },
        },
        {
          'variable': 'storage',
          'label': 'Storage Configuration',
          'schema': {
            'type': 'dict',
            'attrs': _buildDemoCatalogStorageAttrs(appName, storageKey),
          },
        },
        {
          'variable': 'resources',
          'label': 'Resources Configuration',
          'schema': {
            'type': 'dict',
            'attrs': [
              {
                'variable': 'limits',
                'label': 'Limits',
                'schema': {
                  'type': 'dict',
                  'attrs': [
                    {
                      'variable': 'cpus',
                      'label': 'CPUs',
                      'schema': {'type': 'int', 'default': 2, 'required': true},
                    },
                    {
                      'variable': 'memory',
                      'label': 'Memory (MB)',
                      'schema': {'type': 'int', 'default': 4096, 'required': true},
                    },
                  ],
                },
              },
              if (appName == 'jellyfin' || appName == 'immich')
                {
                  'variable': 'gpus',
                  'label': 'GPU Configuration',
                  'schema': {
                    'type': 'dict',
                    'attrs': [
                      {
                        'variable': 'use_all_gpus',
                        'label': 'Passthrough non-NVIDIA GPUs',
                        'schema': {'type': 'boolean', 'default': false},
                      },
                    ],
                  },
                },
            ],
          },
        },
      ];

  Map<String, dynamic> _buildDemoCatalogDefaultValues({
    required String appName,
    required int webPort,
    required String storageKey,
    required Map<String, dynamic> appDefaultValues,
  }) =>
      {
        'TZ': 'Etc/UTC',
        appName: appDefaultValues,
        'run_as': {'user': 568, 'group': 568},
        'network': {
          'web_port': {
            'bind_mode': 'published',
            'port_number': webPort,
            'host_ips': const <String>[],
          },
        },
        'storage': {
          storageKey: {
            'type': 'ix_volume',
            'ix_volume_config': {
              'acl_enable': false,
              'dataset_name': storageKey,
            },
          },
          'additional_storage': const <dynamic>[],
        },
        'resources': {
          'limits': {'cpus': 2, 'memory': 4096},
          if (appName == 'jellyfin' || appName == 'immich')
            'gpus': {'use_all_gpus': false},
        },
      };

  void simulateJobLifecycle(
    int jobId, {
    required String method,
    required String midDesc,
    required String doneDesc,
    dynamic result = true,
  }) {
    Timer(const Duration(milliseconds: 200), () {
      if (!state.jobs.containsKey(jobId)) return;
      state.jobs[jobId] = {
        'id': jobId,
        'method': method,
        'state': 'RUNNING',
        'progress': {
          'percent': 65,
          'description': midDesc,
        },
        'result': null,
        'error': null,
      };
      broadcastCollectionUpdate('core.get_jobs', state.jobs[jobId]!);
    });
    Timer(const Duration(milliseconds: 450), () {
      if (!state.jobs.containsKey(jobId)) return;
      state.jobs[jobId] = {
        'id': jobId,
        'method': method,
        'state': 'SUCCESS',
        'progress': {
          'percent': 100,
          'description': doneDesc,
        },
        'result': result,
        'error': null,
      };
      broadcastCollectionUpdate('core.get_jobs', state.jobs[jobId]!);
    });
  }


  Map<String, dynamic> formatDatasetForVersion(Map<String, dynamic> ds) {
    final copy = Map<String, dynamic>.from(ds);
    if (isV27OrNewer) {
      final rawComments = copy.remove('comments');
      final existingUserProps = copy['user_properties'] is Map
          ? Map<String, dynamic>.from(copy['user_properties'] as Map)
          : <String, dynamic>{};
      if (rawComments != null) {
        existingUserProps['comments'] = rawComments;
      }
      copy['user_properties'] = existingUserProps;
    }
    return copy;
  }

  /// Emulates TrueNAS `core.get_methods` returning JSON Schema metadata for
  /// every PoolDeck-tracked RPC contract matching [versionString], with
  /// optional test overrides ([simulatedRemovedMethods] and
  /// [simulatedMethodSchemaOverrides]).
  Map<String, dynamic> buildSimulatedMethodsSchema({
    bool socketReadOnly = false,
  }) {
    if (methodsSchemaBuilder != null) {
      return methodsSchemaBuilder!(isReadOnlySession: socketReadOnly);
    }
    final dialect = TrueNasApiDialectFactory.forVersionString(versionString);
    final result = <String, dynamic>{};
    for (final c in dialect.expectedContracts) {
      if (simulatedRemovedMethods.contains(c.method)) continue;
      if (socketReadOnly && c.isWrite) continue;
      final accepts = <dynamic>[];
      if (c.payloadArgIndex != null) {
        for (var i = 0; i < c.payloadArgIndex!; i++) {
          accepts.add({'type': 'integer'});
        }
        final props = <String, dynamic>{};
        for (final e in c.sentPayloadKeys.entries) {
          final prop = <String, dynamic>{'type': e.value};
          final enums = c.sentEnumValues[e.key];
          if (enums != null && enums.isNotEmpty) {
            prop['enum'] = enums.toList(growable: false);
          }
          props[e.key] = prop;
        }
        accepts.add({
          'type': 'object',
          'properties': props,
          'required': const <String>[],
          'additionalProperties': true,
        });
      }
      result[c.method] = <String, dynamic>{
        'accepts': accepts,
        'returns': const {'type': 'object'},
        'roles': c.isWrite ? const ['FULL_ADMIN'] : const ['READONLY_ADMIN'],
        'filterable': c.method.endsWith('.query'),
      };
    }
    // Include read-only capability probe methods used by refineWithLiveMethods.
    for (final probe in <String>[
      'disk.temperatures',
      'disk.details',
      'update.available_versions',
      if (isV27OrNewer) ...[
        'privilege.become_readonly',
        'smb.status',
        'container.query',
        'truesearch.query',
        'sharing.webshare.query',
        'sharing.s3.query',
        if (!socketReadOnly) 'app.upgrade_bulk',
      ],
    ]) {
      if (simulatedRemovedMethods.contains(probe)) continue;
      result.putIfAbsent(
        probe,
        () => <String, dynamic>{
          'accepts': const <dynamic>[],
          'returns': const {'type': 'object'},
          'roles': const ['READONLY_ADMIN'],
          'filterable': probe.endsWith('.query'),
        },
      );
    }
    for (final override in simulatedMethodSchemaOverrides.entries) {
      if (simulatedRemovedMethods.contains(override.key)) continue;
      result[override.key] = override.value;
    }
    return result;
  }
}
