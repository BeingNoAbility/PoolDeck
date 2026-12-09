import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/app_center_hub.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/m2_wizards.dart';
import 'package:pooldeck/ui/core/widgets/m3_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class DesktopStoragePage extends StatelessWidget {
  const DesktopStoragePage({super.key});

  void _openCreatePoolSheet(BuildContext context) {
    PoolCreationWizardDialog.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final snapshot = vm.snapshot;
    if (snapshot == null) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.dashboardPoolsTitle,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (snapshot.unusedDisks.isNotEmpty)
              FilledButton.icon(
                key: const Key('desktop_storage_create_pool_btn'),
                onPressed: vm.isReadOnlySession
                    ? null
                    : () => _openCreatePoolSheet(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.poolCreateAction),
              ),
          ],
        ),
        const SizedBox(height: 14),
        for (final pool in snapshot.pools) ...[
          PoolCapacityAndBaysCard(
            pool: pool,
            allDisks: snapshot.physicalDisks,
            scrubTask: snapshot.scrubTaskForPool(pool.dto.name),
            faultyCandidates: vm.faultyDisksForPool(pool.dto.id),
            showTechnicalDetails: prefs.showTechnicalDetails,
            showGuardrailReasons: true,
            onRunScrub: vm.isReadOnlySession
                ? null
                : () => runPoolScrubFlow(
                      context,
                      vm,
                      pool.dto,
                      prefs.showTechnicalDetails,
                    ),
            onOpenNativeWebUi: pool.guardrail.isReadOnly
                ? () => vm.openNativeWebUi(pool.guardrail.nativeWebUiUri)
                : null,
          ),
          const SizedBox(height: 16),
        ],
        if (snapshot.unusedDisks.isNotEmpty) ...[
          UnusedDriveBaysTray(
            unusedDisks: snapshot.unusedDisks,
            onCreatePool: vm.canCreatePool
                ? () => _openCreatePoolSheet(context)
                : null,
            onWipeDisk: vm.canWipeUnusedDisks
                ? (disk) => runWipeUnusedDiskFlow(
                      context,
                      vm,
                      disk,
                      prefs.showTechnicalDetails,
                    )
                : null,
          ),
          const SizedBox(height: 20),
        ],
        if (snapshot.zvols.isNotEmpty) ...[
          Text(
            '${l10n.storageZvolsTitle} (${snapshot.zvols.length})',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: snapshot.zvols
                .map(
                  (zvol) => SizedBox(
                    width: 296,
                    child: PoolDeckHoverCard(
                      key: Key('storage_zvol_${zvol.id}'),
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          SquircleIconBadge(
                            icon: Icons.sd_storage_outlined,
                            color: theme.colorScheme.primary,
                            size: 38,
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
                                const SizedBox(height: 3),
                                Text(
                                  '${PoolDeckFormatters.formatBytes(zvol.usedBytes)} • ZVOL',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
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
      ],
      ),
    );
  }
}

/// Master-Detail Desktop Spaces view with 4-in-1 Creation, live Family
/// Permission Matrix, Family Connection Cards, Guardrails, and 1-Click SMB Mount.
class DesktopSpacesPage extends StatefulWidget {
  const DesktopSpacesPage({super.key});

  @override
  State<DesktopSpacesPage> createState() => _DesktopSpacesPageState();
}

class _DesktopSpacesPageState extends State<DesktopSpacesPage> {
  String? _selectedId;
  bool _showAllTree = false;
  final Map<String, Map<int, FamilyAccessLevel>> _draftAccessBySpace = {};

  Map<int, FamilyAccessLevel> _currentAccessFor(DatasetSpaceSummary space) {
    return _draftAccessBySpace.putIfAbsent(
      space.dataset.id,
      () => Map<int, FamilyAccessLevel>.from(space.familyAccess),
    );
  }

  Future<void> _savePermissions(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space,
    bool showTech,
  ) async {
    final access = _currentAccessFor(space);
    final plan = vm.shareSpaceUseCase.buildUpdatePermissionsPlan(
      space: space,
      accessByUid: access,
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
          accessByUid: access,
        ),
      ),
    );
    if (ok == true && mounted) {
      _draftAccessBySpace.remove(space.dataset.id);
      await vm.refresh();
    }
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
      if (mounted) {
        setState(() => _selectedId = null);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final colors = context.semanticColors;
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
    final familyMembers = snap?.familyMembers ?? const [];

    final selectedItem = items.isEmpty
        ? null
        : items.firstWhere(
            (it) =>
                it.itemKey == _selectedId ||
                it.backingDataset.dataset.id == _selectedId,
            orElse: () => items.first,
          );
    final selected = selectedItem?.backingDataset;
    final selectedShare = selectedItem?.focusedShare ?? selected?.smbShare;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left Master List + Create Space & Add Family Member Toolbar
        SizedBox(
          width: 340,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                        if (familyMembers.isNotEmpty)
                          OutlinedButton.icon(
                            key: const Key('desktop_manage_family_btn'),
                            onPressed: vm.canManageFamilyMembers
                                ? () => ManageFamilyMembersDialog.show(context)
                                : null,
                            icon: const Icon(
                              Icons.manage_accounts_outlined,
                              size: 18,
                            ),
                            label: Text(
                              isZh ? '管理成员' : 'Manage Members',
                            ),
                          ),
                      ],
                    ),
                    if (showViewToggle) ...[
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
                              setState(() => _showAllTree = s.first),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                  children: [
                    for (final item in items) ...[
                      Builder(
                        builder: (context) {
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
                              clipBehavior: Clip.antiAlias,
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
                                                  isZh
                                                      ? '子目录 · ${item.backingDatasetTitle}'
                                                      : 'Subfolder · ${item.backingDatasetTitle}',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        fontSize: 10.5,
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
                                        ),
                                        if (share != null && !share.browsable)
                                          Chip(
                                            visualDensity:
                                                VisualDensity.compact,
                                            label: Text(
                                              l10n.spacesHiddenShareBadge,
                                              style:
                                                  const TextStyle(fontSize: 10),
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
                                                  const TextStyle(fontSize: 10),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  setState(() => _selectedId = item.itemKey);
                                  if (space.acl == null) {
                                    vm.hydrateDatasetAcl(space.dataset.id);
                                  }
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        // Right Detail Inspector
        Expanded(
          child: selectedItem == null || selected == null
              ? Center(
                  child: Text(
                    isZh ? '暂未发现共享空间' : 'No shared spaces yet',
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            selectedItem.displayName,
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (selectedItem.isSubdirectoryShare)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .secondaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.subdirectory_arrow_right_rounded,
                                    size: 14,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSecondaryContainer,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isZh
                                        ? '子目录共享 · 归属 ${selectedItem.backingDatasetTitle}'
                                        : 'Subfolder Share · in ${selectedItem.backingDatasetTitle}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSecondaryContainer,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          GuardrailBadge(assessment: selected.guardrail),
                          if (selectedItem.plainDescription.isNotEmpty)
                            Container(
                              key: const Key('space_detail_plain_description'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                selectedItem.plainDescription,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          OutlinedButton.icon(
                            key: const Key('space_browse_files_btn'),
                            onPressed: (!selected.dataset.locked &&
                                    selectedItem.browsePath.startsWith('/mnt/'))
                                ? () => showPoolDeckActionSheet<void>(
                                      context: context,
                                      desktopWidth: 620,
                                      builder: (_) => SpaceFileBrowserSheet(
                                        space: selected,
                                        initialRootPath:
                                            selectedItem.browsePath,
                                        titleOverride: selectedItem.displayName,
                                        smbShareNameOverride:
                                            selectedShare?.name,
                                      ),
                                    )
                                : null,
                            icon: const Icon(
                              Icons.folder_open_rounded,
                              size: 16,
                            ),
                            label: Text(isZh ? '浏览文件' : 'Browse Files'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('desktop_time_machine_btn'),
                            onPressed: () => showPoolDeckActionSheet<void>(
                              context: context,
                              desktopWidth: 580,
                              builder: (_) =>
                                  TimeMachineDialog(space: selected),
                            ),
                            icon: const Icon(Icons.history_rounded, size: 16),
                            label: Text(l10n.timeMachineAction),
                          ),
                          if (selectedShare != null)
                            OutlinedButton.icon(
                              key: const Key('desktop_family_card_btn'),
                              onPressed: () => _openFamilyCard(
                                context,
                                vm,
                                selectedShare.name,
                                space: selected,
                              ),
                              icon: const Icon(Icons.share_rounded, size: 16),
                              label: Text(l10n.familyCardAction),
                            ),
                          if (selectedShare != null &&
                              vm.supportsOneClickSmbMount)
                            FilledButton.icon(
                              onPressed: () async {
                                final ok = await vm.mountSmbShare(
                                  selectedShare.name,
                                  space: selected,
                                );
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? (isZh
                                              ? '已在系统文件管理器打开共享：${selectedShare.name}'
                                              : 'Opened share ${selectedShare.name}')
                                          : (isZh
                                              ? '未能拉起系统文件管理器，请使用“发给家人的连接卡片”手动连接'
                                              : 'Could not launch OS SMB mount'),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.drive_folder_upload_rounded,
                                size: 18,
                              ),
                              label: Text(l10n.mountSmbAction),
                            ),
                          if (!selectedItem.isSubdirectoryShare &&
                              vm.shareSpaceUseCase
                                  .canSafelyDeleteSpace(selected))
                            TextButton.icon(
                              key: const Key('desktop_delete_space_btn'),
                              style: TextButton.styleFrom(
                                foregroundColor: colors.critical,
                              ),
                              onPressed: vm.isReadOnlySession
                                  ? null
                                  : () => _deleteManagedSpace(
                                        context,
                                        vm,
                                        selected,
                                        prefs.showTechnicalDetails,
                                      ),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 16,
                              ),
                              label: Text(isZh ? '删除空间' : 'Delete Space'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        selectedItem.isSubdirectoryShare
                            ? (isZh
                                ? '共享路径: ${selectedItem.browsePath}  •  归属数据集: ${selected.dataset.name}'
                                : 'Share path: ${selectedItem.browsePath}  •  Parent dataset: ${selected.dataset.name}')
                            : (isZh
                                ? '数据集: ${selected.dataset.name}  •  挂载路径: ${selected.dataset.mountpoint}'
                                : 'Dataset: ${selected.dataset.name}  •  Mountpoint: ${selected.dataset.mountpoint}'),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontFamilyFallback: kPoolDeckMonoFontFallback,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        selectedItem.isSubdirectoryShare
                            ? (isZh
                                ? '归属数据集已用: ${PoolDeckFormatters.formatBytes(selected.dataset.usedBytes)} • 可用空间: ${PoolDeckFormatters.formatBytes(selected.dataset.availableBytes)}'
                                : 'Parent dataset used: ${PoolDeckFormatters.formatBytes(selected.dataset.usedBytes)} • Available: ${PoolDeckFormatters.formatBytes(selected.dataset.availableBytes)}')
                            : (isZh
                                ? '已用空间: ${PoolDeckFormatters.formatBytes(selected.dataset.usedBytes)} • 可用空间: ${PoolDeckFormatters.formatBytes(selected.dataset.availableBytes)}'
                                : 'Used: ${PoolDeckFormatters.formatBytes(selected.dataset.usedBytes)} • Available: ${PoolDeckFormatters.formatBytes(selected.dataset.availableBytes)}'),
                      ),
                      if (!selectedItem.isSubdirectoryShare &&
                          selected.effectiveSmbShares.length > 1) ...[
                        const SizedBox(height: 12),
                        Text(
                          isZh
                              ? '此数据集下发布的全部 SMB 共享 (${selected.effectiveSmbShares.length})'
                              : 'SMB Shares Hosted in This Dataset (${selected.effectiveSmbShares.length})',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final sub in selected.effectiveSmbShares)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(
                                  Icons.folder_shared_outlined,
                                  size: 15,
                                ),
                                label: Text(sub.name),
                                onPressed: !selected.dataset.locked &&
                                        sub.path.startsWith('/mnt/')
                                    ? () => showPoolDeckActionSheet<void>(
                                          context: context,
                                          desktopWidth: 620,
                                          builder: (_) => SpaceFileBrowserSheet(
                                            space: selected,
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
                      if (prefs.showTechnicalDetails) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          key: const Key('space_tech_details_chips'),
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (selected.dataset.recordSize.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'recordsize: ${selected.dataset.recordSize}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (selected.dataset.compression.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'compression: ${selected.dataset.compression}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (selected.dataset.aclType.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'acltype: ${selected.dataset.aclType}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (selected.dataset.isEncrypted)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  selected.dataset.locked
                                      ? 'ENCRYPTED (LOCKED)'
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
                      const SizedBox(height: 22),

                      if (selectedItem.isSubdirectoryShare)
                        Card(
                          key: const Key('desktop_subdir_share_info_card'),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.subdirectory_arrow_right_rounded,
                                      size: 18,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      isZh
                                          ? '子目录 SMB 共享说明'
                                          : 'Subdirectory SMB Share',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  isZh
                                      ? '该共享指向数据集「${selected.dataset.name}」内的子目录（${selectedItem.browsePath}）。文件浏览、SMB 挂载和家庭连接卡片均直接定位此子目录；ZFS 快照与数据集级 ACL 权限归属于父数据集，为防误删同级数据已隐藏整数据集删除操作。'
                                      : 'This SMB share exports subfolder "${selectedItem.browsePath}" inside dataset "${selected.dataset.name}". Browsing, SMB mounting, and Family Cards target this subfolder directly; ZFS snapshots and dataset ACLs belong to the parent dataset.',
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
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
                                        label: Text(
                                          isZh
                                              ? '打开 TrueNAS SMB 共享设置'
                                              : 'Open TrueNAS SMB Settings',
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (selected.guardrail.isReadOnly)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.guardrailReadOnlyLabel,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        color: colors.protected,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 6),
                                Text(l10n.guardrailReadOnlyTooltip),
                                const SizedBox(height: 8),
                                for (final reason
                                    in selected.guardrail
                                        .localizedReasons(isZh: isZh))
                                  Text('• $reason'),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () => vm.openNativeWebUi(
                                    selected.guardrail.nativeWebUiUri,
                                  ),
                                  icon: const Icon(Icons.open_in_new_rounded),
                                  label: Text(l10n.actionOpenNative),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        l10n.familyMembersTitle,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    FilledButton.icon(
                                      key: const Key('desktop_save_acl_btn'),
                                      onPressed: (familyMembers.isEmpty ||
                                              vm.isReadOnlySession)
                                          ? null
                                          : () => _savePermissions(
                                                context,
                                                vm,
                                                selected,
                                                prefs.showTechnicalDetails,
                                              ),
                                      icon: const Icon(
                                        Icons.save_outlined,
                                        size: 18,
                                      ),
                                      label: Text(l10n.spaceSavePermissions),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                FamilyPermissionMatrixEditor(
                                  familyMembers: familyMembers,
                                  accessByUid: _currentAccessFor(selected),
                                  onChanged: (uid, level) {
                                    setState(() {
                                      _currentAccessFor(selected)[uid] = level;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class DesktopAppsPage extends StatelessWidget {
  const DesktopAppsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppCenterHub(isCompactMobile: false);
  }
}

class DesktopSettingsPage extends StatelessWidget {
  const DesktopSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prefs = context.watch<AppPreferencesViewModel>();
    final dash = context.watch<DashboardViewModel>();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final colors = context.semanticColors;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(l10n.transparencyToggleLabel),
                  subtitle: Text(l10n.transparencyToggleHint),
                  value: prefs.showTechnicalDetails,
                  onChanged: prefs.setShowTechnicalDetails,
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(l10n.settingsLanguage),
                  trailing: SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'system',
                        label: Text(l10n.settingsThemeSystem),
                      ),
                      const ButtonSegment(value: 'en', label: Text('English')),
                      const ButtonSegment(value: 'zh', label: Text('中文')),
                    ],
                    selected: {prefs.locale?.languageCode ?? 'system'},
                    onSelectionChanged: (s) {
                      final code = s.first;
                      prefs.setLocale(code == 'system' ? null : Locale(code));
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(l10n.settingsAppearance),
                  trailing: SegmentedButton<ThemeMode>(
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text(l10n.settingsThemeSystem),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text(l10n.settingsThemeLight),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text(l10n.settingsThemeDark),
                      ),
                    ],
                    selected: {prefs.themeMode},
                    onSelectionChanged: (s) => prefs.setThemeMode(s.first),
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
                    key: const Key('desktop_flag_secure_switch'),
                    title: Text(
                      isZh ? '隐私防截屏保护' : 'Screen Capture Protection',
                    ),
                    subtitle: Text(
                      isZh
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
                    isZh
                        ? '已保存的服务器与 TOFU 证书管理'
                        : 'Saved Servers & TOFU TLS Certificates',
                  ),
                  subtitle: Text(
                    isZh
                        ? '查看或清除本地保存的 NAS 档案与自签名证书指纹'
                        : 'Inspect or clear saved NAS profiles and pinned SHA-256 fingerprints',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openSavedServersAndTofuSheet(
                    context,
                    desktopWidth: 580,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(l10n.settingsAbout),
                  subtitle: Text(l10n.settingsAboutBody),
                ),
              ],
            ),
          ),
        ),
        if (dash.snapshot != null) ...[
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZh ? '主机电源控制（高危运维）' : 'NAS Power Control',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isZh
                          ? '通过 TrueNAS 官方中间件安全刷盘并重启或关闭服务器（需输入主机名二次确认）。'
                          : 'Gracefully flush ZFS caches and reboot or shut down TrueNAS (requires typed hostname confirmation).',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 12),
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
                                    showTech: prefs.showTechnicalDetails,
                                  ),
                          icon: const Icon(Icons.restart_alt_rounded, size: 18),
                          label: Text(isZh ? '重启 NAS' : 'Reboot NAS'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('device_shutdown_nas_btn'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.critical,
                          ),
                          onPressed: dash.isReadOnlySession
                              ? null
                              : () => runSystemPowerFlow(
                                    context,
                                    dash,
                                    isShutdown: true,
                                    showTech: prefs.showTechnicalDetails,
                                  ),
                          icon: const Icon(
                            Icons.power_settings_new_rounded,
                            size: 18,
                          ),
                          label: Text(isZh ? '安全关机' : 'Shut Down NAS'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
