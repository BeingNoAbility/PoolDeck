part of 'data_protection_hub_view.dart';

extension _DataProtectionHubRows on _DataProtectionHubViewState {
  String _localizedLifetime(int value, String unit, AppLocalizations l10n) {
    final u = unit.toUpperCase();
    final unitLabel = switch (u) {
      'HOUR' => l10n.protUnitHour,
      'DAY' => l10n.protUnitDay,
      'WEEK' => l10n.protUnitWeek,
      'MONTH' => l10n.protUnitMonth,
      'YEAR' => l10n.protUnitYear,
      _ => unit,
    };
    return l10n.protLifetimeKeep('$value', unitLabel);
  }

  List<Widget> _buildProInlineControls({
    required BuildContext context,
    required bool isPro,
    required bool canToggle,
    required bool canRun,
    required bool enabled,
    required String toggleKey,
    required String runKey,
    required String runTooltip,
    required ValueChanged<bool> onToggle,
    required VoidCallback onRun,
  }) {
    if (!isPro) return const [];
    final l10n = AppLocalizations.of(context);
    return [
      Tooltip(
        message: enabled ? l10n.protPauseTask : l10n.protEnableTask,
        child: Switch(
          key: Key(toggleKey),
          value: enabled,
          onChanged: canToggle ? onToggle : null,
        ),
      ),
      IconButton(
        key: Key(runKey),
        tooltip: runTooltip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 28, height: 28),
        visualDensity: VisualDensity.compact,
        onPressed: canRun ? onRun : null,
        icon: const Icon(Icons.play_arrow_rounded, size: 17),
      ),
    ];
  }

  Widget _buildSnapshotRow(
    BuildContext context,
    DataProtectionViewModel vm,
    SnapshotTaskDto task,
    SessionAccessPolicy policy,
    bool isPro,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final sched = CronScheduleDto(
      minute: task.scheduleMinute,
      hour: task.scheduleHour,
      dom: task.scheduleDom,
      month: task.scheduleMonth,
      dow: task.scheduleDow,
    );
    Future<void> runNow() => PoolDeckActionRunner.of(context).runOperationAction(
          context,
          operation: vm.repository.runSnapshotTaskOp(task: task),
          execute: vm.executeOperation,
          riskTier: OperationRiskTier.low,
          successMessage: l10n.protSnapshotTriggered,
        );
    Future<void> toggleEnabled(bool nextEnabled) =>
        PoolDeckActionRunner.of(context).runOperationAction(
          context,
          operation: vm.repository.saveSnapshotTaskOp(
            taskId: task.id,
            payload: {'enabled': nextEnabled},
          ),
          execute: vm.executeOperation,
          riskTier: OperationRiskTier.low,
          successMessage: nextEnabled
              ? l10n.protSnapTaskEnabled(task.dataset)
              : l10n.protSnapTaskPaused(task.dataset),
        );

    final rowId = 'snapshots:${task.id}';
    final overrideExpanded = _rowExpandedOverrides[rowId];
    return PoolDeckCollapsibleRow(
      rowKey: Key('snap_task_row_${task.id}'),
      expanded: overrideExpanded,
      onExpansionChanged:
          overrideExpanded != null ? (v) => _setRowExpanded(rowId, v) : null,
      title: task.dataset,
      icon: Icons.camera_alt_outlined,
      accentColor: task.enabled ? colors.healthy : Theme.of(context).colorScheme.outline,
      statusLabel: isPro
          ? (task.enabled ? null : l10n.protPaused)
          : (task.enabled ? l10n.opsEnabledStatus : l10n.protPaused),
      summaryHint:
          '${l10n.resolveMessage(sched.summaryMessage)} • ${_localizedLifetime(task.lifetimeValue, task.lifetimeUnit, l10n)}',
      inlineTrailingActions: _buildProInlineControls(
        context: context,
        isPro: isPro,
        canToggle: policy.canWrite(const ['pool.snapshottask.update']),
        canRun: policy.canWrite(const ['pool.snapshottask.run']),
        enabled: task.enabled,
        toggleKey: 'snap_inline_toggle_${task.id}',
        runKey: 'snap_inline_run_${task.id}',
        runTooltip: l10n.protRunNow,
        onToggle: toggleEnabled,
        onRun: runNow,
      ),
      expandedBody: _buildSnapshotExpandedBody(context, vm, task, policy, runNow),
    );
  }

  Widget _buildSnapshotExpandedBody(
    BuildContext context,
    DataProtectionViewModel vm,
    SnapshotTaskDto task,
    SessionAccessPolicy policy,
    VoidCallback runNow,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.protSnapTaskMeta(
            task.recursive ? l10n.opsOn : l10n.statusOff,
            task.namingSchema.isEmpty ? l10n.statusDefault : task.namingSchema,
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              key: Key('snap_task_run_btn_${task.id}'),
              onPressed: policy.canWrite(const ['pool.snapshottask.run']) ? runNow : null,
              icon: const Icon(Icons.play_arrow_rounded, size: 16),
              label: Text(l10n.protRunNow),
            ),
            OutlinedButton.icon(
              key: Key('snap_task_edit_btn_${task.id}'),
              onPressed: !policy.canWrite(const ['pool.snapshottask.update'])
                  ? null
                  : () => showPoolDeckActionSheet<bool>(
                        context: context,
                        desktopWidth: 520,
                        builder: (_) => SnapshotTaskEditorSheet(existing: task),
                      ),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: Text(l10n.acctEdit),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: colors.critical),
              onPressed: !policy.canWrite(const ['pool.snapshottask.delete'])
                  ? null
                  : () => PoolDeckActionRunner.of(context).runOperationAction(
                        context,
                        operation: vm.repository.deleteSnapshotTaskOp(task: task),
                        execute: vm.executeOperation,
                        successMessage: l10n.protSnapshotTaskDeleted,
                      ),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text(l10n.acctDeleteAction),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCloudSyncRow(
    BuildContext context,
    DataProtectionViewModel vm,
    CloudSyncTaskDto task,
    SessionAccessPolicy policy,
    bool isPro,
  ) {
    final l10n = AppLocalizations.of(context);
    final stColor = _stateColor(context, task.state, task.enabled);
    Future<void> runNow() => PoolDeckActionRunner.of(context).runOperationAction(
          context,
          operation: vm.repository.runCloudSyncTaskOp(task: task),
          execute: vm.executeOperation,
          riskTier: OperationRiskTier.low,
          successMessage: l10n.protCloudSyncCompleted,
        );
    Future<void> toggleEnabled(bool nextEnabled) =>
        PoolDeckActionRunner.of(context).runOperationAction(
          context,
          operation: vm.repository.saveCloudSyncTaskOp(
            taskId: task.id,
            payload: {'enabled': nextEnabled},
          ),
          execute: vm.executeOperation,
          riskTier: OperationRiskTier.low,
          successMessage: nextEnabled
              ? l10n.protCloudSyncEnabled(task.description)
              : l10n.protCloudSyncPaused(task.description),
        );

    final rowId = 'cloudsync:${task.id}';
    final overrideExpanded = _rowExpandedOverrides[rowId];
    return PoolDeckCollapsibleRow(
      rowKey: Key('cloudsync_row_${task.id}'),
      expanded: overrideExpanded,
      onExpansionChanged:
          overrideExpanded != null ? (v) => _setRowExpanded(rowId, v) : null,
      title: task.description,
      icon: Icons.cloud_upload_outlined,
      accentColor: stColor,
      statusLabel: task.enabled ? l10n.localizeJobState(task.state) : l10n.protPausedBadge,
      summaryHint:
          '${task.direction}/${task.transferMode} • ${task.providerType} • ${l10n.resolveMessage(task.schedule.summaryMessage)}',
      inlineTrailingActions: _buildProInlineControls(
        context: context,
        isPro: isPro,
        canToggle: policy.canWrite(const ['cloudsync.update']),
        canRun: policy.canWrite(const ['cloudsync.sync']),
        enabled: task.enabled,
        toggleKey: 'cloudsync_inline_toggle_${task.id}',
        runKey: 'cloudsync_inline_run_${task.id}',
        runTooltip: l10n.protSyncNow,
        onToggle: toggleEnabled,
        onRun: runNow,
      ),
      expandedBody: _buildCloudSyncExpandedBody(context, vm, task, policy, runNow),
    );
  }

  Widget _buildCloudSyncExpandedBody(
    BuildContext context,
    DataProtectionViewModel vm,
    CloudSyncTaskDto task,
    SessionAccessPolicy policy,
    VoidCallback runNow,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    return Column(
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
              onPressed: policy.canWrite(const ['cloudsync.sync']) ? runNow : null,
              icon: const Icon(Icons.play_arrow_rounded, size: 16),
              label: Text(l10n.protSyncNow),
            ),
            if (task.isRunning)
              OutlinedButton.icon(
                onPressed: !policy.canWrite(const ['cloudsync.abort'])
                    ? null
                    : () => PoolDeckActionRunner.of(context).runOperationAction(
                          context,
                          operation: vm.repository.abortCloudSyncTaskOp(task: task),
                          execute: vm.executeOperation,
                          successMessage: l10n.protCloudSyncAborted,
                        ),
                icon: const Icon(Icons.stop_rounded, size: 16),
                label: Text(l10n.actAbort),
              ),
            OutlinedButton.icon(
              onPressed: !policy.canWrite(const ['cloudsync.update'])
                  ? null
                  : () => showPoolDeckActionSheet<bool>(
                        context: context,
                        desktopWidth: 540,
                        builder: (_) => CloudSyncTaskEditorSheet(existing: task),
                      ),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: Text(l10n.acctEdit),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: colors.critical),
              onPressed: !policy.canWrite(const ['cloudsync.delete'])
                  ? null
                  : () => PoolDeckActionRunner.of(context).runOperationAction(
                        context,
                        operation: vm.repository.deleteCloudSyncTaskOp(task: task),
                        execute: vm.executeOperation,
                        successMessage: l10n.protCloudSyncDeleted,
                      ),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text(l10n.acctDeleteAction),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCloudBackupRow(
    BuildContext context,
    DataProtectionViewModel vm,
    CloudBackupTaskDto task,
    SessionAccessPolicy policy,
  ) {
    final colors = context.semanticColors;
    final stColor = _stateColor(context, task.state, task.enabled);
    final rowId = 'cloudbackup:${task.id}';
    final overrideExpanded = _rowExpandedOverrides[rowId];
    return PoolDeckCollapsibleRow(
      rowKey: Key('cloudbackup_row_${task.id}'),
      expanded: overrideExpanded,
      onExpansionChanged:
          overrideExpanded != null ? (v) => _setRowExpanded(rowId, v) : null,
      title: task.description,
      icon: Icons.lock_clock_outlined,
      accentColor: stColor,
      statusLabel: task.enabled
          ? AppLocalizations.of(context).localizeJobState(task.state)
          : AppLocalizations.of(context).protPausedBadge,
      summaryHint:
          'Restic • ${AppLocalizations.of(context).protKeep} ${task.keepLast} • ${AppLocalizations.of(context).resolveMessage(task.schedule.summaryMessage)}',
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
                onPressed: !policy.canWrite(const ['cloud_backup.sync'])
                    ? null
                    : () => PoolDeckActionRunner.of(context).runOperationAction(
                          context,
                          operation: vm.repository.runCloudBackupTaskOp(task: task),
                          execute: vm.executeOperation,
                          successMessage: AppLocalizations.of(context).protEncryptedBackupCompleted,
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(AppLocalizations.of(context).protBackupNow),
              ),
              OutlinedButton.icon(
                onPressed: !policy.canWrite(const ['cloud_backup.update'])
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => CloudBackupTaskEditorSheet(existing: task),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(AppLocalizations.of(context).acctEdit),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: colors.critical),
                onPressed: !policy.canWrite(const ['cloud_backup.delete'])
                    ? null
                    : () => PoolDeckActionRunner.of(context).runOperationAction(
                          context,
                          operation: vm.repository.deleteCloudBackupTaskOp(task: task),
                          execute: vm.executeOperation,
                          successMessage: AppLocalizations.of(context).protCloudBackupDeleted,
                        ),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(AppLocalizations.of(context).acctDeleteAction),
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
    SessionAccessPolicy policy,
  ) {
    final colors = context.semanticColors;
    final stColor = _stateColor(context, task.state, task.enabled);
    final rowId = 'replication:${task.id}';
    final overrideExpanded = _rowExpandedOverrides[rowId];
    return PoolDeckCollapsibleRow(
      rowKey: Key('repl_row_${task.id}'),
      expanded: overrideExpanded,
      onExpansionChanged:
          overrideExpanded != null ? (v) => _setRowExpanded(rowId, v) : null,
      title: task.name,
      icon: Icons.compare_arrows_rounded,
      accentColor: stColor,
      statusLabel: task.enabled
          ? AppLocalizations.of(context).localizeJobState(task.state)
          : AppLocalizations.of(context).protPausedBadge,
      summaryHint:
          '${task.transport} • ${task.direction} • ${AppLocalizations.of(context).resolveMessage(task.schedule.summaryMessage)}',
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
                onPressed: !policy.canWrite(const ['replication.run'])
                    ? null
                    : () => PoolDeckActionRunner.of(context).runOperationAction(
                          context,
                          operation: vm.repository.runReplicationTaskOp(task: task),
                          execute: vm.executeOperation,
                          successMessage: AppLocalizations.of(context).protReplicationCompleted,
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(AppLocalizations.of(context).protRunNowReplicate),
              ),
              OutlinedButton.icon(
                onPressed: !policy.canWrite(const ['replication.update'])
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => ReplicationTaskEditorSheet(existing: task),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(AppLocalizations.of(context).acctEdit),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: colors.critical),
                onPressed: !policy.canWrite(const ['replication.delete'])
                    ? null
                    : () => PoolDeckActionRunner.of(context).runOperationAction(
                          context,
                          operation: vm.repository.deleteReplicationTaskOp(task: task),
                          execute: vm.executeOperation,
                          successMessage: AppLocalizations.of(context).protReplicationDeleted,
                        ),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(AppLocalizations.of(context).acctDeleteAction),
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
    SessionAccessPolicy policy,
  ) {
    final colors = context.semanticColors;
    final stColor = _stateColor(context, task.state, task.enabled);
    final rowId = 'rsync:${task.id}';
    final overrideExpanded = _rowExpandedOverrides[rowId];
    return PoolDeckCollapsibleRow(
      rowKey: Key('rsync_row_${task.id}'),
      expanded: overrideExpanded,
      onExpansionChanged:
          overrideExpanded != null ? (v) => _setRowExpanded(rowId, v) : null,
      title: task.displayTitle,
      icon: Icons.sync_rounded,
      accentColor: stColor,
      statusLabel: task.enabled
          ? AppLocalizations.of(context).localizeJobState(task.state)
          : AppLocalizations.of(context).protPausedBadge,
      summaryHint:
          '${task.mode}/${task.direction} • ${task.remoteHost} • ${AppLocalizations.of(context).resolveMessage(task.schedule.summaryMessage)}',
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
                onPressed: !policy.canWrite(const ['rsynctask.run'])
                    ? null
                    : () => PoolDeckActionRunner.of(context).runOperationAction(
                          context,
                          operation: vm.repository.runRsyncTaskOp(task: task),
                          execute: (o) => vm.executeOperation(o, refreshDashboard: false),
                          successMessage: AppLocalizations.of(context).protRsyncCompleted,
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(AppLocalizations.of(context).protRunNowSync),
              ),
              OutlinedButton.icon(
                onPressed: !policy.canWrite(const ['rsynctask.update'])
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => RsyncTaskEditorSheet(existing: task),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(AppLocalizations.of(context).acctEdit),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: colors.critical),
                onPressed: !policy.canWrite(const ['rsynctask.delete'])
                    ? null
                    : () => PoolDeckActionRunner.of(context).runOperationAction(
                          context,
                          operation: vm.repository.deleteRsyncTaskOp(task: task),
                          execute: (o) => vm.executeOperation(o, refreshDashboard: false),
                          successMessage: AppLocalizations.of(context).protRsyncTaskDeleted,
                        ),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(AppLocalizations.of(context).acctDeleteAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
