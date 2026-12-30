import 'dart:async';

import 'package:pooldeck/domain/models/transport_models.dart';

/// Tracks session-scoped multi-step client `async*` workflows that the user
/// moved to the background via [JobProgressDialog]'s "Run in Background"
/// escape hatch.
///
/// Guarantees:
/// 1. Broadcast-relayed single subscription keeps client `async*` steps and
///    post-success hooks (e.g. `saveSyncthingApiKey`, `loadOfficialCatalog`)
///    running cleanly after the progress modal closes.
/// 2. Session-epoch isolation: [cancelAll] immediately increments
///    [sessionEpoch], cancels every detached subscription, and releases its
///    deduplication key so Server A steps or completion toasts can NEVER leak
///    across disconnect, server switch, read-only transition, or disposal.
class PoolDeckDetachedJobTracker {
  PoolDeckDetachedJobTracker({required Set<String> inFlightStore})
      : _inFlight = inFlightStore;

  final Set<String> _inFlight;
  final Set<DetachableJobBridge> _detached = <DetachableJobBridge>{};
  int _sessionEpoch = 0;

  int get sessionEpoch => _sessionEpoch;
  int get activeCount => _detached.length;

  /// Creates a lazy broadcast-relay bridge for a detachable multi-step `async*`
  /// workflow. The underlying `startJob()` stream starts ONLY when
  /// [JobProgressDialog]'s `StreamBuilder` attaches, and survives dialog
  /// disposal if adopted via [adoptIfRunning] before completion.
  DetachableJobBridge createBridge({
    required String opKey,
    required Stream<TrueNasJobProgress> Function() startJob,
    required void Function(
      TrueNasJobProgress? lastProgress,
      Object? streamError,
    ) onDetachedCompleted,
  }) {
    late final DetachableJobBridge bridge;
    bridge = DetachableJobBridge(
      opKey: opKey,
      startJob: startJob,
      onDetachedFinished: (lastProgress, streamError) {
        _detached.remove(bridge);
        _inFlight.remove(bridge.opKey);
        onDetachedCompleted(lastProgress, streamError);
      },
    );
    return bridge;
  }

  /// Registers [bridge] into active detached tracking if its stream is still
  /// running and the session epoch has not changed since launch. Returns `true`
  /// when ownership of `bridge.opKey` in `_inFlight` was handed off.
  bool adoptIfRunning({
    required DetachableJobBridge bridge,
    required int epochAtStart,
  }) {
    if (bridge.isDone ||
        !bridge.hasActiveSubscription ||
        _sessionEpoch != epochAtStart) {
      return false;
    }
    _detached.add(bridge);
    bridge.markDetached();
    return true;
  }

  /// Immediately cancels every detached workflow, increments [sessionEpoch],
  /// and releases all held `_inFlight` deduplication keys.
  void cancelAll() {
    _sessionEpoch++;
    final snapshot = _detached.toList(growable: false);
    _detached.clear();
    for (final bridge in snapshot) {
      _inFlight.remove(bridge.opKey);
      bridge.dispose();
    }
  }
}

class DetachableJobBridge {
  DetachableJobBridge({
    required this.opKey,
    required this.startJob,
    required this.onDetachedFinished,
  }) {
    _relay = StreamController<TrueNasJobProgress>.broadcast(
      onListen: _ensureStarted,
    );
  }

  final String opKey;
  final Stream<TrueNasJobProgress> Function() startJob;
  final void Function(
    TrueNasJobProgress? lastProgress,
    Object? streamError,
  ) onDetachedFinished;

  late final StreamController<TrueNasJobProgress> _relay;
  StreamSubscription<TrueNasJobProgress>? _ownerSub;
  bool _started = false;
  bool _detached = false;
  bool isDone = false;
  bool _notified = false;
  TrueNasJobProgress? _lastProgress;
  Object? _streamError;

  bool get hasActiveSubscription => _ownerSub != null;

  Stream<TrueNasJobProgress> attach() => _relay.stream;

  void _ensureStarted() {
    if (_started) return;
    _started = true;
    try {
      _ownerSub = startJob().listen(
        (progress) {
          _lastProgress = progress;
          if (!_relay.isClosed) _relay.add(progress);
        },
        onError: (Object err, StackTrace st) {
          _streamError = err;
          isDone = true;
          if (!_relay.isClosed) _relay.addError(err, st);
          _maybeNotifyDetached();
        },
        onDone: () {
          isDone = true;
          if (!_relay.isClosed) unawaited(_relay.close());
          _maybeNotifyDetached();
        },
      );
    } catch (err, st) {
      _streamError = err;
      isDone = true;
      if (!_relay.isClosed) {
        _relay.addError(err, st);
        unawaited(_relay.close());
      }
      _maybeNotifyDetached();
    }
  }

  void markDetached() {
    _detached = true;
    if (isDone) _maybeNotifyDetached();
  }

  void _maybeNotifyDetached() {
    if (!_detached || _notified) return;
    _notified = true;
    if (!_relay.isClosed) unawaited(_relay.close());
    onDetachedFinished(_lastProgress, _streamError);
  }

  void dispose() {
    _detached = false;
    unawaited(_ownerSub?.cancel());
    _ownerSub = null;
    if (!_relay.isClosed) unawaited(_relay.close());
  }
}
