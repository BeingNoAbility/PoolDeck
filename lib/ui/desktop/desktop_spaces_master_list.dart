part of 'desktop_secondary_pages.dart';

extension _DesktopSpacesMasterList on _DesktopSpacesPageState {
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
      final label = depth == 0
          ? space.dataset.name
          : space.dataset.name.split('/').last;
      final metaParts = <String>[
        PoolDeckFormatters.formatBytes(space.dataset.usedBytes),
        if (node.totalDescendantCount > 0)
          (AppLocalizations.of(context).deskChild((node.totalDescendantCount).toString())),
        if (node.subdirectoryShares.isNotEmpty)
          (AppLocalizations.of(context).deskSubfolderShares((node.subdirectoryShares.length).toString())),
      ];

      if (!node.hasExpandableChildren) {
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
              subtitle: Text(
                metaParts.join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () {
                _rebuild(() => _selectedId = dsItem.itemKey);
                if (space.acl == null) {
                  vm.hydrateDatasetAcl(space.dataset.id);
                }
              },
            ),
          ),
        );
      }

      final expanded = _expandedTreeIds.contains(space.dataset.name);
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
            _rebuild(() {
              if (v) {
                _expandedTreeIds.add(space.dataset.name);
              } else {
                _expandedTreeIds.remove(space.dataset.name);
              }
              _selectedId = dsItem.itemKey;
            });
            if (space.acl == null) {
              vm.hydrateDatasetAcl(space.dataset.id);
            }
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
                  AppLocalizations.of(context).deskInspectParentDataset,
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
                  _rebuild(() => _selectedId = dsItem.itemKey);
                  if (space.acl == null) {
                    vm.hydrateDatasetAcl(space.dataset.id);
                  }
                },
              ),
              if (node.subdirectoryShares.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final sub in node.subdirectoryShares) ...[
                  Builder(
                    builder: (context) {
                      final subItem = SharedSpaceViewItem(
                        backingDataset: space,
                        focusedShare: sub,
                      );
                      final subSelected =
                          selectedItem?.itemKey == subItem.itemKey;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          dense: true,
                          selected: subSelected,
                          leading: const Icon(
                            Icons.subdirectory_arrow_right_rounded,
                            size: 16,
                          ),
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
                            _rebuild(() => _selectedId = subItem.itemKey);
                            if (space.acl == null) {
                              vm.hydrateDatasetAcl(space.dataset.id);
                            }
                          },
                        ),
                      );
                    },
                  ),
                ],
              ],
              if (node.children.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final child in node.children)
                  _buildDesktopTreeNode(child, context: context, l10n: l10n, vm: vm, colors: colors, selectedItem: selectedItem, depth: depth + 1),
              ],
            ],
          ),
        ),
      );
  }

  Widget _buildDesktopSpacesMasterList({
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
    return
        SizedBox(
          width: 340,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hasSharingPoolVm)
                      FilledButton.icon(
                        key: const Key('desktop_create_space_btn'),
                        onPressed: vm.canCreateSharedSpace
                            ? () async {
                                final createdName =
                                    await CreateSpaceWizardDialog.show(
                                  context,
                                );
                                if (createdName != null && context.mounted) {
                                  _openFamilyCard(context, vm, createdName);
                                }
                              }
                            : null,
                        icon: const Icon(
                          Icons.create_new_folder_rounded,
                          size: 18,
                        ),
                        label: Text(l10n.spaceCreateAction),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            key: const Key('desktop_create_space_btn'),
                            onPressed: vm.canCreateSharedSpace
                                ? () async {
                                    final createdName =
                                        await CreateSpaceWizardDialog.show(
                                      context,
                                    );
                                    if (createdName != null &&
                                        context.mounted) {
                                      _openFamilyCard(
                                        context,
                                        vm,
                                        createdName,
                                      );
                                    }
                                  }
                                : null,
                            icon: const Icon(
                              Icons.create_new_folder_rounded,
                              size: 18,
                            ),
                            label: Text(l10n.spaceCreateAction),
                          ),
                          OutlinedButton.icon(
                            key: const Key('desktop_add_family_btn'),
                            onPressed: vm.canManageFamilyMembers
                                ? () => AddFamilyMemberDialog.show(context)
                                : null,
                            icon: const Icon(
                              Icons.person_add_alt_1_rounded,
                              size: 18,
                            ),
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
                          selected: {_showAllTree},
                          onSelectionChanged: (s) =>
                              _rebuild(() => _showAllTree = s.first),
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
                            _rebuild(() {
                              if (anyExpanded) {
                                _expandedTreeIds.clear();
                                _expandSystemGroup = false;
                              } else {
                                _expandedTreeIds.addAll(allExpandableIds);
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
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    if (isTreeMode) ...[
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                        sliver: SliverList.builder(
                          itemCount: datasetTree.userRoots.length,
                          itemBuilder: (_, index) =>
                              _buildDesktopTreeNode(datasetTree.userRoots[index], context: context, l10n: l10n, vm: vm, colors: colors, selectedItem: selectedItem),
                        ),
                      ),
                      if (datasetTree.systemRoots.isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                          sliver: SliverToBoxAdapter(
                            child: PoolDeckCollapsibleCard(
                              headerKey: const Key('dataset_tree_system_group'),
                              title: AppLocalizations.of(context).deskSystemInternalDatasets((datasetTree.systemRoots.fold<int>(datasetTree.systemRoots.length, (s, n) => s + n.totalDescendantCount)).toString()),
                              summaryText: AppLocalizations.of(context).deskIxAppsSystemReadOnly,
                              leadingIcon: Icons.shield_outlined,
                              accentColor: colors.guardrail,
                              expanded: _expandSystemGroup,
                              onExpansionChanged: (v) =>
                                  _rebuild(() => _expandSystemGroup = v),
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
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final space = item.backingDataset;
                            final share = item.focusedShare ?? space.smbShare;
                            final isSelected =
                                selectedItem?.itemKey == item.itemKey;
                            return Padding(
                              padding: EdgeInsets.only(
                                left: _showAllTree
                                    ? ((space.dataset.nestingDepth - 1)
                                            .clamp(0, 4) *
                                        12.0)
                                    : 0,
                                bottom: 10,
                              ),
                              child: Card(
                                key: item.isSubdirectoryShare
                                    ? Key(
                                        'desktop_subdir_space_tile_${item.focusedShare!.name}',
                                      )
                                    : null,
                                margin: EdgeInsets.zero,
                                color: isSelected
                                    ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                        .withValues(alpha: 0.36)
                                    : null,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    context.poolDeckCardRadius,
                                  ),
                                  side: BorderSide(
                                    color: isSelected
                                        ? Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: 0.65)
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
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                              width: 3.5,
                                            ),
                                          ),
                                        )
                                      : null,
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: ListTile(
                                selected: isSelected,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                title: Text(
                                  item.displayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Column(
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
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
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
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .secondaryContainer
                                                  .withValues(alpha: 0.7),
                                              borderRadius:
                                                  BorderRadius.circular(7),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons
                                                      .subdirectory_arrow_right_rounded,
                                                  size: 12,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSecondaryContainer,
                                                ),
                                                const SizedBox(width: 3),
                                                Text(
                                                  AppLocalizations.of(context).deskSubfolder((item.backingDatasetTitle).toString()),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .onSecondaryContainer,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        GuardrailBadge(
                                          assessment: space.guardrail,
                                          hideStandardEditable:
                                              !prefs.isProMode,
                                        ),
                                        if (share != null && !share.browsable)
                                          Chip(
                                            visualDensity:
                                                VisualDensity.compact,
                                            label: Text(
                                              l10n.spacesHiddenShareBadge,
                                              style:
                                                  const TextStyle(fontSize: 11),
                                            ),
                                          ),
                                        if (_showAllTree &&
                                            space.effectiveSmbShares.length > 1)
                                          Chip(
                                            visualDensity:
                                                VisualDensity.compact,
                                            label: Text(
                                              '+${space.effectiveSmbShares.length - 1} SMB',
                                              style:
                                                  const TextStyle(fontSize: 11),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  _rebuild(() => _selectedId = item.itemKey);
                                  if (space.acl == null) {
                                    vm.hydrateDatasetAcl(space.dataset.id);
                                  }
                                },
                              ),
                              ),
                              ),
                            ),
                          );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
  }
}
