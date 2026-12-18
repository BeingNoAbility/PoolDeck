import 'dart:async';
import 'dart:convert';

import 'package:pooldeck/data/services/transport/json_rpc_models.dart';

/// Standalone collaborator tracking long-running TrueNAS background jobs
/// (`callJob` and `trackJobById`) via pre-subscribed `core.get_jobs` push
/// updates, concurrency-guarded fallback polling, single-flight deduplication,
/// and instant disconnect failure propagation.
class TrueNasRpcJobTracker {
  TrueNasRpcJobTracker({
    required this.assertMethodAllowed,
    required this.isConnected,
    required this.stateStream,
    required this.call,
    required this.subscribe,
  });

  final void Function(String method, List<dynamic> params) assertMethodAllowed;
  final bool Function() isConnected;
  final Stream<RpcConnectionState> Function() stateStream;
  final Future<dynamic> Function(String method, [List<dynamic> params]) call;
  final Stream<Map<String, dynamic>> Function(String eventName) subscribe;

  final Set<String> _activeSingleFlightJobs = {};

  static const Set<String> _singleFlightJobMethods = {
    'disk.wipe',
    'pool.create',
    'pool.export',
    'pool.replace',
    'pool.scrub',
    'update.update',
    'app.create',
    'app.delete',
    'app.upgrade',
    'app.rollback',
  };

  /// Invokes a long-running TrueNAS job method (returning a numeric Job ID)
  /// and streams live [TrueNasJobProgress] updates until completion.
  Stream<TrueNasJobProgress> callJob(
    String method, [
    List<dynamic> params = const [],
    Duration pollInterval = const Duration(milliseconds: 1500),
    Duration? maxWait,
  ]) async* {
    assertMethodAllowed(method, params);
    final singleFlightKey = _singleFlightJobMethods.contains(method)
        ? '$method:${jsonEncode(params)}'
        : null;
    if (singleFlightKey != null &&
        !_activeSingleFlightJobs.add(singleFlightKey)) {
      throw TrueNasConnectionException(
        'A duplicate "$method" job with identical parameters is already running.',
      );
    }
    try {
      yield* _trackJobStream(
        methodLabel: method,
        pollInterval: pollInterval,
        maxWait: maxWait,
        resolveJobId: () async {
          final rawJobId = await call(method, params);
          if (rawJobId is! num) {
            throw TrueNasConnectionException(
              'Expected numeric job ID from $method, received $rawJobId',
            );
          }
          return rawJobId.toInt();
        },
      );
    } finally {
      if (singleFlightKey != null) {
        _activeSingleFlightJobs.remove(singleFlightKey);
      }
    }
  }

  /// Tracks an already-created TrueNAS job by [jobId] (e.g. returned from
  /// `core.download`, `POST /_upload`, or an RPC `@job` call).
  Stream<TrueNasJobProgress> trackJobById(
    int jobId, {
    String methodLabel = 'job',
    Duration pollInterval = const Duration(milliseconds: 500),
    Duration? maxWait,
  }) async* {
    if (!isConnected()) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    yield* _trackJobStream(
      methodLabel: methodLabel,
      pollInterval: pollInterval,
      maxWait: maxWait,
      initialJobId: jobId,
    );
  }

