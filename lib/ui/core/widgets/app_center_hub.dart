import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/external_store_models.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/catalog_search_ranker.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/catalog_category_presenter.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/compose_import_and_adapt_sheet.dart';
import 'package:pooldeck/ui/core/widgets/external_store_manager_sheet.dart';
import 'package:pooldeck/ui/core/widgets/app_deployment_wizards.dart';
import 'package:pooldeck/ui/core/widgets/official_catalog_install_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_swipe_tab_bar.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_swipeable_tabs.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/virtualization/virtual_machines_view.dart';
import 'package:provider/provider.dart';

part 'app_center_installed_tab.dart';
part 'app_center_scenarios_tab.dart';
part 'app_center_marketplace_tab.dart';

/// Top-level 4-segment tabs for the App Center & Virtualization Console.
enum AppCenterTab {
  installed,
  scenarios,
  marketplace,
  vms;

  static AppCenterTab? parse(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'installed' || 'apps' => AppCenterTab.installed,
      'scenarios' || 'curated' => AppCenterTab.scenarios,
      'marketplace' || 'catalog' => AppCenterTab.marketplace,
      'vms' || 'vm' || 'virtualization' => AppCenterTab.vms,
      _ => null,
    };
  }
}

/// Unified responsive 4-segment App Center shared by Desktop & Mobile shells.
///
/// Smart landing rule (when [initialTab] is omitted):
/// - 0 installed apps -> defaults to [AppCenterTab.scenarios] (精选场景)
/// - >=1 installed apps -> defaults to [AppCenterTab.installed] (我的应用)
class AppCenterHub extends StatefulWidget {
  const AppCenterHub({
    super.key,
    required this.isCompactMobile,
    this.initialTab,
    this.focusApp,
  });

  final bool isCompactMobile;
  final String? initialTab;
  final String? focusApp;

  @override
  State<AppCenterHub> createState() => _AppCenterHubState();
}

class _AppCenterHubState extends State<AppCenterHub> {
  void _rebuild(VoidCallback fn) => setState(fn);

  final _scrollCtrl = ScrollController();
  late final PageController _mobilePageController;
  late AppCenterTab _activeTab;
  bool _userChoseTab = false;
  CloudServiceCategory? _selectedScenarioCategory;

  // Installed tab quick search, status filter & bulk fold override
  final _installedSearchCtrl = TextEditingController();
  String _installedFilter = 'all'; // 'all', 'running', 'stopped', 'upgradable'
  bool? _installedBulkExpanded;

  // Marketplace tab filters
  final _searchCtrl = TextEditingController();
  String _selectedSourceFilter = 'all'; // 'all', 'official', or external sourceId
  String _selectedMarketCategory = 'all';
  int _marketDisplayLimit = 60;

  @override
  void initState() {
    super.initState();
    final focus = widget.focusApp?.trim() ?? '';
    final parsed = AppCenterTab.parse(widget.initialTab);
    if (focus.isNotEmpty) {
      _activeTab = AppCenterTab.installed;
      _userChoseTab = true;
      _installedSearchCtrl.text = focus;
    } else if (parsed != null) {
      _activeTab = parsed;
      _userChoseTab = true;
    } else {
      final installed =
          context.read<DashboardViewModel>().snapshot?.installedApps ?? const [];
      _activeTab =
          installed.isEmpty ? AppCenterTab.scenarios : AppCenterTab.installed;
    }
    _mobilePageController = PageController(
      initialPage: _activeTab == AppCenterTab.installed
          ? 0
          : (_activeTab == AppCenterTab.scenarios
              ? 1
              : (_activeTab == AppCenterTab.marketplace ? 2 : 3)),
    );
    CuratedAppsUseCase.ensureExternalScenariosLoaded();
  }

