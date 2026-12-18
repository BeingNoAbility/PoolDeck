import 'dart:developer' as developer;

import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/system_security_and_tls_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Modular repository for Daily Operations:
/// - Notifications (Mail SMTP + Alert Services + Alert Classes)
/// - Storage Maintenance (Scrub CRUD + Pool Auto-TRIM + Disk Power + Dataset Edit & Unlock)
/// - System Services (Start/Stop/Restart/Autostart + UPS/SSH/SMB/NFS/FTP configs)
/// - Composes [security] ([SystemSecurityAndTlsRepository]) for 2FA, General, NTP, API Keys & TLS/ACME.
class SystemOpsRepository {
  SystemOpsRepository({
    required this.rpcClient,
    required this.sessionRepository,
  });

  final TrueNasRpcClient rpcClient;
  final SessionRepository sessionRepository;
  late final SystemSecurityAndTlsRepository security =
      SystemSecurityAndTlsRepository(rpcClient: rpcClient);

  bool get isReadOnlySession => sessionRepository.isReadOnlySession;
  bool get isConnected => sessionRepository.isConnected;
  String? get currentUsername => sessionRepository.currentUser?.username;
  String? get activeSessionApiKey => sessionRepository.activeSessionApiKey;

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<T> runOperation<T>(NasOperation<T> operation) =>
      operation.execute(rpcClient, _jobRunner);

  /// Delegates to the shared secret redactor in `nas_operation.dart`.
  static dynamic redactSensitivePreview(dynamic value) =>
      redactSensitiveRpcPreview(value);

  static const List<String> kSafeCertificateSelectFields =
      SystemSecurityAndTlsRepository.kSafeCertificateSelectFields;

  static Map<String, dynamic> normalizeAcmeAuthenticatorPayload(
    Map<String, dynamic> raw,
  ) =>
      SystemSecurityAndTlsRepository.normalizeAcmeAuthenticatorPayload(raw);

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

