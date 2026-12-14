import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/security/totp_verifier.dart';
import 'package:pooldeck/domain/security/x509_self_signed_generator.dart';

/// Dedicated modular repository for v0.8.0 Daily Operations:
/// - Notifications (Mail SMTP + Alert Services + Alert Classes)
/// - Storage Maintenance (Scrub CRUD + Pool Auto-TRIM + Disk Power + Dataset Edit & Unlock)
/// - System Services (Start/Stop/Restart/Autostart + UPS/SSH/SMB/NFS/FTP configs)
/// - Account Security & General System (2FA TOTP + General/HTTPS/Timezone + NTP + API Keys)
///
/// Shares the active [TrueNasRpcClient] & Read-Only session guard owned by
/// [NasRepository], while keeping Dashboard startup overhead at zero.
class SystemOpsRepository {
  SystemOpsRepository({
    required this.rpcClient,
    required this.nasRepository,
  });

  final TrueNasRpcClient rpcClient;
  final NasRepository nasRepository;

  bool get isReadOnlySession => nasRepository.isReadOnlySession;
  bool get isConnected => nasRepository.isConnected;
  String? get currentUsername => nasRepository.currentUser?.username;
  String? get activeSessionApiKey => nasRepository.activeSessionApiKey;

  void _requireWritable(String action) {
    if (isReadOnlySession) {
      throw ReadOnlySessionException(action);
    }
  }

  /// Recursively redacts secret keys in Dry-Run preview payloads so passwords,
  /// bot tokens, passphrases, and hex keys never leak in preview dialogs or logs.
  static dynamic redactSensitivePreview(dynamic value) {
    if (value is Map) {
      final out = <String, dynamic>{};
      for (final entry in value.entries) {
        final k = entry.key.toString();
        final lower = k.toLowerCase();
        final isSensitive = lower == 'pass' ||
            lower == 'password' ||
            lower == 'passphrase' ||
            lower == 'pass_phrase' ||
            lower == 'monpwd' ||
            lower == 'bot_token' ||
            lower == 'api_key' ||
            lower == 'api_token' ||
            lower == 'cloudflare_api_token' ||
            lower == 'secret' ||
            lower == 'secret_key' ||
            lower == 'secret_access_key' ||
            lower == 'aws_secret_access_key' ||
            lower == 'application_key' ||
            lower == 'application_secret' ||
            lower == 'consumer_key' ||
            lower == 'encryption_password' ||
            lower == 'encryption_salt' ||
            lower == 'private_key' ||
            lower == 'privatekey' ||
            lower == 'service_account_credentials' ||
            lower == 'digitalocean_token' ||
            lower == 'key' ||
            lower == 'token' ||
            lower == 'routing_key' ||
            lower == 'service_key';
        if (isSensitive && entry.value != null && entry.value.toString().isNotEmpty) {
          out[k] = '••••••';
        } else {
          out[k] = redactSensitivePreview(entry.value);
        }
      }
      return out;
    }
    if (value is List) {
      return value.map(redactSensitivePreview).toList(growable: false);
    }
    return value;
  }

