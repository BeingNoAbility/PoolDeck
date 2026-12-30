import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// TrueNAS 27.0+ production LXC System Containers management section
/// (`container.*` / `lxc.*`) mounted inside [VirtualMachinesView].
///
/// Renders [SizedBox.shrink] on TrueNAS 25.10 (where the read-only
/// Incus preview card stays active instead).
class LxcContainersSection extends StatelessWidget {
  const LxcContainersSection({super.key});

  Future<void> _startContainer(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c,
  ) =>
      PoolDeckActionRunner.of(context).runOperationAction(
        context,
        operation: vm.repository.startContainerOp(container: c),
        execute: vm.executeOperation,
        successMessage: AppLocalizations.of(context).virtStartedLxcContainer((c.name).toString()),
      );

  Future<void> _stopContainer(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c, {
    bool force = false,
  }) =>
      PoolDeckActionRunner.of(context).runOperationAction(
        context,
        operation: vm.repository.stopContainerOp(container: c, force: force),
        execute: vm.executeOperation,
        successMessage: AppLocalizations.of(context).virtStoppedLxcContainer((c.name).toString()),
      );

  Future<void> _deleteContainer(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c,
  ) async {
    var force = c.isRunning;
    var recursive = false;

    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final l10n = AppLocalizations.of(ctx);
          return AlertDialog(
            key: const Key('lxc_delete_options_dialog'),
            title: Text(l10n.vmPlanDeleteLxcContainer((c.name).toString())),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.virtSafeDefaultKeepsRecursiveFalse),
                  const SizedBox(height: 10),
                  Material(
                    type: MaterialType.transparency,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CheckboxListTile(
                          key: const Key('lxc_delete_force_checkbox'),
                          contentPadding: EdgeInsets.zero,
                          value: force,
                          onChanged: (v) =>
                              setDialogState(() => force = v ?? false),
                          title: Text(l10n.virtForceStopIfStillRunning),
                        ),
                        CheckboxListTile(
                          key: const Key('lxc_delete_recursive_checkbox'),
                          contentPadding: EdgeInsets.zero,
                          value: recursive,
                          onChanged: (v) =>
                              setDialogState(() => recursive = v ?? false),
                          title: Text(
                            l10n.virtAlsoPermanentlyDestroyChildDatasets,
                            style: TextStyle(
                              color: Theme.of(ctx).colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: Text(l10n.tofuCancel),
              ),
              FilledButton(
                key: const Key('lxc_delete_next_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError,
                ),
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                child: Text(l10n.virtContinue),
              ),
            ],
          );
        },
      ),
    );
    if (proceed != true || !context.mounted) return;

    await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: vm.repository.deleteContainerOp(
        container: c,
        force: force,
        recursive: recursive,
      ),
      execute: vm.executeOperation,
      successMessage: AppLocalizations.of(context).virtDeletedLxcContainer((c.name).toString()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VirtualizationViewModel>();
    if (!vm.supportsLxcContainers) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final canUpdateLxc = policy.canWrite(const ['lxc.update']);
    final containers = vm.lxcContainers;
    final cfg = vm.lxcConfig;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: PoolDeckCollapsibleCard(
        key: const Key('lxc_containers_section'),
        headerKey: const Key('lxc_containers_header'),
        leadingIcon: Icons.widgets_rounded,
        accentColor: colors.neutralBadge,
        title: AppLocalizations.of(context).virtLxcSystemContainers,
        summaryText: cfg?.preferredPool != null
            ? AppLocalizations.of(context).lxcSummaryWithPool(
                '${containers.length}',
                '${vm.runningContainerCount}',
                cfg!.preferredPool!,
              )
            : AppLocalizations.of(context).lxcSummaryBasic(
                '${containers.length}',
                '${vm.runningContainerCount}',
              ),
        trailingBadge: SoftBadgePill(
          label: '${vm.runningContainerCount}/${containers.length}',
          color: vm.runningContainerCount > 0
              ? colors.healthy
              : theme.colorScheme.primary,
        ),
        initiallyExpanded: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('lxc_global_config_btn'),
                  onPressed: (!canUpdateLxc || cfg == null)
                      ? null
                      : () => LxcGlobalConfigSheet.show(
                            context,
                            initial: cfg,
                          ),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).virtGlobalLxcSettings),
                ),
                OutlinedButton.icon(
                  key: const Key('lxc_new_in_webui_btn'),
                  onPressed: () {
                    final dash = Provider.of<DashboardViewModel?>(
                      context,
                      listen: false,
                    );
                    dash?.openNativeWebUi();
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: Text(
                    AppLocalizations.of(context).virtDeployImageInWebui,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (containers.isEmpty)
              Text(
                AppLocalizations.of(context).virtNoLxcSystemContainersOn,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final c in containers)
                _buildContainerTile(context, vm, c, policy),
          ],
        ),
      ),
    );
  }

  Widget _buildContainerTile(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final statusColor = c.isRunning
        ? colors.healthy
        : theme.colorScheme.onSurfaceVariant;
    final memLabel = c.memoryMiB != null
        ? (c.memoryMiB! >= 1024
            ? '${(c.memoryMiB! / 1024).toStringAsFixed(1)} GiB'
            : '${c.memoryMiB} MiB')
        : (AppLocalizations.of(context).virtUnlimitedRam);

    return Container(
      key: Key('lxc_container_card_${c.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.widgets_outlined, size: 18, color: statusColor),
              Text(
                c.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              SoftBadgePill(
                label: c.isRunning
                    ? (AppLocalizations.of(context).auditCheckRunning)
                    : (AppLocalizations.of(context).auditCheckStopped),
                color: statusColor,
              ),
              SoftBadgePill(label: memLabel, color: theme.colorScheme.primary),
              if (c.cpuset != null && c.cpuset!.isNotEmpty)
                SoftBadgePill(
                  label: 'CPU ${c.cpuset}',
                  color: theme.colorScheme.secondary,
                ),
              if (c.autostart)
                SoftBadgePill(
                  label: AppLocalizations.of(context).opsAutostart,
                  color: colors.healthy,
                ),
            ],
          ),
          if (c.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              c.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (c.dataset.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              AppLocalizations.of(context).lxcDatasetLabel(c.dataset),
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: 'monospace',
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (c.devices.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final dev in c.devices)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      dev.summaryLabel(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          _buildContainerActions(context, vm, c, policy, colors),
        ],
      ),
    );
  }

  Widget _buildContainerActions(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c,
    SessionAccessPolicy policy,
    PoolDeckSemanticColors colors,
  ) {
    final l10n = AppLocalizations.of(context);
    final canStart = !vm.isBusy && policy.canWrite(const ['container.start']);
    final canStop = !vm.isBusy && policy.canWrite(const ['container.stop']);
    final canUpdate = !vm.isBusy && policy.canWrite(const ['container.update']);
    final canDelete = !vm.isBusy && policy.canWrite(const ['container.delete']);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        if (!c.isRunning)
          FilledButton.tonalIcon(
            key: Key('lxc_start_btn_${c.id}'),
            onPressed: canStart ? () => _startContainer(context, vm, c) : null,
            icon: const Icon(Icons.play_arrow_rounded, size: 17),
            label: Text(l10n.appsStartAction),
          )
        else ...[
          OutlinedButton.icon(
            key: Key('lxc_stop_btn_${c.id}'),
            onPressed: canStop
                ? () => _stopContainer(context, vm, c, force: false)
                : null,
            icon: const Icon(Icons.stop_rounded, size: 17),
            label: Text(l10n.appsStopAction),
          ),
          OutlinedButton.icon(
            key: Key('lxc_kill_btn_${c.id}'),
            style: OutlinedButton.styleFrom(foregroundColor: colors.critical),
            onPressed: canStop
                ? () => _stopContainer(context, vm, c, force: true)
                : null,
            icon: const Icon(Icons.power_off_rounded, size: 16),
            label: Text(l10n.virtForceKill),
          ),
        ],
        OutlinedButton.icon(
          key: Key('lxc_edit_btn_${c.id}'),
          onPressed: canUpdate
              ? () => LxcContainerEditorSheet.show(context, container: c)
              : null,
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: Text(l10n.virtEdit),
        ),
        OutlinedButton.icon(
          key: Key('lxc_delete_btn_${c.id}'),
          style: OutlinedButton.styleFrom(foregroundColor: colors.critical),
          onPressed: canDelete ? () => _deleteContainer(context, vm, c) : null,
          icon: const Icon(Icons.delete_outline_rounded, size: 16),
          label: Text(l10n.acctDeleteAction),
        ),
      ],
    );
  }
}

