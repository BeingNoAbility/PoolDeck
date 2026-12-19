import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/ui/shared_view_models/connection_profile_helper.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

export 'package:pooldeck/ui/shared_view_models/connection_profile_helper.dart'
    show
        PendingCertificateChallenge,
        ProfileCredentialEditAction,
        SessionPhase;

/// Manages server profile persistence, mDNS discovery, TOFU TLS challenges,
/// Demo Sandbox lifecycle, and active session connection state.
class ConnectionViewModel extends ChangeNotifier with SafeChangeNotifier {
  ConnectionViewModel({
    required this.repository,
    required this.vaultService,
    required this.discoveryService,
    this.onProfileDeleted,
  }) {
    _rpcStateSub = repository.rpcClient.stateStream.listen(_onRpcStateChanged);
  }

  final SessionRepository repository;
  final SecureVaultService vaultService;
  final LanDiscoveryService discoveryService;
  final Future<void> Function(String profileId)? onProfileDeleted;

  final DemoSandboxHandle _demoSandbox = DemoSandboxHandle();
  StreamSubscription<List<DiscoveredNas>>? _scanSub;
  StreamSubscription<RpcConnectionState>? _rpcStateSub;
  Timer? _reconnectTimer;
  NasServerProfile? _lastAutoReconnectProfile;
  bool _lastAutoReconnectReadOnly = false;
  // Strictly volatile RAM-only credentials for the CURRENT active session
  // (enables silent Android background→resume & "Retry Now" recovery for
  // session-only password or session-only API key sessions without touching disk).
  // NEVER persisted to storage; wiped immediately on disconnect/dispose.
  String? _volatileSessionUsername;
  String? _volatileSessionPassword;
  String? _volatileSessionApiKey;
  // Short-lived TrueNAS 27.0+ `auth.login_ex` reconnect token (RAM-only,
  // cleared on logout/disconnect; rotated on every successful reconnect).
  String? _volatileReconnectToken;
  bool _hasEstablishedSession = false;
  bool _launchAutoReconnectConsumed = false;
  bool _isReconnecting = false;
  bool _reconnectInFlight = false;
  int _reconnectAttempt = 0;

  void _clearVolatileCredentials() {
    _volatileSessionUsername = null;
    _volatileSessionPassword = null;
    _volatileSessionApiKey = null;
    _volatileReconnectToken = null;
  }

  bool get isReconnecting => _isReconnecting;
  bool get isLaunchAutoReconnectConsumed => _launchAutoReconnectConsumed;

  /// Atomically consumes the one-shot cold-launch auto-reconnect slot so it
  /// runs at most once per app lifecycle and never after manual disconnect.
  bool tryConsumeLaunchAutoReconnect() {
    if (_launchAutoReconnectConsumed) return false;
    _launchAutoReconnectConsumed = true;
    return true;
  }
  int get reconnectAttempt => _reconnectAttempt;
  bool get isServerDowngradedReadOnly => repository.isServerDowngradedReadOnly;
  bool get hasVolatileReconnectToken =>
      _volatileReconnectToken != null && _volatileReconnectToken!.isNotEmpty;
  bool get hasVolatilePasswordSession =>
      _volatileSessionUsername != null &&
      _volatileSessionUsername!.isNotEmpty &&
      _volatileSessionPassword != null &&
      _volatileSessionPassword!.isNotEmpty;
  bool get hasVolatileApiKeySession =>
      _volatileSessionApiKey != null && _volatileSessionApiKey!.isNotEmpty;

  /// True when an interrupted real-NAS session has either a persisted keychain
  /// credential (API key or password) or volatile RAM-only credentials to recover.
  bool get canAutoReconnect {
    final profile = _lastAutoReconnectProfile;
    if (profile == null || profile.isDemo) return false;
    if (hasVolatileReconnectToken ||
        hasVolatilePasswordSession ||
        hasVolatileApiKeySession) {
      return true;
    }
    return hasStoredCredential(profile.id);
  }

