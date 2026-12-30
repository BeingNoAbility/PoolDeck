import 'dart:async';

import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

/// Lazy-loaded ViewModel for networking, automation, and boot environments:
/// - Anti-Lockout Network (Interfaces, br0 Bridge Wizard, 60s Check-in Countdown, DNS/Gateway, Static Routes)
/// - Advanced Automation (Cron Jobs, Init/Shutdown Scripts)
/// - Boot Environments & Boot Pool Scrub
class NetworkAndAutomationViewModel extends SessionScopedViewModel {
  NetworkAndAutomationViewModel({
    required this.repository,
    required this.dashboardViewModel,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final NetworkAndAutomationRepository repository;
  final DashboardViewModel dashboardViewModel;
  final DateTime Function() _clock;

  // Network state
  bool _loadingNetwork = false;
  bool _networkLoaded = false;
  String? _networkError;
  List<NetworkInterfaceFullDto> _interfaces = const [];
  NetworkGlobalConfigDto _globalConfig = const NetworkGlobalConfigDto();
  List<StaticRouteDto> _staticRoutes = const [];
  NetworkPendingStateDto _pendingState = const NetworkPendingStateDto();
  Map<String, String> _bridgeMemberChoices = const {};
  DateTime? _rollbackDeadline;
  int? _localCountdownSeconds;
  Timer? _countdownTimer;

  // Automation & Boot Environments state
  bool _loadingAutomation = false;
  bool _automationLoaded = false;
  String? _automationError;
  List<CronJobFullDto> _cronJobs = const [];
  List<InitShutdownScriptFullDto> _initScripts = const [];
  List<BootEnvironmentDto> _bootEnvs = const [];
  BootPoolStateDto _bootPoolState = const BootPoolStateDto();

  int? _remainingRollbackSeconds() {
    final deadline = _rollbackDeadline;
    if (deadline == null) return null;
    final remainingMs = deadline.difference(_clock()).inMilliseconds;
    if (remainingMs <= 0) return 0;
    return (remainingMs / 1000).ceil();
  }

  void _syncCountdownTimer(double? serverWaitingSeconds) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (serverWaitingSeconds == null || serverWaitingSeconds <= 0) {
      _rollbackDeadline = null;
      _localCountdownSeconds = null;
      return;
    }
    final remainingMs = (serverWaitingSeconds * 1000).round();
    _rollbackDeadline = _clock().add(Duration(milliseconds: remainingMs));
    _localCountdownSeconds = _remainingRollbackSeconds();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (isDisposed) {
        timer.cancel();
        return;
      }
      final remaining = _remainingRollbackSeconds() ?? 0;
      if (remaining <= 0) {
        timer.cancel();
        _countdownTimer = null;
        _rollbackDeadline = null;
        _localCountdownSeconds = null;
        loadNetwork(force: true);
      } else {
        _localCountdownSeconds = remaining;
        safeNotifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    super.dispose();
  }

  // --- Getters ---
  bool get isReadOnlySession => repository.isReadOnlySession;

  bool get loadingNetwork => _loadingNetwork;
  bool get networkLoaded => _networkLoaded;
  String? get networkError => _networkError;
  List<NetworkInterfaceFullDto> get interfaces => _interfaces;
  NetworkGlobalConfigDto get globalConfig => _globalConfig;
  List<StaticRouteDto> get staticRoutes => _staticRoutes;
  NetworkPendingStateDto get pendingState => _pendingState;
  Map<String, String> get bridgeMemberChoices => _bridgeMemberChoices;
  DateTime? get rollbackDeadline => _rollbackDeadline;
  int? get checkinCountdownSeconds {
    if (_rollbackDeadline == null) return _localCountdownSeconds;
    return _remainingRollbackSeconds();
  }

  bool get loadingAutomation => _loadingAutomation;
  bool get automationLoaded => _automationLoaded;
  bool get hasLoadedAutomation => _automationLoaded;
  String? get automationError => _automationError;
  List<CronJobFullDto> get cronJobs => _cronJobs;
  List<InitShutdownScriptFullDto> get initScripts => _initScripts;
  List<BootEnvironmentDto> get bootEnvs => _bootEnvs;
  BootPoolStateDto get bootPoolState => _bootPoolState;

  @override
  void onClearState() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _rollbackDeadline = null;
    _localCountdownSeconds = null;
    _loadingNetwork = false;
    _networkLoaded = false;
    _networkError = null;
    _interfaces = const [];
    _globalConfig = const NetworkGlobalConfigDto();
    _staticRoutes = const [];
    _pendingState = const NetworkPendingStateDto();
    _bridgeMemberChoices = const {};
    _loadingAutomation = false;
    _automationLoaded = false;
    _automationError = null;
    _cronJobs = const [];
    _initScripts = const [];
    _bootEnvs = const [];
    _bootPoolState = const BootPoolStateDto();
  }

  Future<void> loadNetwork({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingNetwork) return;
    if (_networkLoaded && !force) return;

    final gen = sessionGeneration;
    _loadingNetwork = true;
    _networkError = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchInterfaces(),
        repository.fetchNetworkConfig(),
        repository.fetchStaticRoutes(),
        repository.fetchPendingState(),
        repository.fetchBridgeMemberChoices(),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _interfaces = results[0] as List<NetworkInterfaceFullDto>;
      _globalConfig = results[1] as NetworkGlobalConfigDto;
      _staticRoutes = results[2] as List<StaticRouteDto>;
      _pendingState = results[3] as NetworkPendingStateDto;
      _bridgeMemberChoices = results[4] as Map<String, String>;
      _syncCountdownTimer(_pendingState.checkinWaitingSeconds);
      _networkLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _networkError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingNetwork = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> loadAutomation({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingAutomation) return;
    if (_automationLoaded && !force) return;

    final gen = sessionGeneration;
    _loadingAutomation = true;
    _automationError = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchCronJobs().catchError((_) => const <CronJobFullDto>[]),
        repository
            .fetchInitShutdownScripts()
            .catchError((_) => const <InitShutdownScriptFullDto>[]),
        repository
            .fetchBootEnvironments()
            .catchError((_) => const <BootEnvironmentDto>[]),
        repository
            .fetchBootPoolState()
            .catchError((_) => const BootPoolStateDto()),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _cronJobs = results[0] as List<CronJobFullDto>;
      _initScripts = results[1] as List<InitShutdownScriptFullDto>;
      _bootEnvs = results[2] as List<BootEnvironmentDto>;
      _bootPoolState = results[3] as BootPoolStateDto;
      _automationLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _automationError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingAutomation = false;
        safeNotifyListeners();
      }
    }
  }

  Future<T> executeOperation<T>(
    NasOperation<T> operation, {
    bool reloadNetwork = false,
    bool reloadAutomation = false,
    bool refreshDashboard = false,
  }) =>
      executeNasOperation<T>(
        operation,
        dispatch: repository.runOperation,
        reload: () async {
          if (reloadNetwork) await loadNetwork(force: true);
          if (reloadAutomation) await loadAutomation(force: true);
          if (refreshDashboard) await dashboardViewModel.refresh();
        },
      );

  Future<bool> checkinNetworkChanges() => runMutation(
        () => repository.checkinNetworkChanges(),
        reload: () async {
          await loadNetwork(force: true);
          await dashboardViewModel.refresh();
        },
      );

  Future<bool> rollbackNetworkChanges() => runMutation(
        () => repository.rollbackNetworkChanges(),
        reload: () => loadNetwork(force: true),
      );
}
