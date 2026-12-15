import 'dart:convert';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_adapter.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_factory.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_v25.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/active_session.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/domain/use_cases/snapshot_time_machine_use_case.dart';

part 'nas_repository_snapshot_and_ops.dart';
part 'nas_repository_storage_and_spaces.dart';
part 'nas_repository_apps_and_catalog.dart';
part 'nas_repository_files_and_backup.dart';

/// Repository owning the active TrueNAS session, Single-Source-of-Truth reads,
/// guardrail evaluations, and dry-run plan construction.
abstract class _NasRepositoryBase {
  _NasRepositoryBase({
    required this.rpcClient,
    required this.vaultService,
    required this.endpointResolver,
    ConfigVaultService? configVaultService,
    this.adapterFactory = const TrueNasAdapterFactory(),
    this.guardrailEvaluator = const GuardrailEvaluator(),
    this.poolWizardUseCase = const PoolWizardUseCase(),
    this.shareSpaceUseCase = const ShareSpaceUseCase(),
    this.timeMachineUseCase = const SnapshotTimeMachineUseCase(),
    this.diskReplacementUseCase = const DiskReplacementUseCase(),
    this.curatedAppsUseCase = const CuratedAppsUseCase(),
    this.configAuditUseCase = const ConfigAuditUseCase(),
  }) : configVaultService = configVaultService ??
            LocalFileConfigVaultService(
              masterKeyProvider: vaultService.getOrCreateVaultMasterKey,
              isVolatileKeyProvider: () => vaultService.isUsingVolatileFallback,
            );

  final TrueNasRpcClient rpcClient;
  final SecureVaultService vaultService;
  final EndpointResolver endpointResolver;
  final ConfigVaultService configVaultService;
  final TrueNasAdapterFactory adapterFactory;
  final GuardrailEvaluator guardrailEvaluator;
  final PoolWizardUseCase poolWizardUseCase;
  final ShareSpaceUseCase shareSpaceUseCase;
  final SnapshotTimeMachineUseCase timeMachineUseCase;
  final DiskReplacementUseCase diskReplacementUseCase;
  final CuratedAppsUseCase curatedAppsUseCase;
  final ConfigAuditUseCase configAuditUseCase;

  static int _nextSessionId = 0;

  ActiveSession? _session;
  UpdateAvailabilityDto? _cachedOfficialUpdate;
  DateTime? _cachedOfficialUpdateAt;
  String? _cachedOfficialUpdateServerId;
  List<DatasetSpaceSummary> _lastDatasetSummaries = const [];

  /// Optional listener invoked whenever client-side server profile metadata
  /// (e.g. remote failover host or Scrutiny endpoint) is persisted locally.
  Future<void> Function(NasServerProfile updated)? onProfileMetadataUpdated;

  TrueNasAdapter? get _adapter => _session?.adapter;
  NasServerProfile? get _activeProfile => _session?.profile;
  ResolvedEndpoint? get _activeEndpoint => _session?.endpoint;
  AuthUserDto? get _currentUser => _session?.currentUser;
  String? get _activeSessionApiKey => _session?.sessionApiKey;
  SessionAccessMode get _accessMode =>
      _session?.accessMode ?? SessionAccessMode.fullAdmin;

  ActiveSession? get activeSession => _session;
  int? get activeSessionId => _session?.sessionId;
  TrueNasAdapter? get adapter => _adapter;
  TrueNasApiDialect get activeDialect =>
      _adapter?.dialect ?? TrueNasApiDialectFactory.v2510;
  ServerCapabilities get capabilities =>
      _adapter?.capabilities ??
      TrueNasApiDialectFactory.v2510
          .buildCapabilities(TrueNasVersion.minimumSupported);
  NasServerProfile? get activeProfile => _activeProfile;
  ResolvedEndpoint? get activeEndpoint => _activeEndpoint;
  AuthUserDto? get currentUser => _currentUser;
  String? get activeSessionApiKey => _activeSessionApiKey;
  SessionAccessMode get accessMode => _accessMode;
  bool get isReadOnlySession => _accessMode.isReadOnly;
  bool get isServerDowngradedReadOnly =>
      _session?.serverDowngradedReadOnly ?? false;
  bool get canUnlockFullAdmin => _accessMode.canUnlockToAdmin;
  bool get isConnected => _session != null && rpcClient.isConnected;

