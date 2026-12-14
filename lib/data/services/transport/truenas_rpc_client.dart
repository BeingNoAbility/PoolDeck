import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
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
/// - Long-running background job tracking via `core.get_jobs`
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

  /// Threshold above which incoming JSON-RPC frames (e.g. 4.6 MB
  /// `core.get_methods` or 573-item `app.available`) are decoded on a
  /// background isolate via `Isolate.run` to keep UI frame times under 16ms.
  static const int kIsolateDecodeThresholdBytes = 65536;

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

  /// When true, blocks EVERY JSON-RPC method outside [kReadOnlyAllowedMethods]
  /// before any frame is written to the WebSocket.
  bool readOnlyEnforced = false;

  /// Explicit transport-layer whitelist permitted in Read-Only Inspection Mode.
  static const Set<String> kReadOnlyAllowedMethods = {
    'core.ping',
    'core.subscribe',
    'core.unsubscribe',
    'core.get_jobs',
    // v0.5 security hardening: 'core.download' is intentionally excluded from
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
    // v0.7 Deep Security & Custom Configuration Audit (strictly read-only)
    'certificate.query',
    'system.general.config',
    'alertservice.query',
    'interface.query',
    'cronjob.query',
    'initshutdownscript.query',
    'sharing.nfs.query',
    // v0.8 Daily Maintenance, Notifications, Services & Security (strictly read-only)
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
    // v0.9 Data Protection, Sharing, Accounts & Pool Lifecycle (strictly read-only)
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
    // v1.0 VMs, Experimental Instances RO, Network Inspection & Boot Environments (strictly read-only)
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
    // v1.1 Runtime API Compatibility Introspection & TLS/ACME Inspection (strictly read-only)
    'core.get_methods',
    'certificate.get_instance',
    'certificate.acme_server_choices',
    'system.general.ui_certificate_choices',
    'acme.dns.authenticator.query',
    'acme.dns.authenticator.authenticator_schemas',
    // v1.3–v1.4 TrueNAS 27.0+ Read-Only Downgrade, Live SMB, LXC, TrueSearch, WebShare & S3 (strictly safe/read-only)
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
    if (!kReadOnlyAllowedMethods.contains(method)) {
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

  /// Subscribes to a TrueNAS middleware event collection via `core.subscribe`.
  Stream<Map<String, dynamic>> subscribe(String eventName) {
    late final StreamController<Map<String, dynamic>> controller;
    controller = StreamController<Map<String, dynamic>>(
      onListen: () async {
        final set = _subscriptions.putIfAbsent(eventName, () => {});
        final isFirst = set.isEmpty;
        set.add(controller);
        final epochAtListen = _transportEpoch;
        if (isFirst && isConnected) {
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
                } catch (_) {}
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

  /// Invokes a long-running TrueNAS job method (returning a numeric Job ID)
  /// and streams live [TrueNasJobProgress] updates until completion.
  ///
  /// Subscribes to `core.get_jobs` *before* invoking [method] so fast jobs
  /// never drop terminal events, uses concurrency-guarded fallback polling,
  /// and immediately surfaces [TrueNasConnectionException] if the underlying
  /// WebSocket disconnects mid-job (preventing infinite hangs).
  Stream<TrueNasJobProgress> callJob(
    String method, [
    List<dynamic> params = const [],
    Duration pollInterval = const Duration(milliseconds: 1500),
    Duration? maxWait,
  ]) async* {
    assertMethodAllowed(method, params);
    final controller = StreamController<TrueNasJobProgress>();
    var finished = false;
    var pollInFlight = false;
    int? targetJobId;
    DateTime? lastPushAt;
    final bufferedEvents = <Map<String, dynamic>>[];
    Timer? pollTimer;
    Timer? maxWaitTimer;
    StreamSubscription<RpcConnectionState>? connSub;

    void failAndClose(Object error) {
      if (finished) return;
      finished = true;
      pollTimer?.cancel();
      maxWaitTimer?.cancel();
      if (!controller.isClosed) {
        if (controller.hasListener) {
          controller.addError(error);
        }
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
      if (!controller.isClosed) {
        controller.add(progress);
      }
      if (progress.isTerminal) {
        finished = true;
        pollTimer?.cancel();
        maxWaitTimer?.cancel();
        unawaited(controller.close());
      }
    }

    connSub = stateStream.listen((state) {
      if (state != RpcConnectionState.connected && !finished) {
        failAndClose(
          TrueNasConnectionException(
            'WebSocket disconnected while tracking TrueNAS job '
            '${targetJobId != null ? "#$targetJobId ($method)" : method}.',
          ),
        );
      }
    });

    final sub = subscribe('core.get_jobs');
    final eventSub = sub.listen(
      (event) {
        final fields = event['fields'];
        if (fields is Map<String, dynamic>) {
          emitJobMap(fields, fromPush: true);
        } else {
          emitJobMap(event, fromPush: true);
        }
      },
      onError: (Object e) {
        if (!isConnected && !finished) {
          failAndClose(
            TrueNasConnectionException(
              'Job subscription interrupted for $method: $e',
              cause: e,
            ),
          );
        }
      },
      onDone: () {
        if (!isConnected && !finished) {
          failAndClose(
            TrueNasConnectionException(
              'Job event stream closed before $method finished.',
            ),
          );
        }
      },
    );

    try {
      final rawJobId = await call(method, params);
      if (rawJobId is! num) {
        throw TrueNasConnectionException(
          'Expected numeric job ID from $method, received $rawJobId',
        );
      }
      targetJobId = rawJobId.toInt();

      // Replay any push events that arrived while awaiting the job ID.
      if (bufferedEvents.isNotEmpty) {
        final replay = List<Map<String, dynamic>>.from(bufferedEvents);
        bufferedEvents.clear();
        for (final m in replay) {
          emitJobMap(m, fromPush: true);
        }
      }

      if (!finished && !isConnected) {
        failAndClose(
          TrueNasConnectionException(
            'WebSocket disconnected before polling job #$targetJobId ($method).',
          ),
        );
      }

      if (maxWait != null && !finished) {
        maxWaitTimer = Timer(maxWait, () {
          failAndClose(
            TrueNasConnectionException(
              'Timed out after ${maxWait.inSeconds}s waiting for job #$targetJobId ($method).',
            ),
          );
        });
      }

      Future<void> pollOnce({bool isPeriodic = false}) async {
        if (finished || pollInFlight) return;
        if (!isConnected) {
          failAndClose(
            TrueNasConnectionException(
              'WebSocket disconnected while polling TrueNAS job #$targetJobId ($method).',
            ),
          );
          return;
        }
        if (isPeriodic &&
            lastPushAt != null &&
            DateTime.now().difference(lastPushAt!) < pollInterval) {
          return;
        }
        pollInFlight = true;
        try {
          final jobs = await call('core.get_jobs', [
            [
              ['id', '=', targetJobId],
            ],
          ]);
          if (jobs is List && jobs.isNotEmpty && jobs.first is Map) {
            emitJobMap(Map<String, dynamic>.from(jobs.first as Map));
          }
        } catch (e) {
          if (!finished && !controller.isClosed) {
            failAndClose(e);
          }
        } finally {
          pollInFlight = false;
        }
      }

      // Immediately query once in case the job already finished before subscribe.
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
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }

  /// Tracks an already-created TrueNAS job by [jobId] (e.g. returned from
  /// `core.download`, `POST /_upload`, or an RPC `@job` call), with full
  /// disconnect detection and optional [maxWait].
  Stream<TrueNasJobProgress> trackJobById(
    int jobId, {
    String methodLabel = 'job',
    Duration pollInterval = const Duration(milliseconds: 500),
    Duration? maxWait,
  }) async* {
    if (!isConnected) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }

    final controller = StreamController<TrueNasJobProgress>();
    var finished = false;
    var pollInFlight = false;
    DateTime? lastPushAt;
    Timer? pollTimer;
    Timer? maxWaitTimer;
    StreamSubscription<RpcConnectionState>? connSub;

    void failAndClose(Object error) {
      if (finished) return;
      finished = true;
      pollTimer?.cancel();
      maxWaitTimer?.cancel();
      if (!controller.isClosed) {
        if (controller.hasListener) {
          controller.addError(error);
        }
        unawaited(controller.close());
      }
    }

    void emitJobMap(Map<String, dynamic> map, {bool fromPush = false}) {
      if (finished) return;
      final progress = TrueNasJobProgress.fromJson(map);
      if (progress.jobId != jobId) return;
      if (fromPush) lastPushAt = DateTime.now();
      if (!controller.isClosed) {
        controller.add(progress);
      }
      if (progress.isTerminal) {
        finished = true;
        pollTimer?.cancel();
        maxWaitTimer?.cancel();
        unawaited(controller.close());
      }
    }

    connSub = stateStream.listen((state) {
      if (state != RpcConnectionState.connected && !finished) {
        failAndClose(
          TrueNasConnectionException(
            'WebSocket disconnected while tracking TrueNAS job #$jobId ($methodLabel).',
          ),
        );
      }
    });

    final sub = subscribe('core.get_jobs');
    final eventSub = sub.listen(
      (event) {
        final fields = event['fields'];
        if (fields is Map<String, dynamic>) {
          emitJobMap(fields, fromPush: true);
        } else {
          emitJobMap(event, fromPush: true);
        }
      },
      onError: (_) {
        if (!isConnected && !finished) {
          failAndClose(
            TrueNasConnectionException(
              'Job stream interrupted for #$jobId ($methodLabel).',
            ),
          );
        }
      },
    );

    try {
      if (maxWait != null) {
        maxWaitTimer = Timer(maxWait, () {
          failAndClose(
            TrueNasConnectionException(
              'Timed out after ${maxWait.inSeconds}s waiting for job #$jobId ($methodLabel).',
            ),
          );
        });
      }

      Future<void> pollOnce({bool isPeriodic = false}) async {
        if (finished || pollInFlight) return;
        if (!isConnected) {
          failAndClose(
            TrueNasConnectionException(
              'WebSocket disconnected while polling TrueNAS job #$jobId ($methodLabel).',
            ),
          );
          return;
        }
        if (isPeriodic &&
            lastPushAt != null &&
            DateTime.now().difference(lastPushAt!) < pollInterval) {
          return;
        }
        pollInFlight = true;
        try {
          final jobs = await call('core.get_jobs', [
            [
              ['id', '=', jobId],
            ],
          ]);
          if (jobs is List && jobs.isNotEmpty && jobs.first is Map) {
            emitJobMap(Map<String, dynamic>.from(jobs.first as Map));
          }
        } catch (e) {
          if (!finished && !controller.isClosed) {
            failAndClose(e);
          }
        } finally {
          pollInFlight = false;
        }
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
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }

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

  /// Top-level/static helper with ZERO `this` closure capture so `Isolate.run`
  /// never attempts to send `WebSocket` / `StreamController` fields across
  /// isolate boundaries.
  static Future<dynamic> _decodeJsonInIsolate(String raw) {
    return Isolate.run<dynamic>(() => jsonDecode(raw));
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
            } catch (_) {}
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

  void _handleSocketError(Object error) {
    // Synchronously detach transport & transition state BEFORE failing pending
    // completers so listeners/callbacks reacting to the disconnect cannot
    // enqueue orphaned RPC requests onto the dying socket.
    _transportEpoch++;
    _pingTimer?.cancel();
    _pingTimer = null;
    _transport = null;
    _socket = null;
    _connectedUri = null;
    _subscriptionServerIds.clear();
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
    _transportEpoch++;
    _pingTimer?.cancel();
    _pingTimer = null;
    _transport = null;
    _socket = null;
    _connectedUri = null;
    _subscriptionServerIds.clear();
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
    // Phase 1 (synchronous, before any await): increment epoch, detach all
    // transport handles, transition state, and fail all pending calls. This
    // closes the async teardown race where background/unawaited calls could
    // pass `isConnected` and insert orphaned entries into `_pending` while
    // `sub.cancel()` or `transport.close()` is awaiting.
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

    // Phase 2 (async): release underlying stream & socket handles.
    try {
      await subCancel;
    } catch (_) {}
    try {
      socket?.pingInterval = null;
      await transport?.close().timeout(
            const Duration(milliseconds: 500),
            onTimeout: () => null,
          );
    } catch (_) {}
    httpClient?.close(force: true);
  }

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
