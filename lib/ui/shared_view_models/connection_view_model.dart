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
        ChallengeOrigin,
        PendingCertificateChallenge,
        ProfileCredentialEditAction,
        SessionPhase;

part 'connection_view_model_reconnect.dart';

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
  int _reconnectEpoch = 0;
  // Process-memory only: tracks profiles the user manually locked to Read-Only
  // during this app session so switching A -> B -> A preserves the RO lock
  // without poisoning `defaultReadOnly` on disk (`PRIV-04`).
  final Set<String> _sessionLockedReadOnlyProfileIds = <String>{};

  bool isSessionLockedReadOnly(String profileId) =>
      _sessionLockedReadOnlyProfileIds.contains(profileId);

  bool _isStaleReconnectEpoch(int epoch) => isDisposed || epoch != _reconnectEpoch;

  bool _finishStaleConnect() {
    _isConnecting = false;
    _isElevatingPrivilege = false;
    safeNotifyListeners();
    return false;
  }

  void _clearGhostSessionOnFailedSwitch(NasServerProfile targetProfile) {
    if (repository.isConnected) return;
    if (_lastAutoReconnectProfile?.id != targetProfile.id) {
      _hasEstablishedSession = false;
      _lastAutoReconnectProfile = null;
      _clearVolatileCredentials();
    }
  }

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
      (_volatileReconnectToken ?? '').isNotEmpty;
  bool get hasVolatilePasswordSession =>
      (_volatileSessionUsername ?? '').isNotEmpty &&
      (_volatileSessionPassword ?? '').isNotEmpty;
  bool get hasVolatileApiKeySession =>
      (_volatileSessionApiKey ?? '').isNotEmpty;

  /// True when an interrupted real-NAS session has either a persisted keychain
  /// credential (API key or password) or volatile RAM-only credentials to recover.
  bool get canAutoReconnect {
    final profile = _lastAutoReconnectProfile;
    if (profile == null || profile.isDemo) return false;
    return hasVolatileReconnectToken ||
        hasVolatilePasswordSession ||
        hasVolatileApiKeySession ||
        hasStoredCredential(profile.id);
  }

  SessionPhase get sessionPhase {
    if (repository.isConnected || _isElevatingPrivilege) {
      return SessionPhase.connected;
    }
    if (_hasEstablishedSession) {
      if (_pendingCertChallenge != null) {
        return SessionPhase.reconnectingNeedsTofu;
      }
      if (_isReconnecting || _isConnecting || _pendingTwoFactorUsername != null) {
        return SessionPhase.reconnecting;
      }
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

  bool _isElevatingPrivilege = false;
  bool get isElevatingPrivilege => _isElevatingPrivilege;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _authFailedProfileId;

  /// Profile ID whose automatic reconnect failed due to rejected credentials.
  String? get authFailedProfileId => _authFailedProfileId;

  /// True when automatic reconnect halted because TrueNAS rejected saved
  /// credentials (0-retry stop-loss; prompts user to update credentials).
  bool get hasReconnectAuthFailure =>
      _authFailedProfileId != null && !repository.isConnected;

  /// Resolves the [NasServerProfile] associated with [authFailedProfileId] so
  /// the status banner can open `EditServerProfileSheet` directly.
  NasServerProfile? get authFailedProfile {
    final id = _authFailedProfileId;
    if (id == null) return null;
    for (final p in _savedProfiles) {
      if (p.id == id) return p;
    }
    if (_lastAutoReconnectProfile?.id == id) return _lastAutoReconnectProfile;
    if (repository.activeProfile?.id == id) return repository.activeProfile;
    return null;
  }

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
  bool _retryIsPrivilegeElevation = false;
  bool _retryPersistDefaultReadOnly = true;
  ChallengeOrigin _retryChallengeOrigin = ChallengeOrigin.manualConnect;

  @visibleForTesting
  bool get hasRetainedRetryCredentials =>
      _retryProfile != null || _retryPassword != null || _retryApiKey != null;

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
    final loaded =
        await ConnectionProfileHelper.loadSavedProfilesWithFlags(vaultService);
    _savedProfiles = loaded.profiles;
    _profilesWithApiKey = loaded.withApiKey;
    _profilesWithPassword = loaded.withPassword;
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
    if (_errorMessage != null || _authFailedProfileId != null) {
      _errorMessage = null;
      _authFailedProfileId = null;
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
    bool isPrivilegeElevation = false,
    bool persistDefaultReadOnly = true,
    ChallengeOrigin challengeOrigin = ChallengeOrigin.manualConnect,
  }) async {
    final epoch = ++_reconnectEpoch;
    _launchAutoReconnectConsumed = true;
    _cancelAutoReconnect();
    _isConnecting = true;
    _isElevatingPrivilege = isPrivilegeElevation;
    _errorMessage = null;
    _authFailedProfileId = null;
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
        isPrivilegeElevation: isPrivilegeElevation,
        persistDefaultReadOnly: persistDefaultReadOnly,
      );
      if (_isStaleReconnectEpoch(epoch) || !repository.isConnected) {
        return _finishStaleConnect();
      }
      if (!profile.isDemo && _demoSandbox.isRunning) {
        await _demoSandbox.stop();
        if (_isStaleReconnectEpoch(epoch)) return _finishStaleConnect();
      }
      _clearRetryCredentials();
      await _reloadSavedProfiles();
      if (_isStaleReconnectEpoch(epoch)) return _finishStaleConnect();
      if (repository.accessMode == SessionAccessMode.fullAdmin) {
        final activeId = repository.activeProfile?.id;
        if (activeId != null) _sessionLockedReadOnlyProfileIds.remove(activeId);
      }
      _recordConnectedSessionState(
        username: username,
        password: password,
        apiKey: apiKey,
      );
      _cancelAutoReconnect();
      _isConnecting = false;
      _isElevatingPrivilege = false;
      notifyListeners();
      return true;
    } on TwoFactorRequiredException catch (e) {
      if (_isStaleReconnectEpoch(epoch)) return _finishStaleConnect();
      _retainRetryCredentials(
        profile, username, password, apiKey, readOnlyMode, credentialMode,
        isPrivilegeElevation: isPrivilegeElevation,
        persistDefaultReadOnly: persistDefaultReadOnly,
        challengeOrigin: challengeOrigin,
      );
      if (!repository.isConnected) {
        _clearGhostSessionOnFailedSwitch(profile);
      }
      _pendingTwoFactorUsername = e.username;
      _isConnecting = false;
      _isElevatingPrivilege = false;
      notifyListeners();
      return false;
    } catch (e) {
      if (_isStaleReconnectEpoch(epoch)) return _finishStaleConnect();
      final classified = ConnectionProfileHelper.classifyConnectError(
        e,
        profile: profile,
        username: username,
        otpToken: otpToken,
        origin: challengeOrigin,
      );
      if (classified.certChallenge != null) {
        _retainRetryCredentials(
          profile, username, password, apiKey, readOnlyMode, credentialMode,
          isPrivilegeElevation: isPrivilegeElevation,
          persistDefaultReadOnly: persistDefaultReadOnly,
          challengeOrigin: challengeOrigin,
        );
        _pendingCertChallenge = classified.certChallenge;
      } else if (classified.retryTwoFactorUser != null) {
        _retainRetryCredentials(
          profile, username, password, apiKey, readOnlyMode, credentialMode,
          isPrivilegeElevation: isPrivilegeElevation,
          persistDefaultReadOnly: persistDefaultReadOnly,
          challengeOrigin: challengeOrigin,
        );
        if (!repository.isConnected) {
          _clearGhostSessionOnFailedSwitch(profile);
        }
        _pendingTwoFactorUsername = classified.retryTwoFactorUser;
        _errorMessage = classified.errorMessage;
      } else {
        _clearRetryCredentials();
        if (!repository.isConnected) {
          _clearGhostSessionOnFailedSwitch(profile);
        }
        _errorMessage = classified.errorMessage;
      }
      _isConnecting = false;
      _isElevatingPrivilege = false;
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
    _authFailedProfileId = null;
    _volatileReconnectToken = repository.activeSession?.reconnectToken;
    if (active != null && !active.isDemo) {
      _lastAutoReconnectProfile = active;
      _lastAutoReconnectReadOnly = repository.isReadOnlySession;
      final volatile = ConnectionProfileHelper.resolveVolatileSessionCredentials(
        hasPersistedCredential: hasStoredCredential(active.id),
        activeSessionApiKey: repository.activeSessionApiKey,
        username: username,
        password: password,
        apiKey: apiKey,
      );
      _volatileSessionUsername = volatile.username;
      _volatileSessionPassword = volatile.password;
      _volatileSessionApiKey = volatile.apiKey;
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
        origin: challenge.origin,
      );
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
    _pendingCertChallenge = null;
    return _retryWithRetainedCredentials();
  }

  /// Retries reading the OS Keychain for a pending Keychain-unavailable challenge.
  Future<bool> retryKeychainAndConnect() async {
    if (_retryProfile == null) return false;
    _pendingCertChallenge = null;
    return _retryWithRetainedCredentials();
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
      isPrivilegeElevation: _retryIsPrivilegeElevation,
      persistDefaultReadOnly: _retryPersistDefaultReadOnly,
      challengeOrigin: _retryChallengeOrigin,
    );
  }

  void dismissPendingCertificate() {
    _pendingCertChallenge = null;
    _clearRetryCredentials();
    notifyListeners();
  }

  /// Submits the user-entered 6-digit 2FA OTP code and retries login.
  Future<bool> submitTwoFactorCode(String otpCode) async {
    if (_retryProfile == null) return false;
    _pendingTwoFactorUsername = null;
    return _retryWithRetainedCredentials(otpToken: otpCode.trim());
  }

  void dismissTwoFactorChallenge() {
    _pendingTwoFactorUsername = null;
    _clearRetryCredentials();
    notifyListeners();
  }

  /// Re-notifies listeners if a 2FA challenge is still pending (e.g. after
  /// GoRouter route replacement evicted an in-flight dialog on an outgoing route).
  void notifyPendingTwoFactorIfActive() {
    if (!isDisposed && _pendingTwoFactorUsername != null && !_isConnecting) {
      safeNotifyListeners();
    }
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
      final activeId =
          repository.activeProfile?.id ?? _lastAutoReconnectProfile?.id;
      if (activeId != null && activeId.isNotEmpty) {
        _sessionLockedReadOnlyProfileIds.add(activeId);
      }
      repository.setClientReadOnly(true);
      _lastAutoReconnectReadOnly = repository.isReadOnlySession;
      _volatileReconnectToken = null;
      notifyListeners();
      if (repository.capabilities.supportsPrivilegeBecomeReadOnly &&
          !repository.isServerDowngradedReadOnly) {
        await repository.downgradeCurrentSessionToServerReadOnly();
        _volatileReconnectToken = null;
        notifyListeners();
      }
      return true;
    }

    if (_isElevatingPrivilege) return false;
    final epoch = _reconnectEpoch;
    await repository.awaitPendingReadOnlyDowngrade();
    if (_isStaleReconnectEpoch(epoch)) return false;

    if (!repository.isServerDowngradedReadOnly) {
      repository.setClientReadOnly(false);
      _lastAutoReconnectReadOnly = repository.isReadOnlySession;
      if (repository.accessMode == SessionAccessMode.fullAdmin) {
        final activeId =
            repository.activeProfile?.id ?? _lastAutoReconnectProfile?.id;
        if (activeId != null) _sessionLockedReadOnlyProfileIds.remove(activeId);
      }
      notifyListeners();
      return true;
    }

    final active = repository.activeProfile;
    if (active == null) return false;
    if (active.isDemo && _demoSandbox.isRunning) {
      final ok = await connectDemoSandbox(
        readOnlyMode: false,
        versionString: _demoSandbox.versionString,
        isPrivilegeElevation: true,
      );
      if (ok && repository.accessMode == SessionAccessMode.fullAdmin) {
        _sessionLockedReadOnlyProfileIds.remove(active.id);
      }
      return ok;
    }

    _isElevatingPrivilege = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final unlock = await ConnectionProfileHelper.resolveFullAdminUnlock(
        repository: repository, vaultService: vaultService, profile: active,
        volatileReconnectToken: _volatileReconnectToken,
        volatileSessionApiKey: _volatileSessionApiKey,
        volatileSessionUsername: _volatileSessionUsername,
        volatileSessionPassword: _volatileSessionPassword,
        isCancelled: () => _isStaleReconnectEpoch(epoch),
      );
      if (_isStaleReconnectEpoch(epoch)) {
        _isElevatingPrivilege = false;
        safeNotifyListeners();
        return false;
      }
      _volatileReconnectToken = unlock.nextReconnectToken;
      if (unlock.unlocked) {
        _isElevatingPrivilege = false;
        _lastAutoReconnectReadOnly = repository.isReadOnlySession;
        if (repository.accessMode == SessionAccessMode.fullAdmin) {
          _sessionLockedReadOnlyProfileIds.remove(active.id);
        }
        notifyListeners();
        return true;
      }
      final fallback = unlock.fallbackConnectParams;
      if (fallback != null) {
        final ok = await connectServer(
          profile: active, username: fallback.username, password: fallback.password,
          apiKey: fallback.apiKey, readOnlyMode: false,
          credentialMode: fallback.credentialMode, isPrivilegeElevation: true,
          persistDefaultReadOnly: false,
          challengeOrigin: ChallengeOrigin.autoReconnect,
        );
        final verified = ok &&
            repository.isConnected &&
            repository.accessMode == SessionAccessMode.fullAdmin;
        if (verified) _sessionLockedReadOnlyProfileIds.remove(active.id);
        return verified;
      }
      _isElevatingPrivilege = false;
      _errorMessage = null;
      notifyListeners();
      return false;
    } catch (e) {
      _isElevatingPrivilege = false;
      _errorMessage = unwrapPoolDeckErrorMessage(e);
      safeNotifyListeners();
      return false;
    }
  }

  Future<void> disconnect({bool revokeApiKey = false}) async {
    _reconnectEpoch++;
    _launchAutoReconnectConsumed = true;
    _cancelAutoReconnect();
    _clearRetryCredentials();
    _clearVolatileCredentials();
    _sessionLockedReadOnlyProfileIds.clear();
    _isConnecting = false;
    _isElevatingPrivilege = false;
    _hasEstablishedSession = false;
    _errorMessage = null;
    _authFailedProfileId = null;
    _pendingCertChallenge = null;
    _pendingTwoFactorUsername = null;
    _lastAutoReconnectProfile = null;
    await repository.disconnect(revokeApiKey: revokeApiKey);
    await _demoSandbox.stop();
    safeNotifyListeners();
  }

  void _retainRetryCredentials(
    NasServerProfile profile, String? username, String? password,
    String? apiKey, bool readOnlyMode, CredentialPersistenceMode? credentialMode, {
    bool isPrivilegeElevation = false,
    bool persistDefaultReadOnly = true,
    ChallengeOrigin challengeOrigin = ChallengeOrigin.manualConnect,
  }) {
    _retryProfile = profile;
    _retryUsername = username;
    _retryPassword = password;
    _retryApiKey = apiKey;
    _retryReadOnlyMode = readOnlyMode;
    _retryCredentialMode = credentialMode;
    _retryIsPrivilegeElevation = isPrivilegeElevation;
    _retryPersistDefaultReadOnly = persistDefaultReadOnly;
    _retryChallengeOrigin = challengeOrigin;
  }

  void _clearRetryCredentials() {
    _retryProfile = null;
    _retryUsername = null;
    _retryPassword = null;
    _retryApiKey = null;
    _retryReadOnlyMode = false;
    _retryCredentialMode = null;
    _retryIsPrivilegeElevation = false;
    _retryPersistDefaultReadOnly = true;
    _retryChallengeOrigin = ChallengeOrigin.manualConnect;
  }

  Future<bool> _retryWithRetainedCredentials({
    String? otpToken,
    CredentialPersistenceMode? credentialModeOverride,
  }) {
    final profile = _retryProfile;
    if (profile == null) return Future<bool>.value(false);
    return connectServer(
      profile: profile,
      username: _retryUsername,
      password: _retryPassword,
      otpToken: otpToken,
      apiKey: _retryApiKey,
      readOnlyMode: _retryReadOnlyMode,
      credentialMode: credentialModeOverride ?? _retryCredentialMode,
      isPrivilegeElevation: _retryIsPrivilegeElevation,
      persistDefaultReadOnly: _retryPersistDefaultReadOnly,
      challengeOrigin: _retryChallengeOrigin,
    );
  }

  void onAppPaused() => _handleAppPaused();

  Future<void> onAppResumed() => _handleAppResumed();

  Future<void> triggerReconnectNow() => _handleTriggerReconnectNow();

  Future<bool> switchToSavedProfile(NasServerProfile profile) =>
      _handleSwitchToSavedProfile(profile);

  Future<NasServerProfile> updateSavedProfile({
    required NasServerProfile original, required String name, required String lanHost,
    required int lanPort, String? remoteHost, int? remotePort, required bool useTls,
    required bool defaultReadOnly, String? username,
    ProfileCredentialEditAction credentialAction = ProfileCredentialEditAction.keep,
    String? newPassword, String? newApiKey,
  }) async {
    final updated = await ConnectionProfileHelper.persistProfileUpdate(
      vaultService: vaultService, original: original, name: name, lanHost: lanHost,
      lanPort: lanPort, remoteHost: remoteHost, remotePort: remotePort, useTls: useTls,
      defaultReadOnly: defaultReadOnly, username: username,
      credentialAction: credentialAction, newPassword: newPassword, newApiKey: newApiKey,
    );
    repository.syncActiveProfile(updated);
    if (_lastAutoReconnectProfile?.id == updated.id) {
      _lastAutoReconnectProfile = updated;
      _lastAutoReconnectReadOnly =
          repository.isReadOnlySession || _lastAutoReconnectReadOnly ? true : updated.defaultReadOnly;
    }
    _errorMessage = null;
    _authFailedProfileId = null;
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
    _sessionLockedReadOnlyProfileIds.remove(profileId);
    if (_authFailedProfileId == profileId) _authFailedProfileId = null;
    if (deletingActive) {
      _reconnectEpoch++;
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
    bool isPrivilegeElevation = false,
  }) async {
    if (_isConnecting) return false;
    final epoch = ++_reconnectEpoch;
    _launchAutoReconnectConsumed = true;
    _cancelAutoReconnect();
    _clearRetryCredentials();
    _clearVolatileCredentials();
    _lastAutoReconnectProfile = null;
    _lastAutoReconnectReadOnly = readOnlyMode;
    _pendingCertChallenge = null;
    _pendingTwoFactorUsername = null;
    _isConnecting = true;
    _isElevatingPrivilege = isPrivilegeElevation;
    _errorMessage = null;
    _authFailedProfileId = null;
    notifyListeners();

    try {
      await _demoSandbox.connect(
        repository: repository,
        readOnlyMode: readOnlyMode,
        versionString: versionString,
        displayName: displayName,
      );
      if (_isStaleReconnectEpoch(epoch)) return _finishStaleConnect();
      _hasEstablishedSession = true;
      _isConnecting = false;
      _isElevatingPrivilege = false;
      notifyListeners();
      return true;
    } catch (e) {
      if (_isStaleReconnectEpoch(epoch)) return _finishStaleConnect();
      _errorMessage = unwrapPoolDeckErrorMessage(e);
      _isConnecting = false;
      _isElevatingPrivilege = false;
      notifyListeners();
      return false;
    }
  }

  @override
  void dispose() {
    _reconnectEpoch++;
    _cancelAutoReconnect();
    _clearRetryCredentials();
    _clearVolatileCredentials();
    _rpcStateSub?.cancel();
    _scanSub?.cancel();
    _demoSandbox.dispose();
    super.dispose();
  }
}
