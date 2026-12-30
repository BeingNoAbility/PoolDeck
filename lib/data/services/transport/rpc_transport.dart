import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';

/// Hardened [HttpClient] wrapper that disables HTTP redirect following on every
/// request opened through it.
///
/// Prevents `SEC-02` TLS-to-cleartext WebSocket upgrade downgrades where a
/// compromised or misconfigured `wss://` endpoint answers `302 Found` with
/// `Location: http://...` and tricks `dart:io`'s `WebSocket.connect` into
/// replaying the upgrade request over unencrypted HTTP.
class NoRedirectHttpClient implements HttpClient {
  NoRedirectHttpClient(this._inner);

  final HttpClient _inner;

  Future<HttpClientRequest> _disableRedirects(
    Future<HttpClientRequest> requestFuture,
  ) async {
    final req = await requestFuture;
    req.followRedirects = false;
    req.maxRedirects = 0;
    return req;
  }

  @override
  bool get autoUncompress => _inner.autoUncompress;

  @override
  set autoUncompress(bool value) => _inner.autoUncompress = value;

  @override
  Duration? get connectionTimeout => _inner.connectionTimeout;

  @override
  set connectionTimeout(Duration? value) => _inner.connectionTimeout = value;

  @override
  Duration get idleTimeout => _inner.idleTimeout;

  @override
  set idleTimeout(Duration value) => _inner.idleTimeout = value;

  @override
  int? get maxConnectionsPerHost => _inner.maxConnectionsPerHost;

  @override
  set maxConnectionsPerHost(int? value) => _inner.maxConnectionsPerHost = value;

  @override
  String? get userAgent => _inner.userAgent;

  @override
  set userAgent(String? value) => _inner.userAgent = value;

  @override
  set authenticate(
    Future<bool> Function(Uri url, String scheme, String? realm)? f,
  ) =>
      _inner.authenticate = f;

  @override
  set authenticateProxy(
    Future<bool> Function(
      String host,
      int port,
      String scheme,
      String? realm,
    )? f,
  ) =>
      _inner.authenticateProxy = f;

  @override
  set badCertificateCallback(
    bool Function(X509Certificate cert, String host, int port)? callback,
  ) =>
      _inner.badCertificateCallback = callback;

  @override
  set connectionFactory(
    Future<ConnectionTask<Socket>> Function(
      Uri url,
      String? proxyHost,
      int? proxyPort,
    )? f,
  ) =>
      _inner.connectionFactory = f;

  @override
  set findProxy(String Function(Uri url)? f) => _inner.findProxy = f;

  @override
  set keyLog(Function(String line)? callback) => _inner.keyLog = callback;

  @override
  void addCredentials(
    Uri url,
    String realm,
    HttpClientCredentials credentials,
  ) =>
      _inner.addCredentials(url, realm, credentials);

  @override
  void addProxyCredentials(
    String host,
    int port,
    String realm,
    HttpClientCredentials credentials,
  ) =>
      _inner.addProxyCredentials(host, port, realm, credentials);

  @override
  void close({bool force = false}) => _inner.close(force: force);

  @override
  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  ) =>
      _disableRedirects(_inner.open(method, host, port, path));

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      _disableRedirects(_inner.openUrl(method, url));

  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      _disableRedirects(_inner.get(host, port, path));

  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      _disableRedirects(_inner.getUrl(url));

  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      _disableRedirects(_inner.post(host, port, path));

  @override
  Future<HttpClientRequest> postUrl(Uri url) =>
      _disableRedirects(_inner.postUrl(url));

  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      _disableRedirects(_inner.put(host, port, path));

  @override
  Future<HttpClientRequest> putUrl(Uri url) =>
      _disableRedirects(_inner.putUrl(url));

  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      _disableRedirects(_inner.delete(host, port, path));

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) =>
      _disableRedirects(_inner.deleteUrl(url));

  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      _disableRedirects(_inner.head(host, port, path));

  @override
  Future<HttpClientRequest> headUrl(Uri url) =>
      _disableRedirects(_inner.headUrl(url));

  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      _disableRedirects(_inner.patch(host, port, path));

  @override
  Future<HttpClientRequest> patchUrl(Uri url) =>
      _disableRedirects(_inner.patchUrl(url));
}

