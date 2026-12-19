import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

/// Two-tier PoolDeck workspace complexity mode:
/// - [WorkspaceMode.simple] (default): Calm, plain-language consumer NAS deck
///   hiding advanced enterprise modules unless Smart Presence detects existing
///   server resources (e.g., active VMs or NFS shares).
/// - [WorkspaceMode.pro]: Full TrueNAS administrator cockpit surfacing all
///   ZFS internals, 3-2-1 engines, virtualization, anti-lockout networking,
///   automation, boot environments, and low-level diagnostics.
enum WorkspaceMode {
  simple,
  pro;

  bool get isPro => this == WorkspaceMode.pro;
  bool get isSimple => this == WorkspaceMode.simple;
}

/// Configurable two-tier dashboard auto-refresh cadence.
enum DashboardRefreshPreset {
  realtime(
    pulseInterval: Duration(seconds: 5),
    fullInterval: Duration(seconds: 30),
  ),
  balanced(
    pulseInterval: Duration(seconds: 15),
    fullInterval: Duration(seconds: 60),
  ),
  eco(
    pulseInterval: Duration(seconds: 30),
    fullInterval: Duration(seconds: 120),
  ),
  lowPower(
    pulseInterval: Duration(seconds: 60),
    fullInterval: Duration(seconds: 300),
  ),
  manual(
    pulseInterval: null,
    fullInterval: null,
  );

  const DashboardRefreshPreset({
    required this.pulseInterval,
    required this.fullInterval,
  });

  final Duration? pulseInterval;
  final Duration? fullInterval;

  bool get isAutomatic => pulseInterval != null || fullInterval != null;

  String shortBadge(AppLocalizations l10n) => switch (this) {
        DashboardRefreshPreset.realtime => l10n.refreshBadge5s,
        DashboardRefreshPreset.balanced => l10n.refreshBadge15s,
        DashboardRefreshPreset.eco => l10n.refreshBadge30s,
        DashboardRefreshPreset.lowPower => l10n.refreshBadge60s,
        DashboardRefreshPreset.manual => l10n.refreshBadgeManual,
      };

  String localizedTitle(AppLocalizations l10n) => switch (this) {
        DashboardRefreshPreset.realtime => l10n.refreshTitle5s,
        DashboardRefreshPreset.balanced => l10n.refreshTitle15s,
        DashboardRefreshPreset.eco => l10n.refreshTitle30s,
        DashboardRefreshPreset.lowPower => l10n.refreshTitle60s,
        DashboardRefreshPreset.manual => l10n.refreshTitleManual,
      };

  static DashboardRefreshPreset fromStorage(String? raw) {
    if (raw == null || raw.isEmpty) return DashboardRefreshPreset.balanced;
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return DashboardRefreshPreset.balanced;
  }
}

/// App-wide user preferences (Theme, Locale, Workspace Mode, Refresh Cadence,
/// Card Fold Memory, and Biometric lock setting).
///
/// Storage boundary:
/// - Non-sensitive UI state lives strictly in [prefsStore] (single JSON file,
///   1 async read on cold boot, 400ms debounced atomic writes).
/// - Biometric lock authoritative state lives strictly in [vaultService]
///   (OS Keychain/Keystore) with tri-state Fail-Closed boot evaluation.
class AppPreferencesViewModel extends ChangeNotifier with SafeChangeNotifier {
  AppPreferencesViewModel({
    required this.vaultService,
    UiPreferencesStore? prefsStore,
    Locale? initialLocale,
    ThemeMode initialThemeMode = ThemeMode.system,
    WorkspaceMode initialWorkspaceMode = WorkspaceMode.simple,
  })  : prefsStore = prefsStore ??
            (vaultService is InMemorySecureVaultService
                ? InMemoryUiPreferencesStore()
                : LocalFileUiPreferencesStore()),
        _locale = initialLocale,
        _hasExplicitInitialLocale = initialLocale != null,
        _themeMode = initialThemeMode,
        _hasExplicitInitialTheme = initialThemeMode != ThemeMode.system,
        _workspaceMode = initialWorkspaceMode;

