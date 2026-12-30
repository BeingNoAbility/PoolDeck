import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/global_activity_center_sheet.dart';

/// Structured outcome popped by [JobProgressDialog].
enum JobDialogOutcome {
  completedSuccess,
  completedFailure,
  backgrounded,
  detachedUnknown,
}

/// Streams a live TrueNAS background job progress modal until terminal state
/// or user handoff to background.
///
/// Accepts a lazy [startJob] factory invoked exactly once in [State.initState]
/// so dialog rebuilds (theme toggle, orientation change, font scaling) never
/// re-dispatch side-effecting RPCs.
class JobProgressDialog extends StatefulWidget {
  const JobProgressDialog({
    super.key,
    required this.title,
    required this.startJob,
    this.backgroundUnlockDelay = const Duration(seconds: 8),
    this.onBackgrounded,
  });

  final String title;
  final Stream<TrueNasJobProgress> Function() startJob;

  /// Fallback delay before unlocking "Run in Background" even if TrueNAS
  /// middleware has not emitted a first frame yet.
  final Duration backgroundUnlockDelay;

  /// Optional callback fired right as the user moves the dialog to background.
  final VoidCallback? onBackgrounded;

  @override
  State<JobProgressDialog> createState() => _JobProgressDialogState();
}

class _JobProgressDialogState extends State<JobProgressDialog> {
  late final Stream<TrueNasJobProgress> _progressStream;
  Timer? _backgroundUnlockTimer;
  bool _fallbackBackgroundUnlocked = false;

  @override
  void initState() {
    super.initState();
    _progressStream = widget.startJob();
    _backgroundUnlockTimer = Timer(widget.backgroundUnlockDelay, () {
      if (mounted && !_fallbackBackgroundUnlocked) {
        setState(() => _fallbackBackgroundUnlocked = true);
      }
    });
  }

  @override
  void dispose() {
    _backgroundUnlockTimer?.cancel();
    super.dispose();
  }

  JobDialogOutcome _terminalOutcome(
    AsyncSnapshot<TrueNasJobProgress> snapshot,
  ) {
    if (snapshot.hasError) return JobDialogOutcome.completedFailure;
    final job = snapshot.data;
    if (job == null) return JobDialogOutcome.detachedUnknown;
    if (job.isSuccess) return JobDialogOutcome.completedSuccess;
    if (job.isFailed) return JobDialogOutcome.completedFailure;
    return JobDialogOutcome.detachedUnknown;
  }

  String _resolveErrorDetail(
    AppLocalizations l10n,
    AsyncSnapshot<TrueNasJobProgress> snapshot,
    TrueNasJobProgress? job,
  ) {
    if (snapshot.hasError) {
      return l10n.formatUserError(snapshot.error!);
    }
    final rawError = job?.error?.trim();
    if (rawError != null && rawError.isNotEmpty) {
      return l10n.formatUserError(rawError);
    }
    if (job != null) {
      final desc = l10n.resolveJobProgressDescription(job).trim();
      if (desc.isNotEmpty) return desc;
    }
    return l10n.jobProgressFailedGenericDetail;
  }

