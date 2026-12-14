import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Compact top-bar pair of persistent **Background Jobs Queue** and **Global
/// Alerts Drawer** triggers mounted in Desktop TopBar & Mobile AppBar.
class GlobalJobsAndAlertsActions extends StatelessWidget {
  const GlobalJobsAndAlertsActions({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final alertCount = context.select<DashboardViewModel, int>(
      (vm) => vm.snapshot?.activeAlerts.length ?? 0,
    );
    final hasCritical = context.select<DashboardViewModel, bool>(
      (vm) =>
          vm.snapshot?.activeAlerts.any(
            (a) =>
                a.level.toUpperCase() == 'CRITICAL' ||
                a.level.toUpperCase() == 'ALERT' ||
                a.level.toUpperCase() == 'ERROR',
          ) ??
          false,
    );

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: const Key('global_jobs_drawer_btn'),
            tooltip: isZh ? '后台任务队列' : 'Background Jobs',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
            visualDensity: VisualDensity.compact,
            onPressed: () => GlobalJobsDrawerSheet.show(context),
            icon: const Icon(Icons.playlist_play_rounded, size: 19),
          ),
          IconButton(
            key: const Key('global_alerts_drawer_btn'),
            tooltip: isZh ? '系统告警中心' : 'System Alerts',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
            visualDensity: VisualDensity.compact,
            onPressed: () => GlobalAlertsDrawerSheet.show(context),
            icon: Badge(
              isLabelVisible: alertCount > 0,
              backgroundColor: hasCritical ? colors.critical : colors.attention,
              label: Text(
                alertCount > 99 ? '99+' : '$alertCount',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
              child: const Icon(Icons.notifications_none_rounded, size: 19),
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: isZh ? '后台任务队列 (core.get_jobs)' : 'Background Jobs Queue',
          child: SizedBox(
            height: 34,
            child: OutlinedButton(
              key: const Key('global_jobs_drawer_btn'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(34, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(color: colors.cardBorder),
                foregroundColor: theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: () => GlobalJobsDrawerSheet.show(context),
              child: const Icon(Icons.playlist_play_rounded, size: 18),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: isZh ? '系统告警中心' : 'System Alerts',
          child: SizedBox(
            height: 34,
            child: OutlinedButton(
              key: const Key('global_alerts_drawer_btn'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(34, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(
                  color: alertCount > 0
                      ? (hasCritical ? colors.critical : colors.attention)
                          .withValues(alpha: 0.45)
                      : colors.cardBorder,
                ),
                foregroundColor: alertCount > 0
                    ? (hasCritical ? colors.critical : colors.attention)
                    : theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: () => GlobalAlertsDrawerSheet.show(context),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    alertCount > 0
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded,
                    size: 16,
                  ),
                  if (alertCount > 0) ...[
                    const SizedBox(width: 5),
                    Text(
                      '$alertCount',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Slide-out Global Alerts Drawer accessible from any screen.
class GlobalAlertsDrawerSheet extends StatefulWidget {
  const GlobalAlertsDrawerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const GlobalAlertsDrawerSheet(),
    );
  }

  @override
  State<GlobalAlertsDrawerSheet> createState() =>
      _GlobalAlertsDrawerSheetState();
}

class _GlobalAlertsDrawerSheetState extends State<GlobalAlertsDrawerSheet> {
  String _filter = 'all'; // all, critical, warning
  final Set<String> _dismissingIds = <String>{};

  bool _isCritical(AlertDto a) {
    final l = a.level.toUpperCase();
    return l == 'CRITICAL' || l == 'ALERT' || l == 'ERROR' || l == 'EMERGENCY';
  }

  Future<void> _dismiss(DashboardViewModel vm, AlertDto alert) async {
    setState(() => _dismissingIds.add(alert.uuid));
    try {
      await vm.dismissAlert(alert.uuid);
    } finally {
      if (mounted) {
        setState(() => _dismissingIds.remove(alert.uuid));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final alerts = vm.snapshot?.activeAlerts ?? const <AlertDto>[];

    final filtered = alerts.where((a) {
      if (_filter == 'critical') return _isCritical(a);
      if (_filter == 'warning') return !_isCritical(a);
      return true;
    }).toList();

    return PoolDeckSheetScaffold(
      icon: Icons.notifications_active_outlined,
      title: isZh
          ? '系统告警中心 (${alerts.length})'
          : 'System Alerts (${alerts.length})',
      subtitle: isZh
          ? '实时同步自 TrueNAS 告警引擎，支持任意页面随时查阅与忽略'
          : 'Live TrueNAS system alerts accessible from any screen',
      actions: [
        OutlinedButton.icon(
          onPressed: vm.isLoading ? null : () => vm.refresh(forceRefresh: true),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(isZh ? '刷新告警' : 'Refresh'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '关闭' : 'Close'),
        ),
      ],
      body: Column(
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
                  selected: _filter == 'all',
                  label: Text(isZh ? '全部 (${alerts.length})' : 'All (${alerts.length})'),
                  onSelected: (_) => setState(() => _filter = 'all'),
                ),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  selected: _filter == 'critical',
                  label: Text(
                    isZh
                        ? '严重 (${alerts.where(_isCritical).length})'
                        : 'Critical (${alerts.where(_isCritical).length})',
                  ),
                  onSelected: (_) => setState(() => _filter = 'critical'),
                ),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  selected: _filter == 'warning',
                  label: Text(
                    isZh
                        ? '提醒 (${alerts.where((a) => !_isCritical(a)).length})'
                        : 'Notice (${alerts.where((a) => !_isCritical(a)).length})',
                  ),
                  onSelected: (_) => setState(() => _filter = 'warning'),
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
                      isZh ? '当前没有需要处理的活跃告警。' : 'No active alerts to review.',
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
                  final accent = critical ? colors.critical : colors.attention;
                  final busy = _dismissingIds.contains(alert.uuid);
                  return Container(
                    key: Key('drawer_alert_card_${alert.uuid}'),
                    margin: const EdgeInsets.only(bottom: 10),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.cardBorder),
                    ),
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
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          alert.level.toUpperCase(),
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: accent,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      if (!vm.isReadOnlySession)
                                        TextButton.icon(
                                          key: Key(
                                            'drawer_alert_dismiss_${alert.uuid}',
                                          ),
                                          style: TextButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                          ),
                                          onPressed: busy
                                              ? null
                                              : () => _dismiss(vm, alert),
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
                                            isZh ? '忽略' : 'Dismiss',
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    alert.formatted.isNotEmpty
                                        ? alert.formatted
                                        : alert.klass,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}

class _RawJobRow {
  const _RawJobRow({
    required this.id,
    required this.method,
    required this.state,
    required this.percent,
    required this.description,
    this.error,
  });

  final int id;
  final String method;
  final String state;
  final double percent;
  final String description;
  final String? error;

  bool get isRunning => state == 'RUNNING' || state == 'WAITING';
  bool get isFailed => state == 'FAILED' || state == 'ABORTED';
  bool get isSuccess => state == 'SUCCESS';

  factory _RawJobRow.fromMap(Map<String, dynamic> map) {
    final progress = map['progress'];
    var pct = 0.0;
    var desc = '';
    if (progress is Map) {
      final p = progress['percent'];
      if (p is num) pct = p.toDouble();
      desc = (progress['description'] ?? '').toString();
    }
    return _RawJobRow(
      id: (map['id'] as num?)?.toInt() ?? 0,
      method: (map['method'] ?? '').toString(),
      state: (map['state'] ?? 'UNKNOWN').toString().toUpperCase(),
      percent: pct.clamp(0.0, 100.0),
      description: desc,
      error: map['error']?.toString(),
    );
  }
}

/// Slide-out Global Background Jobs Queue inspecting live & recent TrueNAS
/// middleware jobs (`core.get_jobs`) across Scrub, Replication, Cloud Sync,
/// App upgrades, and Boot Environments.
class GlobalJobsDrawerSheet extends StatefulWidget {
  const GlobalJobsDrawerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => const GlobalJobsDrawerSheet(),
    );
  }

  @override
  State<GlobalJobsDrawerSheet> createState() => _GlobalJobsDrawerSheetState();
}

class _GlobalJobsDrawerSheetState extends State<GlobalJobsDrawerSheet> {
  List<_RawJobRow> _jobs = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadJobs());
  }

  Future<void> _loadJobs() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vm = context.read<DashboardViewModel>();
      if (!vm.repository.isConnected) {
        if (!mounted) return;
        setState(() {
          _jobs = const [];
          _loading = false;
        });
        return;
      }
      final raw = await vm.repository.rpcClient.call(
        'core.get_jobs',
        const [
          <dynamic>[],
          <String, dynamic>{
            'order_by': <String>['-id'],
            'limit': 25,
          },
        ],
      );
      final parsed = <_RawJobRow>[];
      if (raw is List) {
        for (final item in raw) {
          if (item is Map) {
            parsed.add(_RawJobRow.fromMap(Map<String, dynamic>.from(item)));
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _jobs = parsed;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final runningCount = _jobs.where((j) => j.isRunning).length;

    return PoolDeckSheetScaffold(
      icon: Icons.playlist_play_rounded,
      title: isZh
          ? '后台任务队列${runningCount > 0 ? " ($runningCount 进行中)" : ""}'
          : 'Background Jobs${runningCount > 0 ? " ($runningCount active)" : ""}',
      subtitle: isZh
          ? '实时追踪 Scrub、云同步、复制、应用升级与系统更新进度 (core.get_jobs)'
          : 'Track Scrub, Cloud Sync, Replication, App & OS jobs (core.get_jobs)',
      actions: [
        OutlinedButton.icon(
          key: const Key('global_jobs_refresh_btn'),
          onPressed: _loading ? null : _loadJobs,
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(isZh ? '刷新列表' : 'Refresh'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '关闭' : 'Close'),
        ),
      ],
      body: Column(
        key: const Key('global_jobs_drawer_body'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.criticalContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_error!, style: theme.textTheme.bodySmall),
            )
          else if (_jobs.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Text(
                isZh
                    ? '当前没有运行中或近期的 TrueNAS 后台任务。'
                    : 'No active or recent TrueNAS background jobs.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final job in _jobs) ...[
              Builder(
                builder: (ctx) {
                  final color = job.isRunning
                      ? theme.colorScheme.primary
                      : (job.isFailed
                          ? colors.critical
                          : (job.isSuccess
                              ? colors.healthy
                              : colors.neutralBadge));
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
                              child: Text(
                                '#${job.id}  ${job.method}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                ),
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
                                PoolDeckZhLocalizer.localizeJobState(
                                  job.state,
                                  isZh: isZh,
                                ),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (job.isRunning) ...[
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: job.percent > 0 ? job.percent / 100.0 : null,
                          ),
                        ],
                        if (job.description.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            PoolDeckZhLocalizer.localizeJobDescription(
                              job.description,
                              isZh: isZh,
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
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.critical,
                              fontFamily: 'monospace',
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}
