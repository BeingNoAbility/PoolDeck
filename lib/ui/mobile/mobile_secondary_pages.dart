import 'dart:io';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/accounts/users_and_groups_view.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/app_center_hub.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/time_machine_and_replace_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/ops/dataset_edit_and_unlock_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/sharing/nfs_and_block_shares_view.dart';
import 'package:pooldeck/ui/sharing/smb_live_sessions_card.dart';
import 'package:pooldeck/ui/sharing/smb_share_edit_sheet.dart';
import 'package:pooldeck/ui/sharing/webshare_card.dart';
import 'package:pooldeck/ui/storage/pool_lifecycle_sheets.dart';
import 'package:provider/provider.dart';

/// Dedicated Mobile Spaces view with quick Create Space, Family Member add,
/// Shared-First / Tree / NFS & Block / Users & Groups tabs, Family Connection
/// Cards, and BottomSheet Permissions.
class MobileSpacesPage extends StatefulWidget {
  const MobileSpacesPage({super.key, this.initialTab});

  final String? initialTab;

  @override
  State<MobileSpacesPage> createState() => _MobileSpacesPageState();
}

class _MobileSpacesPageState extends State<MobileSpacesPage> {
  late String _activeTab; // smb, tree, nfs, accounts
  bool get _showAllTree => _activeTab == 'tree';
  set _showAllTree(bool v) => _activeTab = v ? 'tree' : 'smb';
  final Set<String> _expandedTreeIds = {};
  bool _expandSystemGroup = false;
  final Set<String> _requestedAclIds = {};

  String _normalizeSpacesTab(String? raw) {
    switch (raw) {
      case 'tree':
      case 'nfs':
      case 'accounts':
        return raw!;
      default:
        return 'smb';
    }
  }

  @override
  void initState() {
    super.initState();
    _activeTab = _normalizeSpacesTab(widget.initialTab);
  }

