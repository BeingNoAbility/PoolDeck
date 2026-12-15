part of 'truenas_rpc_client.dart';

mixin _TrueNasRpcClientJobs on _TrueNasRpcClientBase {
  /// Invokes a long-running TrueNAS job method (returning a numeric Job ID)
  /// and streams live [TrueNasJobProgress] updates until completion.
  ///
  /// Subscribes to `core.get_jobs` *before* invoking [method] so fast jobs
  /// never drop terminal events, uses concurrency-guarded fallback polling,
  /// and immediately surfaces [TrueNasConnectionException] if the underlying
  /// WebSocket disconnects mid-job (preventing infinite hangs).
  Stream<TrueNasJobProgress> callJob(
    String method, [
    List<dynamic> params = const [],
    Duration pollInterval = const Duration(milliseconds: 1500),
    Duration? maxWait,
  ]) async* {
    assertMethodAllowed(method, params);
    final controller = StreamController<TrueNasJobProgress>();
    var finished = false;
    var pollInFlight = false;
    int? targetJobId;
    DateTime? lastPushAt;
    final bufferedEvents = <Map<String, dynamic>>[];
    Timer? pollTimer;
    Timer? maxWaitTimer;
    StreamSubscription<RpcConnectionState>? connSub;

    void failAndClose(Object error) {
      if (finished) return;
      finished = true;
      pollTimer?.cancel();
      maxWaitTimer?.cancel();
      if (!controller.isClosed) {
        if (controller.hasListener) {
          controller.addError(error);
        }
        unawaited(controller.close());
      }
    }

    void emitJobMap(Map<String, dynamic> map, {bool fromPush = false}) {
      if (finished) return;
      final jobId = targetJobId;
      if (jobId == null) {
        bufferedEvents.add(map);
        return;
      }
      final progress = TrueNasJobProgress.fromJson(map);
      if (progress.jobId != jobId) return;
      if (fromPush) lastPushAt = DateTime.now();
      if (!controller.isClosed) {
        controller.add(progress);
      }
      if (progress.isTerminal) {
        finished = true;
        pollTimer?.cancel();
        maxWaitTimer?.cancel();
        unawaited(controller.close());
      }
    }

    connSub = stateStream.listen((state) {
      if (state != RpcConnectionState.connected && !finished) {
        failAndClose(
          TrueNasConnectionException(
            'WebSocket disconnected while tracking TrueNAS job '
            '${targetJobId != null ? "#$targetJobId ($method)" : method}.',
          ),
        );
      }
    });

    final sub = subscribe('core.get_jobs');
    final eventSub = sub.listen(
      (event) {
        final fields = event['fields'];
        if (fields is Map<String, dynamic>) {
          emitJobMap(fields, fromPush: true);
        } else {
          emitJobMap(event, fromPush: true);
        }
      },
      onError: (Object e) {
        if (!isConnected && !finished) {
          failAndClose(
            TrueNasConnectionException(
              'Job subscription interrupted for $method: $e',
              cause: e,
            ),
          );
        }
      },
      onDone: () {
        if (!isConnected && !finished) {
          failAndClose(
            TrueNasConnectionException(
              'Job event stream closed before $method finished.',
            ),
          );
        }
      },
    );

    try {
      final rawJobId = await call(method, params);
      if (rawJobId is! num) {
        throw TrueNasConnectionException(
          'Expected numeric job ID from $method, received $rawJobId',
        );
      }
      targetJobId = rawJobId.toInt();

      // Replay any push events that arrived while awaiting the job ID.
      if (bufferedEvents.isNotEmpty) {
        final replay = List<Map<String, dynamic>>.from(bufferedEvents);
        bufferedEvents.clear();
        for (final m in replay) {
          emitJobMap(m, fromPush: true);
        }
      }

      if (!finished && !isConnected) {
        failAndClose(
          TrueNasConnectionException(
            'WebSocket disconnected before polling job #$targetJobId ($method).',
          ),
        );
      }

      if (maxWait != null && !finished) {
        maxWaitTimer = Timer(maxWait, () {
          failAndClose(
            TrueNasConnectionException(
              'Timed out after ${maxWait.inSeconds}s waiting for job #$targetJobId ($method).',
            ),
          );
        });
      }

      Future<void> pollOnce({bool isPeriodic = false}) async {
        if (finished || pollInFlight) return;
        if (!isConnected) {
          failAndClose(
            TrueNasConnectionException(
              'WebSocket disconnected while polling TrueNAS job #$targetJobId ($method).',
            ),
          );
          return;
        }
        if (isPeriodic &&
            lastPushAt != null &&
            DateTime.now().difference(lastPushAt!) < pollInterval) {
          return;
        }
        pollInFlight = true;
        try {
          final jobs = await call('core.get_jobs', [
            [
              ['id', '=', targetJobId],
            ],
          ]);
          if (jobs is List && jobs.isNotEmpty && jobs.first is Map) {
            emitJobMap(Map<String, dynamic>.from(jobs.first as Map));
          }
        } catch (e) {
          if (!finished && !controller.isClosed) {
            failAndClose(e);
          }
        } finally {
          pollInFlight = false;
        }
      }

      // Immediately query once in case the job already finished before subscribe.
      if (!finished) {
        unawaited(pollOnce());
        pollTimer = Timer.periodic(
          pollInterval,
          (_) => unawaited(pollOnce(isPeriodic: true)),
        );
      }

      await for (final progress in controller.stream) {
        yield progress;
      }
    } finally {
      finished = true;
      pollTimer?.cancel();
      maxWaitTimer?.cancel();
      await connSub.cancel();
      await eventSub.cancel();
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }

  /// Tracks an already-created TrueNAS job by [jobId] (e.g. returned from
  /// `core.download`, `POST /_upload`, or an RPC `@job` call), with full
  /// disconnect detection and optional [maxWait].
  Stream<TrueNasJobProgress> trackJobById(
    int jobId, {
    String methodLabel = 'job',
    Duration pollInterval = const Duration(milliseconds: 500),
    Duration? maxWait,
  }) async* {
    if (!isConnected) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }

    final controller = StreamController<TrueNasJobProgress>();
    var finished = false;
    var pollInFlight = false;
    DateTime? lastPushAt;
    Timer? pollTimer;
    Timer? maxWaitTimer;
    StreamSubscription<RpcConnectionState>? connSub;

    void failAndClose(Object error) {
      if (finished) return;
      finished = true;
      pollTimer?.cancel();
      maxWaitTimer?.cancel();
      if (!controller.isClosed) {
        if (controller.hasListener) {
          controller.addError(error);
        }
        unawaited(controller.close());
      }
    }

    void emitJobMap(Map<String, dynamic> map, {bool fromPush = false}) {
      if (finished) return;
      final progress = TrueNasJobProgress.fromJson(map);
      if (progress.jobId != jobId) return;
      if (fromPush) lastPushAt = DateTime.now();
      if (!controller.isClosed) {
        controller.add(progress);
      }
      if (progress.isTerminal) {
        finished = true;
        pollTimer?.cancel();
        maxWaitTimer?.cancel();
        unawaited(controller.close());
      }
    }

    connSub = stateStream.listen((state) {
      if (state != RpcConnectionState.connected && !finished) {
        failAndClose(
          TrueNasConnectionException(
            'WebSocket disconnected while tracking TrueNAS job #$jobId ($methodLabel).',
          ),
        );
      }
    });

    final sub = subscribe('core.get_jobs');
    final eventSub = sub.listen(
      (event) {
        final fields = event['fields'];
        if (fields is Map<String, dynamic>) {
          emitJobMap(fields, fromPush: true);
        } else {
          emitJobMap(event, fromPush: true);
        }
      },
      onError: (_) {
        if (!isConnected && !finished) {
          failAndClose(
            TrueNasConnectionException(
              'Job stream interrupted for #$jobId ($methodLabel).',
            ),
          );
        }
      },
    );

    try {
      if (maxWait != null) {
        maxWaitTimer = Timer(maxWait, () {
          failAndClose(
            TrueNasConnectionException(
              'Timed out after ${maxWait.inSeconds}s waiting for job #$jobId ($methodLabel).',
            ),
          );
        });
      }

      Future<void> pollOnce({bool isPeriodic = false}) async {
        if (finished || pollInFlight) return;
        if (!isConnected) {
          failAndClose(
            TrueNasConnectionException(
              'WebSocket disconnected while polling TrueNAS job #$jobId ($methodLabel).',
            ),
          );
          return;
        }
        if (isPeriodic &&
            lastPushAt != null &&
            DateTime.now().difference(lastPushAt!) < pollInterval) {
          return;
        }
        pollInFlight = true;
        try {
          final jobs = await call('core.get_jobs', [
            [
              ['id', '=', jobId],
            ],
          ]);
          if (jobs is List && jobs.isNotEmpty && jobs.first is Map) {
            emitJobMap(Map<String, dynamic>.from(jobs.first as Map));
          }
        } catch (e) {
          if (!finished && !controller.isClosed) {
            failAndClose(e);
          }
        } finally {
          pollInFlight = false;
        }
      }

      if (!finished) {
        unawaited(pollOnce());
        pollTimer = Timer.periodic(
          pollInterval,
          (_) => unawaited(pollOnce(isPeriodic: true)),
        );
      }

      await for (final progress in controller.stream) {
        yield progress;
      }
    } finally {
      finished = true;
      pollTimer?.cancel();
      maxWaitTimer?.cancel();
      await connSub.cancel();
      await eventSub.cancel();
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }

}
