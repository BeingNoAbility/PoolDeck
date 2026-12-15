part of 'app_center_hub.dart';

extension _AppCenterMarketplaceTab on _AppCenterHubState {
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
          sourceLabel: AppLocalizations.of(context).appHubTruenasOfficial,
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
            AppLocalizations.of(context),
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
                      message: AppLocalizations.of(context).appHubOfficialTruenasCatalog99cb,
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
                      : (AppLocalizations.of(context).appHubOneClickAdaptedInstall),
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
                        ? (AppLocalizations.of(context).appHubInstall)
                        : (AppLocalizations.of(context).appHubAdaptInstall),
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
                onChanged: (_) => _rebuild(() => _marketDisplayLimit = 60),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: AppLocalizations.of(context).appHubSearchOfficialTruenasSubscribedCommunity,
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            _rebuild(() {});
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
                  AppLocalizations.of(context).appHubSyncOfficialCatalog,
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
                label: Text(AppLocalizations.of(context).appHubAllSources),
                selected: _selectedSourceFilter == 'all',
                onSelected: (_) => _rebuild(() {
                  _selectedSourceFilter = 'all';
                  _selectedMarketCategory = 'all';
                }),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                key: const Key('market_source_official'),
                avatar: const Icon(Icons.verified_outlined, size: 15),
                label: Text(
                  AppLocalizations.of(context).appHubTruenasOfficial6b8f((officialApps.length).toString()),
                ),
                selected: _selectedSourceFilter == 'official',
                onSelected: (_) => _rebuild(() {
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
                  onSelected: (_) => _rebuild(() {
                    _selectedSourceFilter = src.id;
                    _selectedMarketCategory = 'all';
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
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(AppLocalizations.of(context).appHubAllCategories),
                  selected: _selectedMarketCategory == 'all',
                  onSelected: (_) =>
                      _rebuild(() => _selectedMarketCategory = 'all'),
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
                    selected: _selectedMarketCategory == c,
                    onSelected: (_) =>
                        _rebuild(() => _selectedMarketCategory = c),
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
                          ? (AppLocalizations.of(context).appHubFailedToLoadCatalog((vm.catalogError).toString()))
                          : (officialApps.isEmpty && externalApps.isEmpty
                              ? (vm.isReadOnlySession
                                  ? (AppLocalizations.of(context).appHubTruenasOfficialCatalogIsEmpty)
                                  : (AppLocalizations.of(context).appHubOfficialCatalogIsCurrentlyEmpty))
                              : (AppLocalizations.of(context).appHubNoMatchingAppsFoundTry)),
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
                              AppLocalizations.of(context).appHubSyncOfficialCatalog9543,
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => ExternalStoreManagerSheet.show(context),
                          icon: const Icon(Icons.storefront_outlined, size: 16),
                          label: Text(
                            AppLocalizations.of(context).appHubManageCommunityStores,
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
                  onPressed: () => _rebuild(() => _marketDisplayLimit += 60),
                  child: Text(
                    AppLocalizations.of(context).appHubShowMoreRemaining((filtered.length - shown.length).toString()),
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
