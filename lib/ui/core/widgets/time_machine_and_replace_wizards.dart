import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Prominent in-card alert banner for degraded pools with a faulty/missing drive.
/// Displays the drive's model & serial last-6 and launches the 4-Step Replacement
/// Wizard (or opens Native WebUI when the pool is under Read-Only Protection).
class FaultyDriveAlertStrip extends StatelessWidget {
  const FaultyDriveAlertStrip({
    super.key,
    required this.candidate,
  });

  final FaultyDiskCandidate candidate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final danger = context.semanticColors.critical;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: danger.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.disc_full_rounded, color: danger, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.faultyDriveBannerTitle(candidate.poolName),
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: danger,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.faultyDriveBannerBody(
              candidate.displayDeviceName,
              candidate.serialLast6,
              candidate.member.status,
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          if (candidate.poolIsReadOnly)
            OutlinedButton.icon(
              onPressed: () => vm.openNativeWebUi(candidate.nativeWebUiUri),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(l10n.actionOpenNative),
            )
          else
            FilledButton.icon(
              key: Key('replace_faulty_drive_btn_${candidate.poolName}'),
              style: FilledButton.styleFrom(backgroundColor: danger),
              onPressed: () async {
                final replaced = await showPoolDeckActionSheet<bool>(
                  context: context,
                  desktopWidth: 580,
                  builder: (_) =>
                      DiskReplacementWizardDialog(candidate: candidate),
                );
                if (replaced == true && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        l10n.replaceSuccessBanner(candidate.poolName),
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.build_circle_outlined, size: 18),
              label: Text(l10n.faultyDriveReplaceAction),
            ),
        ],
      ),
    );
  }
}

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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
      successMessage: isZh
          ? '已拍下快照「$snapName」'
          : 'Captured snapshot "$snapName"',
    );
  }

  Future<void> _safeClone(SnapshotDto snapshot) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
                  isZh
                      ? '开启后可直接在电脑/手机挂载恢复目录，拷贝误删文件'
                      : 'Expose the cloned recovery folder via SMB to copy files out',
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
          _bannerMessage = isZh
              ? '已删除历史快照「${snapshot.snapshotName}」（当前文件未受影响）。'
              : 'Deleted historical snapshot "${snapshot.snapshotName}" (live files untouched).';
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
                      isZh
                          ? '该数据集处于只读保护状态：你可以随时浏览历史快照并使用「安全克隆恢复」（不影响原目录），快照策略修改与原地回滚已锁定。'
                          : 'This dataset is Read-Only Protected: you can inspect snapshots and run Safe Clone Recovery (non-destructive), while schedule edits and in-place rollback are locked.',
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
                            label: Text(isZh ? '保存策略' : 'Save Policy'),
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
                              Localizations.localeOf(context).languageCode ==
                                      'zh'
                                  ? '${snap.snapshotName}  •  增量占用: ${PoolDeckFormatters.formatBytes(snap.usedBytes)}'
                                  : '${snap.snapshotName}  •  Delta: ${PoolDeckFormatters.formatBytes(snap.usedBytes)}',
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
                                  label: Text(isZh ? '删除快照' : 'Delete'),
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
          child: Text(isZh ? '关闭' : 'Close'),
        ),
      ],
    );
  }
}

/// 4-Step Guided Faulty Disk Replacement Wizard:
/// 1) Identify faulty drive by Model & Serial Last-6
/// 2) Safely offline (automatically skipped if already REMOVED/OFFLINE)
/// 3) Choose compatible spare drive (>= faulty capacity)
/// 4) Dry-Run Preview & Live ZFS Resilver Progress
class DiskReplacementWizardDialog extends StatefulWidget {
  const DiskReplacementWizardDialog({
    super.key,
    required this.candidate,
  });

  final FaultyDiskCandidate candidate;

  @override
  State<DiskReplacementWizardDialog> createState() =>
      _DiskReplacementWizardDialogState();
}

