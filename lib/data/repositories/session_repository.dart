import 'dart:async';
import 'dart:developer' as developer;

import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/adapters/truenas_session_client.dart';
import 'package:pooldeck/data/models/active_session.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

typedef _AuthBootstrapOutcome = ({
  AuthUserDto user,
  CredentialPersistenceMode effectiveCredentialMode,
  String? effectiveKey,
  String? passwordToPersist,
  int? provisionedApiKeyId,
  bool clearOldApiKey,
  bool clearOldPassword,
});

/// Repository owning the active TrueNAS WebSocket session, TOFU certificate
/// pin resolution, version/dialect negotiation, and privilege mode transitions.
class SessionRepository {
  SessionRepository({
    required this.rpcClient,
    required this.vaultService,
    required this.endpointResolver,
    ConfigVaultService? configVaultService,
  }) : configVaultService = configVaultService ??
            LocalFileConfigVaultService(
              masterKeyProvider: vaultService.getOrCreateVaultMasterKey,
              isVolatileKeyProvider: () => vaultService.isUsingVolatileFallback,
            );

  final TrueNasRpcClient rpcClient;
  final SecureVaultService vaultService;
  final EndpointResolver endpointResolver;
  final ConfigVaultService configVaultService;

  static int _nextSessionId = 0;

  ActiveSession? _session;
  final Map<String, String> _sessionOnlyCertPins = {};
  Future<bool>? _readOnlyDowngradeInFlight;

  /// Optional listener invoked whenever client-side server profile metadata
  /// (e.g. remote failover host or Scrutiny endpoint) is persisted locally.
  Future<void> Function(NasServerProfile updated)? onProfileMetadataUpdated;

  ActiveSession? get activeSession => _session;
  int? get activeSessionId => _session?.sessionId;
  TrueNasSessionClient? get client => _session?.client;
  TrueNasApiDialect get activeDialect =>
      client?.dialect ?? TrueNasApiDialectFactory.v2510;
  ServerCapabilities get capabilities =>
      client?.capabilities ??
      TrueNasApiDialectFactory.v2510
          .buildCapabilities(TrueNasVersion.minimumSupported);
  NasServerProfile? get activeProfile => _session?.profile;
  ResolvedEndpoint? get activeEndpoint => _session?.endpoint;
  AuthUserDto? get currentUser => _session?.currentUser;
  String? get activeSessionApiKey => _session?.sessionApiKey;
  SessionAccessMode get accessMode =>
      _session?.accessMode ?? SessionAccessMode.fullAdmin;
  bool get isReadOnlySession => accessMode.isReadOnly;
  bool get isServerDowngradedReadOnly =>
      _session?.serverDowngradedReadOnly ?? false;
  bool get canUnlockFullAdmin => accessMode.canUnlockToAdmin;
  bool get isConnected => _session != null && rpcClient.isConnected;

