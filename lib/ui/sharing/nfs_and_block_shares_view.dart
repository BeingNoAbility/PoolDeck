import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/sharing/native_s3_section.dart';
import 'package:provider/provider.dart';

/// Shared cross-platform view for `/spaces?tab=nfs`:
/// - Full NFS Share CRUD (`sharing.nfs.*`) with plain-language CIDR presets & Pro maproot/mapall
/// - Read-only iSCSI & NVMe-oF Block Storage Targets & Active Sessions Monitor
class NfsAndBlockSharesView extends StatefulWidget {
  const NfsAndBlockSharesView({super.key});

  @override
  State<NfsAndBlockSharesView> createState() => _NfsAndBlockSharesViewState();
}

class _NfsAndBlockSharesViewState extends State<NfsAndBlockSharesView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<SharingAndPoolViewModel>().loadNfsAndBlock();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SharingAndPoolViewModel>();
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;

    if (!vm.nfsAndBlockLoaded && vm.nfsError == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final unrestrictedCount =
        vm.nfsShares.where((s) => s.isUnrestricted).length;
    final block = vm.blockMonitor;
    final supportsNvmeOf =
        context.watch<DashboardViewModel>().repository.capabilities.supportsNvmeOf;

    return ListView(
      key: const Key('nfs_and_block_view_list'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 80),
      children: [
        if (ro) const OpsReadOnlyNoticeBanner(),
        if (vm.nfsError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              vm.nfsError!,
              style: TextStyle(color: colors.critical, fontSize: 12),
            ),
          ),

        // ── 1. NFS Shares CRUD Card ──
        PoolDeckCollapsibleCard(
          key: const Key('nfs_shares_card'),
          title: isZh ? 'NFS 网络文件系统共享' : 'NFS Exports',
          summaryText: isZh
              ? '共 ${vm.nfsShares.length} 条导出${unrestrictedCount > 0 ? " • ⚠️ $unrestrictedCount 条未限网段" : " • 均已设访问控制"}'
              : '${vm.nfsShares.length} exports${unrestrictedCount > 0 ? " • $unrestrictedCount unrestricted" : ""}',
          leadingIcon: Icons.lan_rounded,
          accentColor: unrestrictedCount > 0
              ? colors.attention
              : theme.colorScheme.primary,
          trailingBadge: SoftBadgePill(
            label: '${vm.nfsShares.length}',
            color: unrestrictedCount > 0 ? colors.attention : colors.healthy,
          ),
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isZh
                          ? '适合 Linux 服务器、Proxmox 虚拟化宿主机及 Apple TV / 播放器高速挂载。'
                          : 'Ideal for Linux servers, Proxmox hypervisors, and LAN media players.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  IconButton(
                    tooltip: isZh ? '刷新' : 'Refresh',
                    onPressed: vm.loadingNfsAndBlock
                        ? null
                        : () => vm.loadNfsAndBlock(force: true),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (vm.nfsShares.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    isZh ? '暂无 NFS 共享导出。' : 'No NFS exports configured yet.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              for (final share in vm.nfsShares) ...[
                _buildNfsRow(context, vm, share, isZh, ro),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              FilledButton.tonalIcon(
                key: const Key('nfs_add_share_btn'),
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => const NfsShareEditorSheet(),
                        ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(isZh ? '新建 NFS 共享' : 'Add NFS Share'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ── 2. iSCSI & NVMe-oF Read-Only Block Storage Monitor ──
        PoolDeckCollapsibleCard(
          key: const Key('block_storage_monitor_card'),
          title: supportsNvmeOf
              ? (isZh
                  ? '块存储只读监控 (iSCSI / NVMe-oF)'
                  : 'Block Storage Monitor (iSCSI & NVMe-oF)')
              : (isZh ? '块存储只读监控 (iSCSI)' : 'Block Storage Monitor (iSCSI)'),
          summaryText: isZh
              ? '活跃会话 ${block.totalActiveSessions} 个 • 已配置目标 ${block.totalTargets} 个'
              : '${block.totalActiveSessions} active sessions • ${block.totalTargets} targets',
          leadingIcon: Icons.storage_rounded,
          accentColor: block.totalActiveSessions > 0
              ? colors.healthy
              : theme.colorScheme.secondary,
          trailingBadge: SoftBadgePill(
            label: isZh
                ? '${block.totalActiveSessions} 活跃'
                : '${block.totalActiveSessions} active',
            color: block.totalActiveSessions > 0
                ? colors.healthy
                : theme.colorScheme.outline,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // iSCSI summary
              Text(
                isZh
                    ? 'iSCSI：${block.iscsiTargetNames.length} 个 Target / ${block.iscsiExtentCount} 个 Extent / ${block.iscsiSessions.length} 个实时连接'
                    : 'iSCSI: ${block.iscsiTargetNames.length} targets / ${block.iscsiExtentCount} extents / ${block.iscsiSessions.length} sessions',
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (block.iscsiTargetNames.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 6),
                  child: Text(
                    block.iscsiTargetNames.join(' • '),
                    style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                  ),
                ),
              for (final sess in block.iscsiSessions)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.link_rounded, size: 18, color: colors.healthy),
                  title: Text(
                    sess.initiator,
                    style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                  ),
                  subtitle: Text(
                    '${sess.clientAddress.isNotEmpty ? "${sess.clientAddress} → " : ""}${sess.target}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              if (supportsNvmeOf) ...[
                const Divider(height: 18),
                // NVMe-oF summary
                Text(
                  isZh
                      ? 'NVMe-oF：${block.nvmetSubsysNames.length} 个 Subsystem / ${block.nvmetNamespaceCount} 个 Namespace / ${block.nvmetSessions.length} 个实时连接'
                      : 'NVMe-oF: ${block.nvmetSubsysNames.length} subsystems / ${block.nvmetNamespaceCount} namespaces / ${block.nvmetSessions.length} sessions',
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (block.nvmetSubsysNames.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 6),
                    child: Text(
                      block.nvmetSubsysNames.join(' • '),
                      style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                    ),
                  ),
                for (final sess in block.nvmetSessions)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.bolt_rounded, size: 18, color: colors.healthy),
                    title: Text(
                      sess.initiator,
                      style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                    ),
                    subtitle: Text(
                      '${sess.clientAddress.isNotEmpty ? "${sess.clientAddress} → " : ""}${sess.target}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              Text(
                isZh
                    ? '提示：iSCSI 与 NVMe-oF 块存储会话可在此实时巡检；启停服务可跳转「系统服务」，复杂 LUN/Portal/Initiator 编排建议在官方 TrueNAS WebUI 中完成。'
                    : 'Monitor live iSCSI & NVMe-oF sessions here. Manage service state in System Services; configure complex SAN LUN/Portal mappings in official TrueNAS WebUI.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  final isMobile = MediaQuery.sizeOf(context).width < 760;
                  context.go(isMobile ? '/device/ops/services' : '/system?tab=services');
                },
                icon: const Icon(Icons.miscellaneous_services_rounded, size: 16),
                label: Text(isZh ? '前往系统服务启停 iSCSI / NVMe-oF' : 'Manage in System Services'),
              ),
            ],
          ),
        ),
        const NativeS3Section(),
      ],
    );
  }

  Widget _buildNfsRow(
    BuildContext context,
    SharingAndPoolViewModel vm,
    NfsShareDto share,
    bool isZh,
    bool ro,
  ) {
    final colors = context.semanticColors;
    final allowSummary = share.isUnrestricted
        ? (isZh ? '⚠️ 全网开放 (建议限制网段)' : 'Unrestricted (Any Host)')
        : [
            ...share.networks,
            ...share.hosts,
          ].join(', ');
    final accent = !share.enabled
        ? Theme.of(context).colorScheme.outline
        : (share.isUnrestricted ? colors.attention : colors.healthy);

    return PoolDeckCollapsibleRow(
      rowKey: Key('nfs_row_${share.id}'),
      title: share.path,
      icon: share.isUnrestricted
          ? Icons.warning_amber_rounded
          : Icons.folder_shared_outlined,
      accentColor: accent,
      statusLabel: !share.enabled
          ? (isZh ? '已暂停' : 'Paused')
          : (share.ro ? (isZh ? '只读 RO' : 'RO') : (isZh ? '读写 RW' : 'RW')),
      summaryHint:
          '${share.comment.isNotEmpty ? "${share.comment} • " : ""}$allowSummary',
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isZh
                ? '允许网段：${share.networks.isEmpty ? "无" : share.networks.join(", ")} • 允许主机：${share.hosts.isEmpty ? "无" : share.hosts.join(", ")}'
                : 'Networks: ${share.networks.isEmpty ? "none" : share.networks.join(", ")} • Hosts: ${share.hosts.isEmpty ? "none" : share.hosts.join(", ")}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (share.maprootUser.isNotEmpty || share.mapallUser.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'maproot=${share.maprootUser}:${share.maprootGroup}  mapall=${share.mapallUser}:${share.mapallGroup}',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontFamily: 'monospace'),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('nfs_edit_btn_${share.id}'),
                onPressed: ro
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => NfsShareEditorSheet(existing: share),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isZh ? '编辑' : 'Edit'),
              ),
              TextButton.icon(
                key: Key('nfs_delete_btn_${share.id}'),
                onPressed: ro
                    ? null
                    : () => confirmAndRunOpsAction(
                          context,
                          plan: vm.planDeleteNfsShare(share: share, isZh: isZh),
                          action: () async {
                            final ok = await vm.deleteNfsShare(share.id);
                            if (!ok) {
                              throw Exception(vm.lastActionError ?? 'Delete failed');
                            }
                          },
                          successMessage: isZh ? 'NFS 共享已删除' : 'NFS share deleted',
                        ),
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.critical),
                label: Text(isZh ? '删除' : 'Delete', style: TextStyle(color: colors.critical)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dual-track NFS Share Create/Edit Sheet (Plain-language CIDR presets + Pro maproot/mapall).
class NfsShareEditorSheet extends StatefulWidget {
  const NfsShareEditorSheet({super.key, this.existing});

  final NfsShareDto? existing;

  @override
  State<NfsShareEditorSheet> createState() => _NfsShareEditorSheetState();
}

class _NfsShareEditorSheetState extends State<NfsShareEditorSheet> {
  late TextEditingController _pathCtrl;
  late TextEditingController _commentCtrl;
  late TextEditingController _networksCtrl;
  late TextEditingController _hostsCtrl;
  late TextEditingController _maprootUserCtrl;
  late TextEditingController _maprootGroupCtrl;
  late TextEditingController _mapallUserCtrl;
  late TextEditingController _mapallGroupCtrl;
  late bool _ro;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final datasets = context.read<DashboardViewModel>().snapshot?.datasets ?? const [];
    final defaultPath = datasets.isNotEmpty
        ? datasets.first.dataset.mountpoint
        : '/mnt/tank/photos';
    _pathCtrl = TextEditingController(text: e?.path ?? defaultPath);
    _commentCtrl = TextEditingController(text: e?.comment ?? '');
    _networksCtrl = TextEditingController(
      text: e != null ? e.networks.join(', ') : '192.168.1.0/24',
    );
    _hostsCtrl = TextEditingController(text: e?.hosts.join(', ') ?? '');
    _maprootUserCtrl = TextEditingController(text: e?.maprootUser ?? '');
    _maprootGroupCtrl = TextEditingController(text: e?.maprootGroup ?? '');
    _mapallUserCtrl = TextEditingController(text: e?.mapallUser ?? '');
    _mapallGroupCtrl = TextEditingController(text: e?.mapallGroup ?? '');
    _ro = e?.ro ?? false;
    _enabled = e?.enabled ?? true;
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    _commentCtrl.dispose();
    _networksCtrl.dispose();
    _hostsCtrl.dispose();
    _maprootUserCtrl.dispose();
    _maprootGroupCtrl.dispose();
    _mapallUserCtrl.dispose();
    _mapallGroupCtrl.dispose();
    super.dispose();
  }

  List<String> _splitList(String raw) => raw
      .split(RegExp(r'[,\s]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SharingAndPoolViewModel>();
    final payload = <String, dynamic>{
      'path': _pathCtrl.text.trim(),
      'comment': _commentCtrl.text.trim(),
      'networks': _splitList(_networksCtrl.text),
      'hosts': _splitList(_hostsCtrl.text),
      'ro': _ro,
      'enabled': _enabled,
      if (_maprootUserCtrl.text.trim().isNotEmpty)
        'maproot_user': _maprootUserCtrl.text.trim(),
      if (_maprootGroupCtrl.text.trim().isNotEmpty)
        'maproot_group': _maprootGroupCtrl.text.trim(),
      if (_mapallUserCtrl.text.trim().isNotEmpty)
        'mapall_user': _mapallUserCtrl.text.trim(),
      if (_mapallGroupCtrl.text.trim().isNotEmpty)
        'mapall_group': _mapallGroupCtrl.text.trim(),
    };

    final plan = vm.planSaveNfsShare(
      shareId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveNfsShare(
          shareId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Save failed');
      },
      successMessage: isZh ? 'NFS 共享已保存' : 'NFS share saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final datasets = context.watch<DashboardViewModel>().snapshot?.datasets ?? const [];

    return PoolDeckSheetScaffold(
      icon: Icons.folder_shared_outlined,
      title: widget.existing != null
          ? (isZh ? '编辑 NFS 共享' : 'Edit NFS Share')
          : (isZh ? '新建 NFS 共享' : 'New NFS Share'),
      subtitle: isZh
          ? '配置 Linux / Proxmox / 虚拟化主机挂载路径与网段权限'
          : 'Configure export path and allowed networks for Linux / hypervisor clients',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              if (datasets.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: datasets
                      .where((d) => d.dataset.mountpoint.startsWith('/mnt/'))
                      .take(4)
                      .map(
                        (d) => ActionChip(
                          label: Text(d.dataset.name, style: const TextStyle(fontSize: 11)),
                          onPressed: () =>
                              setState(() => _pathCtrl.text = d.dataset.mountpoint),
                        ),
                      )
                      .toList(),
                ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('nfs_path_field'),
                controller: _pathCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '导出目录路径 (/mnt/...)' : 'Export Path (/mnt/...)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('nfs_comment_field'),
                controller: _commentCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '说明备注' : 'Comment',
                  hintText: isZh ? '例如：Proxmox 虚拟机存储 / Apple TV 影音' : 'e.g. Proxmox VM store',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                isZh ? '快速限定访问网段（推荐，防全网暴露）' : 'Quick LAN Subnet Presets',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('192.168.1.0/24', style: TextStyle(fontSize: 11)),
                    onPressed: () => setState(() => _networksCtrl.text = '192.168.1.0/24'),
                  ),
                  ActionChip(
                    label: const Text('10.0.0.0/24', style: TextStyle(fontSize: 11)),
                    onPressed: () => setState(() => _networksCtrl.text = '10.0.0.0/24'),
                  ),
                  ActionChip(
                    label: const Text('172.16.0.0/16', style: TextStyle(fontSize: 11)),
                    onPressed: () => setState(() => _networksCtrl.text = '172.16.0.0/16'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('nfs_networks_field'),
                controller: _networksCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '允许网段 CIDR（逗号分隔）' : 'Authorized Networks (CIDR)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _hostsCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '允许指定主机 IP（可选，逗号分隔）' : 'Authorized Hosts (optional)',
                ),
              ),
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  key: const Key('nfs_ro_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '只读模式 (Read-Only)' : 'Read-Only Export'),
                  value: _ro,
                  onChanged: (v) => setState(() => _ro = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '启用此共享' : 'Enabled'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
              const SizedBox(height: 8),
              PoolDeckCollapsibleCard(
                title: isZh ? '专业参数：身份映射 (Maproot / Mapall)' : 'Pro: User/Group Mapping',
                summaryText: isZh ? '留空默认按客户端 UID 映射' : 'Optional maproot / mapall',
                leadingIcon: Icons.tune_rounded,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _maprootUserCtrl,
                            decoration: const InputDecoration(labelText: 'maproot_user', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _maprootGroupCtrl,
                            decoration: const InputDecoration(labelText: 'maproot_group', isDense: true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _mapallUserCtrl,
                            decoration: const InputDecoration(labelText: 'mapall_user', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _mapallGroupCtrl,
                            decoration: const InputDecoration(labelText: 'mapall_group', isDense: true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('nfs_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
        ),
      ],
    );
  }
}
