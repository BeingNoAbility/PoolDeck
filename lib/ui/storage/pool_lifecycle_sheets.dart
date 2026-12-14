import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';

/// 1. Import Existing ZFS Pool Wizard (`pool.import_find` + `pool.import_pool`).
class PoolImportWizardSheet extends StatefulWidget {
  const PoolImportWizardSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (_) => const PoolImportWizardSheet(),
    );
  }

  @override
  State<PoolImportWizardSheet> createState() => _PoolImportWizardSheetState();
}

class _PoolImportWizardSheetState extends State<PoolImportWizardSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<SharingAndPoolViewModel>().scanImportablePools();
    });
  }

  Future<void> _importPool(ImportablePoolDto pool) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planImportPool(pool: pool, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final imported = await vm.importPool(pool.guid);
        if (!imported) throw Exception(vm.lastActionError ?? 'Import failed');
      },
      successMessage: isZh
          ? '存储池「${pool.name}」已成功导入上线'
          : 'Pool "${pool.name}" imported online',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SharingAndPoolViewModel>();
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.drive_folder_upload_rounded),
          const SizedBox(width: 8),
          Expanded(
            child: Text(isZh ? '导入已有 ZFS 存储池' : 'Import Existing ZFS Pool'),
          ),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isZh
                    ? '自动扫描本机硬盘中尚未挂载的存量 ZFS 池，按原有结构直接挂载上线，保留已有数据。'
                    : 'Scans attached drives for exported/existing ZFS pools and imports them without erasing data.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              if (vm.loadingImportablePools)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (vm.importablePools.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isZh
                        ? '未扫描到可导入的离线 ZFS 存储池。'
                        : 'No unimported ZFS pools detected on attached drives.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              else
                for (final pool in vm.importablePools)
                  Card(
                    key: Key('importable_pool_card_${pool.name}'),
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      pool.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    SoftBadgePill(
                                      label: pool.status,
                                      color: pool.status == 'ONLINE'
                                          ? colors.healthy
                                          : colors.attention,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'GUID: ${pool.guid}${pool.vdevSummary.isNotEmpty ? " • ${pool.vdevSummary}" : ""}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(fontFamily: 'monospace'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton(
                            key: Key('pool_import_confirm_btn_${pool.name}'),
                            onPressed: ro ? null : () => _importPool(pool),
                            child: Text(isZh ? '导入池' : 'Import'),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: vm.loadingImportablePools ? null : () => vm.scanImportablePools(),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(isZh ? '重新扫描' : 'Rescan'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '关闭' : 'Close'),
        ),
      ],
    );
  }
}

/// 2. Attach Disk to Vdev (Single Stripe → Mirror / Extend Mirror) (`pool.attach`).
class PoolAttachMirrorSheet extends StatefulWidget {
  const PoolAttachMirrorSheet({
    super.key,
    required this.pool,
    required this.allDisks,
  });

  final PoolDto pool;
  final List<DiskDto> allDisks;

  @override
  State<PoolAttachMirrorSheet> createState() => _PoolAttachMirrorSheetState();
}

class _PoolAttachMirrorSheetState extends State<PoolAttachMirrorSheet> {
  VdevTopologyDto? _selectedVdev;
  DiskDto? _selectedDisk;

  List<VdevTopologyDto> get _eligibleVdevs => widget.pool.dataVdevs
      .where(
        (v) =>
            v.guid.isNotEmpty &&
            (v.type == 'STRIPE' || v.type == 'DISK' || v.type == 'MIRROR'),
      )
      .toList();

  int _minMemberBytesForVdev(VdevTopologyDto vdev) {
    final byName = {for (final d in widget.allDisks) d.name: d};
    var minSize = 0;
    for (final name in vdev.diskNames) {
      final sz = byName[name]?.sizeBytes ?? 0;
      if (sz > 0 && (minSize == 0 || sz < minSize)) {
        minSize = sz;
      }
    }
    return minSize;
  }

  @override
  void initState() {
    super.initState();
    final vdevs = _eligibleVdevs;
    if (vdevs.isNotEmpty) {
      _selectedVdev = vdevs.first;
    }
  }