  /// Refines the active adapter's [ServerCapabilities] with the live method
  /// set returned by `core.get_methods`.
  void refineLiveCapabilities(
    Set<String> liveMethods, {
    bool callerIsFullAdmin = true,
  }) {
    _adapter?.refineCapabilitiesWithLiveMethods(
      liveMethods,
      callerIsFullAdmin: callerIsFullAdmin,
    );
  }

  void _clearActiveSessionState() {
    _session = null;
    _lastDatasetSummaries = const [];
  }

  /// Connects to [profile] with TOFU certificate verification, negotiates the
  /// TrueNAS 25.10+/26.x adapter, and authenticates using either:
  /// - a newly provided [apiKey]
  /// - [username]/[password] with explicit [credentialMode] (decoupled from
  ///   [readOnlyMode] so users choose freely between device API key issuance,
  ///   hardware-keychain password saving, or volatile session-only auth)
  /// - or the API key / hardware-keychain password saved in [SecureVaultService].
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
    // Atomically drop any previous server session before starting a new
    // connection so a failed Server A -> Server B switch NEVER leaves orphaned
    // Server A metadata behind.
    _clearActiveSessionState();

    // Enforce transport-level Read-Only whitelist BEFORE login when requested,
    // guaranteeing zero writes (not even `api_key.create`) touch TrueNAS!
    rpcClient.readOnlyEnforced = readOnlyMode;

    final ResolvedEndpoint resolved;
    if (customTransport != null) {
      final host = profile.lanHost.trim().isEmpty
          ? 'demo.pooldeck.local'
          : profile.lanHost.trim();
      resolved = ResolvedEndpoint(
        wsUri: Uri(scheme: 'memory', host: host, path: '/api/current'),
        nativeWebUiUri: Uri(scheme: 'https', host: host),
        type: profile.isDemo ? ActiveEndpointType.demo : ActiveEndpointType.lan,
        displayHost: host,
      );
      await rpcClient.connectWithTransport(
        customTransport,
        displayUri: resolved.wsUri,
      );
    } else {
      resolved = await endpointResolver.resolve(profile);
      final serverKey = TofuCertVerifier.serverKeyFor(resolved.wsUri);
      final pinnedFingerprint =
          profile.useTls ? await vaultService.getPinnedFingerprint(serverKey) : null;

      await rpcClient.connect(
        resolved.wsUri,
        pinnedCertFingerprint: pinnedFingerprint,
      );
    }

    // TrueNAS 25.10+ requires authentication BEFORE `system.version` can be
    // called (`[ENOTAUTHENTICATED]`), so authenticate using a bootstrap V25
    // client first, then negotiate the exact versioned adapter.
    final bootstrapAdapter = TrueNasAdapterV25(
      rpcClient: rpcClient,
      version: TrueNasVersion.minimumSupported,
    );
    final hintVersion = TrueNasVersion.tryParse(profile.lastKnownServerVersion);
    final requestReconnectToken =
        hintVersion != null && hintVersion.isAtLeast(27, 0);

    AuthUserDto user;
    String? effectiveKey;
    String? passwordToPersist;
    int? provisionedApiKeyId;
    CredentialPersistenceMode effectiveCredentialMode;
    bool clearOldApiKey = false;
    bool clearOldPassword = false;

