import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/virtualization/lxc_containers_section.dart';
import 'package:pooldeck/ui/virtualization/vm_editors.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Unified Virtual Machines (`vm.*` / `vm.device.*`) + Experimental Incus
/// Read-Only Preview (`virt.instance.query`) view mounted at `/apps?tab=vms`.
class VirtualMachinesView extends StatefulWidget {
  const VirtualMachinesView({super.key});

  @override
  State<VirtualMachinesView> createState() => _VirtualMachinesViewState();
}

class _VirtualMachinesViewState extends State<VirtualMachinesView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<VirtualizationViewModel>().loadAll();
    });
  }

  Future<void> _runPowerAction(
    VirtualMachineDto vm,
    String action, {
    bool force = false,
  }) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final virtVm = context.read<VirtualizationViewModel>();
    final plan = virtVm.planPowerAction(
      vm: vm,
      action: action,
      force: force,
      isZh: isZh,
    );
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await virtVm.executePowerAction(
          vmId: vm.id,
          action: action,
          force: force,
        );
        if (!ok) {
          throw Exception(virtVm.lastActionError ?? 'Power action failed');
        }
      },
      successMessage: isZh
          ? '已向虚拟机「${vm.name}」发送指令 ($action)'
          : 'Sent "$action" command to "${vm.name}"',
    );
  }

  Future<void> _openWebConsole(VirtualMachineDto vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
                ? (isZh
                    ? '无法打开「${vm.name}」的网页控制台：$reason（请在虚拟机 DISPLAY 设备中开启 Web 接口）'
                    : 'Web console unavailable for "${vm.name}": $reason')
                : (isZh
                    ? '未获取到「${vm.name}」的 noVNC 网页控制台地址（请确认已开机并挂载已启用 Web 的 DISPLAY 设备）。'
                    : 'No live noVNC web console URL available for "${vm.name}".'),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // L1 Direct launch: open noVNC/SPICE console directly without a blocking
    // relay modal; provide quick Copy URL fallback in a floating SnackBar.
    final uri = Uri.tryParse(url);
    final launched = uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          launched
              ? (isZh
                  ? '已拉起「${vm.name}」的 noVNC 网页控制台'
                  : 'Opened noVNC console for "${vm.name}"')
              : (isZh
                  ? '无法自动打开浏览器，可复制地址手动访问：$url'
                  : 'Could not open browser automatically: $url'),
        ),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: isZh ? '复制地址' : 'Copy URL',
          onPressed: () => Clipboard.setData(ClipboardData(text: url)),
        ),
      ),
    );
  }

  Future<void> _cloneVm(VirtualMachineDto vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final virtVm = context.read<VirtualizationViewModel>();
    final nameCtrl = TextEditingController(text: '${vm.name}_clone');
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(isZh ? '克隆虚拟机「${vm.name}」' : 'Clone VM "${vm.name}"'),
        content: TextField(
          key: const Key('vm_clone_name_field'),
          controller: nameCtrl,
          decoration: InputDecoration(
            labelText: isZh ? '新虚拟机名称' : 'New VM Name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            key: const Key('vm_clone_confirm_btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(nameCtrl.text.trim()),
            child: Text(isZh ? '下一步' : 'Continue'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (newName == null || newName.isEmpty || !mounted) return;

    final plan = virtVm.planCloneVm(vm: vm, newName: newName, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await virtVm.cloneVm(vmId: vm.id, newName: newName);
        if (!ok) {
          throw Exception(virtVm.lastActionError ?? 'Clone failed');
        }
      },
      successMessage: isZh
          ? '已克隆虚拟机「$newName」'
          : 'Cloned VM as "$newName"',
    );
  }

  Future<void> _deleteVm(VirtualMachineDto vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final virtVm = context.read<VirtualizationViewModel>();
    var deleteZvols = false;

    // Single combined L3 red Dry-Run confirmation (eliminates double popups).
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final plan = virtVm.planDeleteVm(
            vm: vm,
            deleteZvols: deleteZvols,
            isZh: isZh,
          );
          return DryRunPreviewDialog(
            plan: plan,
            initiallyExpanded: false,
            confirmationTextTarget: vm.name,
            extraOptions: Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                key: const Key('vm_delete_zvols_checkbox'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: deleteZvols,
                onChanged: (v) =>
                    setDialogState(() => deleteZvols = v ?? false),
                title: Text(
                  isZh
                      ? '同时永久销毁关联 ZVOL 虚拟磁盘（默认保留磁盘以防误删）'
                      : 'Also permanently destroy attached ZVOL disks (kept safe by default)',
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
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final ok = await virtVm.deleteVm(
        vmId: vm.id,
        deleteZvols: deleteZvols,
      );
      if (!ok) {
        throw Exception(virtVm.lastActionError ?? 'Delete failed');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh ? '已删除虚拟机「${vm.name}」' : 'Deleted VM "${vm.name}"',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isZh ? '操作未完成：$e' : 'Operation failed: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<VirtualizationViewModel>();
    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    final vmCreateLocked = compat?.isMethodLocked('vm.create') ?? false;

    if (!vm.loaded && vm.loadError == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final caps = vm.capabilities;
    final availGiB = caps.availableMemoryBytes > 0
        ? (caps.availableMemoryBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)
        : '--';

    return Column(
      key: const Key('virtual_machines_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
        const ApiCompatLockBanner(domain: 'vms', nativeWebUiPath: '/vm'),
        if (vm.loadError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: theme.colorScheme.error),
                    const SizedBox(width: 10),
                    Expanded(child: Text(vm.loadError!)),
                    TextButton(
                      onPressed: () => vm.loadAll(force: true),
                      child: Text(isZh ? '重试' : 'Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // 1. Host Virtualization Capabilities Strip
        Container(
          key: const Key('vm_host_capability_strip'),
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: theme.cardTheme.color ?? theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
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
                        ? (isZh ? 'KVM 硬件虚拟化就绪' : 'KVM Ready')
                        : (isZh ? '未检测到硬件虚拟化' : 'KVM Unavailable'),
                    color: caps.supportsVirtualization
                        ? colors.healthy
                        : colors.attention,
                  ),
                  SoftBadgePill(
                    label: isZh
                        ? '可用内存 $availGiB GiB'
                        : 'Free RAM $availGiB GiB',
                    color: theme.colorScheme.primary,
                  ),
                  SoftBadgePill(
                    label: isZh
                        ? '运行中 ${vm.runningVmCount} / ${vm.vms.length}'
                        : 'Running ${vm.runningVmCount} / ${vm.vms.length}',
                    color: vm.runningVmCount > 0
                        ? colors.healthy
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  SoftBadgePill(
                    label: 'Max ${caps.maxSupportedVcpus} vCPU',
                    color: theme.colorScheme.secondary,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  IconButton.outlined(
                    tooltip: isZh ? '刷新虚拟机状态' : 'Refresh VMs',
                    onPressed:
                        vm.loading ? null : () => vm.loadAll(force: true),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                  FilledButton.icon(
                    key: const Key('vm_create_btn'),
                    onPressed: (vm.isReadOnlySession || vmCreateLocked)
                        ? null
                        : () => VmCreateWizardSheet.show(context),
                    icon: Icon(
                      vmCreateLocked
                          ? Icons.lock_outline_rounded
                          : Icons.add_rounded,
                      size: 18,
                    ),
                    label: Text(
                      vmCreateLocked
                          ? (isZh ? '接口变动已锁定' : 'Locked (API Drift)')
                          : (isZh ? '新建虚拟机' : 'New VM'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 2. KVM Virtual Machines List
        if (vm.vms.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: theme.cardTheme.color ?? theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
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
                  isZh ? '当前尚未创建 KVM 虚拟机' : 'No KVM virtual machines yet',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isZh
                      ? '支持 Home Assistant、Ubuntu、Windows 11 与软路由向导一键部署，并内置 noVNC 网页控制台入口。'
                      : 'Deploy Home Assistant, Ubuntu, Windows 11, or OpenWrt with guided presets and noVNC console.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else
          ...vm.vms.map((item) => _buildVmCard(context, item, vm, isZh)),

        // 3. TrueNAS 27.0+ Production LXC Containers OR 25.10 Experimental Incus Read-Only Card
        if (vm.supportsLxcContainers)
          const LxcContainersSection()
        else ...[
          const SizedBox(height: 4),
          PoolDeckCollapsibleCard(
          headerKey: const Key('incus_ro_card_header'),
          persistKey: 'incus_ro_instances',
          title: isZh
              ? 'Incus 实例（只读）'
              : 'Incus Instances (Read-Only)',
          summaryText: isZh
              ? '检测到 ${vm.experimentalInstances.length} 个实验性实例 · 仅记录与只读观测，不执行写入'
              : '${vm.experimentalInstances.length} experimental instance(s) · strictly read-only',
          leadingIcon: Icons.science_outlined,
          accentColor: theme.colorScheme.tertiary,
          initiallyExpanded: false,
          trailingBadge: SoftBadgePill(
            label: isZh ? '只读记录' : 'Read-Only',
            color: theme.colorScheme.tertiary,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isZh
                    ? '当前系统的 Incus 实例处于实验阶段，此处以只读方式展示运行状态。'
                    : 'Incus instances on this TrueNAS host are experimental and shown in read-only mode.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (vm.experimentalInstances.isEmpty)
                Text(
                  isZh
                      ? '当前 NAS 上未发现 Incus 实例。'
                      : 'No Incus instances detected on this NAS.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...vm.experimentalInstances.map(
                  (inst) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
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
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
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
                          Text(
                            'CPU ${inst.cpu}',
                            style: theme.textTheme.bodySmall,
                          ),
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
        ),
        ],
      ],
    );
  }

  Widget _buildVmCard(
    BuildContext context,
    VirtualMachineDto item,
    VirtualizationViewModel virtVm,
    bool isZh,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final statusColor = item.isRunning
        ? colors.healthy
        : (item.hasError ? colors.critical : theme.colorScheme.onSurfaceVariant);
    final memGiB = (item.memoryMiB / 1024).toStringAsFixed(1);
    final statusLabel = switch (item.status) {
      'RUNNING' => isZh ? '运行中' : 'Running',
      'STOPPED' => isZh ? '已关机' : 'Stopped',
      'ERROR' => isZh ? '异常' : 'Error',
      _ => item.status,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PoolDeckCollapsibleCard(
        headerKey: Key('vm_card_header_${item.id}'),
        persistKey: 'vm_card_${item.id}',
        title: item.name,
        summaryText:
            '${item.totalLogicalCpus} vCPU · $memGiB GiB · ${item.bootloader}${item.autostart ? (isZh ? " · 开机自启" : " · Autostart") : ""}',
        leadingIcon: Icons.computer_rounded,
        accentColor: statusColor,
        initiallyExpanded: false,
        trailingBadge: SoftBadgePill(label: statusLabel, color: statusColor),
        inlineHeaderActions: [
          if (item.isRunning && item.hasDisplayDevice)
            IconButton(
              key: Key('vm_quick_console_btn_${item.id}'),
              tooltip: isZh ? '网页控制台 (noVNC)' : 'Web Console (noVNC)',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              onPressed: () => _openWebConsole(item),
              icon: Icon(
                Icons.desktop_windows_rounded,
                size: 17,
                color: theme.colorScheme.primary,
              ),
            ),
          IconButton(
            key: Key('vm_quick_power_btn_${item.id}'),
            tooltip: item.isRunning
                ? (isZh ? '优雅关机' : 'Shutdown')
                : (isZh ? '开机' : 'Start'),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            onPressed: (virtVm.isReadOnlySession || virtVm.isBusy)
                ? null
                : () => _runPowerAction(item, item.isRunning ? 'stop' : 'start'),
            icon: Icon(
              item.isRunning
                  ? Icons.power_settings_new_rounded
                  : Icons.play_arrow_rounded,
              size: 18,
              color: (virtVm.isReadOnlySession || virtVm.isBusy)
                  ? theme.disabledColor
                  : (item.isRunning ? colors.attention : colors.healthy),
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
            // Power & Console Actions
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!item.isRunning)
                  FilledButton.icon(
                    key: Key('vm_start_btn_${item.id}'),
                    onPressed: (virtVm.isReadOnlySession || virtVm.isBusy)
                        ? null
                        : () => _runPowerAction(item, 'start'),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: Text(isZh ? '开机' : 'Start'),
                  ),
                if (item.isRunning) ...[
                  FilledButton.tonalIcon(
                    key: Key('vm_console_btn_${item.id}'),
                    onPressed: item.hasDisplayDevice
                        ? () => _openWebConsole(item)
                        : null,
                    icon: const Icon(Icons.desktop_windows_rounded, size: 17),
                    label: Text(isZh ? '网页控制台 (noVNC)' : 'Web Console (noVNC)'),
                  ),
                  OutlinedButton.icon(
                    key: Key('vm_stop_btn_${item.id}'),
                    onPressed: (virtVm.isReadOnlySession || virtVm.isBusy)
                        ? null
                        : () => _runPowerAction(item, 'stop'),
                    icon: const Icon(Icons.power_settings_new_rounded, size: 17),
                    label: Text(isZh ? '优雅关机' : 'Shutdown'),
                  ),
                  OutlinedButton.icon(
                    key: Key('vm_restart_btn_${item.id}'),
                    onPressed: (virtVm.isReadOnlySession || virtVm.isBusy)
                        ? null
                        : () => _runPowerAction(item, 'restart'),
                    icon: const Icon(Icons.restart_alt_rounded, size: 17),
                    label: Text(isZh ? '重启' : 'Restart'),
                  ),
                  OutlinedButton.icon(
                    key: Key('vm_poweroff_btn_${item.id}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    onPressed: (virtVm.isReadOnlySession || virtVm.isBusy)
                        ? null
                        : () => _runPowerAction(item, 'poweroff', force: true),
                    icon: const Icon(Icons.flash_off_rounded, size: 17),
                    label: Text(isZh ? '强行断电' : 'Power Off'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            // Configuration & Hardware Actions
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: Key('vm_edit_btn_${item.id}'),
                  onPressed: virtVm.isReadOnlySession
                      ? null
                      : () => VmEditSheet.show(context, item),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: Text(isZh ? '编辑配置' : 'Edit'),
                ),
                OutlinedButton.icon(
                  key: Key('vm_devices_btn_${item.id}'),
                  onPressed: () => VmDevicesSheet.show(context, item),
                  icon: const Icon(Icons.memory_rounded, size: 16),
                  label: Text(
                    isZh
                        ? '硬件设备 (${item.devices.length})'
                        : 'Devices (${item.devices.length})',
                  ),
                ),
                OutlinedButton.icon(
                  key: Key('vm_clone_btn_${item.id}'),
                  onPressed: (virtVm.isReadOnlySession || virtVm.isBusy)
                      ? null
                      : () => _cloneVm(item),
                  icon: const Icon(Icons.copy_all_rounded, size: 16),
                  label: Text(isZh ? '克隆' : 'Clone'),
                ),
                TextButton.icon(
                  key: Key('vm_delete_btn_${item.id}'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: (virtVm.isReadOnlySession || virtVm.isBusy)
                      ? null
                      : () => _deleteVm(item),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(isZh ? '删除' : 'Delete'),
                ),
              ],
            ),
            if (item.devices.isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                isZh ? '已挂载虚拟硬件' : 'Attached Virtual Hardware',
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
                      SoftBadgePill(
                        label: dev.dtype,
                        color: theme.colorScheme.secondary,
                      ),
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
            ],
          ],
        ),
      ),
    );
  }
}
