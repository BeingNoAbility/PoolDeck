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

/// Pool Maintenance Sheet (Phase 3.1):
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
      successMessage: isZh
          ? '存储池「${widget.pool.dto.name}」的定期 Scrub 计划已保存。'
          : 'Scrub schedule for "${widget.pool.dto.name}" saved.',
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
      successMessage: isZh
          ? '已移除「${widget.pool.dto.name}」的定期 Scrub 计划。'
          : 'Removed scrub schedule for "${widget.pool.dto.name}".',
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
      action: () => vm.executeUpdatePoolAutoTrim(
        poolId: widget.pool.dto.id,
        enable: enable,
      ),
      successMessage: isZh
          ? '已将「${widget.pool.dto.name}」的 SSD Auto-TRIM 设为 ${enable ? '开启' : '关闭'}。'
          : 'Set Auto-TRIM on "${widget.pool.dto.name}" to ${enable ? 'ON' : 'OFF'}.',
    );
    if (ok && mounted) {
      setState(() => _autoTrimOn = enable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final media = _inspectPoolMedia();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.build_circle_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isZh
                      ? '存储池维护：${widget.pool.dto.name}'
                      : 'Pool Maintenance: ${widget.pool.dto.name}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),

          // 1. Periodic Scrub Schedule Card
          PoolDeckCollapsibleCard(
            key: const Key('pool_maint_scrub_card'),
            leadingIcon: Icons.health_and_safety_outlined,
            title: isZh ? '定期深度体检 (ZFS Scrub 计划)' : 'Scheduled Integrity Check (ZFS Scrub)',
            summaryText: widget.scrubTask != null
                ? '${widget.scrubTask!.scheduleSummary} (${widget.scrubTask!.thresholdDays}d)'
                : (isZh ? '尚未配置自动计划' : 'No schedule configured yet'),
            trailingBadge: SoftBadgePill(
              label: widget.scrubTask?.enabled == true
                  ? (isZh ? '已启用' : 'Active')
                  : (isZh ? '未配置' : 'Off'),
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
                    title: Text(isZh ? '启用定时自动体检' : 'Enable Scheduled Scrub'),
                    subtitle: Text(
                      isZh
                          ? '后台自动校验所有数据块完整性，发现静默位翻转立即用冗余副本修复。'
                          : 'Automatically verifies checksums and repairs silent bit-rot using ZFS redundancy.',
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
                      label: Text(isZh ? '每月 1 号 03:00（推荐）' : 'Monthly 1st 03:00 (Rec.)'),
                      selected: _presetId == 'monthly',
                      onSelected: vm.isReadOnlySession
                          ? null
                          : (_) => _applyScrubPreset('monthly'),
                    ),
                    ChoiceChip(
                      key: const Key('scrub_preset_biweekly'),
                      label: Text(isZh ? '每两周周日 03:00' : 'Bi-weekly Sun 03:00'),
                      selected: _presetId == 'biweekly',
                      onSelected: vm.isReadOnlySession
                          ? null
                          : (_) => _applyScrubPreset('biweekly'),
                    ),
                    ChoiceChip(
                      key: const Key('scrub_preset_weekly'),
                      label: Text(isZh ? '每周周日 03:00' : 'Weekly Sun 03:00'),
                      selected: _presetId == 'weekly',
                      onSelected: vm.isReadOnlySession
                          ? null
                          : (_) => _applyScrubPreset('weekly'),
                    ),
                    if (prefs.showTechnicalDetails)
                      ChoiceChip(
                        key: const Key('scrub_preset_custom'),
                        label: Text(isZh ? '自定义 Cron' : 'Custom Cron'),
                        selected: _presetId == 'custom',
                        onSelected: vm.isReadOnlySession
                            ? null
                            : (_) => setState(() => _presetId = 'custom'),
                      ),
                  ],
                ),
                if (prefs.showTechnicalDetails || _presetId == 'custom') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _thresholdCtrl,
                          enabled: !vm.isReadOnlySession,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: isZh ? '最小间隔天数 (Threshold)' : 'Threshold Days',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _descCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(
                            labelText: isZh ? '备注说明' : 'Description',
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
                          decoration: InputDecoration(labelText: isZh ? '分' : 'Min'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _hourCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(labelText: isZh ? '时' : 'Hour'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _domCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(labelText: isZh ? '日' : 'DOM'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _dowCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(labelText: isZh ? '周' : 'DOW'),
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
                            ? (isZh ? '创建定期 Scrub 计划' : 'Create Scrub Schedule')
                            : (isZh ? '保存 Scrub 计划' : 'Save Scrub Schedule'),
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
                        label: Text(isZh ? '删除计划' : 'Delete Schedule'),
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
            title: isZh ? 'SSD 自动优化 (ZFS Auto-TRIM)' : 'SSD Auto-TRIM (ZFS autotrim)',
            summaryText: _autoTrimOn
                ? (isZh ? '已开启 (ON) · 后台自动回收闲置闪存块' : 'Enabled (ON) • Reclaims freed SSD blocks')
                : (isZh ? '已关闭 (OFF)' : 'Disabled (OFF)'),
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
                      ? (isZh
                          ? '检测到此存储池全部为固态硬盘（${media.ssdCount} 块 SSD/NVMe），强烈建议开启 Auto-TRIM 维持长期写入速度与闪存寿命。'
                          : 'All-SSD/NVMe pool detected (${media.ssdCount} drive(s)). Enabling Auto-TRIM is recommended for sustained write speed & wear leveling.')
                      : media.allHdd
                          ? (isZh
                              ? '检测到此存储池为纯机械硬盘（${media.hddCount} 块 HDD）。机械硬盘不支持 TRIM，建议保持关闭。'
                              : 'All-HDD pool detected (${media.hddCount} drive(s)). Spinning HDDs do not benefit from TRIM; keep OFF.')
                          : (isZh
                              ? 'TrueNAS 25.10 通过 ZFS 池属性 autotrim 控制 SSD 块回收（无需单独定时任务）。'
                              : 'TrueNAS 25.10 manages SSD TRIM natively via the ZFS pool autotrim property.'),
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
                      isZh ? '启用存储池自动 TRIM (autotrim=ON)' : 'Enable Pool Auto-TRIM (autotrim=ON)',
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

          // 3. v0.9.0 Storage Pool Lifecycle Operations (Expand / Attach / ZFS Upgrade / Export)
          PoolLifecycleSectionCard(
            pool: widget.pool.dto,
            allDisks: widget.allDisks,
          ),
        ],
      ),
    );
  }
}
