import 'dart:async';

import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';

/// Pure in-memory JSON-RPC 2.0 transport connected directly to an
/// [EmbeddedDemoTrueNasServer] state machine without ever calling
/// `HttpServer.bind` or opening any local TCP socket.
///
/// Guarantees 100% compatibility with macOS Release App Sandbox, restrictive
/// corporate firewalls, and parallel test isolates without port contention.
class InMemoryDemoRpcTransport implements RpcTransport {
  InMemoryDemoRpcTransport(this.demoServer)
      : _session = demoServer.attachInMemoryClient();

  final EmbeddedDemoTrueNasServer demoServer;
  final DemoInMemorySession _session;

  @override
  Stream<dynamic> get incomingFrames => _session.serverToClientFrames;

  @override
  void sendFrame(String frame) {
    _session.sendFromClient(frame);
  }

  @override
  Future<void> close() => _session.close();

  @override
  bool get supportsInMemoryHttp => true;

  @override
  Future<List<int>>? tryDownloadPath(String relativePath) async {
    return demoServer.handleInMemoryDownload(relativePath);
  }

  @override
  Future<Map<String, dynamic>>? tryUploadMultipart({
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    required List<int> bytes,
  }) async {
    return demoServer.handleInMemoryUpload(
      rpcMethod: rpcMethod,
      rpcParams: rpcParams,
      filename: filename,
      bytes: bytes,
    );
  }
}
