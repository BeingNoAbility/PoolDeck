part of 'time_machine_and_replace_wizards.dart';

/// Time Machine dialog for a Shared Space: configure automatic snapshot presets,
/// capture instant snapshots, perform Safe Clone Recovery (recommended), or
/// execute a destructive in-place Rollback (all routed through Dry-Run Preview).
class TimeMachineDialog extends StatefulWidget {
  const TimeMachineDialog({
    super.key,
    required this.space,
  });

  final DatasetSpaceSummary space;

  @override
  State<TimeMachineDialog> createState() => _TimeMachineDialogState();
}

class _TimeMachineDialogState extends State<TimeMachineDialog> {
  final _labelCtrl = TextEditingController();
  SnapshotTimeMachineState? _state;
  TimeMachinePreset? _pendingPreset;
  bool _loading = true;
  bool _busy = false;
  bool _shareRecoveryOverSmb = true;
  String? _error;
  String? _bannerMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vm = context.read<DashboardViewModel>();
      final state =
          await vm.fetchDatasetTimeMachine(widget.space.dataset.name);
      if (!mounted) return;
      setState(() {
        _state = state;
        _pendingPreset = state.activePreset;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _applyPreset(TimeMachinePreset preset) async {
    final state = _state;
    if (state == null || _busy) return;
    if (preset == state.activePreset) return;

    final vm = context.read<DashboardViewModel>();
    final plan = vm.timeMachineUseCase.buildApplyPresetPlan(
      dataset: widget.space.dataset.name,
      preset: preset,
      existingTasks: state.tasks,
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: false,
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await vm.applyTimeMachinePreset(
        dataset: widget.space.dataset.name,
        preset: preset,
        existingTasks: state.tasks,
      );
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _takeManualSnapshot() async {
    if (_busy) return;
    final vm = context.read<DashboardViewModel>();
    final snapName = vm.timeMachineUseCase.generateManualSnapshotName(
      label: _labelCtrl.text,
    );
    final plan = vm.timeMachineUseCase.buildManualSnapshotPlan(
      dataset: widget.space.dataset.name,
      snapshotName: snapName,
    );

    await runPoolDeckOperation(
      context,
      plan: plan,
      riskTier: OperationRiskTier.low,
      action: () async {
        setState(() {
          _busy = true;
          _error = null;
        });
        try {
          await vm.createManualSnapshot(
            dataset: widget.space.dataset.name,
            name: snapName,
          );
          _labelCtrl.clear();
          await _load();
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
      successMessage: AppLocalizations.of(context).tmWizCapturedSnapshot((snapName).toString()),
    );
  }

  Future<void> _safeClone(SnapshotDto snapshot) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final targetDataset =
        vm.timeMachineUseCase.generateSafeCloneDatasetName(snapshot);
    var shareOverSmb = _shareRecoveryOverSmb;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final shareName = shareOverSmb
              ? vm.timeMachineUseCase.generateRecoveryShareName(targetDataset)
              : null;
          final plan = vm.timeMachineUseCase.buildSafeCloneRecoveryPlan(
            snapshot: snapshot,
            targetDataset: targetDataset,
            recoveryShareName: shareName,
          );
          return DryRunPreviewDialog(
            plan: plan,
            initiallyExpanded: false,
            extraOptions: Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                key: const Key('tm_share_recovery_smb_switch'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(l10n.timeMachineShareRecoveryToggle),
                subtitle: Text(
                  AppLocalizations.of(context).tmWizExposeTheClonedRecoveryFolder,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                value: shareOverSmb,
                onChanged: (v) => setDialogState(() => shareOverSmb = v),
              ),
            ),
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;
    _shareRecoveryOverSmb = shareOverSmb;
    final shareName = shareOverSmb
        ? vm.timeMachineUseCase.generateRecoveryShareName(targetDataset)
        : null;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await vm.cloneSnapshotToRecoverySpace(
        snapshot: snapshot,
        targetDataset: targetDataset,
        recoveryShareName: shareName,
      );
      if (mounted) {
        setState(() {
          _bannerMessage = l10n.timeMachineSafeCloneSuccess(targetDataset);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rollback(SnapshotDto snapshot) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.timeMachineUseCase.buildRollbackPlan(snapshot: snapshot);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
        confirmationTextTarget: snapshot.dataset,
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await vm.rollbackSnapshot(snapshotId: snapshot.id, force: true);
      await _load();
      if (mounted) {
        setState(() {
          _bannerMessage = l10n.timeMachineRollbackSuccess(snapshot.dataset);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteSnapshot(SnapshotDto snapshot) async {
    if (_busy) return;
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.timeMachineUseCase.buildDeleteSnapshotPlan(snapshot);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await vm.deleteSnapshot(snapshot.id);
      await _load();
      if (mounted) {
        setState(() {
          _bannerMessage = AppLocalizations.of(context).tmWizDeletedHistoricalSnapshotLiveFiles((snapshot.snapshotName).toString());
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _formatCreatedAt(DateTime? dt) {
    if (dt == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    final local = dt.toLocal();
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final displayTitle =
        widget.space.smbShare?.name ?? widget.space.dataset.name;
    final state = _state;
    final sessionReadOnly = vm.isReadOnlySession;
    final datasetProtected = widget.space.guardrail.isReadOnly;
    final canMutatePolicyOrRollback = !sessionReadOnly && !datasetProtected;
    final canSafeClone = !sessionReadOnly;

    return PoolDeckSheetScaffold(
      title: l10n.timeMachineTitle(displayTitle),
      icon: Icons.history_rounded,
      onClose: _busy ? null : () => Navigator.of(context).pop(),
      bodySlivers: _loading
          ? const [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
            ]
          : [
              SliverToBoxAdapter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                if (datasetProtected) ...[
                  Container(
                    key: const Key('tm_protected_readonly_notice'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: context.semanticColors.guardrailContainer
                          .withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      AppLocalizations.of(context).tmWizThisDatasetIsReadOnly,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.semanticColors.guardrail,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
                    if (_error != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: context.semanticColors.critical
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: context.semanticColors.critical,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_bannerMessage != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: context.semanticColors.healthy
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: context.semanticColors.healthy
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _bannerMessage!,
                          style: TextStyle(
                            color: context.semanticColors.healthy,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 1. Automatic Schedule Presets
                    if (state != null &&
                        state.isProtectedByInheritedPoolTask) ...[
                      Container(
                        key: const Key('tm_inherited_banner'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.semanticColors.healthy
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: context.semanticColors.healthy
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.verified_user_outlined,
                                  size: 16,
                                  color: context.semanticColors.healthy,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    l10n.tmInheritedBannerTitle,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: context.semanticColors.healthy,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              l10n.tmInheritedBannerBody(
                                state.inheritedTasks.length,
                                state.inheritedTasks
                                    .map(
                                      (t) =>
                                          '${t.dataset} (${t.lifetimeValue} ${t.lifetimeUnit}${t.scheduleSummary.isNotEmpty ? ', ${t.scheduleSummary}' : ''})',
                                    )
                                    .join(' • '),
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      l10n.timeMachinePolicyTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChoiceChip(
                          key: const Key('tm_preset_off'),
                          label: Text(l10n.timeMachinePresetOff),
                          selected: (_pendingPreset ?? state?.activePreset) ==
                              TimeMachinePreset.off,
                          onSelected: (_busy || !canMutatePolicyOrRollback)
                              ? null
                              : (_) => setState(
                                    () => _pendingPreset = TimeMachinePreset.off,
                                  ),
                        ),
                        ChoiceChip(
                          key: const Key('tm_preset_light'),
                          label: Text(l10n.timeMachinePresetLight),
                          selected: (_pendingPreset ?? state?.activePreset) ==
                              TimeMachinePreset.light7Days,
                          onSelected: (_busy || !canMutatePolicyOrRollback)
                              ? null
                              : (_) => setState(
                                    () => _pendingPreset =
                                        TimeMachinePreset.light7Days,
                                  ),
                        ),
                        ChoiceChip(
                          key: const Key('tm_preset_daily14'),
                          label: Text(l10n.timeMachinePresetDaily14),
                          selected: (_pendingPreset ?? state?.activePreset) ==
                              TimeMachinePreset.daily14Days,
                          onSelected: (_busy || !canMutatePolicyOrRollback)
                              ? null
                              : (_) => setState(
                                    () => _pendingPreset =
                                        TimeMachinePreset.daily14Days,
                                  ),
                        ),
                        ChoiceChip(
                          key: const Key('tm_preset_hourly'),
                          label: Text(l10n.timeMachinePresetHourly),
                          selected: (_pendingPreset ?? state?.activePreset) ==
                              TimeMachinePreset.intensiveHourly,
                          onSelected: (_busy || !canMutatePolicyOrRollback)
                              ? null
                              : (_) => setState(
                                    () => _pendingPreset =
                                        TimeMachinePreset.intensiveHourly,
                                  ),
                        ),
                        if (state?.activePreset == TimeMachinePreset.custom)
                          Chip(
                            label: Text(l10n.timeMachinePresetCustom),
                          ),
                        if (_pendingPreset != null &&
                            _pendingPreset != state?.activePreset &&
                            canMutatePolicyOrRollback)
                          FilledButton.tonalIcon(
                            key: const Key('tm_save_preset_btn'),
                            onPressed: _busy
                                ? null
                                : () => _applyPreset(_pendingPreset!),
                            icon: const Icon(Icons.save_outlined, size: 16),
                            label: Text(AppLocalizations.of(context).tmWizSavePolicy),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 2. Instant Manual Snapshot Bar
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('tm_label_input'),
                            controller: _labelCtrl,
                            enabled: !_busy && !sessionReadOnly,
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: l10n.timeMachineLabelHint,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          key: const Key('tm_take_snapshot_btn'),
                          onPressed: (_busy || sessionReadOnly)
                              ? null
                              : _takeManualSnapshot,
                          icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                          label: Text(l10n.timeMachineTakeNowAction),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    // 3. Snapshots List & Recovery Options
                    Text(
                      l10n.timeMachineSnapshotsTitle(
                        state?.snapshots.length ?? 0,
                      ),
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    if (state == null || state.snapshots.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          l10n.timeMachineNoSnapshots,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              if (state != null && state.snapshots.isNotEmpty)
                SliverList.builder(
                  itemCount: state.snapshots.length,
                  itemBuilder: (context, index) {
                    final snap = state.snapshots[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.history_rounded,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _formatCreatedAt(snap.createdAt).isNotEmpty
                                        ? _formatCreatedAt(snap.createdAt)
                                        : snap.snapshotName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppLocalizations.of(context).tmWizDelta((snap.snapshotName).toString(), (PoolDeckFormatters.formatBytes(snap.usedBytes)).toString()),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton.tonalIcon(
                                  key: Key(
                                    'tm_clone_btn_${snap.snapshotName}',
                                  ),
                                  onPressed: (_busy || !canSafeClone)
                                      ? null
                                      : () => _safeClone(snap),
                                  icon: const Icon(
                                    Icons.copy_all_rounded,
                                    size: 16,
                                  ),
                                  label:
                                      Text(l10n.timeMachineSafeCloneAction),
                                ),
                                OutlinedButton.icon(
                                  key: Key(
                                    'tm_rollback_btn_${snap.snapshotName}',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor:
                                        context.semanticColors.critical,
                                  ),
                                  onPressed: (_busy ||
                                          !canMutatePolicyOrRollback)
                                      ? null
                                      : () => _rollback(snap),
                                  icon: const Icon(
                                    Icons.restore_rounded,
                                    size: 16,
                                  ),
                                  label:
                                      Text(l10n.timeMachineRollbackAction),
                                ),
                                OutlinedButton.icon(
                                  key: Key(
                                    'tm_delete_btn_${snap.snapshotName}',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor:
                                        context.semanticColors.critical,
                                  ),
                                  onPressed: (_busy ||
                                          !canMutatePolicyOrRollback)
                                      ? null
                                      : () => _deleteSnapshot(snap),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 16,
                                  ),
                                  label: Text(AppLocalizations.of(context).tmWizDelete),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).uiClose),
        ),
      ],
    );
  }
}

