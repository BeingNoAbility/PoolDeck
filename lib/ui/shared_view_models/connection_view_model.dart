import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/demo/in_memory_demo_rpc_transport.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';

part 'connection_view_model_lifecycle_and_profiles.dart';

/// Explicit finite-state machine for PoolDeck's TrueNAS session lifecycle.
/// Prevents GoRouter and DashboardViewModel from treating a transient Wi-Fi /
/// LAN drop (`reconnecting` / `reconnectingNeedsTofu`) as an explicit logout!
enum SessionPhase {
  unauthenticated,
  connecting,
  connected,
  reconnecting,
  reconnectingNeedsTofu,
  disconnected,
}

/// Represents a pending TOFU TLS decision awaiting user approval in UI.
class PendingCertificateChallenge {
  const PendingCertificateChallenge({
    required this.certificate,
    required this.wsUri,
    this.expectedFingerprint,
  });

  final TofuCertificateInfo certificate;
  final Uri wsUri;
  final String? expectedFingerprint;
}

/// Optional credential update action when editing an existing saved server
/// profile without forcing a full delete-and-readd cycle.
enum ProfileCredentialEditAction {
  /// Leave existing keychain password / API key untouched.
  keep,

  /// Store a new login password in the OS Keychain (clears any saved API key).
  updatePassword,

  /// Store a new TrueNAS API key in the OS Keychain (clears any saved password).
  updateApiKey,

  /// Remove all saved secrets for this profile (switch to session-only login).
  clearCredentials,
}

/// Manages server profile persistence, mDNS discovery, TOFU TLS challenges,
/// Demo Sandbox lifecycle, and active session connection state.
abstract class _ConnectionViewModelBase extends ChangeNotifier {
  _ConnectionViewModelBase({
    required this.repository,
    required this.vaultService,
    required this.discoveryService,
    this.onProfileDeleted,
  }) {
    _rpcStateSub = repository.rpcClient.stateStream.listen(_onRpcStateChanged);
  }

  final NasRepository repository;
  final SecureVaultService vaultService;
  final LanDiscoveryService discoveryService;
  final Future<void> Function(String profileId)? onProfileDeleted;

  EmbeddedDemoTrueNasServer? _demoServer;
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
  bool _isReconnecting = false;
  bool _reconnectInFlight = false;
  int _reconnectAttempt = 0;

