import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/storage/pool_lifecycle_sheets.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Pool Maintenance Sheet:
/// - Scheduled ZFS Scrub CRUD (`pool.scrub.create / update / delete`) with plain presets & pro Cron
/// - SSD Auto-TRIM toggle (`pool.update(id, {'autotrim': 'ON' | 'OFF'})`) with media-type advisor
class PoolMaintenanceSheet extends StatefulWidget {
  const PoolMaintenanceSheet({
    super.key,
    required this.pool,
    required this.allDisks,
    this.scrubTask,
  });

  final PoolSummary pool;
  final List<DiskDto> allDisks;
  final ScrubTaskDto? scrubTask;

  static Future<void> show(
    BuildContext context, {
    required PoolSummary pool,
    required List<DiskDto> allDisks,
    ScrubTaskDto? scrubTask,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => PoolMaintenanceSheet(
        pool: pool,
        allDisks: allDisks,
        scrubTask: scrubTask,
      ),
    );
  }

  @override
  State<PoolMaintenanceSheet> createState() => _PoolMaintenanceSheetState();
}

class _PoolMaintenanceSheetState extends State<PoolMaintenanceSheet> {
  late bool _scrubEnabled;
  late bool _autoTrimOn;
  late String _presetId; // monthly, biweekly, weekly, custom
  late final TextEditingController _thresholdCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _minuteCtrl;
  late final TextEditingController _hourCtrl;
  late final TextEditingController _domCtrl;
  late final TextEditingController _monthCtrl;
  late final TextEditingController _dowCtrl;

  @override
  void initState() {
    super.initState();
    final task = widget.scrubTask;
    _scrubEnabled = task?.enabled ?? true;
    _autoTrimOn = widget.pool.dto.isAutoTrimEnabled;
    _thresholdCtrl = TextEditingController(
      text: (task?.thresholdDays ?? 35).toString(),
    );
    _descCtrl = TextEditingController(
      text: task?.description ?? '',
    );
    _minuteCtrl = TextEditingController(text: task?.scheduleMinute ?? '00');
    _hourCtrl = TextEditingController(text: task?.scheduleHour ?? '03');
    _domCtrl = TextEditingController(text: task?.scheduleDom ?? '1');
    _monthCtrl = TextEditingController(text: task?.scheduleMonth ?? '*');
    _dowCtrl = TextEditingController(text: task?.scheduleDow ?? '*');

    if (task == null) {
      _presetId = 'monthly';
    } else if (task.thresholdDays >= 28 && task.scheduleDom != '*') {
      _presetId = 'monthly';
    } else if (task.thresholdDays == 14) {
      _presetId = 'biweekly';
    } else if (task.thresholdDays == 7) {
      _presetId = 'weekly';
    } else {
      _presetId = 'custom';
    }
  }

  @override
  void dispose() {
    _thresholdCtrl.dispose();
    _descCtrl.dispose();
    _minuteCtrl.dispose();
    _hourCtrl.dispose();
    _domCtrl.dispose();
    _monthCtrl.dispose();
    _dowCtrl.dispose();
    super.dispose();
  }

  void _applyScrubPreset(String preset) {
    setState(() {
      _presetId = preset;
      switch (preset) {
        case 'monthly':
          _thresholdCtrl.text = '35';
          _minuteCtrl.text = '00';
          _hourCtrl.text = '03';
          _domCtrl.text = '1';
          _monthCtrl.text = '*';
          _dowCtrl.text = '*';
        case 'biweekly':
          _thresholdCtrl.text = '14';
          _minuteCtrl.text = '00';
          _hourCtrl.text = '03';
          _domCtrl.text = '*';
          _monthCtrl.text = '*';
          _dowCtrl.text = 'sun';
        case 'weekly':
          _thresholdCtrl.text = '7';
          _minuteCtrl.text = '00';
          _hourCtrl.text = '03';
          _domCtrl.text = '*';
          _monthCtrl.text = '*';
          _dowCtrl.text = 'sun';
      }
    });
  }

  ({bool allSsd, bool allHdd, int ssdCount, int hddCount}) _inspectPoolMedia() {
    final diskByName = {for (final d in widget.allDisks) d.name: d};
    var ssd = 0;
    var hdd = 0;
    for (final m in widget.pool.dto.allDataMembers) {
      final disk = diskByName[m.displayDiskName];
      if (disk == null) continue;
      if (disk.type == 'SSD') {
        ssd++;
      } else if (disk.type == 'HDD') {
        hdd++;
      }
    }
    return (
      allSsd: ssd > 0 && hdd == 0,
      allHdd: hdd > 0 && ssd == 0,
      ssdCount: ssd,
      hddCount: hdd,
    );
  }

