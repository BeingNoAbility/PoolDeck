import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';

/// Produces declarative JSON configuration audit snapshots from read-only
/// TrueNAS RPC state, computes timeline diffs, and evaluates home-NAS safety
/// baseline checks (strictly without modifying TrueNAS SQLite internals).
class ConfigAuditUseCase {
  const ConfigAuditUseCase({
    this.appFingerprintDetector = const AppFingerprintDetector(),
  });

  final AppFingerprintDetector appFingerprintDetector;

  ConfigAuditSnapshot captureSnapshot(
    DashboardSnapshot snap, {
    List<SnapshotTaskDto>? snapshotTasks,
    List<ServiceStatusDto>? services,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final effectiveSnapshotTasks = snapshotTasks ?? snap.snapshotTasks;
    final effectiveServices = services ?? snap.services;

    final poolSummaries = <String, String>{};
    var hasStripe = false;
    for (final p in snap.pools) {
      if (p.dto.dataVdevs.any((v) => v.type == 'STRIPE')) {
        hasStripe = true;
      }
      poolSummaries[p.dto.name] =
          '${p.topologyPlainLabel} • ${p.dto.status} • ${p.guardrail.status.name}';
    }

    final spaceSummaries = <String, String>{};
    for (final s in snap.datasets) {
      final shares = s.effectiveSmbShares;
      final shareLabel = shares.isEmpty
          ? 'No SMB'
          : shares.length == 1
              ? 'SMB:${shares.first.name} (${shares.first.enabled ? 'on' : 'off'})'
              : 'SMB:${shares.map((sh) => sh.name).join(',')}';
      spaceSummaries[s.dataset.name] =
          '$shareLabel • ${s.guardrail.status.name} • ${s.familyAccess.length} family ACLs';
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
          'keep ${t.lifetimeValue} ${t.lifetimeUnit} • enabled:${t.enabled}';
    }

    final appSummaries = <String, String>{};
    for (final a in snap.installedApps) {
      final portsStr =
          a.usedPorts.isEmpty ? 'host/none' : a.usedPorts.join(',');
      appSummaries[a.name] =
          '${a.state} • ${a.customApp ? 'custom' : 'catalog'} • ports:$portsStr';
    }

    final serviceSummaries = <String, String>{};
    for (final svc in effectiveServices) {
      if (const {'cifs', 'ssh', 'nfs', 'smartd', 'ups'}.contains(svc.service)) {
        serviceSummaries[svc.service] =
            '${svc.state} • autostart:${svc.enabled}';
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
      upsConfigured: snap.upsStatus?.configured ?? false,
    );
  }

  /// Computes a section-by-section timeline diff between [previous] and [current].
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
          targetKey: 'system:version',
          title: isChinese ? 'TrueNAS 系统版本' : 'TrueNAS OS Version',
          changeType: ConfigDiffType.changed,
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
          targetKey: 'docker:pool',
          title: isChinese ? 'Docker 应用存储池' : 'Docker Apps Pool',
          changeType: ConfigDiffType.changed,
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
          targetKey: 'system:remote',
          title: isChinese ? '加密远程访问地址' : 'Encrypted Remote Endpoint',
          changeType: ConfigDiffType.changed,
          beforeValue: previous.remoteHost ?? (isChinese ? '无' : 'None'),
          afterValue: current.remoteHost ?? (isChinese ? '无' : 'None'),
          recommendedRoute: '/apps',
        ),
      );
    }

    _diffMap(
      diffs: diffs,
      section: 'pools',
      keyPrefix: 'pool:',
      prev: previous.poolSummaries,
      curr: current.poolSummaries,
      route: '/storage',
    );
    _diffMap(
      diffs: diffs,
      section: 'spaces',
      keyPrefix: 'space:',
      prev: previous.spaceSummaries,
      curr: current.spaceSummaries,
      route: '/spaces',
    );
    _diffMap(
      diffs: diffs,
      section: 'users',
      keyPrefix: 'user:',
      prev: previous.userSummaries,
      curr: current.userSummaries,
      route: '/spaces',
    );
    _diffMap(
      diffs: diffs,
      section: 'snapshots',
      keyPrefix: 'snapshot:',
      prev: previous.snapshotTaskSummaries,
      curr: current.snapshotTaskSummaries,
      route: '/spaces',
    );
    _diffMap(
      diffs: diffs,
      section: 'apps',
      keyPrefix: 'app:',
      prev: previous.appSummaries,
      curr: current.appSummaries,
      route: '/apps',
    );
    _diffMap(
      diffs: diffs,
      section: 'services',
      keyPrefix: 'service:',
      prev: previous.serviceSummaries,
      curr: current.serviceSummaries,
      route: '/overview',
    );

    return diffs;
  }

  /// Evaluates [current] against PoolDeck's lightweight clean-install & home
  /// NAS safety baseline (no version-specific SQLite reference DBs needed!).
  List<ConfigDiffItem> evaluateBaselineChecklist(
    ConfigAuditSnapshot current, {
    bool isChinese = false,
    bool updateCheckPending = false,
  }) {
    final checks = <ConfigDiffItem>[];
    final hasNoPools = current.poolSummaries.isEmpty;

    checks.add(
      ConfigDiffItem(
        section: 'pools',
        targetKey: 'baseline:redundancy',
        title: isChinese ? '存储池数据冗余保护' : 'Storage Pool Redundancy Protection',
        changeType: (hasNoPools || current.hasStripePool)
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        beforeValue: isChinese
            ? '建议：使用双盘互备 / 单盘容错 / 双保险防护阵列'
            : 'Recommended: Mirror / RAIDZ1 / RAIDZ2',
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

    final hasAutoSnapshots = current.snapshotTaskSummaries.isNotEmpty;
    checks.add(
      ConfigDiffItem(
        section: 'snapshots',
        targetKey: 'baseline:timemachine',
        title: isChinese ? '时光机自动快照保护' : 'Automatic Time Machine Snapshots',
        changeType: (current.spaceSummaries.isNotEmpty && !hasAutoSnapshots)
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        beforeValue: isChinese
            ? '建议：至少为重要共享空间开启 1 个定时快照任务'
            : 'Recommended: >= 1 periodic snapshot schedule',
        afterValue: hasAutoSnapshots
            ? (isChinese
                ? '已启用 ${current.snapshotTaskSummaries.length} 个自动快照计划'
                : '${current.snapshotTaskSummaries.length} active schedule(s)')
            : (isChinese
                ? '尚未配置自动定时快照'
                : 'No automatic snapshot schedules configured'),
        recommendedRoute: '/spaces',
      ),
    );

    final hasRemote =
        current.remoteHost != null && current.remoteHost!.trim().isNotEmpty;
    final hasDetectedRemoteApp = current.detectedRemoteApps.isNotEmpty;
    checks.add(
      ConfigDiffItem(
        section: 'system',
        targetKey: 'baseline:remote',
        title: isChinese
            ? '零中转加密远程访问 (Tailscale / ZeroTier / WireGuard)'
            : 'Encrypted Remote Access (Tailscale / ZeroTier / WireGuard)',
        changeType: (hasRemote || hasDetectedRemoteApp)
            ? ConfigDiffType.baselineOk
            : ConfigDiffType.baselineWarning,
        beforeValue: isChinese
            ? '建议：配置直连加密远程地址，外出也能无缝访问'
            : 'Recommended: Zero-relay encrypted remote endpoint',
        afterValue: hasRemote
            ? current.remoteHost
            : hasDetectedRemoteApp
                ? (isChinese
                    ? '已在 NAS 检测到 ${current.detectedRemoteApps.join('、')} — 建议在 PoolDeck 绑定远程地址以开启内外网自动切换'
                    : 'Detected on NAS (${current.detectedRemoteApps.join(', ')}) — bind remote URL in PoolDeck for auto-failover')
                : (isChinese ? '尚未配置' : 'Not configured yet'),
        recommendedRoute: '/apps',
      ),
    );

    if (current.poolSummaries.isNotEmpty &&
        current.scrubEnabledPoolCount != null) {
      checks.add(
        ConfigDiffItem(
          section: 'pools',
          targetKey: 'baseline:scrub',
          title: isChinese ? '存储池定期体检 (ZFS Scrub)' : 'Scheduled ZFS Pool Scrub Verification',
          changeType: current.scrubEnabledPoolCount! > 0
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          beforeValue: isChinese
              ? '建议：为存储池开启定期 Scrub 数据校验，防静默位翻转'
              : 'Recommended: Periodic scrub enabled on storage pools',
          afterValue: current.scrubEnabledPoolCount! > 0
              ? (isChinese
                  ? '已在 ${current.scrubEnabledPoolCount} 个存储池启用'
                  : 'Enabled on ${current.scrubEnabledPoolCount} pool(s)')
              : (isChinese ? '未检测到定期体检任务' : 'No scheduled scrub task detected'),
          recommendedRoute: '/storage',
        ),
      );
    }

    if (current.twoFactorEnabled != null) {
      checks.add(
        ConfigDiffItem(
          section: 'security',
          targetKey: 'baseline:2fa',
          title: isChinese ? '管理员双因素验证 (2FA)' : 'Administrator Two-Factor Authentication (2FA)',
          changeType: current.twoFactorEnabled!
              ? ConfigDiffType.baselineOk
              : ConfigDiffType.baselineWarning,
          beforeValue: isChinese
              ? '建议：为管理员开启全局 2FA 动态口令保护'
              : 'Recommended: Global 2FA (TOTP) enabled for admins',
          afterValue: current.twoFactorEnabled!
              ? (isChinese ? '已在 TrueNAS 全局开启' : 'Enabled globally on TrueNAS')
              : (isChinese
                  ? '尚未开启（可在 TrueNAS 原生界面 > Credentials > 2FA 开启）'
                  : 'Disabled (enable in TrueNAS WebUI > Credentials > 2FA)'),
          recommendedRoute: '/overview',
        ),
      );
    }

    final sshStatus = current.serviceSummaries['ssh'] ?? '';
    final sshRunning = sshStatus.startsWith('RUNNING');
    if (sshRunning && current.sshPasswordAuthEnabled != null) {
      checks.add(
        ConfigDiffItem(
          section: 'security',
          targetKey: 'baseline:ssh',
          title: isChinese ? 'SSH 仅密钥安全加固' : 'SSH Key-Only Hardening',
          changeType: current.sshPasswordAuthEnabled!
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          beforeValue: isChinese
              ? '建议：关闭 SSH 密码登录，仅允许 SSH 公钥'
              : 'Recommended: Disable SSH password auth (keys only)',
          afterValue: current.sshPasswordAuthEnabled!
              ? (isChinese ? '当前允许 SSH 密码登录' : 'SSH password login enabled')
              : (isChinese ? '已禁用密码登录（仅限 SSH 密钥）' : 'Password login disabled (SSH keys only)'),
          recommendedRoute: '/overview',
        ),
      );
    }

    if (current.upsConfigured) {
      checks.add(
        ConfigDiffItem(
          section: 'system',
          targetKey: 'baseline:ups',
          title: isChinese ? 'UPS 不间断电源断电保护' : 'UPS Battery Power Protection',
          changeType: ConfigDiffType.baselineOk,
          beforeValue: isChinese
              ? '建议：配置 UPS 防意外断电损毁阵列'
              : 'Recommended: UPS configured for clean power-loss shutdown',
          afterValue: isChinese ? 'UPS 已配置并启用' : 'UPS configured & active',
          recommendedRoute: '/overview',
        ),
      );
    }

    checks.add(
      ConfigDiffItem(
        section: 'system',
        targetKey: 'baseline:updates',
        title: isChinese ? 'TrueNAS 官方安全更新' : 'Official TrueNAS Security Updates',
        changeType: current.updateAvailableVersion != null
            ? ConfigDiffType.baselineWarning
            : ConfigDiffType.baselineOk,
        beforeValue: isChinese
            ? '建议：保持 TrueNAS 为官方最新稳定版本'
            : 'Recommended: Latest official TrueNAS release',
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

    final cifsStatus = current.serviceSummaries['cifs'] ?? '';
    final smbStoppedWhileUsed =
        current.hasSmbShares && cifsStatus.startsWith('STOPPED');
    if (current.hasSmbShares) {
      checks.add(
        ConfigDiffItem(
          section: 'services',
          targetKey: 'baseline:smb',
          title: isChinese ? 'Windows / Mac 文件共享服务 (SMB)' : 'Windows / Mac File Sharing (SMB) Service',
          changeType: smbStoppedWhileUsed
              ? ConfigDiffType.baselineWarning
              : ConfigDiffType.baselineOk,
          beforeValue: isChinese
              ? '建议：存在共享空间时保持 SMB 服务正常运行'
              : 'Recommended: RUNNING when SMB shares exist',
          afterValue: cifsStatus.isEmpty
              ? (isChinese ? '未知' : 'Unknown')
              : cifsStatus,
          recommendedRoute: '/spaces',
        ),
      );
    }

    return checks;
  }

  void _diffMap({
    required List<ConfigDiffItem> diffs,
    required String section,
    required String keyPrefix,
    required Map<String, String> prev,
    required Map<String, String> curr,
    required String route,
  }) {
    final allKeys = <String>{...prev.keys, ...curr.keys}.toList()..sort();
    for (final k in allKeys) {
      final before = prev[k];
      final after = curr[k];
      if (before == null && after != null) {
        diffs.add(
          ConfigDiffItem(
            section: section,
            targetKey: '$keyPrefix$k',
            title: k,
            changeType: ConfigDiffType.added,
            afterValue: after,
            recommendedRoute: route,
          ),
        );
      } else if (before != null && after == null) {
        diffs.add(
          ConfigDiffItem(
            section: section,
            targetKey: '$keyPrefix$k',
            title: k,
            changeType: ConfigDiffType.removed,
            beforeValue: before,
            recommendedRoute: route,
          ),
        );
      } else if (before != after) {
        diffs.add(
          ConfigDiffItem(
            section: section,
            targetKey: '$keyPrefix$k',
            title: k,
            changeType: ConfigDiffType.changed,
            beforeValue: before,
            afterValue: after,
            recommendedRoute: route,
          ),
        );
      }
    }
  }
}
