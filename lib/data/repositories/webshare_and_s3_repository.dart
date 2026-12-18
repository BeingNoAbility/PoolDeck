import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Repository for TrueNAS 27.0+ TrueSearch, WebShare, and Native S3 Object
/// Storage services (`truesearch.*`, `webshare.*`, `sharing.webshare.*`,
/// `s3.*`, `s3.accesskey.*`, `sharing.s3.*`).
class WebShareAndS3Repository {
  WebShareAndS3Repository({
    required this.rpcClient,
    required this.sessionRepository,
  });

  final TrueNasRpcClient rpcClient;
  final SessionRepository sessionRepository;

  bool get supportsTrueSearch => sessionRepository.capabilities.supportsTrueSearch;
  bool get supportsWebShare => sessionRepository.capabilities.supportsWebShare;
  bool get supportsNativeS3 => sessionRepository.capabilities.supportsNativeS3;

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<T> runOperation<T>(NasOperation<T> operation) =>
      operation.execute(rpcClient, _jobRunner);

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. TrueSearch & WebShare
  // ═══════════════════════════════════════════════════════════════════════════

  Future<TrueSearchStatusDto?> fetchTrueSearchStatus() async {
    if (!supportsTrueSearch) return null;
    try {
      final raw = await rpcClient.call('truesearch.status');
      return raw is Map
          ? TrueSearchStatusDto.fromJson(Map<String, dynamic>.from(raw))
          : null;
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
    return raw is Map
        ? WebShareConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : null;
  }

  SingleRpcCommand<WebShareConfigDto> updateWebShareConfigOp({
    required Map<String, dynamic> payload,
  }) {
    final normalized = normalizeWebShareConfigPayload(payload);
    final mcpWrite =
        normalized['mcp_enabled'] == true && normalized['mcp_allow_write'] == true;
    return SingleRpcCommand<WebShareConfigDto>(
      titleMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateGlobalWebshareSettings,
      ),
      summaryMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdatesWebshareSearchIndexingPasskey,
      ),
      warningMessages: [
        if (mcpWrite)
          const LocalizedMessage(StoragePlanL10nKey.sharePlanSecurityNoticeAiMcpWrite),
      ],
      stepTitleMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateWebshareServiceConfig,
      ),
      rpcMethod: 'webshare.update',
      rpcParams: [normalized],
      parseResult: (raw) => raw is Map
          ? WebShareConfigDto.fromJson(Map<String, dynamic>.from(raw))
          : const WebShareConfigDto(),
    );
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

  OrchestratedOperation<void> saveWebShareOp({
    int? existingId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = existingId != null;
    final name = payload['name']?.toString() ?? '';
    final path = payload['path']?.toString() ?? '';
    final method = isEdit ? 'sharing.webshare.update' : 'sharing.webshare.create';
    final params = isEdit ? [existingId, payload] : [payload];
    return OrchestratedOperation<void>(
      preFlightMethods: [method],
      plan: ExecutionPlan(
        titleMessage: isEdit
            ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateWebshare, {'p0': name})
            : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateWebshare, {'p0': name}),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanPublishesOverTruenas270,
          {'p0': path},
        ),
        steps: [
          ExecutionStep(
            plainTitleMessage: isEdit
                ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateWebshareShare)
                : const LocalizedMessage(StoragePlanL10nKey.sharePlanCreateWebshareShare),
            rpcMethod: method,
            rpcParamsPreview: params,
          ),
        ],
      ),
      run: (rpc, _) async {
        if (path.isNotEmpty && !DatasetWritePolicy.isSafeMntPath(path)) {
          throw ArgumentError('WebShare path must reside safely under /mnt/.');
        }
        await rpc.call(method, params);
      },
    );
  }

  SingleRpcCommand<void> deleteWebShareOp({required WebShareEntryDto share}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanDeleteWebshare,
          {'p0': share.name},
        ),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanRemovesWebsharePublicationForAnd,
          {'p0': share.path},
        ),
        stepTitleMessage: const LocalizedMessage(
          StoragePlanL10nKey.sharePlanDeleteWebshareEntry,
        ),
        rpcMethod: 'sharing.webshare.delete',
        rpcParams: [share.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. Native S3 Object Storage
  // ═══════════════════════════════════════════════════════════════════════════

  Future<S3GlobalConfigDto?> fetchS3Config() async {
    if (!supportsNativeS3) return null;
    final raw = await rpcClient.call('s3.config');
    return raw is Map
        ? S3GlobalConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : null;
  }

  SingleRpcCommand<S3GlobalConfigDto> updateS3ConfigOp({
    required Map<String, dynamic> payload,
  }) {
    final restarts = payload.containsKey('listeners') ||
        payload.containsKey('servers') ||
        payload.containsKey('region');
    return SingleRpcCommand<S3GlobalConfigDto>(
      titleMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateNativeS3ServiceConfig,
      ),
      summaryMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdatesTruenas270Native,
      ),
      warningMessages: [
        if (restarts)
          const LocalizedMessage(
            StoragePlanL10nKey.sharePlanNoticeChangingListenersReactorThreads,
          ),
      ],
      stepTitleMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateS3GlobalConfig,
      ),
      rpcMethod: 's3.update',
      rpcParams: [payload],
      parseResult: (raw) => raw is Map
          ? S3GlobalConfigDto.fromJson(Map<String, dynamic>.from(raw))
          : const S3GlobalConfigDto(),
    );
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

  OrchestratedOperation<void> saveS3BucketOp({
    int? existingId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = existingId != null;
    final effectivePayload = isEdit
        ? normalizeS3UpdatePayload(payload)
        : Map<String, dynamic>.from(payload);
    final name = effectivePayload['name']?.toString() ?? '';
    final layout = payload['layout']?.toString() ?? 'BUCKET';
    final method = isEdit ? 'sharing.s3.update' : 'sharing.s3.create';
    final params = isEdit ? [existingId, effectivePayload] : [effectivePayload];
    return OrchestratedOperation<void>(
      preFlightMethods: [method],
      plan: ExecutionPlan(
        titleMessage: isEdit
            ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateS3Bucket, {'p0': name})
            : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateS3Bucket, {'p0': name}),
        summaryMessage: isEdit
            ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdatesS3BucketEnabledState)
            : (layout == 'DATASET'
                ? LocalizedMessage(
                    StoragePlanL10nKey.sharePlanExposesExistingDatasetAsA,
                    {'p0': (payload['dataset'] ?? '').toString()},
                  )
                : LocalizedMessage(
                    StoragePlanL10nKey.sharePlanCreatesANativeReadWrite,
                    {'p0': name},
                  )),
        steps: [
          ExecutionStep(
            plainTitleMessage: isEdit
                ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateS3BucketStep)
                : const LocalizedMessage(StoragePlanL10nKey.sharePlanCreateS3BucketStep),
            rpcMethod: method,
            rpcParamsPreview: params,
          ),
        ],
      ),
      run: (rpc, _) async {
        final rawName = payload['name']?.toString() ?? '';
        if (rawName.isNotEmpty && !S3BucketDto.isValidBucketName(rawName)) {
          throw ArgumentError(
            'Bucket name must be 3–63 lowercase letters/digits/dots/hyphens (DNS-compatible).',
          );
        }
        await rpc.call(method, params);
      },
    );
  }

  SingleRpcCommand<void> deleteS3BucketOp({required S3BucketDto bucket}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanDeregisterS3Bucket,
          {'p0': bucket.name},
        ),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanStopsServingS3BucketIts,
          {'p0': bucket.name, 'p1': bucket.dataset},
        ),
        stepTitleMessage: const LocalizedMessage(
          StoragePlanL10nKey.sharePlanDeregisterS3BucketStep,
        ),
        rpcMethod: 'sharing.s3.delete',
        rpcParams: [bucket.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  Future<List<S3AccessKeyDto>> fetchS3AccessKeys() async {
    if (!supportsNativeS3) return const [];
    final raw = await rpcClient.call('s3.accesskey.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => S3AccessKeyDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  SingleRpcCommand<S3CreatedAccessKeyDto> createS3AccessKeyOp({
    required Map<String, dynamic> payload,
  }) =>
      SingleRpcCommand<S3CreatedAccessKeyDto>(
        titleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanCreateS3AccessKey,
          {'p0': (payload['name'] ?? '').toString()},
        ),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanIssuesASigv4S3Credential,
          {'p0': (payload['username'] ?? '').toString()},
        ),
        stepTitleMessage: const LocalizedMessage(
          StoragePlanL10nKey.sharePlanIssueS3Sigv4AccessKey,
        ),
        rpcMethod: 's3.accesskey.create',
        rpcParams: [payload],
        parseResult: (raw) {
          if (raw is Map) {
            final map = Map<String, dynamic>.from(raw);
            return S3CreatedAccessKeyDto(
              key: S3AccessKeyDto.fromJson(map),
              secret: map['secret']?.toString() ?? '',
            );
          }
          throw StateError('Unexpected response from s3.accesskey.create');
        },
      );

  SingleRpcCommand<void> deleteS3AccessKeyOp({
    required S3AccessKeyDto accessKey,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanDeleteS3AccessKey,
          {'p0': accessKey.name},
        ),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanRevokesKeyBackupClientsSigning,
          {'p0': accessKey.accessKey},
        ),
        stepTitleMessage: const LocalizedMessage(
          StoragePlanL10nKey.sharePlanDeleteS3AccessKeyStep,
        ),
        rpcMethod: 's3.accesskey.delete',
        rpcParams: [accessKey.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // Payload Normalizers (Shared by Dry-Run Preview & Execution)
  // ═══════════════════════════════════════════════════════════════════════════

  static Map<String, dynamic> normalizeWebShareConfigPayload(
    Map<String, dynamic> payload,
  ) {
    final normalized = Map<String, dynamic>.from(payload);
    if (normalized['mcp_enabled'] == true) {
      final groups = (normalized['mcp_allowed_groups'] as List?)
              ?.map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          <String>[];
      if (groups.isEmpty) {
        normalized['mcp_allowed_groups'] = const <String>['truenas_webshare'];
      }
    } else if (normalized['mcp_enabled'] == false) {
      normalized['mcp_allow_write'] = false;
    }
    return normalized;
  }

  static Map<String, dynamic> normalizeS3UpdatePayload(Map<String, dynamic> raw) {
    final out = Map<String, dynamic>.from(raw);
    out.remove('dataset');
    out.remove('layout');
    return out;
  }
}
