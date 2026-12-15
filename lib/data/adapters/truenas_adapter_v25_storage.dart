part of 'truenas_adapter_v25.dart';

mixin _TrueNasAdapterV25Storage on _TrueNasAdapterV25Base {
  @override
  Future<List<PoolDto>> fetchPools() async {
    final raw = await rpcClient.call('pool.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(PoolDto.fromJson)
        .toList();
  }

  @override
  Future<List<DiskDto>> fetchDisks() async {
    final rawDisks = await rpcClient.call('disk.query');
    final allDisks = rawDisks is List
        ? rawDisks
            .whereType<Map<String, dynamic>>()
            .map(DiskDto.fromJson)
            .toList()
        : <DiskDto>[];

    // Parallelize `disk.details` (present in all TrueNAS 25.10+) and
    // `disk.temperatures` so disk inventory resolves in 1 round-trip after
    // `disk.query` instead of 2 sequential ones.
    Future<
        ({
          bool hasAuthoritative,
          Set<String> names,
          Map<String, String> exportedPools,
        })> fetchUnused() async {
      final names = <String>{};
      final exportedPools = <String, String>{};
      try {
        final rawDetails = await rpcClient.call('disk.details');
        if (rawDetails is Map && rawDetails['unused'] is List) {
          for (final entry in (rawDetails['unused'] as List)
              .whereType<Map<String, dynamic>>()) {
            final name = entry['name']?.toString();
            if (name != null) names.add(name);
          }
          // TrueNAS 25.10 places second-hand disks carrying a stale exported
          // ZFS pool label into `disk.details['used']` with `exported_zpool`
          // populated and `imported_zpool == null`. Surface them explicitly so
          // users can spot and quick-wipe them instead of seeing them vanish!
          if (rawDetails['used'] is List) {
            for (final entry in (rawDetails['used'] as List)
                .whereType<Map<String, dynamic>>()) {
              final name = entry['name']?.toString();
              final exp = entry['exported_zpool']?.toString();
              final imp = entry['imported_zpool']?.toString();
              if (name != null &&
                  exp != null &&
                  exp.isNotEmpty &&
                  (imp == null || imp.isEmpty)) {
                exportedPools[name] = exp;
              }
            }
          }
          return (
            hasAuthoritative: true,
            names: names,
            exportedPools: exportedPools,
          );
        }
      } catch (_) {
        // Graceful fallback if `disk.details` is temporarily unavailable.
      }
      return (
        hasAuthoritative: false,
        names: names,
        exportedPools: exportedPools,
      );
    }

    Future<Map<String, int>> fetchTemps() async {
      final map = <String, int>{};
      if (allDisks.isEmpty) return map;
      try {
        final rawTemps = await rpcClient.call(
          'disk.temperatures',
          [allDisks.map((d) => d.name).toList()],
        );
        if (rawTemps is Map) {
          for (final entry in rawTemps.entries) {
            if (entry.value is num) {
              final rounded = (entry.value as num).round();
              // Ignore bogus non-sensor readings (TrueNAS reports 0.0 / null
              // for USB/virtual drives without SMART thermal sensors).
              if (rounded > 0 && rounded < 120) {
                map[entry.key.toString()] = rounded;
              }
            }
          }
        }
      } catch (_) {
        // Temperature sensors are optional; degrade cleanly without failing.
      }
      return map;
    }

    final diskExtras = await Future.wait<dynamic>([
      fetchUnused(),
      fetchTemps(),
    ]);
    final unusedResult = diskExtras[0] as ({
      bool hasAuthoritative,
      Set<String> names,
      Map<String, String> exportedPools,
    });
    final hasAuthoritativeUnusedList = unusedResult.hasAuthoritative;
    final unusedNames = unusedResult.names;
    final exportedPools = unusedResult.exportedPools;
    final temps = diskExtras[1] as Map<String, int>;

    return allDisks.map((disk) {
      final exportedName = exportedPools[disk.name] ?? disk.exportedZpool;
      final hasExported = exportedName != null && exportedName.isNotEmpty;
      return disk.copyWith(
        temperatureCelsius: temps[disk.name],
        exportedZpool: exportedName,
        // Fail-Closed: TrueNAS 25.10/27.0 return `pool == null` in `disk.query`
        // for ALL disks (including active pool members & OS boot disks). Only
        // `disk.details` is authoritative; if it fails, NEVER mark disks unused.
        isUnused: hasAuthoritativeUnusedList
            ? (unusedNames.contains(disk.name) || hasExported)
            : false,
      );
    }).toList();
  }

  @override
  Future<DiskThermalStatsDto?> fetchDiskThermalStats(String diskName) async {
    if (diskName.trim().isEmpty) return null;

    Future<dynamic> safeCall(String method, List<dynamic> params) async {
      try {
        return await rpcClient.call(method, params);
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait<dynamic>([
      safeCall('disk.temperature_agg', [
        [diskName],
        1,
      ]),
      safeCall('disk.temperature_alerts', [
        [diskName],
      ]),
    ]);

    double? parseValidTemp(dynamic raw) {
      if (raw is! num) return null;
      final v = raw.toDouble();
      if (v <= 0 || v >= 120) return null;
      return v;
    }

    double? minC;
    double? avgC;
    double? maxC;
    final rawAgg = results[0];
    if (rawAgg is Map) {
      dynamic entry = rawAgg[diskName];
      if (entry == null && rawAgg['temperatures'] is Map) {
        entry = (rawAgg['temperatures'] as Map)[diskName];
      }
      if (entry is Map) {
        minC = parseValidTemp(entry['min']);
        avgC = parseValidTemp(entry['avg']);
        maxC = parseValidTemp(entry['max']);
      }
    }

    final alertMessages = <String>[];
    void extractAlertEntry(dynamic item) {
      if (item == null) return;
      if (item is String) {
        final trimmed = item.trim();
        if (trimmed.isNotEmpty) alertMessages.add(trimmed);
      } else if (item is Map) {
        final targetDisk = item['disk']?.toString() ?? item['name']?.toString();
        if (targetDisk != null &&
            targetDisk.isNotEmpty &&
            targetDisk != diskName) {
          return;
        }
        final text = (item['message'] ??
                item['formatted'] ??
                item['text'] ??
                item['alert'] ??
                '')
            .toString()
            .trim();
        if (text.isNotEmpty) alertMessages.add(text);
      }
    }

    final rawAlerts = results[1];
    if (rawAlerts is List) {
      for (final item in rawAlerts) {
        extractAlertEntry(item);
      }
    } else if (rawAlerts is Map) {
      final forDisk = rawAlerts[diskName];
      if (forDisk is List) {
        for (final item in forDisk) {
          extractAlertEntry(item);
        }
      } else if (forDisk != null) {
        extractAlertEntry(forDisk);
      }
    }

    return DiskThermalStatsDto(
      diskName: diskName,
      minC: minC,
      avgC: avgC,
      maxC: maxC,
      alertMessages: alertMessages,
    );
  }

  @override
  Future<List<DatasetDto>> fetchDatasets() async {
    final raw = await rpcClient.call('pool.dataset.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map((m) => DatasetDto.fromJson(m, dialect: _dialect))
        .toList();
  }

  @override
  Future<List<SmbShareDto>> fetchSmbShares() async {
    final raw = await rpcClient.call('sharing.smb.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SmbShareDto.fromJson)
        .toList();
  }

  @override
  Future<FilesystemAclDto?> fetchAcl(String path) async {
    try {
      // Request simplified BASIC perms/flags first (TrueNAS 25.x positional
      // `filesystem.getacl(path, simplified=true)`), falling back cleanly.
      final raw = await rpcClient.call('filesystem.getacl', [path, true]);
      if (raw is Map) {
        return FilesystemAclDto.fromJson(Map<String, dynamic>.from(raw));
      }
      return null;
    } catch (_) {
      try {
        final raw = await rpcClient.call('filesystem.getacl', [path]);
        if (raw is Map) {
          return FilesystemAclDto.fromJson(Map<String, dynamic>.from(raw));
        }
        return null;
      } catch (_) {
        return null;
      }
    }
  }

  @override
  Stream<Map<String, dynamic>> subscribeAlerts() =>
      rpcClient.subscribe('alert.list');

  // --- M2 Storage Pool, Family Users & Shared Space Mutations ---

  @override
  Stream<TrueNasJobProgress> createPool({
    required String name,
    required String vdevType,
    required List<String> diskNames,
    bool encryption = false,
  }) {
    return rpcClient.callJob('pool.create', [
      {
        'name': name,
        'encryption': encryption,
        'topology': {
          'data': [
            {
              'type': vdevType,
              'disks': diskNames,
            },
          ],
        },
      },
    ]);
  }

  @override
  Stream<TrueNasJobProgress> wipeDisk(
    String diskName, {
    String mode = 'QUICK',
  }) {
    return rpcClient.callJob('disk.wipe', [diskName, mode, true]);
  }

  @override
  Future<List<NasUserDto>> fetchLocalUsers() async {
    final raw = await rpcClient.call('user.query', [
      [
        ['builtin', '=', false],
      ],
    ]);
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(NasUserDto.fromJson)
        .toList();
  }

  @override
  Future<NasUserDto> createFamilyUser({
    required String username,
    required String fullName,
    required String password,
  }) async {
    final createdId = await rpcClient.call('user.create', [
      {
        'username': username,
        'full_name': fullName,
        'password': password,
        'smb': true,
        'group_create': true,
      },
    ]);

    final users = await fetchLocalUsers();
    return users.firstWhere(
      (u) => u.id == createdId || u.username == username,
      orElse: () => NasUserDto(
        id: createdId is num ? createdId.toInt() : 0,
        uid: 0,
        username: username,
        fullName: fullName,
        smb: true,
      ),
    );
  }

  @override
  Future<void> updateFamilyUserPassword({
    required int userId,
    required String newPassword,
  }) async {
    await rpcClient.call('user.update', [
      userId,
      {'password': newPassword},
    ]);
  }

  @override
  Future<void> deleteFamilyUser(int userId) async {
    await rpcClient.call('user.delete', [
      userId,
      {'delete_group': true},
    ]);
  }

  @override
  Future<DatasetDto> createDataset({
    required String fullName,
    required String comments,
    int? quotaBytes,
  }) async {
    final payload = <String, dynamic>{
      'name': fullName,
      'share_type': 'SMB',
      'comments': comments,
    };
    if (quotaBytes != null && quotaBytes > 0) {
      payload['quota'] = quotaBytes;
    }
    final raw = await rpcClient.call('pool.dataset.create', [payload]);
    return DatasetDto.fromJson(
      Map<String, dynamic>.from(raw as Map),
      dialect: _dialect,
    );
  }

  @override
  Future<void> deleteDataset(
    String datasetId, {
    bool recursive = false,
  }) async {
    await rpcClient.call('pool.dataset.delete', [
      datasetId,
      {'recursive': recursive, 'force': false},
    ]);
  }

  @override
  Stream<TrueNasJobProgress> setFilesystemAcl({
    required String path,
    required List<Map<String, dynamic>> dacl,
    String aclType = 'NFS4',
    bool recursive = true,
  }) {
    return rpcClient.callJob('filesystem.setacl', [
      {
        'path': path,
        'acltype': aclType,
        'dacl': dacl,
        'options': {'recursive': recursive, 'traverse': false},
      },
    ]);
  }

  @override
  Future<SmbShareDto> createSmbShare({
    required String name,
    required String path,
    required String comment,
    bool accessBasedShareEnumeration = true,
  }) async {
    final raw = await rpcClient.call('sharing.smb.create', [
      {
        'name': name,
        'path': path,
        'comment': comment,
        'enabled': true,
        'access_based_share_enumeration': accessBasedShareEnumeration,
      },
    ]);
    return SmbShareDto.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  @override
  Future<void> deleteSmbShare(int shareId) async {
    await rpcClient.call('sharing.smb.delete', [shareId]);
  }

  @override
  Future<void> ensureSmbServiceRunning() async {
    await rpcClient.call('service.update', [
      'cifs',
      {'enable': true},
    ]);
    try {
      await TrueNasJobRunner(rpcClient).awaitShortJob(
        'service.control',
        const [
          'START',
          'cifs',
          {'silent': false},
        ],
      );
    } catch (_) {
      // Service may already be running; safe to ignore start idempotency error.
    }
  }

  @override
  Future<void> createDailySnapshotTask({
    required String dataset,
    int retentionDays = 14,
  }) async {
    await createScheduledSnapshotTask(
      dataset: dataset,
      lifetimeValue: retentionDays,
      lifetimeUnit: 'DAY',
      schedule: const {
        'minute': '0',
        'hour': '3',
        'dom': '*',
        'month': '*',
        'dow': '*',
      },
    );
  }

  // --- M3 Time Machine Snapshots & Faulty Disk Replacement ---

  @override
  Future<List<SnapshotDto>> fetchSnapshots({
    String? dataset,
    int limit = 100,
  }) async {
    final queryFilters = dataset != null
        ? [
            ['dataset', '=', dataset],
          ]
        : const <dynamic>[];
    final queryOptions = <String, dynamic>{
      'order_by': ['-id'],
      if (limit > 0) 'limit': limit,
    };
    final raw = await rpcClient.call(
      'pool.snapshot.query',
      [queryFilters, queryOptions],
    );
    if (raw is! List) return const [];
    final list = raw
        .whereType<Map<String, dynamic>>()
        .map(SnapshotDto.fromJson)
        .toList();
    list.sort((a, b) {
      final at = a.createdAt?.millisecondsSinceEpoch ?? 0;
      final bt = b.createdAt?.millisecondsSinceEpoch ?? 0;
      return bt.compareTo(at);
    });
    return list;
  }

  @override
  Future<SnapshotDto> createManualSnapshot({
    required String dataset,
    required String name,
    bool recursive = false,
  }) async {
    final raw = await rpcClient.call('pool.snapshot.create', [
      {
        'dataset': dataset,
        'name': name,
        'recursive': recursive,
      },
    ]);
    if (raw is Map<String, dynamic>) {
      return SnapshotDto.fromJson(raw);
    }
    return SnapshotDto(
      id: '$dataset@$name',
      dataset: dataset,
      snapshotName: name,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<void> cloneSnapshot({
    required String snapshotId,
    required String destinationDataset,
  }) async {
    await rpcClient.call('pool.snapshot.clone', [
      {
        'snapshot': snapshotId,
        'dataset_dst': destinationDataset,
      },
    ]);
  }

  @override
  Future<void> rollbackSnapshot({
    required String snapshotId,
    bool force = false,
  }) async {
    await rpcClient.call('pool.snapshot.rollback', [
      snapshotId,
      {
        'force': force,
        'recursive': false,
        'recursive_clones': false,
      },
    ]);
  }

  @override
  Future<void> deleteSnapshot(String snapshotId) async {
    await rpcClient.call('pool.snapshot.delete', [snapshotId]);
  }

  @override
  Future<List<SnapshotTaskDto>> fetchSnapshotTasks({String? dataset}) async {
    final filters = dataset != null
        ? [
            [
              ['dataset', '=', dataset],
            ],
          ]
        : const <dynamic>[];
    final raw = await rpcClient.call('pool.snapshottask.query', filters);
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SnapshotTaskDto.fromJson)
        .toList();
  }

  @override
  Future<void> createScheduledSnapshotTask({
    required String dataset,
    required int lifetimeValue,
    required String lifetimeUnit,
    required Map<String, dynamic> schedule,
    bool recursive = true,
  }) async {
    await rpcClient.call('pool.snapshottask.create', [
      {
        'dataset': dataset,
        'recursive': recursive,
        'lifetime_value': lifetimeValue,
        'lifetime_unit': lifetimeUnit,
        'naming_schema': 'auto-%Y-%m-%d_%H-%M',
        'schedule': schedule,
        'enabled': true,
      },
    ]);
  }

  @override
  Future<void> deleteSnapshotTask(int taskId) async {
    await rpcClient.call('pool.snapshottask.delete', [taskId]);
  }

  @override
  Future<void> offlinePoolDisk({
    required int poolId,
    required String label,
  }) async {
    await rpcClient.call('pool.offline', [
      poolId,
      {'label': label},
    ]);
  }

  @override
  Stream<TrueNasJobProgress> replacePoolDisk({
    required int poolId,
    required String label,
    required String newDiskIdentifier,
    bool force = false,
  }) {
    return rpcClient.callJob('pool.replace', [
      poolId,
      {
        'label': label,
        'disk': newDiskIdentifier,
        'force': force,
      },
    ]);
  }

}
