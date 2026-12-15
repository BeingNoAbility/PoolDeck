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
          successMessage: AppLocalizations.of(context).protSnapshotTriggered,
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
          successMessage: nextEnabled
              ? AppLocalizations.of(context).protSnapTaskEnabled(task.dataset)
              : AppLocalizations.of(context).protSnapTaskPaused(task.dataset),
        );

    return PoolDeckCollapsibleRow(
      rowKey: Key('snap_task_row_${task.id}'),
      title: task.dataset,
      icon: Icons.camera_alt_outlined,
      accentColor: task.enabled ? colors.healthy : Theme.of(context).colorScheme.outline,
      statusLabel: isPro
          ? (task.enabled ? null : (AppLocalizations.of(context).protPaused))
          : (task.enabled
              ? (AppLocalizations.of(context).opsEnabled2df)
              : (AppLocalizations.of(context).protPaused)),
      summaryHint:
          '${AppLocalizations.of(context).resolveMessage(sched.summaryMessage)} • ${_localizedLifetime(task.lifetimeValue, task.lifetimeUnit, AppLocalizations.of(context))}',
      inlineTrailingActions: isPro
          ? [
              Tooltip(
                message: task.enabled
                    ? (AppLocalizations.of(context).protPauseTask)
                    : (AppLocalizations.of(context).protEnableTask),
                child: Switch(
                  key: Key('snap_inline_toggle_${task.id}'),
                  value: task.enabled,
                  onChanged: ro ? null : toggleEnabled,
                ),
              ),
              IconButton(
                key: Key('snap_inline_run_${task.id}'),
                tooltip: AppLocalizations.of(context).protRunNow,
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
            AppLocalizations.of(context).protSnapTaskMeta(
              task.recursive
                  ? AppLocalizations.of(context).opsOn
                  : AppLocalizations.of(context).statusOff,
              task.namingSchema.isEmpty
                  ? AppLocalizations.of(context).statusDefault
                  : task.namingSchema,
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
                onPressed: ro ? null : runNow,
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(AppLocalizations.of(context).protRunNow),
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
                label: Text(AppLocalizations.of(context).acctEdit),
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
                          successMessage: AppLocalizations.of(context).protSnapshotTaskDeleted,
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(
                  AppLocalizations.of(context).acctDeletef6fd,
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
          successMessage: AppLocalizations.of(context).protCloudSyncCompleted,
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
          successMessage: nextEnabled
              ? AppLocalizations.of(context)
                  .protCloudSyncEnabled(task.description)
              : AppLocalizations.of(context)
                  .protCloudSyncPaused(task.description),
        );

    return PoolDeckCollapsibleRow(
      rowKey: Key('cloudsync_row_${task.id}'),
      title: task.description,
      icon: Icons.cloud_upload_outlined,
      accentColor: stColor,
      statusLabel: task.enabled ? task.state : (AppLocalizations.of(context).protPausedcd5d),
      summaryHint:
          '${task.direction}/${task.transferMode} • ${task.providerType} • ${AppLocalizations.of(context).resolveMessage(task.schedule.summaryMessage)}',
      inlineTrailingActions: isPro
          ? [
              Tooltip(
                message: task.enabled
                    ? (AppLocalizations.of(context).protPauseTask)
                    : (AppLocalizations.of(context).protEnableTask),
                child: Switch(
                  key: Key('cloudsync_inline_toggle_${task.id}'),
                  value: task.enabled,
                  onChanged: ro ? null : toggleEnabled,
                ),
              ),
              IconButton(
                key: Key('cloudsync_inline_run_${task.id}'),
                tooltip: AppLocalizations.of(context).protSyncNow,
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
                label: Text(AppLocalizations.of(context).protSyncNow),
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
                            successMessage: AppLocalizations.of(context).protCloudSyncAborted,
                          ),
                  icon: const Icon(Icons.stop_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).actAbort),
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
                label: Text(AppLocalizations.of(context).acctEdit),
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
                          successMessage: AppLocalizations.of(context).protCloudSyncDeleted,
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(AppLocalizations.of(context).acctDeletef6fd, style: TextStyle(color: colors.critical)),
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
      statusLabel: task.enabled ? task.state : (AppLocalizations.of(context).protPausedcd5d),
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
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planRunCloudBackupTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.runCloudBackupTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Backup failed');
                          },
                          successMessage: AppLocalizations.of(context).protEncryptedBackupCompleted,
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(AppLocalizations.of(context).protBackupNow),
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
                label: Text(AppLocalizations.of(context).acctEdit),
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
                          successMessage: AppLocalizations.of(context).protCloudBackupDeleted,
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(AppLocalizations.of(context).acctDeletef6fd, style: TextStyle(color: colors.critical)),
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
      statusLabel: task.enabled ? task.state : (AppLocalizations.of(context).protPausedcd5d),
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
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planRunReplicationTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.runReplicationTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Replication failed');
                          },
                          successMessage: AppLocalizations.of(context).protReplicationCompleted,
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(AppLocalizations.of(context).protRunNow4ee8),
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
                label: Text(AppLocalizations.of(context).acctEdit),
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
                          successMessage: AppLocalizations.of(context).protReplicationDeleted,
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(AppLocalizations.of(context).acctDeletef6fd, style: TextStyle(color: colors.critical)),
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
      statusLabel: task.enabled ? task.state : (AppLocalizations.of(context).protPausedcd5d),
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
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planRunRsyncTask(task: task, isZh: isZh),
                          action: () async {
                            final ok = await vm.runRsyncTask(task.id);
                            if (!ok) throw Exception(vm.lastActionError ?? 'Rsync failed');
                          },
                          successMessage: AppLocalizations.of(context).protRsyncCompleted,
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(AppLocalizations.of(context).protRunNow24e),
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
                label: Text(AppLocalizations.of(context).acctEdit),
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
                          successMessage: AppLocalizations.of(context).protRsyncTaskDeleted,
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(AppLocalizations.of(context).acctDeletef6fd, style: TextStyle(color: colors.critical)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
