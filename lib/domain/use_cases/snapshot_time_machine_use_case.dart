import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// User-friendly automated snapshot protection presets ("Time Machine").
enum TimeMachinePreset {
  /// No automated periodic snapshots scheduled.
  off,

  /// Daily snapshot at 03:00, kept for 7 days.
  light7Days,

  /// Recommended for families: daily snapshot at 03:00, kept for 14 days.
  daily14Days,

  /// High-frequency protection: hourly (keep 24h) + daily (keep 30 days).
  intensiveHourly,

  /// Custom schedule created externally in TrueNAS WebUI.
  custom,
}

/// Specification for a single TrueNAS `pool.snapshottask.create` schedule.
class ScheduledSnapshotSpec {
  const ScheduledSnapshotSpec({
    required this.lifetimeValue,
    required this.lifetimeUnit,
    required this.schedule,
    required this.plainLabel,
  });

  final int lifetimeValue;
  final String lifetimeUnit;
  final Map<String, dynamic> schedule;
  final String plainLabel;
}

/// Resolved direct & inherited periodic snapshot tasks for a single dataset.
class ResolvedDatasetSnapshotTasks {
  const ResolvedDatasetSnapshotTasks({
    required this.directTasks,
    required this.inheritedTasks,
  });

  final List<SnapshotTaskDto> directTasks;
  final List<SnapshotTaskDto> inheritedTasks;

  List<SnapshotTaskDto> get effectiveTasks => [
        ...directTasks,
        ...inheritedTasks,
      ];

  bool get hasInheritedProtection =>
      inheritedTasks.any((t) => t.enabled);
}

/// Complete Time Machine status for a single dataset.
class SnapshotTimeMachineState {
  const SnapshotTimeMachineState({
    required this.dataset,
    required this.snapshots,
    required this.tasks,
    required this.activePreset,
    this.inheritedTasks = const [],
  });

  final String dataset;
  final List<SnapshotDto> snapshots;

  /// Tasks attached directly to [dataset].
  final List<SnapshotTaskDto> tasks;

  /// Recursive tasks attached to an ancestor/root pool that cover [dataset].
  final List<SnapshotTaskDto> inheritedTasks;

  final TimeMachinePreset activePreset;

  List<SnapshotTaskDto> get effectiveTasks => [
        ...tasks,
        ...inheritedTasks,
      ];

  bool get isProtectedByInheritedPoolTask =>
      inheritedTasks.any((t) => t.enabled);
}

/// Orchestrates ZFS Time Machine snapshots, safe-first clone recovery,
/// retention presets, and strong-warning in-place rollbacks.
class SnapshotTimeMachineUseCase {
  const SnapshotTimeMachineUseCase();

  /// Splits [allTasks] into tasks attached directly to [dataset] and recursive
  /// tasks inherited from an ancestor dataset or root pool (respecting `exclude`).
  ResolvedDatasetSnapshotTasks resolveTasksForDataset({
    required String dataset,
    required List<SnapshotTaskDto> allTasks,
  }) {
    final direct = <SnapshotTaskDto>[];
    final inherited = <SnapshotTaskDto>[];

    for (final task in allTasks) {
      if (task.dataset == dataset) {
        direct.add(task);
        continue;
      }
      if (!task.recursive || !task.enabled || task.dataset.isEmpty) continue;
      if (!dataset.startsWith('${task.dataset}/')) continue;

      final isExcluded = task.exclude.any(
        (ex) => dataset == ex || dataset.startsWith('$ex/'),
      );
      if (!isExcluded) {
        inherited.add(task);
      }
    }

    return ResolvedDatasetSnapshotTasks(
      directTasks: direct,
      inheritedTasks: inherited,
    );
  }