  Stream<TrueNasJobProgress> _trackJobStream({
    required String methodLabel,
    required Duration pollInterval,
    required Duration? maxWait,
    int? initialJobId,
    Future<int> Function()? resolveJobId,
  }) async* {
    final controller = StreamController<TrueNasJobProgress>();
    var finished = false;
    var pollInFlight = false;
    int? targetJobId = initialJobId;
    DateTime? lastPushAt;
    final bufferedEvents = <Map<String, dynamic>>[];
    Timer? pollTimer;
    Timer? maxWaitTimer;

    void failAndClose(Object error) {
      if (finished) return;
      finished = true;
      pollTimer?.cancel();
      maxWaitTimer?.cancel();
      if (!controller.isClosed) {
        // Single-subscription StreamController buffers errors until `await for`
        // attaches; NEVER drop errors when `!controller.hasListener`.
        controller.addError(error);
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
      if (!controller.isClosed) controller.add(progress);
      if (progress.isTerminal) {
        finished = true;
        pollTimer?.cancel();
        maxWaitTimer?.cancel();
        unawaited(controller.close());
      }
    }

    String jobTag() =>
        targetJobId != null ? '#$targetJobId ($methodLabel)' : methodLabel;

    final connSub = _listenDisconnect(
      isFinished: () => finished,
      jobTag: jobTag,
      failAndClose: failAndClose,
    );
    final eventSub = _listenJobUpdates(
      onMap: (map) => emitJobMap(map, fromPush: true),
      isFinished: () => finished,
      jobTag: jobTag,
      failAndClose: failAndClose,
    );

    Future<void> pollOnce({bool isPeriodic = false}) async {
      if (finished || pollInFlight) return;
      if (!isConnected()) {
        failAndClose(TrueNasConnectionException(
          'WebSocket disconnected while polling TrueNAS job ${jobTag()}.',
        ));
        return;
      }
      if (isPeriodic &&
          lastPushAt != null &&
          DateTime.now().difference(lastPushAt!) < pollInterval) {
        return;
      }
      pollInFlight = true;
      try {
        final jobMap = await _fetchSingleJob(targetJobId);
        if (jobMap != null) emitJobMap(jobMap);
      } catch (e) {
        if (!finished && !controller.isClosed) failAndClose(e);
      } finally {
        pollInFlight = false;
      }
    }

    try {
      if (targetJobId == null && resolveJobId != null) {
        targetJobId = await resolveJobId();
        for (final m in List<Map<String, dynamic>>.from(bufferedEvents)) {
          emitJobMap(m, fromPush: true);
        }
        bufferedEvents.clear();
      }
      if (!finished && !isConnected()) {
        failAndClose(TrueNasConnectionException(
          'WebSocket disconnected before polling job ${jobTag()}.',
        ));
      }
      if (maxWait != null && !finished) {
        maxWaitTimer = Timer(maxWait, () {
          failAndClose(TrueNasConnectionException(
            'Timed out after ${maxWait.inSeconds}s waiting for job ${jobTag()}.',
          ));
        });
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
      if (!controller.isClosed) await controller.close();
    }
  }

  StreamSubscription<RpcConnectionState> _listenDisconnect({
    required bool Function() isFinished,
    required String Function() jobTag,
    required void Function(Object error) failAndClose,
  }) =>
      stateStream().listen((state) {
        if (state != RpcConnectionState.connected && !isFinished()) {
          failAndClose(TrueNasConnectionException(
            'WebSocket disconnected while tracking TrueNAS job ${jobTag()}.',
          ));
        }
      });

  StreamSubscription<Map<String, dynamic>> _listenJobUpdates({
    required void Function(Map<String, dynamic> map) onMap,
    required bool Function() isFinished,
    required String Function() jobTag,
    required void Function(Object error) failAndClose,
  }) =>
      subscribe('core.get_jobs').listen(
        (event) {
          final fields = event['fields'];
          onMap(fields is Map<String, dynamic> ? fields : event);
        },
        onError: (Object e) {
          if (!isConnected() && !isFinished()) {
            failAndClose(TrueNasConnectionException(
              'Job subscription interrupted for ${jobTag()}: $e',
              cause: e,
            ));
          }
        },
        onDone: () {
          if (!isConnected() && !isFinished()) {
            failAndClose(TrueNasConnectionException(
              'Job event stream closed before ${jobTag()} finished.',
            ));
          }
        },
      );

  Future<Map<String, dynamic>?> _fetchSingleJob(int? jobId) async {
    final jobs = await call('core.get_jobs', [
      [
        ['id', '=', jobId],
      ],
    ]);
    if (jobs is List && jobs.isNotEmpty && jobs.first is Map) {
      return Map<String, dynamic>.from(jobs.first as Map);
    }
    return null;
  }
}
