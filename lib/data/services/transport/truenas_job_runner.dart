import 'dart:async';
import 'dart:developer' as developer;

import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

/// Unified TrueNAS asynchronous `@job` execution engine replacing all
/// copy-pasted 30-second polling loops across repositories.
///
/// Explicitly separates:
/// 1. [awaitShortJob] — short-lived jobs (e.g. `mail.send`, `certificate.create`,
///    `pool.dataset.unlock`, `vm.stop`) that should wait for terminal completion
///    with disconnect detection and an explicit reasonable timeout.
/// 2. [dispatchBackgroundJob] — long-running server jobs (e.g. `cloudsync.sync`,
///    `replication.run`, `rsynctask.run`, `boot.scrub`, `pool.attach`) that may
///    run for minutes or hours; observes an [initialGrace] window so instant
///    failures still surface synchronously, then returns the `jobId` cleanly
///    without throwing a bogus 30s timeout while TrueNAS continues working.
/// 3. [awaitJobById] — tracks an already-spawned job ID (e.g. `config.save`,
///    `filesystem.put`, `config.upload`) with optional expected-reboot handling.
class TrueNasJobRunner {
  const TrueNasJobRunner(this.rpcClient);

  final TrueNasRpcClient rpcClient;

  /// Invokes [method] and, if TrueNAS returns a numeric `@job` ID, waits until
  /// terminal completion via disconnect-aware push + fallback polling.
  Future<dynamic> awaitShortJob(
    String method, [
    List<dynamic> params = const [],
    Duration timeout = const Duration(seconds: 90),
    Duration pollInterval = const Duration(milliseconds: 800),
    bool allowDisconnectAsReboot = false,
  ]) async {
    final dynamic raw;
    try {
      raw = await rpcClient.call(method, params);
    } on TrueNasConnectionException {
      if (allowDisconnectAsReboot) return null;
      rethrow;
    }
    if (raw is! num) return raw;
    return awaitJobById(
      raw.toInt(),
      methodLabel: method,
      timeout: timeout,
      pollInterval: pollInterval,
      allowDisconnectAsReboot: allowDisconnectAsReboot,
    );
  }

  /// Tracks an already-created TrueNAS job [jobId] until terminal state.
  ///
  /// When [allowDisconnectAsReboot] is `true` (used by `config.upload`), a
  /// WebSocket disconnect while awaiting completion is treated as the expected
  /// TrueNAS system reboot rather than an upload failure.
  Future<dynamic> awaitJobById(
    int jobId, {
    required String methodLabel,
    Duration timeout = const Duration(seconds: 90),
    Duration pollInterval = const Duration(milliseconds: 800),
    bool allowDisconnectAsReboot = false,
  }) async {
    TrueNasJobProgress? last;
    try {
      await for (final progress in rpcClient.trackJobById(
        jobId,
        methodLabel: methodLabel,
        pollInterval: pollInterval,
        maxWait: timeout,
      )) {
        last = progress;
        if (progress.isSuccess) return progress.result;
        if (progress.isFailed) {
          throw TrueNasJobFailedException(
            progress.error ?? 'Job $methodLabel (#$jobId) ${progress.state}',
            jobId: jobId,
            method: methodLabel,
            state: progress.state,
          );
        }
      }
    } on TrueNasConnectionException {
      if (allowDisconnectAsReboot) {
        return null;
      }
      rethrow;
    }
    if (last != null && last.isSuccess) return last.result;
    return null;
  }

  /// Dispatches a potentially long-running TrueNAS `@job` (`cloudsync.sync`,
  /// `replication.run`, `boot.scrub`, `pool.attach`, `cronjob.run`, etc.).
  ///
  /// Waits up to [initialGrace] so immediate server-side errors surface right
  /// away (and instant Demo/fast jobs finish inline). If the job is still
  /// legitimately `RUNNING`/`WAITING` after [initialGrace], returns its
  /// numeric `jobId` cleanly without falsely failing with a timeout.
  Future<int?> dispatchBackgroundJob(
    String method, [
    List<dynamic> params = const [],
    Duration initialGrace = const Duration(milliseconds: 600),
  ]) async {
    final raw = await rpcClient.call(method, params);
    if (raw is! num) return null;
    final jobId = raw.toInt();

    final completer = Completer<int?>();
    StreamSubscription<TrueNasJobProgress>? sub;
    Timer? graceTimer;

    var settling = false;

    Future<void> finishOk() async {
      if (settling || completer.isCompleted) return;
      settling = true;
      graceTimer?.cancel();
      try {
        await sub?.cancel();
      } catch (e) {
        developer.log(
          'Job subscription cancel error on finishOk.',
          name: 'pooldeck.job_runner',
          error: e,
        );
      }
      if (!completer.isCompleted) {
        completer.complete(jobId);
      }
    }

    Future<void> finishErr(Object e) async {
      if (settling || completer.isCompleted) return;
      settling = true;
      graceTimer?.cancel();
      try {
        await sub?.cancel();
      } catch (e) {
        developer.log(
          'Job subscription cancel error on finishOk.',
          name: 'pooldeck.job_runner',
          error: e,
        );
      }
      if (!completer.isCompleted) {
        completer.completeError(e);
      }
    }

    graceTimer = Timer(initialGrace, () => unawaited(finishOk()));

    sub = rpcClient
        .trackJobById(
          jobId,
          methodLabel: method,
          pollInterval: const Duration(milliseconds: 250),
        )
        .listen(
          (progress) {
            if (progress.isSuccess) {
              unawaited(finishOk());
            } else if (progress.isFailed) {
              unawaited(
                finishErr(
                  TrueNasJobFailedException(
                    progress.error ??
                        'Job $method (#$jobId) ${progress.state}',
                    jobId: jobId,
                    method: method,
                    state: progress.state,
                  ),
                ),
              );
            }
          },
          onError: (Object e) => unawaited(finishErr(e)),
          onDone: () => unawaited(finishOk()),
        );

    return completer.future;
  }
}
