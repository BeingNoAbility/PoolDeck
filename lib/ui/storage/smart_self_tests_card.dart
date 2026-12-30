import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/smart_test_models.dart';
import 'package:pooldeck/domain/use_cases/smart_test_schedule_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/storage/scrutiny_fusion_widgets.dart';
import 'package:provider/provider.dart';

/// Collapsible Scheduled S.M.A.R.T. Disk Self-Tests card (Short / Long / Conveyance)
/// mounted on Storage & Bays (`/storage` on Desktop, `/overview` on Mobile).
///
/// Backed 100% by official TrueNAS `cronjob.*` + built-in `smartctl` / `lsblk`
/// so users get first-class SMART scheduling back on TrueNAS 25.10+ with zero
/// OS modification, serial-pinned drive-letter drift immunity, and automatic
/// NVMe skipping for conveyance / HDD-only runs.
class SmartSelfTestsCard extends StatefulWidget {
  const SmartSelfTestsCard({super.key});

  @override
  State<SmartSelfTestsCard> createState() => _SmartSelfTestsCardState();
}

class _SmartSelfTestsCardState extends State<SmartSelfTestsCard> {
  static const _useCase = SmartTestScheduleUseCase();

  Future<void> _runNow(
    NetworkAndAutomationViewModel vm,
    SmartTestTaskDto task,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.runCronJobOp(job: task.cronJob),
      execute: (op) => vm.executeOperation(op),
      successMessage: AppLocalizations.of(context).stgTriggeredNow(
        AppLocalizations.of(context).resolveMessage(task.displayTitleMessage),
      ),
    );
  }

  Future<void> _deleteTask(
    NetworkAndAutomationViewModel vm,
    SmartTestTaskDto task,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.deleteCronJobOp(job: task.cronJob),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage: AppLocalizations.of(context).stgDeletedSMAR(
        AppLocalizations.of(context).resolveMessage(task.displayTitleMessage),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final netAuto = Provider.of<NetworkAndAutomationViewModel?>(context);
    if (netAuto == null) {
      return SessionScopedLoader<NetworkAndAutomationViewModel>(
        isEnabled: false,
        shouldLoad: (v) => !v.automationLoaded && !v.loadingAutomation,
        onLoad: (_, v) => unawaited(v.loadAutomation()),
        child: const SizedBox.shrink(),
      );
    }

    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);

    final tasks = _useCase.extractSmartTasks(netAuto.cronJobs);
    final policy = SessionAccessPolicy.of(context);
    final lockedCreate = compat?.isMethodLocked('cronjob.create') ?? false;
    final lockedUpdate = compat?.isMethodLocked('cronjob.update') ?? false;
    final lockedDelete = compat?.isMethodLocked('cronjob.delete') ?? false;
    final lockedRun = compat?.isMethodLocked('cronjob.run') ?? false;
    final hasAnyLock = lockedCreate || lockedUpdate || lockedDelete || lockedRun;

    return SessionScopedLoader<NetworkAndAutomationViewModel>(
      isEnabled: true,
      shouldLoad: (v) => !v.automationLoaded && !v.loadingAutomation,
      onLoad: (_, v) => unawaited(v.loadAutomation()),
      child: PoolDeckCollapsibleCard(
      headerKey: const Key('smart_self_tests_card_header'),
      title: l10n.stgScheduledSMAR,
      summaryText: tasks.isEmpty
          ? l10n.stgNoSchedulesYetShortLong
          : l10n.stgSMART('${tasks.length}'),
      leadingIcon: Icons.monitor_heart_outlined,
      accentColor: colors.healthy,
      initiallyExpanded: false,
      trailingBadge: SoftBadgePill(
        label: tasks.isEmpty ? l10n.stgNone : l10n.stgActive('${tasks.length}'),
        color: tasks.isEmpty ? colors.attention : colors.healthy,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeaderInfoBox(context, netAuto, policy, lockedCreate),
          if (hasAnyLock)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                l10n.stgNoticeBreakingCronjobSchemaDrift,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (!netAuto.automationLoaded && netAuto.automationError == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (tasks.isEmpty)
            Text(
              l10n.stgRecommendedScheduleAWeeklyShort,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...tasks.map(
              (task) => _buildTaskRow(
                context,
                netAuto,
                task,
                policy: policy,
              ),
            ),
        ],
      ),
      ),
    );
  }

  Widget _buildHeaderInfoBox(
    BuildContext context,
    NetworkAndAutomationViewModel netAuto,
    SessionAccessPolicy policy,
    bool lockedCreate,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final scrutinyVm = Provider.of<ScrutinyViewModel?>(context);
    final canCreateCron = policy.canWrite(const ['cronjob.create']);
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.stgSchedulesShortLongAndConveyance,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.tonalIcon(
                key: const Key('smart_test_add_btn'),
                onPressed: (!canCreateCron || netAuto.isBusy)
                    ? null
                    : () => SmartSelfTestWizardSheet.show(context),
                icon: Icon(
                  lockedCreate ? Icons.lock_outline_rounded : Icons.add_rounded,
                  size: 17,
                ),
                label: Text(lockedCreate ? l10n.stgLockedApiDrift : l10n.stgAddSMAR),
              ),
              OutlinedButton.icon(
                key: const Key('smart_install_scrutiny_btn'),
                onPressed: policy.canWrite(const ['app.create'])
                    ? () => context.go('/apps?tab=marketplace')
                    : null,
                icon: const Icon(Icons.insights_rounded, size: 16),
                label: Text(l10n.stgInstallScrutinyForHistory),
              ),
              if (scrutinyVm != null)
                OutlinedButton.icon(
                  key: const Key('smart_configure_scrutiny_btn'),
                  onPressed: () => ScrutinyEndpointConfigDialog.show(context),
                  icon: const Icon(Icons.link_rounded, size: 16),
                  label: Text(
                    scrutinyVm.isReachable
                        ? l10n.stgScrutinyLinked('${scrutinyVm.trackedDriveCount}')
                        : l10n.stgLinkScrutinyUrl,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTaskRow(
    BuildContext context,
    NetworkAndAutomationViewModel netAuto,
    SmartTestTaskDto task, {
    required SessionAccessPolicy policy,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canRun = policy.canWrite(const ['cronjob.run']);
    final canUpdate = policy.canWrite(const ['cronjob.update']);
    final canDelete = policy.canWrite(const ['cronjob.delete']);
    final modeColor = switch (task.mode) {
      SmartTestMode.short => colors.healthy,
      SmartTestMode.long => theme.colorScheme.primary,
      SmartTestMode.conveyance => colors.attention,
    };
    return PoolDeckCollapsibleRow(
      rowKey: Key('smart_task_row_${task.id}'),
      title: l10n.resolveMessage(task.displayTitleMessage),
      summaryHint:
          '${l10n.resolveMessage(task.schedule.summaryMessage)} · ${l10n.resolveMessage(task.targetSummaryMessage)}',
      statusLabel: l10n.resolveMessage(task.mode.badgeMessage),
      icon: Icons.health_and_safety_outlined,
      accentColor: modeColor,
      dimmed: !task.enabled,
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              SoftBadgePill(
                label: task.enabled ? l10n.opsEnabledStatus : l10n.protPaused,
                color: task.enabled ? colors.healthy : theme.colorScheme.onSurfaceVariant,
              ),
              if (task.isLegacyMigrated)
                SoftBadgePill(label: l10n.stgSystemCronTask, color: colors.neutralBadge),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              task.command,
              style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: Key('smart_task_run_${task.id}'),
                onPressed: (!canRun || netAuto.isBusy)
                    ? null
                    : () => _runNow(netAuto, task),
                icon: const Icon(Icons.play_arrow_rounded, size: 17),
                label: Text(l10n.stgRunNow),
              ),
              OutlinedButton.icon(
                key: Key('smart_task_edit_${task.id}'),
                onPressed: !canUpdate
                    ? null
                    : () => SmartSelfTestWizardSheet.show(context, existing: task),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(l10n.acctEdit),
              ),
              TextButton.icon(
                key: Key('smart_task_delete_${task.id}'),
                style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                onPressed: (!canDelete || netAuto.isBusy)
                    ? null
                    : () => _deleteTask(netAuto, task),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(l10n.acctDeleteAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dual-track Wizard for creating/editing a Scheduled S.M.A.R.T. Self-Test
/// (Short / Long / Conveyance) backed by official TrueNAS `cronjob.*`.
class SmartSelfTestWizardSheet extends StatefulWidget {
  const SmartSelfTestWizardSheet({super.key, this.existing});

  final SmartTestTaskDto? existing;

  static Future<void> show(
    BuildContext context, {
    SmartTestTaskDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => SmartSelfTestWizardSheet(existing: existing),
    );
  }

  @override
  State<SmartSelfTestWizardSheet> createState() =>
      _SmartSelfTestWizardSheetState();
}

class _SmartSelfTestWizardSheetState extends State<SmartSelfTestWizardSheet> {
  static const _useCase = SmartTestScheduleUseCase();
  final _formKey = GlobalKey<FormState>();

  late SmartTestMode _mode;
  late SmartTestTargetScope _scope;
  late Set<String> _selectedSerials;
  late final TextEditingController _labelCtrl;
  late final TextEditingController _minCtrl;
  late final TextEditingController _hourCtrl;
  late final TextEditingController _domCtrl;
  late final TextEditingController _monthCtrl;
  late final TextEditingController _dowCtrl;
  late bool _enabled;
  late bool _hideStdout;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _mode = e?.mode ?? SmartTestMode.short;
    _scope = e?.scope ??
        (_mode == SmartTestMode.conveyance
            ? SmartTestTargetScope.allHddOnly
            : SmartTestTargetScope.allDisks);
    _selectedSerials = Set<String>.from(e?.selectedSerials ?? const []);
    _labelCtrl = TextEditingController(text: e?.customLabel ?? '');
    final sched = e?.schedule ?? _useCase.recommendSchedule(_mode);
    _minCtrl = TextEditingController(text: sched.minute);
    _hourCtrl = TextEditingController(text: sched.hour);
    _domCtrl = TextEditingController(text: sched.dom);
    _monthCtrl = TextEditingController(text: sched.month);
    _dowCtrl = TextEditingController(text: sched.dow);
    _enabled = e?.enabled ?? true;
    _hideStdout = e?.cronJob.stdout ?? true;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _minCtrl.dispose();
    _hourCtrl.dispose();
    _domCtrl.dispose();
    _monthCtrl.dispose();
    _dowCtrl.dispose();
    super.dispose();
  }

  void _selectMode(SmartTestMode next) {
    setState(() {
      _mode = next;
      if (next == SmartTestMode.conveyance &&
          _scope == SmartTestTargetScope.allDisks) {
        _scope = SmartTestTargetScope.allHddOnly;
      }
      if (widget.existing == null) {
        final rec = _useCase.recommendSchedule(next);
        _minCtrl.text = rec.minute;
        _hourCtrl.text = rec.hour;
        _domCtrl.text = rec.dom;
        _monthCtrl.text = rec.month;
        _dowCtrl.text = rec.dow;
      }
    });
  }

  bool _isNvmeDisk(DiskDto d) =>
      d.bus.toUpperCase().contains('NVME') ||
      d.subsystem.toUpperCase().contains('NVME') ||
      d.name.toLowerCase().startsWith('nvme');

  String _previewCommand() {
    try {
      return _useCase.buildSmartctlCommand(
        mode: _mode,
        scope: _scope,
        serials: _selectedSerials.toList(growable: false),
      );
    } catch (e) {
      return '# $e';
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_scope == SmartTestTargetScope.selectedSerials &&
        _selectedSerials.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).stgPleaseSelectAtLeast1,
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final vm = context.read<NetworkAndAutomationViewModel>();
    final schedule = CronScheduleDto(
      minute: _minCtrl.text.trim().isEmpty ? '00' : _minCtrl.text.trim(),
      hour: _hourCtrl.text.trim().isEmpty ? '02' : _hourCtrl.text.trim(),
      dom: _domCtrl.text.trim().isEmpty ? '*' : _domCtrl.text.trim(),
      month: _monthCtrl.text.trim().isEmpty ? '*' : _monthCtrl.text.trim(),
      dow: _dowCtrl.text.trim().isEmpty ? '*' : _dowCtrl.text.trim(),
    );
    final payload = _useCase.buildCronPayload(
      mode: _mode,
      scope: _scope,
      serials: _selectedSerials.toList(growable: false),
      schedule: schedule,
      customLabel: _labelCtrl.text.trim(),
      enabled: _enabled,
      hideStdout: _hideStdout,
    );
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.saveCronJobOp(
        jobId: widget.existing?.id,
        payload: payload,
      ),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage: AppLocalizations.of(context).stgSavedSMAR(
        AppLocalizations.of(context).resolveMessage(_mode.titleMessage),
      ),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final disks =
        context.watch<DashboardViewModel>().snapshot?.physicalDisks ?? const <DiskDto>[];

    final requiredMethods = [
      widget.existing == null ? 'cronjob.create' : 'cronjob.update',
    ];
    final canSaveSmart =
        SessionAccessPolicy.of(context).canWrite(requiredMethods);

    return PoolDeckSheetScaffold(
      title: widget.existing == null ? l10n.stgScheduleSMAR : l10n.stgEditSMAR,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: requiredMethods,
      subtitle: l10n.stgPoweredByOfficialTruenasCron,
      icon: Icons.monitor_heart_outlined,
      iconColor: colors.healthy,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.stgSelfTestMode,
              style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: SmartTestMode.values
                  .map(
                    (m) => ChoiceChip(
                      key: Key('smart_mode_${m.name}'),
                      label: Text(l10n.resolveMessage(m.titleMessage)),
                      selected: _mode == m,
                      onSelected: (_) => _selectMode(m),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _mode == SmartTestMode.conveyance
                    ? colors.attentionContainer
                    : theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                l10n.resolveMessage(_mode.descriptionMessage),
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 14),
            _buildTargetDrivesSection(context, disks),
            const SizedBox(height: 12),
            _buildScheduleAndPreviewSection(context),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton.icon(
          key: const Key('smart_wizard_save_btn'),
          onPressed: (!canSaveSmart || vm.isBusy) ? null : _submit,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(l10n.stgPreviewSaveSchedule),
        ),
      ],
    );
  }

  Widget _buildTargetDrivesSection(BuildContext context, List<DiskDto> disks) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<SmartTestTargetScope>(
          key: const Key('smart_scope_dropdown'),
          initialValue: _scope,
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.stgTargetDrives),
          items: SmartTestTargetScope.values
              .where(
                (s) => !(_mode == SmartTestMode.conveyance && s == SmartTestTargetScope.allDisks),
              )
              .map(
                (s) => DropdownMenuItem<SmartTestTargetScope>(
                  value: s,
                  child: Text(l10n.resolveMessage(s.labelMessage), overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(growable: false),
          onChanged: (v) {
            if (v != null) setState(() => _scope = v);
          },
        ),
        if (_scope == SmartTestTargetScope.selectedSerials) ...[
          const SizedBox(height: 10),
          if (disks.isEmpty)
            Text(l10n.stgNoPhysicalDisksAvailable, style: theme.textTheme.bodySmall)
          else
            ...disks.map((d) {
              final validSerial = SmartTestScheduleUseCase.isValidSerial(d.serial);
              final nvmeBlocked = _mode == SmartTestMode.conveyance && _isNvmeDisk(d);
              final tail = d.serial.length > 6 ? d.serial.substring(d.serial.length - 6) : d.serial;
              return Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: !nvmeBlocked && _selectedSerials.contains(d.serial),
                  onChanged: (!validSerial || nvmeBlocked)
                      ? null
                      : (checked) {
                          setState(() {
                            if (checked == true) {
                              _selectedSerials.add(d.serial);
                            } else {
                              _selectedSerials.remove(d.serial);
                            }
                          });
                        },
                  title: Text(
                    '${d.name} · ${d.model} (${PoolDeckFormatters.formatBytes(d.sizeBytes)})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    nvmeBlocked
                        ? l10n.stgNvmeDoesNotSupportConveyance
                        : 'SN …$tail · ${d.type}${d.pool != null ? " · ${d.pool}" : ""}',
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }

  Widget _buildScheduleAndPreviewSection(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          key: const Key('smart_label_field'),
          controller: _labelCtrl,
          decoration: InputDecoration(
            labelText: l10n.stgCustomLabelOptional,
            hintText: l10n.stgEGWeeklyDataPool,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              label: Text(l10n.stgWeeklySun0200),
              onPressed: () => setState(() {
                _minCtrl.text = '00';
                _hourCtrl.text = '02';
                _domCtrl.text = '*';
                _monthCtrl.text = '*';
                _dowCtrl.text = 'sun';
              }),
            ),
            ActionChip(
              label: Text(l10n.stgMonthly15th0300),
              onPressed: () => setState(() {
                _minCtrl.text = '00';
                _hourCtrl.text = '03';
                _domCtrl.text = '15';
                _monthCtrl.text = '*';
                _dowCtrl.text = '*';
              }),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: TextFormField(controller: _minCtrl, decoration: InputDecoration(labelText: l10n.opsMin))),
            const SizedBox(width: 8),
            Expanded(child: TextFormField(controller: _hourCtrl, decoration: InputDecoration(labelText: l10n.opsHr))),
            const SizedBox(width: 8),
            Expanded(child: TextFormField(controller: _domCtrl, decoration: InputDecoration(labelText: l10n.opsDom))),
            const SizedBox(width: 8),
            Expanded(child: TextFormField(controller: _monthCtrl, decoration: InputDecoration(labelText: l10n.opsMon))),
            const SizedBox(width: 8),
            Expanded(child: TextFormField(controller: _dowCtrl, decoration: InputDecoration(labelText: l10n.opsDow))),
          ],
        ),
        const SizedBox(height: 8),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.stgEnabled),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.stgHideStdoutAvoidMailNoise),
            value: _hideStdout,
            onChanged: (v) => setState(() => _hideStdout = v),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.stgTransparentCommandPreview,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(10),
          ),
          child: SelectableText(
            _previewCommand(),
            key: const Key('smart_command_preview_text'),
            style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
          ),
        ),
      ],
    );
  }
}
