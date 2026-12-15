import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
    final plan = vm.planSaveScrubTask(
      existingTaskId: widget.scrubTask?.id,
      spec: spec,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeSaveScrubTask(
        existingTaskId: widget.scrubTask?.id,
        spec: spec,
      ),
      successMessage: AppLocalizations.of(context).opsScrubScheduleForSaved((widget.pool.dto.name).toString()),
    );
    if (ok && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _deleteScrub(BuildContext context, SystemOpsViewModel vm) async {
    final task = widget.scrubTask;
    if (task == null) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteScrubTask(task: task, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeDeleteScrubTask(task.id),
      successMessage: AppLocalizations.of(context).opsRemovedScrubScheduleFor((widget.pool.dto.name).toString()),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planUpdatePoolAutoTrim(
      pool: widget.pool.dto,
      enable: enable,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      riskTier: OperationRiskTier.low,
      action: () => vm.executeUpdatePoolAutoTrim(
        poolId: widget.pool.dto.id,
        enable: enable,
      ),
      successMessage: enable
          ? AppLocalizations.of(context)
              .poolAutoTrimOnToast(widget.pool.dto.name)
          : AppLocalizations.of(context)
              .poolAutoTrimOffToast(widget.pool.dto.name),
    );
    if (ok && mounted) {
      setState(() => _autoTrimOn = enable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SystemOpsViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final media = _inspectPoolMedia();

    return PoolDeckSheetScaffold(
      icon: Icons.build_circle_outlined,
      title: AppLocalizations.of(context).opsPoolMaintenance((widget.pool.dto.name).toString()),
      subtitle: AppLocalizations.of(context).opsScheduledScrubChecksSsdAuto,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),

          // 1. Periodic Scrub Schedule Card
          PoolDeckCollapsibleCard(
            key: const Key('pool_maint_scrub_card'),
            leadingIcon: Icons.health_and_safety_outlined,
            title: AppLocalizations.of(context).opsScheduledIntegrityCheckZfsScrub,
            summaryText: widget.scrubTask != null
                ? '${widget.scrubTask!.scheduleSummary} (${widget.scrubTask!.thresholdDays}d)'
                : (AppLocalizations.of(context).opsNoScheduleConfiguredYet),
            trailingBadge: SoftBadgePill(
              label: widget.scrubTask?.enabled == true
                  ? (AppLocalizations.of(context).auditCheckActivea733)
                  : (AppLocalizations.of(context).opsScrubNotConfigured),
              color: widget.scrubTask?.enabled == true
                  ? colors.healthy
                  : colors.attention,
            ),
            accentColor: widget.scrubTask?.enabled == true
                ? colors.healthy
                : colors.attention,
            initiallyExpanded: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    key: const Key('pool_maint_scrub_enabled_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsEnableScheduledScrub),
                    subtitle: Text(
                      AppLocalizations.of(context).opsAutomaticallyVerifiesChecksumsAndRepairs,
                    ),
                    value: _scrubEnabled,
                    onChanged: vm.isReadOnlySession
                        ? null
                        : (v) => setState(() => _scrubEnabled = v),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      key: const Key('scrub_preset_monthly'),
                      label: Text(AppLocalizations.of(context).opsMonthly1st0300Rec),
                      selected: _presetId == 'monthly',
                      onSelected: vm.isReadOnlySession
                          ? null
                          : (_) => _applyScrubPreset('monthly'),
                    ),
                    ChoiceChip(
                      key: const Key('scrub_preset_biweekly'),
                      label: Text(AppLocalizations.of(context).opsBiWeeklySun0300),
                      selected: _presetId == 'biweekly',
                      onSelected: vm.isReadOnlySession
                          ? null
                          : (_) => _applyScrubPreset('biweekly'),
                    ),
                    ChoiceChip(
                      key: const Key('scrub_preset_weekly'),
                      label: Text(AppLocalizations.of(context).opsWeeklySun0300),
                      selected: _presetId == 'weekly',
                      onSelected: vm.isReadOnlySession
                          ? null
                          : (_) => _applyScrubPreset('weekly'),
                    ),
                    if (prefs.isProMode)
                      ChoiceChip(
                        key: const Key('scrub_preset_custom'),
                        label: Text(AppLocalizations.of(context).opsCustomCron),
                        selected: _presetId == 'custom',
                        onSelected: vm.isReadOnlySession
                            ? null
                            : (_) => setState(() => _presetId = 'custom'),
                      ),
                  ],
                ),
                if (prefs.isProMode || _presetId == 'custom') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _thresholdCtrl,
                          enabled: !vm.isReadOnlySession,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context).opsThresholdDays,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _descCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context).opsDescription255,
                          ),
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
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(labelText: AppLocalizations.of(context).opsMin),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _hourCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(labelText: AppLocalizations.of(context).opsHour),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _domCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(labelText: AppLocalizations.of(context).opsDom61f6),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _dowCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(labelText: AppLocalizations.of(context).opsDowc348),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('pool_maint_scrub_save_btn'),
                      onPressed: (vm.isReadOnlySession || vm.isBusy)
                          ? null
                          : () => _saveScrub(context, vm),
                      icon: const Icon(Icons.save_rounded, size: 18),
                      label: Text(
                        widget.scrubTask == null
                            ? (AppLocalizations.of(context).opsCreateScrubSchedule)
                            : (AppLocalizations.of(context).opsSaveScrubSchedule),
                      ),
                    ),
                    if (widget.scrubTask != null)
                      OutlinedButton.icon(
                        key: const Key('pool_maint_scrub_delete_btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.critical,
                        ),
                        onPressed: (vm.isReadOnlySession || vm.isBusy)
                            ? null
                            : () => _deleteScrub(context, vm),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: Text(AppLocalizations.of(context).opsDeleteSchedule),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. SSD Auto-TRIM Toggle Card
          PoolDeckCollapsibleCard(
            key: const Key('pool_maint_autotrim_card'),
            leadingIcon: Icons.bolt_rounded,
            title: AppLocalizations.of(context).opsSsdAutoTrimZfsAutotrim,
            summaryText: _autoTrimOn
                ? (AppLocalizations.of(context).opsEnabledOnReclaimsFreedSsd)
                : (AppLocalizations.of(context).opsDisabledOff),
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
                      ? (AppLocalizations.of(context).opsAllSsdNvmePoolDetected((media.ssdCount).toString()))
                      : media.allHdd
                          ? (AppLocalizations.of(context).opsAllHddPoolDetectedDrive((media.hddCount).toString()))
                          : (AppLocalizations.of(context).opsManagesSsdTrimNativelyVia),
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
                    title: Text(
                      AppLocalizations.of(context).opsEnablePoolAutoTrimAutotrim,
                    ),
                    value: _autoTrimOn,
                    onChanged: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : (v) => _applyAutoTrim(context, vm, v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Storage Pool Lifecycle Operations (Expand / Attach / ZFS Upgrade / Export)
          PoolLifecycleSectionCard(
            pool: widget.pool.dto,
            allDisks: widget.allDisks,
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).extStDone),
        ),
      ],
    );
  }
}
