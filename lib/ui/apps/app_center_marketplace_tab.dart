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
    final items = _collectMarketItems(context, vm);
    final categories = <String>{
      for (final i in items)
        if (i.category.isNotEmpty) i.category,
    }.toList()
      ..sort();

    final categoryFiltered = selectedMarketCategory == 'all'
        ? items
        : items.where((i) => i.category == selectedMarketCategory).toList();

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
            categories: categories,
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
  ) {
    final items = <_MarketAppItem>[];
    if (selectedSourceFilter == 'all' || selectedSourceFilter == 'official') {
      for (final app in vm.catalogApps) {
        final cat = app.categories.isNotEmpty ? app.categories.first : 'utilities';
        items.add((
          isOfficial: true,
          official: app,
          external: null,
          identifier: app.name,
          title: app.title,
          subtitle: app.description,
          category: cat.toLowerCase(),
          sourceLabel: AppLocalizations.of(context).appHubTruenasOfficial,
        ));
      }
    }
    final preferZh = Localizations.localeOf(context).languageCode == 'zh';
    for (final ext in vm.externalStoreApps) {
      if (selectedSourceFilter != 'all' &&
          selectedSourceFilter != ext.sourceId) {
        continue;
      }
      items.add((
        isOfficial: false,
        official: null,
        external: ext,
        identifier: ext.appKey,
        title: ext.displayTitle(preferChineseMetadata: preferZh),
        subtitle: ext.displayTagline(preferChineseMetadata: preferZh),
        category: ext.category.toLowerCase(),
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
  }) {
    final visual = CatalogCategoryPresenter.resolve(item.category);
    final localizedCat = CatalogCategoryPresenter.localizedLabel(
      item.category,
      AppLocalizations.of(context),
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
            Expanded(
              child: Text(
                item.subtitle.isNotEmpty
                    ? item.subtitle
                    : AppLocalizations.of(context).appHubOneClickAdaptedInstall,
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
    required List<String> categories,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildMarketSearchRow(context, vm),
        const SizedBox(height: 12),
        _buildMarketSourceChips(context, vm),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildMarketCategoryChips(context, categories),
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

  Widget _buildMarketSourceChips(BuildContext context, DashboardViewModel vm) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            key: const Key('market_source_all'),
            label: Text(AppLocalizations.of(context).appHubAllSources),
            selected: selectedSourceFilter == 'all',
            onSelected: (_) => rebuild(() {
              selectedSourceFilter = 'all';
              selectedMarketCategory = 'all';
            }),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            key: const Key('market_source_official'),
            avatar: const Icon(Icons.verified_outlined, size: 15),
            label: Text(
              AppLocalizations.of(context)
                  .appHubTruenasOfficialCount(vm.catalogApps.length.toString()),
            ),
            selected: selectedSourceFilter == 'official',
            onSelected: (_) => rebuild(() {
              selectedSourceFilter = 'official';
              selectedMarketCategory = 'all';
            }),
          ),
          const SizedBox(width: 8),
          for (final src in vm.externalStoreSources) ...[
            ChoiceChip(
              key: Key('market_source_${src.id}'),
              avatar: const Icon(Icons.archive_outlined, size: 15),
              label: Text('${src.name} (${src.appCount})'),
              selected: selectedSourceFilter == src.id,
              onSelected: (_) => rebuild(() {
                selectedSourceFilter = src.id;
                selectedMarketCategory = 'all';
              }),
            ),
            const SizedBox(width: 8),
          ],
          ActionChip(
            key: const Key('market_add_store_chip'),
            avatar: const Icon(Icons.add_rounded, size: 15),
            label: Text(AppLocalizations.of(context).appHubAddStore),
            onPressed: () => ExternalStoreManagerSheet.show(context),
          ),
        ],
      ),
    );
  }

  Widget _buildMarketCategoryChips(
    BuildContext context,
    List<String> categories,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            visualDensity: VisualDensity.compact,
            label: Text(AppLocalizations.of(context).appHubAllCategories),
            selected: selectedMarketCategory == 'all',
            onSelected: (_) => rebuild(() => selectedMarketCategory = 'all'),
          ),
          const SizedBox(width: 6),
          for (final c in categories.take(16)) ...[
            ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: Text(
                CatalogCategoryPresenter.localizedLabel(
                  c,
                  AppLocalizations.of(context),
                ),
              ),
              selected: selectedMarketCategory == c,
              onSelected: (_) => rebuild(() => selectedMarketCategory = c),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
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
    return [
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: bodyPad.left),
        sliver: widget.isCompactMobile
            ? SliverList.separated(
                itemCount: shown.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, idx) => SizedBox(
                  height: 172,
                  child: _buildMarketCard(
                    context,
                    item: shown[idx],
                    vm: vm,
                    dockerReady: dockerReady,
                  ),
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
                itemBuilder: (_, idx) => _buildMarketCard(
                  context,
                  item: shown[idx],
                  vm: vm,
                  dockerReady: dockerReady,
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
