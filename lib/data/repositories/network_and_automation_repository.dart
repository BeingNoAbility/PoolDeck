import 'dart:developer' as developer;

import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Modular repository for networking, automation, and boot environments:
/// - Anti-Lockout Network (`interface.*`, `network.configuration.*`, `staticroute.*`)
/// - Advanced Automation (`cronjob.*`, `initshutdownscript.*`)
/// - Boot Environments & Boot Pool (`boot.environment.*`, `boot.get_state`, `boot.scrub`)
class NetworkAndAutomationRepository {
  NetworkAndAutomationRepository({
    required this.rpcClient,
    required this.sessionRepository,
  });

  final TrueNasRpcClient rpcClient;
  final SessionRepository sessionRepository;

  bool get isReadOnlySession => sessionRepository.isReadOnlySession;
  bool get isConnected => sessionRepository.isConnected;

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<T> runOperation<T>(NasOperation<T> operation) =>
      operation.execute(rpcClient, _jobRunner);

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. Anti-Lockout Network (`interface.*`, `network.configuration.*`, `staticroute.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<NetworkInterfaceFullDto>> fetchInterfaces() async {
    final raw = await rpcClient.call('interface.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => NetworkInterfaceFullDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<NetworkGlobalConfigDto> fetchNetworkConfig() async {
    final raw = await rpcClient.call('network.configuration.config');
    if (raw is Map) {
      return NetworkGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const NetworkGlobalConfigDto();
  }

  Future<List<StaticRouteDto>> fetchStaticRoutes() async {
    final raw = await rpcClient.call('staticroute.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => StaticRouteDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<NetworkPendingStateDto> fetchPendingState() async {
    Future<T> safeCall<T>(String method, T fallback, T Function(dynamic) parse) async {
      try {
        final raw = await rpcClient.call(method);
        return parse(raw);
      } catch (_) {
        return fallback;
      }
    }

    final results = await Future.wait<dynamic>([
      // Official TrueNAS RBAC requires `NETWORK_INTERFACE_WRITE` for both
      // `interface.has_pending_changes` and `interface.checkin_waiting`, so
      // skip them cleanly under Read-Only sessions instead of triggering EACCES.
      isReadOnlySession
          ? Future<bool>.value(false)
          : safeCall<bool>(
              'interface.has_pending_changes',
              false,
              (r) => r == true,
            ),
      isReadOnlySession
          ? Future<double?>.value(null)
          : safeCall<double?>(
              'interface.checkin_waiting',
              null,
              (r) => (r is num) ? r.toDouble() : null,
            ),
      // TrueNAS 25.10 returns the full interface object Map from
      // `interface.websocket_interface`; extract its `name` / `id` cleanly.
      safeCall<String>(
        'interface.websocket_interface',
        '',
        (r) => r is Map
            ? (r['name'] ?? r['id'] ?? '').toString()
            : (r?.toString() ?? ''),
      ),
      safeCall<String>('interface.websocket_local_ip', '', (r) => r?.toString() ?? ''),
    ]);

    return NetworkPendingStateDto(
      hasPendingChanges: results[0] as bool,
      checkinWaitingSeconds: results[1] as double?,
      websocketInterface: results[2] as String,
      websocketLocalIp: results[3] as String,
    );
  }

  Future<Map<String, String>> fetchBridgeMemberChoices() async {
    try {
      final raw = await rpcClient.call('interface.bridge_members_choices');
      if (raw is Map) {
        return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (e) {
      developer.log(
        'Optional network/boot metadata probe failed; using default.',
        name: 'pooldeck.net_auto_repo',
        error: e,
      );
    }
    return const {};
  }

  SingleRpcCommand<void> saveInterfaceOp({
    String? interfaceId,
    required Map<String, dynamic> payload,
    bool isCurrentWebsocketNic = false,
  }) {
    final isEdit = interfaceId != null;
    final name = interfaceId ?? payload['name']?.toString() ?? 'interface';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? LocalizedMessage(OpsPlanL10nKey.netPlanStageChangesFor, {'p0': name})
          : LocalizedMessage(OpsPlanL10nKey.netPlanStageNewInterface, {'p0': name}),
      summaryMessage: const LocalizedMessage(
        OpsPlanL10nKey.netPlanStagesConfigurationChangesSafelyWithout,
      ),
      warningMessages: [
        if (isCurrentWebsocketNic)
          LocalizedMessage(
            OpsPlanL10nKey.netPlanNoticeCarriesYourActivePooldeck,
            {'p0': name},
          ),
      ],
      stepTitleMessage: isEdit
          ? LocalizedMessage(OpsPlanL10nKey.netPlanStageUpdateFor, {'p0': name})
          : LocalizedMessage(OpsPlanL10nKey.netPlanStageCreate, {'p0': name}),
      rpcMethod: isEdit ? 'interface.update' : 'interface.create',
      rpcParams: isEdit ? [interfaceId, payload] : [payload],
      parseResult: (_) {},
    );
  }

  /// One-click VM Bridge (`br0`) wizard: moves static IP from physical NIC to
  /// a newly created BRIDGE interface so VMs & TrueNAS host communicate cleanly.
  OrchestratedOperation<void> createVmBridgeWizardOp({
    required NetworkInterfaceFullDto physicalNic,
    required String bridgeName,
    required NetworkAliasDto bridgeAlias,
  }) {
    final clearPhysPayload = <String, dynamic>{
      'ipv4_dhcp': false,
      'aliases': const <Map<String, dynamic>>[],
    };
    final createBridgePayload = <String, dynamic>{
      'name': bridgeName,
      'type': 'BRIDGE',
      'description': 'PoolDeck VM Bridge ($bridgeName)',
      'bridge_members': [physicalNic.name],
      'ipv4_dhcp': false,
      'aliases': [bridgeAlias.toJson()],
      'mtu': physicalNic.mtu,
    };
    return OrchestratedOperation<void>(
      preFlightMethods: const ['interface.update', 'interface.create'],
      plan: ExecutionPlan(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanVmBridgeWizardStaged,
          {'p0': bridgeName},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanMigratesFromOntoNewBridge,
          {
            'p0': bridgeAlias.cidr,
            'p1': physicalNic.name,
            'p2': bridgeName,
          },
        ),
        warningMessages: const [
          LocalizedMessage(OpsPlanL10nKey.netPlanAfterStagingClickTestChanges),
        ],
        steps: [
          ExecutionStep(
            plainTitleMessage: LocalizedMessage(
              OpsPlanL10nKey.netPlanClearIpDhcpOn,
              {'p0': physicalNic.name},
            ),
            rpcMethod: 'interface.update',
            rpcParamsPreview: [physicalNic.id, clearPhysPayload],
          ),
          ExecutionStep(
            plainTitleMessage: LocalizedMessage(
              OpsPlanL10nKey.netPlanCreateBridgeWithMember,
              {
                'p0': bridgeName,
                'p1': bridgeAlias.cidr,
                'p2': physicalNic.name,
              },
            ),
            rpcMethod: 'interface.create',
            rpcParamsPreview: [createBridgePayload],
          ),
        ],
      ),
      run: (rpc, _) async {
        await rpc.call('interface.update', [physicalNic.id, clearPhysPayload]);
        try {
          await rpc.call('interface.create', [createBridgePayload]);
        } catch (primaryError) {
          // Prevent leaving a dangling staged IP wipe on the physical NIC if Step 2
          // (`interface.create`) fails validation. If rollback ALSO fails, surface
          // explicit warning context so the user knows pending NIC changes remain.
          try {
            await rpc.call('interface.rollback');
          } catch (rollbackError) {
            throw TrueNasConnectionException(
              'Bridge creation failed ($primaryError), and automatic rollback of staged '
              'NIC changes on ${physicalNic.name} also failed ($rollbackError). '
              'Open Network settings and roll back pending changes before committing.',
              cause: primaryError,
            );
          }
          rethrow;
        }
      },
    );
  }

  SingleRpcCommand<void> deleteInterfaceOp({
    required NetworkInterfaceFullDto iface,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanStageDeleteInterface,
          {'p0': iface.name},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanStagesRemovalOfInterfaceApplied,
          {'p0': iface.name},
        ),
        stepTitleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanDeleteInterface,
          {'p0': iface.name},
        ),
        rpcMethod: 'interface.delete',
        rpcParams: [iface.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> commitNetworkChangesOp({
    int checkinTimeoutSeconds = 60,
  }) {
    final payload = {
      'rollback': true,
      'checkin_timeout': checkinTimeoutSeconds,
    };
    return SingleRpcCommand<void>(
      titleMessage: LocalizedMessage(
        OpsPlanL10nKey.netPlanTestNetworkChangesSAuto,
        {'p0': '$checkinTimeoutSeconds'},
      ),
      summaryMessage: LocalizedMessage(
        OpsPlanL10nKey.netPlanAppliesStagedInterfaceChangesImmediatel,
        {'p0': '$checkinTimeoutSeconds'},
      ),
      stepTitleMessage: LocalizedMessage(
        OpsPlanL10nKey.netPlanCommitWithSRollbackTimer,
        {'p0': '$checkinTimeoutSeconds'},
      ),
      rpcMethod: 'interface.commit',
      rpcParams: [payload],
      parseResult: (_) {},
    );
  }

  Future<void> checkinNetworkChanges() async {
    await rpcClient.call('interface.checkin');
  }

  Future<void> rollbackNetworkChanges() async {
    await rpcClient.call('interface.rollback');
  }

  SingleRpcCommand<void> updateNetworkGlobalConfigOp({
    required Map<String, dynamic> payload,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(
          OpsPlanL10nKey.netPlanSaveGlobalNetworkSettings,
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.netPlanUpdatesTruenasHostnameDnsNameservers,
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.netPlanUpdateGlobalNetworkConfiguration,
        ),
        rpcMethod: 'network.configuration.update',
        rpcParams: [payload],
        parseResult: (_) {},
      );

  SingleRpcCommand<void> saveStaticRouteOp({
    int? routeId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = routeId != null;
    final dest = payload['destination']?.toString() ?? '';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(OpsPlanL10nKey.netPlanUpdateStaticRoute)
          : const LocalizedMessage(OpsPlanL10nKey.netPlanCreateStaticRoute),
      summaryMessage: LocalizedMessage(
        OpsPlanL10nKey.netPlanConfiguresStaticRouteForDestination,
        {'p0': dest},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(OpsPlanL10nKey.netPlanUpdateRoute, {'p0': '$routeId'})
          : LocalizedMessage(OpsPlanL10nKey.netPlanCreateRoute, {'p0': dest}),
      rpcMethod: isEdit ? 'staticroute.update' : 'staticroute.create',
      rpcParams: isEdit ? [routeId, payload] : [payload],
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteStaticRouteOp({
    required StaticRouteDto route,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanDeleteStaticRoute),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanRemovesStaticRouteToVia,
          {'p0': route.destination, 'p1': route.gateway},
        ),
        stepTitleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanDeleteRoute,
          {'p0': '${route.id}'},
        ),
        rpcMethod: 'staticroute.delete',
        rpcParams: [route.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. Cron Jobs (`cronjob.*`) & Init/Shutdown Scripts (`initshutdownscript.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<CronJobFullDto>> fetchCronJobs() async {
    final raw = await rpcClient.call('cronjob.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => CronJobFullDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  SingleRpcCommand<void> saveCronJobOp({
    int? jobId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = jobId != null;
    final title = payload['description']?.toString().trim().isNotEmpty == true
        ? payload['description'].toString()
        : (payload['command']?.toString() ?? 'Cron Job');
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(OpsPlanL10nKey.netPlanUpdateCronJob)
          : const LocalizedMessage(OpsPlanL10nKey.netPlanCreateCronJob),
      summaryMessage: LocalizedMessage(
        OpsPlanL10nKey.netPlanSavesScheduledCronJob,
        {'p0': title},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(OpsPlanL10nKey.netPlanUpdateCronJobStep, {'p0': '$jobId'})
          : LocalizedMessage(OpsPlanL10nKey.netPlanCreateCronJobStep, {'p0': title}),
      rpcMethod: isEdit ? 'cronjob.update' : 'cronjob.create',
      rpcParams: isEdit ? [jobId, payload] : [payload],
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> runCronJobOp({required CronJobFullDto job}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanRunCronJobNow),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanImmediatelyRunsAs,
          {'p0': job.user, 'p1': job.command},
        ),
        stepTitleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanRunCronJob,
          {'p0': '${job.id}'},
        ),
        rpcMethod: 'cronjob.run',
        rpcParams: [job.id],
        isBackgroundJob: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> deleteCronJobOp({required CronJobFullDto job}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanDeleteCronJob),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanRemovesCronJob,
          {'p0': job.displayTitle},
        ),
        stepTitleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanDeleteCronJobStep,
          {'p0': '${job.id}'},
        ),
        rpcMethod: 'cronjob.delete',
        rpcParams: [job.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  Future<List<InitShutdownScriptFullDto>> fetchInitShutdownScripts() async {
    final raw = await rpcClient.call('initshutdownscript.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => InitShutdownScriptFullDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  SingleRpcCommand<void> saveInitScriptOp({
    int? scriptId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = scriptId != null;
    final when = payload['when']?.toString() ?? 'POSTINIT';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? const LocalizedMessage(OpsPlanL10nKey.netPlanUpdateInitShutdownScript)
          : const LocalizedMessage(OpsPlanL10nKey.netPlanCreateInitShutdownScript),
      summaryMessage: LocalizedMessage(
        OpsPlanL10nKey.netPlanRunsAutomaticallyDuringTruenasPhase,
        {'p0': when},
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(OpsPlanL10nKey.netPlanUpdateInitScript, {'p0': '$scriptId'})
          : LocalizedMessage(OpsPlanL10nKey.netPlanCreateInitScript, {'p0': when}),
      rpcMethod: isEdit ? 'initshutdownscript.update' : 'initshutdownscript.create',
      rpcParams: isEdit ? [scriptId, payload] : [payload],
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteInitScriptOp({
    required InitShutdownScriptFullDto script,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(
          OpsPlanL10nKey.netPlanDeleteInitShutdownScript,
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanRemoves,
          {'p0': script.displayTitle, 'p1': script.when},
        ),
        stepTitleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanDeleteInitScript,
          {'p0': '${script.id}'},
        ),
        rpcMethod: 'initshutdownscript.delete',
        rpcParams: [script.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. Boot Environments & Boot Pool (`boot.environment.*`, `boot.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<BootEnvironmentDto>> fetchBootEnvironments() async {
    final raw = await rpcClient.call('boot.environment.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => BootEnvironmentDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<BootPoolStateDto> fetchBootPoolState() async {
    try {
      final raw = await rpcClient.call('boot.get_state');
      if (raw is Map) {
        return BootPoolStateDto.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (e) {
      developer.log(
        'Optional network/boot metadata probe failed; using default.',
        name: 'pooldeck.net_auto_repo',
        error: e,
      );
    }
    return const BootPoolStateDto();
  }

  SingleRpcCommand<void> activateBootEnvOp({required BootEnvironmentDto env}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanActivateBootEnvironment,
          {'p0': env.realname},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanSetsAsActiveOnNext,
          {'p0': env.realname},
        ),
        stepTitleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanActivateBootEnv,
          {'p0': env.id},
        ),
        rpcMethod: 'boot.environment.activate',
        rpcParams: [
          {'id': env.id},
        ],
        parseResult: (_) {},
      );

  SingleRpcCommand<void> setBootEnvKeepOp({
    required BootEnvironmentDto env,
    required bool keep,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: keep
            ? LocalizedMessage(OpsPlanL10nKey.netPlanKeepProtect, {'p0': env.realname})
            : LocalizedMessage(OpsPlanL10nKey.netPlanUnlock, {'p0': env.realname}),
        summaryMessage: keep
            ? const LocalizedMessage(
                OpsPlanL10nKey.netPlanPreventsAutomaticPruningOrAccidental,
              )
            : const LocalizedMessage(OpsPlanL10nKey.netPlanRemovesKeepProtection),
        stepTitleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanSetKeep,
          {'p0': '$keep'},
        ),
        rpcMethod: 'boot.environment.keep',
        rpcParams: [
          {'id': env.id, 'value': keep},
        ],
        parseResult: (_) {},
      );

  SingleRpcCommand<void> cloneBootEnvOp({
    required BootEnvironmentDto source,
    required String targetName,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanCloneBootEnvironment,
          {'p0': targetName},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.netPlanClonesInto,
          {'p0': source.realname, 'p1': targetName},
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.netPlanCloneBootEnvironmentStep,
        ),
        rpcMethod: 'boot.environment.clone',
        rpcParams: [
          {'id': source.id, 'target': targetName},
        ],
        parseResult: (_) {},
      );

  OrchestratedOperation<void> destroyBootEnvOp({
    required BootEnvironmentDto env,
  }) =>
      OrchestratedOperation<void>(
        preFlightMethods: const ['boot.environment.destroy'],
        plan: ExecutionPlan(
          titleMessage: LocalizedMessage(
            OpsPlanL10nKey.netPlanDestroyBootEnvironment,
            {'p0': env.realname},
          ),
          summaryMessage: LocalizedMessage(
            OpsPlanL10nKey.netPlanPermanentlyDeletesInactiveBootEnvironme,
            {'p0': env.realname},
          ),
          steps: [
            ExecutionStep(
              plainTitleMessage: LocalizedMessage(
                OpsPlanL10nKey.netPlanDestroyBootEnv,
                {'p0': env.id},
              ),
              rpcMethod: 'boot.environment.destroy',
              rpcParamsPreview: [
                {'id': env.id},
              ],
              isDestructive: true,
            ),
          ],
        ),
        run: (rpc, _) async {
          if (!env.canSafelyDelete) {
            throw StateError(
              'Cannot destroy active, activated, or keep-protected boot environment "${env.realname}".',
            );
          }
          await rpc.call('boot.environment.destroy', [
            {'id': env.id},
          ]);
        },
      );

  SingleRpcCommand<void> scrubBootPoolOp() => SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanScrubOsBootPool),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.netPlanRunsAnOnlineZfsChecksum,
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.netPlanStartBootPoolScrub,
        ),
        rpcMethod: 'boot.scrub',
        rpcParams: const [],
        isBackgroundJob: true,
        parseResult: (_) {},
      );
}
