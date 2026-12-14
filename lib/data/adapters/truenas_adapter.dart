import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';

/// Result returned after authenticating via admin username/password and
/// minting a dedicated device-scoped TrueNAS API key.
class ProvisionedApiKeyResult {
  const ProvisionedApiKeyResult({
    required this.apiKey,
    required this.user,
    this.apiKeyId,
  });

  final String apiKey;
  final AuthUserDto user;
  final int? apiKeyId;
}

/// Version-isolated contract encapsulating all TrueNAS middleware operations.
abstract interface class TrueNasAdapter {
  ServerCapabilities get capabilities;

  TrueNasApiDialect get dialect;

  /// Refines version-derived [capabilities] with the live `core.get_methods` set.
  void refineCapabilitiesWithLiveMethods(
    Set<String> liveMethods, {
    bool callerIsFullAdmin = true,
  });

  /// Volatile short-lived TrueNAS 27.0+ reconnect token issued by the latest
  /// `auth.login_ex` call, or `null` when unavailable.
  String? get lastReconnectToken;

  /// Logs in with a previously issued or manually pasted API key.
  Future<AuthUserDto> authenticateWithApiKey(
    String apiKey, {
    String? username,
    bool requestReconnectToken = false,
  });

  /// Authenticates once with admin credentials (optionally completing a 2FA
  /// OTP challenge), mints a dedicated device-scoped API key via `api_key.create`,
  /// and returns the key so the password can be discarded immediately.
  Future<ProvisionedApiKeyResult> authenticateWithPasswordAndIssueKey({
    required String username,
    required String password,
    required String deviceLabel,
    String? otpToken,
    bool requestReconnectToken = false,
  });

  /// Authenticates for the current WebSocket session ONLY (zero writes — does
  /// NOT call `api_key.create`), used when the user selects Read-Only Mode.
  /// Throws [TwoFactorRequiredException] if 2FA is active and [otpToken] is null.
  Future<AuthUserDto> authenticateWithPasswordSessionOnly({
    required String username,
    required String password,
    String? otpToken,
    bool requestReconnectToken = false,
  });

  /// Re-authenticates on a fresh WebSocket using a TrueNAS 27.0+ short-lived
  /// `TOKEN_PLAIN` reconnect token (rotating the token when renewed).
  Future<AuthUserDto> authenticateWithReconnectToken(String token);

  /// TrueNAS 27.0+: Irreversibly downgrades the current WebSocket session to
  /// server-enforced `READONLY_ADMINS` via `privilege.become_readonly`.
  Future<void> becomeServerReadOnly();

  /// Revokes a PoolDeck-provisioned API key on TrueNAS (`api_key.delete`).
  Future<void> revokeApiKey(int apiKeyId);

  Future<SystemInfoDto> fetchSystemInfo();

  Future<List<AlertDto>> fetchAlerts();

  Future<void> dismissAlert(String uuid);

  /// Returns null when the endpoint is unavailable (graceful degradation).
  Future<UpdateAvailabilityDto?> checkOfficialUpdate();

  /// Streams official TrueNAS update progress via `update.update` job.
  Stream<TrueNasJobProgress> startOfficialUpdate({bool reboot = false});

  Future<List<PoolDto>> fetchPools();

  /// Fetches all disks enriched with unused flags and optional temperatures.
  Future<List<DiskDto>> fetchDisks();

  /// Lazily fetches 24h temperature aggregates (`disk.temperature_agg`) and
  /// thermal alerts (`disk.temperature_alerts`) for a single physical drive.
  Future<DiskThermalStatsDto?> fetchDiskThermalStats(String diskName);

  Future<List<DatasetDto>> fetchDatasets();

  Future<List<SmbShareDto>> fetchSmbShares();

  /// Returns null if ACL inspection fails on an unsupported mountpoint.
  Future<FilesystemAclDto?> fetchAcl(String path);

  /// Subscribes to real-time TrueNAS alert changes.
  Stream<Map<String, dynamic>> subscribeAlerts();

  // --- M2 Storage Pool, Family Users & Shared Space Mutations ---

  /// Creates a new ZFS storage pool and streams async job progress.
  Stream<TrueNasJobProgress> createPool({
    required String name,
    required String vdevType,
    required List<String> diskNames,
    bool encryption = false,
  });

  /// Quick-wipes partition tables / stale ZFS labels on an unused disk (`disk.wipe`).
  Stream<TrueNasJobProgress> wipeDisk(String diskName, {String mode = 'QUICK'});

  /// Lists non-builtin local users (family members + local admins).
  Future<List<NasUserDto>> fetchLocalUsers();

