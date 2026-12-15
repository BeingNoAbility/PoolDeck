part of 'pool_capacity_bays_card.dart';

/// Unified Pool Capacity Ring + Integrated Hardware Drive Bay Rack card.
/// Unites storage capacity, redundancy/TRIM/Scrub health badges, per-bay role
/// slots (Data / L2ARC / SLOG / Spare / Special), drive thermal mini-bars, and
/// in-place faulty drive replacement triggers.
class PoolCapacityAndBaysCard extends StatelessWidget {
  const PoolCapacityAndBaysCard({
    super.key,
    required this.pool,
    required this.allDisks,
    this.verdict,
    this.scrubTask,
    this.faultyCandidates = const [],
    this.onOpenNativeWebUi,
    this.onRunScrub,
    this.compact = false,
    this.isProMode = false,
    this.showGuardrailReasons = false,
    this.expandBaysByDefault,
  });

  final PoolSummary pool;
  final List<DiskDto> allDisks;
  final PoolHealthVerdict? verdict;
  final ScrubTaskDto? scrubTask;
  final List<FaultyDiskCandidate> faultyCandidates;
  final VoidCallback? onOpenNativeWebUi;
  final VoidCallback? onRunScrub;
  final bool compact;
  final bool isProMode;
  final bool showGuardrailReasons;

  /// Optional override for initial drive-bay rack expansion.
  /// When `null`, expands automatically if any bay has an issue or total bays <= 8.
  final bool? expandBaysByDefault;

