import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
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
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/dataset_edit_and_unlock_sheet.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/ops/service_config_sheets.dart';
import 'package:pooldeck/ui/protection/data_protection_hub_view.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/sharing/nfs_and_block_shares_view.dart';
import 'package:pooldeck/ui/sharing/smb_live_sessions_card.dart';
import 'package:pooldeck/ui/sharing/smb_share_edit_sheet.dart';
import 'package:pooldeck/ui/sharing/webshare_card.dart';
import 'package:pooldeck/ui/storage/pool_lifecycle_sheets.dart';
import 'package:pooldeck/ui/storage/smart_self_tests_card.dart';
import 'package:pooldeck/ui/storage/storage_datasets_and_zvols_view.dart';
import 'package:provider/provider.dart';

class DesktopStoragePage extends StatefulWidget {
  const DesktopStoragePage({
    super.key,
    this.initialTab,
    this.focusPool,
  });

  final String? initialTab;
  final String? focusPool;

  @override
  State<DesktopStoragePage> createState() => _DesktopStoragePageState();
}

class _DesktopStoragePageState extends State<DesktopStoragePage> {
  late String _activeTab;

  String _normalizeTab(String? raw) => switch (raw?.trim().toLowerCase()) {
        'datasets' || 'tree' || 'zvols' => 'datasets',
        'protection' || 'backup' => 'protection',
        _ => 'pools',
      };

  @override
  void initState() {
    super.initState();
    _activeTab = _normalizeTab(widget.initialTab);
  }