  @override
  void didUpdateWidget(covariant AppCenterHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    final focus = widget.focusApp?.trim() ?? '';
    if (focus.isNotEmpty && focus != (oldWidget.focusApp?.trim() ?? '')) {
      _installedSearchCtrl.text = focus;
      _selectTab(AppCenterTab.installed);
      return;
    }
    if (widget.initialTab != oldWidget.initialTab) {
      final parsed = AppCenterTab.parse(widget.initialTab);
      if (parsed != null && parsed != _activeTab) {
        _selectTab(parsed);
      }
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _mobilePageController.dispose();
    _installedSearchCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _selectTab(AppCenterTab tab) {
    setState(() {
      _activeTab = tab;
      _userChoseTab = true;
    });
    if (_scrollCtrl.hasClients && _scrollCtrl.offset > 0) {
      _scrollCtrl.jumpTo(0);
    }
    if (tab == AppCenterTab.marketplace) {
      final vm = context.read<DashboardViewModel>();
      if (!vm.isCatalogLoaded && !vm.isCatalogLoading) {
        vm.loadOfficialCatalog();
      }
      vm.loadExternalStoresCache();
    }
  }

  Future<void> _syncOfficialCatalog(DashboardViewModel vm) async {
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).appHubSyncOfficialTruenasCatalog,
        progressStream: vm.syncOfficialCatalog(),
      ),
    );
    if (mounted) {
      await vm.loadOfficialCatalog(forceRefresh: true);
    }
  }

  void _openScenarioInstall(
    BuildContext context,
    CuratedAppTemplate template,
  ) {
    if (template.id == CuratedAppId.tailscale) {
      showPoolDeckActionSheet<void>(
        context: context,
        desktopWidth: 560,
        builder: (_) => const TailscaleRemoteWizardDialog(),
      );
      return;
    }
    if (template.prefersOfficialCatalog) {
      OfficialCatalogInstallSheet.show(
        context,
        catalogAppName: template.officialCatalogName!,
        train: template.officialCatalogTrain,
        initialDisplayTitle: template.displayName,
        preferredStorageSlot: template.officialStorageSlot,
        preferredAdditionalMountPath: template.officialAdditionalMountPath,
        offlineFallbackTemplate: template,
      );
      return;
    }
    showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => InstallCuratedAppDialog(template: template),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DashboardViewModel>();
    final prefs = Provider.of<AppPreferencesViewModel?>(context);
    final isPro = prefs?.isProMode ?? false;
    final virtVm = Provider.of<VirtualizationViewModel?>(context);
    final hasVirtVm = virtVm != null;
    final snap = vm.snapshot;
    final docker = snap?.dockerStatus;
    final dockerReady = docker?.isConfigured ?? false;
    final installedApps = snap?.installedApps ?? const <InstalledAppDto>[];
    final vmCount = (virtVm != null && virtVm.loaded)
        ? virtVm.vms.length
        : (snap?.vms.length ?? 0);
    final lxcCount = (virtVm != null && virtVm.loaded)
        ? virtVm.lxcContainers.length
        : 0;
    final workloadCount = vmCount + lxcCount;
    // Desktop has a dedicated top-level `/virtualization` nav item; Mobile
    // hosts Virtualization (VM / LXC) inside the Apps shell with an isolated header.
    final showVmsTab = widget.isCompactMobile &&
        hasVirtVm &&
        (isPro || workloadCount > 0 || _activeTab == AppCenterTab.vms);

    // If user hasn't manually switched tabs yet and snapshot arrived lazily,
    // honor the smart default rule (0 installed -> scenarios; >=1 -> installed).
    if (!_userChoseTab && installedApps.isEmpty && _activeTab == AppCenterTab.installed) {
      _activeTab = AppCenterTab.scenarios;
    }
    if (!hasVirtVm && _activeTab == AppCenterTab.vms) {
      _activeTab = AppCenterTab.installed;
    }

    final headerPad = widget.isCompactMobile
        ? const EdgeInsets.fromLTRB(16, 10, 16, 8)
        : const EdgeInsets.fromLTRB(24, 18, 24, 10);
    final bodyPad = widget.isCompactMobile
        ? const EdgeInsets.fromLTRB(16, 4, 16, 28)
        : const EdgeInsets.fromLTRB(24, 8, 24, 24);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sticky 4-segment App Center & VM Navigation + Quick Tools Bar
        Padding(
          padding: headerPad,
          child: widget.isCompactMobile
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PoolDeckSwipeTabBar<AppCenterTab>(
                      key: const Key('app_center_segmented_tabs'),
                      pageController: _mobilePageController,
                      selectedValue: _activeTab,
                      onSelected: _selectTab,
                      items: [
                        PoolDeckSwipeTabItem(
                          value: AppCenterTab.installed,
                          key: const Key('app_center_tab_installed'),
                          label: AppLocalizations.of(context).appHubApps,
                          badgeCount: installedApps.length,
                        ),
                        PoolDeckSwipeTabItem(
                          value: AppCenterTab.scenarios,
                          key: const Key('app_center_tab_scenarios'),
                          label: AppLocalizations.of(context).appHubCurated,
                        ),
                        PoolDeckSwipeTabItem(
                          value: AppCenterTab.marketplace,
                          key: const Key('app_center_tab_marketplace'),
                          label: AppLocalizations.of(context).appHubMarket,
                        ),
                        if (showVmsTab)
                          PoolDeckSwipeTabItem(
                            value: AppCenterTab.vms,
                            key: const Key('app_center_tab_vms'),
                            label: AppLocalizations.of(context).appHubVms,
                            badgeCount: workloadCount > 0 ? workloadCount : null,
                          ),
                      ],
                    ),
                    if (_activeTab != AppCenterTab.vms &&
                        isPro &&
                        dockerReady) ...[
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            OutlinedButton.icon(
                              key: const Key('app_center_import_compose_btn'),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              onPressed: vm.isReadOnlySession
                                  ? null
                                  : () =>
                                      ComposeImportAndAdaptSheet.show(context),
                              icon: const Icon(
                                Icons.integration_instructions_outlined,
                                size: 15,
                              ),
                              label: Text(
                                AppLocalizations.of(context).appHubImportCompose,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              key: const Key('app_center_manage_stores_btn'),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              onPressed: () =>
                                  ExternalStoreManagerSheet.show(context),
                              icon: const Icon(
                                Icons.storefront_outlined,
                                size: 15,
                              ),
                              label: Text(
                                vm.externalStoreSources.isEmpty
                                    ? (AppLocalizations.of(context).appHubStores)
                                    : (AppLocalizations.of(context).appHubStores86e0((vm.externalStoreSources.length).toString())),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                )
              : Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SegmentedButton<AppCenterTab>(
                        key: const Key('app_center_segmented_tabs'),
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment<AppCenterTab>(
                            value: AppCenterTab.installed,
                            label: Text(
                              AppLocalizations.of(context).appHubMyApps((installedApps.length).toString()),
                              key: const Key('app_center_tab_installed'),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ButtonSegment<AppCenterTab>(
                            value: AppCenterTab.scenarios,
                            label: Text(
                              AppLocalizations.of(context).appHubCurated0c0c,
                              key: const Key('app_center_tab_scenarios'),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ButtonSegment<AppCenterTab>(
                            value: AppCenterTab.marketplace,
                            label: Text(
                              AppLocalizations.of(context).appHubMarketplace,
                              key: const Key('app_center_tab_marketplace'),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        selected: {_activeTab},
                        onSelectionChanged: (sel) => _selectTab(sel.first),
                      ),
                    ),
                    if (_activeTab != AppCenterTab.vms &&
                        (dockerReady || isPro))
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (dockerReady)
                            Container(
                              key: const Key('apps_engine_inline_pill'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: context.semanticColors.healthy
                                    .withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: context.semanticColors.healthy
                                      .withValues(alpha: 0.30),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: context.semanticColors.healthy,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    l10n.appsEngineRunningBadge(
                                      docker?.pool ?? '',
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: context.semanticColors.healthy,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          if (isPro && dockerReady) ...[
                            OutlinedButton.icon(
                              key: const Key('app_center_import_compose_btn'),
                              onPressed: vm.isReadOnlySession
                                  ? null
                                  : () =>
                                      ComposeImportAndAdaptSheet.show(context),
                              icon: const Icon(
                                Icons.integration_instructions_outlined,
                                size: 16,
                              ),
                              label: Text(
                                AppLocalizations.of(context).appHubImportCompose,
                              ),
                            ),
                            OutlinedButton.icon(
                              key: const Key('app_center_manage_stores_btn'),
                              onPressed: () =>
                                  ExternalStoreManagerSheet.show(context),
                              icon: const Icon(
                                Icons.storefront_outlined,
                                size: 16,
                              ),
                              label: Text(
                                vm.externalStoreSources.isEmpty
                                    ? (AppLocalizations.of(context).appHubAppStores)
                                    : (AppLocalizations.of(context).appHubStores86e0((vm.externalStoreSources.length).toString())),
                              ),
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
        ),
        const Divider(height: 1),
        Expanded(
          child: widget.isCompactMobile
              ? PoolDeckSwipeableTabs<AppCenterTab>(
                  pageViewKey: const Key('mobile_apps_swipe_pages'),
                  controller: _mobilePageController,
                  values: [
                    AppCenterTab.installed,
                    AppCenterTab.scenarios,
                    AppCenterTab.marketplace,
                    if (showVmsTab) AppCenterTab.vms,
                  ],
                  activeValue: _activeTab,
                  onChanged: _selectTab,
                  itemBuilder: (ctx, tab) => _buildTabBody(
                    ctx,
                    tab: tab,
                    l10n: l10n,
                    isZh: isZh,
                    vm: vm,
                    installedApps: installedApps,
                    dockerReady: dockerReady,
                    hasVirtVm: hasVirtVm,
                    bodyPad: bodyPad,
                    controller: null,
                  ),
                )
              : _buildTabBody(
                  context,
                  tab: _activeTab,
                  l10n: l10n,
                  isZh: isZh,
                  vm: vm,
                  installedApps: installedApps,
                  dockerReady: dockerReady,
                  hasVirtVm: hasVirtVm,
                  bodyPad: bodyPad,
                  controller: _scrollCtrl,
                ),
        ),
      ],
    );
  }

  Widget _buildTabBody(
    BuildContext context, {
    required AppCenterTab tab,
    required AppLocalizations l10n,
    required bool isZh,
    required DashboardViewModel vm,
    required List<InstalledAppDto> installedApps,
    required bool dockerReady,
    required bool hasVirtVm,
    required EdgeInsets bodyPad,
    required ScrollController? controller,
  }) {
    return CustomScrollView(
      controller: controller,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            bodyPad.left,
            bodyPad.top,
            bodyPad.right,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 0. Post-Install Connection & Credentials Card (scoped off Marketplace & VMs)
                if (tab != AppCenterTab.marketplace && tab != AppCenterTab.vms)
                  const AppInstallSuccessBanner(),

                // 1. Docker Engine 1-Click Setup Banner when not yet initialized
                if (tab != AppCenterTab.vms && !dockerReady) ...[
                  const AppsPoolSetupBanner(),
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
        ),

        // 2. Active Tab Content (Marketplace uses lazy SliverGrid/SliverList)
        if (tab == AppCenterTab.marketplace)
          ..._buildMarketplaceSlivers(
            context,
            isZh: isZh,
            vm: vm,
            dockerReady: dockerReady,
            bodyPad: bodyPad,
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              bodyPad.left,
              0,
              bodyPad.right,
              bodyPad.bottom,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (tab == AppCenterTab.vms && hasVirtVm)
                    const VirtualMachinesView()
                  else if (tab == AppCenterTab.installed)
                    _buildInstalledTab(
                      context,
                      l10n: l10n,
                      isZh: isZh,
                      vm: vm,
                      installedApps: installedApps,
                    )
                  else
                    _buildScenariosTab(
                      context,
                      l10n: l10n,
                      isZh: isZh,
                      vm: vm,
                      dockerReady: dockerReady,
                    ),
                  if (tab != AppCenterTab.vms)
                    ProModeSignpostBanner(
                      signpostId: 'apps_pro',
                      message: AppLocalizations.of(context).signpostAppsPro,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

}