class _DiskReplacementWizardDialogState
    extends State<DiskReplacementWizardDialog> {
  String? _selectedReplacementName;
  bool _offlinedInWizard = false;
  bool _directHotSpareReplace = false;
  bool _busy = false;
  String? _error;

  Future<void> _offlineDrive() async {
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan =
        vm.diskReplacementUseCase.buildOfflineDiskPlan(widget.candidate);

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
      await vm.offlinePoolDisk(
        poolId: widget.candidate.poolId,
        label: widget.candidate.member.guid,
      );
      if (mounted) setState(() => _offlinedInWizard = true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startReplace(DiskDto replacement) async {
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.diskReplacementUseCase.buildReplaceDiskPlan(
      target: widget.candidate,
      replacementDisk: replacement,
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: plan.title,
        progressStream: vm.replacePoolDisk(
          poolId: widget.candidate.poolId,
          label: widget.candidate.member.guid,
          newDiskIdentifier: replacement.replaceIdentifier,
        ),
      ),
    );
    if (ok == true && mounted) {
      await vm.refresh();
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final unusedDisks = vm.snapshot?.unusedDisks ?? const <DiskDto>[];
    final options = vm.diskReplacementUseCase.evaluateReplacementDisks(
      target: widget.candidate,
      unusedDisks: unusedDisks,
    );
    final eligibleOptions = options.where((o) => o.isEligible).toList();

    // Auto-select the best exact-fit eligible spare if user hasn't picked one
    if (_selectedReplacementName == null && eligibleOptions.isNotEmpty) {
      _selectedReplacementName = eligibleOptions.first.disk.name;
    }
    final selectedOption = eligibleOptions
        .where((o) => o.disk.name == _selectedReplacementName)
        .firstOrNull;

    final needsOffline =
        widget.candidate.needsOfflineFirst && !_offlinedInWizard;
    final minSizeLabel = widget.candidate.requiredMinBytes > 0
        ? PoolDeckFormatters.formatBytes(widget.candidate.requiredMinBytes)
        : 'Any';

    return PoolDeckSheetScaffold(
      title: l10n.replaceWizardTitle,
      icon: Icons.build_circle_outlined,
      iconColor: context.semanticColors.critical,
      iconBg: context.semanticColors.criticalContainer,
      onClose: _busy ? null : () => Navigator.of(context).pop(false),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(color: context.semanticColors.critical),
                ),
                const SizedBox(height: 10),
              ],

              // Step 1: Identify Faulty Drive
              Text(
                l10n.replaceStep1Title,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.replaceStep1Body,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.semanticColors.critical.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        context.semanticColors.critical.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${widget.candidate.poolName} • ${widget.candidate.vdevType} • ${widget.candidate.displayDeviceName}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: context.semanticColors.critical
                              .withValues(alpha: 0.16),
                          label: Text(
                            widget.candidate.member.status,
                            style: TextStyle(
                              color: context.semanticColors.critical,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${widget.candidate.displayModel} • $minSizeLabel'
                      '${widget.candidate.displayBus.isNotEmpty ? ' • ${widget.candidate.displayBus}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          '${l10n.replaceSerialLast6Label}: ',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: context.semanticColors.critical,
                            ),
                          ),
                          child: Text(
                            widget.candidate.serialLast6,
                            key: const Key('replace_serial_last6_badge'),
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontFamilyFallback: kPoolDeckMonoFontFallback,
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              letterSpacing: 1.5,
                              color: context.semanticColors.critical,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Step 2: Offline / Physical Swap
              Text(
                l10n.replaceStep2Title,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              if (!needsOffline)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        context.semanticColors.healthy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    l10n.replaceAlreadyOfflineHint(
                      _offlinedInWizard
                          ? 'OFFLINE'
                          : widget.candidate.member.status,
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else ...[
                SegmentedButton<bool>(
                  key: const Key('replace_path_mode_selector'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment<bool>(
                      value: false,
                      label: Text(
                        Localizations.localeOf(context).languageCode == 'zh'
                            ? '拔插原盘位（需先离线）'
                            : 'Swap Same Bay (Offline First)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      label: Text(
                        Localizations.localeOf(context).languageCode == 'zh'
                            ? '用机箱内空闲盘直接替换'
                            : 'Online Replace to Spare Bay',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  selected: {_directHotSpareReplace},
                  onSelectionChanged: (s) =>
                      setState(() => _directHotSpareReplace = s.first),
                ),
                const SizedBox(height: 8),
                if (_directHotSpareReplace)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.semanticColors.healthy
                          .withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? '在线热替换模式：保持原盘在线参与数据重建，完成后会自动下线旧盘，整个过程冗余不断线。'
                          : 'Online replace keeps the aging drive online while resilvering onto the spare bay, preserving redundancy.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                else
                  OutlinedButton.icon(
                    key: const Key('replace_offline_btn'),
                    onPressed:
                        (_busy || vm.isReadOnlySession) ? null : _offlineDrive,
                    icon: const Icon(Icons.power_settings_new_rounded, size: 18),
                    label: Text(l10n.replaceOfflineNowAction),
                  ),
              ],
              const SizedBox(height: 16),

              // Step 3: Select Replacement Drive
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.replaceStep3Title,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : vm.refresh,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(l10n.dashboardRefresh),
                  ),
                ],
              ),
              Text(
                l10n.replaceMinSizeHint(minSizeLabel),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 8),
              if (eligibleOptions.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    l10n.replaceNoEligibleDrives(minSizeLabel),
                    style: TextStyle(color: context.semanticColors.attention),
                  ),
                ),
              for (final opt in options)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    key: Key('replace_candidate_${opt.disk.name}'),
                    enabled: opt.isEligible && !_busy,
                    selected: opt.isEligible &&
                        _selectedReplacementName == opt.disk.name,
                    leading: Icon(
                      opt.isEligible
                          ? (_selectedReplacementName == opt.disk.name
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded)
                          : Icons.block_rounded,
                      color: opt.isEligible
                          ? Theme.of(context).colorScheme.primary
                          : context.semanticColors.critical,
                    ),
                    title: Text(
                      '${opt.disk.name} • ${PoolDeckFormatters.formatBytes(opt.disk.sizeBytes)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      opt.isEligible
                          ? '${opt.disk.model} (${PoolDeckFormatters.shortSerial(opt.disk.serial)})'
                          : (opt.ineligibleReason ?? l10n.replaceIneligibleBadge),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        opt.isEligible
                            ? l10n.replaceEligibleBadge
                            : l10n.replaceIneligibleBadge,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: opt.isEligible
                              ? context.semanticColors.healthy
                              : context.semanticColors.critical,
                        ),
                      ),
                    ),
                    onTap: opt.isEligible && !_busy
                        ? () => setState(
                              () => _selectedReplacementName = opt.disk.name,
                            )
                        : null,
                  ),
                ),

              const SizedBox(height: 10),
              Text(
                l10n.replaceStep4Title,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.semanticColors.cardBorder),
                ),
                child: Text(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '开始重建（Resilver）后，NAS 文件仍可正常读写；大容量硬盘重建通常需要数小时，期间切勿同时拔出其他硬盘，可在顶部「后台任务队列」实时查看进度。'
                      : 'Your files remain accessible during resilvering. Large drives may take several hours — do not pull another drive until rebuild completes. Track progress in the top-bar Jobs Queue.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton.icon(
          key: const Key('replace_start_rebuild_btn'),
          onPressed: (_busy ||
                  selectedOption == null ||
                  vm.isReadOnlySession ||
                  (needsOffline && !_directHotSpareReplace))
              ? null
              : () => _startReplace(selectedOption.disk),
          icon: const Icon(Icons.healing_rounded, size: 18),
          label: Text(l10n.replaceStartAction),
        ),
      ],
    );
  }
}
