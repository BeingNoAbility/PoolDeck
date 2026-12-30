import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/apps/compose_import_and_adapt_sheet.dart';
import 'package:pooldeck/ui/apps/external_store_manager_sheet.dart';
import 'package:pooldeck/ui/apps/app_deployment_wizards.dart';
import 'package:pooldeck/ui/apps/official_catalog_install_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_horizontal_scroller.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_swipe_tab_bar.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_swipeable_tabs.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/virtualization/virtual_machines_view.dart';
import 'package:provider/provider.dart';
import 'app_center_installed_tab.dart';
import 'app_center_scenarios_tab.dart';
import 'app_center_marketplace_tab.dart';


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
    this.focusNonce,
  });

  final bool isCompactMobile;
  final String? initialTab;
  final String? focusApp;
  final Object? focusNonce;

  @override
  State<AppCenterHub> createState() => AppCenterHubState();
}

class AppCenterHubState extends State<AppCenterHub> {
  void rebuild(VoidCallback fn) => setState(fn);

  final _scrollCtrl = ScrollController();
  late final PageController _mobilePageController;
  late AppCenterTab _activeTab;
  bool _userChoseTab = false;
  CloudServiceCategory? selectedScenarioCategory;

  // Installed tab quick search, status filter & bulk fold override
  final installedSearchCtrl = TextEditingController();
  String installedFilter = 'all'; // 'all', 'running', 'stopped', 'upgradable'
  bool? installedBulkExpanded;

  // Marketplace tab filters
  final searchCtrl = TextEditingController();
  String selectedSourceFilter = 'all'; // 'all', 'official', or external sourceId
  String selectedMarketCategory = 'all';
  bool marketCategoriesExpanded = false;
  int marketDisplayLimit = 60;

