import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

/// Lazy-loaded ViewModel for Daily Operations (Notifications, Services,
/// Storage Maintenance, 2FA, General System, NTP & API Keys).
///
/// Decoupled from [DashboardViewModel] so initial overview boot stays fast and
/// each ops tab loads its configuration on demand.
class SystemOpsViewModel extends ChangeNotifier {
  SystemOpsViewModel({
    required this.repository,
    required this.dashboardViewModel,
  });

  final SystemOpsRepository repository;
  final DashboardViewModel dashboardViewModel;

  // --- Notifications & Alerts ---
  bool _loadingNotifications = false;
  bool _notificationsLoaded = false;
  String? _notificationsError;
  MailConfigDto _mailConfig = const MailConfigDto();
  List<AlertServiceDto> _alertServices = const [];
  AlertClassConfigDto _alertClasses = const AlertClassConfigDto();

  // --- Services & Core Configs ---
  bool _loadingServices = false;
  bool _servicesLoaded = false;
  String? _servicesError;
  List<ServiceStatusDto> _services = const [];
  UpsStatusDto _upsConfig = const UpsStatusDto(configured: false);
  SshConfigDto _sshConfig = const SshConfigDto();
  SmbGlobalConfigDto _smbConfig = const SmbGlobalConfigDto();
  NfsGlobalConfigDto _nfsConfig = const NfsGlobalConfigDto();
  FtpGlobalConfigDto _ftpConfig = const FtpGlobalConfigDto();
  Map<String, String> _upsDrivers = const {};
  List<String> _upsPorts = const ['auto'];

  // --- Security (2FA), General System, NTP & API Keys ---
  bool _loadingSecurity = false;
  bool _securityLoaded = false;
  String? _securityError;
  TwoFactorConfigDto _twoFactorConfig = const TwoFactorConfigDto();
  List<TlsCertificateDto> _certificates = const [];
  List<AcmeDnsAuthenticatorDto> _acmeAuthenticators = const [];
  Map<String, String> _acmeServerChoices = const {};

  bool _loadingGeneral = false;
  bool _generalLoaded = false;
  String? _generalError;
  SystemGeneralConfigDto _generalConfig = const SystemGeneralConfigDto();
  Map<String, String> _timezoneChoices = const {};
  List<NtpServerDto> _ntpServers = const [];
  List<ApiKeyDto> _apiKeys = const [];

  bool _busy = false;
  bool _disposed = false;
  String? _lastActionError;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  // --- Getters ---
  bool get isReadOnlySession => repository.isReadOnlySession;
  bool get isBusy => _busy;
  String? get lastActionError => _lastActionError;

  bool get loadingNotifications => _loadingNotifications;
  bool get notificationsLoaded => _notificationsLoaded;
  String? get notificationsError => _notificationsError;
  MailConfigDto get mailConfig => _mailConfig;
  List<AlertServiceDto> get alertServices => _alertServices;
  AlertClassConfigDto get alertClasses => _alertClasses;

  bool get loadingServices => _loadingServices;
  bool get servicesLoaded => _servicesLoaded;
  String? get servicesError => _servicesError;
  List<ServiceStatusDto> get services => _services;
  UpsStatusDto get upsConfig => _upsConfig;
  SshConfigDto get sshConfig => _sshConfig;
  SmbGlobalConfigDto get smbConfig => _smbConfig;
  NfsGlobalConfigDto get nfsConfig => _nfsConfig;
  FtpGlobalConfigDto get ftpConfig => _ftpConfig;
  Map<String, String> get upsDrivers => _upsDrivers;
  List<String> get upsPorts => _upsPorts;

  bool get loadingSecurity => _loadingSecurity;
  bool get securityLoaded => _securityLoaded;
  String? get securityError => _securityError;
  TwoFactorConfigDto get twoFactorConfig => _twoFactorConfig;
  List<TlsCertificateDto> get certificates => _certificates;
  List<AcmeDnsAuthenticatorDto> get acmeAuthenticators => _acmeAuthenticators;
  Map<String, String> get acmeServerChoices => _acmeServerChoices;
  int? get activeUiCertificateId => _generalConfig.uiCertificateId;

