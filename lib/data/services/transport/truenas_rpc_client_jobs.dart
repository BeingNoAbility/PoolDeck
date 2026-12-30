import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:pooldeck/data/services/transport/json_rpc_models.dart';

/// Standalone collaborator tracking long-running TrueNAS background jobs
/// (`callJob` and `trackJobById`) via pre-subscribed `core.get_jobs` push
/// updates, concurrency-guarded fallback polling, single-flight deduplication,
/// transient-job eviction termination, and instant disconnect propagation.
class TrueNasRpcJobTracker {
  TrueNasRpcJobTracker({
    required this.assertMethodAllowed,
    required this.isConnected,
    required this.stateStream,
    required this.call,
    required this.subscribe,
    this.ensureSubscribed,
    this.subscribeReadyTimeout = const Duration(milliseconds: 1500),
  });

  final void Function(String method, List<dynamic> params) assertMethodAllowed;
  final bool Function() isConnected;
  final Stream<RpcConnectionState> Function() stateStream;
  final Future<dynamic> Function(String method, [List<dynamic> params]) call;
  final Stream<Map<String, dynamic>> Function(String eventName) subscribe;
  final Future<void> Function(String eventName)? ensureSubscribed;
  final Duration subscribeReadyTimeout;

  final Set<String> _activeSingleFlightJobs = {};

  static const int _maxConsecutiveMissingPolls = 3;

