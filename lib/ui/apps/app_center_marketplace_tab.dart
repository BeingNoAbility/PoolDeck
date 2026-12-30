import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/external_store_models.dart';
import 'package:pooldeck/domain/use_cases/catalog_search_ranker.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/catalog_category_presenter.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/apps/compose_import_and_adapt_sheet.dart';
import 'package:pooldeck/ui/apps/external_store_manager_sheet.dart';
import 'package:pooldeck/ui/apps/official_catalog_install_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';

typedef _MarketAppItem = ({
  bool isOfficial,
  CatalogAppSummaryDto? official,
  ExternalStoreAppEntry? external,
  String identifier,
  String title,
  String subtitle,
  String category,
  String sourceLabel,
});

extension AppCenterMarketplaceTabExtension on AppCenterHubState {
  List<Widget> buildMarketplaceSlivers(
    BuildContext context, {
    required DashboardViewModel vm,
    required bool dockerReady,
    required EdgeInsets bodyPad,
  }) {
    final effectiveSource = (selectedSourceFilter == 'all' ||
            selectedSourceFilter == 'official' ||
            vm.externalStoreSources.any((s) => s.id == selectedSourceFilter))
        ? selectedSourceFilter
        : 'all';
    final items = _collectMarketItems(context, vm, effectiveSource);
    final categoryCounts = <String, int>{};
    for (final i in items) {
      if (i.category.isEmpty || i.category == 'all') continue;
      categoryCounts[i.category] = (categoryCounts[i.category] ?? 0) + 1;
    }
    final categories = categoryCounts.keys.toList()
      ..sort((a, b) {
        final cmp = categoryCounts[b]!.compareTo(categoryCounts[a]!);
        return cmp != 0 ? cmp : a.compareTo(b);
      });

    final effectiveCategory = (selectedMarketCategory == 'all' ||
            categories.contains(selectedMarketCategory))
        ? selectedMarketCategory
        : 'all';

    final categoryFiltered = effectiveCategory == 'all'
        ? items
        : items.where((i) => i.category == effectiveCategory).toList();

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
            AppLocalizations.of(context),
          ),
          isOfficial: item.isOfficial,
        ),
      ),
      searchCtrl.text.trim(),
    );

    final shown = filtered.take(marketDisplayLimit).toList(growable: false);
    final slivers = <Widget>[
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: bodyPad.left),
        sliver: SliverToBoxAdapter(
          child: _buildMarketHeaderControls(
            context,
            vm: vm,
            effectiveSource: effectiveSource,
            categories: categories,
            effectiveCategory: effectiveCategory,
          ),
        ),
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
        _buildMarketEmptySliver(context, vm: vm, bodyPad: bodyPad),
      );
    } else {
      slivers.addAll(
        _buildMarketGridSlivers(
          context,
          vm: vm,
          dockerReady: dockerReady,
          bodyPad: bodyPad,
          shown: shown,
          totalFilteredCount: filtered.length,
        ),
      );
    }
    return slivers;
  }

  List<_MarketAppItem> _collectMarketItems(
    BuildContext context,
    DashboardViewModel vm,
    String effectiveSource,
  ) {
    final items = <_MarketAppItem>[];
    if (effectiveSource == 'all' || effectiveSource == 'official') {
      for (final app in vm.catalogApps) {
        final cat = app.categories.isNotEmpty ? app.categories.first : 'utilities';
        items.add((
          isOfficial: true,
          official: app,
          external: null,
          identifier: app.name,
          title: app.title,
          subtitle: app.description,
          category: cat.trim().toLowerCase(),
          sourceLabel: AppLocalizations.of(context).appHubTruenasOfficial,
        ));
      }
    }
    final preferZh = Localizations.localeOf(context).languageCode == 'zh';
    for (final ext in vm.externalStoreApps) {
      if (effectiveSource != 'all' && effectiveSource != ext.sourceId) {
        continue;
      }
      items.add((
        isOfficial: false,
        official: null,
        external: ext,
        identifier: ext.appKey,
        title: ext.displayTitle(preferChineseMetadata: preferZh),
        subtitle: ext.displayTagline(preferChineseMetadata: preferZh),
        category: ext.category.trim().toLowerCase(),
        sourceLabel: ext.sourceName,
      ));
    }
    return items;
  }

  Widget _buildMarketCard(
    BuildContext context, {
    required _MarketAppItem item,
    required DashboardViewModel vm,
    required bool dockerReady,
    bool fixedHeight = true,
  }) {
    final visual = CatalogCategoryPresenter.resolve(item.category);
    final localizedCat = CatalogCategoryPresenter.localizedLabel(
      item.category,
      AppLocalizations.of(context),
    );
    final subtitleText = Text(
      item.subtitle.isNotEmpty
          ? item.subtitle
          : AppLocalizations.of(context).appHubOneClickAdaptedInstall,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodySmall,
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: fixedHeight ? MainAxisSize.max : MainAxisSize.min,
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
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
                    message: AppLocalizations.of(context)
                        .appHubOfficialTruenasCatalogBadge,
                    child: Icon(
                      Icons.verified_rounded,
                      size: 16,
                      color: context.semanticColors.healthy,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (fixedHeight) Expanded(child: subtitleText) else subtitleText,
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                key: Key(
                  item.isOfficial
                      ? 'market_install_official_${item.official!.name}'
                      : 'market_install_ext_${item.external!.sourceId}_${item.external!.appKey}',
                ),
                onPressed: (!dockerReady ||
                        !SessionAccessPolicy.of(context)
                            .canWrite(const ['app.create']))
                    ? null
                    : () => _openMarketItemInstall(context, item),
                icon: const Icon(Icons.download_rounded, size: 16),
                label: Text(
                  item.isOfficial
                      ? AppLocalizations.of(context).appHubInstall
                      : AppLocalizations.of(context).appHubAdaptInstall,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openMarketItemInstall(BuildContext context, _MarketAppItem item) {
    if (item.isOfficial) {
      OfficialCatalogInstallSheet.show(
        context,
        catalogAppName: item.official!.name,
        train: item.official!.train,
        initialDisplayTitle: item.official!.title,
      );
      return;
    }
    final ext = item.external!;
    ComposeImportAndAdaptSheet.show(
      context,
      initialYaml: ext.composeYaml,
      initialAppName: ext.appKey,
      initialTitle: ext.displayTitle(
        preferChineseMetadata:
            Localizations.localeOf(context).languageCode == 'zh',
      ),
    );
  }

  Widget _buildMarketHeaderControls(
    BuildContext context, {
    required DashboardViewModel vm,
    required String effectiveSource,
    required List<String> categories,
    required String effectiveCategory,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildMarketSearchRow(context, vm),
        const SizedBox(height: 12),
        _buildMarketSourceChips(context, vm, effectiveSource),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildMarketCategoryChips(context, categories, effectiveCategory),
        ],
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildMarketSearchRow(BuildContext context, DashboardViewModel vm) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('marketplace_search_input'),
            controller: searchCtrl,
            onChanged: (_) => rebuild(() => marketDisplayLimit = 60),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: AppLocalizations.of(context)
                  .appHubSearchOfficialTruenasSubscribedCommunity,
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: searchCtrl.text.isNotEmpty
                  ? IconButton(
                      tooltip: AppLocalizations.of(context).tooltipClearSearch,
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        searchCtrl.clear();
                        rebuild(() {});
                      },
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          key: const Key('marketplace_sync_official_btn'),
          tooltip: AppLocalizations.of(context).appHubSyncOfficialCatalog,
          onPressed: !SessionAccessPolicy.of(context)
                  .canWrite(const ['catalog.sync'])
              ? () => vm.loadOfficialCatalog(forceRefresh: true)
              : () => syncOfficialCatalog(vm),
          icon: const Icon(Icons.sync_rounded, size: 20),
        ),
      ],
    );
  }

  Widget _buildMarketSourceChips(
    BuildContext context,
    DashboardViewModel vm,
    String effectiveSource,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          key: const Key('market_source_all'),
          label: Text(AppLocalizations.of(context).appHubAllSources),
          selected: effectiveSource == 'all',
          onSelected: (_) => rebuild(() {
            selectedSourceFilter = 'all';
            selectedMarketCategory = 'all';
            marketCategoriesExpanded = false;
          }),
        ),
        ChoiceChip(
          key: const Key('market_source_official'),
          avatar: const Icon(Icons.verified_outlined, size: 15),
          label: Text(
            AppLocalizations.of(context)
                .appHubTruenasOfficialCount(vm.catalogApps.length.toString()),
          ),
          selected: effectiveSource == 'official',
          onSelected: (_) => rebuild(() {
            selectedSourceFilter = 'official';
            selectedMarketCategory = 'all';
            marketCategoriesExpanded = false;
          }),
        ),
        for (final src in vm.externalStoreSources)
          ChoiceChip(
            key: Key('market_source_${src.id}'),
            avatar: const Icon(Icons.archive_outlined, size: 15),
            label: Text('${src.name} (${src.appCount})'),
            selected: effectiveSource == src.id,
            onSelected: (_) => rebuild(() {
              selectedSourceFilter = src.id;
              selectedMarketCategory = 'all';
              marketCategoriesExpanded = false;
            }),
          ),
        ActionChip(
          key: const Key('market_add_store_chip'),
          avatar: const Icon(Icons.add_rounded, size: 15),
          label: Text(AppLocalizations.of(context).appHubAddStore),
          onPressed: () => ExternalStoreManagerSheet.show(context),
        ),
      ],
    );
  }

  Widget _buildMarketCategoryChips(
    BuildContext context,
    List<String> categories,
    String effectiveCategory,
  ) {
    final l10n = AppLocalizations.of(context);
    final collapsedCap = widget.isCompactMobile ? 8 : 12;
    final hasOverflow = categories.length > collapsedCap;
    final List<String> visibleCategories;
    if (!hasOverflow || marketCategoriesExpanded) {
      visibleCategories = categories;
    } else {
      final top = categories.take(collapsedCap).toList(growable: false);
      if (effectiveCategory != 'all' && !top.contains(effectiveCategory)) {
        visibleCategories = <String>[
          ...categories.take(collapsedCap - 1),
          effectiveCategory,
        ];
      } else {
        visibleCategories = top;
      }
    }
    final hiddenCount = categories.length - visibleCategories.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ChoiceChip(
          key: const Key('market_category_all'),
          visualDensity: VisualDensity.compact,
          label: Text(l10n.appHubAllCategories),
          selected: effectiveCategory == 'all',
          onSelected: (_) => rebuild(() => selectedMarketCategory = 'all'),
        ),
        for (final c in visibleCategories)
          ChoiceChip(
            key: Key('market_category_$c'),
            visualDensity: VisualDensity.compact,
            label: Text(CatalogCategoryPresenter.localizedLabel(c, l10n)),
            selected: effectiveCategory == c,
            onSelected: (_) => rebuild(() => selectedMarketCategory = c),
          ),
        if (hasOverflow)
          ActionChip(
            key: const Key('market_categories_toggle_chip'),
            visualDensity: VisualDensity.compact,
            avatar: Icon(
              marketCategoriesExpanded
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
              size: 15,
            ),
            label: Text(
              marketCategoriesExpanded
                  ? l10n.appHubCollapse
                  : l10n.appHubMoreCategories(hiddenCount.toString()),
            ),
            onPressed: () => rebuild(
              () => marketCategoriesExpanded = !marketCategoriesExpanded,
            ),
          ),
      ],
    );
  }

  Widget _buildMarketEmptySliver(
    BuildContext context, {
    required DashboardViewModel vm,
    required EdgeInsets bodyPad,
  }) {
    final l10n = AppLocalizations.of(context);
    final canSyncCatalog =
        SessionAccessPolicy.of(context).canWrite(const ['catalog.sync']);
    final message = vm.catalogError != null
        ? l10n.appHubFailedToLoadCatalog(vm.catalogError.toString())
        : (vm.catalogApps.isEmpty && vm.externalStoreApps.isEmpty
            ? (!canSyncCatalog
                ? l10n.appHubTruenasOfficialCatalogIsEmpty
                : l10n.appHubOfficialCatalogIsCurrentlyEmpty)
            : l10n.appHubNoMatchingAppsFoundTry);
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(bodyPad.left, 0, bodyPad.right, bodyPad.bottom),
      sliver: SliverToBoxAdapter(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canSyncCatalog)
                      FilledButton.tonalIcon(
                        onPressed: () => syncOfficialCatalog(vm),
                        icon: const Icon(Icons.sync_rounded, size: 16),
                        label: Text(l10n.appHubSyncOfficialCatalogAction),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => ExternalStoreManagerSheet.show(context),
                      icon: const Icon(Icons.storefront_outlined, size: 16),
                      label: Text(l10n.appHubManageCommunityStores),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildMarketGridSlivers(
    BuildContext context, {
    required DashboardViewModel vm,
    required bool dockerReady,
    required EdgeInsets bodyPad,
    required List<_MarketAppItem> shown,
    required int totalFilteredCount,
  }) {
    // Lazy virtualized SliverGrid / SliverList keeps desktop RSS lean even
    // across 570+ official & community catalog apps.
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 3.0);
    final gridMainAxisExtent = 176.0 + (textScale - 1.0) * 116.0;
    return [
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: bodyPad.left),
        sliver: widget.isCompactMobile
            ? SliverList.separated(
                itemCount: shown.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, idx) => _buildMarketCard(
                  context,
                  item: shown[idx],
                  vm: vm,
                  dockerReady: dockerReady,
                  fixedHeight: false,
                ),
              )
            : SliverGrid.builder(
                itemCount: shown.length,
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 340,
                  mainAxisExtent: gridMainAxisExtent,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                ),
                itemBuilder: (_, idx) => _buildMarketCard(
                  context,
                  item: shown[idx],
                  vm: vm,
                  dockerReady: dockerReady,
                  fixedHeight: true,
                ),
              ),
      ),
      if (totalFilteredCount > shown.length)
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
                onPressed: () => rebuild(() => marketDisplayLimit += 60),
                child: Text(
                  AppLocalizations.of(context).appHubShowMoreRemaining(
                    (totalFilteredCount - shown.length).toString(),
                  ),
                ),
              ),
            ),
          ),
        )
      else
        SliverToBoxAdapter(child: SizedBox(height: bodyPad.bottom)),
    ];
  }
}
