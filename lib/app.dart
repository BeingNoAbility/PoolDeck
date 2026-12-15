import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';

class PoolDeckApp extends StatefulWidget {
  const PoolDeckApp({
    super.key,
    this.formFactorOverride,
    this.vaultServiceOverride,
    this.configVaultServiceOverride,
    this.discoveryServiceOverride,
    this.scrutinyClientOverride,
    this.initialLocale,
    this.initialThemeMode = ThemeMode.system,
    this.biometricGracePeriod = const Duration(seconds: 15),
  });

  final UiFormFactor? formFactorOverride;
  final SecureVaultService? vaultServiceOverride;
  final ConfigVaultService? configVaultServiceOverride;
  final LanDiscoveryService? discoveryServiceOverride;
  final ScrutinyRestClient? scrutinyClientOverride;
  final Locale? initialLocale;
  final ThemeMode initialThemeMode;
  final Duration biometricGracePeriod;

  @override
  State<PoolDeckApp> createState() => _PoolDeckAppState();
}

class _PoolDeckAppState extends State<PoolDeckApp>
    with WidgetsBindingObserver {
  late final TrueNasRpcClient _rpcClient;
  late final SecureVaultService _vaultService;
  late final NasRepository _repository;
  late final SystemOpsRepository _opsRepository;
  late final DataProtectionRepository _protectionRepository;
  late final SharingAndPoolRepository _sharingAndPoolRepository;
  late final VirtualizationRepository _virtualizationRepository;
  late final NetworkAndAutomationRepository _networkAndAutomationRepository;
  late final AppPreferencesViewModel _prefsVm;
  late final ConnectionViewModel _connectionVm;
  late final PulseMetricsViewModel _pulseVm;
  late final DashboardViewModel _dashboardVm;
  late final SystemOpsViewModel _opsVm;
  late final DataProtectionViewModel _protectionVm;
  late final SharingAndPoolViewModel _sharingAndPoolVm;
  late final VirtualizationViewModel _virtualizationVm;
  late final NetworkAndAutomationViewModel _networkAndAutomationVm;
  late final ApiCompatibilityViewModel _apiCompatVm;
  late final ScrutinyViewModel _scrutinyVm;
  late UiFormFactor _activeFormFactor;
  late GoRouter _router;

  bool _wasConnected = false;
  bool _wasActiveSession = false;
  bool _wasReadOnly = false;
  bool _wasServerReadOnly = false;
  String? _lastConnectedServerId;
  bool _prefsReady = false;
  bool _biometricLocked = false;
  DateTime? _backgroundPausedAt;
  String? _biometricError;

  Future<void> _initBiometricGate() async {
    try {
      await _prefsVm.initialize();
      if (!mounted) return;
      _dashboardVm.setRefreshPreset(_prefsVm.refreshPreset);
      setState(() {
        _prefsReady = true;
        if (_prefsVm.biometricLockEnabled) {
          _biometricLocked = true;
          FocusManager.instance.primaryFocus?.unfocus();
        }
      });
    } catch (_) {
      // Fail-safe against corrupt local preferences so the app never freezes
      // on an infinite blank splash screen; if biometric lock was enabled,
      // stay fail-closed locked.
      if (!mounted) return;
      setState(() {
        _prefsReady = true;
        if (_prefsVm.biometricLockEnabled) {
          _biometricLocked = true;
          FocusManager.instance.primaryFocus?.unfocus();
        }
      });
    }
  }

  void _onPrefsChanged() {
    _dashboardVm.setRefreshPreset(_prefsVm.refreshPreset);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundPausedAt ??= DateTime.now();
      _connectionVm.onAppPaused();
      _dashboardVm.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _backgroundPausedAt;
      _backgroundPausedAt = null;
      final shouldLock = pausedAt != null &&
          _prefsVm.biometricLockEnabled &&
          DateTime.now().difference(pausedAt) >= widget.biometricGracePeriod;
      if (shouldLock && mounted) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() {
          _biometricLocked = true;
          _biometricError = null;
        });
      }
      unawaited(_handleForegroundResume(locked: shouldLock || _biometricLocked));
    }
  }

  /// Sequences foreground recovery so the WebSocket liveness probe and silent
  /// reconnect complete BEFORE dashboard refresh fires, preventing a 15-RPC
  /// zombie storm into a half-open Android backgrounded socket.
  ///
  /// Security invariant: NEVER read OS Keystore credentials or reconnect while
  /// the biometric lock screen is active — wait until unlock succeeds.
  Future<void> _handleForegroundResume({required bool locked}) async {
    if (!mounted || locked || _biometricLocked) return;
    await _connectionVm.onAppResumed();
    if (!mounted || _biometricLocked) return;
    if (_connectionVm.isConnected) {
      _dashboardVm.onAppResumed();
    }
  }

  Future<void> _unlockBiometricGate(BuildContext context) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final ok = await _vaultService.authenticateBiometric(
      isZh ? '请验证身份以解锁 PoolDeck' : 'Authenticate to unlock PoolDeck',
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _biometricLocked = false;
        _biometricError = null;
      });
      unawaited(_handleForegroundResume(locked: false));
    } else {
      setState(() {
        _biometricError = isZh
            ? '身份验证未通过，请重试。'
            : 'Authentication failed. Please try again.';
      });
    }
  }

  void _clearAllDomainViewModels() {
    _pulseVm.clear();
    _dashboardVm.clear();
    _opsVm.clear();
    _protectionVm.clear();
    _sharingAndPoolVm.clear();
    _virtualizationVm.clear();
    _networkAndAutomationVm.clear();
    _apiCompatVm.clear();
    _scrutinyVm.clear();
  }

  void _onDashboardUpdated() {
    final snap = _dashboardVm.snapshot;
    if (snap != null) {
      unawaited(_scrutinyVm.syncForSnapshot(snap.installedApps));
    }
  }

  void _onConnectionChanged() {
    final nowConnected = _connectionVm.isConnected;
    final nowActiveSession = _connectionVm.hasActiveSession;
    final nowReadOnly = _connectionVm.isReadOnlySession;
    final nowServerReadOnly =
        _connectionVm.accessMode == SessionAccessMode.serverReadOnly ||
        _connectionVm.isServerDowngradedReadOnly;
    final nowServerId = _connectionVm.activeProfile?.id;
    final switchedServer = nowConnected &&
        nowServerId != null &&
        _lastConnectedServerId != null &&
        nowServerId != _lastConnectedServerId;

    if (switchedServer) {
      // Switching Server A -> Server B while staying inside the app: wipe ALL
      // cached ViewModel state & API compat locks so Server A data never leaks
      // into Server B.
      _clearAllDomainViewModels();
      _dashboardVm.refresh();
      _apiCompatVm.inspectConnectedServer();
    } else if (nowConnected && !_wasConnected) {
      if (_wasActiveSession && nowServerId == _lastConnectedServerId) {
        // Reconnected to the SAME server after transient drop: re-register
        // core.subscribe without wiping UI.
        _dashboardVm.onSessionReconnected();
      } else {
        _clearAllDomainViewModels();
        _dashboardVm.refresh();
      }
      _apiCompatVm.inspectConnectedServer();
    } else if (!nowActiveSession && _wasActiveSession) {
      // Explicit logout / return to onboarding: clear cached dashboard & ops state.
      _clearAllDomainViewModels();
      _lastConnectedServerId = null;
    } else if (nowConnected && nowReadOnly != _wasReadOnly) {
      if (nowServerReadOnly != _wasServerReadOnly) {
        // True server-side privilege change: clear & re-inspect RBAC methods.
        _dashboardVm.notifySessionChanged();
        _opsVm.clear();
        _protectionVm.clear();
        _sharingAndPoolVm.clear();
        _virtualizationVm.clear();
        _networkAndAutomationVm.clear();
        _apiCompatVm.inspectConnectedServer(force: true);
      } else {
        // Local client-side Read-Only lock toggle on the SAME connected server:
        // preserve all 5 domain caches (zero flicker/reload) and only notify UI
        // widgets to lock/unlock write controls in place.
        _dashboardVm.notifySessionChanged();
        _opsVm.notifySessionChanged();
        _protectionVm.notifySessionChanged();
        _sharingAndPoolVm.notifySessionChanged();
        _virtualizationVm.notifySessionChanged();
        _networkAndAutomationVm.notifySessionChanged();
      }
    }
    _wasConnected = nowConnected;
    _wasActiveSession = nowActiveSession;
    _wasReadOnly = nowReadOnly;
    _wasServerReadOnly = nowServerReadOnly;
    if (nowConnected && nowServerId != null) {
      _lastConnectedServerId = nowServerId;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rpcClient = TrueNasRpcClient();
    _vaultService =
        widget.vaultServiceOverride ?? KeychainSecureVaultService();
    _repository = NasRepository(
      rpcClient: _rpcClient,
      vaultService: _vaultService,
      endpointResolver: EndpointResolver(),
      configVaultService: widget.configVaultServiceOverride,
    );
    _opsRepository = SystemOpsRepository(
      rpcClient: _rpcClient,
      nasRepository: _repository,
    );
    _protectionRepository = DataProtectionRepository(
      rpcClient: _rpcClient,
      nasRepository: _repository,
    );
    _sharingAndPoolRepository = SharingAndPoolRepository(
      rpcClient: _rpcClient,
      nasRepository: _repository,
    );
    _virtualizationRepository = VirtualizationRepository(
      rpcClient: _rpcClient,
      nasRepository: _repository,
    );
    _networkAndAutomationRepository = NetworkAndAutomationRepository(
      rpcClient: _rpcClient,
      nasRepository: _repository,
    );
    _prefsVm = AppPreferencesViewModel(
      vaultService: _vaultService,
      initialLocale: widget.initialLocale,
      initialThemeMode: widget.initialThemeMode,
    )..addListener(_onPrefsChanged);
    _pulseVm = PulseMetricsViewModel();
    _dashboardVm = DashboardViewModel(
      repository: _repository,
      pulseMetricsViewModel: _pulseVm,
      initialRefreshPreset: _prefsVm.refreshPreset,
    )..addListener(_onDashboardUpdated);
    _opsVm = SystemOpsViewModel(
      repository: _opsRepository,
      dashboardViewModel: _dashboardVm,
    );
    _protectionVm = DataProtectionViewModel(
      repository: _protectionRepository,
      dashboardViewModel: _dashboardVm,
    );
    _sharingAndPoolVm = SharingAndPoolViewModel(
      repository: _sharingAndPoolRepository,
      dashboardViewModel: _dashboardVm,
    );
    _virtualizationVm = VirtualizationViewModel(
      repository: _virtualizationRepository,
      dashboardViewModel: _dashboardVm,
    );
    _networkAndAutomationVm = NetworkAndAutomationViewModel(
      repository: _networkAndAutomationRepository,
      dashboardViewModel: _dashboardVm,
    );
    _apiCompatVm = ApiCompatibilityViewModel(
      rpcClient: _rpcClient,
      nasRepository: _repository,
    );
    _scrutinyVm = ScrutinyViewModel(
      nasRepository: _repository,
      clientOverride: widget.scrutinyClientOverride,
      onProfilePersisted: (updated) =>
          _connectionVm.syncPersistedProfileMeta(updated),
    );
    _initBiometricGate();
    _connectionVm = ConnectionViewModel(
      repository: _repository,
      vaultService: _vaultService,
      discoveryService:
          widget.discoveryServiceOverride ?? MdnsDiscoveryService(),
    )..addListener(_onConnectionChanged);
    _repository.onProfileMetadataUpdated =
        _connectionVm.syncPersistedProfileMeta;
    _activeFormFactor =
        widget.formFactorOverride ?? detectDefaultFormFactor();
    _router = createPoolDeckRouter(
      connectionViewModel: _connectionVm,
      formFactor: _activeFormFactor,
    );
  }

  String _mapLocationAcrossFormFactors(String current, UiFormFactor target) {
    final uri = Uri.tryParse(current);
    final path = uri?.path ?? current;
    final tab = uri?.queryParameters['tab'];
    if (target == UiFormFactor.mobile) {
      if (path == '/storage') {
        return tab == 'protection' ? '/device/protection' : '/overview';
      }
      if (path == '/settings') return '/device';
      if (path == '/system') {
        if (tab == 'audit') return '/device/config-vault';
        return '/device/ops/${tab ?? 'notifications'}';
      }
    } else {
      if (path == '/device') return '/settings';
      if (path == '/device/config-vault') return '/system?tab=audit';
      if (path == '/device/protection') return '/storage?tab=protection';
      if (path.startsWith('/device/ops/')) {
        final opsTab = path.substring('/device/ops/'.length);
        return '/system?tab=$opsTab';
      }
    }
    return current;
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (widget.formFactorOverride != null || !mounted) return;
    final detected = detectDefaultFormFactor();
    if (detected == _activeFormFactor) return;
    final currentLocation =
        _router.routeInformationProvider.value.uri.toString();
    final nextLocation = _mapLocationAcrossFormFactors(
      currentLocation.isEmpty ? '/onboarding' : currentLocation,
      detected,
    );
    final oldRouter = _router;
    setState(() {
      _activeFormFactor = detected;
      _router = createPoolDeckRouter(
        connectionViewModel: _connectionVm,
        formFactor: _activeFormFactor,
        initialLocation: nextLocation,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => oldRouter.dispose());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prefsVm.removeListener(_onPrefsChanged);
    _dashboardVm.removeListener(_onDashboardUpdated);
    _connectionVm.removeListener(_onConnectionChanged);
    _router.dispose();
    _protectionVm.dispose();
    _sharingAndPoolVm.dispose();
    _virtualizationVm.dispose();
    _networkAndAutomationVm.dispose();
    _apiCompatVm.dispose();
    _scrutinyVm.dispose();
    _opsVm.dispose();
    _dashboardVm.dispose();
    _pulseVm.dispose();
    _connectionVm.dispose();
    _prefsVm.dispose();
    _rpcClient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _prefsVm),
        ChangeNotifierProvider.value(value: _connectionVm),
        ChangeNotifierProvider.value(value: _pulseVm),
        ChangeNotifierProvider.value(value: _dashboardVm),
        ChangeNotifierProvider.value(value: _opsVm),
        ChangeNotifierProvider.value(value: _protectionVm),
        ChangeNotifierProvider.value(value: _sharingAndPoolVm),
        ChangeNotifierProvider.value(value: _virtualizationVm),
        ChangeNotifierProvider.value(value: _networkAndAutomationVm),
        ChangeNotifierProvider.value(value: _apiCompatVm),
        ChangeNotifierProvider.value(value: _scrutinyVm),
      ],
      child: Consumer<AppPreferencesViewModel>(
        builder: (context, prefs, _) {
          return MaterialApp.router(
            title: 'PoolDeck',
            debugShowCheckedModeBanner: false,
            theme: PoolDeckTheme.light(compactPro: prefs.isProMode),
            darkTheme: PoolDeckTheme.dark(compactPro: prefs.isProMode),
            themeMode: prefs.themeMode,
            locale: prefs.locale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: _router,
            builder: (ctx, child) {
              if (!_prefsReady) {
                // Prevent a brief unauthenticated flash before biometric lock
                // preference finishes loading from the OS keychain.
                return Material(
                  key: const Key('app_init_splash'),
                  color: Theme.of(ctx).colorScheme.surface,
                  child: const SizedBox.expand(),
                );
              }
              if (!_biometricLocked) {
                return child ?? const SizedBox.shrink();
              }
              final isZh = Localizations.localeOf(ctx).languageCode == 'zh';
              final theme = Theme.of(ctx);
              return Stack(
                children: [
                  if (child != null)
                    Offstage(
                      offstage: true,
                      child: ExcludeFocus(
                        excluding: true,
                        child: ExcludeSemantics(
                          excluding: true,
                          child: AbsorbPointer(
                            absorbing: true,
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: FocusScope(
                      autofocus: true,
                      child: Material(
                        key: const Key('app_biometric_lock_overlay'),
                        color: theme.colorScheme.surface,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 380),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const PoolDeckLogo(size: 68, showShadow: true),
                                  const SizedBox(height: 16),
                                  Icon(
                                    Icons.fingerprint_rounded,
                                    size: 36,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    isZh ? 'PoolDeck 已锁定' : 'PoolDeck is Locked',
                                    style: theme.textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    isZh
                                        ? '您已开启生物识别安全锁，验证身份后即可访问已保存的 TrueNAS 凭证与管理界面。'
                                        : 'Biometric lock is enabled. Authenticate to access saved TrueNAS credentials and controls.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  if (_biometricError != null) ...[
                                    const SizedBox(height: 12),
                                    Text(
                                      _biometricError!,
                                      style: TextStyle(
                                        color: theme.colorScheme.error,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 20),
                                  FilledButton.icon(
                                    key: const Key('app_biometric_unlock_btn'),
                                    onPressed: () => _unlockBiometricGate(ctx),
                                    icon: const Icon(Icons.lock_open_rounded),
                                    label: Text(
                                      isZh ? '生物识别解锁' : 'Unlock with Biometrics',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
