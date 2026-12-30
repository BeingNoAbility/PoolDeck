import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

/// Lazy-loaded ViewModel for sharing, accounts, pool lifecycle, and TrueNAS
/// 27.0+ TrueSearch / WebShare / Native S3 services.
class SharingAndPoolViewModel extends SessionScopedViewModel {
  SharingAndPoolViewModel({
    required this.repository,
    required this.dashboardViewModel,
  });

  final SharingAndPoolRepository repository;
  final DashboardViewModel dashboardViewModel;

  // SMB presets & TrueNAS 27.0+ live SMB status
  List<SmbPresetDto> _smbPresets = const [];
  bool _smbPresetsLoaded = false;
  SmbLiveStatusDto? _smbLiveStatus;
  bool _loadingSmbStatus = false;
  bool? _loadedSupportsSmbStatus;
  bool? _loadedSupportsTrueSearch;
  bool? _loadedSupportsWebShare;
  bool? _loadedSupportsNativeS3;

  // NFS & Block Storage
  bool _loadingNfsAndBlock = false;
  bool _nfsAndBlockLoaded = false;
  String? _nfsError;
  List<NfsShareDto> _nfsShares = const [];
  BlockStorageMonitorDto _blockMonitor = const BlockStorageMonitorDto();

  // Accounts & Groups
  bool _loadingAccounts = false;
  bool _accountsLoaded = false;
  String? _accountsError;
  Map<String, String> _shellChoices = const {};
  List<NasGroupDto> _groups = const [];

  // Pool lifecycle helpers
  bool _loadingImportablePools = false;
  List<ImportablePoolDto> _importablePools = const [];
  final Map<int, bool> _poolUpgradedCache = {};

  // TrueNAS 27.0+ TrueSearch & WebShare
  TrueSearchStatusDto? _trueSearchStatus;
  bool _loadingWebShare = false;
  bool _webShareLoaded = false;
  String? _webShareError;
  WebShareConfigDto? _webShareConfig;
  List<WebShareEntryDto> _webShares = const [];

  // TrueNAS 27.0+ Native S3 Object Storage
  bool _loadingS3 = false;
  bool _s3Loaded = false;
  String? _s3Error;
  S3GlobalConfigDto? _s3Config;
  List<S3BucketDto> _s3Buckets = const [];
  List<S3AccessKeyDto> _s3AccessKeys = const [];

  // --- Getters ---
  bool get isReadOnlySession => repository.isReadOnlySession;

  List<SmbPresetDto> get smbPresets => _smbPresets;
  bool get supportsSmbStatus =>
      _loadedSupportsSmbStatus ?? repository.supportsSmbStatus;
  bool get supportsTrueSearch =>
      _loadedSupportsTrueSearch ?? repository.supportsTrueSearch;
  bool get supportsWebShare =>
      _loadedSupportsWebShare ?? repository.supportsWebShare;
  bool get supportsNativeS3 =>
      _loadedSupportsNativeS3 ?? repository.supportsNativeS3;
  SmbLiveStatusDto? get smbLiveStatus => _smbLiveStatus;
  bool get loadingSmbStatus => _loadingSmbStatus;

  TrueSearchStatusDto? get trueSearchStatus => _trueSearchStatus;
  bool get loadingWebShare => _loadingWebShare;
  bool get webShareLoaded => _webShareLoaded;
  String? get webShareError => _webShareError;
  WebShareConfigDto? get webShareConfig => _webShareConfig;
  List<WebShareEntryDto> get webShares => _webShares;

  bool get loadingS3 => _loadingS3;
  bool get s3Loaded => _s3Loaded;
  String? get s3Error => _s3Error;
  S3GlobalConfigDto? get s3Config => _s3Config;
  List<S3BucketDto> get s3Buckets => _s3Buckets;
  List<S3AccessKeyDto> get s3AccessKeys => _s3AccessKeys;
  bool get loadingNfsAndBlock => _loadingNfsAndBlock;
  bool get nfsAndBlockLoaded => _nfsAndBlockLoaded;
  String? get nfsError => _nfsError;
  List<NfsShareDto> get nfsShares => _nfsShares;
  BlockStorageMonitorDto get blockMonitor => _blockMonitor;

  bool get loadingAccounts => _loadingAccounts;
  bool get accountsLoaded => _accountsLoaded;
  String? get accountsError => _accountsError;
  Map<String, String> get shellChoices => _shellChoices;
  List<NasGroupDto> get groups => _groups;

