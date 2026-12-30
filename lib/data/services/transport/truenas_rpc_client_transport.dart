part of 'truenas_rpc_client.dart';

/// Detached live transport bundle transferred atomically from a staging
/// [TrueNasRpcClient] to the primary [TrueNasRpcClient] without cancelling the
/// single-subscription `dart:io` [WebSocket] stream or calling `.listen()` twice.
typedef LiveTransportHandoff = ({
  RpcTransport transport,
  WebSocket? socket,
  HttpClient? httpClient,
  StreamSubscription<dynamic> socketSub,
  Uri wsUri,
  int nextId,
});

extension _TrueNasRpcClientTransport on TrueNasRpcClient {
  Future<void> _connectDeferred(
    Uri wsUri, {
    required String? pinnedCertFingerprint,
    required bool forceStrictNoSystemRoots,
    required Duration connectTimeout,
  }) async {
    final intentEpoch = ++_connectIntentEpoch;
    final opened = await openIsolatedTofuWebSocket(
      certVerifier: certVerifier,
      wsUri: wsUri,
      pinnedCertFingerprint: pinnedCertFingerprint,
      forceStrictNoSystemRoots: forceStrictNoSystemRoots,
      connectTimeout: connectTimeout,
    );
    if (intentEpoch != _connectIntentEpoch) {
      await _closeSupersededSocket(opened.socket, opened.client);
      return;
    }
    final swapEpoch = _connectIntentEpoch + 1;
    await disconnect();
    if (swapEpoch != _connectIntentEpoch) {
      await _closeSupersededSocket(opened.socket, opened.client);
      return;
    }
    ++_transportEpoch;
    _intentionalDisconnect = false;
    _consecutivePingFailures = 0;
    _httpClient = opened.client;
    _attachConnectedWebSocket(opened.socket, opened.client, wsUri);
  }

  Future<void> _closeSupersededSocket(
    WebSocket socket,
    HttpClient client,
  ) async {
    try {
      await socket.close();
    } catch (e) {
      developer.log(
        'Best-effort close of superseded WebSocket failed.',
        name: 'pooldeck.rpc',
        error: e,
      );
    }
    client.close(force: true);
  }

  void _attachConnectedWebSocket(
    WebSocket socket,
    HttpClient client,
    Uri wsUri,
  ) {
    socket.pingInterval = pingInterval;
    _socket = socket;
    _transport = WebSocketRpcTransport(socket: socket, httpClient: client);
    _connectedUri = wsUri;
    _socketSub = _transport!.incomingFrames.listen(
      _handleMessage,
      onError: _handleSocketError,
      onDone: _handleSocketClosed,
      cancelOnError: false,
    );
    _setState(RpcConnectionState.connected);
    _startKeepalive();
  }

  LiveTransportHandoff _detachLiveTransportForHandoffImpl() {
    final transport = _transport;
    final socketSub = _socketSub;
    final wsUri = _connectedUri;
    if (_disposed ||
        transport == null ||
        socketSub == null ||
        wsUri == null ||
        _state != RpcConnectionState.connected) {
      throw const TrueNasConnectionException(
        'Cannot detach live transport: staging client is not connected.',
      );
    }
    // Pause (NEVER cancel) the single-subscription stream so buffered frames
    // are preserved and dart:io WebSocket never throws "already listened to".
    socketSub.pause();
    _pingTimer?.cancel();
    _pingTimer = null;

    final socket = _socket;
    final httpClient = _httpClient;
    final nextId = _nextId;

    _transportEpoch++;
    _connectIntentEpoch++;
    _intentionalDisconnect = true;
    _consecutivePingFailures = 0;
    _transport = null;
    _socket = null;
    _httpClient = null;
    _socketSub = null;
    _connectedUri = null;
    _subscriptionServerIds.clear();
    _subscribeInFlight.clear();
    _failAllPending(
      const TrueNasConnectionException(
        'Staging transport detached for atomic handoff.',
      ),
    );
    _setState(RpcConnectionState.disconnected);
    _disposed = true;
    if (!_stateController.isClosed) {
      unawaited(_stateController.close());
    }
    return (
      transport: transport,
      socket: socket,
      httpClient: httpClient,
      socketSub: socketSub,
      wsUri: wsUri,
      nextId: nextId,
    );
  }

