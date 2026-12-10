import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';

/// Produces declarative JSON configuration audit snapshots from read-only
/// TrueNAS RPC state, computes deep timeline diffs across custom system configs
/// (VMs, network interfaces, cron jobs, init/shutdown scripts, NFS/SMB shares,
/// custom Docker Compose images/ports), and evaluates a 4-domain Pro Security
/// & Reliability Audit checklist.
class ConfigAuditUseCase {
  const ConfigAuditUseCase({
    this.appFingerprintDetector = const AppFingerprintDetector(),
  });

  final AppFingerprintDetector appFingerprintDetector;

  static bool _datasetCoveredBySnapshotTask(
    String datasetName,
    List<SnapshotTaskDto> tasks,
  ) {
    for (final t in tasks) {
      if (!t.enabled) continue;
      if (t.dataset == datasetName) return true;
      if (t.recursive && datasetName.startsWith('${t.dataset}/')) {
        return true;
      }
    }
    return false;
  }

  ConfigAuditSnapshot captureSnapshot(
    DashboardSnapshot snap, {
    List<SnapshotTaskDto>? snapshotTasks,
    List<ServiceStatusDto>? services,
    DeepAuditContextDto? deepAudit,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final effectiveSnapshotTasks = snapshotTasks ?? snap.snapshotTasks;
    final effectiveServices = services ?? snap.services;

    final poolSummaries = <String, String>{};
    final highUsagePools = <String>[];
    final ioErrorPools = <String>[];
    var hasStripe = false;
    for (final p in snap.pools) {
      if (p.dto.dataVdevs.any((v) => v.type == 'STRIPE')) {
        hasStripe = true;
      }
      final pct = (p.usedRatio * 100).round();
      if (pct >= 80) {
        highUsagePools.add('${p.dto.name} ($pct%)');
      }
      if (p.dto.ioErrorMembers.isNotEmpty || p.dto.faultyMembers.isNotEmpty) {
        ioErrorPools.add(
          '${p.dto.name} (${p.dto.faultyMembers.length} fault, ${p.dto.ioErrorMembers.length} I/O)',
        );
      }
      poolSummaries[p.dto.name] =
          '${p.topologyPlainLabel} • ${p.dto.status} • $pct% • ${p.guardrail.status.name}';
    }

    final hotDisks = <String>[];
    for (final d in snap.physicalDisks) {
      final temp = d.temperatureCelsius;
      if (temp != null && temp >= 50) {
        hotDisks.add('${d.name} ($temp°C)');
      }
    }

    final spaceSummaries = <String, String>{};
    final unprotectedShared = <String>[];
    var encryptedCount = 0;
    for (final s in snap.datasets) {
      if (isSystemInternalDatasetName(s.dataset.name)) continue;
      if (s.dataset.isEncrypted) encryptedCount++;
      final shares = s.effectiveSmbShares;
      final shareLabel = shares.isEmpty
          ? 'No SMB'
          : shares.length == 1
              ? 'SMB:${shares.first.name} (${shares.first.enabled ? 'on' : 'off'})'
              : 'SMB:${shares.map((sh) => sh.name).join(',')}';
      spaceSummaries[s.dataset.name] =
          '$shareLabel • ${s.guardrail.status.name} • ${s.familyAccess.length} family ACLs';
      if (shares.isNotEmpty &&
          !_datasetCoveredBySnapshotTask(
            s.dataset.name,
            effectiveSnapshotTasks,
          )) {
        unprotectedShared.add(s.dataset.name);
      }
    }

    final guestOkShares = <String>[];
    for (final share in snap.allSmbShares) {
      if (share.enabled && share.guestOk) {
        guestOkShares.add('${share.name} (${share.path})');
      }
    }

    final userSummaries = <String, String>{};
    for (final u in snap.localUsers) {
      if (u.builtin) continue;
      userSummaries[u.username] =
          '${u.fullName} • smb:${u.smb} • admin:${u.isAdmin}';
    }

    final taskSummaries = <String, String>{};
    for (final t in effectiveSnapshotTasks) {
      taskSummaries['${t.dataset}#${t.id}'] =
          'keep ${t.lifetimeValue} ${t.lifetimeUnit} • rec:${t.recursive} • enabled:${t.enabled}';
    }

    final appSummaries = <String, String>{};
    final crashedApps = <String>[];
    final latestTagApps = <String>[];
    for (final a in snap.installedApps) {
      final portsStr =
          a.usedPorts.isEmpty ? 'host/none' : a.usedPorts.join(',');
      final imgStr = a.containerImages.isEmpty
          ? ''
          : ' • imgs:${a.containerImages.take(3).join(',')}';
      appSummaries[a.name] =
          '${a.state} • ${a.customApp ? 'custom' : 'catalog'} • ports:$portsStr$imgStr';
      if (a.state.toUpperCase() == 'CRASHED') {
        crashedApps.add(a.name);
      }
      final usesLatest = a.containerImages.any((img) {
        final lower = img.toLowerCase().trim();
        return lower.endsWith(':latest') ||
            (!lower.contains(':') && lower.isNotEmpty);
      });
      if (usesLatest) {
        latestTagApps.add(a.name);
      }
    }

    final serviceSummaries = <String, String>{};
    for (final svc in effectiveServices) {
      if (const {'cifs', 'ssh', 'nfs', 'smartd', 'ups'}.contains(svc.service)) {
        serviceSummaries[svc.service] =
            '${svc.state} • autostart:${svc.enabled}';
      }
    }

    final vmSummaries = <String, String>{};
    final errorVmNames = <String>[];
    for (final vm in snap.vms) {
      vmSummaries[vm.name] =
          '${vm.status} • ${vm.vcpus} vCPU • ${vm.memoryMiB} MiB • autostart:${vm.autostart}';
      if (vm.hasError) {
        errorVmNames.add(vm.name);
      }
    }

    final failedReplications = snap.replications
        .where((r) => r.enabled && r.hasError)
        .map((r) => r.name)
        .toList(growable: false);
    final failedCloudSyncs = snap.cloudSyncs
        .where((c) => c.enabled && c.hasError)
        .map((c) => c.description)
        .toList(growable: false);

    final interfaceSummaries = <String, String>{};
    final downgradedIfaces = <String>[];
    final cronJobSummaries = <String, String>{};
    final initScriptSummaries = <String, String>{};
    final nfsShareSummaries = <String, String>{};
    final unrestrictedNfs = <String>[];

    if (deepAudit != null) {
      for (final iface in deepAudit.interfaces) {
        interfaceSummaries[iface.name] =
            '${iface.linkUp ? 'UP' : 'DOWN'} • ${iface.mediaSubtype.isEmpty ? iface.type : iface.mediaSubtype} • MTU:${iface.mtu} • ${iface.addresses.join(',')}';
        if (iface.isSpeedDowngraded) {
          downgradedIfaces.add('${iface.name} (${iface.mediaSubtype})');
        }
      }
      for (final c in deepAudit.cronJobs) {
        final key = c.description.isNotEmpty ? c.description : 'cron#${c.id}';
        cronJobSummaries[key] =
            '${c.scheduleLabel} • user:${c.user} • enabled:${c.enabled} • ${c.command}';
      }
      for (final s in deepAudit.initScripts) {
        final key =
            s.comment.isNotEmpty ? s.comment : '${s.when}#${s.id}';
        initScriptSummaries[key] =
            '${s.when} • ${s.type} • enabled:${s.enabled} • ${s.target}';
      }
      for (final n in deepAudit.nfsShares) {
        nfsShareSummaries[n.path] =
            'enabled:${n.enabled} • nets:${n.networks.isEmpty ? 'ANY' : n.networks.join(',')} • hosts:${n.hosts.isEmpty ? 'ANY' : n.hosts.join(',')}';
        if (n.isUnrestricted) {
          unrestrictedNfs.add(n.path);
        }
      }
    }

    final detectedRemote = appFingerprintDetector
        .matchesForCategory(snap.installedApps, CloudServiceCategory.remoteAccess)
        .map((m) => m.displayLabel)
        .toSet()
        .toList();
    final scrubPools = snap.scrubTasks
        .where((t) => t.enabled && t.poolName.isNotEmpty)
        .map((t) => t.poolName)
        .toSet()
        .length;

    return ConfigAuditSnapshot(
      id: 'audit-${ts.millisecondsSinceEpoch}',
      serverId: snap.serverProfile.id,
      hostname: snap.systemInfo.hostname,
      truenasVersion: snap.systemInfo.version,
      capturedAt: ts,
      poolSummaries: poolSummaries,
      spaceSummaries: spaceSummaries,
      userSummaries: userSummaries,
      snapshotTaskSummaries: taskSummaries,
      appSummaries: appSummaries,
      serviceSummaries: serviceSummaries,
      vmSummaries: vmSummaries,
      interfaceSummaries: interfaceSummaries,
      cronJobSummaries: cronJobSummaries,
      initScriptSummaries: initScriptSummaries,
      nfsShareSummaries: nfsShareSummaries,
      dockerPool: snap.dockerStatus?.pool,
      remoteHost: snap.serverProfile.remoteHost,
      updateAvailableVersion: snap.officialUpdate?.isAvailable == true
          ? snap.officialUpdate?.newVersion
          : null,
      activeAlertCount: snap.activeAlerts.length,
      hasStripePool: hasStripe,
      hasSmbShares: snap.allSmbShares.isNotEmpty ||
          snap.datasets.any((d) => d.smbShare != null),
      detectedRemoteApps: detectedRemote,
      scrubEnabledPoolCount: scrubPools,
      twoFactorEnabled: snap.securityPosture?.twoFactorGlobalEnabled,
      sshPasswordAuthEnabled: snap.securityPosture?.sshPasswordAuthEnabled,
      sshRootLoginEnabled: snap.securityPosture?.sshRootLoginEnabled,
      upsConfigured: snap.upsStatus?.configured ?? false,
      highUsagePools: highUsagePools,
      ioErrorPools: ioErrorPools,
      hotDisks: hotDisks,
      encryptedDatasetCount: encryptedCount,
      unprotectedSharedDatasets: unprotectedShared,
      failedReplications: failedReplications,
      failedCloudSyncs: failedCloudSyncs,
      guestOkShares: guestOkShares,
      unrestrictedNfsShares: unrestrictedNfs,
      activeCertName: deepAudit?.activeCertName,
      activeCertDaysRemaining: deepAudit?.activeCertDaysRemaining,
      uiHttpsRedirect: deepAudit?.uiHttpsRedirect,
      enabledAlertServiceCount: deepAudit?.alertServicesQueried == true
          ? deepAudit!.enabledAlertServiceNames.length
          : null,
      crashedAppNames: crashedApps,
      latestTagApps: latestTagApps,
      errorVmNames: errorVmNames,
      downgradedInterfaces: downgradedIfaces,
    );
  }

  /// Computes a section-by-section timeline diff between [previous] and [current],
  /// including custom VMs, network interfaces, cron jobs, init/shutdown scripts,
  /// NFS exports, and custom Docker Compose images/ports.
  List<ConfigDiffItem> diffSnapshots({
    required ConfigAuditSnapshot previous,
    required ConfigAuditSnapshot current,
    bool isChinese = false,
  }) {
    final diffs = <ConfigDiffItem>[];

    if (previous.truenasVersion != current.truenasVersion) {
      diffs.add(
        ConfigDiffItem(
          section: 'system',
          domain: 'security',
          targetKey: 'system:version',
          title: isChinese ? 'TrueNAS 系统版本' : 'TrueNAS OS Version',
          changeType: ConfigDiffType.changed,
          summaryValue: current.truenasVersion,
          beforeValue: previous.truenasVersion,
          afterValue: current.truenasVersion,
          recommendedRoute: '/overview',
        ),
      );
    }

    if ((previous.dockerPool ?? '') != (current.dockerPool ?? '')) {
      diffs.add(
        ConfigDiffItem(
          section: 'apps',
          domain: 'runtime',
          targetKey: 'docker:pool',
          title: isChinese ? 'Docker 应用存储池' : 'Docker Apps Pool',
          changeType: ConfigDiffType.changed,
          summaryValue: current.dockerPool ?? (isChinese ? '未配置' : 'Unconfigured'),
          beforeValue:
              previous.dockerPool ?? (isChinese ? '未配置' : 'Unconfigured'),
          afterValue:
              current.dockerPool ?? (isChinese ? '未配置' : 'Unconfigured'),
          recommendedRoute: '/apps',
        ),
      );
    }

    if ((previous.remoteHost ?? '') != (current.remoteHost ?? '')) {
      diffs.add(
        ConfigDiffItem(
          section: 'system',
          domain: 'runtime',
          targetKey: 'system:remote',
          title: isChinese ? '加密远程访问地址' : 'Encrypted Remote Endpoint',
          changeType: ConfigDiffType.changed,
          summaryValue: current.remoteHost ?? (isChinese ? '已清除' : 'Cleared'),
          beforeValue: previous.remoteHost ?? (isChinese ? '无' : 'None'),
          afterValue: current.remoteHost ?? (isChinese ? '无' : 'None'),
          recommendedRoute: '/apps',
        ),
      );
    }

    _diffMap(
      diffs: diffs,
      section: 'pools',
      domain: 'storage',
      keyPrefix: 'pool:',
      prev: previous.poolSummaries,
      curr: current.poolSummaries,
      route: '/storage',
    );
    _diffMap(
      diffs: diffs,
      section: 'spaces',
      domain: 'protection',
      keyPrefix: 'space:',
      prev: previous.spaceSummaries,
      curr: current.spaceSummaries,
      route: '/spaces',
    );
    _diffMap(
      diffs: diffs,
      section: 'users',
      domain: 'security',
      keyPrefix: 'user:',
      prev: previous.userSummaries,
      curr: current.userSummaries,
      route: '/spaces',
    );
    _diffMap(
      diffs: diffs,
      section: 'snapshots',
      domain: 'protection',
      keyPrefix: 'snap:',
      prev: previous.snapshotTaskSummaries,
      curr: current.snapshotTaskSummaries,
      route: '/spaces',
    );
    _diffMap(
      diffs: diffs,
      section: 'apps',
      domain: 'runtime',
      keyPrefix: 'app:',
      prev: previous.appSummaries,
      curr: current.appSummaries,
      route: '/apps',
    );
    _diffMap(
      diffs: diffs,
      section: 'vms',
      domain: 'runtime',
      keyPrefix: 'vm:',
      prev: previous.vmSummaries,
      curr: current.vmSummaries,
      route: '/apps?tab=vms',
    );
    _diffMap(
      diffs: diffs,
      section: 'network',
      domain: 'runtime',
      keyPrefix: 'iface:',
      prev: previous.interfaceSummaries,
      curr: current.interfaceSummaries,
      route: '/system?tab=network',
    );
    _diffMap(
      diffs: diffs,
      section: 'cron',
      domain: 'runtime',
      keyPrefix: 'cron:',
      prev: previous.cronJobSummaries,
      curr: current.cronJobSummaries,
      route: '/system?tab=automation',
    );
    _diffMap(
      diffs: diffs,
      section: 'scripts',
      domain: 'runtime',
      keyPrefix: 'init:',
      prev: previous.initScriptSummaries,
      curr: current.initScriptSummaries,
      route: '/system?tab=automation',
    );
    _diffMap(
      diffs: diffs,
      section: 'nfs',
      domain: 'security',
      keyPrefix: 'nfs:',
      prev: previous.nfsShareSummaries,
      curr: current.nfsShareSummaries,
      route: '/spaces?tab=nfs',
    );
    _diffMap(
      diffs: diffs,
      section: 'services',
      domain: 'runtime',
      keyPrefix: 'service:',
      prev: previous.serviceSummaries,
      curr: current.serviceSummaries,
      route: '/system?tab=services',
    );

    return diffs;
  }

  /// Evaluates [current] across 4 professional NAS domains (18 deep checks)
  /// with concise single-line summaries and concrete affected-target lists.
  List<ConfigDiffItem> evaluateBaselineChecklist(
    ConfigAuditSnapshot current, {
    bool isChinese = false,
    bool updateCheckPending = false,
  }) {
    final checks = <ConfigDiffItem>[];
    final hasNoPools = current.poolSummaries.isEmpty;

    // ──────────────── 1. 存储与硬件健康 (storage) ────────────────

    checks.add(
      ConfigDiffItem(
        section: 'pools',
        domain: 'storage',
        targetKey: 'baseline:redundancy',
        title: isChinese ? '存储池数据冗余保护' : 'Storage Pool Redundancy',
        changeType: (hasNoPools || current.hasStripePool)
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        summaryValue: hasNoPools
            ? (isChinese ? '未建池' : 'No pools')
            : current.hasStripePool
                ? (isChinese ? '存在 STRIPE' : 'STRIPE pool')
                : (isChinese
                    ? '${current.poolSummaries.length} 池达标'
                    : '${current.poolSummaries.length} protected'),
        beforeValue: isChinese
            ? '建议：使用镜像 / RAIDZ1 / RAIDZ2 阵列防止单盘故障丢数据'
            : 'Recommended: Mirror / RAIDZ1 / RAIDZ2 redundancy',
        afterValue: hasNoPools
            ? (isChinese ? '尚未创建任何存储池' : 'No storage pool created yet')
            : current.hasStripePool
                ? (isChinese
                    ? '检测到无冗余直连 (STRIPE) 存储池'
                    : 'Zero-redundancy STRIPE pool detected')
                : (isChinese
                    ? '${current.poolSummaries.length} 个存储池均已开启冗余保护'
                    : '${current.poolSummaries.length} pool(s) protected'),
        recommendedRoute: '/storage',
      ),
    );

    if (!hasNoPools) {
      final hasHigh = current.highUsagePools.isNotEmpty;
      checks.add(
        ConfigDiffItem(
          section: 'pools',
          domain: 'storage',
          targetKey: 'baseline:pool_capacity',
          title: isChinese ? 'ZFS 存储池水位线 (< 80%)' : 'ZFS Pool Capacity Headroom (< 80%)',
          changeType: hasHigh
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: hasHigh
              ? current.highUsagePools.first
              : (isChinese ? '水位健康' : 'Healthy'),
          details: current.highUsagePools,
          beforeValue: isChinese
              ? '建议：ZFS 使用率超过 80% 会显著加剧碎片化并拖慢写入，超过 90% 属高危'
              : 'Recommended: Keep ZFS pool usage below 80% to avoid fragmentation & write slowdown',
          afterValue: hasHigh
              ? (isChinese
                  ? '以下存储池已超 80% 警戒线：${current.highUsagePools.join('、')}'
                  : 'Pools over 80%: ${current.highUsagePools.join(', ')}')
              : (isChinese
                  ? '全部存储池剩余空间充裕（< 80%）'
                  : 'All storage pools have healthy capacity headroom (< 80%)'),
          recommendedRoute: '/storage',
        ),
      );

      if (current.scrubEnabledPoolCount != null) {
        final scrubOk =
            current.scrubEnabledPoolCount! >= current.poolSummaries.length;
        checks.add(
          ConfigDiffItem(
            section: 'pools',
            domain: 'storage',
            targetKey: 'baseline:scrub',
            title: isChinese ? 'ZFS 定期校验 (Scrub)' : 'Scheduled ZFS Pool Scrub',
            changeType: scrubOk
                ? ConfigDiffType.baselineOk
                : ConfigDiffType.baselineWarning,
            summaryValue: isChinese
                ? '${current.scrubEnabledPoolCount}/${current.poolSummaries.length} 池已启'
                : '${current.scrubEnabledPoolCount}/${current.poolSummaries.length} pools',
            beforeValue: isChinese
                ? '建议：每个存储池均开启定期 Scrub 校验，及时修复静默位翻转'
                : 'Recommended: Periodic scrub enabled on every storage pool',
            afterValue: scrubOk
                ? (isChinese
                    ? '已在全部 ${current.scrubEnabledPoolCount} 个存储池启用'
                    : 'Enabled on all ${current.scrubEnabledPoolCount} pool(s)')
                : (isChinese
                    ? '仅 ${current.scrubEnabledPoolCount}/${current.poolSummaries.length} 个存储池配置了 Scrub 任务'
                    : 'Only ${current.scrubEnabledPoolCount}/${current.poolSummaries.length} pool(s) have a scrub schedule'),
            recommendedRoute: '/storage',
          ),
        );
      }

      final diskIssues = <String>[
        ...current.ioErrorPools,
        ...current.hotDisks,
      ];
      checks.add(
        ConfigDiffItem(
          section: 'pools',
          domain: 'storage',
          targetKey: 'baseline:disk_health',
          title: isChinese ? '硬盘温控与 ZFS I/O 错误计数' : 'Drive Thermals & ZFS I/O Errors',
          changeType: diskIssues.isEmpty
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          summaryValue: diskIssues.isEmpty
              ? (isChinese ? '0 异常' : '0 issues')
              : (isChinese ? '${diskIssues.length} 项异常' : '${diskIssues.length} issue(s)'),
          details: diskIssues,
          beforeValue: isChinese
              ? '建议：硬盘运行温度 < 50°C，且 ZFS 读/写/校验错误计数为 0'
              : 'Recommended: Drive temperatures < 50°C and zero ZFS read/write/checksum errors',
          afterValue: diskIssues.isEmpty
              ? (isChinese ? '所有硬盘温度正常且 0 I/O 错误' : 'All drives cool with 0 I/O errors')
              : diskIssues.join('；'),
          recommendedRoute: '/storage',
        ),
      );
    }

    if (current.encryptedDatasetCount > 0) {
      checks.add(
        ConfigDiffItem(
          section: 'spaces',
          domain: 'storage',
          targetKey: 'baseline:encryption_keys',
          title: isChinese ? 'ZFS 加密数据集密钥灾备' : 'Encrypted Dataset Key Backup',
          changeType: ConfigDiffType.baselineOk,
          summaryValue: isChinese
              ? '${current.encryptedDatasetCount} 个加密卷'
              : '${current.encryptedDatasetCount} encrypted',
          beforeValue: isChinese
              ? '提示：检测到 ZFS 加密数据集，务必通过配置保险箱定期导出并离线保管加密密钥'
              : 'Reminder: Export & store ZFS encryption keys offline via Config Vault',
          afterValue: isChinese
              ? '已识别 ${current.encryptedDatasetCount} 个加密数据集，建议导出含密钥的官方备份至离线 U 盘'
              : 'Detected ${current.encryptedDatasetCount} encrypted dataset(s); keep an offline key backup',
          recommendedRoute: '/system?tab=audit',
        ),
      );
    }

    // ──────────────── 2. 数据保护与灾备 (protection) ────────────────

    final hasAutoSnapshots = current.snapshotTaskSummaries.isNotEmpty;
    final hasUnprotected = current.unprotectedSharedDatasets.isNotEmpty;
    checks.add(
      ConfigDiffItem(
        section: 'snapshots',
        domain: 'protection',
        targetKey: 'baseline:timemachine',
        title: isChinese ? '核心共享空间自动快照覆盖' : 'Shared Space Auto-Snapshot Coverage',
        changeType: (hasUnprotected || (current.spaceSummaries.isNotEmpty && !hasAutoSnapshots))
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        summaryValue: hasUnprotected
            ? (isChinese
                ? '${current.unprotectedSharedDatasets.length} 个未覆盖'
                : '${current.unprotectedSharedDatasets.length} uncovered')
            : (isChinese
                ? '${current.snapshotTaskSummaries.length} 个计划'
                : '${current.snapshotTaskSummaries.length} active'),
        details: current.unprotectedSharedDatasets,
        beforeValue: isChinese
            ? '建议：每个承载 SMB 数据的共享数据集都应被定时快照（含递归任务）覆盖，防勒索或误删'
            : 'Recommended: Every SMB-backed dataset covered by a periodic snapshot schedule',
        afterValue: hasUnprotected
            ? (isChinese
                ? '以下共享数据集尚未被定时快照覆盖：${current.unprotectedSharedDatasets.join('、')}'
                : 'Shared datasets without snapshot schedule: ${current.unprotectedSharedDatasets.join(', ')}')
            : hasAutoSnapshots
                ? (isChinese
                    ? '全部共享数据集均已覆盖（共 ${current.snapshotTaskSummaries.length} 个计划）'
                    : 'All shared datasets covered (${current.snapshotTaskSummaries.length} schedule(s))')
                : (isChinese
                    ? '尚未配置自动定时快照'
                    : 'No automatic snapshot schedules configured'),
        recommendedRoute: '/spaces',
      ),
    );

    if (current.failedReplications.isNotEmpty || current.failedCloudSyncs.isNotEmpty) {
      final failed = [
        ...current.failedReplications.map((r) => 'Replication: $r'),
        ...current.failedCloudSyncs.map((c) => 'CloudSync: $c'),
      ];
      checks.add(
        ConfigDiffItem(
          section: 'snapshots',
          domain: 'protection',
          targetKey: 'baseline:offsite_jobs',
          title: isChinese ? '异地复制 / 云同步任务状态' : 'ZFS Replication & Cloud Sync Jobs',
          changeType: ConfigDiffType.baselineWarning,
          summaryValue: isChinese
              ? '${failed.length} 项失败'
              : '${failed.length} failed',
          details: failed,
          beforeValue: isChinese
              ? '建议：定期核对 3-2-1 异地同步任务日志，确保灾备链路可用'
              : 'Recommended: Keep offsite replication & cloud sync tasks passing',
          afterValue: failed.join('；'),
          recommendedRoute: '/storage?tab=protection',
        ),
      );
    }

    checks.add(
      ConfigDiffItem(
        section: 'system',
        domain: 'protection',
        targetKey: 'baseline:ups',
        title: isChinese ? 'UPS 不间断电源断电保护' : 'UPS Battery Power Protection',
        changeType: current.upsConfigured
            ? ConfigDiffType.baselineOk
            : ConfigDiffType.baselineWarning,
        summaryValue: current.upsConfigured
            ? (isChinese ? '已启用' : 'Active')
            : (isChinese ? '未配置' : 'Not set'),
        beforeValue: isChinese
            ? '建议：配置 UPS 防意外断电损毁 ZFS 写入缓存或阵列元数据'
            : 'Recommended: Configure UPS for clean shutdown during power outages',
        afterValue: current.upsConfigured
            ? (isChinese ? 'UPS 已配置并启用' : 'UPS configured & active')
            : (isChinese
                ? '未检测到 UPS 配置（若有市电波动风险建议接入 USB/网络 UPS）'
                : 'No UPS configured'),
        recommendedRoute: '/system?tab=services',
      ),
    );

    // ──────────────── 3. 账号与网络安全 (security) ────────────────

    if (current.activeCertDaysRemaining != null) {
      final days = current.activeCertDaysRemaining!;
      final certWarn = days <= 30;
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:cert_expiry',
          title: isChinese ? 'WebUI TLS 证书有效期' : 'WebUI TLS Certificate Validity',
          changeType: certWarn
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: days < 0
              ? (isChinese ? '已过期 ${-days} 天' : 'Expired ${-days}d ago')
              : (isChinese ? '剩余 $days 天' : '${days}d left'),
          beforeValue: isChinese
              ? '建议：TrueNAS 默认内置自签名证书到期后不会自动续签，建议到期前 30 天内续签或接入 ACME'
              : 'Recommended: Renew TLS certificate at least 30 days before expiry (built-in certs do not auto-renew)',
          afterValue: days < 0
              ? (isChinese
                  ? '证书「${current.activeCertName ?? 'default'}」已过期 ${-days} 天，请在 TrueNAS 后台续签'
                  : 'Certificate "${current.activeCertName ?? 'default'}" expired ${-days} days ago')
              : (isChinese
                  ? '证书「${current.activeCertName ?? 'default'}」剩余有效 $days 天'
                  : 'Certificate "${current.activeCertName ?? 'default'}" valid for $days more days'),
          recommendedRoute: '/system?tab=security',
        ),
      );
    }