  TrueNasSessionClient requireClient() {
    final active = client;
    if (active == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return active;
  }

  void refineLiveCapabilities(
    Set<String> liveMethods, {
    bool callerIsFullAdmin = true,
  }) {
    client?.refineCapabilitiesWithLiveMethods(
      liveMethods,
      callerIsFullAdmin: callerIsFullAdmin,
    );
  }

  void _log(String message, Object error) =>
      developer.log(message, name: 'pooldeck.session_repo', error: error);

  Future<void> _abortConnectCleanup(
    TrueNasSessionClient bootstrapClient,
    int? provisionedApiKeyId,
    String stage,
  ) async {
    if (provisionedApiKeyId != null) {
      try {
        await bootstrapClient.revokeApiKey(provisionedApiKeyId);
      } catch (e) {
        _log('Best-effort revoke of API key #$provisionedApiKeyId failed during $stage.', e);
      }
    }
    _session = null;
    rpcClient.readOnlyEnforced = false;
    await rpcClient.disconnect();
  }

  /// Connects to [profile] with TOFU verification, negotiates the TrueNAS
  /// session client, and authenticates using the requested credential path.
  Future<void> connect({
    required NasServerProfile profile,
    String? username,
    String? password,
    String? otpToken,
    String? apiKey,
    String? reconnectToken,
    String deviceLabel = 'PoolDeck',
    bool readOnlyMode = false,
    CredentialPersistenceMode? credentialMode,
    RpcTransport? customTransport,
  }) async {
    _session = null;
    rpcClient.readOnlyEnforced = readOnlyMode;

    final resolved = await _openTransport(profile, customTransport);
    final bootstrapClient = TrueNasSessionClient(
      rpcClient: rpcClient,
      version: TrueNasVersion.minimumSupported,
    );
    final hintVersion = TrueNasVersion.tryParse(profile.lastKnownServerVersion);
    final requestReconnectToken =
        hintVersion != null && hintVersion.isAtLeast(27, 0);

    final _AuthBootstrapOutcome auth;
    try {
      auth = await _authenticateBootstrap(
        bootstrapClient: bootstrapClient,
        profile: profile,
        username: username,
        password: password,
        otpToken: otpToken,
        apiKey: apiKey,
        reconnectToken: reconnectToken,
        deviceLabel: deviceLabel,
        readOnlyMode: readOnlyMode,
        credentialMode: credentialMode,
        requestReconnectToken: requestReconnectToken,
      );
    } catch (_) {
      await _abortConnectCleanup(bootstrapClient, null, 'auth cleanup');
      rethrow;
    }

    final TrueNasSessionClient negotiatedClient;
    try {
      negotiatedClient = await TrueNasSessionClient.negotiate(rpcClient);
    } catch (_) {
      await _abortConnectCleanup(
        bootstrapClient,
        auth.provisionedApiKeyId,
        'version negotiation cleanup',
      );
      rethrow;
    }

    await _maybeMintV27ReconnectToken(
      bootstrapClient: bootstrapClient,
      negotiatedClient: negotiatedClient,
      profile: profile,
      effectiveKey: auth.effectiveKey,
      username: username,
      password: password,
      otpToken: otpToken,
    );

    final privilege = await _applyPrivilegeMode(
      negotiatedClient: negotiatedClient,
      user: auth.user,
      readOnlyMode: readOnlyMode,
    );

    final updatedProfile = await _persistProfileAndCredentials(
      bootstrapClient: bootstrapClient,
      profile: profile,
      negotiatedClient: negotiatedClient,
      auth: auth,
      resolvedMode: privilege.mode,
    );

    _session = ActiveSession(
      sessionId: ++_nextSessionId,
      client: negotiatedClient,
      profile: updatedProfile,
      endpoint: resolved,
      currentUser: auth.user,
      sessionApiKey: auth.effectiveKey,
      accessMode: privilege.mode,
      serverDowngradedReadOnly: privilege.serverDowngradedReadOnly,
      reconnectToken: bootstrapClient.lastReconnectToken,
    );
    unawaited(rpcClient.resubscribeAllActive());
  }

  Future<ResolvedEndpoint> _openTransport(
    NasServerProfile profile,
    RpcTransport? customTransport,
  ) async {
    if (customTransport != null) {
      final host = profile.lanHost.trim().isEmpty
          ? 'demo.pooldeck.local'
          : profile.lanHost.trim();
      final resolved = ResolvedEndpoint(
        wsUri: Uri(scheme: 'memory', host: host, path: '/api/current'),
        nativeWebUiUri: Uri(scheme: 'https', host: host),
        type: profile.isDemo ? ActiveEndpointType.demo : ActiveEndpointType.lan,
        displayHost: host,
      );
      await rpcClient.connectWithTransport(
        customTransport,
        displayUri: resolved.wsUri,
      );
      return resolved;
    }
    final resolved = await endpointResolver.resolve(profile);
    final pinState = profile.useTls
        ? await resolvePinnedFingerprintForUri(resolved.wsUri)
        : (pin: null, forceStrictNoRoots: false);
    await rpcClient.connect(
      resolved.wsUri,
      pinnedCertFingerprint: pinState.pin,
      forceStrictNoSystemRoots: pinState.forceStrictNoRoots,
    );
    return resolved;
  }

  static _AuthBootstrapOutcome _authOutcome(
    AuthUserDto user,
    CredentialPersistenceMode mode, {
    String? key,
    String? password,
    int? apiKeyId,
    bool clearOldKey = false,
    bool clearOldPassword = false,
  }) =>
      (
        user: user,
        effectiveCredentialMode: mode,
        effectiveKey: key,
        passwordToPersist: password,
        provisionedApiKeyId: apiKeyId,
        clearOldApiKey: clearOldKey,
        clearOldPassword: clearOldPassword,
      );

  Future<_AuthBootstrapOutcome> _authenticateBootstrap({
    required TrueNasSessionClient bootstrapClient,
    required NasServerProfile profile,
    required String? username,
    required String? password,
    required String? otpToken,
    required String? apiKey,
    required String? reconnectToken,
    required String deviceLabel,
    required bool readOnlyMode,
    required CredentialPersistenceMode? credentialMode,
    required bool requestReconnectToken,
  }) async {
    if (reconnectToken != null && reconnectToken.trim().isNotEmpty) {
      final user = await bootstrapClient.authenticateWithReconnectToken(
        reconnectToken.trim(),
      );
      return _authOutcome(user, profile.credentialMode);
    }
    if (apiKey != null && apiKey.trim().isNotEmpty) {
      final effectiveKey = apiKey.trim();
      final requestedMode =
          credentialMode ?? CredentialPersistenceMode.saveApiKeyInKeychain;
      final effectiveMode =
          requestedMode == CredentialPersistenceMode.sessionOnly
              ? CredentialPersistenceMode.sessionOnly
              : CredentialPersistenceMode.saveApiKeyInKeychain;
      final user = await bootstrapClient.authenticateWithApiKey(
        effectiveKey,
        username: username ?? profile.username,
        requestReconnectToken: requestReconnectToken,
      );
      return _authOutcome(
        user,
        effectiveMode,
        key: effectiveKey,
        clearOldKey:
            effectiveMode == CredentialPersistenceMode.sessionOnly &&
            credentialMode != null,
        clearOldPassword:
            effectiveMode != CredentialPersistenceMode.sessionOnly ||
            credentialMode != null,
      );
    }
    if (username != null &&
        username.isNotEmpty &&
        password != null &&
        password.isNotEmpty) {
      return _authenticateWithPassword(
        bootstrapClient: bootstrapClient,
        profile: profile,
        username: username,
        password: password,
        otpToken: otpToken,
        deviceLabel: deviceLabel,
        readOnlyMode: readOnlyMode,
        credentialMode: credentialMode,
        requestReconnectToken: requestReconnectToken,
      );
    }
    return _authenticateWithSavedVaultCredential(
      bootstrapClient: bootstrapClient,
      profile: profile,
      username: username,
      otpToken: otpToken,
      requestReconnectToken: requestReconnectToken,
    );
  }

  Future<_AuthBootstrapOutcome> _authenticateWithPassword({
    required TrueNasSessionClient bootstrapClient,
    required NasServerProfile profile,
    required String username,
    required String password,
    required String? otpToken,
    required String deviceLabel,
    required bool readOnlyMode,
    required CredentialPersistenceMode? credentialMode,
    required bool requestReconnectToken,
  }) async {
    final requestedMode = credentialMode ??
        (readOnlyMode
            ? CredentialPersistenceMode.sessionOnly
            : CredentialPersistenceMode.issueDeviceApiKey);
    if (requestedMode == CredentialPersistenceMode.issueDeviceApiKey &&
        !readOnlyMode) {
      final provisioned =
          await bootstrapClient.authenticateWithPasswordAndIssueKey(
        username: username,
        password: password,
        deviceLabel: deviceLabel,
        otpToken: otpToken,
        requestReconnectToken: requestReconnectToken,
      );
      final effectiveKey =
          provisioned.apiKey.isNotEmpty ? provisioned.apiKey : null;
      if (!profile.isDemo && provisioned.apiKeyId != null) {
        await _revokePreviousProfileApiKey(
          bootstrapClient: bootstrapClient,
          profile: profile,
          newKeyId: provisioned.apiKeyId!,
        );
      }
      return _authOutcome(
        provisioned.user,
        effectiveKey != null
            ? CredentialPersistenceMode.issueDeviceApiKey
            : CredentialPersistenceMode.sessionOnly,
        key: effectiveKey,
        apiKeyId: provisioned.apiKeyId,
        clearOldPassword: true,
      );
    }

    final user = await bootstrapClient.authenticateWithPasswordSessionOnly(
      username: username,
      password: password,
      otpToken: otpToken,
      requestReconnectToken: requestReconnectToken,
    );
    if (requestedMode == CredentialPersistenceMode.savePasswordInKeychain &&
        !vaultService.isUsingVolatileFallback) {
      return _authOutcome(
        user,
        CredentialPersistenceMode.savePasswordInKeychain,
        password: password,
        clearOldKey: true,
      );
    }
    final explicitSessionOnly =
        credentialMode == CredentialPersistenceMode.sessionOnly;
    return _authOutcome(
      user,
      CredentialPersistenceMode.sessionOnly,
      clearOldKey: explicitSessionOnly,
      clearOldPassword: explicitSessionOnly,
    );
  }

  Future<void> _revokePreviousProfileApiKey({
    required TrueNasSessionClient bootstrapClient,
    required NasServerProfile profile,
    required int newKeyId,
  }) async {
    int? previousKeyId = profile.apiKeyId;
    if (previousKeyId == null) {
      final saved = await vaultService.loadProfiles();
      for (final p in saved) {
        if (p.id == profile.id && p.apiKeyId != null) {
          previousKeyId = p.apiKeyId;
          break;
        }
      }
    }
    if (previousKeyId != null && previousKeyId != newKeyId) {
      try {
        await bootstrapClient.revokeApiKey(previousKeyId);
      } catch (e) {
        _log('Best-effort revoke of previous API key #$previousKeyId failed.', e);
      }
    }
  }

  Future<_AuthBootstrapOutcome> _authenticateWithSavedVaultCredential({
    required TrueNasSessionClient bootstrapClient,
    required NasServerProfile profile,
    required String? username,
    required String? otpToken,
    required bool requestReconnectToken,
  }) async {
    final savedKey = await vaultService.getApiKey(profile.id);
    if (savedKey != null && savedKey.isNotEmpty) {
      final user = await bootstrapClient.authenticateWithApiKey(
        savedKey,
        username: profile.username,
        requestReconnectToken: requestReconnectToken,
      );
      return _authOutcome(
        user,
        profile.credentialMode == CredentialPersistenceMode.issueDeviceApiKey
            ? CredentialPersistenceMode.issueDeviceApiKey
            : CredentialPersistenceMode.saveApiKeyInKeychain,
        key: savedKey,
      );
    }
    final savedPwd = await vaultService.getSavedPassword(profile.id);
    final savedUser = (username != null && username.isNotEmpty)
        ? username
        : profile.username;
    if (savedPwd != null &&
        savedPwd.isNotEmpty &&
        savedUser != null &&
        savedUser.isNotEmpty) {
      final user = await bootstrapClient.authenticateWithPasswordSessionOnly(
        username: savedUser,
        password: savedPwd,
        otpToken: otpToken,
        requestReconnectToken: requestReconnectToken,
      );
      return _authOutcome(
        user,
        CredentialPersistenceMode.savePasswordInKeychain,
      );
    }
    throw const TrueNasAuthException(
      'No saved credential found for this NAS profile.',
    );
  }

  Future<void> _maybeMintV27ReconnectToken({
    required TrueNasSessionClient bootstrapClient,
    required TrueNasSessionClient negotiatedClient,
    required NasServerProfile profile,
    required String? effectiveKey,
    required String? username,
    required String? password,
    required String? otpToken,
  }) async {
    if (profile.isDemo ||
        !negotiatedClient.capabilities.version.isAtLeast(27, 0) ||
        bootstrapClient.lastReconnectToken != null) {
      return;
    }
    try {
      if (effectiveKey != null && effectiveKey.isNotEmpty) {
        await bootstrapClient.authenticateWithApiKey(
          effectiveKey,
          username: username ?? profile.username,
          requestReconnectToken: true,
        );
      } else if (username != null &&
          username.isNotEmpty &&
          password != null &&
          password.isNotEmpty &&
          (otpToken == null || otpToken.trim().isEmpty)) {
        await bootstrapClient.authenticateWithPasswordSessionOnly(
          username: username,
          password: password,
          requestReconnectToken: true,
        );
      }
    } on PoolDeckException catch (e) {
      _log('Optional reconnect_token exchange skipped after authentication.', e);
    }
  }

  Future<({SessionAccessMode mode, bool serverDowngradedReadOnly})>
      _applyPrivilegeMode({
    required TrueNasSessionClient negotiatedClient,
    required AuthUserDto user,
    required bool readOnlyMode,
  }) async {
    if (user.isServerReadOnly) {
      rpcClient.readOnlyEnforced = true;
      return (
        mode: SessionAccessMode.serverReadOnly,
        serverDowngradedReadOnly: false,
      );
    }
    if (!readOnlyMode) {
      rpcClient.readOnlyEnforced = false;
      return (
        mode: SessionAccessMode.fullAdmin,
        serverDowngradedReadOnly: false,
      );
    }
    rpcClient.readOnlyEnforced = true;
    var downgraded = false;
    if (negotiatedClient.capabilities.supportsPrivilegeBecomeReadOnly) {
      try {
        await negotiatedClient.becomeServerReadOnly();
        downgraded = true;
      } catch (e) {
        _log('privilege.become_readonly failed during connect; retaining client-side read-only guard.', e);
      }
    }
    return (
      mode: SessionAccessMode.clientReadOnly,
      serverDowngradedReadOnly: downgraded,
    );
  }

  Future<NasServerProfile> _persistProfileAndCredentials({
    required TrueNasSessionClient bootstrapClient,
    required NasServerProfile profile,
    required TrueNasSessionClient negotiatedClient,
    required _AuthBootstrapOutcome auth,
    required SessionAccessMode resolvedMode,
  }) async {
    var effectiveCredentialMode = auth.effectiveCredentialMode;
    if (!profile.isDemo && auth.passwordToPersist != null) {
      try {
        await vaultService.savePassword(profile.id, auth.passwordToPersist!);
      } catch (_) {
        effectiveCredentialMode = CredentialPersistenceMode.sessionOnly;
      }
    }

    NasServerProfile? persistedProfile;
    if (!profile.isDemo) {
      try {
        for (final p in await vaultService.loadProfiles()) {
          if (p.id == profile.id) {
            persistedProfile = p;
            break;
          }
        }
      } catch (e) {
        _log('Optional saved profile metadata lookup skipped after connection.', e);
      }
    }

    final incomingScrutiny = profile.scrutinyBaseUrl?.trim() ?? '';
    final incomingRemote = profile.remoteHost?.trim() ?? '';
    final updatedProfile = profile.copyWith(
      username: auth.user.username,
      apiKeyId: auth.provisionedApiKeyId ?? profile.apiKeyId,
      defaultReadOnly: resolvedMode.isReadOnly,
      credentialMode: effectiveCredentialMode,
      lastConnectedAt: DateTime.now(),
      lastKnownServerVersion: negotiatedClient.capabilities.version.raw,
      scrutinyBaseUrl: incomingScrutiny.isNotEmpty
          ? incomingScrutiny
          : persistedProfile?.scrutinyBaseUrl,
      remoteHost: incomingRemote.isNotEmpty
          ? incomingRemote
          : persistedProfile?.remoteHost,
      remotePort: incomingRemote.isNotEmpty
          ? profile.remotePort
          : (persistedProfile?.remotePort ?? profile.remotePort),
    );

    if (profile.isDemo) return updatedProfile;

    try {
      await vaultService.saveProfile(updatedProfile);
      if (auth.clearOldApiKey) {
        await vaultService.deleteApiKey(updatedProfile.id);
      }
      if (auth.clearOldPassword) {
        await vaultService.deletePassword(updatedProfile.id);
      }
      if (auth.effectiveKey != null &&
          auth.effectiveKey!.isNotEmpty &&
          effectiveCredentialMode != CredentialPersistenceMode.sessionOnly) {
        await vaultService.saveApiKey(updatedProfile.id, auth.effectiveKey!);
      }
    } on VaultUnavailableException catch (vaultErr) {
      if (effectiveCredentialMode == CredentialPersistenceMode.sessionOnly &&
          auth.provisionedApiKeyId == null) {
        _log('OS Keychain unavailable during session-only connect; keeping session in RAM.', vaultErr);
      } else {
        await _abortConnectCleanup(bootstrapClient, auth.provisionedApiKeyId, 'Keychain save error');
        rethrow;
      }
    } catch (_) {
      await _abortConnectCleanup(bootstrapClient, auth.provisionedApiKeyId, 'Keychain save error');
      rethrow;
    }
    return updatedProfile;
  }

  /// Resolves the pinned SHA-256 fingerprint for [uri] in Fail-Closed mode.
  Future<({String? pin, bool forceStrictNoRoots})>
      resolvePinnedFingerprintForUri(Uri uri) async {
    final serverKey = TofuCertVerifier.serverKeyFor(uri);
    final pinRes = await vaultService.readPinnedFingerprintResult(serverKey);
    switch (pinRes) {
      case VaultFound<String>(:final value):
        return (pin: value, forceStrictNoRoots: true);
      case VaultAbsent<String>():
        final memPin = _sessionOnlyCertPins[serverKey];
        return (pin: memPin, forceStrictNoRoots: memPin != null);
      case VaultUnavailable<String>(:final error):
        final memPin = _sessionOnlyCertPins[serverKey];
        if (memPin != null) {
          return (pin: memPin, forceStrictNoRoots: true);
        }
        final presented =
            await rpcClient.certVerifier.probePresentedCertificate(uri);
        throw KeychainPinLookupUnavailableException(
          serverKey: serverKey,
          presentedCertificate: presented,
          wsUri: uri,
          cause: error,
        );
    }
  }

  void trustCertificateForSessionOnly({
    required Uri wsUri,
    required String sha256Fingerprint,
  }) {
    final key = TofuCertVerifier.serverKeyFor(wsUri);
    _sessionOnlyCertPins[key] =
        TofuCertVerifier.normalizeFingerprint(sha256Fingerprint);
  }

  Future<void> trustCertificateFingerprint({
    required Uri wsUri,
    required String sha256Fingerprint,
  }) async {
    final key = TofuCertVerifier.serverKeyFor(wsUri);
    await vaultService.savePinnedFingerprint(key, sha256Fingerprint);
  }

  Future<void> awaitPendingReadOnlyDowngrade() async {
    final inFlight = _readOnlyDowngradeInFlight;
    if (inFlight != null) await inFlight;
  }

  void setClientReadOnly(bool enabled) {
    final current = _session;
    if (current == null) {
      rpcClient.readOnlyEnforced = enabled;
      return;
    }
    if (current.accessMode == SessionAccessMode.serverReadOnly) {
      rpcClient.readOnlyEnforced = true;
      return;
    }
    _session = current.copyWith(
      accessMode:
          enabled ? SessionAccessMode.clientReadOnly : SessionAccessMode.fullAdmin,
    );
    rpcClient.readOnlyEnforced = enabled;
  }

  Future<bool> downgradeCurrentSessionToServerReadOnly() async {
    final existing = _readOnlyDowngradeInFlight;
    if (existing != null) return existing;
    final current = _session;
    if (current == null ||
        current.serverDowngradedReadOnly ||
        current.accessMode == SessionAccessMode.serverReadOnly ||
        !current.client.capabilities.supportsPrivilegeBecomeReadOnly) {
      return current?.serverDowngradedReadOnly ?? false;
    }
    final future = () async {
      try {
        await current.client.becomeServerReadOnly();
        if (_session?.sessionId == current.sessionId) {
          _session = _session!.copyWith(
            accessMode: SessionAccessMode.clientReadOnly,
            serverDowngradedReadOnly: true,
          );
          rpcClient.readOnlyEnforced = true;
        }
        return true;
      } catch (e) {
        _log('privilege.become_readonly failed during live session downgrade.', e);
        return false;
      }
    }();
    _readOnlyDowngradeInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_readOnlyDowngradeInFlight, future)) {
        _readOnlyDowngradeInFlight = null;
      }
    }
  }

  void syncActiveProfile(NasServerProfile updated) {
    final active = _session?.profile;
    if (active == null || active.id != updated.id) return;
    _session = _session?.copyWith(profile: updated);
  }

  Future<NasServerProfile?> updateActiveRemoteEndpoint({
    required String remoteHost,
    int remotePort = 443,
  }) async {
    final profile = activeProfile;
    if (profile == null) return null;
    final updated = profile.copyWith(
      remoteHost: remoteHost.trim(),
      remotePort: remotePort,
    );
    _session = _session?.copyWith(profile: updated);
    if (!updated.isDemo) {
      await vaultService.saveProfile(updated);
      await onProfileMetadataUpdated?.call(updated);
    }
    return updated;
  }

  Future<void> revokeActiveDeviceApiKey() async {
    final activeClient = client;
    final profile = activeProfile;
    final keyId = profile?.apiKeyId;
    if (activeClient == null ||
        profile == null ||
        keyId == null ||
        profile.isDemo ||
        isReadOnlySession) {
      return;
    }
    try {
      await activeClient.revokeApiKey(keyId);
    } catch (e) {
      _log('Best-effort server-side revoke of API key #$keyId skipped.', e);
    }
    await vaultService.deleteApiKey(profile.id);
  }

  Future<void> disconnect({bool revokeApiKey = false}) async {
    if (revokeApiKey) {
      await revokeActiveDeviceApiKey();
    }
    rpcClient.readOnlyEnforced = false;
    await rpcClient.disconnect();
    _session = null;
  }
}