  Future<void> _adoptLiveTransportImpl(
    LiveTransportHandoff handoff, {
    required bool readOnlyEnforced,
  }) async {
    final swapEpoch = ++_connectIntentEpoch;
    _intentionalDisconnect = true;
    clearIncompatibleLocks();
    await _cleanupTransport(
      nextState: RpcConnectionState.connecting,
      failError: const TrueNasConnectionException(
        'Switching to newly authenticated TrueNAS session.',
      ),
    );
    await _closeAllSubscriptions();
    if (swapEpoch != _connectIntentEpoch || _disposed) {
      await _closeDetachedHandoff(handoff);
      return;
    }

    ++_transportEpoch;
    _intentionalDisconnect = false;
    _consecutivePingFailures = 0;
    this.readOnlyEnforced = readOnlyEnforced;
    _transport = handoff.transport;
    _socket = handoff.socket;
    _httpClient = handoff.httpClient;
    _connectedUri = handoff.wsUri;
    _nextId = math.max(_nextId, handoff.nextId);
    if (handoff.socket != null) {
      handoff.socket!.pingInterval = pingInterval;
    }
    _socketSub = handoff.socketSub;
    handoff.socketSub.onData(_handleMessage);
    handoff.socketSub.onError(_handleSocketError);
    handoff.socketSub.onDone(_handleSocketClosed);
    _setState(RpcConnectionState.connected);
    if (handoff.socket != null) {
      _startKeepalive();
    }
    handoff.socketSub.resume();
  }

  Future<void> _closeDetachedHandoff(LiveTransportHandoff handoff) async {
    try {
      await handoff.socketSub.cancel();
    } catch (e) {
      developer.log(
        'Detached handoff stream cancel error.',
        name: 'pooldeck.rpc',
        error: e,
      );
    }
    try {
      handoff.socket?.pingInterval = null;
      await handoff.transport.close().timeout(
            const Duration(milliseconds: 500),
            onTimeout: () => null,
          );
    } catch (e) {
      developer.log(
        'Detached handoff transport close error.',
        name: 'pooldeck.rpc',
        error: e,
      );
    }
    handoff.httpClient?.close(force: true);
  }

  void _setAppBackgroundedImpl(bool backgrounded) {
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

  Future<bool> _probeConnectionHealthImpl({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!isConnected) return false;
    try {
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

  void _detachDeadTransport() {
    _transportEpoch++;
    _pingTimer?.cancel();
    _pingTimer = null;
    final sub = _socketSub;
    _socketSub = null;
    if (sub != null) unawaited(sub.cancel());
    final client = _httpClient;
    _httpClient = null;
    client?.close();
    _transport = null;
    _socket = null;
    _connectedUri = null;
    _subscriptionServerIds.clear();
    _subscribeInFlight.clear();
  }

  void _handleSocketError(Object error) {
    _detachDeadTransport();
    _setState(
      _intentionalDisconnect
          ? RpcConnectionState.disconnected
          : RpcConnectionState.reconnecting,
    );
    _failAllPending(
      TrueNasConnectionException(
        'WebSocket stream error: $error',
        cause: error,
      ),
    );
  }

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

  Future<void> _cleanupTransport({
    RpcConnectionState nextState = RpcConnectionState.disconnected,
    Object? failError,
  }) async {
    _transportEpoch++;
    _consecutivePingFailures = 0;
    _pingTimer?.cancel();
    _pingTimer = null;
    final socket = _socket;
    _socket = null;
    final transport = _transport;
    _transport = null;
    final httpClient = _httpClient;
    _httpClient = null;
    _connectedUri = null;
    _subscriptionServerIds.clear();
    _subscribeInFlight.clear();
    _setState(nextState);
    if (failError != null) _failAllPending(failError);
    final subCancel = _socketSub?.cancel();
    _socketSub = null;
    try {
      await subCancel;
    } catch (e) {
      developer.log(
        'Socket stream cancel error during transport cleanup.',
        name: 'pooldeck.rpc',
        error: e,
      );
    }
    try {
      socket?.pingInterval = null;
      await transport?.close().timeout(
            const Duration(milliseconds: 500),
            onTimeout: () => null,
          );
    } catch (e) {
      developer.log(
        'Transport close error during transport cleanup.',
        name: 'pooldeck.rpc',
        error: e,
      );
    }
    httpClient?.close(force: true);
  }
}
