import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/services/demo/truenas_schema_validator.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';

part 'embedded_demo_fixtures_core.dart';
part 'embedded_demo_fixtures_shares_and_heavy.dart';
part 'embedded_demo_fixtures_ops_and_v27.dart';
part 'embedded_demo_http_bridge.dart';
part 'embedded_demo_rpc_core_storage.dart';
part 'embedded_demo_rpc_shares_maintenance.dart';
part 'embedded_demo_rpc_protection.dart';
part 'embedded_demo_rpc_virt_v27.dart';
part 'embedded_demo_rpc_ops_certs.dart';
part 'embedded_demo_rpc_net_boot_sharing.dart';
part 'embedded_demo_rpc_apps_files.dart';
part 'embedded_demo_catalog_and_jobs.dart';

/// Internal peer channel abstraction allowing [EmbeddedDemoTrueNasServer] to
/// serve both real TCP WebSockets (for loopback TLS/integration tests) and pure
/// in-memory Dart streams (for zero-port macOS App Sandbox Demo mode).
abstract interface class _DemoPeerChannel {
  void send(String frame);
  Future<void> close();
}

class _WebSocketDemoPeer implements _DemoPeerChannel {
  _WebSocketDemoPeer(this.socket);
  final WebSocket socket;

  @override
  void send(String frame) => socket.add(frame);

  @override
  Future<void> close() => socket.close();
}

/// Handle returned by [EmbeddedDemoTrueNasServer.attachInMemoryClient] for
/// zero-socket bidirectional JSON-RPC 2.0 messaging.
class DemoInMemorySession {
  DemoInMemorySession._({
    required this.serverToClientFrames,
    required void Function(String frame) onClientFrame,
    required Future<void> Function() onClose,
  })  : _clientFrameHandler = onClientFrame,
        _closeHandler = onClose;

  final Stream<String> serverToClientFrames;
  final void Function(String frame) _clientFrameHandler;
  final Future<void> Function() _closeHandler;

  void sendFromClient(String frame) => _clientFrameHandler(frame);

  Future<void> close() => _closeHandler();
}

class _InMemoryDemoPeer implements _DemoPeerChannel {
  _InMemoryDemoPeer(this._controller, this._onClose);

  final StreamController<String> _controller;
  final void Function() _onClose;
  bool _closed = false;

