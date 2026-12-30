import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';

import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_readonly_whitelist.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client_jobs.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';

class _PendingCall {
  _PendingCall({required this.method, required this.completer});

  final String method;
  final Completer<dynamic> completer;
}

/// Pure Dart JSON-RPC 2.0 over WebSocket client for TrueNAS 25.10+.
///
/// Handles:
/// - Self-signed TLS certificates via Trust-On-First-Use (TOFU) SHA-256 pinning
/// - Multiplexed JSON-RPC 2.0 request/response correlation with per-call timeout
/// - Real-time subscriptions via `core.subscribe` / `core.unsubscribe`
/// - Long-running background job tracking via [TrueNasRpcJobTracker]
class TrueNasRpcClient {
  TrueNasRpcClient({
    this.certVerifier = const TofuCertVerifier(),
    this.defaultTimeout = const Duration(seconds: 20),
    this.pingInterval = const Duration(seconds: 10),
    this.maxInFlight = 10,
    bool? enableIsolateDecode,
  })  : assert(maxInFlight > 0 && maxInFlight < 20),
        enableIsolateDecode = enableIsolateDecode ??
            !Platform.environment.containsKey('FLUTTER_TEST');

  /// Threshold above which incoming JSON-RPC frames (e.g. 4.6 MB
  /// `core.get_methods` or 573-item `app.available`) are decoded on a
  /// background isolate via `Isolate.run` to keep UI frame times under 16ms.
  static const int kIsolateDecodeThresholdBytes = 65536;

  /// Explicit transport-layer whitelist permitted in Read-Only Inspection Mode.
  static const Set<String> kReadOnlyAllowedMethods =
      kTrueNasReadOnlyAllowedMethods;

  late final TrueNasRpcJobTracker _jobTracker = TrueNasRpcJobTracker(
    assertMethodAllowed: assertMethodAllowed,
    isConnected: () => isConnected,
    stateStream: () => stateStream,
    call: (method, [params = const []]) => call(method, params),
    subscribe: subscribe,
    ensureSubscribed: _awaitSubscriptionReady,
  );

  final TofuCertVerifier certVerifier;
  final Duration defaultTimeout;
  final Duration pingInterval;

  /// Hard upper bound on simultaneous in-flight JSON-RPC calls per WebSocket
  /// connection. Kept strictly below TrueNAS middlewared's 20-call limit to
  /// guarantee zero `-32000: Maximum number of concurrent calls (20) exceeded`.
  final int maxInFlight;

  /// Offloads JSON decoding of frames larger than [kIsolateDecodeThresholdBytes]
  /// onto a worker isolate via `Isolate.run`. Defaults to `true` in production
  /// and integration runs, and `false` under `flutter test` FakeAsync unless
  /// explicitly opted in.
  final bool enableIsolateDecode;

  RpcTransport? _transport;
  WebSocket? _socket;
  HttpClient? _httpClient;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _pingTimer;
  int _consecutivePingFailures = 0;
  int _transportEpoch = 0;
  int _connectIntentEpoch = 0;
  bool _intentionalDisconnect = false;

  RpcTransport? get activeTransport => _transport;

  int _nextId = 1;
  int _inFlight = 0;
  int _peakInFlight = 0;
  bool _appBackgrounded = false;
  final Queue<Completer<void>> _slotQueue = Queue<Completer<void>>();
  final Map<int, _PendingCall> _pending = {};

  /// Number of currently in-flight JSON-RPC calls awaiting server replies.
  /// Exposed for leak-regression verification (must return to 0 on disconnect).
  int get pendingRequestCount => _pending.length;
  final Map<String, Set<StreamController<Map<String, dynamic>>>> _subscriptions =
      {};
  final Map<String, String> _subscriptionServerIds = {};
  final Map<String, Future<String?>> _subscribeInFlight = {};

  int get inFlightCount => _inFlight;
  int get peakInFlightCount => _peakInFlight;

