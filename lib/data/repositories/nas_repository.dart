import 'dart:convert';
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

/// Repository owning the active TrueNAS session, Single-Source-of-Truth reads,
/// guardrail evaluations, and dry-run plan construction.
class NasRepository {
  NasRepository({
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

  /// Fetches a complete, Single-Source-of-Truth snapshot directly from TrueNAS.
  ///
  /// Pass [includeOfficialUpdate] = `false` (used by UI `DashboardViewModel`)
  /// to render core NAS health immediately and fetch updates asynchronously.
  Future<DashboardSnapshot> fetchDashboardSnapshot({
    bool includeOfficialUpdate = true,
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to a TrueNAS server.');
    }

    final results = await Future.wait<dynamic>([
      adapter.fetchSystemInfo(),
      adapter.fetchPools(),
      adapter.fetchDisks(),
      adapter.fetchDatasets(),
      adapter.fetchSmbShares(),
      adapter.fetchAlerts(),
      includeOfficialUpdate
          ? fetchOfficialUpdateCached()
          : Future<UpdateAvailabilityDto?>.value(
              _cachedOfficialUpdateServerId == profile.id
                  ? _cachedOfficialUpdate
                  : null,
            ),
      adapter.fetchLocalUsers().catchError((_) => const <NasUserDto>[]),
      adapter
          .fetchDockerStatus()
          .then<DockerStatusDto?>((v) => v)
          .catchError((_) => null),
      adapter.fetchInstalledApps().catchError((_) => const <InstalledAppDto>[]),
      adapter.fetchUsedAppPorts().catchError((_) => const <int>{}),
      adapter.fetchServices().catchError((_) => const <ServiceStatusDto>[]),
      adapter.fetchSnapshotTasks().catchError((_) => const <SnapshotTaskDto>[]),
      adapter.fetchScrubTasks().catchError((_) => const <ScrubTaskDto>[]),
      adapter
          .fetchUpsStatus()
          .then<UpsStatusDto?>((v) => v)
          .catchError((_) => null),
      adapter
          .fetchReplications()
          .catchError((_) => const <ReplicationSummaryDto>[]),
      adapter
          .fetchCloudSyncs()
          .catchError((_) => const <CloudSyncSummaryDto>[]),
      adapter.fetchVms().catchError((_) => const <VmSummaryDto>[]),
      adapter
          .fetchSecurityPosture()
          .then<SecurityPostureDto?>((v) => v)
          .catchError((_) => null),
      adapter
          .fetchSystemPulse()
          .then<SystemMetricsPulseDto?>((v) => v)
          .catchError((_) => null),
    ]);

    final systemInfo = results[0] as SystemInfoDto;
    final rawPools = results[1] as List<PoolDto>;
    final disks = results[2] as List<DiskDto>;
    final rawDatasets = results[3] as List<DatasetDto>;
    final smbShares = results[4] as List<SmbShareDto>;
    final alerts = results[5] as List<AlertDto>;
    final officialUpdate = results[6] as UpdateAvailabilityDto?;
    final localUsers = results[7] as List<NasUserDto>;
    final dockerStatus = results[8] as DockerStatusDto?;
    final installedApps = results[9] as List<InstalledAppDto>;
    final usedAppPorts = results[10] as Set<int>;
    final services = results[11] as List<ServiceStatusDto>;
    final snapshotTasks = results[12] as List<SnapshotTaskDto>;
    final scrubTasks = results[13] as List<ScrubTaskDto>;
    final upsStatus = results[14] as UpsStatusDto?;
    final replications = results[15] as List<ReplicationSummaryDto>;
    final cloudSyncs = results[16] as List<CloudSyncSummaryDto>;
    final vms = results[17] as List<VmSummaryDto>;
    final securityPosture = results[18] as SecurityPostureDto?;
    final rawPulse = results[19] as SystemMetricsPulseDto?;
    final systemPulse = rawPulse != null
        ? rawPulse.withSystemInfo(systemInfo)
        : SystemMetricsPulseDto(
            loadAvg: systemInfo.loadAvg,
            memTotalBytes: systemInfo.physMemBytes,
          );
    final familyUsers = localUsers
        .where((u) => !u.builtin && !u.isAdmin && !u.isPrivilegedAccount)
        .toList();

    // Index root pool datasets (e.g. `tank`) so PoolSummary reports effective
    // post-parity usable capacity matching SMB & the Pool Wizard.
    final rootDatasetByPool = <String, DatasetDto>{};
    for (final ds in rawDatasets) {
      if (!ds.name.contains('/')) {
        rootDatasetByPool[ds.name] = ds;
      }
    }

    final poolSummaries = rawPools
        .map(
          (pool) => PoolSummary(
            dto: pool,
            rootDataset: rootDatasetByPool[pool.name],
            guardrail: guardrailEvaluator.evaluatePool(
              pool: pool,
              baseWebUiUri: endpoint.nativeWebUiUri,
            ),
          ),
        )
        .toList();

    // Separate ZVOL block devices from filesystem datasets.
    // Keep internal `ix-apps`/`.system` datasets in read-only protected state
    // so All-Datasets Tree can isolate them cleanly into its collapsed System
    // Internal Datasets group (never exposed in Shared-First or mount pickers).
    final zvols = <DatasetDto>[];
    final filesystemDatasets = <DatasetDto>[];
    for (final ds in rawDatasets) {
      final isRootPool = !ds.name.contains('/');
      if (isRootPool) continue;
      if (ds.isZvol) {
        zvols.add(ds);
      } else {
        filesystemDatasets.add(ds);
      }
    }

    // Match every SMB share to its deepest matching filesystem mountpoint
    // (supporting exact dataset shares, multi-shares, subdirectory shares, and
    // shares placed directly beneath a pool root dataset).
    String normMount(String raw) => SharedSpaceViewItem.normalizePath(raw);
    final sharesByDatasetId = <String, List<SmbShareDto>>{};
    final sortedByMountDesc = List<DatasetDto>.from(filesystemDatasets)
      ..sort(
        (a, b) => normMount(b.mountpoint).length.compareTo(
          normMount(a.mountpoint).length,
        ),
      );
    final rootFallbackDatasets = <String, DatasetDto>{};
    for (final share in smbShares) {
      final sharePath = normMount(share.path);
      if (sharePath.isEmpty) continue;
      var matched = false;
      for (final ds in sortedByMountDesc) {
        final dsMount = normMount(ds.mountpoint);
        if (dsMount.isEmpty) continue;
        if (sharePath == dsMount || sharePath.startsWith('$dsMount/')) {
          sharesByDatasetId.putIfAbsent(ds.id, () => []).add(share);
          matched = true;
          break;
        }
      }
      if (!matched) {
        for (final rootDs in rootDatasetByPool.values) {
          final rootMount = normMount(rootDs.mountpoint);
          if (rootMount.isEmpty) continue;
          if (sharePath == rootMount || sharePath.startsWith('$rootMount/')) {
            rootFallbackDatasets[rootDs.id] = rootDs;
            sharesByDatasetId.putIfAbsent(rootDs.id, () => []).add(share);
            break;
          }
        }
      }
    }
    if (rootFallbackDatasets.isNotEmpty) {
      filesystemDatasets.addAll(rootFallbackDatasets.values);
    }

    // Performance optimization: ONLY fetch `filesystem.getacl` eagerly for
    // datasets that back at least one SMB share, are unlocked, and have a valid
    // mounted path (not 'none'/'legacy'), using bounded concurrency (6) so
    // 30+ dataset NAS systems load in ~5ms instead of N+1 sequential calls.
    // Non-SMB datasets can load ACL lazily on demand via [hydrateDatasetAcl].
    bool isMountablePath(String mountpoint) {
      final p = mountpoint.trim();
      return p.isNotEmpty && p != 'none' && p != 'legacy' && p.startsWith('/');
    }

    final eagerAclTargets = filesystemDatasets.where((ds) {
      final attached = sharesByDatasetId[ds.id];
      return attached != null &&
          attached.isNotEmpty &&
          !ds.locked &&
          isMountablePath(ds.mountpoint);
    }).toList(growable: false);

    final aclByDatasetId = <String, FilesystemAclDto?>{};
    const aclConcurrency = 6;
    for (var i = 0; i < eagerAclTargets.length; i += aclConcurrency) {
      final chunk = eagerAclTargets.skip(i).take(aclConcurrency).toList();
      final fetched = await Future.wait<FilesystemAclDto?>(
        chunk.map((ds) => adapter.fetchAcl(ds.mountpoint)),
      );
      for (var j = 0; j < chunk.length; j++) {
        aclByDatasetId[chunk[j].id] = fetched[j];
      }
    }

    final familyUids = familyUsers.map((u) => u.uid).toSet();
    final datasetSummaries = <DatasetSpaceSummary>[];
    for (final ds in filesystemDatasets) {
      final attachedShares = sharesByDatasetId[ds.id] ?? const <SmbShareDto>[];
      final dsMount = normMount(ds.mountpoint);
      final directShare = attachedShares.cast<SmbShareDto?>().firstWhere(
            (s) => s != null && normMount(s.path) == dsMount,
            orElse: () => attachedShares.isNotEmpty ? attachedShares.first : null,
          );
      final acl = aclByDatasetId[ds.id];
      final guardrail = guardrailEvaluator.evaluateDataset(
        dataset: ds,
        acl: acl,
        smbShare: directShare,
        baseWebUiUri: endpoint.nativeWebUiUri,
        familyUserUids: familyUids,
      );
      final decodedAccess = guardrail.isReadOnly
          ? const <int, FamilyAccessLevel>{}
          : shareSpaceUseCase.aclCompiler.decodeFromAcl(
              acl: acl,
              familyUsers: familyUsers,
            );
      datasetSummaries.add(
        DatasetSpaceSummary(
          dataset: ds,
          smbShare: directShare,
          smbShares: attachedShares,
          guardrail: guardrail,
          familyAccess: decodedAccess,
          acl: acl,
        ),
      );
    }

    _lastDatasetSummaries = List<DatasetSpaceSummary>.unmodifiable(
      datasetSummaries,
    );

    return DashboardSnapshot(
      serverProfile: _activeProfile ?? profile,
      endpoint: _activeEndpoint ?? endpoint,
      systemInfo: systemInfo,
      adapterName: adapter.capabilities.adapterName,
      pools: poolSummaries,
      disks: disks,
      datasets: datasetSummaries,
      alerts: alerts,
      localUsers: localUsers,
      officialUpdate: officialUpdate,
      dockerStatus: dockerStatus,
      installedApps: installedApps,
      usedAppPorts: usedAppPorts,
      services: services,
      snapshotTasks: snapshotTasks,
      zvols: zvols,
      allSmbShares: smbShares,
      scrubTasks: scrubTasks,
      upsStatus: upsStatus,
      replications: replications,
      cloudSyncs: cloudSyncs,
      vms: vms,
      securityPosture: securityPosture,
      systemPulse: systemPulse,
      fetchedAt: DateTime.now(),
    );
  }

  /// Lightweight read-only telemetry poll (1 single `reporting.get_data` RPC)
  /// powering fast System Pulse updates without re-fetching pools, disks,
  /// datasets, ACLs, shares, apps, or VMs.
  Future<SystemMetricsPulseDto?> fetchLiveSystemPulse({
    SystemInfoDto? fallbackSystemInfo,
    bool incremental = true,
  }) async {
    final adapter = _adapter;
    if (adapter == null || !rpcClient.isConnected) return null;
    final rawPulse = await adapter.fetchSystemPulse(incremental: incremental);
    if (rawPulse == null) return null;
    return fallbackSystemInfo != null
        ? rawPulse.withSystemInfo(fallbackSystemInfo)
        : rawPulse;
  }

  /// Lazily loads `filesystem.getacl` for a dataset (e.g. a non-SMB dataset
  /// selected in the detail inspector) and re-evaluates its guardrail & family
  /// access map.
  Future<DatasetSpaceSummary> hydrateDatasetAcl({
    required DatasetSpaceSummary summary,
    required List<NasUserDto> localUsers,
  }) async {
    final adapter = _adapter;
    final endpoint = _activeEndpoint;
    final ds = summary.dataset;
    final mp = ds.mountpoint.trim();
    if (adapter == null ||
        endpoint == null ||
        ds.locked ||
        mp.isEmpty ||
        mp == 'none' ||
        mp == 'legacy' ||
        !mp.startsWith('/')) {
      return summary;
    }
    final acl = await adapter.fetchAcl(mp);
    final familyUsers = localUsers
        .where((u) => !u.builtin && !u.isAdmin && !u.isPrivilegedAccount)
        .toList();
    final guardrail = guardrailEvaluator.evaluateDataset(
      dataset: ds,
      acl: acl,
      smbShare: summary.smbShare,
      baseWebUiUri: endpoint.nativeWebUiUri,
      familyUserUids: familyUsers.map((u) => u.uid).toSet(),
    );
    final decodedAccess = guardrail.isReadOnly
        ? const <int, FamilyAccessLevel>{}
        : shareSpaceUseCase.aclCompiler.decodeFromAcl(
            acl: acl,
            familyUsers: familyUsers,
          );
    return DatasetSpaceSummary(
      dataset: ds,
      smbShare: summary.smbShare,
      smbShares: summary.smbShares,
      guardrail: guardrail,
      familyAccess: decodedAccess,
      acl: acl,
    );
  }

  Future<void> dismissAlert(String uuid) async {
    final adapter = _adapter;
    if (adapter == null) return;
    await adapter.dismissAlert(uuid);
  }

  ExecutionPlan buildOfficialUpdatePlan(
    UpdateAvailabilityDto update, {
    bool reboot = false,
  }) {
    return ExecutionPlan(
      title: 'Apply Official TrueNAS Update (${update.newVersion ?? 'Latest'})',
      summary:
          'Download and stage the official update directly via TrueNAS middleware without modifying any system partitions.',
      steps: [
        ExecutionStep(
          plainTitle: 'Download & stage official TrueNAS update package',
          rpcMethod: 'update.run',
          rpcParamsPreview: [
            {'reboot': reboot},
          ],
          isDestructive: false,
        ),
      ],
      warnings: const [
        'Active SMB transfers may briefly pause if you later choose to reboot into the new boot environment.',
      ],
    );
  }

  Stream<TrueNasJobProgress> runOfficialUpdate({bool reboot = false}) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.startOfficialUpdate(reboot: reboot);
  }

  // --- M2 Orchestrated Write Operations ---

  Stream<TrueNasJobProgress> createPool({
    required String name,
    required PoolRedundancyProfile profile,
    required List<DiskDto> selectedDisks,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.createPool(
      name: name.trim(),
      vdevType: profile.rpcVdevType,
      diskNames: selectedDisks.map((d) => d.name).toList(),
    );
  }

  Stream<TrueNasJobProgress> wipeDisk(String diskName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.wipeDisk(diskName);
  }

  Future<NasUserDto> createFamilyMember({
    required String username,
    required String fullName,
    required String password,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.createFamilyUser(
      username: username.trim().toLowerCase(),
      fullName: fullName.trim(),
      password: password,
    );
  }

  /// Runs the 4-in-1 Shared Space wizard and yields user-friendly progress updates.
  Stream<TrueNasJobProgress> createSharedSpace(ShareSpaceRequest req) async* {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }

    yield TrueNasJobProgress(
      jobId: 1,
      method: 'pool.dataset.create',
      state: 'RUNNING',
      percent: 15,
      description: 'Creating dataset "${req.fullDatasetName}"...',
    );
    final createdDs = await adapter.createDataset(
      fullName: req.fullDatasetName,
      comments: req.managedComment,
      quotaBytes: req.quotaBytes,
    );
    final targetPath =
        createdDs.mountpoint.isNotEmpty ? createdDs.mountpoint : req.mountpoint;

    yield const TrueNasJobProgress(
      jobId: 2,
      method: 'filesystem.setacl',
      state: 'RUNNING',
      percent: 45,
      description: 'Applying Family Permission Matrix (NFSv4 ACL)...',
    );
    final dacl = shareSpaceUseCase.aclCompiler.compileNfs4Dacl(req.accessByUid);
    await for (final aclProgress in adapter.setFilesystemAcl(
      path: targetPath,
      dacl: dacl,
    )) {
      if (aclProgress.isFailed) {
        throw TrueNasConnectionException(
          'ACL update failed: ${aclProgress.error ?? aclProgress.state}',
        );
      }
    }

    yield TrueNasJobProgress(
      jobId: 3,
      method: 'sharing.smb.create',
      state: 'RUNNING',
      percent: 70,
      description: 'Publishing SMB folder "${req.spaceName.trim()}"...',
    );
    await adapter.createSmbShare(
      name: req.spaceName.trim(),
      path: targetPath,
      comment: req.managedComment,
    );

    yield const TrueNasJobProgress(
      jobId: 4,
      method: 'service.control',
      state: 'RUNNING',
      percent: 85,
      description: 'Ensuring Windows/Mac file sharing service is running...',
    );
    await adapter.ensureSmbServiceRunning();

    if (req.enableDailySnapshots) {
      yield const TrueNasJobProgress(
        jobId: 5,
        method: 'pool.snapshottask.create',
        state: 'RUNNING',
        percent: 95,
        description: 'Enabling daily Time-Machine snapshots...',
      );
      await adapter.createDailySnapshotTask(
        dataset: req.fullDatasetName,
        retentionDays: req.snapshotRetentionDays,
      );
    }

    yield TrueNasJobProgress(
      jobId: 5,
      method: 'share_space.create',
      state: 'SUCCESS',
      percent: 100,
      description: 'Shared space "${req.spaceName.trim()}" is ready to use!',
    );
  }

  /// Updates the Family Permission Matrix on a non-read-only Shared Space.
  ///
  /// Re-fetches the live ACL immediately before writing so concurrent edits or
  /// non-family app/service ACEs (e.g. `USER/GROUP 568 apps`) are never
  /// silently overwritten.
  Stream<TrueNasJobProgress> updateSpacePermissions({
    required DatasetSpaceSummary space,
    required Map<int, FamilyAccessLevel> accessByUid,
    bool recursive = true,
  }) async* {
    final adapter = _adapter;
    final endpoint = _activeEndpoint;
    if (adapter == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (space.guardrail.isReadOnly) {
      throw StateError(
        'Refused to modify read-only protected space "${space.dataset.name}".',
      );
    }

    // Re-read live ACL & re-evaluate guardrails right before writing to guard
    // against concurrent external changes or newly added app/service ACLs.
    final liveAcl = space.dataset.mountpoint.isNotEmpty
        ? await adapter.fetchAcl(space.dataset.mountpoint)
        : space.acl;
    final managedFamilyUids = <int>{
      ...space.familyAccess.keys,
      ...accessByUid.keys,
    };
    if (liveAcl != null) {
      final liveGuard = guardrailEvaluator.evaluateDataset(
        dataset: space.dataset,
        acl: liveAcl,
        smbShare: space.smbShare,
        baseWebUiUri: endpoint.nativeWebUiUri,
        familyUserUids: managedFamilyUids,
      );
      if (liveGuard.isReadOnly) {
        throw StateError(
          'ACL on "${space.dataset.name}" changed externally and is now read-only protected: ${liveGuard.reasons.join('; ')}',
        );
      }
    }

    final dacl = shareSpaceUseCase.aclCompiler.compileNfs4Dacl(
      accessByUid,
      existingAcl: liveAcl ?? space.acl,
      managedFamilyUids: managedFamilyUids,
    );
    yield* adapter.setFilesystemAcl(
      path: space.dataset.mountpoint,
      dacl: dacl,
      recursive: recursive,
    );
  }

  Future<void> updateFamilyUserPassword({
    required int userId,
    required String newPassword,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.updateFamilyUserPassword(
      userId: userId,
      newPassword: newPassword,
    );
  }

  Future<void> deleteFamilyUser(int userId) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.deleteFamilyUser(userId);
  }

  /// Safely deletes a PoolDeck-managed space or Time Machine temporary recovery
  /// clone without leaving orphaned ZFS datasets or dangling snapshot tasks:
  /// 1. Cleans up automatic `pool.snapshottask` schedules targeting this dataset
  /// 2. Unpublishes attached SMB shares (required by TrueNAS before dataset destroy)
  /// 3. Destroys the dataset with `recursive: true` so child Time-Machine
  ///    snapshots never abort deletion mid-way.
  Future<void> deleteManagedSpace(DatasetSpaceSummary space) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (!shareSpaceUseCase.canSafelyDeleteSpace(space)) {
      throw StateError(
        'Refused to delete external non-PoolDeck dataset "${space.dataset.id}".',
      );
    }
    try {
      final tasks = await adapter.fetchSnapshotTasks();
      for (final task in tasks) {
        if (task.dataset == space.dataset.id) {
          await adapter.deleteSnapshotTask(task.id);
        }
      }
    } catch (_) {
      // Proceed even if snapshot task inspection is unsupported.
    }
    for (final share in space.smbShares) {
      await adapter.deleteSmbShare(share.id);
    }
    await adapter.deleteDataset(space.dataset.id, recursive: true);
  }

  // --- M3 Time Machine Snapshots & Faulty Disk Replacement ---

  Future<SnapshotTimeMachineState> fetchDatasetTimeMachine(
    String dataset, {
    int snapshotLimit = 100,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    final results = await Future.wait<dynamic>([
      adapter.fetchSnapshots(dataset: dataset, limit: snapshotLimit),
      adapter.fetchSnapshotTasks(),
    ]);
    final snapshots = results[0] as List<SnapshotDto>;
    final allTasks = results[1] as List<SnapshotTaskDto>;
    final resolved = timeMachineUseCase.resolveTasksForDataset(
      dataset: dataset,
      allTasks: allTasks,
    );
    return SnapshotTimeMachineState(
      dataset: dataset,
      snapshots: snapshots,
      tasks: resolved.directTasks,
      inheritedTasks: resolved.inheritedTasks,
      activePreset: timeMachineUseCase.detectActivePreset(
        resolved.directTasks,
        inheritedTasks: resolved.inheritedTasks,
      ),
    );
  }

  Future<SnapshotDto> createManualSnapshot({
    required String dataset,
    required String name,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.createManualSnapshot(dataset: dataset, name: name);
  }

  Future<void> applyTimeMachinePreset({
    required String dataset,
    required TimeMachinePreset preset,
    required List<SnapshotTaskDto> existingTasks,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    // Atomic ordering: create replacement snapshot schedules FIRST before
    // deleting old tasks so a mid-flight network error never leaves a dataset
    // completely unprotected with 0 snapshot schedules.
    for (final spec in timeMachineUseCase.specsForPreset(preset)) {
      await adapter.createScheduledSnapshotTask(
        dataset: dataset,
        lifetimeValue: spec.lifetimeValue,
        lifetimeUnit: spec.lifetimeUnit,
        schedule: spec.schedule,
      );
    }
    for (final task in existingTasks) {
      await adapter.deleteSnapshotTask(task.id);
    }
  }

  Future<String> cloneSnapshotToRecoverySpace({
    required SnapshotDto snapshot,
    required String targetDataset,
    String? recoveryShareName,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.cloneSnapshot(
      snapshotId: snapshot.id,
      destinationDataset: targetDataset,
    );
    if (recoveryShareName != null && recoveryShareName.trim().isNotEmpty) {
      await adapter.createSmbShare(
        name: recoveryShareName.trim(),
        path: '/mnt/$targetDataset',
        comment: '[PoolDeck] Temporary snapshot recovery folder',
      );
      await adapter.ensureSmbServiceRunning();
    }
    return targetDataset;
  }

  Future<void> rollbackSnapshot({
    required String snapshotId,
    bool force = true,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.rollbackSnapshot(snapshotId: snapshotId, force: force);
  }

  Future<void> deleteSnapshot(String snapshotId) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.deleteSnapshot(snapshotId);
  }

  Future<void> offlinePoolDisk({
    required int poolId,
    required String label,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    await adapter.offlinePoolDisk(poolId: poolId, label: label);
  }

  Stream<TrueNasJobProgress> replacePoolDisk({
    required int poolId,
    required String label,
    required String newDiskIdentifier,
    bool force = false,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.replacePoolDisk(
      poolId: poolId,
      label: label,
      newDiskIdentifier: newDiskIdentifier,
      force: force,
    );
  }

  // --- M4 Docker Apps Engine, Curated Templates & Tailscale Remote Endpoint ---

  Stream<TrueNasJobProgress> configureAppsPool(String poolName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.configureAppsPool(poolName);
  }

  /// App-Space Storage Access Contract: non-destructively grants a curated
  /// non-root container's service UID/GID (e.g. Syncthing `apps` 568:568)
  /// inherited NFSv4 `MODIFY` access to a mounted shared space while preserving
  /// 100% of existing family and system ACEs.
  Future<void> grantServiceUidAccessToSpace({
    required String mountPath,
    required int uid,
    int? gid,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    final normalized = DatasetWritePolicy.normalizeMountPath(mountPath);
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on invalid mount path "$normalized".',
      );
    }
    // Defense-in-depth Layer 1: enforce DatasetWritePolicy against live snapshot.
    DatasetWritePolicy.assertAclPathsAllowed(
      paths: [normalized],
      datasets: _lastDatasetSummaries,
    );

    final liveAcl = await adapter.fetchAcl(normalized);
    if (liveAcl == null) return;
    final aclTypeUpper = liveAcl.aclType.toUpperCase();
    if (aclTypeUpper != 'NFS4') {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on non-NFSv4 ($aclTypeUpper) dataset "$normalized".',
      );
    }
    // Defense-in-depth Layer 2: even without a cached snapshot, refuse to touch
    // any live ACL containing explicit DENY ACEs or external directory UIDs.
    final hasDangerousComplexAce = liveAcl.entries.any(
      (e) =>
          e.type.toUpperCase() == 'DENY' ||
          (e.id != null && e.id! >= 100000) ||
          ((e.who ?? '').contains('\\')),
    );
    if (hasDangerousComplexAce) {
      throw ProtectedDatasetAclException(
        path: normalized,
        message:
            'Blocked automatic filesystem.setacl on "$normalized": complex native ACL (DENY / directory identity) detected.',
      );
    }

    final effectiveGid = gid ?? uid;
    final hasUidAce = liveAcl.entries.any(
      (e) =>
          e.tag.toUpperCase() == 'USER' &&
          e.id == uid &&
          e.type.toUpperCase() == 'ALLOW',
    );
    final hasGidAce = liveAcl.entries.any(
      (e) =>
          e.tag.toUpperCase() == 'GROUP' &&
          e.id == effectiveGid &&
          e.type.toUpperCase() == 'ALLOW',
    );
    if (hasUidAce && hasGidAce) return;

    final merged = liveAcl.entries.map((e) => e.toSetAclEntry()).toList();
    if (!hasUidAce) {
      merged.add({
        'tag': 'USER',
        'id': uid,
        'perms': {'BASIC': 'MODIFY'},
        'flags': {'BASIC': 'INHERIT'},
        'type': 'ALLOW',
      });
    }
    if (!hasGidAce) {
      merged.add({
        'tag': 'GROUP',
        'id': effectiveGid,
        'perms': {'BASIC': 'MODIFY'},
        'flags': {'BASIC': 'INHERIT'},
        'type': 'ALLOW',
      });
    }

    await for (final progress in adapter.setFilesystemAcl(
      path: normalized,
      dacl: merged,
      aclType: 'NFS4',
      recursive: true,
    )) {
      if (progress.isFailed) {
        throw TrueNasConnectionException(
          'Failed to grant app UID $uid access to "$normalized": '
          '${progress.error ?? progress.state}',
        );
      }
    }
  }

  Stream<TrueNasJobProgress> deployCustomComposeApp({
    required String appName,
    required String composeYaml,
    String? grantServiceUidMountPath,
    List<String> grantAclMountPaths = const [],
    int? serviceRunAsUid,
    int? serviceRunAsGid,
  }) async* {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    final allAclPaths = <String>{
      if (grantServiceUidMountPath != null &&
          grantServiceUidMountPath.startsWith('/mnt/'))
        grantServiceUidMountPath,
      for (final p in grantAclMountPaths)
        if (p.trim().startsWith('/mnt/')) p.trim(),
    };
    final effectiveUid = serviceRunAsUid ?? (grantAclMountPaths.isNotEmpty ? 568 : null);
    if (effectiveUid != null && allAclPaths.isNotEmpty) {
      for (final p in allAclPaths) {
        yield TrueNasJobProgress(
          jobId: 0,
          method: 'filesystem.setacl',
          state: 'RUNNING',
          percent: 15,
          description:
              'Granting app service account (UID $effectiveUid) access to $p...',
        );
        await grantServiceUidAccessToSpace(
          mountPath: p,
          uid: effectiveUid,
          gid: serviceRunAsGid ?? effectiveUid,
        );
      }
    }
    yield* adapter.createCustomComposeApp(
      appName: appName,
      composeYaml: composeYaml,
    );
  }

  Stream<TrueNasJobProgress> startApp(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.startApp(appName);
  }

  Stream<TrueNasJobProgress> stopApp(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.stopApp(appName);
  }

  Stream<TrueNasJobProgress> redeployApp(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.redeployApp(appName);
  }

  Stream<TrueNasJobProgress> upgradeApp(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.upgradeApp(appName);
  }

  ExecutionPlan planUpgradeAppsBulk(List<String> appNames) {
    final clean = appNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList(growable: false);
    return ExecutionPlan(
      title: 'Bulk Upgrade ${clean.length} TrueNAS Apps',
      summary:
          'Sequentially upgrades ${clean.join(', ')} via official TrueNAS 27.0+ app.upgrade_bulk job with a single consolidated status alert.',
      steps: [
        ExecutionStep(
          plainTitle:
              'Upgrade ${clean.length} application(s): ${clean.join(', ')}',
          rpcMethod: 'app.upgrade_bulk',
          rpcParamsPreview: [
            [
              for (final name in clean)
                {
                  'app_name': name,
                  'options': const {'app_version': 'latest'},
                },
            ],
          ],
        ),
      ],
      warnings: const [
        'Each app briefly restarts while pulling its latest container image; persistent volumes stay intact.',
      ],
    );
  }

  Stream<TrueNasJobProgress> upgradeAppsBulk(List<String> appNames) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.upgradeAppsBulk(appNames);
  }

  Future<List<String>> fetchAppContainerIds(String appName) async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchAppContainerIds(appName);
  }

  // --- Official TrueNAS Catalog, Full App Lifecycle & Container Logs ---

  Future<List<String>> fetchAppCategories() async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchAppCategories();
  }

  Future<List<CatalogAppSummaryDto>> fetchCatalogApps() async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.fetchCatalogApps();
  }

  Future<CatalogAppDetailsDto> fetchCatalogAppDetails({
    required String appName,
    String train = 'stable',
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.fetchCatalogAppDetails(appName: appName, train: train);
  }

  Stream<TrueNasJobProgress> syncOfficialCatalog() {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.syncCatalog();
  }

  Future<Map<String, dynamic>> fetchAppGpuChoices() async {
    final adapter = _adapter;
    if (adapter == null) return const {};
    return adapter.fetchAppGpuChoices();
  }

  /// Installs an official TrueNAS Catalog app, automatically granting non-root
  /// `apps` (`UID 568`) inherited NFSv4 access to any mounted PoolDeck spaces.
  Stream<TrueNasJobProgress> installCatalogApp({
    required String appName,
    required String catalogApp,
    String train = 'stable',
    String version = 'latest',
    required Map<String, dynamic> values,
    List<String> grantAclMountPaths = const [],
  }) async* {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    for (final rawPath in grantAclMountPaths) {
      final path = rawPath.trim();
      if (!path.startsWith('/mnt/')) continue;
      yield TrueNasJobProgress(
        jobId: 0,
        method: 'filesystem.setacl',
        state: 'RUNNING',
        percent: 12,
        description:
            'Granting app service account (UID 568) access to $path...',
      );
      await grantServiceUidAccessToSpace(mountPath: path, uid: 568, gid: 568);
    }
    yield* adapter.createCatalogApp(
      appName: appName,
      catalogApp: catalogApp,
      train: train,
      version: version,
      values: values,
    );
  }

  Future<AppUpgradeSummaryDto?> fetchAppUpgradeSummary(
    String appName, {
    String appVersion = 'latest',
  }) async {
    final adapter = _adapter;
    if (adapter == null) return null;
    return adapter.fetchAppUpgradeSummary(appName, appVersion: appVersion);
  }

  Future<List<String>> fetchAppRollbackVersions(String appName) async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchAppRollbackVersions(appName);
  }

  Stream<TrueNasJobProgress> rollbackApp({
    required String appName,
    required String appVersion,
    bool rollbackSnapshot = true,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.rollbackApp(
      appName: appName,
      appVersion: appVersion,
      rollbackSnapshot: rollbackSnapshot,
    );
  }

  Stream<TrueNasJobProgress> convertAppToCustom(String appName) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.convertAppToCustom(appName);
  }

  Future<Map<String, dynamic>> fetchAppConfig(String appName) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.fetchAppConfig(appName);
  }

  Stream<TrueNasJobProgress> updateAppConfig({
    required String appName,
    required Map<String, dynamic> payload,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.updateAppConfig(appName: appName, payload: payload);
  }

  Future<List<OutdatedAppImageDto>> fetchOutdatedAppImages(
    String appName,
  ) async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchOutdatedAppImages(appName);
  }

  Stream<TrueNasJobProgress> pullAppImagesAndRedeploy(
    String appName, {
    bool redeploy = true,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.pullAppImages(appName, redeploy: redeploy);
  }

  Future<List<ContainerInfoDto>> fetchAppContainers(String appName) async {
    final adapter = _adapter;
    if (adapter == null) return const [];
    return adapter.fetchAppContainers(appName);
  }

  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(
        const TrueNasConnectionException('Not connected to TrueNAS.'),
      );
    }
    return adapter.subscribeContainerLogs(
      appName: appName,
      containerId: containerId,
      tailLines: tailLines,
    );
  }

