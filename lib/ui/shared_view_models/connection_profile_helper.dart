import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/demo/in_memory_demo_rpc_transport.dart';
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

/// Origin of a [PendingCertificateChallenge] so the UI can distinguish a
/// foreground manual connect form from a background server switch or automatic
/// reconnect (preventing redundant background error banners on manual connect).
enum ChallengeOrigin {
  manualConnect,
  serverSwitch,
  autoReconnect,
}

/// Represents a pending TOFU TLS decision awaiting user approval in UI.
class PendingCertificateChallenge {
  const PendingCertificateChallenge({
    required this.certificate,
    required this.wsUri,
    this.expectedFingerprint,
    this.isKeychainUnavailable = false,
    this.origin = ChallengeOrigin.autoReconnect,
  });

  final TofuCertificateInfo certificate;
  final Uri wsUri;
  final String? expectedFingerprint;
  final bool isKeychainUnavailable;
  final ChallengeOrigin origin;
}

/// Optional credential update action when editing an existing saved server
/// profile without forcing a full delete-and-readd cycle.
enum ProfileCredentialEditAction {
  keep,
  updatePassword,
  updateApiKey,
  clearCredentials,
}

/// Owns the in-process TrueNAS demo sandbox server instance so
/// [ConnectionViewModel] stays concise and single-purpose.
class DemoSandboxHandle {
  EmbeddedDemoTrueNasServer? _server;

  String? get versionString => _server?.versionString;
  bool get isRunning => _server != null;

  Future<void> stop() async {
    if (_server != null) {
      await _server!.stop();
      _server = null;
    }
  }

  void dispose() => _server?.stop();

  Future<void> connect({
    required SessionRepository repository,
    required bool readOnlyMode,
    String? versionString,
    String? displayName,
  }) async {
    if (_server != null &&
        versionString != null &&
        _server!.versionString != versionString) {
      await _server!.stop();
      _server = null;
    }
    _server ??= versionString != null
        ? EmbeddedDemoTrueNasServer(versionString: versionString)
        : EmbeddedDemoTrueNasServer();
    final demoTransport = InMemoryDemoRpcTransport(_server!);
    final demoProfile = NasServerProfile(
      id: 'pooldeck-demo-nas',
      name: (displayName != null && displayName.trim().isNotEmpty)
          ? displayName.trim()
          : 'Home TrueNAS (Demo)',
      lanHost: 'demo.pooldeck.local',
      lanPort: 443,
      useTls: false,
      isDemo: true,
      defaultReadOnly: readOnlyMode,
      username: _server!.validUsername,
    );
    await repository.connect(
      profile: demoProfile,
      username: _server!.validUsername,
      password: _server!.validPassword,
      deviceLabel: 'DemoSandbox',
      readOnlyMode: readOnlyMode,
      customTransport: demoTransport,
    );
  }
}

/// Pure helpers for TOFU certificate challenge construction and saved-profile
/// credential persistence, keeping [ConnectionViewModel] concise and flat.
abstract final class ConnectionProfileHelper {
  /// Translates any TOFU / Keychain pin exception thrown during connect or
  /// reconnect into a [PendingCertificateChallenge], or returns `null` if
  /// [error] is not a certificate challenge.
  static PendingCertificateChallenge? buildCertChallenge(
    Object error,
    NasServerProfile profile, {
    ChallengeOrigin origin = ChallengeOrigin.autoReconnect,
  }) {
    if (error is UntrustedCertificateException) {
      final actualWsUri = error.wsUri ??
          Uri(
            scheme: profile.useTls ? 'wss' : 'ws',
            host: error.certificate.host,
            port: error.certificate.port,
            path: '/api/current',
          );
      return PendingCertificateChallenge(
        certificate: error.certificate,
        wsUri: actualWsUri,
        origin: origin,
      );
    }
    if (error is CertificateMismatchException) {
      final actualWsUri = error.wsUri ??
          Uri(
            scheme: profile.useTls ? 'wss' : 'ws',
            host: error.certificate.host,
            port: error.certificate.port,
            path: '/api/current',
          );
      return PendingCertificateChallenge(
        certificate: error.certificate,
        wsUri: actualWsUri,
        expectedFingerprint: error.expectedFingerprint,
        origin: origin,
      );
    }
    if (error is KeychainPinLookupUnavailableException) {
      final actualWsUri = error.wsUri ?? profile.lanWsUri;
      final cert = error.presentedCertificate ??
          TofuCertificateInfo(
            host: actualWsUri.host,
            port: actualWsUri.hasPort
                ? actualWsUri.port
                : (profile.useTls ? 443 : 80),
            sha256Fingerprint: '',
            subject: '',
            issuer: '',
            startValidity: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            endValidity: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          );
      return PendingCertificateChallenge(
        certificate: cert,
        wsUri: actualWsUri,
        isKeychainUnavailable: true,
        origin: origin,
      );
    }
    return null;
  }

