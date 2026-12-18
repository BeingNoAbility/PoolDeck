import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/domain/use_cases/system_health_aggregator.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:provider/provider.dart';

class _MatrixDriveEntry {
  const _MatrixDriveEntry({
    required this.deviceName,
    required this.roleLabel,
    required this.poolOrGroupTag,
    required this.status,
    required this.needsReplacement,
    required this.showIoErrors,
    this.disk,
    this.readErrors = 0,
    this.writeErrors = 0,
    this.checksumErrors = 0,
  });

  final String deviceName;
  final String roleLabel;
  final String poolOrGroupTag;
  final String status;
  final bool needsReplacement;
  final bool showIoErrors;
  final DiskDto? disk;
  final int readErrors;
  final int writeErrors;
  final int checksumErrors;
}

/// Compact Bento matrix surfacing every physical drive's fused Layer-1 native
/// telemetry + Layer-2 Scrutiny SMART status on the Desktop Overview.
/// Scopes its own [ScrutinyViewModel] watch so background Scrutiny polling
/// never triggers full Overview rebuilds.
class DesktopDriveHealthMatrixCard extends StatelessWidget {
  const DesktopDriveHealthMatrixCard({
    super.key,
    required this.snapshot,
  });

  final DashboardSnapshot snapshot;

  List<_MatrixDriveEntry> _collectDrives(AppLocalizations l10n) {
    final diskByName = <String, DiskDto>{
      for (final d in snapshot.disks) d.name: d,
    };
    final diskBySerial = <String, DiskDto>{
      for (final d in snapshot.disks)
        if (d.serial.trim().isNotEmpty) d.serial.trim().toUpperCase(): d,
    };
    final seenDevices = <String>{};
    final seenSerials = <String>{};
    final entries = <_MatrixDriveEntry>[];

    void addVdevs(
      String poolName,
      List<VdevTopologyDto> vdevs,
      String roleLabel,
    ) {
      for (final vdev in vdevs) {
        if (vdev.members.isNotEmpty) {
          for (final member in vdev.members) {
            final disk = SystemHealthAggregator.matchDiskForMember(
              member: member,
              bySerial: diskBySerial,
              byName: diskByName,
            );
            final dev = disk?.name ?? member.displayDiskName;
            final key = dev.toLowerCase();
            if (!seenDevices.add(key)) continue;
            if (disk != null && disk.serial.trim().isNotEmpty) {
              seenSerials.add(disk.serial.trim().toUpperCase());
            }
            entries.add(
              _MatrixDriveEntry(
                deviceName: dev,
                roleLabel: '$poolName · $roleLabel',
                poolOrGroupTag: poolName,
                status: member.status,
                needsReplacement: member.needsReplacement,
                showIoErrors: true,
                disk: disk,
                readErrors: member.readErrors,
                writeErrors: member.writeErrors,
                checksumErrors: member.checksumErrors,
              ),
            );
          }
        } else {
          for (final rawDev in vdev.diskNames) {
            final disk = SystemHealthAggregator.matchDiskByName(
              rawName: rawDev,
              byName: diskByName,
            );
            final dev = disk?.name ?? rawDev;
            final key = dev.toLowerCase();
            if (!seenDevices.add(key)) continue;
            if (disk != null && disk.serial.trim().isNotEmpty) {
              seenSerials.add(disk.serial.trim().toUpperCase());
            }
            entries.add(
              _MatrixDriveEntry(
                deviceName: dev,
                roleLabel: '$poolName · $roleLabel',
                poolOrGroupTag: poolName,
                status: vdev.status,
                needsReplacement: vdev.status.toUpperCase() != 'ONLINE',
                showIoErrors: true,
                disk: disk,
              ),
            );
          }
        }
      }
    }

    for (final pool in snapshot.pools) {
      final dto = pool.dto;
      addVdevs(dto.name, dto.dataVdevs, l10n.bayRoleData);
      addVdevs(dto.name, dto.specialVdevs, l10n.bayRoleSpecial);
      addVdevs(dto.name, dto.dedupVdevs, l10n.deskDedup);
      addVdevs(dto.name, dto.cacheVdevs, l10n.deskL2arc);
      addVdevs(dto.name, dto.logVdevs, l10n.deskSlog);
      addVdevs(dto.name, dto.spareVdevs, l10n.bayRoleSpare);
    }

    for (final disk in snapshot.physicalDisks) {
      final devKey = disk.name.toLowerCase();
      final serialKey = disk.serial.trim().toUpperCase();
      if (seenDevices.contains(devKey)) continue;
      if (serialKey.isNotEmpty && seenSerials.contains(serialKey)) continue;
      seenDevices.add(devKey);
      if (serialKey.isNotEmpty) seenSerials.add(serialKey);
      final isUnused = disk.isUnused;
      entries.add(
        _MatrixDriveEntry(
          deviceName: disk.name,
          roleLabel: disk.hasExportedZpool
              ? l10n.deskExportedZfsPool
              : (isUnused ? l10n.deskUnusedStandby : l10n.deskBootSystem),
          poolOrGroupTag: isUnused ? l10n.deskIdle : l10n.deskBoot,
          status: isUnused ? 'UNASSIGNED' : 'ONLINE',
          needsReplacement: false,
          showIoErrors: false,
          disk: disk,
        ),
      );
    }

    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scrutinyVm = Provider.of<ScrutinyViewModel?>(context);
    final entries = _collectDrives(l10n);
    if (entries.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = context.semanticColors;
    const evaluator = DiskNativeHealthEvaluator();

    var healthyCount = 0;
    var attentionCount = 0;
    var criticalCount = 0;
    int? maxTemp;

    final evaluated = <({
      _MatrixDriveEntry entry,
      DiskNativeHealthSummary health,
      int? effectiveTemp,
    })>[];

    for (final entry in entries) {
      final scSummary = scrutinyVm?.matchSummaryForDisk(
        deviceName: entry.deviceName,
        disk: entry.disk,
      );
      final scDetails = scSummary != null
          ? scrutinyVm?.cachedDetailsFor(scSummary)
          : null;
      final health = evaluator.evaluate(
        deviceName: entry.deviceName,
        vdevStatus: entry.status,
        readErrors: entry.readErrors,
        writeErrors: entry.writeErrors,
        checksumErrors: entry.checksumErrors,
        disk: entry.disk,
        activeAlerts: snapshot.activeAlerts,
        scrutinySummary: scSummary,
        scrutinyDetails: scDetails,
      );
      final effectiveTemp = health.temperatureCelsius ??
          scDetails?.temperatureCelsius ??
          scSummary?.temperatureCelsius;
      if (effectiveTemp != null &&
          effectiveTemp > 0 &&
          (maxTemp == null || effectiveTemp > maxTemp)) {
        maxTemp = effectiveTemp;
      }
      switch (health.tier) {
        case DiskNativeHealthTier.critical:
          criticalCount++;
        case DiskNativeHealthTier.attention:
          attentionCount++;
        case DiskNativeHealthTier.healthy:
          healthyCount++;
      }
      evaluated.add(
        (entry: entry, health: health, effectiveTemp: effectiveTemp),
      );
    }

    final accentColor = criticalCount > 0
        ? colors.critical
        : attentionCount > 0
            ? colors.attention
            : colors.healthy;
    final accentBg = criticalCount > 0
        ? colors.criticalContainer
        : attentionCount > 0
            ? colors.attentionContainer
            : colors.healthyContainer;

    final summaryParts = <String>[
      l10n.deskDrives(entries.length.toString()),
      if (criticalCount > 0) l10n.deskCrit(criticalCount.toString()),
      if (attentionCount > 0) l10n.bayWarn(attentionCount.toString()),
      if (criticalCount == 0 && attentionCount == 0)
        l10n.deskHealthy(healthyCount.toString()),
      if (maxTemp != null) l10n.deskMaxC(maxTemp.toString()),
      if (scrutinyVm?.isReachable == true) 'Scrutiny',
    ];

    final badgeText = criticalCount > 0
        ? l10n.deskCritCount(criticalCount.toString())
        : attentionCount > 0
            ? l10n.deskWarn(attentionCount.toString())
            : l10n.deskOk(healthyCount.toString(), entries.length.toString());

    return PoolDeckCollapsibleCard(
      key: const Key('overview_drive_matrix_card'),
      headerKey: const Key('overview_drive_matrix_header'),
      persistKey: 'overview_drive_matrix',
      initiallyExpanded: true,
      forceExpandWhenAlerting: criticalCount > 0,
      leadingIcon: Icons.grid_view_rounded,
      accentColor: accentColor,
      accentBackgroundColor: accentBg,
      title: l10n.deskDriveHealthMatrix,
      summaryText: summaryParts.join(' · '),
      headerPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      trailingBadge: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: accentBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          badgeText,
          style: TextStyle(
            color: accentColor,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inlineHeaderActions: [
        IconButton(
          tooltip: l10n.deskOpenBaysSmart,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          icon: Icon(
            Icons.arrow_forward_rounded,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onPressed: () => context.go('/storage'),
        ),
      ],
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          const spacing = 6.0;
          final cols = (constraints.maxWidth / 118).floor().clamp(3, 7);
          final tileWidth =
              ((constraints.maxWidth - spacing * (cols - 1)) / cols)
                  .clamp(92.0, 220.0);
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final item in evaluated)
                _buildBrick(
                  ctx,
                  theme: theme,
                  colors: colors,
                  width: tileWidth,
                  entry: item.entry,
                  health: item.health,
                  effectiveTemp: item.effectiveTemp,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBrick(
    BuildContext context, {
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required double width,
    required _MatrixDriveEntry entry,
    required DiskNativeHealthSummary health,
    required int? effectiveTemp,
  }) {
    final (ledColor, bgColor, borderColor) = switch (health.tier) {
      DiskNativeHealthTier.critical => (
          colors.critical,
          colors.criticalContainer.withValues(alpha: 0.72),
          colors.critical.withValues(alpha: 0.65),
        ),
      DiskNativeHealthTier.attention => (
          colors.attention,
          colors.attentionContainer.withValues(alpha: 0.62),
          colors.attention.withValues(alpha: 0.65),
        ),
      DiskNativeHealthTier.healthy => (
          colors.healthy,
          theme.colorScheme.surfaceContainerLow,
          colors.cardBorder,
        ),
    };

    final subRight = switch (health.tier) {
      DiskNativeHealthTier.critical ||
      DiskNativeHealthTier.attention =>
        AppLocalizations.of(context).resolveMessage(health.shortBadgeMessage),
      DiskNativeHealthTier.healthy => entry.poolOrGroupTag,
    };

    final tempStr =
        effectiveTemp != null && effectiveTemp > 0 ? '$effectiveTemp°C' : '—';

    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('overview_drive_brick_${entry.deviceName}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => showDriveHardwareDetailModal(
            context,
            deviceName: entry.deviceName,
            disk: entry.disk,
            roleLabel: entry.roleLabel,
            status: entry.status,
            needsReplacement: entry.needsReplacement,
            readErrors: entry.readErrors,
            writeErrors: entry.writeErrors,
            checksumErrors: entry.checksumErrors,
            showIoErrors: entry.showIoErrors,
          ),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: ledColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        entry.deviceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    if (health.tier != DiskNativeHealthTier.healthy)
                      Icon(
                        health.tier == DiskNativeHealthTier.critical
                            ? Icons.error_outline_rounded
                            : Icons.warning_amber_rounded,
                        size: 12,
                        color: ledColor,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                _buildBrickMetaRow(
                  theme: theme,
                  colors: colors,
                  health: health,
                  effectiveTemp: effectiveTemp,
                  tempStr: tempStr,
                  subRight: subRight,
                  ledColor: ledColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrickMetaRow({
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required DiskNativeHealthSummary health,
    required int? effectiveTemp,
    required String tempStr,
    required String subRight,
    required Color ledColor,
  }) =>
      Row(
        children: [
          Text(
            tempStr,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: effectiveTemp != null &&
                      effectiveTemp >= health.thermalThresholds.criticalC
                  ? colors.critical
                  : effectiveTemp != null &&
                          effectiveTemp >= health.thermalThresholds.warmC
                      ? colors.attention
                      : theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              subRight,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                color: health.tier == DiskNativeHealthTier.healthy
                    ? theme.colorScheme.onSurfaceVariant
                    : ledColor,
                fontWeight: health.tier == DiskNativeHealthTier.healthy
                    ? FontWeight.w500
                    : FontWeight.w700,
              ),
            ),
          ),
        ],
      );
}
