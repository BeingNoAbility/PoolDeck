part of 'pool_capacity_bays_card.dart';

enum _BaySortMode {
  bayOrder,
  issuesFirst,
  hottestFirst,
}

class _PoolBayGridSection extends StatefulWidget {
  const _PoolBayGridSection({
    required this.poolName,
    required this.bays,
    required this.activeAlerts,
    required this.scrutinyVm,
    required this.isProMode,
    required this.compact,
  });

  final String poolName;
  final List<_PoolBayEntry> bays;
  final List<AlertDto> activeAlerts;
  final ScrutinyViewModel? scrutinyVm;
  final bool isProMode;
  final bool compact;

  @override
  State<_PoolBayGridSection> createState() => _PoolBayGridSectionState();
}

class _PoolBayGridSectionState extends State<_PoolBayGridSection> {
  _BaySortMode _sortMode = _BaySortMode.bayOrder;

  int _severityRank(_PoolBayEntry bay) {
    final scrutinySummary = widget.scrutinyVm?.matchSummaryForDisk(
      deviceName: bay.deviceName,
      disk: bay.disk,
    );
    final scrutinyDetails = scrutinySummary != null
        ? widget.scrutinyVm?.cachedDetailsFor(scrutinySummary)
        : null;
    final health = const DiskNativeHealthEvaluator().evaluate(
      deviceName: bay.deviceName,
      vdevStatus: bay.status,
      readErrors: bay.readErrors,
      writeErrors: bay.writeErrors,
      checksumErrors: bay.checksumErrors,
      disk: bay.disk,
      activeAlerts: widget.activeAlerts,
      scrutinySummary: scrutinySummary,
      scrutinyDetails: scrutinyDetails,
    );
    return switch (health.tier) {
      DiskNativeHealthTier.critical => 2,
      DiskNativeHealthTier.attention => 1,
      DiskNativeHealthTier.healthy => 0,
    };
  }

  int _tempOf(_PoolBayEntry bay) {
    final scrutinySummary = widget.scrutinyVm?.matchSummaryForDisk(
      deviceName: bay.deviceName,
      disk: bay.disk,
    );
    final scrutinyDetails = scrutinySummary != null
        ? widget.scrutinyVm?.cachedDetailsFor(scrutinySummary)
        : null;
    return bay.disk?.temperatureCelsius ??
        scrutinyDetails?.temperatureCelsius ??
        scrutinySummary?.temperatureCelsius ??
        -1;
  }

  List<_PoolBayEntry> _sorted(List<_PoolBayEntry> list) {
    if (_sortMode == _BaySortMode.bayOrder) return list;
    final copy = List<_PoolBayEntry>.from(list);
    if (_sortMode == _BaySortMode.issuesFirst) {
      copy.sort((a, b) {
        final sev = _severityRank(b).compareTo(_severityRank(a));
        if (sev != 0) return sev;
        return _tempOf(b).compareTo(_tempOf(a));
      });
    } else if (_sortMode == _BaySortMode.hottestFirst) {
      copy.sort((a, b) => _tempOf(b).compareTo(_tempOf(a)));
    }
    return copy;
  }

  String _roleHeaderLabel(_BayRole role, int count, bool isZh, bool isPro) {
    final base = switch (role) {
      _BayRole.data => isPro
          ? (AppLocalizations.of(context).bayDataVdevsData)
          : (AppLocalizations.of(context).bayDataDrives),
      _BayRole.special => isPro
          ? (AppLocalizations.of(context).bayMetadataVdevSpecial)
          : (AppLocalizations.of(context).bayMetadataDrives),
      _BayRole.dedup => AppLocalizations.of(context).bayDedupVdevDedup,
      _BayRole.cache => isPro
          ? (AppLocalizations.of(context).bayReadCacheL2arc)
          : (AppLocalizations.of(context).bayReadCacheL2arc),
      _BayRole.log => isPro
          ? (AppLocalizations.of(context).bayWriteLogSlog)
          : (AppLocalizations.of(context).bayWriteLogSlog4604),
      _BayRole.spare => AppLocalizations.of(context).bayHotSparesSpare,
    };
    return '$base · $count';
  }