  Future<void Function()> _acquireSlot({Duration? timeout}) async {
    final epoch = _transportEpoch;
    if (_inFlight < maxInFlight) {
      _inFlight++;
      if (_inFlight > _peakInFlight) _peakInFlight = _inFlight;
    } else {
      final waiter = Completer<void>();
      _slotQueue.addLast(waiter);
      try {
        if (timeout != null) {
          await waiter.future.timeout(timeout);
        } else {
          await waiter.future;
        }
      } on TimeoutException {
        _slotQueue.remove(waiter);
        throw TrueNasConnectionException(
          'Timed out waiting for an available RPC slot after ${timeout!.inSeconds}s.',
        );
      }
    }
    var released = false;
    return () {
      if (released || epoch != _transportEpoch) return;
      released = true;
      while (_slotQueue.isNotEmpty) {
        final next = _slotQueue.removeFirst();
        if (!next.isCompleted) {
          next.complete();
          return;
        }
      }
      if (_inFlight > 0) {
        _inFlight--;
      }
    };
  }

  final StreamController<RpcConnectionState> _stateController =
      StreamController<RpcConnectionState>.broadcast();
  RpcConnectionState _state = RpcConnectionState.disconnected;

  RpcConnectionState get state => _state;
  Stream<RpcConnectionState> get stateStream => _stateController.stream;
  bool get isConnected =>
      _state == RpcConnectionState.connected && _transport != null;

  Uri? _connectedUri;
  Uri? get connectedUri => _connectedUri;

  /// When true, blocks EVERY JSON-RPC method outside [TrueNasRpcClient.kReadOnlyAllowedMethods]
  /// before any frame is written to the WebSocket.
  bool readOnlyEnforced = false;

  /// Runtime map of mutating RPC methods automatically locked by
  /// `ApiCompatibilityViewModel` after introspecting the connected TrueNAS
  /// server's live `core.get_methods` schema (`method -> breaking reasons`).
  Map<String, List<String>> _incompatibleLockedMethods = const {};

  Set<String> get incompatibleLockedMethods =>
      Set<String>.unmodifiable(_incompatibleLockedMethods.keys);

  List<String>? incompatibleReasonsFor(String method) =>
      _incompatibleLockedMethods[method];

  void setIncompatibleLocks(Map<String, List<String>> locks) {
    _incompatibleLockedMethods = Map<String, List<String>>.unmodifiable(
      locks.map((k, v) => MapEntry(k, List<String>.unmodifiable(v))),
    );
  }

  void clearIncompatibleLocks() {
    _incompatibleLockedMethods = const {};
  }

  /// Verifies [method] (and optional [params]) is allowed under the current
  /// [readOnlyEnforced] guard and runtime [incompatibleLockedMethods] guard.
  void assertMethodAllowed(
    String method, [
    List<dynamic> params = const [],
  ]) {
    final incompatReasons = _incompatibleLockedMethods[method];
    if (incompatReasons != null) {
      throw ApiSchemaIncompatibleException(
        method: method,
        reasons: incompatReasons,
      );
    }
    if (!readOnlyEnforced) return;
    if (method == 'core.download') {
      final subMethod = params.isNotEmpty ? params.first?.toString() : null;
      // Permit read-only preview/download of user files strictly under `/mnt/`
      // via `filesystem.get`, while still blocking `config.save` & OS paths.
      if (subMethod == 'filesystem.get' &&
          params.length >= 2 &&
          params[1] is List &&
          (params[1] as List).isNotEmpty) {
        final target = (params[1] as List).first?.toString().trim() ?? '';
        if (DatasetWritePolicy.isSafeMntPath(target)) {
          return;
        }
      }
      throw ReadOnlySessionException(
        subMethod != null ? 'core.download($subMethod)' : 'core.download',
      );
    }
    if (!TrueNasRpcClient.kReadOnlyAllowedMethods.contains(method)) {
      throw ReadOnlySessionException(method);
    }
  }

  void _setState(RpcConnectionState next) {
    if (_state != next) {
      _state = next;
      if (!_stateController.isClosed) {
        _stateController.add(next);
      }
    }
  }

