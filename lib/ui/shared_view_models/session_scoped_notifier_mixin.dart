import 'package:flutter/foundation.dart';

/// Shared lifecycle & session-generation guard for Domain ViewModels.
///
/// Ensures slow in-flight RPC responses from Server A can never overwrite UI
/// state after switching to Server B, disconnecting, or disposing the notifier.
mixin SessionScopedNotifierMixin on ChangeNotifier {
  int _sessionGeneration = 0;
  bool _mixinDisposed = false;

  int get sessionGeneration => _sessionGeneration;
  bool get isDisposed => _mixinDisposed;

  bool isCurrentGeneration(int gen) =>
      !_mixinDisposed && gen == _sessionGeneration;

  void advanceSessionGeneration() {
    _sessionGeneration++;
  }

  void markDisposed() {
    _mixinDisposed = true;
  }

  void safeNotifyListeners() {
    if (!_mixinDisposed) {
      notifyListeners();
    }
  }

  /// Executes [task] bound to the current [sessionGeneration], invoking
  /// [onData] / [onError] / [onFinally] ONLY if the session has not changed
  /// and the notifier has not been disposed.
  Future<T?> runSessionScoped<T>(
    Future<T> Function() task, {
    void Function(T data)? onData,
    void Function(Object error)? onError,
    VoidCallback? onFinally,
  }) async {
    final gen = _sessionGeneration;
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
}
