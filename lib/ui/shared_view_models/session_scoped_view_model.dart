import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/domain/models/transport_models.dart';

export 'package:pooldeck/domain/models/transport_models.dart'
    show unwrapPoolDeckErrorMessage;

/// Dispose-safe notification guard shared by all PoolDeck [ChangeNotifier]s
/// (both global notifiers like `ConnectionViewModel`/`AppPreferencesViewModel`
/// and session-scoped domain ViewModels).
mixin SafeChangeNotifier on ChangeNotifier {
  bool _disposed = false;

  bool get isDisposed => _disposed;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  /// Notifies active listeners only when this notifier has not been disposed.
  void safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @mustCallSuper
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Unified base class for all 9 session-scoped PoolDeck ViewModels.
///
/// Enforces single-source lifecycle & cross-server isolation invariants:
/// - Every `clear()` atomically advances [sessionGeneration], resets shared
///   busy/load/error flags, invokes [onClearState], and notifies listeners once.
/// - [runGuarded], [runSingleLoad], [runMutation], and [runBusy] capture
///   [sessionGeneration] synchronously BEFORE the first `await`, guaranteeing
///   slow in-flight RPCs from Server A can never pollute Server B or notify
///   after disposal.
abstract class SessionScopedViewModel extends ChangeNotifier
    with SafeChangeNotifier {
  int _sessionGeneration = 0;
  bool _busy = false;
  bool _loading = false;
  bool _loaded = false;
  String? _loadError;
  String? _lastActionError;

  int get sessionGeneration => _sessionGeneration;
  bool get isBusy => _busy;
  bool get loading => _loading;
  bool get loaded => _loaded;
  String? get loadError => _loadError;
  String? get lastActionError => _lastActionError;

  @protected
  set lastActionError(String? value) => _lastActionError = value;

  bool isCurrentGeneration(int gen) => !isDisposed && gen == _sessionGeneration;

  void advanceSessionGeneration() {
    _sessionGeneration++;
  }

  /// Refreshes UI controls bound to session capabilities or read-only lock
  /// state without wiping cached domain data.
  void notifySessionChanged() => safeNotifyListeners();

  /// Subclasses reset domain-specific cached collections, flags, and timers.
  @protected
  void onClearState() {}

  /// Invalidates all in-flight RPCs for the previous server session and wipes
  /// cached state cleanly.
  void clear() {
    _sessionGeneration++;
    _busy = false;
    _loading = false;
    _loaded = false;
    _loadError = null;
    _lastActionError = null;
    onClearState();
    safeNotifyListeners();
  }

  /// Executes [task] bound to [expectedGeneration] (or the current
  /// [sessionGeneration] captured synchronously before the first `await`).
  /// Invokes [onData] / [onError] / [onFinally] ONLY if the generation is still
  /// current and the notifier has not been disposed.
  Future<T?> runGuarded<T>(
    Future<T> Function() task, {
    int? expectedGeneration,
    void Function(T data)? onData,
    void Function(Object error)? onError,
    VoidCallback? onFinally,
  }) async {
    final gen = expectedGeneration ?? _sessionGeneration;
    try {
      final result = await task();
      if (!isCurrentGeneration(gen)) return null;
      onData?.call(result);
      return result;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return null;
      if (onError != null) {
        onError(e);
        return null;
      }
      rethrow;
    } finally {
      if (isCurrentGeneration(gen)) {
        onFinally?.call();
      }
    }
  }

  /// Standardized single-pass domain loader with session-generation isolation.
  @protected
  Future<void> runSingleLoad<T>({
    required bool isConnected,
    required Future<T> Function() fetch,
    required void Function(T data) apply,
    bool force = false,
  }) async {
    if (!isConnected || _loading || (_loaded && !force)) return;
    final gen = _sessionGeneration;
    _loading = true;
    _loadError = null;
    safeNotifyListeners();
    try {
      final data = await fetch();
      if (!isCurrentGeneration(gen)) return;
      apply(data);
      _loaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _loadError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loading = false;
        safeNotifyListeners();
      }
    }
  }

  /// Runs a mutating action with busy tracking, error capture, optional reload,
  /// and strict session-generation fencing.
  @protected
  Future<bool> runMutation(
    Future<void> Function() action, {
    Future<void> Function()? reload,
    VoidCallback? onSuccess,
  }) async {
    final gen = _sessionGeneration;
    _busy = true;
    _lastActionError = null;
    safeNotifyListeners();
    try {
      await action();
      if (!isCurrentGeneration(gen)) return false;
      if (reload != null) {
        await reload();
        if (!isCurrentGeneration(gen)) return false;
      }
      onSuccess?.call();
      return isCurrentGeneration(gen);
    } catch (e) {
      if (isCurrentGeneration(gen)) {
        _lastActionError = unwrapPoolDeckErrorMessage(e);
      }
      return false;
    } finally {
      if (isCurrentGeneration(gen)) {
        _busy = false;
        safeNotifyListeners();
      }
    }
  }

  /// Runs a throwing action (returning [T]) while maintaining [isBusy] and
  /// [lastActionError] safely across session transitions and disposal.
  @protected
  Future<T> runBusy<T>(Future<T> Function() action) async {
    final gen = _sessionGeneration;
    _busy = true;
    _lastActionError = null;
    safeNotifyListeners();
    try {
      return await action();
    } catch (e) {
      if (isCurrentGeneration(gen)) {
        _lastActionError = unwrapPoolDeckErrorMessage(e);
      }
      rethrow;
    } finally {
      if (isCurrentGeneration(gen)) {
        _busy = false;
        safeNotifyListeners();
      }
    }
  }

  /// Executes a [NasOperation] through [dispatch] with busy/error tracking,
  /// session-generation fencing, and optional post-success [reload].
  @protected
  Future<T> executeNasOperation<T>(
    NasOperation<T> operation, {
    required Future<T> Function(NasOperation<T> op) dispatch,
    void Function(T result)? onResult,
    Future<void> Function()? reload,
  }) =>
      runBusy(() async {
        final gen = sessionGeneration;
        final result = await dispatch(operation);
        if (!isCurrentGeneration(gen)) return result;
        onResult?.call(result);
        if (reload != null) {
          await reload();
        }
        return result;
      });
}
