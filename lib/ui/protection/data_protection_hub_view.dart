import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/protection/protection_task_editors.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:provider/provider.dart';

/// Unified 3-2-1 Data Protection Hub shared across Desktop (`/storage?tab=protection`)
/// and Mobile (`/device/protection`).
class DataProtectionHubView extends StatefulWidget {
  const DataProtectionHubView({super.key});

  @override
  State<DataProtectionHubView> createState() => _DataProtectionHubViewState();
}

class _DataProtectionHubViewState extends State<DataProtectionHubView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DataProtectionViewModel>().loadAll();
    });
  }

  Future<void> _openWizard(BuildContext context) async {
    final result = await showPoolDeckActionSheet<({String kind, String dataset, String path})>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const ThreeTwoOneBackupWizardSheet(),
    );
    if (result == null || !context.mounted) return;
    switch (result.kind) {
      case 'snapshot':
        await showPoolDeckActionSheet<bool>(
          context: context,
          desktopWidth: 520,
          builder: (_) => SnapshotTaskEditorSheet(initialDataset: result.dataset),
        );
      case 'cloudsync':
        await showPoolDeckActionSheet<bool>(
          context: context,
          desktopWidth: 540,
          builder: (_) => CloudSyncTaskEditorSheet(initialPath: result.path),
        );
      case 'cloudbackup':
        await showPoolDeckActionSheet<bool>(
          context: context,
          desktopWidth: 540,
          builder: (_) => CloudBackupTaskEditorSheet(initialPath: result.path),
        );
      case 'replication':
        await showPoolDeckActionSheet<bool>(
          context: context,
          desktopWidth: 540,
          builder: (_) =>
              ReplicationTaskEditorSheet(initialSourceDataset: result.dataset),
        );
    }
  }

  Color _stateColor(BuildContext context, String state, bool enabled) {
    final colors = context.semanticColors;
    if (!enabled) return Theme.of(context).colorScheme.outline;
    switch (state.toUpperCase()) {
      case 'SUCCESS':
      case 'FINISHED':
        return colors.healthy;
      case 'RUNNING':
        return Theme.of(context).colorScheme.primary;
      case 'ERROR':
      case 'FAILED':
        return colors.critical;
      default:
        return colors.attention;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DataProtectionViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;
    // Smart Presence Auto-Reveal: even in Simple Mode, never hide existing
    // Restic / ZFS Replication / Rsync tasks already configured on the server.
    final showRestic = isPro || vm.cloudBackupTasks.isNotEmpty;
    final showReplication = isPro || vm.replicationTasks.isNotEmpty;
    final showRsync = isPro || vm.rsyncTasks.isNotEmpty;

    if (!vm.loaded && vm.loadError == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      key: const Key('data_protection_hub_list'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 80),
      children: [
        if (ro) const OpsReadOnlyNoticeBanner(),
        if (vm.loadError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.critical.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.critical.withValues(alpha: 0.35)),
            ),
            child: Text(
              vm.loadError!,
              style: TextStyle(color: colors.critical, fontSize: 12),
            ),
          ),

        // ── Top 3-2-1 Posture Strip + One-Click Backup Wizard ──
        Container(
          key: const Key('protection_321_posture_strip'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_user_rounded,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            isPro
                                ? (isZh
                                    ? '3-2-1 数据保护态势'
                                    : '3-2-1 Data Protection Posture')
                                : (isZh ? '数据备份与同步' : 'Backup & Cloud Sync'),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        IconButton(
                          tooltip: isZh ? '刷新数据保护状态' : 'Refresh',
                          onPressed: vm.loading
                              ? null
                              : () => vm.loadAll(force: true),
                          icon: const Icon(Icons.refresh_rounded, size: 20),
                        ),
                        FilledButton.icon(
                          key: const Key('protection_321_wizard_btn'),
                          onPressed: ro ? null : () => _openWizard(context),
                          icon:
                              const Icon(Icons.auto_fix_high_rounded, size: 18),
                          label: Text(
                            isPro
                                ? (isZh
                                    ? '3-2-1 一键备份向导'
                                    : '3-2-1 Backup Wizard')
                                : (isZh ? '一键备份向导' : 'Backup Wizard'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _PosturePill(
                    icon: Icons.history_rounded,
                    label: isZh
                        ? '本地防误删快照 (${vm.activeLocalSnapshotCount})'
                        : 'Local Snapshots (${vm.activeLocalSnapshotCount})',
                    healthy: vm.activeLocalSnapshotCount > 0,
                  ),
                  _PosturePill(
                    icon: Icons.cloud_upload_rounded,
                    label: isPro
                        ? (isZh
                            ? '云同步 / Restic (${vm.activeOffsiteCloudCount})'
                            : 'Cloud Sync & Restic (${vm.activeOffsiteCloudCount})')
                        : (isZh
                            ? '云端加密备份 (${vm.activeOffsiteCloudCount})'
                            : 'Cloud Backup (${vm.activeOffsiteCloudCount})'),
                    healthy: vm.activeOffsiteCloudCount > 0,
                  ),
                  if (showReplication || showRsync)
                    _PosturePill(
                      icon: Icons.sync_alt_rounded,
                      label: isZh
                          ? 'ZFS 复制 / Rsync (${vm.activeReplicationAndRsyncCount})'
                          : 'Replication & Rsync (${vm.activeReplicationAndRsyncCount})',
                      healthy: vm.activeReplicationAndRsyncCount > 0,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── 1. Periodic Snapshots (`pool.snapshottask.*`) ──
        PoolDeckCollapsibleCard(
          key: const Key('protection_card_snapshots'),
          title: isPro
              ? (isZh ? '定期快照计划 (Snapshots)' : 'Periodic Snapshot Tasks')
              : (isZh ? '本地防误删快照' : 'Local Undo Snapshots'),
          summaryText: isZh
              ? '共 ${vm.snapshotTasks.length} 条任务，已启用 ${vm.activeLocalSnapshotCount} 条'
              : '${_taskCountEn(vm.snapshotTasks.length)} (${vm.activeLocalSnapshotCount} enabled)',
          leadingIcon: Icons.history_toggle_off_rounded,
          accentColor: vm.activeLocalSnapshotCount > 0
              ? colors.healthy
              : colors.attention,
          trailingBadge: SoftBadgePill(
            label: '${vm.snapshotTasks.length}',
            color: vm.activeLocalSnapshotCount > 0
                ? colors.healthy
                : colors.attention,
          ),
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (vm.snapshotTasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh
                        ? '尚未配置自动快照。建议至少为家庭照片/重要数据开启每日快照。'
                        : 'No periodic snapshot tasks yet. Add daily snapshots for critical datasets.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              for (final task in vm.snapshotTasks) ...[
                _buildSnapshotRow(context, vm, task, isZh, ro, isPro),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              OutlinedButton.icon(
                key: const Key('protection_add_snapshot_btn'),
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 520,
                          builder: (_) => const SnapshotTaskEditorSheet(),
                        ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(isZh ? '新建定期快照' : 'Add Snapshot Task'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 2. Cloud Sync (`cloudsync.*`) ──
        PoolDeckCollapsibleCard(
          key: const Key('protection_card_cloudsync'),
          title: isPro
              ? (isZh ? '云同步任务 (Cloud Sync)' : 'Cloud Sync Tasks')
              : (isZh ? '云端加密备份' : 'Encrypted Cloud Backup'),
          summaryText: isZh
              ? 'S3 / 阿里云 OSS / B2 / WebDAV • 共 ${vm.cloudSyncTasks.length} 条'
              : 'S3 / B2 / WebDAV / SFTP • ${_taskCountEn(vm.cloudSyncTasks.length)}',
          leadingIcon: Icons.cloud_sync_rounded,
          accentColor: theme.colorScheme.primary,
          trailingBadge: SoftBadgePill(
            label: '${vm.cloudSyncTasks.length}',
            color: vm.cloudSyncTasks.isNotEmpty
                ? colors.healthy
                : theme.colorScheme.outline,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (vm.cloudSyncTasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh
                        ? '暂无云同步任务。可一键将本地目录定时同步到 S3 / 阿里云 OSS / Backblaze B2 / WebDAV。'
                        : 'No Cloud Sync tasks configured yet.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              for (final task in vm.cloudSyncTasks) ...[
                _buildCloudSyncRow(context, vm, task, isZh, ro, isPro),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              OutlinedButton.icon(
                key: const Key('protection_add_cloudsync_btn'),
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => const CloudSyncTaskEditorSheet(),
                        ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(isZh ? '新建云同步任务' : 'Add Cloud Sync Task'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 3. Encrypted Cloud Backup / Restic (`cloud_backup.*`) ──
        if (showRestic) ...[
        PoolDeckCollapsibleCard(
          key: const Key('protection_card_cloudbackup'),
          title: isZh ? '加密云备份 (Restic)' : 'Encrypted Cloud Backup (Restic)',
          summaryText: isZh
              ? '去重端到端加密云端多版本仓库 • 共 ${vm.cloudBackupTasks.length} 条'
              : 'Deduplicated encrypted backups • ${_taskCountEn(vm.cloudBackupTasks.length)}',
          leadingIcon: Icons.enhanced_encryption_rounded,
          accentColor: colors.healthy,
          trailingBadge: SoftBadgePill(
            label: '${vm.cloudBackupTasks.length}',
            color: vm.cloudBackupTasks.isNotEmpty
                ? colors.healthy
                : theme.colorScheme.outline,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (vm.cloudBackupTasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh ? '暂无加密云备份任务。' : 'No encrypted cloud backup tasks yet.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              for (final task in vm.cloudBackupTasks) ...[
                _buildCloudBackupRow(context, vm, task, isZh, ro),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              OutlinedButton.icon(
                key: const Key('protection_add_cloudbackup_btn'),
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => const CloudBackupTaskEditorSheet(),
                        ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(isZh ? '新建加密云备份' : 'Add Encrypted Backup'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ],

        // ── 4. ZFS Replication (`replication.*`) ──
        if (showReplication) ...[
        PoolDeckCollapsibleCard(
          key: const Key('protection_card_replication'),
          title: isZh ? 'ZFS 跨池/异地复制 (Replication)' : 'ZFS Replication Tasks',
          summaryText: isZh
              ? '本机跨池或 SSH 异地增量快照复制 • 共 ${vm.replicationTasks.length} 条'
              : 'Local or SSH ZFS replication • ${_taskCountEn(vm.replicationTasks.length)}',
          leadingIcon: Icons.compare_arrows_rounded,
          accentColor: theme.colorScheme.tertiary,
          trailingBadge: SoftBadgePill(
            label: '${vm.replicationTasks.length}',
            color: vm.replicationTasks.isNotEmpty
                ? colors.healthy
                : theme.colorScheme.outline,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (vm.replicationTasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh ? '暂无 ZFS 复制任务。' : 'No ZFS replication tasks configured.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              for (final task in vm.replicationTasks) ...[
                _buildReplicationRow(context, vm, task, isZh, ro),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              OutlinedButton.icon(
                key: const Key('protection_add_replication_btn'),
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => const ReplicationTaskEditorSheet(),
                        ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(isZh ? '新建 ZFS 复制' : 'Add Replication Task'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ],

        // ── 5. Rsync Tasks (`rsynctask.*`) ──
        if (showRsync) ...[
        PoolDeckCollapsibleCard(
          key: const Key('protection_card_rsync'),
          title: isZh ? 'Rsync 文件同步' : 'Rsync Synchronization Tasks',
          summaryText: isZh
              ? '跨品牌 NAS / Linux 服务器文件级同步 • 共 ${vm.rsyncTasks.length} 条'
              : 'Cross-NAS file synchronization • ${_taskCountEn(vm.rsyncTasks.length)}',
          leadingIcon: Icons.sync_rounded,
          accentColor: theme.colorScheme.secondary,
          trailingBadge: SoftBadgePill(
            label: '${vm.rsyncTasks.length}',
            color: theme.colorScheme.secondary,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (vm.rsyncTasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh ? '暂无 Rsync 任务。' : 'No Rsync tasks configured.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              for (final task in vm.rsyncTasks) ...[
                _buildRsyncRow(context, vm, task, isZh, ro),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              OutlinedButton.icon(
                key: const Key('protection_add_rsync_btn'),
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => const RsyncTaskEditorSheet(),
                        ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(isZh ? '新建 Rsync 任务' : 'Add Rsync Task'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ],

        // ── 6. Saved Cloud Credentials (Simple + Pro) & SSH Keychain (Pro) ──
        PoolDeckCollapsibleCard(
          key: const Key('protection_card_credentials'),
          title: isPro
              ? (isZh ? '云存储凭证与 SSH 密钥库' : 'Cloud Credentials & SSH Keychain')
              : (isZh ? '已保存的云网盘凭证' : 'Saved Cloud Credentials'),
          summaryText: isPro
              ? (isZh
                  ? '云凭证 ${vm.cloudCredentials.length} 个 • SSH 密钥链 ${vm.keychainCredentials.length} 个'
                  : '${vm.cloudCredentials.length} Cloud Credentials • ${vm.keychainCredentials.length} SSH Keychain')
              : (isZh
                  ? '已保存 ${vm.cloudCredentials.length} 个云存储账号（支持随时编辑或删除）'
                  : '${vm.cloudCredentials.length} saved cloud account(s)'),
          leadingIcon: Icons.vpn_key_rounded,
          accentColor: theme.colorScheme.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isZh ? '云存储凭证 (S3 / B2 / WebDAV / SFTP)' : 'Cloud Credentials',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('protection_add_cloud_cred_btn'),
                    onPressed: ro
                        ? null
                        : () => showPoolDeckActionSheet<bool>(
                              context: context,
                              desktopWidth: 520,
                              builder: (_) => const CloudCredentialEditorSheet(),
                            ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(isZh ? '新增云凭证' : 'Add'),
                  ),
                ],
              ),
              for (final cred in vm.cloudCredentials)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cloud_done_outlined, size: 18),
                  title: Text(cred.name),
                  subtitle: Text(cred.providerType),
                  trailing: ro
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: isZh ? '编辑' : 'Edit',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => showPoolDeckActionSheet<bool>(
                                context: context,
                                desktopWidth: 520,
                                builder: (_) =>
                                    CloudCredentialEditorSheet(existing: cred),
                              ),
                            ),
                            IconButton(
                              tooltip: isZh ? '删除' : 'Delete',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: colors.critical,
                              ),
                              onPressed: () => confirmAndRunOpsAction(
                                context,
                                plan: vm.planDeleteCloudCredential(
                                  credential: cred,
                                  isZh: isZh,
                                ),
                                action: () async {
                                  final ok = await vm.deleteCloudCredential(cred.id);
                                  if (!ok) {
                                    throw Exception(vm.lastActionError ?? 'Delete failed');
                                  }
                                },
                                successMessage: isZh ? '云凭证已删除' : 'Credential deleted',
                              ),
                            ),
                          ],
                        ),
                ),
              if (isPro) ...[
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isZh ? 'SSH 密钥链 (用于异地复制 / Rsync)' : 'SSH Keychain',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('protection_add_ssh_kc_btn'),
                    onPressed: ro
                        ? null
                        : () => showPoolDeckActionSheet<bool>(
                              context: context,
                              desktopWidth: 520,
                              builder: (_) => const SshKeychainEditorSheet(),
                            ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(isZh ? '新增 SSH 凭证' : 'Add'),
                  ),
                ],
              ),
              for (final kc in vm.keychainCredentials)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    kc.isSshConnection ? Icons.link_rounded : Icons.key_rounded,
                    size: 18,
                  ),
                  title: Text(kc.name),
                  subtitle: Text(
                    kc.isSshConnection
                        ? '${kc.username}@${kc.host}:${kc.port}'
                        : 'SSH Key Pair',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (kc.publicKey.isNotEmpty)
                        IconButton(
                          tooltip: isZh ? '复制公钥' : 'Copy Public Key',
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: kc.publicKey));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(isZh ? '公钥已复制' : 'Public key copied'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                        ),
                      if (!ro)
                        IconButton(
                          tooltip: isZh ? '删除' : 'Delete',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: colors.critical,
                          ),
                          onPressed: () => confirmAndRunOpsAction(
                            context,
                            plan: vm.planDeleteKeychainCredential(
                              credential: kc,
                              isZh: isZh,
                            ),
                            action: () async {
                              final ok = await vm.deleteKeychainCredential(kc.id);
                              if (!ok) {
                                throw Exception(vm.lastActionError ?? 'Delete failed');
                              }
                            },
                            successMessage: isZh ? 'SSH 凭证已删除' : 'SSH credential deleted',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const ProModeSignpostBanner(
          signpostId: 'protection_pro',
          messageZh: '需要 Restic 去重加密库、ZFS 跨池/SSH 异地复制、Rsync 或 SSH 密钥链管理？',
          messageEn: 'Need Restic deduplicated vaults, ZFS Replication, Rsync, or SSH Keychain?',
        ),
      ],
    );
  }

  String _taskCountEn(int n) => n == 1 ? '1 task' : '$n tasks';

  String _localizedLifetime(int value, String unit, bool isZh) {
    final u = unit.toUpperCase();
    if (isZh) {
      final zhUnit = switch (u) {
        'HOUR' => '小时',
        'DAY' => '天',
        'WEEK' => '周',
        'MONTH' => '个月',
        'YEAR' => '年',
        _ => unit,
      };
      return '保留 $value $zhUnit';
    }
    final enUnit = switch (u) {
      'HOUR' => value == 1 ? 'hour' : 'hours',
      'DAY' => value == 1 ? 'day' : 'days',
      'WEEK' => value == 1 ? 'week' : 'weeks',
      'MONTH' => value == 1 ? 'month' : 'months',
      'YEAR' => value == 1 ? 'year' : 'years',
      _ => unit.toLowerCase(),
    };
    return 'Keep $value $enUnit';
  }

  Widget _buildSnapshotRow(
    BuildContext context,
    DataProtectionViewModel vm,
    SnapshotTaskDto task,
    bool isZh,
    bool ro,
    bool isPro,
  ) {
    final colors = context.semanticColors;
    final sched = CronScheduleDto(
      minute: task.scheduleMinute,
      hour: task.scheduleHour,
      dom: task.scheduleDom,
      month: task.scheduleMonth,
      dow: task.scheduleDow,
    );
    Future<void> runNow() => confirmAndRunOpsAction(
          context,
          plan: vm.planRunSnapshotTask(task: task, isZh: isZh),
          riskTier: OperationRiskTier.low,
          action: () async {
            final ok = await vm.runSnapshotTask(task.id);
            if (!ok) throw Exception(vm.lastActionError ?? 'Run failed');
          },
          successMessage: isZh ? '已手动触发快照拍摄' : 'Snapshot triggered',
        );

    Future<void> toggleEnabled(bool nextEnabled) => confirmAndRunOpsAction(
          context,
          plan: vm.planSaveSnapshotTask(
            taskId: task.id,
            payload: {'enabled': nextEnabled},
            isZh: isZh,
          ),
          riskTier: OperationRiskTier.low,
          action: () async {
            final ok = await vm.saveSnapshotTask(
              taskId: task.id,
              payload: {'enabled': nextEnabled},
            );
            if (!ok) throw Exception(vm.lastActionError ?? 'Update failed');
          },
          successMessage: isZh
              ? '快照计划「${task.dataset}」已${nextEnabled ? '启用' : '暂停'}'
              : 'Snapshot task "${task.dataset}" ${nextEnabled ? 'enabled' : 'paused'}',
        );

    return PoolDeckCollapsibleRow(
      rowKey: Key('snap_task_row_${task.id}'),
      title: task.dataset,
      icon: Icons.camera_alt_outlined,
      accentColor: task.enabled ? colors.healthy : Theme.of(context).colorScheme.outline,
      statusLabel: task.enabled
          ? (isZh ? '已启用' : 'Enabled')
          : (isZh ? '已暂停' : 'Paused'),
      summaryHint:
          '${sched.summaryLabel(isZh: isZh)} • ${_localizedLifetime(task.lifetimeValue, task.lifetimeUnit, isZh)}',
      inlineTrailingActions: isPro
          ? [
              Tooltip(
                message: task.enabled
                    ? (isZh ? '暂停任务' : 'Pause task')
                    : (isZh ? '启用任务' : 'Enable task'),
                child: SizedBox(
                  height: 26,
                  child: Transform.scale(
                    scale: 0.74,
                    child: Switch(
                      key: Key('snap_inline_toggle_${task.id}'),
                      value: task.enabled,
                      onChanged: ro ? null : toggleEnabled,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: Key('snap_inline_run_${task.id}'),
                tooltip: isZh ? '立即拍摄' : 'Run Now',
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints.tightFor(width: 28, height: 28),
                visualDensity: VisualDensity.compact,
                onPressed: ro ? null : runNow,
                icon: const Icon(Icons.play_arrow_rounded, size: 17),
              ),
            ]
          : const [],
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isZh
                ? '递归包含子数据集：${task.recursive ? "是" : "否"} • 命名模板：${task.namingSchema.isEmpty ? "默认" : task.namingSchema}'
                : 'Recursive: ${task.recursive} • Naming: ${task.namingSchema}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: Key('snap_task_run_btn_${task.id}'),
                onPressed: ro ? null : runNow,
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(isZh ? '立即拍摄' : 'Run Now'),
              ),
              OutlinedButton.icon(
                key: Key('snap_task_edit_btn_${task.id}'),
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 520,
                          builder: (_) => SnapshotTaskEditorSheet(existing: task),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isZh ? '编辑' : 'Edit'),
              ),
              TextButton.icon(
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planDeleteSnapshotTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.deleteSnapshotTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Delete failed');
                          },
                          successMessage: isZh ? '定期快照任务已删除' : 'Snapshot task deleted',
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(
                  isZh ? '删除' : 'Delete',
                  style: TextStyle(color: colors.critical),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCloudSyncRow(
    BuildContext context,
    DataProtectionViewModel vm,
    CloudSyncTaskDto task,
    bool isZh,
    bool ro,
    bool isPro,
  ) {
    final colors = context.semanticColors;
    final stColor = _stateColor(context, task.state, task.enabled);
    Future<void> runNow() => confirmAndRunOpsAction(
          context,
          plan: vm.planRunCloudSyncTask(task: task, isZh: isZh),
          riskTier: OperationRiskTier.low,
          action: () async {
            final ok = await vm.runCloudSyncTask(task.id);
            if (!ok) throw Exception(vm.lastActionError ?? 'Sync failed');
          },
          successMessage: isZh ? '云同步已执行完成' : 'Cloud Sync completed',
        );

    Future<void> toggleEnabled(bool nextEnabled) => confirmAndRunOpsAction(
          context,
          plan: vm.planSaveCloudSyncTask(
            taskId: task.id,
            payload: {'enabled': nextEnabled},
            isZh: isZh,
          ),
          riskTier: OperationRiskTier.low,
          action: () async {
            final ok = await vm.saveCloudSyncTask(
              taskId: task.id,
              payload: {'enabled': nextEnabled},
            );
            if (!ok) throw Exception(vm.lastActionError ?? 'Update failed');
          },
          successMessage: isZh
              ? '云同步「${task.description}」已${nextEnabled ? '启用' : '暂停'}'
              : 'Cloud Sync "${task.description}" ${nextEnabled ? 'enabled' : 'paused'}',
        );

    return PoolDeckCollapsibleRow(
      rowKey: Key('cloudsync_row_${task.id}'),
      title: task.description,
      icon: Icons.cloud_upload_outlined,
      accentColor: stColor,
      statusLabel: task.enabled ? task.state : (isZh ? '已暂停' : 'PAUSED'),
      summaryHint:
          '${task.direction}/${task.transferMode} • ${task.providerType} • ${task.schedule.summaryLabel(isZh: isZh)}',
      inlineTrailingActions: isPro
          ? [
              Tooltip(
                message: task.enabled
                    ? (isZh ? '暂停任务' : 'Pause task')
                    : (isZh ? '启用任务' : 'Enable task'),
                child: SizedBox(
                  height: 26,
                  child: Transform.scale(
                    scale: 0.74,
                    child: Switch(
                      key: Key('cloudsync_inline_toggle_${task.id}'),
                      value: task.enabled,
                      onChanged: ro ? null : toggleEnabled,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: Key('cloudsync_inline_run_${task.id}'),
                tooltip: isZh ? '立即同步' : 'Sync Now',
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints.tightFor(width: 28, height: 28),
                visualDensity: VisualDensity.compact,
                onPressed: ro ? null : runNow,
                icon: const Icon(Icons.play_arrow_rounded, size: 17),
              ),
            ]
          : const [],
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${task.path} → ${task.credentialsName} (${task.bucket.isNotEmpty ? "${task.bucket}/" : ""}${task.folder})${task.encryption ? " • 🔒 Encrypted" : ""}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (task.lastError.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(task.lastError, style: TextStyle(color: colors.critical, fontSize: 12)),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: Key('cloudsync_run_btn_${task.id}'),
                onPressed: ro ? null : runNow,
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(isZh ? '立即同步' : 'Sync Now'),
              ),
              if (task.isRunning)
                OutlinedButton.icon(
                  onPressed: ro
                      ? null
                      : () => confirmAndRunOpsAction(
                            context,
                            plan: vm.planAbortCloudSyncTask(task: task, isZh: isZh),
                            action: () async {
                              final ok = await vm.abortCloudSyncTask(task.id);
                              if (!ok) throw Exception(vm.lastActionError ?? 'Abort failed');
                            },
                            successMessage: isZh ? '已中止云同步' : 'Cloud Sync aborted',
                          ),
                  icon: const Icon(Icons.stop_rounded, size: 16),
                  label: Text(isZh ? '中止' : 'Abort'),
                ),
              OutlinedButton.icon(
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => CloudSyncTaskEditorSheet(existing: task),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isZh ? '编辑' : 'Edit'),
              ),
              TextButton.icon(
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planDeleteCloudSyncTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.deleteCloudSyncTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Delete failed');
                          },
                          successMessage: isZh ? '云同步任务已删除' : 'Cloud Sync deleted',
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(isZh ? '删除' : 'Delete', style: TextStyle(color: colors.critical)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCloudBackupRow(
    BuildContext context,
    DataProtectionViewModel vm,
    CloudBackupTaskDto task,
    bool isZh,
    bool ro,
  ) {
    final colors = context.semanticColors;
    final stColor = _stateColor(context, task.state, task.enabled);
    return PoolDeckCollapsibleRow(
      rowKey: Key('cloudbackup_row_${task.id}'),
      title: task.description,
      icon: Icons.lock_clock_outlined,
      accentColor: stColor,
      statusLabel: task.enabled ? task.state : (isZh ? '已暂停' : 'PAUSED'),
      summaryHint:
          'Restic • ${isZh ? "保留最近" : "Keep"} ${task.keepLast} • ${task.schedule.summaryLabel(isZh: isZh)}',
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${task.path} → ${task.credentialsName} (${task.bucket}/${task.folder})',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: Key('cloudbackup_run_btn_${task.id}'),
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planRunCloudBackupTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.runCloudBackupTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Backup failed');
                          },
                          successMessage: isZh ? '加密云备份已执行完成' : 'Encrypted backup completed',
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(isZh ? '立即备份' : 'Backup Now'),
              ),
              OutlinedButton.icon(
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => CloudBackupTaskEditorSheet(existing: task),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isZh ? '编辑' : 'Edit'),
              ),
              TextButton.icon(
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planDeleteCloudBackupTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.deleteCloudBackupTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Delete failed');
                          },
                          successMessage: isZh ? '加密云备份已删除' : 'Cloud Backup deleted',
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(isZh ? '删除' : 'Delete', style: TextStyle(color: colors.critical)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReplicationRow(
    BuildContext context,
    DataProtectionViewModel vm,
    ReplicationTaskDto task,
    bool isZh,
    bool ro,
  ) {
    final colors = context.semanticColors;
    final stColor = _stateColor(context, task.state, task.enabled);
    return PoolDeckCollapsibleRow(
      rowKey: Key('repl_row_${task.id}'),
      title: task.name,
      icon: Icons.compare_arrows_rounded,
      accentColor: stColor,
      statusLabel: task.enabled ? task.state : (isZh ? '已暂停' : 'PAUSED'),
      summaryHint:
          '${task.transport} • ${task.direction} • ${task.schedule.summaryLabel(isZh: isZh)}',
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${task.sourceDatasets.join(", ")} → ${task.targetDataset}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: Key('repl_run_btn_${task.id}'),
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planRunReplicationTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.runReplicationTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Replication failed');
                          },
                          successMessage: isZh ? 'ZFS 复制已完成' : 'Replication completed',
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(isZh ? '立即复制' : 'Run Now'),
              ),
              OutlinedButton.icon(
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => ReplicationTaskEditorSheet(existing: task),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isZh ? '编辑' : 'Edit'),
              ),
              TextButton.icon(
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planDeleteReplicationTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.deleteReplicationTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Delete failed');
                          },
                          successMessage: isZh ? 'ZFS 复制已删除' : 'Replication deleted',
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(isZh ? '删除' : 'Delete', style: TextStyle(color: colors.critical)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRsyncRow(
    BuildContext context,
    DataProtectionViewModel vm,
    RsyncTaskDto task,
    bool isZh,
    bool ro,
  ) {
    final colors = context.semanticColors;
    final stColor = _stateColor(context, task.state, task.enabled);
    return PoolDeckCollapsibleRow(
      rowKey: Key('rsync_row_${task.id}'),
      title: task.displayTitle,
      icon: Icons.sync_rounded,
      accentColor: stColor,
      statusLabel: task.enabled ? task.state : (isZh ? '已暂停' : 'PAUSED'),
      summaryHint:
          '${task.mode}/${task.direction} • ${task.remoteHost} • ${task.schedule.summaryLabel(isZh: isZh)}',
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${task.path} ↔ ${task.user}@${task.remoteHost}:${task.mode == 'MODULE' ? task.remoteModule : task.remotePath}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: Key('rsync_run_btn_${task.id}'),
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planRunRsyncTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.runRsyncTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Rsync failed');
                          },
                          successMessage: isZh ? 'Rsync 同步已完成' : 'Rsync completed',
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(isZh ? '立即同步' : 'Run Now'),
              ),
              OutlinedButton.icon(
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => RsyncTaskEditorSheet(existing: task),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isZh ? '编辑' : 'Edit'),
              ),
              TextButton.icon(
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planDeleteRsyncTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.deleteRsyncTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Delete failed');
                          },
                          successMessage: isZh ? 'Rsync 任务已删除' : 'Rsync task deleted',
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(isZh ? '删除' : 'Delete', style: TextStyle(color: colors.critical)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PosturePill extends StatelessWidget {
  const _PosturePill({
    required this.icon,
    required this.label,
    required this.healthy,
  });

  final IconData icon;
  final String label;
  final bool healthy;

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final tint = healthy ? colors.healthy : colors.attention;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tint.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: tint),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: tint,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
