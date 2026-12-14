import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

/// Lazy-loaded ViewModel for KVM Virtual Machines, LXC Containers & Incus
/// Read-Only Preview (`/apps?tab=vms`).
class VirtualizationViewModel extends ChangeNotifier {
  VirtualizationViewModel({
    required this.repository,
    required this.dashboardViewModel,
  });

  final VirtualizationRepository repository;
  final DashboardViewModel dashboardViewModel;

  bool _loading = false;
  bool _loaded = false;
  bool _busy = false;
  bool _disposed = false;
  String? _loadError;
  String? _lastActionError;

  List<VirtualMachineDto> _vms = const [];
  VmHostCapabilitiesDto _capabilities = const VmHostCapabilitiesDto();
  List<VirtInstanceReadOnlyDto> _experimentalInstances = const [];
  // TrueNAS 27.0+ Production LXC Containers
  List<LxcContainerDto> _lxcContainers = const [];
  LxcGlobalConfigDto? _lxcConfig;
  List<String> _lxcPoolChoices = const [];
  Map<String, String> _lxcBridgeChoices = const {};

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  bool get isReadOnlySession => repository.isReadOnlySession;
  bool get loading => _loading;
  bool get loaded => _loaded;
  bool get isBusy => _busy;
  String? get loadError => _loadError;
  String? get lastActionError => _lastActionError;

  List<VirtualMachineDto> get vms => _vms;
  VmHostCapabilitiesDto get capabilities => _capabilities;
  List<VirtInstanceReadOnlyDto> get experimentalInstances =>
      _experimentalInstances;
  bool get supportsLxcContainers => repository.supportsLxcContainers;
  List<LxcContainerDto> get lxcContainers => _lxcContainers;
  LxcGlobalConfigDto? get lxcConfig => _lxcConfig;
  List<String> get lxcPoolChoices => _lxcPoolChoices;
  Map<String, String> get lxcBridgeChoices => _lxcBridgeChoices;
  int get runningVmCount => _vms.where((v) => v.isRunning).length;
  int get runningContainerCount =>
      _lxcContainers.where((c) => c.isRunning).length;

  int _sessionGeneration = 0;

  /// Refreshes read-only lock state in UI without wiping cached server data.
  void notifySessionChanged() => notifyListeners();

  void clear() {
    _sessionGeneration++;
    _loading = false;
    _loaded = false;
    _busy = false;
    _loadError = null;
    _lastActionError = null;
    _vms = const [];
    _capabilities = const VmHostCapabilitiesDto();
    _experimentalInstances = const [];
    _lxcContainers = const [];
    _lxcConfig = null;
    _lxcPoolChoices = const [];
    _lxcBridgeChoices = const {};
    _safeNotify();
  }

  Future<void> loadAll({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loading) return;
    if (_loaded && !force) return;

    final gen = _sessionGeneration;
    _loading = true;
    _loadError = null;
    _safeNotify();
    try {
      final useLxc = repository.supportsLxcContainers;
      final results = await Future.wait<dynamic>([
        repository.fetchVms(),
        repository.fetchHostCapabilities(),
        if (useLxc)
          repository.fetchLxcContainers()
        else
          repository.fetchExperimentalIncusInstances(),
        if (useLxc) repository.fetchLxcConfig(),
        if (useLxc) repository.fetchLxcPoolChoices(),
        if (useLxc) repository.fetchLxcBridgeChoices(),
      ]);
      if (gen != _sessionGeneration) return;
      _vms = results[0] as List<VirtualMachineDto>;
      _capabilities = results[1] as VmHostCapabilitiesDto;
      if (useLxc) {
        _lxcContainers = results[2] as List<LxcContainerDto>;
        _lxcConfig = results[3] as LxcGlobalConfigDto?;
        _lxcPoolChoices = results[4] as List<String>;
        _lxcBridgeChoices = results[5] as Map<String, String>;
        _experimentalInstances = const [];
      } else {
        _experimentalInstances = results[2] as List<VirtInstanceReadOnlyDto>;
        _lxcContainers = const [];
        _lxcConfig = null;
      }
      _loaded = true;
    } catch (e) {
      if (gen != _sessionGeneration) return;
      _loadError = e.toString();
    } finally {
      if (gen == _sessionGeneration) {
        _loading = false;
        _safeNotify();
      }
    }
  }

