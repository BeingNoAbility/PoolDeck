part of 'app_center_hub.dart';

extension _AppCenterScenariosTab on _AppCenterHubState {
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
      final bestFor = l10n.resolveMessage(template.bestForMessage);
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
                      if (existing != null)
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
                                    : (AppLocalizations.of(context).appHubInstalled),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      fontSize: 11,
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
                          existing != null && !existing.isCatalogInstall
                              ? (AppLocalizations.of(context).appHubRunningComposeInstance)
                              : (template.prefersOfficialCatalog
                                  ? (AppLocalizations.of(context).appHubOfficialTruenasCatalog)
                                  : (AppLocalizations.of(context).appHubCuratedCompose)),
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
              ],
            ),
            const SizedBox(height: 10),
            Text(
              descriptionForCuratedApp(l10n, template.id),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (bestFor.isNotEmpty &&
                bestFor.trim().toLowerCase() !=
                    descriptionForCuratedApp(l10n, template.id)
                        .trim()
                        .toLowerCase()) ...[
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
                      label: Text(AppLocalizations.of(context).appsOpenWebUiAction),
                    ),
                  OutlinedButton.icon(
                    key: Key('manage_existing_app_${template.defaultAppName}'),
                    onPressed: () => _selectTab(AppCenterTab.installed),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).appHubManage),
                  ),
                  PopupMenuButton<String>(
                    key: Key('existing_app_more_${template.defaultAppName}'),
                    tooltip: AppLocalizations.of(context).appHubMore,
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
                            AppLocalizations.of(context).appHubInstallNewInstance,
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
                  label: Text(AppLocalizations.of(context).appHubAllScenarios),
                  selected: _selectedScenarioCategory == null,
                  onSelected: (_) =>
                      _rebuild(() => _selectedScenarioCategory = null),
                ),
                const SizedBox(width: 8),
                for (final cat in filterCategories) ...[
                  ChoiceChip(
                    key: Key('cat_chip_${cat.name}'),
                    avatar: Icon(iconForCategory(cat), size: 15),
                    label: Text(labelForCategory(l10n, cat)),
                    selected: _selectedScenarioCategory == cat,
                    onSelected: (_) =>
                        _rebuild(() => _selectedScenarioCategory = cat),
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
                label: Text(AppLocalizations.of(context).appHubAllScenarios),
                selected: _selectedScenarioCategory == null,
                onSelected: (_) =>
                    _rebuild(() => _selectedScenarioCategory = null),
              ),
              for (final cat in filterCategories)
                ChoiceChip(
                  key: Key('cat_chip_${cat.name}'),
                  avatar: Icon(iconForCategory(cat), size: 15),
                  label: Text(labelForCategory(l10n, cat)),
                  selected: _selectedScenarioCategory == cat,
                  onSelected: (_) =>
                      _rebuild(() => _selectedScenarioCategory = cat),
                ),
            ],
          ),
        const SizedBox(height: 16),

        if (_selectedScenarioCategory == null ||
            _selectedScenarioCategory == CloudServiceCategory.remoteAccess) ...[
          RemoteAccessStatusStrip(
            onExploreRemoteOptions: () => _rebuild(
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

}