  Future<void> _saveScrub(BuildContext context, SystemOpsViewModel vm) async {
    final threshold = int.tryParse(_thresholdCtrl.text.trim()) ?? 35;
    final spec = ScrubScheduleSpec(
      poolId: widget.pool.dto.id,
      poolName: widget.pool.dto.name,
      thresholdDays: threshold.clamp(1, 365),
      enabled: _scrubEnabled,
      minute: _minuteCtrl.text.trim().isEmpty ? '00' : _minuteCtrl.text.trim(),
      hour: _hourCtrl.text.trim().isEmpty ? '03' : _hourCtrl.text.trim(),
      dom: _domCtrl.text.trim().isEmpty ? '*' : _domCtrl.text.trim(),
      month: _monthCtrl.text.trim().isEmpty ? '*' : _monthCtrl.text.trim(),
      dow: _dowCtrl.text.trim().isEmpty ? '*' : _dowCtrl.text.trim(),
      description: _descCtrl.text.trim(),
    );
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.saveScrubTaskOp(
        existingTaskId: widget.scrubTask?.id,
        spec: spec,
      ),
      execute: (op) => vm.executeOperation(op, refreshDashboard: true),
      successMessage: AppLocalizations.of(context)
          .opsScrubScheduleForSaved(widget.pool.dto.name),
    );
    if (ok && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _deleteScrub(BuildContext context, SystemOpsViewModel vm) async {
    final task = widget.scrubTask;
    if (task == null) return;
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.deleteScrubTaskOp(task: task),
      execute: (op) => vm.executeOperation(op, refreshDashboard: true),
      successMessage: AppLocalizations.of(context)
          .opsRemovedScrubScheduleFor(widget.pool.dto.name),
    );
    if (ok && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _applyAutoTrim(
    BuildContext context,
    SystemOpsViewModel vm,
    bool enable,
  ) async {
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updatePoolAutoTrimOp(
        pool: widget.pool.dto,
        enable: enable,
      ),
      riskTier: OperationRiskTier.low,
      execute: (op) => vm.executeOperation(op, refreshDashboard: true),
      successMessage: enable
          ? AppLocalizations.of(context).poolAutoTrimOnToast(widget.pool.dto.name)
          : AppLocalizations.of(context).poolAutoTrimOffToast(widget.pool.dto.name),
    );
    if (ok && mounted) {
      setState(() => _autoTrimOn = enable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<SystemOpsViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final media = _inspectPoolMedia();
    final policy = SessionAccessPolicy.of(context);
    final scrubSaveMethod =
        widget.scrubTask == null ? 'pool.scrub.create' : 'pool.scrub.update';
    final canSaveScrub = policy.canWrite([scrubSaveMethod]);
    final canDeleteScrub = policy.canWrite(const ['pool.scrub.delete']);
    final canAutoTrim = policy.canWrite(const ['pool.update']);

    return PoolDeckSheetScaffold(
      icon: Icons.build_circle_outlined,
      title: l10n.opsPoolMaintenance(widget.pool.dto.name),
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods: [scrubSaveMethod, 'pool.update'],
      subtitle: l10n.opsScheduledScrubChecksSsdAuto,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildScrubScheduleCard(
            context,
            l10n,
            vm,
            prefs,
            colors,
            canSaveScrub: canSaveScrub,
            canDeleteScrub: canDeleteScrub,
          ),
          const SizedBox(height: 12),
          _buildAutoTrimCard(
            context,
            l10n,
            vm,
            theme,
            colors,
            media,
            canAutoTrim: canAutoTrim,
          ),
          const SizedBox(height: 12),
          PoolLifecycleSectionCard(
            pool: widget.pool.dto,
            allDisks: widget.allDisks,
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.extStDone),
        ),
      ],
    );
  }

  Widget _buildScrubScheduleCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
    AppPreferencesViewModel prefs,
    PoolDeckSemanticColors colors, {
    required bool canSaveScrub,
    required bool canDeleteScrub,
  }) {
    final enabled = widget.scrubTask?.enabled == true;
    return PoolDeckCollapsibleCard(
      key: const Key('pool_maint_scrub_card'),
      leadingIcon: Icons.health_and_safety_outlined,
      title: l10n.opsScheduledIntegrityCheckZfsScrub,
      summaryText: widget.scrubTask != null
          ? '${widget.scrubTask!.scheduleSummary} (${widget.scrubTask!.thresholdDays}d)'
          : l10n.opsNoScheduleConfiguredYet,
      trailingBadge: SoftBadgePill(
        label: enabled ? l10n.auditCheckStatusActive : l10n.opsScrubNotConfigured,
        color: enabled ? colors.healthy : colors.attention,
      ),
      accentColor: enabled ? colors.healthy : colors.attention,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const Key('pool_maint_scrub_enabled_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.opsEnableScheduledScrub),
              subtitle: Text(l10n.opsAutomaticallyVerifiesChecksumsAndRepairs),
              value: _scrubEnabled,
              onChanged: !canSaveScrub
                  ? null
                  : (v) => setState(() => _scrubEnabled = v),
            ),
          ),
          const SizedBox(height: 8),
          _buildScrubPresetChips(l10n, prefs, canSaveScrub: canSaveScrub),
          if (prefs.isProMode || _presetId == 'custom')
            ..._buildScrubCronFields(l10n, canSaveScrub: canSaveScrub),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('pool_maint_scrub_save_btn'),
                onPressed: (!canSaveScrub || vm.isBusy)
                    ? null
                    : () => _saveScrub(context, vm),
                icon: const Icon(Icons.save_rounded, size: 18),
                label: Text(
                  widget.scrubTask == null
                      ? l10n.opsCreateScrubSchedule
                      : l10n.opsSaveScrubSchedule,
                ),
              ),
              if (widget.scrubTask != null)
                OutlinedButton.icon(
                  key: const Key('pool_maint_scrub_delete_btn'),
                  style: OutlinedButton.styleFrom(foregroundColor: colors.critical),
                  onPressed: (!canDeleteScrub || vm.isBusy)
                      ? null
                      : () => _deleteScrub(context, vm),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(l10n.opsDeleteSchedule),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScrubPresetChips(
    AppLocalizations l10n,
    AppPreferencesViewModel prefs, {
    required bool canSaveScrub,
  }) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            key: const Key('scrub_preset_monthly'),
            label: Text(l10n.opsMonthly1st0300Rec),
            selected: _presetId == 'monthly',
            onSelected: !canSaveScrub
                ? null
                : (_) => _applyScrubPreset('monthly'),
          ),
          ChoiceChip(
            key: const Key('scrub_preset_biweekly'),
            label: Text(l10n.opsBiWeeklySun0300),
            selected: _presetId == 'biweekly',
            onSelected: !canSaveScrub
                ? null
                : (_) => _applyScrubPreset('biweekly'),
          ),
          ChoiceChip(
            key: const Key('scrub_preset_weekly'),
            label: Text(l10n.opsWeeklySun0300),
            selected: _presetId == 'weekly',
            onSelected: !canSaveScrub
                ? null
                : (_) => _applyScrubPreset('weekly'),
          ),
          if (prefs.isProMode)
            ChoiceChip(
              key: const Key('scrub_preset_custom'),
              label: Text(l10n.opsCustomCron),
              selected: _presetId == 'custom',
              onSelected: !canSaveScrub
                  ? null
                  : (_) => setState(() => _presetId = 'custom'),
            ),
        ],
      );

  List<Widget> _buildScrubCronFields(
    AppLocalizations l10n, {
    required bool canSaveScrub,
  }) =>
      [
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _thresholdCtrl,
                enabled: canSaveScrub,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.opsThresholdDays),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _descCtrl,
                enabled: canSaveScrub,
                decoration: InputDecoration(labelText: l10n.opsDescriptionNote),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _minuteCtrl,
                enabled: canSaveScrub,
                decoration: InputDecoration(labelText: l10n.opsMin),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _hourCtrl,
                enabled: canSaveScrub,
                decoration: InputDecoration(labelText: l10n.opsHour),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _domCtrl,
                enabled: canSaveScrub,
                decoration: InputDecoration(labelText: l10n.opsDomShort),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _dowCtrl,
                enabled: canSaveScrub,
                decoration: InputDecoration(labelText: l10n.opsDowShort),
              ),
            ),
          ],
        ),
      ];

  Widget _buildAutoTrimCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    ({bool allSsd, bool allHdd, int ssdCount, int hddCount}) media, {
    required bool canAutoTrim,
  }) {
    return PoolDeckCollapsibleCard(
      key: const Key('pool_maint_autotrim_card'),
      leadingIcon: Icons.bolt_rounded,
      title: l10n.opsSsdAutoTrimZfsAutotrim,
      summaryText: _autoTrimOn
          ? l10n.opsEnabledOnReclaimsFreedSsd
          : l10n.opsDisabledOff,
      trailingBadge: SoftBadgePill(
        label: _autoTrimOn ? 'ON' : 'OFF',
        color: _autoTrimOn ? colors.healthy : theme.colorScheme.primary,
      ),
      accentColor: _autoTrimOn ? colors.healthy : theme.colorScheme.primary,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            media.allSsd
                ? l10n.opsAllSsdNvmePoolDetected(media.ssdCount.toString())
                : media.allHdd
                    ? l10n.opsAllHddPoolDetectedDrive(media.hddCount.toString())
                    : l10n.opsManagesSsdTrimNativelyVia,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const Key('pool_maint_autotrim_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.opsEnablePoolAutoTrimAutotrim),
              value: _autoTrimOn,
              onChanged: (!canAutoTrim || vm.isBusy)
                  ? null
                  : (v) => _applyAutoTrim(context, vm, v),
            ),
          ),
        ],
      ),
    );
  }
}
