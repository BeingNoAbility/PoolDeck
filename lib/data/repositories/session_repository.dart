import 'dart:async';
import 'dart:developer' as developer;

import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/adapters/truenas_session_client.dart';
import 'package:pooldeck/data/models/active_session.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_staging_helper.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

part 'session_repository_auth.dart';

typedef _SubscriptionOwner = ({
  String profileId,
  String privilegeFingerprint,
  bool requestedReadOnly,
  bool effectiveReadOnly,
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
  int _connectEpoch = 0;
  int? _activeTransportOwnerEpoch;
  _SubscriptionOwner? _lastSubscriptionOwner;

  /// Canonical fingerprint of authenticated server user & RBAC privilege scope.
  static String computePrivilegeFingerprint({
    required AuthUserDto? user,
    required SessionAccessMode accessMode,
    required bool serverDowngradedReadOnly,
  }) {
    final roles = (user?.roles ?? const <String>[])
        .map((r) => r.trim().toUpperCase())
        .where((r) => r.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return '${user?.username ?? ''}|${roles.join(',')}|$serverDowngradedReadOnly|${accessMode.name}';
  }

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

  Future<void> _revokeKeyBestEffort(
    TrueNasSessionClient? bootstrapClient,
    int? keyId,
    int epoch,
    String stage,
  ) async {
    if (keyId == null ||
        bootstrapClient == null ||
        _activeTransportOwnerEpoch != epoch ||
        !rpcClient.isConnected) {
      return;
    }
    try {
      await bootstrapClient.revokeApiKey(keyId);
    } catch (e) {
      _log('Best-effort revoke of API key #$keyId failed during $stage.', e);
    }
  }

  Future<void> _abortConnectCleanup(
    TrueNasSessionClient bootstrapClient,
    int? provisionedApiKeyId,
    String stage, {
    required int epoch,
  }) async {
    await _revokeKeyBestEffort(bootstrapClient, provisionedApiKeyId, epoch, stage);
    if (epoch != _connectEpoch) {
      if (_activeTransportOwnerEpoch == epoch) {
        _activeTransportOwnerEpoch = null;
        await rpcClient.disconnect();
      }
      return;
    }
    _session = null;
    _activeTransportOwnerEpoch = null;
    rpcClient.readOnlyEnforced = false;
    await rpcClient.disconnect();
  }

  Future<bool> _abortIfStale(
    int epoch, {
    TrueNasSessionClient? bootstrapClient,
    int? provisionedApiKeyId,
  }) async {
    if (epoch == _connectEpoch) return false;
    await _revokeKeyBestEffort(
      bootstrapClient,
      provisionedApiKeyId,
      epoch,
      'superseded connect',
    );
    if (_activeTransportOwnerEpoch == epoch) {
      _activeTransportOwnerEpoch = null;
      await rpcClient.disconnect();
    }
    return true;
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
    bool isTransparentReconnect = false,
    bool isPrivilegeElevation = false,
    bool persistDefaultReadOnly = true,
  }) async {
    final epoch = ++_connectEpoch;
    final previousSession = _session;
    final isSwitchingServer = previousSession != null &&
        previousSession.profile.id != profile.id &&
        customTransport == null;
    final isSameServerElevation = isPrivilegeElevation &&
        !readOnlyMode &&
        previousSession != null &&
        previousSession.profile.id == profile.id &&
        customTransport == null;
    final useStaging =
        (isSwitchingServer || isSameServerElevation) && customTransport == null;

    if (useStaging) {
      await _connectViaStaging(
        epoch: epoch,
        profile: profile,
        username: username,
        password: password,
        otpToken: otpToken,
        apiKey: apiKey,
        reconnectToken: reconnectToken,
        deviceLabel: deviceLabel,
        readOnlyMode: readOnlyMode,
        credentialMode: credentialMode,
        isTransparentReconnect: isTransparentReconnect,
        isSameServerElevation: isSameServerElevation,
        persistDefaultReadOnly: persistDefaultReadOnly,
      );
      return;
    }

    final prevOwner = _lastSubscriptionOwner;
    final preserveTransportSubs = isTransparentReconnect &&
        prevOwner != null &&
        prevOwner.profileId == profile.id &&
        (prevOwner.requestedReadOnly == readOnlyMode ||
            prevOwner.effectiveReadOnly == readOnlyMode);

    _session = null;
    if (!preserveTransportSubs) _lastSubscriptionOwner = null;
    rpcClient.readOnlyEnforced = readOnlyMode;

    final resolved = await _openTransport(
      profile,
      customTransport,
      epoch: epoch,
      preserveSubscriptions: preserveTransportSubs,
      deferDisconnectUntilConnected: false,
    );
    if (resolved == null || await _abortIfStale(epoch)) return;

    final bootstrapClient = TrueNasSessionClient(
      rpcClient: rpcClient,
      version: TrueNasVersion.minimumSupported,
    );
    final hintVersion = TrueNasVersion.tryParse(profile.lastKnownServerVersion);
    final requestReconnectToken =
        !readOnlyMode && hintVersion != null && hintVersion.isAtLeast(27, 0);

    final _AuthBootstrapOutcome auth;
    try {
      auth = await _authenticateBootstrap(
        bootstrapClient,
        profile,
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
      await _abortConnectCleanup(bootstrapClient, null, 'auth cleanup', epoch: epoch);
      if (epoch != _connectEpoch) return;
      rethrow;
    }
    Future<bool> isStale() => _abortIfStale(epoch, bootstrapClient: bootstrapClient, provisionedApiKeyId: auth.provisionedApiKeyId);
    if (await isStale()) return;

    final TrueNasSessionClient negotiatedClient;
    try {
      negotiatedClient = await TrueNasSessionClient.negotiate(rpcClient);
    } catch (_) {
      await _abortConnectCleanup(bootstrapClient, auth.provisionedApiKeyId, 'version negotiation cleanup', epoch: epoch);
      if (epoch != _connectEpoch) return;
      rethrow;
    }
    if (await isStale()) return;

    await _finalizeAuthenticatedSession(
      epoch: epoch,
      bootstrapClient: bootstrapClient,
      negotiatedClient: negotiatedClient,
      profile: profile,
      resolved: resolved,
      auth: auth,
      username: username,
      password: password,
      otpToken: otpToken,
      readOnlyMode: readOnlyMode,
      isTransparentReconnect: isTransparentReconnect,
      persistDefaultReadOnly: persistDefaultReadOnly,
      preserveTransportSubs: preserveTransportSubs,
      prevOwner: prevOwner,
    );
  }

  /// Runs full isolated TOFU connect, auth, negotiation, and privilege setup on
  /// a temporary staging [TrueNasRpcClient] before atomically handing off the
  /// live transport to [rpcClient], enforcing `STAG-01`, `STAG-02`, & `STAG-03`.
  Future<void> _connectViaStaging({
    required int epoch,
    required NasServerProfile profile,
    required String? username,
    required String? password,
    required String? otpToken,
    required String? apiKey,
    required String? reconnectToken,
    required String deviceLabel,
    required bool readOnlyMode,
    required CredentialPersistenceMode? credentialMode,
    required bool isTransparentReconnect,
    required bool isSameServerElevation,
    required bool persistDefaultReadOnly,
  }) async {
    final resolved = await endpointResolver.resolve(profile);
    if (epoch != _connectEpoch) return;
    final pinState = profile.useTls
        ? await resolvePinnedFingerprintForUri(resolved.wsUri)
        : (pin: null, forceStrictNoRoots: false);
    if (epoch != _connectEpoch) return;

    final stagingRpc = createStagingRpcClient(
      primary: rpcClient,
      readOnlyEnforced: isSameServerElevation ? true : readOnlyMode,
    );
    TrueNasSessionClient? bootstrapClient;
    _AuthBootstrapOutcome? auth;
    var handedOff = false;

    try {
      await stagingRpc.connect(
        resolved.wsUri,
        pinnedCertFingerprint: pinState.pin,
        forceStrictNoSystemRoots: pinState.forceStrictNoRoots,
      );
      if (epoch != _connectEpoch) return;

      bootstrapClient = TrueNasSessionClient(
        rpcClient: stagingRpc,
        version: TrueNasVersion.minimumSupported,
      );
      final hintVersion =
          TrueNasVersion.tryParse(profile.lastKnownServerVersion);
      final requestReconnectToken =
          !readOnlyMode && hintVersion != null && hintVersion.isAtLeast(27, 0);

      auth = await _authenticateBootstrap(
        bootstrapClient,
        profile,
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
      if (epoch != _connectEpoch) return;

      final stagedClient = await TrueNasSessionClient.negotiate(stagingRpc);
      if (epoch != _connectEpoch) return;

      await _maybeMintV27ReconnectToken(
        bootstrapClient,
        stagedClient,
        profile,
        effectiveKey: auth.effectiveKey,
        username: username,
        password: password,
        otpToken: otpToken,
        readOnlyMode: readOnlyMode,
      );
      if (epoch != _connectEpoch) return;

      final privilege = await _applyPrivilegeMode(
        stagedClient,
        auth.user,
        readOnlyMode: readOnlyMode,
      );
      if (epoch != _connectEpoch) return;

      final updatedProfile = await _persistProfileAndCredentials(
        bootstrapClient,
        profile,
        stagedClient,
        auth,
        readOnlyMode: readOnlyMode,
        isTransparentReconnect: isTransparentReconnect,
        persistDefaultReadOnly: persistDefaultReadOnly,
        epoch: epoch,
        isStaging: true,
      );
      if (epoch != _connectEpoch) return;

      final handoff = stagingRpc.detachLiveTransportForHandoff();
      handedOff = true;
      await rpcClient.adoptLiveTransport(
        handoff,
        readOnlyEnforced: privilege.mode.isReadOnly,
      );
      if (epoch != _connectEpoch || !rpcClient.isConnected) return;

      _commitStagedSession(
        epoch: epoch,
        stagedClient: stagedClient,
        bootstrapClient: bootstrapClient,
        updatedProfile: updatedProfile,
        resolved: resolved,
        auth: auth,
        privilege: privilege,
        readOnlyMode: readOnlyMode,
      );
    } catch (_) {
      if (epoch != _connectEpoch) return;
      rethrow;
    } finally {
      if (!handedOff) {
        await revokeAndDisposeStagingRpc(
          stagingRpc: stagingRpc,
          bootstrapClient: bootstrapClient,
          provisionedApiKeyId: auth?.provisionedApiKeyId,
          stage: 'staging cleanup',
          onLog: _log,
        );
      } else {
        await stagingRpc.dispose();
      }
    }
  }

  void _commitStagedSession({
    required int epoch,
    required TrueNasSessionClient stagedClient,
    required TrueNasSessionClient bootstrapClient,
    required NasServerProfile updatedProfile,
    required ResolvedEndpoint resolved,
    required _AuthBootstrapOutcome auth,
    required ({SessionAccessMode mode, bool serverDowngradedReadOnly}) privilege,
    required bool readOnlyMode,
  }) {
    final liveClient = TrueNasSessionClient(
      rpcClient: rpcClient,
      version: stagedClient.version,
      dialect: stagedClient.dialect,
    );
    final newPrivFp = computePrivilegeFingerprint(
      user: auth.user,
      accessMode: privilege.mode,
      serverDowngradedReadOnly: privilege.serverDowngradedReadOnly,
    );
    _activeTransportOwnerEpoch = epoch;
    _lastSubscriptionOwner = (
      profileId: updatedProfile.id,
      privilegeFingerprint: newPrivFp,
      requestedReadOnly: readOnlyMode,
      effectiveReadOnly: privilege.mode.isReadOnly,
    );
    _session = ActiveSession(
      sessionId: ++_nextSessionId,
      client: liveClient,
      profile: updatedProfile,
      endpoint: resolved,
      currentUser: auth.user,
      sessionApiKey: auth.effectiveKey,
      accessMode: privilege.mode,
      serverDowngradedReadOnly: privilege.serverDowngradedReadOnly,
      reconnectToken: privilege.serverDowngradedReadOnly
          ? null
          : bootstrapClient.lastReconnectToken,
    );
  }

  Future<void> _finalizeAuthenticatedSession({
    required int epoch,
    required TrueNasSessionClient bootstrapClient,
    required TrueNasSessionClient negotiatedClient,
    required NasServerProfile profile,
    required ResolvedEndpoint resolved,
    required _AuthBootstrapOutcome auth,
    required String? username,
    required String? password,
    required String? otpToken,
    required bool readOnlyMode,
    required bool isTransparentReconnect,
    required bool persistDefaultReadOnly,
    required bool preserveTransportSubs,
    required _SubscriptionOwner? prevOwner,
  }) async {
    Future<bool> isStale() => _abortIfStale(epoch, bootstrapClient: bootstrapClient, provisionedApiKeyId: auth.provisionedApiKeyId);
    await _maybeMintV27ReconnectToken(
      bootstrapClient,
      negotiatedClient,
      profile,
      effectiveKey: auth.effectiveKey,
      username: username,
      password: password,
      otpToken: otpToken,
      readOnlyMode: readOnlyMode,
    );
    if (await isStale()) return;

    final privilege = await _applyPrivilegeMode(negotiatedClient, auth.user, readOnlyMode: readOnlyMode);
    if (await isStale()) return;

    final updatedProfile = await _persistProfileAndCredentials(
      bootstrapClient,
      profile,
      negotiatedClient,
      auth,
      readOnlyMode: readOnlyMode,
      isTransparentReconnect: isTransparentReconnect,
      persistDefaultReadOnly: persistDefaultReadOnly,
      epoch: epoch,
    );
    if (await isStale()) return;

    final newPrivFp = computePrivilegeFingerprint(
      user: auth.user,
      accessMode: privilege.mode,
      serverDowngradedReadOnly: privilege.serverDowngradedReadOnly,
    );
    final canResubscribe = isTransparentReconnect &&
        prevOwner != null &&
        prevOwner.profileId == updatedProfile.id &&
        prevOwner.privilegeFingerprint == newPrivFp;
    _lastSubscriptionOwner = (
      profileId: updatedProfile.id,
      privilegeFingerprint: newPrivFp,
      requestedReadOnly: readOnlyMode,
      effectiveReadOnly: privilege.mode.isReadOnly,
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
      reconnectToken: privilege.serverDowngradedReadOnly
          ? null
          : bootstrapClient.lastReconnectToken,
    );
    if (canResubscribe) {
      unawaited(rpcClient.resubscribeAllActive());
    } else if (preserveTransportSubs) {
      await rpcClient.closeAllSubscriptions();
    }
  }

  Future<ResolvedEndpoint?> _openTransport(
    NasServerProfile profile,
    RpcTransport? customTransport, {
    required int epoch,
    required bool preserveSubscriptions,
    required bool deferDisconnectUntilConnected,
  }) async {
    if (customTransport != null) {
      if (epoch != _connectEpoch) {
        await customTransport.close();
        return null;
      }
      final host = profile.lanHost.trim().isEmpty
          ? 'demo.pooldeck.local'
          : profile.lanHost.trim();
      final resolved = ResolvedEndpoint(
        wsUri: Uri(scheme: 'memory', host: host, path: '/api/current'),
        nativeWebUiUri: Uri(scheme: 'https', host: host),
        type: profile.isDemo ? ActiveEndpointType.demo : ActiveEndpointType.lan,
        displayHost: host,
      );
      _activeTransportOwnerEpoch = epoch;
      await rpcClient.connectWithTransport(
        customTransport,
        displayUri: resolved.wsUri,
        preserveSubscriptions: preserveSubscriptions,
      );
      return resolved;
    }
    final resolved = await endpointResolver.resolve(profile);
    if (epoch != _connectEpoch) return null;
    final pinState = profile.useTls
        ? await resolvePinnedFingerprintForUri(resolved.wsUri)
        : (pin: null, forceStrictNoRoots: false);
    if (epoch != _connectEpoch) return null;
    if (!deferDisconnectUntilConnected) {
      _activeTransportOwnerEpoch = epoch;
    }
    await rpcClient.connect(
      resolved.wsUri,
      pinnedCertFingerprint: pinState.pin,
      forceStrictNoSystemRoots: pinState.forceStrictNoRoots,
      preserveSubscriptions: preserveSubscriptions,
      deferDisconnectUntilConnected: deferDisconnectUntilConnected,
    );
    if (deferDisconnectUntilConnected) {
      if (epoch != _connectEpoch) {
        if (_activeTransportOwnerEpoch == null && rpcClient.isConnected) {
          await rpcClient.disconnect();
        }
        return null;
      }
      _activeTransportOwnerEpoch = epoch;
    }
    return resolved;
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

  void trustCertificateForSessionOnly({required Uri wsUri, required String sha256Fingerprint}) {
    _sessionOnlyCertPins[TofuCertVerifier.serverKeyFor(wsUri)] =
        TofuCertVerifier.normalizeFingerprint(sha256Fingerprint);
  }

  Future<void> trustCertificateFingerprint({required Uri wsUri, required String sha256Fingerprint}) =>
      vaultService.savePinnedFingerprint(TofuCertVerifier.serverKeyFor(wsUri), sha256Fingerprint);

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
      accessMode: enabled ? SessionAccessMode.clientReadOnly : SessionAccessMode.fullAdmin,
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
            clearReconnectToken: true,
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
    final updated = profile.copyWith(remoteHost: remoteHost.trim(), remotePort: remotePort);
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
    if (activeClient == null || profile == null || keyId == null || profile.isDemo || isReadOnlySession) {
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
    _connectEpoch++;
    _activeTransportOwnerEpoch = null;
    _lastSubscriptionOwner = null;
    if (revokeApiKey) {
      await revokeActiveDeviceApiKey();
    }
    rpcClient.readOnlyEnforced = false;
    await rpcClient.disconnect();
    _session = null;
  }
}