  bool get loadingGeneral => _loadingGeneral;
  bool get generalLoaded => _generalLoaded;
  String? get generalError => _generalError;
  SystemGeneralConfigDto get generalConfig => _generalConfig;
  Map<String, String> get timezoneChoices => _timezoneChoices;
  List<NtpServerDto> get ntpServers => _ntpServers;
  List<ApiKeyDto> get apiKeys => _apiKeys;

  /// Resolves the currently logged-in administrator's full [NasUserDto] from
  /// the active dashboard snapshot (giving email, SSH public key, and 2FA state).
  NasUserDto? get currentAdminUser {
    final snap = dashboardViewModel.snapshot;
    final uname = repository.currentUsername;
    if (snap == null || uname == null) return null;
    for (final u in snap.localUsers) {
      if (u.username == uname) return u;
    }
    return null;
  }

  /// Extracts the active session API Key's integer prefix ID if authenticated
  /// with a TrueNAS `id-secret` API key, preventing accidental self-revocation.
  int? get activeSessionApiKeyId {
    final key = repository.activeSessionApiKey;
    if (key == null || !key.contains('-')) return null;
    return int.tryParse(key.split('-').first);
  }

  int _sessionGeneration = 0;

  /// Refreshes read-only lock state in UI without wiping cached server data.
  void notifySessionChanged() => notifyListeners();

  void clear() {
    _sessionGeneration++;
    _busy = false;
    _loadingNotifications = false;
    _loadingServices = false;
    _loadingSecurity = false;
    _loadingGeneral = false;
    _notificationsLoaded = false;
    _servicesLoaded = false;
    _securityLoaded = false;
    _generalLoaded = false;
    _notificationsError = null;
    _servicesError = null;
    _securityError = null;
    _generalError = null;
    _lastActionError = null;
    _mailConfig = const MailConfigDto();
    _alertServices = const [];
    _alertClasses = const AlertClassConfigDto();
    _services = const [];
    _upsConfig = const UpsStatusDto(configured: false);
    _sshConfig = const SshConfigDto();
    _smbConfig = const SmbGlobalConfigDto();
    _nfsConfig = const NfsGlobalConfigDto();
    _ftpConfig = const FtpGlobalConfigDto();
    _upsDrivers = const {};
    _upsPorts = const ['auto'];
    _twoFactorConfig = const TwoFactorConfigDto();
    _certificates = const [];
    _acmeAuthenticators = const [];
    _acmeServerChoices = const {};
    _generalConfig = const SystemGeneralConfigDto();
    _timezoneChoices = const {};
    _ntpServers = const [];
    _apiKeys = const [];
    _safeNotify();
  }