    try {
      if (reconnectToken != null && reconnectToken.trim().isNotEmpty) {
        effectiveCredentialMode = profile.credentialMode;
        user = await bootstrapAdapter.authenticateWithReconnectToken(
          reconnectToken.trim(),
        );
      } else if (apiKey != null && apiKey.trim().isNotEmpty) {
        effectiveKey = apiKey.trim();
        final requestedMode =
            credentialMode ?? CredentialPersistenceMode.saveApiKeyInKeychain;
        effectiveCredentialMode =
            requestedMode == CredentialPersistenceMode.sessionOnly
                ? CredentialPersistenceMode.sessionOnly
                : CredentialPersistenceMode.saveApiKeyInKeychain;
        if (effectiveCredentialMode == CredentialPersistenceMode.sessionOnly) {
          clearOldApiKey = credentialMode != null;
          clearOldPassword = credentialMode != null;
        } else {
          clearOldPassword = true;
        }
        user = await bootstrapAdapter.authenticateWithApiKey(
          effectiveKey,
          username: username ?? profile.username,
          requestReconnectToken: requestReconnectToken,
        );
      } else if (username != null &&
          username.isNotEmpty &&
          password != null &&
          password.isNotEmpty) {
        final requestedMode = credentialMode ??
            (readOnlyMode
                ? CredentialPersistenceMode.sessionOnly
                : CredentialPersistenceMode.issueDeviceApiKey);

        if (requestedMode == CredentialPersistenceMode.issueDeviceApiKey &&
            !readOnlyMode) {
          final provisioned =
              await bootstrapAdapter.authenticateWithPasswordAndIssueKey(
            username: username,
            password: password,
            deviceLabel: deviceLabel,
            otpToken: otpToken,
            requestReconnectToken: requestReconnectToken,
          );
          effectiveKey =
              provisioned.apiKey.isNotEmpty ? provisioned.apiKey : null;
          provisionedApiKeyId = provisioned.apiKeyId;
          user = provisioned.user;
          effectiveCredentialMode = effectiveKey != null
              ? CredentialPersistenceMode.issueDeviceApiKey
              : CredentialPersistenceMode.sessionOnly;
          clearOldPassword = true;
          // Revoke any previously provisioned PoolDeck API key for this profile
          // so repeated password logins never leak orphaned admin keys on TrueNAS.
          if (!profile.isDemo && provisionedApiKeyId != null) {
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
            if (previousKeyId != null && previousKeyId != provisionedApiKeyId) {
              try {
                await bootstrapAdapter.revokeApiKey(previousKeyId);
              } catch (_) {
                // Best-effort cleanup; ignore if already revoked server-side.
              }
            }
          }
        } else {
          // Zero writes to TrueNAS (`auth.login_ex` only — never calls `api_key.create`).
          user = await bootstrapAdapter.authenticateWithPasswordSessionOnly(
            username: username,
            password: password,
            otpToken: otpToken,
            requestReconnectToken: requestReconnectToken,
          );
          if (requestedMode ==
                  CredentialPersistenceMode.savePasswordInKeychain &&
              !vaultService.isUsingVolatileFallback) {
            effectiveCredentialMode =
                CredentialPersistenceMode.savePasswordInKeychain;
            passwordToPersist = password;
            clearOldApiKey = true;
          } else {
            effectiveCredentialMode = CredentialPersistenceMode.sessionOnly;
            if (credentialMode == CredentialPersistenceMode.sessionOnly) {
              clearOldApiKey = true;
              clearOldPassword = true;
            }
          }
        }
      } else {
        final savedKey = await vaultService.getApiKey(profile.id);
        if (savedKey != null && savedKey.isNotEmpty) {
          effectiveKey = savedKey;
          effectiveCredentialMode =
              profile.credentialMode == CredentialPersistenceMode.issueDeviceApiKey
                  ? CredentialPersistenceMode.issueDeviceApiKey
                  : CredentialPersistenceMode.saveApiKeyInKeychain;
          user = await bootstrapAdapter.authenticateWithApiKey(
            effectiveKey,
            username: profile.username,
            requestReconnectToken: requestReconnectToken,
          );
        } else {
          final savedPwd = await vaultService.getSavedPassword(profile.id);
          final savedUser = (username != null && username.isNotEmpty)
              ? username
              : profile.username;
          if (savedPwd != null &&
              savedPwd.isNotEmpty &&
              savedUser != null &&
              savedUser.isNotEmpty) {
            effectiveCredentialMode =
                CredentialPersistenceMode.savePasswordInKeychain;
            user = await bootstrapAdapter.authenticateWithPasswordSessionOnly(
              username: savedUser,
              password: savedPwd,
              otpToken: otpToken,
              requestReconnectToken: requestReconnectToken,
            );
          } else {
            await rpcClient.disconnect();
            throw const TrueNasAuthException(
              'No saved credential found for this NAS profile.',
            );
          }
        }
      }
    } catch (_) {
      _clearActiveSessionState();
      rpcClient.readOnlyEnforced = false;
      await rpcClient.disconnect();
      rethrow;
    }

    final TrueNasAdapter adapter;
    try {
      adapter = await adapterFactory.negotiate(rpcClient);
    } catch (_) {
      _clearActiveSessionState();
      rpcClient.readOnlyEnforced = false;
      await rpcClient.disconnect();
      rethrow;
    }