  @override
  void initState() {
    super.initState();
    final focus = widget.focusApp?.trim() ?? '';
    final parsed = AppCenterTab.parse(widget.initialTab);
    if (focus.isNotEmpty) {
      _activeTab = AppCenterTab.installed;
      _userChoseTab = true;
      installedSearchCtrl.text = focus;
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
    CuratedAppsUseCase.ensureExternalScenariosLoaded(
      loadAsset: rootBundle.loadString,
    );
    _scheduleTabSideEffects(_activeTab);
  }

  @override
  void didUpdateWidget(covariant AppCenterHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nonceChanged =
        widget.focusNonce != null && widget.focusNonce != oldWidget.focusNonce;
    final focus = widget.focusApp?.trim() ?? '';
    final oldFocus = oldWidget.focusApp?.trim() ?? '';
    if (focus.isNotEmpty && (focus != oldFocus || nonceChanged)) {
      installedSearchCtrl.text = focus;
      installedFilter = 'all';
      _activeTab = AppCenterTab.installed;
      _userChoseTab = true;
      _scheduleTabSideEffects(AppCenterTab.installed);
      return;
    }
    if (widget.initialTab != oldWidget.initialTab || nonceChanged) {
      final parsed = AppCenterTab.parse(widget.initialTab);
      if (parsed != null) {
        if (parsed == AppCenterTab.installed &&
            focus.isEmpty &&
            nonceChanged) {
          installedSearchCtrl.clear();
          installedFilter = 'all';
        }
        _activeTab = parsed;
        _userChoseTab = true;
        _scheduleTabSideEffects(parsed);
      }
    }
  }

  void _scheduleTabSideEffects(AppCenterTab tab) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _runTabSideEffects(tab);
    });
  }

  void _runTabSideEffects(AppCenterTab tab) {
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

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _mobilePageController.dispose();
    installedSearchCtrl.dispose();
    searchCtrl.dispose();
    super.dispose();
  }

  void selectTab(AppCenterTab tab) {
    setState(() {
      _activeTab = tab;
      _userChoseTab = true;
    });
    _runTabSideEffects(tab);
  }

  Future<void> syncOfficialCatalog(DashboardViewModel vm) async {
    if (!SessionAccessPolicy.of(context, listen: false)
        .canWrite(const ['catalog.sync'])) {
      await vm.loadOfficialCatalog(forceRefresh: true);
      return;
    }
    final title = AppLocalizations.of(context).appHubSyncOfficialTruenasCatalog;
    final plan = ExecutionPlan(
      titleMessage: LocalizedMessage.literal(title),
      summaryMessage: LocalizedMessage.literal(title),
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage.literal(title),
          rpcMethod: 'catalog.sync',
          rpcParamsPreview: const [],
          isJob: true,
        ),
      ],
    );
    final ok = await PoolDeckActionRunner.of(context).runJob(
      context,
      plan: plan,
      riskTier: OperationRiskTier.low,
      detachStreamOnBackground: true,
      startJob: () => vm.syncOfficialCatalog(),
    );
    if (ok && mounted) {
      await vm.loadOfficialCatalog(forceRefresh: true);
    }
  }

  Future<void> openScenarioInstall(
    BuildContext context,
    CuratedAppTemplate template,
  ) async {
    bool? installed;
    if (template.id == CuratedAppId.tailscale) {
      installed = await showPoolDeckActionSheet<bool>(
        context: context,
        desktopWidth: 560,
        builder: (_) => const TailscaleRemoteWizardDialog(),
      );
    } else if (template.prefersOfficialCatalog) {
      installed = await OfficialCatalogInstallSheet.show(
        context,
        catalogAppName: template.officialCatalogName!,
        train: template.officialCatalogTrain,
        initialDisplayTitle: template.displayName,
        preferredStorageSlot: template.officialStorageSlot,
        preferredAdditionalMountPath: template.officialAdditionalMountPath,
        offlineFallbackTemplate: template,
      );
    } else {
      installed = await showPoolDeckActionSheet<bool>(
        context: context,
        desktopWidth: 560,
        builder: (_) => InstallCuratedAppDialog(template: template),
      );
    }
    if (installed == true && mounted) {
      selectTab(AppCenterTab.installed);
      if (widget.isCompactMobile && _mobilePageController.hasClients) {
        unawaited(
          _mobilePageController.animateToPage(
            0,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
        Padding(
          padding: headerPad,
          child: widget.isCompactMobile
              ? _buildMobileHubHeader(
                  context,
                  vm: vm,
                  installedApps: installedApps,
                  isPro: isPro,
                  dockerReady: dockerReady,
                  showVmsTab: showVmsTab,
                  workloadCount: workloadCount,
                )
              : _buildDesktopHubHeader(
                  context,
                  l10n: l10n,
                  vm: vm,
                  installedApps: installedApps,
                  docker: docker,
                  dockerReady: dockerReady,
                  isPro: isPro,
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
                  onChanged: selectTab,
                  itemBuilder: (ctx, tab) => _buildTabBody(
                    ctx,
                    tab: tab,
                    l10n: l10n,
                    vm: vm,
                    installedApps: installedApps,
                    dockerReady: dockerReady,
                    hasVirtVm: hasVirtVm,
                    showVmsTab: showVmsTab,
                    bodyPad: bodyPad,
                    controller: null,
                  ),
                )
              : _buildTabBody(
                  context,
                  tab: _activeTab,
                  l10n: l10n,
                  vm: vm,
                  installedApps: installedApps,
                  dockerReady: dockerReady,
                  hasVirtVm: hasVirtVm,
                  showVmsTab: showVmsTab,
                  bodyPad: bodyPad,
                  controller: _scrollCtrl,
                ),
        ),
      ],
    );
  }

  Widget _buildMobileHubHeader(
    BuildContext context, {
    required DashboardViewModel vm,
    required List<InstalledAppDto> installedApps,
    required bool isPro,
    required bool dockerReady,
    required bool showVmsTab,
    required int workloadCount,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PoolDeckSwipeTabBar<AppCenterTab>(
            key: const Key('app_center_segmented_tabs'),
            pageController: _mobilePageController,
            selectedValue: _activeTab,
            onSelected: selectTab,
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
          if (_activeTab != AppCenterTab.vms && isPro && dockerReady) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  key: const Key('app_center_import_compose_btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: SessionAccessPolicy.of(context)
                          .canWrite(const ['app.create'])
                      ? () => ComposeImportAndAdaptSheet.show(context)
                      : null,
                  icon: const Icon(
                    Icons.integration_instructions_outlined,
                    size: 15,
                  ),
                  label: Text(
                    AppLocalizations.of(context).appHubImportCompose,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('app_center_manage_stores_btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => ExternalStoreManagerSheet.show(context),
                  icon: const Icon(Icons.storefront_outlined, size: 15),
                  label: Text(
                    vm.externalStoreSources.isEmpty
                        ? (AppLocalizations.of(context).appHubStores)
                        : (AppLocalizations.of(context).appHubStoresCount(
                            (vm.externalStoreSources.length).toString(),
                          )),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ],
      );

  Widget _buildDesktopHubHeader(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required List<InstalledAppDto> installedApps,
    required DockerStatusDto? docker,
    required bool dockerReady,
    required bool isPro,
  }) =>
      Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PoolDeckHorizontalScroller(
            child: SegmentedButton<AppCenterTab>(
              key: const Key('app_center_segmented_tabs'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment<AppCenterTab>(
                  value: AppCenterTab.installed,
                  label: Text(
                    AppLocalizations.of(context)
                        .appHubMyApps((installedApps.length).toString()),
                    key: const Key('app_center_tab_installed'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<AppCenterTab>(
                  value: AppCenterTab.scenarios,
                  label: Text(
                    AppLocalizations.of(context).appHubCuratedTab,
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
              onSelectionChanged: (sel) => selectTab(sel.first),
            ),
          ),
          if (_activeTab != AppCenterTab.vms && (dockerReady || isPro))
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (dockerReady)
                  Container(
                    key: const Key('apps_engine_inline_pill'),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: context.semanticColors.healthy.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: context.semanticColors.healthy.withValues(alpha: 0.30),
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
                          l10n.appsEngineRunningBadge(docker?.pool ?? ''),
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
                    onPressed: SessionAccessPolicy.of(context)
                            .canWrite(const ['app.create'])
                        ? () => ComposeImportAndAdaptSheet.show(context)
                        : null,
                    icon: const Icon(Icons.integration_instructions_outlined, size: 16),
                    label: Text(AppLocalizations.of(context).appHubImportCompose),
                  ),
                  OutlinedButton.icon(
                    key: const Key('app_center_manage_stores_btn'),
                    onPressed: () => ExternalStoreManagerSheet.show(context),
                    icon: const Icon(Icons.storefront_outlined, size: 16),
                    label: Text(
                      vm.externalStoreSources.isEmpty
                          ? (AppLocalizations.of(context).appHubAppStores)
                          : (AppLocalizations.of(context)
                              .appHubStoresCount((vm.externalStoreSources.length).toString())),
                    ),
                  ),
                ],
              ],
            ),
        ],
      );

  Widget _buildTabBody(
    BuildContext context, {
    required AppCenterTab tab,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required List<InstalledAppDto> installedApps,
    required bool dockerReady,
    required bool hasVirtVm,
    required bool showVmsTab,
    required EdgeInsets bodyPad,
    required ScrollController? controller,
  }) {
    final appWriteDecision = tab != AppCenterTab.vms
        ? SessionAccessPolicy.of(context).evaluateWrite(
            requiredMethods: const [
              'app.create',
              'app.start',
              'app.stop',
              'app.update',
            ],
          )
        : const AccessDecision.allowed();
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
                if (tab != AppCenterTab.vms && appWriteDecision.isLocked)
                  OpsReadOnlyNoticeBanner(decision: appWriteDecision),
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
          ...buildMarketplaceSlivers(
            context,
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
                    buildInstalledTab(
                      context,
                      l10n: l10n,
                      vm: vm,
                      installedApps: installedApps,
                    )
                  else
                    buildScenariosTab(
                      context,
                      l10n: l10n,
                      vm: vm,
                      dockerReady: dockerReady,
                    ),
                  if (tab != AppCenterTab.vms && !showVmsTab)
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
