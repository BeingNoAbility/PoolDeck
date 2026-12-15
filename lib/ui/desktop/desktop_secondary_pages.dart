import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/accounts/users_and_groups_view.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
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
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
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

part 'desktop_storage_apps_settings_pages.dart';
part 'desktop_spaces_master_list.dart';
part 'desktop_spaces_detail_inspector.dart';

/// Master-Detail Desktop Spaces view with 4-in-1 Creation, live Family
/// Permission Matrix, Family Connection Cards, Guardrails, 1-Click SMB Mount,
/// plus NFS/Block Storage & Users/Groups tabs.
class DesktopSpacesPage extends StatefulWidget {
  const DesktopSpacesPage({
    super.key,
    this.initialTab,
    this.focusShare,
  });

  final String? initialTab;
  final String? focusShare;

  @override
  State<DesktopSpacesPage> createState() => _DesktopSpacesPageState();
}

class _DesktopSpacesPageState extends State<DesktopSpacesPage> {
  void _rebuild(VoidCallback fn) => setState(fn);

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
    if (widget.focusShare != null && widget.focusShare!.trim().isNotEmpty) {
      _activeTab = 'smb';
    }
  }

  @override
  void didUpdateWidget(covariant DesktopSpacesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null) {
      _activeTab = _normalizeSpacesTab(widget.initialTab);
    }
    if (widget.focusShare != oldWidget.focusShare &&
        widget.focusShare != null &&
        widget.focusShare!.trim().isNotEmpty) {
      _activeTab = 'smb';
      _selectedId = null;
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
        title: AppLocalizations.of(context).resolvePlan(plan).title,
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

    final focusShareQuery = widget.focusShare?.trim().toLowerCase();
    SharedSpaceViewItem? matchedFocusItem;
    if (_selectedId == null &&
        focusShareQuery != null &&
        focusShareQuery.isNotEmpty) {
      for (final candidate in allSelectableItems) {
        final shareName = candidate.focusedShare?.name.toLowerCase();
        if (shareName == focusShareQuery ||
            candidate.displayName.toLowerCase() == focusShareQuery) {
          matchedFocusItem = candidate;
          break;
        }
      }
    }

    final selectedItem = items.isEmpty
        ? null
        : matchedFocusItem ??
            allSelectableItems.firstWhere(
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
        _buildDesktopSpacesMasterList(
          context: context,
          l10n: l10n,
          vm: vm,
          prefs: prefs,
          colors: colors,
          hasSharingPoolVm: hasSharingPoolVm,
          showViewToggle: showViewToggle,
          isTreeMode: isTreeMode,
          items: items,
          selectedItem: selectedItem,
          datasetTree: datasetTree,
          allExpandableIds: allExpandableIds,
          anyExpanded: anyExpanded,
        ),
        const VerticalDivider(width: 1),
        // Right Detail Inspector
        _buildDesktopSpaceInspector(
          context: context,
          l10n: l10n,
          vm: vm,
          prefs: prefs,
          colors: colors,
          snap: snap,
          selectedItem: selectedItem,
          selected: selected,
          selectedShare: selectedShare,
          familyMembers: familyMembers,
          hasSharingPoolVm: hasSharingPoolVm,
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
                                : (AppLocalizations.of(context).deskSharedFolders),
                          ),
                        ),
                        if (showNfsTab)
                          ButtonSegment(
                            value: 'nfs',
                            icon: const Icon(Icons.lan_outlined, size: 16),
                            label: Text(
                              isPro
                                  ? (supportsS3
                                      ? (AppLocalizations.of(context).deskNfsBlockS3)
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
                                : (AppLocalizations.of(context).deskFamilyMembers),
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
                          ? (AppLocalizations.of(context).deskSmbSettings)
                          : (AppLocalizations.of(context).deskNfsSettings),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        Expanded(child: buildBody()),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: ProModeSignpostBanner(
            signpostId: 'spaces_pro',
            margin: const EdgeInsets.only(top: 8),
            message: AppLocalizations.of(context).signpostSpacesPro,
          ),
        ),
      ],
    );
  }
}

