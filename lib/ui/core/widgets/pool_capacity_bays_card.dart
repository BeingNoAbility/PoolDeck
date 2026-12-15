import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/domain/use_cases/system_health_aggregator.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/time_machine_and_replace_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/ops/pool_maintenance_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/storage/scrutiny_fusion_widgets.dart';
import 'package:provider/provider.dart';

part 'pool_capacity_and_bays_main_card.dart';
part 'pool_bay_grid_section.dart';
part 'drive_hardware_detail_dialog.dart';
part 'unused_bays_and_skeleton_widgets.dart';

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
                            : (size <= 50
                                ? theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 11,
                                  )
                                : theme.textTheme.titleMedium))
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
                        fontSize: 11,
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
    this.verdict,
    this.faultyCandidates = const [],
    this.isProMode = false,
    this.compact = false,
    this.onTap,
  });

  final PoolSummary pool;
  final PoolHealthVerdict? verdict;
  final List<FaultyDiskCandidate> faultyCandidates;
  final bool isProMode;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;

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

    final driveCrit = verdict?.driveCriticalCount ?? 0;
    final driveWarn = verdict?.driveAttentionCount ?? 0;
    final hasDriveCrit = driveCrit > 0 || faultyCandidates.isNotEmpty;
    final hasDriveWarn = driveWarn > 0;

    final usedLabel = PoolDeckFormatters.formatBytes(pool.effectiveUsedBytes);
    final totalLabel = PoolDeckFormatters.formatBytes(pool.effectiveTotalBytes);
    final freeLabel = PoolDeckFormatters.formatBytes(pool.effectiveFreeBytes);

    return PoolDeckHoverCard(
      key: Key('pool_summary_tile_${pool.dto.name}'),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 13 : 16,
        vertical: compact ? 11 : 13,
      ),
      borderColor: (hasDriveCrit || isFaulted)
          ? colors.critical.withValues(alpha: 0.45)
          : (hasDriveWarn || isDegraded)
              ? colors.attention.withValues(alpha: 0.40)
              : null,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PoolCapacityRing(
                ratio: pool.usedRatio,
                size: compact ? 50 : 56,
                strokeWidth: compact ? 5.5 : 6.5,
                isFaulted: isFaulted,
                isDegraded: isDegraded,
              ),
              SizedBox(width: compact ? 11 : 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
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
                          key: Key('pool_zfs_status_pill_${pool.dto.name}'),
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
                                    fontSize: 11,
                                    color: statusColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (driveCrit > 0 || driveWarn > 0)
                          _PoolOrthogonalDrivePill(
                            key: Key('pool_drive_issue_pill_${pool.dto.name}'),
                            criticalCount: driveCrit,
                            attentionCount: driveWarn,
                            isZh: isZh,
                          ),
                        GuardrailBadge(
                          assessment: pool.guardrail,
                          hideStandardEditable: !isProMode,
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    if (compact)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$usedLabel / $totalLabel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppLocalizations.of(context).bayFree((freeLabel).toString()),
                            maxLines: 1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        '${l10n.poolUsedOfTotal(usedLabel, totalLabel)}  •  ${AppLocalizations.of(context).bayFree8195((freeLabel).toString())}',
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
                      AppLocalizations.of(context).resolvePoolTopology(
                        pool,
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
              label: AppLocalizations.of(context).bayResilvering((pool.dto.scan!.percentage.toStringAsFixed(1)).toString()),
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

class _PoolOrthogonalDrivePill extends StatelessWidget {
  const _PoolOrthogonalDrivePill({
    super.key,
    required this.criticalCount,
    required this.attentionCount,
    required this.isZh,
  });

  final int criticalCount;
  final int attentionCount;
  final bool isZh;

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final isCrit = criticalCount > 0;
    final fg = isCrit ? colors.critical : colors.attention;
    final bg = isCrit ? colors.criticalContainer : colors.attentionContainer;
    final icon =
        isCrit ? Icons.cancel_outlined : Icons.warning_amber_rounded;
    final label = isCrit
        ? (AppLocalizations.of(context).bayDriveCrit((criticalCount).toString()))
        : (AppLocalizations.of(context).bayDriveWarn((attentionCount).toString()));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 11,
              color: fg,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