  bool get loadingImportablePools => _loadingImportablePools;
  List<ImportablePoolDto> get importablePools => _importablePools;
  bool? isPoolUpgraded(int poolId) => _poolUpgradedCache[poolId];

  @override
  void onClearState() {
    _smbPresets = const [];
    _smbPresetsLoaded = false;
    _smbLiveStatus = null;
    _loadingSmbStatus = false;
    _loadedSupportsSmbStatus = null;
    _loadedSupportsTrueSearch = null;
    _loadedSupportsWebShare = null;
    _loadedSupportsNativeS3 = null;
    _loadingNfsAndBlock = false;
    _nfsAndBlockLoaded = false;
    _nfsError = null;
    _nfsShares = const [];
    _blockMonitor = const BlockStorageMonitorDto();
    _loadingAccounts = false;
    _accountsLoaded = false;
    _accountsError = null;
    _shellChoices = const {};
    _groups = const [];
    _loadingImportablePools = false;
    _importablePools = const [];
    _poolUpgradedCache.clear();
    _trueSearchStatus = null;
    _loadingWebShare = false;
    _webShareLoaded = false;
    _webShareError = null;
    _webShareConfig = null;
    _webShares = const [];
    _loadingS3 = false;
    _s3Loaded = false;
    _s3Error = null;
    _s3Config = null;
    _s3Buckets = const [];
    _s3AccessKeys = const [];
  }

  Future<T> executeOperation<T>(
    NasOperation<T> operation, {
    bool reloadNfs = false,
    bool reloadAccounts = false,
    bool reloadWebShare = false,
    bool reloadS3 = false,
    bool refreshDashboard = true,
    void Function(T result)? onResult,
  }) {
    final gen = sessionGeneration;
    return executeNasOperation<T>(
      operation,
      dispatch: (op) async {
        final result = await repository.runOperation(op);
        if (isCurrentGeneration(gen)) {
          if (result is WebShareConfigDto) _webShareConfig = result;
          if (result is S3GlobalConfigDto) _s3Config = result;
          onResult?.call(result);
        }
        return result;
      },
      reload: () async {
        if (reloadNfs) await loadNfsAndBlock(force: true);
        if (reloadAccounts) await loadAccounts(force: true);
        if (reloadWebShare) await loadWebShare(force: true);
        if (reloadS3) await loadS3(force: true);
        if (refreshDashboard) await dashboardViewModel.refresh();
      },
    );
  }

  void markPoolUpgraded(int poolId) => _poolUpgradedCache[poolId] = true;
  void removePoolUpgradeCache(int poolId) => _poolUpgradedCache.remove(poolId);
  void removeImportablePool(String guid) {
    _importablePools = _importablePools
        .where((p) => p.guid != guid)
        .toList(growable: false);
  }

  // --- Queries & Lazy Loaders ---

  Future<void> loadSmbPresets({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_smbPresetsLoaded && !force) return;
    final gen = sessionGeneration;
    try {
      final presets = await repository.fetchSmbPresets();
      if (!isCurrentGeneration(gen)) return;
      _smbPresets = presets;
      _smbPresetsLoaded = true;
      safeNotifyListeners();
    } catch (_) {
      // Keep fallback presets without crashing callers if RPC fails transiently.
    }
  }