  Future<void> loadNotifications({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingNotifications || (_notificationsLoaded && !force)) return;
    final gen = _sessionGeneration;
    _loadingNotifications = true;
    _notificationsError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchMailConfig().catchError((_) => const MailConfigDto()),
        repository.fetchAlertServices().catchError((_) => const <AlertServiceDto>[]),
        repository.fetchAlertClasses().catchError((_) => const AlertClassConfigDto()),
      ]);
      if (gen != _sessionGeneration) return;
      _mailConfig = results[0] as MailConfigDto;
      _alertServices = results[1] as List<AlertServiceDto>;
      _alertClasses = results[2] as AlertClassConfigDto;
      _notificationsLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration) return;
      _notificationsError = e.toString();
    } finally {
      if (gen == _sessionGeneration) {
        _loadingNotifications = false;
        _safeNotify();
      }
    }
  }

  Future<void> loadServices({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingServices || (_servicesLoaded && !force)) return;
    final gen = _sessionGeneration;
    _loadingServices = true;
    _servicesError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchServices(),
        repository.fetchUpsConfig().catchError((_) => const UpsStatusDto(configured: false)),
        repository.fetchSshConfig().catchError((_) => const SshConfigDto()),
        repository.fetchSmbGlobalConfig().catchError((_) => const SmbGlobalConfigDto()),
        repository.fetchNfsGlobalConfig().catchError((_) => const NfsGlobalConfigDto()),
        repository.fetchFtpGlobalConfig().catchError((_) => const FtpGlobalConfigDto()),
      ]);
      if (gen != _sessionGeneration || _disposed) return;
      _services = results[0] as List<ServiceStatusDto>;
      _upsConfig = results[1] as UpsStatusDto;
      _sshConfig = results[2] as SshConfigDto;
      _smbConfig = results[3] as SmbGlobalConfigDto;
      _nfsConfig = results[4] as NfsGlobalConfigDto;
      _ftpConfig = results[5] as FtpGlobalConfigDto;
      _servicesLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration || _disposed) return;
      _servicesError = e.toString();
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _loadingServices = false;
        _safeNotify();
      }
    }
  }

  Future<void> ensureUpsChoicesLoaded() async {
    if (_upsDrivers.isNotEmpty) return;
    final gen = _sessionGeneration;
    try {
      final res = await Future.wait<dynamic>([
        repository.fetchUpsDriverChoices(),
        repository.fetchUpsPortChoices(),
      ]);
      if (gen != _sessionGeneration || _disposed) return;
      _upsDrivers = res[0] as Map<String, String>;
      _upsPorts = res[1] as List<String>;
      _safeNotify();
    } catch (_) {
      // Keep safe defaults.
    }
  }

  Future<void> loadSecurity({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingSecurity || (_securityLoaded && !force)) return;
    final gen = _sessionGeneration;
    _loadingSecurity = true;
    _securityError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchTwoFactorConfig(),
        repository
            .fetchCertificates()
            .catchError((_) => const <TlsCertificateDto>[]),
        repository
            .fetchAcmeAuthenticators()
            .catchError((_) => const <AcmeDnsAuthenticatorDto>[]),
        repository
            .fetchAcmeServerChoices()
            .catchError((_) => const <String, String>{}),
        repository
            .fetchSystemGeneralConfig()
            .catchError((_) => _generalConfig),
      ]);
      if (gen != _sessionGeneration || _disposed) return;
      _twoFactorConfig = results[0] as TwoFactorConfigDto;
      _certificates = results[1] as List<TlsCertificateDto>;
      _acmeAuthenticators = results[2] as List<AcmeDnsAuthenticatorDto>;
      _acmeServerChoices = results[3] as Map<String, String>;
      _generalConfig = results[4] as SystemGeneralConfigDto;
      _securityLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration || _disposed) return;
      _securityError = e.toString();
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _loadingSecurity = false;
        _safeNotify();
      }
    }
  }

  Future<void> loadGeneralAndKeys({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingGeneral || (_generalLoaded && !force)) return;
    final gen = _sessionGeneration;
    _loadingGeneral = true;
    _generalError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchSystemGeneralConfig(),
        repository.fetchNtpServers().catchError((_) => const <NtpServerDto>[]),
        repository.fetchApiKeys().catchError((_) => const <ApiKeyDto>[]),
      ]);
      if (gen != _sessionGeneration) return;
      _generalConfig = results[0] as SystemGeneralConfigDto;
      _ntpServers = results[1] as List<NtpServerDto>;
      _apiKeys = results[2] as List<ApiKeyDto>;
      _generalLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration) return;
      _generalError = e.toString();
    } finally {
      if (gen == _sessionGeneration) {
        _loadingGeneral = false;
        _safeNotify();
      }
    }
  }

  Future<void> ensureTimezoneChoicesLoaded() async {
    if (_timezoneChoices.isNotEmpty) return;
    try {
      _timezoneChoices = await repository.fetchTimezoneChoices();
      _safeNotify();
    } catch (_) {}
  }

  Future<T> _runBusy<T>(Future<T> Function() fn) async {
    _busy = true;
    _lastActionError = null;
    _safeNotify();
    try {
      return await fn();
    } catch (e) {
      _lastActionError = e.toString();
      rethrow;
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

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