  @override
  void didUpdateWidget(covariant DesktopStoragePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null) {
      _activeTab = _normalizeTab(widget.initialTab);
    }
  }

  void _openCreatePoolSheet(BuildContext context) {
    PoolCreationWizardDialog.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final snapshot = vm.snapshot;
    if (snapshot == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final isPro = prefs.isProMode;
    final hasSharingPoolVm =
        Provider.of<SharingAndPoolViewModel?>(context, listen: false) != null;
    final opsVm = Provider.of<SystemOpsViewModel?>(context);
    final netAutoVm = Provider.of<NetworkAndAutomationViewModel?>(context);
    final careAssessment = (opsVm != null && netAutoVm != null)
        ? const RecommendedCarePackUseCase().assess(
            snapshot: snapshot,
            generalConfig: opsVm.generalConfig,
            ntpServers: opsVm.ntpServers,
            cronJobs: netAutoVm.cronJobs,
            isZh: isZh,
          )
        : null;

    final exportedZpoolDisks =
        snapshot.unusedDisks.where((d) => d.hasExportedZpool).toList();
    final showDatasetsTab = isPro || _activeTab == 'datasets';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(26, 18, 26, 10),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<String>(
                  key: const Key('desktop_storage_tab_selector'),
                  segments: [
                    ButtonSegment(
                      value: 'pools',
                      icon: const Icon(Icons.storage_rounded, size: 16),
                      label: Text(
                        isPro
                            ? l10n.storageTabPools
                            : (isZh ? '存储池与盘位' : 'Pools & Bays'),
                      ),
                    ),
                    if (showDatasetsTab)
                      ButtonSegment(
                        value: 'datasets',
                        icon: const Icon(Icons.account_tree_outlined, size: 16),
                        label: Text(
                          isZh ? '数据集与 ZVOL' : 'Datasets & ZVOLs',
                        ),
                      ),
                    ButtonSegment(
                      value: 'protection',
                      icon: const Icon(Icons.verified_user_outlined, size: 16),
                      label: Text(
                        isPro
                            ? l10n.storageTabProtection
                            : (isZh ? '备份与同步' : 'Backup & Sync'),
                      ),
                    ),
                  ],
                  selected: {_activeTab},
                  onSelectionChanged: (s) =>
                      setState(() => _activeTab = s.first),
                ),
                if (_activeTab == 'pools')
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (hasSharingPoolVm)
                        OutlinedButton.icon(
                          key: const Key('desktop_storage_import_pool_btn'),
                          onPressed: () => PoolImportWizardSheet.show(context),
                          icon: const Icon(
                            Icons.drive_folder_upload_rounded,
                            size: 18,
                          ),
                          label: Text(isZh ? '导入已有池' : 'Import Pool'),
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
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (_activeTab) {
            'datasets' => const StorageDatasetsAndZvolsView(),
            'protection' => const DataProtectionHubView(),
            _ => SingleChildScrollView(
                padding: const EdgeInsets.all(26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasSharingPoolVm && exportedZpoolDisks.isNotEmpty) ...[
                      Container(
                        key: const Key('desktop_exported_zpool_smart_banner'),
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer
                              .withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.drive_folder_upload_rounded,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                isZh
                                    ? '检测到 ${exportedZpoolDisks.length} 块硬盘带有离线 ZFS 存储池，可直接无损导入上线，无需格式化。'
                                    : '${exportedZpoolDisks.length} drive(s) carry an existing exported ZFS pool ready for non-destructive import.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.tonalIcon(
                              onPressed: () => PoolImportWizardSheet.show(context),
                              icon: const Icon(Icons.drive_folder_upload_rounded, size: 17),
                              label: Text(isZh ? '导入已有池' : 'Import Pool'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Text(
                      l10n.dashboardPoolsTitle,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < snapshot.pools.length; i++) ...[
                      PoolCapacityAndBaysCard(
                        pool: snapshot.pools[i],
                        allDisks: snapshot.physicalDisks,
                        scrubTask:
                            snapshot.scrubTaskForPool(snapshot.pools[i].dto.name),
                        faultyCandidates:
                            vm.faultyDisksForPool(snapshot.pools[i].dto.id),
                        isProMode: prefs.isProMode,
                        showGuardrailReasons: true,
                        expandBaysByDefault: widget.focusPool != null
                            ? snapshot.pools[i].dto.name == widget.focusPool
                            : (i == 0 ? null : false),
                        onRunScrub: vm.isReadOnlySession
                            ? null
                            : () => runPoolScrubFlow(
                                  context,
                                  vm,
                                  snapshot.pools[i].dto,
                                  prefs.isProMode,
                                ),
                        onOpenNativeWebUi: snapshot.pools[i].guardrail.isReadOnly
                            ? () => vm.openNativeWebUi(
                                  snapshot.pools[i].guardrail.nativeWebUiUri,
                                )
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
                                  prefs.isProMode,
                                )
                            : null,
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (isPro) ...[
                      const SmartSelfTestsCard(),
                      const SizedBox(height: 16),
                    ] else if (snapshot.pools.isNotEmpty) ...[
                      StorageAutoCareChip(
                        isHealthyAndConfigured:
                            careAssessment?.isFullyCovered ?? false,
                        summaryText: (careAssessment?.isFullyCovered ?? false)
                            ? (isZh
                                ? '存储自动养护运行中：月度数据校验、固态盘优化与定时硬盘体检均已就绪'
                                : 'Storage Auto-Care active: Scrub, Auto-TRIM & SMART self-tests ready')
                            : (isZh
                                ? '存储自动养护与硬盘定期体检（还有 ${careAssessment?.pendingCount ?? 1} 项推荐开启）'
                                : 'Storage Auto-Care & Scheduled Disk Self-Tests (${careAssessment?.pendingCount ?? 1} pending)'),
                        actionLabel: isZh ? '查看 / 一键配置' : 'Manage',
                        onTap: () => RecommendedCarePackSheet.show(context),
                      ),
                      const SizedBox(height: 16),
                    ],
                    const ProModeSignpostBanner(
                      signpostId: 'storage_pro',
                      messageZh: '需要查看底层 ZFS 数据集与块存储卷 (ZVOL) 或精细调整 S.M.A.R.T. 硬盘自检计划？',
                      messageEn: 'Need ZFS datasets/ZVOLs or custom S.M.A.R.T. self-test schedules?',
                    ),
                  ],
                ),
              ),
          },
        ),
      ],
    );
  }
}

