import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

/// Dedicated modular repository for v1.0.0:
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

  Future<dynamic> _callPossiblyAsyncJob(
    String method,
    List<dynamic> params,
  ) async {
    final raw = await rpcClient.call(method, params);
    if (raw is num) {
      final jobId = raw.toInt();
      for (var i = 0; i < 120; i++) {
        final jobs = await rpcClient.call('core.get_jobs', [
          [
            ['id', '=', jobId],
          ],
        ]);
        if (jobs is List && jobs.isNotEmpty && jobs.first is Map) {
          final progress = TrueNasJobProgress.fromJson(
            Map<String, dynamic>.from(jobs.first as Map),
          );
          if (progress.isSuccess) return progress.result;
          if (progress.isFailed) {
            throw TrueNasConnectionException(
              progress.error ?? 'Job $method (#$jobId) ${progress.state}',
            );
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      throw TrueNasConnectionException('Job $method (#$jobId) timed out.');
    }
    return raw;
  }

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
      safeCall<bool>('interface.has_pending_changes', false, (r) => r == true),
      safeCall<double?>('interface.checkin_waiting', null, (r) => (r is num) ? r.toDouble() : null),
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
      title: isZh
          ? (isEdit ? '暂存网卡「$name」修改' : '暂存新建接口「$name」')
          : (isEdit ? 'Stage Changes for "$name"' : 'Stage New Interface "$name"'),
      summary: isZh
          ? '本次仅将配置写入 TrueNAS 待提交草稿队列，不会立即中断网络；保存后请点击顶部「测试应用更改 (60 秒自动回滚保护)」使之生效。'
          : 'Stages configuration changes safely without dropping the network immediately. Click "Test Changes (60s auto-rollback)" next to apply safely.',
      warnings: [
        if (isCurrentWebsocketNic)
          isZh
              ? '提示：您正在编辑当前管理连接所在的网卡「$name」。下一步测试应用时若失联，TrueNAS 将在 60 秒后自动回滚恢复原网络！'
              : 'Notice: "$name" carries your active PoolDeck session. When tested, TrueNAS auto-rolls back after 60s if you lose connectivity.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '暂存更新接口「$name」' : '暂存创建接口「$name」')
              : (isEdit ? 'Stage update for "$name"' : 'Stage create "$name"'),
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
      title: isZh
          ? '虚拟机网桥「$bridgeName」一键向导（暂存）'
          : 'VM Bridge "$bridgeName" Wizard (Staged)',
      summary: isZh
          ? '将物理网卡 ${physicalNic.name} 的 IP (${bridgeAlias.cidr}) 无损迁移至新建网桥 $bridgeName，并把 ${physicalNic.name} 设为无 IP 的网桥成员。此步骤先进入暂存队列，随后点击「60 秒安全测试应用」即可生效。'
          : 'Migrates ${bridgeAlias.cidr} from ${physicalNic.name} onto new bridge $bridgeName so VMs can reach the TrueNAS host. Staged first for safe 60s test commit.',
      warnings: [
        isZh
            ? '务必在暂存完成后点击顶部「测试应用更改（60 秒自动回滚保护）」，确认连通后再点击「保持更改」固化。'
            : 'After staging, click "Test Changes (60s auto-rollback)" and then "Keep Changes" once verified.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? '清空物理网卡 ${physicalNic.name} 的 IP 与 DHCP'
              : 'Clear IP/DHCP on ${physicalNic.name}',
          rpcMethod: 'interface.update',
          rpcParamsPreview: [physicalNic.id, clearPhysPayload],
        ),
        ExecutionStep(
          plainTitle: isZh
              ? '新建网桥 $bridgeName (${bridgeAlias.cidr}) 并挂载 ${physicalNic.name}'
              : 'Create bridge $bridgeName (${bridgeAlias.cidr}) with member ${physicalNic.name}',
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
  }

  ExecutionPlan planDeleteInterface({
    required NetworkInterfaceFullDto iface,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '暂存删除虚拟接口「${iface.name}」' : 'Stage Delete Interface "${iface.name}"',
      summary: isZh
          ? '将删除接口「${iface.name}」写入待提交队列（需随后测试应用并确认）。'
          : 'Stages removal of interface "${iface.name}" (applied after Test Commit).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除接口 ${iface.name}' : 'Delete interface ${iface.name}',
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
      title: isZh
          ? '测试应用网络更改（$checkinTimeoutSeconds 秒防失联保护）'
          : 'Test Network Changes (${checkinTimeoutSeconds}s Auto-Rollback)',
      summary: isZh
          ? '立即应用所有已暂存的网卡与网桥修改。如果新网络导致您失联，TrueNAS 将在 $checkinTimeoutSeconds 秒后自动回滚到原先可用的网络配置！'
          : 'Applies staged interface changes immediately. If connectivity drops, TrueNAS automatically rolls back after ${checkinTimeoutSeconds}s!',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? '提交测试并开启 $checkinTimeoutSeconds 秒回滚倒计时'
              : 'Commit with ${checkinTimeoutSeconds}s rollback timer',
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
      title: isZh ? '保存全局网络配置 (主机名 / DNS / 网关)' : 'Save Global Network Settings',
      summary: isZh
          ? '更新 TrueNAS 主机名、DNS 解析服务器及默认网关。'
          : 'Updates TrueNAS hostname, DNS nameservers, and default gateways.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新全局网络配置' : 'Update global network configuration',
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
      title: isZh
          ? (isEdit ? '更新静态路由' : '新建静态路由')
          : (isEdit ? 'Update Static Route' : 'Create Static Route'),
      summary: isZh
          ? '配置目标网段 $dest 的静态路由转发规则。'
          : 'Configures static route for destination $dest.',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新静态路由 #$routeId' : '新建静态路由 $dest')
              : (isEdit ? 'Update route #$routeId' : 'Create route $dest'),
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
      title: isZh ? '删除静态路由' : 'Delete Static Route',
      summary: isZh
          ? '移除前往 ${route.destination}（网关 ${route.gateway}）的静态路由。'
          : 'Removes static route to ${route.destination} via ${route.gateway}.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除静态路由 #${route.id}' : 'Delete route #${route.id}',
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
      title: isZh
          ? (isEdit ? '更新定时任务' : '新建定时任务')
          : (isEdit ? 'Update Cron Job' : 'Create Cron Job'),
      summary: isZh
          ? '保存定时任务「$title」，按设定周期自动在 TrueNAS 上运行。'
          : 'Saves scheduled Cron job "$title".',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新定时任务 #$jobId' : '新建定时任务「$title」')
              : (isEdit ? 'Update cron job #$jobId' : 'Create cron job "$title"'),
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
      title: isZh ? '立即运行定时任务' : 'Run Cron Job Now',
      summary: isZh
          ? '以用户 ${job.user} 立即执行命令：${job.command}'
          : 'Immediately runs as ${job.user}: ${job.command}',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '运行定时任务 #${job.id}' : 'Run cron job #${job.id}',
          rpcMethod: 'cronjob.run',
          rpcParamsPreview: [job.id],
        ),
      ],
    );
  }

  Future<void> runCronJob(int jobId) async {
    _requireWritable('cronjob.run');
    await _callPossiblyAsyncJob('cronjob.run', [jobId]);
  }

  ExecutionPlan planDeleteCronJob({
    required CronJobFullDto job,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '删除定时任务' : 'Delete Cron Job',
      summary: isZh
          ? '移除定时任务「${job.displayTitle}」。'
          : 'Removes Cron job "${job.displayTitle}".',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除定时任务 #${job.id}' : 'Delete cron job #${job.id}',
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
      title: isZh
          ? (isEdit ? '更新开关机脚本' : '新建开关机脚本')
          : (isEdit ? 'Update Init/Shutdown Script' : 'Create Init/Shutdown Script'),
      summary: isZh
          ? '在系统阶段 $when 自动执行指定命令或脚本。'
          : 'Runs automatically during TrueNAS $when phase.',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新启停脚本 #$scriptId' : '新建启停脚本 ($when)')
              : (isEdit ? 'Update init script #$scriptId' : 'Create init script ($when)'),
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
      title: isZh ? '删除开关机脚本' : 'Delete Init/Shutdown Script',
      summary: isZh
          ? '移除「${script.displayTitle}」(${script.when})。'
          : 'Removes "${script.displayTitle}" (${script.when}).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除启停脚本 #${script.id}' : 'Delete init script #${script.id}',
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
      title: isZh ? '设为下次启动环境「${env.realname}」' : 'Activate Boot Environment "${env.realname}"',
      summary: isZh
          ? '下次重启 TrueNAS 时将从系统快照「${env.realname}」启动（可用于系统更新异常回滚）。'
          : 'Sets "${env.realname}" as active on next TrueNAS reboot.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '激活启动环境 ${env.id}' : 'Activate boot env ${env.id}',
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
      title: isZh
          ? (keep ? '锁定保护启动环境「${env.realname}」' : '解除锁定启动环境「${env.realname}」')
          : (keep ? 'Keep/Protect "${env.realname}"' : 'Unlock "${env.realname}"'),
      summary: isZh
          ? (keep ? '锁定后该启动环境不会被自动清理或误删。' : '解除锁定保护后该启动环境可被正常清理。')
          : (keep ? 'Prevents automatic pruning or accidental deletion.' : 'Removes keep protection.'),
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '设置 keep=$keep' : 'Set keep=$keep',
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
      title: isZh ? '克隆启动环境 → $targetName' : 'Clone Boot Environment -> $targetName',
      summary: isZh
          ? '基于「${source.realname}」创建一个新的系统启动快照「$targetName」。'
          : 'Clones "${source.realname}" into "$targetName".',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '克隆启动环境' : 'Clone boot environment',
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
      title: isZh ? '销毁历史启动环境「${env.realname}」' : 'Destroy Boot Environment "${env.realname}"',
      summary: isZh
          ? '永久删除未激活的历史启动环境「${env.realname}」以释放系统启动盘空间。'
          : 'Permanently deletes inactive boot environment "${env.realname}" to reclaim boot-pool space.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '销毁启动环境 ${env.id}' : 'Destroy boot env ${env.id}',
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
      title: isZh ? '校验系统启动盘 (Boot Pool Scrub)' : 'Scrub OS Boot Pool',
      summary: isZh
          ? '对 TrueNAS 系统启动盘（boot-pool）执行在线完整性校验。'
          : 'Runs an online ZFS checksum scrub on the TrueNAS boot-pool.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '启动 boot-pool Scrub' : 'Start boot-pool scrub',
          rpcMethod: 'boot.scrub',
          rpcParamsPreview: const [],
        ),
      ],
    );
  }

  Future<void> scrubBootPool() async {
    _requireWritable('boot.scrub');
    await _callPossiblyAsyncJob('boot.scrub', const []);
  }
}
