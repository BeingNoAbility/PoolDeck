part of 'truenas_adapter_v25.dart';

mixin _TrueNasAdapterV25CatalogAndFiles on _TrueNasAdapterV25Base {
  @override
  Future<List<FileEntryDto>> listDirectory(
    String path, {
    int limit = 250,
  }) async {
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'filesystem.listdir',
        error: const JsonRpcError(
          code: -32602,
          message: 'Directory browsing is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final raw = await rpcClient.call('filesystem.listdir', [
      normalized,
      const <dynamic>[],
      {'limit': limit},
    ]);
    if (raw is! List) return const [];
    final entries = raw
        .whereType<Map<String, dynamic>>()
        .map(FileEntryDto.fromJson)
        .where((e) => e.name.isNotEmpty)
        .toList();
    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  @override
  Stream<TrueNasJobProgress> startPoolScrub(int poolId) {
    return rpcClient.callJob('pool.scrub', [poolId, 'START']);
  }

  @override
  Future<void> rebootSystem({String reason = 'PoolDeck admin reboot'}) async {
    await rpcClient.call('system.reboot', [reason]);
  }

  @override
  Future<void> shutdownSystem({
    String reason = 'PoolDeck admin shutdown',
  }) async {
    await rpcClient.call('system.shutdown', [reason]);
  }

  // --- Official Catalog, Container Logs & File Operations ---

  @override
  Future<List<String>> fetchAppCategories() async {
    final raw = await rpcClient.call('app.categories');
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
  }

  @override
  Future<List<CatalogAppSummaryDto>> fetchCatalogApps() async {
    final raw = await rpcClient.call(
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

  @override
  Future<CatalogAppDetailsDto> fetchCatalogAppDetails({
    required String appName,
    String train = 'stable',
  }) async {
    final raw = await rpcClient.call(
      'catalog.get_app_details',
      [
        appName,
        {'train': train},
      ],
      const Duration(seconds: 30),
    );
    if (raw is Map) {
      return CatalogAppDetailsDto.fromJson(Map<String, dynamic>.from(raw));
    }
    throw TrueNasConnectionException(
      'Unexpected response from catalog.get_app_details($appName).',
    );
  }

  @override
  Stream<TrueNasJobProgress> syncCatalog() {
    return rpcClient.callJob('catalog.sync');
  }

  @override
  Future<Map<String, dynamic>> fetchAppGpuChoices() async {
    try {
      final raw = await rpcClient.call('app.gpu_choices');
      if (raw is Map) return Map<String, dynamic>.from(raw);
    } catch (_) {}
    return const {};
  }

  @override
  Stream<TrueNasJobProgress> createCatalogApp({
    required String appName,
    required String catalogApp,
    String train = 'stable',
    String version = 'latest',
    required Map<String, dynamic> values,
  }) {
    return rpcClient.callJob('app.create', [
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

  @override
  Future<AppUpgradeSummaryDto?> fetchAppUpgradeSummary(
    String appName, {
    String appVersion = 'latest',
  }) async {
    try {
      final raw = await rpcClient.call('app.upgrade_summary', [
        appName,
        {'app_version': appVersion},
      ]);
      if (raw is Map) {
        return AppUpgradeSummaryDto.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (_) {}
    return null;
  }

  @override
  Stream<TrueNasJobProgress> upgradeAppsBulk(List<String> appNames) {
    final clean = appNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (clean.isEmpty) {
      throw ArgumentError('At least one app name is required for bulk upgrade.');
    }
    return rpcClient.callJob('app.upgrade_bulk', [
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

  @override
  Future<List<String>> fetchAppRollbackVersions(String appName) async {
    try {
      final raw = await rpcClient.call('app.rollback_versions', [appName]);
      if (raw is List) {
        return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
      }
    } catch (_) {}
    return const [];
  }

  @override
  Stream<TrueNasJobProgress> rollbackApp({
    required String appName,
    required String appVersion,
    bool rollbackSnapshot = true,
  }) {
    return rpcClient.callJob('app.rollback', [
      appName,
      {
        'app_version': appVersion,
        'rollback_snapshot': rollbackSnapshot,
      },
    ]);
  }

  @override
  Stream<TrueNasJobProgress> convertAppToCustom(String appName) {
    return rpcClient.callJob('app.convert_to_custom', [appName]);
  }

  @override
  Future<Map<String, dynamic>> fetchAppConfig(String appName) async {
    final raw = await rpcClient.call('app.config', [appName]);
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return const <String, dynamic>{};
  }

  @override
  Stream<TrueNasJobProgress> updateAppConfig({
    required String appName,
    required Map<String, dynamic> payload,
  }) {
    return rpcClient.callJob('app.update', [appName, payload]);
  }

  @override
  Future<List<OutdatedAppImageDto>> fetchOutdatedAppImages(
    String appName,
  ) async {
    try {
      final raw = await rpcClient.call('app.outdated_docker_images', [appName]);
      if (raw is Map) {
        final out = <OutdatedAppImageDto>[];
        for (final entry in raw.entries) {
          final v = entry.value;
          if (v is bool && v) {
            out.add(OutdatedAppImageDto(imageName: entry.key.toString()));
          } else if (v is Map && (v['update_available'] == true || v['outdated'] == true)) {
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
    } catch (_) {}
    return const [];
  }

  @override
  Stream<TrueNasJobProgress> pullAppImages(
    String appName, {
    bool redeploy = true,
  }) {
    return rpcClient.callJob('app.pull_images', [
      appName,
      {'redeploy': redeploy},
    ]);
  }

  @override
  Future<List<ContainerInfoDto>> fetchAppContainers(String appName) async {
    final raw = await rpcClient.call('app.container_ids', [appName]);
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
    return TrueNasAdapterV25.parseAppContainerIds(raw)
        .map((id) => ContainerInfoDto(id: id, serviceName: id))
        .toList();
  }

  @override
  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  }) {
    final payload = jsonEncode({
      'app_name': appName,
      'container_id': containerId,
      'tail_lines': tailLines,
    });
    final eventName = 'app.container_log_follow:$payload';
    return rpcClient.subscribe(eventName).map((event) {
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

  @override
  Future<FileStatDto> statPath(String path) async {
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'filesystem.stat',
        error: const JsonRpcError(
          code: -32602,
          message: 'File inspection is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final raw = await rpcClient.call('filesystem.stat', [normalized]);
    if (raw is Map) {
      return FileStatDto.fromJson(Map<String, dynamic>.from(raw));
    }
    throw TrueNasConnectionException(
      'Unexpected response from filesystem.stat($normalized).',
    );
  }

  @override
  Future<void> mkdirPath(String path) async {
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'filesystem.mkdir',
        error: const JsonRpcError(
          code: -32602,
          message: 'Directory creation is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    // Real TrueNAS 25.10 ZFS NFSv4 RESTRICTED datasets reject `os.chmod` with
    // EPERM unless `raise_chmod_error: false` is explicitly passed!
    await rpcClient.call('filesystem.mkdir', [
      {
        'path': normalized,
        'options': {'raise_chmod_error': false},
      },
    ]);
  }

  @override
  Future<ConfigDownloadTicketDto> requestFileDownload({
    required String path,
    required String filename,
  }) async {
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'core.download',
        error: const JsonRpcError(
          code: -32602,
          message: 'File downloads are restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final raw = await rpcClient.call('core.download', [
      'filesystem.get',
      [normalized],
      filename,
      false,
    ]);
    if (raw is List && raw.length >= 2) {
      return ConfigDownloadTicketDto(
        jobId: (raw[0] as num).toInt(),
        downloadPath: raw[1].toString(),
        filename: filename,
      );
    }
    throw const TrueNasConnectionException(
      'Unexpected response from TrueNAS core.download(filesystem.get).',
    );
  }
}