    if (current.uiHttpsRedirect != null) {
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:https_redirect',
          title: isChinese ? '管理后台强制 HTTPS 跳转' : 'WebUI Force HTTP -> HTTPS Redirect',
          changeType: current.uiHttpsRedirect!
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          summaryValue: current.uiHttpsRedirect!
              ? (isChinese ? '已开启' : 'Enabled')
              : (isChinese ? '未强制' : 'Off'),
          beforeValue: isChinese
              ? '建议：开启 HTTP 自动跳转 HTTPS，避免局域网明文暴露管理凭据'
              : 'Recommended: Enable HTTP -> HTTPS redirect in System -> General Settings',
          afterValue: current.uiHttpsRedirect!
              ? (isChinese ? '已启用强制 HTTPS 跳转' : 'HTTPS redirect enabled')
              : (isChinese
                  ? '未开启 HTTP→HTTPS 自动跳转'
                  : 'HTTP -> HTTPS redirect is disabled'),
          recommendedRoute: '/system?tab=general',
        ),
      );
    }

    if (current.enabledAlertServiceCount != null) {
      final hasAlerts = current.enabledAlertServiceCount! > 0;
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:alert_channels',
          title: isChinese ? '故障告警通知推送通道' : 'Alert Notification Channels',
          changeType: hasAlerts
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          summaryValue: hasAlerts
              ? (isChinese
                  ? '${current.enabledAlertServiceCount} 个通道'
                  : '${current.enabledAlertServiceCount} active')
              : (isChinese ? '未配置' : 'None'),
          beforeValue: isChinese
              ? '建议：至少启用 1 个告警推送（邮件 / Telegram / Webhook），防止坏盘后浑然不知'
              : 'Recommended: Enable >= 1 alert service (Email / Telegram / Webhook) so disk failures are never missed',
          afterValue: hasAlerts
              ? (isChinese
                  ? '已启用 ${current.enabledAlertServiceCount} 个告警通知服务'
                  : '${current.enabledAlertServiceCount} alert notification service(s) active')
              : (isChinese
                  ? '未启用任何外部告警推送通道'
                  : 'No external alert notification service enabled'),
          recommendedRoute: '/system?tab=notifications',
        ),
      );
    }

    if (current.hasSmbShares) {
      final hasGuest = current.guestOkShares.isNotEmpty;
      checks.add(
        ConfigDiffItem(
          section: 'spaces',
          domain: 'security',
          targetKey: 'baseline:smb_guest',
          title: isChinese ? 'SMB 匿名访客暴露检查' : 'SMB Anonymous Guest Exposure',
          changeType: hasGuest
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: hasGuest
              ? (isChinese
                  ? '${current.guestOkShares.length} 个允许匿名'
                  : '${current.guestOkShares.length} guest-open')
              : (isChinese ? '无匿名共享' : 'Locked'),
          details: current.guestOkShares,
          beforeValue: isChinese
              ? '建议：除只读公共目录外，关闭 SMB 的「Allow Guest Access」防止局域网任意设备无密读写'
              : 'Recommended: Disable Guest Access on private SMB shares',
          afterValue: hasGuest
              ? (isChinese
                  ? '检测到允许匿名访客的 SMB 共享：${current.guestOkShares.join('、')}'
                  : 'Guest-accessible SMB shares: ${current.guestOkShares.join(', ')}')
              : (isChinese ? '所有 SMB 共享均需账号认证访问' : 'All SMB shares require authentication'),
          recommendedRoute: '/spaces',
        ),
      );
    }

    if (current.unrestrictedNfsShares.isNotEmpty) {
      checks.add(
        ConfigDiffItem(
          section: 'nfs',
          domain: 'security',
          targetKey: 'baseline:nfs_unrestricted',
          title: isChinese ? 'NFS 无网段白名单导出检查' : 'Unrestricted NFS Exports',
          changeType: ConfigDiffType.baselineWarning,
          summaryValue: isChinese
              ? '${current.unrestrictedNfsShares.length} 处无限制'
              : '${current.unrestrictedNfsShares.length} unrestricted',
          details: current.unrestrictedNfsShares,
          beforeValue: isChinese
              ? '建议：为 NFS 共享指定允许的局域网段或主机 IP 白名单'
              : 'Recommended: Restrict NFS exports by authorized networks or hosts',
          afterValue: isChinese
              ? '以下 NFS 共享未限制客户端网段/主机：${current.unrestrictedNfsShares.join('、')}'
              : 'NFS exports with no network/host restriction: ${current.unrestrictedNfsShares.join(', ')}',
          recommendedRoute: '/spaces?tab=nfs',
        ),
      );
    }

    if (current.twoFactorEnabled != null) {
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:2fa',
          title: isChinese ? '管理员双因素验证 (2FA)' : 'Admin Two-Factor Auth (2FA)',
          changeType: current.twoFactorEnabled!
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          summaryValue: current.twoFactorEnabled!
              ? (isChinese ? '已开启' : 'Enabled')
              : (isChinese ? '未开启' : 'Disabled'),
          beforeValue: isChinese
              ? '建议：为管理员开启全局 2FA 动态口令保护'
              : 'Recommended: Enable global 2FA (TOTP) for administrators',
          afterValue: current.twoFactorEnabled!
              ? (isChinese ? '已在 TrueNAS 全局开启' : 'Enabled globally on TrueNAS')
              : (isChinese
                  ? '尚未开启（可前往「系统运维 → 安全与 2FA」扫码开启）'
                  : 'Disabled (enable in System Ops > 2FA & Security)'),
          recommendedRoute: '/system?tab=security',
        ),
      );
    }

    final sshStatus = current.serviceSummaries['ssh'] ?? '';
    final sshRunning = sshStatus.startsWith('RUNNING');
    if (sshRunning &&
        (current.sshPasswordAuthEnabled != null ||
            current.sshRootLoginEnabled != null)) {
      final sshWeak = (current.sshPasswordAuthEnabled ?? false) ||
          (current.sshRootLoginEnabled ?? false);
      final reasons = <String>[
        if (current.sshPasswordAuthEnabled == true)
          (isChinese ? '允许 SSH 密码登录' : 'Password auth enabled'),
        if (current.sshRootLoginEnabled == true)
          (isChinese ? '允许 root 直接 SSH 登录' : 'Root SSH login enabled'),
      ];
      checks.add(
        ConfigDiffItem(
          section: 'security',
          domain: 'security',
          targetKey: 'baseline:ssh',
          title: isChinese ? 'SSH 仅密钥与禁 Root 加固' : 'SSH Key-Only & No-Root Hardening',
          changeType: sshWeak
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: sshWeak
              ? (isChinese ? '${reasons.length} 项待加固' : 'Needs hardening')
              : (isChinese ? '已加固' : 'Hardened'),
          details: reasons,
          beforeValue: isChinese
              ? '建议：关闭 SSH 密码登录与 root 直连，仅允许普通管理员 SSH 公钥'
              : 'Recommended: Disable SSH password auth & direct root login (keys only)',
          afterValue: sshWeak
              ? reasons.join('；')
              : (isChinese
                  ? '已禁用 SSH 密码登录与 root 直连'
                  : 'SSH password auth & root login disabled'),
          recommendedRoute: '/system?tab=services',
        ),
      );
    }

    checks.add(
      ConfigDiffItem(
        section: 'system',
        domain: 'security',
        targetKey: 'baseline:updates',
        title: isChinese ? 'TrueNAS 官方安全更新' : 'Official TrueNAS Updates',
        changeType: current.updateAvailableVersion != null
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        summaryValue: current.updateAvailableVersion != null
            ? current.updateAvailableVersion!
            : (updateCheckPending
                ? (isChinese ? '检查中…' : 'Checking…')
                : (isChinese ? '已是最新' : 'Up to date')),
        beforeValue: isChinese
            ? '建议：保持 TrueNAS 为官方最新稳定版本'
            : 'Recommended: Keep TrueNAS on the latest official stable release',
        afterValue: current.updateAvailableVersion != null
            ? (isChinese
                ? '发现官方新版本：${current.updateAvailableVersion}'
                : 'Update available: ${current.updateAvailableVersion}')
            : updateCheckPending
                ? (isChinese
                    ? '正在联网检查 TrueNAS 官方更新…'
                    : 'Checking for official updates…')
                : (isChinese
                    ? '已是最新（${current.truenasVersion}）'
                    : 'Up to date (${current.truenasVersion})'),
        recommendedRoute: '/overview',
      ),
    );

    // ──────────────── 4. 应用与虚拟化运行时 (runtime) ────────────────

    if (current.appSummaries.isNotEmpty) {
      final hasCrashed = current.crashedAppNames.isNotEmpty;
      final hasLatest = current.latestTagApps.isNotEmpty;
      final details = <String>[
        for (final c in current.crashedAppNames)
          isChinese ? '异常崩溃：$c' : 'Crashed: $c',
        for (final l in current.latestTagApps)
          isChinese ? '未锁定版本 (:latest)：$l' : 'Unpinned :latest image: $l',
      ];
      checks.add(
        ConfigDiffItem(
          section: 'apps',
          domain: 'runtime',
          targetKey: 'baseline:apps_runtime',
          title: isChinese ? 'Docker 应用健康与镜像版本锁定' : 'Docker Apps Health & Image Pinning',
          changeType: (hasCrashed || hasLatest)
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: hasCrashed
              ? (isChinese
                  ? '${current.crashedAppNames.length} 个崩溃'
                  : '${current.crashedAppNames.length} crashed')
              : hasLatest
                  ? (isChinese
                      ? '${current.latestTagApps.length} 个用 :latest'
                      : '${current.latestTagApps.length} :latest')
                  : (isChinese
                      ? '${current.appSummaries.length} 个应用正常'
                      : '${current.appSummaries.length} healthy'),
          details: details,
          beforeValue: isChinese
              ? '建议：确保容器无 CRASHED 状态，且生产自定义 Compose 尽量锁定具体镜像版本号避免 :latest 突发破坏性更新'
              : 'Recommended: Zero CRASHED containers and pinned image tags instead of :latest in custom Compose apps',
          afterValue: details.isEmpty
              ? (isChinese
                  ? '全部 ${current.appSummaries.length} 个应用运行稳定且版本明确'
                  : 'All ${current.appSummaries.length} apps healthy with pinned tags')
              : (isChinese
                  ? '共发现 ${details.length} 项应用运行/镜像版本建议'
                  : '${details.length} app runtime / image-pinning finding(s)'),
          recommendedRoute: '/apps',
        ),
      );
    }

    if (current.vmSummaries.isNotEmpty) {
      final hasVmErr = current.errorVmNames.isNotEmpty;
      checks.add(
        ConfigDiffItem(
          section: 'vms',
          domain: 'runtime',
          targetKey: 'baseline:vm_health',
          title: isChinese ? 'KVM 虚拟机状态健康度' : 'KVM Virtual Machines Health',
          changeType: hasVmErr
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: hasVmErr
              ? (isChinese
                  ? '${current.errorVmNames.length} 台异常'
                  : '${current.errorVmNames.length} error')
              : (isChinese
                  ? '${current.vmSummaries.length} 台正常'
                  : '${current.vmSummaries.length} healthy'),
          details: current.errorVmNames,
          beforeValue: isChinese
              ? '建议：排查处于 ERROR 态的虚拟机（常见于已关机直通 PCIe/USB 设备变动）'
              : 'Recommended: Review VMs reporting ERROR (often PCIe/USB passthrough changes on stopped VMs)',
          afterValue: hasVmErr
              ? (isChinese
                  ? 'TrueNAS 报告异常虚拟机：${current.errorVmNames.join('、')}'
                  : 'VMs reporting ERROR: ${current.errorVmNames.join(', ')}')
              : (isChinese
                  ? '全部 ${current.vmSummaries.length} 台虚拟机状态正常'
                  : 'All ${current.vmSummaries.length} VMs normal'),
          recommendedRoute: '/apps?tab=vms',
        ),
      );
    }

    if (current.interfaceSummaries.isNotEmpty) {
      final hasDowngrade = current.downgradedInterfaces.isNotEmpty;
      checks.add(
        ConfigDiffItem(
          section: 'network',
          domain: 'runtime',
          targetKey: 'baseline:nic_speed',
          title: isChinese ? '物理网卡链路速率检查' : 'Physical NIC Link Speed',
          changeType: hasDowngrade
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: hasDowngrade
              ? current.downgradedInterfaces.first
              : (isChinese ? '链路正常' : 'Full speed'),
          details: current.downgradedInterfaces,
          beforeValue: isChinese
              ? '建议：确保千兆/万兆物理网口未因网线接触不良意外降速至 100Mbps'
              : 'Recommended: Ensure physical NICs are not downgraded to 100Mbps/10Mbps due to cabling',
          afterValue: hasDowngrade
              ? (isChinese
                  ? '检测到疑似降速网口：${current.downgradedInterfaces.join('、')}'
                  : 'Potential link-speed downgrade: ${current.downgradedInterfaces.join(', ')}')
              : (isChinese
                  ? '活动物理网卡均处于正常高速协商状态'
                  : 'Active physical interfaces negotiating normally'),
          recommendedRoute: '/system?tab=network',
        ),
      );
    }

    final hasRemote =
        current.remoteHost != null && current.remoteHost!.trim().isNotEmpty;
    final hasDetectedRemoteApp = current.detectedRemoteApps.isNotEmpty;
    checks.add(
      ConfigDiffItem(
        section: 'system',
        domain: 'runtime',
        targetKey: 'baseline:remote',
        title: isChinese
            ? '加密远程回家通道'
            : 'Encrypted Remote Access Endpoint',
        changeType: (hasRemote || hasDetectedRemoteApp)
            ? ConfigDiffType.baselineOk
            : ConfigDiffType.baselineWarning,
        summaryValue: hasRemote
            ? (isChinese ? '已绑定' : 'Bound')
            : hasDetectedRemoteApp
                ? (isChinese ? '待绑定地址' : 'Detected')
                : (isChinese ? '未配置' : 'Not set'),
        beforeValue: isChinese
            ? '建议：配置 Tailscale / ZeroTier / WireGuard / 自有域名，外出无缝加密访问'
            : 'Recommended: Bind a VPN IP or domain (Tailscale / ZeroTier / WireGuard / DDNS)',
        afterValue: hasRemote
            ? current.remoteHost
            : hasDetectedRemoteApp
                ? (isChinese
                    ? '已在 NAS 检测到 ${current.detectedRemoteApps.join('、')} — 建议在 PoolDeck 绑定远程地址'
                    : 'Detected on NAS (${current.detectedRemoteApps.join(', ')}) — bind remote address in PoolDeck')
                : (isChinese ? '尚未配置' : 'Not configured yet'),
        recommendedRoute: '/apps',
      ),
    );

    final cifsStatus = current.serviceSummaries['cifs'] ?? '';
    final smbStoppedWhileUsed =
        current.hasSmbShares && cifsStatus.startsWith('STOPPED');
    if (current.hasSmbShares) {
      checks.add(
        ConfigDiffItem(
          section: 'services',
          domain: 'runtime',
          targetKey: 'baseline:smb',
          title: isChinese ? 'SMB 文件共享服务状态' : 'SMB File Sharing Service',
          changeType: smbStoppedWhileUsed
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          summaryValue: smbStoppedWhileUsed
              ? (isChinese ? '已停止' : 'Stopped')
              : (isChinese ? '运行中' : 'Running'),
          beforeValue: isChinese
              ? '建议：存在共享空间时保持 SMB 服务正常运行'
              : 'Recommended: RUNNING when SMB shares exist',
          afterValue: cifsStatus.isEmpty
              ? (isChinese ? '未知' : 'Unknown')
              : cifsStatus,
          recommendedRoute: '/system?tab=services',
        ),
      );
    }

    return checks;
  }

  void _diffMap({
    required List<ConfigDiffItem> diffs,
    required String section,
    required String domain,
    required String keyPrefix,
    required Map<String, String> prev,
    required Map<String, String> curr,
    String? route,
    String? nativePath,
  }) {
    final allKeys = <String>{...prev.keys, ...curr.keys}.toList()..sort();
    for (final k in allKeys) {
      final before = prev[k];
      final after = curr[k];
      if (before == null && after != null) {
        diffs.add(
          ConfigDiffItem(
            section: section,
            domain: domain,
            targetKey: '$keyPrefix$k',
            title: k,
            changeType: ConfigDiffType.added,
            summaryValue: after,
            afterValue: after,
            recommendedRoute: route,
            nativeWebUiPath: nativePath,
          ),
        );
      } else if (before != null && after == null) {
        diffs.add(
          ConfigDiffItem(
            section: section,
            domain: domain,
            targetKey: '$keyPrefix$k',
            title: k,
            changeType: ConfigDiffType.removed,
            summaryValue: before,
            beforeValue: before,
            recommendedRoute: route,
            nativeWebUiPath: nativePath,
          ),
        );
      } else if (before != after) {
        diffs.add(
          ConfigDiffItem(
            section: section,
            domain: domain,
            targetKey: '$keyPrefix$k',
            title: k,
            changeType: ConfigDiffType.changed,
            summaryValue: after,
            beforeValue: before,
            afterValue: after,
            recommendedRoute: route,
            nativeWebUiPath: nativePath,
          ),
        );
      }
    }
  }
}
