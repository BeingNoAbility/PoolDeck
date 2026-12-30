/// Categorized failure reasons for local biometric / device-credential prompts.
enum BiometricAuthFailureReason {
  /// The user explicitly dismissed or canceled the OS prompt.
  canceled,

  /// No biometrics or OS screen lock credential is enrolled on the device.
  notEnrolled,

  /// The OS temporarily or permanently locked biometric verification after
  /// repeated failed attempts.
  lockedOut,

  /// Biometric hardware or OS authentication service is unavailable.
  unavailable,

  /// Verification failed or an unclassified authentication error occurred.
  failed,
}

/// Structured outcome of a local biometric / device-credential prompt.
class BiometricAuthResult {
  const BiometricAuthResult({
    required this.authenticated,
    this.failureReason,
  });

  const BiometricAuthResult.success()
      : authenticated = true,
        failureReason = null;

  const BiometricAuthResult.failure(BiometricAuthFailureReason reason)
      : authenticated = false,
        failureReason = reason;

  final bool authenticated;
  final BiometricAuthFailureReason? failureReason;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BiometricAuthResult &&
        other.authenticated == authenticated &&
        other.failureReason == failureReason;
  }

  @override
  int get hashCode => Object.hash(authenticated, failureReason);

  @override
  String toString() => authenticated
      ? 'BiometricAuthResult.success()'
      : 'BiometricAuthResult.failure($failureReason)';
}
