part of 'truenas_adapter_v25.dart';

mixin _TrueNasAdapterV25AppsAndAudit on _TrueNasAdapterV25Base {
  // --- M4 Docker Apps Engine & Audited Custom Compose Templates ---

  @override
  Future<DockerStatusDto> fetchDockerStatus() async {
    final results = await Future.wait<dynamic>([
      rpcClient.call('docker.status'),
      rpcClient.call('docker.config'),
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

  @override
  Stream<TrueNasJobProgress> configureAppsPool(String poolName) {
    return rpcClient.callJob('docker.update', [
      {'pool': poolName},
    ]);
  }

  @override
  Future<List<InstalledAppDto>> fetchInstalledApps() async {
    final raw = await rpcClient.call('app.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(InstalledAppDto.fromJson)
        .toList();
  }

  @override
  Future<Set<int>> fetchUsedAppPorts() async {
    try {
      final raw = await rpcClient.call('app.used_ports');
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

  @override
  Stream<TrueNasJobProgress> createCustomComposeApp({
    required String appName,
    required String composeYaml,
  }) {
    return rpcClient.callJob('app.create', [
      {
        'app_name': appName,
        'custom_app': true,
        'custom_compose_config_string': composeYaml,
      },
    ]);
  }

  @override
  Stream<TrueNasJobProgress> startApp(String appName) {
    return rpcClient.callJob('app.start', [appName]);
  }

  @override
  Stream<TrueNasJobProgress> stopApp(String appName) {
    return rpcClient.callJob('app.stop', [appName]);
  }

  @override
  Stream<TrueNasJobProgress> redeployApp(String appName) {
    return rpcClient.callJob('app.redeploy', [appName]);
  }

  @override
  Stream<TrueNasJobProgress> upgradeApp(String appName) {
    return rpcClient.callJob('app.upgrade', [appName]);
  }

  @override
  Future<List<String>> fetchAppContainerIds(String appName) async {
    final raw = await rpcClient.call('app.container_ids', [appName]);
    return TrueNasAdapterV25.parseAppContainerIds(raw);
  }


  @override
  Stream<TrueNasJobProgress> deleteApp(
    String appName, {
    bool removeImages = false,
    bool forceRemoveCustomApp = true,
  }) {
    return rpcClient.callJob('app.delete', [
      appName,
      {
        'remove_images': removeImages,
        'remove_ix_volumes': false,
        'force_remove_custom_app': forceRemoveCustomApp,
      },
    ]);
  }

  // --- Official Config Backup & Service Inspection ---

  @override
  Future<List<ServiceStatusDto>> fetchServices() async {
    final raw = await rpcClient.call('service.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ServiceStatusDto.fromJson)
        .toList();
  }

  @override
  Future<ConfigDownloadTicketDto> requestOfficialConfigBackupDownload({
    required String filename,
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
  }) async {
    final raw = await rpcClient.call('core.download', [
      'config.save',
      [
        {
          'secretseed': includeSecretSeed,
          'pool_keys': includePoolKeys,
        },
      ],
      filename,
      true, // buffered: waits for completion and keeps URL valid for 3600s
    ]);
    if (raw is List && raw.length >= 2) {
      return ConfigDownloadTicketDto(
        jobId: (raw[0] as num).toInt(),
        downloadPath: raw[1].toString(),
        filename: filename,
      );
    }
    throw const TrueNasConnectionException(
      'Unexpected response from TrueNAS core.download(config.save).',
    );
  }

  // --- Production Ops, Scrub, Virtualization & Security Posture (Read-Only) ---

  @override
  Future<List<ScrubTaskDto>> fetchScrubTasks() async {
    final raw = await rpcClient.call('pool.scrub.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ScrubTaskDto.fromJson)
        .toList();
  }

  @override
  Future<UpsStatusDto?> fetchUpsStatus() async {
    final raw = await rpcClient.call('ups.config');
    if (raw is Map) {
      return UpsStatusDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  @override
  Future<List<ReplicationSummaryDto>> fetchReplications() async {
    final raw = await rpcClient.call('replication.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ReplicationSummaryDto.fromJson)
        .toList();
  }

  @override
  Future<List<CloudSyncSummaryDto>> fetchCloudSyncs() async {
    final raw = await rpcClient.call('cloudsync.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(CloudSyncSummaryDto.fromJson)
        .toList();
  }

  @override
  Future<List<VmSummaryDto>> fetchVms() async {
    final raw = await rpcClient.call('vm.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(VmSummaryDto.fromJson)
        .toList();
  }

  @override
  Future<SecurityPostureDto> fetchSecurityPosture() async {
    Future<bool> fetchTwoFa() async {
      try {
        final raw2fa = await rpcClient.call('auth.twofactor.config');
        if (raw2fa is Map && raw2fa['enabled'] is bool) {
          return raw2fa['enabled'] as bool;
        }
      } catch (_) {}
      return false;
    }

    Future<({bool? passwordAuth, bool? rootLogin})> fetchSshConfig() async {
      try {
        final rawSsh = await rpcClient.call('ssh.config');
        if (rawSsh is Map) {
          final pass =
              rawSsh['passwordauth'] is bool ? rawSsh['passwordauth'] as bool : null;
          final root =
              rawSsh['rootlogin'] is bool ? rawSsh['rootlogin'] as bool : null;
          return (passwordAuth: pass, rootLogin: root);
        }
      } catch (_) {}
      return (passwordAuth: null, rootLogin: null);
    }

    final results = await Future.wait<dynamic>([
      fetchTwoFa(),
      fetchSshConfig(),
    ]);
    final ssh = results[1] as ({bool? passwordAuth, bool? rootLogin});
    return SecurityPostureDto(
      twoFactorGlobalEnabled: results[0] as bool,
      sshPasswordAuthEnabled: ssh.passwordAuth,
      sshRootLoginEnabled: ssh.rootLogin,
    );
  }


  @override
  Future<DeepAuditContextDto> fetchDeepAuditContext() async {
    Future<Map<String, dynamic>?> safeMap(String method) async {
      try {
        final res = await rpcClient.call(method);
        if (res is Map) return Map<String, dynamic>.from(res);
      } catch (_) {}
      return null;
    }

    Future<List<Map<String, dynamic>>?> safeList(
      String method, [
      List<dynamic> params = const [],
    ]) async {
      try {
        final res = await rpcClient.call(method, params);
        if (res is List) {
          return res
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(growable: false);
        }
      } catch (_) {}
      return null;
    }

    final results = await Future.wait<dynamic>([
      safeMap('system.general.config'),
      safeList('certificate.query', const [
        <dynamic>[],
        {
          'select': [
            'id',
            'name',
            'common',
            'SAN',
            'san',
            'from',
            'until',
            'issuer',
            'organization',
            'DN',
            'acme',
            'key_type',
            'key_length',
            'expired',
          ],
        },
      ]),
      safeList('alertservice.query'),
      safeList('interface.query'),
      safeList('cronjob.query'),
      safeList('initshutdownscript.query'),
      safeList('sharing.nfs.query'),
    ]);

    final sysGen = results[0] as Map<String, dynamic>?;
    final certs = results[1] as List<Map<String, dynamic>>?;
    final alertSvcs = results[2] as List<Map<String, dynamic>>?;
    final rawIfaces = results[3] as List<Map<String, dynamic>>?;
    final rawCrons = results[4] as List<Map<String, dynamic>>?;
    final rawInit = results[5] as List<Map<String, dynamic>>?;
    final rawNfs = results[6] as List<Map<String, dynamic>>?;

    final uiHttpsRedirect = sysGen?['ui_httpsredirect'] is bool
        ? sysGen!['ui_httpsredirect'] as bool
        : null;
    final uiCertObj = sysGen?['ui_certificate'];
    // TrueNAS 25.10 redacts `ui_certificate` to `"********"` for READONLY_ADMIN.
    final int? uiCertId;
    if (uiCertObj is Map && uiCertObj['id'] is num) {
      uiCertId = (uiCertObj['id'] as num).toInt();
    } else if (uiCertObj is num) {
      uiCertId = uiCertObj.toInt();
    } else {
      uiCertId = null;
    }

    String? activeCertName;
    DateTime? activeCertValidUntil;
    if (certs != null && certs.isNotEmpty) {
      Map<String, dynamic>? matched;
      if (uiCertId != null) {
        for (final c in certs) {
          if ((c['id'] as num?)?.toInt() == uiCertId) {
            matched = c;
            break;
          }
        }
      }
      matched ??= certs.first;
      activeCertName = matched['name']?.toString();
      activeCertValidUntil = TrueNasAdapterV25._parseTrueNasTimestamp(matched['until']) ??
          TrueNasAdapterV25._parseTrueNasTimestamp(
            matched['parsed'] is Map
                ? (matched['parsed'] as Map)['not_valid_after']
                : null,
          );
    }

    final enabledAlerts = <String>[];
    if (alertSvcs != null) {
      for (final svc in alertSvcs) {
        if (svc['enabled'] == true) {
          final label = svc['name']?.toString().trim();
          final attrs = svc['attributes'] is Map ? svc['attributes'] as Map : null;
          final type = (attrs?['type'] ?? svc['type'])?.toString().trim();
          enabledAlerts.add(
            (label != null && label.isNotEmpty)
                ? label
                : (type ?? 'Alert #${svc['id'] ?? ''}'),
          );
        }
      }
    }

    final interfaces = <NetworkInterfaceAuditDto>[];
    if (rawIfaces != null) {
      for (final row in rawIfaces) {
        final name = row['name']?.toString() ?? row['id']?.toString() ?? '';
        if (name.isEmpty) continue;
        final state = row['state'] is Map
            ? Map<String, dynamic>.from(row['state'] as Map)
            : const <String, dynamic>{};
        final linkStr = state['link_state']?.toString().toUpperCase() ?? '';
        final linkUp = linkStr.contains('UP');
        final media = state['active_media_subtype']?.toString() ??
            state['active_media_type']?.toString() ??
            '';
        final rawAliases = state['aliases'] is List
            ? state['aliases'] as List
            : (row['aliases'] is List ? row['aliases'] as List : const []);
        final addrs = <String>[];
        for (final a in rawAliases.whereType<Map<dynamic, dynamic>>()) {
          final t = a['type']?.toString().toUpperCase() ?? '';
          final ip = a['address']?.toString() ?? '';
          if (ip.isNotEmpty && (t == 'INET' || t == 'INET6')) {
            final mask = a['netmask'];
            addrs.add(mask != null ? '$ip/$mask' : ip);
          }
        }
        interfaces.add(
          NetworkInterfaceAuditDto(
            name: name,
            type: row['type']?.toString() ?? 'PHYSICAL',
            linkUp: linkUp,
            mediaSubtype: media,
            mtu: (row['mtu'] as num?)?.toInt() ?? 1500,
            addresses: addrs,
          ),
        );
      }
    }

    final cronJobs = <CronJobAuditDto>[];
    if (rawCrons != null) {
      for (final c in rawCrons) {
        final sched = c['schedule'] is Map ? c['schedule'] as Map : const {};
        final schedLabel = [
          sched['minute'] ?? '*',
          sched['hour'] ?? '*',
          sched['dom'] ?? '*',
          sched['month'] ?? '*',
          sched['dow'] ?? '*',
        ].join(' ');
        cronJobs.add(
          CronJobAuditDto(
            id: (c['id'] as num?)?.toInt() ?? 0,
            description: c['description']?.toString().trim() ?? '',
            command: c['command']?.toString().trim() ?? '',
            user: c['user']?.toString() ?? 'root',
            enabled: c['enabled'] as bool? ?? true,
            scheduleLabel: schedLabel,
          ),
        );
      }
    }

    final initScripts = <InitScriptAuditDto>[];
    if (rawInit != null) {
      for (final s in rawInit) {
        final type = s['type']?.toString() ?? 'COMMAND';
        final target = type.toUpperCase() == 'SCRIPT'
            ? (s['script']?.toString() ?? '')
            : (s['command']?.toString() ?? '');
        initScripts.add(
          InitScriptAuditDto(
            id: (s['id'] as num?)?.toInt() ?? 0,
            when: s['when']?.toString() ?? 'POSTINIT',
            type: type,
            target: target.trim(),
            enabled: s['enabled'] as bool? ?? true,
            comment: s['comment']?.toString().trim() ?? '',
          ),
        );
      }
    }

    final nfsShares = <NfsShareAuditDto>[];
    if (rawNfs != null) {
      for (final n in rawNfs) {
        final path = n['path']?.toString() ?? '';
        if (path.isEmpty) continue;
        nfsShares.add(
          NfsShareAuditDto(
            id: (n['id'] as num?)?.toInt() ?? 0,
            path: path,
            enabled: n['enabled'] as bool? ?? true,
            networks: n['networks'] is List
                ? (n['networks'] as List).map((e) => e.toString()).toList()
                : const [],
            hosts: n['hosts'] is List
                ? (n['hosts'] as List).map((e) => e.toString()).toList()
                : const [],
            comment: n['comment']?.toString().trim() ?? '',
          ),
        );
      }
    }

    return DeepAuditContextDto(
      uiHttpsRedirect: uiHttpsRedirect,
      activeCertName: activeCertName,
      activeCertValidUntil: activeCertValidUntil,
      enabledAlertServiceNames: enabledAlerts,
      alertServicesQueried: alertSvcs != null,
      interfaces: interfaces,
      cronJobs: cronJobs,
      initScripts: initScripts,
      nfsShares: nfsShares,
      fetchedAt: DateTime.now(),
    );
  }

  // --- Real-Time System Pulse ---

  @override
  Future<SystemMetricsPulseDto?> fetchSystemPulse({
    SystemInfoDto? systemInfo,
    bool incremental = false,
  }) async {
    try {
      if (_cachedGraphUnits == null || _cachedPhysicalIfaces == null) {
        final units = <String, String>{};
        final ifaces = <String>[];
        try {
          final rawGraphs = await rpcClient.call('reporting.graphs');
          final parsed = TrueNasAdapterV25.parseReportingGraphsMetadata(rawGraphs);
          units.addAll(parsed.units);
          ifaces.addAll(parsed.physicalIfaces);
        } catch (_) {}
        _cachedGraphUnits = units;
        _cachedPhysicalIfaces = ifaces;
      }

      final ifacesToQuery = (_cachedPhysicalIfaces ?? const <String>[])
          .take(6)
          .toList(growable: false);
      final requestedGraphs = <Map<String, dynamic>>[
        {'name': 'cpu'},
        {'name': 'memory'},
        {'name': 'arcsize'},
        for (final iface in ifacesToQuery)
          {'name': 'interface', 'identifier': iface},
      ];

      final now = DateTime.now();
      final useIncrementalWindow = incremental &&
          _cachedPulseBaseline != null &&
          _lastFullPulseAt != null &&
          now.difference(_lastFullPulseAt!) < const Duration(minutes: 30);

      Map<String, dynamic> queryOpts;
      if (useIncrementalWindow) {
        final nowSec = now.millisecondsSinceEpoch ~/ 1000;
        queryOpts = {
          'start': nowSec - 120,
          'end': nowSec,
          'aggregate': false,
        };
      } else {
        queryOpts = const {'unit': 'HOUR', 'page': 1, 'aggregate': false};
      }

      dynamic raw = await rpcClient.call('reporting.get_data', [
        requestedGraphs,
        queryOpts,
      ]);

      if (raw is List) {
        final parsed = SystemMetricsPulseDto.fromReportingData(
          raw,
          loadAvg: systemInfo?.loadAvg ?? const [],
          physMemBytes: systemInfo?.physMemBytes ?? 0,
          graphUnits: _cachedGraphUnits ?? const {},
        );
        if (useIncrementalWindow && parsed.hasLiveCharts) {
          final merged = _cachedPulseBaseline!.mergeIncremental(parsed);
          _cachedPulseBaseline = merged;
          return merged;
        }
        if (useIncrementalWindow && !parsed.hasLiveCharts) {
          // Fallback to standard 1-hour query if a server's clock drifted outside [now-120, now].
          raw = await rpcClient.call('reporting.get_data', [
            requestedGraphs,
            const {'unit': 'HOUR', 'page': 1, 'aggregate': false},
          ]);
          if (raw is List) {
            final full = SystemMetricsPulseDto.fromReportingData(
              raw,
              loadAvg: systemInfo?.loadAvg ?? const [],
              physMemBytes: systemInfo?.physMemBytes ?? 0,
              graphUnits: _cachedGraphUnits ?? const {},
            );
            _cachedPulseBaseline = full;
            _lastFullPulseAt = now;
            return full;
          }
        }
        _cachedPulseBaseline = parsed;
        _lastFullPulseAt = now;
        return parsed;
      }
    } catch (_) {
      // Graceful fallback to loadAvg-only pulse if reporting is unavailable.
    }
    if (systemInfo == null) return null;
    return SystemMetricsPulseDto(
      loadAvg: systemInfo.loadAvg,
      memTotalBytes: systemInfo.physMemBytes,
    );
  }

}
