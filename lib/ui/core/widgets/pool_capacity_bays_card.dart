import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/time_machine_and_replace_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/ops/pool_maintenance_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/storage/scrutiny_fusion_widgets.dart';
import 'package:provider/provider.dart';

/// Smooth animated circular capacity gauge for a ZFS storage pool.
class PoolCapacityRing extends StatelessWidget {
  const PoolCapacityRing({
    super.key,
    required this.ratio,
    this.size = 104,
    this.strokeWidth = 10.5,
    this.isFaulted = false,
    this.isDegraded = false,
    this.centerSubtitle,
  });

  final double ratio;
  final double size;
  final double strokeWidth;
  final bool isFaulted;
  final bool isDegraded;
  final String? centerSubtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final clamped = ratio.clamp(0.0, 1.0);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final (gradStart, gradEnd, textColor) = (isFaulted || clamped >= 0.92)
        ? (colors.criticalGradientStart, colors.criticalGradientEnd, colors.critical)
        : (isDegraded || clamped >= 0.80)
            ? (
                colors.attentionGradientStart,
                colors.attentionGradientEnd,
                colors.attention,
              )
            : (
                colors.heroGradientStart,
                colors.heroGradientEnd,
                theme.colorScheme.primary,
              );

    final trackColor = theme.brightness == Brightness.dark
        ? const Color(0xFF22304A)
        : const Color(0xFFE7EEF6);

    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: clamped),
        duration:
            disableAnimations ? Duration.zero : const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        builder: (context, animatedValue, _) {
          final pct = (animatedValue * 100).round();
          return CustomPaint(
            painter: _PoolRingPainter(
              progress: animatedValue,
              strokeWidth: strokeWidth,
              trackColor: trackColor,
              startColor: gradStart,
              endColor: gradEnd,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$pct%',
                    style: (size >= 96
                            ? theme.textTheme.titleLarge
                            : theme.textTheme.titleMedium)
                        ?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: textColor,
                      height: 1.05,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (centerSubtitle != null && centerSubtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      centerSubtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PoolRingPainter extends CustomPainter {
  const _PoolRingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.trackColor,
    required this.startColor,
    required this.endColor,
  });

  final double progress;
  final double strokeWidth;
  final Color trackColor;
  final Color startColor;
  final Color endColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) return;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    final sweep = (progress.clamp(0.0, 1.0)) * 2 * math.pi;
    if (sweep <= 0.005) return;

    final rect = Rect.fromCircle(center: center, radius: radius);
    final progressPaint = Paint()
      ..shader = LinearGradient(
        colors: [startColor, endColor],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, -math.pi / 2, sweep, false, progressPaint);
  }

  @override
  bool shouldRepaint(covariant _PoolRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.startColor != startColor ||
        oldDelegate.endColor != endColor;
  }
}

enum _BayRole {
  data,
  cache,
  log,
  spare,
  special,
  dedup,
}

class _PoolBayEntry {
  const _PoolBayEntry({
    required this.role,
    required this.deviceName,
    required this.status,
    required this.needsReplacement,
    this.disk,
    this.readErrors = 0,
    this.writeErrors = 0,
    this.checksumErrors = 0,
  });

  final _BayRole role;
  final String deviceName;
  final String status;
  final bool needsReplacement;
  final DiskDto? disk;
  final int readErrors;
  final int writeErrors;
  final int checksumErrors;
}

/// Compact (~90px) Storage Pool summary tile for Overview so 2–4 pools, System
/// Pulse, and Active Alerts all fit cleanly above the fold without duplicating
/// the full drive-bay rack & maintenance controls owned by Storage (`/storage`).
class PoolSummaryTile extends StatelessWidget {
  const PoolSummaryTile({
    super.key,
    required this.pool,
    this.faultyCandidates = const [],
    this.isProMode = false,
    this.onTap,
  });

  final PoolSummary pool;
  final List<FaultyDiskCandidate> faultyCandidates;
  final bool isProMode;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    final isFaulted =
        pool.dto.status.toUpperCase() == 'FAULTED' || !pool.dto.healthy;
    final isDegraded = pool.dto.status.toUpperCase() == 'DEGRADED';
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

    final usedLabel = PoolDeckFormatters.formatBytes(pool.effectiveUsedBytes);
    final totalLabel = PoolDeckFormatters.formatBytes(pool.effectiveTotalBytes);
    final freeLabel = PoolDeckFormatters.formatBytes(pool.effectiveFreeBytes);

