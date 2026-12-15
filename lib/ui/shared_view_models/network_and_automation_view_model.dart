import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

/// Lazy-loaded ViewModel for networking, automation, and boot environments:
/// - Anti-Lockout Network (Interfaces, br0 Bridge Wizard, 60s Check-in Countdown, DNS/Gateway, Static Routes)
/// - Advanced Automation (Cron Jobs, Init/Shutdown Scripts)
/// - Boot Environments & Boot Pool Scrub
class NetworkAndAutomationViewModel extends ChangeNotifier {
  NetworkAndAutomationViewModel({
    required this.repository,
    required this.dashboardViewModel,
  });

  final NetworkAndAutomationRepository repository;
  final DashboardViewModel dashboardViewModel;

  bool _disposed = false;
  bool _busy = false;
  String? _lastActionError;

  // Network state
  bool _loadingNetwork = false;
  bool _networkLoaded = false;
  String? _networkError;
  List<NetworkInterfaceFullDto> _interfaces = const [];
  NetworkGlobalConfigDto _globalConfig = const NetworkGlobalConfigDto();
  List<StaticRouteDto> _staticRoutes = const [];
  NetworkPendingStateDto _pendingState = const NetworkPendingStateDto();
  Map<String, String> _bridgeMemberChoices = const {};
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

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _syncCountdownTimer(double? serverWaitingSeconds) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (serverWaitingSeconds == null || serverWaitingSeconds <= 0) {
      _localCountdownSeconds = null;
      return;
    }
    _localCountdownSeconds = serverWaitingSeconds.ceil();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      final cur = _localCountdownSeconds ?? 0;
      if (cur <= 1) {
        timer.cancel();
        _countdownTimer = null;
        _localCountdownSeconds = null;
        loadNetwork(force: true);
      } else {
        _localCountdownSeconds = cur - 1;
        _safeNotify();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    super.dispose();
  }

  // --- Getters ---
  bool get isReadOnlySession => repository.isReadOnlySession;
  bool get isBusy => _busy;
  String? get lastActionError => _lastActionError;

  bool get loadingNetwork => _loadingNetwork;
  bool get networkLoaded => _networkLoaded;
  String? get networkError => _networkError;
  List<NetworkInterfaceFullDto> get interfaces => _interfaces;
  NetworkGlobalConfigDto get globalConfig => _globalConfig;
  List<StaticRouteDto> get staticRoutes => _staticRoutes;
  NetworkPendingStateDto get pendingState => _pendingState;
  Map<String, String> get bridgeMemberChoices => _bridgeMemberChoices;
  int? get checkinCountdownSeconds => _localCountdownSeconds;

  bool get loadingAutomation => _loadingAutomation;
  bool get automationLoaded => _automationLoaded;
  bool get hasLoadedAutomation => _automationLoaded;
  String? get automationError => _automationError;
  List<CronJobFullDto> get cronJobs => _cronJobs;
  List<InitShutdownScriptFullDto> get initScripts => _initScripts;
  List<BootEnvironmentDto> get bootEnvs => _bootEnvs;
  BootPoolStateDto get bootPoolState => _bootPoolState;

  int _sessionGeneration = 0;

  /// Refreshes read-only lock state in UI without wiping cached server data.
  void notifySessionChanged() => notifyListeners();

  void clear() {
    _sessionGeneration++;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _localCountdownSeconds = null;
    _busy = false;
    _lastActionError = null;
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
    _safeNotify();
  }

