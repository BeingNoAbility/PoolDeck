import 'dart:developer' as developer;

import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

/// Lazy-loaded ViewModel for Daily Operations (Notifications, Services,
/// Storage Maintenance, 2FA, General System, NTP, API Keys & TLS/ACME).
class SystemOpsViewModel extends SessionScopedViewModel {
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

  // --- Getters ---
  bool get isReadOnlySession => repository.isReadOnlySession;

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
  bool get hasLoadedGeneral => _generalLoaded;
  String? get generalError => _generalError;
  SystemGeneralConfigDto get generalConfig => _generalConfig;
  Map<String, String> get timezoneChoices => _timezoneChoices;
  List<NtpServerDto> get ntpServers => _ntpServers;
  List<ApiKeyDto> get apiKeys => _apiKeys;

  bool get supportsSmbMinimumProtocol =>
      repository.sessionRepository.capabilities.supportsSmbMinimumProtocol ||
      _smbConfig.usesMinimumProtocol;

  ServiceStatusDto? get upsService {
    for (final s in _services) {
      if (s.service == 'ups') return s;
    }
    return null;
  }

  NasUserDto? get currentAdminUser {
    final snap = dashboardViewModel.snapshot;
    final uname = repository.currentUsername;
    if (snap == null || uname == null) return null;
    for (final u in snap.localUsers) {
      if (u.username == uname) return u;
    }
    return null;
  }

  int? get activeSessionApiKeyId {
    final key = repository.activeSessionApiKey;
    if (key == null || !key.contains('-')) return null;
    return int.tryParse(key.split('-').first);
  }

  @override
  void onClearState() {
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
  }

  Future<T> executeOperation<T>(
    NasOperation<T> operation, {
    bool reloadNotifications = false,
    bool reloadServices = false,
    bool reloadSecurity = false,
    bool reloadGeneral = false,
    bool refreshDashboard = false,
  }) =>
      executeNasOperation<T>(
        operation,
        dispatch: repository.runOperation,
        reload: () async {
          if (reloadNotifications) await loadNotifications(force: true);
          if (reloadServices) await loadServices(force: true);
          if (reloadSecurity) await loadSecurity(force: true);
          if (reloadGeneral) await loadGeneralAndKeys(force: true);
          if (refreshDashboard) await dashboardViewModel.refresh();
        },
      );

  Future<void> setServiceAutostart({
    required ServiceStatusDto service,
    required bool enable,
  }) =>
      runBusy(() async {
        await repository.setServiceAutostart(service: service, enable: enable);
        await loadServices(force: true);
      });

  Future<void> restartWebUi() => runBusy(repository.security.restartWebUi);

  Future<({List<String> compressions, List<String> recordSizes})>
      fetchDatasetChoices() => repository.fetchDatasetChoices();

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

  // --- Lazy Loaders ---

  Future<void> loadNotifications({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingNotifications || (_notificationsLoaded && !force)) return;
    final gen = sessionGeneration;
    _loadingNotifications = true;
    _notificationsError = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchMailConfig().catchError((_) => const MailConfigDto()),
        repository.fetchAlertServices().catchError((_) => const <AlertServiceDto>[]),
        repository.fetchAlertClasses().catchError((_) => const AlertClassConfigDto()),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _mailConfig = results[0] as MailConfigDto;
      _alertServices = results[1] as List<AlertServiceDto>;
      _alertClasses = results[2] as AlertClassConfigDto;
      _notificationsLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _notificationsError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingNotifications = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> loadServices({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingServices || (_servicesLoaded && !force)) return;
    final gen = sessionGeneration;
    _loadingServices = true;
    _servicesError = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchServices(),
        repository.fetchUpsConfig().catchError((_) => const UpsStatusDto(configured: false)),
        repository.fetchSshConfig().catchError((_) => const SshConfigDto()),
        repository.fetchSmbGlobalConfig().catchError((_) => const SmbGlobalConfigDto()),
        repository.fetchNfsGlobalConfig().catchError((_) => const NfsGlobalConfigDto()),
        repository.fetchFtpGlobalConfig().catchError((_) => const FtpGlobalConfigDto()),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _services = results[0] as List<ServiceStatusDto>;
      _upsConfig = results[1] as UpsStatusDto;
      _sshConfig = results[2] as SshConfigDto;
      _smbConfig = results[3] as SmbGlobalConfigDto;
      _nfsConfig = results[4] as NfsGlobalConfigDto;
      _ftpConfig = results[5] as FtpGlobalConfigDto;
      _servicesLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _servicesError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingServices = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> ensureUpsChoicesLoaded() async {
    if (_upsDrivers.isNotEmpty) return;
    final gen = sessionGeneration;
    try {
      final res = await Future.wait<dynamic>([
        repository.fetchUpsDriverChoices(),
        repository.fetchUpsPortChoices(),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _upsDrivers = res[0] as Map<String, String>;
      _upsPorts = res[1] as List<String>;
      safeNotifyListeners();
    } catch (_) {
      // Keep safe defaults.
    }
  }

  Future<void> loadSecurity({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingSecurity || (_securityLoaded && !force)) return;
    final gen = sessionGeneration;
    _loadingSecurity = true;
    _securityError = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.security.fetchTwoFactorConfig(),
        repository.security
            .fetchCertificates()
            .catchError((_) => const <TlsCertificateDto>[]),
        repository.security
            .fetchAcmeAuthenticators()
            .catchError((_) => const <AcmeDnsAuthenticatorDto>[]),
        repository.security
            .fetchAcmeServerChoices()
            .catchError((_) => const <String, String>{}),
        repository.security
            .fetchSystemGeneralConfig()
            .catchError((_) => _generalConfig),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _twoFactorConfig = results[0] as TwoFactorConfigDto;
      _certificates = results[1] as List<TlsCertificateDto>;
      _acmeAuthenticators = results[2] as List<AcmeDnsAuthenticatorDto>;
      _acmeServerChoices = results[3] as Map<String, String>;
      _generalConfig = results[4] as SystemGeneralConfigDto;
      _securityLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _securityError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingSecurity = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> loadGeneralAndKeys({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingGeneral || (_generalLoaded && !force)) return;
    final gen = sessionGeneration;
    _loadingGeneral = true;
    _generalError = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.security
            .fetchSystemGeneralConfig()
            .catchError((_) => const SystemGeneralConfigDto()),
        repository.security
            .fetchNtpServers()
            .catchError((_) => const <NtpServerDto>[]),
        repository.security
            .fetchApiKeys()
            .catchError((_) => const <ApiKeyDto>[]),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _generalConfig = results[0] as SystemGeneralConfigDto;
      _ntpServers = results[1] as List<NtpServerDto>;
      _apiKeys = results[2] as List<ApiKeyDto>;
      _generalLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _generalError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingGeneral = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> ensureTimezoneChoicesLoaded() async {
    if (_timezoneChoices.isNotEmpty) return;
    final gen = sessionGeneration;
    try {
      final choices = await repository.security.fetchTimezoneChoices();
      if (!isCurrentGeneration(gen)) return;
      _timezoneChoices = choices;
      safeNotifyListeners();
    } catch (e) {
      developer.log(
        'Failed to load timezone choices.',
        name: 'pooldeck.system_ops_vm',
        error: e,
      );
    }
  }
}
