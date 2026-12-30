import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/services/demo/demo_server_state.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_fixtures_core.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_fixtures_ops_and_v27.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_fixtures_shares_and_heavy.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_http_bridge.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_rpc_apps_files.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_rpc_core_storage.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_rpc_net_boot_sharing.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_rpc_ops_certs.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_rpc_protection.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_rpc_shares_maintenance.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_rpc_virt_v27.dart';

export 'package:pooldeck/data/services/demo/demo_server_state.dart'
    show DemoPeerChannel, DemoServerState;
export 'package:pooldeck/data/services/demo/embedded_demo_http_bridge.dart'
    show EmbeddedDemoHttpBridge;

class _WebSocketDemoPeer implements DemoPeerChannel {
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

class _InMemoryDemoPeer implements DemoPeerChannel {
  _InMemoryDemoPeer(this._controller, this._onClose);

  final StreamController<String> _controller;
  final void Function() _onClose;
  bool _closed = false;

  @override
  void send(String frame) {
    if (!_closed && !_controller.isClosed) {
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
enum DemoScalePreset {
  standard,
  heavyPowerUser,
}

/// Real in-process JSON-RPC 2.0 WebSocket server emulating TrueNAS 25.10
/// (Goldeye) or 27.0+ with full stateful persistence in memory.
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
    this.simulateRevokedApiKeys = false,
    this.simulatedMethodSchemaOverrides = const {},
    this.simulatedRemovedMethods = const {},
    this.onBeforeDispatch,
    this.methodsSchemaBuilder,
    this.scalePreset = DemoScalePreset.standard,
  }) {
    state.apiKeys.addAll(validApiKeys);
    _resetFixtures();
    initCrudAndConfigHandlers();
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
  bool simulateRevokedApiKeys;
  final Map<String, dynamic> simulatedMethodSchemaOverrides;
  final Set<String> simulatedRemovedMethods;

  final ({int code, String message})? Function(
    String method,
    List<dynamic> params, {
    required bool isReadOnlySession,
  })? onBeforeDispatch;

  final Map<String, dynamic> Function({required bool isReadOnlySession})?
      methodsSchemaBuilder;
  final DemoScalePreset scalePreset;

  final DemoServerState state = DemoServerState();

  bool get isV27OrNewer =>
      TrueNasVersion.tryParse(versionString)?.isAtLeast(27, 0) ?? false;

  int get downgradedReadOnlyCount => state.downgradedReadOnlySockets.length;
  int get activeClientCount => state.clients.length;
  int lastBulkUpgradeCount = 0;
  int lastReconnectTokenAuthCount = 0;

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
    seedCoreStorageFixtures();
    seedSharesAppsAndOpsFixtures();
    seedProtectionVirtAndV27Fixtures();
  }

