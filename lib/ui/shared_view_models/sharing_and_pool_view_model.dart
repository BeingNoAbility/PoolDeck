import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

/// Lazy-loaded ViewModel for sharing, accounts, and pool lifecycle:
/// - SMB Share Edit / Presets / Share ACL
/// - NFS Share CRUD + iSCSI/NVMe-oF Read-Only Monitoring
/// - Full Local Users & Groups CRUD
/// - Storage Pool Lifecycle (Import / Expand / Attach Mirror / Upgrade / Export)
class SharingAndPoolViewModel extends ChangeNotifier {
  SharingAndPoolViewModel({
    required this.repository,
    required this.dashboardViewModel,
  });

  final SharingAndPoolRepository repository;
  final DashboardViewModel dashboardViewModel;

  bool _disposed = false;
  bool _busy = false;
  String? _lastActionError;

  // SMB presets & TrueNAS 27.0+ live SMB status
  List<SmbPresetDto> _smbPresets = const [];
  bool _smbPresetsLoaded = false;
  SmbLiveStatusDto? _smbLiveStatus;
  bool _loadingSmbStatus = false;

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

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  // --- Getters ---
  bool get isReadOnlySession => repository.isReadOnlySession;
  bool get isBusy => _busy;
  String? get lastActionError => _lastActionError;

  List<SmbPresetDto> get smbPresets => _smbPresets;
  bool get supportsSmbStatus => repository.supportsSmbStatus;
  bool get supportsTrueSearch => repository.supportsTrueSearch;
  bool get supportsWebShare => repository.supportsWebShare;
  bool get supportsNativeS3 => repository.supportsNativeS3;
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

  int _sessionGeneration = 0;

  /// Refreshes read-only lock state in UI without wiping cached server data.
  void notifySessionChanged() => notifyListeners();

  void clear() {
    _sessionGeneration++;
    _busy = false;
    _lastActionError = null;
    _smbPresets = const [];
    _smbPresetsLoaded = false;
    _smbLiveStatus = null;
    _loadingSmbStatus = false;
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
    _safeNotify();
  }