  /// Normalizes an `ssh.update` payload to TrueNAS 25.10's strict schema by
  /// stripping the removed `rootlogin` field (`additionalProperties: false`).
  static Map<String, dynamic> normalizeSshUpdatePayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    out.remove('rootlogin');
    return out;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. Notifications & Alerts (`mail.*`, `alertservice.*`, `alertclasses.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<MailConfigDto> fetchMailConfig() async {
    final raw = await rpcClient.call('mail.config');
    return raw is Map
        ? MailConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : const MailConfigDto();
  }

  OrchestratedOperation<void> updateMailConfigOp({
    required Map<String, dynamic> mailPayload,
    int? adminUserId,
    String? adminUsername,
    String? adminEmail,
    bool createDefaultEmailAlertService = false,
  }) {
    final updateEmail =
        adminUserId != null && adminEmail != null && adminEmail.trim().isNotEmpty;
    final defaultSvcPayload = <String, dynamic>{
      'name': 'PoolDeck Email Alerts',
      'level': 'WARNING',
      'enabled': true,
      'attributes': <String, dynamic>{
        'type': 'Mail',
        if (adminEmail != null && adminEmail.trim().isNotEmpty)
          'email': adminEmail.trim(),
      },
    };
    return OrchestratedOperation<void>(
      preFlightMethods: [
        'mail.update',
        if (updateEmail) 'user.update',
        if (createDefaultEmailAlertService) 'alertservice.create',
      ],
      plan: ExecutionPlan(
        titleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanSaveEmailAlertNotificationSetup,
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdatesTruenasOutboundSmtpSettings,
        ),
        steps: [
          ExecutionStep(
            plainTitleMessage: const LocalizedMessage(
              OpsPlanL10nKey.opsPlanSaveSystemOutboundEmailSmtp,
            ),
            rpcMethod: 'mail.update',
            rpcParamsPreview: [redactSensitiveRpcPreview(mailPayload)],
          ),
          if (updateEmail)
            ExecutionStep(
              plainTitleMessage: LocalizedMessage(
                OpsPlanL10nKey.opsPlanBindAlertRecipientEmailFor,
                {'p0': adminUsername ?? '#$adminUserId'},
              ),
              rpcMethod: 'user.update',
              rpcParamsPreview: [
                adminUserId,
                {'email': adminEmail.trim()},
              ],
            ),
          if (createDefaultEmailAlertService)
            ExecutionStep(
              plainTitleMessage: const LocalizedMessage(
                OpsPlanL10nKey.opsPlanCreateEnableEmailAlertNotification,
              ),
              rpcMethod: 'alertservice.create',
              rpcParamsPreview: [defaultSvcPayload],
            ),
        ],
      ),
      run: (rpc, _) async {
        await rpc.call('mail.update', [mailPayload]);
        if (updateEmail) {
          await rpc.call('user.update', [
            adminUserId,
            {'email': adminEmail.trim()},
          ]);
        }
        if (createDefaultEmailAlertService) {
          await rpc.call('alertservice.create', [defaultSvcPayload]);
        }
      },
    );
  }

  SingleRpcCommand<void> sendTestMailOp({
    required String toEmail,
    String? subject,
    String? bodyText,
  }) {
    final msg = <String, dynamic>{
      'subject': subject ?? 'PoolDeck TrueNAS Test Email',
      'text': bodyText ??
          'This is a test email from TrueNAS confirming your outbound mail setup works.',
      if (toEmail.trim().isNotEmpty) 'to': [toEmail.trim()],
    };
    return SingleRpcCommand<void>(
      titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSendTestEmail),
      summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSendsATestEmailUsing),
      stepTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSendTestMessageViaMail),
      rpcMethod: 'mail.send',
      rpcParams: [msg],
      isJob: true,
      jobTimeout: const Duration(seconds: 90),
      parseResult: (_) {},
    );
  }

  Future<List<AlertServiceDto>> fetchAlertServices() async {
    final raw = await rpcClient.call('alertservice.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => AlertServiceDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  SingleRpcCommand<void> saveAlertServiceOp({
    int? existingId,
    required Map<String, dynamic> payload,
  }) {
    final normalized = normalizeAlertServicePayload(payload);
    final isCreate = existingId == null;
    final name = normalized['name']?.toString() ?? 'Alert Service';
    final channelType =
        (normalized['attributes'] as Map?)?['type']?.toString() ?? 'Mail';
    return SingleRpcCommand<void>(
      titleMessage: isCreate
          ? LocalizedMessage(OpsPlanL10nKey.opsPlanCreateAlertService, {'p0': name})
          : LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAlertService, {'p0': name}),
      summaryMessage: LocalizedMessage(
        OpsPlanL10nKey.opsPlanConfiguresExternalTruenasAlertChannel,
        {'p0': channelType, 'p1': '${normalized['level']}'},
      ),
      stepTitleMessage: isCreate
          ? const LocalizedMessage(OpsPlanL10nKey.opsPlanCreateAlertServiceStep)
          : const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAlertServiceStep),
      rpcMethod: isCreate ? 'alertservice.create' : 'alertservice.update',
      rpcParams: isCreate ? [normalized] : [existingId, normalized],
      redactPreview: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteAlertServiceOp({required AlertServiceDto service}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanDeleteAlertService,
          {'p0': service.name},
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanTruenasWillStopSendingAlert,
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanDeleteAlertServiceStep,
        ),
        rpcMethod: 'alertservice.delete',
        rpcParams: [service.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<bool> testAlertServiceOp({
    required Map<String, dynamic> payload,
  }) {
    final normalized = normalizeAlertServicePayload(payload);
    final channelType =
        (normalized['attributes'] as Map?)?['type']?.toString() ?? 'Mail';
    return SingleRpcCommand<bool>(
      titleMessage: LocalizedMessage(
        OpsPlanL10nKey.opsPlanTestAlertService,
        {'p0': (normalized['name'] ?? channelType).toString()},
      ),
      summaryMessage: const LocalizedMessage(
        OpsPlanL10nKey.opsPlanSendsATestAlertTo,
      ),
      stepTitleMessage: const LocalizedMessage(
        OpsPlanL10nKey.opsPlanTriggerAlertserviceTest,
      ),
      rpcMethod: 'alertservice.test',
      rpcParams: [normalized],
      redactPreview: true,
      parseResult: (res) => res != false,
    );
  }

  Future<AlertClassConfigDto> fetchAlertClasses() async {
    final raw = await rpcClient.call('alertclasses.config');
    return raw is Map
        ? AlertClassConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : const AlertClassConfigDto();
  }

  SingleRpcCommand<void> updateAlertClassesOp({
    required Map<String, Map<String, dynamic>> classesPayload,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdateAlertClassPolicies,
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanSavesCustomAlertLevelFrequency,
          {'p0': '${classesPayload.length}'},
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanSaveAlertclassesUpdate,
        ),
        rpcMethod: 'alertclasses.update',
        rpcParams: [
          {'classes': classesPayload},
        ],
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. Storage Maintenance (Scrub, Auto-TRIM, Disk Power, Dataset Edit/Unlock)
  // ═══════════════════════════════════════════════════════════════════════════

  SingleRpcCommand<void> saveScrubTaskOp({
    int? existingTaskId,
    required ScrubScheduleSpec spec,
  }) {
    final isCreate = existingTaskId == null;
    final payload = spec.toPayload(includePool: isCreate);
    return SingleRpcCommand<void>(
      titleMessage: isCreate
          ? LocalizedMessage(OpsPlanL10nKey.opsPlanCreateScrubScheduleFor, {'p0': spec.poolName})
          : LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateScrubScheduleFor, {'p0': spec.poolName}),
      summaryMessage: LocalizedMessage(
        OpsPlanL10nKey.opsPlanSchedulesPeriodicZfsIntegrityVerificati,
        {'p0': '${spec.thresholdDays}'},
      ),
      stepTitleMessage: isCreate
          ? const LocalizedMessage(OpsPlanL10nKey.opsPlanCreatePeriodicScrubTask)
          : const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatePeriodicScrubTask),
      rpcMethod: isCreate ? 'pool.scrub.create' : 'pool.scrub.update',
      rpcParams: isCreate ? [payload] : [existingTaskId, payload],
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteScrubTaskOp({required ScrubTaskDto task}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanDeleteScrubScheduleFor,
          {'p0': task.poolName},
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanRemovesTheAutomaticScrubSchedule,
        ),
        stepTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteScrubTask),
        rpcMethod: 'pool.scrub.delete',
        rpcParams: [task.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> updatePoolAutoTrimOp({
    required PoolDto pool,
    required bool enable,
  }) {
    final val = enable ? 'ON' : 'OFF';
    return SingleRpcCommand<void>(
      titleMessage: enable
          ? LocalizedMessage(OpsPlanL10nKey.opsPlanEnableAutoTrim, {'p0': pool.name})
          : LocalizedMessage(OpsPlanL10nKey.opsPlanDisableAutoTrim, {'p0': pool.name}),
      summaryMessage: LocalizedMessage(
        OpsPlanL10nKey.opsPlanSetsZfsPoolPropertyAutotrim,
        {'p0': val},
      ),
      stepTitleMessage: const LocalizedMessage(
        OpsPlanL10nKey.opsPlanUpdatePoolAutotrimProperty,
      ),
      rpcMethod: 'pool.update',
      rpcParams: [
        pool.id,
        {'autotrim': val},
      ],
      isJob: true,
      jobTimeout: const Duration(seconds: 90),
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> updateDiskPowerOp({required DiskUpdateSpec spec}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdateDrivePowerNotes,
          {'p0': spec.diskName},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanStandbyApm,
          {'p0': spec.hddStandby, 'p1': spec.advPowerMgmt},
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdateDiskAttributes,
        ),
        rpcMethod: 'disk.update',
        rpcParams: [spec.identifier, spec.toPayload()],
        parseResult: (_) {},
      );

  Future<({List<String> compressions, List<String> recordSizes})>
      fetchDatasetChoices() async {
    List<String> parseChoices(dynamic raw, List<String> fallback) {
      if (raw is Map) return raw.keys.map((e) => e.toString()).toList(growable: false);
      if (raw is List) return raw.map((e) => e.toString()).toList(growable: false);
      return fallback;
    }

    var compressions = const ['LZ4', 'ZSTD', 'ZSTD-FAST', 'OFF', 'GZIP'];
    var recordSizes = const ['16K', '32K', '64K', '128K', '256K', '512K', '1M'];
    try {
      final results = await Future.wait<dynamic>([
        rpcClient.call('pool.dataset.compression_choices'),
        rpcClient.call('pool.dataset.recordsize_choices'),
      ]);
      compressions = parseChoices(results[0], compressions);
      recordSizes = parseChoices(results[1], recordSizes);
    } catch (e) {
      developer.log(
        'Optional OpenZFS choices RPC failed; using canonical defaults.',
        name: 'pooldeck.ops_repo',
        error: e,
      );
    }
    return (compressions: compressions, recordSizes: recordSizes);
  }

  SingleRpcCommand<void> updateDatasetOp({required DatasetUpdateSpec spec}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdateDatasetProperties,
          {'p0': spec.datasetId},
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdatesZfsDatasetQuotaCompression,
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdateZfsDatasetProperties,
        ),
        rpcMethod: 'pool.dataset.update',
        rpcParams: [spec.datasetId, spec.toPayload()],
        parseResult: (_) {},
      );

  SingleRpcCommand<void> unlockDatasetOp({
    required String datasetId,
    String? passphrase,
    String? hexKey,
    bool? isPassphraseHint,
    bool recursive = true,
  }) {
    final isPass = isPassphraseHint ?? (passphrase != null && passphrase.isNotEmpty);
    final dsEntry = <String, dynamic>{
      'name': datasetId,
      if (passphrase != null && passphrase.isNotEmpty) 'passphrase': passphrase,
      if (hexKey != null && hexKey.isNotEmpty) 'key': hexKey,
    };
    return SingleRpcCommand<void>(
      titleMessage: LocalizedMessage(
        OpsPlanL10nKey.opsPlanUnlockEncryptedDataset,
        {'p0': datasetId},
      ),
      summaryMessage: isPass
          ? const LocalizedMessage(OpsPlanL10nKey.opsPlanUnlockSummaryPassphrase)
          : const LocalizedMessage(OpsPlanL10nKey.opsPlanUnlockSummaryHexKey),
      stepTitleMessage: const LocalizedMessage(
        OpsPlanL10nKey.opsPlanUnlockMountEncryptedZfsDataset,
      ),
      rpcMethod: 'pool.dataset.unlock',
      rpcParams: [
        datasetId,
        {
          'datasets': [dsEntry],
          'recursive': recursive,
        },
      ],
      previewParamsOverride: [
        datasetId,
        {
          'datasets': [
            {
              'name': datasetId,
              if (isPass) 'passphrase': '••••••' else 'key': '••••••',
            },
          ],
          'recursive': recursive,
        },
      ],
      isJob: true,
      jobTimeout: const Duration(seconds: 90),
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> lockDatasetOp({
    required String datasetId,
    bool forceUnmount = false,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanLockEncryptedDataset,
          {'p0': datasetId},
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUnmountsTheDatasetAndUnloads,
        ),
        warningMessages: const [
          LocalizedMessage(OpsPlanL10nKey.opsPlanLockDatasetWarning),
        ],
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUnmountLockEncryptedDataset,
        ),
        rpcMethod: 'pool.dataset.lock',
        rpcParams: [
          datasetId,
          {'force_umount': forceUnmount},
        ],
        isDestructive: true,
        isJob: true,
        jobTimeout: const Duration(seconds: 90),
        parseResult: (_) {},
      );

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

  SingleRpcCommand<void> toggleServiceOp({
    required ServiceStatusDto service,
    required bool start,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: start
            ? LocalizedMessage(OpsPlanL10nKey.opsPlanStartServiceTitle, {'p0': service.service})
            : LocalizedMessage(OpsPlanL10nKey.opsPlanStopServiceTitle, {'p0': service.service}),
        summaryMessage: start
            ? LocalizedMessage(OpsPlanL10nKey.opsPlanStartsTheDaemonImmediately, {'p0': service.service})
            : LocalizedMessage(OpsPlanL10nKey.opsPlanStopsImmediatelyActiveClientsWill, {'p0': service.service}),
        stepTitleMessage: start
            ? const LocalizedMessage(OpsPlanL10nKey.opsPlanStartDaemon)
            : const LocalizedMessage(OpsPlanL10nKey.opsPlanStopDaemon),
        rpcMethod: 'service.control',
        rpcParams: [
          start ? 'START' : 'STOP',
          service.service,
          const {'silent': false},
        ],
        isJob: true,
        isDestructive: !start && (service.service == 'cifs' || service.service == 'ssh'),
        parseResult: (_) {},
      );

  SingleRpcCommand<void> restartServiceOp({required ServiceStatusDto service}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanRestartService,
          {'p0': service.service},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanReloadsConfigurationAndRestarts,
          {'p0': service.service},
        ),
        stepTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanRestartDaemon),
        rpcMethod: 'service.control',
        rpcParams: [
          'RESTART',
          service.service,
          const {'silent': false},
        ],
        isJob: true,
        parseResult: (_) {},
      );

  Future<void> setServiceAutostart({
    required ServiceStatusDto service,
    required bool enable,
  }) async {
    final key = service.id > 0 ? service.id : service.service;
    await rpcClient.call('service.update', [
      key,
      {'enable': enable},
    ]);
  }

  Future<UpsStatusDto> fetchUpsConfig() async {
    final raw = await rpcClient.call('ups.config');
    return raw is Map
        ? UpsStatusDto.fromJson(Map<String, dynamic>.from(raw))
        : const UpsStatusDto(configured: false);
  }

  Future<Map<String, String>> fetchUpsDriverChoices() async {
    final raw = await rpcClient.call('ups.driver_choices');
    return raw is Map
        ? raw.map((k, v) => MapEntry(k.toString(), v.toString()))
        : const {};
  }

  Future<List<String>> fetchUpsPortChoices() async {
    final raw = await rpcClient.call('ups.port_choices');
    return raw is List
        ? raw.map((e) => e.toString()).toList(growable: false)
        : const ['auto'];
  }

  OrchestratedOperation<void> updateUpsConfigOp({
    required Map<String, dynamic> payload,
    required bool enableAndStartService,
    ServiceStatusDto? upsService,
  }) =>
      OrchestratedOperation<void>(
        preFlightMethods: [
          'ups.update',
          if (enableAndStartService) ...['service.update', 'service.control'],
        ],
        plan: ExecutionPlan(
          titleMessage: const LocalizedMessage(
            OpsPlanL10nKey.opsPlanSaveUpsPowerProtectionSettings,
          ),
          summaryMessage: const LocalizedMessage(
            OpsPlanL10nKey.opsPlanConfiguresAutomatedCleanShutdownOn,
          ),
          steps: [
            ExecutionStep(
              plainTitleMessage: const LocalizedMessage(
                OpsPlanL10nKey.opsPlanUpdateUpsConfiguration,
              ),
              rpcMethod: 'ups.update',
              rpcParamsPreview: [redactSensitiveRpcPreview(payload)],
            ),
            if (enableAndStartService) ...const [
              ExecutionStep(
                plainTitleMessage: LocalizedMessage(
                  OpsPlanL10nKey.opsPlanEnableUpsServiceAtBoot,
                ),
                rpcMethod: 'service.update',
                rpcParamsPreview: [
                  'ups',
                  {'enable': true},
                ],
              ),
              ExecutionStep(
                plainTitleMessage: LocalizedMessage(
                  OpsPlanL10nKey.opsPlanStartUpsMonitoringService,
                ),
                rpcMethod: 'service.control',
                rpcParamsPreview: [
                  'START',
                  'ups',
                  {'silent': false},
                ],
                isJob: true,
              ),
            ],
          ],
        ),
        run: (rpc, jobRunner) async {
          await rpc.call('ups.update', [payload]);
          if (enableAndStartService) {
            final key = (upsService != null && upsService.id > 0) ? upsService.id : 'ups';
            await rpc.call('service.update', [
              key,
              {'enable': true},
            ]);
            await jobRunner.awaitShortJob(
              'service.control',
              const ['START', 'ups', {'silent': false}],
            );
          }
        },
      );

  Future<SshConfigDto> fetchSshConfig() async {
    final raw = await rpcClient.call('ssh.config');
    return raw is Map
        ? SshConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : const SshConfigDto();
  }

  SingleRpcCommand<void> updateSshConfigOp({
    required Map<String, dynamic> payload,
    bool adminHasSshKey = true,
  }) {
    final normalized = normalizeSshUpdatePayload(payload);
    final disablingPassword = normalized['passwordauth'] == false;
    final pwdOn = normalized['passwordauth'] == true;
    final fwdOn = normalized['tcpfwd'] == true;
    final sshSummaryKey = pwdOn
        ? (fwdOn
            ? OpsPlanL10nKey.opsPlanSshSummaryPwdOnFwdOn
            : OpsPlanL10nKey.opsPlanSshSummaryPwdOnFwdOff)
        : (fwdOn
            ? OpsPlanL10nKey.opsPlanSshSummaryPwdOffFwdOn
            : OpsPlanL10nKey.opsPlanSshSummaryPwdOffFwdOff);
    return SingleRpcCommand<void>(
      titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveSshSecuritySettings),
      summaryMessage: LocalizedMessage(sshSummaryKey, {'p0': '${normalized['tcpport']}'}),
      warningMessages: [
        if (disablingPassword && !adminHasSshKey)
          const LocalizedMessage(OpsPlanL10nKey.opsPlanSshAntiLockoutWarning),
      ],
      stepTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateSshDaemonSettings),
      rpcMethod: 'ssh.update',
      rpcParams: [normalized],
      isDestructive: disablingPassword && !adminHasSshKey,
      parseResult: (_) {},
    );
  }

  Future<SmbGlobalConfigDto> fetchSmbGlobalConfig() async {
    final raw = await rpcClient.call('smb.config');
    return raw is Map
        ? SmbGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : const SmbGlobalConfigDto();
  }

  Map<String, dynamic> buildSmbUpdatePayload({
    required String netbiosName,
    required String workgroup,
    required String description,
    required bool appleExtensions,
    required bool multichannel,
    required String minimumProtocol,
  }) =>
      sessionRepository.activeDialect.buildSmbUpdatePayload(
        netbiosName: netbiosName,
        workgroup: workgroup,
        description: description,
        appleExtensions: appleExtensions,
        multichannel: multichannel,
        minimumProtocol: minimumProtocol,
      );

  SingleRpcCommand<void> updateSmbGlobalConfigOp({
    required Map<String, dynamic> payload,
  }) {
    final usesSmb1 = payload['enable_smb1'] == true ||
        payload['minimum_protocol']?.toString().toUpperCase() == 'SMB1';
    final usesSmb3Only =
        payload['minimum_protocol']?.toString().toUpperCase() == 'SMB3';
    return SingleRpcCommand<void>(
      titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveGlobalSmbSettings),
      summaryMessage: const LocalizedMessage(
        OpsPlanL10nKey.opsPlanUpdatesGlobalSmbProtocolOptions,
      ),
      warningMessages: [
        if (usesSmb1)
          const LocalizedMessage(OpsPlanL10nKey.opsPlanSecurityWarningSmb1HasKnown),
        if (usesSmb3Only)
          const LocalizedMessage(
            OpsPlanL10nKey.opsPlanCompatibilityNoticeRequiringSmb3Minimum,
          ),
      ],
      stepTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateSmbGlobalConfig),
      rpcMethod: 'smb.update',
      rpcParams: [payload],
      parseResult: (_) {},
    );
  }

  Future<NfsGlobalConfigDto> fetchNfsGlobalConfig() async {
    final raw = await rpcClient.call('nfs.config');
    return raw is Map
        ? NfsGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : const NfsGlobalConfigDto();
  }

  SingleRpcCommand<void> updateNfsGlobalConfigOp({
    required Map<String, dynamic> payload,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveGlobalNfsSettings),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdatesNfsProtocolVersionsAnd,
        ),
        stepTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateNfsGlobalConfig),
        rpcMethod: 'nfs.update',
        rpcParams: [payload],
        parseResult: (_) {},
      );

  Future<FtpGlobalConfigDto> fetchFtpGlobalConfig() async {
    final raw = await rpcClient.call('ftp.config');
    return raw is Map
        ? FtpGlobalConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : const FtpGlobalConfigDto();
  }

  SingleRpcCommand<void> updateFtpGlobalConfigOp({
    required Map<String, dynamic> payload,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveFtpServiceSettings),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdatesFtpPortConnectionLimits,
        ),
        stepTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateFtpGlobalConfig),
        rpcMethod: 'ftp.update',
        rpcParams: [payload],
        parseResult: (_) {},
      );
}
