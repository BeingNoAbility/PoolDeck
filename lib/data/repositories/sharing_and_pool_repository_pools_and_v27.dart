part of 'sharing_and_pool_repository.dart';

mixin _SharingAndPoolRepositoryPoolsAndV27 on _SharingAndPoolRepositoryBase {
  // ═══════════════════════════════════════════════════════════════════════════
  // 5. Storage Pool Lifecycle (`pool.import_find/import_pool/expand/attach/export/is_upgraded/upgrade`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<ImportablePoolDto>> fetchImportablePools() async {
    final raw = await _jobRunner.awaitShortJob(
      'pool.import_find',
      const [],
      const Duration(seconds: 90),
    );
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => ImportablePoolDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<bool> checkPoolIsUpgraded(int poolId) async {
    try {
      final raw = await rpcClient.call('pool.is_upgraded', [poolId]);
      if (raw is bool) return raw;
    } catch (_) {}
    return true;
  }

  ExecutionPlan planImportPool({
    required ImportablePoolDto pool,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Import Existing Pool "${pool.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanImportExistingPool, {'p0': (pool.name).toString()}),
      summary: 'Imports existing ZFS pool "${pool.name}" (GUID: ${pool.guid}) online without erasing data.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanImportsExistingZfsPoolGuid, {'p0': (pool.name).toString(), 'p1': (pool.guid).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Import pool "${pool.name}"',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanImportPool, {'p0': (pool.name).toString()}),
          rpcMethod: 'pool.import_pool',
          rpcParamsPreview: [
            {'guid': pool.guid},
          ],
        ),
      ],
    );
  }

  Future<void> importPool(String guid) async {
    _requireWritable('pool.import_pool');
    await _jobRunner.awaitShortJob(
      'pool.import_pool',
      [
        {'guid': guid},
      ],
      const Duration(seconds: 120),
    );
  }

  ExecutionPlan planExpandPool({
    required PoolDto pool,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Expand Pool "${pool.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanExpandPool, {'p0': (pool.name).toString()}),
      summary: 'Expands ZFS pool "${pool.name}" online to claim full capacity after upgrading member drives.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanExpandsZfsPoolOnlineTo, {'p0': (pool.name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Expand pool "${pool.name}"',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanExpandPoolfab8, {'p0': (pool.name).toString()}),
          rpcMethod: 'pool.expand',
          rpcParamsPreview: [pool.id],
        ),
      ],
    );
  }

  Future<void> expandPool(int poolId) async {
    _requireWritable('pool.expand');
    await _jobRunner.awaitShortJob(
      'pool.expand',
      [poolId],
      const Duration(seconds: 120),
    );
  }

  ExecutionPlan planAttachDiskToVdev({
    required PoolDto pool,
    required VdevTopologyDto vdev,
    required DiskDto newDisk,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Attach Mirror Disk to "${pool.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanAttachMirrorDiskTo, {'p0': (pool.name).toString()}),
      summary: 'Attaches unused drive ${newDisk.name} (${newDisk.model}) to ${vdev.type} vdev for mirror redundancy.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanAttachesUnusedDriveToVdev, {'p0': (newDisk.name).toString(), 'p1': (newDisk.model).toString(), 'p2': (vdev.type).toString(), 'p3': (vdev.diskNames.join(", ")).toString()}),
      warnings: [
        'Destructive warning: all existing data on ${newDisk.name} will be permanently erased during resilver.',
      ],
          warningMessages: [
        LocalizedMessage(StoragePlanL10nKey.sharePlanDestructiveWarningAllExistingData, {'p0': (newDisk.name).toString()}),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Attach ${newDisk.name} to vdev ${vdev.guid}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanAttachToVdev, {'p0': (newDisk.name).toString(), 'p1': (vdev.guid).toString()}),
          rpcMethod: 'pool.attach',
          rpcParamsPreview: [
            pool.id,
            {'target_vdev': vdev.guid, 'new_disk': newDisk.name},
          ],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> attachDiskToVdev({
    required int poolId,
    required String targetVdevGuid,
    required String newDiskName,
  }) async {
    _requireWritable('pool.attach');
    await _jobRunner.dispatchBackgroundJob('pool.attach', [
      poolId,
      {'target_vdev': targetVdevGuid, 'new_disk': newDiskName},
    ]);
  }

  ExecutionPlan planUpgradePool({
    required PoolDto pool,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Upgrade ZFS Feature Flags on "${pool.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanUpgradeZfsFeatureFlagsOn, {'p0': (pool.name).toString()}),
      summary: 'Enables the latest OpenZFS feature flags supported by this TrueNAS release.',
          summaryMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanEnablesTheLatestOpenzfsFeature),
      warnings: [
        'Irreversible one-way operation: after upgrading, older TrueNAS / OpenZFS versions will NOT be able to import this pool!',
      ],
          warningMessages: [
        const LocalizedMessage(StoragePlanL10nKey.sharePlanIrreversibleOneWayOperationAfter),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Upgrade ZFS flags on "${pool.name}"',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanUpgradeZfsFlagsOn, {'p0': (pool.name).toString()}),
          rpcMethod: 'pool.upgrade',
          rpcParamsPreview: [pool.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> upgradePool(int poolId) async {
    _requireWritable('pool.upgrade');
    await rpcClient.call('pool.upgrade', [poolId]);
  }

  ExecutionPlan planExportPool({
    required PoolDto pool,
    required bool cascade,
    required bool restartServices,
    required bool destroy,
    required bool isZh,
  }) {
    final opts = {
      'cascade': cascade,
      'restart_services': restartServices,
      'destroy': destroy,
    };
    return ExecutionPlan(
      title: (destroy ? 'Destroy & Export Pool "${pool.name}"' : 'Export / Disconnect Pool "${pool.name}"'),
          titleMessage: (destroy ? LocalizedMessage(StoragePlanL10nKey.sharePlanDestroyExportPool, {'p0': (pool.name).toString()}) : LocalizedMessage(StoragePlanL10nKey.sharePlanExportDisconnectPool, {'p0': (pool.name).toString()})),
      summary: (destroy ? 'WARNING: Permanently wipes all data on "${pool.name}" and disconnects it!' : 'Safely unmounts "${pool.name}" while preserving on-disk data for later import.'),
          summaryMessage: (destroy ? LocalizedMessage(StoragePlanL10nKey.sharePlanWarningPermanentlyWipesAllData, {'p0': (pool.name).toString()}) : LocalizedMessage(StoragePlanL10nKey.sharePlanSafelyUnmountsWhilePreservingOn, {'p0': (pool.name).toString()})),
      warnings: [
        if (destroy)
          'CRITICAL: destroy=true is checked — all datasets, snapshots, and files will be permanently destroyed!',
        if (!destroy)
          'On-disk data is preserved (destroy=false), though shares/apps on this pool will stop until re-imported.',
      ],
          warningMessages: [
        if (destroy)
          const LocalizedMessage(StoragePlanL10nKey.sharePlanCriticalDestroyTrueIsChecked),
        if (!destroy)
          const LocalizedMessage(StoragePlanL10nKey.sharePlanOnDiskDataIsPreserved),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Export pool "${pool.name}"',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanExportPool, {'p0': (pool.name).toString()}),
          rpcMethod: 'pool.export',
          rpcParamsPreview: [pool.id, opts],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> exportPool({
    required int poolId,
    required bool cascade,
    required bool restartServices,
    required bool destroy,
  }) async {
    _requireWritable('pool.export');
    await _jobRunner.awaitShortJob(
      'pool.export',
      [
        poolId,
        {
          'cascade': cascade,
          'restart_services': restartServices,
          'destroy': destroy,
        },
      ],
      const Duration(seconds: 120),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 6. TrueNAS 27.0+ TrueSearch & WebShare (`truesearch.*`, `webshare.*`, `sharing.webshare.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<TrueSearchStatusDto?> fetchTrueSearchStatus() async {
    if (!supportsTrueSearch) return null;
    try {
      final raw = await rpcClient.call('truesearch.status');
      if (raw is Map) {
        return TrueSearchStatusDto.fromJson(Map<String, dynamic>.from(raw));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<TrueSearchHitDto>> queryTrueSearch({
    required String path,
    required String query,
    bool recursive = true,
    int limit = 100,
  }) async {
    if (!supportsTrueSearch) return const [];
    final cleanPath = path.trim();
    final cleanQuery = query.trim();
    if (cleanPath.isEmpty || cleanQuery.isEmpty) return const [];
    if (!DatasetWritePolicy.isSafeMntPath(cleanPath)) {
      throw ArgumentError('TrueSearch path must reside safely under /mnt/.');
    }
    // Escape regex metacharacters so plain user search keywords match safely
    // via case-insensitive Spotlight regex filter.
    final escaped = RegExp.escape(cleanQuery);
    final raw = await rpcClient.call('truesearch.query', [
      {
        'path': cleanPath,
        'recursive': recursive,
        'query-filters': [
          ['name', '~', '(?i)$escaped'],
        ],
        'query-options': {'limit': limit.clamp(1, 500)},
      },
    ]);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => TrueSearchHitDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  Future<WebShareConfigDto?> fetchWebShareConfig() async {
    if (!supportsWebShare) return null;
    final raw = await rpcClient.call('webshare.config');
    if (raw is Map) {
      return WebShareConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }


  ExecutionPlan planUpdateWebShareConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = SharingAndPoolRepository.normalizeWebShareConfigPayload(payload);
    final mcpWrite = normalized['mcp_enabled'] == true &&
        normalized['mcp_allow_write'] == true;
    return ExecutionPlan(
      title: 'Update Global WebShare Settings',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateGlobalWebshareSettings),
      summary: 'Updates WebShare search indexing, Passkey policy, and AI MCP server access.',
          summaryMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdatesWebshareSearchIndexingPasskey),
      warnings: [
        if (mcpWrite)
          'Security notice: AI MCP write access enabled — assistants can create new files/folders (existing files cannot be overwritten/deleted).',
      ],
          warningMessages: [
        if (mcpWrite)
          const LocalizedMessage(StoragePlanL10nKey.sharePlanSecurityNoticeAiMcpWrite),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Update WebShare service config',
          plainTitleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateWebshareServiceConfig),
          rpcMethod: 'webshare.update',
          rpcParamsPreview: [normalized],
        ),
      ],
    );
  }

  Future<WebShareConfigDto> executeUpdateWebShareConfig(
    Map<String, dynamic> payload,
  ) async {
    _requireWritable('webshare.update');
    final normalized = SharingAndPoolRepository.normalizeWebShareConfigPayload(payload);
    final raw = await rpcClient.call('webshare.update', [normalized]);
    if (raw is Map) {
      return WebShareConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const WebShareConfigDto();
  }

  Future<List<WebShareEntryDto>> fetchWebShares() async {
    if (!supportsWebShare) return const [];
    final raw = await rpcClient.call('sharing.webshare.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => WebShareEntryDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveWebShare({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = existingId != null;
    final name = payload['name']?.toString() ?? '';
    return ExecutionPlan(
      title: (isEdit ? 'Update WebShare "$name"' : 'Create WebShare "$name"'),
          titleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateWebshare, {'p0': (name).toString()}) : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateWebshare, {'p0': (name).toString()})),
      summary: 'Publishes ${payload['path'] ?? ''} over TrueNAS 27.0 WebShare for browser access and TrueSearch indexing.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanPublishesOverTruenas270, {'p0': (payload['path'] ?? '').toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update WebShare share' : 'Create WebShare share'),
          plainTitleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateWebshareShare) : const LocalizedMessage(StoragePlanL10nKey.sharePlanCreateWebshareShare)),
          rpcMethod:
              isEdit ? 'sharing.webshare.update' : 'sharing.webshare.create',
          rpcParamsPreview: isEdit ? [existingId, payload] : [payload],
        ),
      ],
    );
  }

  Future<void> executeSaveWebShare({
    int? existingId,
    required Map<String, dynamic> payload,
  }) async {
    final path = payload['path']?.toString() ?? '';
    if (path.isNotEmpty && !DatasetWritePolicy.isSafeMntPath(path)) {
      throw ArgumentError('WebShare path must reside safely under /mnt/.');
    }
    if (existingId != null) {
      _requireWritable('sharing.webshare.update');
      await rpcClient.call('sharing.webshare.update', [existingId, payload]);
    } else {
      _requireWritable('sharing.webshare.create');
      await rpcClient.call('sharing.webshare.create', [payload]);
    }
  }

  ExecutionPlan planDeleteWebShare({
    required WebShareEntryDto share,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete WebShare "${share.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteWebshare, {'p0': (share.name).toString()}),
      summary: 'Removes WebShare publication for ${share.path} and disconnects active browser clients (underlying ZFS files stay intact).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanRemovesWebsharePublicationForAnd, {'p0': (share.path).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete WebShare entry',
          plainTitleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteWebshareEntry),
          rpcMethod: 'sharing.webshare.delete',
          rpcParamsPreview: [share.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteWebShare(int id) async {
    _requireWritable('sharing.webshare.delete');
    await rpcClient.call('sharing.webshare.delete', [id]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 7. TrueNAS 27.0+ Native S3 Object Storage (`s3.*`, `s3.accesskey.*`, `sharing.s3.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<S3GlobalConfigDto?> fetchS3Config() async {
    if (!supportsNativeS3) return null;
    final raw = await rpcClient.call('s3.config');
    if (raw is Map) {
      return S3GlobalConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  ExecutionPlan planUpdateS3Config({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final restarts = payload.containsKey('listeners') ||
        payload.containsKey('servers') ||
        payload.containsKey('region');
    return ExecutionPlan(
      title: 'Update Native S3 Service Config',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateNativeS3ServiceConfig),
      summary: 'Updates TrueNAS 27.0 native S3 listeners, TLS, region, and managed root dataset.',
          summaryMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdatesTruenas270Native),
      warnings: [
        if (restarts)
          'Notice: Changing listeners, reactor threads, or region will restart the S3 service.',
      ],
          warningMessages: [
        if (restarts)
          const LocalizedMessage(StoragePlanL10nKey.sharePlanNoticeChangingListenersReactorThreads),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Update S3 global config',
          plainTitleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateS3GlobalConfig),
          rpcMethod: 's3.update',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<S3GlobalConfigDto> executeUpdateS3Config(
    Map<String, dynamic> payload,
  ) async {
    _requireWritable('s3.update');
    final raw = await rpcClient.call('s3.update', [payload]);
    if (raw is Map) {
      return S3GlobalConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const S3GlobalConfigDto();
  }

  Future<List<S3BucketDto>> fetchS3Buckets() async {
    if (!supportsNativeS3) return const [];
    final raw = await rpcClient.call('sharing.s3.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => S3BucketDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }


  ExecutionPlan planSaveS3Bucket({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = existingId != null;
    final effectivePayload = isEdit
        ? SharingAndPoolRepository.normalizeS3UpdatePayload(payload)
        : Map<String, dynamic>.from(payload);
    final name = effectivePayload['name']?.toString() ?? '';
    final layout = payload['layout']?.toString() ?? 'BUCKET';
    return ExecutionPlan(
      title: (isEdit ? 'Update S3 Bucket "$name"' : 'Create S3 Bucket "$name"'),
          titleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateS3Bucket, {'p0': (name).toString()}) : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateS3Bucket, {'p0': (name).toString()})),
      summary: (isEdit ? 'Updates S3 bucket enabled state and ownership.' : (layout == 'DATASET' ? 'Exposes existing dataset ${payload['dataset'] ?? ''} as a read-only S3 bucket (DATASET layout) without modifying SMB/NFS files.' : 'Creates a native read-write ZFS-backed S3 bucket "$name" inheriting ZFS snapshots & quotas.')),
          summaryMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdatesS3BucketEnabledState) : (layout == 'DATASET' ? LocalizedMessage(StoragePlanL10nKey.sharePlanExposesExistingDatasetAsA, {'p0': (payload['dataset'] ?? '').toString()}) : LocalizedMessage(StoragePlanL10nKey.sharePlanCreatesANativeReadWrite, {'p0': (name).toString()}))),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update S3 bucket' : 'Create S3 bucket'),
          plainTitleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateS3Bucket2cb4) : const LocalizedMessage(StoragePlanL10nKey.sharePlanCreateS3Bucketb5cb)),
          rpcMethod: isEdit ? 'sharing.s3.update' : 'sharing.s3.create',
          rpcParamsPreview:
              isEdit ? [existingId, effectivePayload] : [effectivePayload],
        ),
      ],
    );
  }

  Future<void> executeSaveS3Bucket({
    int? existingId,
    required Map<String, dynamic> payload,
  }) async {
    final name = payload['name']?.toString() ?? '';
    if (name.isNotEmpty && !S3BucketDto.isValidBucketName(name)) {
      throw ArgumentError(
        'Bucket name must be 3–63 lowercase letters/digits/dots/hyphens (DNS-compatible).',
      );
    }
    if (existingId != null) {
      _requireWritable('sharing.s3.update');
      final updatePayload = SharingAndPoolRepository.normalizeS3UpdatePayload(payload);
      await rpcClient.call('sharing.s3.update', [existingId, updatePayload]);
    } else {
      _requireWritable('sharing.s3.create');
      await rpcClient.call('sharing.s3.create', [payload]);
    }
  }

  ExecutionPlan planDeleteS3Bucket({
    required S3BucketDto bucket,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Deregister S3 Bucket "${bucket.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanDeregisterS3Bucket, {'p0': (bucket.name).toString()}),
      summary: 'Stops serving S3 bucket "${bucket.name}". Its underlying ZFS dataset (${bucket.dataset}) and objects remain safely intact on disk.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanStopsServingS3BucketIts, {'p0': (bucket.name).toString(), 'p1': (bucket.dataset).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Deregister S3 bucket',
          plainTitleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanDeregisterS3Bucket75b2),
          rpcMethod: 'sharing.s3.delete',
          rpcParamsPreview: [bucket.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteS3Bucket(int id) async {
    _requireWritable('sharing.s3.delete');
    await rpcClient.call('sharing.s3.delete', [id]);
  }

  Future<List<S3AccessKeyDto>> fetchS3AccessKeys() async {
    if (!supportsNativeS3) return const [];
    final raw = await rpcClient.call('s3.accesskey.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => S3AccessKeyDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planCreateS3AccessKey({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Create S3 Access Key "${payload['name'] ?? ''}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanCreateS3AccessKey, {'p0': (payload['name'] ?? '').toString()}),
      summary: 'Issues a SigV4 S3 credential pair bound to ${payload['username'] ?? ''} (cannot log into TrueNAS admin API). Secret is revealed once only.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanIssuesASigv4S3Credential, {'p0': (payload['username'] ?? '').toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Issue S3 SigV4 access key',
          plainTitleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanIssueS3Sigv4AccessKey),
          rpcMethod: 's3.accesskey.create',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<S3CreatedAccessKeyDto> executeCreateS3AccessKey(
    Map<String, dynamic> payload,
  ) async {
    _requireWritable('s3.accesskey.create');
    final raw = await rpcClient.call('s3.accesskey.create', [payload]);
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      return S3CreatedAccessKeyDto(
        key: S3AccessKeyDto.fromJson(map),
        secret: map['secret']?.toString() ?? '',
      );
    }
    throw StateError('Unexpected response from s3.accesskey.create');
  }

  ExecutionPlan planDeleteS3AccessKey({
    required S3AccessKeyDto accessKey,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete S3 Access Key "${accessKey.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteS3AccessKey, {'p0': (accessKey.name).toString()}),
      summary: 'Revokes key ${accessKey.accessKey}; backup clients signing requests with it will immediately lose S3 access.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanRevokesKeyBackupClientsSigning, {'p0': (accessKey.accessKey).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete S3 access key',
          plainTitleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteS3AccessKey4415),
          rpcMethod: 's3.accesskey.delete',
          rpcParamsPreview: [accessKey.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteS3AccessKey(int id) async {
    _requireWritable('s3.accesskey.delete');
    await rpcClient.call('s3.accesskey.delete', [id]);
  }
}
