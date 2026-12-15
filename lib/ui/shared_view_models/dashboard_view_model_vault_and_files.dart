part of 'dashboard_view_model.dart';

mixin _DashboardViewModelVaultAndFiles on _DashboardViewModelBase {
  // --- Official Config Vault, Declarative Diff & Local Notes ---

  @override
  Future<void> reloadConfigVault({
    String? serverIdOverride,
    bool notify = true,
  }) async {
    final serverId = serverIdOverride ??
        _snapshot?.serverProfile.id ??
        repository.activeProfile?.id;
    if (serverId == null) return;
    final results = await Future.wait<dynamic>([
      repository.configVaultService.loadBackups(serverId),
      repository.configVaultService.loadAuditSnapshots(serverId),
      repository.configVaultService.loadNotes(serverId),
      repository.configVaultService.loadCustomAppUrls(serverId),
      prefsStore.getString('ignored_audit_$serverId'),
    ]);
    _configBackups = results[0] as List<OfficialConfigBackupRecord>;
    _auditSnapshots = results[1] as List<ConfigAuditSnapshot>;
    _configNotes = results[2] as Map<String, ConfigNoteEntry>;
    _customAppUrls = results[3] as Map<String, String>;
    final rawIgnored = results[4] as String?;
    if (rawIgnored != null && rawIgnored.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawIgnored) as List<dynamic>;
        _ignoredAuditKeys = decoded.map((e) => e.toString()).toSet();
      } catch (_) {
        _ignoredAuditKeys = const {};
      }
    } else {
      _ignoredAuditKeys = const {};
    }
    if (notify) {
      notifyListeners();
    }
  }

  /// Lazily loads extended read-only deep security & custom-config telemetry
  /// when opening Config Vault (cached per server until [forceRefresh]).
  Future<void> loadDeepAuditContext({bool forceRefresh = false}) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null || !repository.isConnected) return;
    if (!forceRefresh &&
        _deepAuditContext != null &&
        _deepAuditServerId == serverId) {
      return;
    }
    if (_isLoadingDeepAudit) return;
    final gen = _sessionGeneration;
    _isLoadingDeepAudit = true;
    notifyListeners();
    try {
      final ctx = await repository.fetchDeepAuditContext();
      if (gen != _sessionGeneration || _disposed) return;
      _deepAuditContext = ctx;
      _deepAuditServerId = serverId;
    } catch (_) {
      // Keep graceful degradation if deep endpoints are restricted.
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _isLoadingDeepAudit = false;
        notifyListeners();
      }
    }
  }

  Future<void> toggleIgnoreAuditKey(String targetKey) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    final next = Set<String>.from(_ignoredAuditKeys);
    if (!next.remove(targetKey)) {
      next.add(targetKey);
    }
    _ignoredAuditKeys = next;
    notifyListeners();
    await prefsStore.setString(
      'ignored_audit_$serverId',
      jsonEncode(next.toList()..sort()),
      immediate: true,
    );
  }

  Future<OfficialConfigBackupRecord> downloadOfficialConfigBackup({
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
    String note = '',
  }) async {
    final snap = _snapshot;
    if (snap == null) {
      throw const TrueNasConnectionException('No live snapshot available.');
    }
    final record = await repository.downloadOfficialConfigBackup(
      currentSnapshot: snap,
      includeSecretSeed: includeSecretSeed,
      includePoolKeys: includePoolKeys,
      note: note,
    );
    await reloadConfigVault();
    return record;
  }

  Future<ConfigAuditSnapshot> captureAuditSnapshot() async {
    final snap = _snapshot;
    if (snap == null) {
      throw const TrueNasConnectionException('No live snapshot available.');
    }
    if (_deepAuditContext == null) {
      await loadDeepAuditContext();
    }
    final audit = await repository.captureAndSaveAuditSnapshot(
      snap,
      deepAudit: _deepAuditContext,
    );
    await reloadConfigVault();
    return audit;
  }

  Future<void> saveConfigNote({
    required String targetKey,
    required String label,
    required String note,
  }) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    if (note.trim().isEmpty) {
      await repository.configVaultService.deleteNote(
        serverId: serverId,
        targetKey: targetKey,
      );
    } else {
      await repository.configVaultService.saveNote(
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
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    await repository.configVaultService.updateBackupNote(
      serverId: serverId,
      backupId: backupId,
      note: note.trim(),
    );
    await reloadConfigVault();
  }

  Future<List<int>> readOfficialConfigBackupBytes(String backupId) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) {
      throw const TrueNasConnectionException('No active server profile.');
    }
    return repository.configVaultService.readOfficialBackupBytes(
      serverId: serverId,
      backupId: backupId,
    );
  }

  Future<File> exportOfficialConfigBackup({
    required String backupId,
    required String destinationPath,
  }) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) {
      throw const TrueNasConnectionException('No active server profile.');
    }
    return repository.configVaultService.exportOfficialBackup(
      serverId: serverId,
      backupId: backupId,
      destinationPath: destinationPath,
    );
  }

  Future<void> deleteOfficialConfigBackup(String backupId) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    await repository.configVaultService.deleteBackup(
      serverId: serverId,
      backupId: backupId,
    );
    await reloadConfigVault();
  }

  // --- App Fingerprints & Syncthing Encrypted Friend Backup ---

  List<DetectedAppMatch> get detectedScenarioApps {
    final apps = _snapshot?.installedApps ?? const <InstalledAppDto>[];
    return appFingerprintDetector.detectAll(apps);
  }

  List<DetectedAppMatch> detectedMatchesForApp(InstalledAppDto app) =>
      appFingerprintDetector.detectMatchesForApp(app);

  /// Returns user-bound custom reverse-proxy URL first, then TrueNAS's own
  /// `portals` URL, and finally derives `http://<activeHost>:<preferredWebPort>`
  /// for Custom Compose apps (which return empty `portals: {}` on TrueNAS 25.10).
  String? effectivePortalUrlFor(InstalledAppDto app) {
    final custom = _customAppUrls[app.name]?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    final native = app.primaryPortalUrl;
    if (native != null && native.isNotEmpty) return native;
    final webPort = app.preferredWebPort;
    final rawHost = _snapshot?.endpoint.displayHost;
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
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return;
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      await repository.configVaultService.deleteCustomAppUrl(
        serverId: serverId,
        appName: appName,
      );
    } else {
      final normalized =
          trimmed.startsWith('http://') || trimmed.startsWith('https://')
              ? trimmed
              : 'https://$trimmed';
      await repository.configVaultService.saveCustomAppUrl(
        serverId: serverId,
        appName: appName,
        url: normalized,
      );
    }
    await reloadConfigVault();
  }

  Future<void> saveSyncthingApiKey(String apiKey) async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null || apiKey.trim().isEmpty) return;
    await repository.vaultService
        .saveApiKey('syncthing_$serverId', apiKey.trim());
  }

  Future<String?> loadSyncthingApiKey() async {
    final serverId = _snapshot?.serverProfile.id ?? repository.activeProfile?.id;
    if (serverId == null) return null;
    return repository.vaultService.getApiKey('syncthing_$serverId');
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
    final snap = _snapshot;
    if (snap == null || snap.serverProfile.isDemo) {
      return _demoSyncthingClient;
    }
    final host = EndpointAddress.extractHost(snap.endpoint.displayHost);
    return HttpSyncthingRestClient(
      baseUri: Uri(
        scheme: useHttps ? 'https' : 'http',
        host: host,
        port: port,
      ),
      apiKey: apiKey,
      certVerifier: repository.rpcClient.certVerifier,
      pinnedCertFingerprint: pinnedCertFingerprint,
    );
  }

  Future<List<FileEntryDto>> listDirectory(String path) {
    return repository.listDirectory(path);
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
      repository.downloadSpaceFileBytes(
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
      repository.mkdirInSpace(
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
      repository.uploadFileToSpace(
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
      repository.uploadFileStreamToSpace(
        parentPath: parentPath,
        filename: filename,
        file: file,
        rootBoundary: rootBoundary,
        maxBytes: maxBytes,
      );

  // --- Official TrueNAS Catalog & Full App Lifecycle ---

  @override
  Future<void> loadOfficialCatalog({bool forceRefresh = false}) async {
    if (_isCatalogLoading) return;
    if (_catalogLoaded && !forceRefresh) return;
    final gen = _sessionGeneration;
    _isCatalogLoading = true;
    _catalogError = null;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchCatalogApps(),
        repository.fetchAppCategories().catchError((_) => const <String>[]),
      ]);
      if (gen != _sessionGeneration || _disposed) return;
      final apps = results[0] as List<CatalogAppSummaryDto>;
      final rawCats = results[1] as List<String>;
      // Real TrueNAS 25.10 `app.categories` may return `[]` even when 570 apps
      // are available — derive sorted categories directly from apps as fallback.
      final catSet = <String>{...rawCats};
      for (final a in apps) {
        catSet.addAll(a.categories);
      }
      final sortedCats = catSet.toList()..sort();
      _catalogApps = apps;
      _catalogCategories = sortedCats;
      _catalogLoaded = true;
      _catalogError = null;
    } catch (e) {
      if (gen != _sessionGeneration || _disposed) return;
      _catalogError = e.toString();
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _isCatalogLoading = false;
        notifyListeners();
      }
    }
  }


  /// Facade helpers isolating OS-bridge & transport services from UI widgets.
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

  Future<String?> getPinnedCertFingerprint(Uri uri) => repository.vaultService
      .getPinnedFingerprint(TofuCertVerifier.serverKeyFor(uri));

  Future<void> savePinnedCertFingerprint(Uri uri, String sha256Hex) =>
      repository.vaultService.savePinnedFingerprint(
        TofuCertVerifier.serverKeyFor(uri),
        sha256Hex,
      );
}
