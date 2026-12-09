import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';

/// Metadata describing an unverified or changed X.509 TLS certificate
/// encountered during a TrueNAS WebSocket handshake.
class TofuCertificateInfo {
  const TofuCertificateInfo({
    required this.host,
    required this.port,
    required this.sha256Fingerprint,
    required this.subject,
    required this.issuer,
    required this.startValidity,
    required this.endValidity,
  });

  final String host;
  final int port;
  final String sha256Fingerprint;
  final String subject;
  final String issuer;
  final DateTime startValidity;
  final DateTime endValidity;
}

/// Thrown when connecting to a TrueNAS server with a self-signed certificate
/// whose fingerprint has not yet been trusted by the user.
class UntrustedCertificateException extends PoolDeckException {
  UntrustedCertificateException(
    this.certificate, {
    this.wsUri,
  }) : super(
          'Untrusted TLS certificate for ${certificate.host}:${certificate.port} '
          '(${certificate.sha256Fingerprint})',
        );

  final TofuCertificateInfo certificate;

  /// Exact WebSocket/HTTPS URI that triggered this certificate challenge
  /// (critical so remote failover endpoints pin under the remote host:port
  /// rather than corrupting the LAN pin).
  final Uri? wsUri;
}

/// Thrown when a previously trusted TrueNAS server presents a different
/// TLS certificate fingerprint (possible MITM or intentional reinstall).
class CertificateMismatchException extends PoolDeckException {
  CertificateMismatchException({
    required this.certificate,
    required this.expectedFingerprint,
    this.wsUri,
  }) : super(
          'Certificate fingerprint mismatch for ${certificate.host}:${certificate.port}: '
          'expected $expectedFingerprint, got ${certificate.sha256Fingerprint}',
        );

  final TofuCertificateInfo certificate;
  final String expectedFingerprint;
  final Uri? wsUri;
}

/// Persistence contract for TOFU pinned SHA-256 certificate fingerprints.
abstract interface class CertPinStore {
  Future<String?> getPinnedFingerprint(String serverKey);
  Future<void> savePinnedFingerprint(String serverKey, String sha256Hex);
  Future<void> removePinnedFingerprint(String serverKey);
}

class InMemoryCertPinStore implements CertPinStore {
  final Map<String, String> _pins = {};

  @override
  Future<String?> getPinnedFingerprint(String serverKey) async =>
      _pins[serverKey];

  @override
  Future<void> savePinnedFingerprint(String serverKey, String sha256Hex) async {
    _pins[serverKey] = TofuCertVerifier.normalizeFingerprint(sha256Hex);
  }

  @override
  Future<void> removePinnedFingerprint(String serverKey) async {
    _pins.remove(serverKey);
  }
}

/// Computes and validates SHA-256 X.509 fingerprints for Trust-On-First-Use
/// (TOFU) TLS pinning against TrueNAS self-signed certificates.
class TofuCertVerifier {
  const TofuCertVerifier();

  /// Formats raw DER bytes into an uppercase colon-separated SHA-256 string,
  /// e.g. `AA:BB:CC:...`.
  static String fingerprintFromDer(Uint8List derBytes) {
    final digest = sha256.convert(derBytes);
    final buffer = StringBuffer();
    for (var i = 0; i < digest.bytes.length; i++) {
      if (i > 0) buffer.write(':');
      buffer.write(digest.bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString().toUpperCase();
  }

  static String normalizeFingerprint(String value) =>
      value.trim().toUpperCase();

  /// Builds a deterministic key for pinning certificates per host:port.
  static String serverKeyFor(Uri uri) =>
      '${uri.host.toLowerCase()}:${uri.hasPort ? uri.port : ((uri.scheme == 'wss' || uri.scheme == 'https') ? 443 : 80)}';

  /// Creates an [HttpClient] configured for TOFU verification.
  ///
  /// When [pinnedFingerprint] is already recorded for this endpoint, uses an
  /// empty [SecurityContext(withTrustedRoots: false)] so Dart ALWAYS routes
  /// TLS verification through [verifyCallback] — preventing a rogue/compromised
  /// CA-signed certificate from silently bypassing an active TOFU pin.
  HttpClient createHttpClient({
    required String? pinnedFingerprint,
    required Duration connectionTimeout,
    required void Function(TofuCertificateInfo info) onRejected,
  }) {
    final hasPin = pinnedFingerprint != null && pinnedFingerprint.isNotEmpty;
    final client = hasPin
        ? HttpClient(context: SecurityContext(withTrustedRoots: false))
        : HttpClient();
    client.connectionTimeout = connectionTimeout;
    client.badCertificateCallback = (X509Certificate cert, String host, int port) {
      return verifyCallback(
        cert: cert,
        host: host,
        port: port,
        pinnedFingerprint: pinnedFingerprint,
        onRejected: onRejected,
      );
    };
    return client;
  }

  /// Evaluates [cert] synchronously inside Dart's `HttpClient.badCertificateCallback`.
  ///
  /// Returns `true` ONLY when [pinnedFingerprint] is non-null and matches the
  /// presented certificate's SHA-256 digest. Otherwise invokes [onRejected]
  /// with full certificate details and returns `false` to abort the handshake.
  bool verifyCallback({
    required X509Certificate cert,
    required String host,
    required int port,
    required String? pinnedFingerprint,
    required void Function(TofuCertificateInfo info) onRejected,
  }) {
    final actual = fingerprintFromDer(cert.der);
    if (pinnedFingerprint != null &&
        normalizeFingerprint(pinnedFingerprint) == actual) {
      return true;
    }

    onRejected(
      TofuCertificateInfo(
        host: host,
        port: port,
        sha256Fingerprint: actual,
        subject: cert.subject,
        issuer: cert.issuer,
        startValidity: cert.startValidity,
        endValidity: cert.endValidity,
      ),
    );
    return false;
  }
}
