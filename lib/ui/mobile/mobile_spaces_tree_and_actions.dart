part of 'mobile_secondary_pages.dart';

extension _MobileSpacesTreeAndActions on _MobileSpacesPageState {
  void _openFamilyCard(
    BuildContext context,
    DashboardViewModel vm,
    String shareName, {
    DatasetSpaceSummary? space,
  }) =>
      SpacesActionCoordinator.openFamilyCard(
        context,
        vm,
        shareName,
        space: space,
      );

  Future<void> _deleteManagedSpace(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space,
    bool showTech,
  ) async {
    await SpacesActionCoordinator.deleteManagedSpace(
      context,
      vm,
      space,
      showTechnicalPreview: showTech,
    );
  }

  Future<void> _openMobilePermissionsSheet(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space,
    bool showTech,
  ) async {
    final familyMembers = vm.snapshot?.familyMembers ?? const [];
    final draft = Map<int, FamilyAccessLevel>.from(space.familyAccess);

    final shouldSave = await showPoolDeckActionSheet<bool>(
      context: context,
      builder: (sheetCtx) {
        final l10n = AppLocalizations.of(sheetCtx);
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final writeDecision = SessionAccessPolicy.of(sheetCtx)
                .evaluateWrite(requiredMethods: const ['filesystem.setacl']);
            return PoolDeckSheetScaffold(
              title:
                  '${space.smbShare?.name ?? space.dataset.name} — ${l10n.familyMembersTitle}',
              accessScope: SheetAccessScope.writeForm,
              requiredRpcMethods: const ['filesystem.setacl'],
              icon: Icons.group_outlined,
              body: FamilyPermissionMatrixEditor(
                familyMembers: familyMembers,
                accessByUid: draft,
                readOnly: writeDecision.isLocked,
                onChanged: (uid, level) =>
                    setSheetState(() => draft[uid] = level),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(sheetCtx).pop(false),
                  child: Text(l10n.tofuCancel),
                ),
                FilledButton(
                  onPressed: (familyMembers.isEmpty || writeDecision.isLocked)
                      ? null
                      : () => Navigator.of(sheetCtx).pop(true),
                  child: Text(l10n.spaceSavePermissions),
                ),
              ],
            );
          },
        );
      },
    );

    if (shouldSave != true || !context.mounted) return;
    final plan = vm.shareSpaceUseCase.buildUpdatePermissionsPlan(
      space: space,
      accessByUid: draft,
    );
    final ok = await PoolDeckActionRunner.of(context).runJob(
      context,
      plan: plan,
      initiallyExpanded: showTech,
      detachStreamOnBackground: true,
      startJob: () => vm.updateSpacePermissions(
        space: space,
        accessByUid: draft,
      ),
    );
    if (ok && context.mounted) {
      await vm.refresh();
    }
  }


  Widget _buildMobileTreeNode(
    DatasetTreeNode node, {
    required BuildContext context,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    int depth = 0,
  }) {
      final space = node.space;
      final share = space.smbShare;
      final label = depth == 0
          ? space.dataset.name
          : space.dataset.name.split('/').last;
      final summaryParts = <String>[
        PoolDeckFormatters.formatBytes(space.dataset.usedBytes),
        if (node.totalDescendantCount > 0)
          (AppLocalizations.of(context).deskChild((node.totalDescendantCount).toString())),
        if (node.subdirectoryShares.isNotEmpty)
          (AppLocalizations.of(context).deskSubfolderShares((node.subdirectoryShares.length).toString())),
      ];
      final expanded = _expandedTreeIds.contains(space.dataset.name);

      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: PoolDeckCollapsibleCard(
          headerKey: Key(
            node.hasExpandableChildren
                ? 'dataset_tree_node_${space.dataset.name}'
                : 'dataset_tree_leaf_${space.dataset.name}',
          ),
          embedded: depth > 0,
          title: label,
          summaryText: summaryParts.join(' • '),
          leadingIcon: node.hasExpandableChildren
              ? Icons.account_tree_outlined
              : (space.hasAnySmbShare
                  ? Icons.folder_shared_outlined
                  : Icons.folder_outlined),
          accentColor: space.guardrail.isReadOnly
              ? context.semanticColors.guardrail
              : Theme.of(context).colorScheme.primary,
          trailingBadge: GuardrailBadge(assessment: space.guardrail),
          expanded: expanded,
          onExpansionChanged: (v) => _rebuild(() {
            if (v) {
              _expandedTreeIds.add(space.dataset.name);
            } else {
              _expandedTreeIds.remove(space.dataset.name);
            }
          }),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                space.dataset.mountpoint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontFamily: 'monospace',
                      fontFamilyFallback: kPoolDeckMonoFontFallback,
                    ),
              ),
              const SizedBox(height: 10),
              _buildMobileTreeNodeActions(
                context,
                space: space,
                share: share,
                label: label,
                l10n: l10n,
                vm: vm,
                prefs: prefs,
              ),
              if (node.subdirectoryShares.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  AppLocalizations.of(context).mobSubfolderSmbShares(
                    (node.subdirectoryShares.length).toString(),
                  ),
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                for (final sub in node.subdirectoryShares)
                  _buildMobileTreeSubdirCard(context, space, sub),
              ],
              if (node.children.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final child in node.children)
                  _buildMobileTreeNode(
                    child,
                    context: context,
                    l10n: l10n,
                    vm: vm,
                    prefs: prefs,
                    depth: depth + 1,
                  ),
              ],
            ],
          ),
        ),
      );
  }

  Widget _buildMobileTreeNodeActions(
    BuildContext context, {
    required DatasetSpaceSummary space,
    required dynamic share,
    required String label,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
  }) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (!space.dataset.locked && space.dataset.mountpoint.startsWith('/mnt/'))
            OutlinedButton.icon(
              onPressed: () => showPoolDeckActionSheet<void>(
                context: context,
                builder: (_) => SpaceFileBrowserSheet(
                  space: space,
                  initialRootPath: space.dataset.mountpoint,
                  titleOverride: share?.name ?? label,
                  smbShareNameOverride: share?.name,
                ),
              ),
              icon: const Icon(Icons.folder_open_rounded, size: 16),
              label: Text(AppLocalizations.of(context).deskBrowseFiles),
            ),
          OutlinedButton.icon(
            onPressed: () => showPoolDeckActionSheet<void>(
              context: context,
              builder: (_) => TimeMachineDialog(space: space),
            ),
            icon: const Icon(Icons.history_rounded, size: 16),
            label: Text(l10n.timeMachineAction),
          ),
          if (Provider.of<SystemOpsViewModel?>(context, listen: false) != null &&
              !isSystemInternalDatasetName(space.dataset.name))
            if (space.dataset.locked && space.dataset.isEncryptionRoot)
              FilledButton.icon(
                key: Key('dataset_unlock_btn_${space.dataset.id}'),
                onPressed: SessionAccessPolicy.of(context)
                        .canWrite(const ['pool.dataset.unlock'])
                    ? () => DatasetEditAndUnlockSheet.show(
                          context,
                          dataset: space.dataset,
                          initialFocusUnlock: true,
                        )
                    : null,
                icon: const Icon(Icons.lock_open_rounded, size: 16),
                label: Text(AppLocalizations.of(context).mobUnlock),
              )
            else
              OutlinedButton.icon(
                key: Key('dataset_edit_btn_${space.dataset.id}'),
                onPressed: () => DatasetEditAndUnlockSheet.show(
                  context,
                  dataset: space.dataset,
                ),
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: Text(AppLocalizations.of(context).mobProperties),
              ),
          if (share != null)
            OutlinedButton.icon(
              onPressed: () =>
                  _openFamilyCard(context, vm, share.name, space: space),
              icon: const Icon(Icons.share_rounded, size: 16),
              label: Text(l10n.familyCardAction),
            ),
          if (!space.guardrail.isReadOnly)
            FilledButton.tonalIcon(
              onPressed: SessionAccessPolicy.of(context)
                      .canWrite(const ['filesystem.setacl'])
                  ? () => _openMobilePermissionsSheet(
                        context,
                        vm,
                        space,
                        prefs.isProMode,
                      )
                  : null,
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: Text(l10n.editPermissionsAction),
            ),
        ],
      );

  Widget _buildMobileTreeSubdirCard(
    BuildContext context,
    DatasetSpaceSummary space,
    dynamic sub,
  ) =>
      Card(
        margin: const EdgeInsets.only(bottom: 6),
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.subdirectory_arrow_right_rounded, size: 16),
          title: Text(sub.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub.path, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: IconButton(
            tooltip: AppLocalizations.of(context).deskBrowseFiles,
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            onPressed: !space.dataset.locked && sub.path.startsWith('/mnt/')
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
        ),
      );
}
