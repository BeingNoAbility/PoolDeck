import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/domain/models/transport_models.dart';

export 'package:pooldeck/domain/models/transport_models.dart'
    show
        CertificateMismatchException,
        KeychainPinLookupUnavailableException,
        TofuCertificateInfo,
        UntrustedCertificateException;

/// Persistence contract for TOFU pinned SHA-256 certificate fingerprints.
abstract interface class CertPinStore {
  /// Tri-state lookup distinguishing absent pin from OS Keychain failure.
  Future<VaultReadResult<String>> readPinnedFingerprintResult(String serverKey);

  /// Returns the pinned SHA-256 fingerprint or `null` if absent.
  ///
  /// Implementations MUST fail closed by throwing [VaultUnavailableException]
  /// if OS Keychain read fails rather than silently returning `null`.
  Future<String?> getPinnedFingerprint(String serverKey);
  Future<void> savePinnedFingerprint(String serverKey, String sha256Hex);
  Future<void> removePinnedFingerprint(String serverKey);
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
  /// When [pinnedFingerprint] is already recorded (or [forceStrictNoSystemRoots]
  /// is `true`), uses an empty [SecurityContext(withTrustedRoots: false)] so
  /// Dart ALWAYS routes TLS verification through [verifyCallback] — preventing
  /// a rogue/compromised CA-signed certificate from silently bypassing a TOFU pin.
  HttpClient createHttpClient({
    required String? pinnedFingerprint,
    required Duration connectionTimeout,
    required void Function(TofuCertificateInfo info) onRejected,
    String? expectedHost,
    int? expectedPort,
    bool forceStrictNoSystemRoots = false,
  }) {
    final hasPin = pinnedFingerprint != null && pinnedFingerprint.isNotEmpty;
    final strictNoRoots = hasPin || forceStrictNoSystemRoots;
    final client = strictNoRoots
        ? HttpClient(context: SecurityContext(withTrustedRoots: false))
        : HttpClient();
    client.connectionTimeout = connectionTimeout;
    client.badCertificateCallback =
        (X509Certificate cert, String host, int port) {
      return verifyCallback(
        cert: cert,
        host: host,
        port: port,
        pinnedFingerprint: pinnedFingerprint,
        onRejected: onRejected,
        expectedHost: expectedHost,
        expectedPort: expectedPort,
      );
    };
    return client;
  }

  /// Probes [uri] over TLS strictly with `withTrustedRoots: false` and ALWAYS
  /// rejects the handshake, returning the server's presented certificate info
  /// (used for manual fingerprint display when OS Keychain is unavailable).
  Future<TofuCertificateInfo?> probePresentedCertificate(
    Uri uri, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final host = uri.host.trim();
    if (host.isEmpty) return null;
    final port =
        uri.hasPort ? uri.port : ((uri.scheme == 'wss' || uri.scheme == 'https') ? 443 : 80);
    TofuCertificateInfo? captured;
    final client = createHttpClient(
      pinnedFingerprint: null,
      connectionTimeout: timeout,
      forceStrictNoSystemRoots: true,
      expectedHost: host,
      expectedPort: port,
      onRejected: (info) => captured = info,
    );
    try {
      final probeUri = Uri(scheme: 'https', host: host, port: port, path: '/');
      final req = await client.getUrl(probeUri).timeout(timeout);
      req.followRedirects = false;
      await req.close().timeout(timeout);
    } catch (e) {
      // Expected: handshake intentionally aborted after capturing certificate.
      developer.log(
        'TOFU probe aborted handshake as expected ($host:$port)',
        name: 'TofuCertVerifier',
        error: e,
      );
    } finally {
      client.close(force: true);
    }
    return captured;
  }

  /// Evaluates [cert] synchronously inside Dart's `HttpClient.badCertificateCallback`.
  ///
  /// Returns `true` ONLY when [pinnedFingerprint] is non-null, matches the
  /// presented certificate's SHA-256 digest, AND (when specified) [host]/[port]
  /// match [expectedHost]/[expectedPort]. Otherwise invokes [onRejected] with
  /// full certificate details and returns `false` to abort the handshake.
  bool verifyCallback({
    required X509Certificate cert,
    required String host,
    required int port,
    required String? pinnedFingerprint,
    required void Function(TofuCertificateInfo info) onRejected,
    String? expectedHost,
    int? expectedPort,
  }) {
    final actual = fingerprintFromDer(cert.der);
    final hostOk = expectedHost == null ||
        expectedHost.trim().isEmpty ||
        host.trim().toLowerCase() == expectedHost.trim().toLowerCase();
    final portOk = expectedPort == null || port == expectedPort;
    if (hostOk &&
        portOk &&
        pinnedFingerprint != null &&
        pinnedFingerprint.isNotEmpty &&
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