  Future<void> loadSmbStatus({bool force = false}) async {
    if (!repository.isConnected || !supportsSmbStatus) return;
    if (_loadingSmbStatus && !force) return;
    if (_smbLiveStatus != null && !force) return;
    final gen = sessionGeneration;
    _loadingSmbStatus = true;
    safeNotifyListeners();
    try {
      final status = await repository.fetchSmbStatus();
      if (!isCurrentGeneration(gen)) return;
      _smbLiveStatus = status;
      _loadedSupportsSmbStatus = true;
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingSmbStatus = false;
        safeNotifyListeners();
      }
    }
  }

  Future<List<SmbShareAclEntryDto>> fetchSmbShareAcl(String shareName) =>
      repository.fetchSmbShareAcl(shareName);

  Future<void> loadNfsAndBlock({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingNfsAndBlock) return;
    if (_nfsAndBlockLoaded && !force) return;

    final gen = sessionGeneration;
    _loadingNfsAndBlock = true;
    _nfsError = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchNfsShares(),
        repository.fetchBlockStorageMonitor(),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _nfsShares = results[0] as List<NfsShareDto>;
      _blockMonitor = results[1] as BlockStorageMonitorDto;
      _nfsAndBlockLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _nfsError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingNfsAndBlock = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> loadAccounts({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingAccounts) return;
    if (_accountsLoaded && !force) return;

    final gen = sessionGeneration;
    _loadingAccounts = true;
    _accountsError = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchShellChoices(),
        repository.fetchGroups(),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _shellChoices = results[0] as Map<String, String>;
      _groups = results[1] as List<NasGroupDto>;
      _accountsLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _accountsError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingAccounts = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> scanImportablePools() async {
    if (!repository.isConnected) return;
    final gen = sessionGeneration;
    _loadingImportablePools = true;
    lastActionError = null;
    safeNotifyListeners();
    try {
      final pools = await repository.fetchImportablePools();
      if (!isCurrentGeneration(gen)) return;
      _importablePools = pools;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      lastActionError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingImportablePools = false;
        safeNotifyListeners();
      }
    }
  }

  Future<bool> checkPoolIsUpgraded(int poolId) async {
    if (!repository.isConnected) return true;
    final gen = sessionGeneration;
    final upgraded = await repository.checkPoolIsUpgraded(poolId);
    if (!isCurrentGeneration(gen)) return upgraded;
    _poolUpgradedCache[poolId] = upgraded;
    safeNotifyListeners();
    return upgraded;
  }

  Future<TrueSearchStatusDto?> loadTrueSearchStatus() async {
    if (!supportsTrueSearch) return null;
    final gen = sessionGeneration;
    final status = await repository.webShareAndS3.fetchTrueSearchStatus();
    if (!isCurrentGeneration(gen)) return null;
    _trueSearchStatus = status;
    _loadedSupportsTrueSearch = true;
    safeNotifyListeners();
    return status;
  }

  Future<List<TrueSearchHitDto>> queryTrueSearch({
    required String path,
    required String query,
    bool recursive = true,
  }) =>
      repository.webShareAndS3.queryTrueSearch(
        path: path,
        query: query,
        recursive: recursive,
      );

  Future<void> loadWebShare({bool force = false}) async {
    if (!supportsWebShare) return;
    if (_loadingWebShare || (_webShareLoaded && !force)) return;
    final gen = sessionGeneration;
    _loadingWebShare = true;
    _webShareError = null;
    safeNotifyListeners();
    try {
      final includeTrueSearch = supportsTrueSearch;
      final results = await Future.wait<dynamic>([
        repository.webShareAndS3.fetchWebShareConfig(),
        repository.webShareAndS3.fetchWebShares(),
        if (includeTrueSearch) repository.webShareAndS3.fetchTrueSearchStatus(),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _webShareConfig = results[0] as WebShareConfigDto?;
      _webShares = results[1] as List<WebShareEntryDto>;
      if (includeTrueSearch && results.length > 2) {
        _trueSearchStatus = results[2] as TrueSearchStatusDto?;
        _loadedSupportsTrueSearch = true;
      }
      _loadedSupportsWebShare = true;
      _webShareLoaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _webShareError = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingWebShare = false;
        safeNotifyListeners();
      }
    }
  }

  Future<void> loadS3({bool force = false}) async {
    if (!supportsNativeS3) return;
    if (_loadingS3 || (_s3Loaded && !force)) return;
    final gen = sessionGeneration;
    _loadingS3 = true;
    _s3Error = null;
    safeNotifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        repository.webShareAndS3.fetchS3Config(),
        repository.webShareAndS3.fetchS3Buckets(),
        repository.webShareAndS3.fetchS3AccessKeys(),
      ]);
      if (!isCurrentGeneration(gen)) return;
      _s3Config = results[0] as S3GlobalConfigDto?;
      _s3Buckets = results[1] as List<S3BucketDto>;
      _s3AccessKeys = results[2] as List<S3AccessKeyDto>;
      _loadedSupportsNativeS3 = true;
      _s3Loaded = true;
    } catch (e) {
      if (!isCurrentGeneration(gen)) return;
      _s3Error = unwrapPoolDeckErrorMessage(e);
    } finally {
      if (isCurrentGeneration(gen)) {
        _loadingS3 = false;
        safeNotifyListeners();
      }
    }
  }
}