/// Resource & Autostart editor sheet for a TrueNAS 27.0+ LXC Container.
class LxcContainerEditorSheet extends StatefulWidget {
  const LxcContainerEditorSheet({super.key, required this.container});
  final LxcContainerDto container;

  static Future<void> show(
    BuildContext context, {
    required LxcContainerDto container,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => LxcContainerEditorSheet(container: container),
    );
  }

  @override
  State<LxcContainerEditorSheet> createState() =>
      _LxcContainerEditorSheetState();
}

class _LxcContainerEditorSheetState extends State<LxcContainerEditorSheet> {
  late final TextEditingController _descCtrl;
  late final TextEditingController _memCtrl;
  late final TextEditingController _cpuCtrl;
  late final TextEditingController _timeoutCtrl;
  late bool _autostart;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _descCtrl = TextEditingController(text: widget.container.description);
    _memCtrl = TextEditingController(
      text: widget.container.memoryMiB?.toString() ?? '',
    );
    _cpuCtrl = TextEditingController(text: widget.container.cpuset ?? '');
    _timeoutCtrl = TextEditingController(
      text: widget.container.shutdownTimeout.toString(),
    );
    _autostart = widget.container.autostart;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _memCtrl.dispose();
    _cpuCtrl.dispose();
    _timeoutCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_submitting) return;
    final memText = _memCtrl.text.trim();
    int? memVal;
    if (memText.isNotEmpty) {
      memVal = int.tryParse(memText);
      if (memVal == null || memVal < 20) {
        setState(
          () => _error = AppLocalizations.of(context).virtMemoryCapMustBeAn,
        );
        return;
      }
    }
    final timeoutVal = int.tryParse(_timeoutCtrl.text.trim());
    if (timeoutVal == null || timeoutVal < 5 || timeoutVal > 300) {
      setState(
        () => _error = AppLocalizations.of(context).virtShutdownTimeoutMustBeBetween,
      );
      return;
    }
    final cpuText = _cpuCtrl.text.trim();
    final payload = <String, dynamic>{
      'description': _descCtrl.text.trim(),
      'memory': memVal,
      'cpuset': cpuText.isEmpty ? null : cpuText,
      'autostart': _autostart,
      'shutdown_timeout': timeoutVal,
    };
    final vm = context.read<VirtualizationViewModel>();
    if (!SessionAccessPolicy.of(context, listen: false)
        .canWrite(const ['container.update'])) {
      return;
    }
    final op = vm.repository.updateContainerOp(
      container: widget.container,
      payload: payload,
    );
    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction(
        context,
        operation: op,
        execute: vm.executeOperation,
        successMessage: AppLocalizations.of(context).virtUpdatedContainer((widget.container.name).toString()),
      );
      if (ok && mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave =
        SessionAccessPolicy.of(context).canWrite(const ['container.update']);
    return PoolDeckSheetScaffold(
      key: const Key('lxc_editor_sheet'),
      title: AppLocalizations.of(context).virtEditLxcContainer((widget.container.name).toString()),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['container.update'],
      icon: Icons.widgets_rounded,
      isBusy: _submitting,
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('lxc_editor_save_btn'),
          onPressed: (_submitting || !canSave) ? null : _save,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('lxc_desc_field'),
            controller: _descCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).virtDescription,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_memory_field'),
            controller: _memCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).virtMemoryLimitMibBlankUnlimited,
              hintText: '2048',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_cpuset_field'),
            controller: _cpuCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).virtCpuSetOptionalEG,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_timeout_field'),
            controller: _timeoutCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).virtShutdownTimeout5300s,
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(AppLocalizations.of(context).virtAutostartOnBoot),
            value: _autostart,
            onChanged: (v) => setState(() => _autostart = v),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Global LXC settings sheet (`lxc.config` / `lxc.update`).