  /// Detects which PoolDeck preset best matches the active TrueNAS tasks
  /// (including inherited recursive parent/pool tasks when provided).
  TimeMachinePreset detectActivePreset(
    List<SnapshotTaskDto> tasks, {
    List<SnapshotTaskDto> inheritedTasks = const [],
  }) {
    final enabledDirect = tasks.where((t) => t.enabled).toList();
    final enabledInherited = inheritedTasks.where((t) => t.enabled).toList();
    if (enabledDirect.isEmpty && enabledInherited.isEmpty) {
      return TimeMachinePreset.off;
    }
    if (enabledDirect.isEmpty && enabledInherited.isNotEmpty) {
      return TimeMachinePreset.custom;
    }
    final enabled = enabledDirect;

    if (enabled.length == 1) {
      final only = enabled.first;
      if (only.lifetimeUnit == 'DAY' && only.lifetimeValue == 7) {
        return TimeMachinePreset.light7Days;
      }
      if (only.lifetimeUnit == 'DAY' && only.lifetimeValue == 14) {
        return TimeMachinePreset.daily14Days;
      }
      return TimeMachinePreset.custom;
    }

    final hasHourly24 = enabled.any(
      (t) => t.lifetimeUnit == 'HOUR' && t.lifetimeValue == 24,
    );
    final hasDaily30 = enabled.any(
      (t) => t.lifetimeUnit == 'DAY' && t.lifetimeValue == 30,
    );
    if (enabled.length == 2 && hasHourly24 && hasDaily30) {
      return TimeMachinePreset.intensiveHourly;
    }

    return TimeMachinePreset.custom;
  }

  /// Returns the scheduled task definitions corresponding to [preset].
  List<ScheduledSnapshotSpec> specsForPreset(TimeMachinePreset preset) {
    switch (preset) {
      case TimeMachinePreset.off:
      case TimeMachinePreset.custom:
        return const [];
      case TimeMachinePreset.light7Days:
        return const [
          ScheduledSnapshotSpec(
            lifetimeValue: 7,
            lifetimeUnit: 'DAY',
            schedule: {
              'minute': '0',
              'hour': '3',
              'dom': '*',
              'month': '*',
              'dow': '*',
            },
            plainLabel: 'Daily at 03:00 (keep 7 days)',
          ),
        ];
      case TimeMachinePreset.daily14Days:
        return const [
          ScheduledSnapshotSpec(
            lifetimeValue: 14,
            lifetimeUnit: 'DAY',
            schedule: {
              'minute': '0',
              'hour': '3',
              'dom': '*',
              'month': '*',
              'dow': '*',
            },
            plainLabel: 'Daily at 03:00 (keep 14 days)',
          ),
        ];
      case TimeMachinePreset.intensiveHourly:
        return const [
          ScheduledSnapshotSpec(
            lifetimeValue: 24,
            lifetimeUnit: 'HOUR',
            schedule: {
              'minute': '0',
              'hour': '*',
              'dom': '*',
              'month': '*',
              'dow': '*',
            },
            plainLabel: 'Every hour (keep 24 hours)',
          ),
          ScheduledSnapshotSpec(
            lifetimeValue: 30,
            lifetimeUnit: 'DAY',
            schedule: {
              'minute': '0',
              'hour': '3',
              'dom': '*',
              'month': '*',
              'dow': '*',
            },
            plainLabel: 'Daily at 03:00 (keep 30 days)',
          ),
        ];
    }
  }

  String generateManualSnapshotName({String? label, DateTime? now}) {
    final ts = _timestampCompact(now ?? DateTime.now());
    final cleanLabel = (label ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    if (cleanLabel.isEmpty) {
      return 'manual-$ts';
    }
    final shortened =
        cleanLabel.length > 24 ? cleanLabel.substring(0, 24) : cleanLabel;
    return 'manual-$shortened-$ts';
  }

  /// Computes a clean sibling ZFS dataset name for Safe Clone Recovery,
  /// e.g. `tank/photos` -> `tank/photos-restore-20261208-140512`.
  String generateSafeCloneDatasetName(SnapshotDto snapshot, {DateTime? now}) {
    final ts = _timestampCompact(now ?? DateTime.now());
    final segments = snapshot.dataset.split('/');
    final pool = segments.first;
    final leaf = segments.length > 1 ? segments.last : 'data';
    final cleanLeaf = leaf
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '')
        .trim();
    final safeLeaf = cleanLeaf.isEmpty ? 'space' : cleanLeaf;
    return '$pool/$safeLeaf$kPoolDeckRestoreCloneMarker$ts';
  }