  /// Classifies a non-2FA-exception connection failure into either a TOFU
  /// certificate challenge, a 2FA OTP retry prompt (when an invalid OTP was
  /// submitted), or a plain localized error message.
  static ({
    PendingCertificateChallenge? certChallenge,
    String? retryTwoFactorUser,
    String? errorMessage,
  }) classifyConnectError(
    Object error, {
    required NasServerProfile profile,
    String? username,
    String? otpToken,
    ChallengeOrigin origin = ChallengeOrigin.manualConnect,
  }) {
    final challenge = buildCertChallenge(error, profile, origin: origin);
    if (challenge != null) {
      return (certChallenge: challenge, retryTwoFactorUser: null, errorMessage: null);
    }
    if (error is TrueNasAuthException &&
        (otpToken?.trim().isNotEmpty ?? false) &&
        error.message.toLowerCase().contains('two-factor')) {
      final resolvedUser = (username?.trim().isNotEmpty ?? false)
          ? username!.trim()
          : ((profile.username?.trim().isNotEmpty ?? false)
              ? profile.username!.trim()
              : 'truenas_admin');
      return (
        certChallenge: null,
        retryTwoFactorUser: resolvedUser,
        errorMessage: unwrapPoolDeckErrorMessage(error),
      );
    }
    return (
      certChallenge: null,
      retryTwoFactorUser: null,
      errorMessage: unwrapPoolDeckErrorMessage(error),
    );
  }

