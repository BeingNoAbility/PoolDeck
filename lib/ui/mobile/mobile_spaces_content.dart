part of 'mobile_secondary_pages.dart';

extension _MobileSpacesContent on _MobileSpacesPageState {
  Widget _buildMobileSpacesContent(
    String tab, {
    required BuildContext context,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required DashboardSnapshot? snap,
    required bool hasSharingPoolVm,
    required bool showViewToggle,
    required bool isTreeMode,
    required List<SharedSpaceViewItem> items,
    required ({List<DatasetTreeNode> userRoots, List<DatasetTreeNode> systemRoots}) datasetTree,
    required Set<String> allExpandableIds,
    required bool anyExpanded,
  }) {
      if (tab == 'nfs' && hasSharingPoolVm) {
        return const NfsAndBlockSharesView();
      }
      if (tab == 'accounts' && hasSharingPoolVm) {
        return const UsersAndGroupsView();
      }
      return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const Key('mobile_create_space_btn'),
              onPressed: vm.canCreateSharedSpace
                  ? () async {
                      final createdName =
                          await CreateSpaceWizardDialog.show(context);
                      if (createdName != null && context.mounted) {
                        _openFamilyCard(context, vm, createdName);
                      }
                    }
                  : null,
              icon: const Icon(Icons.create_new_folder_rounded, size: 18),
              label: Text(l10n.spaceCreateAction),
            ),
            if (!hasSharingPoolVm)
              OutlinedButton.icon(
                key: const Key('mobile_add_family_btn'),
                onPressed: vm.canManageFamilyMembers
                    ? () => AddFamilyMemberDialog.show(context)
                    : null,
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: Text(l10n.familyAddMemberAction),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const SmbLiveSessionsCard(),
        const WebShareCard(),
        if (showViewToggle && !hasSharingPoolVm) ...[
          const SizedBox(height: 10),
          SegmentedButton<bool>(
            key: const Key('mobile_spaces_view_toggle'),
            segments: [
              ButtonSegment<bool>(
                value: false,
                label: Text(l10n.spacesViewSharedFirst),
              ),
              ButtonSegment<bool>(
                value: true,
                label: Text(l10n.spacesViewAllTree),
              ),
            ],
            selected: {_showAllTree},
            onSelectionChanged: (s) => _rebuild(() => _showAllTree = s.first),
          ),
        ],
        if (isTreeMode &&
            (allExpandableIds.isNotEmpty ||
                datasetTree.systemRoots.isNotEmpty)) ...[
          const SizedBox(height: 6),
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
        const SizedBox(height: 10),
        if (isTreeMode) ...[
          for (final root in datasetTree.userRoots)
            _buildMobileTreeNode(
              root,
              context: context,
              l10n: l10n,
              vm: vm,
              prefs: prefs,
            ),
          if (datasetTree.systemRoots.isNotEmpty) ...[
            const SizedBox(height: 4),
            PoolDeckCollapsibleCard(
              headerKey: const Key('dataset_tree_system_group'),
              title: AppLocalizations.of(context).deskSystemInternalDatasets((datasetTree.systemRoots.fold<int>(datasetTree.systemRoots.length, (s, n) => s + n.totalDescendantCount)).toString()),
              summaryText: AppLocalizations.of(context).deskIxAppsSystemReadOnly,
              leadingIcon: Icons.shield_outlined,
              accentColor: context.semanticColors.guardrail,
              expanded: _expandSystemGroup,
              onExpansionChanged: (v) =>
                  _rebuild(() => _expandSystemGroup = v),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final sys in datasetTree.systemRoots)
                    _buildMobileTreeNode(
                      sys,
                      context: context,
                      l10n: l10n,
                      vm: vm,
                      prefs: prefs,
                      depth: 1,
                    ),
                ],
              ),
            ),
          ],
        ] else
          for (final item in items) ...[
          Builder(
            builder: (context) {
              final space = item.backingDataset;
              final share = item.focusedShare ?? space.smbShare;
              final isSubdir = item.isSubdirectoryShare;
              final browseKey = isSubdir
                  ? Key('mobile_browse_files_btn_smb_${item.focusedShare!.id}')
                  : Key('mobile_browse_files_btn_${space.dataset.name}');
              final tmKey = isSubdir
                  ? Key('mobile_time_machine_btn_smb_${item.focusedShare!.id}')
                  : Key('mobile_time_machine_btn_${space.dataset.name}');
              final canBrowse = !space.dataset.locked &&
                  item.browsePath.startsWith('/mnt/');
              final spaceAccent = space.dataset.locked
                  ? context.semanticColors.attention
                  : (space.guardrail.isReadOnly
                      ? context.semanticColors.guardrail
                      : Theme.of(context).colorScheme.primary);
              String normalizeForDedup(String s) =>
                  s.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
              final distinctDesc = item.plainDescription.isNotEmpty &&
                      normalizeForDedup(item.plainDescription) !=
                          normalizeForDedup(item.displayName)
                  ? item.plainDescription
                  : '';
              final baseSummary = isSubdir
                  ? (AppLocalizations.of(context).deskSubfolder((item.browsePath).toString()))
                  : (space.dataset.locked
                      ? (AppLocalizations.of(context).mobEncryptedLocked)
                      : '${PoolDeckFormatters.formatBytes(space.dataset.usedBytes)} · ${space.dataset.mountpoint}');
              final compactSummary = distinctDesc.isNotEmpty
                  ? '$baseSummary · $distinctDesc'
                  : baseSummary;

              return PoolDeckCollapsibleCard(
                key: isSubdir
                    ? Key('mobile_subdir_space_card_${item.focusedShare!.name}')
                    : Key('mobile_space_card_${item.itemKey}'),
                headerKey: isSubdir
                    ? Key('mobile_space_header_smb_${item.focusedShare!.id}')
                    : Key('mobile_space_header_${space.dataset.name}'),
                persistKey: 'mobile_space_${item.itemKey}',
                initiallyExpanded: false,
                title: item.displayName,
                summaryText: compactSummary,
                leadingIcon: space.dataset.locked
                    ? Icons.lock_rounded
                    : (isSubdir
                        ? Icons.subdirectory_arrow_right_rounded
                        : Icons.folder_shared_outlined),
                accentColor: spaceAccent,
                headerPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                trailingBadge: (!prefs.isProMode &&
                        space.guardrail.status ==
                            GuardrailStatus.standardEditable)
                    ? null
                    : GuardrailBadge(
                        assessment: space.guardrail,
                        hideStandardEditable: !prefs.isProMode,
                      ),
                inlineHeaderActions: [
                  if (canBrowse)
                    IconButton(
                      key: Key('mobile_quick_browse_${item.itemKey}'),
                      tooltip: AppLocalizations.of(context).deskBrowseFiles,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints.tightFor(width: 32, height: 32),
                      onPressed: () => showPoolDeckActionSheet<void>(
                        context: context,
                        builder: (_) => SpaceFileBrowserSheet(
                          space: space,
                          initialRootPath: item.browsePath,
                          titleOverride: item.displayName,
                          smbShareNameOverride: share?.name,
                        ),
                      ),
                      icon: Icon(
                        Icons.folder_open_rounded,
                        size: 17,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                ],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isSubdir || (share != null && !share.browsable)) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (isSubdir)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .secondaryContainer
                                    .withValues(alpha: 0.75),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.subdirectory_arrow_right_rounded,
                                    size: 13,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSecondaryContainer,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    AppLocalizations.of(context).mobSubfolderShareIn((item.backingDatasetTitle).toString()),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSecondaryContainer,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          if (share != null && !share.browsable)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                l10n.spacesHiddenShareBadge,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (item.plainDescription.isNotEmpty) ...[
                      Text(
                        item.plainDescription,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      isSubdir
                          ? (AppLocalizations.of(context).mobParentUsed((item.browsePath).toString(), (PoolDeckFormatters.formatBytes(space.dataset.usedBytes)).toString()))
                          : (AppLocalizations.of(context).mobUsed((PoolDeckFormatters.formatBytes(space.dataset.usedBytes)).toString(), (space.dataset.mountpoint).toString())),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                    ),
                      if (_showAllTree &&
                          !isSubdir &&
                          space.effectiveSmbShares.length > 1) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final sub in space.effectiveSmbShares)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(
                                  Icons.folder_shared_outlined,
                                  size: 14,
                                ),
                                label: Text(
                                  sub.name,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onPressed: !space.dataset.locked &&
                                        sub.path.startsWith('/mnt/')
                                    ? () => showPoolDeckActionSheet<void>(
                                          context: context,
                                          builder: (_) => SpaceFileBrowserSheet(
                                            space: space,
                                            initialRootPath: sub.path,
                                            titleOverride: sub.name,
                                            smbShareNameOverride: sub.name,
                                          ),
                                        )
                                    : null,
                              ),
                          ],
                        ),
                      ],
                      if (prefs.isProMode) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (space.dataset.recordSize.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'recordsize: ${space.dataset.recordSize}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (space.dataset.compression.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'compression: ${space.dataset.compression}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (space.dataset.isEncrypted)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  space.dataset.locked
                                      ? 'LOCKED'
                                      : 'ENCRYPTED',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (prefs.isProMode &&
                          space.guardrail.isReadOnly &&
                          space.guardrail.reasons.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            AppLocalizations.of(context)
                                .resolveMessages(space.guardrail.reasonMessages)
                                .join(' • '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (Provider.of<SystemOpsViewModel?>(
                                          context,
                                          listen: false,
                                        ) !=
                                        null &&
                                    !isSystemInternalDatasetName(
                                      space.dataset.name,
                                    ) &&
                                    space.dataset.locked &&
                                    space.dataset.isEncryptionRoot)
                                  FilledButton.icon(
                                    key: Key(
                                      'mobile_dataset_unlock_btn_${space.dataset.id}',
                                    ),
                                    onPressed: () =>
                                        DatasetEditAndUnlockSheet.show(
                                      context,
                                      dataset: space.dataset,
                                      initialFocusUnlock: true,
                                    ),
                                    icon: const Icon(
                                      Icons.lock_open_rounded,
                                      size: 16,
                                    ),
                                    label: Text(AppLocalizations.of(context).mobUnlock),
                                  )
                                else if (!isSubdir && !space.guardrail.isReadOnly)
                                  FilledButton.tonalIcon(
                                    onPressed: vm.isReadOnlySession
                                        ? null
                                        : () => _openMobilePermissionsSheet(
                                              context,
                                              vm,
                                              space,
                                              prefs.isProMode,
                                            ),
                                    icon: const Icon(
                                      Icons.tune_rounded,
                                      size: 16,
                                    ),
                                    label: Text(l10n.editPermissionsAction),
                                  ),
                                if (!space.dataset.locked &&
                                    item.browsePath.startsWith('/mnt/'))
                                  OutlinedButton.icon(
                                    key: browseKey,
                                    onPressed: () =>
                                        showPoolDeckActionSheet<void>(
                                      context: context,
                                      builder: (_) => SpaceFileBrowserSheet(
                                        space: space,
                                        initialRootPath: item.browsePath,
                                        titleOverride: item.displayName,
                                        smbShareNameOverride: share?.name,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.folder_open_rounded,
                                      size: 16,
                                    ),
                                    label: Text(AppLocalizations.of(context).deskBrowseFiles),
                                  ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            key: Key('mobile_space_more_menu_${item.itemKey}'),
                            tooltip: AppLocalizations.of(context).mobMore,
                            onSelected: (action) {
                              switch (action) {
                                case 'history':
                                  showPoolDeckActionSheet<void>(
                                    context: context,
                                    builder: (_) =>
                                        TimeMachineDialog(space: space),
                                  );
                                case 'family_card':
                                  if (share != null) {
                                    _openFamilyCard(
                                      context,
                                      vm,
                                      share.name,
                                      space: space,
                                    );
                                  }
                                case 'edit_share':
                                  if (share != null) {
                                    showPoolDeckActionSheet<bool>(
                                      context: context,
                                      builder: (_) => SmbShareEditSheet(
                                        share: share,
                                        isProtectedDataset:
                                            space.guardrail.isReadOnly,
                                      ),
                                    );
                                  }
                                case 'dataset_props':
                                  DatasetEditAndUnlockSheet.show(
                                    context,
                                    dataset: space.dataset,
                                  );
                                case 'open_native':
                                  if (isSubdir && snap != null) {
                                    vm.openNativeWebUi(
                                      snap.endpoint.nativeWebUiUri
                                          .replace(path: '/sharing/smb'),
                                    );
                                  } else {
                                    vm.openNativeWebUi(
                                      space.guardrail.nativeWebUiUri,
                                    );
                                  }
                                case 'delete':
                                  if (!vm.isReadOnlySession) {
                                    _deleteManagedSpace(
                                      context,
                                      vm,
                                      space,
                                      prefs.isProMode,
                                    );
                                  }
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem<String>(
                                key: tmKey,
                                value: 'history',
                                child: ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.history_rounded,
                                    size: 18,
                                  ),
                                  title: Text(
                                    AppLocalizations.of(context).timeMachineAction,
                                  ),
                                ),
                              ),
                              if (share != null)
                                PopupMenuItem<String>(
                                  key: Key(
                                    'mobile_readonly_family_card_btn_${space.dataset.name}',
                                  ),
                                  value: 'family_card',
                                  child: ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.share_rounded,
                                      size: 18,
                                    ),
                                    title: Text(l10n.familyCardAction),
                                  ),
                                ),
                              if (share != null && hasSharingPoolVm)
                                PopupMenuItem<String>(
                                  key: Key('smb_edit_btn_${share.id}'),
                                  value: 'edit_share',
                                  child: ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.edit_note_rounded,
                                      size: 18,
                                    ),
                                    title: Text(
                                      AppLocalizations.of(context).deskEditShare,
                                    ),
                                  ),
                                ),
                              if (Provider.of<SystemOpsViewModel?>(
                                        context,
                                        listen: false,
                                      ) !=
                                      null &&
                                  !isSystemInternalDatasetName(
                                    space.dataset.name,
                                  ))
                                PopupMenuItem<String>(
                                  key: Key(
                                    'mobile_dataset_edit_btn_${space.dataset.id}',
                                  ),
                                  value: 'dataset_props',
                                  child: ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.tune_rounded,
                                      size: 18,
                                    ),
                                    title: Text(
                                      AppLocalizations.of(context).deskDatasetProperties,
                                    ),
                                  ),
                                ),
                              if (isSubdir || space.guardrail.isReadOnly)
                                PopupMenuItem<String>(
                                  value: 'open_native',
                                  child: ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 18,
                                    ),
                                    title: Text(l10n.actionOpenNative),
                                  ),
                                ),
                              if (!isSubdir &&
                                  !space.guardrail.isReadOnly &&
                                  vm.shareSpaceUseCase
                                      .canSafelyDeleteSpace(space)) ...[
                                const PopupMenuDivider(),
                                PopupMenuItem<String>(
                                  key: Key(
                                    'mobile_delete_space_btn_${space.dataset.name}',
                                  ),
                                  value: 'delete',
                                  enabled: !vm.isReadOnlySession,
                                  child: ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: context.semanticColors.critical,
                                    ),
                                    title: Text(
                                      AppLocalizations.of(context).deskDeleteSpace,
                                      style: TextStyle(
                                        color: context.semanticColors.critical,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
