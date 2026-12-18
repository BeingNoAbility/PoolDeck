import 'dart:convert';
import 'dart:developer' as developer;

import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';

/// Repository owning the TrueNAS Docker Apps engine, official app catalog,
/// Custom Compose deployment, container inspection, and live container logs.
class AppsAndCatalogRepository {
  AppsAndCatalogRepository({
    required this.sessionRepository,
    required this.storageRepository,
    this.curatedAppsUseCase = const CuratedAppsUseCase(),
  });

  final SessionRepository sessionRepository;
  final StorageAndSpacesRepository storageRepository;
  final CuratedAppsUseCase curatedAppsUseCase;

  TrueNasRpcClient get _rpc => sessionRepository.rpcClient;

  /// Parses TrueNAS `app.container_ids` across 25.10/27.0 wire shapes:
  /// TrueNAS 25.10 returns a JSON Map keyed by container ID, while some builds
  /// or mocks return a List of IDs or Maps.
  static List<String> parseAppContainerIds(dynamic raw) {
    if (raw is Map) {
      final out = <String>[];
      for (final entry in raw.entries) {
        String id = entry.key.toString().trim();
        if (entry.value is Map) {
          final nested = (entry.value as Map)['id']?.toString().trim();
          if (nested != null && nested.isNotEmpty) id = nested;
        }
        if (id.isNotEmpty) out.add(id);
      }
      return out;
    }
    if (raw is List) {
      final out = <String>[];
      for (final item in raw) {
        if (item is Map) {
          final id = item['id']?.toString().trim();
          if (id != null && id.isNotEmpty) out.add(id);
        } else {
          final id = item.toString().trim();
          if (id.isNotEmpty) out.add(id);
        }
      }
      return out;
    }
    return const [];
  }

  // --- Docker Engine & Installed Apps ---

  Future<DockerStatusDto> fetchDockerStatus() async {
    sessionRepository.requireClient();
    final results = await Future.wait<dynamic>([
      _rpc.call('docker.status'),
      _rpc.call('docker.config'),
    ]);
    final statusMap = results[0] is Map
        ? Map<String, dynamic>.from(results[0] as Map)
        : const <String, dynamic>{};
    final configMap = results[1] is Map
        ? Map<String, dynamic>.from(results[1] as Map)
        : const <String, dynamic>{};
    return DockerStatusDto.fromResponses(
      statusJson: statusMap,
      configJson: configMap,
    );
  }

  Stream<TrueNasJobProgress> configureAppsPool(String poolName) {
    sessionRepository.requireClient();
    return _rpc.callJob('docker.update', [
      {'pool': poolName},
    ]);
  }

  Future<List<InstalledAppDto>> fetchInstalledApps() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('app.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(InstalledAppDto.fromJson)
        .toList();
  }

  Future<Set<int>> fetchUsedAppPorts() async {
    if (sessionRepository.client == null) return const {};
    try {
      final raw = await _rpc.call('app.used_ports');
      if (raw is! List) return const {};
      final ports = <int>{};
      for (final item in raw) {
        if (item is num) {
          ports.add(item.toInt());
        } else if (item is Map && item['port'] is num) {
          ports.add((item['port'] as num).toInt());
        }
      }
      return ports;
    } catch (_) {
      return const {};
    }
  }