  static const _prefLocale = 'locale';
  static const _prefTheme = 'theme_mode';
  static const _prefWorkspaceMode = 'workspace_mode';
  static const _prefDismissedSignposts = 'dismissed_pro_signposts';
  static const _prefAutoReconnect = 'auto_reconnect_last_server';
  static const _prefScreenCaptureProtection = 'screen_capture_protection';
  static const _prefRefreshPreset = 'dashboard_refresh_preset';
  static const _prefWelcomeGuideCompleted = 'welcome_guide_completed';
  static const _prefBiometricPromptDismissed = 'biometric_prompt_dismissed';
  static const _prefOnboardingChecklistDismissed =
      'onboarding_checklist_dismissed';
  static const _prefAlwaysPreviewLowRiskRpc = 'always_preview_low_risk_rpc';
  static const _prefCardExpansionStates = 'card_expansion_states';
  static const _prefDesktopSidebarCollapsed = 'desktop_sidebar_collapsed';
  static const _prefRemoteBannerDismissed = 'remote_banner_dismissed';
  static const _prefBiometricLockHint = 'biometric_lock_hint';
  static const int _maxPersistedCardStates = 256;

  final SecureVaultService vaultService;
  final UiPreferencesStore prefsStore;
  final bool _hasExplicitInitialLocale;
  final bool _hasExplicitInitialTheme;

  ThemeMode _themeMode;
  ThemeMode get themeMode => _themeMode;

  Locale? _locale;
  Locale? get locale => _locale;

  WorkspaceMode _workspaceMode;
  WorkspaceMode get workspaceMode => _workspaceMode;
  bool get isProMode => _workspaceMode.isPro;
  bool get isSimpleMode => _workspaceMode.isSimple;

  final Set<String> _dismissedSignposts = <String>{};
  bool isSignpostDismissed(String id) => _dismissedSignposts.contains(id);

  bool _biometricLockEnabled = false;
  bool get biometricLockEnabled => _biometricLockEnabled;

  bool _biometricLockUnavailable = false;
  bool get biometricLockUnavailable => _biometricLockUnavailable;

  bool _biometricSupported = false;
  bool get biometricSupported => _biometricSupported;

  bool _autoReconnectLastServer = false;
  bool get autoReconnectLastServer => _autoReconnectLastServer;

  bool _screenCaptureProtectionEnabled = false;
  bool get screenCaptureProtectionEnabled => _screenCaptureProtectionEnabled;

  DashboardRefreshPreset _refreshPreset = DashboardRefreshPreset.balanced;
  DashboardRefreshPreset get refreshPreset => _refreshPreset;

  bool _hasCompletedWelcomeGuide = false;
  bool get hasCompletedWelcomeGuide => _hasCompletedWelcomeGuide;

  bool _biometricPromptDismissed = false;
  bool get biometricPromptDismissed => _biometricPromptDismissed;

  bool _onboardingChecklistDismissed = false;
  bool get onboardingChecklistDismissed => _onboardingChecklistDismissed;

  bool _alwaysPreviewLowRiskRpc = false;
  bool get alwaysPreviewLowRiskRpc => _alwaysPreviewLowRiskRpc;

  bool _desktopSidebarCollapsed = false;
  bool get desktopSidebarCollapsed => _desktopSidebarCollapsed;

  bool _remoteBannerDismissed = false;
  bool get remoteBannerDismissed => _remoteBannerDismissed;

  final Map<String, bool> _cardExpansionStates = <String, bool>{};
  int get persistedCardStateCount => _cardExpansionStates.length;

  /// Monotonically incremented whenever persisted card fold memory is cleared
  /// or purged so mounted `PoolDeckCollapsibleCard` instances reset cleanly.
  int _cardExpansionEpoch = 0;
  int get cardExpansionEpoch => _cardExpansionEpoch;

  bool? getCardExpanded(String scopedKey) => _cardExpansionStates[scopedKey];

  /// Persists an explicit expand/collapse choice via debounced local JSON
  /// storage without rebuilding the root `MaterialApp`.
  void setCardExpanded(String scopedKey, bool expanded) {
    final trimmed = scopedKey.trim();
    if (trimmed.isEmpty) return;
    _recordPreInitMutation(_prefCardExpansionStates);
    _cardExpansionStates.remove(trimmed);
    _cardExpansionStates[trimmed] = expanded;
    while (_cardExpansionStates.length > _maxPersistedCardStates) {
      _cardExpansionStates.remove(_cardExpansionStates.keys.first);
    }
    unawaited(
      prefsStore.setString(
        _prefCardExpansionStates,
        jsonEncode(_cardExpansionStates),
      ),
    );
  }

  void clearCardExpansionStates() {
    if (_cardExpansionStates.isEmpty) return;
    _recordPreInitMutation(_prefCardExpansionStates);
    _cardExpansionStates.clear();
    _cardExpansionEpoch++;
    unawaited(
      prefsStore.setString(_prefCardExpansionStates, '', immediate: true),
    );
    safeNotifyListeners();
  }