  /// Connects to `wss://<host>/api/current` (or `ws://` when TLS is disabled).
  ///
  /// Throws [UntrustedCertificateException] or [CertificateMismatchException]
  /// if TLS encounters a self-signed certificate that does not match
  /// [pinnedCertFingerprint].
  Future<void> connect(
    Uri wsUri, {
    String? pinnedCertFingerprint,
    bool forceStrictNoSystemRoots = false,
    Duration connectTimeout = const Duration(seconds: 10),
    bool preserveSubscriptions = false,
    bool deferDisconnectUntilConnected = false,
  }) async {
    if (deferDisconnectUntilConnected) {
      await _connectDeferred(
        wsUri,
        pinnedCertFingerprint: pinnedCertFingerprint,
        forceStrictNoSystemRoots: forceStrictNoSystemRoots,
        connectTimeout: connectTimeout,
      );
      return;
    }
    if (preserveSubscriptions) {
      _connectIntentEpoch++;
      await _cleanupTransport(
        nextState: RpcConnectionState.connecting,
        failError: const TrueNasConnectionException(
          'Replacing stale WebSocket transport during reconnect.',
        ),
      );
    } else {
      await disconnect();
    }
    final connectEpoch = ++_transportEpoch;
    _intentionalDisconnect = false;
    _consecutivePingFailures = 0;
    _setState(RpcConnectionState.connecting);

    TofuCertificateInfo? rejectedCert;
    final expectedPort = wsUri.hasPort
        ? wsUri.port
        : ((wsUri.scheme == 'wss' || wsUri.scheme == 'https') ? 443 : 80);
    final client = certVerifier.createHttpClient(
      pinnedFingerprint: pinnedCertFingerprint,
      connectionTimeout: connectTimeout,
      expectedHost: wsUri.host,
      expectedPort: expectedPort,
      forceStrictNoSystemRoots: forceStrictNoSystemRoots,
      onRejected: (info) => rejectedCert = info,
    );
    _httpClient = client;

    try {
      // Lifecycle owned by WebSocketRpcTransport & closed in _cleanupTransport().
      // ignore: close_sinks
      final socket = await WebSocket.connect(
        wsUri.toString(),
        customClient: NoRedirectHttpClient(client),
      ).timeout(connectTimeout);

      // Guard against concurrent connect()/disconnect() calls racing during handshake.
      if (connectEpoch != _transportEpoch) {
        await _closeSupersededSocket(socket, client);
        return;
      }

      _attachConnectedWebSocket(socket, client, wsUri);
    } catch (e) {
      if (connectEpoch == _transportEpoch) {
        await _cleanupTransport();
      } else {
        client.close(force: true);
      }
      throw mapWebSocketConnectError(
        e,
        wsUri: wsUri,
        rejectedCert: rejectedCert,
        pinnedCertFingerprint: pinnedCertFingerprint,
      );
    }
  }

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

  Future<void> _closeSupersededSocket(WebSocket socket, HttpClient client) async {
    try {
      await socket.close();
    } catch (e) {
      developer.log('Best-effort close of superseded WebSocket failed.', name: 'pooldeck.rpc', error: e);
    }
    client.close(force: true);
  }

