part of 'truenas_rpc_client.dart';

mixin _TrueNasRpcClientLifecycle on _TrueNasRpcClientBase {
  /// Pauses periodic keepalive pings while the host OS suspends the app in the
  /// background (preventing false consecutive ping failures on Android/iOS) and
  /// resumes them immediately upon returning to foreground.
  void setAppBackgrounded(bool backgrounded) {
    if (_appBackgrounded == backgrounded) return;
    _appBackgrounded = backgrounded;
    if (backgrounded) {
      _pingTimer?.cancel();
      _pingTimer = null;
      _consecutivePingFailures = 0;
    } else if (isConnected) {
      _startKeepalive();
    }
  }

  /// Sends a single fast `core.ping` probe (e.g. immediately upon returning
  /// from Android background). If the OS silently dropped the half-open TCP/TLS
  /// socket while backgrounded, tears it down immediately into `reconnecting`
  /// so [ConnectionViewModel] can silently re-establish the session without
  /// waiting 20+ seconds for periodic keepalive timeouts.
  Future<bool> probeConnectionHealth({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!isConnected) return false;
    try {
      // Bypass normal concurrency queue so a half-open socket with 10 stuck
      // in-flight calls is detected in 3s rather than blocked for 20s+.
      await call('core.ping', const [], timeout, true);
      _consecutivePingFailures = 0;
      return true;
    } catch (_) {
      if (isConnected) {
        await _handleZombieSocket();
      }
      return false;
    }
  }

  @override
  void _startKeepalive() {
    _pingTimer?.cancel();
    _consecutivePingFailures = 0;
    if (_appBackgrounded) return;
    _pingTimer = Timer.periodic(pingInterval, (_) async {
      if (!isConnected || _appBackgrounded) return;
      try {
        await call('core.ping', const [], const Duration(seconds: 5), true);
        _consecutivePingFailures = 0;
      } catch (_) {
        if (_appBackgrounded) return;
        _consecutivePingFailures++;
        if (_consecutivePingFailures >= 2 && isConnected) {
          // Zombie/half-open socket detected: actively tear down and signal
          // reconnecting so ConnectionViewModel can recover via EndpointResolver.
          await _handleZombieSocket();
        }
      }
    });
  }

  Future<void> _handleZombieSocket() async {
    await _cleanupTransport(
      nextState: RpcConnectionState.reconnecting,
      failError: const TrueNasConnectionException(
        'Keepalive ping failed twice; resetting stale WebSocket connection.',
      ),
    );
  }


  @override
  void _handleMessage(dynamic raw) {
    if (raw is! String) return;
    if (enableIsolateDecode && raw.length > TrueNasRpcClient.kIsolateDecodeThresholdBytes) {
      final epoch = _transportEpoch;
      unawaited(
        TrueNasRpcClient._decodeJsonInIsolate(raw).then(
          (decoded) {
            if (epoch != _transportEpoch) return;
            if (decoded is Map<String, dynamic>) {
              _dispatchDecodedPayload(decoded);
            }
          },
          onError: (Object _) {
            if (epoch != _transportEpoch) return;
            try {
              final fallback = jsonDecode(raw);
              if (fallback is Map<String, dynamic>) {
                _dispatchDecodedPayload(fallback);
              }
            } catch (e) {
              developer.log(
                'Malformed JSON-RPC frame dropped on fallback decode.',
                name: 'pooldeck.rpc',
                error: e,
              );
            }
          },
        ),
      );
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      _dispatchDecodedPayload(decoded);
    } catch (_) {
      return;
    }
  }

  void _dispatchDecodedPayload(Map<String, dynamic> payload) {

    // Response correlated by numeric id
    if (payload.containsKey('id') && payload['id'] != null) {
      final rawId = payload['id'];
      final id = rawId is num ? rawId.toInt() : int.tryParse(rawId.toString());
      if (id == null) return;
      final pending = _pending.remove(id);
      if (pending == null || pending.completer.isCompleted) return;

      if (payload.containsKey('error') && payload['error'] != null) {
        final error = JsonRpcError.fromJson(
          Map<String, dynamic>.from(payload['error'] as Map),
        );
        pending.completer.completeError(
          TrueNasRpcException(method: pending.method, error: error),
        );
      } else {
        pending.completer.complete(payload['result']);
      }
      return;
    }

    // Server-pushed JSON-RPC notification (`collection_update`)
    final method = payload['method'] as String?;
    final params = payload['params'];
    if (method == 'collection_update' && params is Map<String, dynamic>) {
      final collection = params['collection'] as String?;
      Set<StreamController<Map<String, dynamic>>>? listeners;
      if (collection != null) {
        listeners = _subscriptions[collection];
      }
      if (listeners == null) {
        final subId = params['id']?.toString();
        if (subId != null && subId.isNotEmpty) {
          for (final entry in _subscriptionServerIds.entries) {
            if (entry.value == subId) {
              listeners = _subscriptions[entry.key];
              break;
            }
          }
        }
      }
      if (listeners != null) {
        for (final controller in List.of(listeners)) {
          if (!controller.isClosed) {
            controller.add(params);
          }
        }
      }
    }
  }

  void _detachDeadTransport() {
    _transportEpoch++;
    _pingTimer?.cancel();
    _pingTimer = null;
    final sub = _socketSub;
    _socketSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final client = _httpClient;
    _httpClient = null;
    client?.close();
    _transport = null;
    _socket = null;
    _connectedUri = null;
    _subscriptionServerIds.clear();
  }

  @override
  void _handleSocketError(Object error) {
    // Synchronously detach transport & transition state BEFORE failing pending
    // completers so listeners/callbacks reacting to the disconnect cannot
    // enqueue orphaned RPC requests onto the dying socket.
    _detachDeadTransport();
    _setState(
      _intentionalDisconnect
          ? RpcConnectionState.disconnected
          : RpcConnectionState.reconnecting,
    );
    _failAllPending(
      TrueNasConnectionException('WebSocket stream error: $error', cause: error),
    );
  }

  @override
  void _handleSocketClosed() {
    _detachDeadTransport();
    _setState(
      _intentionalDisconnect
          ? RpcConnectionState.disconnected
          : RpcConnectionState.reconnecting,
    );
    _failAllPending(
      const TrueNasConnectionException('WebSocket connection closed by TrueNAS.'),
    );
  }

  @override
  void _failAllPending(Object error) {
    final pendingSnapshot = _pending.values.toList(growable: false);
    _pending.clear();
    for (final pending in pendingSnapshot) {
      if (!pending.completer.isCompleted) {
        pending.completer.completeError(error);
      }
    }
    while (_slotQueue.isNotEmpty) {
      final waiter = _slotQueue.removeFirst();
      if (!waiter.isCompleted) {
        waiter.completeError(error);
      }
    }
    _inFlight = 0;
  }

  @override
  Future<void> disconnect() async {
    _intentionalDisconnect = true;
    clearIncompatibleLocks();
    await _cleanupTransport(
      nextState: RpcConnectionState.disconnected,
      failError: const TrueNasConnectionException(
        'Client disconnected intentionally.',
      ),
    );
  }

  Future<void> dispose() async {
    await disconnect();
    // Snapshot and clear before closing so controller onCancel callbacks
    // cannot trigger ConcurrentModificationError on _subscriptions.
    final controllers = [
      for (final set in _subscriptions.values) ...set,
    ];
    _subscriptions.clear();
    _subscriptionServerIds.clear();
    for (final controller in controllers) {
      if (!controller.isClosed) {
        await controller.close();
      }
    }
    await _stateController.close();
  }
}
