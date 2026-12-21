import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/apps/app_deployment_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_horizontal_scroller.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';

extension AppCenterScenariosTabExtension on AppCenterHubState {
  Widget buildScenariosTab(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required bool dockerReady,
  }) {
    final detectedByFingerprint = {
      for (final m in vm.detectedScenarioApps) m.fingerprintId: m,
    };
    const filterCategories = [
      CloudServiceCategory.remoteAccess,
      CloudServiceCategory.photoLibrary,
      CloudServiceCategory.mediaCenter,
      CloudServiceCategory.encryptedPeerBackup,
      CloudServiceCategory.webFiles,
    ];
    final visibleScenarios = (selectedScenarioCategory == null
            ? vm.curatedAppsUseCase.coreScenarios
            : vm.curatedAppsUseCase
                .templatesForCategory(selectedScenarioCategory!))
        .toList();
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;

    Widget cardFor(CuratedAppTemplate t, {bool stretch = false}) =>
        _buildScenarioCard(
          context,
          l10n: l10n,
          vm: vm,
          template: t,
          existing: detectedByFingerprint[t.defaultAppName],
          dockerReady: dockerReady,
          isPro: isPro,
          stretch: stretch,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildScenarioCategoryChips(context, l10n, filterCategories),
        const SizedBox(height: 16),
        if (selectedScenarioCategory == null ||
            selectedScenarioCategory == CloudServiceCategory.remoteAccess) ...[
          RemoteAccessStatusStrip(
            onExploreRemoteOptions: () => rebuild(
              () => selectedScenarioCategory =
                  CloudServiceCategory.remoteAccess,
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (widget.isCompactMobile)
          ...visibleScenarios.map((t) => cardFor(t))
        else
          _buildDesktopScenarioGrid(visibleScenarios, cardFor),
      ],
    );
  }

  Widget _buildScenarioCategoryChips(
    BuildContext context,
    AppLocalizations l10n,
    List<CloudServiceCategory> filterCategories,
  ) {
    final chips = <Widget>[
      ChoiceChip(
        key: const Key('cat_chip_all'),
        label: Text(l10n.appHubAllScenarios),
        selected: selectedScenarioCategory == null,
        onSelected: (_) => rebuild(() => selectedScenarioCategory = null),
      ),
      for (final cat in filterCategories)
        ChoiceChip(
          key: Key('cat_chip_${cat.name}'),
          avatar: Icon(iconForCategory(cat), size: 15),
          label: Text(labelForCategory(l10n, cat)),
          selected: selectedScenarioCategory == cat,
          onSelected: (_) => rebuild(() => selectedScenarioCategory = cat),
        ),
    ];
    if (widget.isCompactMobile) {
      return PoolDeckHorizontalScroller(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < chips.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              chips[i],
            ],
          ],
        ),
      );
    }
    return Wrap(spacing: 8, runSpacing: 8, children: chips);
  }

  Widget _buildDesktopScenarioGrid(
    List<CuratedAppTemplate> visibleScenarios,
    Widget Function(CuratedAppTemplate, {bool stretch}) cardBuilder,
  ) {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final cols = constraints.maxWidth >= 1040
            ? 3
            : (constraints.maxWidth >= 660 ? 2 : 1);
        if (cols == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final t in visibleScenarios) ...[
                cardBuilder(t),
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
                            ? cardBuilder(slice[c], stretch: true)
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
    );
  }

  Widget _buildScenarioCard(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required CuratedAppTemplate template,
    required DetectedAppMatch? existing,
    required bool dockerReady,
    required bool isPro,
    bool stretch = false,
  }) {
    final description = descriptionForCuratedApp(l10n, template.id);
    final bestFor = l10n.resolveMessage(template.bestForMessage);
    final card = PoolDeckHoverCard(
      padding: EdgeInsets.all(widget.isCompactMobile ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildScenarioCardHeader(
            context,
            l10n: l10n,
            template: template,
            existing: existing,
            isPro: isPro,
          ),
          const SizedBox(height: 10),
          Text(description, style: Theme.of(context).textTheme.bodySmall),
          if (bestFor.isNotEmpty &&
              bestFor.trim().toLowerCase() !=
                  description.trim().toLowerCase()) ...[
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
          _buildScenarioCardActions(
            context,
            l10n: l10n,
            vm: vm,
            template: template,
            existing: existing,
            dockerReady: dockerReady,
          ),
        ],
      ),
    );
    return widget.isCompactMobile
        ? Padding(padding: const EdgeInsets.only(bottom: 10), child: card)
        : card;
  }

  Widget _buildScenarioCardHeader(
    BuildContext context, {
    required AppLocalizations l10n,
    required CuratedAppTemplate template,
    required DetectedAppMatch? existing,
    required bool isPro,
  }) {
    final titleText = Text(
      template.displayName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context)
          .textTheme
          .titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    );
    return Row(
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
                    titleText,
                    Container(
                      key: Key('detected_badge_${template.defaultAppName}'),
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
                            : l10n.appHubInstalled,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              color: context.semanticColors.healthy,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                )
              else
                titleText,
              if (isPro) ...[
                const SizedBox(height: 2),
                Text(
                  existing != null && !existing.isCatalogInstall
                      ? l10n.appHubRunningComposeInstance
                      : (template.prefersOfficialCatalog
                          ? l10n.appHubOfficialTruenasCatalog
                          : l10n.appHubCuratedCompose),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
    );
  }

  Widget _buildScenarioCardActions(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required CuratedAppTemplate template,
    required DetectedAppMatch? existing,
    required bool dockerReady,
  }) {
    final policy = SessionAccessPolicy.of(context);
    final canInstallApp = policy.canWrite(const ['app.create']);
    final canPairSyncthing = policy.canWrite();
    final existingPortal =
        existing != null ? vm.effectivePortalUrlFor(existing.app) : null;
    final installBtnKey = Key(
      '${widget.isCompactMobile ? 'mobile' : 'desktop'}_install_app_${template.defaultAppName}',
    );
    final syncthingPairKey = Key(
      widget.isCompactMobile
          ? 'mobile_open_syncthing_pair_btn'
          : 'open_syncthing_pair_btn',
    );
    return Wrap(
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
              label: Text(l10n.appsOpenWebUiAction),
            ),
          OutlinedButton.icon(
            key: Key('manage_existing_app_${template.defaultAppName}'),
            onPressed: () => selectTab(AppCenterTab.installed),
            icon: const Icon(Icons.tune_rounded, size: 16),
            label: Text(l10n.appHubManage),
          ),
          PopupMenuButton<String>(
            key: Key('existing_app_more_${template.defaultAppName}'),
            tooltip: l10n.appHubMore,
            onSelected: (v) {
              if (v == 'install_another') openScenarioInstall(context, template);
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                key: installBtnKey,
                value: 'install_another',
                enabled: dockerReady && canInstallApp,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add_circle_outline_rounded, size: 18),
                    const SizedBox(width: 12),
                    Flexible(child: Text(l10n.appHubInstallNewInstance)),
                  ],
                ),
              ),
            ],
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: context.semanticColors.cardBorder),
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
            onPressed: (!dockerReady || !canInstallApp)
                ? null
                : () => openScenarioInstall(context, template),
            icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
            label: Text(l10n.appsInstallAction),
          ),
        if (template.supportsSyncthingPairing)
          FilledButton.icon(
            key: syncthingPairKey,
            onPressed: (!canPairSyncthing ||
                    (existing == null &&
                        !(vm.snapshot?.serverProfile.isDemo ?? false)))
                ? null
                : () => showPoolDeckActionSheet<void>(
                      context: context,
                      desktopWidth: 580,
                      builder: (_) => SyncthingPeerBackupDialog(
                        initialPort: existing?.app.preferredWebPort ?? 8384,
                      ),
                    ),
            icon: const Icon(Icons.enhanced_encryption_rounded, size: 16),
            label: Text(l10n.syncthingPairAction),
          ),
      ],
    );
  }
}