  List<_PoolBayEntry> _buildBayEntries() {
    final diskByName = <String, DiskDto>{
      for (final d in allDisks) d.name: d,
    };
    final diskBySerial = <String, DiskDto>{
      for (final d in allDisks)
        if (d.serial.trim().isNotEmpty) d.serial.trim().toUpperCase(): d,
    };
    final entries = <_PoolBayEntry>[];
    final seenNames = <String>{};

    void addVdevs(List<VdevTopologyDto> vdevs, _BayRole role) {
      for (final vdev in vdevs) {
        if (vdev.members.isNotEmpty) {
          for (final m in vdev.members) {
            final matchedDisk = SystemHealthAggregator.matchDiskForMember(
              member: m,
              bySerial: diskBySerial,
              byName: diskByName,
            );
            final name = matchedDisk?.name ?? m.displayDiskName;
            if (!m.isAlreadyOfflineOrMissing && m.diskName != null) {
              seenNames.add(m.diskName!);
              if (matchedDisk != null) seenNames.add(matchedDisk.name);
            }
            entries.add(
              _PoolBayEntry(
                role: role,
                deviceName: name,
                status: m.status,
                needsReplacement: m.needsReplacement,
                disk: matchedDisk,
                readErrors: m.readErrors,
                writeErrors: m.writeErrors,
                checksumErrors: m.checksumErrors,
              ),
            );
          }
        } else {
          for (final diskName in vdev.diskNames) {
            final matchedDisk = SystemHealthAggregator.matchDiskByName(
              rawName: diskName,
              byName: diskByName,
            );
            final canonical = matchedDisk?.name ?? diskName;
            seenNames.add(diskName);
            seenNames.add(canonical);
            entries.add(
              _PoolBayEntry(
                role: role,
                deviceName: canonical,
                status: vdev.status,
                needsReplacement:
                    vdev.status == 'FAULTED' || vdev.status == 'REMOVED',
                disk: matchedDisk,
              ),
            );
          }
        }
      }
    }

    addVdevs(pool.dto.dataVdevs, _BayRole.data);
    addVdevs(pool.dto.specialVdevs, _BayRole.special);
    addVdevs(pool.dto.dedupVdevs, _BayRole.dedup);
    addVdevs(pool.dto.cacheVdevs, _BayRole.cache);
    addVdevs(pool.dto.logVdevs, _BayRole.log);
    addVdevs(pool.dto.spareVdevs, _BayRole.spare);

    for (final disk in allDisks) {
      if (disk.isPhantomZeroSize) continue;
      if (disk.pool == pool.dto.name && !seenNames.contains(disk.name)) {
        seenNames.add(disk.name);
        entries.add(
          _PoolBayEntry(
            role: _BayRole.data,
            deviceName: disk.name,
            status: 'ONLINE',
            needsReplacement: false,
            disk: disk,
          ),
        );
      }
    }

    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final bays = _buildBayEntries();
    final isFaulted = verdict?.isZfsFaulted ??
        (pool.dto.status.toUpperCase() == 'FAULTED' ||
            pool.dto.status.toUpperCase() == 'UNAVAIL' ||
            pool.dto.status.toUpperCase() == 'OFFLINE');
    final isDegraded = verdict?.isZfsDegraded ??
        (pool.dto.status.toUpperCase() == 'DEGRADED' || !pool.dto.healthy);
    final statusColor = isFaulted
        ? colors.critical
        : isDegraded
            ? colors.attention
            : colors.healthy;
    final statusBg = isFaulted
        ? colors.criticalContainer
        : isDegraded
            ? colors.attentionContainer
            : colors.healthyContainer;

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final usedLabel = PoolDeckFormatters.formatBytes(pool.effectiveUsedBytes);
    final totalLabel = PoolDeckFormatters.formatBytes(pool.effectiveTotalBytes);
    final activeAlerts =
        Provider.of<DashboardViewModel?>(context)?.snapshot?.activeAlerts ??
            const <AlertDto>[];
    final scrutinyVm = Provider.of<ScrutinyViewModel?>(context);
    const evaluator = DiskNativeHealthEvaluator();

    var maxTemp = 0;
    var totalIoErrors = 0;
    var criticalBays = 0;
    var attentionBays = 0;
    for (final b in bays) {
      final scrutinySummary = scrutinyVm?.matchSummaryForDisk(
        deviceName: b.deviceName,
        disk: b.disk,
      );
      final scrutinyDetails = scrutinySummary != null
          ? scrutinyVm?.cachedDetailsFor(scrutinySummary)
          : null;
      final health = evaluator.evaluate(
        deviceName: b.deviceName,
        vdevStatus: b.status,
        readErrors: b.readErrors,
        writeErrors: b.writeErrors,
        checksumErrors: b.checksumErrors,
        disk: b.disk,
        activeAlerts: activeAlerts,
        scrutinySummary: scrutinySummary,
        scrutinyDetails: scrutinyDetails,
      );
      final t = b.disk?.temperatureCelsius ??
          scrutinyDetails?.temperatureCelsius ??
          scrutinySummary?.temperatureCelsius ??
          0;
      if (t > maxTemp) maxTemp = t;
      totalIoErrors += b.readErrors + b.writeErrors + b.checksumErrors;
      if (health.tier == DiskNativeHealthTier.critical) {
        criticalBays++;
      } else if (health.tier == DiskNativeHealthTier.attention) {
        attentionBays++;
      }
    }

    final hasCriticalIssue =
        isFaulted || faultyCandidates.isNotEmpty || criticalBays > 0;
    final hasAnyIssue = hasCriticalIssue || isDegraded || attentionBays > 0;
    final effectiveAccent = hasCriticalIssue
        ? colors.critical
        : hasAnyIssue
            ? colors.attention
            : statusColor;

    final statusLabel = isProMode
        ? pool.dto.status
        : switch (pool.dto.status.toUpperCase()) {
            'ONLINE' => l10n.poolStatusHealthy,
            'DEGRADED' => l10n.poolStatusDegraded,
            'FAULTED' || 'OFFLINE' => l10n.poolStatusFaulted,
            _ => pool.dto.status,
          };

    final collapsedSummaryParts = <String>[
      l10n.poolUsedOfTotal(usedLabel, totalLabel),
      if (bays.isNotEmpty) (AppLocalizations.of(context).bayDrives((bays.length).toString())),
      if (criticalBays > 0)
        (AppLocalizations.of(context).bayCritical((criticalBays).toString())),
      if (attentionBays > 0)
        (AppLocalizations.of(context).bayWarn((attentionBays).toString())),
      if (criticalBays == 0 && attentionBays == 0 && totalIoErrors == 0 && bays.isNotEmpty)
        (AppLocalizations.of(context).bay0Errors),
      if (maxTemp > 0) (AppLocalizations.of(context).bayPeakC((maxTemp).toString())),
    ];

    final statusPill = Wrap(
      spacing: 5,
      runSpacing: 4,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          key: Key('storage_pool_zfs_status_pill_${pool.dto.name}'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: statusBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (criticalBays > 0 || attentionBays > 0)
          _PoolOrthogonalDrivePill(
            key: Key('storage_pool_drive_issue_pill_${pool.dto.name}'),
            criticalCount: criticalBays,
            attentionCount: attentionBays,
            isZh: isZh,
          ),
      ],
    );

    return PoolDeckCollapsibleCard(
      key: Key('pool_capacity_bays_card_${pool.dto.name}'),
      headerKey: Key('pool_bays_collapsible_${pool.dto.name}'),
      persistKey: 'storage_pool_${pool.dto.name}',
      forceExpandWhenAlerting: hasCriticalIssue,
      initiallyExpanded: hasAnyIssue || (expandBaysByDefault ?? false),
      title: pool.dto.name,
      summaryText: collapsedSummaryParts.join(' · '),
      accentColor: effectiveAccent,
      leadingWidget: PoolCapacityRing(
        ratio: pool.usedRatio,
        size: 42,
        strokeWidth: 4.5,
        isFaulted: isFaulted,
        isDegraded: isDegraded,
      ),
      trailingBadge: statusPill,
      headerPadding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 16,
        vertical: compact ? 10 : 12,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        compact ? 12 : 16,
        0,
        compact ? 12 : 16,
        compact ? 12 : 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Merged single-row metadata + compact action toolbar (reclaims ~80px)
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PoolDeckMetaDotRow(
                  items: [
                    if (isProMode || pool.guardrail.isReadOnly)
                      GuardrailBadge(
                        assessment: pool.guardrail,
                        hideStandardEditable: !isProMode,
                      ),
                    _MetaTag(
                      icon: Icons.layers_outlined,
                      label: l10n.resolvePoolTopology(
                        pool,
                        showTechnical: isProMode,
                      ),
                    ),
                    if (isProMode && pool.rootDataset != null)
                      _MetaTag(
                        icon: Icons.sd_storage_outlined,
                        label:
                            'Raw ${PoolDeckFormatters.formatBytes(pool.dto.sizeBytes)}',
                      ),
                    if (pool.dto.isAutoTrimEnabled)
                      _MetaTag(
                        icon: Icons.auto_fix_high_rounded,
                        label: l10n.storageAutoTrimBadge,
                        color: colors.healthy,
                      ),
                    if (scrubTask != null && scrubTask!.enabled)
                      _MetaTag(
                        icon: Icons.verified_outlined,
                        label: l10n.storageScrubScheduled(
                          scrubTask!.scheduleSummary.isEmpty
                              ? (AppLocalizations.of(context).bayD((scrubTask!.thresholdDays).toString()))
                              : l10n.formatScrubSchedule(
                                  scrubTask!.scheduleSummary,
                                ),
                        ),
                      ),
                  ],
                ),
                if (onRunScrub != null ||
                    Provider.of<SystemOpsViewModel?>(context, listen: false) !=
                        null ||
                    (pool.guardrail.isReadOnly && onOpenNativeWebUi != null))
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (onRunScrub != null)
                        SizedBox(
                          height: 32,
                          child: OutlinedButton.icon(
                            key: Key('pool_scrub_now_btn_${pool.dto.name}'),
                            style: OutlinedButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: onRunScrub,
                            icon: const Icon(
                              Icons.health_and_safety_outlined,
                              size: 14,
                            ),
                            label: Text(
                              isProMode
                                  ? (AppLocalizations.of(context).bayScrubNow)
                                  : (AppLocalizations.of(context).bayCheckHealth),
                            ),
                          ),
                        ),
                      if (Provider.of<SystemOpsViewModel?>(
                            context,
                            listen: false,
                          ) !=
                          null)
                        Tooltip(
                          message: pool.guardrail.isReadOnly
                              ? (AppLocalizations.of(context).bayProtectedByReadOnlyGuardrail)
                              : '',
                          child: SizedBox(
                            height: 32,
                            child: OutlinedButton.icon(
                              key: Key('pool_maintenance_btn_${pool.dto.name}'),
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                textStyle: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onPressed: () => PoolMaintenanceSheet.show(
                                context,
                                pool: pool,
                                allDisks: allDisks,
                                scrubTask: scrubTask,
                              ),
                              icon: const Icon(Icons.tune_rounded, size: 14),
                              label: Text(
                                isProMode
                                    ? (AppLocalizations.of(context).bayScrubTrim)
                                    : (AppLocalizations.of(context).bayMaintenance),
                              ),
                            ),
                          ),
                        ),
                      if (pool.guardrail.isReadOnly &&
                          onOpenNativeWebUi != null)
                        SizedBox(
                          height: 32,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: onOpenNativeWebUi,
                            icon: const Icon(Icons.open_in_new_rounded, size: 14),
                            label: Text(l10n.actionOpenNative),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (pool.dto.scan?.isResilvering == true) ...[
            const SizedBox(height: 12),
            CapacityBreakdownBar(
              ratio: (pool.dto.scan!.percentage / 100.0).clamp(0.0, 1.0),
              label: AppLocalizations.of(context).bayResilvering((pool.dto.scan!.percentage.toStringAsFixed(1)).toString()),
            ),
          ],
          if (bays.isNotEmpty) ...[
            const SizedBox(height: 12),
            _PoolBayGridSection(
              poolName: pool.dto.name,
              bays: bays,
              activeAlerts: activeAlerts,
              scrutinyVm: scrutinyVm,
              isProMode: isProMode,
              compact: compact,
            ),
          ],
          for (final faulty in faultyCandidates) ...[
            const SizedBox(height: 12),
            FaultyDriveAlertStrip(candidate: faulty),
          ],
          if ((isProMode || showGuardrailReasons) &&
              pool.guardrail.reasons.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              AppLocalizations.of(context)
                  .resolveMessages(pool.guardrail.reasonMessages)
                  .join(' • '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.guardrail,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