  Future<void> start({int port = 0}) async {
    if (_server != null) return;
    _server = securityContext != null
        ? await HttpServer.bindSecure(
            InternetAddress.loopbackIPv4,
            port,
            securityContext!,
          )
        : await HttpServer.bind(InternetAddress.loopbackIPv4, port);

    _server!.listen((HttpRequest request) async {
      if (request.uri.path == '/api/current' &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        // Closed via `state.clients` in `stop()` / `disconnectAllClients()`.
        // ignore: close_sinks
        final socket = await WebSocketTransformer.upgrade(request);
        final peer = _WebSocketDemoPeer(socket);
        state.clients.add(peer);
        state.subscriptions[peer] = {};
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
            state.clients.remove(peer);
            state.subscriptions.remove(peer);
            state.reconnectTokenOwners.removeWhere((_, owner) => owner == peer);
          },
          onError: (_) {
            state.clients.remove(peer);
            state.subscriptions.remove(peer);
            state.reconnectTokenOwners.removeWhere((_, owner) => owner == peer);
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
        await handleHttpUpload(request);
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
      state.clients.remove(peer);
      state.subscriptions.remove(peer);
      state.reconnectTokenOwners.removeWhere((_, owner) => owner == peer);
    });
    state.clients.add(peer);
    state.subscriptions[peer] = {};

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

  Future<void> stop() async {
    for (final client in List.of(state.clients)) {
      try {
        await client.close();
      } catch (_) {}
    }
    state.clients.clear();
    state.subscriptions.clear();
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> disconnectAllClients() async {
    for (final client in List.of(state.clients)) {
      try {
        await client.close();
      } catch (_) {}
    }
    state.clients.clear();
    state.subscriptions.clear();
    state.downgradedReadOnlySockets.clear();
  }

  /// Simulates server-side API key revocation in tests. When [apiKey] is null,
  /// rejects all API key auth attempts (`auth.login_with_api_key` and
  /// `API_KEY_PLAIN`) with a TrueNAS authentication error; otherwise revokes
  /// only [apiKey].
  void revokeApiKeyForTest([String? apiKey]) {
    if (apiKey == null) {
      simulateRevokedApiKeys = true;
      state.apiKeys.clear();
    } else {
      state.apiKeys.remove(apiKey);
    }
  }

  void addDemoSmbShare(Map<String, dynamic> share) {
    state.smbShares.add(Map<String, dynamic>.from(share));
  }

  void addDemoDirectory(String dirPath) => state.demoDirs.add(dirPath);

  void addDemoFile(String filePath, List<int> bytes) {
    state.demoFiles[filePath] = Uint8List.fromList(bytes);
  }

  void sendFrame(DemoPeerChannel socket, Map<String, dynamic> payload) {
    try {
      socket.send(jsonEncode(payload));
    } catch (_) {}
  }

  void broadcastCollectionUpdate(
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
    for (final client in List.of(state.clients)) {
      if (state.subscriptions[client]?.contains(collection) ?? false) {
        sendFrame(client, msg);
      }
    }
  }

  void _handleFrame(
    DemoPeerChannel socket,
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
        sendFrame(socket, {'jsonrpc': '2.0', 'id': id, 'result': result});
    void replyErr(int code, String message) => sendFrame(socket, {
          'jsonrpc': '2.0',
          'id': id,
          'error': {'code': code, 'message': message},
        });

    if (_tryHandleUnauthenticatedRpc(
      socket: socket,
      method: method,
      params: params,
      markAuthenticated: markAuthenticated,
      isAwaitingOtp: isAwaitingOtp,
      markAwaitingOtp: markAwaitingOtp,
      replyOk: replyOk,
      replyErr: replyErr,
    )) {
      return;
    }

    if (!isAuthenticated()) {
      replyErr(-32001, 'Not authenticated');
      return;
    }

    if (onBeforeDispatch != null) {
      final effectiveReadOnly = simulateReadOnlyUser ||
          state.downgradedReadOnlySockets.contains(socket);
      final err = onBeforeDispatch!(
        method,
        params,
        isReadOnlySession: effectiveReadOnly,
      );
      if (err != null) {
        replyErr(err.code, err.message);
        return;
      }
    }

    for (final table in state.crudTables) {
      if (table.tryHandle(
        method,
        params,
        isV27OrNewer: isV27OrNewer,
        replyOk: replyOk,
        replyErr: replyErr,
      )) {
        return;
      }
    }
    for (final cfg in state.configSingletons) {
      if (cfg.tryHandle(
        method,
        params,
        isV27OrNewer: isV27OrNewer,
        replyOk: replyOk,
        replyErr: replyErr,
      )) {
        return;
      }
    }
    if (tryHandleCoreAndStorageRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (tryHandleSharesAndMaintenanceRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (tryHandleDataProtectionRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (tryHandleVirtAndV27Rpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (tryHandleOpsAndCertsRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (tryHandleNetBootAndSharingRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    if (tryHandleAppsAndFilesRpc(socket, method, params, replyOk, replyErr)) {
      return;
    }
    replyErr(-32601, 'Method not found: $method');
  }

  Map<String, dynamic> _buildAuthSuccessResp(
    DemoPeerChannel socket, {
    required bool wantsReconnectToken,
  }) {
    final resp = <String, dynamic>{'response_type': 'SUCCESS'};
    if (isV27OrNewer && wantsReconnectToken) {
      final rt = 'v27-rt-${state.nextTokenSeq++}';
      state.reconnectTokens.add(rt);
      state.reconnectTokenOwners[rt] = socket;
      if (simulateReadOnlyUser ||
          state.downgradedReadOnlySockets.contains(socket)) {
        state.taintedReadOnlyReconnectTokens.add(rt);
      }
      resp['reconnect_token'] = rt;
    }
    return resp;
  }

  bool _tryHandleUnauthenticatedRpc({
    required DemoPeerChannel socket,
    required String method,
    required List<dynamic> params,
    required void Function() markAuthenticated,
    required bool Function() isAwaitingOtp,
    required void Function() markAwaitingOtp,
    required void Function(dynamic result) replyOk,
    required void Function(int code, String message) replyErr,
  }) {
    const unauthMethods = <String>{
      'core.ping',
      'auth.login_with_api_key',
      'auth.login_ex',
      'auth.login_ex_continue',
    };
    if (!unauthMethods.contains(method)) return false;

    if (onBeforeDispatch != null) {
      final err = onBeforeDispatch!(method, params, isReadOnlySession: false);
      if (err != null) {
        replyErr(err.code, err.message);
        return true;
      }
    }

    if (method == 'core.ping') {
      replyOk('pong');
      return true;
    }
    if (method == 'auth.login_with_api_key') {
      final key = params.isNotEmpty ? params.first.toString() : '';
      if (simulateRevokedApiKeys) {
        replyErr(-32001, 'Invalid API key (revoked)');
      } else if (state.apiKeys.contains(key)) {
        markAuthenticated();
        replyOk(true);
      } else {
        replyOk(false);
      }
      return true;
    }
    final payload =
        params.isNotEmpty && params.first is Map ? params.first as Map : {};
    final mech = payload['mechanism']?.toString();
    final loginOpts = payload['login_options'] is Map
        ? payload['login_options'] as Map
        : const <dynamic, dynamic>{};
    final wantsReconnectToken = loginOpts['reconnect_token'] == true;
    Map<String, dynamic> buildSuccessResp() => _buildAuthSuccessResp(
          socket,
          wantsReconnectToken: wantsReconnectToken,
        );

    if (method == 'auth.login_ex_continue') {
      final otp = payload['otp_token']?.toString().trim() ?? '';
      if (isAwaitingOtp() && mech == 'OTP_TOKEN' && otp == validOtpCode) {
        markAuthenticated();
        state.downgradedReadOnlySockets.remove(socket);
        replyOk(buildSuccessResp());
      } else {
        replyOk({'response_type': 'AUTH_ERR'});
      }
      return true;
    }

    if (wantsReconnectToken && !isV27OrNewer) {
      replyErr(
        -32602,
        '[EINVAL] auth_login_ex.login_options: Additional properties are not allowed (reconnect_token)',
      );
      return true;
    }
    if (mech == 'PASSWORD_PLAIN') {
      final ok = payload['username'] == validUsername &&
          payload['password'] == validPassword;
      if (!ok) {
        replyOk({'response_type': 'AUTH_ERR'});
      } else if (requireTwoFactor) {
        markAwaitingOtp();
        replyOk({'response_type': 'OTP_REQUIRED'});
      } else {
        markAuthenticated();
        state.downgradedReadOnlySockets.remove(socket);
        replyOk(buildSuccessResp());
      }
    } else if (mech == 'API_KEY_PLAIN') {
      if (!simulateRevokedApiKeys &&
          state.apiKeys.contains(payload['api_key']?.toString())) {
        markAuthenticated();
        state.downgradedReadOnlySockets.remove(socket);
        replyOk(buildSuccessResp());
      } else {
        replyOk({'response_type': 'AUTH_ERR'});
      }
    } else if (mech == 'TOKEN_PLAIN' && isV27OrNewer) {
      final token = payload['token']?.toString() ?? '';
      // Model real TrueNAS 27 `generate_token_impl(single_use=True)` &
      // `Token.root_credentials` binding: consume token on use, and if the
      // parent session called `privilege.become_readonly`, inherit READONLY_ADMIN!
      if (state.reconnectTokens.remove(token)) {
        final taintedReadOnly =
            state.taintedReadOnlyReconnectTokens.remove(token);
        state.reconnectTokenOwners.remove(token);
        lastReconnectTokenAuthCount++;
        markAuthenticated();
        if (taintedReadOnly) {
          state.downgradedReadOnlySockets.add(socket);
        } else {
          state.downgradedReadOnlySockets.remove(socket);
        }
        replyOk(buildSuccessResp());
      } else {
        replyOk({'response_type': 'EXPIRED'});
      }
    } else {
      replyErr(-32602, 'Unsupported auth mechanism: $mech');
    }
    return true;
  }
}
