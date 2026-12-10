import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';

/// Secure local credential and server-profile vault backed by OS keychains.
abstract interface class SecureVaultService implements CertPinStore {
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

  Future<bool> isBiometricLockEnabled();
  Future<void> setBiometricLockEnabled(bool enabled);
  Future<bool> canCheckBiometrics();
  Future<bool> authenticateBiometric(String reason);

  /// Returns a 32-byte AES-256 master key stored in the OS Keychain for
  /// encrypting sensitive Config Vault backups at rest.
  Future<List<int>> getOrCreateVaultMasterKey();

  /// True when the OS Keychain backend failed and the vault had to fall back
  /// to process-local volatile memory (e.g. headless Linux without Secret Service).
  bool get isUsingVolatileFallback;

  /// Lightweight persisted UI preferences (locale, theme mode, technical toggle).
  Future<String?> getPreference(String key);
  Future<void> setPreference(String key, String? value);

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
              mOptions: MacOsOptions(
                accessibility: KeychainAccessibility.unlocked_this_device,
              ),
            ),
        _localAuth = localAuth ?? LocalAuthentication();

  static const _profilesKey = 'pooldeck_server_profiles_v1';
  static const _biometricKey = 'pooldeck_biometric_lock_v1';
  static const _vaultMasterKey = 'pooldeck_config_vault_master_key_v1';
  static const _prefPrefix = 'pooldeck_pref_';
  static const _apiKeyPrefix = 'pooldeck_api_key_';
  static const _passwordPrefix = 'pooldeck_pwd_';
  static const _certPinPrefix = 'pooldeck_cert_pin_';

  final FlutterSecureStorage _storage;
  final LocalAuthentication _localAuth;
  // In-memory fallback ONLY populated if OS keychain storage actually throws
  // (e.g. headless Linux without secret-service). Never mirrors secrets when
  // the real OS keychain succeeds.
  final Map<String, String> _fallbackMemory = {};
  bool _usingVolatileFallback = false;

  @override
  bool get isUsingVolatileFallback => _usingVolatileFallback;

  Future<String?> _read(String key) async {
    try {
      final val = await _storage.read(key: key);
      // Self-heal transient keychain unavailability once OS storage responds.
      _usingVolatileFallback = false;
      if (val != null) return val;
      return _fallbackMemory[key];
    } catch (_) {
      _usingVolatileFallback = true;
      return _fallbackMemory[key];
    }
  }

  Future<void> _write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      // Keychain write succeeded: clear fallback flag and remove heap copy.
      _usingVolatileFallback = false;
      _fallbackMemory.remove(key);
    } catch (_) {
      // Headless Linux / CI environments without gnome-keyring fall back safely.
      _usingVolatileFallback = true;
      _fallbackMemory[key] = value;
    }
  }

  Future<void> _delete(String key) async {
    _fallbackMemory.remove(key);
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }

  @override
  Future<List<NasServerProfile>> loadProfiles() async {
    final raw = await _read(_profilesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(NasServerProfile.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveProfile(NasServerProfile profile) async {
    final profiles = (await loadProfiles()).toList();
    final idx = profiles.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      profiles[idx] = profile;
    } else {
      profiles.add(profile);
    }
    await _write(
      _profilesKey,
      jsonEncode(profiles.map((p) => p.toJson()).toList()),
    );
  }

  @override
  Future<void> deleteProfile(String profileId) async {
    final existing = await loadProfiles();
    final removed = existing.where((p) => p.id == profileId).toList();
    final remaining = existing.where((p) => p.id != profileId).toList();
    await _write(
      _profilesKey,
      jsonEncode(remaining.map((p) => p.toJson()).toList()),
    );
    await deleteApiKey(profileId);
    await deletePassword(profileId);
    // Clean up associated Syncthing API key and TOFU certificate pins ONLY if
    // no other remaining saved profile references the same host:port key.
    await deleteApiKey('syncthing_$profileId');
    final stillReferencedKeys = <String>{};
    for (final p in remaining) {
      stillReferencedKeys.add(TofuCertVerifier.serverKeyFor(p.lanWsUri));
      final rem = p.remoteWsUri;
      if (rem != null) {
        stillReferencedKeys.add(TofuCertVerifier.serverKeyFor(rem));
      }
    }
    for (final profile in removed) {
      final lanKey = TofuCertVerifier.serverKeyFor(profile.lanWsUri);
      if (!stillReferencedKeys.contains(lanKey)) {
        await removePinnedFingerprint(lanKey);
      }
      final remoteUri = profile.remoteWsUri;
      if (remoteUri != null) {
        final remoteKey = TofuCertVerifier.serverKeyFor(remoteUri);
        if (!stillReferencedKeys.contains(remoteKey)) {
          await removePinnedFingerprint(remoteKey);
        }
      }
    }
  }

  @override
  Future<String?> getApiKey(String profileId) =>
      _read('$_apiKeyPrefix$profileId');

  @override
  Future<void> saveApiKey(String profileId, String apiKey) =>
      _write('$_apiKeyPrefix$profileId', apiKey);

  @override
  Future<void> deleteApiKey(String profileId) =>
      _delete('$_apiKeyPrefix$profileId');

  @override
  Future<String?> getSavedPassword(String profileId) async {
    if (_usingVolatileFallback) return null;
    try {
      return await _storage.read(key: '$_passwordPrefix$profileId');
    } catch (_) {
      _usingVolatileFallback = true;
      return null;
    }
  }

  @override
  Future<void> savePassword(String profileId, String password) async {
    if (_usingVolatileFallback) {
      throw StateError(
        'OS Keychain is unavailable; refusing to persist password without hardware keychain.',
      );
    }
    try {
      await _storage.write(
        key: '$_passwordPrefix$profileId',
        value: password,
      );
    } catch (_) {
      _usingVolatileFallback = true;
      throw StateError(
        'OS Keychain write failed; refusing to persist password in fallback storage.',
      );
    }
  }

  @override
  Future<void> deletePassword(String profileId) =>
      _delete('$_passwordPrefix$profileId');

  @override
  Future<String?> getPinnedFingerprint(String serverKey) =>
      _read('$_certPinPrefix$serverKey');

  @override
  Future<void> savePinnedFingerprint(String serverKey, String sha256Hex) =>
      _write(
        '$_certPinPrefix$serverKey',
        TofuCertVerifier.normalizeFingerprint(sha256Hex),
      );

  @override
  Future<void> removePinnedFingerprint(String serverKey) =>
      _delete('$_certPinPrefix$serverKey');

  @override
  Future<Map<String, String>> listPinnedFingerprints() async {
    final result = <String, String>{};
    try {
      final all = await _storage.readAll();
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
  Future<bool> isBiometricLockEnabled() async =>
      (await _read(_biometricKey)) == 'true';

  @override
  Future<void> setBiometricLockEnabled(bool enabled) =>
      _write(_biometricKey, enabled ? 'true' : 'false');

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
    try {
      return await _localAuth.authenticate(localizedReason: reason);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<int>> getOrCreateVaultMasterKey() async {
    final existing = await _read(_vaultMasterKey);
    if (existing != null && existing.isNotEmpty) {
      try {
        final decoded = base64Decode(existing);
        if (decoded.length == 32) return decoded;
      } catch (_) {}
    }
    final rng = Random.secure();
    final key = List<int>.generate(32, (_) => rng.nextInt(256));
    await _write(_vaultMasterKey, base64Encode(key));
    return key;
  }

  @override
  Future<String?> getPreference(String key) => _read('$_prefPrefix$key');

  @override
  Future<void> setPreference(String key, String? value) {
    if (value == null || value.isEmpty) {
      return _delete('$_prefPrefix$key');
    }
    return _write('$_prefPrefix$key', value);
  }
}

/// Deterministic in-memory vault for automated unit and widget tests.
class InMemorySecureVaultService implements SecureVaultService {
  final List<NasServerProfile> _profiles = [];
  final Map<String, String> _apiKeys = {};
  final Map<String, String> _passwords = {};
  final Map<String, String> _pins = {};
  final Map<String, String> _prefs = {};
  bool _biometricEnabled = false;
  bool biometricAuthResult = true;
  int biometricAuthCalls = 0;
  List<int>? _vaultMasterKey;
  bool simulateVolatileFallback = false;

  @override
  bool get isUsingVolatileFallback => simulateVolatileFallback;

  @override
  Future<List<NasServerProfile>> loadProfiles() async => List.unmodifiable(_profiles);

  @override
  Future<void> saveProfile(NasServerProfile profile) async {
    final idx = _profiles.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      _profiles[idx] = profile;
    } else {
      _profiles.add(profile);
    }
  }

  @override
  Future<void> deleteProfile(String profileId) async {
    final removed = _profiles.where((p) => p.id == profileId).toList();
    _profiles.removeWhere((p) => p.id == profileId);
    _apiKeys.remove(profileId);
    _passwords.remove(profileId);
    _apiKeys.remove('syncthing_$profileId');
    final remainingKeys = <String>{};
    for (final p in _profiles) {
      remainingKeys.add(TofuCertVerifier.serverKeyFor(p.lanWsUri));
      final r = p.remoteWsUri;
      if (r != null) {
        remainingKeys.add(TofuCertVerifier.serverKeyFor(r));
      }
    }
    for (final profile in removed) {
      final lanKey = TofuCertVerifier.serverKeyFor(profile.lanWsUri);
      if (!remainingKeys.contains(lanKey)) {
        _pins.remove(lanKey);
      }
      final remoteUri = profile.remoteWsUri;
      if (remoteUri != null) {
        final remoteKey = TofuCertVerifier.serverKeyFor(remoteUri);
        if (!remainingKeys.contains(remoteKey)) {
          _pins.remove(remoteKey);
        }
      }
    }
  }

  @override
  Future<String?> getApiKey(String profileId) async => _apiKeys[profileId];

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

  @override
  Future<Map<String, String>> listPinnedFingerprints() async =>
      Map.unmodifiable(_pins);

  @override
  Future<bool> isBiometricLockEnabled() async => _biometricEnabled;

  @override
  Future<void> setBiometricLockEnabled(bool enabled) async {
    _biometricEnabled = enabled;
  }

  @override
  Future<bool> canCheckBiometrics() async => true;

  @override
  Future<bool> authenticateBiometric(String reason) async {
    biometricAuthCalls++;
    return biometricAuthResult;
  }

  @override
  Future<List<int>> getOrCreateVaultMasterKey() async {
    return _vaultMasterKey ??= List<int>.generate(32, (i) => (i * 17 + 42) & 0xff);
  }

  @override
  Future<String?> getPreference(String key) async => _prefs[key];

  @override
  Future<void> setPreference(String key, String? value) async {
    if (value == null || value.isEmpty) {
      _prefs.remove(key);
    } else {
      _prefs[key] = value;
    }
  }
}