/// Translates raw `dart:io` WebSocket/TLS connect failures into typed
/// [PoolDeckException] instances (preserving TOFU certificate exceptions).
PoolDeckException mapWebSocketConnectError(
  Object error, {
  required Uri wsUri,
  required TofuCertificateInfo? rejectedCert,
  required String? pinnedCertFingerprint,
}) {
  if (error is HandshakeException) {
    if (rejectedCert != null) {
      if (pinnedCertFingerprint == null || pinnedCertFingerprint.isEmpty) {
        return UntrustedCertificateException(rejectedCert, wsUri: wsUri);
      }
      return CertificateMismatchException(
        certificate: rejectedCert,
        expectedFingerprint: pinnedCertFingerprint,
        wsUri: wsUri,
      );
    }
    return TrueNasConnectionException(
      'TLS handshake failed for ${wsUri.host}: ${error.message}',
      cause: error,
    );
  }
  if (error is TimeoutException) {
    return TrueNasConnectionException(
      'Timed out connecting to ${wsUri.host}:${wsUri.port}',
      cause: error,
    );
  }
  if (error is SocketException) {
    return TrueNasConnectionException(
      'Network error connecting to ${wsUri.host}:${wsUri.port}: ${error.message}',
      cause: error,
    );
  }
  if (error is PoolDeckException) return error;
  return TrueNasConnectionException(
    'Failed to open WebSocket to $wsUri: $error',
    cause: error,
  );
}

/// Opens a TOFU-verified, redirect-disabled WebSocket in complete isolation so
/// server switches can validate reachability and TLS pins before tearing down
/// an already-active session.
Future<({WebSocket socket, HttpClient client})> openIsolatedTofuWebSocket({
  required TofuCertVerifier certVerifier,
  required Uri wsUri,
  required String? pinnedCertFingerprint,
  required bool forceStrictNoSystemRoots,
  required Duration connectTimeout,
}) async {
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
  try {
    // Lifecycle owned by caller and closed on teardown.
    // ignore: close_sinks
    final socket = await WebSocket.connect(
      wsUri.toString(),
      customClient: NoRedirectHttpClient(client),
    ).timeout(connectTimeout);
    return (socket: socket, client: client);
  } catch (e) {
    client.close(force: true);
    throw mapWebSocketConnectError(
      e,
      wsUri: wsUri,
      rejectedCert: rejectedCert,
      pinnedCertFingerprint: pinnedCertFingerprint,
    );
  }
}

/// Low-level bidirectional JSON-RPC 2.0 frame transport.
///
/// Production NAS connections use [WebSocketRpcTransport] over TLS/WebSocket.
/// Built-in Demo Sandbox mode uses `InMemoryDemoRpcTransport` which connects
/// directly to the in-process state machine with ZERO TCP port bindings
/// (fully compliant with macOS Release App Sandbox without
/// `com.apple.security.network.server`).
abstract interface class RpcTransport {
  /// Stream of raw JSON-RPC text frames arriving from the peer.
  Stream<dynamic> get incomingFrames;

  /// Sends a single serialized JSON-RPC text frame to the peer.
  void sendFrame(String frame);

  /// Closes the underlying transport and releases any sockets/resources.
  Future<void> close();

  /// Whether this transport handles TrueNAS `/_download` and `/_upload`
  /// directly in memory without opening HTTP sockets.
  bool get supportsInMemoryHttp => false;

  /// Optional in-memory bypass for TrueNAS `core.download` HTTP paths
  /// (`/_download/<jobId>...`). Returns `null` for real network transports so
  /// callers use TOFU-pinned `HttpClient`.
  Future<List<int>>? tryDownloadPath(String relativePath) => null;

  /// Optional in-memory bypass for TrueNAS `POST /_upload` multipart uploads
  /// (`filesystem.put` / `config.upload`). Returns `null` for real network
  /// transports so callers use TOFU-pinned `HttpClient`.
  Future<Map<String, dynamic>>? tryUploadMultipart({
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    required List<int> bytes,
  }) =>
      null;
}

/// Production `dart:io` WebSocket transport backed by a TOFU-pinned [HttpClient].
class WebSocketRpcTransport implements RpcTransport {
  WebSocketRpcTransport({
    required this.socket,
    required this.httpClient,
  });

  final WebSocket socket;
  final HttpClient httpClient;

  @override
  Stream<dynamic> get incomingFrames => socket;

  @override
  void sendFrame(String frame) {
    socket.add(frame);
  }

  @override
  Future<void> close() async {
    try {
      await socket.close();
    } catch (e) {
      developer.log(
        'WebSocket close error during transport teardown.',
        name: 'pooldeck.transport',
        error: e,
      );
    }
    try {
      httpClient.close(force: true);
    } catch (e) {
      developer.log(
        'HttpClient close error during transport teardown.',
        name: 'pooldeck.transport',
        error: e,
      );
    }
  }

  @override
  bool get supportsInMemoryHttp => false;

  @override
  Future<List<int>>? tryDownloadPath(String relativePath) => null;

  @override
  Future<Map<String, dynamic>>? tryUploadMultipart({
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    required List<int> bytes,
  }) =>
      null;
}