  @override
  void didUpdateWidget(covariant MobileSpacesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null) {
      _activeTab = _normalizeSpacesTab(widget.initialTab);
    }
  }

  void _collectExpandableIds(List<DatasetTreeNode> nodes, Set<String> out) {
    for (final n in nodes) {
      out.add(n.space.dataset.name);
      _collectExpandableIds(n.children, out);
    }
  }

  void _scheduleLazyAclHydration(
    DashboardViewModel vm,
    List<DatasetSpaceSummary> visibleDatasets,
  ) {
    final pending = <String>[];
    for (final space in visibleDatasets) {
      if (space.acl == null &&
          !space.guardrail.isReadOnly &&
          !space.dataset.locked &&
          space.dataset.mountpoint.startsWith('/mnt/') &&
          !_requestedAclIds.contains(space.dataset.id)) {
        _requestedAclIds.add(space.dataset.id);
        pending.add(space.dataset.id);
        if (pending.length >= 6) break;
      }
    }
    if (pending.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final id in pending) {
        vm.hydrateDatasetAcl(id);
      }
    });
  }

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
        title: plan.title,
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final snap = vm.snapshot;
    final allDatasets = snap?.datasets ?? const <DatasetSpaceSummary>[];
    final sharedDatasetsCount =
        allDatasets.where((d) => d.hasAnySmbShare).length;
    final sharedItems = snap?.sharedSpaceItems ?? const <SharedSpaceViewItem>[];
    final treeItems = allDatasets
        .map(
          (d) => SharedSpaceViewItem(
            backingDataset: d,
            focusedShare: d.smbShare,
          ),
        )
        .toList(growable: false);
    final items =
        (_showAllTree || sharedItems.isEmpty) ? treeItems : sharedItems;
    final showViewToggle = sharedItems.isNotEmpty &&
        (allDatasets.length > sharedDatasetsCount ||
            sharedItems.any((i) => i.isSubdirectoryShare));
    final isTreeMode = _showAllTree || sharedItems.isEmpty;
    final datasetTree = snap?.datasetTree ??
        (
          userRoots: const <DatasetTreeNode>[],
          systemRoots: const <DatasetTreeNode>[],
        );
    final allExpandableIds = <String>{};
    _collectExpandableIds(datasetTree.userRoots, allExpandableIds);
    _collectExpandableIds(datasetTree.systemRoots, allExpandableIds);
    final anyExpanded = _expandedTreeIds.isNotEmpty || _expandSystemGroup;
    _scheduleLazyAclHydration(
      vm,
      items.map((it) => it.backingDataset).toList(growable: false),
    );

    Widget buildMobileTreeNode(DatasetTreeNode node, {int depth = 0}) {
      final space = node.space;
      final share = space.smbShare;
      final label = depth == 0
          ? space.dataset.name
          : space.dataset.name.split('/').last;
      final summaryParts = <String>[
        PoolDeckFormatters.formatBytes(space.dataset.usedBytes),
        if (node.totalDescendantCount > 0)
          (isZh
              ? '${node.totalDescendantCount} 个子数据集'
              : '${node.totalDescendantCount} child'),
        if (node.subdirectoryShares.isNotEmpty)
          (isZh
              ? '${node.subdirectoryShares.length} 个子目录共享'
              : '${node.subdirectoryShares.length} subfolder shares'),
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
              ? context.semanticColors.protected
              : Theme.of(context).colorScheme.primary,
          trailingBadge: GuardrailBadge(assessment: space.guardrail),
          expanded: expanded,
          onExpansionChanged: (v) => setState(() {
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
                      label: Text(isZh ? '浏览文件' : 'Browse Files'),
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
                        label: Text(isZh ? '解锁加密卷' : 'Unlock'),
                      )
                    else
                      OutlinedButton.icon(
                        key: Key('dataset_edit_btn_${space.dataset.id}'),
                        onPressed: () => DatasetEditAndUnlockSheet.show(
                          context,
                          dataset: space.dataset,
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 16),
                        label: Text(isZh ? '属性' : 'Properties'),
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
                  isZh
                      ? '子目录 SMB 共享 (${node.subdirectoryShares.length})'
                      : 'Subfolder SMB Shares (${node.subdirectoryShares.length})',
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
                        tooltip: isZh ? '浏览文件' : 'Browse Files',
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
                  buildMobileTreeNode(child, depth: depth + 1),
              ],
            ],
          ),
        ),
      );
    }

    final hasSharingPoolVm =
        Provider.of<SharingAndPoolViewModel?>(context, listen: false) != null;

    Widget buildMobileSpacesContent() {
      if (_activeTab == 'nfs' && hasSharingPoolVm) {
        return const NfsAndBlockSharesView();
      }
      if (_activeTab == 'accounts' && hasSharingPoolVm) {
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
            OutlinedButton.icon(
              key: const Key('mobile_add_family_btn'),
              onPressed: vm.canManageFamilyMembers
                  ? () => AddFamilyMemberDialog.show(context)
                  : null,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: Text(l10n.familyAddMemberAction),
            ),
            if ((snap?.familyMembers ?? const []).isNotEmpty)
              OutlinedButton.icon(
                key: const Key('mobile_manage_family_btn'),
                onPressed: vm.canManageFamilyMembers
                    ? () => ManageFamilyMembersDialog.show(context)
                    : null,
                icon: const Icon(Icons.manage_accounts_outlined, size: 18),
                label: Text(isZh ? '管理成员' : 'Manage Members'),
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
            onSelectionChanged: (s) => setState(() => _showAllTree = s.first),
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
                setState(() {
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
                    ? (isZh ? '全部折叠' : 'Collapse All')
                    : (isZh ? '展开全部' : 'Expand All'),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (isTreeMode) ...[
          for (final root in datasetTree.userRoots) buildMobileTreeNode(root),
          if (datasetTree.systemRoots.isNotEmpty) ...[
            const SizedBox(height: 4),
            PoolDeckCollapsibleCard(
              headerKey: const Key('dataset_tree_system_group'),
              title: isZh
                  ? '系统内部数据集 (${datasetTree.systemRoots.fold<int>(datasetTree.systemRoots.length, (s, n) => s + n.totalDescendantCount)})'
                  : 'System Internal Datasets (${datasetTree.systemRoots.fold<int>(datasetTree.systemRoots.length, (s, n) => s + n.totalDescendantCount)})',
              summaryText: isZh
                  ? 'ix-apps / .system（只读保护，防误操作）'
                  : 'ix-apps / .system (read-only protected)',
              leadingIcon: Icons.shield_outlined,
              accentColor: context.semanticColors.protected,
              expanded: _expandSystemGroup,
              onExpansionChanged: (v) =>
                  setState(() => _expandSystemGroup = v),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final sys in datasetTree.systemRoots)
                    buildMobileTreeNode(sys, depth: 1),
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
              return Card(
                key: isSubdir
                    ? Key('mobile_subdir_space_card_${item.focusedShare!.name}')
                    : null,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.displayName,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          GuardrailBadge(assessment: space.guardrail),
                        ],
                      ),
                      if (isSubdir || (share != null && !share.browsable)) ...[
                        const SizedBox(height: 6),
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
                                      isZh
                                          ? '子目录共享 · 归属 ${item.backingDatasetTitle}'
                                          : 'Subfolder share · in ${item.backingDatasetTitle}',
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
                                  style: const TextStyle(fontSize: 10.5),
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (item.plainDescription.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.plainDescription,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        isSubdir
                            ? (isZh
                                ? '${item.browsePath} • 所属数据集已用 ${PoolDeckFormatters.formatBytes(space.dataset.usedBytes)}'
                                : '${item.browsePath} • Parent used ${PoolDeckFormatters.formatBytes(space.dataset.usedBytes)}')
                            : (isZh
                                ? '已用 ${PoolDeckFormatters.formatBytes(space.dataset.usedBytes)} • ${space.dataset.mountpoint}'
                                : '${PoolDeckFormatters.formatBytes(space.dataset.usedBytes)} used • ${space.dataset.mountpoint}'),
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
                                    fontSize: 10.5,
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
                                    fontSize: 10.5,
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
                                    fontSize: 10.5,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (isSubdir)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (!space.dataset.locked &&
                                item.browsePath.startsWith('/mnt/'))
                              OutlinedButton.icon(
                                key: browseKey,
                                onPressed: () => showPoolDeckActionSheet<void>(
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
                                label: Text(isZh ? '浏览文件' : 'Browse Files'),
                              ),
                            if (share != null && hasSharingPoolVm)
                              OutlinedButton.icon(
                                key: Key('smb_edit_btn_${share.id}'),
                                onPressed: () => showDialog<bool>(
                                  context: context,
                                  builder: (_) => SmbShareEditSheet(
                                    share: share,
                                    isProtectedDataset:
                                        space.guardrail.isReadOnly,
                                  ),
                                ),
                                icon: const Icon(Icons.edit_note_rounded, size: 16),
                                label: Text(isZh ? '编辑共享' : 'Edit Share'),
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
                            OutlinedButton.icon(
                              key: tmKey,
                              onPressed: () => showPoolDeckActionSheet<void>(
                                context: context,
                                builder: (_) => TimeMachineDialog(space: space),
                              ),
                              icon: const Icon(Icons.history_rounded, size: 16),
                              label: Text(l10n.timeMachineAction),
                            ),
                            if (Provider.of<SystemOpsViewModel?>(
                                      context,
                                      listen: false,
                                    ) !=
                                    null &&
                                !isSystemInternalDatasetName(space.dataset.name))
                              if (space.dataset.locked &&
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
                                  label: Text(isZh ? '解锁加密卷' : 'Unlock'),
                                )
                              else
                                OutlinedButton.icon(
                                  key: Key(
                                    'mobile_dataset_edit_btn_${space.dataset.id}',
                                  ),
                                  onPressed: () =>
                                      DatasetEditAndUnlockSheet.show(
                                    context,
                                    dataset: space.dataset,
                                  ),
                                  icon: const Icon(
                                    Icons.tune_rounded,
                                    size: 16,
                                  ),
                                  label: Text(isZh ? '属性' : 'Properties'),
                                ),
                            if (snap != null)
                              OutlinedButton.icon(
                                onPressed: () => vm.openNativeWebUi(
                                  snap.endpoint.nativeWebUiUri
                                      .replace(path: '/sharing/smb'),
                                ),
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 16,
                                ),
                                label: Text(l10n.actionOpenNative),
                              ),
                          ],
                        )
                      else if (space.guardrail.isReadOnly) ...[
                        if (prefs.isProMode &&
                            space.guardrail.reasons.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              space.guardrail
                                  .localizedReasons(isZh: isZh)
                                  .join(' • '),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (!space.dataset.locked &&
                                item.browsePath.startsWith('/mnt/'))
                              OutlinedButton.icon(
                                key: browseKey,
                                onPressed: () => showPoolDeckActionSheet<void>(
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
                                label: Text(isZh ? '浏览文件' : 'Browse Files'),
                              ),
                            OutlinedButton.icon(
                              key: tmKey,
                              onPressed: () => showPoolDeckActionSheet<void>(
                                context: context,
                                builder: (_) => TimeMachineDialog(space: space),
                              ),
                              icon: const Icon(Icons.history_rounded, size: 16),
                              label: Text(l10n.timeMachineAction),
                            ),
                            if (Provider.of<SystemOpsViewModel?>(
                                      context,
                                      listen: false,
                                    ) !=
                                    null &&
                                !isSystemInternalDatasetName(space.dataset.name))
                              if (space.dataset.locked &&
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
                                  label: Text(isZh ? '解锁加密卷' : 'Unlock'),
                                )
                              else
                                OutlinedButton.icon(
                                  key: Key(
                                    'mobile_dataset_edit_btn_${space.dataset.id}',
                                  ),
                                  onPressed: () =>
                                      DatasetEditAndUnlockSheet.show(
                                    context,
                                    dataset: space.dataset,
                                  ),
                                  icon: const Icon(
                                    Icons.tune_rounded,
                                    size: 16,
                                  ),
                                  label: Text(isZh ? '属性' : 'Properties'),
                                ),
                            if (share != null)
                              OutlinedButton.icon(
                                key: Key(
                                  'mobile_readonly_family_card_btn_${space.dataset.name}',
                                ),
                                onPressed: () => _openFamilyCard(
                                  context,
                                  vm,
                                  share.name,
                                  space: space,
                                ),
                                icon: const Icon(Icons.share_rounded, size: 16),
                                label: Text(l10n.familyCardAction),
                              ),
                            OutlinedButton.icon(
                              onPressed: () => vm.openNativeWebUi(
                                space.guardrail.nativeWebUiUri,
                              ),
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                              ),
                              label: Text(l10n.actionOpenNative),
                            ),
                          ],
                        ),
                      ] else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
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
                            if (!space.dataset.locked &&
                                item.browsePath.startsWith('/mnt/'))
                              OutlinedButton.icon(
                                key: browseKey,
                                onPressed: () => showPoolDeckActionSheet<void>(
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
                                label: Text(isZh ? '浏览文件' : 'Browse Files'),
                              ),
                            OutlinedButton.icon(
                              key: tmKey,
                              onPressed: () => showPoolDeckActionSheet<void>(
                                context: context,
                                builder: (_) => TimeMachineDialog(space: space),
                              ),
                              icon: const Icon(Icons.history_rounded, size: 16),
                              label: Text(l10n.timeMachineAction),
                            ),
                            if (Provider.of<SystemOpsViewModel?>(
                                      context,
                                      listen: false,
                                    ) !=
                                    null &&
                                !isSystemInternalDatasetName(space.dataset.name))
                              if (space.dataset.locked &&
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
                                  label: Text(isZh ? '解锁加密卷' : 'Unlock'),
                                )
                              else
                                OutlinedButton.icon(
                                  key: Key(
                                    'mobile_dataset_edit_btn_${space.dataset.id}',
                                  ),
                                  onPressed: () =>
                                      DatasetEditAndUnlockSheet.show(
                                    context,
                                    dataset: space.dataset,
                                  ),
                                  icon: const Icon(
                                    Icons.tune_rounded,
                                    size: 16,
                                  ),
                                  label: Text(isZh ? '属性' : 'Properties'),
                                ),
                            if (share != null && hasSharingPoolVm)
                              OutlinedButton.icon(
                                key: Key('smb_edit_btn_${share.id}'),
                                onPressed: () => showDialog<bool>(
                                  context: context,
                                  builder: (_) => SmbShareEditSheet(
                                    share: share,
                                    isProtectedDataset:
                                        space.guardrail.isReadOnly,
                                  ),
                                ),
                                icon: const Icon(Icons.edit_note_rounded, size: 16),
                                label: Text(isZh ? '编辑共享' : 'Edit Share'),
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
                            if (vm.shareSpaceUseCase
                                .canSafelyDeleteSpace(space))
                              TextButton.icon(
                                key: Key(
                                  'mobile_delete_space_btn_${space.dataset.name}',
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor:
                                      context.semanticColors.critical,
                                ),
                                onPressed: vm.isReadOnlySession
                                    ? null
                                    : () => _deleteManagedSpace(
                                          context,
                                          vm,
                                          space,
                                          prefs.isProMode,
                                        ),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 16,
                                ),
                                label: Text(isZh ? '删除' : 'Delete'),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
    }

    final sharingVm = Provider.of<SharingAndPoolViewModel?>(context);
    final isPro = prefs.isProMode;
    final hasNfs = sharingVm?.nfsShares.isNotEmpty ?? false;
    final hasS3 = sharingVm?.s3Buckets.isNotEmpty ?? false;
    final supportsS3 = sharingVm?.supportsNativeS3 ?? false;
    final showTreeChip = isPro || _activeTab == 'tree';
    final showNfsChip = isPro || hasNfs || hasS3 || _activeTab == 'nfs';

    return Column(
      children: [
        if (hasSharingPoolVm)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                key: const Key('mobile_spaces_tab_selector'),
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    key: const Key('mobile_spaces_tab_smb'),
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      isPro
                          ? l10n.spacesTabSmb
                          : (isZh ? '共享文件夹' : 'Shared Folders'),
                    ),
                    selected: _activeTab == 'smb',
                    onSelected: (_) => setState(() => _activeTab = 'smb'),
                  ),
                  if (showTreeChip)
                    ChoiceChip(
                      key: const Key('mobile_spaces_tab_tree'),
                      visualDensity: VisualDensity.compact,
                      label: Text(l10n.spacesTabTree),
                      selected: _activeTab == 'tree',
                      onSelected: (_) => setState(() => _activeTab = 'tree'),
                    ),
                  if (showNfsChip)
                    ChoiceChip(
                      key: const Key('mobile_spaces_tab_nfs'),
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        isPro
                            ? (supportsS3
                                ? (isZh ? 'NFS / S3' : 'NFS / S3')
                                : l10n.spacesTabNfs)
                            : (hasS3
                                ? 'NFS / S3'
                                : 'NFS (${sharingVm?.nfsShares.length ?? 0})'),
                      ),
                      selected: _activeTab == 'nfs',
                      onSelected: (_) => setState(() => _activeTab = 'nfs'),
                    ),
                  ChoiceChip(
                    key: const Key('mobile_spaces_tab_accounts'),
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      isPro
                          ? l10n.spacesTabAccounts
                          : (isZh ? '家庭成员' : 'Family'),
                    ),
                    selected: _activeTab == 'accounts',
                    onSelected: (_) => setState(() => _activeTab = 'accounts'),
                  ),
                ],
              ),
            ),
          ),
        Expanded(child: buildMobileSpacesContent()),
      ],
    );
  }
}