  bool get isReconnecting => _isReconnecting;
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
    await _reloadSavedProfiles();
    notifyListeners();
  }

  Future<void> _reloadSavedProfiles() async {
    final profiles = await vaultService.loadProfiles();
    final withKey = <String>{};
    final withPwd = <String>{};
    for (final p in profiles) {
      final k = await vaultService.getApiKey(p.id);
      if (k != null && k.isNotEmpty) {
        withKey.add(p.id);
      }
      final pwd = await vaultService.getSavedPassword(p.id);
      if (pwd != null && pwd.isNotEmpty) {
        withPwd.add(p.id);
      }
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
      final active = repository.activeProfile;
      _hasEstablishedSession = true;
      _volatileReconnectToken = repository.activeSession?.reconnectToken;
      if (active != null && !active.isDemo) {
        _lastAutoReconnectProfile = active;
        _lastAutoReconnectReadOnly = repository.isReadOnlySession;
        // Retain volatile RAM-only credentials strictly while this session stays
        // open if the user chose session-only persistence (or server RBAC forced
        // zero-write auth), so Android background→resume and "Retry now" still
        // recover seamlessly without writing secrets to disk.
        final hasPersisted = hasStoredCredential(active.id);
        if (!hasPersisted &&
            apiKey != null &&
            apiKey.trim().isNotEmpty) {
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
    } on UntrustedCertificateException catch (e) {
      _retainRetryCredentials(
        profile,
        username,
        password,
        apiKey,
        readOnlyMode,
        credentialMode,
      );
      final actualWsUri = e.wsUri ??
          Uri(
            scheme: profile.useTls ? 'wss' : 'ws',
            host: e.certificate.host,
            port: e.certificate.port,
            path: '/api/current',
          );
      _pendingCertChallenge = PendingCertificateChallenge(
        certificate: e.certificate,
        wsUri: actualWsUri,
      );
      _isConnecting = false;
      notifyListeners();
      return false;
    } on CertificateMismatchException catch (e) {
      _retainRetryCredentials(
        profile,
        username,
        password,
        apiKey,
        readOnlyMode,
        credentialMode,
      );
      final actualWsUri = e.wsUri ??
          Uri(
            scheme: profile.useTls ? 'wss' : 'ws',
            host: e.certificate.host,
            port: e.certificate.port,
            path: '/api/current',
          );
      _pendingCertChallenge = PendingCertificateChallenge(
        certificate: e.certificate,
        wsUri: actualWsUri,
        expectedFingerprint: e.expectedFingerprint,
      );
      _isConnecting = false;
      notifyListeners();
      return false;
    } on PoolDeckException catch (e) {
      _clearRetryCredentials();
      if (!repository.isConnected &&
          _lastAutoReconnectProfile != null &&
          _lastAutoReconnectProfile!.id != profile.id) {
        // Failed while switching to a different server after tearing down the
        // previous connection: drop stale session pointers cleanly.
        _hasEstablishedSession = false;
        _lastAutoReconnectProfile = null;
      }
      _errorMessage = e.message;
      _isConnecting = false;
      notifyListeners();
      return false;
    } catch (e) {
      _clearRetryCredentials();
      if (!repository.isConnected &&
          _lastAutoReconnectProfile != null &&
          _lastAutoReconnectProfile!.id != profile.id) {
        _hasEstablishedSession = false;
        _lastAutoReconnectProfile = null;
      }
      _errorMessage = e.toString();
      _isConnecting = false;
      notifyListeners();
      return false;
    }
  }

  /// Called when the user explicitly approves a TOFU certificate fingerprint.
  Future<bool> acceptPendingCertificateAndRetry() async {
    final challenge = _pendingCertChallenge;
    final profile = _retryProfile;
    if (challenge == null || profile == null) return false;

    await repository.trustCertificateFingerprint(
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
      credentialMode: _retryCredentialMode,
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
    if (active.isDemo && _demoServer != null) {
      return connectDemoSandbox(
        readOnlyMode: false,
        versionString: _demoServer!.versionString,
      );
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

  /// Boots the local in-process TrueNAS JSON-RPC 2.0 simulator and
  /// connects through the full real protocol stack.
  Future<bool> connectDemoSandbox({
    bool readOnlyMode = false,
    String? versionString,
  }) async {
    _isConnecting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      if (_demoServer != null &&
          versionString != null &&
          _demoServer!.versionString != versionString) {
        await _demoServer!.stop();
        _demoServer = null;
      }
      _demoServer ??= versionString != null
          ? EmbeddedDemoTrueNasServer(versionString: versionString)
          : EmbeddedDemoTrueNasServer();
      // Pure in-memory JSON-RPC transport: zero TCP port binding, 100%
      // compliant with macOS Release App Sandbox and firewall restrictions.
      final demoTransport = InMemoryDemoRpcTransport(_demoServer!);
      final demoProfile = NasServerProfile(
        id: 'pooldeck-demo-nas',
        name: 'Home TrueNAS (Demo)',
        lanHost: 'demo.pooldeck.local',
        lanPort: 443,
        useTls: false,
        isDemo: true,
        defaultReadOnly: readOnlyMode,
        username: _demoServer!.validUsername,
      );
      await repository.connect(
        profile: demoProfile,
        username: _demoServer!.validUsername,
        password: _demoServer!.validPassword,
        deviceLabel: 'DemoSandbox',
        readOnlyMode: readOnlyMode,
        customTransport: demoTransport,
      );
      _hasEstablishedSession = true;
      _isConnecting = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isConnecting = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> disconnect({bool revokeApiKey = false}) async {
    _cancelAutoReconnect();
    _clearRetryCredentials();
    _hasEstablishedSession = false;
    _pendingCertChallenge = null;
    _pendingTwoFactorUsername = null;
    _lastAutoReconnectProfile = null;
    _volatileSessionUsername = null;
    _volatileSessionPassword = null;
    _volatileSessionApiKey = null;
    _volatileReconnectToken = null;
    await repository.disconnect(revokeApiKey: revokeApiKey);
    if (_demoServer != null) {
      await _demoServer!.stop();
      _demoServer = null;
    }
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

  @override
  void dispose() {
    _cancelAutoReconnect();
    _clearRetryCredentials();
    _volatileSessionUsername = null;
    _volatileSessionPassword = null;
    _volatileSessionApiKey = null;
    _volatileReconnectToken = null;
    _rpcStateSub?.cancel();
    _scanSub?.cancel();
    _demoServer?.stop();
    super.dispose();
  }

  void _onRpcStateChanged(RpcConnectionState state);
  void _cancelAutoReconnect();
}

class ConnectionViewModel extends _ConnectionViewModelBase
    with
        _ConnectionViewModelLifecycleAndProfiles {
  ConnectionViewModel({
    required super.repository,
    required super.vaultService,
    required super.discoveryService,
    super.onProfileDeleted,
  });
}