  Future<void> _copyErrorDetail(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    final screenWidth = MediaQuery.maybeSizeOf(context)?.width;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context).copiedToClipboard),
        behavior: SnackBarBehavior.floating,
        width: (screenWidth != null && screenWidth >= 720.0) ? 520.0 : null,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _openBackgroundJobsAndClose(
    BuildContext context,
    JobDialogOutcome outcome,
  ) {
    final rootNav = Navigator.of(context, rootNavigator: true);
    Navigator.of(context).pop(outcome);
    if (rootNav.mounted) {
      unawaited(GlobalActivityCenterSheet.show(rootNav.context, initialTab: 1));
    }
  }

  Widget _buildErrorBox(
    BuildContext context, {
    required AppLocalizations l10n,
    required PoolDeckSemanticColors colors,
    required String errorDetail,
  }) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('job_progress_error_box'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: colors.criticalContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.critical.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.error_outline_rounded,
              size: 18,
              color: colors.critical,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: SingleChildScrollView(
                child: SelectableText(
                  errorDetail,
                  key: const Key('job_progress_error_detail'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('job_progress_copy_error_btn'),
            tooltip: l10n.jobProgressCopyErrorDetail,
            icon: const Icon(Icons.copy_rounded, size: 17),
            visualDensity: VisualDensity.compact,
            onPressed: () => _copyErrorDetail(context, errorDetail),
          ),
        ],
      ),
    );
  }

  Widget _buildDetachedNotice(
    BuildContext context, {
    required AppLocalizations l10n,
    required PoolDeckSemanticColors colors,
  }) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('job_progress_detached_box'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.neutralBadgeContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: colors.neutralBadge,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.jobProgressDetachedNotice,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final maxWidth =
        (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 460.0);

    return StreamBuilder<TrueNasJobProgress>(
      stream: _progressStream,
      builder: (context, snapshot) {
        final job = snapshot.data;
        final isDetached = job?.isEvictedOrDetached == true;
        final isFailed = snapshot.hasError || job?.isFailed == true;
        final isInterrupted = snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError &&
            job?.isTerminal != true;
        final isDone = job?.isTerminal == true ||
            snapshot.hasError ||
            snapshot.connectionState == ConnectionState.done;
        final canBackground =
            !isDone && (job != null || _fallbackBackgroundUnlocked);
        final terminalOutcome = _terminalOutcome(snapshot);

        final double? indicatorValue;
        if (isFailed || isInterrupted || isDetached) {
          indicatorValue = 1.0;
        } else if (job?.isSuccess == true) {
          indicatorValue = 1.0;
        } else if (job == null || job.percent <= 0) {
          indicatorValue = null;
        } else {
          indicatorValue = (job.percent / 100.0).clamp(0.0, 1.0);
        }

        final Color? indicatorColor = isFailed
            ? colors.critical
            : (job?.isSuccess == true
                ? colors.healthy
                : (isInterrupted
                    ? colors.attention
                    : (isDetached ? colors.neutralBadge : null)));

        final statusText = isInterrupted
            ? l10n.jobProgressStreamInterrupted
            : (job != null
                ? l10n.resolveJobProgressDescription(job)
                : l10n.pdUiWaitingForTruenasMiddleware);

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            if (isDone) {
              Navigator.of(context).pop(terminalOutcome);
            } else if (canBackground) {
              widget.onBackgrounded?.call();
              Navigator.of(context).pop(JobDialogOutcome.backgrounded);
            }
          },
          child: AlertDialog(
            scrollable: true,
            title: Text(widget.title),
            content: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: indicatorValue,
                    color: indicatorColor,
                    backgroundColor:
                        isFailed ? colors.criticalContainer : null,
                  ),
                  const SizedBox(height: 12),
                  if (isFailed)
                    _buildErrorBox(
                      context,
                      l10n: l10n,
                      colors: colors,
                      errorDetail: _resolveErrorDetail(l10n, snapshot, job),
                    )
                  else if (isDetached)
                    _buildDetachedNotice(context, l10n: l10n, colors: colors)
                  else if (statusText.isNotEmpty)
                    Text(statusText),
                  if (job != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      isDetached
                          ? l10n.localizeJobState(job.state)
                          : '${l10n.localizeJobState(job.state)} • ${job.percent.round()}%',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: isFailed ? colors.critical : null,
                            fontWeight: isFailed ? FontWeight.w600 : null,
                          ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (canBackground)
                TextButton(
                  key: const Key('job_progress_run_in_background_btn'),
                  onPressed: () {
                    widget.onBackgrounded?.call();
                    Navigator.of(context).pop(JobDialogOutcome.backgrounded);
                  },
                  child: Text(l10n.jobProgressRunInBackground),
                ),
              if (isDone && (isFailed || isDetached || isInterrupted))
                OutlinedButton(
                  key: const Key('job_progress_view_jobs_btn'),
                  onPressed: () =>
                      _openBackgroundJobsAndClose(context, terminalOutcome),
                  child: Text(l10n.jobProgressViewBackgroundJobs),
                ),
              if (isDone)
                FilledButton(
                  key: const Key('job_progress_ok_btn'),
                  onPressed: () => Navigator.of(context).pop(terminalOutcome),
                  child: Text(l10n.pdUiOk),
                ),
            ],
          ),
        );
      },
    );
  }
}