  @override
  void send(String frame) {
    if (!_closed && !_controller.isClosed) {
      // Deliver asynchronously on a microtask so callers see realistic async
      // JSON-RPC frame ordering matching WebSocket behavior.
      scheduleMicrotask(() {
        if (!_closed && !_controller.isClosed) {
          _controller.add(frame);
        }
      });
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _onClose();
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}

/// Optional data-scale preset for [EmbeddedDemoTrueNasServer].
///
/// Production in-app Demo mode always uses [standard]; tests can select
/// [heavyPowerUser] to stress-test 24 disks, 100 datasets, 500 snapshots,
/// 60 SMB/NFS shares, 40 Docker apps, 10 VMs, and 8 LXC containers.
enum DemoScalePreset {
  standard,
  heavyPowerUser,
}

/// Real in-process JSON-RPC 2.0 WebSocket server emulating TrueNAS 25.10
/// (Goldeye) or 27.0+ with full stateful persistence in memory.
///
/// Used both for PoolDeck's zero-risk "Try Built-in Demo NAS" experience and
/// for deterministic automated integration tests (including optional self-signed
/// TLS via [securityContext]).
class EmbeddedDemoTrueNasServer {
  EmbeddedDemoTrueNasServer({
    this.versionString = 'TrueNAS-25.10.7',
    this.hostname = 'home-truenas-demo',
    this.validUsername = 'truenas_admin',
    this.validPassword = 'demo-password',
    this.validApiKeys = const {'1-demo-pooldeck-key'},
    this.securityContext,
    this.simulateDegradedTank = false,
    this.appsPoolConfigured = true,
    this.simulateReadOnlyUser = false,
    this.requireTwoFactor = false,
    this.validOtpCode = '123456',
    this.simulatedMethodSchemaOverrides = const {},
    this.simulatedRemovedMethods = const {},
    this.strictSchemaValidator,
    this.scalePreset = DemoScalePreset.standard,
  }) {
    _apiKeys.addAll(validApiKeys);
    _resetFixtures();
  }

  final String versionString;
  final String hostname;
  final String validUsername;
  final String validPassword;
  final Set<String> validApiKeys;
  final SecurityContext? securityContext;
  final bool simulateDegradedTank;
  final bool appsPoolConfigured;
  final bool simulateReadOnlyUser;
  final bool requireTwoFactor;
  final String validOtpCode;
  final Map<String, dynamic> simulatedMethodSchemaOverrides;
  final Set<String> simulatedRemovedMethods;

  /// Optional official TrueNAS JSON Schema validator injected by tests to
  /// eliminate "mock mirrors bug" false greens. Left `null` in production
  /// in-app Demo mode so schema JSON fixtures add zero bytes to app bundles.
  final StrictTrueNasSchemaValidator? strictSchemaValidator;
  final DemoScalePreset scalePreset;

  final Set<String> _apiKeys = {};
  final Set<String> _ephemeralAuthTokens = {};
  final Set<String> _reconnectTokens = {};
  final Set<_DemoPeerChannel> _downgradedReadOnlySockets = {};
  int _nextTokenSeq = 1;

  bool get isV27OrNewer =>
      TrueNasVersion.tryParse(versionString)?.isAtLeast(27, 0) ?? false;

  int get downgradedReadOnlyCount => _downgradedReadOnlySockets.length;
  int lastBulkUpgradeCount = 0;
  int lastReconnectTokenAuthCount = 0;
  final List<Map<String, dynamic>> _alerts = [];
  final List<Map<String, dynamic>> _pools = [];
  final List<Map<String, dynamic>> _disks = [];
  final List<Map<String, dynamic>> _datasets = [];
  final List<Map<String, dynamic>> _smbShares = [];
  final List<Map<String, dynamic>> _users = [];
  final List<Map<String, dynamic>> _snapshots = [];
  final List<Map<String, dynamic>> _snapshotTasks = [];
  final List<Map<String, dynamic>> _apps = [];
  String? _dockerPool;
  final Map<String, Map<String, dynamic>> _acls = {};
  final Map<int, Map<String, dynamic>> _jobs = {};
  final Map<String, Uint8List> _demoFiles = {};
  final Set<String> _demoDirs = {};
  final Map<int, List<int>> _downloadPayloadsByJobId = {};
  final Map<String, List<String>> _appRollbackVersions = {};
  final Map<String, Map<String, dynamic>> _appConfigs = {};
  final Set<String> _upToDateImageApps = {};
  final List<Map<String, dynamic>> _services = [];
  final List<Map<String, dynamic>> _scrubTasks = [];
  final List<Map<String, dynamic>> _alertServices = [];
  final List<Map<String, dynamic>> _ntpServers = [];
  final List<Map<String, dynamic>> _apiKeyRecords = [];
  // Stateful collections (Data Protection, Sharing, Accounts, Pool Lifecycle)
  final List<Map<String, dynamic>> _cloudCredentials = [];
  final List<Map<String, dynamic>> _cloudSyncTasks = [];
  final List<Map<String, dynamic>> _cloudBackupTasks = [];
  final List<Map<String, dynamic>> _keychainCredentials = [];
  final List<Map<String, dynamic>> _replicationTasks = [];
  final List<Map<String, dynamic>> _rsyncTasks = [];
  final Map<String, List<Map<String, dynamic>>> _smbShareAcls = {};
  final List<Map<String, dynamic>> _nfsShares = [];
  final List<Map<String, dynamic>> _groups = [];
  final List<Map<String, dynamic>> _importablePools = [];
  final Map<int, bool> _poolUpgradedState = {};
  // Stateful collections (VMs, Incus RO, Anti-Lockout Network, Cron/Init, Boot Envs)
  final List<Map<String, dynamic>> _vms = [];
  final List<Map<String, dynamic>> _vmDevices = [];
  final List<Map<String, dynamic>> _experimentalInstances = [];
  List<Map<String, dynamic>> _committedInterfaces = [];
  List<Map<String, dynamic>> _stagedInterfaces = [];
  bool _hasPendingNetworkChanges = false;
  DateTime? _networkCheckinDeadline;
  Map<String, dynamic> _networkGlobalConfig = {};
  final List<Map<String, dynamic>> _staticRoutes = [];
  final List<Map<String, dynamic>> _cronJobs = [];
  final List<Map<String, dynamic>> _initScripts = [];
  final List<Map<String, dynamic>> _bootEnvs = [];
  int _nextVmId = 10;
  int _nextVmDeviceId = 100;
  int _nextRouteId = 10;
  int _nextCronId = 10;
  int _nextInitScriptId = 10;
  int _configUploadCount = 0;
  // Stateful collections (TLS Certificates & ACME DNS Authenticators)
  final List<Map<String, dynamic>> _certificates = [];
  final List<Map<String, dynamic>> _acmeAuthenticators = [];
  int _nextCertId = 10;
  int _nextAcmeId = 10;
  // TrueNAS 27.0+ stateful collections (LXC Containers, WebShare, Native S3)
  final List<Map<String, dynamic>> _lxcContainers = [];
  Map<String, dynamic> _lxcConfig = {};
  Map<String, dynamic> _webShareConfig = {};
  final List<Map<String, dynamic>> _webShares = [];
  Map<String, dynamic> _s3Config = {};
  final List<Map<String, dynamic>> _s3Buckets = [];
  final List<Map<String, dynamic>> _s3AccessKeys = [];
  int _nextWebShareId = 10;
  int _nextS3BucketId = 10;
  int _nextS3KeyId = 10;
  Map<String, dynamic> _mailConfig = {};
  Map<String, dynamic> _alertClasses = {};
  Map<String, dynamic> _upsConfig = {};
  Map<String, dynamic> _sshConfig = {};
  Map<String, dynamic> _smbConfig = {};
  Map<String, dynamic> _nfsConfig = {};
  Map<String, dynamic> _ftpConfig = {};
  Map<String, dynamic> _twoFactorConfig = {};
  Map<String, dynamic> _systemGeneralConfig = {};
  int _nextScrubId = 10;
  int _nextAlertServiceId = 10;
  int _nextNtpId = 10;
  int _nextApiKeyId = 10;
  int _nextCloudCredId = 10;
  int _nextCloudSyncId = 10;
  int _nextCloudBackupId = 10;
  int _nextKeychainId = 10;
  int _nextReplicationId = 10;
  int _nextRsyncId = 10;
  int _nextNfsId = 10;
  int _nextGroupId = 50;
  int _nextGid = 3100;
  final Set<_DemoPeerChannel> _clients = {};
  final Map<_DemoPeerChannel, Set<String>> _subscriptions = {};
  final Map<String, String> _subIdToCollection = {};
  int _nextSubId = 1;
  int _nextJobId = 100;
  int _nextPoolId = 10;
  int _nextUserId = 40;
  int _nextUid = 3000;
  int _nextShareId = 10;

  HttpServer? _server;

  int get port => _server?.port ?? 0;
  bool get isRunning => _server != null;
  bool get isTls => securityContext != null;

  Uri get wsUri => Uri(
        scheme: isTls ? 'wss' : 'ws',
        host: '127.0.0.1',
        port: port,
        path: '/api/current',
      );

  void _resetFixtures() {
    _seedCoreStorageFixtures();
    _seedSharesAppsAndOpsFixtures();
    _seedProtectionVirtAndV27Fixtures();
  }

  static List<Map<String, dynamic>> _cloneListOfMaps(
    List<Map<String, dynamic>> src,
  ) =>
      src
          .map((m) => jsonDecode(jsonEncode(m)) as Map<String, dynamic>)
          .toList();

  Future<void> start({int port = 0}) async {
    if (_server != null) return;
    if (securityContext != null) {
      _server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        port,
        securityContext!,
      );
    } else {
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    }

    _server!.listen((HttpRequest request) async {
      if (request.uri.path == '/api/current' &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        // Closed via `_clients` in `stop()` / `disconnectAllClients()`.
        // ignore: close_sinks
        final socket = await WebSocketTransformer.upgrade(request);
        final peer = _WebSocketDemoPeer(socket);
        _clients.add(peer);
        _subscriptions[peer] = {};
        var isAuthenticated = false;
        var awaitingOtp = false;

        socket.listen(
          (dynamic raw) {
            if (raw is! String) return;
            _handleFrame(
              peer,
              raw,
              isAuthenticated: () => isAuthenticated,
              markAuthenticated: () {
                isAuthenticated = true;
                awaitingOtp = false;
              },
              isAwaitingOtp: () => awaitingOtp,
              markAwaitingOtp: () => awaitingOtp = true,
            );
          },
          onDone: () {
            _clients.remove(peer);
            _subscriptions.remove(peer);
          },
          onError: (_) {
            _clients.remove(peer);
            _subscriptions.remove(peer);
          },
        );
      } else if (request.uri.path.startsWith('/_download/')) {
        final payload = handleInMemoryDownload(request.uri.path);
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.binary
          ..add(payload);
        await request.response.close();
      } else if (request.uri.path == '/_upload' && request.method == 'POST') {
        await _handleHttpUpload(request);
      } else {
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.text
          ..write('PoolDeck Embedded TrueNAS Demo Server ($versionString)');
        await request.response.close();
      }
    });
  }

  /// Attaches a pure in-memory JSON-RPC client directly to this server's state
  /// machine WITHOUT binding any TCP port or starting an [HttpServer].
  DemoInMemorySession attachInMemoryClient() {
    // Closed via `_InMemoryDemoPeer.close()` and `stop()`.
    // ignore: close_sinks
    final controller = StreamController<String>();
    var isAuthenticated = false;
    var awaitingOtp = false;
    late final _InMemoryDemoPeer peer;
    peer = _InMemoryDemoPeer(controller, () {
      _clients.remove(peer);
      _subscriptions.remove(peer);
    });
    _clients.add(peer);
    _subscriptions[peer] = {};

    return DemoInMemorySession._(
      serverToClientFrames: controller.stream,
      onClientFrame: (raw) {
        _handleFrame(
          peer,
          raw,
          isAuthenticated: () => isAuthenticated,
          markAuthenticated: () {
            isAuthenticated = true;
            awaitingOtp = false;
          },
          isAwaitingOtp: () => awaitingOtp,
          markAwaitingOtp: () => awaitingOtp = true,
        );
      },
      onClose: () => peer.close(),
    );
  }


  static List<Uint8List> _splitMultipart(Uint8List data, List<int> delim) {
    final out = <Uint8List>[];
    var start = _indexOfSequence(data, delim, 0);
    while (start >= 0) {
      var partStart = start + delim.length;
      if (partStart + 1 < data.length &&
          data[partStart] == 45 &&
          data[partStart + 1] == 45) {
        break; // closing `--`
      }
      if (partStart + 1 < data.length &&
          data[partStart] == 13 &&
          data[partStart + 1] == 10) {
        partStart += 2;
      }
      final next = _indexOfSequence(data, delim, partStart);
      if (next < 0) break;
      out.add(Uint8List.sublistView(data, partStart, next));
      start = next;
    }
    return out;
  }

  static int _indexOfSequence(List<int> haystack, List<int> needle, [int start = 0]) {
    if (needle.isEmpty || haystack.length - start < needle.length) return -1;
    outer:
    for (var i = start; i <= haystack.length - needle.length; i++) {
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) continue outer;
      }
      return i;
    }
    return -1;
  }

  Future<void> stop() async {
    for (final client in List.of(_clients)) {
      try {
        await client.close();
      } catch (_) {}
    }
    _clients.clear();
    _subscriptions.clear();
    await _server?.close(force: true);
    _server = null;
  }

  /// Drops all active client WebSocket connections without stopping the server,
  /// simulating mobile OS background suspension or transient LAN disconnects.
  Future<void> disconnectAllClients() async {
    for (final client in List.of(_clients)) {
      try {
        await client.close();
      } catch (_) {}
    }
    _clients.clear();
    _subscriptions.clear();
    _downgradedReadOnlySockets.clear();
  }

  /// Injects an additional SMB share (e.g. a subdirectory share) for tests.
  void addDemoSmbShare(Map<String, dynamic> share) {
    _smbShares.add(Map<String, dynamic>.from(share));
  }

  /// Injects a virtual directory & optional file into the demo filesystem.
  void addDemoDirectory(String dirPath) {
    _demoDirs.add(dirPath);
  }

  void addDemoFile(String filePath, List<int> bytes) {
    _demoFiles[filePath] = Uint8List.fromList(bytes);
  }

  void _send(_DemoPeerChannel socket, Map<String, dynamic> payload) {
    try {
      socket.send(jsonEncode(payload));
    } catch (_) {}
  }

  void _broadcastCollectionUpdate(
    String collection,
    Map<String, dynamic> fields,
  ) {
    final msg = {
      'jsonrpc': '2.0',
      'method': 'collection_update',
      'params': {
        'collection': collection,
        'msg': 'changed',
        'fields': fields,
      },
    };
    for (final client in List.of(_clients)) {
      if (_subscriptions[client]?.contains(collection) ?? false) {
        _send(client, msg);
      }
    }
  }

  void _handleFrame(
    _DemoPeerChannel socket,
    String raw, {
    required bool Function() isAuthenticated,
    required void Function() markAuthenticated,
    required bool Function() isAwaitingOtp,
    required void Function() markAwaitingOtp,
  }) {
    final Map<String, dynamic> req;
    try {
      req = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return;
    }

    final id = req['id'];
    final method = req['method']?.toString() ?? '';
    final params = (req['params'] is List) ? req['params'] as List : const [];

    void replyOk(dynamic result) =>
        _send(socket, {'jsonrpc': '2.0', 'id': id, 'result': result});

    void replyErr(int code, String message) => _send(socket, {
          'jsonrpc': '2.0',
          'id': id,
          'error': {'code': code, 'message': message},
        });

    // Unauthenticated methods permitted before login (matches real TrueNAS 25.10!)
    const unauthMethods = <String>{
      'core.ping',
      'auth.login_with_api_key',
      'auth.login_ex',
      'auth.login_ex_continue',
    };
    if (unauthMethods.contains(method) && strictSchemaValidator != null) {
      final violation = strictSchemaValidator!.validateCall(
        method: method,
        params: params,
        isReadOnlySession: false,
        simulatedRemovedMethods: simulatedRemovedMethods,
      );
      if (violation != null) {
        replyErr(violation.code, violation.toString());
        return;
      }
    }

    switch (method) {
      case 'core.ping':
        replyOk('pong');
        return;
      case 'auth.login_with_api_key':
        final key = params.isNotEmpty ? params.first.toString() : '';
        if (_apiKeys.contains(key)) {
          markAuthenticated();
          replyOk(true);
        } else {
          replyOk(false);
        }
        return;
      case 'auth.login_ex':
        final payload =
            params.isNotEmpty && params.first is Map ? params.first as Map : {};
        final mech = payload['mechanism']?.toString();
        final loginOpts = payload['login_options'] is Map
            ? payload['login_options'] as Map
            : const <dynamic, dynamic>{};
        final wantsReconnectToken = loginOpts['reconnect_token'] == true;
        if (wantsReconnectToken && !isV27OrNewer) {
          replyErr(
            -32602,
            '[EINVAL] auth_login_ex.login_options: Additional properties are not allowed (reconnect_token)',
          );
          return;
        }
        Map<String, dynamic> buildSuccessResp() {
          final resp = <String, dynamic>{'response_type': 'SUCCESS'};
          if (isV27OrNewer && wantsReconnectToken) {
            final rt = 'v27-rt-${_nextTokenSeq++}';
            _reconnectTokens.add(rt);
            resp['reconnect_token'] = rt;
          }
          return resp;
        }

        if (mech == 'PASSWORD_PLAIN') {
          final ok = payload['username'] == validUsername &&
              payload['password'] == validPassword;
          if (!ok) {
            replyOk({'response_type': 'AUTH_ERR'});
            return;
          }
          if (requireTwoFactor) {
            markAwaitingOtp();
            replyOk({'response_type': 'OTP_REQUIRED'});
            return;
          }
          markAuthenticated();
          _downgradedReadOnlySockets.remove(socket);
          replyOk(buildSuccessResp());
          return;
        }
        if (mech == 'API_KEY_PLAIN') {
          final ok = _apiKeys.contains(payload['api_key']?.toString());
          if (ok) {
            markAuthenticated();
            _downgradedReadOnlySockets.remove(socket);
            replyOk(buildSuccessResp());
          } else {
            replyOk({'response_type': 'AUTH_ERR'});
          }
          return;
        }
        if (mech == 'TOKEN_PLAIN' && isV27OrNewer) {
          final token = payload['token']?.toString() ?? '';
          if (_reconnectTokens.contains(token)) {
            lastReconnectTokenAuthCount++;
            markAuthenticated();
            _downgradedReadOnlySockets.remove(socket);
            replyOk(buildSuccessResp());
          } else {
            replyOk({'response_type': 'EXPIRED'});
          }
          return;
        }
        replyErr(-32602, 'Unsupported auth mechanism: $mech');
        return;
      case 'auth.login_ex_continue':
        final payload =
            params.isNotEmpty && params.first is Map ? params.first as Map : {};
        final mech = payload['mechanism']?.toString();
        final otp = payload['otp_token']?.toString().trim() ?? '';
        final loginOpts = payload['login_options'] is Map
            ? payload['login_options'] as Map
            : const <dynamic, dynamic>{};
        final wantsReconnectToken = loginOpts['reconnect_token'] == true;
        if (isAwaitingOtp() && mech == 'OTP_TOKEN' && otp == validOtpCode) {
          markAuthenticated();
          _downgradedReadOnlySockets.remove(socket);
          final resp = <String, dynamic>{'response_type': 'SUCCESS'};
          if (isV27OrNewer && wantsReconnectToken) {
            final rt = 'v27-rt-${_nextTokenSeq++}';
            _reconnectTokens.add(rt);
            resp['reconnect_token'] = rt;
          }
          replyOk(resp);
        } else {
          replyOk({'response_type': 'AUTH_ERR'});
        }
        return;
    }

    if (!isAuthenticated()) {
      replyErr(-32001, 'Not authenticated');
      return;
    }

    if (strictSchemaValidator != null) {
      final effectiveReadOnly =
          simulateReadOnlyUser || _downgradedReadOnlySockets.contains(socket);
      final violation = strictSchemaValidator!.validateCall(
        method: method,
        params: params,
        isReadOnlySession: effectiveReadOnly,
        simulatedRemovedMethods: simulatedRemovedMethods,
      );
      if (violation != null) {
        replyErr(violation.code, violation.toString());
        return;
      }
    }

    if (_tryHandleCoreAndStorageRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (_tryHandleSharesAndMaintenanceRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (_tryHandleDataProtectionRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (_tryHandleVirtAndV27Rpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (_tryHandleOpsAndCertsRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (_tryHandleNetBootAndSharingRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (_tryHandleAppsAndFilesRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    replyErr(-32601, 'Method not found: $method');
  }

  /// Generates a genuine, recognizable 240x150 warm teal-sunset landscape PNG
  /// purely in Dart (`dart:io` zlib) so Demo Mode inline image preview opens
  /// a crisp graphic instead of a 1x1 pixel dot.
  static Uint8List _generateDemoLandscapePng({
    required int width,
    required int height,
  }) {
    final raw = BytesBuilder(copy: false);
    for (var y = 0; y < height; y++) {
      raw.addByte(0); // filter type 0 (None)
      final ny = y / (height - 1);
      for (var x = 0; x < width; x++) {
        final nx = x / (width - 1);
        int r, g, b;
        // Warm sky gradient (deep twilight blue -> soft coral sunset)
        if (ny < 0.62) {
          final t = ny / 0.62;
          r = (18 + t * 224).round().clamp(0, 255);
          g = (42 + t * 124).round().clamp(0, 255);
          b = (92 + t * 48).round().clamp(0, 255);
          // Glowing sun circle at (0.72, 0.34)
          final dx = (nx - 0.72) * (width / height);
          final dy = ny - 0.34;
          if (dx * dx + dy * dy < 0.015) {
            r = 255;
            g = 232;
            b = 168;
          }
        } else {
          // Teal ocean reflection below horizon
          final t = (ny - 0.62) / 0.38;
          r = (14 + (1 - t) * 24).round().clamp(0, 255);
          g = (118 - t * 46).round().clamp(0, 255);
          b = (138 - t * 38).round().clamp(0, 255);
        }
        // Layered dark teal mountain silhouette
        final ridge1 = 0.62 - 0.22 * (1 - ((nx - 0.30).abs() * 2.5)).clamp(0.0, 1.0);
        final ridge2 = 0.62 - 0.16 * (1 - ((nx - 0.65).abs() * 2.2)).clamp(0.0, 1.0);
        if (ny >= ridge1 && ny < 0.63) {
          r = 19;
          g = 56;
          b = 74;
        } else if (ny >= ridge2 && ny < 0.63) {
          r = 28;
          g = 78;
          b = 96;
        }
        raw
          ..addByte(r)
          ..addByte(g)
          ..addByte(b);
      }
    }

    int crc32(List<int> data) {
      var crc = 0xFFFFFFFF;
      for (final byte in data) {
        crc ^= byte;
        for (var i = 0; i < 8; i++) {
          crc = (crc & 1) != 0 ? (crc >>> 1) ^ 0xEDB88320 : (crc >>> 1);
        }
      }
      return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
    }

    Uint8List chunk(String type, List<int> data) {
      final typeBytes = ascii.encode(type);
      final out = BytesBuilder(copy: false);
      final lenBd = ByteData(4)..setUint32(0, data.length);
      out
        ..add(lenBd.buffer.asUint8List())
        ..add(typeBytes)
        ..add(data);
      final crcInput = <int>[...typeBytes, ...data];
      final crcBd = ByteData(4)..setUint32(0, crc32(crcInput));
      out.add(crcBd.buffer.asUint8List());
      return out.toBytes();
    }

    final ihdr = ByteData(13)
      ..setUint32(0, width)
      ..setUint32(4, height)
      ..setUint8(8, 8) // 8-bit depth
      ..setUint8(9, 2) // RGB color type
      ..setUint8(10, 0)
      ..setUint8(11, 0)
      ..setUint8(12, 0);

    final idat = zlib.encode(raw.toBytes());
    final png = BytesBuilder(copy: false)
      ..add(const [137, 80, 78, 71, 13, 10, 26, 10])
      ..add(chunk('IHDR', ihdr.buffer.asUint8List()))
      ..add(chunk('IDAT', idat))
      ..add(chunk('IEND', const []));
    return png.toBytes();
  }

}
