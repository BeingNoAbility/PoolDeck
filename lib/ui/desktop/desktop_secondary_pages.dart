
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/accounts/users_and_groups_view.dart';
import 'package:pooldeck/ui/core/controllers/spaces_action_coordinator.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_horizontal_scroller.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/ops/service_config_sheets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/sharing/nfs_and_block_shares_view.dart';
import 'package:pooldeck/ui/sharing/smb_live_sessions_card.dart';
import 'package:pooldeck/ui/sharing/webshare_card.dart';
import 'package:provider/provider.dart';
import 'desktop_spaces_master_list.dart';
import 'desktop_spaces_detail_inspector.dart';

export 'desktop_storage_apps_settings_pages.dart';


/// Master-Detail Desktop Spaces view with 4-in-1 Creation, live Family
/// Permission Matrix, Family Connection Cards, Guardrails, 1-Click SMB Mount,
/// plus NFS/Block Storage & Users/Groups tabs.
class DesktopSpacesPage extends StatefulWidget {
  const DesktopSpacesPage({
    super.key,
    this.initialTab,
    this.focusShare,
    this.focusNonce,
  });

  final String? initialTab;
  final String? focusShare;
  final Object? focusNonce;

  @override
  State<DesktopSpacesPage> createState() => DesktopSpacesPageState();
}

class DesktopSpacesPageState extends State<DesktopSpacesPage> {
  void rebuild(VoidCallback fn) => setState(fn);