  Stream<TrueNasJobProgress> deleteApp(
    String appName, {
    bool removeImages = false,
  }) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    return adapter.deleteApp(appName, removeImages: removeImages);
  }

  /// Synchronizes edited profile metadata (name, LAN/remote endpoints, TLS,
  /// default access mode, credential mode) into the active session when the
  /// edited profile matches the currently connected server.
  void syncActiveProfile(NasServerProfile updated) {
    final active = _session?.profile;
    if (active == null || active.id != updated.id) return;
    _session = _session?.copyWith(profile: updated);
  }

  /// Saves a Tailscale MagicDNS / encrypted remote endpoint onto the active
  /// profile so PoolDeck automatically fails over from LAN to Remote outside home.
  Future<NasServerProfile?> updateActiveRemoteEndpoint({
    required String remoteHost,
    int remotePort = 443,
  }) async {
    final profile = _activeProfile;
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

  // --- Official Config Backup Vault, Declarative Audit & Local Notes ---

  /// Downloads an official TrueNAS configuration archive (`config.save` via
  /// `core.download`) using TOFU-pinned HTTPS/HTTP and saves it into
  /// [ConfigVaultService] with SHA-256 verification.
  Future<OfficialConfigBackupRecord> downloadOfficialConfigBackup({
    required DashboardSnapshot currentSnapshot,
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
    String note = '',
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (_accessMode == SessionAccessMode.serverReadOnly) {
      throw const TrueNasAuthException(
        'TrueNAS restricts config.save archive downloads to Full Admin accounts because backups can include encryption keys and secret seeds.',
      );
    }
    if (_accessMode == SessionAccessMode.clientReadOnly) {
      throw const ReadOnlySessionException('core.download(config.save)');
    }

    final ts = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${ts.year}${two(ts.month)}${two(ts.day)}-${two(ts.hour)}${two(ts.minute)}';
    final safeHost = currentSnapshot.systemInfo.hostname
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final ext = (includeSecretSeed || includePoolKeys) ? 'tar' : 'db';
    final filename = '$safeHost-${currentSnapshot.systemInfo.version}-$stamp.$ext';

    final ticket = await adapter.requestOfficialConfigBackupDownload(
      filename: filename,
      includeSecretSeed: includeSecretSeed,
      includePoolKeys: includePoolKeys,
    );

    // Wait for buffered config.save job via unified disconnect-aware job runner.
    await TrueNasJobRunner(rpcClient).awaitJobById(
      ticket.jobId,
      methodLabel: 'config.save',
      timeout: const Duration(seconds: 90),
    );

    final inMemoryDownload =
        rpcClient.activeTransport?.tryDownloadPath(ticket.downloadPath);
    if (inMemoryDownload != null) {
      final bytes = await inMemoryDownload;
      if (bytes.isEmpty) {
        throw const TrueNasConnectionException(
          'Downloaded TrueNAS config backup was empty.',
        );
      }
      return configVaultService.saveOfficialBackupBytes(
        serverId: profile.id,
        hostname: currentSnapshot.systemInfo.hostname,
        truenasVersion: currentSnapshot.systemInfo.version,
        filename: filename,
        bytes: bytes,
        includesSecretSeed: includeSecretSeed,
        includesPoolKeys: includePoolKeys,
        note: note,
      );
    }

    final downloadUri = endpoint.nativeWebUiUri.resolve(ticket.downloadPath);
    final serverKey = TofuCertVerifier.serverKeyFor(endpoint.wsUri);
    final pinnedFp =
        profile.useTls ? await vaultService.getPinnedFingerprint(serverKey) : null;

    TofuCertificateInfo? rejectedCert;
    final httpClient = profile.useTls
        ? rpcClient.certVerifier.createHttpClient(
            pinnedFingerprint: pinnedFp,
            connectionTimeout: const Duration(seconds: 20),
            onRejected: (info) => rejectedCert = info,
          )
        : (HttpClient()..connectionTimeout = const Duration(seconds: 20));

    try {
      const maxConfigBytes = 200 * 1024 * 1024;
      final req = await httpClient
          .getUrl(downloadUri)
          .timeout(const Duration(seconds: 30));
      req.followRedirects = false;
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != HttpStatus.ok) {
        throw TrueNasConnectionException(
          'Config backup download HTTP ${resp.statusCode} for $downloadUri',
        );
      }
      final builder = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in resp.timeout(const Duration(seconds: 45))) {
        total += chunk.length;
        if (total > maxConfigBytes) {
          throw const TrueNasConnectionException(
            'Downloaded TrueNAS config backup exceeded the 200 MB safety limit.',
          );
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        throw const TrueNasConnectionException(
          'Downloaded TrueNAS config backup was empty.',
        );
      }
      return await configVaultService.saveOfficialBackupBytes(
        serverId: profile.id,
        hostname: currentSnapshot.systemInfo.hostname,
        truenasVersion: currentSnapshot.systemInfo.version,
        filename: filename,
        bytes: bytes,
        includesSecretSeed: includeSecretSeed,
        includesPoolKeys: includePoolKeys,
        note: note,
      );
    } on HandshakeException catch (e) {
      if (rejectedCert != null) {
        if (pinnedFp == null || pinnedFp.isEmpty) {
          throw UntrustedCertificateException(
            rejectedCert!,
            wsUri: endpoint.wsUri,
          );
        }
        throw CertificateMismatchException(
          certificate: rejectedCert!,
          expectedFingerprint: pinnedFp,
          wsUri: endpoint.wsUri,
        );
      }
      throw TrueNasConnectionException(
        'TLS handshake failed downloading config backup from ${downloadUri.host}: ${e.message}',
        cause: e,
      );
    } finally {
      httpClient.close(force: true);
    }
  }

  Future<List<FileEntryDto>> listDirectory(String path, {int limit = 250}) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected.');
    }
    return adapter.listDirectory(path, limit: limit);
  }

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

  /// Downloads a single file under `/mnt/` via `core.download('filesystem.get')`
  /// over TOFU-pinned HTTPS/HTTP. Permitted in both Read-Only and Full Admin modes.
  Future<Uint8List> downloadSpaceFileBytes({
    required String remotePath,
    required String filename,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (!isWithinRootBoundary(
      targetPath: remotePath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'File download path violates space directory boundary.',
      );
    }

    final ticket = await adapter.requestFileDownload(
      path: remotePath,
      filename: filename,
    );

    final inMemoryDownload =
        rpcClient.activeTransport?.tryDownloadPath(ticket.downloadPath);
    if (inMemoryDownload != null) {
      final raw = await inMemoryDownload;
      if (raw.length > maxBytes) {
        throw TrueNasConnectionException(
          'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB inline limit.',
        );
      }
      return Uint8List.fromList(raw);
    }

    final downloadUri = endpoint.nativeWebUiUri.resolve(ticket.downloadPath);
    final serverKey = TofuCertVerifier.serverKeyFor(endpoint.wsUri);
    final pinnedFp =
        profile.useTls ? await vaultService.getPinnedFingerprint(serverKey) : null;

    TofuCertificateInfo? rejectedCert;
    final httpClient = profile.useTls
        ? rpcClient.certVerifier.createHttpClient(
            pinnedFingerprint: pinnedFp,
            connectionTimeout: const Duration(seconds: 20),
            onRejected: (info) => rejectedCert = info,
          )
        : (HttpClient()..connectionTimeout = const Duration(seconds: 20));

    try {
      final req = await httpClient
          .getUrl(downloadUri)
          .timeout(const Duration(seconds: 30));
      req.followRedirects = false;
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != HttpStatus.ok) {
        throw TrueNasConnectionException(
          'File download HTTP ${resp.statusCode} for $filename',
        );
      }
      final builder = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in resp.timeout(const Duration(seconds: 45))) {
        total += chunk.length;
        if (total > maxBytes) {
          throw TrueNasConnectionException(
            'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB inline limit.',
          );
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    } on HandshakeException catch (e) {
      if (rejectedCert != null) {
        if (pinnedFp == null || pinnedFp.isEmpty) {
          throw UntrustedCertificateException(
            rejectedCert!,
            wsUri: endpoint.wsUri,
          );
        }
        throw CertificateMismatchException(
          certificate: rejectedCert!,
          expectedFingerprint: pinnedFp,
          wsUri: endpoint.wsUri,
        );
      }
      throw TrueNasConnectionException(
        'TLS handshake failed downloading $filename: ${e.message}',
        cause: e,
      );
    } finally {
      httpClient.close(force: true);
    }
  }

  /// Creates a subdirectory inside an editable Shared Space via `filesystem.mkdir`
  /// (`raise_chmod_error: false` for NFSv4 RESTRICTED datasets).
  Future<void> mkdirInSpace({
    required String parentPath,
    required String folderName,
    required String rootBoundary,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (isReadOnlySession) {
      throw const ReadOnlySessionException('filesystem.mkdir');
    }
    final cleanName = folderName.trim();
    if (cleanName.isEmpty ||
        cleanName == '.' ||
        cleanName == '..' ||
        cleanName.contains('/') ||
        cleanName.contains(r'\') ||
        cleanName.contains('\x00')) {
      throw const TrueNasConnectionException(
        'Folder name cannot be empty or contain path separators.',
      );
    }
    final normParent = parentPath.endsWith('/') && parentPath.length > 1
        ? parentPath.substring(0, parentPath.length - 1)
        : parentPath.trim();
    final targetPath = '$normParent/$cleanName';
    if (!isWithinRootBoundary(
      targetPath: targetPath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'Target directory violates space directory boundary.',
      );
    }
    _assertSpacePathWritable(targetPath);
    await adapter.mkdirPath(targetPath);
  }

  void _assertSpacePathWritable(String targetPath) {
    if (!DatasetWritePolicy.isSafeMntPath(targetPath)) {
      throw const TrueNasConnectionException(
        'Target path is outside safe /mnt/ boundaries.',
      );
    }
    final norm = DatasetWritePolicy.normalizeMountPath(targetPath);
    final relDataset = norm.startsWith('/mnt/') ? norm.substring(5) : norm;
    if (isSystemInternalDatasetName(relDataset)) {
      throw StateError(
        'Refusing file write to TrueNAS system-internal dataset path "$targetPath".',
      );
    }
    if (_lastDatasetSummaries.isNotEmpty) {
      final policy = DatasetWritePolicy.evaluateMountPath(
        path: targetPath,
        datasets: _lastDatasetSummaries,
      );
      if (policy.isProtected) {
        throw StateError(
          'Refusing file write to Read-Only Protected dataset path "$targetPath".',
        );
      }
    }
  }

  /// Uploads a single file (<= 50 MB) to an editable Shared Space via official
  /// TrueNAS HTTP `POST /_upload` (`filesystem.put`) over TOFU-pinned HTTPS.
  Future<void> uploadFileToSpace({
    required String parentPath,
    required String filename,
    required Uint8List bytes,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (isReadOnlySession) {
      throw const ReadOnlySessionException('filesystem.put');
    }
    if (bytes.length > maxBytes) {
      throw TrueNasConnectionException(
        'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB upload limit.',
      );
    }
    final cleanName = filename.trim();
    if (cleanName.isEmpty ||
        cleanName == '.' ||
        cleanName == '..' ||
        cleanName.contains('/') ||
        cleanName.contains(r'\') ||
        cleanName.contains('\x00')) {
      throw const TrueNasConnectionException(
        'File name cannot be empty or contain path separators.',
      );
    }
    final normParent = parentPath.endsWith('/') && parentPath.length > 1
        ? parentPath.substring(0, parentPath.length - 1)
        : parentPath.trim();
    final targetPath = '$normParent/$cleanName';
    if (!isWithinRootBoundary(
      targetPath: targetPath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'Upload destination violates space directory boundary.',
      );
    }
    _assertSpacePathWritable(targetPath);

    await _uploadMultipartToTrueNas(
      rpcMethod: 'filesystem.put',
      rpcParams: [targetPath, const <String, dynamic>{}],
      filename: cleanName,
      bytes: bytes,
    );
  }

  /// Streams a local [file] (<= [maxBytes]) to an editable Shared Space without
  /// buffering the full file in RAM (prevents 4-5x heap amplification on mobile).
  Future<void> uploadFileStreamToSpace({
    required String parentPath,
    required String filename,
    required File file,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (isReadOnlySession) {
      throw const ReadOnlySessionException('filesystem.put');
    }
    final byteLen = await file.length();
    if (byteLen > maxBytes) {
      throw TrueNasConnectionException(
        'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB upload limit.',
      );
    }
    final cleanName = filename.trim();
    if (cleanName.isEmpty ||
        cleanName == '.' ||
        cleanName == '..' ||
        cleanName.contains('/') ||
        cleanName.contains(r'\') ||
        cleanName.contains('\x00')) {
      throw const TrueNasConnectionException(
        'File name cannot be empty or contain path separators.',
      );
    }
    final normParent = parentPath.endsWith('/') && parentPath.length > 1
        ? parentPath.substring(0, parentPath.length - 1)
        : parentPath.trim();
    final targetPath = '$normParent/$cleanName';
    if (!isWithinRootBoundary(
      targetPath: targetPath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'Upload destination violates space directory boundary.',
      );
    }
    _assertSpacePathWritable(targetPath);

    await _uploadMultipartToTrueNas(
      rpcMethod: 'filesystem.put',
      rpcParams: [targetPath, const <String, dynamic>{}],
      filename: cleanName,
      fileStream: file.openRead(),
      fileByteLength: byteLen,
    );
  }

  /// Builds a high-risk Dry-Run plan for restoring an official TrueNAS
  /// configuration archive (`.db` or `.tar`) via `POST /_upload` (`config.upload`).
  ExecutionPlan planUploadOfficialConfigBackup({
    required String filename,
    required int byteLength,
    required String hostname,
    required bool isZh,
  }) {
    final kb = (byteLength / 1024).toStringAsFixed(1);
    return ExecutionPlan(
      title: isZh ? '上传并恢复 TrueNAS 整机配置' : 'Upload & Restore TrueNAS Configuration',
      summary: isZh
          ? '将配置归档「$filename」($kb KB) 上传至 TrueNAS「$hostname」并覆盖当前全部系统配置。上传完成后 TrueNAS 将自动重启生效！'
          : 'Uploads "$filename" ($kb KB) to "$hostname", replacing all TrueNAS system configuration and triggering an automatic reboot.',
      warnings: [
        isZh
            ? '极高危：整机配置恢复会覆盖当前用户、共享、网络、服务与任务配置并立即重启 TrueNAS，请确认备份文件来自匹配版本且已完成二次核对。'
            : 'CRITICAL: Config restore overwrites users, shares, networking, services, and tasks, then reboots TrueNAS automatically.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? '经 TOFU HTTPS 上传配置归档 ($filename)'
              : 'Upload config archive ($filename) via TOFU HTTPS',
          rpcMethod: 'config.upload',
          rpcParamsPreview: [
            {'filename': filename, 'size_bytes': byteLength},
          ],
          isDestructive: true,
        ),
      ],
    );
  }

  /// Uploads a TrueNAS configuration archive (`.db` or `.tar`, <= 50 MB) via
  /// official HTTP `POST /_upload` (`config.upload`) over TOFU-pinned HTTPS.
  Future<void> uploadOfficialConfigBackup({
    required Uint8List bytes,
    required String filename,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    if (isReadOnlySession) {
      throw const ReadOnlySessionException('config.upload');
    }
    if (bytes.isEmpty) {
      throw const TrueNasConnectionException('Config archive cannot be empty.');
    }
    if (bytes.length > maxBytes) {
      throw TrueNasConnectionException(
        'Config archive exceeds the ${(maxBytes / (1024 * 1024)).round()} MB limit.',
      );
    }
    final cleanName = filename.trim().isEmpty ? 'truenas-config.tar' : filename.trim();
    await _uploadMultipartToTrueNas(
      rpcMethod: 'config.upload',
      rpcParams: const <dynamic>[],
      filename: cleanName,
      bytes: bytes,
    );
  }

  Future<void> _uploadMultipartToTrueNas({
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    Uint8List? bytes,
    Stream<List<int>>? fileStream,
    int? fileByteLength,
  }) async {
    assert(bytes != null || (fileStream != null && fileByteLength != null));
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (_adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (isReadOnlySession) {
      throw ReadOnlySessionException(rpcMethod);
    }

    final transport = rpcClient.activeTransport;
    if (transport != null && transport.supportsInMemoryHttp) {
      final List<int> memBytes = bytes ??
          await fileStream!
              .fold<BytesBuilder>(
                BytesBuilder(copy: false),
                (b, chunk) => b..add(chunk),
              )
              .then((b) => b.takeBytes());
      final memUpload = transport.tryUploadMultipart(
        rpcMethod: rpcMethod,
        rpcParams: rpcParams,
        filename: filename,
        bytes: memBytes,
      );
      if (memUpload != null) {
        final result = await memUpload;
        final rawJobId = result['job_id'];
        if (rawJobId is num) {
          await TrueNasJobRunner(rpcClient).awaitJobById(
            rawJobId.toInt(),
            methodLabel: rpcMethod,
            timeout: const Duration(seconds: 90),
            allowDisconnectAsReboot: rpcMethod == 'config.upload',
          );
        }
        return;
      }
    }

    // Tiered upload auth:
    // 1. If the session ALREADY holds a user-authorized API key, send it via
    //    `Authorization: Bearer` header (zero tokens in URL query string).
    // 2. For password-only sessions (no API key), request a single-use 60s
    //    ephemeral token via `auth.generate_token([60, {}, false, true])` so
    //    we NEVER secretly mint permanent orphaned API keys on TrueNAS.
    String? bearerKey =
        _activeSessionApiKey ?? await vaultService.getApiKey(profile.id);
    if ((bearerKey == null || bearerKey.isEmpty) && profile.isDemo) {
      bearerKey = '1-demo-pooldeck-key';
    }
    String? ephemeralToken;
    if (bearerKey == null || bearerKey.isEmpty) {
      try {
        final tokenResult = await rpcClient.call('auth.generate_token', [
          60,
          const <String, dynamic>{},
          false,
          true,
        ]);
        if (tokenResult is String && tokenResult.trim().isNotEmpty) {
          ephemeralToken = tokenResult.trim();
        }
      } catch (_) {
        // Handled below by TrueNasAuthException.
      }
    }
    if (ephemeralToken == null && (bearerKey == null || bearerKey.isEmpty)) {
      throw const TrueNasAuthException(
        'Uploading requires an authenticated Full Admin session token or API key.',
      );
    }

    final baseUploadUri = endpoint.nativeWebUiUri.resolve('/_upload');
    final uploadUri = ephemeralToken != null
        ? baseUploadUri.replace(
            queryParameters: <String, String>{
              ...baseUploadUri.queryParameters,
              'auth_token': ephemeralToken,
            },
          )
        : baseUploadUri;
    final serverKey = TofuCertVerifier.serverKeyFor(endpoint.wsUri);
    final pinnedFp =
        profile.useTls ? await vaultService.getPinnedFingerprint(serverKey) : null;

    TofuCertificateInfo? rejectedCert;
    final httpClient = profile.useTls
        ? rpcClient.certVerifier.createHttpClient(
            pinnedFingerprint: pinnedFp,
            connectionTimeout: const Duration(seconds: 30),
            onRejected: (info) => rejectedCert = info,
          )
        : (HttpClient()..connectionTimeout = const Duration(seconds: 30));

    final boundary = '----PoolDeckUpload${DateTime.now().microsecondsSinceEpoch}';
    final metaJson = jsonEncode({
      'method': rpcMethod,
      'params': rpcParams,
    });
    final safeHeaderFile =
        filename.replaceAll(RegExp(r'[\r\n"\\]'), '_').trim();
    final prefixBytes = utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="data"\r\n\r\n'
      '$metaJson\r\n'
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="file"; filename="${safeHeaderFile.isEmpty ? 'upload.bin' : safeHeaderFile}"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    );
    final suffixBytes = utf8.encode('\r\n--$boundary--\r\n');
    final totalLength =
        prefixBytes.length + (bytes?.length ?? fileByteLength!) + suffixBytes.length;

    try {
      final req = await httpClient
          .postUrl(uploadUri)
          .timeout(const Duration(seconds: 30));
      req.followRedirects = false;
      req.contentLength = totalLength;
      if (bearerKey != null && bearerKey.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerKey');
      }
      req.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      req.add(prefixBytes);
      if (fileStream != null) {
        await req
            .addStream(fileStream.timeout(const Duration(seconds: 45)))
            .timeout(const Duration(minutes: 3));
      } else {
        req.add(bytes!);
      }
      req.add(suffixBytes);
      final resp = await req.close().timeout(const Duration(seconds: 60));
      final respText = await utf8.decoder
          .bind(resp.timeout(const Duration(seconds: 45)))
          .join()
          .timeout(const Duration(seconds: 60));
      if (resp.statusCode != HttpStatus.ok) {
        throw TrueNasConnectionException(
          'Upload HTTP ${resp.statusCode}: $respText',
        );
      }
      final parsed = jsonDecode(respText);
      final jobId = parsed is Map ? (parsed['job_id'] as num?)?.toInt() : null;
      if (jobId != null) {
        await TrueNasJobRunner(rpcClient).awaitJobById(
          jobId,
          methodLabel: rpcMethod,
          timeout: const Duration(seconds: 120),
          // TrueNAS immediately reboots after accepting `config.upload`, so an
          // unexpected WS close during job tracking indicates expected reboot.
          allowDisconnectAsReboot: rpcMethod == 'config.upload',
        );
      }
    } on HandshakeException catch (e) {
      if (rejectedCert != null) {
        if (pinnedFp == null || pinnedFp.isEmpty) {
          throw UntrustedCertificateException(
            rejectedCert!,
            wsUri: endpoint.wsUri,
          );
        }
        throw CertificateMismatchException(
          certificate: rejectedCert!,
          expectedFingerprint: pinnedFp,
          wsUri: endpoint.wsUri,
        );
      }
      throw TrueNasConnectionException(
        'TLS handshake failed uploading $filename: ${e.message}',
        cause: e,
      );
    } finally {
      httpClient.close(force: true);
    }
  }

  ExecutionPlan buildPoolScrubPlan(PoolDto pool) {
    return ExecutionPlan(
      title: 'Start Storage Pool Scrub (${pool.name})',
      summary:
          'Starts an online ZFS Scrub check on pool "${pool.name}" to verify every data block checksum and automatically heal silent bit-rot using redundancy.',
      steps: [
        ExecutionStep(
          plainTitle: 'Start online ZFS Scrub on pool "${pool.name}"',
          rpcMethod: 'pool.scrub',
          rpcParamsPreview: [pool.id, 'START'],
        ),
      ],
      warnings: const [
        'Scrub runs safely in the background without taking shares offline, though disk activity may increase temporarily.',
      ],
    );
  }

  Stream<TrueNasJobProgress> startPoolScrub(int poolId) {
    final adapter = _adapter;
    if (adapter == null) {
      return Stream.error(const TrueNasConnectionException('Not connected.'));
    }
    return adapter.startPoolScrub(poolId);
  }

  ExecutionPlan buildRebootSystemPlan(String hostname) {
    return ExecutionPlan(
      title: 'Reboot TrueNAS Server ($hostname)',
      summary:
          'Gracefully stops shares and Docker apps, flushes ZFS caches, and restarts "$hostname".',
      steps: const [
        ExecutionStep(
          plainTitle: 'Reboot TrueNAS server',
          rpcMethod: 'system.reboot',
          rpcParamsPreview: ['PoolDeck admin reboot'],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'All SMB file shares, apps, and active connections will drop for 1–3 minutes while TrueNAS restarts.',
      ],
    );
  }

  Future<void> rebootSystem() async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected.');
    }
    await adapter.rebootSystem();
  }

  ExecutionPlan buildShutdownSystemPlan(String hostname) {
    return ExecutionPlan(
      title: 'Shut Down TrueNAS Server ($hostname)',
      summary:
          'Gracefully stops all services and powers off "$hostname". Physical access or Wake-on-LAN / IPMI will be required to turn it back on.',
      steps: const [
        ExecutionStep(
          plainTitle: 'Power off TrueNAS server',
          rpcMethod: 'system.shutdown',
          rpcParamsPreview: ['PoolDeck admin shutdown'],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'Once powered off, PoolDeck cannot wake the NAS remotely unless you have IPMI / Wake-on-LAN.',
      ],
    );
  }

  Future<void> shutdownSystem() async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected.');
    }
    await adapter.shutdownSystem();
  }

  /// Lazily loads extended read-only system audit telemetry for Config Vault
  /// without adding latency to the primary Overview dashboard refresh.
  Future<DeepAuditContextDto> fetchDeepAuditContext() async {
    final adapter = _adapter;
    if (adapter == null) return const DeepAuditContextDto();
    return adapter.fetchDeepAuditContext();
  }

  /// Lazily loads 24h temperature aggregates & thermal alerts for a single
  /// physical drive when the user opens Drive Hardware Details.
  Future<DiskThermalStatsDto?> fetchDiskThermalStats(String diskName) async {
    final adapter = _adapter;
    if (adapter == null) return null;
    return adapter.fetchDiskThermalStats(diskName);
  }

  Future<ConfigAuditSnapshot> captureAndSaveAuditSnapshot(
    DashboardSnapshot snapshot, {
    DeepAuditContextDto? deepAudit,
  }) async {
    final effectiveDeep = deepAudit ?? await fetchDeepAuditContext();
    final audit = configAuditUseCase.captureSnapshot(
      snapshot,
      snapshotTasks: snapshot.snapshotTasks,
      services: snapshot.services,
      deepAudit: effectiveDeep,
    );
    await configVaultService.saveAuditSnapshot(audit);
    return audit;
  }

  Future<void> revokeActiveDeviceApiKey() async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final keyId = profile?.apiKeyId;
    if (adapter == null ||
        profile == null ||
        keyId == null ||
        profile.isDemo ||
        isReadOnlySession) {
      return;
    }
    try {
      await adapter.revokeApiKey(keyId);
    } catch (_) {
      // Ignore if already revoked server-side.
    }
    await vaultService.deleteApiKey(profile.id);
  }

  Future<void> disconnect({bool revokeApiKey = false}) async {
    if (revokeApiKey) {
      await revokeActiveDeviceApiKey();
    }
    rpcClient.readOnlyEnforced = false;
    await rpcClient.disconnect();
    _clearActiveSessionState();
  }
}