  /// Creates a new local family member account with SMB access enabled.
  Future<NasUserDto> createFamilyUser({
    required String username,
    required String fullName,
    required String password,
  });

  /// Updates the password for a local non-builtin family member account.
  Future<void> updateFamilyUserPassword({
    required int userId,
    required String newPassword,
  });

  /// Deletes a local non-builtin family member account.
  Future<void> deleteFamilyUser(int userId);

  /// Creates a child ZFS dataset configured for SMB sharing.
  Future<DatasetDto> createDataset({
    required String fullName,
    required String comments,
    int? quotaBytes,
  });

  /// Deletes a ZFS dataset (used ONLY for PoolDeck-managed spaces & temp clones).
  Future<void> deleteDataset(String datasetId, {bool recursive = false});

  /// Applies an NFSv4 or POSIX1E ACL to [path] via async `filesystem.setacl` job.
  Stream<TrueNasJobProgress> setFilesystemAcl({
    required String path,
    required List<Map<String, dynamic>> dacl,
    String aclType = 'NFS4',
    bool recursive = true,
  });

  /// Creates an SMB share pointing to [path].
  Future<SmbShareDto> createSmbShare({
    required String name,
    required String path,
    required String comment,
    bool accessBasedShareEnumeration = true,
  });

  /// Deletes an SMB share by numeric ID.
  Future<void> deleteSmbShare(int shareId);

  /// Ensures the TrueNAS SMB (cifs) service is enabled on boot and running.
  Future<void> ensureSmbServiceRunning();

  /// Schedules a daily ZFS snapshot task ("Time Machine protection").
  Future<void> createDailySnapshotTask({
    required String dataset,
    int retentionDays = 14,
  });

  // --- M3 Time Machine Snapshots & Faulty Disk Replacement ---

  Future<List<SnapshotDto>> fetchSnapshots({
    String? dataset,
    int limit = 100,
  });

  Future<SnapshotDto> createManualSnapshot({
    required String dataset,
    required String name,
    bool recursive = false,
  });

  /// Safe-first recovery: clones [snapshotId] to a temporary read-only/browsable
  /// dataset without overwriting live files.
  Future<void> cloneSnapshot({
    required String snapshotId,
    required String destinationDataset,
  });

  /// Destructive in-place rollback of a dataset to [snapshotId].
  Future<void> rollbackSnapshot({
    required String snapshotId,
    bool force = false,
  });

  /// Permanently deletes a single ZFS snapshot (`pool.snapshot.delete`).
  Future<void> deleteSnapshot(String snapshotId);

  Future<List<SnapshotTaskDto>> fetchSnapshotTasks({String? dataset});

  Future<void> createScheduledSnapshotTask({
    required String dataset,
    required int lifetimeValue,
    required String lifetimeUnit,
    required Map<String, dynamic> schedule,
    bool recursive = true,
  });

  Future<void> deleteSnapshotTask(int taskId);

  /// Takes a failing disk safely offline before physical removal (`pool.offline`).
  Future<void> offlinePoolDisk({
    required int poolId,
    required String label,
  });

  /// Replaces a faulty/removed disk member (`label` = ZFS GUID) with
  /// [newDiskIdentifier] (TrueNAS `disk.identifier`, e.g. `{serial}FOO`)
  /// and streams live ZFS resilvering progress (`pool.replace`).
  Stream<TrueNasJobProgress> replacePoolDisk({
    required int poolId,
    required String label,
    required String newDiskIdentifier,
    bool force = false,
  });

  // --- M4 Docker Apps Engine & Audited Custom Compose Templates ---

  Future<DockerStatusDto> fetchDockerStatus();

  /// Initializes or changes the TrueNAS Docker Apps pool (`docker.update`).
  Stream<TrueNasJobProgress> configureAppsPool(String poolName);

  Future<List<InstalledAppDto>> fetchInstalledApps();

  Future<Set<int>> fetchUsedAppPorts();

  /// Deploys a pinned, audited Custom Docker Compose application (`app.create`).
  Stream<TrueNasJobProgress> createCustomComposeApp({
    required String appName,
    required String composeYaml,
  });

  Stream<TrueNasJobProgress> startApp(String appName);

  Stream<TrueNasJobProgress> stopApp(String appName);

  Stream<TrueNasJobProgress> redeployApp(String appName);

  Stream<TrueNasJobProgress> upgradeApp(String appName);

  Future<List<String>> fetchAppContainerIds(String appName);

  Stream<TrueNasJobProgress> deleteApp(
    String appName, {
    bool removeImages = false,
    bool forceRemoveCustomApp = true,
  });

