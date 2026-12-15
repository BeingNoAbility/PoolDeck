import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

part 'sharing_and_pool_repository_pools_and_v27.dart';

/// Modular repository for sharing, accounts, and pool lifecycle:
/// - SMB Share Lifecycle Edit, Presets & Share ACL (`sharing.smb.*`)
/// - NFS Share Full CRUD (`sharing.nfs.*`)
/// - iSCSI & NVMe-oF Read-Only Monitoring (`iscsi.*`, `nvmet.*`)
/// - Full Local Users (`user.shell_choices`, `user.update`) & Groups (`group.*`)
/// - Storage Pool Lifecycle (`pool.import_find/import_pool/expand/attach/export/is_upgraded/upgrade`)
abstract class _SharingAndPoolRepositoryBase {
  _SharingAndPoolRepositoryBase({
    required this.rpcClient,
    required this.nasRepository,
  });

  final TrueNasRpcClient rpcClient;
  final NasRepository nasRepository;

  bool get isReadOnlySession => nasRepository.isReadOnlySession;
  bool get isConnected => nasRepository.isConnected;
  bool get supportsSmbStatus => nasRepository.capabilities.supportsSmbStatus;
  bool get supportsTrueSearch => nasRepository.capabilities.supportsTrueSearch;
  bool get supportsWebShare => nasRepository.capabilities.supportsWebShare;
  bool get supportsNativeS3 => nasRepository.capabilities.supportsNativeS3;

