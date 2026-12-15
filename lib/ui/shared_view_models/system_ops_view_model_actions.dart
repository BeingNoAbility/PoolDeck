part of 'system_ops_view_model.dart';

mixin _SystemOpsViewModelActions on _SystemOpsViewModelBase {
  // --- Notifications Actions ---

  ExecutionPlan planUpdateMailConfig({
    required Map<String, dynamic> mailPayload,
    int? adminUserId,
    String? adminUsername,
    String? adminEmail,
    bool createDefaultEmailAlertService = false,
    required bool isZh,
  }) =>
      repository.planUpdateMailConfig(
        mailPayload: mailPayload,
        adminUserId: adminUserId,
        adminUsername: adminUsername,
        adminEmail: adminEmail,
        createDefaultEmailAlertService: createDefaultEmailAlertService,
        isZh: isZh,
      );

  Future<void> executeUpdateMailConfig({
    required Map<String, dynamic> mailPayload,
    int? adminUserId,
    String? adminEmail,
    bool createDefaultEmailAlertService = false,
  }) =>
      _runBusy(() async {
        await repository.executeUpdateMailConfig(
          mailPayload: mailPayload,
          adminUserId: adminUserId,
          adminEmail: adminEmail,
          createDefaultEmailAlertService: createDefaultEmailAlertService,
        );
        await loadNotifications(force: true);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planSendTestMail({required String toEmail, required bool isZh}) =>
      repository.planSendTestMail(toEmail: toEmail, isZh: isZh);

  Future<void> executeSendTestMail({
    required String toEmail,
    required bool isZh,
  }) =>
      _runBusy(() => repository.executeSendTestMail(toEmail: toEmail, isZh: isZh));

  ExecutionPlan planSaveAlertService({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveAlertService(
        existingId: existingId,
        payload: payload,
        isZh: isZh,
      );

  Future<void> executeSaveAlertService({
    int? existingId,
    required Map<String, dynamic> payload,
  }) =>
      _runBusy(() async {
        await repository.executeSaveAlertService(
          existingId: existingId,
          payload: payload,
        );
        await loadNotifications(force: true);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planDeleteAlertService({
    required AlertServiceDto service,
    required bool isZh,
  }) =>
      repository.planDeleteAlertService(service: service, isZh: isZh);

  Future<void> executeDeleteAlertService(int id) => _runBusy(() async {
        await repository.executeDeleteAlertService(id);
        await loadNotifications(force: true);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planTestAlertService({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planTestAlertService(payload: payload, isZh: isZh);

  Future<bool> executeTestAlertService(Map<String, dynamic> payload) =>
      _runBusy(() => repository.executeTestAlertService(payload));

  ExecutionPlan planUpdateAlertClasses({
    required Map<String, Map<String, dynamic>> classesPayload,
    required bool isZh,
  }) =>
      repository.planUpdateAlertClasses(
        classesPayload: classesPayload,
        isZh: isZh,
      );

  Future<void> executeUpdateAlertClasses(
    Map<String, Map<String, dynamic>> classesPayload,
  ) =>
      _runBusy(() async {
        await repository.executeUpdateAlertClasses(classesPayload);
        await loadNotifications(force: true);
      });

  // --- Storage Maintenance Actions ---

  ExecutionPlan planSaveScrubTask({
    int? existingTaskId,
    required ScrubScheduleSpec spec,
    required bool isZh,
  }) =>
      repository.planSaveScrubTask(
        existingTaskId: existingTaskId,
        spec: spec,
        isZh: isZh,
      );

  Future<void> executeSaveScrubTask({
    int? existingTaskId,
    required ScrubScheduleSpec spec,
  }) =>
      _runBusy(() async {
        await repository.executeSaveScrubTask(
          existingTaskId: existingTaskId,
          spec: spec,
        );
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planDeleteScrubTask({
    required ScrubTaskDto task,
    required bool isZh,
  }) =>
      repository.planDeleteScrubTask(task: task, isZh: isZh);

  Future<void> executeDeleteScrubTask(int taskId) => _runBusy(() async {
        await repository.executeDeleteScrubTask(taskId);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planUpdatePoolAutoTrim({
    required PoolDto pool,
    required bool enable,
    required bool isZh,
  }) =>
      repository.planUpdatePoolAutoTrim(pool: pool, enable: enable, isZh: isZh);

  Future<void> executeUpdatePoolAutoTrim({
    required int poolId,
    required bool enable,
  }) =>
      _runBusy(() async {
        await repository.executeUpdatePoolAutoTrim(poolId: poolId, enable: enable);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planUpdateDiskPower({
    required DiskUpdateSpec spec,
    required bool isZh,
  }) =>
      repository.planUpdateDiskPower(spec: spec, isZh: isZh);

  Future<void> executeUpdateDiskPower(DiskUpdateSpec spec) => _runBusy(() async {
        await repository.executeUpdateDiskPower(spec);
        await dashboardViewModel.refresh();
      });

  Future<({List<String> compressions, List<String> recordSizes})>
      fetchDatasetChoices() => repository.fetchDatasetChoices();

  ExecutionPlan planUpdateDataset({
    required DatasetUpdateSpec spec,
    required bool isZh,
  }) =>
      repository.planUpdateDataset(spec: spec, isZh: isZh);

  Future<void> executeUpdateDataset(DatasetUpdateSpec spec) => _runBusy(() async {
        await repository.executeUpdateDataset(spec);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planUnlockDataset({
    required String datasetId,
    required bool isPassphrase,
    required bool recursive,
    required bool isZh,
  }) =>
      repository.planUnlockDataset(
        datasetId: datasetId,
        isPassphrase: isPassphrase,
        recursive: recursive,
        isZh: isZh,
      );

  Future<void> executeUnlockDataset({
    required String datasetId,
    String? passphrase,
    String? hexKey,
    bool recursive = true,
  }) =>
      _runBusy(() async {
        await repository.executeUnlockDataset(
          datasetId: datasetId,
          passphrase: passphrase,
          hexKey: hexKey,
          recursive: recursive,
        );
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planLockDataset({
    required String datasetId,
    bool forceUnmount = false,
    required bool isZh,
  }) =>
      repository.planLockDataset(
        datasetId: datasetId,
        forceUnmount: forceUnmount,
        isZh: isZh,
      );

  Future<void> executeLockDataset({
    required String datasetId,
    bool forceUnmount = false,
  }) =>
      _runBusy(() async {
        await repository.executeLockDataset(
          datasetId: datasetId,
          forceUnmount: forceUnmount,
        );
        await dashboardViewModel.refresh();
      });

  // --- Services Actions ---

  ExecutionPlan planToggleService({
    required ServiceStatusDto service,
    required bool start,
    required bool isZh,
  }) =>
      repository.planToggleService(service: service, start: start, isZh: isZh);

  Future<void> executeToggleService({
    required String serviceName,
    required bool start,
  }) =>
      _runBusy(() async {
        await repository.executeToggleService(
          serviceName: serviceName,
          start: start,
        );
        await loadServices(force: true);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planRestartService({
    required ServiceStatusDto service,
    required bool isZh,
  }) =>
      repository.planRestartService(service: service, isZh: isZh);

  Future<void> executeRestartService(String serviceName) => _runBusy(() async {
        await repository.executeRestartService(serviceName);
        await loadServices(force: true);
      });

  Future<void> executeSetServiceAutostart({
    required ServiceStatusDto service,
    required bool enable,
  }) =>
      _runBusy(() async {
        await repository.executeSetServiceAutostart(
          service: service,
          enable: enable,
        );
        await loadServices(force: true);
      });

  ExecutionPlan planUpdateUpsConfig({
    required Map<String, dynamic> payload,
    required bool enableAndStartService,
    required bool isZh,
  }) =>
      repository.planUpdateUpsConfig(
        payload: payload,
        enableAndStartService: enableAndStartService,
        isZh: isZh,
      );

  Future<void> executeUpdateUpsConfig({
    required Map<String, dynamic> payload,
    required bool enableAndStartService,
  }) =>
      _runBusy(() async {
        ServiceStatusDto? upsSvc;
        for (final s in _services) {
          if (s.service == 'ups') {
            upsSvc = s;
            break;
          }
        }
        await repository.executeUpdateUpsConfig(
          payload: payload,
          enableAndStartService: enableAndStartService,
          upsService: upsSvc,
        );
        await loadServices(force: true);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planUpdateSshConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateSshConfig(
        payload: payload,
        adminHasSshKey: currentAdminUser?.hasSshPubKey ?? false,
        isZh: isZh,
      );

  Future<void> executeUpdateSshConfig(Map<String, dynamic> payload) =>
      _runBusy(() async {
        await repository.executeUpdateSshConfig(payload);
        await loadServices(force: true);
        await dashboardViewModel.refresh();
      });

  bool get supportsSmbMinimumProtocol =>
      repository.nasRepository.capabilities.supportsSmbMinimumProtocol ||
      _smbConfig.usesMinimumProtocol;

  Map<String, dynamic> buildSmbUpdatePayload({
    required String netbiosName,
    required String workgroup,
    required String description,
    required bool appleExtensions,
    required bool multichannel,
    required String minimumProtocol,
  }) =>
      repository.buildSmbUpdatePayload(
        netbiosName: netbiosName,
        workgroup: workgroup,
        description: description,
        appleExtensions: appleExtensions,
        multichannel: multichannel,
        minimumProtocol: minimumProtocol,
      );

  ExecutionPlan planUpdateSmbGlobalConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateSmbGlobalConfig(payload: payload, isZh: isZh);

  Future<void> executeUpdateSmbGlobalConfig(Map<String, dynamic> payload) =>
      _runBusy(() async {
        await repository.executeUpdateSmbGlobalConfig(payload);
        await loadServices(force: true);
      });

  ExecutionPlan planUpdateNfsGlobalConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateNfsGlobalConfig(payload: payload, isZh: isZh);

  Future<void> executeUpdateNfsGlobalConfig(Map<String, dynamic> payload) =>
      _runBusy(() async {
        await repository.executeUpdateNfsGlobalConfig(payload);
        await loadServices(force: true);
      });

  ExecutionPlan planUpdateFtpGlobalConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateFtpGlobalConfig(payload: payload, isZh: isZh);

  Future<void> executeUpdateFtpGlobalConfig(Map<String, dynamic> payload) =>
      _runBusy(() async {
        await repository.executeUpdateFtpGlobalConfig(payload);
        await loadServices(force: true);
      });

  // --- Security (2FA) Actions ---

  ExecutionPlan planRenewUser2faSecret({
    required String username,
    required bool isZh,
  }) =>
      repository.planRenewUser2faSecret(username: username, isZh: isZh);

  Future<TwoFactorSecretDto> executeRenewUser2faSecret(String username) =>
      _runBusy(() async {
        final host = dashboardViewModel.snapshot?.systemInfo.hostname ?? 'truenas';
        final secret = await repository.executeRenewUser2faSecret(
          username: username,
          hostname: host,
        );
        await dashboardViewModel.refresh();
        return secret;
      });

  ExecutionPlan planUnsetUser2faSecret({
    required String username,
    required bool isZh,
  }) =>
      repository.planUnsetUser2faSecret(username: username, isZh: isZh);

  Future<void> executeUnsetUser2faSecret(String username) => _runBusy(() async {
        await repository.executeUnsetUser2faSecret(username);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planUpdateGlobal2fa({
    required bool enabled,
    required int window,
    required bool sshEnabled,
    required bool isZh,
  }) =>
      repository.planUpdateGlobal2fa(
        enabled: enabled,
        window: window,
        sshEnabled: sshEnabled,
        isZh: isZh,
      );

  Future<void> executeUpdateGlobal2fa({
    required bool enabled,
    required int window,
    required bool sshEnabled,
  }) =>
      _runBusy(() async {
        await repository.executeUpdateGlobal2fa(
          enabled: enabled,
          window: window,
          sshEnabled: sshEnabled,
        );
        await loadSecurity(force: true);
        await dashboardViewModel.refresh();
      });

  // --- General System, NTP & API Key Actions ---

  ExecutionPlan planUpdateSystemGeneral({
    required Map<String, dynamic> payload,
    required bool portsChanged,
    required bool isZh,
  }) =>
      repository.planUpdateSystemGeneral(
        payload: payload,
        portsChanged: portsChanged,
        isZh: isZh,
      );

  Future<void> executeUpdateSystemGeneral(Map<String, dynamic> payload) =>
      _runBusy(() async {
        await repository.executeUpdateSystemGeneral(payload);
        await loadGeneralAndKeys(force: true);
        await dashboardViewModel.refresh();
      });

  Future<void> executeRestartWebUi() => _runBusy(repository.executeRestartWebUi);

  ExecutionPlan planSaveNtpServer({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveNtpServer(
        existingId: existingId,
        payload: payload,
        isZh: isZh,
      );

  Future<void> executeSaveNtpServer({
    int? existingId,
    required Map<String, dynamic> payload,
  }) =>
      _runBusy(() async {
        await repository.executeSaveNtpServer(
          existingId: existingId,
          payload: payload,
        );
        await loadGeneralAndKeys(force: true);
      });

  ExecutionPlan planDeleteNtpServer({
    required NtpServerDto server,
    required bool isZh,
  }) =>
      repository.planDeleteNtpServer(server: server, isZh: isZh);

  Future<void> executeDeleteNtpServer(int id) => _runBusy(() async {
        await repository.executeDeleteNtpServer(id);
        await loadGeneralAndKeys(force: true);
      });

  ExecutionPlan planCreateApiKey({
    required String name,
    required String username,
    required bool isZh,
  }) =>
      repository.planCreateApiKey(name: name, username: username, isZh: isZh);

  Future<CreatedApiKeyResult> executeCreateApiKey({
    required String name,
    required String username,
  }) =>
      _runBusy(() async {
        final created = await repository.executeCreateApiKey(
          name: name,
          username: username,
        );
        await loadGeneralAndKeys(force: true);
        return created;
      });

  ExecutionPlan planDeleteApiKey({
    required ApiKeyDto key,
    required bool isZh,
  }) =>
      repository.planDeleteApiKey(key: key, isZh: isZh);

  Future<void> executeDeleteApiKey(int keyId) => _runBusy(() async {
        await repository.executeDeleteApiKey(keyId);
        await loadGeneralAndKeys(force: true);
      });

  // --- TLS Certificates & ACME DNS Authenticators ---

  ExecutionPlan planCreateSelfSignedCertificate({
    required String name,
    required String commonName,
    required List<String> sanList,
    int lifetimeDays = 825,
    bool setAsActiveWebUiCert = false,
    required bool isZh,
  }) =>
      repository.planCreateSelfSignedCertificate(
        name: name,
        commonName: commonName,
        sanList: sanList,
        lifetimeDays: lifetimeDays,
        setAsActiveWebUiCert: setAsActiveWebUiCert,
        isZh: isZh,
      );

  Future<void> executeCreateSelfSignedCertificate({
    required String name,
    required String commonName,
    required List<String> sanList,
    int lifetimeDays = 825,
    bool setAsActiveWebUiCert = false,
  }) =>
      _runBusy(() async {
        await repository.executeCreateSelfSignedCertificate(
          name: name,
          commonName: commonName,
          sanList: sanList,
          lifetimeDays: lifetimeDays,
          setAsActiveWebUiCert: setAsActiveWebUiCert,
        );
        await loadSecurity(force: true);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planSwitchWebUiCertificate({
    required TlsCertificateDto cert,
    required bool isZh,
  }) =>
      repository.planSwitchWebUiCertificate(cert: cert, isZh: isZh);

  Future<void> executeSwitchWebUiCertificate(int certId) => _runBusy(() async {
        await repository.executeSwitchWebUiCertificate(certId);
        await loadSecurity(force: true);
        await dashboardViewModel.refresh();
      });

  ExecutionPlan planDeleteCertificate({
    required TlsCertificateDto cert,
    required bool isZh,
  }) =>
      repository.planDeleteCertificate(cert: cert, isZh: isZh);

  Future<void> executeDeleteCertificate(int certId) => _runBusy(() async {
        await repository.executeDeleteCertificate(
          certId: certId,
          activeUiCertificateId: activeUiCertificateId,
        );
        await loadSecurity(force: true);
      });

  ExecutionPlan planSaveAcmeAuthenticator({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveAcmeAuthenticator(
        existingId: existingId,
        payload: payload,
        isZh: isZh,
      );

  Future<void> executeSaveAcmeAuthenticator({
    int? existingId,
    required Map<String, dynamic> payload,
  }) =>
      _runBusy(() async {
        await repository.executeSaveAcmeAuthenticator(
          existingId: existingId,
          payload: payload,
        );
        await loadSecurity(force: true);
      });

  ExecutionPlan planDeleteAcmeAuthenticator({
    required AcmeDnsAuthenticatorDto auth,
    required bool isZh,
  }) =>
      repository.planDeleteAcmeAuthenticator(auth: auth, isZh: isZh);

  Future<void> executeDeleteAcmeAuthenticator(int id) => _runBusy(() async {
        await repository.executeDeleteAcmeAuthenticator(id);
        await loadSecurity(force: true);
      });
}
