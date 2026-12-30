part of 'truenas_rpc_client.dart';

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
