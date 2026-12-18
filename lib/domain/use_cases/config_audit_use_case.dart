import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';

part 'config_audit_baseline_checklist.dart';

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
    final storage = _collectStorageAudit(snap, effectiveSnapshotTasks);
    final workloads = _collectWorkloadsAudit(
      snap,
      effectiveSnapshotTasks,
      effectiveServices,
    );
    final deep = _collectDeepAudit(deepAudit);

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
      poolSummaries: storage.poolSummaries,
      spaceSummaries: storage.spaceSummaries,
      userSummaries: workloads.userSummaries,
      snapshotTaskSummaries: workloads.taskSummaries,
      appSummaries: workloads.appSummaries,
      serviceSummaries: workloads.serviceSummaries,
      vmSummaries: workloads.vmSummaries,
      interfaceSummaries: deep.interfaceSummaries,
      cronJobSummaries: deep.cronJobSummaries,
      initScriptSummaries: deep.initScriptSummaries,
      nfsShareSummaries: deep.nfsShareSummaries,
      dockerPool: snap.dockerStatus?.pool,
      remoteHost: snap.serverProfile.remoteHost,
      updateAvailableVersion: snap.officialUpdate?.isAvailable == true
          ? snap.officialUpdate?.newVersion
          : null,
      activeAlertCount: snap.activeAlerts.length,
      hasStripePool: storage.hasStripe,
      hasSmbShares: snap.allSmbShares.isNotEmpty ||
          snap.datasets.any((d) => d.smbShare != null),
      detectedRemoteApps: detectedRemote,
      scrubEnabledPoolCount: scrubPools,
      twoFactorEnabled: snap.securityPosture?.twoFactorGlobalEnabled,
      sshPasswordAuthEnabled: snap.securityPosture?.sshPasswordAuthEnabled,
      sshRootLoginEnabled: snap.securityPosture?.sshRootLoginEnabled,
      upsConfigured: snap.upsStatus?.configured ?? false,
      highUsagePools: storage.highUsagePools,
      ioErrorPools: storage.ioErrorPools,
      hotDisks: storage.hotDisks,
      encryptedDatasetCount: storage.encryptedCount,
      unprotectedSharedDatasets: storage.unprotectedShared,
      failedReplications: workloads.failedReplications,
      failedCloudSyncs: workloads.failedCloudSyncs,
      guestOkShares: storage.guestOkShares,
      unrestrictedNfsShares: deep.unrestrictedNfs,
      activeCertName: deepAudit?.activeCertName,
      activeCertDaysRemaining: deepAudit?.activeCertDaysRemaining,
      uiHttpsRedirect: deepAudit?.uiHttpsRedirect,
      enabledAlertServiceCount: deepAudit?.alertServicesQueried == true
          ? deepAudit!.enabledAlertServiceNames.length
          : null,
      crashedAppNames: workloads.crashedApps,
      latestTagApps: workloads.latestTagApps,
      errorVmNames: workloads.errorVmNames,
      downgradedInterfaces: deep.downgradedIfaces,
    );
  }

  ({
    Map<String, String> poolSummaries,
    List<String> highUsagePools,
    List<String> ioErrorPools,
    List<String> hotDisks,
    Map<String, String> spaceSummaries,
    List<String> unprotectedShared,
    List<String> guestOkShares,
    int encryptedCount,
    bool hasStripe,
  }) _collectStorageAudit(
    DashboardSnapshot snap,
    List<SnapshotTaskDto> snapshotTasks,
  ) {
    final poolSummaries = <String, String>{};
    final highUsagePools = <String>[];
    final ioErrorPools = <String>[];
    var hasStripe = false;
    for (final p in snap.pools) {
      if (p.dto.dataVdevs.any((v) => v.type == 'STRIPE')) hasStripe = true;
      final pct = (p.usedRatio * 100).round();
      if (pct >= 80) highUsagePools.add('${p.dto.name} ($pct%)');
      if (p.dto.ioErrorMembers.isNotEmpty || p.dto.faultyMembers.isNotEmpty) {
        ioErrorPools.add(
          '${p.dto.name} (${p.dto.faultyMembers.length} fault, ${p.dto.ioErrorMembers.length} I/O)',
        );
      }
      poolSummaries[p.dto.name] =
          '${p.topologyPlainLabel} • ${p.dto.status} • $pct% • ${p.guardrail.status.name}';
    }

    final hotDisks = <String>[
      for (final d in snap.physicalDisks)
        if ((d.temperatureCelsius ?? 0) >= 50) '${d.name} (${d.temperatureCelsius}°C)',
    ];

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
          !_datasetCoveredBySnapshotTask(s.dataset.name, snapshotTasks)) {
        unprotectedShared.add(s.dataset.name);
      }
    }

    final guestOkShares = <String>[
      for (final share in snap.allSmbShares)
        if (share.enabled && share.guestOk) '${share.name} (${share.path})',
    ];

    return (
      poolSummaries: poolSummaries,
      highUsagePools: highUsagePools,
      ioErrorPools: ioErrorPools,
      hotDisks: hotDisks,
      spaceSummaries: spaceSummaries,
      unprotectedShared: unprotectedShared,
      guestOkShares: guestOkShares,
      encryptedCount: encryptedCount,
      hasStripe: hasStripe,
    );
  }

  ({
    Map<String, String> userSummaries,
    Map<String, String> taskSummaries,
    Map<String, String> appSummaries,
    Map<String, String> serviceSummaries,
    Map<String, String> vmSummaries,
    List<String> crashedApps,
    List<String> latestTagApps,
    List<String> errorVmNames,
    List<String> failedReplications,
    List<String> failedCloudSyncs,
  }) _collectWorkloadsAudit(
    DashboardSnapshot snap,
    List<SnapshotTaskDto> snapshotTasks,
    List<ServiceStatusDto> services,
  ) {
    final userSummaries = <String, String>{
      for (final u in snap.localUsers)
        if (!u.builtin)
          u.username: '${u.fullName} • smb:${u.smb} • admin:${u.isAdmin}',
    };
    final taskSummaries = <String, String>{
      for (final t in snapshotTasks)
        '${t.dataset}#${t.id}':
            'keep ${t.lifetimeValue} ${t.lifetimeUnit} • rec:${t.recursive} • enabled:${t.enabled}',
    };

    final appSummaries = <String, String>{};
    final crashedApps = <String>[];
    final latestTagApps = <String>[];
    for (final a in snap.installedApps) {
      final portsStr = a.usedPorts.isEmpty ? 'host/none' : a.usedPorts.join(',');
      final imgStr = a.containerImages.isEmpty
          ? ''
          : ' • imgs:${a.containerImages.take(3).join(',')}';
      appSummaries[a.name] =
          '${a.state} • ${a.customApp ? 'custom' : 'catalog'} • ports:$portsStr$imgStr';
      if (a.state.toUpperCase() == 'CRASHED') crashedApps.add(a.name);
      final usesLatest = a.containerImages.any((img) {
        final lower = img.toLowerCase().trim();
        return lower.endsWith(':latest') ||
            (!lower.contains(':') && lower.isNotEmpty);
      });
      if (usesLatest) latestTagApps.add(a.name);
    }

    final serviceSummaries = <String, String>{
      for (final svc in services)
        if (const {'cifs', 'ssh', 'nfs', 'smartd', 'ups'}.contains(svc.service))
          svc.service: '${svc.state} • autostart:${svc.enabled}',
    };
    final vmSummaries = <String, String>{};
    final errorVmNames = <String>[];
    for (final vm in snap.vms) {
      vmSummaries[vm.name] =
          '${vm.status} • ${vm.vcpus} vCPU • ${vm.memoryMiB} MiB • autostart:${vm.autostart}';
      if (vm.hasError) errorVmNames.add(vm.name);
    }

    return (
      userSummaries: userSummaries,
      taskSummaries: taskSummaries,
      appSummaries: appSummaries,
      serviceSummaries: serviceSummaries,
      vmSummaries: vmSummaries,
      crashedApps: crashedApps,
      latestTagApps: latestTagApps,
      errorVmNames: errorVmNames,
      failedReplications: snap.replications
          .where((r) => r.enabled && r.hasError)
          .map((r) => r.name)
          .toList(growable: false),
      failedCloudSyncs: snap.cloudSyncs
          .where((c) => c.enabled && c.hasError)
          .map((c) => c.description)
          .toList(growable: false),
    );
  }

  ({
    Map<String, String> interfaceSummaries,
    List<String> downgradedIfaces,
    Map<String, String> cronJobSummaries,
    Map<String, String> initScriptSummaries,
    Map<String, String> nfsShareSummaries,
    List<String> unrestrictedNfs,
  }) _collectDeepAudit(DeepAuditContextDto? deepAudit) {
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
        final key = s.comment.isNotEmpty ? s.comment : '${s.when}#${s.id}';
        initScriptSummaries[key] =
            '${s.when} • ${s.type} • enabled:${s.enabled} • ${s.target}';
      }
      for (final n in deepAudit.nfsShares) {
        nfsShareSummaries[n.path] =
            'enabled:${n.enabled} • nets:${n.networks.isEmpty ? 'ANY' : n.networks.join(',')} • hosts:${n.hosts.isEmpty ? 'ANY' : n.hosts.join(',')}';
        if (n.isUnrestricted) unrestrictedNfs.add(n.path);
      }
    }

    return (
      interfaceSummaries: interfaceSummaries,
      downgradedIfaces: downgradedIfaces,
      cronJobSummaries: cronJobSummaries,
      initScriptSummaries: initScriptSummaries,
      nfsShareSummaries: nfsShareSummaries,
      unrestrictedNfs: unrestrictedNfs,
    );
  }

  /// Computes a section-by-section timeline diff between [previous] and [current],
  /// including custom VMs, network interfaces, cron jobs, init/shutdown scripts,
  /// NFS exports, and custom Docker Compose images/ports.
  List<ConfigDiffItem> diffSnapshots({
    required ConfigAuditSnapshot previous,
    required ConfigAuditSnapshot current,
  }) {
    final diffs = <ConfigDiffItem>[];
    _diffScalarGlobals(diffs: diffs, previous: previous, current: current);

    final sections = [
      ('pools', 'storage', 'pool:', previous.poolSummaries, current.poolSummaries, '/storage'),
      ('spaces', 'protection', 'space:', previous.spaceSummaries, current.spaceSummaries, '/spaces'),
      ('users', 'security', 'user:', previous.userSummaries, current.userSummaries, '/spaces'),
      ('snapshots', 'protection', 'snap:', previous.snapshotTaskSummaries, current.snapshotTaskSummaries, '/spaces'),
      ('apps', 'runtime', 'app:', previous.appSummaries, current.appSummaries, '/apps'),
      ('vms', 'runtime', 'vm:', previous.vmSummaries, current.vmSummaries, '/apps?tab=vms'),
      ('network', 'runtime', 'iface:', previous.interfaceSummaries, current.interfaceSummaries, '/system?tab=network'),
      ('cron', 'runtime', 'cron:', previous.cronJobSummaries, current.cronJobSummaries, '/system?tab=automation'),
      ('scripts', 'runtime', 'init:', previous.initScriptSummaries, current.initScriptSummaries, '/system?tab=automation'),
      ('nfs', 'security', 'nfs:', previous.nfsShareSummaries, current.nfsShareSummaries, '/spaces?tab=nfs'),
      ('services', 'runtime', 'service:', previous.serviceSummaries, current.serviceSummaries, '/system?tab=services'),
    ];
    for (final (section, domain, prefix, prev, curr, route) in sections) {
      _diffMap(
        diffs: diffs,
        section: section,
        domain: domain,
        keyPrefix: prefix,
        prev: prev,
        curr: curr,
        route: route,
      );
    }
    return diffs;
  }

  void _diffScalarGlobals({
    required List<ConfigDiffItem> diffs,
    required ConfigAuditSnapshot previous,
    required ConfigAuditSnapshot current,
  }) {
    if (previous.truenasVersion != current.truenasVersion) {
      diffs.add(
        ConfigDiffItem(
          section: 'system',
          domain: 'security',
          targetKey: 'system:version',
          title: 'TrueNAS OS Version',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckTruenasOsVersion),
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
          title: 'Docker Apps Pool',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckDockerAppsPool),
          changeType: ConfigDiffType.changed,
          summaryValue: current.dockerPool ?? 'Unconfigured',
          summaryMessage: current.dockerPool != null
              ? LocalizedMessage.literal(current.dockerPool!)
              : const LocalizedMessage(ConfigAuditL10nKey.auditCheckUnconfigured),
          beforeValue: previous.dockerPool ?? 'Unconfigured',
          beforeMessage: previous.dockerPool != null
              ? LocalizedMessage.literal(previous.dockerPool!)
              : const LocalizedMessage(ConfigAuditL10nKey.auditCheckUnconfigured),
          afterValue: current.dockerPool ?? 'Unconfigured',
          afterMessage: current.dockerPool != null
              ? LocalizedMessage.literal(current.dockerPool!)
              : const LocalizedMessage(ConfigAuditL10nKey.auditCheckUnconfigured),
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
          title: 'Encrypted Remote Endpoint',
          titleMessage: const LocalizedMessage(ConfigAuditL10nKey.auditCheckEncryptedRemoteEndpoint),
          changeType: ConfigDiffType.changed,
          summaryValue: current.remoteHost ?? 'Cleared',
          summaryMessage: current.remoteHost != null
              ? LocalizedMessage.literal(current.remoteHost!)
              : const LocalizedMessage(ConfigAuditL10nKey.auditCheckCleared),
          beforeValue: previous.remoteHost ?? 'None',
          beforeMessage: previous.remoteHost != null
              ? LocalizedMessage.literal(previous.remoteHost!)
              : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNone),
          afterValue: current.remoteHost ?? 'None',
          afterMessage: current.remoteHost != null
              ? LocalizedMessage.literal(current.remoteHost!)
              : const LocalizedMessage(ConfigAuditL10nKey.auditCheckNone),
          recommendedRoute: '/apps',
        ),
      );
    }
  }

  /// Evaluates [current] across 4 professional NAS domains (18 deep checks)
  /// with concise single-line summaries and concrete affected-target lists.
  List<ConfigDiffItem> evaluateBaselineChecklist(
    ConfigAuditSnapshot current, {
    bool updateCheckPending = false,
  }) {
    return _evaluateBaselineChecklistImpl(
      current,
      updateCheckPending: updateCheckPending,
    );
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
