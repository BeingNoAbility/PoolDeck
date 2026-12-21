import 'dart:async';
import 'dart:io';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/alert_destination_resolver.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/jq_json_preview.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/ops/system_update_status_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

part 'global_activity_center_tabs.dart';

class _ActivityJobRow {
  const _ActivityJobRow({
    required this.id,
    required this.method,
    required this.state,
    required this.percent,
    required this.description,
    required this.abortable,
    this.error,
    this.rawMap = const {},
  });

  final int id;
  final String method;
  final String state;
  final double percent;
  final String description;
  final bool abortable;
  final String? error;
  final Map<String, dynamic> rawMap;

  bool get isRunning => state == 'RUNNING' || state == 'WAITING';
  bool get isFailed => state == 'FAILED' || state == 'ABORTED';
  bool get isSuccess => state == 'SUCCESS';

  String friendlyTitle(AppLocalizations l10n) {
    final m = method.trim().toLowerCase();
    return switch (m) {
      'pool.scrub' => l10n.actPoolScrubCheck,
      'pool.create' => l10n.actCreateStoragePool,
      'pool.replace' => l10n.actReplaceFaultyDrive,
      'pool.import_pool' => l10n.actImportExistingPool,
      'disk.wipe' => l10n.actWipeUnusedDrive,
      'app.create' => l10n.actInstallApp,
      'app.upgrade' || 'app.upgrade_summary' => l10n.actUpgradeApp,
      'app.start' => l10n.actStartApp,
      'app.stop' => l10n.actStopApp,
      'app.delete' => l10n.actDeleteApp,
      'catalog.sync' => l10n.actSyncOfficialCatalog,
      'cloudsync.sync' => l10n.actCloudSyncTask,
      'replication.run' => l10n.actZfsReplicationTask,
      'update.update' => l10n.actTruenasSystemUpdate,
      'config.save' => l10n.actExportConfigBackup,
      'config.upload' => l10n.actRestoreConfigBackup,
      'vm.start' => l10n.actStartVirtualMachine,
      'vm.stop' => l10n.actStopVirtualMachine,
      'core.bulk' => l10n.actBulkBackgroundOperation,
      _ => method.isNotEmpty ? method : l10n.actSystemJob,
    };
  }

  factory _ActivityJobRow.fromMap(Map<String, dynamic> map) {
    final progress = map['progress'];
    var pct = 0.0;
    var desc = '';
    if (progress is Map) {
      final p = progress['percent'];
      if (p is num) pct = p.toDouble();
      desc = (progress['description'] ?? '').toString();
    }
    return _ActivityJobRow(
      id: (map['id'] as num?)?.toInt() ?? 0,
      method: (map['method'] ?? '').toString(),
      state: (map['state'] ?? 'UNKNOWN').toString().toUpperCase(),
      percent: pct.clamp(0.0, 100.0),
      description: desc,
      abortable: map['abortable'] == true,
      error: map['error']?.toString(),
      rawMap: map,
    );
  }
}

/// Unified 2-Tab Activity Center (`告警 | 任务` / `Alerts | Jobs`) shared by
/// Mobile (single top-bar bell entry) and Desktop (dual triggers pre-focusing
/// the respective tab).
class GlobalActivityCenterSheet extends StatefulWidget {
  const GlobalActivityCenterSheet({
    super.key,
    this.initialTab = 0,
  });

  /// `0` = System Alerts, `1` = Background Jobs.
  final int initialTab;

  static Future<void> show(
    BuildContext context, {
    int initialTab = 0,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => GlobalActivityCenterSheet(initialTab: initialTab),
    );
  }

  @override
  State<GlobalActivityCenterSheet> createState() =>
      _GlobalActivityCenterSheetState();
}

class _GlobalActivityCenterSheetState extends State<GlobalActivityCenterSheet> {
  static int _alertNavNonce = 0;

  void _rebuild(VoidCallback fn) => setState(fn);