  /// TrueNAS 27.0+: Fetches active SMB client sessions and open file locks via
  /// read-only `smb.status`. Returns `null` cleanly on TrueNAS 25.x.
  Future<SmbLiveStatusDto?> fetchSmbStatus() async {
    if (!supportsSmbStatus) return null;
    try {
      final results = await Future.wait<dynamic>([
        rpcClient.call('smb.status', const ['SESSIONS']).catchError((_) => null),
        rpcClient.call('smb.status', const ['LOCKS']).catchError((_) => null),
      ]);
      final rawSessions = results[0];
      final rawLocks = results[1];
      final sessions = rawSessions is List
          ? rawSessions
              .whereType<Map>()
              .map(
                (m) => SmbLiveSessionDto.fromJson(Map<String, dynamic>.from(m)),
              )
              .toList(growable: false)
          : const <SmbLiveSessionDto>[];
      final locks = rawLocks is List
          ? rawLocks
              .whereType<Map>()
              .map(
                (m) => SmbOpenFileLockDto.fromJson(Map<String, dynamic>.from(m)),
              )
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

  void _requireWritable(String action) {
    if (isReadOnlySession) {
      throw ReadOnlySessionException(action);
    }
  }

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. SMB Edit, Presets & Share ACL (`sharing.smb.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<SmbPresetDto>> fetchSmbPresets() async {
    try {
      final raw = await rpcClient.call('sharing.smb.presets');
      if (raw is Map) {
        final out = <SmbPresetDto>[];
        for (final entry in raw.entries) {
          final key = entry.key.toString();
          final val = entry.value;
          final verbose = val is Map
              ? (val['verbose_name']?.toString() ?? key)
              : key;
          out.add(SmbPresetDto(key: key, verboseName: verbose));
        }
        if (out.isNotEmpty) return out;
      }
    } catch (_) {}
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
    } catch (_) {}
    return const [
      SmbShareAclEntryDto(
        aeWhoSid: 'S-1-1-0',
        aeWhoStr: 'Everyone',
        aePerm: 'FULL',
        aeType: 'ALLOWED',
      ),
    ];
  }

  ExecutionPlan planUpdateSmbShare({
    required SmbShareDto share,
    required Map<String, dynamic> payload,
    required bool isProtectedDataset,
    required bool isZh,
  }) {
    final normalized = SharingAndPoolRepository.normalizeSmbUpdatePayload(payload);
    final opts = normalized['options'];
    final guestEnabled = opts is Map && opts['guestok'] == true;
    final warnings = <String>[
      if (isProtectedDataset)
        'Underlying dataset has complex ACL protection: only SMB share parameters are updated; filesystem ACLs stay untouched.',
      if (guestEnabled)
        'Warning: enabling guest access (guestok) allows unauthenticated LAN access.',
    ];
    final warningMessages = <LocalizedMessage>[
      if (isProtectedDataset)
        const LocalizedMessage(
          StoragePlanL10nKey.sharePlanProtectedDatasetAclWarning,
        ),
      if (guestEnabled)
        const LocalizedMessage(StoragePlanL10nKey.sharePlanGuestOkWarning),
    ];
    return ExecutionPlan(
      title: 'Update SMB Share "${share.name}"',
      titleMessage: LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdateSmbShare,
        {'p0': (share.name).toString()},
      ),
      summary:
          'Updates SMB share status, purpose preset, guest access, and browsing options.',
      summaryMessage: const LocalizedMessage(
        StoragePlanL10nKey.sharePlanUpdatesSmbShareStatusPurpose,
      ),
      warnings: warnings,
      warningMessages: warningMessages,
      steps: [
        ExecutionStep(
          plainTitle: 'Update SMB share #${share.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateSmbShare1998, {'p0': (share.id).toString()}),
          rpcMethod: 'sharing.smb.update',
          rpcParamsPreview: [share.id, normalized],
        ),
      ],
    );
  }

  Future<void> updateSmbShare({
    required int shareId,
    required Map<String, dynamic> payload,
  }) async {
    _requireWritable('sharing.smb.update');
    await rpcClient.call(
      'sharing.smb.update',
      [shareId, SharingAndPoolRepository.normalizeSmbUpdatePayload(payload)],
    );
  }

  ExecutionPlan planSetSmbShareAcl({
    required String shareName,
    required List<SmbShareAclEntryDto> entries,
    required bool isZh,
  }) {
    final payload = {
      'share_name': shareName,
      'share_acl': entries.map((e) => e.toSetPayload()).toList(growable: false),
    };
    return ExecutionPlan(
      title: 'Update SMB Share ACL',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateSmbShareAcl),
      summary: 'Updates Share-level SMB ACL for "$shareName" without altering underlying filesystem ACLs.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanUpdatesShareLevelSmbAcl, {'p0': (shareName).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Save "$shareName" Share ACL',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanSaveShareAcl, {'p0': (shareName).toString()}),
          rpcMethod: 'sharing.smb.setacl',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<void> setSmbShareAcl({
    required String shareName,
    required List<SmbShareAclEntryDto> entries,
  }) async {
    _requireWritable('sharing.smb.setacl');
    await rpcClient.call('sharing.smb.setacl', [
      {
        'share_name': shareName,
        'share_acl': entries.map((e) => e.toSetPayload()).toList(growable: false),
      },
    ]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. NFS Share CRUD (`sharing.nfs.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<NfsShareDto>> fetchNfsShares() async {
    final raw = await rpcClient.call('sharing.nfs.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => NfsShareDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveNfsShare({
    int? shareId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = shareId != null;
    final path = payload['path']?.toString() ?? '';
    final nets = payload['networks'] is List ? (payload['networks'] as List) : const [];
    final hosts = payload['hosts'] is List ? (payload['hosts'] as List) : const [];
    final unrestricted = (payload['enabled'] as bool? ?? true) && nets.isEmpty && hosts.isEmpty;
    return ExecutionPlan(
      title: (isEdit ? 'Update NFS Share Export' : 'Create NFS Share Export'),
          titleMessage: (isEdit ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateNfsShareExport) : const LocalizedMessage(StoragePlanL10nKey.sharePlanCreateNfsShareExport)),
      summary: 'Configures NFS export and client allowlist for $path.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanConfiguresNfsExportAndClient, {'p0': (path).toString()}),
      warnings: [
        if (unrestricted)
          'No authorized networks or hosts configured — any host on the network can mount this NFS share! Restricting to a LAN CIDR is strongly recommended.',
      ],
          warningMessages: [
        if (unrestricted)
          const LocalizedMessage(StoragePlanL10nKey.sharePlanNoAuthorizedNetworksOrHosts),
      ],
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update NFS share #$shareId' : 'Create NFS share $path'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateNfsShare, {'p0': (shareId).toString()}) : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateNfsShare, {'p0': (path).toString()})),
          rpcMethod: isEdit ? 'sharing.nfs.update' : 'sharing.nfs.create',
          rpcParamsPreview: isEdit ? [shareId, payload] : [payload],
        ),
      ],
    );
  }

  Future<void> saveNfsShare({
    int? shareId,
    required Map<String, dynamic> payload,
  }) async {
    final path = payload['path']?.toString() ?? '';
    if (path.isNotEmpty && !DatasetWritePolicy.isSafeMntPath(path)) {
      throw ArgumentError('Unsafe NFS export path: $path');
    }
    if (shareId != null) {
      _requireWritable('sharing.nfs.update');
      await rpcClient.call('sharing.nfs.update', [shareId, payload]);
    } else {
      _requireWritable('sharing.nfs.create');
      await rpcClient.call('sharing.nfs.create', [payload]);
    }
  }

  ExecutionPlan planDeleteNfsShare({
    required NfsShareDto share,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete NFS Share',
          titleMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteNfsShare),
      summary: 'Stops exporting ${share.path} (underlying dataset and files remain intact).',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanStopsExportingUnderlyingDatasetAnd, {'p0': (share.path).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete NFS export #${share.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteNfsExport, {'p0': (share.id).toString()}),
          rpcMethod: 'sharing.nfs.delete',
          rpcParamsPreview: [share.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteNfsShare(int shareId) async {
    _requireWritable('sharing.nfs.delete');
    await rpcClient.call('sharing.nfs.delete', [shareId]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. iSCSI & NVMe-oF Read-Only Monitor (`iscsi.*`, `nvmet.*`)
  // ═══════════════════════════════════════════════════════════════════════════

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
      } catch (_) {}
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

    final iscsiTargets = results[0]
        .map((e) => e['name']?.toString() ?? 'target-${e['id']}')
        .toList(growable: false);
    final iscsiExtents = results[1].length;
    final iscsiSessions = results[2]
        .map(
          (e) => BlockStorageSessionDto(
            protocol: 'iSCSI',
            initiator: e['initiator']?.toString() ?? 'unknown-initiator',
            target: e['target']?.toString() ?? '',
            clientAddress: e['initiator_addr']?.toString() ?? '',
          ),
        )
        .toList(growable: false);

    final nvmetSubsys = results[3]
        .map((e) => e['name']?.toString() ?? e['subnqn']?.toString() ?? 'subsys-${e['id']}')
        .toList(growable: false);
    final nvmetNamespaces = results[4].length;
    final nvmetSessions = results[5]
        .map(
          (e) => BlockStorageSessionDto(
            protocol: 'NVMe-oF',
            initiator: e['hostnqn']?.toString() ?? e['host']?.toString() ?? 'host',
            target: e['subnqn']?.toString() ?? e['subsys']?.toString() ?? '',
            clientAddress: e['address']?.toString() ?? '',
          ),
        )
        .toList(growable: false);

    return BlockStorageMonitorDto(
      iscsiTargetNames: iscsiTargets,
      iscsiExtentCount: iscsiExtents,
      iscsiSessions: iscsiSessions,
      nvmetSubsysNames: nvmetSubsys,
      nvmetNamespaceCount: nvmetNamespaces,
      nvmetSessions: nvmetSessions,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 4. Full Local Users (`user.shell_choices`, `user.update`) & Groups (`group.*`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<Map<String, String>> fetchShellChoices() async {
    try {
      final raw = await rpcClient.call('user.shell_choices');
      if (raw is Map) {
        return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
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

  ExecutionPlan planUpdateUserFull({
    required NasUserDto user,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final redacted = SystemOpsRepository.redactSensitivePreview(payload);
    final hasPubKey = (payload['sshpubkey']?.toString().trim().isNotEmpty ?? false);
    return ExecutionPlan(
      title: 'Update User "${user.username}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateUser, {'p0': (user.username).toString()}),
      summary: 'Updates profile, email, SSH public key, shell, SMB access, and group memberships.',
      summaryMessage: hasPubKey
          ? const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateUserSummaryWithSsh)
          : const LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateUserSummaryBasic),
      steps: [
        ExecutionStep(
          plainTitle: 'Update user "${user.username}"',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateUser5e8f, {'p0': (user.username).toString()}),
          rpcMethod: 'user.update',
          rpcParamsPreview: [user.id, redacted],
        ),
      ],
    );
  }

  Future<void> updateUserFull({
    required int userId,
    required Map<String, dynamic> payload,
  }) async {
    _requireWritable('user.update');
    await rpcClient.call('user.update', [userId, payload]);
  }

  ExecutionPlan planSaveGroup({
    int? groupId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = groupId != null;
    final name = payload['name']?.toString() ?? 'group';
    return ExecutionPlan(
      title: (isEdit ? 'Update Group "$name"' : 'Create Group "$name"'),
          titleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateGroup, {'p0': (name).toString()}) : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateGroup, {'p0': (name).toString()})),
      summary: 'Configures group GID, SMB support, and member assignments.',
          summaryMessage: const LocalizedMessage(StoragePlanL10nKey.sharePlanConfiguresGroupGidSmbSupport),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update group #$groupId' : 'Create group "$name"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(StoragePlanL10nKey.sharePlanUpdateGroup5d0c, {'p0': (groupId).toString()}) : LocalizedMessage(StoragePlanL10nKey.sharePlanCreateGroupc313, {'p0': (name).toString()})),
          rpcMethod: isEdit ? 'group.update' : 'group.create',
          rpcParamsPreview: isEdit ? [groupId, payload] : [payload],
        ),
      ],
    );
  }

  Future<void> saveGroup({
    int? groupId,
    required Map<String, dynamic> payload,
  }) async {
    if (groupId != null) {
      _requireWritable('group.update');
      await rpcClient.call('group.update', [groupId, payload]);
    } else {
      _requireWritable('group.create');
      await rpcClient.call('group.create', [payload]);
    }
  }

  ExecutionPlan planDeleteGroup({
    required NasGroupDto group,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Group "${group.name}"',
          titleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteGroup, {'p0': (group.name).toString()}),
      summary: 'Deletes local group "${group.name}" (GID ${group.gid}); member user accounts remain.',
          summaryMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanDeletesLocalGroupGidMember, {'p0': (group.name).toString(), 'p1': (group.gid).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete group #${group.id}',
          plainTitleMessage: LocalizedMessage(StoragePlanL10nKey.sharePlanDeleteGroupa823, {'p0': (group.id).toString()}),
          rpcMethod: 'group.delete',
          rpcParamsPreview: [group.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> deleteGroup(NasGroupDto group) async {
    if (group.builtin) {
      throw StateError('Built-in system group "${group.name}" cannot be deleted.');
    }
    _requireWritable('group.delete');
    await rpcClient.call('group.delete', [group.id]);
  }



}

class SharingAndPoolRepository extends _SharingAndPoolRepositoryBase
    with
        _SharingAndPoolRepositoryPoolsAndV27 {
  SharingAndPoolRepository({
    required super.rpcClient,
    required super.nasRepository,
  });

  /// Normalizes a `sharing.smb.update` payload to TrueNAS 25.10's strict
  /// Pydantic schema (`access_based_share_enumeration`, no top-level `abe` or
  /// `guestok`; `guestok` is nested under `options` only for `LEGACY_SHARE`).
  static Map<String, dynamic> normalizeSmbUpdatePayload(
    Map<String, dynamic> raw,
  ) {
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

  /// Normalizes `webshare.update` payloads so TrueNAS 27.0 server invariants
  /// hold identically in both Dry-Run preview and live execution:
  /// - Enabling MCP requires at least one allowed group (`truenas_webshare` by
  ///   default, which is built into TrueNAS 27.0+).
  /// - Disabling MCP forces `mcp_allow_write` off.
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

  /// Normalizes a `sharing.s3.update` payload to match TrueNAS 27.0's strict
  /// schema & `truenas/webui`'s `s3-bucket-form`: `dataset` and `layout` are
  /// create-time immutable and must be stripped on update.
  static Map<String, dynamic> normalizeS3UpdatePayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    out.remove('dataset');
    out.remove('layout');
    return out;
  }
}
