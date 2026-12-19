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
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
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
    final vm = context.watch<DataProtectionViewModel>();
    final isPro = context.watch<AppPreferencesViewModel>().isProMode;
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final policy = SessionAccessPolicy.of(context);
    final pageDecision = policy.evaluateWrite(
      requiredMethods: const [
        'pool.snapshottask.create',
        'cloudsync.create',
        'cloudsync.credentials.create',
      ],
    );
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
        if (pageDecision.isLocked)
          OpsReadOnlyNoticeBanner(decision: pageDecision),
        if (vm.loadError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.critical.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.critical.withValues(alpha: 0.35)),
            ),
            child: Text(vm.loadError!, style: TextStyle(color: colors.critical, fontSize: 12)),
          ),
        _buildPostureStrip(context, vm, isPro, policy, showReplication, showRsync),
        const SizedBox(height: 16),
        ..._buildProtectionSections(
          context,
          vm: vm,
          isPro: isPro,
          policy: policy,
          showRestic: showRestic,
          showReplication: showReplication,
          showRsync: showRsync,
        ),
        _buildCredentialsCard(context, vm, isPro, policy),
        ProModeSignpostBanner(
          signpostId: 'protection_pro',
          message: l10n.signpostProtectionPro,
        ),
      ],
    );
  }

  List<Widget> _buildProtectionSections(
    BuildContext context, {
    required DataProtectionViewModel vm,
    required bool isPro,
    required SessionAccessPolicy policy,
    required bool showRestic,
    required bool showReplication,
    required bool showRsync,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    VoidCallback? sheetAction(
      String method,
      double width,
      Widget Function() builder,
    ) =>
        policy.canWrite([method])
            ? () => showPoolDeckActionSheet<bool>(
                  context: context,
                  desktopWidth: width,
                  builder: (_) => builder(),
                )
            : null;
    return [
      _buildTaskSectionCard(
        context: context,
        cardKey: const Key('protection_card_snapshots'),
        title: isPro ? l10n.protPeriodicSnapshotTasks : l10n.protLocalUndoSnapshots,
        summaryText: l10n.protEnabled(vm.snapshotTasks.length, vm.activeLocalSnapshotCount),
        leadingIcon: Icons.history_toggle_off_rounded,
        accentColor: vm.activeLocalSnapshotCount > 0 ? colors.healthy : colors.attention,
        badgeCount: vm.snapshotTasks.length,
        badgeColor: vm.activeLocalSnapshotCount > 0 ? colors.healthy : colors.attention,
        initiallyExpanded: true,
        emptyText: l10n.protNoPeriodicSnapshotTasksYet,
        rows: [for (final t in vm.snapshotTasks) _buildSnapshotRow(context, vm, t, policy, isPro)],
        addButtonKey: const Key('protection_add_snapshot_btn'),
        addLabel: l10n.protAddSnapshotTask,
        onAdd: sheetAction('pool.snapshottask.create', 520, () => const SnapshotTaskEditorSheet()),
      ),
      const SizedBox(height: 12),
      _buildTaskSectionCard(
        context: context,
        cardKey: const Key('protection_card_cloudsync'),
        title: isPro ? l10n.protCloudSyncTasks : l10n.protEncryptedCloudBackup,
        summaryText: l10n.protS3B2WebdavSftp(vm.cloudSyncTasks.length),
        leadingIcon: Icons.cloud_sync_rounded,
        accentColor: theme.colorScheme.primary,
        badgeCount: vm.cloudSyncTasks.length,
        badgeColor: vm.cloudSyncTasks.isNotEmpty ? colors.healthy : theme.colorScheme.outline,
        emptyText: l10n.protNoCloudSyncTasksConfigured,
        rows: [for (final t in vm.cloudSyncTasks) _buildCloudSyncRow(context, vm, t, policy, isPro)],
        addButtonKey: const Key('protection_add_cloudsync_btn'),
        addLabel: l10n.protAddCloudSyncTask,
        onAdd: sheetAction('cloudsync.create', 540, () => const CloudSyncTaskEditorSheet()),
      ),
      const SizedBox(height: 12),
      if (showRestic) ...[
        _buildTaskSectionCard(
          context: context,
          cardKey: const Key('protection_card_cloudbackup'),
          title: l10n.protEncryptedCloudBackupRestic,
          summaryText: l10n.protDeduplicatedEncryptedBackups(vm.cloudBackupTasks.length),
          leadingIcon: Icons.enhanced_encryption_rounded,
          accentColor: colors.healthy,
          badgeCount: vm.cloudBackupTasks.length,
          badgeColor: vm.cloudBackupTasks.isNotEmpty ? colors.healthy : theme.colorScheme.outline,
          emptyText: l10n.protNoEncryptedCloudBackupTasks,
          rows: [for (final t in vm.cloudBackupTasks) _buildCloudBackupRow(context, vm, t, policy)],
          addButtonKey: const Key('protection_add_cloudbackup_btn'),
          addLabel: l10n.protAddEncryptedBackup,
          onAdd: sheetAction('cloud_backup.create', 540, () => const CloudBackupTaskEditorSheet()),
        ),
        const SizedBox(height: 12),
      ],
      if (showReplication) ...[
        _buildTaskSectionCard(
          context: context,
          cardKey: const Key('protection_card_replication'),
          title: l10n.protZfsReplicationTasks,
          summaryText: l10n.protLocalOrSshZfsReplication(vm.replicationTasks.length),
          leadingIcon: Icons.compare_arrows_rounded,
          accentColor: theme.colorScheme.tertiary,
          badgeCount: vm.replicationTasks.length,
          badgeColor: vm.replicationTasks.isNotEmpty ? colors.healthy : theme.colorScheme.outline,
          emptyText: l10n.protNoZfsReplicationTasksConfigured,
          rows: [for (final t in vm.replicationTasks) _buildReplicationRow(context, vm, t, policy)],
          addButtonKey: const Key('protection_add_replication_btn'),
          addLabel: l10n.protAddReplicationTask,
          onAdd: sheetAction('replication.create', 540, () => const ReplicationTaskEditorSheet()),
        ),
        const SizedBox(height: 12),
      ],
      if (showRsync) ...[
        _buildTaskSectionCard(
          context: context,
          cardKey: const Key('protection_card_rsync'),
          title: l10n.protRsyncSynchronizationTasks,
          summaryText: l10n.protCrossNasFileSynchronization(vm.rsyncTasks.length),
          leadingIcon: Icons.sync_rounded,
          accentColor: theme.colorScheme.secondary,
          badgeCount: vm.rsyncTasks.length,
          badgeColor: theme.colorScheme.secondary,
          emptyText: l10n.protNoRsyncTasksConfigured,
          rows: [for (final t in vm.rsyncTasks) _buildRsyncRow(context, vm, t, policy)],
          addButtonKey: const Key('protection_add_rsync_btn'),
          addLabel: l10n.protAddRsyncTask,
          onAdd: sheetAction('rsynctask.create', 540, () => const RsyncTaskEditorSheet()),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  Widget _buildPostureStrip(
    BuildContext context,
    DataProtectionViewModel vm,
    bool isPro,
    SessionAccessPolicy policy,
    bool showReplication,
    bool showRsync,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final canOpenWizard = policy.canWrite(const ['pool.snapshottask.create']) ||
        policy.canWrite(const ['cloudsync.create']) ||
        policy.canWrite(const ['cloud_backup.create']) ||
        policy.canWrite(const ['replication.create']);
    return Container(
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
                    Icon(Icons.verified_user_rounded, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isPro ? l10n.prot321DataProtection : l10n.protBackupCloudSync,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                FilledButton.icon(
                  key: const Key('protection_321_wizard_btn'),
                  onPressed: canOpenWizard ? () => _openWizard(context) : null,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: Text(isPro ? l10n.prot321BackupWizard : l10n.protBackupWizard),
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
                label: l10n.protLocalSnapshots('${vm.activeLocalSnapshotCount}'),
                healthy: vm.activeLocalSnapshotCount > 0,
              ),
              _PosturePill(
                icon: Icons.cloud_upload_rounded,
                label: isPro
                    ? l10n.protCloudSyncRestic('${vm.activeOffsiteCloudCount}')
                    : l10n.protCloudBackup('${vm.activeOffsiteCloudCount}'),
                healthy: vm.activeOffsiteCloudCount > 0,
              ),
              if (showReplication || showRsync)
                _PosturePill(
                  icon: Icons.sync_alt_rounded,
                  label: l10n.protReplicationRsync('${vm.activeReplicationAndRsyncCount}'),
                  healthy: vm.activeReplicationAndRsyncCount > 0,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTaskSectionCard({
    required BuildContext context,
    required Key cardKey,
    required String title,
    required String summaryText,
    required IconData leadingIcon,
    required Color accentColor,
    required int badgeCount,
    required Color badgeColor,
    required String emptyText,
    required List<Widget> rows,
    required Key addButtonKey,
    required String addLabel,
    required VoidCallback? onAdd,
    bool initiallyExpanded = false,
  }) {
    return PoolDeckCollapsibleCard(
      key: cardKey,
      title: title,
      summaryText: summaryText,
      leadingIcon: leadingIcon,
      accentColor: accentColor,
      trailingBadge: SoftBadgePill(label: '$badgeCount', color: badgeColor),
      initiallyExpanded: initiallyExpanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(emptyText, style: Theme.of(context).textTheme.bodySmall),
            ),
          for (final row in rows) ...[row, const SizedBox(height: 8)],
          const SizedBox(height: 4),
          OutlinedButton.icon(
            key: addButtonKey,
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(addLabel),
          ),
        ],
      ),
    );
  }

  Widget _buildCredentialsCard(
    BuildContext context,
    DataProtectionViewModel vm,
    bool isPro,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return PoolDeckCollapsibleCard(
      key: const Key('protection_card_credentials'),
      title: isPro ? l10n.protCloudCredentialsSshKeychain : l10n.protSavedCloudCredentials,
      summaryText: isPro
          ? l10n.protCloudCredentialsSshKeychainSummary(
              '${vm.cloudCredentials.length}',
              '${vm.keychainCredentials.length}',
            )
          : l10n.protSavedCloudAccountS('${vm.cloudCredentials.length}'),
      leadingIcon: Icons.vpn_key_rounded,
      accentColor: theme.colorScheme.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.protCloudCredentials,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                key: const Key('protection_add_cloud_cred_btn'),
                onPressed: policy.canWrite(const ['cloudsync.credentials.create'])
                    ? () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 520,
                          builder: (_) => const CloudCredentialEditorSheet(),
                        )
                    : null,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(l10n.protAdd),
              ),
            ],
          ),
          for (final cred in vm.cloudCredentials)
            _buildCloudCredentialTile(context, vm, cred, policy),
          if (isPro) ...[
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.protSshKeychain,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  key: const Key('protection_add_ssh_kc_btn'),
                  onPressed: policy.canWrite(const ['keychaincredential.create'])
                      ? () => showPoolDeckActionSheet<bool>(
                            context: context,
                            desktopWidth: 520,
                            builder: (_) => const SshKeychainEditorSheet(),
                          )
                      : null,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(l10n.protAddSshCredential),
                ),
              ],
            ),
            for (final kc in vm.keychainCredentials)
              _buildSshKeychainTile(context, vm, kc, policy),
          ],
        ],
      ),
    );
  }

  Widget _buildCloudCredentialTile(
    BuildContext context,
    DataProtectionViewModel vm,
    CloudSyncCredentialDto cred,
    SessionAccessPolicy policy,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final canEdit = policy.canWrite(const ['cloudsync.credentials.update']);
    final canDelete = policy.canWrite(const ['cloudsync.credentials.delete']);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.cloud_done_outlined, size: 18),
      title: Text(cred.name),
      subtitle: Text(cred.providerType),
      trailing: (!canEdit && !canDelete)
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canEdit)
                  IconButton(
                    tooltip: l10n.acctEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => showPoolDeckActionSheet<bool>(
                      context: context,
                      desktopWidth: 520,
                      builder: (_) => CloudCredentialEditorSheet(existing: cred),
                    ),
                  ),
                if (canDelete)
                  IconButton(
                    tooltip: l10n.acctDeleteAction,
                    icon: Icon(Icons.delete_outline_rounded, size: 18, color: colors.critical),
                    onPressed: () => PoolDeckActionRunner.of(context).runOperationAction(
                      context,
                      operation: vm.repository.deleteCloudCredentialOp(credential: cred),
                      execute: (o) => vm.executeOperation(o, refreshDashboard: false),
                      successMessage: l10n.protCredentialDeleted,
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildSshKeychainTile(
    BuildContext context,
    DataProtectionViewModel vm,
    KeychainCredentialDto kc,
    SessionAccessPolicy policy,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final canDelete = policy.canWrite(const ['keychaincredential.delete']);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(kc.isSshConnection ? Icons.link_rounded : Icons.key_rounded, size: 18),
      title: Text(kc.name),
      subtitle: Text(kc.isSshConnection ? '${kc.username}@${kc.host}:${kc.port}' : 'SSH Key Pair'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (kc.publicKey.isNotEmpty)
            IconButton(
              tooltip: l10n.protCopyPublicKey,
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: kc.publicKey));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.protPublicKeyCopied),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          if (canDelete)
            IconButton(
              tooltip: l10n.acctDeleteAction,
              icon: Icon(Icons.delete_outline_rounded, size: 18, color: colors.critical),
              onPressed: () => PoolDeckActionRunner.of(context).runOperationAction(
                context,
                operation: vm.repository.deleteKeychainCredentialOp(credential: kc),
                execute: (o) => vm.executeOperation(o, refreshDashboard: false),
                successMessage: l10n.protSshCredentialDeleted,
              ),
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
