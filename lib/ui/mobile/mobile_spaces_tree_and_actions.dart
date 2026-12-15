part of 'mobile_secondary_pages.dart';

extension _MobileSpacesTreeAndActions on _MobileSpacesPageState {
  void _openFamilyCard(
    BuildContext context,
    DashboardViewModel vm,
    String shareName, {
    DatasetSpaceSummary? space,
  }) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final members = vm.snapshot?.familyMembers ?? const [];
    String? suggestedUser;
    if (space != null) {
      for (final m in members) {
        final lvl = space.familyAccess[m.uid];
        if (lvl != null && lvl != FamilyAccessLevel.hidden) {
          suggestedUser = m.username;
          break;
        }
      }
    }
    suggestedUser ??= members.firstOrNull?.username;
    final card = vm.buildFamilyConnectionCard(
      shareName: shareName,
      suggestedUsername: suggestedUser,
      isChinese: isZh,
    );
    if (card == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => FamilyConnectionCardDialog(card: card),
    );
  }

  Future<void> _deleteManagedSpace(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space,
    bool showTech,
  ) async {
    final plan = vm.shareSpaceUseCase.buildDeleteManagedSpacePlan(space);
    final confirmTarget = space.smbShare?.name ?? space.dataset.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
        confirmationTextTarget: confirmTarget,
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await vm.deleteManagedSpace(space);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _openMobilePermissionsSheet(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space,
    bool showTech,
  ) async {
    final familyMembers = vm.snapshot?.familyMembers ?? const [];
    final draft = Map<int, FamilyAccessLevel>.from(space.familyAccess);

    final shouldSave = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        final l10n = AppLocalizations.of(sheetCtx);
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${space.smbShare?.name ?? space.dataset.name} — ${l10n.familyMembersTitle}',
                      style: Theme.of(sheetCtx)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 14),
                    FamilyPermissionMatrixEditor(
                      familyMembers: familyMembers,
                      accessByUid: draft,
                      onChanged: (uid, level) =>
                          setSheetState(() => draft[uid] = level),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed:
                            (familyMembers.isEmpty || vm.isReadOnlySession)
                                ? null
                                : () => Navigator.of(sheetCtx).pop(true),
                        child: Text(l10n.spaceSavePermissions),
                      ),
                    ),
                  ],
                ),
              ),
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.updateSpacePermissions(
          space: space,
          accessByUid: draft,
        ),
      ),
    );
    if (ok == true && context.mounted) {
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!space.dataset.locked &&
                      space.dataset.mountpoint.startsWith('/mnt/'))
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
                  if (Provider.of<SystemOpsViewModel?>(context, listen: false) !=
                          null &&
                      !isSystemInternalDatasetName(space.dataset.name))
                    if (space.dataset.locked && space.dataset.isEncryptionRoot)
                      FilledButton.icon(
                        key: Key('dataset_unlock_btn_${space.dataset.id}'),
                        onPressed: () => DatasetEditAndUnlockSheet.show(
                          context,
                          dataset: space.dataset,
                          initialFocusUnlock: true,
                        ),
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
                      onPressed: () => _openFamilyCard(
                        context,
                        vm,
                        share.name,
                        space: space,
                      ),
                      icon: const Icon(Icons.share_rounded, size: 16),
                      label: Text(l10n.familyCardAction),
                    ),
                  if (!space.guardrail.isReadOnly)
                    FilledButton.tonalIcon(
                      onPressed: vm.isReadOnlySession
                          ? null
                          : () => _openMobilePermissionsSheet(
                                context,
                                vm,
                                space,
                                prefs.isProMode,
                              ),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: Text(l10n.editPermissionsAction),
                    ),
                ],
              ),
              if (node.subdirectoryShares.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  AppLocalizations.of(context).mobSubfolderSmbShares((node.subdirectoryShares.length).toString()),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                for (final sub in node.subdirectoryShares)
                  Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.subdirectory_arrow_right_rounded,
                        size: 16,
                      ),
                      title: Text(
                        sub.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        sub.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: AppLocalizations.of(context).deskBrowseFiles,
                        icon: const Icon(Icons.folder_open_rounded, size: 18),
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
                    ),
                  ),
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
}
