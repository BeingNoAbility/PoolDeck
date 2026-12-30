import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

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
  bool _hasNonAsciiLabel = false;
  String? _error;
  String? _bannerMessage;
  ExecutionPlan? _bannerAuditPlan;

  static bool _containsNonAscii(String text) =>
      text.runes.any((r) => r > 0x7F);

  String _presetLabel(AppLocalizations l10n, TimeMachinePreset preset) =>
      switch (preset) {
        TimeMachinePreset.off => l10n.statusOff,
        TimeMachinePreset.light7Days => l10n.timeMachinePresetLight,
        TimeMachinePreset.daily14Days => l10n.timeMachinePresetDaily14,
        TimeMachinePreset.intensiveHourly => l10n.timeMachinePresetHourly,
        TimeMachinePreset.custom => l10n.timeMachinePresetCustom,
      };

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
        _error = AppLocalizations.of(context).formatUserError(e);
        _loading = false;
      });
    }
  }

  Future<void> _applyPreset(TimeMachinePreset preset) async {
    final state = _state;
    if (state == null || _busy) return;
    if (preset == state.activePreset) return;

    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final plan = vm.timeMachineUseCase.buildApplyPresetPlan(
      dataset: widget.space.dataset.name,
      preset: preset,
      existingTasks: state.tasks,
    );

    await PoolDeckActionRunner.of(context).runAction(
      context,
      plan: plan,
      initiallyExpanded: false,
      action: () async {
        if (mounted) {
          setState(() {
            _busy = true;
            _error = null;
          });
        }
        try {
          await vm.applyTimeMachinePreset(
            dataset: widget.space.dataset.name,
            preset: preset,
            existingTasks: state.tasks,
          );
          await _load();
          if (mounted) {
            setState(() {
              _bannerMessage =
                  l10n.tmPolicySavedNotice(_presetLabel(l10n, preset));
              _bannerAuditPlan = null;
            });
          }
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
      onError: (e) {
        if (mounted) {
          setState(() => _error = AppLocalizations.of(context).formatUserError(e));
        }
      },
    );
  }

  Future<void> _takeManualSnapshot() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final prefs = Provider.of<AppPreferencesViewModel?>(context, listen: false);
    final showInlineRpcAudit =
        (prefs?.isProMode == true) && !(prefs?.alwaysPreviewLowRiskRpc ?? false);
    final vm = context.read<DashboardViewModel>();
    final snapName = vm.timeMachineUseCase.generateManualSnapshotName(
      label: _labelCtrl.text,
    );
    final plan = vm.timeMachineUseCase.buildManualSnapshotPlan(
      dataset: widget.space.dataset.name,
      snapshotName: snapName,
    );

    await PoolDeckActionRunner.of(context).runAction(
      context,
      plan: plan,
      riskTier: OperationRiskTier.low,
      action: () async {
        if (mounted) {
          setState(() {
            _busy = true;
            _error = null;
          });
        }
        try {
          await vm.createManualSnapshot(
            dataset: widget.space.dataset.name,
            name: snapName,
          );
          if (!mounted) return;
          _labelCtrl.clear();
          _hasNonAsciiLabel = false;
          await _load();
          if (mounted) {
            setState(() {
              _bannerMessage = l10n.tmWizCapturedSnapshot(snapName);
              _bannerAuditPlan = showInlineRpcAudit ? plan : null;
            });
          }
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
    );
  }

  Future<void> _safeClone(SnapshotDto snapshot) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final targetDataset =
        vm.timeMachineUseCase.generateSafeCloneDatasetName(snapshot);
    var shareOverSmb = _shareRecoveryOverSmb;

    await PoolDeckActionRunner.of(context).runStateful<bool>(
      context,
      initiallyExpanded: false,
      planBuilder: (_, _) {
        final shareName = shareOverSmb
            ? vm.timeMachineUseCase.generateRecoveryShareName(targetDataset)
            : null;
        return vm.timeMachineUseCase.buildSafeCloneRecoveryPlan(
          snapshot: snapshot,
          targetDataset: targetDataset,
          recoveryShareName: shareName,
        );
      },
      extraOptionsBuilder: (ctx, setDialogState) => Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          key: const Key('tm_share_recovery_smb_switch'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(l10n.timeMachineShareRecoveryToggle),
          subtitle: Text(
            AppLocalizations.of(ctx).tmWizExposeTheClonedRecoveryFolder,
            style: Theme.of(ctx).textTheme.bodySmall,
          ),
          value: shareOverSmb,
          onChanged: (v) => setDialogState(() => shareOverSmb = v),
        ),
      ),
      action: () async {
        _shareRecoveryOverSmb = shareOverSmb;
        final shareName = shareOverSmb
            ? vm.timeMachineUseCase.generateRecoveryShareName(targetDataset)
            : null;
        if (mounted) {
          setState(() {
            _busy = true;
            _error = null;
          });
        }
        try {
          await vm.cloneSnapshotToRecoverySpace(
            snapshot: snapshot,
            targetDataset: targetDataset,
            recoveryShareName: shareName,
          );
          if (mounted) {
            setState(() {
              _bannerMessage = l10n.timeMachineSafeCloneSuccess(targetDataset);
              _bannerAuditPlan = null;
            });
          }
          return true;
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
      onError: (e) {
        if (mounted) {
          setState(() => _error = AppLocalizations.of(context).formatUserError(e));
        }
      },
    );
  }

  Future<void> _rollback(SnapshotDto snapshot) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.timeMachineUseCase.buildRollbackPlan(snapshot: snapshot);

    await PoolDeckActionRunner.of(context).runAction(
      context,
      plan: plan,
      initiallyExpanded: showTech,
      confirmationTextTarget: snapshot.dataset,
      action: () async {
        if (mounted) {
          setState(() {
            _busy = true;
            _error = null;
          });
        }
        try {
          await vm.rollbackSnapshot(snapshotId: snapshot.id, force: true);
          await _load();
          if (mounted) {
            setState(() {
              _bannerMessage =
                  l10n.timeMachineRollbackSuccess(snapshot.dataset);
              _bannerAuditPlan = null;
            });
          }
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
      onError: (e) {
        if (mounted) {
          setState(() => _error = AppLocalizations.of(context).formatUserError(e));
        }
      },
    );
  }

  Future<void> _deleteSnapshot(SnapshotDto snapshot) async {
    if (_busy) return;
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.timeMachineUseCase.buildDeleteSnapshotPlan(snapshot);

    await PoolDeckActionRunner.of(context).runAction(
      context,
      plan: plan,
      initiallyExpanded: showTech,
      action: () async {
        if (mounted) {
          setState(() {
            _busy = true;
            _error = null;
          });
        }
        try {
          await vm.deleteSnapshot(snapshot.id);
          await _load();
          if (mounted) {
            setState(() {
              _bannerMessage = AppLocalizations.of(context)
                  .tmWizDeletedHistoricalSnapshotLiveFiles(
                snapshot.snapshotName.toString(),
              );
              _bannerAuditPlan = null;
            });
          }
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
      onError: (e) {
        if (mounted) {
          setState(() => _error = AppLocalizations.of(context).formatUserError(e));
        }
      },
    );
  }

  String _formatCreatedAt(DateTime? dt) {
    if (dt == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    final local = dt.toLocal();
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Widget _buildInlineSuccessBanner(BuildContext context, AppLocalizations l10n) =>
      Container(
        key: const Key('tm_inline_success_banner'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: context.semanticColors.healthy.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: context.semanticColors.healthy.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 16,
              color: context.semanticColors.healthy,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _bannerMessage!,
                style: TextStyle(
                  color: context.semanticColors.healthy,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            if (_bannerAuditPlan != null)
              TextButton(
                key: const Key('tm_banner_view_rpc_btn'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: context.semanticColors.healthy,
                ),
                onPressed: () {
                  final plan = _bannerAuditPlan;
                  if (plan == null) return;
                  showDialog<void>(
                    context: context,
                    builder: (dialogCtx) => DryRunPreviewDialog(
                      plan: plan,
                      initiallyExpanded: true,
                      readOnlyPreview: true,
                    ),
                  );
                },
                child: Text(l10n.opsViewRpc),
              ),
            IconButton(
              key: const Key('tm_banner_dismiss_btn'),
              tooltip: l10n.appWizDismissBanner,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              color: context.semanticColors.healthy,
              onPressed: () => setState(() {
                _bannerMessage = null;
                _bannerAuditPlan = null;
              }),
              icon: const Icon(Icons.close_rounded, size: 16),
            ),
          ],
        ),
      );

  List<Widget> _buildStatusBanners(
    BuildContext context,
    AppLocalizations l10n,
    bool datasetProtected,
    bool sessionLocked,
    SnapshotTimeMachineState? state,
  ) =>
      [
        if (datasetProtected)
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
              sessionLocked
                  ? l10n.tmSafeCloneReadOnlyHint
                  : l10n.tmWizThisDatasetIsReadOnly,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.semanticColors.guardrail,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        if (_error != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.semanticColors.critical.withValues(alpha: 0.1),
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
          _buildInlineSuccessBanner(context, l10n),
          const SizedBox(height: 12),
        ],
        if (state != null && state.isProtectedByInheritedPoolTask) ...[
          Container(
            key: const Key('tm_inherited_banner'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.semanticColors.healthy.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: context.semanticColors.healthy.withValues(alpha: 0.35),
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
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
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
      ];

  Widget _buildPresetChips(
    AppLocalizations l10n,
    SnapshotTimeMachineState? state,
    bool canMutatePolicyOrRollback,
  ) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ChoiceChip(
            key: const Key('tm_preset_off'),
            label: Text(l10n.statusOff),
            selected:
                (_pendingPreset ?? state?.activePreset) == TimeMachinePreset.off,
            onSelected: (_busy || !canMutatePolicyOrRollback)
                ? null
                : (_) => setState(() => _pendingPreset = TimeMachinePreset.off),
          ),
          ChoiceChip(
            key: const Key('tm_preset_light'),
            label: Text(l10n.timeMachinePresetLight),
            selected: (_pendingPreset ?? state?.activePreset) ==
                TimeMachinePreset.light7Days,
            onSelected: (_busy || !canMutatePolicyOrRollback)
                ? null
                : (_) => setState(
                      () => _pendingPreset = TimeMachinePreset.light7Days,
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
                      () => _pendingPreset = TimeMachinePreset.daily14Days,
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
                      () => _pendingPreset = TimeMachinePreset.intensiveHourly,
                    ),
          ),
          if (state?.activePreset == TimeMachinePreset.custom)
            Chip(label: Text(l10n.timeMachinePresetCustom)),
          if (_pendingPreset != null &&
              _pendingPreset != state?.activePreset &&
              canMutatePolicyOrRollback)
            FilledButton.tonalIcon(
              key: const Key('tm_save_preset_btn'),
              onPressed: _busy ? null : () => _applyPreset(_pendingPreset!),
              icon: const Icon(Icons.save_outlined, size: 16),
              label: Text(l10n.tmWizSavePolicy),
            ),
        ],
      );

  Widget _buildSnapshotCard(
    BuildContext context,
    AppLocalizations l10n,
    SnapshotDto snap, {
    required bool canSafeClone,
    required bool canRollback,
    required bool canDeleteSnapshot,
  }) =>
      Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.history_rounded, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _formatCreatedAt(snap.createdAt).isNotEmpty
                          ? _formatCreatedAt(snap.createdAt)
                          : snap.snapshotName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                l10n.tmWizDelta(
                  snap.snapshotName,
                  PoolDeckFormatters.formatBytes(snap.usedBytes),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      fontFamilyFallback: kPoolDeckMonoFontFallback,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: Key('tm_clone_btn_${snap.snapshotName}'),
                    onPressed:
                        (_busy || !canSafeClone) ? null : () => _safeClone(snap),
                    icon: const Icon(Icons.copy_all_rounded, size: 16),
                    label: Text(l10n.timeMachineSafeCloneAction),
                  ),
                  OutlinedButton.icon(
                    key: Key('tm_rollback_btn_${snap.snapshotName}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.semanticColors.critical,
                    ),
                    onPressed:
                        (_busy || !canRollback) ? null : () => _rollback(snap),
                    icon: const Icon(Icons.restore_rounded, size: 16),
                    label: Text(l10n.timeMachineRollbackAction),
                  ),
                  OutlinedButton.icon(
                    key: Key('tm_delete_btn_${snap.snapshotName}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.semanticColors.critical,
                    ),
                    onPressed: (_busy || !canDeleteSnapshot)
                        ? null
                        : () => _deleteSnapshot(snap),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: Text(l10n.tmWizDelete),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _buildManualSnapshotBar(
    BuildContext context,
    AppLocalizations l10n,
    bool canCreateSnapshot,
  ) {
    final colors = context.semanticColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('tm_label_input'),
                controller: _labelCtrl,
                enabled: !_busy && canCreateSnapshot,
                onChanged: (value) {
                  final next = _containsNonAscii(value);
                  if (next != _hasNonAsciiLabel) {
                    setState(() => _hasNonAsciiLabel = next);
                  }
                },
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.tmLabelAsciiHint,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              key: const Key('tm_take_snapshot_btn'),
              onPressed: (_busy || !canCreateSnapshot)
                  ? null
                  : _takeManualSnapshot,
              icon: const Icon(Icons.add_a_photo_outlined, size: 18),
              label: Text(l10n.timeMachineTakeNowAction),
            ),
          ],
        ),
        if (_hasNonAsciiLabel) ...[
          const SizedBox(height: 6),
          Row(
            key: const Key('tm_label_non_ascii_notice'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: colors.attention,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.tmLabelNonAsciiNotice,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.attention,
                      ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final displayTitle =
        widget.space.smbShare?.name ?? widget.space.dataset.name;
    final state = _state;
    final policy = SessionAccessPolicy.of(context);
    final datasetProtected = widget.space.guardrail.isReadOnly;
    final canCreateSnapshot = policy.canWrite(const ['pool.snapshot.create']);
    final canEditPolicy = !datasetProtected &&
        policy.canWrite(
          const ['pool.snapshottask.create', 'pool.snapshottask.delete'],
        );
    final canRollback =
        !datasetProtected && policy.canWrite(const ['pool.snapshot.rollback']);
    final canDeleteSnapshot =
        !datasetProtected && policy.canWrite(const ['pool.snapshot.delete']);
    final canSafeClone = policy.canWrite(const ['pool.snapshot.clone']);

    return PoolDeckSheetScaffold(
      title: l10n.timeMachineTitle(displayTitle),
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods: const [
        'pool.snapshot.create',
        'pool.snapshot.rollback',
        'pool.snapshot.delete',
        'pool.snapshottask.create',
      ],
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
                    ..._buildStatusBanners(
                      context,
                      l10n,
                      datasetProtected,
                      !canSafeClone,
                      state,
                    ),
                    Text(
                      l10n.timeMachinePolicyTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    _buildPresetChips(l10n, state, canEditPolicy),
                    const SizedBox(height: 16),
                    _buildManualSnapshotBar(context, l10n, canCreateSnapshot),
                    const Divider(height: 24),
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
                  itemBuilder: (context, index) => _buildSnapshotCard(
                    context,
                    l10n,
                    state.snapshots[index],
                    canSafeClone: canSafeClone,
                    canRollback: canRollback,
                    canDeleteSnapshot: canDeleteSnapshot,
                  ),
                ),
            ],
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.uiClose),
        ),
      ],
    );
  }
}

