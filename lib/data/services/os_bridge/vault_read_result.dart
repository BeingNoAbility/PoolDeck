/// Explicit tri-state result for hardware OS Keychain / Keystore reads.
///
/// Forces callers to distinguish between:
/// - [VaultFound]: a persisted value was read from the vault;
/// - [VaultAbsent]: the vault responded normally and no entry exists for this key;
/// - [VaultUnavailable]: the OS Keychain/Keystore threw a platform/IPC error.
///
/// Security invariant: Callers MUST NEVER treat [VaultUnavailable] as
/// [VaultAbsent] (doing so would cause biometric lock Fail-Open or overwrite an
/// existing AES-256 master key / server profile list when the keychain recovers).
sealed class VaultReadResult<T> {
  const VaultReadResult();

  bool get isUnavailable => this is VaultUnavailable<T>;
}

final class VaultFound<T> extends VaultReadResult<T> {
  const VaultFound(this.value);
  final T value;
}

final class VaultAbsent<T> extends VaultReadResult<T> {
  const VaultAbsent();
}

final class VaultUnavailable<T> extends VaultReadResult<T> {
  const VaultUnavailable(this.error);
  final Object error;
}

/// Thrown when an operation requires authoritative OS Keychain/Keystore access
/// (e.g., loading or creating the Config Vault AES-256 master key or mutating
/// saved server profiles) while the hardware vault is temporarily unavailable.
class VaultUnavailableException implements Exception {
  const VaultUnavailableException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => cause == null ? message : '$message ($cause)';
}
