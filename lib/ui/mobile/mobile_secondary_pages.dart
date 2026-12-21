
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/accounts/users_and_groups_view.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/controllers/spaces_action_coordinator.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/storage/time_machine_and_replace_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_swipe_tab_bar.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_swipeable_tabs.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/ops/dataset_edit_and_unlock_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/sharing/nfs_and_block_shares_view.dart';
import 'package:pooldeck/ui/sharing/shared_space_components.dart';
import 'package:pooldeck/ui/sharing/smb_live_sessions_card.dart';
import 'package:pooldeck/ui/sharing/webshare_card.dart';
import 'package:provider/provider.dart';

export 'mobile_apps_and_device_pages.dart';

part 'mobile_spaces_tree_and_actions.dart';
part 'mobile_spaces_content.dart';

/// Dedicated Mobile Spaces view with quick Create Space, Family Member add,
/// Shared-First / Tree / NFS & Block / Users & Groups tabs, Family Connection
/// Cards, and BottomSheet Permissions.
class MobileSpacesPage extends StatefulWidget {
  const MobileSpacesPage({
    super.key,
    this.initialTab,
    this.focusNonce,
  });

  final String? initialTab;
  final Object? focusNonce;

  @override
  State<MobileSpacesPage> createState() => _MobileSpacesPageState();
}

class _MobileSpacesPageState extends State<MobileSpacesPage> {
  void _rebuild(VoidCallback fn) => setState(fn);

  late String _activeTab; // smb, tree, nfs, accounts
  late final PageController _pageController;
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
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context, listen: false)
            ?.isProMode ??
            false;
    final sharingVm =
        Provider.of<SharingAndPoolViewModel?>(context, listen: false);
    final showNfs = isPro ||
        (sharingVm?.nfsShares.isNotEmpty ?? false) ||
        (sharingVm?.s3Buckets.isNotEmpty ?? false) ||
        _activeTab == 'nfs';
    final tabs = <String>[
      'smb',
      if (showNfs) 'nfs',
      'accounts',
    ];
    final normalized = _activeTab == 'tree' ? 'smb' : _activeTab;
    final initialIdx = tabs.indexOf(normalized);
    _pageController = PageController(
      initialPage: initialIdx >= 0 ? initialIdx : 0,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MobileSpacesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nonceChanged =
        widget.focusNonce != null && widget.focusNonce != oldWidget.focusNonce;
    if ((widget.initialTab != oldWidget.initialTab || nonceChanged) &&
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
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


    final hasSharingPoolVm =
        Provider.of<SharingAndPoolViewModel?>(context, listen: false) != null;


    final sharingVm = Provider.of<SharingAndPoolViewModel?>(context);
    final isPro = prefs.isProMode;
    final hasNfs = sharingVm?.nfsShares.isNotEmpty ?? false;
    final hasS3 = sharingVm?.s3Buckets.isNotEmpty ?? false;
    final supportsS3 = sharingVm?.supportsNativeS3 ?? false;
    final showNfsChip = isPro || hasNfs || hasS3 || _activeTab == 'nfs';

    return Column(
      children: [
        if (hasSharingPoolVm)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: PoolDeckSwipeTabBar<String>(
              key: const Key('mobile_spaces_tab_selector'),
              pageController: _pageController,
              selectedValue: _activeTab == 'tree' ? 'smb' : _activeTab,
              onSelected: (next) => setState(() => _activeTab = next),
              items: [
                PoolDeckSwipeTabItem(
                  value: 'smb',
                  key: const Key('mobile_spaces_tab_smb'),
                  label: isPro
                      ? (AppLocalizations.of(context).mobSmb)
                      : (AppLocalizations.of(context).mobFolders),
                ),
                if (showNfsChip)
                  PoolDeckSwipeTabItem(
                    value: 'nfs',
                    key: const Key('mobile_spaces_tab_nfs'),
                    label: supportsS3
                        ? (AppLocalizations.of(context).mobNfsS3)
                        : (AppLocalizations.of(context).mobNfsBlock),
                  ),
                PoolDeckSwipeTabItem(
                  value: 'accounts',
                  key: const Key('mobile_spaces_tab_accounts'),
                  label: isPro
                      ? (AppLocalizations.of(context).mobUsers)
                      : (AppLocalizations.of(context).mobFamily),
                ),
              ],
            ),
          ),
        Expanded(
          child: hasSharingPoolVm
              ? PoolDeckSwipeableTabs<String>(
                  pageViewKey: const Key('mobile_spaces_swipe_pages'),
                  controller: _pageController,
                  values: [
                    'smb',
                    if (showNfsChip) 'nfs',
                    'accounts',
                  ],
                  activeValue: _activeTab == 'tree' ? 'smb' : _activeTab,
                  onChanged: (next) => setState(() => _activeTab = next),
                  itemBuilder: (_, tab) => _buildMobileSpacesContent(
                    tab,
                    context: context,
                    l10n: l10n,
                    vm: vm,
                    prefs: prefs,
                    snap: snap,
                    hasSharingPoolVm: hasSharingPoolVm,
                    showViewToggle: showViewToggle,
                    isTreeMode: isTreeMode,
                    items: items,
                    datasetTree: datasetTree,
                    allExpandableIds: allExpandableIds,
                    anyExpanded: anyExpanded,
                  ),
                )
              : _buildMobileSpacesContent(
                  _activeTab,
                  context: context,
                  l10n: l10n,
                  vm: vm,
                  prefs: prefs,
                  snap: snap,
                  hasSharingPoolVm: hasSharingPoolVm,
                  showViewToggle: showViewToggle,
                  isTreeMode: isTreeMode,
                  items: items,
                  datasetTree: datasetTree,
                  allExpandableIds: allExpandableIds,
                  anyExpanded: anyExpanded,
                ),
        ),
      ],
    );
  }
}

