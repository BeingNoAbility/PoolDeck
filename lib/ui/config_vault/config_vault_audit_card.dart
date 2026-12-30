import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'config_vault_dialogs.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/config_vault/config_vault_actions.dart';

typedef _AuditDomainSpec = ({String id, String label, IconData icon});

/// Full home safety baseline checklist size defined in
/// `ConfigAuditUseCase.evaluateBaselineChecklist` (`config_audit_baseline_checklist.dart`).
const int _kTotalBaselineAuditChecks = 21;

extension ConfigVaultAuditCardExtension on ConfigVaultPageState {
  Widget buildAuditDiffCard({
    required BuildContext context,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required bool showTech,
    required DashboardSnapshot? snap,
    required List<ConfigAuditSnapshot> audits,
    required Map<String, ConfigNoteEntry> notes,
    required ConfigAuditSnapshot? liveAudit,
    required List<ConfigDiffItem> timelineDiffs,
    required List<ConfigDiffItem> baselineItems,
  }) {
    return PoolDeckHoverCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAuditHeader(
            context,
            l10n: l10n,
            vm: vm,
            showTech: showTech,
            snap: snap,
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            key: const Key('config_vault_audit_tabs'),
            segments: [
              ButtonSegment(
                value: 1,
                tooltip: l10n.configVaultTabBaseline,
                label: Text(
                  l10n.auditBaselineApplicableCount(
                    baselineItems.length,
                    baselineItems.length > _kTotalBaselineAuditChecks
                        ? baselineItems.length
                        : _kTotalBaselineAuditChecks,
                  ),
                ),
              ),
              ButtonSegment(
                value: 0,
                label: Text(
                  showTech
                      ? '${l10n.configVaultTabTimeline} (${timelineDiffs.length})'
                      : '${l10n.vaultChangeHistory} (${timelineDiffs.length})',
                ),
              ),
            ],
            selected: {diffTabIndex},
            onSelectionChanged: (s) => rebuild(() => diffTabIndex = s.first),
          ),
          const SizedBox(height: 12),
          if (diffTabIndex == 0)
            ..._buildTimelineTab(
              context,
              l10n: l10n,
              vm: vm,
              showTech: showTech,
              snap: snap,
              audits: audits,
              notes: notes,
              liveAudit: liveAudit,
              timelineDiffs: timelineDiffs,
            )
          else
            _buildBaselineTab(
              context,
              l10n: l10n,
              vm: vm,
              snap: snap,
              notes: notes,
              baselineItems: baselineItems,
            ),
        ],
      ),
    );
  }

  Widget _buildAuditHeader(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required bool showTech,
    required DashboardSnapshot? snap,
  }) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SquircleIconBadge(
              icon: Icons.fact_check_outlined,
              color: context.semanticColors.healthy,
              backgroundColor: context.semanticColors.healthyContainer,
              size: 36,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                showTech
                    ? l10n.configVaultAuditTitle
                    : l10n.vaultHomeSafetyCheckConfigHistory,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        FilledButton.tonalIcon(
          key: const Key('config_capture_audit_btn'),
          onPressed: (capturing || snap == null) ? null : () => captureAudit(vm),
          icon: const Icon(Icons.fact_check_outlined, size: 18),
          label: Text(
            showTech
                ? l10n.configVaultCaptureAction
                : l10n.vaultSaveConfigCheckpoint,
          ),
        ),
      ],
    );
  }

  List<Widget> _buildTimelineTab(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required bool showTech,
    required DashboardSnapshot? snap,
    required List<ConfigAuditSnapshot> audits,
    required Map<String, ConfigNoteEntry> notes,
    required ConfigAuditSnapshot? liveAudit,
    required List<ConfigDiffItem> timelineDiffs,
  }) {
    return [
      if (liveAudit != null) ...[
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            MiniAuditScopeChip(
              label: l10n.vaultApps(liveAudit.appSummaries.length.toString()),
            ),
            MiniAuditScopeChip(
              label: l10n.vaultVms(liveAudit.vmSummaries.length.toString()),
            ),
            MiniAuditScopeChip(
              label: l10n
                  .vaultNics(liveAudit.interfaceSummaries.length.toString()),
            ),
            MiniAuditScopeChip(
              label:
                  l10n.vaultCron(liveAudit.cronJobSummaries.length.toString()),
            ),
            MiniAuditScopeChip(
              label: l10n
                  .vaultScripts(liveAudit.initScriptSummaries.length.toString()),
            ),
            if (liveAudit.nfsShareSummaries.isNotEmpty)
              MiniAuditScopeChip(
                label: 'NFS ${liveAudit.nfsShareSummaries.length}',
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
      if (audits.isEmpty)
        Text(
          showTech
              ? l10n.configVaultNeedSnapshotHint
              : l10n.vaultSaveAConfigCheckpointFirst,
          style: Theme.of(context).textTheme.bodySmall,
        )
      else if (timelineDiffs.isEmpty)
        Text(
          l10n.configVaultNoChanges,
          style: TextStyle(color: context.semanticColors.healthy),
        )
      else
        for (final item in timelineDiffs)
          _buildDiffRowCard(
            context,
            l10n: l10n,
            vm: vm,
            snap: snap,
            notes: notes,
            item: item,
          ),
    ];
  }

  Widget _buildBaselineTab(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required DashboardSnapshot? snap,
    required Map<String, ConfigNoteEntry> notes,
    required List<ConfigDiffItem> baselineItems,
  }) {
    final ignoredKeys = vm.ignoredAuditKeys;
    final activeChecks = baselineItems
        .where((c) => !ignoredKeys.contains(c.targetKey))
        .toList(growable: false);
    final ignoredCount = baselineItems.length - activeChecks.length;
    final okCount =
        activeChecks.where((c) => c.changeType == ConfigDiffType.baselineOk).length;
    final warnCount = activeChecks.length - okCount;
    final effectiveFilter =
        (baselineFilter == AuditBaselineFilter.ignored && ignoredCount == 0)
            ? AuditBaselineFilter.all
            : baselineFilter;

    final filteredItems = switch (effectiveFilter) {
      AuditBaselineFilter.all => activeChecks,
      AuditBaselineFilter.attention => activeChecks
          .where((c) => c.changeType != ConfigDiffType.baselineOk)
          .toList(growable: false),
      AuditBaselineFilter.ignored => baselineItems
          .where((c) => ignoredKeys.contains(c.targetKey))
          .toList(growable: false),
    };

    final domainSpecs = <_AuditDomainSpec>[
      (id: 'storage', label: l10n.auditGroupStorage, icon: Icons.storage_rounded),
      (id: 'protection', label: l10n.auditGroupProtection, icon: Icons.history_rounded),
      (id: 'security', label: l10n.auditGroupSecurity, icon: Icons.verified_user_outlined),
      (id: 'runtime', label: l10n.auditGroupRuntime, icon: Icons.memory_rounded),
    ];

    final anyDomainOpen = domainSpecs.any((spec) {
      final items = filteredItems.where((i) => i.domain == spec.id).toList();
      if (items.isEmpty) return false;
      final domainWarns = items
          .where(
            (i) =>
                !ignoredKeys.contains(i.targetKey) &&
                i.changeType != ConfigDiffType.baselineOk,
          )
          .length;
      return _isDomainExpanded(
        domainId: spec.id,
        filter: effectiveFilter,
        domainWarns: domainWarns,
      );
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildBaselineToolbar(
          context,
          l10n: l10n,
          vm: vm,
          okCount: okCount,
          activeCount: activeChecks.length,
          warnCount: warnCount,
          ignoredCount: ignoredCount,
          effectiveFilter: effectiveFilter,
          hasFilteredItems: filteredItems.isNotEmpty,
          anyDomainOpen: anyDomainOpen,
          domainSpecs: domainSpecs,
        ),
        const SizedBox(height: 12),
        if (filteredItems.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.semanticColors.healthyContainer
                  .withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              l10n.vaultNoItemsRequiringAttentionUnder,
              style: TextStyle(
                color: context.semanticColors.healthy,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        else
          for (final spec in domainSpecs)
            _buildBaselineDomainCard(
              context,
              l10n: l10n,
              vm: vm,
              snap: snap,
              notes: notes,
              spec: spec,
              filteredItems: filteredItems,
              ignoredKeys: ignoredKeys,
              ignoredCount: ignoredCount,
              effectiveFilter: effectiveFilter,
            ),
      ],
    );
  }

  bool _isDomainExpanded({
    required String domainId,
    required AuditBaselineFilter filter,
    required int domainWarns,
  }) {
    final defaultExpanded = filter == AuditBaselineFilter.ignored ||
        filter == AuditBaselineFilter.attention ||
        domainWarns > 0;
    return domainExpandedOverrides[domainId] ?? defaultExpanded;
  }

  Widget _buildBaselineFilterChip({
    required Key key,
    required String label,
    required AuditBaselineFilter target,
    required AuditBaselineFilter effectiveFilter,
  }) =>
      ChoiceChip(
        key: key,
        visualDensity: VisualDensity.compact,
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: effectiveFilter == target,
        onSelected: (_) {
          if (effectiveFilter == target) return;
          rebuild(() {
            baselineFilter = target;
            domainExpandedOverrides.clear();
          });
        },
      );

  Widget _buildBaselineToolbar(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required int okCount,
    required int activeCount,
    required int warnCount,
    required int ignoredCount,
    required AuditBaselineFilter effectiveFilter,
    required bool hasFilteredItems,
    required bool anyDomainOpen,
    required List<_AuditDomainSpec> domainSpecs,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
              key: const Key('audit_score_summary_chip'),
              visualDensity: VisualDensity.compact,
              avatar: Icon(
                warnCount == 0
                    ? Icons.verified_rounded
                    : Icons.shield_outlined,
                size: 16,
                color: warnCount == 0
                    ? context.semanticColors.healthy
                    : context.semanticColors.attention,
              ),
              label: Text(
                warnCount > 0
                    ? l10n.auditSummaryOkWarn(
                        '$okCount',
                        '$activeCount',
                        '$warnCount',
                      )
                    : l10n.auditSummaryOkOnly('$okCount', '$activeCount'),
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            _buildBaselineFilterChip(
              key: const Key('audit_filter_all_chip'),
              label: l10n.appHubAll(activeCount.toString()),
              target: AuditBaselineFilter.all,
              effectiveFilter: effectiveFilter,
            ),
            _buildBaselineFilterChip(
              key: const Key('audit_only_warnings_chip'),
              label: warnCount > 0
                  ? '${l10n.vaultReviewOnly} ($warnCount)'
                  : l10n.vaultReviewOnly,
              target: AuditBaselineFilter.attention,
              effectiveFilter: effectiveFilter,
            ),
            if (ignoredCount > 0)
              _buildBaselineFilterChip(
                key: const Key('audit_show_ignored_chip'),
                label: l10n.vaultIgnored(ignoredCount.toString()),
                target: AuditBaselineFilter.ignored,
                effectiveFilter: effectiveFilter,
              ),
            if (vm.isLoadingDeepAudit)
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.sync_rounded, size: 14),
                label: Text(
                  l10n.vaultDeepScan,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
          ],
        ),
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              key: const Key('audit_expand_all_btn'),
              onPressed: !hasFilteredItems
                  ? null
                  : () {
                      rebuild(() {
                        for (final spec in domainSpecs) {
                          domainExpandedOverrides[spec.id] = !anyDomainOpen;
                        }
                      });
                    },
              icon: Icon(
                anyDomainOpen
                    ? Icons.unfold_less_rounded
                    : Icons.unfold_more_rounded,
                size: 16,
              ),
              label: Text(
                anyDomainOpen ? l10n.vaultCollapseAll : l10n.vaultExpandAll,
              ),
            ),
            IconButton(
              tooltip: l10n.vaultRescanDeepAuditChecks,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              onPressed: vm.isLoadingDeepAudit
                  ? null
                  : () => vm.loadDeepAuditContext(forceRefresh: true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBaselineDomainCard(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required DashboardSnapshot? snap,
    required Map<String, ConfigNoteEntry> notes,
    required _AuditDomainSpec spec,
    required List<ConfigDiffItem> filteredItems,
    required Set<String> ignoredKeys,
    required int ignoredCount,
    required AuditBaselineFilter effectiveFilter,
  }) {
    final domainItems =
        filteredItems.where((i) => i.domain == spec.id).toList(growable: false);
    if (domainItems.isEmpty) return const SizedBox.shrink();

    final isIgnoredView = effectiveFilter == AuditBaselineFilter.ignored;
    final activeInDomain = domainItems
        .where((i) => !ignoredKeys.contains(i.targetKey))
        .toList(growable: false);
    final domainWarns = activeInDomain
        .where((i) => i.changeType != ConfigDiffType.baselineOk)
        .length;
    final domainOks = activeInDomain.length - domainWarns;
    final expanded = _isDomainExpanded(
      domainId: spec.id,
      filter: effectiveFilter,
      domainWarns: domainWarns,
    );
    final accent = isIgnoredView
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : (domainWarns > 0
            ? context.semanticColors.attention
            : context.semanticColors.healthy);
    final summaryText = isIgnoredView
        ? l10n.vaultIgnored(domainItems.length.toString())
        : (domainWarns > 0
            ? l10n.vaultPassedToReview(
                domainOks.toString(),
                activeInDomain.length.toString(),
                domainWarns.toString(),
              )
            : l10n.vaultAllChecksPassed(activeInDomain.length.toString()));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PoolDeckCollapsibleCard(
        headerKey: Key('audit_domain_${spec.id}'),
        embedded: true,
        title: spec.label,
        summaryText: summaryText,
        leadingIcon: spec.icon,
        accentColor: accent,
        expanded: expanded,
        onExpansionChanged: (v) =>
            rebuild(() => domainExpandedOverrides[spec.id] = v),
        child: Column(
          children: [
            for (final item in domainItems)
              _buildDiffRowCard(
                context,
                cardKey: ValueKey(
                  'audit_diff_${effectiveFilter.name}_${item.targetKey}',
                ),
                l10n: l10n,
                vm: vm,
                snap: snap,
                notes: notes,
                item: item,
                isIgnored: ignoredKeys.contains(item.targetKey),
                initiallyExpanded: isIgnoredView,
                onToggleIgnore: () {
                  final isUnignoringLast =
                      ignoredKeys.contains(item.targetKey) && ignoredCount <= 1;
                  if ((isUnignoringLast || ignoredCount == 0) &&
                      baselineFilter == AuditBaselineFilter.ignored) {
                    rebuild(() {
                      baselineFilter = AuditBaselineFilter.all;
                      domainExpandedOverrides.clear();
                    });
                  }
                  vm.toggleIgnoreAuditKey(item.targetKey);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiffRowCard(
    BuildContext context, {
    Key? cardKey,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required DashboardSnapshot? snap,
    required Map<String, ConfigNoteEntry> notes,
    required ConfigDiffItem item,
    bool isIgnored = false,
    bool initiallyExpanded = false,
    VoidCallback? onToggleIgnore,
  }) {
    return ConfigDiffRowCard(
      key: cardKey,
      item: item,
      isIgnored: isIgnored,
      initiallyExpanded: initiallyExpanded,
      existingNote: notes[item.targetKey]?.note,
      onToggleIgnore: onToggleIgnore,
      onEditNote: () => editNoteDialog(
        vm: vm,
        targetKey: item.targetKey,
        label: l10n.resolveConfigDiffItem(item).title,
        initialNote: notes[item.targetKey]?.note ?? '',
      ),
      onNavigate: item.recommendedRoute != null
          ? () => context.go(item.recommendedRoute!)
          : null,
      onOpenNative: (item.nativeWebUiPath != null && snap != null)
          ? () => vm.openNativeWebUi(
                snap.endpoint.nativeWebUiUri.replace(
                  path: item.nativeWebUiPath,
                ),
              )
          : null,
    );
  }
}
