import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';

/// Streams a live TrueNAS background job progress modal until terminal state.
///
/// Accepts a lazy [startJob] factory invoked exactly once in [State.initState]
/// so dialog rebuilds (theme toggle, orientation change, font scaling) never
/// re-dispatch side-effecting RPCs.
class JobProgressDialog extends StatefulWidget {
  const JobProgressDialog({
    super.key,
    required this.title,
    required this.startJob,
  });

  final String title;
  final Stream<TrueNasJobProgress> Function() startJob;

  @override
  State<JobProgressDialog> createState() => _JobProgressDialogState();
}

class _JobProgressDialogState extends State<JobProgressDialog> {
  late final Stream<TrueNasJobProgress> _progressStream;

  @override
  void initState() {
    super.initState();
    _progressStream = widget.startJob();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final maxWidth =
        (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 420.0);

    return StreamBuilder<TrueNasJobProgress>(
      stream: _progressStream,
      builder: (context, snapshot) {
        final job = snapshot.data;
        final isInterrupted = snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError &&
            job?.isTerminal != true;
        final isDone = job?.isTerminal == true ||
            snapshot.hasError ||
            snapshot.connectionState == ConnectionState.done;
        final pct = (job?.percent ?? 0) / 100.0;

        final statusText = snapshot.hasError
            ? l10n.formatUserError(snapshot.error!)
            : isInterrupted
                ? l10n.jobProgressStreamInterrupted
                : (job != null
                    ? l10n.resolveJobProgressDescription(job)
                    : l10n.pdUiWaitingForTruenasMiddleware);

        return PopScope(
          canPop: isDone,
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
                    value: (isInterrupted || snapshot.hasError)
                        ? 1.0
                        : (job == null ? null : pct.clamp(0.0, 1.0)),
                  ),
                  const SizedBox(height: 12),
                  Text(statusText),
                  if (job != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${l10n.localizeJobState(job.state)} • ${job.percent.round()}%',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (isDone)
                FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pop(job?.isSuccess ?? false),
                  child: Text(l10n.pdUiOk),
                ),
            ],
          ),
        );
      },
    );
  }
}
