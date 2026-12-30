import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/alert_destination_resolver.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/protection/protection_credentials_card.dart';
import 'package:pooldeck/ui/protection/protection_posture_strip.dart';
import 'package:pooldeck/ui/protection/protection_task_editors.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:provider/provider.dart';

part 'data_protection_hub_rows.dart';

/// Unified 3-2-1 Data Protection Hub shared across Desktop (`/storage?tab=protection`)
/// and Mobile (`/device/protection`).
class DataProtectionHubView extends StatefulWidget {
  const DataProtectionHubView({
    super.key,
    this.focusSection,
    this.focusTask,
    this.focusNonce,
  });

  final String? focusSection;
  final String? focusTask;
  final Object? focusNonce;

  @override
  State<DataProtectionHubView> createState() => _DataProtectionHubViewState();
}

class _DataProtectionHubViewState extends State<DataProtectionHubView> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _focusTargetKey =
      GlobalKey(debugLabel: 'protection_focus_target');
  final Map<String, bool> _sectionExpandedOverrides = <String, bool>{};
  final Map<String, bool> _rowExpandedOverrides = <String, bool>{};
  String? _appliedRowFocusSig;
  String? _pendingScrollFocusSig;
  bool _scrollCallbackScheduled = false;

  String? _normalizeSection(String? raw) => switch (raw?.trim().toLowerCase()) {
        'snapshots' || 'snapshot' => 'snapshots',
        'cloudsync' || 'cloud_sync' => 'cloudsync',
        'cloudbackup' || 'cloud_backup' || 'restic' => 'cloudbackup',
        'replication' => 'replication',
        'rsync' => 'rsync',
        'credentials' => 'credentials',
        _ => null,
      };

  void _applyFocusIntent() {
    final normSection = _normalizeSection(widget.focusSection);
    if (normSection == null) return;
    _sectionExpandedOverrides[normSection] = true;
    _rowExpandedOverrides.clear();
    _appliedRowFocusSig = null;
    _pendingScrollFocusSig =
        '$normSection|${widget.focusTask ?? ''}|${widget.focusNonce ?? ''}';
  }

  void _setRowExpanded(String rowId, bool expanded) =>
      setState(() => _rowExpandedOverrides[rowId] = expanded);

  @override
  void initState() {
    super.initState();
    _applyFocusIntent();
  }

  @override
  void didUpdateWidget(covariant DataProtectionHubView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nonceChanged =
        widget.focusNonce != null && widget.focusNonce != oldWidget.focusNonce;
    if (widget.focusSection != oldWidget.focusSection ||
        widget.focusTask != oldWidget.focusTask ||
        nonceChanged) {
      _applyFocusIntent();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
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
    if (!enabled) return colors.neutralBadge;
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
    final normFocusSection = _normalizeSection(widget.focusSection);
    // Smart Presence Auto-Reveal: even in Simple Mode, never hide existing
    // Restic / ZFS Replication / Rsync tasks already configured on the server,
    // or a section explicitly focused from an Activity Center alert.
    final showRestic =
        isPro || vm.cloudBackupTasks.isNotEmpty || normFocusSection == 'cloudbackup';
    final showReplication =
        isPro || vm.replicationTasks.isNotEmpty || normFocusSection == 'replication';
    final showRsync =
        isPro || vm.rsyncTasks.isNotEmpty || normFocusSection == 'rsync';
    final isLoadingInitial = !vm.loaded && vm.loadError == null;
    final matchedTaskId =
        isLoadingInitial ? null : _resolveMatchedTaskId(vm, normFocusSection);
    final focusSig = normFocusSection == null
        ? null
        : '$normFocusSection|${widget.focusTask ?? ''}|${widget.focusNonce ?? ''}';
    if (!isLoadingInitial && vm.loaded) {
      if (focusSig != null && _appliedRowFocusSig != focusSig) {
        _appliedRowFocusSig = focusSig;
        if (matchedTaskId != null) {
          _rowExpandedOverrides['$normFocusSection:$matchedTaskId'] = true;
        }
      }
      _scheduleFocusScrollIfPending();
    }
    final credExpanded = _sectionExpandedOverrides['credentials'];
    final credCard = isLoadingInitial
        ? null
        : ProtectionCredentialsCard(
            vm: vm, isPro: isPro, policy: policy, expanded: credExpanded,
            onExpansionChanged: credExpanded != null
                ? (v) => setState(() => _sectionExpandedOverrides['credentials'] = v)
                : null,
          );

    return SessionScopedLoader<DataProtectionViewModel>(
      shouldLoad: (v) => !v.loaded && !v.loading,
      onLoad: (_, v) => unawaited(v.loadAll()),
      child: isLoadingInitial
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              key: const Key('data_protection_hub_list'),
              controller: _scrollController,
              padding: EdgeInsets.fromLTRB(
                20, 16, 20, 80 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pageDecision.isLocked)
                    OpsReadOnlyNoticeBanner(decision: pageDecision),
                  if (vm.loadError != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.criticalContainer,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colors.critical.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        vm.loadError!,
                        style: TextStyle(color: colors.critical, fontSize: 12),
                      ),
                    ),
                  ProtectionPostureStrip(vm: vm, isPro: isPro, policy: policy,
            showReplication: showReplication,
            showRsync: showRsync,
            onOpenWizard: () => _openWizard(context),
          ),
          const SizedBox(height: 16),
          ..._buildCoreProtectionSections(
            context,
            vm: vm,
            isPro: isPro,
            policy: policy,
            focusSection: normFocusSection,
            matchedTaskId: matchedTaskId,
          ),
          ..._buildAdvancedProtectionSections(
            context,
            vm: vm,
            policy: policy,
            showRestic: showRestic,
            showReplication: showReplication,
            showRsync: showRsync,
            focusSection: normFocusSection,
            matchedTaskId: matchedTaskId,
          ),
                  normFocusSection == 'credentials'
                      ? KeyedSubtree(key: _focusTargetKey, child: credCard!)
                      : credCard!,
                  ProModeSignpostBanner(
                    signpostId: 'protection_pro',
                    message: l10n.signpostProtectionPro,
                  ),
                ],
              ),
            ),
    );
  }

  int? _resolveMatchedTaskId(
    DataProtectionViewModel vm,
    String? normFocusSection,
  ) {
    final query = widget.focusTask?.trim() ?? '';
    if (normFocusSection == null || query.isEmpty) return null;
    final Iterable<({int id, List<String> candidates})> tasks =
        switch (normFocusSection) {
      'snapshots' => vm.snapshotTasks.map(
          (t) => (
            id: t.id,
            candidates: [t.dataset, '${t.dataset} ${t.namingSchema}'],
          ),
        ),
      'cloudsync' => vm.cloudSyncTasks.map(
          (t) => (
            id: t.id,
            candidates: [
              t.description,
              t.path,
              '${t.path} -> ${t.credentialsName}',
              t.bucket,
            ],
          ),
        ),
      'cloudbackup' => vm.cloudBackupTasks.map(
          (t) => (
            id: t.id,
            candidates: [
              t.description,
              t.path,
              '${t.path} -> ${t.credentialsName}',
              t.bucket,
            ],
          ),
        ),
      'replication' => vm.replicationTasks.map(
          (t) => (
            id: t.id,
            candidates: [
              t.name,
              '${t.sourceDatasets.join(", ")} -> ${t.targetDataset}',
              ...t.sourceDatasets,
              t.targetDataset,
            ],
          ),
        ),
      'rsync' => vm.rsyncTasks.map(
          (t) => (
            id: t.id,
            candidates: [
              t.displayTitle,
              t.path,
              '${t.path} -> ${t.remoteHost}',
              t.remoteModule,
              t.remotePath,
            ],
          ),
        ),
      _ => const [],
    };
    return AlertDestinationResolver.resolveBestMatchingTaskId(
      focusTask: query,
      tasks: tasks,
    );
  }

  void _scheduleFocusScrollIfPending() {
    if (_pendingScrollFocusSig == null || _scrollCallbackScheduled) return;
    _scrollCallbackScheduled = true;
    _pendingScrollFocusSig = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollCallbackScheduled = false;
      if (!mounted || !_scrollController.hasClients) return;
      final targetObj = _focusTargetKey.currentContext?.findRenderObject();
      if (targetObj == null) return;
      _scrollController.position.ensureVisible(
        targetObj,
        alignment: 0.12,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  VoidCallback? _sheetAction(
    BuildContext context,
    SessionAccessPolicy policy,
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

  Widget _wrapFocusRowIfWinner(
    String sectionId,
    int taskId,
    String? focusSection,
    int? matchedTaskId,
    Widget row,
  ) {
    if (focusSection == sectionId && matchedTaskId == taskId) {
      return KeyedSubtree(key: _focusTargetKey, child: row);
    }
    return row;
  }

  List<Widget> _buildCoreProtectionSections(
    BuildContext context, {
    required DataProtectionViewModel vm,
    required bool isPro,
    required SessionAccessPolicy policy,
    required String? focusSection,
    required int? matchedTaskId,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    return [
      _buildTaskSectionCard(
        context: context,
        sectionId: 'snapshots',
        cardKey: const Key('protection_card_snapshots'),
        attachFocusKey: focusSection == 'snapshots' && matchedTaskId == null,
        title: isPro ? l10n.protPeriodicSnapshotTasks : l10n.protLocalUndoSnapshots,
        summaryText: l10n.protEnabled(vm.snapshotTasks.length, vm.activeLocalSnapshotCount),
        leadingIcon: Icons.history_toggle_off_rounded,
        accentColor: vm.activeLocalSnapshotCount > 0 ? colors.healthy : colors.attention,
        badgeCount: vm.snapshotTasks.length,
        badgeColor: vm.activeLocalSnapshotCount > 0 ? colors.healthy : colors.attention,
        initiallyExpanded: true,
        emptyText: l10n.protNoPeriodicSnapshotTasksYet,
        rows: [
          for (final t in vm.snapshotTasks)
            _wrapFocusRowIfWinner(
              'snapshots',
              t.id,
              focusSection,
              matchedTaskId,
              _buildSnapshotRow(context, vm, t, policy, isPro),
            ),
        ],
        addButtonKey: const Key('protection_add_snapshot_btn'),
        addLabel: l10n.protAddSnapshotTask,
        onAdd: _sheetAction(
          context,
          policy,
          'pool.snapshottask.create',
          520,
          () => const SnapshotTaskEditorSheet(),
        ),
      ),
      const SizedBox(height: 12),
      _buildTaskSectionCard(
        context: context,
        sectionId: 'cloudsync',
        cardKey: const Key('protection_card_cloudsync'),
        attachFocusKey: focusSection == 'cloudsync' && matchedTaskId == null,
        title: isPro ? l10n.protCloudSyncTasks : l10n.protEncryptedCloudBackup,
        summaryText: l10n.protS3B2WebdavSftp(vm.cloudSyncTasks.length),
        leadingIcon: Icons.cloud_sync_rounded,
        accentColor: theme.colorScheme.primary,
        badgeCount: vm.cloudSyncTasks.length,
        badgeColor: vm.cloudSyncTasks.isNotEmpty ? colors.healthy : colors.neutralBadge,
        emptyText: l10n.protNoCloudSyncTasksConfigured,
        rows: [
          for (final t in vm.cloudSyncTasks)
            _wrapFocusRowIfWinner(
              'cloudsync',
              t.id,
              focusSection,
              matchedTaskId,
              _buildCloudSyncRow(context, vm, t, policy, isPro),
            ),
        ],
        addButtonKey: const Key('protection_add_cloudsync_btn'),
        addLabel: l10n.protAddCloudSyncTask,
        onAdd: _sheetAction(
          context,
          policy,
          'cloudsync.create',
          540,
          () => const CloudSyncTaskEditorSheet(),
        ),
      ),
      const SizedBox(height: 12),
    ];
  }

  List<Widget> _buildAdvancedProtectionSections(
    BuildContext context, {
    required DataProtectionViewModel vm,
    required SessionAccessPolicy policy,
    required bool showRestic,
    required bool showReplication,
    required bool showRsync,
    required String? focusSection,
    required int? matchedTaskId,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    return [
      if (showRestic) ...[
        _buildTaskSectionCard(
          context: context,
          sectionId: 'cloudbackup',
          cardKey: const Key('protection_card_cloudbackup'),
          attachFocusKey: focusSection == 'cloudbackup' && matchedTaskId == null,
          title: l10n.protEncryptedCloudBackupRestic,
          summaryText: l10n.protDeduplicatedEncryptedBackups(vm.cloudBackupTasks.length),
          leadingIcon: Icons.enhanced_encryption_rounded,
          accentColor: colors.healthy,
          badgeCount: vm.cloudBackupTasks.length,
          badgeColor: vm.cloudBackupTasks.isNotEmpty ? colors.healthy : colors.neutralBadge,
          emptyText: l10n.protNoEncryptedCloudBackupTasks,
          rows: [
            for (final t in vm.cloudBackupTasks)
              _wrapFocusRowIfWinner(
                'cloudbackup',
                t.id,
                focusSection,
                matchedTaskId,
                _buildCloudBackupRow(context, vm, t, policy),
              ),
          ],
          addButtonKey: const Key('protection_add_cloudbackup_btn'),
          addLabel: l10n.protAddEncryptedBackup,
          onAdd: _sheetAction(
            context,
            policy,
            'cloud_backup.create',
            540,
            () => const CloudBackupTaskEditorSheet(),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (showReplication) ...[
        _buildTaskSectionCard(
          context: context,
          sectionId: 'replication',
          cardKey: const Key('protection_card_replication'),
          attachFocusKey: focusSection == 'replication' && matchedTaskId == null,
          title: l10n.protZfsReplicationTasks,
          summaryText: l10n.protLocalOrSshZfsReplication(vm.replicationTasks.length),
          leadingIcon: Icons.compare_arrows_rounded,
          accentColor: theme.colorScheme.tertiary,
          badgeCount: vm.replicationTasks.length,
          badgeColor: vm.replicationTasks.isNotEmpty ? colors.healthy : colors.neutralBadge,
          emptyText: l10n.protNoZfsReplicationTasksConfigured,
          rows: [
            for (final t in vm.replicationTasks)
              _wrapFocusRowIfWinner(
                'replication',
                t.id,
                focusSection,
                matchedTaskId,
                _buildReplicationRow(context, vm, t, policy),
              ),
          ],
          addButtonKey: const Key('protection_add_replication_btn'),
          addLabel: l10n.protAddReplicationTask,
          onAdd: _sheetAction(
            context,
            policy,
            'replication.create',
            540,
            () => const ReplicationTaskEditorSheet(),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (showRsync) ...[
        _buildTaskSectionCard(
          context: context,
          sectionId: 'rsync',
          cardKey: const Key('protection_card_rsync'),
          attachFocusKey: focusSection == 'rsync' && matchedTaskId == null,
          title: l10n.protRsyncSynchronizationTasks,
          summaryText: l10n.protCrossNasFileSynchronization(vm.rsyncTasks.length),
          leadingIcon: Icons.sync_rounded,
          accentColor: theme.colorScheme.secondary,
          badgeCount: vm.rsyncTasks.length,
          badgeColor: theme.colorScheme.secondary,
          emptyText: l10n.protNoRsyncTasksConfigured,
          rows: [
            for (final t in vm.rsyncTasks)
              _wrapFocusRowIfWinner(
                'rsync',
                t.id,
                focusSection,
                matchedTaskId,
                _buildRsyncRow(context, vm, t, policy),
              ),
          ],
          addButtonKey: const Key('protection_add_rsync_btn'),
          addLabel: l10n.protAddRsyncTask,
          onAdd: _sheetAction(
            context,
            policy,
            'rsynctask.create',
            540,
            () => const RsyncTaskEditorSheet(),
          ),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  Widget _buildTaskSectionCard({
    required BuildContext context,
    required String sectionId,
    required Key cardKey,
    required bool attachFocusKey,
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
    final overrideExpanded = _sectionExpandedOverrides[sectionId];
    final card = PoolDeckCollapsibleCard(
      key: cardKey,
      title: title,
      summaryText: summaryText,
      leadingIcon: leadingIcon,
      accentColor: accentColor,
      trailingBadge: SoftBadgePill(label: '$badgeCount', color: badgeColor),
      initiallyExpanded: initiallyExpanded,
      expanded: overrideExpanded,
      onExpansionChanged: overrideExpanded != null
          ? (v) => setState(() => _sectionExpandedOverrides[sectionId] = v)
          : null,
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
    return attachFocusKey
        ? KeyedSubtree(key: _focusTargetKey, child: card)
        : card;
  }
}