  Stream<TrueNasJobProgress> deployCustomComposeApp({
    required String appName,
    required String composeYaml,
    String? grantServiceUidMountPath,
    List<String> grantAclMountPaths = const [],
    int? serviceRunAsUid,
    int? serviceRunAsGid,
  }) async* {
    sessionRepository.requireClient();
    final allAclPaths = <String>{
      if (grantServiceUidMountPath != null &&
          grantServiceUidMountPath.startsWith('/mnt/'))
        grantServiceUidMountPath,
      for (final p in grantAclMountPaths)
        if (p.trim().startsWith('/mnt/')) p.trim(),
    };
    final effectiveUid =
        serviceRunAsUid ?? (grantAclMountPaths.isNotEmpty ? 568 : null);
    if (effectiveUid != null && allAclPaths.isNotEmpty) {
      for (final p in allAclPaths) {
        yield TrueNasJobProgress(
          jobId: 0,
          method: 'filesystem.setacl',
          state: 'RUNNING',
          percent: 15,
          descriptionMessage: LocalizedMessage(
            DomainModelL10nKey.jobDescGrantingAcl,
            {'p0': '$effectiveUid', 'p1': p},
          ),
        );
        await storageRepository.grantServiceUidAccessToSpace(
          mountPath: p,
          uid: effectiveUid,
          gid: serviceRunAsGid ?? effectiveUid,
        );
      }
    }
    yield* _rpc.callJob('app.create', [
      {
        'app_name': appName,
        'custom_app': true,
        'custom_compose_config_string': composeYaml,
      },
    ]);
  }

  Stream<TrueNasJobProgress> startApp(String appName) {
    sessionRepository.requireClient();
    return _rpc.callJob('app.start', [appName]);
  }

  Stream<TrueNasJobProgress> stopApp(String appName) {
    sessionRepository.requireClient();
    return _rpc.callJob('app.stop', [appName]);
  }

  Stream<TrueNasJobProgress> redeployApp(String appName) {
    sessionRepository.requireClient();
    return _rpc.callJob('app.redeploy', [appName]);
  }

  Stream<TrueNasJobProgress> upgradeApp(String appName) {
    sessionRepository.requireClient();
    return _rpc.callJob('app.upgrade', [appName]);
  }

