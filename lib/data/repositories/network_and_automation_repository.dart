import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

/// Modular repository for networking, automation, and boot environments:
/// - Anti-Lockout Network (`interface.*`, `network.configuration.*`, `staticroute.*`)
/// - Advanced Automation (`cronjob.*`, `initshutdownscript.*`)
/// - Boot Environments & Boot Pool (`boot.environment.*`, `boot.get_state`, `boot.scrub`)
class NetworkAndAutomationRepository {
  NetworkAndAutomationRepository({
    required this.rpcClient,
    required this.nasRepository,
  });

  final TrueNasRpcClient rpcClient;
  final NasRepository nasRepository;

  bool get isReadOnlySession => nasRepository.isReadOnlySession;
  bool get isConnected => nasRepository.isConnected;

  void _requireWritable(String action) {
    if (isReadOnlySession) {
      throw ReadOnlySessionException(action);
    }
  }

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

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
    } catch (_) {}
    return const {};
  }

  ExecutionPlan planSaveInterface({
    String? interfaceId,
    required Map<String, dynamic> payload,
    required bool isCurrentWebsocketNic,
    required bool isZh,
  }) {
    final isEdit = interfaceId != null;
    final name = interfaceId ?? payload['name']?.toString() ?? 'interface';
    return ExecutionPlan(
      title: (isEdit ? 'Stage Changes for "$name"' : 'Stage New Interface "$name"'),
          titleMessage: (isEdit ? LocalizedMessage(OpsPlanL10nKey.netPlanStageChangesFor, {'p0': (name).toString()}) : LocalizedMessage(OpsPlanL10nKey.netPlanStageNewInterface, {'p0': (name).toString()})),
      summary: 'Stages configuration changes safely without dropping the network immediately. Click "Test Changes (60s auto-rollback)" next to apply safely.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanStagesConfigurationChangesSafelyWithout),
      warnings: [
        if (isCurrentWebsocketNic)
          'Notice: "$name" carries your active PoolDeck session. When tested, TrueNAS auto-rolls back after 60s if you lose connectivity.',
      ],
          warningMessages: [
        if (isCurrentWebsocketNic)
          LocalizedMessage(OpsPlanL10nKey.netPlanNoticeCarriesYourActivePooldeck, {'p0': (name).toString()}),
      ],
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Stage update for "$name"' : 'Stage create "$name"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(OpsPlanL10nKey.netPlanStageUpdateFor, {'p0': (name).toString()}) : LocalizedMessage(OpsPlanL10nKey.netPlanStageCreate, {'p0': (name).toString()})),
          rpcMethod: isEdit ? 'interface.update' : 'interface.create',
          rpcParamsPreview: isEdit ? [interfaceId, payload] : [payload],
        ),
      ],
    );
  }

  Future<void> saveInterface({
    String? interfaceId,
    required Map<String, dynamic> payload,
  }) async {
    if (interfaceId != null) {
      _requireWritable('interface.update');
      await rpcClient.call('interface.update', [interfaceId, payload]);
    } else {
      _requireWritable('interface.create');
      await rpcClient.call('interface.create', [payload]);
    }
  }

  /// One-click VM Bridge (`br0`) wizard: moves static IP from physical NIC to
  /// a newly created BRIDGE interface so VMs & TrueNAS host communicate cleanly.
  ExecutionPlan planCreateVmBridgeWizard({
    required NetworkInterfaceFullDto physicalNic,
    required String bridgeName,
    required NetworkAliasDto bridgeAlias,
    required bool isZh,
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
    return ExecutionPlan(
      title: 'VM Bridge "$bridgeName" Wizard (Staged)',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanVmBridgeWizardStaged, {'p0': (bridgeName).toString()}),
      summary: 'Migrates ${bridgeAlias.cidr} from ${physicalNic.name} onto new bridge $bridgeName so VMs can reach the TrueNAS host. Staged first for safe 60s test commit.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanMigratesFromOntoNewBridge, {'p0': (bridgeAlias.cidr).toString(), 'p1': (physicalNic.name).toString(), 'p2': (bridgeName).toString()}),
      warnings: [
        'After staging, click "Test Changes (60s auto-rollback)" and then "Keep Changes" once verified.',
      ],
          warningMessages: [
        const LocalizedMessage(OpsPlanL10nKey.netPlanAfterStagingClickTestChanges),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Clear IP/DHCP on ${physicalNic.name}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanClearIpDhcpOn, {'p0': (physicalNic.name).toString()}),
          rpcMethod: 'interface.update',
          rpcParamsPreview: [physicalNic.id, clearPhysPayload],
        ),
        ExecutionStep(
          plainTitle: 'Create bridge $bridgeName (${bridgeAlias.cidr}) with member ${physicalNic.name}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanCreateBridgeWithMember, {'p0': (bridgeName).toString(), 'p1': (bridgeAlias.cidr).toString(), 'p2': (physicalNic.name).toString()}),
          rpcMethod: 'interface.create',
          rpcParamsPreview: [createBridgePayload],
        ),
      ],
    );
  }

  Future<void> executeCreateVmBridgeWizard({
    required NetworkInterfaceFullDto physicalNic,
    required String bridgeName,
    required NetworkAliasDto bridgeAlias,
  }) async {
    _requireWritable('interface.update');
    _requireWritable('interface.create');
    await rpcClient.call('interface.update', [
      physicalNic.id,
      {'ipv4_dhcp': false, 'aliases': const <Map<String, dynamic>>[]},
    ]);
    try {
      await rpcClient.call('interface.create', [
        {
          'name': bridgeName,
          'type': 'BRIDGE',
          'description': 'PoolDeck VM Bridge ($bridgeName)',
          'bridge_members': [physicalNic.name],
          'ipv4_dhcp': false,
          'aliases': [bridgeAlias.toJson()],
          'mtu': physicalNic.mtu,
        },
      ]);
    } catch (_) {
      // Prevent leaving a dangling staged IP wipe on the physical NIC if Step 2
      // (`interface.create`) fails validation.
      try {
        await rpcClient.call('interface.rollback');
      } catch (_) {}
      rethrow;
    }
  }

  ExecutionPlan planDeleteInterface({
    required NetworkInterfaceFullDto iface,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Stage Delete Interface "${iface.name}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanStageDeleteInterface, {'p0': (iface.name).toString()}),
      summary: 'Stages removal of interface "${iface.name}" (applied after Test Commit).',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanStagesRemovalOfInterfaceApplied, {'p0': (iface.name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete interface ${iface.name}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanDeleteInterface, {'p0': (iface.name).toString()}),
          rpcMethod: 'interface.delete',
          rpcParamsPreview: [iface.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteInterface(String id) async {
    _requireWritable('interface.delete');
    await rpcClient.call('interface.delete', [id]);
  }

  ExecutionPlan planCommitNetworkChanges({
    int checkinTimeoutSeconds = 60,
    required bool isZh,
  }) {
    final payload = {
      'rollback': true,
      'checkin_timeout': checkinTimeoutSeconds,
    };
    return ExecutionPlan(
      title: 'Test Network Changes (${checkinTimeoutSeconds}s Auto-Rollback)',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanTestNetworkChangesSAuto, {'p0': (checkinTimeoutSeconds).toString()}),
      summary: 'Applies staged interface changes immediately. If connectivity drops, TrueNAS automatically rolls back after ${checkinTimeoutSeconds}s!',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanAppliesStagedInterfaceChangesImmediatel, {'p0': (checkinTimeoutSeconds).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Commit with ${checkinTimeoutSeconds}s rollback timer',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanCommitWithSRollbackTimer, {'p0': (checkinTimeoutSeconds).toString()}),
          rpcMethod: 'interface.commit',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<void> commitNetworkChanges({int checkinTimeoutSeconds = 60}) async {
    _requireWritable('interface.commit');
    await rpcClient.call('interface.commit', [
      {'rollback': true, 'checkin_timeout': checkinTimeoutSeconds},
    ]);
  }

  Future<void> checkinNetworkChanges() async {
    _requireWritable('interface.checkin');
    await rpcClient.call('interface.checkin');
  }

  Future<void> rollbackNetworkChanges() async {
    _requireWritable('interface.rollback');
    await rpcClient.call('interface.rollback');
  }

  ExecutionPlan planUpdateNetworkGlobalConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Save Global Network Settings',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanSaveGlobalNetworkSettings),
      summary: 'Updates TrueNAS hostname, DNS nameservers, and default gateways.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanUpdatesTruenasHostnameDnsNameservers),
      steps: [
        ExecutionStep(
          plainTitle: 'Update global network configuration',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanUpdateGlobalNetworkConfiguration),
          rpcMethod: 'network.configuration.update',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<void> updateNetworkGlobalConfig(Map<String, dynamic> payload) async {
    _requireWritable('network.configuration.update');
    await rpcClient.call('network.configuration.update', [payload]);
  }

  ExecutionPlan planSaveStaticRoute({
    int? routeId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = routeId != null;
    final dest = payload['destination']?.toString() ?? '';
    return ExecutionPlan(
      title: (isEdit ? 'Update Static Route' : 'Create Static Route'),
          titleMessage: (isEdit ? const LocalizedMessage(OpsPlanL10nKey.netPlanUpdateStaticRoute) : const LocalizedMessage(OpsPlanL10nKey.netPlanCreateStaticRoute)),
      summary: 'Configures static route for destination $dest.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanConfiguresStaticRouteForDestination, {'p0': (dest).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update route #$routeId' : 'Create route $dest'),
          plainTitleMessage: (isEdit ? LocalizedMessage(OpsPlanL10nKey.netPlanUpdateRoute, {'p0': (routeId).toString()}) : LocalizedMessage(OpsPlanL10nKey.netPlanCreateRoute, {'p0': (dest).toString()})),
          rpcMethod: isEdit ? 'staticroute.update' : 'staticroute.create',
          rpcParamsPreview: isEdit ? [routeId, payload] : [payload],
        ),
      ],
    );
  }

  Future<void> saveStaticRoute({
    int? routeId,
    required Map<String, dynamic> payload,
  }) async {
    if (routeId != null) {
      _requireWritable('staticroute.update');
      await rpcClient.call('staticroute.update', [routeId, payload]);
    } else {
      _requireWritable('staticroute.create');
      await rpcClient.call('staticroute.create', [payload]);
    }
  }

  ExecutionPlan planDeleteStaticRoute({
    required StaticRouteDto route,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Static Route',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanDeleteStaticRoute),
      summary: 'Removes static route to ${route.destination} via ${route.gateway}.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanRemovesStaticRouteToVia, {'p0': (route.destination).toString(), 'p1': (route.gateway).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete route #${route.id}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanDeleteRoute, {'p0': (route.id).toString()}),
          rpcMethod: 'staticroute.delete',
          rpcParamsPreview: [route.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteStaticRoute(int routeId) async {
    _requireWritable('staticroute.delete');
    await rpcClient.call('staticroute.delete', [routeId]);
  }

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

  ExecutionPlan planSaveCronJob({
    int? jobId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = jobId != null;
    final title = payload['description']?.toString().trim().isNotEmpty == true
        ? payload['description'].toString()
        : (payload['command']?.toString() ?? 'Cron Job');
    return ExecutionPlan(
      title: (isEdit ? 'Update Cron Job' : 'Create Cron Job'),
          titleMessage: (isEdit ? const LocalizedMessage(OpsPlanL10nKey.netPlanUpdateCronJob) : const LocalizedMessage(OpsPlanL10nKey.netPlanCreateCronJob)),
      summary: 'Saves scheduled Cron job "$title".',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanSavesScheduledCronJob, {'p0': (title).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update cron job #$jobId' : 'Create cron job "$title"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(OpsPlanL10nKey.netPlanUpdateCronJob1032, {'p0': (jobId).toString()}) : LocalizedMessage(OpsPlanL10nKey.netPlanCreateCronJobb8be, {'p0': (title).toString()})),
          rpcMethod: isEdit ? 'cronjob.update' : 'cronjob.create',
          rpcParamsPreview: isEdit ? [jobId, payload] : [payload],
        ),
      ],
    );
  }

  Future<void> saveCronJob({
    int? jobId,
    required Map<String, dynamic> payload,
  }) async {
    if (jobId != null) {
      _requireWritable('cronjob.update');
      await rpcClient.call('cronjob.update', [jobId, payload]);
    } else {
      _requireWritable('cronjob.create');
      await rpcClient.call('cronjob.create', [payload]);
    }
  }

  ExecutionPlan planRunCronJob({
    required CronJobFullDto job,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Run Cron Job Now',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanRunCronJobNow),
      summary: 'Immediately runs as ${job.user}: ${job.command}',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanImmediatelyRunsAs, {'p0': (job.user).toString(), 'p1': (job.command).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Run cron job #${job.id}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanRunCronJob, {'p0': (job.id).toString()}),
          rpcMethod: 'cronjob.run',
          rpcParamsPreview: [job.id],
        ),
      ],
    );
  }

  Future<void> runCronJob(int jobId) async {
    _requireWritable('cronjob.run');
    await _jobRunner.dispatchBackgroundJob('cronjob.run', [jobId]);
  }

  ExecutionPlan planDeleteCronJob({
    required CronJobFullDto job,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Cron Job',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanDeleteCronJob),
      summary: 'Removes Cron job "${job.displayTitle}".',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanRemovesCronJob, {'p0': (job.displayTitle).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete cron job #${job.id}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanDeleteCronJobe58e, {'p0': (job.id).toString()}),
          rpcMethod: 'cronjob.delete',
          rpcParamsPreview: [job.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteCronJob(int jobId) async {
    _requireWritable('cronjob.delete');
    await rpcClient.call('cronjob.delete', [jobId]);
  }

  Future<List<InitShutdownScriptFullDto>> fetchInitShutdownScripts() async {
    final raw = await rpcClient.call('initshutdownscript.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => InitShutdownScriptFullDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveInitScript({
    int? scriptId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = scriptId != null;
    final when = payload['when']?.toString() ?? 'POSTINIT';
    return ExecutionPlan(
      title: (isEdit ? 'Update Init/Shutdown Script' : 'Create Init/Shutdown Script'),
          titleMessage: (isEdit ? const LocalizedMessage(OpsPlanL10nKey.netPlanUpdateInitShutdownScript) : const LocalizedMessage(OpsPlanL10nKey.netPlanCreateInitShutdownScript)),
      summary: 'Runs automatically during TrueNAS $when phase.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanRunsAutomaticallyDuringTruenasPhase, {'p0': (when).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update init script #$scriptId' : 'Create init script ($when)'),
          plainTitleMessage: (isEdit ? LocalizedMessage(OpsPlanL10nKey.netPlanUpdateInitScript, {'p0': (scriptId).toString()}) : LocalizedMessage(OpsPlanL10nKey.netPlanCreateInitScript, {'p0': (when).toString()})),
          rpcMethod: isEdit ? 'initshutdownscript.update' : 'initshutdownscript.create',
          rpcParamsPreview: isEdit ? [scriptId, payload] : [payload],
        ),
      ],
    );
  }

  Future<void> saveInitScript({
    int? scriptId,
    required Map<String, dynamic> payload,
  }) async {
    if (scriptId != null) {
      _requireWritable('initshutdownscript.update');
      await rpcClient.call('initshutdownscript.update', [scriptId, payload]);
    } else {
      _requireWritable('initshutdownscript.create');
      await rpcClient.call('initshutdownscript.create', [payload]);
    }
  }

  ExecutionPlan planDeleteInitScript({
    required InitShutdownScriptFullDto script,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Init/Shutdown Script',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanDeleteInitShutdownScript),
      summary: 'Removes "${script.displayTitle}" (${script.when}).',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanRemoves, {'p0': (script.displayTitle).toString(), 'p1': (script.when).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete init script #${script.id}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanDeleteInitScript, {'p0': (script.id).toString()}),
          rpcMethod: 'initshutdownscript.delete',
          rpcParamsPreview: [script.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteInitScript(int scriptId) async {
    _requireWritable('initshutdownscript.delete');
    await rpcClient.call('initshutdownscript.delete', [scriptId]);
  }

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
    } catch (_) {}
    return const BootPoolStateDto();
  }

  ExecutionPlan planActivateBootEnv({
    required BootEnvironmentDto env,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Activate Boot Environment "${env.realname}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanActivateBootEnvironment, {'p0': (env.realname).toString()}),
      summary: 'Sets "${env.realname}" as active on next TrueNAS reboot.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanSetsAsActiveOnNext, {'p0': (env.realname).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Activate boot env ${env.id}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanActivateBootEnv, {'p0': (env.id).toString()}),
          rpcMethod: 'boot.environment.activate',
          rpcParamsPreview: [
            {'id': env.id},
          ],
        ),
      ],
    );
  }

  Future<void> activateBootEnv(String envId) async {
    _requireWritable('boot.environment.activate');
    await rpcClient.call('boot.environment.activate', [
      {'id': envId},
    ]);
  }

  ExecutionPlan planKeepBootEnv({
    required BootEnvironmentDto env,
    required bool keep,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: (keep ? 'Keep/Protect "${env.realname}"' : 'Unlock "${env.realname}"'),
          titleMessage: (keep ? LocalizedMessage(OpsPlanL10nKey.netPlanKeepProtect, {'p0': (env.realname).toString()}) : LocalizedMessage(OpsPlanL10nKey.netPlanUnlock, {'p0': (env.realname).toString()})),
      summary: (keep ? 'Prevents automatic pruning or accidental deletion.' : 'Removes keep protection.'),
          summaryMessage: (keep ? const LocalizedMessage(OpsPlanL10nKey.netPlanPreventsAutomaticPruningOrAccidental) : const LocalizedMessage(OpsPlanL10nKey.netPlanRemovesKeepProtection)),
      steps: [
        ExecutionStep(
          plainTitle: 'Set keep=$keep',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanSetKeep, {'p0': (keep).toString()}),
          rpcMethod: 'boot.environment.keep',
          rpcParamsPreview: [
            {'id': env.id, 'value': keep},
          ],
        ),
      ],
    );
  }

  Future<void> setBootEnvKeep({required String envId, required bool keep}) async {
    _requireWritable('boot.environment.keep');
    await rpcClient.call('boot.environment.keep', [
      {'id': envId, 'value': keep},
    ]);
  }

  ExecutionPlan planCloneBootEnv({
    required BootEnvironmentDto source,
    required String targetName,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Clone Boot Environment -> $targetName',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanCloneBootEnvironment, {'p0': (targetName).toString()}),
      summary: 'Clones "${source.realname}" into "$targetName".',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanClonesInto, {'p0': (source.realname).toString(), 'p1': (targetName).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Clone boot environment',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanCloneBootEnvironment53c5),
          rpcMethod: 'boot.environment.clone',
          rpcParamsPreview: [
            {'id': source.id, 'target': targetName},
          ],
        ),
      ],
    );
  }

  Future<void> cloneBootEnv({
    required String sourceId,
    required String targetName,
  }) async {
    _requireWritable('boot.environment.clone');
    await rpcClient.call('boot.environment.clone', [
      {'id': sourceId, 'target': targetName},
    ]);
  }

  ExecutionPlan planDestroyBootEnv({
    required BootEnvironmentDto env,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Destroy Boot Environment "${env.realname}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanDestroyBootEnvironment, {'p0': (env.realname).toString()}),
      summary: 'Permanently deletes inactive boot environment "${env.realname}" to reclaim boot-pool space.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.netPlanPermanentlyDeletesInactiveBootEnvironme, {'p0': (env.realname).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Destroy boot env ${env.id}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.netPlanDestroyBootEnv, {'p0': (env.id).toString()}),
          rpcMethod: 'boot.environment.destroy',
          rpcParamsPreview: [
            {'id': env.id},
          ],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> destroyBootEnv(BootEnvironmentDto env) async {
    if (!env.canSafelyDelete) {
      throw StateError(
        'Cannot destroy active, activated, or keep-protected boot environment "${env.realname}".',
      );
    }
    _requireWritable('boot.environment.destroy');
    await rpcClient.call('boot.environment.destroy', [
      {'id': env.id},
    ]);
  }

  ExecutionPlan planScrubBootPool({required bool isZh}) {
    return ExecutionPlan(
      title: 'Scrub OS Boot Pool',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanScrubOsBootPool),
      summary: 'Runs an online ZFS checksum scrub on the TrueNAS boot-pool.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanRunsAnOnlineZfsChecksum),
      steps: [
        ExecutionStep(
          plainTitle: 'Start boot-pool scrub',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.netPlanStartBootPoolScrub),
          rpcMethod: 'boot.scrub',
          rpcParamsPreview: const [],
        ),
      ],
    );
  }

  Future<void> scrubBootPool() async {
    _requireWritable('boot.scrub');
    await _jobRunner.dispatchBackgroundJob('boot.scrub', const []);
  }
}