  Future<void> _submit() async {
    final vdev = _selectedVdev;
    final disk = _selectedDisk;
    if (vdev == null || disk == null) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planAttachDiskToVdev(
      pool: widget.pool,
      vdev: vdev,
      newDisk: disk,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final attached = await vm.attachDiskToVdev(
          poolId: widget.pool.id,
          targetVdevGuid: vdev.guid,
          newDiskName: disk.name,
        );
        if (!attached) throw Exception(vm.lastActionError ?? 'Attach failed');
      },
      successMessage: isZh
          ? '已将 ${disk.name} 附加至存储池「${widget.pool.name}」镜像'
          : 'Attached ${disk.name} to pool "${widget.pool.name}" mirror',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final colors = context.semanticColors;
    final vdevs = _eligibleVdevs;
    final unusedDisks = widget.allDisks
        .where((d) => d.pool == null || d.pool!.isEmpty)
        .toList();
    final minRequired =
        _selectedVdev != null ? _minMemberBytesForVdev(_selectedVdev!) : 0;
    final eligibleDisks = unusedDisks
        .where((d) => minRequired == 0 || d.sizeBytes >= minRequired)
        .toList();
    if (_selectedDisk == null ||
        !eligibleDisks.any((d) => d.name == _selectedDisk!.name)) {
      _selectedDisk = eligibleDisks.isNotEmpty ? eligibleDisks.first : null;
    }

    return AlertDialog(
      title: Text(
        isZh
            ? '加盘构建 / 扩展镜像 (${widget.pool.name})'
            : 'Attach Mirror Disk (${widget.pool.name})',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (vdevs.isEmpty)
                Text(
                  isZh
                      ? '当前池的数据 Vdev 为 RAIDZ 架构，不支持通过 pool.attach 转镜像（仅支持单盘 Stripe 或 Mirror 扩展）。'
                      : 'This pool uses RAIDZ vdevs; pool.attach only applies to single-disk Stripe or Mirror vdevs.',
                  style: TextStyle(color: colors.attention, fontSize: 13),
                )
              else ...[
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _selectedVdev?.guid,
                  decoration: InputDecoration(
                    labelText: isZh ? '目标数据 Vdev' : 'Target Data Vdev',
                  ),
                  items: vdevs
                      .map(
                        (v) => DropdownMenuItem(
                          value: v.guid,
                          child: Text(
                            '${v.type} (${v.diskNames.join(", ")})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (guid) {
                    setState(() {
                      _selectedVdev = vdevs.firstWhere((v) => v.guid == guid);
                    });
                  },
                ),
                const SizedBox(height: 12),
                if (eligibleDisks.isEmpty)
                  Text(
                    isZh
                        ? '没有找到容量 >= ${PoolDeckFormatters.formatBytes(minRequired)} 的空闲硬盘。'
                        : 'No unused disk with capacity >= ${PoolDeckFormatters.formatBytes(minRequired)} available.',
                    style: TextStyle(color: colors.critical, fontSize: 13),
                  )
                else
                  DropdownButtonFormField<String>(
                    key: const Key('pool_attach_disk_dropdown'),
                    isExpanded: true,
                    initialValue: _selectedDisk?.name,
                    decoration: InputDecoration(
                      labelText: isZh ? '选择空闲硬盘 (容量已校验达标)' : 'Unused Disk (Capacity Verified)',
                    ),
                    items: eligibleDisks
                        .map(
                          (d) => DropdownMenuItem(
                            value: d.name,
                            child: Text(
                              '${d.name} • ${PoolDeckFormatters.formatBytes(d.sizeBytes)} (${d.model})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (name) {
                      setState(() {
                        _selectedDisk =
                            eligibleDisks.firstWhere((d) => d.name == name);
                      });
                    },
                  ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.critical.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.critical.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    isZh
                        ? '高危提醒：新选中的空闲盘将被彻底格式化清空并同步镜像数据，请确认盘内无未备份文件。'
                        : 'Warning: all existing data on the selected disk will be permanently wiped during mirror attach.',
                    style: TextStyle(color: colors.critical, fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('pool_attach_confirm_btn'),
          onPressed: (_selectedVdev != null && _selectedDisk != null)
              ? _submit
              : null,
          child: Text(isZh ? '预览并加盘镜像' : 'Review & Attach'),
        ),
      ],
    );
  }
}

/// 3. Irreversible ZFS Feature Flags Upgrade Dialog (`pool.upgrade`).
class PoolUpgradeDialog extends StatefulWidget {
  const PoolUpgradeDialog({super.key, required this.pool});

  final PoolDto pool;

  @override
  State<PoolUpgradeDialog> createState() => _PoolUpgradeDialogState();
}

class _PoolUpgradeDialogState extends State<PoolUpgradeDialog> {
  bool _ackIrreversible = false;

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planUpgradePool(pool: widget.pool, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final upgraded = await vm.upgradePool(widget.pool.id);
        if (!upgraded) throw Exception(vm.lastActionError ?? 'Upgrade failed');
      },
      successMessage: isZh
          ? '存储池「${widget.pool.name}」ZFS 特性已升级至最新版'
          : 'ZFS feature flags upgraded on "${widget.pool.name}"',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final colors = context.semanticColors;

    return AlertDialog(
      title: Text(
        isZh
            ? '升级 ZFS 特性版本 (${widget.pool.name})'
            : 'Upgrade ZFS Feature Flags (${widget.pool.name})',
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.critical.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.critical.withValues(alpha: 0.4)),
              ),
              child: Text(
                isZh
                    ? '单向不可逆警示：升级 ZFS 特性标志后，此存储池将无法再被旧版本 TrueNAS、FreeNAS 或较旧的 OpenZFS 系统导入。如近期不打算回滚系统版本，可安全升级。'
                    : 'IRREVERSIBLE ONE-WAY UPGRADE: Once upgraded, older TrueNAS or OpenZFS versions will NOT be able to import this pool.',
                style: TextStyle(
                  color: colors.critical,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                key: const Key('pool_upgrade_ack_checkbox'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  isZh
                      ? '我已了解此操作单向不可逆，且不需要退回旧版 TrueNAS'
                      : 'I understand this upgrade is permanent and one-way',
                  style: const TextStyle(fontSize: 13),
                ),
                value: _ackIrreversible,
                onChanged: (v) => setState(() => _ackIrreversible = v ?? false),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('pool_upgrade_proceed_btn'),
          onPressed: _ackIrreversible ? _submit : null,
          child: Text(isZh ? '预览并升级' : 'Review & Upgrade'),
        ),
      ],
    );
  }
}

/// 4. Safe Export / Disconnect Pool Dialog (`pool.export`, default `destroy: false`).
class PoolExportDialog extends StatefulWidget {
  const PoolExportDialog({super.key, required this.pool});

  final PoolDto pool;

  @override
  State<PoolExportDialog> createState() => _PoolExportDialogState();
}

class _PoolExportDialogState extends State<PoolExportDialog> {
  bool _cascade = true;
  bool _restartServices = false;
  bool _destroy = false;

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planExportPool(
      pool: widget.pool,
      cascade: _cascade,
      restartServices: _restartServices,
      destroy: _destroy,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      confirmationTextTarget: widget.pool.name,
      action: () async {
        final exported = await vm.exportPool(
          poolId: widget.pool.id,
          cascade: _cascade,
          restartServices: _restartServices,
          destroy: _destroy,
        );
        if (!exported) throw Exception(vm.lastActionError ?? 'Export failed');
      },
      successMessage: isZh
          ? (_destroy
              ? '存储池「${widget.pool.name}」已销毁并移除'
              : '存储池「${widget.pool.name}」已安全导出（盘上数据已保留）')
          : (_destroy
              ? 'Pool "${widget.pool.name}" destroyed'
              : 'Pool "${widget.pool.name}" exported safely'),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final colors = context.semanticColors;

    return AlertDialog(
      title: Text(
        isZh
            ? '安全导出 / 断开存储池「${widget.pool.name}」'
            : 'Export / Disconnect Pool "${widget.pool.name}"',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isZh
                    ? '默认安全模式（destroy=false）仅将存储池干净卸载并保留盘上所有数据，方便搬迁硬盘或维护机箱；下一步需输入池名二次确认。'
                    : 'Default safe mode (destroy=false) unmounts the pool cleanly while keeping all data on disk. Pool name confirmation is required in the next step.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '同时清理关联的 SMB/NFS 共享配置 (cascade)' : 'Delete share configs on this pool (cascade)'),
                  value: _cascade,
                  onChanged: (v) => setState(() => _cascade = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '自动重启占用池的后台服务 (restart_services)' : 'Restart services using this pool'),
                  value: _restartServices,
                  onChanged: (v) => setState(() => _restartServices = v),
                ),
              ),
              const Divider(height: 18),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  key: const Key('pool_export_destroy_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    isZh ? '同时永久销毁盘上全部数据 (destroy=true)' : 'Destroy all data on drives (destroy=true)',
                    style: TextStyle(
                      color: colors.critical,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    isZh ? '高危：默认保持关闭！开启后所有数据将无法找回。' : 'DANGER: Keep OFF unless wiping drives permanently.',
                    style: TextStyle(color: colors.critical, fontSize: 11.5),
                  ),
                  value: _destroy,
                  onChanged: (v) => setState(() => _destroy = v),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('pool_export_proceed_btn'),
          style: _destroy
              ? FilledButton.styleFrom(backgroundColor: colors.critical)
              : null,
          onPressed: _submit,
          child: Text(isZh ? '下一步输入池名确认' : 'Next: Confirm Pool Name'),
        ),
      ],
    );
  }
}

/// 5. Embedded Collapsible Pool Lifecycle Card (mounted inside `PoolMaintenanceSheet`).
class PoolLifecycleSectionCard extends StatefulWidget {
  const PoolLifecycleSectionCard({
    super.key,
    required this.pool,
    required this.allDisks,
  });

