import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';

/// App-wide user preferences (Theme, Locale, Progressive Disclosure toggle,
/// and Biometric lock setting), persisted locally across cold starts.
class AppPreferencesViewModel extends ChangeNotifier {
  AppPreferencesViewModel({
    required this.vaultService,
    Locale? initialLocale,
    ThemeMode initialThemeMode = ThemeMode.system,
    bool initialShowTechnicalDetails = false,
  })  : _locale = initialLocale,
        _hasExplicitInitialLocale = initialLocale != null,
        _themeMode = initialThemeMode,
        _hasExplicitInitialTheme = initialThemeMode != ThemeMode.system,
        _showTechnicalDetails = initialShowTechnicalDetails;

  static const _prefLocale = 'locale';
  static const _prefTheme = 'theme_mode';
  static const _prefShowTech = 'show_technical_details';
  static const _prefAutoReconnect = 'auto_reconnect_last_server';
  static const _prefScreenCaptureProtection = 'screen_capture_protection';

  final SecureVaultService vaultService;
  final bool _hasExplicitInitialLocale;
  final bool _hasExplicitInitialTheme;

  ThemeMode _themeMode;
  ThemeMode get themeMode => _themeMode;

  Locale? _locale;
  Locale? get locale => _locale;

  bool _showTechnicalDetails;
  bool get showTechnicalDetails => _showTechnicalDetails;

  bool _biometricLockEnabled = false;
  bool get biometricLockEnabled => _biometricLockEnabled;

  bool _biometricSupported = false;
  bool get biometricSupported => _biometricSupported;

  bool _autoReconnectLastServer = false;
  bool get autoReconnectLastServer => _autoReconnectLastServer;

  /// Opt-in Android `FLAG_SECURE` screen-capture protection (default `false`
  /// so normal users are never blocked from taking screenshots).
  bool _screenCaptureProtectionEnabled = false;
  bool get screenCaptureProtectionEnabled => _screenCaptureProtectionEnabled;

  bool _initialized = false;
  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    _biometricSupported = await vaultService.canCheckBiometrics();
    _biometricLockEnabled = await vaultService.isBiometricLockEnabled();

    if (!_hasExplicitInitialLocale) {
      final savedLocale = await vaultService.getPreference(_prefLocale);
      if (savedLocale == 'en' || savedLocale == 'zh') {
        _locale = Locale(savedLocale!);
      }
    }
    if (!_hasExplicitInitialTheme) {
      final savedTheme = await vaultService.getPreference(_prefTheme);
      if (savedTheme == 'light') {
        _themeMode = ThemeMode.light;
      } else if (savedTheme == 'dark') {
        _themeMode = ThemeMode.dark;
      } else if (savedTheme == 'system') {
        _themeMode = ThemeMode.system;
      }
    }
    final savedTech = await vaultService.getPreference(_prefShowTech);
    if (savedTech == 'true' || savedTech == 'false') {
      _showTechnicalDetails = savedTech == 'true';
    }
    final savedAutoReconnect =
        await vaultService.getPreference(_prefAutoReconnect);
    if (savedAutoReconnect == 'true' || savedAutoReconnect == 'false') {
      _autoReconnectLastServer = savedAutoReconnect == 'true';
    }
    final savedScreenProt =
        await vaultService.getPreference(_prefScreenCaptureProtection);
    if (savedScreenProt == 'true' || savedScreenProt == 'false') {
      _screenCaptureProtectionEnabled = savedScreenProt == 'true';
    }
    await AndroidPlatformSecurityBridge.setFlagSecure(
      _screenCaptureProtectionEnabled,
    );
    _initialized = true;
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    unawaited(vaultService.setPreference(_prefTheme, mode.name));
    notifyListeners();
  }

  void setLocale(Locale? locale) {
    if (_locale == locale) return;
    _locale = locale;
    unawaited(vaultService.setPreference(_prefLocale, locale?.languageCode));
    notifyListeners();
  }

  void setShowTechnicalDetails(bool value) {
    if (_showTechnicalDetails == value) return;
    _showTechnicalDetails = value;
    unawaited(
      vaultService.setPreference(_prefShowTech, value ? 'true' : 'false'),
    );
    notifyListeners();
  }

  void toggleTechnicalDetails() {
    setShowTechnicalDetails(!_showTechnicalDetails);
  }

  Future<void> setBiometricLockEnabled(bool value) async {
    _biometricLockEnabled = value;
    await vaultService.setBiometricLockEnabled(value);
    notifyListeners();
  }

  void setAutoReconnectLastServer(bool value) {
    if (_autoReconnectLastServer == value) return;
    _autoReconnectLastServer = value;
    unawaited(
      vaultService.setPreference(_prefAutoReconnect, value ? 'true' : 'false'),
    );
    notifyListeners();
  }

  Future<void> setScreenCaptureProtectionEnabled(bool value) async {
    if (_screenCaptureProtectionEnabled == value) return;
    _screenCaptureProtectionEnabled = value;
    await vaultService.setPreference(
      _prefScreenCaptureProtection,
      value ? 'true' : 'false',
    );
    await AndroidPlatformSecurityBridge.setFlagSecure(value);
    notifyListeners();
  }
}
