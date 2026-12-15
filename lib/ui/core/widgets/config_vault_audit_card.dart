part of 'config_vault_page.dart';

extension _ConfigVaultAuditCard on _ConfigVaultPageState {
  Widget _buildAuditDiffCard({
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
    return
        PoolDeckHoverCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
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
                              : (AppLocalizations.of(context).vaultHomeSafetyCheckConfigHistory),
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
                      onPressed: (_capturing || snap == null)
                          ? null
                          : () => _captureAudit(vm),
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: Text(
                        showTech
                            ? l10n.configVaultCaptureAction
                            : (AppLocalizations.of(context).vaultSaveConfigCheckpoint),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<int>(
                  key: const Key('config_vault_audit_tabs'),
                  segments: [
                    ButtonSegment(
                      value: 1,
                      label: Text(
                        '${l10n.configVaultTabBaseline} (${baselineItems.length})',
                      ),
                    ),
                    ButtonSegment(
                      value: 0,
                      label: Text(
                        showTech
                            ? '${l10n.configVaultTabTimeline} (${timelineDiffs.length})'
                            : '${AppLocalizations.of(context).vaultChangeHistory} (${timelineDiffs.length})',
                      ),
                    ),
                  ],
                  selected: {_diffTabIndex},
                  onSelectionChanged: (s) =>
                      _rebuild(() => _diffTabIndex = s.first),
                ),
                const SizedBox(height: 12),
                if (_diffTabIndex == 0) ...[
                  if (liveAudit != null) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _MiniAuditScopeChip(
                          label: AppLocalizations.of(context).vaultApps((liveAudit.appSummaries.length).toString()),
                        ),
                        _MiniAuditScopeChip(
                          label: AppLocalizations.of(context).vaultVms((liveAudit.vmSummaries.length).toString()),
                        ),
                        _MiniAuditScopeChip(
                          label: AppLocalizations.of(context).vaultNics((liveAudit.interfaceSummaries.length).toString()),
                        ),
                        _MiniAuditScopeChip(
                          label: AppLocalizations.of(context).vaultCron((liveAudit.cronJobSummaries.length).toString()),
                        ),
                        _MiniAuditScopeChip(
                          label: AppLocalizations.of(context).vaultScripts((liveAudit.initScriptSummaries.length).toString()),
                        ),
                        if (liveAudit.nfsShareSummaries.isNotEmpty)
                          _MiniAuditScopeChip(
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
                          : (AppLocalizations.of(context).vaultSaveAConfigCheckpointFirst),
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else if (timelineDiffs.isEmpty)
                    Text(
                      l10n.configVaultNoChanges,
                      style: TextStyle(color: context.semanticColors.healthy),
                    )
                  else
                    for (final item in timelineDiffs)
                      _DiffRowCard(
                        item: item,
                        existingNote: notes[item.targetKey]?.note,
                        onEditNote: () => _editNoteDialog(
                          vm: vm,
                          targetKey: item.targetKey,
                          label: item.title,
                          initialNote: notes[item.targetKey]?.note ?? '',
                        ),
                        onNavigate: item.recommendedRoute != null
                            ? () => context.go(item.recommendedRoute!)
                            : null,
                        onOpenNative: (item.nativeWebUiPath != null &&
                                snap != null)
                            ? () => vm.openNativeWebUi(
                                  snap.endpoint.nativeWebUiUri
                                      .replace(path: item.nativeWebUiPath),
                                )
                            : null,
                      ),
                ] else ...[
                  Builder(
                    builder: (context) {
                      final ignoredKeys = vm.ignoredAuditKeys;
                      final activeChecks = baselineItems
                          .where((c) => !ignoredKeys.contains(c.targetKey))
                          .toList(growable: false);
                      final ignoredCount =
                          baselineItems.length - activeChecks.length;
                      final okCount = activeChecks
                          .where((c) => c.changeType == ConfigDiffType.baselineOk)
                          .length;
                      final warnCount = activeChecks.length - okCount;

                      final filteredItems = baselineItems.where((c) {
                        final isIgnored = ignoredKeys.contains(c.targetKey);
                        if (isIgnored && !_showIgnored) return false;
                        if (_onlyWarnings &&
                            c.changeType == ConfigDiffType.baselineOk) {
                          return false;
                        }
                        return true;
                      }).toList(growable: false);

                      final domainSpecs = [
                        (
                          id: 'storage',
                          label: l10n.auditGroupStorage,
                          icon: Icons.storage_rounded,
                        ),
                        (
                          id: 'protection',
                          label: l10n.auditGroupProtection,
                          icon: Icons.history_rounded,
                        ),
                        (
                          id: 'security',
                          label: l10n.auditGroupSecurity,
                          icon: Icons.verified_user_outlined,
                        ),
                        (
                          id: 'runtime',
                          label: l10n.auditGroupRuntime,
                          icon: Icons.memory_rounded,
                        ),
                      ];

                      final anyDomainOpen = domainSpecs.any((spec) {
                        final items = filteredItems
                            .where((i) => i.domain == spec.id)
                            .toList();
                        if (items.isEmpty) return false;
                        final hasWarn = items.any(
                          (i) =>
                              !ignoredKeys.contains(i.targetKey) &&
                              i.changeType != ConfigDiffType.baselineOk,
                        );
                        return _domainExpandedOverrides[spec.id] ?? hasWarn;
                      });

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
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
                                              '${activeChecks.length}',
                                              '$warnCount',
                                            )
                                          : l10n.auditSummaryOkOnly(
                                              '$okCount',
                                              '${activeChecks.length}',
                                            ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  FilterChip(
                                    key: const Key('audit_only_warnings_chip'),
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      AppLocalizations.of(context).vaultReviewOnly,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    selected: _onlyWarnings,
                                    onSelected: (v) =>
                                        _rebuild(() => _onlyWarnings = v),
                                  ),
                                  if (ignoredCount > 0)
                                    FilterChip(
                                      key: const Key('audit_show_ignored_chip'),
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        AppLocalizations.of(context).vaultIgnored((ignoredCount).toString()),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      selected: _showIgnored,
                                      onSelected: (v) =>
                                          _rebuild(() => _showIgnored = v),
                                    ),
                                  if (vm.isLoadingDeepAudit)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: const Icon(
                                        Icons.sync_rounded,
                                        size: 14,
                                      ),
                                      label: Text(
                                        AppLocalizations.of(context).vaultDeepScan,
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
                                    onPressed: () {
                                      _rebuild(() {
                                        for (final spec in domainSpecs) {
                                          _domainExpandedOverrides[spec.id] =
                                              !anyDomainOpen;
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
                                      anyDomainOpen
                                          ? (AppLocalizations.of(context).vaultCollapseAll)
                                          : (AppLocalizations.of(context).vaultExpandAll),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: AppLocalizations.of(context).vaultRescanDeepAuditChecks,
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 18,
                                    ),
                                    onPressed: vm.isLoadingDeepAudit
                                        ? null
                                        : () => vm.loadDeepAuditContext(
                                              forceRefresh: true,
                                            ),
                                  ),
                                ],
                              ),
                            ],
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
                                AppLocalizations.of(context).vaultNoItemsRequiringAttentionUnder,
                                style: TextStyle(
                                  color: context.semanticColors.healthy,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            )
                          else
                            for (final spec in domainSpecs) ...[
                              Builder(
                                builder: (context) {
                                  final domainItems = filteredItems
                                      .where((i) => i.domain == spec.id)
                                      .toList(growable: false);
                                  if (domainItems.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  final activeInDomain = domainItems
                                      .where(
                                        (i) => !ignoredKeys.contains(i.targetKey),
                                      )
                                      .toList(growable: false);
                                  final domainWarns = activeInDomain
                                      .where(
                                        (i) =>
                                            i.changeType !=
                                            ConfigDiffType.baselineOk,
                                      )
                                      .length;
                                  final domainOks =
                                      activeInDomain.length - domainWarns;
                                  // L2 rule: auto-expand domain ONLY when warnings exist;
                                  // all-healthy domains stay neatly collapsed with summary badge.
                                  final expanded =
                                      _domainExpandedOverrides[spec.id] ??
                                          (domainWarns > 0);
                                  final accent = domainWarns > 0
                                      ? context.semanticColors.attention
                                      : context.semanticColors.healthy;

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: PoolDeckCollapsibleCard(
                                      headerKey: Key('audit_domain_${spec.id}'),
                                      embedded: true,
                                      title: spec.label,
                                      summaryText: domainWarns > 0
                                          ? (AppLocalizations.of(context).vaultPassedToReview((domainOks).toString(), (activeInDomain.length).toString(), (domainWarns).toString()))
                                          : (AppLocalizations.of(context).vaultAllChecksPassed((activeInDomain.length).toString())),
                                      leadingIcon: spec.icon,
                                      accentColor: accent,
                                      expanded: expanded,
                                      onExpansionChanged: (v) => _rebuild(
                                        () => _domainExpandedOverrides[spec.id] =
                                            v,
                                      ),
                                      child: Column(
                                        children: [
                                          for (final item in domainItems)
                                            _DiffRowCard(
                                              item: item,
                                              isIgnored: ignoredKeys
                                                  .contains(item.targetKey),
                                              existingNote:
                                                  notes[item.targetKey]?.note,
                                              onToggleIgnore: () =>
                                                  vm.toggleIgnoreAuditKey(
                                                item.targetKey,
                                              ),
                                              onEditNote: () => _editNoteDialog(
                                                vm: vm,
                                                targetKey: item.targetKey,
                                                label: item.title,
                                                initialNote:
                                                    notes[item.targetKey]?.note ??
                                                        '',
                                              ),
                                              onNavigate:
                                                  item.recommendedRoute != null
                                                      ? () => context.go(
                                                            item.recommendedRoute!,
                                                          )
                                                      : null,
                                              onOpenNative:
                                                  (item.nativeWebUiPath !=
                                                              null &&
                                                          snap != null)
                                                      ? () => vm.openNativeWebUi(
                                                            snap.endpoint
                                                                .nativeWebUiUri
                                                                .replace(
                                                              path: item
                                                                  .nativeWebUiPath,
                                                            ),
                                                          )
                                                      : null,
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
        );
  }
}
