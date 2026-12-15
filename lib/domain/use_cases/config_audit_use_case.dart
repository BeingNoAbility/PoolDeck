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
    return _evaluateBaselineChecklistImpl(
      current,
      isChinese: isChinese,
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
