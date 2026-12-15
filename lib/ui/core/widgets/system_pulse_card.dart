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
    this.isProMode = false,
    this.compact = false,
    this.refreshPreset,
    this.lastUpdatedAt,
    this.onRefreshPresetChanged,
    this.onManualRefresh,
  });

  final DashboardSnapshot snapshot;
  final bool isProMode;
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

    final memBreakdown = pulse?.resolveMemoryBreakdown(info.physMemBytes);
    final totalMem = math.max(1, memBreakdown?.totalBytes ?? info.physMemBytes);
    final memServices = memBreakdown?.servicesBytes ?? 0;
    final memArc = memBreakdown?.arcBytes ?? 0;
    final memFree = memBreakdown?.freeBytes ?? 0;
    final servicesRatio = memServices / totalMem;
    final arcRatio = memArc / totalMem;
    final freeRatio = memFree / totalMem;
    final hasMemoryMetrics = pulse != null &&
        (pulse.memUsedBytes != null ||
            pulse.memAvailableBytes != null ||
            pulse.memArcBytes != null) &&
        totalMem > 1;

    return PoolDeckHoverCard(
      key: const Key('system_pulse_card'),
      padding: EdgeInsets.all(compact ? 12 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SquircleIconBadge(
                icon: Icons.memory_rounded,
                color: theme.colorScheme.primary,
                size: compact ? 32 : 34,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.hostname,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      info.version,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (currentCpu != null) ...[
                const SizedBox(width: 6),
                Container(
                  key: const Key('system_pulse_cpu_badge'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer
                        .withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(6),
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
            ],
          ),
          if (refreshPreset != null && onRefreshPresetChanged != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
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
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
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
                if (lastUpdatedAt != null)
                  Text(
                    _fmtClock(lastUpdatedAt!),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],

          // Live CPU Sparkline + Load Avg
          if (cpuHistory.length >= 2 || loadText != null) ...[
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.all(8),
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
                    _InteractiveCpuSparkline(
                      points: cpuHistory,
                      lineColor: theme.colorScheme.primary,
                      fillColor:
                          theme.colorScheme.primary.withValues(alpha: 0.16),
                      gridColor: colors.cardBorder,
                      isZh: isZh,
                    ),
                  ],
                ],
              ),
            ),
          ],

          // Memory + ZFS ARC + Free 3-Way Stacked Breakdown Bar
          if (hasMemoryMetrics) ...[
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isZh ? '内存分布 (系统/应用 · ZFS ARC · 空闲)' : 'Memory (Apps · ZFS ARC · Free)',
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
                  PoolDeckFormatters.formatGiB(totalMem, decimals: 1),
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
              child: ColoredBox(
                color: theme.colorScheme.surfaceContainerHighest,
                child: SizedBox(
                  height: 8,
                  child: Row(
                    children: [
                      if (servicesRatio > 0.002)
                        Expanded(
                          key: const Key('system_pulse_mem_services_seg'),
                          flex: math.max(1, (servicesRatio * 1000).round()),
                          child: Container(color: theme.colorScheme.primary),
                        ),
                      if (arcRatio > 0.002)
                        Expanded(
                          key: const Key('system_pulse_mem_arc_seg'),
                          flex: math.max(1, (arcRatio * 1000).round()),
                          child: Container(color: colors.healthy),
                        ),
                      if (freeRatio > 0.002)
                        Expanded(
                          key: const Key('system_pulse_mem_free_seg'),
                          flex: math.max(1, (freeRatio * 1000).round()),
                          child: Container(
                            color: theme.colorScheme.outlineVariant
                                .withValues(alpha: 0.65),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                _LegendDot(
                  key: const Key('system_pulse_mem_services_legend'),
                  color: theme.colorScheme.primary,
                  label: isZh
                      ? '系统/应用 ${PoolDeckFormatters.formatGiB(memServices, decimals: 1)}'
                      : 'System/Apps ${PoolDeckFormatters.formatGiB(memServices, decimals: 1)}',
                ),
                if (memArc > 0 || pulse.memArcBytes != null)
                  _LegendDot(
                    key: const Key('system_pulse_mem_arc_legend'),
                    color: colors.healthy,
                    label:
                        'ZFS ARC ${PoolDeckFormatters.formatGiB(memArc, decimals: 1)}',
                  ),
                _LegendDot(
                  key: const Key('system_pulse_mem_free_legend'),
                  color: theme.colorScheme.outlineVariant,
                  label: isZh
                      ? '空闲 ${PoolDeckFormatters.formatGiB(memFree, decimals: 1)}'
                      : 'Free ${PoolDeckFormatters.formatGiB(memFree, decimals: 1)}',
                ),
              ],
            ),
          ],

          // Real-Time Network Throughput
          if (pulse?.netRxBytesPerSec != null ||
              pulse?.netTxBytesPerSec != null) ...[
            const SizedBox(height: 9),
            Container(
              key: const Key('system_pulse_net_strip'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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

          const SizedBox(height: 9),
          const Divider(height: 1),
          const SizedBox(height: 6),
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
          if (isProMode)
            _PulseStatLine(l10n.dashboardAdapterLabel, snapshot.adapterName),
          if (lastUpdatedAt != null && refreshPreset == null)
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
  const _LegendDot({super.key, required this.color, required this.label});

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

class _InteractiveCpuSparkline extends StatefulWidget {
  const _InteractiveCpuSparkline({
    required this.points,
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
    required this.isZh,
  });

  final List<double> points;
  final Color lineColor;
  final Color fillColor;
  final Color gridColor;
  final bool isZh;

  @override
  State<_InteractiveCpuSparkline> createState() =>
      _InteractiveCpuSparklineState();
}

class _InteractiveCpuSparklineState extends State<_InteractiveCpuSparkline> {
  int? _hoverIndex;

  void _updateHover(Offset localPos, double width) {
    if (widget.points.length < 2 || width <= 0) return;
    final ratio = (localPos.dx / width).clamp(0.0, 1.0);
    final idx = (ratio * (widget.points.length - 1)).round();
    if (_hoverIndex != idx) {
      setState(() => _hoverIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final peakRaw = widget.points.reduce((a, b) => a > b ? a : b);
    // Keep Y-axis honest against a 100% ceiling or crisp 25/50/100 step so a
    // 14% idle load never visually masquerades as a 90% spike.
    final axisMax = peakRaw <= 25
        ? 25.0
        : peakRaw <= 50
            ? 50.0
            : 100.0;
    final hoverVal = (_hoverIndex != null && _hoverIndex! < widget.points.length)
        ? widget.points[_hoverIndex!]
        : null;

    return SizedBox(
      height: 44,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LayoutBuilder(
              key: const Key('system_pulse_cpu_sparkline'),
              builder: (ctx, c) => MouseRegion(
                onHover: (e) => _updateHover(e.localPosition, c.maxWidth),
                onExit: (_) => setState(() => _hoverIndex = null),
                child: GestureDetector(
                  onTapDown: (d) => _updateHover(d.localPosition, c.maxWidth),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CpuSparklinePainter(
                            points: widget.points,
                            axisMax: axisMax,
                            hoverIndex: _hoverIndex,
                            lineColor: widget.lineColor,
                            fillColor: widget.fillColor,
                            gridColor: widget.gridColor,
                          ),
                        ),
                      ),
                      if (hoverVal != null)
                        Positioned(
                          left: 4,
                          top: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface
                                  .withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: widget.gridColor),
                            ),
                            child: Text(
                              '${hoverVal.toStringAsFixed(1)}%',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: widget.lineColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${axisMax.round()}%',
                key: const Key('system_pulse_sparkline_axis_max'),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9.5,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '0%',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9.5,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CpuSparklinePainter extends CustomPainter {
  const _CpuSparklinePainter({
    required this.points,
    required this.axisMax,
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
    this.hoverIndex,
  });

  final List<double> points;
  final double axisMax;
  final int? hoverIndex;
  final Color lineColor;
  final Color fillColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;
    final stepX = size.width / (points.length - 1);

    // Draw subtle 0% baseline and 50% midpoint guide lines
    final guidePaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      guidePaint,
    );
    canvas.drawLine(
      Offset(0, size.height * 0.5),
      Offset(size.width, size.height * 0.5),
      guidePaint..color = gridColor.withValues(alpha: 0.45),
    );

    final linePath = Path();
    final fillPath = Path();
    Offset? hoverPt;
    for (var i = 0; i < points.length; i++) {
      final x = i * stepX;
      final normalized = (points[i] / axisMax).clamp(0.0, 1.0);
      final y = size.height - (normalized * (size.height - 4)) - 2;
      if (i == hoverIndex) hoverPt = Offset(x, y);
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

    if (hoverPt != null) {
      canvas.drawCircle(hoverPt, 3.5, Paint()..color = lineColor);
    }
  }

  @override
  bool shouldRepaint(covariant _CpuSparklinePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.axisMax != axisMax ||
        oldDelegate.hoverIndex != hoverIndex ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.gridColor != gridColor;
  }
}