class LxcGlobalConfigSheet extends StatefulWidget {
  const LxcGlobalConfigSheet({super.key, required this.initial});
  final LxcGlobalConfigDto initial;

  static Future<void> show(
    BuildContext context, {
    required LxcGlobalConfigDto initial,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => LxcGlobalConfigSheet(initial: initial),
    );
  }

  @override
  State<LxcGlobalConfigSheet> createState() => _LxcGlobalConfigSheetState();
}

class _LxcGlobalConfigSheetState extends State<LxcGlobalConfigSheet> {
  String? _pool;
  String? _bridge;
  bool _submitting = false;
  late final TextEditingController _v4Ctrl;
  late final TextEditingController _v6Ctrl;

  static String? _normalizeOptional(String? raw) {
    final trimmed = raw?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  String _formatBridgeChoiceLabel(
    BuildContext context,
    VirtualizationViewModel vm,
    String key,
  ) {
    final rawLabel = vm.lxcBridgeChoices[key]?.trim() ?? key;
    if (vm.isAutoLxcBridgeKey(key) || vm.isAutoLxcBridgeKey(rawLabel)) {
      return AppLocalizations.of(context).lxcBridgeAutoLabel;
    }
    return rawLabel.isEmpty ? key : rawLabel;
  }

  @override
  void initState() {
    super.initState();
    _pool = _normalizeOptional(widget.initial.preferredPool);
    _bridge = _normalizeOptional(widget.initial.bridge);
    _v4Ctrl = TextEditingController(text: widget.initial.v4Network);
    _v6Ctrl = TextEditingController(text: widget.initial.v6Network);
  }

  @override
  void dispose() {
    _v4Ctrl.dispose();
    _v6Ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_submitting) return;
    final vm = context.read<VirtualizationViewModel>();
    if (!SessionAccessPolicy.of(context, listen: false)
        .canWrite(const ['lxc.update'])) {
      return;
    }
    final payload = <String, dynamic>{
      'preferred_pool': _normalizeOptional(_pool),
      'bridge': _normalizeOptional(_bridge),
      if (_v4Ctrl.text.trim().isNotEmpty) 'v4_network': _v4Ctrl.text.trim(),
      if (_v6Ctrl.text.trim().isNotEmpty) 'v6_network': _v6Ctrl.text.trim(),
    };
    final op = vm.repository.updateLxcConfigOp(payload: payload);
    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction(
        context,
        operation: op,
        execute: vm.executeOperation,
        successMessage:
            AppLocalizations.of(context).virtUpdatedGlobalLxcSettings,
      );
      if (ok && mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VirtualizationViewModel>();
    final pools = {
      if (_pool != null && _pool!.isNotEmpty) _pool!,
      ...vm.lxcPoolChoices,
    }.toList(growable: false);
    final bridges = {
      if (_bridge != null && _bridge!.isNotEmpty) _bridge!,
      ...vm.lxcBridgeChoices.keys,
    }.toList(growable: false);
    final selectedPool =
        (_pool != null && pools.contains(_pool)) ? _pool : null;
    final selectedBridge =
        (_bridge != null && bridges.contains(_bridge)) ? _bridge : null;

    final canSave =
        SessionAccessPolicy.of(context).canWrite(const ['lxc.update']);
    return PoolDeckSheetScaffold(
      key: const Key('lxc_global_config_sheet'),
      title: AppLocalizations.of(context).virtGlobalLxcSettingsTitle,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['lxc.update'],
      icon: Icons.tune_rounded,
      isBusy: _submitting,
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('lxc_global_config_save_btn'),
          onPressed: (_submitting || !canSave) ? null : _save,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String?>(
            isExpanded: true,
            key: const Key('lxc_pool_dropdown'),
            initialValue: selectedPool,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).virtPreferredPool,
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(AppLocalizations.of(context).virtUnset),
              ),
              for (final p in pools)
                DropdownMenuItem<String?>(value: p, child: Text(p)),
            ],
            onChanged: (v) => setState(() => _pool = _normalizeOptional(v)),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            key: const Key('lxc_bridge_dropdown'),
            initialValue: selectedBridge,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).virtDefaultBridge,
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(AppLocalizations.of(context).virtAutoUnset),
              ),
              for (final b in bridges)
                DropdownMenuItem<String?>(
                  value: b,
                  child: Text(
                    _formatBridgeChoiceLabel(context, vm, b),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _bridge = _normalizeOptional(v)),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_v4_field'),
            controller: _v4Ctrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).virtIpv4BridgeCidr,
              hintText: '10.66.0.1/24',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_v6_field'),
            controller: _v6Ctrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).virtIpv6BridgeCidr,
              hintText: 'fd42:66::1/64',
            ),
          ),
        ],
      ),
    );
  }
}