  /// Applies profile metadata and optional keychain credential updates and
  /// saves the updated [NasServerProfile] via [vaultService].
  static Future<NasServerProfile> persistProfileUpdate({
    required SecureVaultService vaultService,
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
    final cleanName = name.trim().isNotEmpty ? name.trim() : lanHost.trim();
    final cleanLanHost = lanHost.trim();
    final cleanRemoteHost = remoteHost?.trim();
    final hasRemote = cleanRemoteHost != null && cleanRemoteHost.isNotEmpty;
    final defaultPort = useTls ? 443 : 80;
    final cleanUser = username?.trim();

    var nextCredMode = original.credentialMode;
    var clearApiKeyId = false;

    switch (credentialAction) {
      case ProfileCredentialEditAction.keep:
        break;
      case ProfileCredentialEditAction.updatePassword:
        final pwd = newPassword ?? '';
        if (pwd.isEmpty) {
          throw ArgumentError(
            'Password cannot be empty when updating saved password.',
          );
        }
        if (vaultService.isUsingVolatileFallback) {
          throw StateError(
            'OS Keychain is unavailable; cannot persist password.',
          );
        }
        await vaultService.savePassword(original.id, pwd);
        await vaultService.deleteApiKey(original.id);
        nextCredMode = CredentialPersistenceMode.savePasswordInKeychain;
        clearApiKeyId = true;
      case ProfileCredentialEditAction.updateApiKey:
        final key = newApiKey?.trim() ?? '';
        if (key.isEmpty) {
          throw ArgumentError(
            'API key cannot be empty when updating saved API key.',
          );
        }
        if (vaultService.isUsingVolatileFallback) {
          throw StateError(
            'OS Keychain is unavailable; cannot persist API key.',
          );
        }
        await vaultService.saveApiKey(original.id, key);
        await vaultService.deletePassword(original.id);
        nextCredMode = CredentialPersistenceMode.saveApiKeyInKeychain;
        clearApiKeyId = true;
      case ProfileCredentialEditAction.clearCredentials:
        await vaultService.deleteApiKey(original.id);
        await vaultService.deletePassword(original.id);
        nextCredMode = CredentialPersistenceMode.sessionOnly;
        clearApiKeyId = true;
    }

    final updated = original.copyWith(
      name: cleanName,
      lanHost: cleanLanHost,
      lanPort: lanPort,
      remoteHost: hasRemote ? cleanRemoteHost : null,
      clearRemoteHost: !hasRemote,
      remotePort: hasRemote ? (remotePort ?? defaultPort) : defaultPort,
      useTls: useTls,
      defaultReadOnly: defaultReadOnly,
      username: cleanUser ?? original.username,
      clearApiKeyId: clearApiKeyId,
      credentialMode: nextCredMode,
    );
    await vaultService.saveProfile(updated);
    return updated;
  }

  /// Resolves volatile RAM-only credentials to keep for the active session so
  /// session-only profiles can recover silently across Android resume events.
  static ({String? username, String? password, String? apiKey})
      resolveVolatileSessionCredentials({
    required bool hasPersistedCredential,
    required String? activeSessionApiKey,
    required String? username,
    required String? password,
    required String? apiKey,
  }) {
    if (!hasPersistedCredential && apiKey != null && apiKey.trim().isNotEmpty) {
      return (username: null, password: null, apiKey: apiKey.trim());
    }
    if (!hasPersistedCredential &&
        activeSessionApiKey == null &&
        username != null &&
        username.isNotEmpty &&
        password != null &&
        password.isNotEmpty) {
      return (username: username, password: password, apiKey: null);
    }
    return (username: null, password: null, apiKey: null);
  }

  /// Loads saved profiles alongside their persisted API-key / password flags.
  static Future<
      ({
        List<NasServerProfile> profiles,
        Set<String> withApiKey,
        Set<String> withPassword,
      })> loadSavedProfilesWithFlags(SecureVaultService vaultService) async {
    final profiles = await vaultService.loadProfiles();
    final withKey = <String>{};
    final withPwd = <String>{};
    for (final p in profiles) {
      final k = await vaultService.getApiKey(p.id);
      if (k != null && k.isNotEmpty) withKey.add(p.id);
      final pwd = await vaultService.getSavedPassword(p.id);
      if (pwd != null && pwd.isNotEmpty) withPwd.add(p.id);
    }
    return (profiles: profiles, withApiKey: withKey, withPassword: withPwd);
  }

  /// Resolves the best credential tuple to retain for a pending TOFU retry
  /// surfaced during an automatic reconnect attempt.
  static Future<
      ({
        String? username,
        String? password,
        String? apiKey,
      })> resolveRetryCredentialsForReconnect({
    required SecureVaultService vaultService,
    required NasServerProfile profile,
    required String? volatileSessionUsername,
    required String? volatileSessionPassword,
    required String? volatileSessionApiKey,
  }) async {
    final savedKey = await vaultService.getApiKey(profile.id);
    final hasKey = savedKey != null && savedKey.isNotEmpty;
    final savedPwd = await vaultService.getSavedPassword(profile.id);
    final hasSavedPwd = savedPwd != null && savedPwd.isNotEmpty;
    return (
      username: hasKey
          ? null
          : (hasSavedPwd ? profile.username : volatileSessionUsername),
      password: hasKey
          ? null
          : (hasSavedPwd ? savedPwd : volatileSessionPassword),
      apiKey: hasKey ? savedKey : volatileSessionApiKey,
    );
  }

  /// Resolves the strongest primary credential (`savedKey` -> `savedPwd` ->
  /// `volatileApiKey` -> `volatileUser/Pwd`) to re-establish a fresh
  /// `FULL_ADMIN` WebSocket after TrueNAS 27.0+ `privilege.become_readonly`.
  ///
  /// Security/Protocol invariant: NEVER uses `TOKEN_PLAIN` (`reconnect_token`)
  /// here because TrueNAS 27 mutates `root_credentials` in place on
  /// `become_readonly`, permanently tainting any session-derived token as
  /// `READONLY_ADMIN`.
  static Future<
      ({
        bool unlocked,
        String? nextReconnectToken,
        ({
          String? username,
          String? password,
          String? apiKey,
          CredentialPersistenceMode? credentialMode,
        })? fallbackConnectParams,
      })> resolveFullAdminUnlock({
    required SessionRepository repository,
    required SecureVaultService vaultService,
    required NasServerProfile profile,
    required String? volatileReconnectToken,
    required String? volatileSessionApiKey,
    required String? volatileSessionUsername,
    required String? volatileSessionPassword,
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() ?? false) {
      return (
        unlocked: false,
        nextReconnectToken: null,
        fallbackConnectParams: null,
      );
    }
    if (repository.isConnected &&
        repository.accessMode == SessionAccessMode.fullAdmin &&
        !repository.isServerDowngradedReadOnly) {
      return (
        unlocked: true,
        nextReconnectToken: repository.activeSession?.reconnectToken,
        fallbackConnectParams: null,
      );
    }

    final savedKey = await vaultService.getApiKey(profile.id);
    if (isCancelled?.call() ?? false) {
      return (
        unlocked: false,
        nextReconnectToken: null,
        fallbackConnectParams: null,
      );
    }
    if (savedKey != null && savedKey.isNotEmpty) {
      return (
        unlocked: false,
        nextReconnectToken: null,
        fallbackConnectParams: (
          username: null,
          password: null,
          apiKey: savedKey,
          credentialMode: null,
        ),
      );
    }
    final savedPwd = await vaultService.getSavedPassword(profile.id);
    if (isCancelled?.call() ?? false) {
      return (
        unlocked: false,
        nextReconnectToken: null,
        fallbackConnectParams: null,
      );
    }
    if (savedPwd != null &&
        savedPwd.isNotEmpty &&
        (profile.username?.isNotEmpty ?? false)) {
      return (
        unlocked: false,
        nextReconnectToken: null,
        fallbackConnectParams: (
          username: profile.username,
          password: savedPwd,
          apiKey: null,
          credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
        ),
      );
    }
    if (volatileSessionApiKey != null && volatileSessionApiKey.isNotEmpty) {
      return (
        unlocked: false,
        nextReconnectToken: null,
        fallbackConnectParams: (
          username: null,
          password: null,
          apiKey: volatileSessionApiKey,
          credentialMode: CredentialPersistenceMode.sessionOnly,
        ),
      );
    }
    if (volatileSessionUsername != null &&
        volatileSessionUsername.isNotEmpty &&
        volatileSessionPassword != null &&
        volatileSessionPassword.isNotEmpty) {
      return (
        unlocked: false,
        nextReconnectToken: null,
        fallbackConnectParams: (
          username: volatileSessionUsername,
          password: volatileSessionPassword,
          apiKey: null,
          credentialMode: CredentialPersistenceMode.sessionOnly,
        ),
      );
    }
    return (
      unlocked: false,
      nextReconnectToken: null,
      fallbackConnectParams: null,
    );
  }

  /// Attempts to reconnect [profile] using the strongest available credential
  /// (short-lived TrueNAS 27.0+ reconnect token -> saved API key -> saved
  /// password -> volatile session credentials). Returns whether a connect
  /// attempt was dispatched, along with any updated reconnect token.
  static Future<({bool connected, String? nextReconnectToken})>
      reconnectWithBestCredential({
    required SessionRepository repository,
    required SecureVaultService vaultService,
    required NasServerProfile profile,
    required bool readOnlyMode,
    required String? volatileReconnectToken,
    required String? volatileSessionApiKey,
    required String? volatileSessionUsername,
    required String? volatileSessionPassword,
    bool Function()? isCancelled,
  }) async {
    bool aborted() => isCancelled?.call() ?? false;
    if (aborted()) return (connected: false, nextReconnectToken: null);

    final savedKey = await vaultService.getApiKey(profile.id);
    if (aborted()) return (connected: false, nextReconnectToken: null);
    final hasKey = savedKey != null && savedKey.isNotEmpty;
    final savedPwd = await vaultService.getSavedPassword(profile.id);
    if (aborted()) return (connected: false, nextReconnectToken: null);
    final hasSavedPwd = savedPwd != null &&
        savedPwd.isNotEmpty &&
        (profile.username?.isNotEmpty ?? false);
    final hasVolatileKey =
        volatileSessionApiKey != null && volatileSessionApiKey.isNotEmpty;
    final hasVolatilePass = volatileSessionUsername != null &&
        volatileSessionUsername.isNotEmpty &&
        volatileSessionPassword != null &&
        volatileSessionPassword.isNotEmpty;
    var token = volatileReconnectToken;
    final hasReconnectTok = token != null && token.isNotEmpty;

    if (!hasReconnectTok &&
        !hasKey &&
        !hasSavedPwd &&
        !hasVolatileKey &&
        !hasVolatilePass) {
      return (connected: false, nextReconnectToken: token);
    }

    final hasPrimaryCredential =
        hasKey || hasSavedPwd || hasVolatileKey || hasVolatilePass;
    if (hasReconnectTok) {
      try {
        await repository.connect(
          profile: profile,
          reconnectToken: token,
          readOnlyMode: readOnlyMode,
          isTransparentReconnect: true,
        );
        if (aborted() || !repository.isConnected) {
          return (connected: false, nextReconnectToken: null);
        }
        // Safety fallback: if a tainted reconnect_token unexpectedly landed on
        // serverReadOnly while primary credentials are available, discard the
        // tainted token and immediately retry with primary credentials.
        if (repository.accessMode == SessionAccessMode.serverReadOnly &&
            hasPrimaryCredential) {
          token = null;
        } else {
          return (
            connected: true,
            nextReconnectToken: repository.activeSession?.reconnectToken,
          );
        }
      } on TrueNasAuthException {
        token = null;
      } on TrueNasRpcException {
        token = null;
      }
    }

    if (aborted()) return (connected: false, nextReconnectToken: null);
    if (!hasKey && !hasSavedPwd && !hasVolatileKey && !hasVolatilePass) {
      return (connected: false, nextReconnectToken: token);
    }
    if (hasKey) {
      await repository.connect(
        profile: profile,
        apiKey: savedKey,
        readOnlyMode: readOnlyMode,
        isTransparentReconnect: true,
      );
    } else if (hasSavedPwd) {
      await repository.connect(
        profile: profile,
        username: profile.username,
        password: savedPwd,
        readOnlyMode: readOnlyMode,
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
        isTransparentReconnect: true,
      );
    } else if (hasVolatileKey) {
      await repository.connect(
        profile: profile,
        apiKey: volatileSessionApiKey,
        readOnlyMode: readOnlyMode,
        credentialMode: CredentialPersistenceMode.sessionOnly,
        isTransparentReconnect: true,
      );
    } else {
      await repository.connect(
        profile: profile,
        username: volatileSessionUsername,
        password: volatileSessionPassword,
        readOnlyMode: readOnlyMode,
        credentialMode: CredentialPersistenceMode.sessionOnly,
        isTransparentReconnect: true,
      );
    }
    if (aborted() || !repository.isConnected) {
      return (connected: false, nextReconnectToken: null);
    }
    return (
      connected: true,
      nextReconnectToken: repository.activeSession?.reconnectToken,
    );
  }
}
