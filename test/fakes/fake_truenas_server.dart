import 'dart:io';

export 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';

/// Generates an ephemeral self-signed X.509 certificate + RSA key for
/// `127.0.0.1` inside a temporary directory for end-to-end WSS TOFU tests.
class SelfSignedTestCert {
  SelfSignedTestCert._({
    required this.tempDir,
    required this.securityContext,
  });

  final Directory tempDir;
  final SecurityContext securityContext;

  static Future<SelfSignedTestCert> generate({String cn = '127.0.0.1'}) async {
    final dir = await Directory.systemTemp.createTemp('pooldeck_tls_test_');
    final certPath = '${dir.path}/cert.pem';
    final keyPath = '${dir.path}/key.pem';

    final result = await Process.run('openssl', [
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-keyout',
      keyPath,
      '-out',
      certPath,
      '-days',
      '1',
      '-nodes',
      '-subj',
      '/CN=$cn',
    ]);

    if (result.exitCode != 0) {
      await dir.delete(recursive: true);
      throw StateError('Failed to generate test cert: ${result.stderr}');
    }

    final ctx = SecurityContext()
      ..useCertificateChain(certPath)
      ..usePrivateKey(keyPath);

    return SelfSignedTestCert._(tempDir: dir, securityContext: ctx);
  }

  Future<void> dispose() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  }
}
