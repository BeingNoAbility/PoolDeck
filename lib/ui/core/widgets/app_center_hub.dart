import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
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
import 'package:pooldeck/ui/core/widgets/pooldeck_swipeable_tabs.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/virtualization/virtual_machines_view.dart';
import 'package:provider/provider.dart';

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
  });

  final bool isCompactMobile;
  final String? initialTab;

  @override
  State<AppCenterHub> createState() => _AppCenterHubState();
}

class _AppCenterHubState extends State<AppCenterHub> {
  final _scrollCtrl = ScrollController();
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
    final parsed = AppCenterTab.parse(widget.initialTab);
    if (parsed != null) {
      _activeTab = parsed;
      _userChoseTab = true;
    } else {
      final installed =
          context.read<DashboardViewModel>().snapshot?.installedApps ?? const [];
      _activeTab =
          installed.isEmpty ? AppCenterTab.scenarios : AppCenterTab.installed;
    }
    CuratedAppsUseCase.ensureExternalScenariosLoaded();
  }

  @override
  void didUpdateWidget(covariant AppCenterHub oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: isZh ? '同步 TrueNAS 官方应用目录' : 'Sync Official TrueNAS Catalog',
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
          child: Wrap(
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
                  style: widget.isCompactMobile
                      ? ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: WidgetStateProperty.all(
                            const EdgeInsets.symmetric(horizontal: 10),
                          ),
                        )
                      : null,
                  segments: [
                    ButtonSegment<AppCenterTab>(
                      value: AppCenterTab.installed,
                      label: Text(
                        isZh
                            ? '我的应用 (${installedApps.length})'
                            : (widget.isCompactMobile
                                ? 'Apps (${installedApps.length})'
                                : 'My Apps (${installedApps.length})'),
                        key: const Key('app_center_tab_installed'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment<AppCenterTab>(
                      value: AppCenterTab.scenarios,
                      label: Text(
                        isZh ? '精选场景' : 'Curated',
                        key: const Key('app_center_tab_scenarios'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment<AppCenterTab>(
                      value: AppCenterTab.marketplace,
                      label: Text(
                        isZh
                            ? '应用市场'
                            : (widget.isCompactMobile ? 'Market' : 'Marketplace'),
                        key: const Key('app_center_tab_marketplace'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (showVmsTab)
                      ButtonSegment<AppCenterTab>(
                        value: AppCenterTab.vms,
                        label: Text(
                          workloadCount > 0
                              ? (isZh
                                  ? '虚拟化 ($workloadCount)'
                                  : 'VM / LXC ($workloadCount)')
                              : (isZh ? '虚拟化' : 'VM / LXC'),
                          key: const Key('app_center_tab_vms'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  selected: {_activeTab},
                  onSelectionChanged: (sel) => _selectTab(sel.first),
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
                              l10n.appsEngineRunningBadge(docker?.pool ?? ''),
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
                            : () => ComposeImportAndAdaptSheet.show(context),
                        icon: const Icon(
                          Icons.integration_instructions_outlined,
                          size: 16,
                        ),
                        label: Text(isZh ? '导入 Compose' : 'Import Compose'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('app_center_manage_stores_btn'),
                        onPressed: () =>
                            ExternalStoreManagerSheet.show(context),
                        icon: const Icon(Icons.storefront_outlined, size: 16),
                        label: Text(
                          vm.externalStoreSources.isEmpty
                              ? (isZh ? '商店源管理' : 'App Stores')
                              : (isZh
                                  ? '商店源 (${vm.externalStoreSources.length})'
                                  : 'Stores (${vm.externalStoreSources.length})'),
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
                    const ProModeSignpostBanner(
                      signpostId: 'apps_pro',
                      messageZh: '需要运行独立虚拟机（软路由 / Home Assistant OS）、手动导入 Docker Compose 或管理第三方社区源？',
                      messageEn: 'Need KVM Virtual Machines, custom Docker Compose import, or 3rd-party community stores?',
                    ),
                  if (widget.isCompactMobile) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: vm.openNativeWebUi,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: Text(l10n.dashboardOpenNativeUi),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInstalledTab(
    BuildContext context, {
    required AppLocalizations l10n,
    required bool isZh,
    required DashboardViewModel vm,
    required List<InstalledAppDto> installedApps,
  }) {
    if (installedApps.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.appsInstalledEmpty,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => _selectTab(AppCenterTab.scenarios),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                    label: Text(isZh ? '浏览精选场景' : 'Explore Curated Scenarios'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _selectTab(AppCenterTab.marketplace),
                    icon: const Icon(Icons.explore_outlined, size: 16),
                    label: Text(isZh ? '浏览应用市场' : 'Browse Marketplace'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final upgradableApps =
        installedApps.where((a) => a.upgradeAvailable).toList(growable: false);
    final showBulkUpgrade =
        vm.supportsBulkAppUpgrade && upgradableApps.isNotEmpty;

    Future<void> runBulkUpgrade() async {
      final names = upgradableApps.map((a) => a.name).toList(growable: false);
      final plan = vm.planUpgradeAppsBulk(names);
      final showTech = context.read<AppPreferencesViewModel>().isProMode;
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
          title: PoolDeckZhLocalizer.localizePlan(plan, isZh: isZh).title,
          progressStream: vm.upgradeAppsBulk(names),
        ),
      );
      if (ok == true && context.mounted) {
        await vm.refresh(forceRefresh: true);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isZh
                    ? '已完成 ${names.length} 个应用的顺序批量升级。'
                    : 'Bulk upgraded ${names.length} app(s).',
              ),
            ),
          );
        }
      }
    }

    final bulkUpgradeBanner = showBulkUpgrade
        ? Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              key: const Key('apps_upgrade_all_banner'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.system_update_alt_rounded,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            isZh
                                ? '有 ${upgradableApps.length} 个应用可更新，支持一键顺序批量升级'
                                : '${upgradableApps.length} app update(s) ready (sequential bulk upgrade)',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('apps_upgrade_all_btn'),
                      onPressed: vm.isReadOnlySession ? null : runBulkUpgrade,
                      icon: const Icon(Icons.upgrade_rounded, size: 16),
                      label: Text(
                        isZh
                            ? '全部一键升级 (${upgradableApps.length})'
                            : 'Upgrade All (${upgradableApps.length})',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        : null;

    final query = _installedSearchCtrl.text.trim().toLowerCase();
    final runningCount = installedApps.where((a) => a.isRunning).length;
    final stoppedCount = installedApps.where((a) => !a.isRunning).length;
    final filteredApps = installedApps.where((app) {
      if (_installedFilter == 'running' && !app.isRunning) return false;
      if (_installedFilter == 'stopped' && app.isRunning) return false;
      if (_installedFilter == 'upgradable' && !app.upgradeAvailable) {
        return false;
      }
      if (query.isNotEmpty) {
        final portHit = app.usedPorts.any((p) => '$p'.contains(query));
        if (!app.name.toLowerCase().contains(query) &&
            !app.version.toLowerCase().contains(query) &&
            !portHit) {
          return false;
        }
      }
      return true;
    }).toList(growable: false);

    final showDenseToolbar =
        installedApps.length >= 4 ||
        query.isNotEmpty ||
        _installedFilter != 'all';

    final denseToolbar = showDenseToolbar
        ? Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: TextField(
                          key: const Key('installed_apps_search_field'),
                          controller: _installedSearchCtrl,
                          onChanged: (_) => setState(() {}),
                          style: Theme.of(context).textTheme.bodySmall,
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 16,
                            ),
                            suffixIcon: query.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 15,
                                    ),
                                    onPressed: () {
                                      _installedSearchCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            hintText: isZh
                                ? '搜索已装应用或端口 (${installedApps.length})…'
                                : 'Search apps or ports (${installedApps.length})…',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      key: const Key('installed_apps_expand_toggle_btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => setState(() {
                        _installedBulkExpanded =
                            !(_installedBulkExpanded ?? false);
                      }),
                      icon: Icon(
                        (_installedBulkExpanded ?? false)
                            ? Icons.unfold_less_rounded
                            : Icons.unfold_more_rounded,
                        size: 16,
                      ),
                      label: Text(
                        (_installedBulkExpanded ?? false)
                            ? (isZh ? '收起' : 'Collapse')
                            : (isZh ? '展开' : 'Expand'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final chip in [
                        ('all', isZh ? '全部 (${installedApps.length})' : 'All (${installedApps.length})'),
                        ('running', isZh ? '运行中 ($runningCount)' : 'Running ($runningCount)'),
                        ('stopped', isZh ? '已停止 ($stoppedCount)' : 'Stopped ($stoppedCount)'),
                        if (upgradableApps.isNotEmpty)
                          ('upgradable', isZh ? '可更新 (${upgradableApps.length})' : 'Updates (${upgradableApps.length})'),
                      ]) ...[
                        ChoiceChip(
                          key: Key('installed_apps_filter_${chip.$1}'),
                          visualDensity: VisualDensity.compact,
                          selected: _installedFilter == chip.$1,
                          label: Text(
                            chip.$2,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onSelected: (_) =>
                              setState(() => _installedFilter = chip.$1),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          )
        : null;

    Widget buildAppCard(InstalledAppDto app) => InstalledAppCard(
          app: app,
          expanded: _installedBulkExpanded,
          onExpansionChanged: (_) {
            if (_installedBulkExpanded != null) {
              setState(() => _installedBulkExpanded = null);
            }
          },
        );

    final emptyFilterHint = filteredApps.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                isZh ? '没有匹配筛选条件的应用' : 'No installed apps match the filter',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          )
        : null;

    if (widget.isCompactMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?bulkUpgradeBanner,
          ?denseToolbar,
          ?emptyFilterHint,
          for (final app in filteredApps) ...[
            buildAppCard(app),
            const SizedBox(height: 8),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?bulkUpgradeBanner,
        ?denseToolbar,
        ?emptyFilterHint,
        if (filteredApps.isNotEmpty)
          LayoutBuilder(
            builder: (ctx, constraints) {
              final cols = constraints.maxWidth >= 1060
                  ? 3
                  : (constraints.maxWidth >= 660 ? 2 : 1);
              if (cols == 1) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final app in filteredApps) ...[
                      buildAppCard(app),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
              }
              // Independent masonry columns so expanding one collapsible app card
              // never stretches adjacent collapsed cards to match its height.
              final columns = List.generate(cols, (_) => <Widget>[]);
              for (var i = 0; i < filteredApps.length; i++) {
                final col = i % cols;
                if (columns[col].isNotEmpty) {
                  columns[col].add(const SizedBox(height: 10));
                }
                columns[col].add(buildAppCard(filteredApps[i]));
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = 0; c < cols; c++) ...[
                    if (c > 0) const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: columns[c],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _buildScenariosTab(
    BuildContext context, {
    required AppLocalizations l10n,
    required bool isZh,
    required DashboardViewModel vm,
    required bool dockerReady,
  }) {
    final snap = vm.snapshot;
    final detectedMatches = vm.detectedScenarioApps;
    final detectedByFingerprint = {
      for (final m in detectedMatches) m.fingerprintId: m,
    };

    const filterCategories = [
      CloudServiceCategory.remoteAccess,
      CloudServiceCategory.photoLibrary,
      CloudServiceCategory.mediaCenter,
      CloudServiceCategory.encryptedPeerBackup,
      CloudServiceCategory.webFiles,
    ];

    final visibleScenarios = (_selectedScenarioCategory == null
            ? vm.curatedAppsUseCase.coreScenarios
            : vm.curatedAppsUseCase.templatesForCategory(_selectedScenarioCategory!))
        .toList();

    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;

    Widget buildScenarioCard(CuratedAppTemplate template, {bool stretch = false}) {
      final existing = detectedByFingerprint[template.defaultAppName];
      final existingPortal = existing != null
          ? vm.effectivePortalUrlFor(existing.app)
          : null;
      final bestFor = isZh ? template.bestForZh : template.bestForEn;
      final installBtnKey = Key(
        '${widget.isCompactMobile ? 'mobile' : 'desktop'}_install_app_${template.defaultAppName}',
      );
      final syncthingPairKey = Key(
        widget.isCompactMobile
            ? 'mobile_open_syncthing_pair_btn'
            : 'open_syncthing_pair_btn',
      );

      final card = PoolDeckHoverCard(
        padding: EdgeInsets.all(widget.isCompactMobile ? 16 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SquircleIconBadge(
                  icon: iconForCuratedApp(template.id),
                  color: Theme.of(context).colorScheme.primary,
                  size: widget.isCompactMobile ? 38 : 40,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.isCompactMobile && existing != null)
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              template.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Container(
                              key: Key(
                                'detected_badge_${template.defaultAppName}',
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: context.semanticColors.healthy
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isPro
                                    ? l10n.appsDetectedExistingBadge(
                                        existing.isCatalogInstall
                                            ? 'Catalog'
                                            : 'Compose',
                                      )
                                    : (isZh ? '已安装' : 'Installed'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      fontSize: 10.5,
                                      color: context.semanticColors.healthy,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          template.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      if (isPro) ...[
                        const SizedBox(height: 2),
                        Text(
                          template.prefersOfficialCatalog
                              ? (isZh
                                  ? 'TrueNAS 官方目录底座'
                                  : 'Official TrueNAS Catalog')
                              : (isZh ? '精选声明式 Compose' : 'Curated Compose'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: template.prefersOfficialCatalog
                                        ? context.semanticColors.healthy
                                        : Theme.of(context).colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!widget.isCompactMobile && existing != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 185),
                      child: Container(
                        key: Key('detected_badge_${template.defaultAppName}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: context.semanticColors.healthy
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isPro
                              ? l10n.appsDetectedExistingBadge(
                                  existing.isCatalogInstall
                                      ? 'Catalog'
                                      : 'Compose',
                                )
                              : (isZh ? '已安装' : 'Installed'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    fontSize: 10.5,
                                    color: context.semanticColors.healthy,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              descriptionForCuratedApp(l10n, template.id),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (bestFor.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  bestFor,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
            if (stretch) const Spacer() else const SizedBox(height: 12),
            if (stretch) const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (existing != null) ...[
                  if (existing.app.isRunning && existingPortal != null)
                    FilledButton.icon(
                      key: Key('open_existing_app_${template.defaultAppName}'),
                      onPressed: () {
                        final uri = Uri.tryParse(existingPortal);
                        if (uri != null) vm.openNativeWebUi(uri);
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: Text(isZh ? '打开应用' : 'Open App'),
                    ),
                  OutlinedButton.icon(
                    key: Key('manage_existing_app_${template.defaultAppName}'),
                    onPressed: () => _selectTab(AppCenterTab.installed),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(isZh ? '管理实例' : 'Manage'),
                  ),
                  PopupMenuButton<String>(
                    key: Key('existing_app_more_${template.defaultAppName}'),
                    tooltip: isZh ? '更多选项' : 'More',
                    onSelected: (v) {
                      if (v == 'install_another') {
                        _openScenarioInstall(context, template);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem<String>(
                        key: installBtnKey,
                        value: 'install_another',
                        enabled: dockerReady && !vm.isReadOnlySession,
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.add_circle_outline_rounded,
                            size: 18,
                          ),
                          title: Text(
                            isZh ? '安装新实例' : 'Install New Instance',
                          ),
                        ),
                      ),
                    ],
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: context.semanticColors.cardBorder,
                        ),
                      ),
                      child: Icon(
                        Icons.more_horiz_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ] else
                  FilledButton.tonalIcon(
                    key: installBtnKey,
                    onPressed: (!dockerReady || vm.isReadOnlySession)
                        ? null
                        : () => _openScenarioInstall(context, template),
                    icon:
                        const Icon(Icons.add_circle_outline_rounded, size: 18),
                    label: Text(l10n.appsInstallAction),
                  ),
                if (template.supportsSyncthingPairing)
                  FilledButton.icon(
                    key: syncthingPairKey,
                    onPressed: (existing == null &&
                            !(snap?.serverProfile.isDemo ?? false))
                        ? null
                        : () => showPoolDeckActionSheet<void>(
                              context: context,
                              desktopWidth: 580,
                              builder: (_) => SyncthingPeerBackupDialog(
                                initialPort:
                                    existing?.app.preferredWebPort ?? 8384,
                              ),
                            ),
                    icon: const Icon(
                      Icons.enhanced_encryption_rounded,
                      size: 16,
                    ),
                    label: Text(l10n.syncthingPairAction),
                  ),
              ],
            ),
          ],
        ),
      );

      return widget.isCompactMobile
          ? Padding(padding: const EdgeInsets.only(bottom: 10), child: card)
          : card;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Scenario Category Pills (Wrap on Desktop, horizontal pills on Mobile)
        if (widget.isCompactMobile)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  key: const Key('cat_chip_all'),
                  label: Text(isZh ? '全部场景' : 'All Scenarios'),
                  selected: _selectedScenarioCategory == null,
                  onSelected: (_) =>
                      setState(() => _selectedScenarioCategory = null),
                ),
                const SizedBox(width: 8),
                for (final cat in filterCategories) ...[
                  ChoiceChip(
                    key: Key('cat_chip_${cat.name}'),
                    avatar: Icon(iconForCategory(cat), size: 15),
                    label: Text(labelForCategory(l10n, cat)),
                    selected: _selectedScenarioCategory == cat,
                    onSelected: (_) =>
                        setState(() => _selectedScenarioCategory = cat),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const Key('cat_chip_all'),
                label: Text(isZh ? '全部场景' : 'All Scenarios'),
                selected: _selectedScenarioCategory == null,
                onSelected: (_) =>
                    setState(() => _selectedScenarioCategory = null),
              ),
              for (final cat in filterCategories)
                ChoiceChip(
                  key: Key('cat_chip_${cat.name}'),
                  avatar: Icon(iconForCategory(cat), size: 15),
                  label: Text(labelForCategory(l10n, cat)),
                  selected: _selectedScenarioCategory == cat,
                  onSelected: (_) =>
                      setState(() => _selectedScenarioCategory = cat),
                ),
            ],
          ),
        const SizedBox(height: 16),

        if (_selectedScenarioCategory == null ||
            _selectedScenarioCategory == CloudServiceCategory.remoteAccess) ...[
          RemoteAccessStatusStrip(
            onExploreRemoteOptions: () => setState(
              () => _selectedScenarioCategory =
                  CloudServiceCategory.remoteAccess,
            ),
          ),
          const SizedBox(height: 16),
        ],

        if (widget.isCompactMobile)
          ...visibleScenarios.map((t) => buildScenarioCard(t))
        else
          LayoutBuilder(
            builder: (ctx, constraints) {
              final cols = constraints.maxWidth >= 1040
                  ? 3
                  : (constraints.maxWidth >= 660 ? 2 : 1);
              if (cols == 1) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final t in visibleScenarios) ...[
                      buildScenarioCard(t),
                      const SizedBox(height: 14),
                    ],
                  ],
                );
              }
              final rows = <Widget>[];
              for (var i = 0; i < visibleScenarios.length; i += cols) {
                final slice = visibleScenarios.sublist(
                  i,
                  (i + cols).clamp(0, visibleScenarios.length),
                );
                rows.add(
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i + cols < visibleScenarios.length ? 16 : 0,
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var c = 0; c < cols; c++) ...[
                            if (c > 0) const SizedBox(width: 16),
                            Expanded(
                              child: c < slice.length
                                  ? buildScenarioCard(slice[c], stretch: true)
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              );
            },
          ),
      ],
    );
  }

  List<Widget> _buildMarketplaceSlivers(
    BuildContext context, {
    required bool isZh,
    required DashboardViewModel vm,
    required bool dockerReady,
    required EdgeInsets bodyPad,
  }) {
    final officialApps = vm.catalogApps;
    final externalSources = vm.externalStoreSources;
    final externalApps = vm.externalStoreApps;
    final query = _searchCtrl.text.trim();

    final List<({
      bool isOfficial,
      CatalogAppSummaryDto? official,
      ExternalStoreAppEntry? external,
      String identifier,
      String title,
      String subtitle,
      String category,
      String sourceLabel,
    })> items = [];

    if (_selectedSourceFilter == 'all' || _selectedSourceFilter == 'official') {
      for (final app in officialApps) {
        final cat = app.categories.isNotEmpty ? app.categories.first : 'utilities';
        items.add((
          isOfficial: true,
          official: app,
          external: null,
          identifier: app.name,
          title: app.title,
          subtitle: app.description,
          category: cat.toLowerCase(),
          sourceLabel: isZh ? 'TrueNAS 官方' : 'TrueNAS Official',
        ));
      }
    }
    for (final ext in externalApps) {
      if (_selectedSourceFilter != 'all' &&
          _selectedSourceFilter != ext.sourceId) {
        continue;
      }
      items.add((
        isOfficial: false,
        official: null,
        external: ext,
        identifier: ext.appKey,
        title: ext.displayTitle(isZh: isZh),
        subtitle: ext.displayTagline(isZh: isZh),
        category: ext.category.toLowerCase(),
        sourceLabel: ext.sourceName,
      ));
    }

    final categories = <String>{
      for (final i in items)
        if (i.category.isNotEmpty) i.category,
    }.toList()
      ..sort();

    final categoryFiltered = _selectedMarketCategory == 'all'
        ? items
        : items.where((i) => i.category == _selectedMarketCategory).toList();

    final filtered = CatalogSearchRanker.rank(
      categoryFiltered.map(
        (item) => CatalogSearchCandidate(
          payload: item,
          identifier: item.identifier,
          title: item.title,
          subtitle: item.subtitle,
          category: item.category,
          localizedCategory: CatalogCategoryPresenter.localizedLabel(
            item.category,
            isZh: isZh,
          ),
          isOfficial: item.isOfficial,
        ),
      ),
      query,
    );

    final shown = filtered.take(_marketDisplayLimit).toList(growable: false);

    Widget buildMarketCard(
      ({
        bool isOfficial,
        CatalogAppSummaryDto? official,
        ExternalStoreAppEntry? external,
        String identifier,
        String title,
        String subtitle,
        String category,
        String sourceLabel,
      }) item,
    ) {
      final visual = CatalogCategoryPresenter.resolve(item.category);
      final localizedCat = CatalogCategoryPresenter.localizedLabel(
        item.category,
        isZh: isZh,
      );
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SquircleIconBadge(
                    icon: visual.icon,
                    color: visual.color,
                    backgroundColor: visual.color.withValues(alpha: 0.14),
                    size: 34,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${item.sourceLabel} · $localizedCat',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                  if (item.isOfficial)
                    Tooltip(
                      message: isZh ? 'TrueNAS 官方目录认证' : 'Official TrueNAS Catalog',
                      child: Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: context.semanticColors.healthy,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Text(
                  item.subtitle.isNotEmpty
                      ? item.subtitle
                      : (isZh ? '通过标准模板一键适配安装' : 'One-click adapted install'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  key: Key(
                    item.isOfficial
                        ? 'market_install_official_${item.official!.name}'
                        : 'market_install_ext_${item.external!.sourceId}_${item.external!.appKey}',
                  ),
                  onPressed: (!dockerReady || vm.isReadOnlySession)
                      ? null
                      : () {
                          if (item.isOfficial) {
                            OfficialCatalogInstallSheet.show(
                              context,
                              catalogAppName: item.official!.name,
                              train: item.official!.train,
                              initialDisplayTitle: item.official!.title,
                            );
                          } else {
                            final ext = item.external!;
                            ComposeImportAndAdaptSheet.show(
                              context,
                              initialYaml: ext.composeYaml,
                              initialAppName: ext.appKey,
                              initialTitle: ext.displayTitle(isZh: isZh),
                            );
                          }
                        },
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: Text(
                    item.isOfficial
                        ? (isZh ? '安装' : 'Install')
                        : (isZh ? '适配安装' : 'Adapt & Install'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final headerControls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Search + Sync Row
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('marketplace_search_input'),
                controller: _searchCtrl,
                onChanged: (_) => setState(() => _marketDisplayLimit = 60),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: isZh
                      ? '搜索 TrueNAS 官方与已订阅社区应用（如 jellyfin、immich）…'
                      : 'Search Official TrueNAS & subscribed community apps…',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              key: const Key('marketplace_sync_official_btn'),
              tooltip:
                  isZh ? '同步 TrueNAS 官方目录 (catalog.sync)' : 'Sync Official Catalog',
              onPressed: vm.isReadOnlySession
                  ? () => vm.loadOfficialCatalog(forceRefresh: true)
                  : () => _syncOfficialCatalog(vm),
              icon: const Icon(Icons.sync_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Source Filter Capsules
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                key: const Key('market_source_all'),
                label: Text(isZh ? '全部来源' : 'All Sources'),
                selected: _selectedSourceFilter == 'all',
                onSelected: (_) => setState(() {
                  _selectedSourceFilter = 'all';
                  _selectedMarketCategory = 'all';
                }),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                key: const Key('market_source_official'),
                avatar: const Icon(Icons.verified_outlined, size: 15),
                label: Text(
                  isZh
                      ? 'TrueNAS 官方 (${officialApps.length})'
                      : 'TrueNAS Official (${officialApps.length})',
                ),
                selected: _selectedSourceFilter == 'official',
                onSelected: (_) => setState(() {
                  _selectedSourceFilter = 'official';
                  _selectedMarketCategory = 'all';
                }),
              ),
              const SizedBox(width: 8),
              for (final src in externalSources) ...[
                ChoiceChip(
                  key: Key('market_source_${src.id}'),
                  avatar: const Icon(Icons.archive_outlined, size: 15),
                  label: Text('${src.name} (${src.appCount})'),
                  selected: _selectedSourceFilter == src.id,
                  onSelected: (_) => setState(() {
                    _selectedSourceFilter = src.id;
                    _selectedMarketCategory = 'all';
                  }),
                ),
                const SizedBox(width: 8),
              ],
              ActionChip(
                key: const Key('market_add_store_chip'),
                avatar: const Icon(Icons.add_rounded, size: 15),
                label: Text(isZh ? '添加社区源' : 'Add Store'),
                onPressed: () => ExternalStoreManagerSheet.show(context),
              ),
            ],
          ),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(isZh ? '全部分类' : 'All Categories'),
                  selected: _selectedMarketCategory == 'all',
                  onSelected: (_) =>
                      setState(() => _selectedMarketCategory = 'all'),
                ),
                const SizedBox(width: 6),
                for (final c in categories.take(16)) ...[
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      CatalogCategoryPresenter.localizedLabel(c, isZh: isZh),
                    ),
                    selected: _selectedMarketCategory == c,
                    onSelected: (_) =>
                        setState(() => _selectedMarketCategory = c),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
      ],
    );

    final slivers = <Widget>[
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: bodyPad.left),
        sliver: SliverToBoxAdapter(child: headerControls),
      ),
    ];

    if (vm.isCatalogLoading) {
      slivers.add(
        const SliverPadding(
          padding: EdgeInsets.symmetric(vertical: 32),
          sliver: SliverToBoxAdapter(
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      );
    } else if (filtered.isEmpty) {
      slivers.add(
        SliverPadding(
          padding: EdgeInsets.fromLTRB(bodyPad.left, 0, bodyPad.right, bodyPad.bottom),
          sliver: SliverToBoxAdapter(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vm.catalogError != null
                          ? (isZh
                              ? '读取官方目录失败：${vm.catalogError}'
                              : 'Failed to load catalog: ${vm.catalogError}')
                          : (officialApps.isEmpty && externalApps.isEmpty
                              ? (vm.isReadOnlySession
                                  ? (isZh
                                      ? 'TrueNAS 官方应用目录当前为空（NAS 端尚未同步官方 Catalog），且当前为只读模式无法触发在线同步。您已部署的自定义 Docker / Compose 应用均可在「我的应用」页查看。'
                                      : 'TrueNAS official catalog is empty (not synced on the NAS yet) and Read-Only mode cannot trigger a catalog sync. Your deployed Custom Compose apps remain visible in "My Apps".')
                                  : (isZh
                                      ? '官方应用目录当前为空（可能 TrueNAS 刚部署尚未同步目录，或处于离线内网）。'
                                      : 'Official catalog is currently empty (TrueNAS may not have synced yet or is offline).'))
                              : (isZh
                                  ? '未找到匹配的应用，试试换个关键词。'
                                  : 'No matching apps found. Try another keyword.')),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!vm.isReadOnlySession)
                          FilledButton.tonalIcon(
                            onPressed: () => _syncOfficialCatalog(vm),
                            icon: const Icon(Icons.sync_rounded, size: 16),
                            label: Text(
                              isZh ? '立即同步官方目录' : 'Sync Official Catalog',
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => ExternalStoreManagerSheet.show(context),
                          icon: const Icon(Icons.storefront_outlined, size: 16),
                          label: Text(
                            isZh ? '管理第三方商店源' : 'Manage Community Stores',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      // Lazy virtualized SliverGrid / SliverList keeps desktop RSS lean even
      // across 570+ official & community catalog apps.
      slivers.add(
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: bodyPad.left),
          sliver: widget.isCompactMobile
              ? SliverList.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) => SizedBox(
                    height: 172,
                    child: buildMarketCard(shown[idx]),
                  ),
                )
              : SliverGrid.builder(
                  itemCount: shown.length,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 340,
                    mainAxisExtent: 176,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                  ),
                  itemBuilder: (_, idx) => buildMarketCard(shown[idx]),
                ),
        ),
      );

      if (filtered.length > shown.length) {
        slivers.add(
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              bodyPad.left,
              14,
              bodyPad.right,
              bodyPad.bottom,
            ),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: OutlinedButton(
                  onPressed: () => setState(() => _marketDisplayLimit += 60),
                  child: Text(
                    isZh
                        ? '加载更多（剩余 ${filtered.length - shown.length} 款）'
                        : 'Show More (${filtered.length - shown.length} remaining)',
                  ),
                ),
              ),
            ),
          ),
        );
      } else {
        slivers.add(
          SliverToBoxAdapter(child: SizedBox(height: bodyPad.bottom)),
        );
      }
    }

    return slivers;
  }
}