  /// Normalizes an `alertservice.*` payload to TrueNAS 25.10's strict Pydantic
  /// discriminated-union schema (`attributes['type']`, no top-level `'type'`).
  static Map<String, dynamic> normalizeAlertServicePayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    final topType = out.remove('type')?.toString().trim();
    final attrs = out['attributes'] is Map
        ? Map<String, dynamic>.from(out['attributes'] as Map)
        : <String, dynamic>{};
    if ((attrs['type']?.toString().trim().isEmpty ?? true) &&
        topType != null &&
        topType.isNotEmpty) {
      attrs['type'] = topType;
    }
    attrs.putIfAbsent('type', () => 'Mail');
    out['attributes'] = attrs;
    return out;
  }

  /// Normalizes an `acme.dns.authenticator.*` payload to TrueNAS 25.10's strict
  /// Pydantic discriminated-union schema (`attributes['authenticator']`,
  /// exact-case `'OVH'`, no top-level `'authenticator'`).
  static Map<String, dynamic> normalizeAcmeAuthenticatorPayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    final topAuth = out.remove('authenticator')?.toString().trim();
    final attrs = out['attributes'] is Map
        ? Map<String, dynamic>.from(out['attributes'] as Map)
        : <String, dynamic>{};
    var authVal = attrs['authenticator']?.toString().trim();
    if (authVal == null || authVal.isEmpty) {
      authVal = topAuth;
    }
    if (authVal != null && authVal.isNotEmpty) {
      attrs['authenticator'] =
          authVal.toLowerCase() == 'ovh' ? 'OVH' : authVal;
    }
    out['attributes'] = attrs;
    return out;
  }

  /// Normalizes an `ssh.update` payload to TrueNAS 25.10's strict schema by
  /// stripping the removed `rootlogin` field (`additionalProperties: false`).
  static Map<String, dynamic> normalizeSshUpdatePayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    out.remove('rootlogin');
    return out;
  }

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<dynamic> _callPossiblyAsyncJob(
    String method,
    List<dynamic> params, {
    Duration timeout = const Duration(seconds: 90),
  }) =>
      _jobRunner.awaitShortJob(method, params, timeout);

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. Notifications & Alerts (mail.*, alertservice.*, alertclasses.*)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<MailConfigDto> fetchMailConfig() async {
    final raw = await rpcClient.call('mail.config');
    if (raw is Map) {
      return MailConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const MailConfigDto();
  }

  ExecutionPlan planUpdateMailConfig({
    required Map<String, dynamic> mailPayload,
    int? adminUserId,
    String? adminUsername,
    String? adminEmail,
    bool createDefaultEmailAlertService = false,
    required bool isZh,
  }) {
    final steps = <ExecutionStep>[
      ExecutionStep(
        plainTitle: isZh
            ? '保存系统发信邮箱 (SMTP) 配置'
            : 'Save system outbound email (SMTP) settings',
        rpcMethod: 'mail.update',
        rpcParamsPreview: [redactSensitivePreview(mailPayload)],
      ),
      if (adminUserId != null &&
          adminEmail != null &&
          adminEmail.trim().isNotEmpty)
        ExecutionStep(
          plainTitle: isZh
              ? '为管理员「${adminUsername ?? '#$adminUserId'}」绑定警报收件邮箱'
              : 'Bind alert recipient email for admin "${adminUsername ?? '#$adminUserId'}"',
          rpcMethod: 'user.update',
          rpcParamsPreview: [
            adminUserId,
            {'email': adminEmail.trim()},
          ],
        ),
      if (createDefaultEmailAlertService)
        ExecutionStep(
          plainTitle: isZh
              ? '自动创建并启用 Email 故障警报推送通道'
              : 'Create & enable Email alert notification service',
          rpcMethod: 'alertservice.create',
          rpcParamsPreview: [
            {
              'name': 'PoolDeck Email Alerts',
              'level': 'WARNING',
              'enabled': true,
              'attributes': {
                'type': 'Mail',
                if (adminEmail != null && adminEmail.trim().isNotEmpty)
                  'email': adminEmail.trim(),
              },
            },
          ],
        ),
    ];

    return ExecutionPlan(
      title: isZh ? '保存邮件与告警通知链路' : 'Save Email & Alert Notification Setup',
      summary: isZh
          ? '将更新 TrueNAS 系统发信邮箱配置，确保硬件与存储池异常能及时推送到您的收件箱。'
          : 'Updates TrueNAS outbound SMTP settings so disk and pool alerts reach your inbox.',
      steps: steps,
    );
  }

  Future<void> executeUpdateMailConfig({
    required Map<String, dynamic> mailPayload,
    int? adminUserId,
    String? adminEmail,
    bool createDefaultEmailAlertService = false,
  }) async {
    _requireWritable('mail.update');
    await rpcClient.call('mail.update', [mailPayload]);
    if (adminUserId != null &&
        adminEmail != null &&
        adminEmail.trim().isNotEmpty) {
      await rpcClient.call('user.update', [
        adminUserId,
        {'email': adminEmail.trim()},
      ]);
    }
    if (createDefaultEmailAlertService) {
      await rpcClient.call('alertservice.create', [
        {
          'name': 'PoolDeck Email Alerts',
          'level': 'WARNING',
          'enabled': true,
          'attributes': <String, dynamic>{
            'type': 'Mail',
            if (adminEmail != null && adminEmail.trim().isNotEmpty)
              'email': adminEmail.trim(),
          },
        },
      ]);
    }
  }

  ExecutionPlan planSendTestMail({
    required String toEmail,
    required bool isZh,
  }) {
    final msg = <String, dynamic>{
      'subject': isZh ? 'PoolDeck TrueNAS 测试邮件' : 'PoolDeck TrueNAS Test Email',
      'text': isZh
          ? '这是一封来自 TrueNAS 的测试邮件，说明您的发信配置已正常工作。'
          : 'This is a test email from TrueNAS confirming your outbound mail setup works.',
      if (toEmail.trim().isNotEmpty) 'to': [toEmail.trim()],
    };
    return ExecutionPlan(
      title: isZh ? '发送测试邮件' : 'Send Test Email',
      summary: isZh
          ? '通过当前已保存的 SMTP 配置发送一封测试邮件以验证连通性。'
          : 'Sends a test email using the saved TrueNAS SMTP configuration.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '触发 TrueNAS 邮件发送任务' : 'Send test message via mail.send',
          rpcMethod: 'mail.send',
          rpcParamsPreview: [msg],
        ),
      ],
    );
  }

  Future<void> executeSendTestMail({required String toEmail, required bool isZh}) async {
    _requireWritable('mail.send');
    final msg = <String, dynamic>{
      'subject': isZh ? 'PoolDeck TrueNAS 测试邮件' : 'PoolDeck TrueNAS Test Email',
      'text': isZh
          ? '这是一封来自 TrueNAS 的测试邮件，说明您的发信配置已正常工作。'
          : 'This is a test email from TrueNAS confirming your outbound mail setup works.',
      if (toEmail.trim().isNotEmpty) 'to': [toEmail.trim()],
    };
    await _callPossiblyAsyncJob('mail.send', [msg]);
  }

  Future<List<AlertServiceDto>> fetchAlertServices() async {
    final raw = await rpcClient.call('alertservice.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => AlertServiceDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveAlertService({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = normalizeAlertServicePayload(payload);
    final isCreate = existingId == null;
    final name = normalized['name']?.toString() ?? 'Alert Service';
    final channelType =
        (normalized['attributes'] as Map?)?['type']?.toString() ?? 'Mail';
    return ExecutionPlan(
      title: isCreate
          ? (isZh ? '新建告警通道「$name」' : 'Create Alert Service "$name"')
          : (isZh ? '更新告警通道「$name」' : 'Update Alert Service "$name"'),
      summary: isZh
          ? '配置 TrueNAS 外部推送通道（$channelType，最低告警级别：${normalized['level']}）。'
          : 'Configures external TrueNAS alert channel ($channelType, min level ${normalized['level']}).',
      steps: [
        ExecutionStep(
          plainTitle: isCreate
              ? (isZh ? '创建告警推送服务' : 'Create alert service')
              : (isZh ? '更新告警推送服务' : 'Update alert service'),
          rpcMethod: isCreate ? 'alertservice.create' : 'alertservice.update',
          rpcParamsPreview: isCreate
              ? [redactSensitivePreview(normalized)]
              : [existingId, redactSensitivePreview(normalized)],
        ),
      ],
    );
  }

  Future<void> executeSaveAlertService({
    int? existingId,
    required Map<String, dynamic> payload,
  }) async {
    final normalized = normalizeAlertServicePayload(payload);
    if (existingId == null) {
      _requireWritable('alertservice.create');
      await rpcClient.call('alertservice.create', [normalized]);
    } else {
      _requireWritable('alertservice.update');
      await rpcClient.call('alertservice.update', [existingId, normalized]);
    }
  }

  ExecutionPlan planDeleteAlertService({
    required AlertServiceDto service,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '删除告警通道「${service.name}」' : 'Delete Alert Service "${service.name}"',
      summary: isZh
          ? '删除后 TrueNAS 将不再通过该通道发送告警通知。'
          : 'TrueNAS will stop sending alert notifications to this channel.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除告警推送服务' : 'Delete alert service',
          rpcMethod: 'alertservice.delete',
          rpcParamsPreview: [service.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteAlertService(int id) async {
    _requireWritable('alertservice.delete');
    await rpcClient.call('alertservice.delete', [id]);
  }

  ExecutionPlan planTestAlertService({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = normalizeAlertServicePayload(payload);
    final channelType =
        (normalized['attributes'] as Map?)?['type']?.toString() ?? 'Mail';
    return ExecutionPlan(
      title: isZh
          ? '测试告警通道「${normalized['name'] ?? channelType}」'
          : 'Test Alert Service "${normalized['name'] ?? channelType}"',
      summary: isZh
          ? '向该通道发送一条测试告警消息以确认接收正常。'
          : 'Sends a test alert to verify delivery through this channel.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '发送测试告警' : 'Trigger alertservice.test',
          rpcMethod: 'alertservice.test',
          rpcParamsPreview: [redactSensitivePreview(normalized)],
        ),
      ],
    );
  }

  Future<bool> executeTestAlertService(Map<String, dynamic> payload) async {
    _requireWritable('alertservice.test');
    final normalized = normalizeAlertServicePayload(payload);
    final res = await rpcClient.call('alertservice.test', [normalized]);
    return res != false;
  }

  Future<AlertClassConfigDto> fetchAlertClasses() async {
    final raw = await rpcClient.call('alertclasses.config');
    if (raw is Map) {
      return AlertClassConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const AlertClassConfigDto();
  }

  ExecutionPlan planUpdateAlertClasses({
    required Map<String, Map<String, dynamic>> classesPayload,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '更新告警类别策略' : 'Update Alert Class Policies',
      summary: isZh
          ? '自定义指定告警类型的推送频率或静音规则（共 ${classesPayload.length} 条自定义规则）。'
          : 'Saves custom alert level & frequency rules (${classesPayload.length} rule(s)).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '保存告警类别策略' : 'Save alertclasses.update',
          rpcMethod: 'alertclasses.update',
          rpcParamsPreview: [
            {'classes': classesPayload},
          ],
        ),
      ],
    );
  }

  Future<void> executeUpdateAlertClasses(
    Map<String, Map<String, dynamic>> classesPayload,
  ) async {
    _requireWritable('alertclasses.update');
    await rpcClient.call('alertclasses.update', [
      {'classes': classesPayload},
    ]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. Storage Maintenance (Scrub CRUD, Auto-TRIM, Disk Power, Dataset Edit/Unlock)
  // ═══════════════════════════════════════════════════════════════════════════

  ExecutionPlan planSaveScrubTask({
    int? existingTaskId,
    required ScrubScheduleSpec spec,
    required bool isZh,
  }) {
    final isCreate = existingTaskId == null;
    final payload = spec.toPayload(includePool: isCreate);
    return ExecutionPlan(
      title: isCreate
          ? (isZh ? '为「${spec.poolName}」创建定期 Scrub 校验' : 'Create Scrub Schedule for "${spec.poolName}"')
          : (isZh ? '更新「${spec.poolName}」定期 Scrub 校验' : 'Update Scrub Schedule for "${spec.poolName}"'),
      summary: isZh
          ? '定期校验 ZFS 数据块校验和并静默修复位翻转（最小间隔 ${spec.thresholdDays} 天）。'
          : 'Schedules periodic ZFS integrity verification (min threshold ${spec.thresholdDays} days).',
      steps: [
        ExecutionStep(
          plainTitle: isCreate
              ? (isZh ? '创建定期 Scrub 任务' : 'Create periodic scrub task')
              : (isZh ? '更新定期 Scrub 任务' : 'Update periodic scrub task'),
          rpcMethod: isCreate ? 'pool.scrub.create' : 'pool.scrub.update',
          rpcParamsPreview: isCreate ? [payload] : [existingTaskId, payload],
        ),
      ],
    );
  }

  Future<void> executeSaveScrubTask({
    int? existingTaskId,
    required ScrubScheduleSpec spec,
  }) async {
    if (existingTaskId == null) {
      _requireWritable('pool.scrub.create');
      await rpcClient.call('pool.scrub.create', [spec.toPayload(includePool: true)]);
    } else {
      _requireWritable('pool.scrub.update');
      await rpcClient.call('pool.scrub.update', [
        existingTaskId,
        spec.toPayload(includePool: false),
      ]);
    }
  }

  ExecutionPlan planDeleteScrubTask({
    required ScrubTaskDto task,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '删除「${task.poolName}」定期 Scrub 计划' : 'Delete Scrub Schedule for "${task.poolName}"',
      summary: isZh
          ? '删除后该存储池将不再自动执行定期校验，您仍可随时手动触发。'
          : 'Removes the automatic scrub schedule for this pool.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除定期 Scrub 任务' : 'Delete scrub task',
          rpcMethod: 'pool.scrub.delete',
          rpcParamsPreview: [task.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteScrubTask(int taskId) async {
    _requireWritable('pool.scrub.delete');
    await rpcClient.call('pool.scrub.delete', [taskId]);
  }

  ExecutionPlan planUpdatePoolAutoTrim({
    required PoolDto pool,
    required bool enable,
    required bool isZh,
  }) {
    final val = enable ? 'ON' : 'OFF';
    return ExecutionPlan(
      title: isZh
          ? '${enable ? '开启' : '关闭'}「${pool.name}」SSD 自动 TRIM'
          : '${enable ? 'Enable' : 'Disable'} Auto-TRIM on "${pool.name}"',
      summary: isZh
          ? '将 ZFS 存储池属性 autotrim 设为 $val，帮助 SSD/NVMe 在后台回收闲置闪存块以维持写入性能。'
          : 'Sets ZFS pool property autotrim=$val for background SSD block reclamation.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新存储池 autotrim 属性' : 'Update pool autotrim property',
          rpcMethod: 'pool.update',
          rpcParamsPreview: [
            pool.id,
            {'autotrim': val},
          ],
        ),
      ],
    );
  }

  Future<void> executeUpdatePoolAutoTrim({
    required int poolId,
    required bool enable,
  }) async {
    _requireWritable('pool.update');
    await _callPossiblyAsyncJob('pool.update', [
      poolId,
      {'autotrim': enable ? 'ON' : 'OFF'},
    ]);
  }

  ExecutionPlan planUpdateDiskPower({
    required DiskUpdateSpec spec,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '更新硬盘 ${spec.diskName} 电源与备注' : 'Update Drive ${spec.diskName} Power & Notes',
      summary: isZh
          ? '休眠策略：${spec.hddStandby} · APM：${spec.advPowerMgmt}'
          : 'Standby: ${spec.hddStandby} • APM: ${spec.advPowerMgmt}',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '写入硬盘配置参数' : 'Update disk attributes',
          rpcMethod: 'disk.update',
          rpcParamsPreview: [spec.identifier, spec.toPayload()],
        ),
      ],
    );
  }

  Future<void> executeUpdateDiskPower(DiskUpdateSpec spec) async {
    _requireWritable('disk.update');
    await rpcClient.call('disk.update', [spec.identifier, spec.toPayload()]);
  }

  Future<({List<String> compressions, List<String> recordSizes})>
      fetchDatasetChoices() async {
    List<String> parseChoices(dynamic raw, List<String> fallback) {
      if (raw is Map) {
        return raw.keys.map((e) => e.toString()).toList(growable: false);
      }
      if (raw is List) {
        return raw.map((e) => e.toString()).toList(growable: false);
      }
      return fallback;
    }

    List<String> compressions = const ['LZ4', 'ZSTD', 'ZSTD-FAST', 'OFF', 'GZIP'];
    List<String> recordSizes = const ['16K', '32K', '64K', '128K', '256K', '512K', '1M'];
    try {
      final results = await Future.wait<dynamic>([
        rpcClient.call('pool.dataset.compression_choices'),
        rpcClient.call('pool.dataset.recordsize_choices'),
      ]);
      compressions = parseChoices(results[0], compressions);
      recordSizes = parseChoices(results[1], recordSizes);
    } catch (_) {
      // Fallback safely to canonical OpenZFS choices if optional choices RPC fails.
    }
    return (compressions: compressions, recordSizes: recordSizes);
  }

  ExecutionPlan planUpdateDataset({
    required DatasetUpdateSpec spec,
    required bool isZh,
  }) {
    final payload = spec.toPayload();
    return ExecutionPlan(
      title: isZh ? '修改数据集「${spec.datasetId}」属性' : 'Update Dataset "${spec.datasetId}" Properties',
      summary: isZh
          ? '在线调整数据集配额、压缩算法、块大小或备注，不影响现有数据。'
          : 'Updates ZFS dataset quota, compression, recordsize, or comments online without data loss.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新 ZFS 数据集属性' : 'Update ZFS dataset properties',
          rpcMethod: 'pool.dataset.update',
          rpcParamsPreview: [spec.datasetId, payload],
        ),
      ],
    );
  }

  Future<void> executeUpdateDataset(DatasetUpdateSpec spec) async {
    _requireWritable('pool.dataset.update');
    await rpcClient.call('pool.dataset.update', [spec.datasetId, spec.toPayload()]);
  }

  ExecutionPlan planUnlockDataset({
    required String datasetId,
    required bool isPassphrase,
    required bool recursive,
    required bool isZh,
  }) {
    final previewParams = <dynamic>[
      datasetId,
      {
        'datasets': [
          {
            'name': datasetId,
            if (isPassphrase) 'passphrase': '••••••' else 'key': '••••••',
          },
        ],
        'recursive': recursive,
      },
    ];
    return ExecutionPlan(
      title: isZh ? '解锁加密数据集「$datasetId」' : 'Unlock Encrypted Dataset "$datasetId"',
      summary: isZh
          ? '使用您提供的${isPassphrase ? '口令' : '十六进制密钥'}在 TrueNAS 内存中加载加密密钥并重新挂载目录。口令不会落盘保存。'
          : 'Loads the encryption key into TrueNAS RAM and mounts the dataset. Your secret is never stored locally.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '解锁并挂载 ZFS 加密卷' : 'Unlock & mount encrypted ZFS dataset',
          rpcMethod: 'pool.dataset.unlock',
          rpcParamsPreview: previewParams,
        ),
      ],
    );
  }

  Future<void> executeUnlockDataset({
    required String datasetId,
    String? passphrase,
    String? hexKey,
    bool recursive = true,
  }) async {
    _requireWritable('pool.dataset.unlock');
    final dsEntry = <String, dynamic>{
      'name': datasetId,
      if (passphrase != null && passphrase.isNotEmpty) 'passphrase': passphrase,
      if (hexKey != null && hexKey.isNotEmpty) 'key': hexKey,
    };
    await _callPossiblyAsyncJob('pool.dataset.unlock', [
      datasetId,
      {
        'datasets': [dsEntry],
        'recursive': recursive,
      },
    ]);
  }

  ExecutionPlan planLockDataset({
    required String datasetId,
    bool forceUnmount = false,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '锁定加密数据集「$datasetId」' : 'Lock Encrypted Dataset "$datasetId"',
      summary: isZh
          ? '将卸载该数据集并从内存中清除 ZFS 加密密钥。正在访问该目录的共享或应用会立即中断。'
          : 'Unmounts the dataset and unloads its ZFS encryption key from RAM. Active shares or apps using it will stop.',
      warnings: [
        if (isZh)
          '请先确认没有容器或设备正在读写此目录，锁定后需重新输入口令/密钥才可访问。'
        else
          'Ensure no containers or clients are actively writing to this dataset before locking.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '卸载并锁定加密卷' : 'Unmount & lock encrypted dataset',
          rpcMethod: 'pool.dataset.lock',
          rpcParamsPreview: [
            datasetId,
            {'force_umount': forceUnmount},
          ],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeLockDataset({
    required String datasetId,
    bool forceUnmount = false,
  }) async {
    _requireWritable('pool.dataset.lock');
    await _callPossiblyAsyncJob('pool.dataset.lock', [
      datasetId,
      {'force_umount': forceUnmount},
    ]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. System Services Control & Core Service Configs (UPS / SSH / SMB / NFS / FTP)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<ServiceStatusDto>> fetchServices() async {
    final raw = await rpcClient.call('service.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => ServiceStatusDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planToggleService({
    required ServiceStatusDto service,
    required bool start,
    required bool isZh,
  }) {
    final verb = start ? 'START' : 'STOP';
    return ExecutionPlan(
      title: isZh
          ? '${start ? '启动' : '停止'}系统服务「${service.service}」'
          : '${start ? 'Start' : 'Stop'} Service "${service.service}"',
      summary: isZh
          ? (start
              ? '立即启动 ${service.service} 后台服务。'
              : '立即停止 ${service.service} 服务，依赖该服务的客户端连接将中断。')
          : (start
              ? 'Starts the ${service.service} daemon immediately.'
              : 'Stops ${service.service} immediately; active clients will disconnect.'),
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (start ? '启动服务' : '停止服务')
              : (start ? 'Start daemon' : 'Stop daemon'),
          rpcMethod: 'service.control',
          rpcParamsPreview: [
            verb,
            service.service,
            const {'silent': false},
          ],
          isJob: true,
          isDestructive: !start && (service.service == 'cifs' || service.service == 'ssh'),
        ),
      ],
    );
  }

  Future<void> executeToggleService({
    required String serviceName,
    required bool start,
  }) async {
    _requireWritable('service.control');
    await TrueNasJobRunner(rpcClient).awaitShortJob(
      'service.control',
      [
        start ? 'START' : 'STOP',
        serviceName,
        const {'silent': false},
      ],
    );
  }

  ExecutionPlan planRestartService({
    required ServiceStatusDto service,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '重启系统服务「${service.service}」' : 'Restart Service "${service.service}"',
      summary: isZh
          ? '重新加载配置并重启 ${service.service} 服务。'
          : 'Reloads configuration and restarts ${service.service}.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '重启系统服务' : 'Restart daemon',
          rpcMethod: 'service.control',
          rpcParamsPreview: [
            'RESTART',
            service.service,
            const {'silent': false},
          ],
          isJob: true,
        ),
      ],
    );
  }

  Future<void> executeRestartService(String serviceName) async {
    _requireWritable('service.control');
    await TrueNasJobRunner(rpcClient).awaitShortJob(
      'service.control',
      [
        'RESTART',
        serviceName,
        const {'silent': false},
      ],
    );
  }

  Future<void> executeSetServiceAutostart({
    required ServiceStatusDto service,
    required bool enable,
  }) async {
    _requireWritable('service.update');
    // TrueNAS 25.10 accepts service id or service name in service.update.
    final key = service.id > 0 ? service.id : service.service;
    await rpcClient.call('service.update', [
      key,
      {'enable': enable},
    ]);
  }

  Future<UpsStatusDto> fetchUpsConfig() async {
    final raw = await rpcClient.call('ups.config');
    if (raw is Map) {
      return UpsStatusDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const UpsStatusDto(configured: false);
  }

  Future<Map<String, String>> fetchUpsDriverChoices() async {
    final raw = await rpcClient.call('ups.driver_choices');
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return const {};
  }

  Future<List<String>> fetchUpsPortChoices() async {
    final raw = await rpcClient.call('ups.port_choices');
    if (raw is List) {
      return raw.map((e) => e.toString()).toList(growable: false);
    }
    return const ['auto'];
  }

  ExecutionPlan planUpdateUpsConfig({
    required Map<String, dynamic> payload,
    required bool enableAndStartService,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '保存 UPS 断电保护配置' : 'Save UPS Power Protection Settings',
      summary: isZh
          ? '配置市电断电时的自动关机策略，保护 ZFS 阵列元数据与未落盘缓存。'
          : 'Configures automated clean shutdown on power outage to protect ZFS integrity.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新 UPS 参数' : 'Update UPS configuration',
          rpcMethod: 'ups.update',
          rpcParamsPreview: [redactSensitivePreview(payload)],
        ),
        if (enableAndStartService) ...[
          ExecutionStep(
            plainTitle: isZh ? '开启 UPS 开机自启' : 'Enable UPS service at boot',
            rpcMethod: 'service.update',
            rpcParamsPreview: [
              'ups',
              {'enable': true},
            ],
          ),
          ExecutionStep(
            plainTitle: isZh ? '立即启动 UPS 监控服务' : 'Start UPS monitoring service',
            rpcMethod: 'service.control',
            rpcParamsPreview: const [
              'START',
              'ups',
              {'silent': false},
            ],
            isJob: true,
          ),
        ],
      ],
    );
  }

  Future<void> executeUpdateUpsConfig({
    required Map<String, dynamic> payload,
    required bool enableAndStartService,
    ServiceStatusDto? upsService,
  }) async {
    _requireWritable('ups.update');
    await rpcClient.call('ups.update', [payload]);
    if (enableAndStartService) {
      final key = (upsService != null && upsService.id > 0) ? upsService.id : 'ups';
      await rpcClient.call('service.update', [
        key,
        {'enable': true},
      ]);
      await TrueNasJobRunner(rpcClient).awaitShortJob(
        'service.control',
        const [
          'START',
          'ups',
          {'silent': false},
        ],
      );
    }
  }

  Future<SshConfigDto> fetchSshConfig() async {
    final raw = await rpcClient.call('ssh.config');
    if (raw is Map) {
      return SshConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const SshConfigDto();
  }

  ExecutionPlan planUpdateSshConfig({
    required Map<String, dynamic> payload,
    required bool adminHasSshKey,
    required bool isZh,
  }) {
    final normalized = normalizeSshUpdatePayload(payload);
    final disablingPassword = normalized['passwordauth'] == false;
    final warnings = <String>[
      if (disablingPassword && !adminHasSshKey)
        isZh
            ? '高危防锁死提醒：当前管理员账号尚未配置 SSH 公钥，关闭密码登录后您将无法通过 SSH 登录！'
            : 'Anti-lockout warning: Current admin account has no SSH public key configured. Disabling password auth will lock out SSH login!',
    ];
    return ExecutionPlan(
      title: isZh ? '保存 SSH 服务安全配置' : 'Save SSH Security Settings',
      summary: isZh
          ? '端口 ${normalized['tcpport']} · 密码登录：${normalized['passwordauth'] == true ? '允许' : '禁用'} · 端口转发：${normalized['tcpfwd'] == true ? '允许' : '禁用'}'
          : 'Port ${normalized['tcpport']} • Password Auth: ${normalized['passwordauth']} • TCP Forwarding: ${normalized['tcpfwd']}',
      warnings: warnings,
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新 SSH 守护进程配置' : 'Update SSH daemon settings',
          rpcMethod: 'ssh.update',
          rpcParamsPreview: [normalized],
          isDestructive: disablingPassword && !adminHasSshKey,
        ),
      ],
    );
  }

  Future<void> executeUpdateSshConfig(Map<String, dynamic> payload) async {
    _requireWritable('ssh.update');
    await rpcClient.call('ssh.update', [normalizeSshUpdatePayload(payload)]);
  }

  Future<SmbGlobalConfigDto> fetchSmbGlobalConfig() async {
    final raw = await rpcClient.call('smb.config');
    if (raw is Map) {
      return SmbGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const SmbGlobalConfigDto();
  }

  Map<String, dynamic> buildSmbUpdatePayload({
    required String netbiosName,
    required String workgroup,
    required String description,
    required bool appleExtensions,
    required bool multichannel,
    required String minimumProtocol,
  }) {
    return nasRepository.activeDialect.buildSmbUpdatePayload(
      netbiosName: netbiosName,
      workgroup: workgroup,
      description: description,
      appleExtensions: appleExtensions,
      multichannel: multichannel,
      minimumProtocol: minimumProtocol,
    );
  }

  ExecutionPlan planUpdateSmbGlobalConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final usesSmb1 = payload['enable_smb1'] == true ||
        payload['minimum_protocol']?.toString().toUpperCase() == 'SMB1';
    final usesSmb3Only =
        payload['minimum_protocol']?.toString().toUpperCase() == 'SMB3';
    return ExecutionPlan(
      title: isZh ? '保存 SMB 全局服务配置' : 'Save Global SMB Settings',
      summary: isZh
          ? '更新局域网文件共享全局特性（工作组、macOS 扩展、多通道加速与协议版本）。'
          : 'Updates global SMB protocol options (workgroup, Apple extensions, multichannel, and protocol floor).',
      warnings: [
        if (usesSmb1)
          isZh
              ? '安全警告：SMB1 存在已知高危漏洞（如永恒之蓝），仅建议为极老旧无法升级的硬件临时开启。'
              : 'Security warning: SMB1 has known critical vulnerabilities. Enable only for legacy hardware.',
        if (usesSmb3Only)
          isZh
              ? '兼容性提示：强制最低 SMB3 可能使部分老旧电视盒子、打印机或嵌入式设备无法挂载。'
              : 'Compatibility notice: Requiring SMB3 minimum may prevent older media players or embedded devices from connecting.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '写入 SMB 全局配置' : 'Update SMB global config',
          rpcMethod: 'smb.update',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<void> executeUpdateSmbGlobalConfig(Map<String, dynamic> payload) async {
    _requireWritable('smb.update');
    await rpcClient.call('smb.update', [payload]);
  }

  Future<NfsGlobalConfigDto> fetchNfsGlobalConfig() async {
    final raw = await rpcClient.call('nfs.config');
    if (raw is Map) {
      return NfsGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const NfsGlobalConfigDto();
  }

  ExecutionPlan planUpdateNfsGlobalConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '保存 NFS 全局服务配置' : 'Save Global NFS Settings',
      summary: isZh
          ? '更新 NFSv3/v4 协议支持与非 root 挂载选项。'
          : 'Updates NFS protocol versions and mount permissions.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '写入 NFS 全局配置' : 'Update NFS global config',
          rpcMethod: 'nfs.update',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<void> executeUpdateNfsGlobalConfig(Map<String, dynamic> payload) async {
    _requireWritable('nfs.update');
    await rpcClient.call('nfs.update', [payload]);
  }

  Future<FtpGlobalConfigDto> fetchFtpGlobalConfig() async {
    final raw = await rpcClient.call('ftp.config');
    if (raw is Map) {
      return FtpGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const FtpGlobalConfigDto();
  }

  ExecutionPlan planUpdateFtpGlobalConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '保存 FTP 服务配置' : 'Save FTP Service Settings',
      summary: isZh
          ? '更新 FTP 端口、并发连接数与 TLS 加密设置。'
          : 'Updates FTP port, connection limits, and TLS settings.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '写入 FTP 全局配置' : 'Update FTP global config',
          rpcMethod: 'ftp.update',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<void> executeUpdateFtpGlobalConfig(Map<String, dynamic> payload) async {
    _requireWritable('ftp.update');
    await rpcClient.call('ftp.update', [payload]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 4. Security (2FA TOTP), General System, NTP Servers & API Keys
  // ═══════════════════════════════════════════════════════════════════════════

  Future<TwoFactorConfigDto> fetchTwoFactorConfig() async {
    final raw = await rpcClient.call('auth.twofactor.config');
    if (raw is Map) {
      return TwoFactorConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const TwoFactorConfigDto();
  }

  ExecutionPlan planRenewUser2faSecret({
    required String username,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '为「$username」生成动态口令 (2FA) 密钥' : 'Generate 2FA TOTP Secret for "$username"',
      summary: isZh
          ? '将在 TrueNAS 中生成新的 TOTP 动态口令密钥并展示离线二维码，供身份验证器 App 扫描绑定。'
          : 'Generates a fresh TOTP secret in TrueNAS and displays an offline QR code for your authenticator app.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '签发/刷新个人 2FA TOTP 密钥' : 'Generate user 2FA TOTP secret',
          rpcMethod: 'user.renew_2fa_secret',
          rpcParamsPreview: [
            username,
            {'interval': 30, 'otp_digits': 6},
          ],
        ),
      ],
    );
  }

  Future<TwoFactorSecretDto> executeRenewUser2faSecret({
    required String username,
    required String hostname,
  }) async {
    _requireWritable('user.renew_2fa_secret');
    final raw = await rpcClient.call('user.renew_2fa_secret', [
      username,
      {'interval': 30, 'otp_digits': 6},
    ]);
    if (raw is Map) {
      final dto = TwoFactorSecretDto.fromJson(
        Map<String, dynamic>.from(raw),
        username: username,
        hostname: hostname,
      );
      if (dto.provisioningUri.isEmpty && dto.secret.isNotEmpty) {
        return TwoFactorSecretDto(
          secret: dto.secret,
          provisioningUri: TotpVerifier.buildProvisioningUri(
            secret: dto.secret,
            accountName: username,
            issuer: 'TrueNAS ($hostname)',
            intervalSeconds: dto.intervalSeconds,
            digits: dto.otpDigits,
          ),
          intervalSeconds: dto.intervalSeconds,
          otpDigits: dto.otpDigits,
        );
      }
      if (dto.secret.isEmpty && dto.provisioningUri.isNotEmpty) {
        final extracted = TotpVerifier.extractSecretFromUri(dto.provisioningUri) ?? '';
        return TwoFactorSecretDto(
          secret: extracted,
          provisioningUri: dto.provisioningUri,
          intervalSeconds: dto.intervalSeconds,
          otpDigits: dto.otpDigits,
        );
      }
      return dto;
    }
    throw const TrueNasConnectionException('Unexpected response from user.renew_2fa_secret');
  }

  ExecutionPlan planUnsetUser2faSecret({
    required String username,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '清除「$username」的 2FA 密钥' : 'Clear 2FA Secret for "$username"',
      summary: isZh
          ? '将清除该账号已绑定的 TOTP 动态口令密钥。'
          : 'Removes the TOTP secret associated with this user account.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '清除用户 2FA 密钥' : 'Unset user 2FA secret',
          rpcMethod: 'user.unset_2fa_secret',
          rpcParamsPreview: [username],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeUnsetUser2faSecret(String username) async {
    _requireWritable('user.unset_2fa_secret');
    await rpcClient.call('user.unset_2fa_secret', [username]);
  }

  ExecutionPlan planUpdateGlobal2fa({
    required bool enabled,
    required int window,
    required bool sshEnabled,
    required bool isZh,
  }) {
    final payload = <String, dynamic>{
      'enabled': enabled,
      'window': window,
      'services': {'ssh': sshEnabled},
    };
    return ExecutionPlan(
      title: enabled
          ? (isZh ? '开启 TrueNAS 全局双因素认证 (2FA)' : 'Enable Global TrueNAS Two-Factor Auth (2FA)')
          : (isZh ? '关闭 TrueNAS 全局双因素认证 (2FA)' : 'Disable Global TrueNAS Two-Factor Auth (2FA)'),
      summary: enabled
          ? (isZh
              ? '开启后，使用密码登录 WebUI 或 PoolDeck 时均需输入 6 位动态验证码（API Key 不受影响）。'
              : 'Password logins will require a 6-digit TOTP code (API keys continue working).')
          : (isZh
              ? '关闭后将不再强制要求密码登录提供动态验证码。'
              : 'Password logins will no longer require a 2FA code.'),
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新全局 2FA 策略' : 'Update global 2FA policy',
          rpcMethod: 'auth.twofactor.update',
          rpcParamsPreview: [payload],
          isDestructive: !enabled,
        ),
      ],
    );
  }

  Future<void> executeUpdateGlobal2fa({
    required bool enabled,
    required int window,
    required bool sshEnabled,
  }) async {
    _requireWritable('auth.twofactor.update');
    await rpcClient.call('auth.twofactor.update', [
      {
        'enabled': enabled,
        'window': window,
        'services': {'ssh': sshEnabled},
      },
    ]);
  }

  Future<SystemGeneralConfigDto> fetchSystemGeneralConfig() async {
    final raw = await rpcClient.call('system.general.config');
    if (raw is Map) {
      return SystemGeneralConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const SystemGeneralConfigDto();
  }

  Future<Map<String, String>> fetchTimezoneChoices() async {
    final raw = await rpcClient.call('system.general.timezone_choices');
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return const {
      'Asia/Shanghai': 'Asia/Shanghai',
      'UTC': 'UTC',
      'America/New_York': 'America/New_York',
      'Europe/London': 'Europe/London',
    };
  }

  ExecutionPlan planUpdateSystemGeneral({
    required Map<String, dynamic> payload,
    required bool portsChanged,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '保存 TrueNAS 系统常规设置' : 'Save TrueNAS System General Settings',
      summary: isZh
          ? '更新系统时区、HTTPS 自动跳转或 WebUI 监听端口。'
          : 'Updates system timezone, HTTPS redirect, or WebUI ports.',
      warnings: [
        if (portsChanged)
          isZh
              ? '您修改了 WebUI 端口，重启 WebUI 服务后连接地址将随之变化，请记牢新端口号。'
              : 'You modified WebUI ports. Restarting the WebUI will require reconnecting on the new port.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新系统常规配置' : 'Update system general config',
          rpcMethod: 'system.general.update',
          rpcParamsPreview: [payload],
          isDestructive: portsChanged,
        ),
      ],
    );
  }

  Future<void> executeUpdateSystemGeneral(Map<String, dynamic> payload) async {
    _requireWritable('system.general.update');
    await rpcClient.call('system.general.update', [payload]);
  }

  Future<void> executeRestartWebUi() async {
    _requireWritable('system.general.ui_restart');
    await rpcClient.call('system.general.ui_restart');
  }

  Future<List<NtpServerDto>> fetchNtpServers() async {
    final raw = await rpcClient.call('system.ntpserver.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => NtpServerDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveNtpServer({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isCreate = existingId == null;
    final addr = payload['address']?.toString() ?? '';
    return ExecutionPlan(
      title: isCreate
          ? (isZh ? '添加 NTP 时间服务器「$addr」' : 'Add NTP Server "$addr"')
          : (isZh ? '编辑 NTP 时间服务器「$addr」' : 'Update NTP Server "$addr"'),
      summary: isZh
          ? '保持 NAS 系统时钟精准，避免 2FA 动态码与 TLS 证书因时间偏差校验失败。'
          : 'Keeps TrueNAS system clock accurate for 2FA TOTP & TLS certificate validation.',
      steps: [
        ExecutionStep(
          plainTitle: isCreate
              ? (isZh ? '添加 NTP 服务器' : 'Create NTP server')
              : (isZh ? '更新 NTP 服务器' : 'Update NTP server'),
          rpcMethod: isCreate
              ? 'system.ntpserver.create'
              : 'system.ntpserver.update',
          rpcParamsPreview: isCreate ? [payload] : [existingId, payload],
        ),
      ],
    );
  }

  Future<void> executeSaveNtpServer({
    int? existingId,
    required Map<String, dynamic> payload,
  }) async {
    if (existingId == null) {
      _requireWritable('system.ntpserver.create');
      await rpcClient.call('system.ntpserver.create', [payload]);
    } else {
      _requireWritable('system.ntpserver.update');
      await rpcClient.call('system.ntpserver.update', [existingId, payload]);
    }
  }

  ExecutionPlan planDeleteNtpServer({
    required NtpServerDto server,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '删除 NTP 服务器「${server.address}」' : 'Delete NTP Server "${server.address}"',
      summary: isZh
          ? '从系统时间同步列表中移除该 NTP 服务器。'
          : 'Removes this NTP server from TrueNAS time synchronization.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除 NTP 服务器' : 'Delete NTP server',
          rpcMethod: 'system.ntpserver.delete',
          rpcParamsPreview: [server.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteNtpServer(int id) async {
    _requireWritable('system.ntpserver.delete');
    await rpcClient.call('system.ntpserver.delete', [id]);
  }

  Future<List<ApiKeyDto>> fetchApiKeys() async {
    dynamic raw;
    try {
      raw = await rpcClient.call('api_key.query');
    } catch (_) {
      raw = await rpcClient.call('api_key.my_keys');
    }
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => ApiKeyDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planCreateApiKey({
    required String name,
    required String username,
    required bool isZh,
  }) {
    final payload = <String, dynamic>{
      'name': name.trim(),
      'username': username,
    };
    return ExecutionPlan(
      title: isZh ? '签发新 API 密钥「${name.trim()}」' : 'Create API Key "${name.trim()}"',
      summary: isZh
          ? '为账号「$username」签发一个新的 TrueNAS API Key。密钥明文仅展示一次，请妥善保存。'
          : 'Issues a new TrueNAS API Key for "$username". The raw secret is shown only once.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '签发 TrueNAS API Key' : 'Issue TrueNAS API Key',
          rpcMethod: 'api_key.create',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<CreatedApiKeyResult> executeCreateApiKey({
    required String name,
    required String username,
  }) async {
    _requireWritable('api_key.create');
    final raw = await rpcClient.call('api_key.create', [
      {
        'name': name.trim(),
        'username': username,
      },
    ]);
    if (raw is Map) {
      return CreatedApiKeyResult(
        id: (raw['id'] as num?)?.toInt() ?? 0,
        name: raw['name']?.toString() ?? name.trim(),
        keySecret: raw['key']?.toString() ?? '',
      );
    }
    throw const TrueNasConnectionException('Unexpected response from api_key.create');
  }

  ExecutionPlan planDeleteApiKey({
    required ApiKeyDto key,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '撤销 API 密钥「${key.name}」' : 'Revoke API Key "${key.name}"',
      summary: isZh
          ? '撤销后使用该密钥的设备或第三方服务将立即失去访问权限。'
          : 'Immediately revokes access for any client or integration using this API key.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '撤销并删除 API Key' : 'Revoke & delete API Key',
          rpcMethod: 'api_key.delete',
          rpcParamsPreview: [key.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteApiKey(int keyId) async {
    _requireWritable('api_key.delete');
    await rpcClient.call('api_key.delete', [keyId]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 5. v1.1.0 TLS Certificates & ACME DNS Authenticators (`certificate.*`, `acme.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  /// Safe projection fields for `certificate.query` that explicitly exclude
  /// `privatekey` and `CSR` so private key material is never transmitted over WS.
  static const List<String> kSafeCertificateSelectFields = [
    'id',
    'name',
    'common',
    'SAN',
    'san',
    'from',
    'until',
    'issuer',
    'organization',
    'DN',
    'acme',
    'key_type',
    'key_length',
    'expired',
  ];

  Future<List<TlsCertificateDto>> fetchCertificates() async {
    final raw = await rpcClient.call('certificate.query', const [
      <dynamic>[],
      {'select': kSafeCertificateSelectFields},
    ]);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => TlsCertificateDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  Future<Map<String, String>> fetchUiCertificateChoices() async {
    final raw = await rpcClient.call('system.general.ui_certificate_choices');
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  Future<Map<String, String>> fetchAcmeServerChoices() async {
    final raw = await rpcClient.call('certificate.acme_server_choices');
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  Future<List<AcmeDnsAuthenticatorDto>> fetchAcmeAuthenticators() async {
    final raw = await rpcClient.call('acme.dns.authenticator.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (m) => AcmeDnsAuthenticatorDto.fromJson(Map<String, dynamic>.from(m)),
        )
        .toList(growable: false);
  }

  ExecutionPlan planCreateSelfSignedCertificate({
    required String name,
    required String commonName,
    required List<String> sanList,
    int lifetimeDays = 825,
    bool setAsActiveWebUiCert = false,
    required bool isZh,
  }) {
    final previewPayload = <String, dynamic>{
      'name': name.trim(),
      'create_type': 'CERTIFICATE_CREATE_IMPORTED',
      'certificate':
          '<Locally generated ECDSA P-256 X.509 v3 PEM, CN=${commonName.trim()}, SAN=${sanList.join(",")}, ${lifetimeDays}d>',
      'privatekey': '••••••',
    };
    return ExecutionPlan(
      title: isZh ? '生成并导入自签名 TLS 证书「$name」' : 'Generate & Import Self-Signed TLS Cert "$name"',
      summary: isZh
          ? '在本地安全生成有效期 $lifetimeDays 天的 ECDSA P-256 自签名 HTTPS 证书并经官方导入接口写入 TrueNAS${setAsActiveWebUiCert ? "，同时切换为当前 WebUI 活动证书" : ""}（新证书生效后首次连接需在 PoolDeck 中核对一次新 TOFU 指纹）。'
          : 'Locally generates a $lifetimeDays-day ECDSA P-256 self-signed X.509 v3 certificate and imports it via CERTIFICATE_CREATE_IMPORTED${setAsActiveWebUiCert ? ", activating it for TrueNAS WebUI" : ""}.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '导入自签名证书「$name」' : 'Import self-signed cert "$name"',
          rpcMethod: 'certificate.create',
          rpcParamsPreview: [previewPayload],
        ),
        if (setAsActiveWebUiCert)
          ExecutionStep(
            plainTitle: isZh ? '绑定为 WebUI 活动证书' : 'Activate for TrueNAS WebUI',
            rpcMethod: 'system.general.update',
            rpcParamsPreview: [
              {'ui_certificate': '<new_cert_id>'},
            ],
          ),
      ],
    );
  }

  Future<void> executeCreateSelfSignedCertificate({
    required String name,
    required String commonName,
    required List<String> sanList,
    int lifetimeDays = 825,
    bool setAsActiveWebUiCert = false,
  }) async {
    _requireWritable('certificate.create');
    final generated = await const X509SelfSignedGenerator().generate(
      commonName: commonName.trim(),
      sanList: sanList,
      lifetimeDays: lifetimeDays,
    );
    final payload = <String, dynamic>{
      'name': name.trim(),
      'create_type': 'CERTIFICATE_CREATE_IMPORTED',
      'certificate': generated.certificatePem,
      'privatekey': generated.privateKeyPem,
    };
    final created = await _callPossiblyAsyncJob('certificate.create', [payload]);
    if (setAsActiveWebUiCert && created is Map && created['id'] is num) {
      _requireWritable('system.general.update');
      await rpcClient.call('system.general.update', [
        {'ui_certificate': (created['id'] as num).toInt()},
      ]);
    }
  }

  ExecutionPlan planSwitchWebUiCertificate({
    required TlsCertificateDto cert,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '切换 WebUI 证书为「${cert.name}」' : 'Switch WebUI Certificate to "${cert.name}"',
      summary: isZh
          ? '将 TrueNAS 管理界面的 HTTPS 证书切换为「${cert.name}」。切换后重新连接时 PoolDeck 会提醒您核对新证书的 SHA-256 指纹。'
          : 'Sets "${cert.name}" as the active TrueNAS WebUI HTTPS certificate.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '切换 WebUI 活动证书' : 'Update active WebUI certificate',
          rpcMethod: 'system.general.update',
          rpcParamsPreview: [
            {'ui_certificate': cert.id},
          ],
        ),
      ],
    );
  }

  Future<void> executeSwitchWebUiCertificate(int certId) async {
    _requireWritable('system.general.update');
    await rpcClient.call('system.general.update', [
      {'ui_certificate': certId},
    ]);
  }

  ExecutionPlan planDeleteCertificate({
    required TlsCertificateDto cert,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '删除未使用的 TLS 证书「${cert.name}」' : 'Delete Unused TLS Certificate "${cert.name}"',
      summary: isZh
          ? '永久删除证书「${cert.name}」（严禁删除当前正在使用的 WebUI 活动证书）。'
          : 'Permanently deletes unused certificate "${cert.name}".',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除证书 #${cert.id}' : 'Delete certificate #${cert.id}',
          rpcMethod: 'certificate.delete',
          rpcParamsPreview: [cert.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteCertificate({
    required int certId,
    int? activeUiCertificateId,
  }) async {
    if (activeUiCertificateId != null && certId == activeUiCertificateId) {
      throw StateError(
        'Refusing to delete active WebUI TLS certificate #$certId.',
      );
    }
    _requireWritable('certificate.delete');
    await _callPossiblyAsyncJob('certificate.delete', [certId]);
  }

  ExecutionPlan planSaveAcmeAuthenticator({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = normalizeAcmeAuthenticatorPayload(payload);
    final isEdit = existingId != null;
    final name = normalized['name']?.toString() ?? 'ACME DNS';
    final redacted = redactSensitivePreview(normalized);
    return ExecutionPlan(
      title: isZh
          ? (isEdit ? '更新 ACME DNS 认证器「$name」' : '新增 ACME DNS 认证器「$name」')
          : (isEdit ? 'Update ACME Authenticator "$name"' : 'Add ACME Authenticator "$name"'),
      summary: isZh
          ? '配置自动续签 Let\'s Encrypt 通配符/内网域名的 DNS-01 认证器（API 令牌已自动脱敏）。'
          : 'Configures DNS-01 authenticator for automated Let\'s Encrypt renewals (tokens redacted).',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新认证器 #$existingId' : '新建认证器「$name」')
              : (isEdit ? 'Update authenticator #$existingId' : 'Create authenticator "$name"'),
          rpcMethod: isEdit
              ? 'acme.dns.authenticator.update'
              : 'acme.dns.authenticator.create',
          rpcParamsPreview: isEdit ? [existingId, redacted] : [redacted],
        ),
      ],
    );
  }

  Future<void> executeSaveAcmeAuthenticator({
    int? existingId,
    required Map<String, dynamic> payload,
  }) async {
    final normalized = normalizeAcmeAuthenticatorPayload(payload);
    if (existingId != null) {
      _requireWritable('acme.dns.authenticator.update');
      await rpcClient.call('acme.dns.authenticator.update', [existingId, normalized]);
    } else {
      _requireWritable('acme.dns.authenticator.create');
      await rpcClient.call('acme.dns.authenticator.create', [normalized]);
    }
  }

  ExecutionPlan planDeleteAcmeAuthenticator({
    required AcmeDnsAuthenticatorDto auth,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: isZh ? '删除 ACME DNS 认证器「${auth.name}」' : 'Delete ACME Authenticator "${auth.name}"',
      summary: isZh
          ? '删除后依赖该认证器的 ACME 证书将无法自动续签。'
          : 'Removes DNS-01 authenticator "${auth.name}".',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除认证器 #${auth.id}' : 'Delete authenticator #${auth.id}',
          rpcMethod: 'acme.dns.authenticator.delete',
          rpcParamsPreview: [auth.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteAcmeAuthenticator(int id) async {
    _requireWritable('acme.dns.authenticator.delete');
    await rpcClient.call('acme.dns.authenticator.delete', [id]);
  }
}