  SessionPhase get sessionPhase {
    if (repository.isConnected) return SessionPhase.connected;
    if (_hasEstablishedSession) {
      if (_pendingCertChallenge != null) {
        return SessionPhase.reconnectingNeedsTofu;
      }
      if (_isReconnecting) return SessionPhase.reconnecting;
      return SessionPhase.disconnected;
    }
    if (_isConnecting) return SessionPhase.connecting;
    return SessionPhase.unauthenticated;
  }

  /// True whenever the user has an established session (connected OR recovering
  /// from a transient network drop). GoRouter ONLY redirects to `/onboarding`
  /// when [hasActiveSession] is false (explicit logout / initial launch).
  bool get hasActiveSession =>
      sessionPhase == SessionPhase.connected ||
      sessionPhase == SessionPhase.reconnecting ||
      sessionPhase == SessionPhase.reconnectingNeedsTofu ||
      sessionPhase == SessionPhase.disconnected;

  List<NasServerProfile> _savedProfiles = const [];
  List<NasServerProfile> get savedProfiles => _savedProfiles;
  Set<String> _profilesWithApiKey = const {};
  Set<String> _profilesWithPassword = const {};

  /// Whether a saved profile has a persisted device/user API key in SecureVault.
  bool hasSavedApiKey(String profileId) =>
      _profilesWithApiKey.contains(profileId);

  /// Whether a saved profile has an OS hardware-keychain stored password.
  bool hasSavedPassword(String profileId) =>
      _profilesWithPassword.contains(profileId);

  /// Whether a saved profile can 1-tap connect without prompting for a password.
  bool hasStoredCredential(String profileId) =>
      _profilesWithApiKey.contains(profileId) ||
      _profilesWithPassword.contains(profileId);

  List<DiscoveredNas> _discoveredDevices = const [];
  List<DiscoveredNas> get discoveredDevices => _discoveredDevices;

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

  bool _isConnecting = false;
  bool get isConnecting => _isConnecting;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  PendingCertificateChallenge? _pendingCertChallenge;
  PendingCertificateChallenge? get pendingCertChallenge =>
      _pendingCertChallenge;

  /// Non-null username when TrueNAS returned `OTP_REQUIRED` for a 2FA account.
  String? _pendingTwoFactorUsername;
  String? get pendingTwoFactorUsername => _pendingTwoFactorUsername;
  bool get pendingTwoFactorChallenge => _pendingTwoFactorUsername != null;

  bool get isConnected => repository.isConnected;
  NasServerProfile? get activeProfile => repository.activeProfile;
  ResolvedEndpoint? get activeEndpoint => repository.activeEndpoint;
  SessionAccessMode get accessMode => repository.accessMode;
  bool get isReadOnlySession => repository.isReadOnlySession;
  bool get canUnlockFullAdmin => repository.canUnlockFullAdmin;

  // Retained transiently only while waiting for TOFU / 2FA dialog approval.
  NasServerProfile? _retryProfile;
  String? _retryUsername;
  String? _retryPassword;
  String? _retryApiKey;
  bool _retryReadOnlyMode = false;
  CredentialPersistenceMode? _retryCredentialMode;

