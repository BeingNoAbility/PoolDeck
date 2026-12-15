part of 'system_ops_repository.dart';

mixin _SystemOpsRepositoryStorageAndServices on _SystemOpsRepositoryBase {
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
      title: (isCreate ? 'Create Scrub Schedule for "${spec.poolName}"' : 'Update Scrub Schedule for "${spec.poolName}"'),
          titleMessage: (isCreate ? LocalizedMessage(OpsPlanL10nKey.opsPlanCreateScrubScheduleFor, {'p0': (spec.poolName).toString()}) : LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateScrubScheduleFor, {'p0': (spec.poolName).toString()})),
      summary: 'Schedules periodic ZFS integrity verification (min threshold ${spec.thresholdDays} days).',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanSchedulesPeriodicZfsIntegrityVerificati, {'p0': (spec.thresholdDays).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isCreate ? 'Create periodic scrub task' : 'Update periodic scrub task'),
          plainTitleMessage: (isCreate ? const LocalizedMessage(OpsPlanL10nKey.opsPlanCreatePeriodicScrubTask) : const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatePeriodicScrubTask)),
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
      title: 'Delete Scrub Schedule for "${task.poolName}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteScrubScheduleFor, {'p0': (task.poolName).toString()}),
      summary: 'Removes the automatic scrub schedule for this pool.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanRemovesTheAutomaticScrubSchedule),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete scrub task',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteScrubTask),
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
      title: '${enable ? 'Enable' : 'Disable'} Auto-TRIM on "${pool.name}"',
      titleMessage: enable
          ? LocalizedMessage(OpsPlanL10nKey.opsPlanEnableAutoTrim, {'p0': pool.name})
          : LocalizedMessage(OpsPlanL10nKey.opsPlanDisableAutoTrim, {'p0': pool.name}),
      summary: 'Sets ZFS pool property autotrim=$val for background SSD block reclamation.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanSetsZfsPoolPropertyAutotrim, {'p0': (val).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Update pool autotrim property',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatePoolAutotrimProperty),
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
      title: 'Update Drive ${spec.diskName} Power & Notes',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateDrivePowerNotes, {'p0': (spec.diskName).toString()}),
      summary: 'Standby: ${spec.hddStandby} • APM: ${spec.advPowerMgmt}',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanStandbyApm, {'p0': (spec.hddStandby).toString(), 'p1': (spec.advPowerMgmt).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Update disk attributes',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateDiskAttributes),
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
      title: 'Update Dataset "${spec.datasetId}" Properties',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateDatasetProperties, {'p0': (spec.datasetId).toString()}),
      summary: 'Updates ZFS dataset quota, compression, recordsize, or comments online without data loss.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatesZfsDatasetQuotaCompression),
      steps: [
        ExecutionStep(
          plainTitle: 'Update ZFS dataset properties',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateZfsDatasetProperties),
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
      title: 'Unlock Encrypted Dataset "$datasetId"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanUnlockEncryptedDataset, {'p0': (datasetId).toString()}),
      summary: 'Loads the encryption key into TrueNAS RAM and mounts the dataset. Your secret is never stored locally.',
      summaryMessage: isPassphrase
          ? const LocalizedMessage(OpsPlanL10nKey.opsPlanUnlockSummaryPassphrase)
          : const LocalizedMessage(OpsPlanL10nKey.opsPlanUnlockSummaryHexKey),
      steps: [
        ExecutionStep(
          plainTitle: 'Unlock & mount encrypted ZFS dataset',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUnlockMountEncryptedZfsDataset),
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
      title: 'Lock Encrypted Dataset "$datasetId"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanLockEncryptedDataset, {'p0': (datasetId).toString()}),
      summary: 'Unmounts the dataset and unloads its ZFS encryption key from RAM. Active shares or apps using it will stop.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUnmountsTheDatasetAndUnloads),
      warnings: const [
        'Ensure no containers or clients are actively writing to this dataset before locking.',
      ],
      warningMessages: const [
        LocalizedMessage(OpsPlanL10nKey.opsPlanLockDatasetWarning),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Unmount & lock encrypted dataset',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUnmountLockEncryptedDataset),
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
      title: '${start ? 'Start' : 'Stop'} Service "${service.service}"',
      titleMessage: start
          ? LocalizedMessage(OpsPlanL10nKey.opsPlanStartServiceTitle, {'p0': service.service})
          : LocalizedMessage(OpsPlanL10nKey.opsPlanStopServiceTitle, {'p0': service.service}),
      summary: (start ? 'Starts the ${service.service} daemon immediately.' : 'Stops ${service.service} immediately; active clients will disconnect.'),
          summaryMessage: (start ? LocalizedMessage(OpsPlanL10nKey.opsPlanStartsTheDaemonImmediately, {'p0': (service.service).toString()}) : LocalizedMessage(OpsPlanL10nKey.opsPlanStopsImmediatelyActiveClientsWill, {'p0': (service.service).toString()})),
      steps: [
        ExecutionStep(
          plainTitle: (start ? 'Start daemon' : 'Stop daemon'),
          plainTitleMessage: (start ? const LocalizedMessage(OpsPlanL10nKey.opsPlanStartDaemon) : const LocalizedMessage(OpsPlanL10nKey.opsPlanStopDaemon)),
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
      title: 'Restart Service "${service.service}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanRestartService, {'p0': (service.service).toString()}),
      summary: 'Reloads configuration and restarts ${service.service}.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanReloadsConfigurationAndRestarts, {'p0': (service.service).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Restart daemon',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanRestartDaemon),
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
      title: 'Save UPS Power Protection Settings',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveUpsPowerProtectionSettings),
      summary: 'Configures automated clean shutdown on power outage to protect ZFS integrity.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanConfiguresAutomatedCleanShutdownOn),
      steps: [
        ExecutionStep(
          plainTitle: 'Update UPS configuration',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateUpsConfiguration),
          rpcMethod: 'ups.update',
          rpcParamsPreview: [SystemOpsRepository.redactSensitivePreview(payload)],
        ),
        if (enableAndStartService) ...[
          ExecutionStep(
            plainTitle: 'Enable UPS service at boot',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanEnableUpsServiceAtBoot),
            rpcMethod: 'service.update',
            rpcParamsPreview: [
              'ups',
              {'enable': true},
            ],
          ),
          ExecutionStep(
            plainTitle: 'Start UPS monitoring service',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanStartUpsMonitoringService),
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
    final normalized = SystemOpsRepository.normalizeSshUpdatePayload(payload);
    final disablingPassword = normalized['passwordauth'] == false;
    final warnings = <String>[
      if (disablingPassword && !adminHasSshKey)
        'Anti-lockout warning: Current admin account has no SSH public key configured. Disabling password auth will lock out SSH login!',
    ];
    final warningMessages = <LocalizedMessage>[
      if (disablingPassword && !adminHasSshKey)
        const LocalizedMessage(OpsPlanL10nKey.opsPlanSshAntiLockoutWarning),
    ];
    final pwdOn = normalized['passwordauth'] == true;
    final fwdOn = normalized['tcpfwd'] == true;
    final sshSummaryKey = pwdOn
        ? (fwdOn
            ? OpsPlanL10nKey.opsPlanSshSummaryPwdOnFwdOn
            : OpsPlanL10nKey.opsPlanSshSummaryPwdOnFwdOff)
        : (fwdOn
            ? OpsPlanL10nKey.opsPlanSshSummaryPwdOffFwdOn
            : OpsPlanL10nKey.opsPlanSshSummaryPwdOffFwdOff);
    return ExecutionPlan(
      title: 'Save SSH Security Settings',
      titleMessage:
          const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveSshSecuritySettings),
      summary:
          'Port ${normalized['tcpport']} • Password Auth: ${normalized['passwordauth']} • TCP Forwarding: ${normalized['tcpfwd']}',
      summaryMessage: LocalizedMessage(
        sshSummaryKey,
        {'p0': '${normalized['tcpport']}'},
      ),
      warnings: warnings,
      warningMessages: warningMessages,
      steps: [
        ExecutionStep(
          plainTitle: 'Update SSH daemon settings',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateSshDaemonSettings),
          rpcMethod: 'ssh.update',
          rpcParamsPreview: [normalized],
          isDestructive: disablingPassword && !adminHasSshKey,
        ),
      ],
    );
  }

  Future<void> executeUpdateSshConfig(Map<String, dynamic> payload) async {
    _requireWritable('ssh.update');
    await rpcClient.call('ssh.update', [SystemOpsRepository.normalizeSshUpdatePayload(payload)]);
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
      title: 'Save Global SMB Settings',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveGlobalSmbSettings),
      summary: 'Updates global SMB protocol options (workgroup, Apple extensions, multichannel, and protocol floor).',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatesGlobalSmbProtocolOptions),
      warnings: [
        if (usesSmb1)
          'Security warning: SMB1 has known critical vulnerabilities. Enable only for legacy hardware.',
        if (usesSmb3Only)
          'Compatibility notice: Requiring SMB3 minimum may prevent older media players or embedded devices from connecting.',
      ],
          warningMessages: [
        if (usesSmb1)
          const LocalizedMessage(OpsPlanL10nKey.opsPlanSecurityWarningSmb1HasKnown),
        if (usesSmb3Only)
          const LocalizedMessage(OpsPlanL10nKey.opsPlanCompatibilityNoticeRequiringSmb3Minimum),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Update SMB global config',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateSmbGlobalConfig),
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
      title: 'Save Global NFS Settings',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveGlobalNfsSettings),
      summary: 'Updates NFS protocol versions and mount permissions.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatesNfsProtocolVersionsAnd),
      steps: [
        ExecutionStep(
          plainTitle: 'Update NFS global config',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateNfsGlobalConfig),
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
      title: 'Save FTP Service Settings',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveFtpServiceSettings),
      summary: 'Updates FTP port, connection limits, and TLS settings.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatesFtpPortConnectionLimits),
      steps: [
        ExecutionStep(
          plainTitle: 'Update FTP global config',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateFtpGlobalConfig),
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

}
