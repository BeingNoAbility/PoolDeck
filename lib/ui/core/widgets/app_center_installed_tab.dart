part of 'app_center_hub.dart';

extension _AppCenterInstalledTab on _AppCenterHubState {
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
                    label: Text(AppLocalizations.of(context).appHubExploreCuratedScenarios),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _selectTab(AppCenterTab.marketplace),
                    icon: const Icon(Icons.explore_outlined, size: 16),
                    label: Text(AppLocalizations.of(context).appHubBrowseMarketplace),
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
          title: l10n.resolvePlan(plan).title,
          progressStream: vm.upgradeAppsBulk(names),
        ),
      );
      if (ok == true && context.mounted) {
        await vm.refresh(forceRefresh: true);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppLocalizations.of(context).appHubBulkUpgradedAppS((names.length).toString()),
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
                            AppLocalizations.of(context).appHubAppUpdateSReadySequential((upgradableApps.length).toString()),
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
                        AppLocalizations.of(context).appHubUpgradeAll((upgradableApps.length).toString()),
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
                          onChanged: (_) => _rebuild(() {}),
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
                                      _rebuild(() {});
                                    },
                                  )
                                : null,
                            hintText: AppLocalizations.of(context).appHubSearchAppsOrPorts((installedApps.length).toString()),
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
                      onPressed: () => _rebuild(() {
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
                            ? (AppLocalizations.of(context).appHubCollapse)
                            : (AppLocalizations.of(context).appHubExpand),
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
                        ('all', AppLocalizations.of(context).appHubAll((installedApps.length).toString())),
                        ('running', AppLocalizations.of(context).appHubRunning((runningCount).toString())),
                        ('stopped', AppLocalizations.of(context).appHubStopped((stoppedCount).toString())),
                        if (upgradableApps.isNotEmpty)
                          ('upgradable', AppLocalizations.of(context).appHubUpdates((upgradableApps.length).toString())),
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
                              _rebuild(() => _installedFilter = chip.$1),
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
              _rebuild(() => _installedBulkExpanded = null);
            }
          },
        );

    final emptyFilterHint = filteredApps.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                AppLocalizations.of(context).appHubNoInstalledAppsMatchThe,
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

}