  Future<bool> _runMutation(
    Future<void> Function() action, {
    bool reloadNfs = false,
    bool reloadAccounts = false,
    bool refreshDashboard = true,
  }) async {
    _busy = true;
    _lastActionError = null;
    _safeNotify();
    try {
      await action();
      if (reloadNfs) await loadNfsAndBlock(force: true);
      if (reloadAccounts) await loadAccounts(force: true);
      if (refreshDashboard) await dashboardViewModel.refresh();
      return true;
    } catch (e) {
      _lastActionError = e.toString();
      return false;
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  // --- SMB Presets & Share ACL ---
  Future<void> loadSmbPresets({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_smbPresetsLoaded && !force) return;
    final gen = _sessionGeneration;
    try {
      final presets = await repository.fetchSmbPresets();
      if (gen != _sessionGeneration) return;
      _smbPresets = presets;
      _smbPresetsLoaded = true;
      _safeNotify();
    } catch (_) {
      // Keep fallback presets without crashing callers if RPC fails transiently.
    }
  }

  /// TrueNAS 27.0+: Lazily loads live SMB sessions & open file locks (`smb.status`).
  Future<void> loadSmbStatus({bool force = false}) async {
    if (!repository.isConnected || !supportsSmbStatus) return;
    if (_loadingSmbStatus && !force) return;
    if (_smbLiveStatus != null && !force) return;
    final gen = _sessionGeneration;
    _loadingSmbStatus = true;
    _safeNotify();
    try {
      final status = await repository.fetchSmbStatus();
      if (gen != _sessionGeneration) return;
      _smbLiveStatus = status;
    } finally {
      if (gen == _sessionGeneration) {
        _loadingSmbStatus = false;
        _safeNotify();
      }
    }
  }

  Future<List<SmbShareAclEntryDto>> fetchSmbShareAcl(String shareName) =>
      repository.fetchSmbShareAcl(shareName);

  ExecutionPlan planUpdateSmbShare({
    required SmbShareDto share,
    required Map<String, dynamic> payload,
    required bool isProtectedDataset,
    required bool isZh,
  }) =>
      repository.planUpdateSmbShare(
        share: share,
        payload: payload,
        isProtectedDataset: isProtectedDataset,
        isZh: isZh,
      );

  Future<bool> updateSmbShare({
    required int shareId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.updateSmbShare(shareId: shareId, payload: payload),
      );

  ExecutionPlan planSetSmbShareAcl({
    required String shareName,
    required List<SmbShareAclEntryDto> entries,
    required bool isZh,
  }) =>
      repository.planSetSmbShareAcl(
        shareName: shareName,
        entries: entries,
        isZh: isZh,
      );

  Future<bool> setSmbShareAcl({
    required String shareName,
    required List<SmbShareAclEntryDto> entries,
  }) =>
      _runMutation(
        () => repository.setSmbShareAcl(shareName: shareName, entries: entries),
        refreshDashboard: false,
      );

  // --- NFS & Block Storage ---
  Future<void> loadNfsAndBlock({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingNfsAndBlock) return;
    if (_nfsAndBlockLoaded && !force) return;

    final gen = _sessionGeneration;
    _loadingNfsAndBlock = true;
    _nfsError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchNfsShares(),
        repository.fetchBlockStorageMonitor(),
      ]);
      if (gen != _sessionGeneration) return;
      _nfsShares = results[0] as List<NfsShareDto>;
      _blockMonitor = results[1] as BlockStorageMonitorDto;
      _nfsAndBlockLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration) return;
      _nfsError = e.toString();
    } finally {
      if (gen == _sessionGeneration) {
        _loadingNfsAndBlock = false;
        _safeNotify();
      }
    }
  }

  ExecutionPlan planSaveNfsShare({
    int? shareId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveNfsShare(
        shareId: shareId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveNfsShare({
    int? shareId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveNfsShare(shareId: shareId, payload: payload),
        reloadNfs: true,
      );

  ExecutionPlan planDeleteNfsShare({
    required NfsShareDto share,
    required bool isZh,
  }) =>
      repository.planDeleteNfsShare(share: share, isZh: isZh);

  Future<bool> deleteNfsShare(int shareId) => _runMutation(
        () => repository.deleteNfsShare(shareId),
        reloadNfs: true,
      );

  // --- Users & Groups ---
  Future<void> loadAccounts({bool force = false}) async {
    if (!repository.isConnected) return;
    if (_loadingAccounts) return;
    if (_accountsLoaded && !force) return;

    final gen = _sessionGeneration;
    _loadingAccounts = true;
    _accountsError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchShellChoices(),
        repository.fetchGroups(),
      ]);
      if (gen != _sessionGeneration) return;
      _shellChoices = results[0] as Map<String, String>;
      _groups = results[1] as List<NasGroupDto>;
      _accountsLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration) return;
      _accountsError = e.toString();
    } finally {
      if (gen == _sessionGeneration) {
        _loadingAccounts = false;
        _safeNotify();
      }
    }
  }

  ExecutionPlan planUpdateUserFull({
    required NasUserDto user,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateUserFull(user: user, payload: payload, isZh: isZh);

  Future<bool> updateUserFull({
    required int userId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.updateUserFull(userId: userId, payload: payload),
        reloadAccounts: true,
      );

  ExecutionPlan planSaveGroup({
    int? groupId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveGroup(groupId: groupId, payload: payload, isZh: isZh);

  Future<bool> saveGroup({
    int? groupId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () => repository.saveGroup(groupId: groupId, payload: payload),
        reloadAccounts: true,
        refreshDashboard: false,
      );

  ExecutionPlan planDeleteGroup({
    required NasGroupDto group,
    required bool isZh,
  }) =>
      repository.planDeleteGroup(group: group, isZh: isZh);

  Future<bool> deleteGroup(NasGroupDto group) => _runMutation(
        () => repository.deleteGroup(group),
        reloadAccounts: true,
        refreshDashboard: false,
      );

  // --- Pool Lifecycle ---
  Future<void> scanImportablePools() async {
    if (!repository.isConnected) return;
    _loadingImportablePools = true;
    _lastActionError = null;
    _safeNotify();
    try {
      _importablePools = await repository.fetchImportablePools();
    } catch (e) {
      _lastActionError = e.toString();
    } finally {
      _loadingImportablePools = false;
      _safeNotify();
    }
  }

  Future<bool> checkPoolIsUpgraded(int poolId) async {
    if (!repository.isConnected) return true;
    final upgraded = await repository.checkPoolIsUpgraded(poolId);
    _poolUpgradedCache[poolId] = upgraded;
    _safeNotify();
    return upgraded;
  }

  ExecutionPlan planImportPool({
    required ImportablePoolDto pool,
    required bool isZh,
  }) =>
      repository.planImportPool(pool: pool, isZh: isZh);

  Future<bool> importPool(String guid) => _runMutation(() async {
        await repository.importPool(guid);
        _importablePools =
            _importablePools.where((p) => p.guid != guid).toList(growable: false);
      });

  ExecutionPlan planExpandPool({
    required PoolDto pool,
    required bool isZh,
  }) =>
      repository.planExpandPool(pool: pool, isZh: isZh);

  Future<bool> expandPool(int poolId) =>
      _runMutation(() => repository.expandPool(poolId));

  ExecutionPlan planAttachDiskToVdev({
    required PoolDto pool,
    required VdevTopologyDto vdev,
    required DiskDto newDisk,
    required bool isZh,
  }) =>
      repository.planAttachDiskToVdev(
        pool: pool,
        vdev: vdev,
        newDisk: newDisk,
        isZh: isZh,
      );

  Future<bool> attachDiskToVdev({
    required int poolId,
    required String targetVdevGuid,
    required String newDiskName,
  }) =>
      _runMutation(
        () => repository.attachDiskToVdev(
          poolId: poolId,
          targetVdevGuid: targetVdevGuid,
          newDiskName: newDiskName,
        ),
      );

  ExecutionPlan planUpgradePool({
    required PoolDto pool,
    required bool isZh,
  }) =>
      repository.planUpgradePool(pool: pool, isZh: isZh);

  Future<bool> upgradePool(int poolId) => _runMutation(() async {
        await repository.upgradePool(poolId);
        _poolUpgradedCache[poolId] = true;
      });

  ExecutionPlan planExportPool({
    required PoolDto pool,
    required bool cascade,
    required bool restartServices,
    required bool destroy,
    required bool isZh,
  }) =>
      repository.planExportPool(
        pool: pool,
        cascade: cascade,
        restartServices: restartServices,
        destroy: destroy,
        isZh: isZh,
      );

  Future<bool> exportPool({
    required int poolId,
    required bool cascade,
    required bool restartServices,
    required bool destroy,
  }) =>
      _runMutation(() async {
        await repository.exportPool(
          poolId: poolId,
          cascade: cascade,
          restartServices: restartServices,
          destroy: destroy,
        );
        _poolUpgradedCache.remove(poolId);
      });

  // ═══════════════════════════════════════════════════════════════════════════
  // TrueNAS 27.0+ TrueSearch & WebShare
  // ═══════════════════════════════════════════════════════════════════════════

  Future<TrueSearchStatusDto?> loadTrueSearchStatus() async {
    if (!supportsTrueSearch) return null;
    final gen = _sessionGeneration;
    final status = await repository.fetchTrueSearchStatus();
    if (gen != _sessionGeneration || _disposed) return null;
    _trueSearchStatus = status;
    _safeNotify();
    return status;
  }

  Future<List<TrueSearchHitDto>> queryTrueSearch({
    required String path,
    required String query,
    bool recursive = true,
  }) =>
      repository.queryTrueSearch(
        path: path,
        query: query,
        recursive: recursive,
      );

  Future<void> loadWebShare({bool force = false}) async {
    if (!supportsWebShare) return;
    if (_loadingWebShare || (_webShareLoaded && !force)) return;
    final gen = _sessionGeneration;
    _loadingWebShare = true;
    _webShareError = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchWebShareConfig(),
        repository.fetchWebShares(),
        if (supportsTrueSearch) repository.fetchTrueSearchStatus(),
      ]);
      if (gen != _sessionGeneration || _disposed) return;
      _webShareConfig = results[0] as WebShareConfigDto?;
      _webShares = results[1] as List<WebShareEntryDto>;
      if (supportsTrueSearch && results.length > 2) {
        _trueSearchStatus = results[2] as TrueSearchStatusDto?;
      }
      _webShareLoaded = true;
    } catch (e) {
      if (gen != _sessionGeneration || _disposed) return;
      _webShareError = e.toString();
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _loadingWebShare = false;
        _safeNotify();
      }
    }
  }

  ExecutionPlan planUpdateWebShareConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateWebShareConfig(payload: payload, isZh: isZh);

  Future<bool> updateWebShareConfig(Map<String, dynamic> payload) =>
      _runMutation(
        () async {
          _webShareConfig =
              await repository.executeUpdateWebShareConfig(payload);
        },
        refreshDashboard: false,
      );

  ExecutionPlan planSaveWebShare({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveWebShare(
        existingId: existingId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveWebShare({
    int? existingId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () async {
          await repository.executeSaveWebShare(
            existingId: existingId,
            payload: payload,
          );
          await loadWebShare(force: true);
        },
        refreshDashboard: false,
      );

  ExecutionPlan planDeleteWebShare({
    required WebShareEntryDto share,
    required bool isZh,
  }) =>
      repository.planDeleteWebShare(share: share, isZh: isZh);

  Future<bool> deleteWebShare(int id) => _runMutation(
        () async {
          await repository.executeDeleteWebShare(id);
          await loadWebShare(force: true);
        },
        refreshDashboard: false,
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // TrueNAS 27.0+ Native S3 Object Storage
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> loadS3({bool force = false}) async {
    if (!supportsNativeS3) return;
    if (_loadingS3 || (_s3Loaded && !force)) return;
    final gen = _sessionGeneration;
    _loadingS3 = true;
    _s3Error = null;
    _safeNotify();
    try {
      final results = await Future.wait<dynamic>([
        repository.fetchS3Config(),
        repository.fetchS3Buckets(),
        repository.fetchS3AccessKeys(),
      ]);
      if (gen != _sessionGeneration || _disposed) return;
      _s3Config = results[0] as S3GlobalConfigDto?;
      _s3Buckets = results[1] as List<S3BucketDto>;
      _s3AccessKeys = results[2] as List<S3AccessKeyDto>;
      _s3Loaded = true;
    } catch (e) {
      if (gen != _sessionGeneration || _disposed) return;
      _s3Error = e.toString();
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _loadingS3 = false;
        _safeNotify();
      }
    }
  }

  ExecutionPlan planUpdateS3Config({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planUpdateS3Config(payload: payload, isZh: isZh);

  Future<bool> updateS3Config(Map<String, dynamic> payload) => _runMutation(
        () async {
          _s3Config = await repository.executeUpdateS3Config(payload);
        },
        refreshDashboard: false,
      );

  ExecutionPlan planSaveS3Bucket({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planSaveS3Bucket(
        existingId: existingId,
        payload: payload,
        isZh: isZh,
      );

  Future<bool> saveS3Bucket({
    int? existingId,
    required Map<String, dynamic> payload,
  }) =>
      _runMutation(
        () async {
          await repository.executeSaveS3Bucket(
            existingId: existingId,
            payload: payload,
          );
          await loadS3(force: true);
        },
        refreshDashboard: false,
      );

  ExecutionPlan planDeleteS3Bucket({
    required S3BucketDto bucket,
    required bool isZh,
  }) =>
      repository.planDeleteS3Bucket(bucket: bucket, isZh: isZh);

  Future<bool> deleteS3Bucket(int id) => _runMutation(
        () async {
          await repository.executeDeleteS3Bucket(id);
          await loadS3(force: true);
        },
        refreshDashboard: false,
      );

  ExecutionPlan planCreateS3AccessKey({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) =>
      repository.planCreateS3AccessKey(payload: payload, isZh: isZh);

  /// Creates an S3 SigV4 access key and returns the one-time volatile
  /// [S3CreatedAccessKeyDto] (including `secret`), or `null` on failure.
  Future<S3CreatedAccessKeyDto?> createS3AccessKey(
    Map<String, dynamic> payload,
  ) async {
    S3CreatedAccessKeyDto? created;
    final ok = await _runMutation(
      () async {
        created = await repository.executeCreateS3AccessKey(payload);
        await loadS3(force: true);
      },
      refreshDashboard: false,
    );
    return ok ? created : null;
  }

  ExecutionPlan planDeleteS3AccessKey({
    required S3AccessKeyDto accessKey,
    required bool isZh,
  }) =>
      repository.planDeleteS3AccessKey(accessKey: accessKey, isZh: isZh);

  Future<bool> deleteS3AccessKey(int id) => _runMutation(
        () async {
          await repository.executeDeleteS3AccessKey(id);
          await loadS3(force: true);
        },
        refreshDashboard: false,
      );
}