  Widget _buildWrap(List<_PoolBayEntry> list, double avail) {
    final spacing = widget.compact ? 8.0 : 10.0;
    final cols = widget.compact
        ? (avail >= 520 ? 3 : 2)
        : (avail >= 980
            ? 5
            : (avail >= 740
                ? 4
                : (avail >= 480 ? 3 : 2)));
    final slotWidth =
        ((avail - spacing * (cols - 1)) / cols).clamp(112.0, 240.0);
    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        for (final bay in list)
          SizedBox(
            width: math.min(slotWidth, avail),
            child: _DriveBaySlot(
              bay: bay,
              isProMode: widget.isProMode,
              dense: widget.compact,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final distinctRoles = widget.bays.map((b) => b.role).toSet();
    final shouldGroupByRole =
        widget.bays.length > 6 || distinctRoles.length > 1;
    final showSortControls = widget.bays.length >= 4;

    const orderedRoles = <_BayRole>[
      _BayRole.data,
      _BayRole.special,
      _BayRole.dedup,
      _BayRole.cache,
      _BayRole.log,
      _BayRole.spare,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showSortControls) ...[
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  AppLocalizations.of(context).bayDriveBays((widget.bays.length).toString()),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                SegmentedButton<_BaySortMode>(
                  key: Key('pool_bay_sort_${widget.poolName}'),
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                    textStyle: WidgetStatePropertyAll(
                      theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  segments: [
                    ButtonSegment(
                      value: _BaySortMode.bayOrder,
                      label: Text(AppLocalizations.of(context).bayBays),
                    ),
                    ButtonSegment(
                      value: _BaySortMode.issuesFirst,
                      label: Text(AppLocalizations.of(context).bayIssues),
                    ),
                    ButtonSegment(
                      value: _BaySortMode.hottestFirst,
                      label: Text(AppLocalizations.of(context).bayTemp),
                    ),
                  ],
                  selected: {_sortMode},
                  onSelectionChanged: (s) =>
                      setState(() => _sortMode = s.first),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final avail = constraints.maxWidth;
            if (!shouldGroupByRole || _sortMode != _BaySortMode.bayOrder) {
              return _buildWrap(_sorted(widget.bays), avail);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final role in orderedRoles) ...[
                  if (widget.bays.any((b) => b.role == role)) ...[
                    Padding(
                      padding: EdgeInsets.only(
                        top: role == _BayRole.data ? 0 : 10,
                        bottom: 6,
                      ),
                      child: Text(
                        _roleHeaderLabel(
                          role,
                          widget.bays.where((b) => b.role == role).length,
                          isZh,
                          widget.isProMode,
                        ),
                        key: Key(
                          'pool_bay_role_group_${widget.poolName}_${role.name}',
                        ),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    _buildWrap(
                      widget.bays.where((b) => b.role == role).toList(),
                      avail,
                    ),
                  ],
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = color ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: fg),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _DriveBaySlot extends StatelessWidget {
  const _DriveBaySlot({
    required this.bay,
    this.isProMode = false,
    this.dense = false,
  });

  final _PoolBayEntry bay;
  final bool isProMode;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final disk = bay.disk;
    final activeAlerts =
        Provider.of<DashboardViewModel?>(context)?.snapshot?.activeAlerts ??
            const <AlertDto>[];
    final scrutinyVm = Provider.of<ScrutinyViewModel?>(context);
    final scrutinySummary = scrutinyVm?.matchSummaryForDisk(
      deviceName: bay.deviceName,
      disk: disk,
    );
    final scrutinyDetails = scrutinySummary != null
        ? scrutinyVm?.cachedDetailsFor(scrutinySummary)
        : null;
    final temp = disk?.temperatureCelsius ??
        scrutinyDetails?.temperatureCelsius ??
        scrutinySummary?.temperatureCelsius;
    final nativeHealth = const DiskNativeHealthEvaluator().evaluate(
      deviceName: bay.deviceName,
      vdevStatus: bay.status,
      readErrors: bay.readErrors,
      writeErrors: bay.writeErrors,
      checksumErrors: bay.checksumErrors,
      disk: disk,
      activeAlerts: activeAlerts,
      scrutinySummary: scrutinySummary,
      scrutinyDetails: scrutinyDetails,
    );

    final (roleLabel, roleBg, roleFg) = switch (bay.role) {
      _BayRole.data => (
          l10n.bayRoleData,
          colors.baySurface,
          theme.colorScheme.onSurfaceVariant,
        ),
      _BayRole.cache => (
          l10n.bayRoleCache,
          colors.bayL2arcTint,
          theme.colorScheme.primary,
        ),
      _BayRole.log => (
          l10n.bayRoleLog,
          colors.baySlogTint,
          colors.baySlogFg,
        ),
      _BayRole.spare => (
          l10n.bayRoleSpare,
          colors.baySpareTint,
          colors.healthy,
        ),
      _BayRole.special => (
          l10n.bayRoleSpecial,
          colors.protectedContainer,
          colors.protected,
        ),
      _BayRole.dedup => (
          'DEDUP',
          colors.protectedContainer,
          colors.protected,
        ),
    };

    final hasIoErrors = nativeHealth.hasZfsErrors;
    final ledColor = switch (nativeHealth.tier) {
      DiskNativeHealthTier.critical => colors.critical,
      DiskNativeHealthTier.attention => colors.attention,
      DiskNativeHealthTier.healthy => colors.healthy,
    };

    final slotBg = switch (nativeHealth.tier) {
      DiskNativeHealthTier.critical =>
        colors.criticalContainer.withValues(alpha: 0.78),
      DiskNativeHealthTier.attention =>
        colors.attentionContainer.withValues(alpha: 0.65),
      DiskNativeHealthTier.healthy => roleBg,
    };
    final slotBorder = switch (nativeHealth.tier) {
      DiskNativeHealthTier.critical => colors.critical.withValues(alpha: 0.72),
      DiskNativeHealthTier.attention => colors.attention.withValues(alpha: 0.72),
      DiskNativeHealthTier.healthy => colors.cardBorder,
    };

    final sizeText = disk != null && disk.sizeBytes > 0
        ? PoolDeckFormatters.formatBytes(disk.sizeBytes)
        : (bay.deviceName.toLowerCase().startsWith('nvme')
            ? (AppLocalizations.of(context).bayNvmeNoSensor)
            : (AppLocalizations.of(context).bayNoSensor));
    final mediaType = (disk != null && disk.type != 'UNKNOWN')
        ? disk.type
        : null;
    final shortSn = disk != null && disk.serial.isNotEmpty
        ? PoolDeckFormatters.shortSerial(disk.serial)
        : null;

    final tooltipLines = <String>[
      '${bay.deviceName} ($roleLabel) • ${bay.status}',
      if (disk != null && disk.model.isNotEmpty) disk.model,
      if (shortSn != null) 'S/N $shortSn',
      if (bay.readErrors > 0 || bay.writeErrors > 0 || bay.checksumErrors > 0)
        'Errors R:${bay.readErrors} W:${bay.writeErrors} C:${bay.checksumErrors}',
      for (final msg in nativeHealth.matchedAlertMessages.take(2)) '⚠ $msg',
    ];

    return Tooltip(
      message: tooltipLines.join('\n'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _showDriveBayDetailModal(
            context,
            bay: bay,
            roleLabel: roleLabel,
          ),
          child: Container(
            key: Key('drive_bay_slot_${bay.deviceName}'),
            constraints: BoxConstraints(
              minHeight: dense ? 68 : (isProMode ? 96 : 86),
            ),
            padding: EdgeInsets.symmetric(
              horizontal: dense ? 9 : 10,
              vertical: dense ? 7 : 8,
            ),
        decoration: BoxDecoration(
          color: slotBg,
          borderRadius: BorderRadius.circular(dense ? 11 : 12),
          border: Border.all(
            color: slotBorder,
            width: bay.needsReplacement ||
                    nativeHealth.tier == DiskNativeHealthTier.critical
                ? 1.5
                : 1.0,
          ),
          boxShadow: bay.needsReplacement
              ? [
                  BoxShadow(
                    color: colors.critical.withValues(alpha: 0.20),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: ledColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    bay.deviceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: bay.needsReplacement
                        ? colors.critical.withValues(alpha: 0.16)
                        : theme.colorScheme.surface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    roleLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: bay.needsReplacement ? colors.critical : roleFg,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: dense ? 4 : 5),
            Text(
              dense
                  ? (mediaType != null ? '$sizeText · $mediaType' : sizeText)
                  : [
                      if (mediaType != null) '$sizeText • $mediaType' else sizeText,
                      ?shortSn,
                    ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            SizedBox(height: dense ? 4 : 5),
            if (bay.needsReplacement)
              Text(
                AppLocalizations.of(context).localizeDiskStatus(
                  bay.status,
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.critical,
                  fontWeight: FontWeight.w800,
                ),
              )
            else if (nativeHealth.hasAlerts || nativeHealth.hasSmartAlert)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      key: Key('drive_bay_health_badge_${bay.deviceName}'),
                      AppLocalizations.of(context)
                          .resolveMessage(nativeHealth.shortBadgeMessage),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        color: ledColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (temp != null)
                    Text(
                      '$temp°C',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: ledColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              )
            else if (hasIoErrors)
              Text(
                'ERR R:${bay.readErrors} W:${bay.writeErrors} C:${bay.checksumErrors}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  color: colors.attention,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              )
            else if (temp != null)
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (temp / nativeHealth.thermalThresholds.gaugeMaxC)
                            .clamp(0.15, 1.0),
                        minHeight: 4,
                        backgroundColor: theme.colorScheme.onSurface
                            .withValues(alpha: 0.10),
                        valueColor: AlwaysStoppedAnimation<Color>(ledColor),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$temp°C',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: ledColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              )
            else
              Text(
                AppLocalizations.of(context).localizeDiskStatus(
                  bay.status,
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (scrutinySummary != null &&
                scrutinySummary.powerOnHours != null) ...[
              const SizedBox(height: 2),
              Text(
                key: Key('drive_bay_scrutiny_poh_${bay.deviceName}'),
                AppLocalizations.of(context)
                    .resolveMessage(scrutinySummary.powerOnDurationMessage),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (isProMode && !dense && !hasIoErrors) ...[
              const SizedBox(height: 2),
              Text(
                'R:${bay.readErrors} W:${bay.writeErrors} C:${bay.checksumErrors}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontFamilyFallback: kPoolDeckMonoFontFallback,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      ),
      ),
    );
  }
}

