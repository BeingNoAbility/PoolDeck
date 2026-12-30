import 'dart:developer' as developer;
import 'dart:math';

import 'package:pooldeck/data/adapters/truenas_virt_choices_parser.dart'
    as virt_choices;
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Modular repository for the Virtualization Console:
/// - KVM Virtual Machines & Devices (`vm.*`, `vm.device.*`)
/// - Experimental TrueNAS 25.10 Incus Instances read-only preview (`virt.instance.query`)
class VirtualizationRepository {
  VirtualizationRepository({
    required this.rpcClient,
    required this.sessionRepository,
  });

  final TrueNasRpcClient rpcClient;
  final SessionRepository sessionRepository;

  bool get isReadOnlySession => sessionRepository.isReadOnlySession;
  bool get isConnected => sessionRepository.isConnected;
  bool get supportsLxcContainers =>
      sessionRepository.capabilities.supportsLxcContainers;

  bool isAutoLxcBridgeKey(String key) => virt_choices.isAutoLxcBridgeKey(key);

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<T> runOperation<T>(NasOperation<T> operation) =>
      operation.execute(rpcClient, _jobRunner);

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
        virt_choices.parseNicAttachChoices,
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
              : (sessionRepository.activeEndpoint?.wsUri.host ?? '127.0.0.1'),
          const <String, dynamic>{},
        ],
      );
      bool isSafeHttp(String? raw) {
        if (raw == null || raw.trim().isEmpty) return false;
        final u = Uri.tryParse(raw.trim());
        return u != null &&
            (u.scheme == 'http' || u.scheme == 'https') &&
            u.host.trim().isNotEmpty;
      }

      if (raw is Map) {
        // TrueNAS 25.10 flat response: {"error": null|"...", "uri": "http..."|null}
        final directUri = raw['uri']?.toString().trim();
        if (isSafeHttp(directUri)) {
          return (uri: directUri, error: null);
        }
        String? serverErr = raw['error']?.toString().trim();
        for (final v in raw.values) {
          if (v is Map) {
            final nestedUri = v['uri']?.toString().trim();
            if (isSafeHttp(nestedUri)) {
              return (uri: nestedUri, error: null);
            }
            final nestedErr = v['error']?.toString().trim();
            if ((serverErr == null || serverErr.isEmpty) &&
                nestedErr != null &&
                nestedErr.isNotEmpty) {
              serverErr = nestedErr;
            }
          } else if (v is String && isSafeHttp(v)) {
            return (uri: v.trim(), error: null);
          }
        }
        return (
          uri: null,
          error: (serverErr != null && serverErr.isNotEmpty) ? serverErr : null,
        );
      }
      if (raw is String && isSafeHttp(raw)) {
        return (uri: raw.trim(), error: null);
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
    final raw = await rpcClient.call('vm.random_mac');
    return raw?.toString() ?? '00:a0:98:11:22:33';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. VM Power & Lifecycle (`vm.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  SingleRpcCommand<void> powerActionOp({
    required VirtualMachineDto vm,
    required String action, // start, stop, restart, poweroff
    bool force = false,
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

    return SingleRpcCommand<void>(
      titleMessage: titleMsg,
      summaryMessage: summaryMsg,
      stepTitleMessage: stepMsg,
      warningMessages: [
        if (isPowerOff)
          const LocalizedMessage(StoragePlanL10nKey.vmPlanWarningPreferGracefulShutdownAcpi),
      ],
      rpcMethod: 'vm.$action',
      rpcParams: params,
      isDestructive: isPowerOff,
      isJob: true,
      jobTimeout: const Duration(seconds: 150),
      parseResult: (_) {},
    );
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

  OrchestratedOperation<int?> saveVmOp({
    int? vmId,
    required Map<String, dynamic> payload,
    List<Map<String, dynamic>> initialDevices = const [],
  }) {
    final isEdit = vmId != null;
    final name = payload['name']?.toString() ?? 'VM';
    final normalizedDevs = initialDevices.map(normalizeVmDevicePayload).toList();
    return OrchestratedOperation<int?>(
      preFlightMethods: [
        isEdit ? 'vm.update' : 'vm.create',
        if (!isEdit && normalizedDevs.isNotEmpty) 'vm.device.create',
      ],
      plan: ExecutionPlan(
        titleMessage: isEdit
            ? LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateVm, {'p0': name})
            : LocalizedMessage(StoragePlanL10nKey.vmPlanCreateVm, {'p0': name}),
        summaryMessage: isEdit
            ? const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateSummary)
            : (normalizedDevs.isNotEmpty
                ? LocalizedMessage(StoragePlanL10nKey.vmPlanCreateSummaryWithDevs, {'p0': name, 'p1': normalizedDevs.length.toString()})
                : LocalizedMessage(StoragePlanL10nKey.vmPlanCreateSummaryNoDevs, {'p0': name})),
        steps: [
          ExecutionStep(
            plainTitleMessage: isEdit
                ? LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateVmStep, {'p0': '$vmId'})
                : LocalizedMessage(StoragePlanL10nKey.vmPlanCreateVm, {'p0': name}),
            rpcMethod: isEdit ? 'vm.update' : 'vm.create',
            rpcParamsPreview: isEdit ? [vmId, payload] : [payload],
          ),
          for (final dev in normalizedDevs)
            ExecutionStep(
              plainTitleMessage: LocalizedMessage(
                StoragePlanL10nKey.vmPlanAttachVirtualDevice,
                {'p0': ((dev['attributes'] as Map?)?['dtype'] ?? 'DEVICE').toString()},
              ),
              rpcMethod: 'vm.device.create',
              rpcParamsPreview: [redactSensitiveRpcPreview(dev)],
            ),
        ],
      ),
      run: (rpc, _) async {
        if (vmId != null) {
          await rpc.call('vm.update', [vmId, payload]);
          return vmId;
        }
        final created = await rpc.call('vm.create', [payload]);
        final newId = created is Map
            ? (created['id'] is num ? (created['id'] as num).toInt() : null)
            : (created is num ? created.toInt() : null);
        if (newId != null) {
          for (final dev in normalizedDevs) {
            await rpc.call('vm.device.create', [
              {...dev, 'vm': newId},
            ]);
          }
        }
        return newId;
      },
    );
  }

  SingleRpcCommand<void> cloneVmOp({
    required VirtualMachineDto vm,
    required String newName,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanCloneVm, {'p0': vm.name}),
        summaryMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanClonesIntoNewVm, {'p0': vm.name, 'p1': newName}),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanCloneVmStep, {'p0': '${vm.id}', 'p1': newName}),
        rpcMethod: 'vm.clone',
        rpcParams: [vm.id, newName],
        parseResult: (_) {},
      );

  SingleRpcCommand<void> deleteVmOp({
    required VirtualMachineDto vm,
    bool deleteZvols = false,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteVm, {'p0': vm.name}),
        summaryMessage: deleteZvols
            ? LocalizedMessage(StoragePlanL10nKey.vmPlanDangerDeletesAndPermanentlyDestroys, {'p0': vm.name})
            : LocalizedMessage(StoragePlanL10nKey.vmPlanDeletesVmDefinitionSafeDefault, {'p0': vm.name}),
        warningMessages: [
          if (deleteZvols)
            const LocalizedMessage(StoragePlanL10nKey.vmPlanZvolsTrueIsEnabledAll),
        ],
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteVmStep, {'p0': '${vm.id}'}),
        rpcMethod: 'vm.delete',
        rpcParams: [
          vm.id,
          {'zvols': deleteZvols, 'force': false},
        ],
        isDestructive: true,
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. VM Devices (`vm.device.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  SingleRpcCommand<void> saveVmDeviceOp({
    int? deviceId,
    required Map<String, dynamic> payload,
  }) {
    final normalized = normalizeVmDevicePayload(payload);
    final isEdit = deviceId != null;
    final dtype =
        (normalized['attributes'] as Map?)?['dtype']?.toString() ?? 'DEVICE';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateVmDevice, {'p0': dtype})
          : LocalizedMessage(StoragePlanL10nKey.vmPlanAddVmDevice, {'p0': dtype}),
      summaryMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanConfiguresVmVirtualHardwareTakes),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateDevice, {'p0': '$deviceId'})
          : LocalizedMessage(StoragePlanL10nKey.vmPlanCreateDevice, {'p0': dtype}),
      rpcMethod: isEdit ? 'vm.device.update' : 'vm.device.create',
      rpcParams: isEdit ? [deviceId, normalized] : [normalized],
      redactPreview: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteVmDeviceOp({required VmDeviceDto device}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanRemoveVmDevice, {'p0': device.dtype}),
        summaryMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDetachesFromTheVmUnderlying, {'p0': device.summaryLine()}),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteDevice, {'p0': '${device.id}'}),
        rpcMethod: 'vm.device.delete',
        rpcParams: [device.id],
        isDestructive: true,
        parseResult: (_) {},
      );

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
    } catch (e) {
      developer.log(
        'Optional virtualization/LXC probe failed; returning fallback.',
        name: 'pooldeck.virt_repo',
        error: e,
      );
    }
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
    } catch (e) {
      developer.log(
        'Optional virtualization/LXC probe failed; returning fallback.',
        name: 'pooldeck.virt_repo',
        error: e,
      );
    }
    return const [];
  }

  Future<Map<String, String>> fetchLxcBridgeChoices() async {
    if (!supportsLxcContainers) return const {};
    try {
      final raw = await rpcClient.call('lxc.bridge_choices');
      if (raw is Map) {
        return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (e) {
      developer.log(
        'Optional virtualization/LXC probe failed; returning fallback.',
        name: 'pooldeck.virt_repo',
        error: e,
      );
    }
    return const {};
  }

  SingleRpcCommand<void> startContainerOp({
    required LxcContainerDto container,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanStartLxcContainer, {'p0': container.name}),
        summaryMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanStartsLxcSystemContainerRoot, {'p0': container.name, 'p1': container.dataset}),
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanStartContainer, {'p0': '${container.id}'}),
        rpcMethod: 'container.start',
        rpcParams: [container.id],
        parseResult: (_) {},
      );

  SingleRpcCommand<void> stopContainerOp({
    required LxcContainerDto container,
    bool force = false,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: force
            ? LocalizedMessage(StoragePlanL10nKey.vmPlanForceKillContainer, {'p0': container.name})
            : LocalizedMessage(StoragePlanL10nKey.vmPlanGracefullyStopContainer, {'p0': container.name}),
        summaryMessage: force
            ? const LocalizedMessage(StoragePlanL10nKey.vmPlanImmediatelyKillsContainerProcessesUnsave)
            : LocalizedMessage(StoragePlanL10nKey.vmPlanSendsCleanShutdownSignalFalls, {'p0': '${container.shutdownTimeout}'}),
        warningMessages: [
          if (force)
            const LocalizedMessage(StoragePlanL10nKey.vmPlanCautionForceKillTerminatesImmediately),
        ],
        stepTitleMessage: force
            ? const LocalizedMessage(StoragePlanL10nKey.vmPlanForceKillContainerStep)
            : const LocalizedMessage(StoragePlanL10nKey.vmPlanGracefullyStopContainerStep),
        rpcMethod: 'container.stop',
        rpcParams: [
          container.id,
          {'force': force, 'force_after_timeout': !force},
        ],
        isDestructive: force,
        isJob: true,
        jobTimeout: const Duration(seconds: 120),
        parseResult: (_) {},
      );

  SingleRpcCommand<void> updateContainerOp({
    required LxcContainerDto container,
    required Map<String, dynamic> payload,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateLxcContainer, {'p0': container.name}),
        summaryMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdatesDescriptionMemoryCapCpu),
        stepTitleMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateContainerParameters),
        rpcMethod: 'container.update',
        rpcParams: [container.id, payload],
        parseResult: (_) {},
      );

  SingleRpcCommand<void> deleteContainerOp({
    required LxcContainerDto container,
    required bool force,
    required bool recursive,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteLxcContainer, {'p0': container.name}),
        summaryMessage: recursive
            ? const LocalizedMessage(StoragePlanL10nKey.vmPlanWarningPermanentlyDestroysTheContainer)
            : LocalizedMessage(StoragePlanL10nKey.vmPlanDeletesContainerSafeDefaultRecursive, {'p0': container.name}),
        warningMessages: [
          if (recursive)
            const LocalizedMessage(StoragePlanL10nKey.vmPlanCriticalRecursiveTruePermanentlyDestroys),
          if (force)
            const LocalizedMessage(StoragePlanL10nKey.vmPlanForceTrueEnabledRunningContainer),
        ],
        stepTitleMessage: LocalizedMessage(StoragePlanL10nKey.vmPlanDeleteContainer, {'p0': '${container.id}'}),
        rpcMethod: 'container.delete',
        rpcParams: [
          container.id,
          {'force': force, 'recursive': recursive},
        ],
        isDestructive: true,
        isJob: true,
        jobTimeout: const Duration(seconds: 120),
        parseResult: (_) {},
      );

  SingleRpcCommand<LxcGlobalConfigDto> updateLxcConfigOp({
    required Map<String, dynamic> payload,
  }) =>
      SingleRpcCommand<LxcGlobalConfigDto>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateGlobalLxcSettings),
        summaryMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdatesDefaultLxcContainerPool),
        stepTitleMessage: const LocalizedMessage(StoragePlanL10nKey.vmPlanUpdateGlobalLxcConfig),
        rpcMethod: 'lxc.update',
        rpcParams: [payload],
        parseResult: (raw) => raw is Map
            ? LxcGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw))
            : const LxcGlobalConfigDto(),
      );
}
