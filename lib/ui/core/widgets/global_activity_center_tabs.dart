part of 'global_activity_center_sheet.dart';

extension _GlobalActivityCenterTabs on _GlobalActivityCenterSheetState {
  Widget _buildAlertsTab(
    BuildContext context,
    DashboardViewModel vm,
    List<AlertDto> alerts,
    bool isZh,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final filtered = alerts.where((a) {
      if (_alertFilter == 'critical') return _isCritical(a);
      if (_alertFilter == 'warning') return !_isCritical(a);
      return true;
    }).toList(growable: false);

    return Column(
      key: const Key('global_alerts_drawer_body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (alerts.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                selected: _alertFilter == 'all',
                label: Text(
                  AppLocalizations.of(context).appHubAll((alerts.length).toString()),
                ),
                onSelected: (_) => _rebuild(() => _alertFilter = 'all'),
              ),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                selected: _alertFilter == 'critical',
                label: Text(
                  AppLocalizations.of(context).actCritical((alerts.where(_isCritical).length).toString()),
                ),
                onSelected: (_) => _rebuild(() => _alertFilter = 'critical'),
              ),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                selected: _alertFilter == 'warning',
                label: Text(
                  AppLocalizations.of(context).actNotice((alerts.where((a) => !_isCritical(a)).length).toString()),
                ),
                onSelected: (_) => _rebuild(() => _alertFilter = 'warning'),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.healthyContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.healthy.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_outline_rounded, color: colors.healthy),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).actNoActiveAlertsToReview,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (final alert in filtered) ...[
            Builder(
              builder: (ctx) {
                final critical = _isCritical(alert);
                final warning = _isWarning(alert);
                final accent = critical
                    ? colors.critical
                    : (warning ? colors.attention : theme.colorScheme.primary);
                final busy = _dismissingIds.contains(alert.uuid);
                final timeLabel = _formatAlertTime(alert.timestamp, isZh: isZh);
                final targetRoute = _deepLinkForAlert(alert);
                final cleanText = PoolDeckFormatters.stripHtml(
                  alert.formatted.isNotEmpty ? alert.formatted : alert.klass,
                );

                return Container(
                  key: Key('drawer_alert_card_${alert.uuid}'),
                  margin: const EdgeInsets.only(bottom: 10),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: InkWell(
                    onTap: targetRoute != null
                        ? () {
                            Navigator.of(context).pop();
                            GoRouter.maybeOf(context)?.go(targetRoute);
                          }
                        : null,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(width: 3.5, color: accent),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          alert.level.toUpperCase(),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: accent,
                                          ),
                                        ),
                                      ),
                                      if (timeLabel.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Text(
                                          timeLabel,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            fontSize: 11,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                      const Spacer(),
                                      if (!vm.isReadOnlySession)
                                        TextButton.icon(
                                          key: Key(
                                            'drawer_alert_dismiss_${alert.uuid}',
                                          ),
                                          style: TextButton.styleFrom(
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                          onPressed: busy
                                              ? null
                                              : () => _dismissAlert(vm, alert),
                                          icon: busy
                                              ? const SizedBox(
                                                  width: 12,
                                                  height: 12,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.check_rounded,
                                                  size: 15,
                                                ),
                                          label: Text(
                                            AppLocalizations.of(context).alertDismiss,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    cleanText,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      height: 1.4,
                                    ),
                                  ),
                                  if (targetRoute != null) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          AppLocalizations.of(context).actOpenAffectedView,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            fontSize: 11,
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 13,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
      ],
    );
  }

  Widget _buildJobsTab(
    BuildContext context,
    DashboardViewModel vm,
    bool isZh,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final runningCount = _jobs.where((j) => j.isRunning).length;
    final failedCount = _jobs.where((j) => j.isFailed).length;
    final filtered = _jobs.where((j) {
      if (_jobFilter == 'running') return j.isRunning;
      if (_jobFilter == 'failed') return j.isFailed;
      return true;
    }).toList(growable: false);

    return Column(
      key: const Key('global_jobs_drawer_body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_jobs.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                selected: _jobFilter == 'all',
                label: Text(AppLocalizations.of(context).appHubAll((_jobs.length).toString())),
                onSelected: (_) => _rebuild(() => _jobFilter = 'all'),
              ),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                selected: _jobFilter == 'running',
                label: Text(
                  AppLocalizations.of(context).appHubRunning((runningCount).toString()),
                ),
                onSelected: (_) => _rebuild(() => _jobFilter = 'running'),
              ),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                selected: _jobFilter == 'failed',
                label: Text(
                  AppLocalizations.of(context).actFailed((failedCount).toString()),
                ),
                onSelected: (_) => _rebuild(() => _jobFilter = 'failed'),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_loadingJobs)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_jobsError != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.criticalContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(_jobsError!, style: theme.textTheme.bodySmall),
          )
        else if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.cardBorder),
            ),
            child: Text(
              AppLocalizations.of(context).actNoMatchingTruenasBackgroundJobs,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final job in filtered) ...[
            Builder(
              builder: (ctx) {
                final color = job.isRunning
                    ? theme.colorScheme.primary
                    : (job.isFailed
                        ? colors.critical
                        : (job.isSuccess
                            ? colors.healthy
                            : colors.neutralBadge));
                final showErrorJson = _expandedErrorJobIds.contains(job.id);
                final aborting = _abortingJobIds.contains(job.id);
                return Container(
                  key: Key('global_job_row_${job.id}'),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  job.friendlyTitle(AppLocalizations.of(context)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '#${job.id} · ${job.method}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              AppLocalizations.of(context).localizeJobState(
                                job.state,
                              ),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                          ),
                          if (job.isRunning &&
                              job.abortable &&
                              !vm.isReadOnlySession) ...[
                            const SizedBox(width: 6),
                            OutlinedButton(
                              key: Key('global_job_abort_btn_${job.id}'),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                foregroundColor: colors.critical,
                                side: BorderSide(
                                  color: colors.critical.withValues(alpha: 0.5),
                                ),
                              ),
                              onPressed: aborting
                                  ? null
                                  : () => _confirmAbortJob(vm, job),
                              child: Text(
                                AppLocalizations.of(context).actAbort,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (job.isRunning) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: LinearProgressIndicator(
                                value: job.percent > 0
                                    ? job.percent / 100.0
                                    : null,
                              ),
                            ),
                            if (job.percent > 0) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${job.percent.round()}%',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                      if (job.description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          AppLocalizations.of(context).localizeJobDescription(
                            job.description,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (job.error != null && job.error!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          job.error!,
                          maxLines: showErrorJson ? 10 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.critical,
                            fontFamily: 'monospace',
                            fontFamilyFallback: kPoolDeckMonoFontFallback,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                            ),
                            onPressed: () => _rebuild(() {
                              if (showErrorJson) {
                                _expandedErrorJobIds.remove(job.id);
                              } else {
                                _expandedErrorJobIds.add(job.id);
                              }
                            }),
                            icon: Icon(
                              showErrorJson
                                  ? Icons.expand_less_rounded
                                  : Icons.data_object_rounded,
                              size: 15,
                            ),
                            label: Text(
                              showErrorJson
                                  ? (AppLocalizations.of(context).actHideJson)
                                  : (AppLocalizations.of(context).actInspectJobJson),
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                        if (showErrorJson) ...[
                          const SizedBox(height: 4),
                          JqJsonPreview(
                            data: job.rawMap,
                            maxHeight: 180,
                          ),
                        ],
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
      ],
    );
  }
}