  /// Removes persisted fold memory and audit ignore keys for a deleted server.
  Future<void> purgeServerPreferences(String serverId) async {
    final prefix = '$serverId::';
    final before = _cardExpansionStates.length;
    _cardExpansionStates.removeWhere((k, _) => k.startsWith(prefix));
    if (_cardExpansionStates.length != before) {
      _recordPreInitMutation(_prefCardExpansionStates);
      _cardExpansionEpoch++;
      await prefsStore.setString(
        _prefCardExpansionStates,
        _cardExpansionStates.isEmpty ? '' : jsonEncode(_cardExpansionStates),
        immediate: true,
      );
      safeNotifyListeners();
    }
    await prefsStore.setString('ignored_audit_$serverId', '', immediate: true);
  }

  bool _initialized = false;
  bool get isInitialized => _initialized;
  final Set<String> _mutatedKeysBeforeInit = <String>{};

  void _recordPreInitMutation(String key) {
    if (!_initialized) {
      _mutatedKeysBeforeInit.add(key);
    }
  }

  Future<void> initialize() async {
    final loaded = await Future.wait<dynamic>([
      prefsStore.loadAll(),
      vaultService.canCheckBiometrics(),
      vaultService.readBiometricLockResult(),
    ]);
    final map = loaded[0] as Map<String, String>;
    _biometricSupported = loaded[1] as bool;
    final bioResult = loaded[2] as VaultReadResult<bool>;
    final bioHint = map[_prefBiometricLockHint] == 'true';

    if (!_mutatedKeysBeforeInit.contains(_prefBiometricLockHint)) {
      switch (bioResult) {
        case VaultFound<bool>(:final value):
          _biometricLockEnabled = value;
          _biometricLockUnavailable = false;
          if (value != bioHint) {
            unawaited(
              prefsStore.setString(
                _prefBiometricLockHint,
                value ? 'true' : 'false',
              ),
            );
          }
        case VaultAbsent<bool>():
          _biometricLockEnabled = false;
          _biometricLockUnavailable = false;
        case VaultUnavailable<bool>():
          // Fail-Closed: if biometrics were ever enabled OR this hardware supports
          // biometrics, stay locked when OS Keychain throws transiently.
          final mustFailClosed = bioHint || _biometricSupported;
          _biometricLockEnabled = mustFailClosed;
          _biometricLockUnavailable = mustFailClosed;
      }
    }

    _hydratePreferencesFromMap(map);
    await AndroidPlatformSecurityBridge.setFlagSecure(
      _screenCaptureProtectionEnabled,
    );
    _mutatedKeysBeforeInit.clear();
    _initialized = true;
    safeNotifyListeners();
  }

