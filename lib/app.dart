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

  void _clearAllDomainViewModels() {
    _actionRunner.cancelAllDetachedJobs();
    _careHydrationTriggeredForSession = false;
    for (final vm in _sessionViewModels) {
      vm.clear();
    }
  }

  void _resetDomainCachesForPrivilegeChange() {
    _careHydrationTriggeredForSession = false;
    for (final vm in _domainResetViewModels) {
      vm.clear();
    }
    if (_dashboardVm.snapshot != null) {
      _careHydrationTriggeredForSession = true;
      unawaited(_opsVm.loadGeneralAndKeys());
      unawaited(_networkAndAutomationVm.loadAutomation());
    }
  }

  void _notifyReadOnlySensitiveViewModels() {
    for (final vm in _readOnlySensitiveViewModels) {
      vm.notifySessionChanged();
    }
  }

  void _onDashboardUpdated() {
    final snap = _dashboardVm.snapshot;
    if (snap != null) {
      unawaited(_scrutinyVm.syncForSnapshot(snap.installedApps));
      if (!_careHydrationTriggeredForSession) {
        _careHydrationTriggeredForSession = true;
        unawaited(_opsVm.loadGeneralAndKeys());
        unawaited(_networkAndAutomationVm.loadAutomation());
      }
    }
  }

  String _currentPrivilegeFingerprint() {
    final user = _sessionRepository.currentUser;
    final roles = (user?.roles ?? const <String>[])
        .map((r) => r.trim().toUpperCase())
        .where((r) => r.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return '${user?.username ?? ''}|${roles.join(',')}|${_connectionVm.isServerDowngradedReadOnly}|${_connectionVm.accessMode == SessionAccessMode.serverReadOnly}';
  }

  void _onConnectionChanged() {
    final nowConnected = _connectionVm.isConnected;
    final nowActiveSession = _connectionVm.hasActiveSession;
    final nowReadOnly = _connectionVm.isReadOnlySession;
    final nowServerReadOnly =
        _connectionVm.accessMode == SessionAccessMode.serverReadOnly ||
        _connectionVm.isServerDowngradedReadOnly;
    final nowServerId = _connectionVm.activeProfile?.id;
    final nowSessionId = _sessionRepository.activeSessionId;
    final nowPrivilegeFp =
        nowConnected ? _currentPrivilegeFingerprint() : null;
    final privilegeChanged = nowConnected &&
        _lastConnectedPrivilegeFp != null &&
        nowPrivilegeFp != _lastConnectedPrivilegeFp;
    final switchedServer = nowConnected &&
        nowServerId != null &&
        _lastConnectedServerId != null &&
        nowServerId != _lastConnectedServerId;

    if ((nowReadOnly && !_wasReadOnly) ||
        (nowServerReadOnly && !_wasServerReadOnly) ||
        privilegeChanged) {
      _actionRunner.cancelAllDetachedJobs();
    }

    if (switchedServer) {
      // Switching Server A -> Server B while staying inside the app: wipe ALL
      // cached ViewModel state & API compat locks so Server A data never leaks
      // into Server B.
      _clearAllDomainViewModels();
      _dashboardVm.refresh();
      _apiCompatVm.inspectConnectedServer();
    } else if (nowConnected && !_wasConnected) {
      if (_wasActiveSession &&
          nowServerId == _lastConnectedServerId &&
          !privilegeChanged) {
        // Reconnected to the SAME server with the SAME privileges after a
        // transient drop: re-register core.subscribe without wiping UI.
        _dashboardVm.onSessionReconnected();
        _apiCompatVm.inspectConnectedServer();
      } else if (_wasActiveSession &&
          nowServerId == _lastConnectedServerId &&
          privilegeChanged) {
        // Same server reconnected with changed server-side privileges (e.g.
        // unlocking TrueNAS 27.0+ privilege.become_readonly or switching role):
        // clear domain caches, re-hydrate Auto-Care, and force RBAC re-inspection.
        _dashboardVm.onSessionReconnected();
        _dashboardVm.notifySessionChanged();
        _resetDomainCachesForPrivilegeChange();
        _apiCompatVm.inspectConnectedServer(force: true);
      } else {
        _clearAllDomainViewModels();
        _dashboardVm.refresh();
        _apiCompatVm.inspectConnectedServer();
      }
    } else if (!nowActiveSession && _wasActiveSession) {
      // Explicit logout / return to onboarding: clear cached dashboard & ops state.
      _clearAllDomainViewModels();
      _lastConnectedServerId = null;
      _lastConnectedPrivilegeFp = null;
      _lastConnectedSessionId = null;
      _wasServerReadOnly = false;
    } else if (nowConnected &&
        (nowReadOnly != _wasReadOnly ||
            nowServerReadOnly != _wasServerReadOnly ||
            privilegeChanged)) {
      if (nowServerReadOnly != _wasServerReadOnly || privilegeChanged) {
        // True server-side privilege change (bidirectional: lock OR unlock):
        // re-establish realtime subscriptions if WS swapped, clear domain
        // caches, immediately re-hydrate Auto-Care, and re-inspect RBAC methods.
        if (nowSessionId != null &&
            _lastConnectedSessionId != null &&
            nowSessionId != _lastConnectedSessionId) {
          _dashboardVm.onSessionReconnected();
        }
        _dashboardVm.notifySessionChanged();
        _resetDomainCachesForPrivilegeChange();
        _apiCompatVm.inspectConnectedServer(force: true);
      } else {
        // Local client-side Read-Only lock toggle on the SAME connected server:
        // preserve all 5 domain caches (zero flicker/reload) and only notify UI
        // widgets to lock/unlock write controls in place.
        _notifyReadOnlySensitiveViewModels();
      }
    }
    _wasConnected = nowConnected;
    _wasActiveSession = nowActiveSession;
    _wasReadOnly = nowReadOnly;
    if (nowConnected) {
      _wasServerReadOnly = nowServerReadOnly;
      _lastConnectedPrivilegeFp = nowPrivilegeFp;
      _lastConnectedSessionId = nowSessionId;
      if (nowServerId != null) {
        _lastConnectedServerId = nowServerId;
      }
    }
  }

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

  Widget _wrapSystemUiOverlay(BuildContext ctx, Widget child) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: iconBrightness,
        systemNavigationBarContrastEnforced: false,
      ),
      child: child,
    );
  }

  Widget _buildLockSurface(BuildContext ctx) {
    final theme = Theme.of(ctx);
    final l10n = AppLocalizations.of(ctx);
    final vaultUnavailable = _prefsVm.biometricLockUnavailable;
    return FocusScope(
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
                    vaultUnavailable
                        ? Icons.key_off_rounded
                        : Icons.fingerprint_rounded,
                    size: 36,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.appPooldeckIsLocked,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    vaultUnavailable
                        ? l10n.appOsKeychainIsUnavailablePooldeck
                        : l10n.appBiometricLockIsEnabledAuthenticate,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (vaultUnavailable) ...[
                    const SizedBox(height: 10),
                    Text(
                      l10n.appKeychainDiagnosticHint,
                      key: const Key('app_keychain_diagnostic_hint'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (_biometricError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _biometricError!,
                      textAlign: TextAlign.center,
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
                    icon: Icon(
                      vaultUnavailable
                          ? Icons.refresh_rounded
                          : Icons.lock_open_rounded,
                    ),
                    label: Text(
                      vaultUnavailable
                          ? l10n.appRetryKeychain
                          : l10n.appUnlockWithBiometrics,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSplashApp({
    required ThemeData lightTheme,
    required ThemeData darkTheme,
    required ThemeMode themeMode,
    required Locale? locale,
  }) {
    final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST');
    return MaterialApp(
      title: 'PoolDeck',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (ctx) => _wrapSystemUiOverlay(
          ctx,
          Scaffold(
            key: const Key('app_init_splash'),
            backgroundColor: Theme.of(ctx).colorScheme.surface,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PoolDeckLogo(size: 64, showShadow: true),
                  if (!isTestEnv) ...[
                    const SizedBox(height: 18),
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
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
