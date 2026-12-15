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
        AppLocalizations.of(context).bayFree8195((PoolDeckFormatters.formatBytes(space.dataset.availableBytes)).toString()),
      if (isEncrypted)
        isLocked
            ? (AppLocalizations.of(context).stgEncryptedLocked)
            : (AppLocalizations.of(context).stgEncrypted),
      if (space.smbShares.isNotEmpty)
        AppLocalizations.of(context).stgShareS((space.smbShares.length).toString()),
      if (node.children.isNotEmpty)
        AppLocalizations.of(context).stgChildRen((node.children.length).toString()),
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
                          ? (AppLocalizations.of(context).stgUnlockDataset)
                          : (AppLocalizations.of(context).stgLockDataset),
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
                    label: Text(AppLocalizations.of(context).stgBrowse),
                  ),
                OutlinedButton.icon(
                  onPressed: () => showPoolDeckActionSheet<void>(
                    context: context,
                    desktopWidth: 580,
                    builder: (_) => TimeMachineDialog(space: space),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).stgSnapshots),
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
                    label: Text(AppLocalizations.of(context).stgProperties),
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
                    AppLocalizations.of(context).stgZfsDatasets((snapshot.datasets.length).toString()),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    AppLocalizations.of(context).stgManageQuotasCompressionEncryptedUnlock,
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
                            ? (AppLocalizations.of(context).vaultCollapseAll)
                            : (AppLocalizations.of(context).vaultExpandAll),
                      ),
                    ),
                  if (vm.canCreateSharedSpace)
                    FilledButton.tonalIcon(
                      key: const Key('storage_create_dataset_space_btn'),
                      onPressed: () => CreateSpaceWizardDialog.show(context),
                      icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                      label: Text(AppLocalizations.of(context).stgNewSpaceDataset),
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
                AppLocalizations.of(context).stgNoUserDatasetsFoundOn,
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
              title: AppLocalizations.of(context).deskSystemInternalDatasets((datasetTree.systemRoots.length).toString()),
              summaryText: AppLocalizations.of(context).stgIxAppsSystemReadOnly,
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
                AppLocalizations.of(context).stgNoZvolBlockVolumesPresent,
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