class MobileAppsPage extends StatelessWidget {
  const MobileAppsPage({super.key, this.initialTab});

  final String? initialTab;

  @override
  Widget build(BuildContext context) {
    return AppCenterHub(
      isCompactMobile: true,
      initialTab: initialTab,
    );
  }
}

class MobileDevicePage extends StatelessWidget {
  const MobileDevicePage({super.key});

  Widget _sectionHeader(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final conn = context.watch<ConnectionViewModel>();
    final dash = context.watch<DashboardViewModel>();

    return ListView(
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        // ── Section 1: Everyday NAS Management (Simple + Pro) ──
        _sectionHeader(
          context,
          isZh ? 'NAS 日常管理' : 'Everyday NAS Management',
        ),
        Card(
          key: const Key('mobile_everyday_mgmt_card'),
          child: Column(
            children: [
              ListTile(
                key: const Key('mobile_open_protection_hub_btn'),
                dense: true,
                leading: SquircleIconBadge(
                  icon: Icons.verified_user_rounded,
                  color: context.semanticColors.healthy,
                  size: 34,
                ),
                title: Text(
                  isPro
                      ? l10n.storageTabProtection
                      : (isZh ? '备份与同步' : 'Backup & Sync'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  isPro
                      ? (isZh
                          ? '定期快照、云同步、Restic 加密备份、ZFS 复制与 Rsync'
                          : 'Snapshots, Cloud Sync, Restic, ZFS Replication & Rsync')
                      : (isZh
                          ? '本地防误删快照与网盘云端加密备份'
                          : 'Local snapshots & encrypted cloud backup'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/protection'),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('mobile_ops_notifications_btn'),
                dense: true,
                leading: const Icon(Icons.notifications_active_outlined),
                title: Text(
                  isPro
                      ? l10n.opsTabNotifications
                      : (isZh ? '通知与 UPS 保护' : 'Alerts & UPS'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  isPro
                      ? (isZh
                          ? 'SMTP 邮箱预设、告警通道（邮件/Telegram）与静音策略'
                          : 'SMTP email presets, alert channels & muting rules')
                      : (isZh
                          ? '一键邮件故障提醒与 UPS 停电自动安全关机'
                          : '1-step email alerts & USB UPS auto-shutdown'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/ops/notifications'),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('mobile_open_config_vault_btn'),
                dense: true,
                leading: const Icon(Icons.shield_outlined),
                title: Text(
                  isPro
                      ? l10n.navConfigVault
                      : (isZh ? '系统体检与配置备份' : 'Security Audit & Config Backup'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  isZh
                      ? '21 项安全体检评分、系统配置备份恢复（不含照片文件）'
                      : '21-check security audit & OS config backup/restore',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/config-vault'),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('mobile_ops_security_btn'),
                dense: true,
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(
                  isPro
                      ? l10n.opsTabSecurity
                      : (isZh ? '安全与基础设置' : 'Security & Basics'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  isPro
                      ? (isZh
                          ? '2FA 动态口令二维码绑定、WebUI TLS 证书与 ACME'
                          : '2FA TOTP QR setup, TLS certificates & ACME')
                      : (isZh
                          ? '双重验证登录、连接加密证书、时区与强制 HTTPS'
                          : '2FA login, TLS certificate, timezone & HTTPS'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/ops/security'),
              ),
            ],
          ),
        ),

        // ── Section 2: Pro Operations (Pro Mode Only; Simple Mode shows compact signpost) ──
        if (isPro) ...[
          _sectionHeader(
            context,
            isZh ? '高阶系统运维（专业模式）' : 'Pro System Operations',
          ),
          Card(
            key: const Key('mobile_system_ops_launcher_card'),
            child: Column(
              children: [
                ListTile(
                  key: const Key('mobile_ops_services_btn'),
                  dense: true,
                  leading: const Icon(Icons.miscellaneous_services_outlined),
                  title: Text(
                    l10n.opsTabServices,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    isZh
                        ? 'SMB / SSH / UPS / NFS / FTP 启停、自启与核心配置'
                        : 'Start/stop, autostart & configure SMB / SSH / UPS / NFS / FTP',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/device/ops/services'),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('mobile_ops_network_btn'),
                  dense: true,
                  leading: const Icon(Icons.lan_outlined),
                  title: Text(
                    l10n.opsTabNetwork,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    isZh
                        ? '静态 IP / DNS / 虚拟机网桥 br0 与 60 秒防失联回滚'
                        : 'Static IP, DNS, VM bridge br0 & 60s anti-lockout rollback',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/device/ops/network'),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('mobile_ops_automation_btn'),
                  dense: true,
                  leading: const Icon(Icons.schedule_rounded),
                  title: Text(
                    l10n.opsTabAutomation,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    isZh
                        ? '定时任务 Cron、开关机脚本与系统启动环境回滚'
                        : 'Cron jobs, Init/Shutdown scripts & Boot Environments',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/device/ops/automation'),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('mobile_ops_general_btn'),
                  dense: true,
                  leading: const Icon(Icons.tune_rounded),
                  title: Text(
                    l10n.opsTabGeneral,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    isZh
                        ? '时区、强制 HTTPS 跳转、NTP 校时与 API 密钥管理'
                        : 'Timezone, Force HTTPS redirect, NTP & API keys',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/device/ops/general'),
                ),
                if (Provider.of<SharingAndPoolViewModel?>(
                      context,
                      listen: false,
                    ) !=
                    null) ...[
                  const Divider(height: 1),
                  ListTile(
                    key: const Key('mobile_import_pool_btn'),
                    dense: true,
                    leading: const Icon(Icons.drive_folder_upload_rounded),
                    title: Text(
                      isZh ? '导入已有 ZFS 存储池' : 'Import Existing ZFS Pool',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      isZh
                          ? '扫描离线盘位中的存量 ZFS 池并安全上线'
                          : 'Scan attached drives for importable ZFS pools',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => PoolImportWizardSheet.show(context),
                  ),
                ],
              ],
            ),
          ),
          if (dash.snapshot != null) ...[
            const SizedBox(height: 12),
            const ApiCompatibilityMatrixCard(),
          ],
        ] else
          const ProModeSignpostBanner(
            signpostId: 'mobile_ops_pro',
            margin: EdgeInsets.only(top: 12),
            messageZh: '需要管理系统服务 (SSH/NFS)、静态 IP/网桥、定时脚本、启动环境回滚或导入旧存储池？',
            messageEn: 'Need System Services, Static IP/Bridge, Cron/Boot Envs, or Pool Import?',
          ),

        // ── Section 3: Client App Preferences & Connection ──
        _sectionHeader(
          context,
          isZh ? '客户端偏好与连接' : 'App Preferences & Connection',
        ),
        Card(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isZh ? '界面工作模式' : 'Workspace Mode',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    const WorkspaceModeSwitcher(compact: true),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (conn.accessMode != SessionAccessMode.serverReadOnly) ...[
                SwitchListTile(
                  key: const Key('mobile_readonly_lock_switch'),
                  title: Text(
                    isZh ? '只读安全保护锁' : 'Read-Only Safety Lock',
                  ),
                  subtitle: Text(
                    conn.isReadOnlySession
                        ? l10n.readOnlyBadgeClient
                        : l10n.loginModeFullAdminTitle,
                  ),
                  value: conn.isReadOnlySession,
                  onChanged: (lock) async {
                    if (lock) {
                      await conn.setClientReadOnly(true);
                      return;
                    }
                    if (await conn.vaultService.isBiometricLockEnabled()) {
                      if (!context.mounted) return;
                      final ok = await conn.vaultService.authenticateBiometric(
                        isZh
                            ? '请验证身份以解锁 TrueNAS 完整管理权限'
                            : 'Authenticate to unlock Full Management',
                      );
                      if (!ok) return;
                    }
                    await conn.setClientReadOnly(false);
                  },
                ),
                const Divider(height: 1),
              ],
              ListTile(
                key: const Key('settings_refresh_preset_tile'),
                title: Text(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '面板自动刷新频率'
                      : 'Auto-Refresh Frequency',
                ),
                subtitle: Text(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '切后台自动暂停省电，实时告警推送始终开启'
                      : 'Pauses in background to save battery; alert push stays active',
                ),
                trailing: DropdownButton<DashboardRefreshPreset>(
                  key: const Key('settings_refresh_preset_dropdown'),
                  value: prefs.refreshPreset,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final p in DashboardRefreshPreset.values)
                      DropdownMenuItem(
                        value: p,
                        child: Text(
                          p.shortBadge(
                            isZh:
                                Localizations.localeOf(context).languageCode ==
                                    'zh',
                          ),
                        ),
                      ),
                  ],
                  onChanged: (p) {
                    if (p == null) return;
                    prefs.setRefreshPreset(p);
                    dash.setRefreshPreset(p);
                  },
                ),
              ),
              const Divider(height: 1),
              ListTile(
                title: Text(l10n.settingsLanguage),
                trailing: DropdownButton<String>(
                  value: prefs.locale?.languageCode ?? 'system',
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(
                      value: 'system',
                      child: Text(l10n.settingsThemeSystem),
                    ),
                    const DropdownMenuItem(value: 'en', child: Text('English')),
                    const DropdownMenuItem(value: 'zh', child: Text('中文')),
                  ],
                  onChanged: (v) {
                    if (v == 'system') {
                      prefs.setLocale(null);
                    } else if (v != null) {
                      prefs.setLocale(Locale(v));
                    }
                  },
                ),
              ),
              const Divider(height: 1),
              ListTile(
                title: Text(l10n.settingsAppearance),
                trailing: DropdownButton<ThemeMode>(
                  value: prefs.themeMode,
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text(l10n.settingsThemeSystem),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text(l10n.settingsThemeLight),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text(l10n.settingsThemeDark),
                    ),
                  ],
                  onChanged: (m) {
                    if (m != null) prefs.setThemeMode(m);
                  },
                ),
              ),
              if (prefs.biometricSupported) ...[
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(l10n.settingsBiometricLock),
                  value: prefs.biometricLockEnabled,
                  onChanged: prefs.setBiometricLockEnabled,
                ),
              ],
              if (Platform.isAndroid) ...[
                const Divider(height: 1),
                SwitchListTile(
                  key: const Key('mobile_flag_secure_switch'),
                  title: Text(
                    Localizations.localeOf(context).languageCode == 'zh'
                        ? '隐私防截屏保护'
                        : 'Screen Capture Protection',
                  ),
                  subtitle: Text(
                    Localizations.localeOf(context).languageCode == 'zh'
                        ? '开启后将禁止系统截屏/录屏并隐藏最近任务缩略图（默认关闭）'
                        : 'Block screenshots/screen recording and hide recent-apps previews (off by default)',
                  ),
                  value: prefs.screenCaptureProtectionEnabled,
                  onChanged: prefs.setScreenCaptureProtectionEnabled,
                ),
              ],
              const Divider(height: 1),
              ListTile(
                key: const Key('open_servers_tofu_manager_btn'),
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(
                  prefs.isProMode
                      ? (Localizations.localeOf(context).languageCode == 'zh'
                          ? '已保存的服务器与受信任证书 (TOFU)'
                          : 'Saved Servers & Trusted Certificates (TOFU)')
                      : (Localizations.localeOf(context).languageCode == 'zh'
                          ? '已保存的服务器与受信任证书'
                          : 'Saved Servers & Trusted Certificates'),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openSavedServersAndTofuSheet(context),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('settings_reopen_welcome_guide_btn'),
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '重新查看新手入门指南'
                      : 'Reopen Quick Start Guide',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => TrueNasInstallGuideSheet.show(context),
              ),
            ],
          ),
        ),
        if (dash.snapshot != null) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('device_reboot_nas_btn'),
                onPressed: dash.isReadOnlySession
                    ? null
                    : () => runSystemPowerFlow(
                          context,
                          dash,
                          isShutdown: false,
                          showTech: prefs.isProMode,
                        ),
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: Text(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '重启 NAS'
                      : 'Reboot NAS',
                ),
              ),
              OutlinedButton.icon(
                key: const Key('device_shutdown_nas_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.semanticColors.critical,
                ),
                onPressed: dash.isReadOnlySession
                    ? null
                    : () => runSystemPowerFlow(
                          context,
                          dash,
                          isShutdown: true,
                          showTech: prefs.isProMode,
                        ),
                icon: const Icon(Icons.power_settings_new_rounded, size: 18),
                label: Text(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '安全关机'
                      : 'Shut Down NAS',
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: dash.openNativeWebUi,
          icon: const Icon(Icons.open_in_new_rounded),
          label: Text(l10n.dashboardOpenNativeUi),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          key: const Key('mobile_disconnect_btn'),
          onPressed: () => runDisconnectFlow(context, conn, dash),
          icon: const Icon(Icons.logout_rounded),
          label: Text(l10n.dashboardDisconnect),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const PoolDeckLogo(size: 32),
            title: Text(l10n.settingsAbout),
            subtitle: Text(l10n.settingsAboutBody),
          ),
        ),
      ],
    );
  }
}