  final PoolDto pool;
  final List<DiskDto> allDisks;

  @override
  State<PoolLifecycleSectionCard> createState() =>
      _PoolLifecycleSectionCardState();
}

class _PoolLifecycleSectionCardState extends State<PoolLifecycleSectionCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = Provider.of<SharingAndPoolViewModel?>(context, listen: false);
      vm?.checkPoolIsUpgraded(widget.pool.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<SharingAndPoolViewModel?>(context);
    if (vm == null) return const SizedBox.shrink();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;
    final upgraded = vm.isPoolUpgraded(widget.pool.id);

    return PoolDeckCollapsibleCard(
      key: const Key('pool_maint_lifecycle_card'),
      leadingIcon: Icons.published_with_changes_rounded,
      title: isZh ? '存储池生命周期管理' : 'Pool Lifecycle Operations',
      summaryText: isZh
          ? '在线扩容 • 加盘镜像 • ZFS 特性升级 • 安全导出'
          : 'Expand • Attach Mirror • ZFS Upgrade • Safe Export',
      trailingBadge: upgraded == false
          ? SoftBadgePill(
              label: isZh ? '有 ZFS 升级' : 'ZFS Upgrade',
              color: colors.attention,
            )
          : null,
      accentColor: upgraded == false
          ? colors.attention
          : Theme.of(context).colorScheme.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (upgraded == false) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: colors.attention.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.attention.withValues(alpha: 0.35)),
              ),
              child: Text(
                isZh
                    ? '检测到当前存储池支持新的 OpenZFS 特性标志（升级为单向不可逆操作，非必须）。'
                    : 'New OpenZFS feature flags are available for this pool (optional, one-way upgrade).',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const Key('pool_lifecycle_expand_btn'),
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planExpandPool(pool: widget.pool, isZh: isZh),
                          action: () async {
                            final ok = await vm.expandPool(widget.pool.id);
                            if (!ok) {
                              throw Exception(
                                vm.lastActionError ?? 'Expand failed',
                              );
                            }
                          },
                          successMessage: isZh
                              ? '存储池「${widget.pool.name}」在线扩容已完成'
                              : 'Pool "${widget.pool.name}" expanded',
                        ),
                icon: const Icon(Icons.open_in_full_rounded, size: 16),
                label: Text(isZh ? '在线扩容 (Expand)' : 'Expand Pool'),
              ),
              OutlinedButton.icon(
                key: const Key('pool_lifecycle_attach_btn'),
                onPressed: ro
                    ? null
                    : () => showDialog<bool>(
                          context: context,
                          builder: (_) => PoolAttachMirrorSheet(
                            pool: widget.pool,
                            allDisks: widget.allDisks,
                          ),
                        ),
                icon: const Icon(Icons.add_link_rounded, size: 16),
                label: Text(isZh ? '加盘转镜像 (Attach)' : 'Attach Mirror'),
              ),
              if (upgraded == false)
                OutlinedButton.icon(
                  key: const Key('pool_lifecycle_upgrade_btn'),
                  onPressed: ro
                      ? null
                      : () => showDialog<bool>(
                            context: context,
                            builder: (_) => PoolUpgradeDialog(pool: widget.pool),
                          ),
                  icon: const Icon(Icons.system_update_alt_rounded, size: 16),
                  label: Text(isZh ? '升级 ZFS 特性' : 'Upgrade ZFS'),
                ),
              OutlinedButton.icon(
                key: const Key('pool_lifecycle_export_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.critical,
                ),
                onPressed: ro
                    ? null
                    : () async {
                        final exported = await showDialog<bool>(
                          context: context,
                          builder: (_) => PoolExportDialog(pool: widget.pool),
                        );
                        if (exported == true && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                icon: const Icon(Icons.eject_rounded, size: 16),
                label: Text(isZh ? '安全导出 / 断开池' : 'Export Pool'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
