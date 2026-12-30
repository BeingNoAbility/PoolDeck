import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/models/biometric_auth_result.dart';

/// Compile-time toggle for macOS Data Protection Keychain (`false` by default
/// so ad-hoc / GitHub macOS builds use the standard login Keychain without
/// `-34018 errSecMissingEntitlement`; Mac App Store / Developer ID signed
/// builds with `keychain-access-groups` pass
/// `--dart-define=POOLDECK_MACOS_DATA_PROTECTION_KEYCHAIN=true`).
const bool _kMacOsUseDataProtectionKeychain = bool.fromEnvironment(
  'POOLDECK_MACOS_DATA_PROTECTION_KEYCHAIN',
  defaultValue: false,
);

/// Secure local credential and server-profile vault backed strictly by OS
/// keychains / hardware keystore.
///
/// Architectural boundary (AG-10):
/// - Stores ONLY security-critical state: server profiles, API keys, optional
///   keychain passwords, AES-256 vault master key, TOFU TLS certificate pins,
///   and the authoritative biometric lock toggle.
/// - Non-sensitive UI preferences MUST use `UiPreferencesStore`.
abstract interface class SecureVaultService implements CertPinStore {
  Future<VaultReadResult<List<NasServerProfile>>> loadProfilesResult();
  Future<List<NasServerProfile>> loadProfiles();
  Future<void> saveProfile(NasServerProfile profile);
  Future<void> deleteProfile(String profileId);

  Future<String?> getApiKey(String profileId);
  Future<void> saveApiKey(String profileId, String apiKey);
  Future<void> deleteApiKey(String profileId);

  /// Optional OS hardware-keychain password persistence (zero writes to TrueNAS).
  /// Implementations MUST refuse to persist passwords when hardware keychain is
  /// unavailable ([isUsingVolatileFallback] == true).
  Future<String?> getSavedPassword(String profileId);
  Future<void> savePassword(String profileId, String password);
  Future<void> deletePassword(String profileId);

  /// Tri-state biometric lock lookup so callers can enforce Fail-Closed boot
  /// gating when OS Keychain throws a transient error.
  Future<VaultReadResult<bool>> readBiometricLockResult();
  Future<bool> isBiometricLockEnabled();
  Future<void> setBiometricLockEnabled(bool enabled);
  Future<bool> canCheckBiometrics();
  Future<bool> authenticateBiometric(String reason);

  /// Performs biometric authentication and returns a structured
  /// [BiometricAuthResult] distinguishing user cancellation, lockout,
  /// missing enrollment, and unavailability.
  Future<BiometricAuthResult> authenticateBiometricDetailed(
    String reason,
  ) async {
    final ok = await authenticateBiometric(reason);
    return ok
        ? const BiometricAuthResult.success()
        : const BiometricAuthResult.failure(BiometricAuthFailureReason.failed);
  }

  /// Returns a 32-byte AES-256 master key stored in the OS Keychain for
  /// encrypting sensitive Config Vault backups at rest.
  ///
  /// Throws [VaultUnavailableException] on transient OS Keychain read failure
  /// rather than generating & overwriting the persisted master key.
  Future<List<int>> getOrCreateVaultMasterKey();

  /// True when the OS Keychain backend failed and the vault had to fall back
  /// to process-local volatile memory (e.g. headless Linux without Secret Service).
  bool get isUsingVolatileFallback;

  /// Lists all pinned TOFU TLS certificate fingerprints keyed by `host:port`.
  Future<Map<String, String>> listPinnedFingerprints();
}