  String? selectedId;
  late String _activeTab; // smb, tree, nfs, accounts
  bool get showAllTree => _activeTab == 'tree';
  set showAllTree(bool v) => _activeTab = v ? 'tree' : 'smb';
  final Set<String> expandedTreeIds = {};
  bool expandSystemGroup = false;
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
    final nonceChanged =
        widget.focusNonce != null && widget.focusNonce != oldWidget.focusNonce;
    if ((widget.initialTab != oldWidget.initialTab || nonceChanged) &&
        widget.initialTab != null) {
      _activeTab = _normalizeSpacesTab(widget.initialTab);
    }
    if ((widget.focusShare != oldWidget.focusShare || nonceChanged) &&
        widget.focusShare != null &&
        widget.focusShare!.trim().isNotEmpty) {
      _activeTab = 'smb';
      selectedId = null;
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

  Map<int, FamilyAccessLevel> currentAccessFor(DatasetSpaceSummary space) {
    return _draftAccessBySpace.putIfAbsent(
      space.dataset.id,
      () => Map<int, FamilyAccessLevel>.from(space.familyAccess),
    );
  }

  bool isAccessDirty(DatasetSpaceSummary space) {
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

  Future<void> savePermissions(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space,
    bool showTech,
  ) async {
    final access = currentAccessFor(space);
    final plan = vm.shareSpaceUseCase.buildUpdatePermissionsPlan(
      space: space,
      accessByUid: access,
    );
    final ok = await PoolDeckActionRunner.of(context).runJob(
      context,
      plan: plan,
      initiallyExpanded: showTech,
      detachStreamOnBackground: true,
      startJob: () => vm.updateSpacePermissions(
        space: space,
        accessByUid: access,
      ),
    );
    if (ok && mounted) {
      _draftAccessBySpace.remove(space.dataset.id);
      await vm.refresh();
    }
  }

  void openFamilyCard(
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

  Future<void> deleteManagedSpace(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space,
    bool showTech,
  ) async {
    final deleted = await SpacesActionCoordinator.deleteManagedSpace(
      context,
      vm,
      space,
      showTechnicalPreview: showTech,
    );
    if (deleted && mounted) {
      setState(() => selectedId = null);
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
        (showAllTree || sharedItems.isEmpty) ? treeItems : sharedItems;
    final showViewToggle = sharedItems.isNotEmpty &&
        (allDatasets.length > sharedDatasetsCount ||
            sharedItems.any((i) => i.isSubdirectoryShare));
    final isTreeMode = showAllTree || sharedItems.isEmpty;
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
    if (selectedId == null &&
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
                  it.itemKey == selectedId ||
                  it.backingDataset.dataset.id == selectedId,
              orElse: () => items.first,
            );
    final selected = selectedItem?.backingDataset;
    final selectedShare = selectedItem?.focusedShare ?? selected?.smbShare;

    final allExpandableIds = <String>{};
    _collectExpandableIds(datasetTree.userRoots, allExpandableIds);
    _collectExpandableIds(datasetTree.systemRoots, allExpandableIds);
    final anyExpanded = expandedTreeIds.isNotEmpty || expandSystemGroup;


    final hasSharingPoolVm =
        Provider.of<SharingAndPoolViewModel?>(context, listen: false) != null;
    final sharingVm = Provider.of<SharingAndPoolViewModel?>(context);
    final isPro = prefs.isProMode;
    final hasNfs = sharingVm?.nfsShares.isNotEmpty ?? false;
    final hasS3 = sharingVm?.s3Buckets.isNotEmpty ?? false;
    final supportsS3 = sharingVm?.supportsNativeS3 ?? false;
    final showNfsTab = isPro || hasNfs || hasS3 || _activeTab == 'nfs';

    return Column(
      children: [
        if (hasSharingPoolVm) ...[
          _buildSpacesTabBar(
            context,
            l10n: l10n,
            vm: vm,
            sharingVm: sharingVm,
            isPro: isPro,
            hasS3: hasS3,
            supportsS3: supportsS3,
            showNfsTab: showNfsTab,
          ),
          const Divider(height: 1),
        ],
        Expanded(
          child: _buildSpacesTabBody(
            context,
            l10n: l10n,
            vm: vm,
            prefs: prefs,
            colors: colors,
            snap: snap,
            hasSharingPoolVm: hasSharingPoolVm,
            showViewToggle: showViewToggle,
            isTreeMode: isTreeMode,
            items: items,
            selectedItem: selectedItem,
            selected: selected,
            selectedShare: selectedShare,
            datasetTree: datasetTree,
            allExpandableIds: allExpandableIds,
            anyExpanded: anyExpanded,
            familyMembers: familyMembers,
          ),
        ),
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

  Widget _buildSpacesTabBar(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required SharingAndPoolViewModel? sharingVm,
    required bool isPro,
    required bool hasS3,
    required bool supportsS3,
    required bool showNfsTab,
  }) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: Row(
          children: [
            Expanded(
              child: PoolDeckHorizontalScroller(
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
                  onSelectionChanged: (s) => setState(() => _activeTab = s.first),
                ),
              ),
            ),
            if (_activeTab == 'smb' || _activeTab == 'nfs') ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('spaces_service_settings_btn'),
                onPressed: SessionAccessPolicy.of(context).canWrite(
                  _activeTab == 'smb'
                      ? const ['smb.update']
                      : const ['nfs.update'],
                )
                    ? () {
                        if (_activeTab == 'smb') {
                          SmbGlobalConfigSheet.show(context);
                        } else {
                          NfsGlobalConfigSheet.show(context);
                        }
                      }
                    : null,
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
      );

  Widget _buildSpacesTabBody(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required PoolDeckSemanticColors colors,
    required DashboardSnapshot? snap,
    required bool hasSharingPoolVm,
    required bool showViewToggle,
    required bool isTreeMode,
    required List<SharedSpaceViewItem> items,
    required SharedSpaceViewItem? selectedItem,
    required DatasetSpaceSummary? selected,
    required SmbShareDto? selectedShare,
    required ({List<DatasetTreeNode> userRoots, List<DatasetTreeNode> systemRoots}) datasetTree,
    required Set<String> allExpandableIds,
    required bool anyExpanded,
    required List<NasUserDto> familyMembers,
  }) {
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
              children: [SmbLiveSessionsCard(), WebShareCard()],
            ),
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildDesktopSpacesMasterList(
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
              buildDesktopSpaceInspector(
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
}

