import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';

extension DesktopSpacesMasterListExtension on DesktopSpacesPageState {
  Widget _buildDesktopTreeNode(
    DatasetTreeNode node, {
    required BuildContext context,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required PoolDeckSemanticColors colors,
    required SharedSpaceViewItem? selectedItem,
    int depth = 0,
  }) {
    final space = node.space;
    final dsItem = SharedSpaceViewItem(
      backingDataset: space,
      focusedShare: space.smbShare,
    );
    final isSelected = selectedItem?.itemKey == dsItem.itemKey;
    final label =
        depth == 0 ? space.dataset.name : space.dataset.name.split('/').last;
    final metaParts = <String>[
      PoolDeckFormatters.formatBytes(space.dataset.usedBytes),
      if (node.totalDescendantCount > 0)
        l10n.deskChild(node.totalDescendantCount.toString()),
      if (node.subdirectoryShares.isNotEmpty)
        l10n.deskSubfolderShares(node.subdirectoryShares.length.toString()),
    ];

    if (!node.hasExpandableChildren) {
      return _buildDesktopTreeLeaf(
        space: space,
        dsItem: dsItem,
        label: label,
        subtitle: metaParts.join(' • '),
        isSelected: isSelected,
        depth: depth,
        vm: vm,
      );
    }

    final expanded = expandedTreeIds.contains(space.dataset.name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PoolDeckCollapsibleCard(
        headerKey: Key('dataset_tree_node_${space.dataset.name}'),
        embedded: depth > 0,
        title: label,
        summaryText: metaParts.join(' • '),
        leadingIcon: space.hasAnySmbShare
            ? Icons.folder_shared_rounded
            : Icons.account_tree_outlined,
        accentColor: isSelected
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.secondary,
        expanded: expanded,
        onExpansionChanged: (v) {
          rebuild(() {
            if (v) {
              expandedTreeIds.add(space.dataset.name);
            } else {
              expandedTreeIds.remove(space.dataset.name);
            }
            selectedId = dsItem.itemKey;
          });
          if (space.acl == null) vm.hydrateDatasetAcl(space.dataset.id);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              dense: true,
              selected: isSelected,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: const Icon(Icons.info_outline_rounded, size: 17),
              title: Text(
                l10n.deskInspectParentDataset,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                space.dataset.mountpoint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () {
                rebuild(() => selectedId = dsItem.itemKey);
                if (space.acl == null) vm.hydrateDatasetAcl(space.dataset.id);
              },
            ),
            if (node.subdirectoryShares.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final sub in node.subdirectoryShares)
                _buildDesktopSubdirShareCard(
                  space: space,
                  sub: sub,
                  selectedItem: selectedItem,
                  vm: vm,
                ),
            ],
            if (node.children.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final child in node.children)
                _buildDesktopTreeNode(
                  child,
                  context: context,
                  l10n: l10n,
                  vm: vm,
                  colors: colors,
                  selectedItem: selectedItem,
                  depth: depth + 1,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopTreeLeaf({
    required DatasetSpaceSummary space,
    required SharedSpaceViewItem dsItem,
    required String label,
    required String subtitle,
    required bool isSelected,
    required int depth,
    required DashboardViewModel vm,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        key: Key('dataset_tree_leaf_${space.dataset.name}'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: depth > 0,
          selected: isSelected,
          leading: Icon(
            space.hasAnySmbShare
                ? Icons.folder_shared_outlined
                : Icons.folder_outlined,
            size: 18,
          ),
          title: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () {
            rebuild(() => selectedId = dsItem.itemKey);
            if (space.acl == null) vm.hydrateDatasetAcl(space.dataset.id);
          },
        ),
      ),
    );
  }

  Widget _buildDesktopSubdirShareCard({
    required DatasetSpaceSummary space,
    required dynamic sub,
    required SharedSpaceViewItem? selectedItem,
    required DashboardViewModel vm,
  }) {
    final subItem = SharedSpaceViewItem(backingDataset: space, focusedShare: sub);
    final subSelected = selectedItem?.itemKey == subItem.itemKey;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        selected: subSelected,
        leading: const Icon(Icons.subdirectory_arrow_right_rounded, size: 16),
        title: Text(
          sub.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          subItem.relativeSubpath,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () {
          rebuild(() => selectedId = subItem.itemKey);
          if (space.acl == null) vm.hydrateDatasetAcl(space.dataset.id);
        },
      ),
    );
  }

  Widget buildDesktopSpacesMasterList({
    required BuildContext context,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required PoolDeckSemanticColors colors,
    required bool hasSharingPoolVm,
    required bool showViewToggle,
    required bool isTreeMode,
    required List<SharedSpaceViewItem> items,
    required SharedSpaceViewItem? selectedItem,
    required ({List<DatasetTreeNode> userRoots, List<DatasetTreeNode> systemRoots}) datasetTree,
    required Set<String> allExpandableIds,
    required bool anyExpanded,
  }) {
    return SizedBox(
      width: 340,
      child: Column(
        children: [
          _buildMasterListToolbar(
            context,
            l10n: l10n,
            vm: vm,
            hasSharingPoolVm: hasSharingPoolVm,
            showViewToggle: showViewToggle,
            isTreeMode: isTreeMode,
            datasetTree: datasetTree,
            allExpandableIds: allExpandableIds,
            anyExpanded: anyExpanded,
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                if (isTreeMode) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                    sliver: SliverList.builder(
                      itemCount: datasetTree.userRoots.length,
                      itemBuilder: (_, index) => _buildDesktopTreeNode(
                        datasetTree.userRoots[index],
                        context: context,
                        l10n: l10n,
                        vm: vm,
                        colors: colors,
                        selectedItem: selectedItem,
                      ),
                    ),
                  ),
                  if (datasetTree.systemRoots.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                      sliver: SliverToBoxAdapter(
                        child: PoolDeckCollapsibleCard(
                          headerKey: const Key('dataset_tree_system_group'),
                          title: AppLocalizations.of(context).deskSystemInternalDatasets(
                            (datasetTree.systemRoots.fold<int>(
                              datasetTree.systemRoots.length,
                              (s, n) => s + n.totalDescendantCount,
                            )).toString(),
                          ),
                          summaryText: AppLocalizations.of(context).deskIxAppsSystemReadOnly,
                          leadingIcon: Icons.shield_outlined,
                          accentColor: colors.guardrail,
                          expanded: expandSystemGroup,
                          onExpansionChanged: (v) =>
                              rebuild(() => expandSystemGroup = v),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final sys in datasetTree.systemRoots)
                                _buildDesktopTreeNode(
                                  sys,
                                  context: context,
                                  l10n: l10n,
                                  vm: vm,
                                  colors: colors,
                                  selectedItem: selectedItem,
                                  depth: 1,
                                ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    const SliverToBoxAdapter(child: SizedBox(height: 20)),
                ] else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                    sliver: SliverList.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) => _buildDesktopFlatSpaceTile(
                        context,
                        item: items[index],
                        selectedItem: selectedItem,
                        l10n: l10n,
                        vm: vm,
                        prefs: prefs,
                        colors: colors,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterListToolbar(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required bool hasSharingPoolVm,
    required bool showViewToggle,
    required bool isTreeMode,
    required ({List<DatasetTreeNode> userRoots, List<DatasetTreeNode> systemRoots}) datasetTree,
    required Set<String> allExpandableIds,
    required bool anyExpanded,
  }) {
    final policy = SessionAccessPolicy.of(context);
    final canCreateSpace = (vm.snapshot?.pools.isNotEmpty ?? false) &&
        policy.canWrite(const ['pool.dataset.create', 'sharing.smb.create']);
    final canAddMember = policy.canWrite(const ['user.create']);
    final createSpaceBtn = FilledButton.icon(
      key: const Key('desktop_create_space_btn'),
      onPressed: canCreateSpace
          ? () async {
              final createdName = await CreateSpaceWizardDialog.show(context);
              if (createdName != null && context.mounted) {
                openFamilyCard(context, vm, createdName);
              }
            }
          : null,
      icon: const Icon(Icons.create_new_folder_rounded, size: 18),
      label: Text(l10n.spaceCreateAction),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasSharingPoolVm)
            createSpaceBtn
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                createSpaceBtn,
                OutlinedButton.icon(
                  key: const Key('desktop_add_family_btn'),
                  onPressed: canAddMember
                      ? () => AddFamilyMemberDialog.show(context)
                      : null,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: Text(l10n.familyAddMemberAction),
                ),
              ],
            ),
          if (showViewToggle && !hasSharingPoolVm) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                key: const Key('desktop_spaces_view_toggle'),
                segments: [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text(
                      l10n.spacesViewSharedFirst,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text(
                      l10n.spacesViewAllTree,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: {showAllTree},
                onSelectionChanged: (s) => rebuild(() => showAllTree = s.first),
              ),
            ),
          ],
          if (isTreeMode &&
              (allExpandableIds.isNotEmpty ||
                  datasetTree.systemRoots.isNotEmpty)) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const Key('spaces_tree_expand_all_btn'),
                onPressed: () {
                  rebuild(() {
                    if (anyExpanded) {
                      expandedTreeIds.clear();
                      expandSystemGroup = false;
                    } else {
                      expandedTreeIds.addAll(allExpandableIds);
                      expandSystemGroup = true;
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
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDesktopFlatSpaceTile(
    BuildContext context, {
    required SharedSpaceViewItem item,
    required SharedSpaceViewItem? selectedItem,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required PoolDeckSemanticColors colors,
  }) {
    final space = item.backingDataset;
    final share = item.focusedShare ?? space.smbShare;
    final isSelected = selectedItem?.itemKey == item.itemKey;
    return Padding(
      padding: EdgeInsets.only(
        left: showAllTree
            ? ((space.dataset.nestingDepth - 1).clamp(0, 4) * 12.0)
            : 0,
        bottom: 10,
      ),
      child: Card(
        key: item.isSubdirectoryShare
            ? Key('desktop_subdir_space_tile_${item.focusedShare!.name}')
            : null,
        margin: EdgeInsets.zero,
        color: isSelected
            ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.36)
            : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
          side: BorderSide(
            color: isSelected
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.65)
                : colors.cardBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: isSelected
              ? BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 3.5,
                    ),
                  ),
                )
              : null,
          child: Material(
            type: MaterialType.transparency,
            child: ListTile(
              selected: isSelected,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              title: Text(
                item.displayName,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: _buildFlatTileSubtitle(
                context,
                item: item,
                space: space,
                share: share,
                l10n: l10n,
                prefs: prefs,
              ),
              onTap: () {
                rebuild(() => selectedId = item.itemKey);
                if (space.acl == null) vm.hydrateDatasetAcl(space.dataset.id);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFlatTileSubtitle(
    BuildContext context, {
    required SharedSpaceViewItem item,
    required DatasetSpaceSummary space,
    required dynamic share,
    required AppLocalizations l10n,
    required AppPreferencesViewModel prefs,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.plainDescription.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.plainDescription,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 2),
          Text(
            item.browsePath,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (item.isSubdirectoryShare)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .secondaryContainer
                        .withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.subdirectory_arrow_right_rounded,
                        size: 12,
                        color: Theme.of(context).colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        AppLocalizations.of(context)
                            .deskSubfolder((item.backingDatasetTitle).toString()),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color:
                                  Theme.of(context).colorScheme.onSecondaryContainer,
                            ),
                      ),
                    ],
                  ),
                ),
              GuardrailBadge(
                assessment: space.guardrail,
                hideStandardEditable: !prefs.isProMode,
              ),
              if (share != null && !share.browsable)
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    l10n.spacesHiddenShareBadge,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              if (showAllTree && space.effectiveSmbShares.length > 1)
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '+${space.effectiveSmbShares.length - 1} SMB',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
            ],
          ),
        ],
      );
}
