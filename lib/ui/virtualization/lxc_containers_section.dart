import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';

/// TrueNAS 27.0+ production LXC System Containers management section
/// (`container.*` / `lxc.*`) mounted inside [VirtualMachinesView].
///
/// Renders [SizedBox.shrink] on TrueNAS 25.04 / 25.10 (where the read-only
/// Incus preview card stays active instead).
class LxcContainersSection extends StatelessWidget {
  const LxcContainersSection({super.key});

  Future<void> _startContainer(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planStartContainer(container: c, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.startContainer(c.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Start container failed');
        }
      },
      successMessage: isZh
          ? '已启动 LXC 容器「${c.name}」'
          : 'Started LXC container "${c.name}"',
    );
  }

  Future<void> _stopContainer(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c, {
    bool force = false,
  }) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planStopContainer(container: c, force: force, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.stopContainer(containerId: c.id, force: force);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Stop container failed');
        }
      },
      successMessage: isZh
          ? '已停止 LXC 容器「${c.name}」'
          : 'Stopped LXC container "${c.name}"',
    );
  }

  Future<void> _deleteContainer(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    var force = c.isRunning;
    var recursive = false;

    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          key: const Key('lxc_delete_options_dialog'),
          title: Text(
            isZh ? '删除 LXC 容器「${c.name}」' : 'Delete LXC Container "${c.name}"',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isZh
                    ? '安全默认关闭递归删除（recursive=false）：若容器根数据集下存在子数据集或快照，服务端将拒绝删除以防误毁数据。'
                    : 'Safe default keeps recursive=false: deletion is refused if child datasets or snapshots exist.',
              ),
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
                      title: Text(
                        isZh
                            ? '若容器仍在运行则先强制停止（force）'
                            : 'Force stop if still running (force)',
                      ),
                    ),
                    CheckboxListTile(
                      key: const Key('lxc_delete_recursive_checkbox'),
                      contentPadding: EdgeInsets.zero,
                      value: recursive,
                      onChanged: (v) =>
                          setDialogState(() => recursive = v ?? false),
                      title: Text(
                        isZh
                            ? '同时永久销毁子数据集、快照与克隆（recursive，不可恢复）'
                            : 'Also permanently destroy child datasets, snapshots & clones (recursive)',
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
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(isZh ? '取消' : 'Cancel'),
            ),
            FilledButton(
              key: const Key('lxc_delete_next_btn'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(isZh ? '继续预览' : 'Continue'),
            ),
          ],
        ),
      ),
    );
    if (proceed != true || !context.mounted) return;

    final plan = vm.planDeleteContainer(
      container: c,
      force: force,
      recursive: recursive,
      isZh: isZh,
    );
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteContainer(
          containerId: c.id,
          force: force,
          recursive: recursive,
        );
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete container failed');
        }
      },
      successMessage: isZh
          ? '已删除 LXC 容器「${c.name}」'
          : 'Deleted LXC container "${c.name}"',
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VirtualizationViewModel>();
    if (!vm.supportsLxcContainers) return const SizedBox.shrink();

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;
    final containers = vm.lxcContainers;
    final cfg = vm.lxcConfig;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: PoolDeckCollapsibleCard(
        key: const Key('lxc_containers_section'),
        headerKey: const Key('lxc_containers_header'),
        leadingIcon: Icons.widgets_rounded,
        accentColor: colors.protected,
        title: isZh ? 'LXC 系统容器 (TrueNAS 27.0+)' : 'LXC System Containers (27.0+)',
        summaryText: isZh
            ? '共 ${containers.length} 个容器 • ${vm.runningContainerCount} 个运行中${cfg?.preferredPool != null ? " • 默认池 ${cfg!.preferredPool}" : ""}'
            : '${containers.length} container(s) • ${vm.runningContainerCount} running${cfg?.preferredPool != null ? " • Pool ${cfg!.preferredPool}" : ""}',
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
                  onPressed: (ro || cfg == null)
                      ? null
                      : () => LxcGlobalConfigSheet.show(
                            context,
                            initial: cfg,
                          ),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: Text(isZh ? '全局 LXC 存储池与网桥设置' : 'Global LXC Settings'),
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
                    isZh ? '前往 WebUI 拉镜像新建' : 'Deploy Image in WebUI',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (containers.isEmpty)
              Text(
                isZh
                    ? '当前 TrueNAS 27.0 上尚无 LXC 系统容器。可点击上方前往原生 WebUI 从镜像库创建后回到此处统一运维。'
                    : 'No LXC system containers on this TrueNAS 27.0 host yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final c in containers)
                _buildContainerTile(context, vm, c, isZh, ro),
          ],
        ),
      ),
    );
  }

  Widget _buildContainerTile(
    BuildContext context,
    VirtualizationViewModel vm,
    LxcContainerDto c,
    bool isZh,
    bool ro,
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
        : (isZh ? '不限内存' : 'Unlimited RAM');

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
                    ? (isZh ? '运行中' : 'Running')
                    : (isZh ? '已停止' : 'Stopped'),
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
                  label: isZh ? '开机自启' : 'Autostart',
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
              'Dataset: ${c.dataset}',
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
                      dev.summaryLabel(isZh: isZh),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (!c.isRunning)
                FilledButton.tonalIcon(
                  key: Key('lxc_start_btn_${c.id}'),
                  onPressed: (ro || vm.isBusy)
                      ? null
                      : () => _startContainer(context, vm, c),
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: Text(isZh ? '启动' : 'Start'),
                )
              else ...[
                OutlinedButton.icon(
                  key: Key('lxc_stop_btn_${c.id}'),
                  onPressed: (ro || vm.isBusy)
                      ? null
                      : () => _stopContainer(context, vm, c, force: false),
                  icon: const Icon(Icons.stop_rounded, size: 17),
                  label: Text(isZh ? '停止' : 'Stop'),
                ),
                OutlinedButton.icon(
                  key: Key('lxc_kill_btn_${c.id}'),
                  onPressed: (ro || vm.isBusy)
                      ? null
                      : () => _stopContainer(context, vm, c, force: true),
                  icon: Icon(
                    Icons.power_off_rounded,
                    size: 16,
                    color: colors.critical,
                  ),
                  label: Text(isZh ? '强杀' : 'Force Kill'),
                ),
              ],
              OutlinedButton.icon(
                key: Key('lxc_edit_btn_${c.id}'),
                onPressed: (ro || vm.isBusy)
                    ? null
                    : () => LxcContainerEditorSheet.show(
                          context,
                          container: c,
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isZh ? '编辑资源' : 'Edit'),
              ),
              OutlinedButton.icon(
                key: Key('lxc_delete_btn_${c.id}'),
                onPressed: (ro || vm.isBusy)
                    ? null
                    : () => _deleteContainer(context, vm, c),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: colors.critical,
                ),
                label: Text(isZh ? '删除' : 'Delete'),
              ),
            ],
          ),
        ],
      ),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final memText = _memCtrl.text.trim();
    int? memVal;
    if (memText.isNotEmpty) {
      memVal = int.tryParse(memText);
      if (memVal == null || memVal < 20) {
        setState(
          () => _error = isZh
              ? '内存上限需为 ≥ 20 的整数（MiB），留空表示不限制'
              : 'Memory cap must be an integer >= 20 MiB (or blank for unlimited)',
        );
        return;
      }
    }
    final timeoutVal = int.tryParse(_timeoutCtrl.text.trim());
    if (timeoutVal == null || timeoutVal < 5 || timeoutVal > 300) {
      setState(
        () => _error = isZh
            ? '关机超时需在 5 ~ 300 秒之间'
            : 'Shutdown timeout must be between 5 and 300 seconds',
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
    final plan = vm.planUpdateContainer(
      container: widget.container,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.updateContainer(
          containerId: widget.container.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Update container failed');
        }
      },
      successMessage: isZh
          ? '已更新容器「${widget.container.name}」配置'
          : 'Updated container "${widget.container.name}"',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return PoolDeckSheetScaffold(
      key: const Key('lxc_editor_sheet'),
      title: isZh
          ? '编辑 LXC 容器 · ${widget.container.name}'
          : 'Edit LXC Container · ${widget.container.name}',
      icon: Icons.widgets_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('lxc_editor_save_btn'),
          onPressed: _save,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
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
              labelText: isZh ? '容器描述' : 'Description',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_memory_field'),
            controller: _memCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: isZh
                  ? '内存硬上限（MiB，留空为不限）'
                  : 'Memory Limit (MiB, blank = unlimited)',
              hintText: '2048',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_cpuset_field'),
            controller: _cpuCtrl,
            decoration: InputDecoration(
              labelText: isZh ? 'CPU 核心绑定（可选，如 0-3）' : 'CPU Set (optional, e.g. 0-3)',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_timeout_field'),
            controller: _timeoutCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: isZh ? '优雅关机超时（5–300 秒）' : 'Shutdown Timeout (5–300s)',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(isZh ? '随宿主机开机自动启动' : 'Autostart on Boot'),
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
  late final TextEditingController _v4Ctrl;
  late final TextEditingController _v6Ctrl;

  @override
  void initState() {
    super.initState();
    _pool = widget.initial.preferredPool;
    _bridge = widget.initial.bridge;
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<VirtualizationViewModel>();
    final payload = <String, dynamic>{
      'preferred_pool': (_pool != null && _pool!.isNotEmpty) ? _pool : null,
      'bridge': (_bridge != null && _bridge!.isNotEmpty) ? _bridge : null,
      if (_v4Ctrl.text.trim().isNotEmpty) 'v4_network': _v4Ctrl.text.trim(),
      if (_v6Ctrl.text.trim().isNotEmpty) 'v6_network': _v6Ctrl.text.trim(),
    };
    final plan = vm.planUpdateLxcConfig(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.updateLxcConfig(payload);
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Update LXC config failed');
        }
      },
      successMessage: isZh ? '已更新全局 LXC 设置' : 'Updated global LXC settings',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<VirtualizationViewModel>();
    final pools = {
      if (_pool != null && _pool!.isNotEmpty) _pool!,
      ...vm.lxcPoolChoices,
    }.toList(growable: false);
    final bridges = {
      if (_bridge != null && _bridge!.isNotEmpty) _bridge!,
      ...vm.lxcBridgeChoices.keys,
    }.toList(growable: false);

    return PoolDeckSheetScaffold(
      key: const Key('lxc_global_config_sheet'),
      title: isZh ? '全局 LXC 容器设置' : 'Global LXC Settings',
      icon: Icons.tune_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('lxc_global_config_save_btn'),
          onPressed: _save,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String?>(
            isExpanded: true,
            key: const Key('lxc_pool_dropdown'),
            initialValue: _pool,
            decoration: InputDecoration(
              labelText: isZh ? '默认容器存储池' : 'Preferred Pool',
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(isZh ? '未指定' : 'Unset'),
              ),
              for (final p in pools)
                DropdownMenuItem<String?>(value: p, child: Text(p)),
            ],
            onChanged: (v) => setState(() => _pool = v),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            key: const Key('lxc_bridge_dropdown'),
            initialValue: _bridge,
            decoration: InputDecoration(
              labelText: isZh ? '默认网络网桥' : 'Default Bridge',
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(isZh ? '自动 / 未指定' : 'Auto / Unset'),
              ),
              for (final b in bridges)
                DropdownMenuItem<String?>(value: b, child: Text(b)),
            ],
            onChanged: (v) => setState(() => _bridge = v),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_v4_field'),
            controller: _v4Ctrl,
            decoration: InputDecoration(
              labelText: isZh ? '默认 IPv4 网桥 CIDR' : 'IPv4 Bridge CIDR',
              hintText: '10.66.0.1/24',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('lxc_v6_field'),
            controller: _v6Ctrl,
            decoration: InputDecoration(
              labelText: isZh ? '默认 IPv6 网桥 CIDR' : 'IPv6 Bridge CIDR',
              hintText: 'fd42:66::1/64',
            ),
          ),
        ],
      ),
    );
  }
}
