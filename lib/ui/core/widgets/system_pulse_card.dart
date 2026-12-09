import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';

/// Live System Pulse telemetry card rendering real TrueNAS `reporting.get_data`
/// metrics (CPU Sparkline + Load Average, Memory + ZFS ARC breakdown bar,
/// Network RX/TX throughput) alongside core hardware identity.
class SystemPulseCard extends StatelessWidget {
  const SystemPulseCard({
    super.key,
    required this.snapshot,
    this.showTechnicalDetails = false,
    this.compact = false,
    this.refreshPreset,
    this.lastUpdatedAt,
    this.onRefreshPresetChanged,
    this.onManualRefresh,
  });

  final DashboardSnapshot snapshot;
  final bool showTechnicalDetails;
  final bool compact;
  final DashboardRefreshPreset? refreshPreset;
  final DateTime? lastUpdatedAt;
  final ValueChanged<DashboardRefreshPreset>? onRefreshPresetChanged;
  final VoidCallback? onManualRefresh;

  String _fmtClock(DateTime dt) {
    final l = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
  }

  String _fmtRate(double bytesPerSec) {
    if (bytesPerSec <= 0) return '0 B/s';
    const units = ['B/s', 'KB/s', 'MB/s', 'GB/s'];
    var v = bytesPerSec;
    var i = 0;
    while (v >= 1000 && i < units.length - 1) {
      v /= 1000;
      i++;
    }
    return '${v.toStringAsFixed(v >= 100 ? 0 : 1)} ${units[i]}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final info = snapshot.systemInfo;
    final pulse = snapshot.systemPulse;
    final loadAvg = (pulse?.loadAvg.isNotEmpty ?? false)
        ? pulse!.loadAvg
        : info.loadAvg;
    final loadText = loadAvg.isNotEmpty
        ? loadAvg.take(3).map((v) => v.toStringAsFixed(2)).join(' / ')
        : null;

    final cpuHistory = pulse?.cpuHistory ?? const <double>[];
    final currentCpu = pulse?.currentCpuPercent;

    final totalMem = math.max(1, info.physMemBytes);
    final memUsed = (pulse?.memUsedBytes ?? 0).clamp(0, totalMem);
    final memArc = (pulse?.memArcBytes ?? 0).clamp(0, totalMem);
    // Avoid overlapping ARC & Used visually: treat ARC as distinct slice up to remaining RAM.
    final arcDisplay = math.min(memArc, math.max(0, totalMem - memUsed));
    final usedRatio = memUsed / totalMem;
    final arcRatio = arcDisplay / totalMem;

    return PoolDeckHoverCard(
      key: const Key('system_pulse_card'),
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquircleIconBadge(
                icon: Icons.memory_rounded,
                color: theme.colorScheme.primary,
                size: compact ? 34 : 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.hostname,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      info.version,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (refreshPreset != null && onRefreshPresetChanged != null) ...[
                PopupMenuButton<String>(
                  key: const Key('pulse_refresh_preset_btn'),
                  tooltip: isZh ? '调整自动刷新频率' : 'Configure auto-refresh rate',
                  padding: EdgeInsets.zero,
                  onSelected: (value) {
                    if (value == '__refresh_now__') {
                      onManualRefresh?.call();
                      return;
                    }
                    final picked = DashboardRefreshPreset.fromStorage(value);
                    onRefreshPresetChanged?.call(picked);
                  },
                  itemBuilder: (_) => [
                    for (final p in DashboardRefreshPreset.values)
                      PopupMenuItem<String>(
                        key: Key('pulse_preset_${p.name}'),
                        value: p.name,
                        child: Row(
                          children: [
                            Icon(
                              p == refreshPreset
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 16,
                              color: p == refreshPreset
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                p.localizedTitle(isZh: isZh),
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (onManualRefresh != null) ...[
                      const PopupMenuDivider(),
                      PopupMenuItem<String>(
                        key: const Key('pulse_preset_refresh_now'),
                        value: '__refresh_now__',
                        child: Row(
                          children: [
                            const Icon(Icons.refresh_rounded, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              isZh ? '立即刷新全部状态' : 'Refresh All Now',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                      color: refreshPreset!.isAutomatic
                          ? colors.healthyContainer.withValues(alpha: 0.75)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          refreshPreset!.isAutomatic
                              ? Icons.autorenew_rounded
                              : Icons.pause_circle_outline_rounded,
                          size: 12,
                          color: refreshPreset!.isAutomatic
                              ? colors.healthy
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          refreshPreset!.shortBadge(isZh: isZh),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: refreshPreset!.isAutomatic
                                ? colors.healthy
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (currentCpu != null)
                Container(
                  key: const Key('system_pulse_cpu_badge'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer
                        .withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'CPU ${currentCpu.round()}%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),

          // Live CPU Sparkline + Load Avg
          if (cpuHistory.length >= 2 || loadText != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isZh ? 'CPU 实时负载' : 'CPU Activity',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (loadText != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            isZh ? '负载 $loadText' : 'Load $loadText',
                            key: const Key('system_pulse_loadavg_text'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (cpuHistory.length >= 2) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      key: const Key('system_pulse_cpu_sparkline'),
                      height: 36,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _CpuSparklinePainter(
                          points: cpuHistory,
                          lineColor: theme.colorScheme.primary,
                          fillColor:
                              theme.colorScheme.primary.withValues(alpha: 0.16),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // Memory + ZFS ARC Stacked Breakdown Bar
          if (pulse?.memUsedBytes != null || pulse?.memArcBytes != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isZh ? '内存与 ZFS 加速缓存 (ARC)' : 'Memory & ZFS ARC Cache',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  PoolDeckFormatters.formatGiB(info.physMemBytes),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              key: const Key('system_pulse_mem_arc_bar'),
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 8,
                child: Row(
                  children: [
                    if (usedRatio > 0.005)
                      Expanded(
                        flex: math.max(1, (usedRatio * 1000).round()),
                        child: Container(color: theme.colorScheme.primary),
                      ),
                    if (arcRatio > 0.005)
                      Expanded(
                        flex: math.max(1, (arcRatio * 1000).round()),
                        child: Container(color: colors.healthy),
                      ),
                    Expanded(
                      flex: math.max(
                        1,
                        ((1.0 - usedRatio - arcRatio).clamp(0.0, 1.0) * 1000)
                            .round(),
                      ),
                      child: Container(
                        color: theme.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                if (pulse?.memUsedBytes != null)
                  _LegendDot(
                    color: theme.colorScheme.primary,
                    label: isZh
                        ? '系统/应用 ${PoolDeckFormatters.formatGiB(memUsed)}'
                        : 'Apps ${PoolDeckFormatters.formatGiB(memUsed)}',
                  ),
                if (pulse?.memArcBytes != null && memArc > 0)
                  _LegendDot(
                    color: colors.healthy,
                    label: isZh
                        ? 'ZFS ARC ${PoolDeckFormatters.formatGiB(memArc)}'
                        : 'ZFS ARC ${PoolDeckFormatters.formatGiB(memArc)}',
                  ),
              ],
            ),
          ],

          // Real-Time Network Throughput
          if (pulse?.netRxBytesPerSec != null ||
              pulse?.netTxBytesPerSec != null) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('system_pulse_net_strip'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_vert_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        pulse?.interfaceName != null
                            ? (isZh
                                ? '网卡 ${pulse!.interfaceName}'
                                : 'NIC ${pulse!.interfaceName}')
                            : (isZh ? '实时网络' : 'Network'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      Text(
                        '↓ ${_fmtRate(pulse?.netRxBytesPerSec ?? 0)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.healthy,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        '↑ ${_fmtRate(pulse?.netTxBytesPerSec ?? 0)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 8),
          _PulseStatLine(l10n.dashboardVersionLabel, info.version),
          _PulseStatLine(
            l10n.dashboardUptimeLabel,
            PoolDeckFormatters.formatUptime(
              info.uptimeSeconds,
              isChinese: isZh,
            ),
          ),
          _PulseStatLine(
            l10n.dashboardMemoryLabel,
            PoolDeckFormatters.formatGiB(info.physMemBytes),
          ),
          if (!compact)
            _PulseStatLine(
              'CPU',
              '${info.cores} ${isZh ? '核' : 'cores'} • ${info.cpuModel}',
            ),
          if (showTechnicalDetails)
            _PulseStatLine(l10n.dashboardAdapterLabel, snapshot.adapterName),
          if (lastUpdatedAt != null)
            _PulseStatLine(
              isZh ? '最近更新' : 'Last updated',
              _fmtClock(lastUpdatedAt!),
            ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
        ),
      ],
    );
  }
}

class _PulseStatLine extends StatelessWidget {
  const _PulseStatLine(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CpuSparklinePainter extends CustomPainter {
  const _CpuSparklinePainter({
    required this.points,
    required this.lineColor,
    required this.fillColor,
  });

  final List<double> points;
  final Color lineColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;
    final maxVal = math.max(
      25.0,
      points.reduce((a, b) => a > b ? a : b) * 1.15,
    );
    final stepX = size.width / (points.length - 1);

    final linePath = Path();
    final fillPath = Path();
    for (var i = 0; i < points.length; i++) {
      final x = i * stepX;
      final normalized = (points[i] / maxVal).clamp(0.0, 1.0);
      final y = size.height - (normalized * (size.height - 4)) - 2;
      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(fillPath, Paint()..color = fillColor);
    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CpuSparklinePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.fillColor != fillColor;
  }
}
