import 'dart:developer' as developer;

import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/webshare_and_s3_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Modular repository for sharing, accounts, pool lifecycle, and TrueNAS 27.0+
/// TrueSearch / WebShare / Native S3 services.
class SharingAndPoolRepository {
  SharingAndPoolRepository({
    required this.rpcClient,
    required this.sessionRepository,
  });

  final TrueNasRpcClient rpcClient;
  final SessionRepository sessionRepository;
  late final WebShareAndS3Repository webShareAndS3 = WebShareAndS3Repository(
    rpcClient: rpcClient,
    sessionRepository: sessionRepository,
  );

  bool get isReadOnlySession => sessionRepository.isReadOnlySession;
  bool get isConnected => sessionRepository.isConnected;
  bool get supportsSmbStatus => sessionRepository.capabilities.supportsSmbStatus;
  bool get supportsTrueSearch => sessionRepository.capabilities.supportsTrueSearch;
  bool get supportsWebShare => sessionRepository.capabilities.supportsWebShare;
  bool get supportsNativeS3 => sessionRepository.capabilities.supportsNativeS3;

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<T> runOperation<T>(NasOperation<T> operation) =>
      operation.execute(rpcClient, _jobRunner);

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. SMB Live Status, Presets, Edit & Share ACL (`smb.status`, `sharing.smb.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<SmbLiveStatusDto?> fetchSmbStatus() async {
    if (!supportsSmbStatus) return null;
    try {
      final results = await Future.wait<dynamic>([
        rpcClient.call('smb.status', const ['SESSIONS']).catchError((_) => null),
        rpcClient.call('smb.status', const ['LOCKS']).catchError((_) => null),
      ]);
      final sessions = results[0] is List
          ? (results[0] as List)
              .whereType<Map>()
              .map((m) => SmbLiveSessionDto.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const <SmbLiveSessionDto>[];
      final locks = results[1] is List
          ? (results[1] as List)
              .whereType<Map>()
              .map((m) => SmbOpenFileLockDto.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const <SmbOpenFileLockDto>[];
      return SmbLiveStatusDto(
        sessions: sessions,
        openLocks: locks,
        fetchedAt: DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<SmbPresetDto>> fetchSmbPresets() async {
    try {
      final raw = await rpcClient.call('sharing.smb.presets');
      if (raw is Map) {
        final out = [
          for (final entry in raw.entries)
            SmbPresetDto(
              key: entry.key.toString(),
              verboseName: entry.value is Map
                  ? (entry.value['verbose_name']?.toString() ?? entry.key.toString())
                  : entry.key.toString(),
            ),
        ];
        if (out.isNotEmpty) return out;
      }
    } catch (e) {
      developer.log(
        'Optional sharing/account choices probe failed; using defaults.',
        name: 'pooldeck.sharing_repo',
        error: e,
      );
    }
    return const [
      SmbPresetDto(key: 'DEFAULT_SHARE', verboseName: 'Default share parameters'),
      SmbPresetDto(key: 'LEGACY_SHARE', verboseName: 'Legacy share parameters (supports Guest OK)'),
      SmbPresetDto(key: 'TIMEMACHINE_SHARE', verboseName: 'Multi-user time machine'),
      SmbPresetDto(key: 'MULTIPROTOCOL_SHARE', verboseName: 'Multi-protocol (NFSv3/SMB) shares'),
      SmbPresetDto(key: 'PRIVATE_DATASETS_SHARE', verboseName: 'Private SMB Datasets and Shares'),
    ];
  }

  Future<List<SmbShareAclEntryDto>> fetchSmbShareAcl(String shareName) async {
    try {
      final raw = await rpcClient.call('sharing.smb.getacl', [
        {'share_name': shareName},
      ]);
      if (raw is Map && raw['share_acl'] is List) {
        return (raw['share_acl'] as List)
            .whereType<Map>()
            .map((e) => SmbShareAclEntryDto.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false);
      }
    } catch (e) {
      developer.log(
        'Optional sharing/account choices probe failed; using defaults.',
        name: 'pooldeck.sharing_repo',
        error: e,
      );
    }
    return const [
      SmbShareAclEntryDto(
        aeWhoSid: 'S-1-1-0',
        aeWhoStr: 'Everyone',
        aePerm: 'FULL',
        aeType: 'ALLOWED',
      ),
    ];
  }

  SingleRpcCommand<void> updateSmbShareOp({
    required SmbShareDto share,
    required Map<String, dynamic> payload,
    bool isProtectedDataset = false,
  }) {
    final normalized = normalizeSmbUpdatePayload(payload);
    final opts = normalized['options'];
    final guestEnabled = opts is Map && opts['guestok'] == true;
    return SingleRpcCommand<void>(
      titleMessage: LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateSmbShare,
        {'p0': share.name},
      ),
      summaryMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdatesSmbShareStatusPurpose,
      ),
      warningMessages: [
        if (isProtectedDataset)
          const LocalizedMessage(StoragePlanL10nKey.sharePlanProtectedDatasetAclWarning),
        if (guestEnabled)
          const LocalizedMessage(StoragePlanL10nKey.sharePlanGuestOkWarning),
      ],
      stepTitleMessage: LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateSmbShareStep,
        {'p0': '${share.id}'},
      ),
      rpcMethod: 'sharing.smb.update',
      rpcParams: [share.id, normalized],
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> setSmbShareAclOp({
    required String shareName,
    required List<SmbShareAclEntryDto> entries,
  }) {
    final payload = {
      'share_name': shareName,
      'share_acl': entries.map((e) => e.toSetPayload()).toList(growable: false),
    };
    return SingleRpcCommand<void>(
      titleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateSmbShareAcl),
      summaryMessage: LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdatesShareLevelSmbAcl,
        {'p0': shareName},
      ),
      stepTitleMessage: LocalizedMessage(
        StoragePlanL10nKey.sharePlanSaveShareAcl,
        {'p0': shareName},
      ),
      rpcMethod: 'sharing.smb.setacl',
      rpcParams: [payload],
      parseResult: (_) {},
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. NFS Share CRUD (`sharing.nfs.*`) & Block Storage Monitor
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<NfsShareDto>> fetchNfsShares() async {
    final raw = await rpcClient.call('sharing.nfs.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => NfsShareDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  OrchestratedOperation<void> saveNfsShareOp({
    int? shareId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = shareId != null;
    final path = payload['path']?.toString() ?? '';
    final nets = payload['networks'] is List ? (payload['networks'] as List) : const [];
    final hosts = payload['hosts'] is List ? (payload['hosts'] as List) : const [];
    final unrestricted = (payload['enabled'] as bool? ?? true) && nets.isEmpty && hosts.isEmpty;
    final method = isEdit ? 'sharing.nfs.update' : 'sharing.nfs.create';
    final params = isEdit ? [shareId, payload] : [payload];
    return OrchestratedOperation<void>(
      preFlightMethods: [method],
      plan: ExecutionPlan(
        titleMessage: isEdit
            ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateNfsShareExport)
            : const LocalizedMessage(StoragePlanL10nKey.sharePlanCreateNfsShareExport),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanConfiguresNfsExportAndClient,
          {'p0': path},
        ),
        warningMessages: [
          if (unrestricted)
            const LocalizedMessage(StoragePlanL10nKey.sharePlanNoAuthorizedNetworksOrHosts),
        ],
        steps: [
          ExecutionStep(
            plainTitleMessage: isEdit
                ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateNfsShare, {'p0': '$shareId'})
                : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateNfsShare, {'p0': path}),
            rpcMethod: method,
            rpcParamsPreview: params,
          ),
        ],
      ),
      run: (rpc, _) async {
        if (path.isNotEmpty && !DatasetWritePolicy.isSafeMntPath(path)) {
          throw ArgumentError('Unsafe NFS export path: $path');
        }
        await rpc.call(method, params);
      },
    );
  }

  SingleRpcCommand<void> deleteNfsShareOp({required NfsShareDto share}) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteNfsShare),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanStopsExportingUnderlyingDatasetAnd,
          {'p0': share.path},
        ),
        stepTitleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanDeleteNfsExport,
          {'p0': '${share.id}'},
        ),
        rpcMethod: 'sharing.nfs.delete',
        rpcParams: [share.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  Future<BlockStorageMonitorDto> fetchBlockStorageMonitor() async {
    Future<List<Map<String, dynamic>>> safeQuery(String method) async {
      try {
        final raw = await rpcClient.call(method);
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(growable: false);
        }
      } catch (e) {
        developer.log(
          'Optional block storage probe failed; using defaults.',
          name: 'pooldeck.sharing_repo',
          error: e,
        );
      }
      return const [];
    }

    final results = await Future.wait([
      safeQuery('iscsi.target.query'),
      safeQuery('iscsi.extent.query'),
      safeQuery('iscsi.global.sessions'),
      safeQuery('nvmet.subsys.query'),
      safeQuery('nvmet.namespace.query'),
      safeQuery('nvmet.global.sessions'),
    ]);

    return BlockStorageMonitorDto(
      iscsiTargetNames: results[0]
          .map((e) => e['name']?.toString() ?? 'target-${e['id']}')
          .toList(growable: false),
      iscsiExtentCount: results[1].length,
      iscsiSessions: results[2]
          .map((e) => BlockStorageSessionDto(
                protocol: 'iSCSI',
                initiator: e['initiator']?.toString() ?? 'unknown-initiator',
                target: e['target']?.toString() ?? '',
                clientAddress: e['initiator_addr']?.toString() ?? '',
              ))
          .toList(growable: false),
      nvmetSubsysNames: results[3]
          .map((e) => e['name']?.toString() ?? e['subnqn']?.toString() ?? 'subsys-${e['id']}')
          .toList(growable: false),
      nvmetNamespaceCount: results[4].length,
      nvmetSessions: results[5]
          .map((e) => BlockStorageSessionDto(
                protocol: 'NVMe-oF',
                initiator: e['hostnqn']?.toString() ?? e['host']?.toString() ?? 'host',
                target: e['subnqn']?.toString() ?? e['subsys']?.toString() ?? '',
                clientAddress: e['address']?.toString() ?? '',
              ))
          .toList(growable: false),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. Local Users & Groups (`user.*`, `group.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<Map<String, String>> fetchShellChoices() async {
    try {
      final raw = await rpcClient.call('user.shell_choices');
      if (raw is Map) {
        return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (e) {
      developer.log(
        'Optional shell choices probe failed; using defaults.',
        name: 'pooldeck.sharing_repo',
        error: e,
      );
    }
    return const {
      '/usr/sbin/nologin': 'nologin',
      '/usr/bin/bash': 'bash',
      '/usr/bin/zsh': 'zsh',
      '/usr/bin/sh': 'sh',
    };
  }

  Future<List<NasGroupDto>> fetchGroups() async {
    final raw = await rpcClient.call('group.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => NasGroupDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  SingleRpcCommand<void> updateUserFullOp({
    required NasUserDto user,
    required Map<String, dynamic> payload,
  }) {
    final hasPubKey = payload['sshpubkey']?.toString().trim().isNotEmpty ?? false;
    return SingleRpcCommand<void>(
      titleMessage: LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateUser,
        {'p0': user.username},
      ),
      summaryMessage: hasPubKey
          ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateUserSummaryWithSsh)
          : const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateUserSummaryBasic),
      stepTitleMessage: LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateUserStep,
        {'p0': user.username},
      ),
      rpcMethod: 'user.update',
      rpcParams: [user.id, payload],
      redactPreview: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> saveGroupOp({
    int? groupId,
    required Map<String, dynamic> payload,
  }) {
    final isEdit = groupId != null;
    final name = payload['name']?.toString() ?? 'group';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateGroup, {'p0': name})
          : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateGroup, {'p0': name}),
      summaryMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanConfiguresGroupGidSmbSupport,
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateGroupStep, {'p0': '$groupId'})
          : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateGroupStep, {'p0': name}),
      rpcMethod: isEdit ? 'group.update' : 'group.create',
      rpcParams: isEdit ? [groupId, payload] : [payload],
      parseResult: (_) {},
    );
  }

  OrchestratedOperation<void> deleteGroupOp({required NasGroupDto group}) =>
      OrchestratedOperation<void>(
        preFlightMethods: const ['group.delete'],
        plan: ExecutionPlan(
          titleMessage: LocalizedMessage(
            StoragePlanL10nKey.sharePlanDeleteGroup,
            {'p0': group.name},
          ),
          summaryMessage: LocalizedMessage(
            StoragePlanL10nKey.sharePlanDeletesLocalGroupGidMember,
            {'p0': group.name, 'p1': '${group.gid}'},
          ),
          steps: [
            ExecutionStep(
              plainTitleMessage: LocalizedMessage(
                StoragePlanL10nKey.sharePlanDeleteGroupStep,
                {'p0': '${group.id}'},
              ),
              rpcMethod: 'group.delete',
              rpcParamsPreview: [group.id],
              isDestructive: true,
            ),
          ],
        ),
        run: (rpc, _) async {
          if (group.builtin) {
            throw StateError('Built-in system group "${group.name}" cannot be deleted.');
          }
          await rpc.call('group.delete', [group.id]);
        },
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 4. Storage Pool Lifecycle (`pool.*`)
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
    } catch (e) {
      developer.log(
        'Optional pool.is_upgraded probe failed; assuming upgraded.',
        name: 'pooldeck.sharing_repo',
        error: e,
      );
    }
    return true;
  }

  SingleRpcCommand<void> importPoolOp({required ImportablePoolDto pool}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanImportExistingPool,
          {'p0': pool.name},
        ),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanImportsExistingZfsPoolGuid,
          {'p0': pool.name, 'p1': pool.guid},
        ),
        stepTitleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanImportPool,
          {'p0': pool.name},
        ),
        rpcMethod: 'pool.import_pool',
        rpcParams: [
          {'guid': pool.guid},
        ],
        isJob: true,
        jobTimeout: const Duration(seconds: 120),
        parseResult: (_) {},
      );

  SingleRpcCommand<void> expandPoolOp({required PoolDto pool}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanExpandPool,
          {'p0': pool.name},
        ),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanExpandsZfsPoolOnlineTo,
          {'p0': pool.name},
        ),
        stepTitleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanExpandPoolStep,
          {'p0': pool.name},
        ),
        rpcMethod: 'pool.expand',
        rpcParams: [pool.id],
        isJob: true,
        jobTimeout: const Duration(seconds: 120),
        parseResult: (_) {},
      );

  SingleRpcCommand<void> attachDiskToVdevOp({
    required PoolDto pool,
    required VdevTopologyDto vdev,
    required DiskDto newDisk,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanAttachMirrorDiskTo,
          {'p0': pool.name},
        ),
        summaryMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanAttachesUnusedDriveToVdev,
          {
            'p0': newDisk.name,
            'p1': newDisk.model,
            'p2': vdev.type,
            'p3': vdev.diskNames.join(', '),
          },
        ),
        warningMessages: [
          LocalizedMessage(
            StoragePlanL10nKey.sharePlanDestructiveWarningAllExistingData,
            {'p0': newDisk.name},
          ),
        ],
        stepTitleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanAttachToVdev,
          {'p0': newDisk.name, 'p1': vdev.guid},
        ),
        rpcMethod: 'pool.attach',
        rpcParams: [
          pool.id,
          {'target_vdev': vdev.guid, 'new_disk': newDisk.name},
        ],
        isDestructive: true,
        isBackgroundJob: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> upgradePoolOp({required PoolDto pool}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanUpgradeZfsFeatureFlagsOn,
          {'p0': pool.name},
        ),
        summaryMessage: const LocalizedMessage(
          StoragePlanL10nKey.sharePlanEnablesTheLatestOpenzfsFeature,
        ),
        warningMessages: const [
          LocalizedMessage(StoragePlanL10nKey.sharePlanIrreversibleOneWayOperationAfter),
        ],
        stepTitleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanUpgradeZfsFlagsOn,
          {'p0': pool.name},
        ),
        rpcMethod: 'pool.upgrade',
        rpcParams: [pool.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> exportPoolOp({
    required PoolDto pool,
    required bool cascade,
    required bool restartServices,
    required bool destroy,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: destroy
            ? LocalizedMessage(StoragePlanL10nKey.sharePlanDestroyExportPool, {'p0': pool.name})
            : LocalizedMessage(StoragePlanL10nKey.sharePlanExportDisconnectPool, {'p0': pool.name}),
        summaryMessage: destroy
            ? LocalizedMessage(StoragePlanL10nKey.sharePlanWarningPermanentlyWipesAllData, {'p0': pool.name})
            : LocalizedMessage(StoragePlanL10nKey.sharePlanSafelyUnmountsWhilePreservingOn, {'p0': pool.name}),
        warningMessages: [
          if (destroy)
            const LocalizedMessage(StoragePlanL10nKey.sharePlanCriticalDestroyTrueIsChecked)
          else
            const LocalizedMessage(StoragePlanL10nKey.sharePlanOnDiskDataIsPreserved),
        ],
        stepTitleMessage: LocalizedMessage(
          StoragePlanL10nKey.sharePlanExportPool,
          {'p0': pool.name},
        ),
        rpcMethod: 'pool.export',
        rpcParams: [
          pool.id,
          {'cascade': cascade, 'restart_services': restartServices, 'destroy': destroy},
        ],
        isDestructive: true,
        isJob: true,
        jobTimeout: const Duration(seconds: 120),
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // Payload Normalizers (Shared by Dry-Run Preview & Execution)
  // ═══════════════════════════════════════════════════════════════════════════

  static Map<String, dynamic> normalizeSmbUpdatePayload(Map<String, dynamic> raw) {
    final out = Map<String, dynamic>.from(raw);
    if (out.containsKey('abe')) {
      final abeVal = out.remove('abe');
      out.putIfAbsent('access_based_share_enumeration', () => abeVal);
    }
    if (out.containsKey('ro')) {
      final roVal = out.remove('ro');
      out.putIfAbsent('readonly', () => roVal);
    }
    if (out['purpose'] == 'PRIVATE_DATASETS') {
      out['purpose'] = 'PRIVATE_DATASETS_SHARE';
    }
    final hasTopGuestOk = out.containsKey('guestok');
    final guestOkVal = out.remove('guestok');
    final purpose = out['purpose']?.toString() ?? '';
    if (hasTopGuestOk && purpose == 'LEGACY_SHARE') {
      final opts = out['options'] is Map
          ? Map<String, dynamic>.from(out['options'] as Map)
          : <String, dynamic>{};
      opts['purpose'] = 'LEGACY_SHARE';
      opts['guestok'] = guestOkVal == true;
      out['options'] = opts;
    }
    return out;
  }

  static Map<String, dynamic> normalizeWebShareConfigPayload(
    Map<String, dynamic> payload,
  ) =>
      WebShareAndS3Repository.normalizeWebShareConfigPayload(payload);

  static Map<String, dynamic> normalizeS3UpdatePayload(
    Map<String, dynamic> raw,
  ) =>
      WebShareAndS3Repository.normalizeS3UpdatePayload(raw);
}
