/// Pure-Dart transport value types, job progress snapshots, and TOFU
/// certificate exceptions shared across Domain, Data, and UI layers.
abstract class PoolDeckException implements Exception {
  const PoolDeckException(this.message);
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Normalized TrueNAS middleware async job progress snapshot.
class TrueNasJobProgress {
  const TrueNasJobProgress({
    required this.jobId,
    required this.method,
    required this.state,
    required this.percent,
    this.description,
    this.result,
    this.error,
  });

  final int jobId;
  final String method;
  final String state; // WAITING, RUNNING, SUCCESS, FAILED, ABORTED
  final double percent;
  final String? description;
  final dynamic result;
  final String? error;

  bool get isTerminal =>
      state == 'SUCCESS' || state == 'FAILED' || state == 'ABORTED';
  bool get isSuccess => state == 'SUCCESS';
  bool get isFailed => state == 'FAILED' || state == 'ABORTED';

  factory TrueNasJobProgress.fromJson(Map<String, dynamic> json) {
    final progress = json['progress'];
    double pct = 0;
    String? desc;
    if (progress is Map<String, dynamic>) {
      pct = (progress['percent'] as num?)?.toDouble() ?? 0;
      desc = progress['description'] as String?;
    }
    return TrueNasJobProgress(
      jobId: (json['id'] as num?)?.toInt() ?? 0,
      method: json['method'] as String? ?? '',
      state: (json['state'] as String? ?? 'RUNNING').toUpperCase(),
      percent: pct.clamp(0, 100),
      description: desc,
      result: json['result'],
      error: json['error'] as String?,
    );
  }
}

/// Metadata describing an unverified or changed X.509 TLS certificate
/// encountered during a TrueNAS WebSocket or auxiliary HTTPS handshake.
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

/// Thrown when connecting to a server with a self-signed certificate whose
/// fingerprint has not yet been trusted by the user.
class UntrustedCertificateException extends PoolDeckException {
  UntrustedCertificateException(
    this.certificate, {
    this.wsUri,
  }) : super(
          'Untrusted TLS certificate for ${certificate.host}:${certificate.port} '
          '(${certificate.sha256Fingerprint})',
        );

  final TofuCertificateInfo certificate;
  final Uri? wsUri;
}

/// Thrown when a previously trusted server presents a different TLS certificate
/// fingerprint (possible MITM or intentional reinstall).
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
