import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

/// Lazy-loaded ViewModel for KVM Virtual Machines, LXC Containers & Incus
/// Read-Only Preview (`/apps?tab=vms`).
class VirtualizationViewModel extends SessionScopedViewModel {
  VirtualizationViewModel({
    required this.repository,
    required this.dashboardViewModel,
  });

  final VirtualizationRepository repository;
  final DashboardViewModel dashboardViewModel;

  List<VirtualMachineDto> _vms = const [];
  VmHostCapabilitiesDto _capabilities = const VmHostCapabilitiesDto();
  List<VirtInstanceReadOnlyDto> _experimentalInstances = const [];
  // TrueNAS 27.0+ Production LXC Containers
  bool? _loadedSupportsLxcContainers;
  List<LxcContainerDto> _lxcContainers = const [];
  LxcGlobalConfigDto? _lxcConfig;
  List<String> _lxcPoolChoices = const [];
  Map<String, String> _lxcBridgeChoices = const {};

  bool get isReadOnlySession => repository.isReadOnlySession;

  List<VirtualMachineDto> get vms => _vms;
  VmHostCapabilitiesDto get capabilities => _capabilities;
  List<VirtInstanceReadOnlyDto> get experimentalInstances =>
      _experimentalInstances;
  bool get supportsLxcContainers =>
      loaded && _loadedSupportsLxcContainers != null
          ? _loadedSupportsLxcContainers!
          : repository.supportsLxcContainers;
  bool isAutoLxcBridgeKey(String key) => repository.isAutoLxcBridgeKey(key);

  List<LxcContainerDto> get lxcContainers => _lxcContainers;
  LxcGlobalConfigDto? get lxcConfig => _lxcConfig;
  List<String> get lxcPoolChoices => _lxcPoolChoices;
  Map<String, String> get lxcBridgeChoices => _lxcBridgeChoices;
  int get runningVmCount => _vms.where((v) => v.isRunning).length;
  int get runningContainerCount =>
      _lxcContainers.where((c) => c.isRunning).length;

  @override
  void onClearState() {
    _vms = const [];
    _capabilities = const VmHostCapabilitiesDto();
    _experimentalInstances = const [];
    _loadedSupportsLxcContainers = null;
    _lxcContainers = const [];
    _lxcConfig = null;
    _lxcPoolChoices = const [];
    _lxcBridgeChoices = const {};
  }

  Future<void> loadAll({bool force = false}) {
    final useLxc = repository.supportsLxcContainers;
    return runSingleLoad<List<dynamic>>(
      isConnected: repository.isConnected,
      force: force,
      fetch: () => Future.wait<dynamic>([
        repository.fetchVms(),
        repository.fetchHostCapabilities(),
        if (useLxc)
          repository.fetchLxcContainers()
        else
          repository.fetchExperimentalIncusInstances(),
        if (useLxc) repository.fetchLxcConfig(),
        if (useLxc) repository.fetchLxcPoolChoices(),
        if (useLxc) repository.fetchLxcBridgeChoices(),
      ]),
      apply: (results) {
        _vms = results[0] as List<VirtualMachineDto>;
        _capabilities = results[1] as VmHostCapabilitiesDto;
        _loadedSupportsLxcContainers = useLxc;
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
      },
    );
  }

  /// Executes any virtualization [NasOperation] with busy/error tracking,
  /// session-generation fencing, and automatic cache reload.
  Future<T> executeOperation<T>(
    NasOperation<T> operation, {
    bool refreshDashboard = false,
  }) =>
      executeNasOperation<T>(
        operation,
        dispatch: repository.runOperation,
        onResult: (res) {
          if (res is LxcGlobalConfigDto) {
            _lxcConfig = res;
          }
        },
        reload: () async {
          await loadAll(force: true);
          if (refreshDashboard) {
            await dashboardViewModel.refresh();
          }
        },
      );

  Future<({String? uri, String? error})> fetchDisplayWebUriResult(int vmId) =>
      repository.fetchDisplayWebUriResult(vmId);

  Future<String?> fetchDisplayWebUri(int vmId) =>
      repository.fetchDisplayWebUri(vmId);

  Future<List<VmDeviceDto>> fetchVmDevices(int vmId) =>
      repository.fetchVmDevices(vmId);

  Future<String> generateRandomMac() => repository.generateRandomMac();
}