  /// Generates a friendly temporary SMB share name for a cloned recovery space.
  String generateRecoveryShareName(String targetDataset) {
    final leaf = targetDataset.split('/').last;
    return leaf.length > 32 ? leaf.substring(0, 32) : leaf;
  }

  ExecutionPlan buildDeleteSnapshotPlan(SnapshotDto snapshot) {
    return ExecutionPlan(
      title: 'Delete Snapshot "${snapshot.snapshotName}"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeleteSnapTitle,
        {'p0': snapshot.snapshotName},
      ),
      summary:
          'Permanently deletes historical snapshot "${snapshot.id}". Current live files are unaffected.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeleteSnapSummary,
        {'p0': snapshot.id},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete ZFS snapshot "${snapshot.id}"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanDeleteSnapStep,
            {'p0': snapshot.id},
          ),
          rpcMethod: 'pool.snapshot.delete',
          rpcParamsPreview: [snapshot.id],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'Deleting a historical snapshot cannot be undone. Current live files remain untouched.',
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanDeleteSnapWarn),
      ],
    );
  }

  ExecutionPlan buildManualSnapshotPlan({
    required String dataset,
    required String snapshotName,
  }) {
    return ExecutionPlan(
      title: 'Take Instant Snapshot ($dataset)',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanTakeSnapTitle,
        {'p0': dataset},
      ),
      summary:
          'Capture a zero-copy point-in-time safety snapshot right now. Instant and uses almost zero space until files change.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanTakeSnapSummary,
        {'p0': dataset},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Create ZFS snapshot "$dataset@$snapshotName"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanTakeSnapStep,
            {'p0': '$dataset@$snapshotName'},
          ),
          rpcMethod: 'pool.snapshot.create',
          rpcParamsPreview: [
            {
              'dataset': dataset,
              'name': snapshotName,
              'recursive': false,
            },
          ],
          isDestructive: false,
        ),
      ],
    );
  }

  ExecutionPlan buildApplyPresetPlan({
    required String dataset,
    required TimeMachinePreset preset,
    required List<SnapshotTaskDto> existingTasks,
  }) {
    final steps = <ExecutionStep>[];
    for (final existing in existingTasks) {
      steps.add(
        ExecutionStep(
          plainTitle:
              'Remove previous schedule (#${existing.id}: ${existing.lifetimeValue} ${existing.lifetimeUnit})',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanTimeMachineOffStep,
            {'p0': dataset},
          ),
          rpcMethod: 'pool.snapshottask.delete',
          rpcParamsPreview: [existing.id],
          isDestructive: false,
        ),
      );
    }

    final specs = specsForPreset(preset);
    for (final spec in specs) {
      steps.add(
        ExecutionStep(
          plainTitle: 'Schedule Time Machine: ${spec.plainLabel}',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanTimeMachineOnStep,
            {'p0': '$dataset (${spec.plainLabel})'},
          ),
          rpcMethod: 'pool.snapshottask.create',
          rpcParamsPreview: [
            {
              'dataset': dataset,
              'recursive': true,
              'lifetime_value': spec.lifetimeValue,
              'lifetime_unit': spec.lifetimeUnit,
              'naming_schema': 'auto-%Y-%m-%d_%H-%M',
              'schedule': spec.schedule,
              'enabled': true,
            },
          ],
          isDestructive: false,
        ),
      );
    }

    return ExecutionPlan(
      title: 'Update Time Machine Policy ($dataset)',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanTimeMachinePolicyTitle,
        {'p0': dataset},
      ),
      summary: preset == TimeMachinePreset.off
          ? 'Turn off automatic snapshots for this space. Existing snapshots are kept untouched.'
          : 'Configure TrueNAS automatic ZFS snapshots so deleted or overwritten files can be recovered later.',
      summaryMessage: LocalizedMessage(
        preset == TimeMachinePreset.off
            ? UseCasePlanL10nKey.ucPlanTimeMachineOffSummary
            : UseCasePlanL10nKey.ucPlanTimeMachineOnSummary,
        {'p0': dataset},
      ),
      steps: steps,
      warnings: preset == TimeMachinePreset.off
          ? const [
              'Future accidental deletions will not have automatic recovery points until you re-enable Time Machine.',
            ]
          : const [],
    );
  }

  /// Safe-first recovery plan: clones a snapshot to an isolated temporary
  /// dataset (and optional SMB folder) without overwriting live files.
  ExecutionPlan buildSafeCloneRecoveryPlan({
    required SnapshotDto snapshot,
    required String targetDataset,
    String? recoveryShareName,
  }) {
    final steps = <ExecutionStep>[
      ExecutionStep(
        plainTitle:
            'Clone snapshot to isolated recovery folder "$targetDataset"',
        plainTitleMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanSafeCloneStep,
          {'p0': snapshot.id, 'p1': targetDataset},
        ),
        rpcMethod: 'pool.snapshot.clone',
        rpcParamsPreview: [
          {
            'snapshot': snapshot.id,
            'dataset_dst': targetDataset,
          },
        ],
        isDestructive: false,
      ),
    ];

    if (recoveryShareName != null && recoveryShareName.trim().isNotEmpty) {
      steps.add(
        ExecutionStep(
          plainTitle:
              'Share recovery folder "$recoveryShareName" over SMB so you can browse & copy files back',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanCreateSpaceStepSmb,
            {'p0': recoveryShareName.trim()},
          ),
          rpcMethod: 'sharing.smb.create',
          rpcParamsPreview: [
            {
              'name': recoveryShareName.trim(),
              'path': '/mnt/$targetDataset',
              'comment': '[PoolDeck] Temporary snapshot recovery folder',
              'enabled': true,
            },
          ],
          isDestructive: false,
        ),
      );
    }

    return ExecutionPlan(
      title: 'Safe Clone Recovery (${snapshot.snapshotName})',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanSafeCloneTitle,
        {'p0': snapshot.snapshotName},
      ),
      summary:
          'Recommended & non-destructive: mounts this historical snapshot as a separate temporary folder so you can inspect and copy back only the files you need without overwriting current data.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanSafeCloneSummary,
        {'p0': snapshot.snapshotName},
      ),
      steps: steps,
    );
  }

  /// Destructive in-place rollback plan with explicit data-loss warnings.
  ExecutionPlan buildRollbackPlan({
    required SnapshotDto snapshot,
  }) {
    return ExecutionPlan(
      title: 'In-Place Rollback to "${snapshot.snapshotName}"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRollbackSnapTitle,
        {'p0': snapshot.snapshotName},
      ),
      summary:
          'Rewinds the entire "${snapshot.dataset}" folder back to this exact moment in time.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRollbackSnapSummary,
        {'p0': snapshot.snapshotName},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Rollback dataset "${snapshot.dataset}" to ${snapshot.id}',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanRollbackSnapStep,
            {'p0': snapshot.dataset, 'p1': snapshot.id},
          ),
          rpcMethod: 'pool.snapshot.rollback',
          rpcParamsPreview: [
            snapshot.id,
            {
              'force': true,
              'recursive': false,
              'recursive_clones': false,
            },
          ],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'DESTRUCTIVE ACTION: All files added or edited AFTER this snapshot will be permanently discarded.',
        'Any newer snapshots taken after this point may prevent rollback unless removed first.',
        'Safer alternative: Use "Safe Clone Recovery" to open this snapshot in a side-by-side folder instead.',
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanRollbackSnapWarn),
      ],
    );
  }

  String _timestampCompact(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}${two(dt.month)}${two(dt.day)}-'
        '${two(dt.hour)}${two(dt.minute)}${two(dt.second)}';
  }
}