  void _attachConnectedWebSocket(WebSocket socket, HttpClient client, Uri wsUri) {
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

  /// Connects directly to an injected [RpcTransport] (such as
  /// `InMemoryDemoRpcTransport`) without opening any TCP/TLS socket.
  Future<void> connectWithTransport(
    RpcTransport transport, {
    required Uri displayUri,
    bool preserveSubscriptions = false,
  }) async {
    if (preserveSubscriptions) {
      _connectIntentEpoch++;
      await _cleanupTransport(
        nextState: RpcConnectionState.connecting,
        failError: const TrueNasConnectionException(
          'Replacing stale transport during reconnect.',
        ),
      );
    } else {
      await disconnect();
    }
    ++_transportEpoch;
    _intentionalDisconnect = false;
    _consecutivePingFailures = 0;
    _setState(RpcConnectionState.connecting);
    _transport = transport;
    _connectedUri = displayUri;
    _socketSub = transport.incomingFrames.listen(
      _handleMessage,
      onError: _handleSocketError,
      onDone: _handleSocketClosed,
      cancelOnError: false,
    );
    _setState(RpcConnectionState.connected);
  }

  /// Sends a JSON-RPC 2.0 request through the bounded concurrency semaphore
  /// ([maxInFlight]) and awaits the correlated response.
  ///
  /// When [bypassQueue] is true (used exclusively by internal liveness probes
  /// such as `core.ping`), bypasses the normal request queue so a dead/zombie
  /// socket can be detected within seconds even if [maxInFlight] zombie calls
  /// are currently stuck waiting for replies.
  Future<dynamic> call(
    String method, [
    List<dynamic> params = const [],
    Duration? timeout,
    bool bypassQueue = false,
  ]) async {
    assertMethodAllowed(method, params);
    if (_transport == null || _state != RpcConnectionState.connected) {
      throw const TrueNasConnectionException(
        'Cannot send RPC while disconnected from TrueNAS.',
      );
    }
    final effectiveTimeout = timeout ?? defaultTimeout;
    final releaseSlot = bypassQueue
        ? null
        : await _acquireSlot(timeout: effectiveTimeout);
    try {
      final transport = _transport;
      if (transport == null || _state != RpcConnectionState.connected) {
        throw const TrueNasConnectionException(
          'Cannot send RPC while disconnected from TrueNAS.',
        );
      }

      final id = _nextId++;
      final request = JsonRpcRequest(id: id, method: method, params: params);
      final completer = Completer<dynamic>();
      _pending[id] = _PendingCall(method: method, completer: completer);

      try {
        transport.sendFrame(jsonEncode(request.toJson()));
      } catch (e) {
        _pending.remove(id);
        throw TrueNasConnectionException(
          'Failed to send RPC $method: $e',
          cause: e,
        );
      }

      return await completer.future.timeout(
        effectiveTimeout,
        onTimeout: () {
          _pending.remove(id);
          throw TrueNasConnectionException(
            'RPC $method timed out after ${effectiveTimeout.inSeconds}s',
          );
        },
      );
    } finally {
      releaseSlot?.call();
    }
  }

  /// Re-registers all active `core.subscribe` streams after an authenticated
  /// WebSocket reconnection so surviving listeners resume receiving events.
  Future<void> resubscribeAllActive() async {
    if (!isConnected || _subscriptions.isEmpty) return;
    final epoch = _transportEpoch;
    final eventNames = _subscriptions.keys.toList(growable: false);
    for (final eventName in eventNames) {
      if (!isConnected || epoch != _transportEpoch) return;
      if (_subscriptionServerIds.containsKey(eventName) ||
          _subscribeInFlight.containsKey(eventName)) {
        continue;
      }
      final set = _subscriptions[eventName];
      if (set == null || set.isEmpty) continue;
      try {
        await _ensureServerSubscribed(eventName, epoch);
      } catch (e) {
        if (epoch != _transportEpoch) return;
        developer.log(
          'Failed to resubscribe to "$eventName" after reconnect.',
          name: 'pooldeck.rpc',
          error: e,
        );
        final failed = _subscriptions.remove(eventName);
        _subscriptionServerIds.remove(eventName);
        if (failed != null) {
          for (final controller in List.of(failed)) {
            if (!controller.isClosed) {
              controller.addError(e);
              unawaited(controller.close());
            }
          }
        }
      }
    }
  }

  Future<String?> _ensureServerSubscribed(String eventName, int epoch) {
    final existing = _subscribeInFlight[eventName];
    if (existing != null) return existing;

    late final Future<String?> future;
    future = () async {
      try {
        final res = await call('core.subscribe', [eventName]);
        final subId = (res is String && res.isNotEmpty) ? res : null;
        final currentSet = _subscriptions[eventName];
        if (currentSet == null || currentSet.isEmpty) {
          // All listeners cancelled while `core.subscribe` was in flight;
          // immediately unsubscribe the returned server UUID to avoid leaks.
          if (subId != null && isConnected && epoch == _transportEpoch) {
            try {
              await call(
                'core.unsubscribe',
                [subId],
                const Duration(seconds: 3),
              );
            } catch (e) {
              developer.log(
                'Failed to unsubscribe orphaned server sub $subId.',
                name: 'pooldeck.rpc',
                error: e,
              );
            }
          }
          return null;
        }
        if (subId != null && epoch == _transportEpoch) {
          _subscriptionServerIds[eventName] = subId;
        }
        return subId;
      } finally {
        if (identical(_subscribeInFlight[eventName], future)) {
          final _ = _subscribeInFlight.remove(eventName);
        }
      }
    }();

    _subscribeInFlight[eventName] = future;
    return future;
  }

  Future<void> _awaitSubscriptionReady(String eventName) async {
    final pending = _subscribeInFlight[eventName];
    if (pending == null) return;
    await pending.then<void>(
      (_) {},
      onError: (Object e) => developer.log('core.subscribe($eventName) failed.', name: 'pooldeck.rpc', error: e),
    );
  }

  /// Subscribes to a TrueNAS middleware event collection via `core.subscribe`.
  Stream<Map<String, dynamic>> subscribe(String eventName) {
    late final StreamController<Map<String, dynamic>> controller;
    controller = StreamController<Map<String, dynamic>>(
      onListen: () async {
        final set = _subscriptions.putIfAbsent(eventName, () => {});
        set.add(controller);
        final epochAtListen = _transportEpoch;
        if (isConnected && !_subscriptionServerIds.containsKey(eventName)) {
          try {
            await _ensureServerSubscribed(eventName, epochAtListen);
          } catch (e) {
            if (!controller.isClosed) {
              controller.addError(e);
            }
          }
        }
      },
      onCancel: () {
        final set = _subscriptions[eventName];
        set?.remove(controller);
        if (set != null && set.isEmpty) {
          _subscriptions.remove(eventName);
          final serverSubId = _subscriptionServerIds.remove(eventName);
          // Only issue `core.unsubscribe` when we actually hold a server UUID;
          // if `core.subscribe` is still in flight, `_ensureServerSubscribed`
          // detects the empty listener set upon resolution and unsubscribes it.
          if (serverSubId != null && isConnected) {
            unawaited(
              call(
                'core.unsubscribe',
                [serverSubId],
                const Duration(seconds: 3),
              ).catchError((Object e) {
                developer.log(
                  'Best-effort core.unsubscribe failed for $serverSubId.',
                  name: 'pooldeck.rpc',
                  error: e,
                );
                return null;
              }),
            );
          }
        }
      },
    );
    return controller.stream;
  }



  Stream<TrueNasJobProgress> callJob(
    String method, [
    List<dynamic> params = const [],
    Duration pollInterval = const Duration(milliseconds: 1500),
    Duration? maxWait,
  ]) =>
      _jobTracker.callJob(method, params, pollInterval, maxWait);

  Stream<TrueNasJobProgress> trackJobById(
    int jobId, {
    String methodLabel = 'job',
    Duration pollInterval = const Duration(milliseconds: 500),
    Duration? maxWait,
  }) =>
      _jobTracker.trackJobById(
        jobId,
        methodLabel: methodLabel,
        pollInterval: pollInterval,
        maxWait: maxWait,
      );

  /// Pauses periodic keepalive pings while the host OS suspends the app in the
  /// background and resumes them immediately upon returning to foreground.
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
  /// from Android background).
  Future<bool> probeConnectionHealth({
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

  void _handleMessage(dynamic raw) {
    if (raw is! String) return;
    if (enableIsolateDecode && raw.length > kIsolateDecodeThresholdBytes) {
      final epoch = _transportEpoch;
      unawaited(
        _decodeJsonInIsolate(raw).then(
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
      TrueNasConnectionException('WebSocket stream error: $error', cause: error),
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

  Future<void> disconnect() async {
    _connectIntentEpoch++;
    _intentionalDisconnect = true;
    clearIncompatibleLocks();
    await _cleanupTransport(
      nextState: RpcConnectionState.disconnected,
      failError: const TrueNasConnectionException(
        'Client disconnected intentionally.',
      ),
    );
    await _closeAllSubscriptions();
  }

  /// Closes all active push subscription streams (used when post-reconnect
  /// privilege scope or server identity changed).
  Future<void> closeAllSubscriptions() => _closeAllSubscriptions();

  Future<void> _closeAllSubscriptions() async {
    final controllers = [
      for (final set in _subscriptions.values) ...set,
    ];
    _subscriptions.clear();
    _subscriptionServerIds.clear();
    _subscribeInFlight.clear();
    for (final controller in controllers) {
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }

  Future<void> dispose() async {
    await disconnect();
    await _stateController.close();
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
      developer.log('Socket stream cancel error during transport cleanup.', name: 'pooldeck.rpc', error: e);
    }
    try {
      socket?.pingInterval = null;
      await transport?.close().timeout(const Duration(milliseconds: 500), onTimeout: () => null);
    } catch (e) {
      developer.log('Transport close error during transport cleanup.', name: 'pooldeck.rpc', error: e);
    }
    httpClient?.close(force: true);
  }

  static Future<dynamic> _decodeJsonInIsolate(String raw) =>
      Isolate.run<dynamic>(() => jsonDecode(raw));
}
