import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';

/// Modular repository for sharing, accounts, and pool lifecycle:
/// - SMB Share Lifecycle Edit, Presets & Share ACL (`sharing.smb.*`)
/// - NFS Share Full CRUD (`sharing.nfs.*`)
/// - iSCSI & NVMe-oF Read-Only Monitoring (`iscsi.*`, `nvmet.*`)
/// - Full Local Users (`user.shell_choices`, `user.update`) & Groups (`group.*`)
/// - Storage Pool Lifecycle (`pool.import_find/import_pool/expand/attach/export/is_upgraded/upgrade`)
class SharingAndPoolRepository {
  SharingAndPoolRepository({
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
    final normalized = normalizeSmbUpdatePayload(payload);
    final opts = normalized['options'];
    final guestEnabled = opts is Map && opts['guestok'] == true;
    final warnings = <String>[
      if (isProtectedDataset)
        isZh
            ? '底层数据集受复杂 ACL 保护：本次仅更新 SMB 共享层参数，严禁且不会修改底层文件系统 ACL。'
            : 'Underlying dataset has complex ACL protection: only SMB share parameters are updated; filesystem ACLs stay untouched.',
      if (guestEnabled)
        isZh
            ? '注意：开启匿名访客访问（guestok）会允许局域网免密读写，建议仅用于只读公共目录。'
            : 'Warning: enabling guest access (guestok) allows unauthenticated LAN access.',
    ];
    return ExecutionPlan(
      title: isZh ? '更新 SMB 共享「${share.name}」' : 'Update SMB Share "${share.name}"',
      summary: isZh
          ? '调整 SMB 共享启停、用途预设、匿名访问与浏览可见性参数。'
          : 'Updates SMB share status, purpose preset, guest access, and browsing options.',
      warnings: warnings,
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新 SMB 共享 #${share.id}' : 'Update SMB share #${share.id}',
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
      [shareId, normalizeSmbUpdatePayload(payload)],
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
      title: isZh ? '更新 SMB 共享级权限 (Share ACL)' : 'Update SMB Share ACL',
      summary: isZh
          ? '更新共享「$shareName」的 SMB 入口访问控制列表（不改动底层 ZFS 文件系统 ACL）。'
          : 'Updates Share-level SMB ACL for "$shareName" without altering underlying filesystem ACLs.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '保存「$shareName」Share ACL' : 'Save "$shareName" Share ACL',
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
      title: isZh
          ? (isEdit ? '更新 NFS 共享导出' : '新建 NFS 共享导出')
          : (isEdit ? 'Update NFS Share Export' : 'Create NFS Share Export'),
      summary: isZh
          ? '配置路径 $path 的 NFS 网络导出与访问白名单。'
          : 'Configures NFS export and client allowlist for $path.',
      warnings: [
        if (unrestricted)
          isZh
              ? '当前未设置允许网段或主机白名单，同一网络内的所有设备均可挂载此 NFS 目录！强烈建议限定局域网网段（如 192.168.1.0/24）。'
              : 'No authorized networks or hosts configured — any host on the network can mount this NFS share! Restricting to a LAN CIDR is strongly recommended.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新 NFS 共享 #$shareId' : '新建 NFS 共享 $path')
              : (isEdit ? 'Update NFS share #$shareId' : 'Create NFS share $path'),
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
      title: isZh ? '删除 NFS 共享' : 'Delete NFS Share',
      summary: isZh
          ? '停止导出 ${share.path}（底层数据集和文件不受影响）。'
          : 'Stops exporting ${share.path} (underlying dataset and files remain intact).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除 NFS 导出 #${share.id}' : 'Delete NFS export #${share.id}',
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
      title: isZh ? '更新用户「${user.username}」配置' : 'Update User "${user.username}"',
      summary: isZh
          ? '更新账号资料、邮箱、SSH 公钥、Shell、SMB 开关及所属用户组。${hasPubKey ? '（保存 SSH 公钥后可直接满足 SSH 免密登录与防锁死要求）' : ''}'
          : 'Updates profile, email, SSH public key, shell, SMB access, and group memberships.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '更新用户「${user.username}」' : 'Update user "${user.username}"',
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
      title: isZh
          ? (isEdit ? '更新用户组「$name」' : '新建用户组「$name」')
          : (isEdit ? 'Update Group "$name"' : 'Create Group "$name"'),
      summary: isZh
          ? '配置用户组 GID、SMB 权限开关及成员归属（支持自定义 GID 对齐 Docker PGID）。'
          : 'Configures group GID, SMB support, and member assignments.',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? (isEdit ? '更新用户组 #$groupId' : '新建用户组「$name」')
              : (isEdit ? 'Update group #$groupId' : 'Create group "$name"'),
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
      title: isZh ? '删除用户组「${group.name}」' : 'Delete Group "${group.name}"',
      summary: isZh
          ? '删除本地用户组「${group.name}」(GID ${group.gid})，成员账号本身不会被删除。'
          : 'Deletes local group "${group.name}" (GID ${group.gid}); member user accounts remain.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除用户组 #${group.id}' : 'Delete group #${group.id}',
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
      title: isZh ? '导入已有 ZFS 存储池「${pool.name}」' : 'Import Existing Pool "${pool.name}"',
      summary: isZh
          ? '将机箱内检测到的存量 ZFS 池「${pool.name}」(GUID: ${pool.guid}) 挂载上线，不格式化任何已有数据。'
          : 'Imports existing ZFS pool "${pool.name}" (GUID: ${pool.guid}) online without erasing data.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '执行池导入任务「${pool.name}」' : 'Import pool "${pool.name}"',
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
      title: isZh ? '在线扩展存储池「${pool.name}」容量' : 'Expand Pool "${pool.name}"',
      summary: isZh
          ? '当您已将存储池中的所有成员盘替换为更大容量硬盘后，触发 ZFS 在线释放新增空间（不中断共享服务）。'
          : 'Expands ZFS pool "${pool.name}" online to claim full capacity after upgrading member drives.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '在线扩容池「${pool.name}」' : 'Expand pool "${pool.name}"',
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
      title: isZh
          ? '为「${pool.name}」加盘构建/扩展镜像'
          : 'Attach Mirror Disk to "${pool.name}"',
      summary: isZh
          ? '将空闲硬盘 ${newDisk.name} (${newDisk.model}) 附加至 ${vdev.type} Vdev (${vdev.diskNames.join(", ")})，升级为冗余镜像保护。'
          : 'Attaches unused drive ${newDisk.name} (${newDisk.model}) to ${vdev.type} vdev for mirror redundancy.',
      warnings: [
        isZh
            ? '高危提示：新选中的硬盘 ${newDisk.name} 上的所有旧数据将被彻底清空并开始同步（Resilver）。'
            : 'Destructive warning: all existing data on ${newDisk.name} will be permanently erased during resilver.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? '附加 ${newDisk.name} 至 Vdev ${vdev.guid}'
              : 'Attach ${newDisk.name} to vdev ${vdev.guid}',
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
      title: isZh ? '升级存储池「${pool.name}」ZFS 特性版本' : 'Upgrade ZFS Feature Flags on "${pool.name}"',
      summary: isZh
          ? '启用当前 TrueNAS 版本支持的最新 OpenZFS 特性标志。'
          : 'Enables the latest OpenZFS feature flags supported by this TrueNAS release.',
      warnings: [
        isZh
            ? '单向不可逆警示：升级后存储池无法回退，旧版本 TrueNAS 或其他较老 ZFS 系统将无法导入该池！'
            : 'Irreversible one-way operation: after upgrading, older TrueNAS / OpenZFS versions will NOT be able to import this pool!',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '执行 ZFS 特性升级「${pool.name}」' : 'Upgrade ZFS flags on "${pool.name}"',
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
      title: isZh
          ? (destroy ? '销毁并导出存储池「${pool.name}」' : '安全导出 / 断开存储池「${pool.name}」')
          : (destroy ? 'Destroy & Export Pool "${pool.name}"' : 'Export / Disconnect Pool "${pool.name}"'),
      summary: isZh
          ? (destroy
              ? '警告：将永久抹除存储池「${pool.name}」上的全部数据并解除挂载！'
              : '安全卸载存储池「${pool.name}」并保留盘上数据（可随时在当前或新主机重新导入）。')
          : (destroy
              ? 'WARNING: Permanently wipes all data on "${pool.name}" and disconnects it!'
              : 'Safely unmounts "${pool.name}" while preserving on-disk data for later import.'),
      warnings: [
        if (destroy)
          isZh
              ? '极高危：已勾选 destroy=true，所有数据集、快照与共享文件将被永久摧毁且无法找回！'
              : 'CRITICAL: destroy=true is checked — all datasets, snapshots, and files will be permanently destroyed!',
        if (!destroy)
          isZh
              ? '盘上数据将被保留（destroy=false），但在重新导入前依赖该池的共享与应用将暂时不可用。'
              : 'On-disk data is preserved (destroy=false), though shares/apps on this pool will stop until re-imported.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '导出存储池「${pool.name}」' : 'Export pool "${pool.name}"',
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

  ExecutionPlan planUpdateWebShareConfig({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = normalizeWebShareConfigPayload(payload);
    final mcpWrite = normalized['mcp_enabled'] == true &&
        normalized['mcp_allow_write'] == true;
    return ExecutionPlan(
      title: isZh ? '更新 WebShare 全局设置' : 'Update Global WebShare Settings',
      summary: isZh
          ? '配置浏览器文件共享的 TrueSearch 索引、Passkey 无密码策略与 AI MCP 助手接入开关。'
          : 'Updates WebShare search indexing, Passkey policy, and AI MCP server access.',
      warnings: [
        if (mcpWrite)
          isZh
              ? '安全提示：已开启 AI MCP 写入权限，AI 助手将能在允许组内创建新文件/目录（无法覆盖或删除已有文件）。'
              : 'Security notice: AI MCP write access enabled — assistants can create new files/folders (existing files cannot be overwritten/deleted).',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '保存 WebShare 服务配置' : 'Update WebShare service config',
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
    final normalized = normalizeWebShareConfigPayload(payload);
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
      title: isEdit
          ? (isZh ? '更新 WebShare 共享「$name」' : 'Update WebShare "$name"')
          : (isZh ? '新建 WebShare 网页共享「$name」' : 'Create WebShare "$name"'),
      summary: isZh
          ? '通过 TrueNAS 27.0 原生 WebShare 协议发布目录 ${payload['path'] ?? ''}，可直接在浏览器访问并参与 TrueSearch 索引。'
          : 'Publishes ${payload['path'] ?? ''} over TrueNAS 27.0 WebShare for browser access and TrueSearch indexing.',
      steps: [
        ExecutionStep(
          plainTitle: isEdit
              ? (isZh ? '更新 WebShare 共享' : 'Update WebShare share')
              : (isZh ? '创建 WebShare 共享' : 'Create WebShare share'),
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
      title: isZh
          ? '删除 WebShare 共享「${share.name}」'
          : 'Delete WebShare "${share.name}"',
      summary: isZh
          ? '停止通过网页共享发布目录 ${share.path}，并断开当前访问该共享的浏览器会话（底层 ZFS 文件完好保留）。'
          : 'Removes WebShare publication for ${share.path} and disconnects active browser clients (underlying ZFS files stay intact).',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '移除 WebShare 共享条目' : 'Delete WebShare entry',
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
      title: isZh ? '更新原生 S3 服务配置' : 'Update Native S3 Service Config',
      summary: isZh
          ? '调整 TrueNAS 27.0 原生 S3 监听端口、TLS、区域与托管根数据集设置。'
          : 'Updates TrueNAS 27.0 native S3 listeners, TLS, region, and managed root dataset.',
      warnings: [
        if (restarts)
          isZh
              ? '提示：修改监听地址/端口、线程数或区域将短暂重启 S3 服务。'
              : 'Notice: Changing listeners, reactor threads, or region will restart the S3 service.',
      ],
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '保存 S3 全局配置' : 'Update S3 global config',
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

  ExecutionPlan planSaveS3Bucket({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isEdit = existingId != null;
    final effectivePayload = isEdit
        ? normalizeS3UpdatePayload(payload)
        : Map<String, dynamic>.from(payload);
    final name = effectivePayload['name']?.toString() ?? '';
    final layout = payload['layout']?.toString() ?? 'BUCKET';
    return ExecutionPlan(
      title: isEdit
          ? (isZh ? '更新 S3 存储桶「$name」' : 'Update S3 Bucket "$name"')
          : (isZh ? '创建 S3 存储桶「$name」' : 'Create S3 Bucket "$name"'),
      summary: isEdit
          ? (isZh
              ? '更新 S3 存储桶启用状态与归属账号配置。'
              : 'Updates S3 bucket enabled state and ownership.')
          : (layout == 'DATASET'
              ? (isZh
                  ? '以只读叠加模式（DATASET 布局）将现有数据集 ${payload['dataset'] ?? ''} 暴露为 S3 存储桶，不破坏现有 SMB/NFS 文件。'
                  : 'Exposes existing dataset ${payload['dataset'] ?? ''} as a read-only S3 bucket (DATASET layout) without modifying SMB/NFS files.')
              : (isZh
                  ? '新建标准读写 ZFS 原生 S3 存储桶「$name」（支持 ZFS 快照与配额）。'
                  : 'Creates a native read-write ZFS-backed S3 bucket "$name" inheriting ZFS snapshots & quotas.')),
      steps: [
        ExecutionStep(
          plainTitle: isEdit
              ? (isZh ? '更新 S3 存储桶' : 'Update S3 bucket')
              : (isZh ? '创建 S3 存储桶' : 'Create S3 bucket'),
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
      final updatePayload = normalizeS3UpdatePayload(payload);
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
      title: isZh
          ? '注销 S3 存储桶「${bucket.name}」'
          : 'Deregister S3 Bucket "${bucket.name}"',
      summary: isZh
          ? '停止通过 S3 协议提供存储桶「${bucket.name}」。底层 ZFS 数据集（${bucket.dataset}）与已存入对象将完好保留在硬盘上。'
          : 'Stops serving S3 bucket "${bucket.name}". Its underlying ZFS dataset (${bucket.dataset}) and objects remain safely intact on disk.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '注销 S3 存储桶注册' : 'Deregister S3 bucket',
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
      title: isZh
          ? '签发 S3 访问密钥「${payload['name'] ?? ''}」'
          : 'Create S3 Access Key "${payload['name'] ?? ''}"',
      summary: isZh
          ? '为账号 ${payload['username'] ?? ''} 生成一组仅用于 S3 SigV4 签名的 Access Key / Secret（无法登录 TrueNAS 管理后台）。Secret 仅在创建成功时展示一次。'
          : 'Issues a SigV4 S3 credential pair bound to ${payload['username'] ?? ''} (cannot log into TrueNAS admin API). Secret is revealed once only.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '签发 S3 SigV4 密钥' : 'Issue S3 SigV4 access key',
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
      title: isZh
          ? '吊销 S3 访问密钥「${accessKey.name}」'
          : 'Delete S3 Access Key "${accessKey.name}"',
      summary: isZh
          ? '吊销密钥 ${accessKey.accessKey} 后，使用该密钥签名的备份工具或应用将立即失去 S3 访问权限。'
          : 'Revokes key ${accessKey.accessKey}; backup clients signing requests with it will immediately lose S3 access.',
      steps: [
        ExecutionStep(
          plainTitle: isZh ? '删除 S3 访问密钥' : 'Delete S3 access key',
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