    // On first-ever connection to TrueNAS 27.0+ (`hintVersion == null`), we
    // waited for `system.version` before sending `login_options.reconnect_token`
    // so TrueNAS 25.10 never receives an unexpected 27.0 schema parameter. Now
    // that 27.0+ is confirmed, mint a reconnect_token immediately if missing.
    if (!profile.isDemo &&
        adapter.capabilities.version.isAtLeast(27, 0) &&
        bootstrapAdapter.lastReconnectToken == null) {
      try {
        if (effectiveKey != null && effectiveKey.isNotEmpty) {
          await bootstrapAdapter.authenticateWithApiKey(
            effectiveKey,
            username: username ?? profile.username,
            requestReconnectToken: true,
          );
        } else if (username != null &&
            username.isNotEmpty &&
            password != null &&
            password.isNotEmpty &&
            (otpToken == null || otpToken.trim().isEmpty)) {
          await bootstrapAdapter.authenticateWithPasswordSessionOnly(
            username: username,
            password: password,
            requestReconnectToken: true,
          );
        }
      } on PoolDeckException {
        // Non-fatal: session is already authenticated; reconnect token is optional.
      }
    }

    // Automatically detect TrueNAS server-side RBAC read-only users!
    // On TrueNAS 27.0+, when a FULL_ADMIN explicitly chooses Read-Only Mode,
    // also call `privilege.become_readonly` so the TrueNAS server enforces
    // READONLY_ADMINS privileges & redaction on this WebSocket connection.
    final SessionAccessMode resolvedMode;
    var serverDowngradedReadOnly = false;
    if (user.isServerReadOnly) {
      resolvedMode = SessionAccessMode.serverReadOnly;
      rpcClient.readOnlyEnforced = true;
    } else if (readOnlyMode) {
      resolvedMode = SessionAccessMode.clientReadOnly;
      rpcClient.readOnlyEnforced = true;
      if (adapter.capabilities.supportsPrivilegeBecomeReadOnly) {
        try {
          await adapter.becomeServerReadOnly();
          serverDowngradedReadOnly = true;
        } catch (_) {
          // Gracefully retain client-enforced read-only whitelist if unavailable.
        }
      }
    } else {
      resolvedMode = SessionAccessMode.fullAdmin;
      rpcClient.readOnlyEnforced = false;
    }

    if (!profile.isDemo && passwordToPersist != null) {
      try {
        await vaultService.savePassword(profile.id, passwordToPersist);
      } catch (_) {
        // OS Keychain write failed: safely downgrade to session-only without
        // aborting an already authenticated session.
        effectiveCredentialMode = CredentialPersistenceMode.sessionOnly;
      }
    }

    NasServerProfile? persistedProfile;
    if (!profile.isDemo) {
      try {
        final savedProfiles = await vaultService.loadProfiles();
        for (final p in savedProfiles) {
          if (p.id == profile.id) {
            persistedProfile = p;
            break;
          }
        }
      } catch (_) {}
    }

    // Preserve persisted client-side metadata (Scrutiny URL, remote failover
    // endpoint) when an in-memory reconnect/re-login passes an older profile copy.
    final incomingScrutiny = profile.scrutinyBaseUrl?.trim() ?? '';
    final mergedScrutiny = incomingScrutiny.isNotEmpty
        ? incomingScrutiny
        : persistedProfile?.scrutinyBaseUrl;
    final incomingRemote = profile.remoteHost?.trim() ?? '';
    final mergedRemoteHost = incomingRemote.isNotEmpty
        ? incomingRemote
        : persistedProfile?.remoteHost;
    final mergedRemotePort = incomingRemote.isNotEmpty
        ? profile.remotePort
        : (persistedProfile?.remotePort ?? profile.remotePort);

    final updatedProfile = profile.copyWith(
      username: user.username,
      apiKeyId: provisionedApiKeyId ?? profile.apiKeyId,
      defaultReadOnly: resolvedMode.isReadOnly,
      credentialMode: effectiveCredentialMode,
      lastConnectedAt: DateTime.now(),
      lastKnownServerVersion: adapter.capabilities.version.raw,
      scrutinyBaseUrl: mergedScrutiny,
      remoteHost: mergedRemoteHost,
      remotePort: mergedRemotePort,
    );