  late int _tab = widget.initialTab.clamp(0, 1);

  // Alerts state
  String _alertFilter = 'all';
  final Set<String> _dismissingIds = <String>{};
  bool _dismissingAll = false;
  bool _handlingNavigation = false;

  // Jobs state
  List<_ActivityJobRow> _jobs = const [];
  bool _loadingJobs = true;
  String? _jobsError;
  String _jobFilter = 'all'; // all, running, failed
  final Set<int> _expandedErrorJobIds = <int>{};
  final Set<int> _abortingJobIds = <int>{};
  Timer? _jobsPollTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_loadJobs());
  }

  @override
  void dispose() {
    _jobsPollTimer?.cancel();
    _jobsPollTimer = null;
    super.dispose();
  }

  void _scheduleJobsPollingIfNeeded() {
    _jobsPollTimer?.cancel();
    _jobsPollTimer = null;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    final hasRunning = _jobs.any((j) => j.isRunning);
    if (!hasRunning || !mounted) return;
    _jobsPollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      unawaited(_loadJobs(silent: true));
    });
  }

  Future<void> _loadJobs({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loadingJobs = true;
        _jobsError = null;
      });
    }
    try {
      final vm = context.read<DashboardViewModel>();
      final raw = await vm.fetchRecentJobs(limit: 25);
      final parsed = raw.map(_ActivityJobRow.fromMap).toList(growable: false);
      if (!mounted) return;
      setState(() {
        _jobs = parsed;
        _loadingJobs = false;
        _jobsError = null;
      });
      _scheduleJobsPollingIfNeeded();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _jobsError = AppLocalizations.of(context).formatUserError(e);
        _loadingJobs = false;
      });
    }
  }

  bool _isCritical(AlertDto a) {
    final l = a.level.toUpperCase();
    return l == 'CRITICAL' || l == 'ALERT' || l == 'ERROR' || l == 'EMERGENCY';
  }

  bool _isWarning(AlertDto a) => a.level.toUpperCase() == 'WARNING';

  Future<void> _dismissAlert(DashboardViewModel vm, AlertDto alert) async {
    if (!SessionAccessPolicy.of(context, listen: false)
        .canWrite(const ['alert.dismiss'])) {
      return;
    }
    setState(() => _dismissingIds.add(alert.uuid));
    try {
      await vm.dismissAlert(alert.uuid);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).localizeConnectionError(
                AppLocalizations.of(context).formatUserError(e),
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _dismissingIds.remove(alert.uuid));
    }
  }

  Future<void> _dismissAll(DashboardViewModel vm) async {
    if (!SessionAccessPolicy.of(context, listen: false)
        .canWrite(const ['alert.dismiss'])) {
      return;
    }
    setState(() => _dismissingAll = true);
    try {
      await vm.dismissAllAlerts();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).localizeConnectionError(
                AppLocalizations.of(context).formatUserError(e),
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _dismissingAll = false);
    }
  }

  Future<void> _confirmAbortJob(
    DashboardViewModel vm,
    _ActivityJobRow job,
  ) async {
    final abortDecision = SessionAccessPolicy.of(context, listen: false)
        .evaluateWrite(requiredMethods: const ['core.job_abort']);
    if (abortDecision.isLocked) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            abortDecision.localizedBannerMessage(AppLocalizations.of(context)),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final l10n = AppLocalizations.of(dialogCtx);
        final colors = dialogCtx.semanticColors;
        return AlertDialog(
          title: Text(l10n.actAbortJob((job.id).toString())),
          content: SingleChildScrollView(
            child: Text(
              l10n.actSendAbortSignalToTruenas(
                job.friendlyTitle(l10n),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(l10n.tofuCancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.criticalFill,
                foregroundColor: colors.onCriticalFill,
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(l10n.actAbortJobConfirm),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _abortingJobIds.add(job.id));
    try {
      await vm.abortJob(job.id);
      await _loadJobs(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).formatUserError(e)),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _abortingJobIds.remove(job.id));
    }
  }

  void _openAlertDestination(BuildContext context, AlertDestination dest) {
    if (_handlingNavigation) return;
    _handlingNavigation = true;
    switch (dest) {
      case SheetAlertDestination(kind: AlertDestinationKind.systemUpdate):
        final rootNav = Navigator.of(context, rootNavigator: true);
        final route = ModalRoute.of(context);
        Navigator.of(context).pop();
        unawaited(
          (route?.completed ?? Future<void>.value()).then((_) {
            if (rootNav.mounted) {
              unawaited(SystemUpdateStatusSheet.show(rootNav.context));
            }
          }),
        );
      case SheetAlertDestination():
        Navigator.of(context).pop();
      case RouteAlertDestination(:final route):
        final router = GoRouter.maybeOf(context);
        Navigator.of(context).pop();
        router?.go(route, extra: ++_alertNavNonce);
    }
  }

  String _formatAlertTime(DateTime? dt, ) {
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inMinutes < 1) return AppLocalizations.of(context).actJustNow;
    if (diff.inMinutes < 60) {
      return AppLocalizations.of(context).actMAgo((diff.inMinutes).toString());
    }
    if (diff.inHours < 24) {
      return AppLocalizations.of(context).actHAgo((diff.inHours).toString());
    }
    return AppLocalizations.of(context).actDAgo((diff.inDays).toString());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final alerts = vm.snapshot?.activeAlerts ?? const <AlertDto>[];
    final runningJobsCount = _jobs.where((j) => j.isRunning).length;
    final policy = SessionAccessPolicy.of(context);
    final canDismissAlerts = policy.canWrite(const ['alert.dismiss']);

    return PoolDeckSheetScaffold(
      icon: _tab == 0
          ? Icons.notifications_active_outlined
          : Icons.playlist_play_rounded,
      title: AppLocalizations.of(context).actActivityCenter,
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods:
          _tab == 0 ? const ['alert.dismiss'] : const ['core.job_abort'],
      subtitle: _tab == 0
          ? (AppLocalizations.of(context).actLiveTruenasSystemAlertsWith)
          : (AppLocalizations.of(context).actLiveProgressForScrubBackup),
      actions: [
        if (_tab == 0 && alerts.length > 1 && canDismissAlerts)
          TextButton(
            key: const Key('activity_dismiss_all_alerts_btn'),
            onPressed: _dismissingAll ? null : () => _dismissAll(vm),
            child: Text(AppLocalizations.of(context).actDismissAll),
          ),
        OutlinedButton.icon(
          key: _tab == 1
              ? const Key('global_jobs_refresh_btn')
              : const Key('global_alerts_refresh_btn'),
          onPressed: _tab == 0
              ? (vm.isLoading ? null : () => vm.refresh(forceRefresh: true))
              : (_loadingJobs ? null : _loadJobs),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(AppLocalizations.of(context).actRefresh),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).uiClose),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            key: const Key('activity_center_tab_switcher'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment<int>(
                value: 0,
                icon: const Icon(Icons.notifications_none_rounded, size: 16),
                label: Text(
                  AppLocalizations.of(context).actAlerts((alerts.length).toString()),
                ),
              ),
              ButtonSegment<int>(
                value: 1,
                icon: const Icon(Icons.playlist_play_rounded, size: 17),
                label: Text(
                  runningJobsCount > 0
                      ? (AppLocalizations.of(context).actJobsActive((runningJobsCount).toString()))
                      : (AppLocalizations.of(context).actJobs),
                ),
              ),
            ],
            selected: {_tab},
            onSelectionChanged: (s) {
              setState(() => _tab = s.first);
              if (s.first == 1) unawaited(_loadJobs());
            },
          ),
          const SizedBox(height: 12),
          if (_tab == 0)
            _buildAlertsTab(context, vm, alerts, theme, colors)
          else
            _buildJobsTab(context, vm, theme, colors),
        ],
      ),
    );
  }

}
