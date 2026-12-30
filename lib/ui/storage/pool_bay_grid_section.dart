import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';

enum _BaySortMode {
  bayOrder,
  issuesFirst,
  hottestFirst,
}

class PoolBayGridSection extends StatefulWidget {
  const PoolBayGridSection({super.key, 
    required this.poolName,
    required this.bays,
    required this.activeAlerts,
    required this.scrutinyVm,
    required this.isProMode,
    required this.compact,
  });

  final String poolName;
  final List<PoolBayEntry> bays;
  final List<AlertDto> activeAlerts;
  final ScrutinyViewModel? scrutinyVm;
  final bool isProMode;
  final bool compact;

  @override
  State<PoolBayGridSection> createState() => _PoolBayGridSectionState();
}

class _PoolBayGridSectionState extends State<PoolBayGridSection> {
  _BaySortMode _sortMode = _BaySortMode.bayOrder;

  int _severityRank(PoolBayEntry bay) {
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

  int _tempOf(PoolBayEntry bay) {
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

  List<PoolBayEntry> _sorted(List<PoolBayEntry> list) {
    if (_sortMode == _BaySortMode.bayOrder) return list;
    final copy = List<PoolBayEntry>.from(list);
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

  String _roleHeaderLabel(PoolBayRole role, int count, bool isPro) {
    final l10n = AppLocalizations.of(context);
    final base = switch (role) {
      PoolBayRole.data => isPro ? l10n.bayDataVdevsData : l10n.bayDataDrives,
      PoolBayRole.special =>
        isPro ? l10n.bayMetadataVdevSpecial : l10n.bayMetadataDrives,
      PoolBayRole.dedup =>
        isPro ? l10n.bayDedupVdevDedup : l10n.bayDedupSimple,
      PoolBayRole.cache =>
        isPro ? l10n.bayReadCacheL2arc : l10n.bayReadCacheSimple,
      PoolBayRole.log =>
        isPro ? l10n.bayWriteLogSlog : l10n.bayWriteLogSimple,
      PoolBayRole.spare =>
        isPro ? l10n.bayHotSparesSpare : l10n.bayHotSpareSimple,
    };
    return '$base · $count';
  }

  Widget _buildWrap(List<PoolBayEntry> list, double avail) {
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
    final theme = Theme.of(context);
    final distinctRoles = widget.bays.map((b) => b.role).toSet();
    final shouldGroupByRole =
        widget.bays.length > 6 || distinctRoles.length > 1;
    final showSortControls = widget.bays.length >= 4;

    const orderedRoles = <PoolBayRole>[
      PoolBayRole.data,
      PoolBayRole.special,
      PoolBayRole.dedup,
      PoolBayRole.cache,
      PoolBayRole.log,
      PoolBayRole.spare,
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
                        top: role == PoolBayRole.data ? 0 : 10,
                        bottom: 6,
                      ),
                      child: Text(
                        _roleHeaderLabel(
                          role,
                          widget.bays.where((b) => b.role == role).length,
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

class PoolBayMetaTag extends StatelessWidget {
  const PoolBayMetaTag({super.key, 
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

  final PoolBayEntry bay;
  final bool isProMode;
  final bool dense;

  (String, Color, Color) _resolveRoleStyle(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      switch (bay.role) {
        PoolBayRole.data => (
            l10n.bayRoleData,
            colors.baySurface,
            theme.colorScheme.onSurfaceVariant,
          ),
        PoolBayRole.cache => (
            l10n.bayRoleCache,
            colors.bayL2arcTint,
            theme.colorScheme.primary,
          ),
        PoolBayRole.log => (
            l10n.bayRoleLog,
            colors.baySlogTint,
            colors.baySlogFg,
          ),
        PoolBayRole.spare => (
            l10n.bayRoleSpare,
            colors.baySpareTint,
            colors.healthy,
          ),
        PoolBayRole.special => (
            l10n.bayRoleSpecial,
            colors.protectedContainer,
            colors.protected,
          ),
        PoolBayRole.dedup => (
            'DEDUP',
            colors.protectedContainer,
            colors.protected,
          ),
      };

  Widget _buildSlotHeader(
    BuildContext context,
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    required Color ledColor,
    required String roleLabel,
    required Color roleFg,
  }) {
    final wrapRoleToSecondLine =
        MediaQuery.textScalerOf(context).scale(1.0) > 1.3;
    final roleChip = Container(
      key: Key('drive_bay_role_chip_${bay.deviceName}'),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bay.needsReplacement
            ? colors.critical.withValues(alpha: 0.16)
            : theme.colorScheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        roleLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: bay.needsReplacement ? colors.critical : roleFg,
        ),
      ),
    );
    final nameRow = Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: ledColor, shape: BoxShape.circle),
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
        if (!wrapRoleToSecondLine) ...[
          const SizedBox(width: 4),
          Flexible(child: roleChip),
        ],
      ],
    );
    if (!wrapRoleToSecondLine) return nameRow;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        nameRow,
        const SizedBox(height: 3),
        roleChip,
      ],
    );
  }

  Widget _buildSlotStatusLine(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    required DiskNativeHealthSummary nativeHealth,
    required bool hasIoErrors,
    required Color ledColor,
    required int? temp,
  }) {
    if (bay.needsReplacement) {
      return Text(
        l10n.localizeDiskStatus(bay.status),
        style: theme.textTheme.labelSmall?.copyWith(
          color: colors.critical,
          fontWeight: FontWeight.w800,
        ),
      );
    }
    if (nativeHealth.hasAlerts || nativeHealth.hasSmartAlert) {
      return Row(
        children: [
          Expanded(
            child: Text(
              key: Key('drive_bay_health_badge_${bay.deviceName}'),
              l10n.resolveMessage(nativeHealth.shortBadgeMessage),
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
      );
    }
    if (hasIoErrors) {
      return Text(
        isProMode
            ? 'ERR R:${bay.readErrors} W:${bay.writeErrors} C:${bay.checksumErrors}'
            : l10n.bayIoErrorsCompact(
                bay.readErrors,
                bay.writeErrors,
                bay.checksumErrors,
              ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 11,
          color: colors.attention,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }
    if (temp != null) {
      return Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (temp / nativeHealth.thermalThresholds.gaugeMaxC)
                    .clamp(0.15, 1.0),
                minHeight: 4,
                backgroundColor:
                    theme.colorScheme.onSurface.withValues(alpha: 0.10),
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
      );
    }
    return Text(
      l10n.localizeDiskStatus(bay.status),
      style: theme.textTheme.labelSmall?.copyWith(
        fontSize: 11,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }

  ({Color led, Color bg, Color border}) _resolveTierColors(
    PoolDeckSemanticColors colors,
    DiskNativeHealthTier tier,
    Color roleBg,
  ) =>
      switch (tier) {
        DiskNativeHealthTier.critical => (
            led: colors.critical,
            bg: colors.criticalContainer.withValues(alpha: 0.78),
            border: colors.critical.withValues(alpha: 0.72),
          ),
        DiskNativeHealthTier.attention => (
            led: colors.attention,
            bg: colors.attentionContainer.withValues(alpha: 0.65),
            border: colors.attention.withValues(alpha: 0.72),
          ),
        DiskNativeHealthTier.healthy => (
            led: colors.healthy,
            bg: roleBg,
            border: colors.cardBorder,
          ),
      };

  List<Widget> _buildSlotFooterLines(
    AppLocalizations l10n,
    ThemeData theme, {
    required ScrutinyDeviceSummaryDto? scrutinySummary,
    required bool hasIoErrors,
  }) =>
      [
        if (scrutinySummary != null && scrutinySummary.powerOnHours != null) ...[
          const SizedBox(height: 2),
          Text(
            key: Key('drive_bay_scrutiny_poh_${bay.deviceName}'),
            l10n.resolveMessage(scrutinySummary.powerOnDurationMessage),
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
      ];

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

    final (roleLabel, roleBg, roleFg) = _resolveRoleStyle(l10n, theme, colors);
    final hasIoErrors = nativeHealth.hasZfsErrors;
    final tierColors = _resolveTierColors(colors, nativeHealth.tier, roleBg);

    final sizeText = disk != null && disk.sizeBytes > 0
        ? PoolDeckFormatters.formatBytes(disk.sizeBytes)
        : (disk == null && bay.needsReplacement
            ? l10n.wireDiskStatusRemoved
            : (bay.deviceName.toLowerCase().startsWith('nvme')
                ? l10n.bayNvmeNoSensor
                : l10n.bayNoSensor));
    final mediaType = (disk != null && disk.type != 'UNKNOWN') ? disk.type : null;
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
          onTap: () =>
              showDriveBayDetailModal(context, bay: bay, roleLabel: roleLabel),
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
              color: tierColors.bg,
              borderRadius: BorderRadius.circular(dense ? 11 : 12),
              border: Border.all(
                color: tierColors.border,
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
                _buildSlotHeader(
                  context,
                  theme,
                  colors,
                  ledColor: tierColors.led,
                  roleLabel: roleLabel,
                  roleFg: roleFg,
                ),
                SizedBox(height: dense ? 4 : 5),
                Text(
                  dense
                      ? (mediaType != null ? '$sizeText · $mediaType' : sizeText)
                      : [
                          if (mediaType != null)
                            '$sizeText • $mediaType'
                          else
                            sizeText,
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
                _buildSlotStatusLine(
                  l10n,
                  theme,
                  colors,
                  nativeHealth: nativeHealth,
                  hasIoErrors: hasIoErrors,
                  ledColor: tierColors.led,
                  temp: temp,
                ),
                ..._buildSlotFooterLines(
                  l10n,
                  theme,
                  scrutinySummary: scrutinySummary,
                  hasIoErrors: hasIoErrors,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

