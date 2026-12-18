import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/data/services/os_bridge/android_saf_export_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/platform_file_picker_bridge.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

extension DashboardViewModelVaultAndFiles on DashboardViewModel {
  // --- Official Config Vault, Declarative Diff & Local Notes ---

  Future<void> reloadConfigVault({
    String? serverIdOverride,
    bool notify = true,
  }) async {
    final gen = sessionGeneration;
    final serverId = serverIdOverride ??
        snapshot?.serverProfile.id ??
        sessionRepository.activeProfile?.id;
    if (serverId == null) return;
    List<OfficialConfigBackupRecord> loadedBackups = const [];
    ConfigVaultErrorKind errorKind = ConfigVaultErrorKind.none;
    String? errorDetail;
    try {
      loadedBackups = await sessionRepository.configVaultService.loadBackups(serverId);
    } on ConfigVaultKeychainUnavailableException catch (e) {
      errorKind = ConfigVaultErrorKind.keychainUnavailable;
      errorDetail = e.message;
    } on ConfigVaultIntegrityException catch (e) {
      errorKind = ConfigVaultErrorKind.integrityMismatch;
      errorDetail = e.message;
    }

    final results = await Future.wait<dynamic>([
      sessionRepository.configVaultService.loadAuditSnapshots(serverId),
      sessionRepository.configVaultService.loadNotes(serverId),
      sessionRepository.configVaultService.loadCustomAppUrls(serverId),
      prefsStore.getString('ignored_audit_$serverId'),
    ]);
    if (!isCurrentGeneration(gen)) return;
    auxState.configBackups = loadedBackups;
    auxState.configVaultErrorKind = errorKind;
    auxState.configVaultErrorDetail = errorDetail;
    auxState.auditSnapshots = results[0] as List<ConfigAuditSnapshot>;
    auxState.configNotes = results[1] as Map<String, ConfigNoteEntry>;
    auxState.customAppUrls = results[2] as Map<String, String>;
    final rawIgnored = results[3] as String?;
    if (rawIgnored != null && rawIgnored.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawIgnored) as List<dynamic>;
        auxState.ignoredAuditKeys = decoded.map((e) => e.toString()).toSet();
      } catch (_) {
        auxState.ignoredAuditKeys = const {};
      }
    } else {
      auxState.ignoredAuditKeys = const {};
    }
    if (notify) {
      notifyStateChanged();
    }
  }

  /// Lazily loads extended read-only deep security & custom-config telemetry
  /// when opening Config Vault (cached per server until [forceRefresh]).
  Future<void> loadDeepAuditContext({bool forceRefresh = false}) async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null || !sessionRepository.isConnected) return;
    if (!forceRefresh &&
        auxState.deepAuditContext != null &&
        auxState.deepAuditServerId == serverId) {
      return;
    }
    if (auxState.isLoadingDeepAudit) return;
    final gen = sessionGeneration;
    auxState.isLoadingDeepAudit = true;
    notifyStateChanged();
    try {
      final ctx = await snapshotRepository.fetchDeepAuditContext();
      if (!isCurrentGeneration(gen)) return;
      auxState.deepAuditContext = ctx;
      auxState.deepAuditServerId = serverId;
    } catch (_) {
      // Keep graceful degradation if deep endpoints are restricted.
    } finally {
      if (isCurrentGeneration(gen)) {
        auxState.isLoadingDeepAudit = false;
        notifyStateChanged();
      }
    }
  }

  Future<void> toggleIgnoreAuditKey(String targetKey) async {
    final gen = sessionGeneration;
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) return;
    final next = Set<String>.from(auxState.ignoredAuditKeys);
    if (!next.remove(targetKey)) {
      next.add(targetKey);
    }
    auxState.ignoredAuditKeys = next;
    notifyStateChanged();
    await prefsStore.setString(
      'ignored_audit_$serverId',
      jsonEncode(next.toList()..sort()),
      immediate: true,
    );
    if (!isCurrentGeneration(gen)) return;
  }

  Future<({String filename, List<int> bytes})>
      downloadRawOfficialConfigBackupBytes({
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
  }) {
    final snap = snapshot;
    if (snap == null) {
      throw const TrueNasConnectionException('No live snapshot available.');
    }
    return filesRepository.downloadRawOfficialConfigBackupBytes(
      currentSnapshot: snap,
      includeSecretSeed: includeSecretSeed,
      includePoolKeys: includePoolKeys,
    );
  }

  Future<File> writeExportedBackupFile({
    required String destinationPath,
    required List<int> bytes,
    required bool containsSecrets,
  }) {
    final serverId = snapshot?.serverProfile.id ??
        sessionRepository.activeProfile?.id ??
        'direct_export';
    return sessionRepository.configVaultService.writeExportedBackupFile(
      serverId: serverId,
      destinationPath: destinationPath,
      bytes: bytes,
      containsSecrets: containsSecrets,
    );
  }

  Future<String?> resolveConfigVaultDirectoryPath() {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) return Future.value(null);
    return sessionRepository.configVaultService.resolveServerVaultDirectoryPath(
      serverId,
    );
  }

  Future<OfficialConfigBackupRecord> downloadOfficialConfigBackup({
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
    String note = '',
  }) async {
    final gen = sessionGeneration;
    final snap = snapshot;
    if (snap == null) {
      throw const TrueNasConnectionException('No live snapshot available.');
    }
    final record = await filesRepository.downloadOfficialConfigBackup(
      currentSnapshot: snap,
      includeSecretSeed: includeSecretSeed,
      includePoolKeys: includePoolKeys,
      note: note,
    );
    if (isCurrentGeneration(gen)) {
      await reloadConfigVault();
    }
    return record;
  }

  Future<ConfigAuditSnapshot> captureAuditSnapshot() async {
    final gen = sessionGeneration;
    final snap = snapshot;
    if (snap == null) {
      throw const TrueNasConnectionException('No live snapshot available.');
    }
    if (auxState.deepAuditContext == null) {
      await loadDeepAuditContext();
    }
    if (!isCurrentGeneration(gen)) {
      throw const TrueNasConnectionException('Session changed during audit capture.');
    }
    final audit = await filesRepository.captureAndSaveAuditSnapshot(
      snap,
      deepAudit: auxState.deepAuditContext,
    );
    if (isCurrentGeneration(gen)) {
      await reloadConfigVault();
    }
    return audit;
  }

  Future<void> saveConfigNote({
    required String targetKey,
    required String label,
    required String note,
  }) async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) return;
    if (note.trim().isEmpty) {
      await sessionRepository.configVaultService.deleteNote(
        serverId: serverId,
        targetKey: targetKey,
      );
    } else {
      await sessionRepository.configVaultService.saveNote(
        serverId: serverId,
        entry: ConfigNoteEntry(
          targetKey: targetKey,
          label: label,
          note: note.trim(),
          updatedAt: DateTime.now(),
        ),
      );
    }
    await reloadConfigVault();
  }

  Future<void> updateBackupNote(String backupId, String note) async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) return;
    await sessionRepository.configVaultService.updateBackupNote(
      serverId: serverId,
      backupId: backupId,
      note: note.trim(),
    );
    await reloadConfigVault();
  }

  Future<List<int>> readOfficialConfigBackupBytes(String backupId) async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) {
      throw const TrueNasConnectionException('No active server profile.');
    }
    return sessionRepository.configVaultService.readOfficialBackupBytes(
      serverId: serverId,
      backupId: backupId,
    );
  }

  Future<File> exportOfficialConfigBackup({
    required String backupId,
    required String destinationPath,
  }) async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) {
      throw const TrueNasConnectionException('No active server profile.');
    }
    return sessionRepository.configVaultService.exportOfficialBackup(
      serverId: serverId,
      backupId: backupId,
      destinationPath: destinationPath,
    );
  }

  Future<void> deleteOfficialConfigBackup(String backupId) async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) return;
    await sessionRepository.configVaultService.deleteBackup(
      serverId: serverId,
      backupId: backupId,
    );
    await reloadConfigVault();
  }

  // --- App Fingerprints & Syncthing Encrypted Friend Backup ---

  List<DetectedAppMatch> get detectedScenarioApps {
    final apps = snapshot?.installedApps ?? const <InstalledAppDto>[];
    return appFingerprintDetector.detectAll(apps);
  }

  List<DetectedAppMatch> detectedMatchesForApp(InstalledAppDto app) =>
      appFingerprintDetector.detectMatchesForApp(app);

  /// Returns user-bound custom reverse-proxy URL first, then TrueNAS's own
  /// `portals` URL, and finally derives `http://<activeHost>:<preferredWebPort>`
  /// for Custom Compose apps (which return empty `portals: {}` on TrueNAS 25.10).
  String? effectivePortalUrlFor(InstalledAppDto app) {
    final custom = auxState.customAppUrls[app.name]?.trim();
    if (OsBridgeService.isSafeHttpUrlString(custom)) return custom;
    final native = app.primaryPortalUrl;
    if (OsBridgeService.isSafeHttpUrlString(native)) return native;
    final webPort = app.preferredWebPort;
    final rawHost = snapshot?.endpoint.displayHost;
    if (webPort != null && rawHost != null && rawHost.isNotEmpty) {
      final parsed = EndpointAddress.tryParse(rawHost, defaultPort: webPort);
      if (parsed != null && parsed.host.isNotEmpty) {
        final formattedHost =
            parsed.host.contains(':') ? '[${parsed.host}]' : parsed.host;
        return 'http://$formattedHost:$webPort';
      }
    }
    return null;
  }

  Future<void> saveCustomAppUrl({
    required String appName,
    required String url,
  }) async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) return;
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      await sessionRepository.configVaultService.deleteCustomAppUrl(
        serverId: serverId,
        appName: appName,
      );
    } else {
      final normalized =
          trimmed.startsWith('http://') || trimmed.startsWith('https://')
              ? trimmed
              : 'https://$trimmed';
      if (!OsBridgeService.isSafeHttpUrlString(normalized)) {
        throw ArgumentError(
          'Invalid HTTP/HTTPS URL for app "$appName": "$trimmed"',
        );
      }
      await sessionRepository.configVaultService.saveCustomAppUrl(
        serverId: serverId,
        appName: appName,
        url: normalized,
      );
    }
    await reloadConfigVault();
  }

  Future<void> saveSyncthingApiKey(String apiKey) async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null || apiKey.trim().isEmpty) return;
    await sessionRepository.vaultService
        .saveApiKey('syncthing_$serverId', apiKey.trim());
  }

  Future<String?> loadSyncthingApiKey() async {
    final serverId = snapshot?.serverProfile.id ?? sessionRepository.activeProfile?.id;
    if (serverId == null) return null;
    return sessionRepository.vaultService.getApiKey('syncthing_$serverId');
  }

  /// Creates a [SyncthingRestClient] targeting either the live NAS Syncthing
  /// endpoint (`https://` with TOFU pinning or LAN `http://`) or the in-memory
  /// Demo client in Demo Mode.
  SyncthingRestClient buildSyncthingClient({
    required String apiKey,
    int port = 8384,
    bool useHttps = false,
    String? pinnedCertFingerprint,
  }) {
    final snap = snapshot;
    if (snap == null || snap.serverProfile.isDemo) {
      return auxState.demoSyncthingClient;
    }
    final host = EndpointAddress.extractHost(snap.endpoint.displayHost);
    return HttpSyncthingRestClient(
      baseUri: Uri(
        scheme: useHttps ? 'https' : 'http',
        host: host,
        port: port,
      ),
      apiKey: apiKey,
      certVerifier: sessionRepository.rpcClient.certVerifier,
      pinnedCertFingerprint: pinnedCertFingerprint,
    );
  }

  Future<List<FileEntryDto>> listDirectory(String path) {
    return filesRepository.listDirectory(path);
  }

  /// Whether file uploads and directory creation are permitted inside [space].
  /// Strictly requires Full Admin AND non-read-only guardrail protection.
  bool canWriteToSpaceFiles(DatasetSpaceSummary space) =>
      !isReadOnlySession && !space.guardrail.isReadOnly;

  Future<Uint8List> downloadSpaceFileBytes({
    required String remotePath,
    required String filename,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      filesRepository.downloadSpaceFileBytes(
        remotePath: remotePath,
        filename: filename,
        rootBoundary: rootBoundary,
        maxBytes: maxBytes,
      );

  Future<void> mkdirInSpace({
    required String parentPath,
    required String folderName,
    required String rootBoundary,
  }) =>
      filesRepository.mkdirInSpace(
        parentPath: parentPath,
        folderName: folderName,
        rootBoundary: rootBoundary,
      );

  Future<void> uploadFileToSpace({
    required String parentPath,
    required String filename,
    required Uint8List bytes,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      filesRepository.uploadFileToSpace(
        parentPath: parentPath,
        filename: filename,
        bytes: bytes,
        rootBoundary: rootBoundary,
        maxBytes: maxBytes,
      );

  Future<void> uploadFileStreamToSpace({
    required String parentPath,
    required String filename,
    required File file,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      filesRepository.uploadFileStreamToSpace(
        parentPath: parentPath,
        filename: filename,
        file: file,
        rootBoundary: rootBoundary,
        maxBytes: maxBytes,
      );

  ExecutionPlan planUploadOfficialConfigBackup({
    required String filename,
    required int byteLength,
    required String hostname,
  }) =>
      filesRepository.planUploadOfficialConfigBackup(
        filename: filename,
        byteLength: byteLength,
        hostname: hostname,
      );

  Future<void> uploadOfficialConfigBackup({
    required Uint8List bytes,
    required String filename,
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      filesRepository.uploadOfficialConfigBackup(
        bytes: bytes,
        filename: filename,
        maxBytes: maxBytes,
      );

  // --- Official TrueNAS Catalog & Full App Lifecycle ---

  Future<void> loadOfficialCatalog({bool forceRefresh = false}) async {
    if (auxState.isCatalogLoading) return;
    if (auxState.catalogLoaded && !forceRefresh) return;
    final gen = sessionGeneration;
    auxState.isCatalogLoading = true;
    auxState.catalogError = null;
    notifyStateChanged();
    try {
      final results = await Future.wait<dynamic>([
        appsRepository.fetchCatalogApps(),
        appsRepository.fetchAppCategories().catchError((_) => const <String>[]),
      ]);
      if (!isCurrentGeneration(gen)) return;
      final apps = results[0] as List<CatalogAppSummaryDto>;
      final rawCats = results[1] as List<String>;
      // Real TrueNAS 25.10 `app.categories` may return `[]` even when 570 apps
      // are available — derive sorted categories directly from apps as fallback.
      final catSet = <String>{...rawCats};
      for (final a in apps) {
        catSet.addAll(a.categories);
      }
      final sortedCats = catSet.toList()..sort();
      auxState.catalogApps = apps;
      auxState.catalogCategories = sortedCats;
      auxState.catalogLoaded = true;
      auxState.catalogError = null;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      auxState.catalogError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        auxState.isCatalogLoading = false;
        notifyStateChanged();
      }
    }
  }


  /// Facade helpers isolating OS-bridge & transport services from UI widgets.
  Future<({bool usedNative, String? path})> pickSaveFileLocation({
    required String suggestedName,
    String? initialDirectory,
    String? confirmButtonText,
  }) =>
      filePickerBridge.pickSaveLocation(
        suggestedName: suggestedName,
        initialDirectory: initialDirectory,
        confirmButtonText: confirmButtonText,
      );

  Future<({bool usedNative, PickedNativeFile? file})> pickOpenLocalFile({
    String? typeGroupLabel,
    List<String> allowedExtensions = const [],
    String? confirmButtonText,
  }) =>
      filePickerBridge.pickOpenFile(
        typeGroupLabel: typeGroupLabel,
        allowedExtensions: allowedExtensions,
        confirmButtonText: confirmButtonText,
      );

  Future<String?> exportBytesWithAndroidSaf({
    required String filename,
    required String mimeType,
    required Uint8List bytes,
  }) =>
      AndroidPlatformSecurityBridge.exportBytesWithSaf(
        filename: filename,
        mimeType: mimeType,
        bytes: bytes,
      );

  Future<({String name, Uint8List bytes})?> pickFileBytesWithAndroidSaf({
    List<String> mimeTypes = const ['*/*'],
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      AndroidPlatformSecurityBridge.pickFileBytesWithSaf(
        mimeTypes: mimeTypes,
        maxBytes: maxBytes,
      );

  Future<({String name, String path, int size})?>
      pickFileToCacheWithAndroidSaf({
    List<String> mimeTypes = const ['*/*'],
    int maxBytes = 50 * 1024 * 1024,
  }) =>
      AndroidPlatformSecurityBridge.pickFileToCacheWithSaf(
        mimeTypes: mimeTypes,
        maxBytes: maxBytes,
      );

  Future<String> resolveDefaultBackupExportDirectory() =>
      LocalFileConfigVaultService.resolveDefaultExportDirectory();

  Future<String?> getPinnedCertFingerprint(Uri uri) => sessionRepository.vaultService
      .getPinnedFingerprint(TofuCertVerifier.serverKeyFor(uri));

  Future<void> savePinnedCertFingerprint(Uri uri, String sha256Hex) =>
      sessionRepository.vaultService.savePinnedFingerprint(
        TofuCertVerifier.serverKeyFor(uri),
        sha256Hex,
      );
}
