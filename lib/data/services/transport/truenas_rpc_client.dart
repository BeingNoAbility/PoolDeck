import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';

import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';

part 'truenas_rpc_client_jobs.dart';
part 'truenas_rpc_client_lifecycle.dart';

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
/// - Long-running background job tracking via `core.get_jobs`
abstract class _TrueNasRpcClientBase {
  _TrueNasRpcClientBase({
    this.certVerifier = const TofuCertVerifier(),
    this.defaultTimeout = const Duration(seconds: 20),
    this.pingInterval = const Duration(seconds: 10),
    this.maxInFlight = 10,
    bool? enableIsolateDecode,
  })  : assert(maxInFlight > 0 && maxInFlight < 20),
        enableIsolateDecode = enableIsolateDecode ??
            !Platform.environment.containsKey('FLUTTER_TEST');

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
    Duration connectTimeout = const Duration(seconds: 10),
  }) async {
    await disconnect();
    final connectEpoch = ++_transportEpoch;
    _intentionalDisconnect = false;
    _consecutivePingFailures = 0;
    _setState(RpcConnectionState.connecting);

    TofuCertificateInfo? rejectedCert;
    final client = certVerifier.createHttpClient(
      pinnedFingerprint: pinnedCertFingerprint,
      connectionTimeout: connectTimeout,
      onRejected: (info) => rejectedCert = info,
    );
    _httpClient = client;

    try {
      // Lifecycle owned by WebSocketRpcTransport & closed in _cleanupTransport().
      // ignore: close_sinks
      final socket = await WebSocket.connect(
        wsUri.toString(),
        customClient: client,
      ).timeout(connectTimeout);

      // Guard against concurrent connect()/disconnect() calls racing during handshake.
      if (connectEpoch != _transportEpoch) {
        try {
          await socket.close();
        } on SocketException {
          // Best-effort close of superseded socket.
        }
        client.close(force: true);
        return;
      }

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
      unawaited(resubscribeAllActive());
    } on HandshakeException catch (e) {
      await _cleanupTransport();
      if (rejectedCert != null) {
        if (pinnedCertFingerprint == null || pinnedCertFingerprint.isEmpty) {
          throw UntrustedCertificateException(rejectedCert!, wsUri: wsUri);
        }
        throw CertificateMismatchException(
          certificate: rejectedCert!,
          expectedFingerprint: pinnedCertFingerprint,
          wsUri: wsUri,
        );
      }
      throw TrueNasConnectionException(
        'TLS handshake failed for ${wsUri.host}: ${e.message}',
        cause: e,
      );
    } on TimeoutException catch (e) {
      await _cleanupTransport();
      throw TrueNasConnectionException(
        'Timed out connecting to ${wsUri.host}:${wsUri.port}',
        cause: e,
      );
    } on SocketException catch (e) {
      await _cleanupTransport();
      throw TrueNasConnectionException(
        'Network error connecting to ${wsUri.host}:${wsUri.port}: ${e.message}',
        cause: e,
      );
    } catch (e) {
      await _cleanupTransport();
      if (e is PoolDeckException) rethrow;
      throw TrueNasConnectionException(
        'Failed to open WebSocket to $wsUri: $e',
        cause: e,
      );
    }
  }

  /// Connects directly to an injected [RpcTransport] (such as
  /// `InMemoryDemoRpcTransport`) without opening any TCP/TLS socket.
  Future<void> connectWithTransport(
    RpcTransport transport, {
    required Uri displayUri,
  }) async {
    await disconnect();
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

  /// Re-registers all active `core.subscribe` streams after a WebSocket
  /// reconnection so existing listeners resume receiving middleware events.
  Future<void> resubscribeAllActive() async {
    if (!isConnected || _subscriptions.isEmpty) return;
    final epoch = _transportEpoch;
    final eventNames = _subscriptions.keys.toList(growable: false);
    for (final eventName in eventNames) {
      if (!isConnected || epoch != _transportEpoch) return;
      if (_subscriptionServerIds.containsKey(eventName)) continue;
      final set = _subscriptions[eventName];
      if (set == null || set.isEmpty) continue;
      try {
        final res = await call('core.subscribe', [eventName]);
        final subId = (res is String && res.isNotEmpty) ? res : null;
        if (subId != null &&
            epoch == _transportEpoch &&
            (_subscriptions[eventName]?.isNotEmpty ?? false)) {
          _subscriptionServerIds[eventName] = subId;
        }
      } on PoolDeckException {
        // Subscription will retry on next reconnect or explicit subscribe.
      }
    }
  }

  /// Subscribes to a TrueNAS middleware event collection via `core.subscribe`.
  Stream<Map<String, dynamic>> subscribe(String eventName) {
    late final StreamController<Map<String, dynamic>> controller;
    controller = StreamController<Map<String, dynamic>>(
      onListen: () async {
        final set = _subscriptions.putIfAbsent(eventName, () => {});
        final needsServerSubscribe =
            set.isEmpty || !_subscriptionServerIds.containsKey(eventName);
        set.add(controller);
        final epochAtListen = _transportEpoch;
        if (needsServerSubscribe && isConnected) {
          try {
            final res = await call('core.subscribe', [eventName]);
            final subId = (res is String && res.isNotEmpty) ? res : null;
            final currentSet = _subscriptions[eventName];
            if (currentSet == null || currentSet.isEmpty) {
              // Listener already cancelled before `core.subscribe` returned;
              // clean up server-side subscription immediately to avoid leaks.
              if (subId != null &&
                  isConnected &&
                  epochAtListen == _transportEpoch) {
                try {
                  await call('core.unsubscribe', [subId]);
                } catch (e) {
                  developer.log(
                    'Failed to unsubscribe orphaned server sub $subId.',
                    name: 'pooldeck.rpc',
                    error: e,
                  );
                }
              }
              return;
            }
            if (subId != null && epochAtListen == _transportEpoch) {
              _subscriptionServerIds[eventName] = subId;
            }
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
          if (isConnected) {
            unawaited(
              call(
                'core.unsubscribe',
                [serverSubId ?? eventName],
                const Duration(seconds: 3),
              ).catchError((Object _) => null),
            );
          }
        }
      },
    );
    return controller.stream;
  }



  void _startKeepalive();
  void _handleMessage(dynamic raw);
  void _handleSocketError(Object error);
  void _handleSocketClosed();
  void _failAllPending(Object error);
  Future<void> disconnect();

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
    _setState(nextState);
    if (failError != null) {
      _failAllPending(failError);
    }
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

class TrueNasRpcClient extends _TrueNasRpcClientBase
    with
        _TrueNasRpcClientJobs,
        _TrueNasRpcClientLifecycle {
  TrueNasRpcClient({
    super.certVerifier,
    super.defaultTimeout,
    super.pingInterval,
    super.maxInFlight,
    super.enableIsolateDecode,
  });

  /// Threshold above which incoming JSON-RPC frames (e.g. 4.6 MB
  /// `core.get_methods` or 573-item `app.available`) are decoded on a
  /// background isolate via `Isolate.run` to keep UI frame times under 16ms.
  static const int kIsolateDecodeThresholdBytes = 65536;

  /// Explicit transport-layer whitelist permitted in Read-Only Inspection Mode.
  static const Set<String> kReadOnlyAllowedMethods = {
    'core.ping',
    'core.subscribe',
    'core.unsubscribe',
    'core.get_jobs',
    // Security boundary: 'core.download' is intentionally excluded from
    // the read-only whitelist because core.download can invoke arbitrary
    // internal methods such as config.save (secretseed + ZFS pool keys).
    'auth.login_ex',
    'auth.login_ex_continue',
    'auth.login_with_api_key',
    'auth.me',
    'auth.twofactor.config',
    'system.version',
    'system.info',
    'alert.list',
    'update.available_versions',
    'update.status',
    'pool.query',
    'pool.scrub.query',
    'disk.query',
    'disk.details',
    'disk.temperatures',
    'disk.temperature_agg',
    'disk.temperature_alerts',
    'pool.dataset.query',
    'sharing.smb.query',
    'filesystem.getacl',
    'filesystem.listdir',
    'user.query',
    'pool.snapshot.query',
    'pool.snapshottask.query',
    'docker.config',
    'docker.status',
    'app.query',
    'app.config',
    'app.used_ports',
    'app.container_ids',
    'app.available',
    'app.categories',
    'app.gpu_choices',
    'app.upgrade_summary',
    'app.rollback_versions',
    'app.outdated_docker_images',
    'catalog.get_app_details',
    'filesystem.stat',
    'service.query',
    'privilege.query',
    'ups.config',
    'replication.query',
    'cloudsync.query',
    'vm.query',
    'ssh.config',
    'reporting.graphs',
    'reporting.get_data',
    // Security & Configuration Audit (strictly read-only)
    'certificate.query',
    'system.general.config',
    'alertservice.query',
    'interface.query',
    'cronjob.query',
    'initshutdownscript.query',
    'sharing.nfs.query',
    // Daily Maintenance, Notifications, Services & Security (strictly read-only)
    'mail.config',
    'alertclasses.config',
    'smb.config',
    'nfs.config',
    'ftp.config',
    'ups.driver_choices',
    'ups.port_choices',
    'system.general.timezone_choices',
    'system.ntpserver.query',
    'api_key.query',
    'api_key.my_keys',
    'pool.dataset.compression_choices',
    'pool.dataset.recordsize_choices',
    // Data Protection, Sharing, Accounts & Pool Lifecycle (strictly read-only)
    'cloudsync.providers',
    'cloudsync.credentials.query',
    'cloud_backup.query',
    'keychaincredential.query',
    'rsynctask.query',
    'sharing.smb.presets',
    'sharing.smb.getacl',
    'iscsi.global.sessions',
    'iscsi.target.query',
    'iscsi.extent.query',
    'nvmet.global.sessions',
    'nvmet.subsys.query',
    'nvmet.namespace.query',
    'user.shell_choices',
    'group.query',
    'pool.import_find',
    'pool.is_upgraded',
    // VMs, Experimental Instances RO, Network Inspection & Boot Environments (strictly read-only)
    'vm.status',
    'vm.supports_virtualization',
    'vm.get_available_memory',
    'vm.maximum_supported_vcpus',
    'vm.bootloader_options',
    'vm.cpu_model_choices',
    'vm.device.query',
    'vm.device.disk_choices',
    'vm.device.nic_attach_choices',
    'vm.get_display_devices',
    'vm.get_display_web_uri',
    'virt.instance.query',
    'interface.choices',
    'interface.bridge_members_choices',
    // NOTE: `interface.has_pending_changes` and `interface.checkin_waiting`
    // require `NETWORK_INTERFACE_WRITE` in TrueNAS 25.10/27.0 RBAC and are
    // intentionally excluded from the read-only whitelist.
    'interface.websocket_interface',
    'interface.websocket_local_ip',
    'network.configuration.config',
    'network.general.summary',
    'staticroute.query',
    'boot.environment.query',
    'boot.get_state',
    // Runtime API Compatibility Introspection & TLS/ACME Inspection (strictly read-only)
    'core.get_methods',
    'certificate.get_instance',
    'certificate.acme_server_choices',
    'system.general.ui_certificate_choices',
    'acme.dns.authenticator.query',
    'acme.dns.authenticator.authenticator_schemas',
    // TrueNAS 27.0+ Read-Only Downgrade, Live SMB, LXC, TrueSearch, WebShare & S3 (read-only)
    'privilege.become_readonly',
    'smb.status',
    'container.query',
    'container.pool_choices',
    'container.device.query',
    'lxc.config',
    'lxc.bridge_choices',
    'truesearch.status',
    'truesearch.query',
    'webshare.config',
    'webshare.bindip_choices',
    'sharing.webshare.query',
    's3.config',
    's3.bindip_choices',
    's3.accesskey.query',
    'sharing.s3.query',
    'sharing.s3.recoverable_buckets',
  };

  /// Top-level/static helper with ZERO `this` closure capture so `Isolate.run`
  /// never attempts to send `WebSocket` / `StreamController` fields across
  /// isolate boundaries.
  static Future<dynamic> _decodeJsonInIsolate(String raw) {
    return Isolate.run<dynamic>(() => jsonDecode(raw));
  }
}
