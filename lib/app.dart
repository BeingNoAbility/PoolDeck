import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/domain/models/biometric_auth_result.dart';
import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/repositories/dashboard_snapshot_repository.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/files_and_backup_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/apps/app_update_check_service.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/package_info_runtime_info_provider.dart';
import 'package:pooldeck/data/services/os_bridge/platform_file_picker_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/app_runtime_info.dart';
import 'package:pooldeck/domain/use_cases/app_version_comparator.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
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
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';

part 'app_biometric_lock_view.dart';
part 'app_session_sync.dart';

/// Compile-time distribution channel constant so Google Play `--release` builds
/// (`--dart-define=POOLDECK_DIST_CHANNEL=play`) AOT tree-shake
/// [HttpAppUpdateCheckService] and `api.github.com` completely out of
/// `libapp.so`.
const bool kPoolDeckIsPlayBuild =
    String.fromEnvironment('POOLDECK_DIST_CHANNEL') == 'play';

class PoolDeckApp extends StatefulWidget {
  const PoolDeckApp({
    super.key,
    this.formFactorOverride,
    this.vaultServiceOverride,
    this.prefsStoreOverride,
    this.configVaultServiceOverride,
    this.discoveryServiceOverride,
    this.scrutinyClientOverride,
    this.filePickerBridgeOverride,
    this.runtimeInfoProvider,
    this.updateChecker,
    this.initialLocale,
    this.initialThemeMode = ThemeMode.system,
    this.biometricGracePeriod = const Duration(seconds: 15),
  });

  final UiFormFactor? formFactorOverride;
  final SecureVaultService? vaultServiceOverride;
  final UiPreferencesStore? prefsStoreOverride;
  final ConfigVaultService? configVaultServiceOverride;
  final LanDiscoveryService? discoveryServiceOverride;
  final ScrutinyRestClient? scrutinyClientOverride;
  final PlatformFilePickerBridge? filePickerBridgeOverride;
  final AppRuntimeInfoProvider? runtimeInfoProvider;
  final AppUpdateChecker? updateChecker;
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
  late final UiPreferencesStore _prefsStore;
  late final AppRuntimeInfoProvider _runtimeInfoProvider;
  late final AppUpdateChecker _updateChecker;
  late final SessionRepository _sessionRepository;
  late final StorageAndSpacesRepository _storageRepository;
  late final AppsAndCatalogRepository _appsRepository;
  late final DashboardSnapshotRepository _snapshotRepository;
  late final FilesAndBackupRepository _filesRepository;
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
  late final PoolDeckActionRunner _actionRunner;
  late final List<SessionScopedViewModel> _sessionViewModels;
  late final List<SessionScopedViewModel> _domainResetViewModels;
  late final List<SessionScopedViewModel> _readOnlySensitiveViewModels;
  late final ValueNotifier<UiFormFactor> _formFactorNotifier;
  late final GoRouter _router;

  bool _wasConnected = false;
  bool _wasActiveSession = false;
  bool _wasReadOnly = false;
  bool _wasServerReadOnly = false;
  String? _lastConnectedServerId;
  String? _lastConnectedPrivilegeFp;
  int? _lastConnectedSessionId;
  bool _prefsReady = false;
  bool _biometricLocked = false;
  bool _hasUnlockedSessionOnce = false;
  DateTime? _backgroundPausedAt;
  String? _biometricError;

