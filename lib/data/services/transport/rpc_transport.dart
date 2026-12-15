import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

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