  Future<void> loadNetwork({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingNetwork) return;
    if (_networkLoaded && !force) return;

    final gen = _sessionGeneration;
    _loadingNetwork = true;
    _networkError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchInterfaces(),
        repository.fetchNetworkConfig(),
        repository.fetchStaticRoutes(),
        repository.fetchPendingState(),
        repository.fetchBridgeMemberChoices(),
      ]);
      if (gen != _sessionGeneration) return;
      _interfaces = results[0] as List<NetworkInterfaceFullDto>;
      _globalConfig = results[1] as NetworkGlobalConfigDto;
      _staticRoutes = results[2] as List<StaticRouteDto>;
      _pendingState = results[3] as NetworkPendingStateDto;
      _bridgeMemberChoices = results[4] as Map<String, String>;
      _syncCountdownTimer(_pendingState.checkinWaitingSeconds);
      _networkLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration) return;
      _networkError = e.toString();
    } finally {
      if (gen == _sessionGeneration) {
        _loadingNetwork = false;
        _safeNotify();
      }
    }
  }

  Future<void> loadAutomation({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingAutomation) return;
    if (_automationLoaded && !force) return;

    final gen = _sessionGeneration;
    _loadingAutomation = true;
    _automationError = null;
    _safeNotify();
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
      if (gen != _sessionGeneration) return;
      _cronJobs = results[0] as List<CronJobFullDto>;
      _initScripts = results[1] as List<InitShutdownScriptFullDto>;
      _bootEnvs = results[2] as List<BootEnvironmentDto>;
      _bootPoolState = results[3] as BootPoolStateDto;
      _automationLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration) return;
      _automationError = e.toString();
    } finally {
      if (gen == _sessionGeneration) {
        _loadingAutomation = false;
        _safeNotify();
      }
    }
  }

  Future<bool> _runMutation(
    Future<void> Function() action, {
    bool reloadNetwork = false,
    bool reloadAutomation = false,
    bool refreshDashboard = false,
  }) async {
    _busy = true;
    _lastActionError = null;
    _safeNotify();
    try {
      await action();
      if (reloadNetwork) await loadNetwork(force: true);
      if (reloadAutomation) await loadAutomation(force: true);
      if (refreshDashboard) await dashboardViewModel.refresh();
      return true;
    } catch (e) {
      _lastActionError = e.toString();
      return false;
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  // --- Network Actions ---
  ExecutionPlan planSaveInterface({
    String? interfaceId,
    required Map<String, dynamic> payload,
    required bool isCurrentWebsocketNic,
    required bool isZh,
  }) =>
      repository.planSaveInterface(
        interfaceId: interfaceId,
        payload: payload,
        isCurrentWebsocketNic: isCurrentWebsocketNic,
        isZh: isZh,
      );

  Future<bool> saveInterface({
    String? interfaceId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveInterface(interfaceId: interfaceId, payload: payload),
        reloadNetwork: true,
      );

  ExecutionPlan planCreateVmBridgeWizard({
    required NetworkInterfaceFullDto physicalNic,
    required String bridgeName,
    required NetworkAliasDto bridgeAlias,
    required bool isZh,
  }) =>
      repository.planCreateVmBridgeWizard(
        physicalNic: physicalNic,
        bridgeName: bridgeName,
        bridgeAlias: bridgeAlias,
        isZh: isZh,
      );

  Future<bool> executeCreateVmBridgeWizard({
    required NetworkInterfaceFullDto physicalNic,
    required String bridgeName,
    required NetworkAliasDto bridgeAlias,
  }) =>
      _runMutation(
        () => repository.executeCreateVmBridgeWizard(
          physicalNic: physicalNic,
          bridgeName: bridgeName,
          bridgeAlias: bridgeAlias,
        ),
        reloadNetwork: true,
      );

  ExecutionPlan planDeleteInterface({
    required NetworkInterfaceFullDto iface,
    required bool isZh,
  }) =>
      repository.planDeleteInterface(iface: iface, isZh: isZh);

  Future<bool> deleteInterface(String id) => _runMutation(
        () => repository.deleteInterface(id),
        reloadNetwork: true,
      );

  ExecutionPlan planCommitNetworkChanges({
    int checkinTimeoutSeconds = 60,
    required bool isZh,
  }) =>
      repository.planCommitNetworkChanges(
        checkinTimeoutSeconds: checkinTimeoutSeconds,
        isZh: isZh,
      );

  Future<bool> commitNetworkChanges({int checkinTimeoutSeconds = 60}) =>
      _runMutation(
        () => repository.commitNetworkChanges(
          checkinTimeoutSeconds: checkinTimeoutSeconds,
        ),
        reloadNetwork: true,
      );

  Future<bool> checkinNetworkChanges() => _runMutation(
        () => repository.checkinNetworkChanges(),
        reloadNetwork: true,
        refreshDashboard: true,
      );

  Future<bool> rollbackNetworkChanges() => _runMutation(
        () => repository.rollbackNetworkChanges(),
        reloadNetwork: true,
      );

  ExecutionPlan planUpdateNetworkGlobalConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateNetworkGlobalConfig(payload: payload, isZh: isZh);

  Future<bool> updateNetworkGlobalConfig(Map<String, dynamic> payload) =>
      _runMutation(
        () => repository.updateNetworkGlobalConfig(payload),
        reloadNetwork: true,
        refreshDashboard: true,
      );

  ExecutionPlan planSaveStaticRoute({
    int? routeId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveStaticRoute(
        routeId: routeId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveStaticRoute({
    int? routeId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveStaticRoute(routeId: routeId, payload: payload),
        reloadNetwork: true,
      );

  ExecutionPlan planDeleteStaticRoute({
    required StaticRouteDto route,
    required bool isZh,
  }) =>
      repository.planDeleteStaticRoute(route: route, isZh: isZh);

  Future<bool> deleteStaticRoute(int routeId) => _runMutation(
        () => repository.deleteStaticRoute(routeId),
        reloadNetwork: true,
      );

  // --- Cron & Init/Shutdown Scripts ---
  ExecutionPlan planSaveCronJob({
    int? jobId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveCronJob(jobId: jobId, payload: payload, isZh: isZh);

  Future<bool> saveCronJob({
    int? jobId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveCronJob(jobId: jobId, payload: payload),
        reloadAutomation: true,
      );

  ExecutionPlan planRunCronJob({
    required CronJobFullDto job,
    required bool isZh,
  }) =>
      repository.planRunCronJob(job: job, isZh: isZh);

  Future<bool> runCronJob(int jobId) => _runMutation(
        () => repository.runCronJob(jobId),
        reloadAutomation: false,
      );

  ExecutionPlan planDeleteCronJob({
    required CronJobFullDto job,
    required bool isZh,
  }) =>
      repository.planDeleteCronJob(job: job, isZh: isZh);

  Future<bool> deleteCronJob(int jobId) => _runMutation(
        () => repository.deleteCronJob(jobId),
        reloadAutomation: true,
      );

  ExecutionPlan planSaveInitScript({
    int? scriptId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveInitScript(
        scriptId: scriptId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveInitScript({
    int? scriptId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveInitScript(scriptId: scriptId, payload: payload),
        reloadAutomation: true,
      );

  ExecutionPlan planDeleteInitScript({
    required InitShutdownScriptFullDto script,
    required bool isZh,
  }) =>
      repository.planDeleteInitScript(script: script, isZh: isZh);

  Future<bool> deleteInitScript(int scriptId) => _runMutation(
        () => repository.deleteInitScript(scriptId),
        reloadAutomation: true,
      );

  // --- Boot Environments & Boot Pool ---
  ExecutionPlan planActivateBootEnv({
    required BootEnvironmentDto env,
    required bool isZh,
  }) =>
      repository.planActivateBootEnv(env: env, isZh: isZh);

  Future<bool> activateBootEnv(String envId) => _runMutation(
        () => repository.activateBootEnv(envId),
        reloadAutomation: true,
      );

  ExecutionPlan planKeepBootEnv({
    required BootEnvironmentDto env,
    required bool keep,
    required bool isZh,
  }) =>
      repository.planKeepBootEnv(env: env, keep: keep, isZh: isZh);

  Future<bool> setBootEnvKeep({required String envId, required bool keep}) =>
      _runMutation(
        () => repository.setBootEnvKeep(envId: envId, keep: keep),
        reloadAutomation: true,
      );

  ExecutionPlan planCloneBootEnv({
    required BootEnvironmentDto source,
    required String targetName,
    required bool isZh,
  }) =>
      repository.planCloneBootEnv(
        source: source,
        targetName: targetName,
        isZh: isZh,
      );

  Future<bool> cloneBootEnv({
    required String sourceId,
    required String targetName,
  }) =>
      _runMutation(
        () => repository.cloneBootEnv(sourceId: sourceId, targetName: targetName),
        reloadAutomation: true,
      );

  ExecutionPlan planDestroyBootEnv({
    required BootEnvironmentDto env,
    required bool isZh,
  }) =>
      repository.planDestroyBootEnv(env: env, isZh: isZh);

  Future<bool> destroyBootEnv(BootEnvironmentDto env) => _runMutation(
        () => repository.destroyBootEnv(env),
        reloadAutomation: true,
      );

  ExecutionPlan planScrubBootPool({required bool isZh}) =>
      repository.planScrubBootPool(isZh: isZh);

  Future<bool> scrubBootPool() => _runMutation(
        () => repository.scrubBootPool(),
        reloadAutomation: true,
      );
}
