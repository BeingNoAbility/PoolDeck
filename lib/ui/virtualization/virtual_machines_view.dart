import 'dart:async';

import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/virtualization/lxc_containers_section.dart';
import 'package:pooldeck/ui/virtualization/vm_editors.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Unified Virtual Machines (`vm.*` / `vm.device.*`) + Experimental Incus
/// Read-Only Preview (`virt.instance.query`) view mounted at `/apps?tab=vms`.
class VirtualMachinesView extends StatefulWidget {
  const VirtualMachinesView({super.key});

  @override
  State<VirtualMachinesView> createState() => _VirtualMachinesViewState();
}

class _VirtualMachinesViewState extends State<VirtualMachinesView> {
  Future<void> _runPowerAction(
    VirtualMachineDto vm,
    String action, {
    bool force = false,
  }) async {
    final virtVm = context.read<VirtualizationViewModel>();
    final op = virtVm.repository.powerActionOp(
      vm: vm,
      action: action,
      force: force,
    );
    await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: op,
      execute: (o) => virtVm.executeOperation(o, refreshDashboard: true),
      successMessage: AppLocalizations.of(context).virtSentCommandTo((action).toString(), (vm.name).toString()),
    );
  }

  Future<void> _openWebConsole(VirtualMachineDto vm) async {
    final virtVm = context.read<VirtualizationViewModel>();
    final result = await virtVm.fetchDisplayWebUriResult(vm.id);
    if (!mounted) return;
    final url = result.uri;
    if (url == null || url.isEmpty) {
      final reason = result.error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reason != null && reason.isNotEmpty
                ? (AppLocalizations.of(context).virtWebConsoleUnavailableFor((vm.name).toString(), (reason).toString()))
                : (AppLocalizations.of(context).virtNoLiveNovncWebConsole((vm.name).toString())),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // L1 Direct launch: open noVNC/SPICE console through OsBridgeService strict
    // http/https scheme allowlist + MissingPlugin/PlatformException safety.
    final uri = Uri.tryParse(url);
    final launched = uri != null &&
        await context.read<DashboardViewModel>().openNativeWebUi(uri);
    if (!mounted) return;
    final rootNav = Navigator.of(context, rootNavigator: true);
    final screenWidth = MediaQuery.maybeSizeOf(context)?.width;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          launched
              ? (AppLocalizations.of(context).virtOpenedNovncConsoleFor((vm.name).toString()))
              : (AppLocalizations.of(context).virtCouldNotOpenBrowserAutomatically((url).toString())),
        ),
        behavior: SnackBarBehavior.floating,
        width: (screenWidth != null && screenWidth >= 720.0) ? 520.0 : null,
        duration: const Duration(seconds: 4),
        persist: false,
        showCloseIcon: true,
        action: SnackBarAction(
          label: AppLocalizations.of(context).virtCopyUrl,
          onPressed: () {
            if (!rootNav.mounted) return;
            copyToClipboardWithFeedback(rootNav.context, url);
          },
        ),
      ),
    );
  }

  Future<void> _cloneVm(VirtualMachineDto vm) async {
    final virtVm = context.read<VirtualizationViewModel>();
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _CloneVmNameDialog(vmName: vm.name),
    );
    if (newName == null || newName.isEmpty || !mounted) return;

    final op = virtVm.repository.cloneVmOp(vm: vm, newName: newName);
    await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: op,
      execute: (o) => virtVm.executeOperation(o, refreshDashboard: true),
      successMessage: AppLocalizations.of(context).virtClonedVmAs((newName).toString()),
    );
  }

  Future<void> _deleteVm(VirtualMachineDto vm) async {
    final virtVm = context.read<VirtualizationViewModel>();
    var deleteZvols = false;

    // Single combined L3 red Dry-Run confirmation (eliminates double popups).
    await PoolDeckActionRunner.of(context).runStateful<bool>(
      context,
      initiallyExpanded: false,
      confirmationTextTarget: vm.name,
      planBuilder: (_, _) => virtVm.repository
          .deleteVmOp(vm: vm, deleteZvols: deleteZvols)
          .toExecutionPlan(),
      extraOptionsBuilder: (ctx, setDialogState) => Material(
        type: MaterialType.transparency,
        child: CheckboxListTile(
          key: const Key('vm_delete_zvols_checkbox'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          value: deleteZvols,
          onChanged: (v) => setDialogState(() => deleteZvols = v ?? false),
          title: Text(
            AppLocalizations.of(ctx).virtAlsoPermanentlyDestroyAttachedZvol,
            style: TextStyle(
              color: deleteZvols
                  ? Theme.of(ctx).colorScheme.error
                  : Theme.of(ctx).colorScheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ),
      action: () async {
        await virtVm.executeOperation(
          virtVm.repository.deleteVmOp(vm: vm, deleteZvols: deleteZvols),
          refreshDashboard: true,
        );
        return true;
      },
      successMessage:
          AppLocalizations.of(context).virtDeletedVm(vm.name.toString()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = context.watch<VirtualizationViewModel>();
    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    final policy = SessionAccessPolicy.of(context);
    final pageDecision = policy.evaluateWrite(
      requiredMethods: const ['vm.create', 'vm.start', 'vm.update'],
    );
    final vmCreateLocked = compat?.isMethodLocked('vm.create') ?? false;

    return SessionScopedLoader<VirtualizationViewModel>(
      shouldLoad: (v) => !v.loaded && !v.loading,
      onLoad: (_, v) => unawaited(v.loadAll()),
      child: (!vm.loaded && vm.loadError == null)
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              key: const Key('virtual_machines_view'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pageDecision.isLocked)
                  OpsReadOnlyNoticeBanner(decision: pageDecision),
                const ApiCompatLockBanner(domain: 'vms', nativeWebUiPath: '/vm'),
                if (vm.loadError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      color: theme.colorScheme.errorContainer
                          .withValues(alpha: 0.45),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: theme.colorScheme.error,
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(vm.loadError!)),
                            TextButton(
                              onPressed: () => vm.loadAll(force: true),
                              child: Text(AppLocalizations.of(context).opsRetry),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                _buildHostCapabilityStrip(
                  context,
                  vm,
                  policy: policy,
                  vmCreateLocked: vmCreateLocked,
                ),
                if (vm.vms.isEmpty)
                  _buildEmptyVmsCard(context)
                else
                  ...vm.vms
                      .map((item) => _buildVmCard(context, item, vm, policy)),
                if (vm.supportsLxcContainers)
                  const LxcContainersSection()
                else ...[
                  const SizedBox(height: 4),
                  _buildIncusReadOnlyCard(context, vm),
                ],
              ],
            ),
    );
  }

  Widget _buildHostCapabilityStrip(
    BuildContext context,
    VirtualizationViewModel vm, {
    required SessionAccessPolicy policy,
    required bool vmCreateLocked,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canCreateVm = policy.canWrite(const ['vm.create']);
    final caps = vm.capabilities;
    final availGiB = caps.availableMemoryBytes > 0
        ? (caps.availableMemoryBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)
        : '--';
    return Container(
      key: const Key('vm_host_capability_strip'),
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SoftBadgePill(
                label: caps.supportsVirtualization
                    ? l10n.virtKvmReady
                    : l10n.virtKvmUnavailable,
                color: caps.supportsVirtualization
                    ? colors.healthy
                    : colors.attention,
              ),
              SoftBadgePill(
                label: l10n.virtFreeRamGib(availGiB),
                color: theme.colorScheme.primary,
              ),
              SoftBadgePill(
                label: l10n.virtRunning(
                  vm.runningVmCount.toString(),
                  vm.vms.length.toString(),
                ),
                color: vm.runningVmCount > 0
                    ? colors.healthy
                    : theme.colorScheme.onSurfaceVariant,
              ),
              SoftBadgePill(
                label: l10n.vmMaxSupportedVcpus(caps.maxSupportedVcpus.toString()),
                color: theme.colorScheme.secondary,
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('vm_refresh_btn'),
                onPressed: vm.loading ? null : () => vm.loadAll(force: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l10n.actRefresh),
              ),
              FilledButton.icon(
                key: const Key('vm_create_btn'),
                onPressed: !canCreateVm
                    ? null
                    : () => VmCreateWizardSheet.show(context),
                icon: Icon(
                  vmCreateLocked ? Icons.lock_outline_rounded : Icons.add_rounded,
                  size: 18,
                ),
                label: Text(
                  vmCreateLocked ? l10n.stgLockedApiDrift : l10n.virtNewVm,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyVmsCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        children: [
          Icon(
            Icons.computer_rounded,
            size: 36,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.virtNoKvmVirtualMachinesYet,
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.virtDeployHomeAssistantUbuntuWindows,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncusReadOnlyCard(
    BuildContext context,
    VirtualizationViewModel vm,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    return PoolDeckCollapsibleCard(
      headerKey: const Key('incus_ro_card_header'),
      persistKey: 'incus_ro_instances',
      title: l10n.virtIncusInstancesReadOnly,
      summaryText: l10n.virtExperimentalInstanceSStrictlyRead(
        vm.experimentalInstances.length.toString(),
      ),
      leadingIcon: Icons.science_outlined,
      accentColor: theme.colorScheme.tertiary,
      initiallyExpanded: false,
      trailingBadge: SoftBadgePill(
        label: l10n.virtReadOnly,
        color: theme.colorScheme.tertiary,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.virtIncusInstancesOnThisTruenas,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (vm.experimentalInstances.isEmpty)
            Text(
              l10n.virtNoIncusInstancesDetectedOn,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...vm.experimentalInstances.map(
              (inst) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.cardBorder),
                  color: theme.colorScheme.surfaceContainerLowest,
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      inst.type == 'VM'
                          ? Icons.developer_board_rounded
                          : Icons.widgets_outlined,
                      size: 18,
                      color: theme.colorScheme.tertiary,
                    ),
                    Text(
                      inst.name,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    SoftBadgePill(
                      label: inst.type,
                      color: theme.colorScheme.primary,
                    ),
                    SoftBadgePill(
                      label: inst.status,
                      color: inst.status == 'RUNNING'
                          ? colors.healthy
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    if (inst.cpu.isNotEmpty)
                      Text('CPU ${inst.cpu}', style: theme.textTheme.bodySmall),
                    if (inst.memoryBytes > 0)
                      Text(
                        '${(inst.memoryBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GiB',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVmCard(
    BuildContext context,
    VirtualMachineDto item,
    VirtualizationViewModel virtVm,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final canQuickPower = !virtVm.isBusy &&
        policy.canWrite([item.isRunning ? 'vm.stop' : 'vm.start']);
    final statusColor = item.isRunning
        ? colors.healthy
        : (item.hasError ? colors.critical : theme.colorScheme.onSurfaceVariant);
    final memGiB = (item.memoryMiB / 1024).toStringAsFixed(1);
    final statusLabel = switch (item.status) {
      'RUNNING' => AppLocalizations.of(context).auditCheckRunning,
      'STOPPED' => AppLocalizations.of(context).virtStopped,
      'ERROR' => AppLocalizations.of(context).virtError,
      _ => item.status,
    };

    final isTouch = MediaQuery.sizeOf(context).width < 900;
    final quickBtnConstraints = BoxConstraints.tightFor(
      width: isTouch ? 44 : 32,
      height: isTouch ? 44 : 32,
    );
    final quickBtnDensity =
        isTouch ? VisualDensity.standard : VisualDensity.compact;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PoolDeckCollapsibleCard(
        headerKey: Key('vm_card_header_${item.id}'),
        persistKey: 'vm_card_${item.id}',
        title: item.name,
        summaryText:
            '${item.totalLogicalCpus} vCPU · $memGiB GiB · ${item.bootloader}${item.autostart ? (AppLocalizations.of(context).virtAutostart) : ""}',
        leadingIcon: Icons.computer_rounded,
        accentColor: statusColor,
        initiallyExpanded: false,
        trailingBadge: SoftBadgePill(label: statusLabel, color: statusColor),
        inlineHeaderActions: [
          if (item.isRunning && item.hasDisplayDevice)
            IconButton(
              key: Key('vm_quick_console_btn_${item.id}'),
              tooltip: AppLocalizations.of(context).virtWebConsoleNovnc,
              visualDensity: quickBtnDensity,
              padding: EdgeInsets.zero,
              constraints: quickBtnConstraints,
              onPressed: () => _openWebConsole(item),
              icon: Icon(
                Icons.desktop_windows_rounded,
                size: 17,
                color: theme.colorScheme.primary,
              ),
            ),
          IconButton(
            key: Key('vm_quick_power_btn_${item.id}'),
            color: item.isRunning ? colors.attention : colors.healthy,
            tooltip: item.isRunning
                ? (AppLocalizations.of(context).virtShutdown)
                : (AppLocalizations.of(context).virtStart),
            visualDensity: quickBtnDensity,
            padding: EdgeInsets.zero,
            constraints: quickBtnConstraints,
            onPressed: !canQuickPower
                ? null
                : () => _runPowerAction(item, item.isRunning ? 'stop' : 'start'),
            icon: Icon(
              item.isRunning
                  ? Icons.power_settings_new_rounded
                  : Icons.play_arrow_rounded,
              size: 18,
            ),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (item.description.isNotEmpty) ...[
              Text(
                item.description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
            ],
            _buildVmPowerActions(context, item, virtVm, policy, theme),
            const SizedBox(height: 10),
            _buildVmConfigActions(context, item, virtVm, policy, theme),
            if (item.devices.isNotEmpty)
              ..._buildVmAttachedHardware(context, item, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildVmPowerActions(
    BuildContext context,
    VirtualMachineDto item,
    VirtualizationViewModel virtVm,
    SessionAccessPolicy policy,
    ThemeData theme,
  ) {
    final l10n = AppLocalizations.of(context);
    final canStart = !virtVm.isBusy && policy.canWrite(const ['vm.start']);
    final canStop = !virtVm.isBusy && policy.canWrite(const ['vm.stop']);
    final canRestart = !virtVm.isBusy && policy.canWrite(const ['vm.restart']);
    final canPowerOff =
        !virtVm.isBusy && policy.canWrite(const ['vm.poweroff']);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (!item.isRunning)
          FilledButton.icon(
            key: Key('vm_start_btn_${item.id}'),
            onPressed: canStart ? () => _runPowerAction(item, 'start') : null,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(l10n.virtStart),
          ),
        if (item.isRunning) ...[
          FilledButton.tonalIcon(
            key: Key('vm_console_btn_${item.id}'),
            onPressed:
                item.hasDisplayDevice ? () => _openWebConsole(item) : null,
            icon: const Icon(Icons.desktop_windows_rounded, size: 17),
            label: Text(l10n.virtWebConsoleNovnc),
          ),
          OutlinedButton.icon(
            key: Key('vm_stop_btn_${item.id}'),
            onPressed: canStop ? () => _runPowerAction(item, 'stop') : null,
            icon: const Icon(Icons.power_settings_new_rounded, size: 17),
            label: Text(l10n.virtShutdown),
          ),
          OutlinedButton.icon(
            key: Key('vm_restart_btn_${item.id}'),
            onPressed:
                canRestart ? () => _runPowerAction(item, 'restart') : null,
            icon: const Icon(Icons.restart_alt_rounded, size: 17),
            label: Text(l10n.appWizRestart),
          ),
          OutlinedButton.icon(
            key: Key('vm_poweroff_btn_${item.id}'),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            onPressed: canPowerOff
                ? () => _runPowerAction(item, 'poweroff', force: true)
                : null,
            icon: const Icon(Icons.flash_off_rounded, size: 17),
            label: Text(l10n.virtPowerOff),
          ),
        ],
      ],
    );
  }

  Widget _buildVmConfigActions(
    BuildContext context,
    VirtualMachineDto item,
    VirtualizationViewModel virtVm,
    SessionAccessPolicy policy,
    ThemeData theme,
  ) {
    final l10n = AppLocalizations.of(context);
    final canUpdate = policy.canWrite(const ['vm.update']);
    final canClone = !virtVm.isBusy && policy.canWrite(const ['vm.clone']);
    final canDelete = !virtVm.isBusy && policy.canWrite(const ['vm.delete']);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          key: Key('vm_edit_btn_${item.id}'),
          onPressed:
              canUpdate ? () => VmEditSheet.show(context, item) : null,
          icon: const Icon(Icons.tune_rounded, size: 16),
          label: Text(l10n.virtEditConfig),
        ),
        OutlinedButton.icon(
          key: Key('vm_devices_btn_${item.id}'),
          onPressed: () => VmDevicesSheet.show(context, item),
          icon: const Icon(Icons.memory_rounded, size: 16),
          label: Text(l10n.virtDevices(item.devices.length.toString())),
        ),
        OutlinedButton.icon(
          key: Key('vm_clone_btn_${item.id}'),
          onPressed: canClone ? () => _cloneVm(item) : null,
          icon: const Icon(Icons.copy_all_rounded, size: 16),
          label: Text(l10n.opsClone),
        ),
        TextButton.icon(
          key: Key('vm_delete_btn_${item.id}'),
          style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
          onPressed: canDelete ? () => _deleteVm(item) : null,
          icon: const Icon(Icons.delete_outline_rounded, size: 16),
          label: Text(l10n.acctDeleteAction),
        ),
      ],
    );
  }

  List<Widget> _buildVmAttachedHardware(
    BuildContext context,
    VirtualMachineDto item,
    ThemeData theme,
  ) =>
      [
        const Divider(height: 20),
        Text(
          AppLocalizations.of(context).virtAttachedVirtualHardware,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        ...item.devices.map(
          (dev) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                SoftBadgePill(label: dev.dtype, color: theme.colorScheme.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    dev.summaryLine(),
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
}

class _CloneVmNameDialog extends StatefulWidget {
  const _CloneVmNameDialog({required this.vmName});

  final String vmName;

  @override
  State<_CloneVmNameDialog> createState() => _CloneVmNameDialogState();
}

class _CloneVmNameDialogState extends State<_CloneVmNameDialog> {
  late final TextEditingController _nameCtrl =
      TextEditingController(text: '${widget.vmName}_clone');

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        AppLocalizations.of(context).vmPlanCloneVm((widget.vmName).toString()),
      ),
      content: TextField(
        key: const Key('vm_clone_name_field'),
        controller: _nameCtrl,
        autofocus: true,
        onSubmitted: (_) => Navigator.of(context).pop(_nameCtrl.text.trim()),
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).virtNewVmName,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('vm_clone_confirm_btn'),
          onPressed: () => Navigator.of(context).pop(_nameCtrl.text.trim()),
          child: Text(AppLocalizations.of(context).vaultContinue),
        ),
      ],
    );
  }
}
