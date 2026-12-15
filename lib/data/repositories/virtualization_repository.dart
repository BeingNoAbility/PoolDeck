import 'dart:math';
import 'package:pooldeck/domain/models/localized_message.dart';

import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

/// Modular repository for the Virtualization Console:
/// - KVM Virtual Machines & Devices (`vm.*`, `vm.device.*`)
/// - Experimental TrueNAS 25.10 Incus Instances read-only preview (`virt.instance.query`)
class VirtualizationRepository {
  VirtualizationRepository({
    required this.rpcClient,
    required this.nasRepository,
  });

  final TrueNasRpcClient rpcClient;
  final NasRepository nasRepository;

  bool get isReadOnlySession => nasRepository.isReadOnlySession;
  bool get isConnected => nasRepository.isConnected;
  bool get supportsLxcContainers =>
      nasRepository.capabilities.supportsLxcContainers;

  void _requireWritable(String action) {
    if (isReadOnlySession) {
      throw ReadOnlySessionException(action);
    }
  }

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. Queries & Capabilities (Read-Only)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<VirtualMachineDto>> fetchVms() async {
    final raw = await rpcClient.call('vm.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => VirtualMachineDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<List<VmDeviceDto>> fetchVmDevices(int vmId) async {
    final raw = await rpcClient.call('vm.device.query', [
      [
        ['vm', '=', vmId],
      ],
    ]);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => VmDeviceDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<VmHostCapabilitiesDto> fetchHostCapabilities() async {
    Future<T> safeCall<T>(String method, T fallback, T Function(dynamic) parse) async {
      try {
        final raw = await rpcClient.call(method);
        return parse(raw);
      } catch (_) {
        return fallback;
      }
    }

    final results = await Future.wait<dynamic>([
      safeCall<bool>('vm.supports_virtualization', true, (r) => r == true),
      safeCall<int>('vm.get_available_memory', 0, (r) => (r as num?)?.toInt() ?? 0),
      safeCall<int>('vm.maximum_supported_vcpus', 16, (r) => (r as num?)?.toInt() ?? 16),
      safeCall<Map<String, String>>(
        'vm.bootloader_options',
        const {'UEFI': 'UEFI', 'UEFI_CSM': 'UEFI-CSM'},
        (r) => r is Map ? r.map((k, v) => MapEntry(k.toString(), v.toString())) : const {'UEFI': 'UEFI'},
      ),
      safeCall<Map<String, String>>(
        'vm.device.disk_choices',
        const {},
        (r) => r is Map ? r.map((k, v) => MapEntry(k.toString(), v.toString())) : const {},
      ),
      safeCall<Map<String, String>>(
        'vm.device.nic_attach_choices',
        const {},
        (r) => r is Map ? r.map((k, v) => MapEntry(k.toString(), v.toString())) : const {},
      ),
    ]);

    return VmHostCapabilitiesDto(
      supportsVirtualization: results[0] as bool,
      availableMemoryBytes: results[1] as int,
      maxSupportedVcpus: results[2] as int,
      bootloaders: results[3] as Map<String, String>,
      diskChoices: results[4] as Map<String, String>,
      nicAttachChoices: results[5] as Map<String, String>,
    );
  }

  /// Resolves the live noVNC / SPICE web console URL via `vm.get_display_web_uri`.
  /// Returns `(uri, serverError)` so UI can show TrueNAS's actual error (e.g.
  /// `"Web display is not configured"`) when no web console is available.
  Future<({String? uri, String? error})> fetchDisplayWebUriResult(
    int vmId, {
    String host = '',
  }) async {
    try {
      final raw = await rpcClient.call(
        'vm.get_display_web_uri',
        [
          vmId,
          host.isNotEmpty
              ? host
              : (nasRepository.activeEndpoint?.wsUri.host ?? '127.0.0.1'),
          const <String, dynamic>{},
        ],
      );
      if (raw is Map) {
        // TrueNAS 25.10 flat response: {"error": null|"...", "uri": "http..."|null}
        final directUri = raw['uri']?.toString();
        if (directUri != null && directUri.startsWith('http')) {
          return (uri: directUri, error: null);
        }
        String? serverErr = raw['error']?.toString().trim();
        for (final v in raw.values) {
          if (v is Map) {
            final nestedUri = v['uri']?.toString();
            if (nestedUri != null && nestedUri.startsWith('http')) {
              return (uri: nestedUri, error: null);
            }
            final nestedErr = v['error']?.toString().trim();
            if ((serverErr == null || serverErr.isEmpty) &&
                nestedErr != null &&
                nestedErr.isNotEmpty) {
              serverErr = nestedErr;
            }
          } else if (v is String && v.startsWith('http')) {
            return (uri: v, error: null);
          }
        }
        return (
          uri: null,
          error: (serverErr != null && serverErr.isNotEmpty) ? serverErr : null,
        );
      }
      if (raw is String && raw.startsWith('http')) {
        return (uri: raw, error: null);
      }
    } catch (e) {
      return (uri: null, error: e.toString());
    }
    return (uri: null, error: null);
  }

  /// Convenience wrapper returning only the live web console URL.
  Future<String?> fetchDisplayWebUri(int vmId, {String host = ''}) async =>
      (await fetchDisplayWebUriResult(vmId, host: host)).uri;

  /// Strictly read-only observation of TrueNAS 25.10 experimental Incus Instances.
  Future<List<VirtInstanceReadOnlyDto>> fetchExperimentalIncusInstances() async {
    try {
      final raw = await rpcClient.call('virt.instance.query');
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => VirtInstanceReadOnlyDto.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<String> generateRandomMac() async {
    _requireWritable('vm.random_mac');
    final raw = await rpcClient.call('vm.random_mac');
    return raw?.toString() ?? '00:a0:98:11:22:33';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. VM Power & Lifecycle (`vm.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  ExecutionPlan planPowerAction({
    required VirtualMachineDto vm,
    required String action, // start, stop, restart, poweroff
    bool force = false,
    required bool isZh,
  }) {
    final isPowerOff = action == 'poweroff' || (action == 'stop' && force);
    final label = switch (action) {
      'start' => 'Start VM',
      'stop' => 'Graceful Shutdown (ACPI)',
      'restart' => 'Restart VM',
      'poweroff' => 'Force Power Off',
      _ => action,
    };
    final titleMsg = switch (action) {
      'start' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionStartTitle, {'p0': vm.name}),
      'stop' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionStopTitle, {'p0': vm.name}),
      'restart' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionRestartTitle, {'p0': vm.name}),
      'poweroff' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionPoweroffTitle, {'p0': vm.name}),
      _ => LocalizedMessage(StoragePlanL10nKey.vmPlanActionGenericTitle, {'p0': action, 'p1': vm.name}),
    };
    final stepMsg = switch (action) {
      'start' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionStartStep, {'p0': vm.id.toString()}),
      'stop' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionStopStep, {'p0': vm.id.toString()}),
      'restart' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionRestartStep, {'p0': vm.id.toString()}),
      'poweroff' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionPoweroffStep, {'p0': vm.id.toString()}),
      _ => LocalizedMessage(StoragePlanL10nKey.vmPlanActionGenericStep, {'p0': action, 'p1': vm.id.toString()}),
    };
    final summaryMsg = isPowerOff
        ? LocalizedMessage(StoragePlanL10nKey.vmPlanImmediatelyCutsPowerToUnsaved, {'p0': vm.name})
        : switch (action) {
            'start' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionStartSummary, {'p0': vm.name}),
            'stop' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionStopSummary, {'p0': vm.name}),
            'restart' => LocalizedMessage(StoragePlanL10nKey.vmPlanActionRestartSummary, {'p0': vm.name}),
            _ => LocalizedMessage(StoragePlanL10nKey.vmPlanSendsCommandTo, {'p0': label, 'p1': vm.name}),
          };
    final params = action == 'stop'
        ? <dynamic>[
            vm.id,
            {'force': force, 'force_after_timeout': false},
          ]
        : <dynamic>[vm.id];

    return ExecutionPlan(
      title: '$label "${vm.name}"',
      titleMessage: titleMsg,
      summary: isPowerOff
          ? 'Immediately cuts power to "${vm.name}" — unsaved guest data may be lost.'
          : 'Sends $label command to "${vm.name}".',
      summaryMessage: summaryMsg,
      warnings: [
        if (isPowerOff)
          'Warning: Prefer Graceful Shutdown (ACPI); use Force Power Off only when the guest is hung.',
      ],
      warningMessages: [
        if (isPowerOff)
          const LocalizedMessage(StoragePlanL10nKey.vmPlanWarningPreferGracefulShutdownAcpi),
      ],
      steps: [
        ExecutionStep(
          plainTitle: '$label #${vm.id}',
          plainTitleMessage: stepMsg,
          rpcMethod: 'vm.$action',
          rpcParamsPreview: params,
          isDestructive: isPowerOff,
        ),
      ],
    );
  }

  Future<void> executePowerAction({
    required int vmId,
    required String action,
    bool force = false,
  }) async {
    final method = 'vm.$action';
    _requireWritable(method);
    if (action == 'stop') {
      await _jobRunner.awaitShortJob(
        method,
        [
          vmId,
          {'force': force, 'force_after_timeout': false},
        ],
        const Duration(seconds: 150),
      );
    } else {
      await _jobRunner.awaitShortJob(
        method,
        [vmId],
        const Duration(seconds: 150),
      );
    }
  }

  static String generateDisplayPassword([int length = 12]) {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  /// Normalizes a `vm.device.create` / `vm.device.update` payload to TrueNAS
  /// 25.10's strict Pydantic discriminated-union schema:
  /// - `dtype` lives inside `attributes['dtype']`, NOT top-level.
  /// - For `DISPLAY` devices on 25.10, `password` is required and `web: true`
  ///   is only supported by `SPICE` (not `VNC`).
  static Map<String, dynamic> normalizeVmDevicePayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    final topDtype = out.remove('dtype')?.toString().trim().toUpperCase();
    final attrs = out['attributes'] is Map
        ? Map<String, dynamic>.from(out['attributes'] as Map)
        : <String, dynamic>{};
    var dtype = attrs['dtype']?.toString().trim().toUpperCase();
    if (dtype == null || dtype.isEmpty) {
      dtype = topDtype;
    }
    if (dtype != null && dtype.isNotEmpty) {
      attrs['dtype'] = dtype;
    }
    if (attrs['dtype'] == 'DISPLAY') {
      final webEnabled = attrs['web'] == true;
      final curType = (attrs['type']?.toString() ?? 'SPICE').toUpperCase();
      if (webEnabled && curType == 'VNC') {
        attrs['type'] = 'SPICE';
      } else {
        attrs['type'] = curType == 'VNC' ? 'VNC' : 'SPICE';
      }
      final pwd = attrs['password']?.toString().trim() ?? '';
      if (pwd.isEmpty) {
        attrs['password'] = generateDisplayPassword();
      }
    }
    out['attributes'] = attrs;
    return out;
  }

  ExecutionPlan planSaveVm({
    int? vmId,
    required Map<String, dynamic> payload,
    List<Map<String, dynamic>> initialDevices = const [],
    required bool isZh,
  }) {
    final isEdit = vmId != null;
    final name = payload['name']?.toString() ?? 'VM';
    final normalizedDevs = initialDevices.map(normalizeVmDevicePayload).toList();
    return ExecutionPlan(
      title: (isEdit ? 'Update VM "$name"' : 'Create VM "$name"'),
          titleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateVm, {'p0': (name).toString()}) : LocalizedMessage(StoragePlanL10nKey.vmPlanCreateVm, {'p0': (name).toString()})),
      summary: isEdit
          ? 'Updates VM CPU, memory, bootloader, and autostart settings.'
          : 'Creates KVM VM "$name" with ${normalizedDevs.length} initial device(s).',
      summaryMessage: isEdit
          ? const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateSummary)
          : (normalizedDevs.isNotEmpty
              ? LocalizedMessage(StoragePlanL10nKey.vmPlanCreateSummaryWithDevs, {'p0': name, 'p1': normalizedDevs.length.toString()})
              : LocalizedMessage(StoragePlanL10nKey.vmPlanCreateSummaryNoDevs, {'p0': name})),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update VM #$vmId' : 'Create VM "$name"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateVme11f, {'p0': (vmId).toString()}) : LocalizedMessage(StoragePlanL10nKey.vmPlanCreateVm, {'p0': (name).toString()})),
          rpcMethod: isEdit ? 'vm.update' : 'vm.create',
          rpcParamsPreview: isEdit ? [vmId, payload] : [payload],
        ),
        for (final dev in normalizedDevs)
          ExecutionStep(
            plainTitle: 'Attach virtual device (${(dev['attributes'] as Map?)?['dtype'] ?? 'DEVICE'})',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanAttachVirtualDevice, {'p0': ((dev['attributes'] as Map?)?['dtype'] ?? 'DEVICE').toString()}),
            rpcMethod: 'vm.device.create',
            rpcParamsPreview: [SystemOpsRepository.redactSensitivePreview(dev)],
          ),
      ],
    );
  }

  Future<int?> saveVm({
    int? vmId,
    required Map<String, dynamic> payload,
    List<Map<String, dynamic>> initialDevices = const [],
  }) async {
    if (vmId != null) {
      _requireWritable('vm.update');
      await rpcClient.call('vm.update', [vmId, payload]);
      return vmId;
    } else {
      _requireWritable('vm.create');
      final created = await rpcClient.call('vm.create', [payload]);
      final newId = created is Map
          ? (created['id'] is num ? (created['id'] as num).toInt() : null)
          : (created is num ? created.toInt() : null);
      if (newId != null) {
        for (final dev in initialDevices) {
          _requireWritable('vm.device.create');
          final normalized = normalizeVmDevicePayload({...dev, 'vm': newId});
          await rpcClient.call('vm.device.create', [normalized]);
        }
      }
      return newId;
    }
  }

  ExecutionPlan planCloneVm({
    required VirtualMachineDto vm,
    required String newName,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Clone VM "${vm.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanCloneVm, {'p0': (vm.name).toString()}),
      summary: 'Clones "${vm.name}" into new VM "$newName".',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanClonesIntoNewVm, {'p0': (vm.name).toString(), 'p1': (newName).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Clone VM #${vm.id} -> $newName',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanCloneVm61f8, {'p0': (vm.id).toString(), 'p1': (newName).toString()}),
          rpcMethod: 'vm.clone',
          rpcParamsPreview: [vm.id, newName],
        ),
      ],
    );
  }

  Future<void> cloneVm({required int vmId, required String newName}) async {
    _requireWritable('vm.clone');
    await rpcClient.call('vm.clone', [vmId, newName]);
  }

  ExecutionPlan planDeleteVm({
    required VirtualMachineDto vm,
    bool deleteZvols = false,
    required bool isZh,
  }) {
    final opts = {'zvols': deleteZvols, 'force': false};
    return ExecutionPlan(
      title: 'Delete VM "${vm.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteVm, {'p0': (vm.name).toString()}),
      summary: (deleteZvols ? 'DANGER: Deletes "${vm.name}" AND permanently destroys attached ZVOL disks!' : 'Deletes VM definition "${vm.name}" (safe default: attached ZVOL disks are kept).'),
          summaryMessage: (deleteZvols ? LocalizedMessage(StoragePlanL10nKey.vmPlanDangerDeletesAndPermanentlyDestroys, {'p0': (vm.name).toString()}) : LocalizedMessage(StoragePlanL10nKey.vmPlanDeletesVmDefinitionSafeDefault, {'p0': (vm.name).toString()})),
      warnings: [
        if (deleteZvols)
          'zvols=true is enabled: all data on attached ZVOL disks will be permanently erased!',
      ],
          warningMessages: [
        if (deleteZvols)
          const LocalizedMessage(StoragePlanL10nKey.vmPlanZvolsTrueIsEnabledAll),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Delete VM #${vm.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteVm76d7, {'p0': (vm.id).toString()}),
          rpcMethod: 'vm.delete',
          rpcParamsPreview: [vm.id, opts],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteVm({
    required int vmId,
    bool deleteZvols = false,
  }) async {
    _requireWritable('vm.delete');
    await rpcClient.call('vm.delete', [
      vmId,
      {'zvols': deleteZvols, 'force': false},
    ]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. VM Devices (`vm.device.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  ExecutionPlan planSaveVmDevice({
    int? deviceId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = normalizeVmDevicePayload(payload);
    final isEdit = deviceId != null;
    final dtype =
        (normalized['attributes'] as Map?)?['dtype']?.toString() ?? 'DEVICE';
    final preview = SystemOpsRepository.redactSensitivePreview(normalized);
    return ExecutionPlan(
      title: (isEdit ? 'Update VM Device ($dtype)' : 'Add VM Device ($dtype)'),
          titleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateVmDevice, {'p0': (dtype).toString()}) : LocalizedMessage(StoragePlanL10nKey.vmPlanAddVmDevice, {'p0': (dtype).toString()})),
      summary: 'Configures VM virtual hardware (takes effect on next VM boot).',
          summaryMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanConfiguresVmVirtualHardwareTakes),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update device #$deviceId' : 'Create $dtype device'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateDevice, {'p0': (deviceId).toString()}) : LocalizedMessage(StoragePlanL10nKey.vmPlanCreateDevice, {'p0': (dtype).toString()})),
          rpcMethod: isEdit ? 'vm.device.update' : 'vm.device.create',
          rpcParamsPreview: isEdit ? [deviceId, preview] : [preview],
        ),
      ],
    );
  }

  Future<void> saveVmDevice({
    int? deviceId,
    required Map<String, dynamic> payload,
  }) async {
    final normalized = normalizeVmDevicePayload(payload);
    if (deviceId != null) {
      _requireWritable('vm.device.update');
      await rpcClient.call('vm.device.update', [deviceId, normalized]);
    } else {
      _requireWritable('vm.device.create');
      await rpcClient.call('vm.device.create', [normalized]);
    }
  }

  ExecutionPlan planDeleteVmDevice({
    required VmDeviceDto device,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Remove VM Device (${device.dtype})',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanRemoveVmDevice, {'p0': (device.dtype).toString()}),
      summary: 'Detaches ${device.summaryLine()} from the VM (underlying ZVOL data stays intact).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDetachesFromTheVmUnderlying, {'p0': (device.summaryLine()).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete device #${device.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteDevice, {'p0': (device.id).toString()}),
          rpcMethod: 'vm.device.delete',
          rpcParamsPreview: [device.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteVmDevice(int deviceId) async {
    _requireWritable('vm.device.delete');
    await rpcClient.call('vm.device.delete', [deviceId]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 4. TrueNAS 27.0+ Production LXC Containers (`container.*` / `lxc.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<LxcContainerDto>> fetchLxcContainers() async {
    if (!supportsLxcContainers) return const [];
    final raw = await rpcClient.call('container.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => LxcContainerDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  Future<LxcGlobalConfigDto?> fetchLxcConfig() async {
    if (!supportsLxcContainers) return null;
    try {
      final raw = await rpcClient.call('lxc.config');
      if (raw is Map) {
        return LxcGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (_) {}
    return null;
  }

  Future<List<String>> fetchLxcPoolChoices() async {
    if (!supportsLxcContainers) return const [];
    try {
      final raw = await rpcClient.call('container.pool_choices');
      if (raw is List) {
        return raw.map((e) => e.toString()).toList(growable: false);
      }
      if (raw is Map) {
        return raw.keys.map((e) => e.toString()).toList(growable: false);
      }
    } catch (_) {}
    return const [];
  }

  Future<Map<String, String>> fetchLxcBridgeChoices() async {
    if (!supportsLxcContainers) return const {};
    try {
      final raw = await rpcClient.call('lxc.bridge_choices');
      if (raw is Map) {
        return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return const {};
  }

  ExecutionPlan planStartContainer({
    required LxcContainerDto container,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Start LXC Container "${container.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanStartLxcContainer, {'p0': (container.name).toString()}),
      summary: 'Starts LXC system container "${container.name}" (root dataset: ${container.dataset}).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanStartsLxcSystemContainerRoot, {'p0': (container.name).toString(), 'p1': (container.dataset).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Start container #${container.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanStartContainer, {'p0': (container.id).toString()}),
          rpcMethod: 'container.start',
          rpcParamsPreview: [container.id],
        ),
      ],
    );
  }

  Future<void> startContainer(int containerId) async {
    _requireWritable('container.start');
    await rpcClient.call('container.start', [containerId]);
  }

  ExecutionPlan planStopContainer({
    required LxcContainerDto container,
    bool force = false,
    required bool isZh,
  }) {
    final opts = <String, dynamic>{
      'force': force,
      'force_after_timeout': !force,
    };
    return ExecutionPlan(
      title: (force ? 'Force Kill Container "${container.name}"' : 'Gracefully Stop Container "${container.name}"'),
          titleMessage: (force ? LocalizedMessage(StoragePlanL10nKey.vmPlanForceKillContainer, {'p0': (container.name).toString()}) : LocalizedMessage(StoragePlanL10nKey.vmPlanGracefullyStopContainer, {'p0': (container.name).toString()})),
      summary: (force ? 'Immediately kills container processes; unsaved guest writes may be lost.' : 'Sends clean shutdown signal (falls back to force after ${container.shutdownTimeout}s).'),
          summaryMessage: (force ? const LocalizedMessage(StoragePlanL10nKey.vmPlanImmediatelyKillsContainerProcessesUnsave) : LocalizedMessage(StoragePlanL10nKey.vmPlanSendsCleanShutdownSignalFalls, {'p0': (container.shutdownTimeout).toString()})),
      warnings: [
        if (force)
          'Caution: Force kill terminates immediately; use only when unresponsive.',
      ],
          warningMessages: [
        if (force)
          const LocalizedMessage(StoragePlanL10nKey.vmPlanCautionForceKillTerminatesImmediately),
      ],
      steps: [
        ExecutionStep(
          plainTitle: (force ? 'Force kill container' : 'Gracefully stop container'),
          plainTitleMessage: (force ? const LocalizedMessage(StoragePlanL10nKey.vmPlanForceKillContainerd6d7) : const LocalizedMessage(StoragePlanL10nKey.vmPlanGracefullyStopContainer2776)),
          rpcMethod: 'container.stop',
          rpcParamsPreview: [container.id, opts],
          isDestructive: force,
        ),
      ],
    );
  }

  Future<void> stopContainer({
    required int containerId,
    bool force = false,
  }) async {
    _requireWritable('container.stop');
    await _jobRunner.awaitShortJob(
      'container.stop',
      [
        containerId,
        {'force': force, 'force_after_timeout': !force},
      ],
      const Duration(seconds: 120),
    );
  }

  ExecutionPlan planUpdateContainer({
    required LxcContainerDto container,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Update LXC Container "${container.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateLxcContainer, {'p0': (container.name).toString()}),
      summary: 'Updates description, memory cap, CPU pinning, autostart, and shutdown timeout (resource caps apply on next start).',
          summaryMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdatesDescriptionMemoryCapCpu),
      steps: [
        ExecutionStep(
          plainTitle: 'Update container parameters',
          plainTitleMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateContainerParameters),
          rpcMethod: 'container.update',
          rpcParamsPreview: [container.id, payload],
        ),
      ],
    );
  }

  Future<void> updateContainer({
    required int containerId,
    required Map<String, dynamic> payload,
  }) async {
    _requireWritable('container.update');
    await rpcClient.call('container.update', [containerId, payload]);
  }

  ExecutionPlan planDeleteContainer({
    required LxcContainerDto container,
    required bool force,
    required bool recursive,
    required bool isZh,
  }) {
    final opts = <String, dynamic>{
      'force': force,
      'recursive': recursive,
    };
    return ExecutionPlan(
      title: 'Delete LXC Container "${container.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteLxcContainer, {'p0': (container.name).toString()}),
      summary: (recursive ? 'WARNING: Permanently destroys the container AND all child datasets, snapshots, and clones!' : 'Deletes container "${container.name}" (safe default recursive=false refuses deletion if child datasets or snapshots exist).'),
          summaryMessage: (recursive ? const LocalizedMessage(StoragePlanL10nKey.vmPlanWarningPermanentlyDestroysTheContainer) : LocalizedMessage(StoragePlanL10nKey.vmPlanDeletesContainerSafeDefaultRecursive, {'p0': (container.name).toString()})),
      warnings: [
        if (recursive)
          'CRITICAL: recursive=true permanently destroys child datasets, snapshots, and clones — cannot be recovered!',
        if (force)
          'force=true enabled: running container will be torn down first.',
      ],
          warningMessages: [
        if (recursive)
          const LocalizedMessage(StoragePlanL10nKey.vmPlanCriticalRecursiveTruePermanentlyDestroys),
        if (force)
          const LocalizedMessage(StoragePlanL10nKey.vmPlanForceTrueEnabledRunningContainer),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Delete container #${container.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteContainer, {'p0': (container.id).toString()}),
          rpcMethod: 'container.delete',
          rpcParamsPreview: [container.id, opts],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteContainer({
    required int containerId,
    required bool force,
    required bool recursive,
  }) async {
    _requireWritable('container.delete');
    await _jobRunner.awaitShortJob(
      'container.delete',
      [
        containerId,
        {'force': force, 'recursive': recursive},
      ],
      const Duration(seconds: 120),
    );
  }

  ExecutionPlan planUpdateLxcConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Update Global LXC Settings',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateGlobalLxcSettings),
      summary: 'Updates default LXC container pool, bridge interface, and IPv4/IPv6 bridge networks.',
          summaryMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdatesDefaultLxcContainerPool),
      steps: [
        ExecutionStep(
          plainTitle: 'Update global LXC config',
          plainTitleMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateGlobalLxcConfig),
          rpcMethod: 'lxc.update',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<LxcGlobalConfigDto> updateLxcConfig(
    Map<String, dynamic> payload,
  ) async {
    _requireWritable('lxc.update');
    final raw = await rpcClient.call('lxc.update', [payload]);
    if (raw is Map) {
      return LxcGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const LxcGlobalConfigDto();
  }
}
