import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

part 'system_ops_view_model_actions.dart';

/// Lazy-loaded ViewModel for Daily Operations (Notifications, Services,
/// Storage Maintenance, 2FA, General System, NTP & API Keys).
///
/// Decoupled from [DashboardViewModel] so initial overview boot stays fast and
/// each ops tab loads its configuration on demand.
abstract class _SystemOpsViewModelBase extends ChangeNotifier {
  _SystemOpsViewModelBase({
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
  bool get hasLoadedGeneral => _generalLoaded;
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
        repository
            .fetchSystemGeneralConfig()
            .catchError((_) => const SystemGeneralConfigDto()),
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

}

class SystemOpsViewModel extends _SystemOpsViewModelBase
    with
        _SystemOpsViewModelActions {
  SystemOpsViewModel({
    required super.repository,
    required super.dashboardViewModel,
  });
}