  Future<void> initialize() async {
    try {
      await _reloadSavedProfiles();
    } catch (_) {
      // Preserve onboarding usability if OS Keychain throws during startup.
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<void> _reloadSavedProfiles() async {
    final profiles = await vaultService.loadProfiles();
    final withKey = <String>{};
    final withPwd = <String>{};
    for (final p in profiles) {
      final k = await vaultService.getApiKey(p.id);
      if (k != null && k.isNotEmpty) withKey.add(p.id);
      final pwd = await vaultService.getSavedPassword(p.id);
      if (pwd != null && pwd.isNotEmpty) withPwd.add(p.id);
    }
    _savedProfiles = profiles;
    _profilesWithApiKey = withKey;
    _profilesWithPassword = withPwd;
  }

  void startLanScan() {
    _scanSub?.cancel();
    _isScanning = true;
    _discoveredDevices = const [];
    notifyListeners();

    _scanSub = discoveryService.scan().listen(
      (devices) {
        _discoveredDevices = devices;
        notifyListeners();
      },
      onError: (_) {
        _isScanning = false;
        notifyListeners();
      },
      onDone: () {
        _isScanning = false;
        notifyListeners();
      },
    );
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  /// Connects to a real TrueNAS 25.10+ server via password (with optional 2FA
  /// OTP token) or API key, honoring the user's explicit [credentialMode].
  Future<bool> connectServer({
    required NasServerProfile profile,
    String? username,
    String? password,
    String? otpToken,
    String? apiKey,
    bool readOnlyMode = false,
    CredentialPersistenceMode? credentialMode,
  }) async {
    _launchAutoReconnectConsumed = true;
    _cancelAutoReconnect();
    _isConnecting = true;
    _errorMessage = null;
    _pendingCertChallenge = null;
    _pendingTwoFactorUsername = null;
    notifyListeners();

    try {
      await repository.connect(
        profile: profile,
        username: username,
        password: password,
        otpToken: otpToken,
        apiKey: apiKey,
        readOnlyMode: readOnlyMode,
        credentialMode: credentialMode,
      );
      _clearRetryCredentials();
      await _reloadSavedProfiles();
      _recordConnectedSessionState(
        username: username,
        password: password,
        apiKey: apiKey,
      );
      _cancelAutoReconnect();
      _isConnecting = false;
      notifyListeners();
      return true;
    } on TwoFactorRequiredException catch (e) {
      _retainRetryCredentials(
        profile,
        username,
        password,
        apiKey,
        readOnlyMode,
        credentialMode,
      );
      _pendingTwoFactorUsername = e.username;
      _isConnecting = false;
      notifyListeners();
      return false;
    } catch (e) {
      final challenge = ConnectionProfileHelper.buildCertChallenge(e, profile);
      if (challenge != null) {
        _retainRetryCredentials(
          profile,
          username,
          password,
          apiKey,
          readOnlyMode,
          credentialMode,
        );
        _pendingCertChallenge = challenge;
      } else {
        _clearRetryCredentials();
        if (!repository.isConnected &&
            _lastAutoReconnectProfile != null &&
            _lastAutoReconnectProfile!.id != profile.id) {
          _hasEstablishedSession = false;
          _lastAutoReconnectProfile = null;
          _clearVolatileCredentials();
        }
        _errorMessage = unwrapPoolDeckErrorMessage(e);
      }
      _isConnecting = false;
      notifyListeners();
      return false;
    }
  }

  void _recordConnectedSessionState({
    String? username,
    String? password,
    String? apiKey,
  }) {
    final active = repository.activeProfile;
    _hasEstablishedSession = true;
    _volatileReconnectToken = repository.activeSession?.reconnectToken;
    if (active != null && !active.isDemo) {
      _lastAutoReconnectProfile = active;
      _lastAutoReconnectReadOnly = repository.isReadOnlySession;
      final hasPersisted = hasStoredCredential(active.id);
      if (!hasPersisted && apiKey != null && apiKey.trim().isNotEmpty) {
        _volatileSessionApiKey = apiKey.trim();
        _volatileSessionUsername = null;
        _volatileSessionPassword = null;
      } else if (!hasPersisted &&
          repository.activeSessionApiKey == null &&
          username != null &&
          username.isNotEmpty &&
          password != null &&
          password.isNotEmpty) {
        _volatileSessionUsername = username;
        _volatileSessionPassword = password;
        _volatileSessionApiKey = null;
      } else {
        _volatileSessionUsername = null;
        _volatileSessionPassword = null;
        _volatileSessionApiKey = null;
      }
    } else {
      _volatileSessionUsername = null;
      _volatileSessionPassword = null;
      _volatileSessionApiKey = null;
    }
  }

  /// Called when the user explicitly approves a TOFU certificate fingerprint.
  Future<bool> acceptPendingCertificateAndRetry() async {
    final challenge = _pendingCertChallenge;
    final profile = _retryProfile;
    if (challenge == null || profile == null) return false;

    if (challenge.isKeychainUnavailable) {
      return acceptPendingCertificateForSessionOnlyAndRetry();
    }

    try {
      await repository.trustCertificateFingerprint(
        wsUri: challenge.wsUri,
        sha256Fingerprint: challenge.certificate.sha256Fingerprint,
      );
    } on VaultUnavailableException catch (e) {
      _pendingCertChallenge = PendingCertificateChallenge(
        certificate: challenge.certificate,
        wsUri: challenge.wsUri,
        isKeychainUnavailable: true,
      );
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
    _pendingCertChallenge = null;
    return connectServer(
      profile: profile,
      username: _retryUsername,
      password: _retryPassword,
      apiKey: _retryApiKey,
      readOnlyMode: _retryReadOnlyMode,
      credentialMode: _retryCredentialMode,
    );
  }

  /// Retries reading the OS Keychain for a pending Keychain-unavailable challenge.
  Future<bool> retryKeychainAndConnect() async {
    final profile = _retryProfile;
    if (profile == null) return false;
    _pendingCertChallenge = null;
    return connectServer(
      profile: profile,
      username: _retryUsername,
      password: _retryPassword,
      apiKey: _retryApiKey,
      readOnlyMode: _retryReadOnlyMode,
      credentialMode: _retryCredentialMode,
    );
  }

  /// Explicitly pins the presented SHA-256 fingerprint strictly in process RAM
  /// (never overwriting OS Keychain, never trusting system CAs) and retries in
  /// strict session-only mode so keyring-less desktops connect cleanly without
  /// minting server-side API keys or failing on Keychain writes.
  Future<bool> acceptPendingCertificateForSessionOnlyAndRetry() async {
    final challenge = _pendingCertChallenge;
    final profile = _retryProfile;
    if (challenge == null ||
        profile == null ||
        challenge.certificate.sha256Fingerprint.trim().isEmpty) {
      if (_pendingCertChallenge != null) {
        _pendingCertChallenge = null;
        notifyListeners();
      }
      return false;
    }
    repository.trustCertificateForSessionOnly(
      wsUri: challenge.wsUri,
      sha256Fingerprint: challenge.certificate.sha256Fingerprint,
    );
    _pendingCertChallenge = null;
    return connectServer(
      profile: profile,
      username: _retryUsername,
      password: _retryPassword,
      apiKey: _retryApiKey,
      readOnlyMode: _retryReadOnlyMode,
      credentialMode: CredentialPersistenceMode.sessionOnly,
    );
  }

  void dismissPendingCertificate() {
    _pendingCertChallenge = null;
    _clearRetryCredentials();
    notifyListeners();
  }

  /// Submits the user-entered 6-digit 2FA OTP code and retries login.
  Future<bool> submitTwoFactorCode(String otpCode) async {
    final profile = _retryProfile;
    if (profile == null) return false;
    _pendingTwoFactorUsername = null;
    return connectServer(
      profile: profile,
      username: _retryUsername,
      password: _retryPassword,
      otpToken: otpCode.trim(),
      apiKey: _retryApiKey,
      readOnlyMode: _retryReadOnlyMode,
      credentialMode: _retryCredentialMode,
    );
  }

  void dismissTwoFactorChallenge() {
    _pendingTwoFactorUsername = null;
    _clearRetryCredentials();
    notifyListeners();
  }

  /// Toggles Read-Only Inspection Mode on/off.
  ///
  /// - Locking to Read-Only: activates client transport whitelist immediately,
  ///   and on TrueNAS 27.0+ also executes `privilege.become_readonly` so the
  ///   server enforces `READONLY_ADMINS` privileges on this WebSocket.
  /// - Unlocking Full Admin: on 25.x flips locally; on 27.0+ where the server
  ///   connection was irreversibly downgraded via `privilege.become_readonly`,
  ///   transparently re-authenticates the WebSocket session to restore Full Admin.
  Future<bool> setClientReadOnly(bool enabled) async {
    if (enabled) {
      repository.setClientReadOnly(true);
      _lastAutoReconnectReadOnly = repository.isReadOnlySession;
      notifyListeners();
      if (repository.capabilities.supportsPrivilegeBecomeReadOnly &&
          !repository.isServerDowngradedReadOnly) {
        await repository.downgradeCurrentSessionToServerReadOnly();
        notifyListeners();
      }
      return true;
    }

    // Wait for any in-flight `privilege.become_readonly` RPC before deciding
    // whether unlocking requires re-authentication (prevents unlock/downgrade race).
    await repository.awaitPendingReadOnlyDowngrade();

    if (!repository.isServerDowngradedReadOnly) {
      repository.setClientReadOnly(false);
      _lastAutoReconnectReadOnly = repository.isReadOnlySession;
      notifyListeners();
      return true;
    }

    // TrueNAS 27.0+ `privilege.become_readonly` is irreversible on the current
    // WebSocket: re-authenticate cleanly to restore FULL_ADMIN privileges.
    final active = repository.activeProfile;
    if (active == null) return false;
    if (active.isDemo && _demoSandbox.isRunning) {
      return connectDemoSandbox(
        readOnlyMode: false,
        versionString: _demoSandbox.versionString,
      );
    }

    if (hasVolatileReconnectToken) {
      final token = _volatileReconnectToken!;
      try {
        await repository.connect(
          profile: active,
          reconnectToken: token,
          readOnlyMode: false,
        );
        _volatileReconnectToken = repository.activeSession?.reconnectToken;
        _lastAutoReconnectReadOnly = repository.isReadOnlySession;
        notifyListeners();
        return true;
      } on TrueNasAuthException {
        _volatileReconnectToken = null;
      }
    }

    final savedKey = await vaultService.getApiKey(active.id);
    if (savedKey != null && savedKey.isNotEmpty) {
      return connectServer(
        profile: active,
        apiKey: savedKey,
        readOnlyMode: false,
      );
    }
    final savedPwd = await vaultService.getSavedPassword(active.id);
    if (savedPwd != null &&
        savedPwd.isNotEmpty &&
        (active.username?.isNotEmpty ?? false)) {
      return connectServer(
        profile: active,
        username: active.username,
        password: savedPwd,
        readOnlyMode: false,
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );
    }
    if (hasVolatileApiKeySession) {
      return connectServer(
        profile: active,
        apiKey: _volatileSessionApiKey,
        readOnlyMode: false,
        credentialMode: CredentialPersistenceMode.sessionOnly,
      );
    }
    if (hasVolatilePasswordSession) {
      return connectServer(
        profile: active,
        username: _volatileSessionUsername,
        password: _volatileSessionPassword,
        readOnlyMode: false,
        credentialMode: CredentialPersistenceMode.sessionOnly,
      );
    }
    _errorMessage =
        'Server-enforced Read-Only session requires re-signing in to unlock Full Admin.';
    notifyListeners();
    return false;
  }

  Future<void> disconnect({bool revokeApiKey = false}) async {
    _launchAutoReconnectConsumed = true;
    _cancelAutoReconnect();
    _clearRetryCredentials();
    _clearVolatileCredentials();
    _hasEstablishedSession = false;
    _pendingCertChallenge = null;
    _pendingTwoFactorUsername = null;
    _lastAutoReconnectProfile = null;
    await repository.disconnect(revokeApiKey: revokeApiKey);
    await _demoSandbox.stop();
    notifyListeners();
  }

  void _retainRetryCredentials(
    NasServerProfile profile,
    String? username,
    String? password,
    String? apiKey,
    bool readOnlyMode,
    CredentialPersistenceMode? credentialMode,
  ) {
    _retryProfile = profile;
    _retryUsername = username;
    _retryPassword = password;
    _retryApiKey = apiKey;
    _retryReadOnlyMode = readOnlyMode;
    _retryCredentialMode = credentialMode;
  }

  void _clearRetryCredentials() {
    _retryProfile = null;
    _retryUsername = null;
    _retryPassword = null;
    _retryApiKey = null;
    _retryReadOnlyMode = false;
    _retryCredentialMode = null;
  }

  void onAppPaused() => repository.rpcClient.setAppBackgrounded(true);

  Future<void> onAppResumed() async {
    repository.rpcClient.setAppBackgrounded(false);
    if (!_hasEstablishedSession ||
        _lastAutoReconnectProfile == null ||
        _lastAutoReconnectProfile!.isDemo ||
        _isConnecting ||
        _pendingCertChallenge != null) {
      return;
    }
    if (repository.isConnected) {
      final alive = await repository.rpcClient.probeConnectionHealth();
      if (!alive &&
          _hasEstablishedSession &&
          _lastAutoReconnectProfile != null) {
        await triggerReconnectNow();
      }
    } else {
      await triggerReconnectNow();
    }
  }

  Future<void> triggerReconnectNow() async {
    if (!_hasEstablishedSession || _lastAutoReconnectProfile == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempt = 0;
    _isReconnecting = true;
    notifyListeners();
    await _attemptAutoReconnectOnce();
  }

  void _onRpcStateChanged(RpcConnectionState state) {
    if (_isConnecting || _reconnectInFlight) return;
    if (state == RpcConnectionState.reconnecting) {
      _scheduleAutoReconnect();
    } else if (state == RpcConnectionState.disconnected &&
        _hasEstablishedSession) {
      if (_lastAutoReconnectProfile != null) {
        _scheduleAutoReconnect();
      } else {
        notifyListeners();
      }
    } else if (state == RpcConnectionState.connected) {
      _cancelAutoReconnect();
      notifyListeners();
    }
  }

  void _cancelAutoReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_isReconnecting || _reconnectAttempt > 0) {
      _isReconnecting = false;
      _reconnectAttempt = 0;
    }
  }

  void _scheduleAutoReconnect() {
    final profile = _lastAutoReconnectProfile;
    if (profile == null ||
        profile.isDemo ||
        _isConnecting ||
        _reconnectInFlight) {
      if (!_isConnecting && !_reconnectInFlight) notifyListeners();
      return;
    }
    if (_pendingCertChallenge != null || _reconnectAttempt >= 5) {
      _isReconnecting = false;
      notifyListeners();
      return;
    }
    _reconnectTimer?.cancel();
    _isReconnecting = true;
    _reconnectAttempt++;
    final delaySeconds = (1 << _reconnectAttempt).clamp(2, 30);
    notifyListeners();
    _reconnectTimer = Timer(
      Duration(seconds: delaySeconds),
      () async => _attemptAutoReconnectOnce(),
    );
  }

  Future<bool> switchToSavedProfile(NasServerProfile profile) async {
    if (!hasStoredCredential(profile.id)) return false;
    await _demoSandbox.stop();
    return connectServer(
      profile: profile,
      readOnlyMode: profile.defaultReadOnly,
    );
  }

  Future<void> _attemptAutoReconnectOnce() async {
    final profile = _lastAutoReconnectProfile;
    if (profile == null ||
        profile.isDemo ||
        _isConnecting ||
        _reconnectInFlight) {
      return;
    }
    _reconnectInFlight = true;
    try {
      final result = await ConnectionProfileHelper.reconnectWithBestCredential(
        repository: repository,
        vaultService: vaultService,
        profile: profile,
        readOnlyMode: _lastAutoReconnectReadOnly,
        volatileReconnectToken: _volatileReconnectToken,
        volatileSessionApiKey: _volatileSessionApiKey,
        volatileSessionUsername: _volatileSessionUsername,
        volatileSessionPassword: _volatileSessionPassword,
      );
      _volatileReconnectToken = result.nextReconnectToken;
      if (!result.connected) {
        _isReconnecting = false;
        notifyListeners();
        return;
      }
      _cancelAutoReconnect();
      _pendingCertChallenge = null;
      notifyListeners();
    } on TwoFactorRequiredException catch (e) {
      _isReconnecting = false;
      _volatileSessionPassword = null;
      _pendingTwoFactorUsername = e.username;
      notifyListeners();
    } catch (e) {
      final challenge = ConnectionProfileHelper.buildCertChallenge(e, profile);
      if (challenge != null) {
        _isReconnecting = false;
        await _retainReconnectCredentials(profile);
        _pendingCertChallenge = challenge;
        notifyListeners();
      } else {
        _reconnectInFlight = false;
        if (_lastAutoReconnectProfile != null && _hasEstablishedSession) {
          _scheduleAutoReconnect();
        }
        return;
      }
    } finally {
      _reconnectInFlight = false;
    }
  }

  Future<void> _retainReconnectCredentials(NasServerProfile profile) async {
    final savedKey = await vaultService.getApiKey(profile.id);
    final hasKey = savedKey != null && savedKey.isNotEmpty;
    final savedPwd = await vaultService.getSavedPassword(profile.id);
    final hasSavedPwd = savedPwd != null && savedPwd.isNotEmpty;
    _retainRetryCredentials(
      profile,
      hasKey
          ? null
          : (hasSavedPwd ? profile.username : _volatileSessionUsername),
      hasKey ? null : (hasSavedPwd ? savedPwd : _volatileSessionPassword),
      hasKey ? savedKey : _volatileSessionApiKey,
      _lastAutoReconnectReadOnly,
      profile.credentialMode,
    );
  }

  Future<NasServerProfile> updateSavedProfile({
    required NasServerProfile original,
    required String name,
    required String lanHost,
    required int lanPort,
    String? remoteHost,
    int? remotePort,
    required bool useTls,
    required bool defaultReadOnly,
    String? username,
    ProfileCredentialEditAction credentialAction =
        ProfileCredentialEditAction.keep,
    String? newPassword,
    String? newApiKey,
  }) async {
    final updated = await ConnectionProfileHelper.persistProfileUpdate(
      vaultService: vaultService,
      original: original,
      name: name,
      lanHost: lanHost,
      lanPort: lanPort,
      remoteHost: remoteHost,
      remotePort: remotePort,
      useTls: useTls,
      defaultReadOnly: defaultReadOnly,
      username: username,
      credentialAction: credentialAction,
      newPassword: newPassword,
      newApiKey: newApiKey,
    );
    repository.syncActiveProfile(updated);
    if (_lastAutoReconnectProfile?.id == updated.id) {
      _lastAutoReconnectProfile = updated;
      _lastAutoReconnectReadOnly =
          repository.isReadOnlySession || _lastAutoReconnectReadOnly
              ? true
              : updated.defaultReadOnly;
    }
    await _reloadSavedProfiles();
    notifyListeners();
    return updated;
  }

  Future<void> syncPersistedProfileMeta(NasServerProfile updated) async {
    repository.syncActiveProfile(updated);
    if (_lastAutoReconnectProfile?.id == updated.id) _lastAutoReconnectProfile = updated;
    if (_retryProfile?.id == updated.id) _retryProfile = updated;
    await _reloadSavedProfiles();
    notifyListeners();
  }

  Future<void> deleteSavedProfile(String profileId) async {
    final deletingActive = repository.activeProfile?.id == profileId ||
        _lastAutoReconnectProfile?.id == profileId;
    if (repository.activeProfile?.id == profileId && repository.isConnected) {
      await repository.revokeActiveDeviceApiKey();
    }
    await vaultService.deleteProfile(profileId);
    if (deletingActive) {
      _cancelAutoReconnect();
      _clearRetryCredentials();
      _clearVolatileCredentials();
      _lastAutoReconnectProfile = null;
      _hasEstablishedSession = false;
    }
    if (onProfileDeleted != null) {
      await onProfileDeleted!(profileId);
    }
    await _reloadSavedProfiles();
    notifyListeners();
  }

  Future<void> refreshSavedProfiles() async {
    await _reloadSavedProfiles();
    notifyListeners();
  }

  /// Boots the local in-process TrueNAS JSON-RPC 2.0 simulator and
  /// connects through the full real protocol stack.
  Future<bool> connectDemoSandbox({
    bool readOnlyMode = false,
    String? versionString,
    String? displayName,
  }) async {
    if (_isConnecting) return false;
    _launchAutoReconnectConsumed = true;
    _cancelAutoReconnect();
    _clearRetryCredentials();
    _clearVolatileCredentials();
    _lastAutoReconnectProfile = null;
    _lastAutoReconnectReadOnly = readOnlyMode;
    _pendingCertChallenge = null;
    _pendingTwoFactorUsername = null;
    _isConnecting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _demoSandbox.connect(
        repository: repository,
        readOnlyMode: readOnlyMode,
        versionString: versionString,
        displayName: displayName,
      );
      _hasEstablishedSession = true;
      _isConnecting = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = unwrapPoolDeckErrorMessage(e);
      _isConnecting = false;
      notifyListeners();
      return false;
    }
  }

  @override
  void dispose() {
    _cancelAutoReconnect();
    _clearRetryCredentials();
    _clearVolatileCredentials();
    _rpcStateSub?.cancel();
    _scanSub?.cancel();
    _demoSandbox.dispose();
    super.dispose();
  }
}
