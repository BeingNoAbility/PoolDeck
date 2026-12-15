import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/protection/protection_task_editors.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:provider/provider.dart';

part 'data_protection_hub_rows.dart';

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
                                ? (AppLocalizations.of(context).prot321DataProtection)
                                : (AppLocalizations.of(context).protBackupCloudSync),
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
                        FilledButton.icon(
                          key: const Key('protection_321_wizard_btn'),
                          onPressed: ro ? null : () => _openWizard(context),
                          icon:
                              const Icon(Icons.auto_fix_high_rounded, size: 18),
                          label: Text(
                            isPro
                                ? (AppLocalizations.of(context).prot321BackupWizard)
                                : (AppLocalizations.of(context).protBackupWizard),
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
                    label: AppLocalizations.of(context).protLocalSnapshots((vm.activeLocalSnapshotCount).toString()),
                    healthy: vm.activeLocalSnapshotCount > 0,
                  ),
                  _PosturePill(
                    icon: Icons.cloud_upload_rounded,
                    label: isPro
                        ? (AppLocalizations.of(context).protCloudSyncRestic((vm.activeOffsiteCloudCount).toString()))
                        : (AppLocalizations.of(context).protCloudBackup((vm.activeOffsiteCloudCount).toString())),
                    healthy: vm.activeOffsiteCloudCount > 0,
                  ),
                  if (showReplication || showRsync)
                    _PosturePill(
                      icon: Icons.sync_alt_rounded,
                      label: AppLocalizations.of(context).protReplicationRsync((vm.activeReplicationAndRsyncCount).toString()),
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
              ? (AppLocalizations.of(context).protPeriodicSnapshotTasks)
              : (AppLocalizations.of(context).protLocalUndoSnapshots),
          summaryText: AppLocalizations.of(context).protEnabled((_taskCountEn(vm.snapshotTasks.length)).toString(), (vm.activeLocalSnapshotCount).toString(), (vm.snapshotTasks.length).toString()),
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
                    AppLocalizations.of(context).protNoPeriodicSnapshotTasksYet,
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
                label: Text(AppLocalizations.of(context).protAddSnapshotTask),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 2. Cloud Sync (`cloudsync.*`) ──
        PoolDeckCollapsibleCard(
          key: const Key('protection_card_cloudsync'),
          title: isPro
              ? (AppLocalizations.of(context).protCloudSyncTasks)
              : (AppLocalizations.of(context).protEncryptedCloudBackup),
          summaryText: AppLocalizations.of(context).protS3B2WebdavSftp((_taskCountEn(vm.cloudSyncTasks.length)).toString(), (vm.cloudSyncTasks.length).toString()),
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
                    AppLocalizations.of(context).protNoCloudSyncTasksConfigured,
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
                label: Text(AppLocalizations.of(context).protAddCloudSyncTask),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 3. Encrypted Cloud Backup / Restic (`cloud_backup.*`) ──
        if (showRestic) ...[
        PoolDeckCollapsibleCard(
          key: const Key('protection_card_cloudbackup'),
          title: AppLocalizations.of(context).protEncryptedCloudBackupRestic,
          summaryText: AppLocalizations.of(context).protDeduplicatedEncryptedBackups((_taskCountEn(vm.cloudBackupTasks.length)).toString(), (vm.cloudBackupTasks.length).toString()),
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
                    AppLocalizations.of(context).protNoEncryptedCloudBackupTasks,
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
                label: Text(AppLocalizations.of(context).protAddEncryptedBackup),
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
          title: AppLocalizations.of(context).protZfsReplicationTasks,
          summaryText: AppLocalizations.of(context).protLocalOrSshZfsReplication((_taskCountEn(vm.replicationTasks.length)).toString(), (vm.replicationTasks.length).toString()),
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
                    AppLocalizations.of(context).protNoZfsReplicationTasksConfigured,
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
                label: Text(AppLocalizations.of(context).protAddReplicationTask),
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
          title: AppLocalizations.of(context).protRsyncSynchronizationTasks,
          summaryText: AppLocalizations.of(context).protCrossNasFileSynchronization((_taskCountEn(vm.rsyncTasks.length)).toString(), (vm.rsyncTasks.length).toString()),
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
                    AppLocalizations.of(context).protNoRsyncTasksConfigured,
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
                label: Text(AppLocalizations.of(context).protAddRsyncTask),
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
              ? (AppLocalizations.of(context).protCloudCredentialsSshKeychain)
              : (AppLocalizations.of(context).protSavedCloudCredentials),
          summaryText: isPro
              ? (AppLocalizations.of(context).protCloudCredentialsSshKeychaind6da((vm.cloudCredentials.length).toString(), (vm.keychainCredentials.length).toString()))
              : (AppLocalizations.of(context).protSavedCloudAccountS((vm.cloudCredentials.length).toString())),
          leadingIcon: Icons.vpn_key_rounded,
          accentColor: theme.colorScheme.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).protCloudCredentials,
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
                    label: Text(AppLocalizations.of(context).protAdd),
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
                              tooltip: AppLocalizations.of(context).acctEdit,
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => showPoolDeckActionSheet<bool>(
                                context: context,
                                desktopWidth: 520,
                                builder: (_) =>
                                    CloudCredentialEditorSheet(existing: cred),
                              ),
                            ),
                            IconButton(
                              tooltip: AppLocalizations.of(context).acctDeletef6fd,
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
                                successMessage: AppLocalizations.of(context).protCredentialDeleted,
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
                      AppLocalizations.of(context).protSshKeychain,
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
                    label: Text(AppLocalizations.of(context).protAdd61cc),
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
                          tooltip: AppLocalizations.of(context).protCopyPublicKey,
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: kc.publicKey));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(AppLocalizations.of(context).protPublicKeyCopied),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                        ),
                      if (!ro)
                        IconButton(
                          tooltip: AppLocalizations.of(context).acctDeletef6fd,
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
                            successMessage: AppLocalizations.of(context).protSshCredentialDeleted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        ProModeSignpostBanner(
          signpostId: 'protection_pro',
          message: AppLocalizations.of(context).signpostProtectionPro,
        ),
      ],
    );
  }

  String _taskCountEn(int n) => n == 1 ? '1 task' : '$n tasks';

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
