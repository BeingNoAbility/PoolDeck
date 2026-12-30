import 'package:pooldeck/domain/models/localized_message.dart';

/// Pure-Dart transport value types, job progress snapshots, and TOFU
/// certificate exceptions shared across Domain, Data, and UI layers.
abstract class PoolDeckException implements Exception {
  const PoolDeckException(this.message);
  final String message;

  /// Compile-time constant type tag immune to Dart `--obfuscate` `$runtimeType`
  /// mangling. Concrete subclasses override this with their exact class name.
  String get errorTypeName => 'PoolDeckException';

  @override
  String toString() => '$errorTypeName: $message';
}

/// Unwraps user-facing error text directly from [PoolDeckException] and
/// [FormatException] without relying on `$runtimeType` or `toString()` class
/// prefixes (fully immune to Android/iOS `--obfuscate` symbol mangling).
String unwrapPoolDeckErrorMessage(Object error) {
  if (error is PoolDeckException) {
    final direct = error.message.trim();
    return direct.isNotEmpty ? direct : error.errorTypeName;
  }
  if (error is FormatException) {
    final direct = error.message.trim();
    if (direct.isNotEmpty) return direct;
  }
  var msg = error.toString().trim();
  const prefixes = <String>[
    'Exception:',
    'StateError:',
    'Bad state:',
    'FormatException:',
    'ArgumentError:',
    'UnsupportedError:',
    'Invalid argument(s):',
    'VaultUnavailableException:',
    'ConfigVaultKeychainUnavailableException:',
    'ConfigVaultIntegrityException:',
    'PoolDeckException:',
    'TrueNasRpcException:',
    'TrueNasConnectionException:',
    'TrueNasAuthException:',
    'TwoFactorRequiredException:',
    'TrueNasUnsupportedVersionException:',
    'TrueNasJobFailedException:',
    'ReadOnlySessionException:',
    'ApiSchemaIncompatibleException:',
    'UntrustedCertificateException:',
    'CertificateMismatchException:',
    'KeychainPinLookupUnavailableException:',
  ];
  var stripped = true;
  while (stripped) {
    stripped = false;
    for (final prefix in prefixes) {
      if (msg.startsWith(prefix)) {
        msg = msg.substring(prefix.length).trim();
        stripped = true;
      }
    }
  }
  return msg;
}

/// Normalized TrueNAS middleware async job progress snapshot.
class TrueNasJobProgress {
  static const String detachedState = 'DETACHED';

  const TrueNasJobProgress({
    required this.jobId,
    required this.method,
    required this.state,
    required this.percent,
    this.description,
    this.descriptionMessage,
    this.result,
    this.error,
  });

  final int jobId;
  final String method;
  final String state; // WAITING, RUNNING, SUCCESS, FAILED, ABORTED, DETACHED
  final double percent;
  final String? description;
  final LocalizedMessage? descriptionMessage;
  final dynamic result;
  final String? error;

  /// True when TrueNAS evicted a transient job from `core.get_jobs` (which
  /// happens for BOTH `SUCCESS` and `FAILED` transient jobs in `job.py`) and
  /// the tracker stopped polling with an honest neutral handoff state rather
  /// than forging `SUCCESS` or hanging indefinitely.
  bool get isEvictedOrDetached => state == detachedState;

  bool get isTerminal =>
      state == 'SUCCESS' ||
      state == 'FAILED' ||
      state == 'ABORTED' ||
      isEvictedOrDetached;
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

  @override
  String get errorTypeName => 'UntrustedCertificateException';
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

  @override
  String get errorTypeName => 'CertificateMismatchException';
}

/// Thrown when an asynchronous TrueNAS middleware `@job` terminates in a
/// server-reported `FAILED` or `ABORTED` state (distinct from a transport
/// disconnect [TrueNasConnectionException], so reboot-tolerant callers like
/// `config.upload` never misinterpret an explicit failure as a clean reboot).
class TrueNasJobFailedException extends PoolDeckException {
  TrueNasJobFailedException(
    super.message, {
    required this.jobId,
    required this.method,
    required this.state,
  });

  final int jobId;
  final String method;
  final String state;

  @override
  String get errorTypeName => 'TrueNasJobFailedException';
}

/// Thrown when the OS Keychain cannot be read while resolving a TOFU TLS
/// certificate pin (Fail-Closed: never silently falls back to trusting system
/// CAs or downgrades mismatch detection to first-time trust).
class KeychainPinLookupUnavailableException extends PoolDeckException {
  KeychainPinLookupUnavailableException({
    required this.serverKey,
    this.presentedCertificate,
    this.wsUri,
    this.cause,
    String? message,
  }) : super(
          message ??
              'OS Keychain could not be read to verify the saved TLS certificate pin for $serverKey.',
        );

  final String serverKey;
  final TofuCertificateInfo? presentedCertificate;
  final Uri? wsUri;
  final Object? cause;

  @override
  String get errorTypeName => 'KeychainPinLookupUnavailableException';
}