  static const Set<String> _singleFlightJobMethods = {
    'disk.wipe',
    'pool.create',
    'pool.export',
    'pool.replace',
    'pool.scrub',
    'update.update',
    'update.run',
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
  }) {
    final session = _JobStreamSession(
      tracker: this,
      methodLabel: methodLabel,
      pollInterval: pollInterval,
      maxWait: maxWait,
      initialJobId: initialJobId,
      resolveJobId: resolveJobId,
    );
    return session.run();
  }

  Future<void> _waitForJobSubscriptionReady() async {
    final waiter = ensureSubscribed;
    if (waiter == null || !isConnected()) return;
    try {
      await waiter('core.get_jobs').timeout(
        subscribeReadyTimeout,
        onTimeout: () {},
      );
    } catch (e) {
      developer.log(
        'core.subscribe(core.get_jobs) readiness wait failed; falling back to polling.',
        name: 'pooldeck.job_tracker',
        error: e,
      );
    }
  }

  /// Extracts a valid job payload map from a `core.get_jobs` push frame.
  ///
  /// Explicitly drops `msg == 'removed'` frames and wrapper maps lacking a
  /// non-empty `state` field so evicted/transient updates are NEVER coerced
  /// into a bogus `RUNNING • 0%` progress frame.
  static Map<String, dynamic>? _extractValidJobMap(Map<String, dynamic> event) {
    final msg = event['msg']?.toString().trim().toLowerCase();
    if (msg == 'removed') return null;

    final rawFields = event['fields'];
    final Map<String, dynamic>? candidate;
    if (rawFields is Map) {
      candidate = Map<String, dynamic>.from(rawFields);
      if (candidate['id'] == null && event['id'] is num) {
        candidate['id'] = event['id'];
      }
    } else if (!event.containsKey('msg') && !event.containsKey('collection')) {
      candidate = event;
    } else {
      candidate = null;
    }

    if (candidate == null) return null;
    final state = candidate['state'];
    if (state is! String || state.trim().isEmpty) return null;
    return candidate;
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
          final validMap = _extractValidJobMap(event);
          if (validMap != null) onMap(validMap);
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

class _JobStreamSession {
  _JobStreamSession({
    required this.tracker,
    required this.methodLabel,
    required this.pollInterval,
    required this.maxWait,
    this.initialJobId,
    this.resolveJobId,
  }) : targetJobId = initialJobId;

  final TrueNasRpcJobTracker tracker;
  final String methodLabel;
  final Duration pollInterval;
  final Duration? maxWait;
  final int? initialJobId;
  final Future<int> Function()? resolveJobId;

  final StreamController<TrueNasJobProgress> controller =
      StreamController<TrueNasJobProgress>();
  final List<Map<String, dynamic>> _bufferedEvents = <Map<String, dynamic>>[];

  bool _finished = false;
  bool _pollInFlight = false;
  int _consecutiveMisses = 0;
  int? targetJobId;
  TrueNasJobProgress? _lastProgress;
  DateTime? _lastPushAt;
  Timer? _pollTimer;
  Timer? _maxWaitTimer;

  String _jobTag() =>
      targetJobId != null ? '#$targetJobId ($methodLabel)' : methodLabel;

  void _stopTimers() {
    _pollTimer?.cancel();
    _maxWaitTimer?.cancel();
  }

  void _failAndClose(Object error) {
    if (_finished) return;
    _finished = true;
    _stopTimers();
      if (!controller.isClosed) {
        // Single-subscription StreamController buffers errors until `await for`
        // attaches; NEVER drop errors when `!controller.hasListener`.
        controller.addError(error);
        unawaited(controller.close());
      }
  }

  void _finishDetached() {
    if (_finished) return;
    _finished = true;
    _stopTimers();
    if (!controller.isClosed) {
      controller.add(
        TrueNasJobProgress(
          jobId: targetJobId ?? 0,
          method: methodLabel,
          state: TrueNasJobProgress.detachedState,
          percent: _lastProgress?.percent ?? 0,
        ),
      );
      unawaited(controller.close());
    }
  }

  void _emitJobMap(Map<String, dynamic> map, {bool fromPush = false}) {
    if (_finished) return;
    final rawState = map['state'];
    if (rawState is! String || rawState.trim().isEmpty) return;
    final jobId = targetJobId;
    if (jobId == null) {
      _bufferedEvents.add(map);
      return;
    }
    final progress = TrueNasJobProgress.fromJson(map);
    if (progress.jobId != jobId) return;
    _consecutiveMisses = 0;
    _lastProgress = progress;
    if (fromPush) _lastPushAt = DateTime.now();
    if (!controller.isClosed) controller.add(progress);
    if (progress.isTerminal) {
      _finished = true;
      _stopTimers();
      unawaited(controller.close());
    }
  }

  Future<void> _pollOnce({bool isPeriodic = false}) async {
    if (_finished || _pollInFlight) return;
    if (!tracker.isConnected()) {
      _failAndClose(TrueNasConnectionException(
        'WebSocket disconnected while polling TrueNAS job ${_jobTag()}.',
      ));
      return;
    }
    if (isPeriodic &&
        _lastPushAt != null &&
        DateTime.now().difference(_lastPushAt!) < pollInterval) {
      return;
    }
    _pollInFlight = true;
    try {
      final jobMap = await tracker._fetchSingleJob(targetJobId);
      if (jobMap != null) {
        _consecutiveMisses = 0;
        _emitJobMap(jobMap);
      } else if (!_finished && targetJobId != null) {
        _consecutiveMisses++;
        if (_consecutiveMisses >=
            TrueNasRpcJobTracker._maxConsecutiveMissingPolls) {
          _finishDetached();
        }
      }
    } catch (e) {
      if (!_finished && !controller.isClosed) _failAndClose(e);
    } finally {
      _pollInFlight = false;
    }
  }

  Stream<TrueNasJobProgress> run() async* {
    final connSub = tracker._listenDisconnect(
      isFinished: () => _finished,
      jobTag: _jobTag,
      failAndClose: _failAndClose,
    );
    final eventSub = tracker._listenJobUpdates(
      onMap: (map) => _emitJobMap(map, fromPush: true),
      isFinished: () => _finished,
      jobTag: _jobTag,
      failAndClose: _failAndClose,
    );

    try {
      if (targetJobId == null && resolveJobId != null) {
        await tracker._waitForJobSubscriptionReady();
        targetJobId = await resolveJobId!();
        for (final m in List<Map<String, dynamic>>.from(_bufferedEvents)) {
          _emitJobMap(m, fromPush: true);
        }
        _bufferedEvents.clear();
      }
      if (!_finished && !tracker.isConnected()) {
        _failAndClose(TrueNasConnectionException(
          'WebSocket disconnected before polling job ${_jobTag()}.',
        ));
      }
      if (maxWait != null && !_finished) {
        _maxWaitTimer = Timer(maxWait!, () {
          _failAndClose(TrueNasConnectionException(
            'Timed out after ${maxWait!.inSeconds}s waiting for job ${_jobTag()}.',
          ));
        });
      }
      if (!_finished) {
        unawaited(_pollOnce());
        _pollTimer = Timer.periodic(
          pollInterval,
          (_) => unawaited(_pollOnce(isPeriodic: true)),
        );
      }
      await for (final progress in controller.stream) {
        yield progress;
      }
    } finally {
      _finished = true;
      _stopTimers();
      await connSub.cancel();
      await eventSub.cancel();
      if (!controller.isClosed) await controller.close();
    }
  }
}