    return PoolDeckHoverCard(
      key: Key('pool_summary_tile_${pool.dto.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      borderColor: faultyCandidates.isNotEmpty
          ? colors.critical.withValues(alpha: 0.45)
          : null,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PoolCapacityRing(
                ratio: pool.usedRatio,
                size: 56,
                strokeWidth: 6.5,
                isFaulted: isFaulted,
                isDegraded: isDegraded,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 7,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          pool.dto.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(6),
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
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  isProMode
                                      ? pool.dto.status
                                      : switch (pool.dto.status.toUpperCase()) {
                                          'ONLINE' => l10n.poolStatusHealthy,
                                          'DEGRADED' => l10n.poolStatusDegraded,
                                          'FAULTED' || 'OFFLINE' =>
                                            l10n.poolStatusFaulted,
                                          _ => pool.dto.status,
                                        },
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10.5,
                                    color: statusColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        GuardrailBadge(
                          assessment: pool.guardrail,
                          hideStandardEditable: !isProMode,
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${l10n.poolUsedOfTotal(usedLabel, totalLabel)}  •  ${isZh ? '可用 $freeLabel' : '$freeLabel free'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      pool.topologyFriendlyLabel(
                        isChinese: isZh,
                        showTechnical: isProMode,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          if (pool.dto.scan?.isResilvering == true) ...[
            const SizedBox(height: 10),
            CapacityBreakdownBar(
              ratio: (pool.dto.scan!.percentage / 100.0).clamp(0.0, 1.0),
              label: isZh
                  ? '正在重建数据 (Resilver) • ${pool.dto.scan!.percentage.toStringAsFixed(1)}%'
                  : 'Resilvering • ${pool.dto.scan!.percentage.toStringAsFixed(1)}%',
            ),
          ],
          for (final faulty in faultyCandidates) ...[
            const SizedBox(height: 10),
            FaultyDriveAlertStrip(candidate: faulty),
          ],
        ],
      ),
    );
  }
}

/// Unified Pool Capacity Ring + Integrated Hardware Drive Bay Rack card.
/// Unites storage capacity, redundancy/TRIM/Scrub health badges, per-bay role
/// slots (Data / L2ARC / SLOG / Spare / Special), drive thermal mini-bars, and
/// in-place faulty drive replacement triggers.
class PoolCapacityAndBaysCard extends StatelessWidget {
  const PoolCapacityAndBaysCard({
    super.key,
    required this.pool,
    required this.allDisks,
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
    final entries = <_PoolBayEntry>[];
    final seenNames = <String>{};

    void addVdevs(List<VdevTopologyDto> vdevs, _BayRole role) {
      for (final vdev in vdevs) {
        if (vdev.members.isNotEmpty) {
          for (final m in vdev.members) {
            final name = m.displayDiskName;
            // CRITICAL: Never look up a missing/offline vdev member in live
            // `diskByName` using its historical device name — after a reboot,
            // Linux drive-letter drift can reassign `/dev/sdX` to a DIFFERENT
            // healthy spare disk! Always prefer `m.unavailDisk` for missing drives.
            final matchedDisk =
                m.isAlreadyOfflineOrMissing || m.diskName == null
                    ? m.unavailDisk
                    : (diskByName[m.diskName!] ?? m.unavailDisk);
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
            final matchedDisk = diskByName[diskName];
            seenNames.add(diskName);
            entries.add(
              _PoolBayEntry(
                role: role,
                deviceName: diskName,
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
    final isFaulted =
        !pool.dto.healthy || pool.dto.status == 'FAULTED' || pool.dto.status == 'OFFLINE';
    final isDegraded = pool.dto.status == 'DEGRADED';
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
    final freeLabel = PoolDeckFormatters.formatBytes(pool.effectiveFreeBytes);
    final ringSubtitle = isZh ? '$freeLabel 可用' : '$freeLabel free';

    return PoolDeckHoverCard(
      key: Key('pool_capacity_bays_card_${pool.dto.name}'),
      padding: EdgeInsets.all(compact ? 16 : 20),
      borderColor: isFaulted
          ? colors.critical.withValues(alpha: 0.45)
          : isDegraded
              ? colors.attention.withValues(alpha: 0.45)
              : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final ringSize = compact || constraints.maxWidth < 430 ? 84.0 : 104.0;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  PoolCapacityRing(
                    ratio: pool.usedRatio,
                    size: ringSize,
                    strokeWidth: ringSize >= 96 ? 10.5 : 8.5,
                    isFaulted: isFaulted,
                    isDegraded: isDegraded,
                    centerSubtitle: ringSubtitle,
                  ),
                  SizedBox(width: compact ? 14 : 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              pool.dto.name,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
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
                                  Flexible(
                                    child: Text(
                                      isProMode
                                          ? pool.dto.status
                                          : switch (
                                              pool.dto.status.toUpperCase()) {
                                              'ONLINE' =>
                                                l10n.poolStatusHealthy,
                                              'DEGRADED' =>
                                                l10n.poolStatusDegraded,
                                              'FAULTED' || 'OFFLINE' =>
                                                l10n.poolStatusFaulted,
                                              _ => pool.dto.status,
                                            },
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: statusColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GuardrailBadge(
                              assessment: pool.guardrail,
                              hideStandardEditable: !isProMode,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isProMode && pool.rootDataset != null
                              ? '${l10n.poolUsedOfTotal(usedLabel, totalLabel)}  •  Raw ${PoolDeckFormatters.formatBytes(pool.dto.sizeBytes)}'
                              : l10n.poolUsedOfTotal(usedLabel, totalLabel),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Static metadata row (visually distinct from clickable action buttons)
                        PoolDeckMetaDotRow(
                          items: [
                            _MetaTag(
                              icon: Icons.layers_outlined,
                              label: pool.topologyFriendlyLabel(
                                isChinese: isZh,
                                showTechnical: isProMode,
                              ),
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
                                      ? (isZh
                                          ? '每 ${scrubTask!.thresholdDays} 天'
                                          : '${scrubTask!.thresholdDays}d')
                                      : DomainMessageLocalizer.formatScrubSchedule(
                                          scrubTask!.scheduleSummary,
                                          isZh: isZh,
                                        ),
                                ),
                              ),
                          ],
                        ),
                        // Separated compact action toolbar (never ActionChip pill soup)
                        if (onRunScrub != null ||
                            Provider.of<SystemOpsViewModel?>(
                                  context,
                                  listen: false,
                                ) !=
                                null ||
                            (pool.guardrail.isReadOnly &&
                                onOpenNativeWebUi != null)) ...[
                          const SizedBox(height: 10),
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
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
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
                                          ? (isZh ? '立即校验 (Scrub)' : 'Scrub Now')
                                          : (isZh ? '检查数据健康' : 'Check Health'),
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
                                      ? (isZh
                                          ? '此存储池受只读安全护栏保护；仅建议查看计划或在原版 TrueNAS 维护'
                                          : 'Protected by read-only guardrail; inspect schedule here or manage in TrueNAS WebUI')
                                      : '',
                                  child: SizedBox(
                                    height: 32,
                                    child: OutlinedButton.icon(
                                      key: Key(
                                        'pool_maintenance_btn_${pool.dto.name}',
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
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
                                      icon: const Icon(
                                        Icons.tune_rounded,
                                        size: 14,
                                      ),
                                      label: Text(
                                        isProMode
                                            ? (isZh
                                                ? '维护 / TRIM / 计划'
                                                : 'Scrub & TRIM')
                                            : (isZh ? '维护计划' : 'Maintenance'),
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
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      textStyle: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    onPressed: onOpenNativeWebUi,
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 14,
                                    ),
                                    label: Text(l10n.actionOpenNative),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (pool.dto.scan?.isResilvering == true) ...[
            const SizedBox(height: 14),
            CapacityBreakdownBar(
              ratio: (pool.dto.scan!.percentage / 100.0).clamp(0.0, 1.0),
              label: isZh
                  ? '正在重建数据 (Resilver) • ${pool.dto.scan!.percentage.toStringAsFixed(1)}%'
                  : 'Resilvering • ${pool.dto.scan!.percentage.toStringAsFixed(1)}%',
            ),
          ],
          if (bays.isNotEmpty) ...[
            const SizedBox(height: 14),
            Builder(
              builder: (context) {
                var maxTemp = 0;
                var totalIoErrors = 0;
                var hasIssue = isFaulted || isDegraded || faultyCandidates.isNotEmpty;
                for (final b in bays) {
                  final t = b.disk?.temperatureCelsius ?? 0;
                  if (t > maxTemp) maxTemp = t;
                  final errs = b.readErrors + b.writeErrors + b.checksumErrors;
                  totalIoErrors += errs;
                  if (b.needsReplacement ||
                      b.status != 'ONLINE' ||
                      errs > 0 ||
                      t >= 52) {
                    hasIssue = true;
                  }
                }
                final summaryParts = <String>[
                  if (maxTemp > 0)
                    (isZh ? '最高 $maxTemp°C' : 'Peak $maxTemp°C'),
                  if (totalIoErrors > 0)
                    (isZh ? '$totalIoErrors 项 I/O 错误' : '$totalIoErrors I/O errors')
                  else
                    (isZh ? '0 错误' : '0 errors'),
                ];
                return PoolDeckCollapsibleCard(
                  headerKey: Key('pool_bays_collapsible_${pool.dto.name}'),
                  embedded: true,
                  title: l10n.poolBaysSectionLabel(bays.length),
                  summaryText: summaryParts.join(' • '),
                  leadingIcon: Icons.dns_outlined,
                  accentColor: hasIssue
                      ? (isFaulted ? colors.critical : colors.attention)
                      : colors.healthy,
                  // Expand primary/small pools (<=8 bays) or any unhealthy pool;
                  // collapse secondary pools and dense >8-bay enclosures cleanly.
                  initiallyExpanded:
                      hasIssue || (expandBaysByDefault ?? (bays.length <= 8)),
                  child: compact
                      ? SizedBox(
                          height: (isProMode ? 124 : 108) +
                              ((Provider.of<ScrutinyViewModel?>(context)
                                          ?.isReachable ??
                                      false)
                                  ? 20
                                  : 0),
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: bays.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) => SizedBox(
                              width: 172,
                              child: _DriveBaySlot(
                                bay: bays[index],
                                isProMode: isProMode,
                              ),
                            ),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final slotWidth = constraints.maxWidth < 410
                                ? (constraints.maxWidth - 10) / 2
                                : 196.0;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final bay in bays)
                                  SizedBox(
                                    width:
                                        math.min(slotWidth, constraints.maxWidth),
                                    child: _DriveBaySlot(
                                      bay: bay,
                                      isProMode: isProMode,
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                );
              },
            ),
          ],
          for (final faulty in faultyCandidates) ...[
            const SizedBox(height: 14),
            FaultyDriveAlertStrip(candidate: faulty),
          ],
          if ((isProMode || showGuardrailReasons) &&
              pool.guardrail.reasons.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              pool.guardrail.localizedReasons(isZh: isZh).join(' • '),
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
  });

  final _PoolBayEntry bay;
  final bool isProMode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final disk = bay.disk;
    final temp = disk?.temperatureCelsius;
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
          const Color(0xFF4F46E5),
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

    final slotBg = nativeHealth.tier == DiskNativeHealthTier.critical
        ? colors.criticalContainer.withValues(alpha: 0.78)
        : (hasIoErrors || nativeHealth.hasAlerts)
            ? colors.attentionContainer.withValues(alpha: 0.65)
            : roleBg;
    final slotBorder = nativeHealth.tier == DiskNativeHealthTier.critical
        ? colors.critical.withValues(alpha: 0.72)
        : (hasIoErrors || nativeHealth.hasAlerts)
            ? colors.attention.withValues(alpha: 0.72)
            : colors.cardBorder;

    final sizeText = disk != null && disk.sizeBytes > 0
        ? PoolDeckFormatters.formatBytes(disk.sizeBytes)
        : '—';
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
            constraints: BoxConstraints(minHeight: isProMode ? 116 : 98),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        decoration: BoxDecoration(
          color: slotBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: slotBorder,
            width: bay.needsReplacement ? 1.5 : 1.0,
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
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: ledColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    bay.deviceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: bay.needsReplacement
                        ? colors.critical.withValues(alpha: 0.16)
                        : theme.colorScheme.surface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    roleLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: bay.needsReplacement ? colors.critical : roleFg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              mediaType != null ? '$sizeText • $mediaType' : sizeText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (shortSn != null) ...[
              const SizedBox(height: 2),
              Text(
                shortSn,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            const SizedBox(height: 7),
            if (bay.needsReplacement)
              Text(
                PoolDeckZhLocalizer.localizeDiskStatus(
                  bay.status,
                  isZh: isZh,
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.critical,
                  fontWeight: FontWeight.w800,
                ),
              )
            else if (nativeHealth.hasAlerts || nativeHealth.hasSmartAlert)
              Text(
                key: Key('drive_bay_health_badge_${bay.deviceName}'),
                nativeHealth.shortBadgeLabel(isZh: isZh),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: ledColor,
                  fontWeight: FontWeight.w800,
                ),
              )
            else if (hasIoErrors)
              Text(
                'ERR R:${bay.readErrors} W:${bay.writeErrors} C:${bay.checksumErrors}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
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
                        value: (temp / 65.0).clamp(0.15, 1.0),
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
                      fontWeight: FontWeight.w700,
                      color: ledColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              )
            else
              Text(
                PoolDeckZhLocalizer.localizeDiskStatus(
                  bay.status,
                  isZh: Localizations.localeOf(context).languageCode == 'zh',
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (scrutinySummary != null &&
                scrutinySummary.powerOnHours != null) ...[
              const SizedBox(height: 3),
              Text(
                key: Key('drive_bay_scrutiny_poh_${bay.deviceName}'),
                scrutinySummary.formatPowerOnHours(isZh: isZh),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (isProMode && !hasIoErrors) ...[
              const SizedBox(height: 3),
              Text(
                'R:${bay.readErrors} W:${bay.writeErrors} C:${bay.checksumErrors}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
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

void _showDriveBayDetailModal(
  BuildContext context, {
  required _PoolBayEntry bay,
  required String roleLabel,
}) {
  showPoolDeckActionSheet<void>(
    context: context,
    desktopWidth: 540,
    builder: (_) => _DriveHardwareDetailDialog(
      deviceName: bay.deviceName,
      disk: bay.disk,
      roleLabel: roleLabel,
      status: bay.status,
      needsReplacement: bay.needsReplacement,
      readErrors: bay.readErrors,
      writeErrors: bay.writeErrors,
      checksumErrors: bay.checksumErrors,
      showIoErrors: true,
    ),
  );
}

void _showUnusedDriveDetailModal(
  BuildContext context, {
  required DiskDto disk,
  void Function(DiskDto disk)? onWipeDisk,
}) {
  final isZh = Localizations.localeOf(context).languageCode == 'zh';
  showPoolDeckActionSheet<void>(
    context: context,
    desktopWidth: 540,
    builder: (_) => _DriveHardwareDetailDialog(
      deviceName: disk.name,
      disk: disk,
      roleLabel: disk.hasExportedZpool
          ? (isZh ? '旧池待擦除盘' : 'Exported ZFS Pool Drive')
          : (isZh ? '空闲待用盘' : 'Unused Standby Drive'),
      status: disk.hasExportedZpool
          ? (isZh ? '含旧池签名 (${disk.exportedZpool})' : 'Exported pool (${disk.exportedZpool})')
          : (isZh ? '待分配' : 'UNASSIGNED'),
      needsReplacement: false,
      readErrors: 0,
      writeErrors: 0,
      checksumErrors: 0,
      showIoErrors: false,
      onWipeDisk: onWipeDisk,
    ),
  );
}

class _DriveHardwareDetailDialog extends StatefulWidget {
  const _DriveHardwareDetailDialog({
    required this.deviceName,
    required this.disk,
    required this.roleLabel,
    required this.status,
    required this.needsReplacement,
    required this.readErrors,
    required this.writeErrors,
    required this.checksumErrors,
    required this.showIoErrors,
    this.onWipeDisk,
  });

  final String deviceName;
  final DiskDto? disk;
  final String roleLabel;
  final String status;
  final bool needsReplacement;
  final int readErrors;
  final int writeErrors;
  final int checksumErrors;
  final bool showIoErrors;
  final void Function(DiskDto disk)? onWipeDisk;

  @override
  State<_DriveHardwareDetailDialog> createState() =>
      _DriveHardwareDetailDialogState();
}

class _DriveHardwareDetailDialogState
    extends State<_DriveHardwareDetailDialog> {
  static const _healthEvaluator = DiskNativeHealthEvaluator();
  DiskThermalStatsDto? _thermalStats;
  bool _loadingThermal = false;
  List<AlertDto> _activeAlerts = const [];

  @override
  void initState() {
    super.initState();
    _loadDiagnostics();
  }

  void _loadDiagnostics() {
    DashboardViewModel? vm;
    try {
      vm = Provider.of<DashboardViewModel>(context, listen: false);
    } catch (_) {
      vm = null;
    }
    if (vm == null) return;

    _activeAlerts = vm.snapshot?.activeAlerts ?? const <AlertDto>[];

    if (!vm.repository.isConnected) return;
    _loadingThermal = true;
    unawaited(_fetchThermalStats(vm));
  }

  Future<void> _fetchThermalStats(DashboardViewModel vm) async {
    try {
      final stats = await vm.fetchDiskThermalStats(widget.deviceName);
      if (!mounted) return;
      setState(() {
        _thermalStats = stats;
        _loadingThermal = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingThermal = false;
      });
    }
  }

  String _formatStandby(String raw, bool isZh) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '—';
    final upper = trimmed.toUpperCase();
    if (upper == 'ALWAYS ON') {
      return isZh ? '常开（不自动休眠）' : 'Always On (No spindown)';
    }
    final mins = int.tryParse(trimmed);
    if (mins != null && mins > 0) {
      return isZh ? '空闲 $mins 分钟后休眠' : 'Standby after $mins min';
    }
    return trimmed;
  }

  String _formatApm(String raw, bool isZh) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '—';
    final upper = trimmed.toUpperCase();
    if (upper == 'DISABLED') {
      return isZh ? '关闭（最高性能）' : 'Disabled (Max performance)';
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final disk = widget.disk;
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    Widget row(
      String label,
      String value, {
      bool mono = false,
      bool copyable = false,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 108,
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: SelectableText(
                value,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFamily: mono ? 'monospace' : null,
                  fontFamilyFallback: mono ? kPoolDeckMonoFontFallback : null,
                ),
              ),
            ),
            if (copyable && value.isNotEmpty && value != '—')
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: isZh ? '复制' : 'Copy',
                icon: const Icon(Icons.copy_rounded, size: 15),
                onPressed: () => Clipboard.setData(ClipboardData(text: value)),
              ),
          ],
        ),
      );
    }

    Widget tempStatChip(String label, double? value, {Color? accent}) {
      final fg = accent ?? theme.colorScheme.onSurface;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value != null ? '${value.toStringAsFixed(1)}°C' : '—',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: fg,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final mediaBusParts = <String>[
      if (disk != null && disk.type != 'UNKNOWN') disk.type,
      if (disk != null && disk.bus.isNotEmpty) disk.bus,
      if (disk != null &&
          disk.subsystem.isNotEmpty &&
          disk.subsystem.toLowerCase() != disk.bus.toLowerCase())
        disk.subsystem.toUpperCase(),
    ];

    final rpmDisplay = disk == null
        ? '—'
        : disk.rotationRate != null
            ? '${disk.rotationRate} RPM'
            : (disk.type == 'SSD'
                ? (isZh ? '固态闪存（无机械马达）' : 'Solid-State (No spindle)')
                : '—');

    final nativeHealth = _healthEvaluator.evaluate(
      deviceName: widget.deviceName,
      vdevStatus: widget.status,
      readErrors: widget.readErrors,
      writeErrors: widget.writeErrors,
      checksumErrors: widget.checksumErrors,
      disk: disk,
      activeAlerts: _activeAlerts,
      extraThermalAlertMessages: _thermalStats?.alertMessages ?? const [],
    );
    final combinedAlerts = nativeHealth.matchedAlertMessages;
    final healthColor = switch (nativeHealth.tier) {
      DiskNativeHealthTier.critical => colors.critical,
      DiskNativeHealthTier.attention => colors.attention,
      DiskNativeHealthTier.healthy => colors.healthy,
    };
    final healthBg = switch (nativeHealth.tier) {
      DiskNativeHealthTier.critical =>
        colors.criticalContainer.withValues(alpha: 0.72),
      DiskNativeHealthTier.attention =>
        colors.attentionContainer.withValues(alpha: 0.72),
      DiskNativeHealthTier.healthy =>
        colors.healthyContainer.withValues(alpha: 0.45),
    };

    final hasPowerMeta = disk != null &&
        (disk.transferMode.isNotEmpty ||
            disk.hddStandby.isNotEmpty ||
            disk.advPowerMgmt.isNotEmpty);

    return KeyedSubtree(
      key: Key('drive_bay_detail_dialog_${widget.deviceName}'),
      child: PoolDeckSheetScaffold(
        icon: widget.needsReplacement
            ? Icons.disc_full_rounded
            : Icons.storage_rounded,
        iconColor: widget.needsReplacement
            ? colors.critical
            : theme.colorScheme.primary,
        title: isZh
            ? '硬盘硬件详情：${widget.deviceName}'
            : 'Drive Hardware Details: ${widget.deviceName}',
        subtitle: widget.roleLabel,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
              row(isZh ? '盘位角色' : 'Vdev Role', widget.roleLabel),
              row(
                isZh ? '运行状态' : 'ZFS Status',
                PoolDeckZhLocalizer.localizeDiskStatus(
                  widget.status,
                  isZh: isZh,
                ),
              ),
              row(
                isZh ? '硬盘型号' : 'Model',
                (disk != null && disk.model.isNotEmpty) ? disk.model : '—',
              ),
              row(
                isZh ? '完整序列号' : 'Full Serial',
                (disk != null && disk.serial.isNotEmpty) ? disk.serial : '—',
                mono: true,
                copyable: true,
              ),
              row(
                isZh ? '介质与总线' : 'Media / Bus',
                mediaBusParts.isNotEmpty ? mediaBusParts.join(' • ') : '—',
              ),
              row(isZh ? '标称转速' : 'Spindle RPM', rpmDisplay),
              row(
                isZh ? '物理容量' : 'Capacity',
                (disk != null && disk.sizeBytes > 0)
                    ? PoolDeckFormatters.formatBytes(disk.sizeBytes)
                    : '—',
              ),
              row(
                isZh ? '当前温度' : 'Temperature',
                disk?.temperatureCelsius != null
                    ? '${disk!.temperatureCelsius}°C'
                    : (isZh ? '暂无传感器读数' : 'N/A'),
              ),
              if (widget.showIoErrors)
                row(
                  isZh ? 'I/O 校验错误' : 'ZFS I/O Errors',
                  'Read: ${widget.readErrors}  •  Write: ${widget.writeErrors}  •  Checksum: ${widget.checksumErrors}',
                  mono: true,
                ),
              if (hasPowerMeta) ...[
                const SizedBox(height: 8),
                Divider(height: 1, color: colors.cardBorder),
                const SizedBox(height: 8),
                Text(
                  isZh ? '电源与总线策略' : 'Power & Bus Policy',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                if (disk.transferMode.isNotEmpty)
                  row(isZh ? '传输模式' : 'Transfer Mode', disk.transferMode),
                if (disk.hddStandby.isNotEmpty)
                  row(
                    isZh ? '待机休眠' : 'HDD Standby',
                    _formatStandby(disk.hddStandby, isZh),
                  ),
                if (disk.advPowerMgmt.isNotEmpty)
                  row(
                    isZh ? '高级电源管理' : 'Adv. Power Mgmt',
                    _formatApm(disk.advPowerMgmt, isZh),
                  ),
              ],
              const SizedBox(height: 10),
              Divider(height: 1, color: colors.cardBorder),
              const SizedBox(height: 10),
              SizedBox(
                key: const Key('drive_thermal_stats_section'),
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZh
                          ? '24 小时温控统计（disk.temperature_agg）'
                          : '24-Hour Thermal Telemetry',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_thermalStats != null && _thermalStats!.hasRange)
                      Row(
                        children: [
                          tempStatChip(
                            isZh ? '24h 最低' : '24h Min',
                            _thermalStats!.minC,
                            accent: colors.healthy,
                          ),
                          const SizedBox(width: 8),
                          tempStatChip(
                            isZh ? '24h 均值' : '24h Avg',
                            _thermalStats!.avgC,
                          ),
                          const SizedBox(width: 8),
                          tempStatChip(
                            isZh ? '24h 峰值' : '24h Peak',
                            _thermalStats!.maxC,
                            accent: (_thermalStats!.maxC ?? 0) >= 50
                                ? colors.critical
                                : (_thermalStats!.maxC ?? 0) >= 45
                                    ? colors.attention
                                    : null,
                          ),
                        ],
                      )
                    else if (_loadingThermal)
                      Text(
                        isZh
                            ? '正在读取 24 小时温度趋势…'
                            : 'Fetching 24h temperature history…',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Text(
                        isZh
                            ? '暂无 24 小时温度区间记录（虚拟盘、USB 盘或刚开机设备可能未产出温控采样）。'
                            : 'No 24h temperature aggregate recorded yet (virtual/USB drives or recently booted hosts may lack samples).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                key: const Key('drive_native_health_card'),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: healthBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: healthColor.withValues(alpha: 0.48),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          nativeHealth.tier == DiskNativeHealthTier.healthy
                              ? Icons.verified_outlined
                              : Icons.health_and_safety_rounded,
                          size: 16,
                          color: healthColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            isZh
                                ? '原生硬盘健康遥测 · ${nativeHealth.shortBadgeLabel(isZh: true)}'
                                : 'Native Disk Health · ${nativeHealth.shortBadgeLabel(isZh: false)}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: healthColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      nativeHealth.headline(isZh: isZh),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (combinedAlerts.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        key: const Key('drive_detail_alerts_banner'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final msg in combinedAlerts)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  '• $msg',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      isZh
                          ? '以上汇总自 TrueNAS 原生遥测（ZFS 校验错误、24 小时温度区间与系统 SMART/硬件告警）。如需查看通电小时数、05/C5/C6 坏道明细或 NVMe 剩余寿命曲线，可配合「定时 SMART 自检」或在应用中心部署 Scrutiny。'
                          : 'Aggregated from official TrueNAS telemetry (ZFS I/O errors, 24h thermals & system SMART alerts). For power-on hours, raw 05/C5/C6 attributes, or NVMe wear charts, pair with Scheduled SMART Self-Tests or deploy Scrutiny from the App Center.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ScrutinyDriveTelemetryCard(
                deviceName: widget.deviceName,
                disk: disk,
              ),
              if (disk != null &&
                  Provider.of<SystemOpsViewModel?>(context, listen: false) !=
                      null) ...[
                const SizedBox(height: 12),
                _DrivePowerAndLabelEditorCard(
                  disk: disk,
                  deviceName: widget.deviceName,
                ),
              ],
              if (widget.onWipeDisk != null && disk != null) ...[
                const SizedBox(height: 12),
                PoolDeckCollapsibleCard(
                  key: Key('drive_detail_advanced_${widget.deviceName}'),
                  headerKey:
                      Key('drive_detail_advanced_header_${widget.deviceName}'),
                  leadingIcon: Icons.build_circle_outlined,
                  accentColor: colors.attention,
                  accentBackgroundColor: colors.attentionContainer,
                  title: isZh ? '高级维护' : 'Advanced Maintenance',
                  subtitle: isZh
                      ? '仅在准备重用旧盘或清理残留分区表时使用'
                      : 'Only needed when repurposing drives with leftover partitions',
                  initiallyExpanded: false,
                  embedded: true,
                  headerPadding: const EdgeInsets.all(12),
                  contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isZh
                            ? '快速擦除会清空该空闲盘的分区表与旧 ZFS 池签名，随后即可纳入新建存储池。执行前仍需经过操作确认清单。'
                            : 'Quick Wipe clears partition tables and leftover ZFS labels on this unused drive so it can join a new pool. Requires Dry-Run confirmation.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: Key('wipe_unused_disk_detail_${widget.deviceName}'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.attention,
                          side: BorderSide(
                            color: colors.attention.withValues(alpha: 0.65),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onWipeDisk!(disk);
                        },
                        icon: const Icon(
                          Icons.cleaning_services_outlined,
                          size: 16,
                        ),
                        label: Text(
                          isZh
                              ? '快速擦除此空闲盘（清除分区/旧签名）'
                              : 'Quick Wipe Unused Drive',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(isZh ? '关闭' : 'Close'),
          ),
        ],
      ),
    );
  }
}

/// Dedicated bay tray for unassigned / standby physical drives ready for pool
/// creation or hot-replacement.
class UnusedDriveBaysTray extends StatelessWidget {
  const UnusedDriveBaysTray({
    super.key,
    required this.unusedDisks,
    this.onCreatePool,
    this.onWipeDisk,
    this.compact = false,
  });

  final List<DiskDto> unusedDisks;
  final VoidCallback? onCreatePool;
  final void Function(DiskDto disk)? onWipeDisk;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (unusedDisks.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return PoolDeckHoverCard(
      key: const Key('unused_drive_bays_tray'),
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquircleIconBadge(
                icon: Icons.add_to_drive_rounded,
                color: colors.healthy,
                backgroundColor: colors.healthyContainer,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.unusedBaysTitle(unusedDisks.length),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.unusedBaysSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onCreatePool != null && !compact) ...[
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: onCreatePool,
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
                  label: Text(l10n.poolCreateAction),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final disk in unusedDisks)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: Key('unused_disk_slot_${disk.name}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _showUnusedDriveDetailModal(
                      context,
                      disk: disk,
                      onWipeDisk: onWipeDisk,
                    ),
                    child: Container(
                      width: compact ? 150 : 168,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.baySurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: disk.hasExportedZpool
                              ? colors.attention.withValues(alpha: 0.55)
                              : colors.cardBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: disk.hasExportedZpool
                                      ? colors.attention
                                      : colors.healthy,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  disk.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (disk.temperatureCelsius != null)
                                Text(
                                  '${disk.temperatureCelsius}°C',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${PoolDeckFormatters.formatBytes(disk.sizeBytes)}${disk.type != 'UNKNOWN' ? ' • ${disk.type}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            disk.hasExportedZpool
                                ? (Localizations.localeOf(context).languageCode ==
                                        'zh'
                                    ? '旧 ZFS 池（${disk.exportedZpool}）· 需先擦除'
                                    : 'Old ZFS pool (${disk.exportedZpool}) • Wipe first')
                                : '${l10n.driveStatusUnused} • ${PoolDeckFormatters.shortSerial(disk.serial)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: disk.hasExportedZpool
                                  ? colors.attention
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: disk.hasExportedZpool
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                            ),
                          ),
                          // Only surface the inline yellow wipe button when the
                          // drive actually carries a stale exported ZFS pool
                          // signature. Clean blank drives stay calm and offer
                          // Quick Wipe inside the collapsed "Advanced
                          // Maintenance" section of Drive Hardware Details.
                          if (onWipeDisk != null && disk.hasExportedZpool) ...[
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              child: TextButton.icon(
                                key: Key('wipe_unused_disk_${disk.name}'),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  foregroundColor: colors.attention,
                                ),
                                onPressed: () => onWipeDisk!(disk),
                                icon: const Icon(
                                  Icons.cleaning_services_outlined,
                                  size: 13,
                                ),
                                label: Text(
                                  Localizations.localeOf(context).languageCode ==
                                          'zh'
                                      ? '擦除旧池签名'
                                      : 'Wipe Old Pool',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (onCreatePool != null && compact) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onCreatePool,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
                label: Text(l10n.poolCreateAction),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Soft placeholder skeleton shown during the first dashboard snapshot fetch
/// (avoids jarring blank spinner flashes without running an infinite ticker).
class PoolDeckDashboardSkeleton extends StatelessWidget {
  const PoolDeckDashboardSkeleton({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final pad = compact ? 16.0 : 28.0;

    Widget bar({double? width, double height = 14, double radius = 8}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: colors.skeletonBase,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
    }

    return ListView(
      key: const Key('pooldeck_dashboard_skeleton'),
      padding: EdgeInsets.all(pad),
      children: [
        Container(
          height: 92,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.skeletonBase,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.skeletonHighlight,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 180,
                      height: 16,
                      decoration: BoxDecoration(
                        color: colors.skeletonHighlight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 260,
                      height: 12,
                      decoration: BoxDecoration(
                        color: colors.skeletonHighlight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PoolDeckHoverCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: compact ? 84 : 104,
                    height: compact ? 84 : 104,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.skeletonBase,
                        width: 10,
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(width: 140, height: 18),
                        const SizedBox(height: 10),
                        bar(width: 200, height: 13),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            bar(width: 84, height: 22, radius: 999),
                            bar(width: 96, height: 22, radius: 999),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: List.generate(
                  4,
                  (_) => bar(width: compact ? 136 : 154, height: 76, radius: 14),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DrivePowerAndLabelEditorCard extends StatefulWidget {
  const _DrivePowerAndLabelEditorCard({
    required this.disk,
    required this.deviceName,
  });

  final DiskDto disk;
  final String deviceName;

  @override
  State<_DrivePowerAndLabelEditorCard> createState() =>
      _DrivePowerAndLabelEditorCardState();
}

class _DrivePowerAndLabelEditorCardState
    extends State<_DrivePowerAndLabelEditorCard> {
  late String _standby;
  late String _apm;
  late final TextEditingController _descCtrl;

  static const _standbyOptions = [
    'ALWAYS ON',
    '5',
    '10',
    '20',
    '30',
    '60',
    '120',
    '180',
  ];

  static const _apmOptions = [
    'DISABLED',
    '1',
    '64',
    '127',
    '128',
    '192',
    '254',
  ];

  @override
  void initState() {
    super.initState();
    final curStandby = widget.disk.hddStandby.trim().toUpperCase();
    _standby = _standbyOptions.contains(curStandby) ? curStandby : 'ALWAYS ON';
    final curApm = widget.disk.advPowerMgmt.trim().toUpperCase();
    _apm = _apmOptions.contains(curApm) ? curApm : 'DISABLED';
    _descCtrl = TextEditingController(text: widget.disk.description);
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final spec = DiskUpdateSpec(
      identifier: widget.disk.replaceIdentifier,
      diskName: widget.deviceName,
      hddStandby: _standby,
      advPowerMgmt: _apm,
      description: _descCtrl.text.trim(),
    );
    final plan = vm.planUpdateDiskPower(spec: spec, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateDiskPower(spec),
      successMessage: isZh
          ? '硬盘 ${widget.deviceName} 的休眠与备注设置已保存。'
          : 'Saved power & label settings for ${widget.deviceName}.',
    );
    if (ok && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final theme = Theme.of(context);
    return PoolDeckCollapsibleCard(
      key: Key('drive_power_edit_card_${widget.deviceName}'),
      headerKey: Key('drive_power_edit_header_${widget.deviceName}'),
      embedded: true,
      leadingIcon: Icons.power_settings_new_rounded,
      title: isZh ? '电源、休眠与盘位备注设置' : 'Power, Standby & Bay Label',
      summaryText: isZh
          ? '待机：$_standby · APM：$_apm'
          : 'Standby: $_standby • APM: $_apm',
      initiallyExpanded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: Key('drive_desc_input_${widget.deviceName}'),
            controller: _descCtrl,
            enabled: !vm.isReadOnlySession,
            decoration: InputDecoration(
              labelText: isZh ? '盘位备注（如 前置第 2 槽）' : 'Drive Description / Bay Label',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: Key('drive_standby_dropdown_${widget.deviceName}'),
            initialValue: _standby,
            decoration: InputDecoration(
              labelText: isZh ? '机械盘休眠时间 (HDD Standby)' : 'HDD Standby Timer',
              isDense: true,
            ),
            items: [
              for (final opt in _standbyOptions)
                DropdownMenuItem(
                  value: opt,
                  child: Text(
                    opt == 'ALWAYS ON'
                        ? (isZh ? '常转不休眠（推荐，防频繁启停）' : 'Always On (Recommended)')
                        : (isZh ? '$opt 分钟后休眠' : 'After $opt min'),
                  ),
                ),
            ],
            onChanged: vm.isReadOnlySession
                ? null
                : (v) {
                    if (v != null) setState(() => _standby = v);
                  },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: Key('drive_apm_dropdown_${widget.deviceName}'),
            initialValue: _apm,
            decoration: InputDecoration(
              labelText: isZh ? '高级电源管理 (APM)' : 'Advanced Power Management (APM)',
              isDense: true,
            ),
            items: [
              for (final opt in _apmOptions)
                DropdownMenuItem(
                  value: opt,
                  child: Text(
                    opt == 'DISABLED'
                        ? (isZh ? '禁用 (默认)' : 'Disabled (Default)')
                        : 'Level $opt',
                  ),
                ),
            ],
            onChanged: vm.isReadOnlySession
                ? null
                : (v) {
                    if (v != null) setState(() => _apm = v);
                  },
          ),
          const SizedBox(height: 10),
          if (vm.isReadOnlySession)
            Text(
              isZh ? '只读模式下已锁定修改。' : 'Locked in Read-Only Mode.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                key: Key('drive_power_save_btn_${widget.deviceName}'),
                onPressed: vm.isBusy ? null : () => _save(context, vm),
                icon: const Icon(Icons.save_rounded, size: 16),
                label: Text(isZh ? '预览并保存' : 'Preview & Save'),
              ),
            ),
        ],
      ),
    );
  }
}