/// Master-Detail Desktop Spaces view with 4-in-1 Creation, live Family
/// Permission Matrix, Family Connection Cards, Guardrails, 1-Click SMB Mount,
/// plus NFS/Block Storage & Users/Groups tabs.
class DesktopSpacesPage extends StatefulWidget {
  const DesktopSpacesPage({super.key, this.initialTab});

  final String? initialTab;

  @override
  State<DesktopSpacesPage> createState() => _DesktopSpacesPageState();
}

class _DesktopSpacesPageState extends State<DesktopSpacesPage> {
  String? _selectedId;
  late String _activeTab; // smb, tree, nfs, accounts
  bool get _showAllTree => _activeTab == 'tree';
  set _showAllTree(bool v) => _activeTab = v ? 'tree' : 'smb';
  final Set<String> _expandedTreeIds = {};
  bool _expandSystemGroup = false;
  final Map<String, Map<int, FamilyAccessLevel>> _draftAccessBySpace = {};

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
  void didUpdateWidget(covariant DesktopSpacesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null) {
      _activeTab = _normalizeSpacesTab(widget.initialTab);
    }
  }

  void _collectExpandableIds(List<DatasetTreeNode> nodes, Set<String> out) {
    for (final n in nodes) {
      if (n.hasExpandableChildren) {
        out.add(n.space.dataset.name);
        _collectExpandableIds(n.children, out);
      }
    }
  }

  Map<int, FamilyAccessLevel> _currentAccessFor(DatasetSpaceSummary space) {
    return _draftAccessBySpace.putIfAbsent(
      space.dataset.id,
      () => Map<int, FamilyAccessLevel>.from(space.familyAccess),
    );
  }

  bool _isAccessDirty(DatasetSpaceSummary space) {
    final draft = _draftAccessBySpace[space.dataset.id];
    if (draft == null) return false;
    final original = space.familyAccess;
    final allUids = <int>{...draft.keys, ...original.keys};
    for (final uid in allUids) {
      final d = draft[uid] ?? FamilyAccessLevel.hidden;
      final o = original[uid] ?? FamilyAccessLevel.hidden;
      if (d != o) return true;
    }
    return false;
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
    final isTreeMode = _showAllTree || sharedItems.isEmpty;
    final datasetTree = snap?.datasetTree ??
        (
          userRoots: const <DatasetTreeNode>[],
          systemRoots: const <DatasetTreeNode>[],
        );
    final familyMembers = snap?.familyMembers ?? const [];
    final allSelectableItems = <SharedSpaceViewItem>[
      ...sharedItems,
      ...treeItems,
    ];

    final selectedItem = items.isEmpty
        ? null
        : allSelectableItems.firstWhere(
            (it) =>
                it.itemKey == _selectedId ||
                it.backingDataset.dataset.id == _selectedId,
            orElse: () => items.first,
          );
    final selected = selectedItem?.backingDataset;
    final selectedShare = selectedItem?.focusedShare ?? selected?.smbShare;

    final allExpandableIds = <String>{};
    _collectExpandableIds(datasetTree.userRoots, allExpandableIds);
    _collectExpandableIds(datasetTree.systemRoots, allExpandableIds);
    final anyExpanded = _expandedTreeIds.isNotEmpty || _expandSystemGroup;

    Widget buildDesktopTreeNode(DatasetTreeNode node, {int depth = 0}) {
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
          (isZh
              ? '${node.totalDescendantCount} 个子数据集'
              : '${node.totalDescendantCount} child'),
        if (node.subdirectoryShares.isNotEmpty)
          (isZh
              ? '${node.subdirectoryShares.length} 个子目录共享'
              : '${node.subdirectoryShares.length} subfolder shares'),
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
                setState(() => _selectedId = dsItem.itemKey);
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
            setState(() {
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
                  isZh ? '查看父数据集详情' : 'Inspect Parent Dataset',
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
                  setState(() => _selectedId = dsItem.itemKey);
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
                            setState(() => _selectedId = subItem.itemKey);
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
                  buildDesktopTreeNode(child, depth: depth + 1),
              ],
            ],
          ),
        ),
      );
    }

    final hasSharingPoolVm =
        Provider.of<SharingAndPoolViewModel?>(context, listen: false) != null;

    Widget buildBody() {
      if (_activeTab == 'nfs' && hasSharingPoolVm) {
        return const NfsAndBlockSharesView();
      }
      if (_activeTab == 'accounts' && hasSharingPoolVm) {
        return const UsersAndGroupsView();
      }
      return Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: const SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SmbLiveSessionsCard(),
                  WebShareCard(),
                ],
              ),
            ),
          ),
          Expanded(
            child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left Master List + Single Create Space Toolbar
        SizedBox(
          width: 340,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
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
                        if (!hasSharingPoolVm)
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
                              setState(() => _showAllTree = s.first),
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
                              buildDesktopTreeNode(datasetTree.userRoots[index]),
                        ),
                      ),
                      if (datasetTree.systemRoots.isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                          sliver: SliverToBoxAdapter(
                            child: PoolDeckCollapsibleCard(
                              headerKey: const Key('dataset_tree_system_group'),
                              title: isZh
                                  ? '系统内部数据集 (${datasetTree.systemRoots.fold<int>(datasetTree.systemRoots.length, (s, n) => s + n.totalDescendantCount)})'
                                  : 'System Internal Datasets (${datasetTree.systemRoots.fold<int>(datasetTree.systemRoots.length, (s, n) => s + n.totalDescendantCount)})',
                              summaryText: isZh
                                  ? 'ix-apps / .system（只读保护，防误操作）'
                                  : 'ix-apps / .system (read-only protected)',
                              leadingIcon: Icons.shield_outlined,
                              accentColor: colors.guardrail,
                              expanded: _expandSystemGroup,
                              onExpansionChanged: (v) =>
                                  setState(() => _expandSystemGroup = v),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final sys in datasetTree.systemRoots)
                                    buildDesktopTreeNode(sys, depth: 1),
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
                      ),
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
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      selectedItem.displayName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    if (selectedItem.isSubdirectoryShare)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.neutralBadgeContainer,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons
                                                  .subdirectory_arrow_right_rounded,
                                              size: 13,
                                              color: colors.neutralBadge,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              isZh
                                                  ? '子目录 · ${selectedItem.backingDatasetTitle}'
                                                  : 'Subfolder · ${selectedItem.backingDatasetTitle}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    color: colors.neutralBadge,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    GuardrailBadge(
                                      assessment: selected.guardrail,
                                      hideStandardEditable: !prefs.isProMode,
                                    ),
                                  ],
                                ),
                                if (selectedItem.plainDescription.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    selectedItem.plainDescription,
                                    key: const Key(
                                      'space_detail_plain_description',
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                          fontWeight: FontWeight.w500,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (Provider.of<SystemOpsViewModel?>(
                                        context,
                                        listen: false,
                                      ) !=
                                      null &&
                                  !isSystemInternalDatasetName(
                                    selected.dataset.name,
                                  ) &&
                                  selected.dataset.locked &&
                                  selected.dataset.isEncryptionRoot)
                                FilledButton.icon(
                                  key: Key(
                                    'dataset_unlock_btn_${selected.dataset.id}',
                                  ),
                                  onPressed: () =>
                                      DatasetEditAndUnlockSheet.show(
                                    context,
                                    dataset: selected.dataset,
                                    initialFocusUnlock: true,
                                  ),
                                  icon: const Icon(
                                    Icons.lock_open_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    isZh ? '解锁加密卷' : 'Unlock Dataset',
                                  ),
                                )
                              else if (selectedShare != null &&
                                  vm.supportsOneClickSmbMount)
                                FilledButton.icon(
                                  key: const Key('desktop_mount_smb_btn'),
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
                                    size: 17,
                                  ),
                                  label: Text(l10n.mountSmbAction),
                                ),
                              OutlinedButton.icon(
                                key: const Key('space_browse_files_btn'),
                                onPressed: (!selected.dataset.locked &&
                                        selectedItem.browsePath
                                            .startsWith('/mnt/'))
                                    ? () => showPoolDeckActionSheet<void>(
                                          context: context,
                                          desktopWidth: 620,
                                          builder: (_) => SpaceFileBrowserSheet(
                                            space: selected,
                                            initialRootPath:
                                                selectedItem.browsePath,
                                            titleOverride:
                                                selectedItem.displayName,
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
                              PopupMenuButton<String>(
                                key: const Key('desktop_space_more_menu'),
                                tooltip: isZh ? '更多操作' : 'More actions',
                                onSelected: (action) {
                                  switch (action) {
                                    case 'history':
                                      showPoolDeckActionSheet<void>(
                                        context: context,
                                        desktopWidth: 580,
                                        builder: (_) =>
                                            TimeMachineDialog(space: selected),
                                      );
                                    case 'family_card':
                                      if (selectedShare != null) {
                                        _openFamilyCard(
                                          context,
                                          vm,
                                          selectedShare.name,
                                          space: selected,
                                        );
                                      }
                                    case 'edit_share':
                                      if (selectedShare != null) {
                                        showPoolDeckActionSheet<bool>(
                                          context: context,
                                          desktopWidth: 540,
                                          builder: (_) => SmbShareEditSheet(
                                            share: selectedShare,
                                            isProtectedDataset:
                                                selected.guardrail.isReadOnly,
                                          ),
                                        );
                                      }
                                    case 'dataset_props':
                                      DatasetEditAndUnlockSheet.show(
                                        context,
                                        dataset: selected.dataset,
                                      );
                                    case 'delete':
                                      if (!vm.isReadOnlySession) {
                                        _deleteManagedSpace(
                                          context,
                                          vm,
                                          selected,
                                          prefs.isProMode,
                                        );
                                      }
                                  }
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem<String>(
                                    key: const Key('desktop_time_machine_btn'),
                                    value: 'history',
                                    child: ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(
                                        Icons.history_rounded,
                                        size: 18,
                                      ),
                                      title: Text(
                                        isZh ? '文件版本历史' : 'Version History',
                                      ),
                                    ),
                                  ),
                                  if (selectedShare != null)
                                    PopupMenuItem<String>(
                                      key: const Key('desktop_family_card_btn'),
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
                                  if (selectedShare != null && hasSharingPoolVm)
                                    PopupMenuItem<String>(
                                      key: Key(
                                        'smb_edit_btn_${selectedShare.id}',
                                      ),
                                      value: 'edit_share',
                                      child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(
                                          Icons.edit_note_rounded,
                                          size: 18,
                                        ),
                                        title: Text(
                                          isZh ? '编辑共享设置' : 'Edit Share',
                                        ),
                                      ),
                                    ),
                                  if (Provider.of<SystemOpsViewModel?>(
                                            context,
                                            listen: false,
                                          ) !=
                                          null &&
                                      !isSystemInternalDatasetName(
                                        selected.dataset.name,
                                      ))
                                    PopupMenuItem<String>(
                                      key: Key(
                                        'dataset_edit_btn_${selected.dataset.id}',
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
                                          isZh
                                              ? '数据集属性'
                                              : 'Dataset Properties',
                                        ),
                                      ),
                                    ),
                                  if (!selectedItem.isSubdirectoryShare &&
                                      vm.shareSpaceUseCase
                                          .canSafelyDeleteSpace(selected)) ...[
                                    const PopupMenuDivider(),
                                    PopupMenuItem<String>(
                                      key: const Key(
                                        'desktop_delete_space_btn',
                                      ),
                                      value: 'delete',
                                      enabled: !vm.isReadOnlySession,
                                      child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: colors.critical,
                                        ),
                                        title: Text(
                                          isZh ? '删除空间' : 'Delete Space',
                                          style: TextStyle(
                                            color: colors.critical,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                                child: Container(
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: colors.cardBorder,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.more_horiz_rounded,
                                    size: 18,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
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
                      if (prefs.isProMode) ...[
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
                                        color: colors.guardrail,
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
                                    Builder(
                                      builder: (_) {
                                        final isDirty =
                                            _isAccessDirty(selected);
                                        final canSave = isDirty &&
                                            familyMembers.isNotEmpty &&
                                            !vm.isReadOnlySession;
                                        if (canSave) {
                                          return FilledButton.icon(
                                            key: const Key(
                                              'desktop_save_acl_btn',
                                            ),
                                            onPressed: () => _savePermissions(
                                              context,
                                              vm,
                                              selected,
                                              prefs.isProMode,
                                            ),
                                            icon: const Icon(
                                              Icons.save_outlined,
                                              size: 18,
                                            ),
                                            label: Text(
                                              l10n.spaceSavePermissions,
                                            ),
                                          );
                                        }
                                        return OutlinedButton.icon(
                                          key: const Key(
                                            'desktop_save_acl_btn',
                                          ),
                                          onPressed: null,
                                          icon: const Icon(
                                            Icons.check_rounded,
                                            size: 16,
                                          ),
                                          label: Text(
                                            familyMembers.isEmpty
                                                ? l10n.spaceSavePermissions
                                                : (isZh
                                                    ? '权限已同步'
                                                    : 'Saved'),
                                          ),
                                        );
                                      },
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
                                if (familyMembers.isEmpty &&
                                    vm.canManageFamilyMembers) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    key: const Key(
                                      'desktop_empty_member_quick_add_btn',
                                    ),
                                    onPressed: () =>
                                        AddFamilyMemberDialog.show(context),
                                    icon: const Icon(
                                      Icons.person_add_alt_1_rounded,
                                      size: 16,
                                    ),
                                    label: Text(l10n.familyAddMemberAction),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
            ),
          ),
        ],
      );
    }

    final sharingVm = Provider.of<SharingAndPoolViewModel?>(context);
    final isPro = prefs.isProMode;
    final hasNfs = sharingVm?.nfsShares.isNotEmpty ?? false;
    final hasS3 = sharingVm?.s3Buckets.isNotEmpty ?? false;
    final supportsS3 = sharingVm?.supportsNativeS3 ?? false;
    final showNfsTab = isPro || hasNfs || hasS3 || _activeTab == 'nfs';

    return Column(
      children: [
        if (hasSharingPoolVm) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<String>(
                      key: const Key('desktop_spaces_tab_selector'),
                      segments: [
                        ButtonSegment(
                          value: 'smb',
                          icon: const Icon(Icons.folder_shared_outlined, size: 16),
                          label: Text(
                            isPro
                                ? l10n.spacesTabSmb
                                : (isZh ? '共享文件夹' : 'Shared Folders'),
                          ),
                        ),
                        if (showNfsTab)
                          ButtonSegment(
                            value: 'nfs',
                            icon: const Icon(Icons.lan_outlined, size: 16),
                            label: Text(
                              isPro
                                  ? (supportsS3
                                      ? (isZh ? 'NFS / 块存储 / S3' : 'NFS / Block / S3')
                                      : l10n.spacesTabNfs)
                                  : (hasS3
                                      ? 'NFS / S3'
                                      : 'NFS (${sharingVm?.nfsShares.length ?? 0})'),
                            ),
                          ),
                        ButtonSegment(
                          value: 'accounts',
                          icon: const Icon(Icons.people_outline_rounded, size: 16),
                          label: Text(
                            isPro
                                ? l10n.spacesTabAccounts
                                : (isZh ? '家庭成员' : 'Family Members'),
                          ),
                        ),
                      ],
                      selected: {_activeTab == 'tree' ? 'smb' : _activeTab},
                      onSelectionChanged: (s) =>
                          setState(() => _activeTab = s.first),
                    ),
                  ),
                ),
                if (_activeTab == 'smb' || _activeTab == 'nfs') ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: const Key('spaces_service_settings_btn'),
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () {
                            if (_activeTab == 'smb') {
                              SmbGlobalConfigSheet.show(context);
                            } else {
                              NfsGlobalConfigSheet.show(context);
                            }
                          },
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: Text(
                      _activeTab == 'smb'
                          ? (isZh ? 'SMB 服务设置' : 'SMB Settings')
                          : (isZh ? 'NFS 服务设置' : 'NFS Settings'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        Expanded(child: buildBody()),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: ProModeSignpostBanner(
            signpostId: 'spaces_pro',
            margin: EdgeInsets.only(top: 8),
            messageZh: '需要查看底层 ZFS 数据集树、解锁加密卷、配置 Linux/播放器 NFS 或管理用户组 GID？',
            messageEn: 'Need ZFS dataset tree, encrypted unlock, NFS/iSCSI block targets, or Linux group GIDs?',
          ),
        ),
      ],
    );
  }
}

class DesktopAppsPage extends StatelessWidget {
  const DesktopAppsPage({super.key, this.initialTab});

  final String? initialTab;

  @override
  Widget build(BuildContext context) {
    return AppCenterHub(
      isCompactMobile: false,
      initialTab: initialTab,
    );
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

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Card(
            child: Column(
              children: [
                ListTile(
                  key: const Key('settings_workspace_mode_tile'),
                  leading: const Icon(Icons.layers_outlined),
                  title: Text(
                    isZh ? '界面工作模式' : 'Workspace Mode',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    prefs.isProMode
                        ? (isZh
                            ? '当前为「专业模式」：展示全部 TrueNAS 运维面板、底层参数与专家工具'
                            : 'Pro Mode: all TrueNAS admin consoles, ZFS internals & power tools')
                        : (isZh
                            ? '当前为「简洁模式」：聚焦大白话家用体验，低频专业运维按需展开'
                            : 'Simple Mode: calm plain-language home deck; advanced ops hidden until needed'),
                  ),
                  trailing: const WorkspaceModeSwitcher(compact: true),
                ),
                if (prefs.isProMode) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    key: const Key('settings_always_preview_rpc_switch'),
                    secondary: const Icon(Icons.code_rounded),
                    title: Text(
                      isZh
                          ? '低危操作也强制弹出 Dry-Run 预览'
                          : 'Always Preview Low-Risk RPC Calls',
                    ),
                    subtitle: Text(
                      isZh
                          ? '默认开启快捷直执行（测试邮件、手动快照、自启切换等通过底部「查看 RPC」审阅）；开启后所有写操作均弹窗确认'
                          : 'When off, reversible actions run directly with a "View RPC" SnackBar; turn on to confirm every call',
                    ),
                    value: prefs.alwaysPreviewLowRiskRpc,
                    onChanged: prefs.setAlwaysPreviewLowRiskRpc,
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_refresh_preset_tile'),
                  leading: const Icon(Icons.autorenew_rounded),
                  title: Text(
                    isZh ? '面板自动刷新频率' : 'Auto-Refresh Frequency',
                  ),
                  subtitle: Text(
                    isZh
                        ? '轻脉搏仅更新 CPU/内存/网速（1 个轻量请求）；切后台时自动暂停省电'
                        : 'Light pulse refreshes CPU/RAM/NIC (1 cheap RPC); pauses automatically in background',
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
                            p.shortBadge(isZh: isZh),
                            style: const TextStyle(fontWeight: FontWeight.w600),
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
                    prefs.isProMode
                        ? (isZh
                            ? '已保存的服务器与受信任证书 (TOFU)'
                            : 'Saved Servers & Trusted TLS Certificates (TOFU)')
                        : (isZh
                            ? '已保存的服务器与受信任证书'
                            : 'Saved Servers & Trusted Certificates'),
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
                  key: const Key('settings_reopen_welcome_guide_btn'),
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(
                    isZh ? '重新查看新手入门指南' : 'Reopen Quick Start Guide',
                  ),
                  subtitle: Text(
                    isZh
                        ? '查看 TrueNAS 3 步安装指引与基础概念说明'
                        : 'Review the 3-step TrueNAS installation guide and basics',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => TrueNasInstallGuideSheet.show(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const PoolDeckLogo(size: 32),
                  title: Text(l10n.settingsAbout),
                  subtitle: Text(l10n.settingsAboutBody),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
