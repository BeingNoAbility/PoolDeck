import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';

/// Two-tier PoolDeck workspace complexity mode:
/// - [WorkspaceMode.simple] (default): Warm, plain-language consumer NAS deck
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
///
/// Decouples lightweight System Pulse telemetry (1 cheap `reporting.get_data`
/// RPC for CPU/RAM/ARC/NIC rates) from heavier full-state sync (pools, disks,
/// datasets, shares, apps, VMs, alerts) so users can enjoy responsive live
/// charts without hammering their TrueNAS middleware or draining battery.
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

  String shortBadge({required bool isZh}) => switch (this) {
        DashboardRefreshPreset.realtime => isZh ? '5s 自动' : '5s Auto',
        DashboardRefreshPreset.balanced => isZh ? '15s 自动' : '15s Auto',
        DashboardRefreshPreset.eco => isZh ? '30s 自动' : '30s Auto',
        DashboardRefreshPreset.lowPower => isZh ? '60s 自动' : '60s Auto',
        DashboardRefreshPreset.manual => isZh ? '仅手动' : 'Manual',
      };

  String localizedTitle({required bool isZh}) => switch (this) {
        DashboardRefreshPreset.realtime =>
          isZh ? '实时（5 秒脉搏 / 30 秒全量）' : 'Real-Time (5s pulse / 30s full)',
        DashboardRefreshPreset.balanced => isZh
            ? '标准（15 秒脉搏 / 60 秒全量，推荐）'
            : 'Balanced (15s pulse / 60s full, Recommended)',
        DashboardRefreshPreset.eco =>
          isZh ? '节能（30 秒脉搏 / 2 分钟全量）' : 'Eco (30s pulse / 2m full)',
        DashboardRefreshPreset.lowPower =>
          isZh ? '低频（60 秒脉搏 / 5 分钟全量）' : 'Low Power (60s pulse / 5m full)',
        DashboardRefreshPreset.manual =>
          isZh ? '仅手动刷新（仍保留实时告警推送）' : 'Manual Only (Live alert push stays on)',
      };

  static DashboardRefreshPreset fromStorage(String? raw) {
    if (raw == null || raw.isEmpty) return DashboardRefreshPreset.balanced;
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return DashboardRefreshPreset.balanced;
  }
}

/// App-wide user preferences (Theme, Locale, Progressive Disclosure toggle,
/// Refresh Cadence, and Biometric lock setting), persisted locally across cold starts.
class AppPreferencesViewModel extends ChangeNotifier {
  AppPreferencesViewModel({
    required this.vaultService,
    Locale? initialLocale,
    ThemeMode initialThemeMode = ThemeMode.system,
    WorkspaceMode initialWorkspaceMode = WorkspaceMode.simple,
  })  : _locale = initialLocale,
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
  static const int _maxPersistedCardStates = 256;

  final SecureVaultService vaultService;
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

  bool _biometricSupported = false;
  bool get biometricSupported => _biometricSupported;

  bool _autoReconnectLastServer = false;
  bool get autoReconnectLastServer => _autoReconnectLastServer;

  /// Opt-in Android `FLAG_SECURE` screen-capture protection (default `false`
  /// so normal users are never blocked from taking screenshots).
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

  /// When `false` (default), L1 low-risk reversible actions execute directly
  /// with a SnackBar RPC summary; Pro users may opt in to force Dry-Run previews.
  bool _alwaysPreviewLowRiskRpc = false;
  bool get alwaysPreviewLowRiskRpc => _alwaysPreviewLowRiskRpc;

  /// Per-card persisted expansion states (keyed by `<serverId>::<persistKey>`),
  /// capped to [_maxPersistedCardStates] most-recent entries.
  final Map<String, bool> _cardExpansionStates = <String, bool>{};
  int get persistedCardStateCount => _cardExpansionStates.length;

  bool? getCardExpanded(String scopedKey) => _cardExpansionStates[scopedKey];

  /// Persists a user's explicit expand/collapse choice without rebuilding the
  /// entire MaterialApp tree (individual collapsible widgets hold local state).
  void setCardExpanded(String scopedKey, bool expanded) {
    final trimmed = scopedKey.trim();
    if (trimmed.isEmpty) return;
    _cardExpansionStates.remove(trimmed);
    _cardExpansionStates[trimmed] = expanded;
    while (_cardExpansionStates.length > _maxPersistedCardStates) {
      _cardExpansionStates.remove(_cardExpansionStates.keys.first);
    }
    unawaited(
      vaultService.setPreference(
        _prefCardExpansionStates,
        jsonEncode(_cardExpansionStates),
      ),
    );
  }