  ExecutionPlan planUpgradeAppsBulk(List<String> appNames) {
    final clean = appNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final joined = clean.join(', ');
    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanBulkUpgradeTitle,
        {'p0': '${clean.length}'},
      ),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanBulkUpgradeSummary,
        {'p0': joined},
      ),
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanBulkUpgradeStep,
            {'p0': '${clean.length}', 'p1': joined},
          ),
          rpcMethod: 'app.upgrade_bulk',
          rpcParamsPreview: [
            [
              for (final name in clean)
                {
                  'app_name': name,
                  'options': const {'app_version': 'latest'},
                },
            ],
          ],
        ),
      ],
      warningMessages: const [
        LocalizedMessage.literal(
          'Each app briefly restarts while pulling its latest container image; persistent volumes stay intact.',
        ),
      ],
    );
  }

  Stream<TrueNasJobProgress> upgradeAppsBulk(List<String> appNames) {
    sessionRepository.requireClient();
    final clean = appNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (clean.isEmpty) {
      throw ArgumentError(
        'At least one app name is required for bulk upgrade.',
      );
    }
    return _rpc.callJob('app.upgrade_bulk', [
      [
        for (final name in clean)
          {
            'app_name': name,
            'options': const {
              'app_version': 'latest',
              'values': <String, dynamic>{},
              'snapshot_hostpaths': false,
            },
          },
      ],
    ]);
  }

  Future<List<String>> fetchAppContainerIds(String appName) async {
    if (sessionRepository.client == null) return const [];
    final raw = await _rpc.call('app.container_ids', [appName]);
    return parseAppContainerIds(raw);
  }

  // --- Official TrueNAS Catalog, Full App Lifecycle & Container Logs ---

  Future<List<String>> fetchAppCategories() async {
    if (sessionRepository.client == null) return const [];
    final raw = await _rpc.call('app.categories');
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
  }

  Future<List<CatalogAppSummaryDto>> fetchCatalogApps() async {
    sessionRepository.requireClient();
    final raw = await _rpc.call(
      'app.available',
      const <dynamic>[],
      const Duration(seconds: 40),
    );
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => CatalogAppSummaryDto.fromJson(Map<String, dynamic>.from(m)))
        .where((a) => a.name.isNotEmpty)
        .toList();
  }

  Future<CatalogAppDetailsDto> fetchCatalogAppDetails({
    required String appName,
    String train = 'stable',
  }) async {
    sessionRepository.requireClient();
    final raw = await _rpc.call(
      'catalog.get_app_details',
      [
        appName,
        {'train': train},
      ],
      const Duration(seconds: 30),
    );
    if (raw is Map) {
      return CatalogAppDetailsDto.fromJson(
        Map<String, dynamic>.from(raw),
        fallbackTrain: train,
      );
    }
    throw TrueNasConnectionException(
      'Unexpected response from catalog.get_app_details($appName).',
    );
  }

  Stream<TrueNasJobProgress> syncOfficialCatalog() {
    if (sessionRepository.client == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return _rpc.callJob('catalog.sync');
  }

  Future<Map<String, dynamic>> fetchAppGpuChoices() async {
    if (sessionRepository.client == null) return const {};
    try {
      final raw = await _rpc.call('app.gpu_choices');
      if (raw is Map) return Map<String, dynamic>.from(raw);
    } catch (e) {
      developer.log(
        'app.gpu_choices unavailable; defaulting to empty map.',
        name: 'pooldeck.apps_repo',
        error: e,
      );
    }
    return const {};
  }

  Stream<TrueNasJobProgress> installCatalogApp({
    required String appName,
    required String catalogApp,
    String train = 'stable',
    String version = 'latest',
    required Map<String, dynamic> values,
    List<String> grantAclMountPaths = const [],
  }) async* {
    sessionRepository.requireClient();
    for (final rawPath in grantAclMountPaths) {
      final path = rawPath.trim();
      if (!path.startsWith('/mnt/')) continue;
      yield TrueNasJobProgress(
        jobId: 0,
        method: 'filesystem.setacl',
        state: 'RUNNING',
        percent: 12,
        descriptionMessage: LocalizedMessage(
          DomainModelL10nKey.jobDescGrantingAcl,
          {'p0': '568', 'p1': path},
        ),
      );
      await storageRepository.grantServiceUidAccessToSpace(
        mountPath: path,
        uid: 568,
        gid: 568,
      );
    }
    yield* _rpc.callJob('app.create', [
      {
        'app_name': appName,
        'catalog_app': catalogApp,
        'train': train,
        'version': version,
        'custom_app': false,
        'values': values,
      },
    ]);
  }

  Future<AppUpgradeSummaryDto?> fetchAppUpgradeSummary(
    String appName, {
    String appVersion = 'latest',
  }) async {
    if (sessionRepository.client == null) return null;
    try {
      final raw = await _rpc.call('app.upgrade_summary', [
        appName,
        {'app_version': appVersion},
      ]);
      if (raw is Map) {
        return AppUpgradeSummaryDto.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (e) {
      developer.log('app.upgrade_summary unavailable for $appName.', name: 'pooldeck.apps_repo', error: e);
    }
    return null;
  }

  Future<List<String>> fetchAppRollbackVersions(String appName) async {
    if (sessionRepository.client == null) return const [];
    try {
      final raw = await _rpc.call('app.rollback_versions', [appName]);
      if (raw is List) {
        return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
      }
    } catch (e) {
      developer.log('app.rollback_versions unavailable for $appName.', name: 'pooldeck.apps_repo', error: e);
    }
    return const [];
  }

  Stream<TrueNasJobProgress> rollbackApp({
    required String appName,
    required String appVersion,
    bool rollbackSnapshot = true,
  }) {
    if (sessionRepository.client == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return _rpc.callJob('app.rollback', [
      appName,
      {
        'app_version': appVersion,
        'rollback_snapshot': rollbackSnapshot,
      },
    ]);
  }

  Stream<TrueNasJobProgress> convertAppToCustom(String appName) {
    if (sessionRepository.client == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return _rpc.callJob('app.convert_to_custom', [appName]);
  }

  Future<Map<String, dynamic>> fetchAppConfig(String appName) async {
    sessionRepository.requireClient();
    final raw = await _rpc.call('app.config', [appName]);
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return const <String, dynamic>{};
  }

  Stream<TrueNasJobProgress> updateAppConfig({
    required String appName,
    required Map<String, dynamic> payload,
  }) {
    if (sessionRepository.client == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return _rpc.callJob('app.update', [appName, payload]);
  }

  Future<List<OutdatedAppImageDto>> fetchOutdatedAppImages(
    String appName,
  ) async {
    if (sessionRepository.client == null) return const [];
    try {
      final raw = await _rpc.call('app.outdated_docker_images', [appName]);
      if (raw is Map) {
        final out = <OutdatedAppImageDto>[];
        for (final entry in raw.entries) {
          final v = entry.value;
          if (v is bool && v) {
            out.add(OutdatedAppImageDto(imageName: entry.key.toString()));
          } else if (v is Map &&
              (v['update_available'] == true || v['outdated'] == true)) {
            out.add(
              OutdatedAppImageDto(
                imageName: entry.key.toString(),
                currentTag: v['tag']?.toString() ?? '',
              ),
            );
          }
        }
        return out;
      }
      if (raw is List) {
        return raw
            .map((e) => OutdatedAppImageDto(imageName: e.toString()))
            .where((o) => o.imageName.isNotEmpty)
            .toList();
      }
    } catch (e) {
      developer.log('app.outdated_docker_images unavailable for $appName.', name: 'pooldeck.apps_repo', error: e);
    }
    return const [];
  }

  Stream<TrueNasJobProgress> pullAppImagesAndRedeploy(
    String appName, {
    bool redeploy = true,
  }) {
    if (sessionRepository.client == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return _rpc.callJob('app.pull_images', [
      appName,
      {'redeploy': redeploy},
    ]);
  }

  Future<List<ContainerInfoDto>> fetchAppContainers(String appName) async {
    if (sessionRepository.client == null) return const [];
    final raw = await _rpc.call('app.container_ids', [appName]);
    if (raw is Map) {
      final out = <ContainerInfoDto>[];
      for (final entry in raw.entries) {
        String id = entry.key.toString().trim();
        String serviceName = id;
        String state = 'running';
        if (entry.value is Map) {
          final m = entry.value as Map;
          if (m['id'] != null && m['id'].toString().trim().isNotEmpty) {
            id = m['id'].toString().trim();
          }
          if (m['service_name'] != null &&
              m['service_name'].toString().trim().isNotEmpty) {
            serviceName = m['service_name'].toString().trim();
          }
          if (m['state'] != null && m['state'].toString().trim().isNotEmpty) {
            state = m['state'].toString().trim();
          }
        }
        if (id.isNotEmpty) {
          out.add(
            ContainerInfoDto(id: id, serviceName: serviceName, state: state),
          );
        }
      }
      return out;
    }
    return parseAppContainerIds(raw)
        .map((id) => ContainerInfoDto(id: id, serviceName: id))
        .toList();
  }

  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  }) {
    if (sessionRepository.client == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    final payload = jsonEncode({
      'app_name': appName,
      'container_id': containerId,
      'tail_lines': tailLines,
    });
    return _rpc.subscribe('app.container_log_follow:$payload').map((event) {
      final fields = event['fields'] is Map
          ? Map<String, dynamic>.from(event['fields'] as Map)
          : event;
      final data = fields['data']?.toString() ??
          fields['msg']?.toString() ??
          event['data']?.toString() ??
          '';
      DateTime? ts;
      final rawTs = fields['timestamp'];
      if (rawTs is String && rawTs.isNotEmpty) {
        ts = DateTime.tryParse(rawTs);
      }
      return ContainerLogLineDto(
        data: data,
        timestamp: ts,
        containerId: containerId,
      );
    });
  }

  Stream<TrueNasJobProgress> deleteApp(
    String appName, {
    bool removeImages = false,
    bool forceRemoveCustomApp = false,
  }) {
    sessionRepository.requireClient();
    return _rpc.callJob('app.delete', [
      appName,
      {
        'remove_images': removeImages,
        'remove_ix_volumes': false,
        if (forceRemoveCustomApp) 'force_remove_custom_app': true,
      },
    ]);
  }
}