  Future<void> _initBiometricGate() async {
    try {
      await _prefsVm.initialize();
      if (!mounted) return;
      _dashboardVm.setRefreshPreset(_prefsVm.refreshPreset);
      setState(() {
        _prefsReady = true;
        if (_prefsVm.biometricLockEnabled || _prefsVm.biometricLockUnavailable) {
          _biometricLocked = true;
          FocusManager.instance.primaryFocus?.unfocus();
        } else {
          _hasUnlockedSessionOnce = true;
        }
      });
    } catch (_) {
      // Fail-Closed against OS Keychain / preference boot failure so the
      // router and credential readers are never mounted silently.
      if (!mounted) return;
      setState(() {
        _prefsReady = true;
        _biometricLocked = true;
        FocusManager.instance.primaryFocus?.unfocus();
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
    if (!mounted || !_prefsReady || locked || _biometricLocked) return;
    await _connectionVm.onAppResumed();
    if (!mounted || _biometricLocked) return;
    if (_connectionVm.isConnected) {
      _dashboardVm.onAppResumed();
    }
  }

  Future<void> _unlockBiometricGate(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    if (_prefsVm.biometricLockUnavailable) {
      final nowUnlocked = await _prefsVm.retryBiometricVaultCheck();
      if (!mounted) return;
      if (nowUnlocked) {
        setState(() {
          _biometricLocked = false;
          _hasUnlockedSessionOnce = true;
          _biometricError = null;
        });
        unawaited(_handleForegroundResume(locked: false));
        return;
      }
      if (_prefsVm.biometricLockUnavailable) {
        setState(() {
          _biometricError = l10n.appOsKeychainIsUnavailableUnlock;
        });
        return;
      }
    }
    final result = await _vaultService.authenticateBiometricDetailed(
      l10n.appAuthenticateToUnlockPooldeck,
    );
    if (!mounted) return;
    if (result.authenticated) {
      setState(() {
        _biometricLocked = false;
        _hasUnlockedSessionOnce = true;
        _biometricError = null;
      });
      unawaited(_handleForegroundResume(locked: false));
    } else {
      final message = switch (result.failureReason) {
        BiometricAuthFailureReason.canceled => l10n.bioErrCanceled,
        BiometricAuthFailureReason.notEnrolled => l10n.bioErrNotEnrolled,
        BiometricAuthFailureReason.lockedOut => l10n.bioErrLockedOut,
        BiometricAuthFailureReason.unavailable => l10n.bioErrUnavailable,
        BiometricAuthFailureReason.failed || null =>
          l10n.appAuthenticationFailedPleaseTryAgain,
      };
      setState(() {
        _biometricError = message;
      });
    }
  }

  bool _careHydrationTriggeredForSession = false;

  void _onDashboardUpdated() => _syncOnDashboardUpdated();

  void _onConnectionChanged() => _syncOnConnectionChanged();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initRepositories();
    _initViewModels();
    _initBiometricGate();
    _formFactorNotifier = ValueNotifier<UiFormFactor>(
      widget.formFactorOverride ?? detectDefaultFormFactor(),
    );
    _router = createPoolDeckRouter(
      connectionViewModel: _connectionVm,
      formFactorListenable: _formFactorNotifier,
    );
  }

  void _initRepositories() {
    _rpcClient = TrueNasRpcClient();
    _vaultService =
        widget.vaultServiceOverride ?? KeychainSecureVaultService();
    _prefsStore = widget.prefsStoreOverride ??
        (_vaultService is InMemorySecureVaultService
            ? InMemoryUiPreferencesStore()
            : LocalFileUiPreferencesStore());
    _runtimeInfoProvider =
        widget.runtimeInfoProvider ?? PackageInfoRuntimeInfoProvider();
    _updateChecker = widget.updateChecker ??
        (kPoolDeckIsPlayBuild
            ? const PlayManagedUpdateChecker()
            : HttpAppUpdateCheckService());
    _sessionRepository = SessionRepository(
      rpcClient: _rpcClient,
      vaultService: _vaultService,
      endpointResolver: EndpointResolver(),
      configVaultService: widget.configVaultServiceOverride,
    );
    _storageRepository = StorageAndSpacesRepository(
      sessionRepository: _sessionRepository,
    );
    _appsRepository = AppsAndCatalogRepository(
      sessionRepository: _sessionRepository,
      storageRepository: _storageRepository,
    );
    _snapshotRepository = DashboardSnapshotRepository(
      sessionRepository: _sessionRepository,
      storageRepository: _storageRepository,
      appsRepository: _appsRepository,
    );
    _filesRepository = FilesAndBackupRepository(
      sessionRepository: _sessionRepository,
      storageRepository: _storageRepository,
      snapshotRepository: _snapshotRepository,
    );
    _opsRepository = SystemOpsRepository(
      rpcClient: _rpcClient,
      sessionRepository: _sessionRepository,
    );
    _protectionRepository = DataProtectionRepository(
      rpcClient: _rpcClient,
      sessionRepository: _sessionRepository,
    );
    _sharingAndPoolRepository = SharingAndPoolRepository(
      rpcClient: _rpcClient,
      sessionRepository: _sessionRepository,
    );
    _virtualizationRepository = VirtualizationRepository(
      rpcClient: _rpcClient,
      sessionRepository: _sessionRepository,
    );
    _networkAndAutomationRepository = NetworkAndAutomationRepository(
      rpcClient: _rpcClient,
      sessionRepository: _sessionRepository,
    );
  }

  void _initViewModels() {
    _prefsVm = AppPreferencesViewModel(
      vaultService: _vaultService,
      prefsStore: _prefsStore,
      initialLocale: widget.initialLocale,
      initialThemeMode: widget.initialThemeMode,
    )..addListener(_onPrefsChanged);
    _pulseVm = PulseMetricsViewModel();
    _dashboardVm = DashboardViewModel(
      sessionRepository: _sessionRepository,
      storageRepository: _storageRepository,
      appsRepository: _appsRepository,
      snapshotRepository: _snapshotRepository,
      filesRepository: _filesRepository,
      filePickerBridge: widget.filePickerBridgeOverride ??
          const NativePlatformFilePickerBridge(),
      prefsStore: _prefsStore,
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
      sessionRepository: _sessionRepository,
      onCapabilitiesRefined: _notifyReadOnlySensitiveViewModels,
    );
    _scrutinyVm = ScrutinyViewModel(
      sessionRepository: _sessionRepository,
      clientOverride: widget.scrutinyClientOverride,
      onProfilePersisted: (updated) =>
          _connectionVm.syncPersistedProfileMeta(updated),
    );
    _actionRunner = PoolDeckActionRunner();
    _domainResetViewModels = [
      _opsVm,
      _protectionVm,
      _sharingAndPoolVm,
      _virtualizationVm,
      _networkAndAutomationVm,
    ];
    _readOnlySensitiveViewModels = [_dashboardVm, ..._domainResetViewModels];
    _sessionViewModels = [
      _pulseVm,
      _dashboardVm,
      ..._domainResetViewModels,
      _apiCompatVm,
      _scrutinyVm,
    ];
    _connectionVm = ConnectionViewModel(
      repository: _sessionRepository,
      vaultService: _vaultService,
      discoveryService:
          widget.discoveryServiceOverride ?? MdnsDiscoveryService(),
      onProfileDeleted: (profileId) async {
        await _prefsVm.purgeServerPreferences(profileId);
        await _sessionRepository.configVaultService.deleteServerData(profileId);
      },
    )..addListener(_onConnectionChanged);
    _sessionRepository.onProfileMetadataUpdated =
        _connectionVm.syncPersistedProfileMeta;
  }

  void _syncFormFactor(UiFormFactor target) {
    if (target == _formFactorNotifier.value) return;
    final config = _router.routerDelegate.currentConfiguration;
    final hasImperativePush =
        config.isNotEmpty && config.last is ImperativeRouteMatch;
    final currentUri = resolveCurrentRouterUri(_router);
    final mapped = mapLocationAcrossFormFactors(currentUri, target);
    _formFactorNotifier.value = target;
    if (mapped != null &&
        (hasImperativePush ||
            resolveCurrentRouterUri(_router).toString() != mapped)) {
      _router.go(mapped);
    }
  }

  @override
  void didUpdateWidget(covariant PoolDeckApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.formFactorOverride != oldWidget.formFactorOverride) {
      _syncFormFactor(widget.formFactorOverride ?? detectDefaultFormFactor());
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (widget.formFactorOverride != null || !mounted) return;
    _syncFormFactor(detectDefaultFormFactor());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prefsVm.removeListener(_onPrefsChanged);
    _dashboardVm.removeListener(_onDashboardUpdated);
    _connectionVm.removeListener(_onConnectionChanged);
    _actionRunner.dispose();
    _router.dispose();
    _formFactorNotifier.dispose();
    for (final vm in _sessionViewModels.reversed) {
      vm.dispose();
    }
    _connectionVm.dispose();
    _prefsVm.dispose();
    _rpcClient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<PoolDeckActionRunner>.value(value: _actionRunner),
        Provider<AppRuntimeInfoProvider>.value(value: _runtimeInfoProvider),
        Provider<AppUpdateChecker>.value(value: _updateChecker),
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
      child: Selector<
          AppPreferencesViewModel,
          ({
            ThemeMode themeMode,
            Locale? locale,
            bool isProMode,
            bool prefsReady,
            bool biometricLocked,
            bool vaultUnavailable,
            String? biometricError,
          })>(
        selector: (_, prefs) => (
          themeMode: prefs.themeMode,
          locale: prefs.locale,
          isProMode: prefs.isProMode,
          prefsReady: _prefsReady,
          biometricLocked: _biometricLocked,
          vaultUnavailable: prefs.biometricLockUnavailable,
          biometricError: _biometricError,
        ),
        builder: (context, visual, _) {
          final lightTheme = PoolDeckTheme.light(compactPro: visual.isProMode);
          final darkTheme = PoolDeckTheme.dark(compactPro: visual.isProMode);

          if (!_prefsReady) {
            return _buildSplashApp(
              lightTheme: lightTheme,
              darkTheme: darkTheme,
              themeMode: visual.themeMode,
              locale: visual.locale,
            );
          }

          if (_biometricLocked && !_hasUnlockedSessionOnce) {
            return MaterialApp(
              title: 'PoolDeck',
              debugShowCheckedModeBanner: false,
              theme: lightTheme,
              darkTheme: darkTheme,
              themeMode: visual.themeMode,
              locale: visual.locale,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                builder: (ctx) =>
                    _wrapSystemUiOverlay(ctx, _buildLockSurface(ctx)),
              ),
            );
          }

          return MaterialApp.router(
            title: 'PoolDeck',
            debugShowCheckedModeBanner: false,
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: visual.themeMode,
            locale: visual.locale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: _router,
            builder: (ctx, child) {
              if (!_biometricLocked) {
                return _wrapSystemUiOverlay(
                  ctx,
                  child ?? const SizedBox.shrink(),
                );
              }
              return _wrapSystemUiOverlay(
                ctx,
                Stack(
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
                    Positioned.fill(child: _buildLockSurface(ctx)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