class KeychainSecureVaultService implements SecureVaultService {
  KeychainSecureVaultService({
    FlutterSecureStorage? storage,
    LocalAuthentication? localAuth,
  })  : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: false),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.unlocked_this_device,
              ),
              mOptions: defaultMacOsOptions,
            ),
        _localAuth = localAuth ?? LocalAuthentication();

  /// Effective compile-time macOS Data Protection Keychain flag.
  static const bool defaultMacOsUseDataProtectionKeychain =
      _kMacOsUseDataProtectionKeychain;

  /// Default macOS Keychain options applied when no custom storage is injected.
  static const MacOsOptions defaultMacOsOptions = MacOsOptions(
    accessibility: KeychainAccessibility.unlocked_this_device,
    usesDataProtectionKeychain: _kMacOsUseDataProtectionKeychain,
  );

  /// Active macOS Keychain options configured on the underlying storage backend.
  MacOsOptions get macOsOptions => _storage.mOptions is MacOsOptions
      ? _storage.mOptions as MacOsOptions
      : defaultMacOsOptions;

  static const _profilesKey = 'pooldeck_server_profiles_v1';
  static const _biometricKey = 'pooldeck_biometric_lock_v1';
  static const _vaultMasterKey = 'pooldeck_config_vault_master_key_v1';
  static const _apiKeyPrefix = 'pooldeck_api_key_';
  static const _passwordPrefix = 'pooldeck_pwd_';
  static const _certPinPrefix = 'pooldeck_cert_pin_';

  final FlutterSecureStorage _storage;
  final LocalAuthentication _localAuth;
  // In-memory fallback ONLY populated if OS keychain storage actually throws
  // (e.g. headless Linux without secret-service). Never mirrors secrets when
  // the real OS keychain succeeds, and NEVER triggers an overwrite of OS
  // keychain entries after a transient read failure.
  final Map<String, String> _fallbackMemory = {};
  bool _usingVolatileFallback = false;

  @override
  bool get isUsingVolatileFallback => _usingVolatileFallback;

  Future<VaultReadResult<String>> _readResult(String key) async {
    try {
      final val = await _storage.read(key: key);
      _usingVolatileFallback = false;
      if (val != null) return VaultFound<String>(val);
      final fb = _fallbackMemory[key];
      if (fb != null) return VaultFound<String>(fb);
      return const VaultAbsent<String>();
    } catch (e) {
      _usingVolatileFallback = true;
      return VaultUnavailable<String>(e);
    }
  }

  Future<String?> _readBestEffort(String key) async {
    final res = await _readResult(key);
    return switch (res) {
      VaultFound<String>(:final value) => value,
      VaultAbsent<String>() => null,
      VaultUnavailable<String>() => _fallbackMemory[key],
    };
  }

  Future<void> _writeAuthoritativeOrThrow(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      _usingVolatileFallback = false;
      _fallbackMemory.remove(key);
    } catch (e) {
      _usingVolatileFallback = true;
      throw VaultUnavailableException(
        'OS Keychain write failed for "$key".',
        cause: e,
      );
    }
  }

  Future<void> _delete(String key) async {
    _fallbackMemory.remove(key);
    try {
      await _storage.delete(key: key);
    } catch (e) {
      _usingVolatileFallback = true;
      throw VaultUnavailableException(
        'OS Keychain delete failed for "$key".',
        cause: e,
      );
    }
  }

  Future<void> _deleteBestEffort(String key) async {
    _fallbackMemory.remove(key);
    try {
      await _storage.delete(key: key);
    } catch (_) {
      _usingVolatileFallback = true;
    }
  }

  List<NasServerProfile> _decodeProfiles(String raw) {
    if (raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(NasServerProfile.fromJson)
          .toList();
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<VaultReadResult<List<NasServerProfile>>> loadProfilesResult() async {
    final res = await _readResult(_profilesKey);
    return switch (res) {
      VaultFound<String>(:final value) =>
        VaultFound<List<NasServerProfile>>(_decodeProfiles(value)),
      VaultAbsent<String>() => const VaultAbsent<List<NasServerProfile>>(),
      VaultUnavailable<String>(:final error) =>
        VaultUnavailable<List<NasServerProfile>>(error),
    };
  }

  @override
  Future<List<NasServerProfile>> loadProfiles() async {
    final res = await loadProfilesResult();
    return switch (res) {
      VaultFound<List<NasServerProfile>>(:final value) => value,
      VaultAbsent<List<NasServerProfile>>() => const [],
      VaultUnavailable<List<NasServerProfile>>() =>
        _decodeProfiles(_fallbackMemory[_profilesKey] ?? ''),
    };
  }

  @override
  Future<void> saveProfile(NasServerProfile profile) async {
    final existingRes = await loadProfilesResult();
    if (existingRes is VaultUnavailable<List<NasServerProfile>>) {
      // Never overwrite OS Keychain profile list after a transient read failure.
      // Only update process-local volatile memory (never calls _storage.write).
      final local = _decodeProfiles(_fallbackMemory[_profilesKey] ?? '').toList();
      final idx = local.indexWhere((p) => p.id == profile.id);
      if (idx >= 0) {
        local[idx] = profile;
      } else {
        local.add(profile);
      }
      _fallbackMemory[_profilesKey] =
          jsonEncode(local.map((p) => p.toJson()).toList());
      throw VaultUnavailableException(
        'OS Keychain is temporarily unavailable; refusing to overwrite persisted server profiles.',
        cause: existingRes.error,
      );
    }
    final profiles = switch (existingRes) {
      VaultFound<List<NasServerProfile>>(:final value) => value.toList(),
      _ => <NasServerProfile>[],
    };
    final idx = profiles.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      profiles[idx] = profile;
    } else {
      profiles.add(profile);
    }
    await _writeAuthoritativeOrThrow(
      _profilesKey,
      jsonEncode(profiles.map((p) => p.toJson()).toList()),
    );
  }

  Set<String> _pinKeysForProfile(NasServerProfile profile) {
    final keys = <String>{TofuCertVerifier.serverKeyFor(profile.lanWsUri)};
    final rem = profile.remoteWsUri;
    if (rem != null) {
      keys.add(TofuCertVerifier.serverKeyFor(rem));
    }
    final rawScrutiny = profile.scrutinyBaseUrl?.trim();
    if (rawScrutiny != null && rawScrutiny.isNotEmpty) {
      final parsed = Uri.tryParse(rawScrutiny);
      if (parsed != null && parsed.scheme == 'https' && parsed.host.isNotEmpty) {
        keys.add(TofuCertVerifier.serverKeyFor(parsed));
      }
    }
    return keys;
  }

  @override
  Future<void> deleteProfile(String profileId) async {
    final existingRes = await loadProfilesResult();
    if (existingRes is VaultUnavailable<List<NasServerProfile>>) {
      throw VaultUnavailableException(
        'OS Keychain is temporarily unavailable; refusing to modify server profiles.',
        cause: existingRes.error,
      );
    }
    final existing = switch (existingRes) {
      VaultFound<List<NasServerProfile>>(:final value) => value,
      _ => const <NasServerProfile>[],
    };
    final removed = existing.where((p) => p.id == profileId).toList();
    final remaining = existing.where((p) => p.id != profileId).toList();
    await _writeAuthoritativeOrThrow(
      _profilesKey,
      jsonEncode(remaining.map((p) => p.toJson()).toList()),
    );
    await deleteApiKey(profileId);
    await deletePassword(profileId);
    await deleteApiKey('syncthing_$profileId');

    final stillReferencedKeys = <String>{};
    for (final p in remaining) {
      stillReferencedKeys.addAll(_pinKeysForProfile(p));
    }
    for (final profile in removed) {
      for (final key in _pinKeysForProfile(profile)) {
        if (!stillReferencedKeys.contains(key)) {
          await removePinnedFingerprint(key);
        }
      }
    }
  }

  @override
  Future<String?> getApiKey(String profileId) =>
      _readBestEffort('$_apiKeyPrefix$profileId');

  @override
  Future<void> saveApiKey(String profileId, String apiKey) =>
      _writeAuthoritativeOrThrow('$_apiKeyPrefix$profileId', apiKey);

  @override
  Future<void> deleteApiKey(String profileId) =>
      _deleteBestEffort('$_apiKeyPrefix$profileId');

  @override
  Future<String?> getSavedPassword(String profileId) async {
    if (_usingVolatileFallback) return null;
    final res = await _readResult('$_passwordPrefix$profileId');
    return switch (res) {
      VaultFound<String>(:final value) => value,
      _ => null,
    };
  }

  @override
  Future<void> savePassword(String profileId, String password) async {
    if (_usingVolatileFallback) {
      throw StateError(
        'OS Keychain is unavailable; refusing to persist password without hardware keychain.',
      );
    }
    try {
      await _writeAuthoritativeOrThrow('$_passwordPrefix$profileId', password);
    } on VaultUnavailableException {
      throw StateError(
        'OS Keychain write failed; refusing to persist password in fallback storage.',
      );
    }
  }

  @override
  Future<void> deletePassword(String profileId) =>
      _deleteBestEffort('$_passwordPrefix$profileId');

  @override
  Future<VaultReadResult<String>> readPinnedFingerprintResult(
    String serverKey,
  ) =>
      _readResult('$_certPinPrefix$serverKey');

  @override
  Future<String?> getPinnedFingerprint(String serverKey) async {
    final res = await readPinnedFingerprintResult(serverKey);
    return switch (res) {
      VaultFound<String>(:final value) => value,
      VaultAbsent<String>() => null,
      VaultUnavailable<String>(:final error) => throw VaultUnavailableException(
          'OS Keychain read failed for TLS pin "$serverKey"; refusing silent TOFU downgrade.',
          cause: error,
        ),
    };
  }

  @override
  Future<void> savePinnedFingerprint(String serverKey, String sha256Hex) =>
      _writeAuthoritativeOrThrow(
        '$_certPinPrefix$serverKey',
        TofuCertVerifier.normalizeFingerprint(sha256Hex),
      );

  @override
  Future<void> removePinnedFingerprint(String serverKey) =>
      _deleteBestEffort('$_certPinPrefix$serverKey');

  @override
  Future<Map<String, String>> listPinnedFingerprints() async {
    final result = <String, String>{};
    try {
      final all = await _storage.readAll();
      _usingVolatileFallback = false;
      for (final entry in all.entries) {
        if (entry.key.startsWith(_certPinPrefix)) {
          result[entry.key.substring(_certPinPrefix.length)] = entry.value;
        }
      }
    } catch (_) {
      _usingVolatileFallback = true;
    }
    if (_usingVolatileFallback) {
      for (final entry in _fallbackMemory.entries) {
        if (entry.key.startsWith(_certPinPrefix)) {
          result[entry.key.substring(_certPinPrefix.length)] = entry.value;
        }
      }
    }
    return result;
  }

  @override
  Future<VaultReadResult<bool>> readBiometricLockResult() async {
    final res = await _readResult(_biometricKey);
    return switch (res) {
      VaultFound<String>(:final value) => VaultFound<bool>(value == 'true'),
      VaultAbsent<String>() => const VaultAbsent<bool>(),
      VaultUnavailable<String>(:final error) => VaultUnavailable<bool>(error),
    };
  }

  @override
  Future<bool> isBiometricLockEnabled() async {
    final res = await readBiometricLockResult();
    return switch (res) {
      VaultFound<bool>(:final value) => value,
      VaultAbsent<bool>() => false,
      // Fail-Closed when OS Keychain is temporarily unavailable on any
      // biometric-capable device (never silently return false).
      VaultUnavailable<bool>() => await canCheckBiometrics(),
    };
  }

  @override
  Future<void> setBiometricLockEnabled(bool enabled) async {
    await _writeAuthoritativeOrThrow(_biometricKey, enabled ? 'true' : 'false');
  }

  @override
  Future<bool> canCheckBiometrics() async {
    try {
      return await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticateBiometric(String reason) async {
    final result = await authenticateBiometricDetailed(reason);
    return result.authenticated;
  }

  @override
  Future<BiometricAuthResult> authenticateBiometricDetailed(
    String reason,
  ) async {
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
      return ok
          ? const BiometricAuthResult.success()
          : const BiometricAuthResult.failure(
              BiometricAuthFailureReason.failed,
            );
    } on LocalAuthException catch (e) {
      return BiometricAuthResult.failure(mapLocalAuthExceptionCode(e.code));
    } catch (_) {
      return const BiometricAuthResult.failure(
        BiometricAuthFailureReason.failed,
      );
    }
  }

  /// Maps `local_auth` 3.x [LocalAuthExceptionCode] values onto PoolDeck's
  /// structured Fail-Closed [BiometricAuthFailureReason] taxonomy.
  static BiometricAuthFailureReason mapLocalAuthExceptionCode(
    LocalAuthExceptionCode code,
  ) {
    return switch (code) {
      LocalAuthExceptionCode.userCanceled ||
      LocalAuthExceptionCode.systemCanceled ||
      LocalAuthExceptionCode.timeout =>
        BiometricAuthFailureReason.canceled,
      LocalAuthExceptionCode.noCredentialsSet ||
      LocalAuthExceptionCode.noBiometricsEnrolled =>
        BiometricAuthFailureReason.notEnrolled,
      LocalAuthExceptionCode.temporaryLockout ||
      LocalAuthExceptionCode.biometricLockout =>
        BiometricAuthFailureReason.lockedOut,
      LocalAuthExceptionCode.noBiometricHardware ||
      LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
      LocalAuthExceptionCode.uiUnavailable =>
        BiometricAuthFailureReason.unavailable,
      LocalAuthExceptionCode.authInProgress ||
      LocalAuthExceptionCode.userRequestedFallback ||
      LocalAuthExceptionCode.deviceError ||
      LocalAuthExceptionCode.unknownError =>
        BiometricAuthFailureReason.failed,
    };
  }

  @override
  Future<List<int>> getOrCreateVaultMasterKey() async {
    final res = await _readResult(_vaultMasterKey);
    switch (res) {
      case VaultFound<String>(:final value):
        if (value.isEmpty) {
          throw const VaultUnavailableException(
            'Stored Config Vault master key is empty; refusing to overwrite.',
          );
        }
        try {
          final decoded = base64Decode(value);
          if (decoded.length == 32) return decoded;
          throw VaultUnavailableException(
            'Stored Config Vault master key has invalid length (${decoded.length} bytes); refusing to overwrite.',
          );
        } on FormatException {
          throw const VaultUnavailableException(
            'Stored Config Vault master key is malformed; refusing to overwrite.',
          );
        }
      case VaultUnavailable<String>(:final error):
        // CRITICAL SECURITY INVARIANT: Never mint and persist a replacement
        // AES-256 master key when OS Keychain read fails transiently.
        throw VaultUnavailableException(
          'OS Keychain read failed; refusing to regenerate Config Vault master key.',
          cause: error,
        );
      case VaultAbsent<String>():
        break;
    }
    final rng = Random.secure();
    final key = List<int>.generate(32, (_) => rng.nextInt(256));
    await _writeAuthoritativeOrThrow(_vaultMasterKey, base64Encode(key));
    return key;
  }

  /// Exposed exclusively for safe test/audit cleanup (deletes a raw key).
  Future<void> deleteKeyForTest(String key) => _delete(key);
}

/// Deterministic in-memory vault for automated unit and widget tests.
class InMemorySecureVaultService implements SecureVaultService {
  final List<NasServerProfile> _profiles = [];
  final Map<String, String> _apiKeys = {};
  final Map<String, String> _passwords = {};
  final Map<String, String> _pins = {};
  bool _biometricEnabled = false;
  bool biometricAuthResult = true;
  BiometricAuthFailureReason biometricFailureReason =
      BiometricAuthFailureReason.failed;
  bool biometricSupported = true;
  int biometricAuthCalls = 0;
  int getApiKeyCalls = 0;
  List<int>? _vaultMasterKey;
  bool simulateVolatileFallback = false;
  bool simulateReadUnavailableOnce = false;
  bool simulateAlwaysUnavailable = false;

  bool _consumeUnavailable() {
    if (simulateAlwaysUnavailable) return true;
    if (simulateReadUnavailableOnce) {
      simulateReadUnavailableOnce = false;
      return true;
    }
    return false;
  }

  @override
  bool get isUsingVolatileFallback => simulateVolatileFallback;

  @override
  Future<VaultReadResult<List<NasServerProfile>>> loadProfilesResult() async {
    if (_consumeUnavailable()) {
      return const VaultUnavailable<List<NasServerProfile>>(
        'Simulated transient Keychain read error',
      );
    }
    if (_profiles.isEmpty) {
      return const VaultAbsent<List<NasServerProfile>>();
    }
    return VaultFound<List<NasServerProfile>>(List.unmodifiable(_profiles));
  }

  @override
  Future<List<NasServerProfile>> loadProfiles() async {
    final res = await loadProfilesResult();
    return switch (res) {
      VaultFound<List<NasServerProfile>>(:final value) => value,
      _ => const [],
    };
  }

  @override
  Future<void> saveProfile(NasServerProfile profile) async {
    final existing = await loadProfilesResult();
    if (existing is VaultUnavailable<List<NasServerProfile>>) {
      throw VaultUnavailableException(
        'OS Keychain is temporarily unavailable; refusing to overwrite persisted server profiles.',
        cause: existing.error,
      );
    }
    final idx = _profiles.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      _profiles[idx] = profile;
    } else {
      _profiles.add(profile);
    }
  }

  Set<String> _pinKeysForProfile(NasServerProfile profile) {
    final keys = <String>{TofuCertVerifier.serverKeyFor(profile.lanWsUri)};
    final r = profile.remoteWsUri;
    if (r != null) keys.add(TofuCertVerifier.serverKeyFor(r));
    final rawScrutiny = profile.scrutinyBaseUrl?.trim();
    if (rawScrutiny != null && rawScrutiny.isNotEmpty) {
      final parsed = Uri.tryParse(rawScrutiny);
      if (parsed != null && parsed.scheme == 'https' && parsed.host.isNotEmpty) {
        keys.add(TofuCertVerifier.serverKeyFor(parsed));
      }
    }
    return keys;
  }

  @override
  Future<void> deleteProfile(String profileId) async {
    final existing = await loadProfilesResult();
    if (existing is VaultUnavailable<List<NasServerProfile>>) {
      throw VaultUnavailableException(
        'OS Keychain is temporarily unavailable; refusing to modify server profiles.',
        cause: existing.error,
      );
    }
    final removed = _profiles.where((p) => p.id == profileId).toList();
    _profiles.removeWhere((p) => p.id == profileId);
    _apiKeys.remove(profileId);
    _passwords.remove(profileId);
    _apiKeys.remove('syncthing_$profileId');
    final remainingKeys = <String>{};
    for (final p in _profiles) {
      remainingKeys.addAll(_pinKeysForProfile(p));
    }
    for (final profile in removed) {
      for (final key in _pinKeysForProfile(profile)) {
        if (!remainingKeys.contains(key)) {
          _pins.remove(key);
        }
      }
    }
  }

  @override
  Future<String?> getApiKey(String profileId) async {
    getApiKeyCalls++;
    return _apiKeys[profileId];
  }

  @override
  Future<void> saveApiKey(String profileId, String apiKey) async {
    _apiKeys[profileId] = apiKey;
  }

  @override
  Future<void> deleteApiKey(String profileId) async {
    _apiKeys.remove(profileId);
  }

  @override
  Future<String?> getSavedPassword(String profileId) async =>
      simulateVolatileFallback ? null : _passwords[profileId];

  @override
  Future<void> savePassword(String profileId, String password) async {
    if (simulateVolatileFallback) {
      throw StateError(
        'OS Keychain is unavailable; refusing to persist password without hardware keychain.',
      );
    }
    _passwords[profileId] = password;
  }

  @override
  Future<void> deletePassword(String profileId) async {
    _passwords.remove(profileId);
  }

  @override
  Future<VaultReadResult<String>> readPinnedFingerprintResult(
    String serverKey,
  ) async {
    if (_consumeUnavailable()) {
      return const VaultUnavailable<String>(
        'Simulated transient Keychain read error',
      );
    }
    final pin = _pins[serverKey];
    if (pin != null) return VaultFound<String>(pin);
    return const VaultAbsent<String>();
  }

  @override
  Future<String?> getPinnedFingerprint(String serverKey) async {
    final res = await readPinnedFingerprintResult(serverKey);
    return switch (res) {
      VaultFound<String>(:final value) => value,
      VaultAbsent<String>() => null,
      VaultUnavailable<String>(:final error) => throw VaultUnavailableException(
          'OS Keychain read failed for TLS pin "$serverKey"; refusing silent TOFU downgrade.',
          cause: error,
        ),
    };
  }

  @override
  Future<void> savePinnedFingerprint(String serverKey, String sha256Hex) async {
    _pins[serverKey] = TofuCertVerifier.normalizeFingerprint(sha256Hex);
  }

  @override
  Future<void> removePinnedFingerprint(String serverKey) async {
    _pins.remove(serverKey);
  }

  @override
  Future<Map<String, String>> listPinnedFingerprints() async =>
      Map.unmodifiable(_pins);

  @override
  Future<VaultReadResult<bool>> readBiometricLockResult() async {
    if (_consumeUnavailable()) {
      return const VaultUnavailable<bool>(
        'Simulated transient Keychain read error',
      );
    }
    return VaultFound<bool>(await isBiometricLockEnabled());
  }

  @override
  Future<bool> isBiometricLockEnabled() async {
    if (_consumeUnavailable()) {
      return biometricSupported;
    }
    return _biometricEnabled;
  }

  @override
  Future<void> setBiometricLockEnabled(bool enabled) async {
    if (_consumeUnavailable()) {
      throw const VaultUnavailableException(
        'OS Keychain write failed for biometric lock toggle.',
      );
    }
    _biometricEnabled = enabled;
  }

  @override
  Future<bool> canCheckBiometrics() async => biometricSupported;

  @override
  Future<bool> authenticateBiometric(String reason) async {
    biometricAuthCalls++;
    return biometricAuthResult;
  }

  @override
  Future<BiometricAuthResult> authenticateBiometricDetailed(
    String reason,
  ) async {
    final ok = await authenticateBiometric(reason);
    return ok
        ? const BiometricAuthResult.success()
        : BiometricAuthResult.failure(biometricFailureReason);
  }

  @override
  Future<List<int>> getOrCreateVaultMasterKey() async {
    if (_consumeUnavailable()) {
      throw const VaultUnavailableException(
        'OS Keychain read failed; refusing to regenerate Config Vault master key.',
      );
    }
    return _vaultMasterKey ??=
        List<int>.generate(32, (i) => (i * 17 + 42) & 0xff);
  }
}