  void _hydratePreferencesFromMap(Map<String, String> map) {
    if (!_hasExplicitInitialLocale &&
        !_mutatedKeysBeforeInit.contains(_prefLocale)) {
      final savedLocale = map[_prefLocale];
      if (savedLocale == 'en' || savedLocale == 'zh') {
        _locale = Locale(savedLocale!);
      }
    }
    if (!_hasExplicitInitialTheme &&
        !_mutatedKeysBeforeInit.contains(_prefTheme)) {
      final savedTheme = map[_prefTheme];
      if (savedTheme == 'light') {
        _themeMode = ThemeMode.light;
      } else if (savedTheme == 'dark') {
        _themeMode = ThemeMode.dark;
      } else if (savedTheme == 'system') {
        _themeMode = ThemeMode.system;
      }
    }
    if (!_mutatedKeysBeforeInit.contains(_prefWorkspaceMode)) {
      final savedMode = map[_prefWorkspaceMode];
      if (savedMode == WorkspaceMode.pro.name) {
        _workspaceMode = WorkspaceMode.pro;
      } else if (savedMode == WorkspaceMode.simple.name) {
        _workspaceMode = WorkspaceMode.simple;
      }
    }
    if (!_mutatedKeysBeforeInit.contains(_prefDismissedSignposts)) {
      final savedDismissed = map[_prefDismissedSignposts];
      if (savedDismissed != null && savedDismissed.isNotEmpty) {
        _dismissedSignposts
          ..clear()
          ..addAll(
            savedDismissed
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty),
          );
      }
    }
    if (!_mutatedKeysBeforeInit.contains(_prefAutoReconnect)) {
      final savedAutoReconnect = map[_prefAutoReconnect];
      if (savedAutoReconnect == 'true' || savedAutoReconnect == 'false') {
        _autoReconnectLastServer = savedAutoReconnect == 'true';
      }
    }
    if (!_mutatedKeysBeforeInit.contains(_prefScreenCaptureProtection)) {
      final savedScreenProt = map[_prefScreenCaptureProtection];
      if (savedScreenProt == 'true' || savedScreenProt == 'false') {
        _screenCaptureProtectionEnabled = savedScreenProt == 'true';
      }
    }
    if (!_mutatedKeysBeforeInit.contains(_prefRefreshPreset)) {
      _refreshPreset = DashboardRefreshPreset.fromStorage(
        map[_prefRefreshPreset],
      );
    }
    if (!_mutatedKeysBeforeInit.contains(_prefWelcomeGuideCompleted)) {
      _hasCompletedWelcomeGuide = map[_prefWelcomeGuideCompleted] == 'true';
    }
    if (!_mutatedKeysBeforeInit.contains(_prefBiometricPromptDismissed)) {
      _biometricPromptDismissed = map[_prefBiometricPromptDismissed] == 'true';
    }
    if (!_mutatedKeysBeforeInit.contains(_prefOnboardingChecklistDismissed)) {
      _onboardingChecklistDismissed =
          map[_prefOnboardingChecklistDismissed] == 'true';
    }
    if (!_mutatedKeysBeforeInit.contains(_prefAlwaysPreviewLowRiskRpc)) {
      _alwaysPreviewLowRiskRpc = map[_prefAlwaysPreviewLowRiskRpc] == 'true';
    }
    if (!_mutatedKeysBeforeInit.contains(_prefDesktopSidebarCollapsed)) {
      _desktopSidebarCollapsed = map[_prefDesktopSidebarCollapsed] == 'true';
    }
    if (!_mutatedKeysBeforeInit.contains(_prefRemoteBannerDismissed)) {
      _remoteBannerDismissed = map[_prefRemoteBannerDismissed] == 'true';
    }
    if (!_mutatedKeysBeforeInit.contains(_prefCardExpansionStates)) {
      final savedCardStates = map[_prefCardExpansionStates];
      if (savedCardStates != null && savedCardStates.isNotEmpty) {
        try {
          final decoded = jsonDecode(savedCardStates);
          if (decoded is Map) {
            _cardExpansionStates.clear();
            for (final entry in decoded.entries) {
              if (entry.value is bool) {
                _cardExpansionStates[entry.key.toString()] = entry.value as bool;
              }
            }
          }
        } on FormatException {
          _cardExpansionStates.clear();
        }
      }
    }
  }

  /// Re-evaluates biometric lock state from OS Keychain after a transient
  /// Keychain error (Fail-Closed recovery flow).
  Future<bool> retryBiometricVaultCheck() async {
    final bioResult = await vaultService.readBiometricLockResult();
    switch (bioResult) {
      case VaultFound<bool>(:final value):
        _biometricLockEnabled = value;
        _biometricLockUnavailable = false;
        safeNotifyListeners();
        return !value;
      case VaultAbsent<bool>():
        _biometricLockEnabled = false;
        _biometricLockUnavailable = false;
        safeNotifyListeners();
        return true;
      case VaultUnavailable<bool>():
        _biometricLockUnavailable = true;
        safeNotifyListeners();
        return false;
    }
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _recordPreInitMutation(_prefTheme);
    _themeMode = mode;
    unawaited(prefsStore.setString(_prefTheme, mode.name, immediate: true));
    safeNotifyListeners();
  }

  void setLocale(Locale? locale) {
    if (_locale == locale) return;
    _recordPreInitMutation(_prefLocale);
    _locale = locale;
    unawaited(
      prefsStore.setString(_prefLocale, locale?.languageCode, immediate: true),
    );
    safeNotifyListeners();
  }

  void setWorkspaceMode(WorkspaceMode mode) {
    if (_workspaceMode == mode) return;
    _recordPreInitMutation(_prefWorkspaceMode);
    _workspaceMode = mode;
    unawaited(
      prefsStore.setString(_prefWorkspaceMode, mode.name, immediate: true),
    );
    safeNotifyListeners();
  }

  void setProMode(bool enabled) {
    setWorkspaceMode(enabled ? WorkspaceMode.pro : WorkspaceMode.simple);
  }

  void toggleWorkspaceMode() {
    setWorkspaceMode(isProMode ? WorkspaceMode.simple : WorkspaceMode.pro);
  }

  void dismissSignpost(String id) {
    if (_dismissedSignposts.add(id)) {
      _recordPreInitMutation(_prefDismissedSignposts);
      unawaited(
        prefsStore.setString(
          _prefDismissedSignposts,
          _dismissedSignposts.join(','),
        ),
      );
      safeNotifyListeners();
    }
  }

  void resetDismissedSignposts() {
    if (_dismissedSignposts.isEmpty) return;
    _recordPreInitMutation(_prefDismissedSignposts);
    _dismissedSignposts.clear();
    unawaited(prefsStore.setString(_prefDismissedSignposts, '', immediate: true));
    safeNotifyListeners();
  }

  Future<void> setBiometricLockEnabled(bool value) async {
    _recordPreInitMutation(_prefBiometricLockHint);
    await vaultService.setBiometricLockEnabled(value);
    _biometricLockEnabled = value;
    _biometricLockUnavailable = false;
    await prefsStore.setString(
      _prefBiometricLockHint,
      value ? 'true' : 'false',
      immediate: true,
    );
    safeNotifyListeners();
  }

  void setAutoReconnectLastServer(bool value) {
    if (_autoReconnectLastServer == value) return;
    _recordPreInitMutation(_prefAutoReconnect);
    _autoReconnectLastServer = value;
    unawaited(
      prefsStore.setString(
        _prefAutoReconnect,
        value ? 'true' : 'false',
        immediate: true,
      ),
    );
    safeNotifyListeners();
  }

  Future<void> setScreenCaptureProtectionEnabled(bool value) async {
    if (_screenCaptureProtectionEnabled == value) return;
    _recordPreInitMutation(_prefScreenCaptureProtection);
    _screenCaptureProtectionEnabled = value;
    await prefsStore.setString(
      _prefScreenCaptureProtection,
      value ? 'true' : 'false',
      immediate: true,
    );
    await AndroidPlatformSecurityBridge.setFlagSecure(value);
    safeNotifyListeners();
  }

  void setRefreshPreset(DashboardRefreshPreset preset) {
    if (_refreshPreset == preset) return;
    _recordPreInitMutation(_prefRefreshPreset);
    _refreshPreset = preset;
    unawaited(
      prefsStore.setString(_prefRefreshPreset, preset.name, immediate: true),
    );
    safeNotifyListeners();
  }

  void completeWelcomeGuide() {
    if (_hasCompletedWelcomeGuide) return;
    _recordPreInitMutation(_prefWelcomeGuideCompleted);
    _hasCompletedWelcomeGuide = true;
    unawaited(
      prefsStore.setString(_prefWelcomeGuideCompleted, 'true', immediate: true),
    );
    safeNotifyListeners();
  }

  void resetWelcomeGuide() {
    if (_initialized && !_hasCompletedWelcomeGuide) return;
    _recordPreInitMutation(_prefWelcomeGuideCompleted);
    _hasCompletedWelcomeGuide = false;
    unawaited(
      prefsStore.setString(_prefWelcomeGuideCompleted, 'false', immediate: true),
    );
    safeNotifyListeners();
  }

  void dismissBiometricPrompt() {
    if (_biometricPromptDismissed) return;
    _recordPreInitMutation(_prefBiometricPromptDismissed);
    _biometricPromptDismissed = true;
    unawaited(
      prefsStore.setString(
        _prefBiometricPromptDismissed,
        'true',
        immediate: true,
      ),
    );
    safeNotifyListeners();
  }

  void dismissOnboardingChecklist() {
    if (_onboardingChecklistDismissed) return;
    _recordPreInitMutation(_prefOnboardingChecklistDismissed);
    _onboardingChecklistDismissed = true;
    unawaited(
      prefsStore.setString(
        _prefOnboardingChecklistDismissed,
        'true',
        immediate: true,
      ),
    );
    safeNotifyListeners();
  }

  void setAlwaysPreviewLowRiskRpc(bool value) {
    if (_alwaysPreviewLowRiskRpc == value) return;
    _recordPreInitMutation(_prefAlwaysPreviewLowRiskRpc);
    _alwaysPreviewLowRiskRpc = value;
    unawaited(
      prefsStore.setString(
        _prefAlwaysPreviewLowRiskRpc,
        value ? 'true' : 'false',
        immediate: true,
      ),
    );
    safeNotifyListeners();
  }

  void setDesktopSidebarCollapsed(bool value) {
    if (_desktopSidebarCollapsed == value) return;
    _recordPreInitMutation(_prefDesktopSidebarCollapsed);
    _desktopSidebarCollapsed = value;
    unawaited(
      prefsStore.setString(
        _prefDesktopSidebarCollapsed,
        value ? 'true' : 'false',
      ),
    );
    safeNotifyListeners();
  }

  void dismissRemoteBanner() {
    if (_remoteBannerDismissed) return;
    _recordPreInitMutation(_prefRemoteBannerDismissed);
    _remoteBannerDismissed = true;
    unawaited(
      prefsStore.setString(_prefRemoteBannerDismissed, 'true', immediate: true),
    );
    safeNotifyListeners();
  }

  @override
  void dispose() {
    prefsStore.dispose();
    super.dispose();
  }
}
