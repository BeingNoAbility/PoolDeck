import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';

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

/// Manages server profile persistence, mDNS discovery, TOFU TLS challenges,
/// Demo Sandbox lifecycle, and active session connection state.
class ConnectionViewModel extends ChangeNotifier {
  ConnectionViewModel({
    required this.repository,
    required this.vaultService,
    required this.discoveryService,
  }) {
    _rpcStateSub = repository.rpcClient.stateStream.listen(_onRpcStateChanged);
  }

  final NasRepository repository;
  final SecureVaultService vaultService;
  final LanDiscoveryService discoveryService;

  EmbeddedDemoTrueNasServer? _demoServer;
  StreamSubscription<List<DiscoveredNas>>? _scanSub;
  StreamSubscription<RpcConnectionState>? _rpcStateSub;
  Timer? _reconnectTimer;
  NasServerProfile? _lastAutoReconnectProfile;
  bool _lastAutoReconnectReadOnly = false;
  bool _hasEstablishedSession = false;
  bool _isReconnecting = false;
  int _reconnectAttempt = 0;

  bool get isReconnecting => _isReconnecting;
  int get reconnectAttempt => _reconnectAttempt;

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

  // Retained transiently only while waiting for TOFU dialog approval.
  NasServerProfile? _retryProfile;
  String? _retryUsername;
  String? _retryPassword;
  String? _retryApiKey;
  bool _retryReadOnlyMode = false;

  Future<void> initialize() async {
    _savedProfiles = await vaultService.loadProfiles();
    notifyListeners();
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

  /// Connects to a real TrueNAS 25.04+ server via password (with optional 2FA
  /// OTP token) or API key.
  Future<bool> connectServer({
    required NasServerProfile profile,
    String? username,
    String? password,
    String? otpToken,
    String? apiKey,
    bool readOnlyMode = false,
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
      );
      _clearRetryCredentials();
      _savedProfiles = await vaultService.loadProfiles();
      final active = repository.activeProfile;
      _hasEstablishedSession = true;
      if (active != null && !active.isDemo) {
        _lastAutoReconnectProfile = active;
        _lastAutoReconnectReadOnly = repository.isReadOnlySession;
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
      _errorMessage = e.message;
      _isConnecting = false;
      notifyListeners();
      return false;
    } catch (e) {
      _clearRetryCredentials();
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
    );
  }

  void dismissTwoFactorChallenge() {
    _pendingTwoFactorUsername = null;
    _clearRetryCredentials();
    notifyListeners();
  }

  /// Toggles client-side Read-Only Inspection Mode without reconnecting.
  void setClientReadOnly(bool enabled) {
    repository.setClientReadOnly(enabled);
    notifyListeners();
  }

  /// Boots the local in-process TrueNAS 25.10 JSON-RPC 2.0 simulator and
  /// connects through the full real protocol stack.
  Future<bool> connectDemoSandbox({bool readOnlyMode = false}) async {
    _isConnecting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _demoServer ??= EmbeddedDemoTrueNasServer();
      await _demoServer!.start();
      final demoProfile = NasServerProfile(
        id: 'pooldeck-demo-nas',
        name: 'Home TrueNAS (Demo)',
        lanHost: '127.0.0.1',
        lanPort: _demoServer!.port,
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
    _hasEstablishedSession = false;
    _pendingCertChallenge = null;
    _lastAutoReconnectProfile = null;
    await repository.disconnect(revokeApiKey: revokeApiKey);
    if (_demoServer != null) {
      await _demoServer!.stop();
      _demoServer = null;
    }
    notifyListeners();
  }

  /// Immediately retries reconnecting an interrupted session (e.g. when the
  /// user taps "Retry Now" in the shell reconnect banner).
  Future<void> triggerReconnectNow() async {
    if (!_hasEstablishedSession || _lastAutoReconnectProfile == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempt = 0;
    await _attemptAutoReconnectOnce();
  }

  void _onRpcStateChanged(RpcConnectionState state) {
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
    if (profile == null || profile.isDemo || _isConnecting) {
      notifyListeners();
      return;
    }
    if (_pendingCertChallenge != null) {
      // Wait for user TOFU approval instead of blindly burning retries!
      _isReconnecting = false;
      notifyListeners();
      return;
    }
    if (_reconnectAttempt >= 5) {
      _isReconnecting = false;
      notifyListeners();
      return;
    }
    _reconnectTimer?.cancel();
    _isReconnecting = true;
    _reconnectAttempt++;
    final delaySeconds = (1 << _reconnectAttempt).clamp(2, 30);
    notifyListeners();

    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () async {
      await _attemptAutoReconnectOnce();
    });
  }

  Future<void> _attemptAutoReconnectOnce() async {
    final profile = _lastAutoReconnectProfile;
    if (profile == null || profile.isDemo || _isConnecting) return;
    final savedKey = await vaultService.getApiKey(profile.id);
    if (savedKey == null || savedKey.isEmpty) {
      _isReconnecting = false;
      notifyListeners();
      return;
    }
    try {
      await repository.connect(
        profile: profile,
        apiKey: savedKey,
        readOnlyMode: _lastAutoReconnectReadOnly,
      );
      _cancelAutoReconnect();
      _pendingCertChallenge = null;
      notifyListeners();
    } on UntrustedCertificateException catch (e) {
      // Surface remote failover TOFU challenge instead of swallowing it!
      _isReconnecting = false;
      _retainRetryCredentials(
        profile,
        null,
        null,
        savedKey,
        _lastAutoReconnectReadOnly,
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
      notifyListeners();
    } on CertificateMismatchException catch (e) {
      _isReconnecting = false;
      _retainRetryCredentials(
        profile,
        null,
        null,
        savedKey,
        _lastAutoReconnectReadOnly,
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
      notifyListeners();
    } catch (_) {
      if (_lastAutoReconnectProfile != null && _hasEstablishedSession) {
        _scheduleAutoReconnect();
      }
    }
  }

  Future<void> deleteSavedProfile(String profileId) async {
    if (repository.activeProfile?.id == profileId && repository.isConnected) {
      await repository.revokeActiveDeviceApiKey();
    }
    await vaultService.deleteProfile(profileId);
    _savedProfiles = await vaultService.loadProfiles();
    notifyListeners();
  }

  Future<void> refreshSavedProfiles() async {
    _savedProfiles = await vaultService.loadProfiles();
    notifyListeners();
  }

  void _retainRetryCredentials(
    NasServerProfile profile,
    String? username,
    String? password,
    String? apiKey,
    bool readOnlyMode,
  ) {
    _retryProfile = profile;
    _retryUsername = username;
    _retryPassword = password;
    _retryApiKey = apiKey;
    _retryReadOnlyMode = readOnlyMode;
  }

  void _clearRetryCredentials() {
    _retryProfile = null;
    _retryUsername = null;
    _retryPassword = null;
    _retryApiKey = null;
    _retryReadOnlyMode = false;
  }

  @override
  void dispose() {
    _cancelAutoReconnect();
    _rpcStateSub?.cancel();
    _scanSub?.cancel();
    _demoServer?.stop();
    super.dispose();
  }
}