    if (!profile.isDemo) {
      await vaultService.saveProfile(updatedProfile);
      if (clearOldApiKey) {
        await vaultService.deleteApiKey(updatedProfile.id);
      }
      if (clearOldPassword) {
        await vaultService.deletePassword(updatedProfile.id);
      }
      if (effectiveKey != null &&
          effectiveKey.isNotEmpty &&
          effectiveCredentialMode != CredentialPersistenceMode.sessionOnly) {
        await vaultService.saveApiKey(updatedProfile.id, effectiveKey);
      }
    }

    _session = ActiveSession(
      sessionId: ++_nextSessionId,
      adapter: adapter,
      profile: updatedProfile,
      endpoint: resolved,
      currentUser: user,
      sessionApiKey: effectiveKey,
      accessMode: resolvedMode,
      serverDowngradedReadOnly: serverDowngradedReadOnly,
      reconnectToken: bootstrapAdapter.lastReconnectToken,
    );
  }

  /// Toggles client-enforced Read-Only Inspection Mode on/off for `FULL_ADMIN`
  /// sessions. Server-enforced `READONLY_ADMIN` sessions cannot be unlocked.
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

  /// TrueNAS 27.0+: Downgrades an already-connected `FULL_ADMIN` WebSocket
  /// session into server-enforced `READONLY_ADMINS` via `privilege.become_readonly`.
  Future<bool> downgradeCurrentSessionToServerReadOnly() async {
    final current = _session;
    if (current == null ||
        current.serverDowngradedReadOnly ||
        current.accessMode == SessionAccessMode.serverReadOnly ||
        !current.adapter.capabilities.supportsPrivilegeBecomeReadOnly) {
      return current?.serverDowngradedReadOnly ?? false;
    }
    try {
      await current.adapter.becomeServerReadOnly();
      if (_session?.sessionId == current.sessionId) {
        _session = _session!.copyWith(
          accessMode: SessionAccessMode.clientReadOnly,
          serverDowngradedReadOnly: true,
        );
        rpcClient.readOnlyEnforced = true;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> trustCertificateFingerprint({
    required Uri wsUri,
    required String sha256Fingerprint,
  }) async {
    final key = TofuCertVerifier.serverKeyFor(wsUri);
    await vaultService.savePinnedFingerprint(key, sha256Fingerprint);
  }

  /// Fetches official TrueNAS update availability independently with a 1-hour
  /// in-memory TTL cache so the main dashboard renders in ~200ms without
  /// waiting 1.5–2s on external update-server queries.
  Future<UpdateAvailabilityDto?> fetchOfficialUpdateCached({
    bool forceRefresh = false,
    Duration ttl = const Duration(hours: 1),
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    if (adapter == null || profile == null) return null;

    if (!forceRefresh &&
        _cachedOfficialUpdateServerId == profile.id &&
        _cachedOfficialUpdateAt != null &&
        DateTime.now().difference(_cachedOfficialUpdateAt!) < ttl) {
      return _cachedOfficialUpdate;
    }

    final result = await adapter.checkOfficialUpdate();
    _cachedOfficialUpdate = result;
    _cachedOfficialUpdateAt = DateTime.now();
    _cachedOfficialUpdateServerId = profile.id;
    return result;
  }

  Future<void> dismissAlert(String uuid);
  Future<void> grantServiceUidAccessToSpace({
    required String mountPath,
    required int uid,
    int? gid,
  });
}

class NasRepository extends _NasRepositoryBase
    with
        _NasRepositorySnapshotAndOps,
        _NasRepositoryStorageAndSpaces,
        _NasRepositoryAppsAndCatalog,
        _NasRepositoryFilesAndBackup {
  NasRepository({
    required super.rpcClient,
    required super.vaultService,
    required super.endpointResolver,
    super.configVaultService,
    super.adapterFactory,
    super.guardrailEvaluator,
    super.poolWizardUseCase,
    super.shareSpaceUseCase,
    super.timeMachineUseCase,
    super.diskReplacementUseCase,
    super.curatedAppsUseCase,
    super.configAuditUseCase,
  });

  static bool isWithinRootBoundary({
    required String targetPath,
    required String rootBoundary,
  }) {
    final root = DatasetWritePolicy.normalizeMountPath(rootBoundary);
    final target = DatasetWritePolicy.normalizeMountPath(targetPath);
    if (!DatasetWritePolicy.isSafeMntPath(root) ||
        !DatasetWritePolicy.isSafeMntPath(target)) {
      return false;
    }
    return DatasetWritePolicy.isSameOrDescendantPath(target, root);
  }
}
