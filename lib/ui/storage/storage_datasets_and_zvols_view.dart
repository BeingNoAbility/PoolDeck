import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/core/widgets/time_machine_and_replace_wizards.dart';
import 'package:pooldeck/ui/ops/dataset_edit_and_unlock_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Unified ZFS Datasets Tree (including encrypted dataset unlock/lock &
/// dataset properties) and ZVOL block devices view, housed natively under
/// Storage (`/storage?tab=datasets`) on both Desktop and Mobile.
class StorageDatasetsAndZvolsView extends StatefulWidget {
  const StorageDatasetsAndZvolsView({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  State<StorageDatasetsAndZvolsView> createState() =>
      _StorageDatasetsAndZvolsViewState();
}

class _StorageDatasetsAndZvolsViewState
    extends State<StorageDatasetsAndZvolsView> {
  final Set<String> _expandedTreeIds = {};
  bool _expandSystemGroup = false;

  void _collectExpandableIds(List<DatasetTreeNode> nodes, Set<String> out) {
    for (final n in nodes) {
      out.add(n.space.dataset.name);
      _collectExpandableIds(n.children, out);
    }
  }

  Widget _buildTreeNode(
    BuildContext context,
    DashboardViewModel vm,
    DatasetTreeNode node, {
    required bool isZh,
    required bool isPro,
    int depth = 0,
  }) {
    final space = node.space;
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final id = space.dataset.name;
    final isLocked = space.dataset.locked;
    final isEncrypted = space.dataset.isEncryptionRoot || isLocked;
    final isExpanded = _expandedTreeIds.contains(id);

    final summaryParts = <String>[
      PoolDeckFormatters.formatBytes(space.dataset.usedBytes),
      if (space.dataset.availableBytes > 0)
        isZh
            ? '可用 ${PoolDeckFormatters.formatBytes(space.dataset.availableBytes)}'
            : '${PoolDeckFormatters.formatBytes(space.dataset.availableBytes)} free',
      if (isEncrypted)
        isLocked
            ? (isZh ? '已加密锁定' : 'Encrypted (Locked)')
            : (isZh ? '已加密解锁' : 'Encrypted'),
      if (space.smbShares.isNotEmpty)
        isZh ? '${space.smbShares.length} 项共享' : '${space.smbShares.length} share(s)',
      if (node.children.isNotEmpty)
        isZh ? '${node.children.length} 个子数据集' : '${node.children.length} child(ren)',
    ];

    return Padding(
      padding: EdgeInsets.only(left: depth == 0 ? 0 : (widget.compact ? 12 : 18), bottom: 8),
      child: PoolDeckCollapsibleCard(
        headerKey: Key('storage_dataset_node_$id'),
        embedded: depth > 0,
        leadingIcon: isLocked
            ? Icons.lock_rounded
            : (isEncrypted
                ? Icons.enhanced_encryption_outlined
                : (space.guardrail.isReadOnly
                    ? Icons.shield_outlined
                    : Icons.account_tree_outlined)),
        accentColor: isLocked
            ? colors.attention
            : (space.guardrail.isReadOnly
                ? colors.guardrail
                : theme.colorScheme.primary),
        title: depth == 0 ? id : id.split('/').last,
        summaryText: summaryParts.join(' • '),
        trailingBadge: GuardrailBadge(
          assessment: space.guardrail,
          hideStandardEditable: !isPro,
        ),
        expanded: isExpanded,
        onExpansionChanged: (v) {
          setState(() {
            if (v) {
              _expandedTreeIds.add(id);
            } else {
              _expandedTreeIds.remove(id);
            }
          });
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (space.dataset.mountpoint.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  space.dataset.mountpoint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (isEncrypted)
                  FilledButton.tonalIcon(
                    key: Key('storage_dataset_crypto_btn_$id'),
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => DatasetEditAndUnlockSheet.show(
                              context,
                              dataset: space.dataset,
                              initialFocusUnlock: isLocked,
                            ),
                    icon: Icon(
                      isLocked
                          ? Icons.lock_open_rounded
                          : Icons.lock_outline_rounded,
                      size: 16,
                    ),
                    label: Text(
                      isLocked
                          ? (isZh ? '解锁加密数据集' : 'Unlock Dataset')
                          : (isZh ? '锁定加密数据集' : 'Lock Dataset'),
                    ),
                  ),
                if (!isLocked && space.dataset.mountpoint.startsWith('/mnt/'))
                  OutlinedButton.icon(
                    onPressed: () => showPoolDeckActionSheet<void>(
                      context: context,
                      desktopWidth: 620,
                      builder: (_) => SpaceFileBrowserSheet(
                        space: space,
                        initialRootPath: space.dataset.mountpoint,
                        titleOverride: id,
                      ),
                    ),
                    icon: const Icon(Icons.folder_open_rounded, size: 16),
                    label: Text(isZh ? '浏览文件' : 'Browse'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => showPoolDeckActionSheet<void>(
                    context: context,
                    desktopWidth: 580,
                    builder: (_) => TimeMachineDialog(space: space),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: Text(isZh ? '版本历史' : 'Snapshots'),
                ),
                if (!space.guardrail.isReadOnly)
                  OutlinedButton.icon(
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => DatasetEditAndUnlockSheet.show(
                              context,
                              dataset: space.dataset,
                            ),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(isZh ? 'ZFS 属性' : 'Properties'),
                  ),
              ],
            ),
            if (node.children.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final child in node.children)
                _buildTreeNode(
                  context,
                  vm,
                  child,
                  isZh: isZh,
                  isPro: isPro,
                  depth: depth + 1,
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final isPro = context.watch<AppPreferencesViewModel>().isProMode;
    final snapshot = vm.snapshot;
    if (snapshot == null) return const SizedBox.shrink();

    final datasetTree = snapshot.datasetTree;
    final allExpandable = <String>{};
    _collectExpandableIds(datasetTree.userRoots, allExpandable);
    _collectExpandableIds(datasetTree.systemRoots, allExpandable);
    final anyExpanded = _expandedTreeIds.isNotEmpty || _expandSystemGroup;

    return SingleChildScrollView(
      key: const Key('storage_datasets_and_zvols_view'),
      padding: EdgeInsets.all(widget.compact ? 16 : 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isZh
                        ? 'ZFS 数据集层级 (${snapshot.datasets.length})'
                        : 'ZFS Datasets (${snapshot.datasets.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    isZh
                        ? '管理目录配额、压缩算法、加密卷解锁及底层子数据集'
                        : 'Manage quotas, compression, encrypted unlock/lock, and nested ZFS datasets',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (allExpandable.isNotEmpty)
                    OutlinedButton.icon(
                      key: const Key('storage_datasets_toggle_expand_btn'),
                      onPressed: () {
                        setState(() {
                          if (anyExpanded) {
                            _expandedTreeIds.clear();
                            _expandSystemGroup = false;
                          } else {
                            _expandedTreeIds.addAll(allExpandable);
                            _expandSystemGroup = true;
                          }
                        });
                      },
                      icon: Icon(
                        anyExpanded
                            ? Icons.unfold_less_rounded
                            : Icons.unfold_more_rounded,
                        size: 16,
                      ),
                      label: Text(
                        anyExpanded
                            ? (isZh ? '全部折叠' : 'Collapse All')
                            : (isZh ? '展开全部' : 'Expand All'),
                      ),
                    ),
                  if (vm.canCreateSharedSpace)
                    FilledButton.tonalIcon(
                      key: const Key('storage_create_dataset_space_btn'),
                      onPressed: () => CreateSpaceWizardDialog.show(context),
                      icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                      label: Text(isZh ? '新建空间 / 数据集' : 'New Space / Dataset'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (datasetTree.userRoots.isEmpty)
            PoolDeckHoverCard(
              padding: const EdgeInsets.all(18),
              child: Text(
                isZh
                    ? '当前存储池下尚无用户数据集。'
                    : 'No user datasets found on active pools.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final root in datasetTree.userRoots)
              _buildTreeNode(
                context,
                vm,
                root,
                isZh: isZh,
                isPro: isPro,
              ),
          if (datasetTree.systemRoots.isNotEmpty) ...[
            const SizedBox(height: 6),
            PoolDeckCollapsibleCard(
              headerKey: const Key('storage_system_datasets_group'),
              title: isZh
                  ? '系统内部数据集 (${datasetTree.systemRoots.length})'
                  : 'System Internal Datasets (${datasetTree.systemRoots.length})',
              summaryText: isZh
                  ? 'ix-apps / .system（只读保护，防误删系统元数据）'
                  : 'ix-apps / .system (read-only protected)',
              leadingIcon: Icons.shield_outlined,
              accentColor: colors.guardrail,
              expanded: _expandSystemGroup,
              onExpansionChanged: (v) => setState(() => _expandSystemGroup = v),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final sys in datasetTree.systemRoots)
                    _buildTreeNode(
                      context,
                      vm,
                      sys,
                      isZh: isZh,
                      isPro: isPro,
                      depth: 1,
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          Text(
            '${l10n.storageZvolsTitle} (${snapshot.zvols.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          if (snapshot.zvols.isEmpty)
            PoolDeckHoverCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                isZh
                    ? '暂无 ZVOL 块存储卷（通常由虚拟机磁盘或 iSCSI 块设备创建）。'
                    : 'No ZVOL block volumes present (typically created for VM disks or iSCSI extents).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: snapshot.zvols
                  .map(
                    (zvol) => SizedBox(
                      width: widget.compact ? double.infinity : 296,
                      child: PoolDeckHoverCard(
                        key: Key('storage_zvol_${zvol.id}'),
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            SquircleIconBadge(
                              icon: Icons.sd_storage_outlined,
                              color: theme.colorScheme.primary,
                              size: 36,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    zvol.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${PoolDeckFormatters.formatBytes(zvol.usedBytes)} • ZVOL',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }
}