  Future<bool> _runMutation(
    Future<void> Function() action, {
    bool refreshDashboard = true,
  }) async {
    _busy = true;
    _lastActionError = null;
    _safeNotify();
    try {
      await action();
      await loadAll(force: true);
      if (refreshDashboard) {
        await dashboardViewModel.refresh();
      }
      return true;
    } catch (e) {
      _lastActionError = e.toString();
      return false;
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<({String? uri, String? error})> fetchDisplayWebUriResult(int vmId) =>
      repository.fetchDisplayWebUriResult(vmId);

  Future<String?> fetchDisplayWebUri(int vmId) =>
      repository.fetchDisplayWebUri(vmId);

  Future<List<VmDeviceDto>> fetchVmDevices(int vmId) =>
      repository.fetchVmDevices(vmId);

  Future<String> generateRandomMac() => repository.generateRandomMac();

  ExecutionPlan planPowerAction({
    required VirtualMachineDto vm,
    required String action,
    bool force = false,
    required bool isZh,
  }) =>
      repository.planPowerAction(
        vm: vm,
        action: action,
        force: force,
        isZh: isZh,
      );

  Future<bool> executePowerAction({
    required int vmId,
    required String action,
    bool force = false,
  }) =>
      _runMutation(
        () => repository.executePowerAction(
          vmId: vmId,
          action: action,
          force: force,
        ),
      );

  ExecutionPlan planSaveVm({
    int? vmId,
    required Map<String, dynamic> payload,
    List<Map<String, dynamic>> initialDevices = const [],
    required bool isZh,
  }) =>
      repository.planSaveVm(
        vmId: vmId,
        payload: payload,
        initialDevices: initialDevices,
        isZh: isZh,
      );

  Future<bool> saveVm({
    int? vmId,
    required Map<String, dynamic> payload,
    List<Map<String, dynamic>> initialDevices = const [],
  }) =>
      _runMutation(
        () => repository.saveVm(
          vmId: vmId,
          payload: payload,
          initialDevices: initialDevices,
        ),
      );

  ExecutionPlan planCloneVm({
    required VirtualMachineDto vm,
    required String newName,
    required bool isZh,
  }) =>
      repository.planCloneVm(vm: vm, newName: newName, isZh: isZh);

  Future<bool> cloneVm({required int vmId, required String newName}) =>
      _runMutation(() => repository.cloneVm(vmId: vmId, newName: newName));

  ExecutionPlan planDeleteVm({
    required VirtualMachineDto vm,
    bool deleteZvols = false,
    required bool isZh,
  }) =>
      repository.planDeleteVm(vm: vm, deleteZvols: deleteZvols, isZh: isZh);

  Future<bool> deleteVm({required int vmId, bool deleteZvols = false}) =>
      _runMutation(
        () => repository.deleteVm(vmId: vmId, deleteZvols: deleteZvols),
      );

  ExecutionPlan planSaveVmDevice({
    int? deviceId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveVmDevice(
        deviceId: deviceId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveVmDevice({
    int? deviceId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveVmDevice(deviceId: deviceId, payload: payload),
        refreshDashboard: false,
      );

  ExecutionPlan planDeleteVmDevice({
    required VmDeviceDto device,
    required bool isZh,
  }) =>
      repository.planDeleteVmDevice(device: device, isZh: isZh);

  Future<bool> deleteVmDevice(int deviceId) => _runMutation(
        () => repository.deleteVmDevice(deviceId),
        refreshDashboard: false,
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // TrueNAS 27.0+ Production LXC Containers
  // ═══════════════════════════════════════════════════════════════════════════

  ExecutionPlan planStartContainer({
    required LxcContainerDto container,
    required bool isZh,
  }) =>
      repository.planStartContainer(container: container, isZh: isZh);

  Future<bool> startContainer(int containerId) => _runMutation(
        () => repository.startContainer(containerId),
        refreshDashboard: false,
      );

  ExecutionPlan planStopContainer({
    required LxcContainerDto container,
    bool force = false,
    required bool isZh,
  }) =>
      repository.planStopContainer(
        container: container,
        force: force,
        isZh: isZh,
      );

  Future<bool> stopContainer({
    required int containerId,
    bool force = false,
  }) =>
      _runMutation(
        () => repository.stopContainer(containerId: containerId, force: force),
        refreshDashboard: false,
      );

  ExecutionPlan planUpdateContainer({
    required LxcContainerDto container,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateContainer(
        container: container,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> updateContainer({
    required int containerId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.updateContainer(
          containerId: containerId,
          payload: payload,
        ),
        refreshDashboard: false,
      );

  ExecutionPlan planDeleteContainer({
    required LxcContainerDto container,
    required bool force,
    required bool recursive,
    required bool isZh,
  }) =>
      repository.planDeleteContainer(
        container: container,
        force: force,
        recursive: recursive,
        isZh: isZh,
      );

  Future<bool> deleteContainer({
    required int containerId,
    required bool force,
    required bool recursive,
  }) =>
      _runMutation(
        () => repository.deleteContainer(
          containerId: containerId,
          force: force,
          recursive: recursive,
        ),
        refreshDashboard: false,
      );

  ExecutionPlan planUpdateLxcConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateLxcConfig(payload: payload, isZh: isZh);

  Future<bool> updateLxcConfig(Map<String, dynamic> payload) => _runMutation(
        () async {
          _lxcConfig = await repository.updateLxcConfig(payload);
        },
        refreshDashboard: false,
      );
}