  void clearCardExpansionStates() {
    if (_cardExpansionStates.isEmpty) return;
    _cardExpansionStates.clear();
    unawaited(vaultService.setPreference(_prefCardExpansionStates, ''));
    notifyListeners();
  }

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
    final savedMode = await vaultService.getPreference(_prefWorkspaceMode);
    if (savedMode == WorkspaceMode.pro.name) {
      _workspaceMode = WorkspaceMode.pro;
    } else if (savedMode == WorkspaceMode.simple.name) {
      _workspaceMode = WorkspaceMode.simple;
    }
    final savedDismissed =
        await vaultService.getPreference(_prefDismissedSignposts);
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
    final savedRefresh = await vaultService.getPreference(_prefRefreshPreset);
    _refreshPreset = DashboardRefreshPreset.fromStorage(savedRefresh);
    final savedWelcome =
        await vaultService.getPreference(_prefWelcomeGuideCompleted);
    _hasCompletedWelcomeGuide = savedWelcome == 'true';
    final savedBioPrompt =
        await vaultService.getPreference(_prefBiometricPromptDismissed);
    _biometricPromptDismissed = savedBioPrompt == 'true';
    final savedChecklistDismissed =
        await vaultService.getPreference(_prefOnboardingChecklistDismissed);
    _onboardingChecklistDismissed = savedChecklistDismissed == 'true';
    final savedLowRiskPreview =
        await vaultService.getPreference(_prefAlwaysPreviewLowRiskRpc);
    _alwaysPreviewLowRiskRpc = savedLowRiskPreview == 'true';
    final savedCardStates =
        await vaultService.getPreference(_prefCardExpansionStates);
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
      } catch (_) {}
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

  void setWorkspaceMode(WorkspaceMode mode) {
    if (_workspaceMode == mode) return;
    _workspaceMode = mode;
    unawaited(vaultService.setPreference(_prefWorkspaceMode, mode.name));
    notifyListeners();
  }

  void setProMode(bool enabled) {
    setWorkspaceMode(enabled ? WorkspaceMode.pro : WorkspaceMode.simple);
  }

  void toggleWorkspaceMode() {
    setWorkspaceMode(isProMode ? WorkspaceMode.simple : WorkspaceMode.pro);
  }

  void dismissSignpost(String id) {
    if (_dismissedSignposts.add(id)) {
      unawaited(
        vaultService.setPreference(
          _prefDismissedSignposts,
          _dismissedSignposts.join(','),
        ),
      );
      notifyListeners();
    }
  }

  void resetDismissedSignposts() {
    if (_dismissedSignposts.isEmpty) return;
    _dismissedSignposts.clear();
    unawaited(vaultService.setPreference(_prefDismissedSignposts, ''));
    notifyListeners();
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

  void setRefreshPreset(DashboardRefreshPreset preset) {
    if (_refreshPreset == preset) return;
    _refreshPreset = preset;
    unawaited(vaultService.setPreference(_prefRefreshPreset, preset.name));
    notifyListeners();
  }

  void completeWelcomeGuide() {
    if (_hasCompletedWelcomeGuide) return;
    _hasCompletedWelcomeGuide = true;
    unawaited(vaultService.setPreference(_prefWelcomeGuideCompleted, 'true'));
    notifyListeners();
  }

  void resetWelcomeGuide() {
    if (!_hasCompletedWelcomeGuide) return;
    _hasCompletedWelcomeGuide = false;
    unawaited(vaultService.setPreference(_prefWelcomeGuideCompleted, 'false'));
    notifyListeners();
  }

  void dismissBiometricPrompt() {
    if (_biometricPromptDismissed) return;
    _biometricPromptDismissed = true;
    unawaited(
      vaultService.setPreference(_prefBiometricPromptDismissed, 'true'),
    );
    notifyListeners();
  }

  void dismissOnboardingChecklist() {
    if (_onboardingChecklistDismissed) return;
    _onboardingChecklistDismissed = true;
    unawaited(
      vaultService.setPreference(_prefOnboardingChecklistDismissed, 'true'),
    );
    notifyListeners();
  }

  void setAlwaysPreviewLowRiskRpc(bool value) {
    if (_alwaysPreviewLowRiskRpc == value) return;
    _alwaysPreviewLowRiskRpc = value;
    unawaited(
      vaultService.setPreference(
        _prefAlwaysPreviewLowRiskRpc,
        value ? 'true' : 'false',
      ),
    );
    notifyListeners();
  }
}