  // --- Official Config Backup & Service Inspection ---

  Future<List<ServiceStatusDto>> fetchServices();

  /// Requests a buffered official TrueNAS config archive via `core.download`
  /// (`config.save`), returning the authenticated download path & job ID.
  Future<ConfigDownloadTicketDto> requestOfficialConfigBackupDownload({
    required String filename,
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
  });

  // --- Production Ops, Scrub, Virtualization & Security Posture (Read-Only) ---

  Future<List<ScrubTaskDto>> fetchScrubTasks();

  Future<UpsStatusDto?> fetchUpsStatus();

  Future<List<ReplicationSummaryDto>> fetchReplications();

  Future<List<CloudSyncSummaryDto>> fetchCloudSyncs();

  Future<List<VmSummaryDto>> fetchVms();

  Future<SecurityPostureDto> fetchSecurityPosture();

  /// Lazily fetches extended read-only system audit telemetry (`certificate.query`,
  /// `system.general.config`, `alertservice.query`, `interface.query`, `cronjob.query`,
  /// `initshutdownscript.query`, `sharing.nfs.query`) for Config Vault deep checks.
  Future<DeepAuditContextDto> fetchDeepAuditContext();

  // --- Real-Time System Pulse ---

  /// Fetches recent CPU, Memory/ZFS ARC, and Network interface telemetry via
  /// `reporting.get_data` (gracefully degrades to `loadAvg`-only when unsupported).
  /// When [incremental] is `true` and a rolling baseline already exists, uses
  /// a compact 2-minute `[start, end]` window (~15 KB vs ~369 KB).
  Future<SystemMetricsPulseDto?> fetchSystemPulse({
    SystemInfoDto? systemInfo,
    bool incremental = false,
  });

  /// Lists directory contents in strict read-only mode via `filesystem.listdir`.
  Future<List<FileEntryDto>> listDirectory(String path, {int limit = 250});

  /// Starts an on-demand ZFS scrub integrity check on [poolId] (`pool.scrub`).
  Stream<TrueNasJobProgress> startPoolScrub(int poolId);

  /// Cleanly reboots the TrueNAS host (`system.reboot`).
  Future<void> rebootSystem({String reason = 'PoolDeck admin reboot'});

  /// Cleanly powers off the TrueNAS host (`system.shutdown`).
  Future<void> shutdownSystem({String reason = 'PoolDeck admin shutdown'});

  // --- Official Catalog, Container Logs & File Operations ---

  Future<List<String>> fetchAppCategories();

  Future<List<CatalogAppSummaryDto>> fetchCatalogApps();

  Future<CatalogAppDetailsDto> fetchCatalogAppDetails({
    required String appName,
    String train = 'stable',
  });

  Stream<TrueNasJobProgress> syncCatalog();

  Future<Map<String, dynamic>> fetchAppGpuChoices();

  Stream<TrueNasJobProgress> createCatalogApp({
    required String appName,
    required String catalogApp,
    String train = 'stable',
    String version = 'latest',
    required Map<String, dynamic> values,
  });

  Future<AppUpgradeSummaryDto?> fetchAppUpgradeSummary(
    String appName, {
    String appVersion = 'latest',
  });

  /// TrueNAS 27.0+: Upgrades multiple installed apps sequentially via official
  /// `app.upgrade_bulk` async job.
  Stream<TrueNasJobProgress> upgradeAppsBulk(List<String> appNames);

  Future<List<String>> fetchAppRollbackVersions(String appName);

  Stream<TrueNasJobProgress> rollbackApp({
    required String appName,
    required String appVersion,
    bool rollbackSnapshot = true,
  });

  Stream<TrueNasJobProgress> convertAppToCustom(String appName);

  /// Fetches the live configuration map for an installed app (`app.config`).
  Future<Map<String, dynamic>> fetchAppConfig(String appName);

  /// Updates an installed app's configuration or Custom Compose YAML (`app.update`).
  Stream<TrueNasJobProgress> updateAppConfig({
    required String appName,
    required Map<String, dynamic> payload,
  });

  Future<List<OutdatedAppImageDto>> fetchOutdatedAppImages(String appName);

  Stream<TrueNasJobProgress> pullAppImages(
    String appName, {
    bool redeploy = true,
  });

  Future<List<ContainerInfoDto>> fetchAppContainers(String appName);

  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  });

  Future<FileStatDto> statPath(String path);

  Future<void> mkdirPath(String path);

  Future<ConfigDownloadTicketDto> requestFileDownload({
    required String path,
    required String filename,
  });
}
