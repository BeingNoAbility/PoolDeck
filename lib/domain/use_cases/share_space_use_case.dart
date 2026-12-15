import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Plain-language per-member folder access level.
enum FamilyAccessLevel {
  hidden,
  readOnly,
  readWrite,
}

/// Stateless round-trip compiler between PoolDeck's 3-level Family Permission
/// Matrix and authentic TrueNAS 25.10 NFSv4 DACL entries.
class FamilyAclCompiler {
  const FamilyAclCompiler();

  /// Compiles a per-UID family access map into a clean, canonical NFSv4 DACL.
  ///
  /// Always preserves `owner@` and `GROUP 544` (`builtin_administrators`) so
  /// the NAS administrator never locks themselves out, while omitting
  /// `builtin_users` (545) so `hidden` members truly have no access.
  ///
  /// When [existingAcl] is provided, any non-family ACEs (such as `USER/GROUP
  /// 568 apps` or custom local groups) are losslessly preserved instead of
  /// being wiped out.
  List<Map<String, dynamic>> compileNfs4Dacl(
    Map<int, FamilyAccessLevel> accessByUid, {
    FilesystemAclDto? existingAcl,
    Set<int>? managedFamilyUids,
  }) {
    final dacl = <Map<String, dynamic>>[
      {
        'tag': 'owner@',
        'type': 'ALLOW',
        'perms': {'BASIC': 'FULL_CONTROL'},
        'flags': {'BASIC': 'INHERIT'},
      },
      {
        'tag': 'GROUP',
        'id': 544,
        'type': 'ALLOW',
        'perms': {'BASIC': 'FULL_CONTROL'},
        'flags': {'BASIC': 'INHERIT'},
      },
    ];

    // Preserve any existing non-family ACEs (e.g., `apps` UID/GID 568, custom
    // service users/groups) so updating family members never breaks apps.
    if (existingAcl != null) {
      final familyUidSet = managedFamilyUids ?? accessByUid.keys.toSet();
      for (final entry in existingAcl.entries) {
        final tag = entry.tag.toUpperCase();
        if (tag == 'OWNER@' || tag == 'EVERYONE@') continue;
        if (tag == 'GROUP' && (entry.id == 544 || entry.id == 545)) continue;
        if (tag == 'USER' && entry.id != null && familyUidSet.contains(entry.id)) {
          continue;
        }
        dacl.add(entry.toSetAclEntry());
      }
    }

    final sortedUids = accessByUid.keys.toList()..sort();
    for (final uid in sortedUids) {
      final level = accessByUid[uid];
      if (level == null || level == FamilyAccessLevel.hidden) continue;
      dacl.add({
        'tag': 'USER',
        'id': uid,
        'type': 'ALLOW',
        'perms': {
          'BASIC': level == FamilyAccessLevel.readWrite ? 'MODIFY' : 'READ',
        },
        'flags': {'BASIC': 'INHERIT'},
      });
    }

    return dacl;
  }

  /// Derives the live Family Permission Matrix directly from TrueNAS's
  /// `filesystem.getacl` output (TrueNAS remains the Single Source of Truth).
  Map<int, FamilyAccessLevel> decodeFromAcl({
    required FilesystemAclDto? acl,
    required List<NasUserDto> familyUsers,
  }) {
    final result = <int, FamilyAccessLevel>{
      for (final user in familyUsers) user.uid: FamilyAccessLevel.hidden,
    };
    if (acl == null) return result;

    // If default builtin_users (545) has MODIFY/READ, treat as baseline until narrowed.
    FamilyAccessLevel? defaultUsersLevel;
    for (final entry in acl.entries) {
      if (entry.tag == 'GROUP' && entry.id == 545 && entry.type == 'ALLOW') {
        if (entry.basicPerm == 'MODIFY' || entry.basicPerm == 'FULL_CONTROL') {
          defaultUsersLevel = FamilyAccessLevel.readWrite;
        } else if (entry.basicPerm == 'READ') {
          defaultUsersLevel = FamilyAccessLevel.readOnly;
        }
      }
    }
    if (defaultUsersLevel != null) {
      for (final user in familyUsers) {
        result[user.uid] = defaultUsersLevel;
      }
    }

    // Explicit per-user ALLOW rules override the baseline cleanly.
    for (final entry in acl.entries) {
      if (entry.tag == 'USER' && entry.id != null && entry.type == 'ALLOW') {
        if (!result.containsKey(entry.id)) continue;
        if (entry.basicPerm == 'MODIFY' || entry.basicPerm == 'FULL_CONTROL') {
          result[entry.id!] = FamilyAccessLevel.readWrite;
        } else if (entry.basicPerm == 'READ') {
          result[entry.id!] = FamilyAccessLevel.readOnly;
        }
      }
    }

    return result;
  }
}

class ShareSpaceRequest {
  const ShareSpaceRequest({
    required this.poolName,
    required this.spaceName,
    this.description = '',
    this.quotaBytes,
    this.accessByUid = const {},
    this.enableDailySnapshots = true,
    this.snapshotRetentionDays = 14,
  });

  final String poolName;
  final String spaceName;
  final String description;
  final int? quotaBytes;
  final Map<int, FamilyAccessLevel> accessByUid;
  final bool enableDailySnapshots;
  final int snapshotRetentionDays;

  String get normalizedDatasetSegment => spaceName
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  String get fullDatasetName => '$poolName/$normalizedDatasetSegment';
  String get mountpoint => '/mnt/$fullDatasetName';

  String get managedComment {
    final trimmed = description.trim();
    if (trimmed.isEmpty) {
      return '${GuardrailEvaluator.managedMarker} ${spaceName.trim()}';
    }
    return '${GuardrailEvaluator.managedMarker} $trimmed';
  }
}

/// Shareable plain-language onboarding card generated for family members.
class FamilyConnectionCard {
  const FamilyConnectionCard({
    required this.shareName,
    required this.windowsPath,
    required this.macOsUri,
    required this.shareableText,
    this.lanHost = '',
    this.remoteHost,
    this.suggestedUsername,
    this.remoteWindowsPath,
    this.remoteMacOsUri,
  });

  final String shareName;
  final String windowsPath;
  final String macOsUri;
  final String lanHost;
  final String? remoteHost;
  final String? suggestedUsername;
  final String? remoteWindowsPath;
  final String? remoteMacOsUri;
  final String shareableText;
}

/// Orchestrates the 4-in-1 Shared Space wizard (Dataset + Family NFSv4 ACL +
/// SMB Share + CIFS Service + optional Daily Time-Machine Snapshots).
class ShareSpaceUseCase {
  const ShareSpaceUseCase({
    this.aclCompiler = const FamilyAclCompiler(),
  });

  final FamilyAclCompiler aclCompiler;

  static final RegExp _shareNamePattern = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9 _.-]{0,31}$');

  String? validate(ShareSpaceRequest req, {Set<String> existingShareNames = const {}}) {
    final trimmed = req.spaceName.trim();
    if (trimmed.isEmpty) return 'Space name cannot be empty.';
    if (!_shareNamePattern.hasMatch(trimmed)) {
      return 'Use letters, numbers, spaces, "-", "_", or "." (start with letter/number).';
    }
    if (req.normalizedDatasetSegment.isEmpty) {
      return 'Space name must contain at least one letter or number.';
    }
    if (existingShareNames
        .map((e) => e.toLowerCase())
        .contains(trimmed.toLowerCase())) {
      return 'A shared space named "$trimmed" already exists.';
    }
    return null;
  }

  /// Builds a transparent Dry-Run [ExecutionPlan] for the 4-in-1 workflow.
  ExecutionPlan buildCreatePlan(ShareSpaceRequest req) {
    final dacl = aclCompiler.compileNfs4Dacl(req.accessByUid);
    final steps = <ExecutionStep>[
      ExecutionStep(
        plainTitle: 'Create protected ZFS dataset "${req.fullDatasetName}"',
        plainTitleMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanCreateSpaceStepDataset,
          {'p0': req.fullDatasetName},
        ),
        rpcMethod: 'pool.dataset.create',
        rpcParamsPreview: [
          {
            'name': req.fullDatasetName,
            'share_type': 'SMB',
            'comments': req.managedComment,
            if (req.quotaBytes != null && req.quotaBytes! > 0)
              'quota': req.quotaBytes,
          },
        ],
      ),
      ExecutionStep(
        plainTitle: 'Apply Family Permission Matrix (NFSv4 ACL)',
        plainTitleMessage: const LocalizedMessage(
          UseCasePlanL10nKey.ucPlanCreateSpaceStepAcl,
        ),
        rpcMethod: 'filesystem.setacl',
        rpcParamsPreview: [
          {
            'path': req.mountpoint,
            'acltype': 'NFS4',
            'dacl': dacl,
          },
        ],
      ),
      ExecutionStep(
        plainTitle: 'Publish SMB network folder "${req.spaceName.trim()}"',
        plainTitleMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanCreateSpaceStepSmb,
          {'p0': req.spaceName.trim()},
        ),
        rpcMethod: 'sharing.smb.create',
        rpcParamsPreview: [
          {
            'name': req.spaceName.trim(),
            'path': req.mountpoint,
            'comment': req.managedComment,
            'enabled': true,
            'access_based_share_enumeration': true,
          },
        ],
      ),
      const ExecutionStep(
        plainTitle: 'Ensure Windows/Mac file sharing service (SMB) is running',
        plainTitleMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanCreateSpaceStepSmbSvc,
        ),
        rpcMethod: 'service.control',
        rpcParamsPreview: [
          'START',
          'cifs',
          {'silent': false},
        ],
        isJob: true,
      ),
    ];

    if (req.enableDailySnapshots) {
      steps.add(
        ExecutionStep(
          plainTitle:
              'Enable daily Time-Machine snapshots (keep ${req.snapshotRetentionDays} days)',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanCreateSpaceStepSnaps,
            {'p0': '${req.snapshotRetentionDays}'},
          ),
          rpcMethod: 'pool.snapshottask.create',
          rpcParamsPreview: [
            {
              'dataset': req.fullDatasetName,
              'recursive': true,
              'lifetime_value': req.snapshotRetentionDays,
              'lifetime_unit': 'DAY',
              'enabled': true,
            },
          ],
        ),
      );
    }

    return ExecutionPlan(
      title: 'Create Shared Space "${req.spaceName.trim()}"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanCreateSpaceTitle,
        {'p0': req.spaceName.trim()},
      ),
      summary:
          'Creates dataset, sets family permissions, enables SMB sharing${req.enableDailySnapshots ? ', and turns on daily snapshots' : ''} in one guided step.',
      summaryMessage: LocalizedMessage(
        req.enableDailySnapshots
            ? UseCasePlanL10nKey.ucPlanCreateSpaceSummarySnaps
            : UseCasePlanL10nKey.ucPlanCreateSpaceSummaryBasic,
      ),
      steps: steps,
    );
  }

  /// Builds a Dry-Run [ExecutionPlan] to update permissions on an existing
  /// editable Shared Space. Throws [StateError] if Read-Only Guardrail active.
  ExecutionPlan buildUpdatePermissionsPlan({
    required DatasetSpaceSummary space,
    required Map<int, FamilyAccessLevel> accessByUid,
  }) {
    if (space.guardrail.isReadOnly) {
      throw StateError(
        'Refused to modify "${space.dataset.name}": protected by Read-Only Guardrail (${space.guardrail.reasons.join('; ')}).',
      );
    }

    final dacl = aclCompiler.compileNfs4Dacl(
      accessByUid,
      existingAcl: space.acl,
      managedFamilyUids: {
        ...space.familyAccess.keys,
        ...accessByUid.keys,
      },
    );
    final diffLines = <String>[];
    final allUids = {...space.familyAccess.keys, ...accessByUid.keys}.toList()
      ..sort();
    for (final uid in allUids) {
      final before = space.familyAccess[uid] ?? FamilyAccessLevel.hidden;
      final after = accessByUid[uid] ?? FamilyAccessLevel.hidden;
      if (before != after) {
        diffLines.add('UID $uid: ${before.name} → ${after.name}');
      }
    }
    final targetName = space.smbShare?.name ?? space.dataset.name;
    return ExecutionPlan(
      title: 'Update Permissions for "$targetName"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpdatePermTitle,
        {'p0': targetName},
      ),
      summary: diffLines.isEmpty
          ? 'Updates family member Read/Write/Hidden access recursively using TrueNAS native NFSv4 ACLs (preserving existing system/app ACLs).'
          : 'Recursive NFSv4 ACL update (${diffLines.join(', ')}). Existing non-family system/app ACL entries are preserved.',
      summaryMessage: diffLines.isEmpty
          ? const LocalizedMessage(UseCasePlanL10nKey.ucPlanUpdatePermSummary)
          : LocalizedMessage(
              UseCasePlanL10nKey.ucPlanUpdatePermSummaryDiff,
              {'p0': diffLines.join(', ')},
            ),
      steps: [
        ExecutionStep(
          plainTitle:
              'Apply updated Family Permission Matrix recursively to ${space.dataset.mountpoint}',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanUpdatePermStep,
            {'p0': space.dataset.mountpoint},
          ),
          rpcMethod: 'filesystem.setacl',
          rpcParamsPreview: [
            {
              'path': space.dataset.mountpoint,
              'acltype': 'NFS4',
              'dacl': dacl,
              'options': {'recursive': true, 'traverse': false},
            },
          ],
        ),
      ],
    );
  }

  /// True when a dataset was created by PoolDeck or is a PoolDeck Time Machine
  /// temporary recovery clone and therefore safe to offer guided deletion.
  bool canSafelyDeleteSpace(DatasetSpaceSummary space) {
    final comments = space.dataset.comments;
    final name = space.dataset.name;
    final shareComment = space.smbShare?.comment ?? '';
    return comments.contains(kPoolDeckManagedMarker) ||
        comments.contains('pooldeck:managed') ||
        shareComment.contains(kPoolDeckManagedMarker) ||
        isPoolDeckRestoreCloneDatasetName(name);
  }

  ExecutionPlan buildUpdateFamilyPasswordPlan(NasUserDto user) {
    return ExecutionPlan(
      title: 'Reset Password for "${user.username}"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanResetPwdTitle,
        {'p0': user.username},
      ),
      summary:
          'Updates the SMB & local password for family member "${user.fullName}" (${user.username}).',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanResetPwdSummary,
        {'p0': user.username},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Update password for user "${user.username}"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanResetPwdStep,
            {'p0': user.username},
          ),
          rpcMethod: 'user.update',
          rpcParamsPreview: [
            user.id,
            {'password': '***REDACTED***'},
          ],
          isDestructive: false,
        ),
      ],
    );
  }

  ExecutionPlan buildDeleteFamilyMemberPlan(NasUserDto user) {
    return ExecutionPlan(
      title: 'Delete Family Member "${user.username}"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeleteMemberTitle,
        {'p0': user.username},
      ),
      summary:
          'Permanently deletes local SMB account "${user.fullName}" (${user.username}) from TrueNAS. Existing files created by this user remain in Shared Spaces.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeleteMemberSummary,
        {'p0': user.username},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete TrueNAS user "${user.username}" (UID ${user.uid})',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanDeleteMemberStep,
            {'p0': user.username, 'p1': '${user.uid}'},
          ),
          rpcMethod: 'user.delete',
          rpcParamsPreview: [
            user.id,
            {'delete_group': true},
          ],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'This account will immediately lose access to all SMB shares.',
      ],
      warningMessages: const [
        LocalizedMessage(UseCasePlanL10nKey.ucPlanDeleteMemberWarn),
      ],
    );
  }

  ExecutionPlan buildDeleteManagedSpacePlan(DatasetSpaceSummary space) {
    final label = space.smbShare?.name ?? space.dataset.name;
    return ExecutionPlan(
      title: 'Delete Shared Space "$label"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeleteSpaceTitle,
        {'p0': label},
      ),
      summary:
          'Removes associated snapshot schedules and SMB share(s), then permanently destroys ZFS dataset "${space.dataset.id}" and its child snapshots.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeleteSpaceSummary,
        {'p0': space.dataset.id},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Remove automatic snapshot task for "${space.dataset.id}"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanDeleteSpaceStepSnap,
            {'p0': space.dataset.id},
          ),
          rpcMethod: 'pool.snapshottask.delete',
          rpcParamsPreview: [space.dataset.id],
          isDestructive: true,
        ),
        for (final share in space.smbShares)
          ExecutionStep(
            plainTitle: 'Remove SMB share "${share.name}"',
            plainTitleMessage: LocalizedMessage(
              UseCasePlanL10nKey.ucPlanDeleteSpaceStepSmb,
              {'p0': share.name},
            ),
            rpcMethod: 'sharing.smb.delete',
            rpcParamsPreview: [share.id],
            isDestructive: true,
          ),
        ExecutionStep(
          plainTitle:
              'Permanently delete ZFS dataset "${space.dataset.id}" (including child snapshots)',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanDeleteSpaceStepDs,
            {'p0': space.dataset.id},
          ),
          rpcMethod: 'pool.dataset.delete',
          rpcParamsPreview: [
            space.dataset.id,
            {'recursive': true, 'force': false},
          ],
          isDestructive: true,
        ),
      ],
      warnings: [
        'ALL files and Time-Machine snapshots inside "${space.dataset.id}" will be permanently erased and cannot be undone!',
      ],
      warningMessages: [
        LocalizedMessage(
          UseCasePlanL10nKey.ucPlanDeleteSpaceWarn,
          {'p0': space.dataset.id},
        ),
      ],
    );
  }

  /// Generates a ready-to-share plain-language Family Connection Card.
  FamilyConnectionCard buildFamilyConnectionCard({
    required String shareName,
    required NasServerProfile profile,
    String? suggestedUsername,
    required bool isChinese,
  }) {
    final lanHost = profile.lanHost;
    final remoteHost =
        (profile.remoteHost != null && profile.remoteHost!.trim().isNotEmpty)
            ? profile.remoteHost!.trim()
            : null;

    final winLan = '\\\\$lanHost\\$shareName';
    final macLan = 'smb://$lanHost/${Uri.encodeComponent(shareName)}';
    final winRemote = remoteHost != null ? '\\\\$remoteHost\\$shareName' : null;
    final macRemote = remoteHost != null
        ? 'smb://$remoteHost/${Uri.encodeComponent(shareName)}'
        : null;

    final userHint = (suggestedUsername != null && suggestedUsername.isNotEmpty)
        ? suggestedUsername
        : 'your family account';

    final buffer = StringBuffer();
    buffer.writeln('Shared Space: $shareName');
    buffer.writeln('Sign in with: $userHint');
    buffer.writeln('');
    buffer.writeln('On Home Wi-Fi:');
    buffer.writeln('• Windows File Explorer: $winLan');
    buffer.writeln('• macOS Finder (⌘+K): $macLan');
    buffer.writeln('• iPhone / iPad Files app → Connect to Server: $macLan');
    buffer.writeln(
      '• Android: Files / CX File Explorer / Solid Explorer → SMB → Host: $lanHost, Share: $shareName',
    );
    if (winRemote != null && macRemote != null) {
      buffer.writeln('');
      buffer.writeln('Away from Home (Encrypted Remote / VPN):');
      buffer.writeln('• Windows: $winRemote');
      buffer.writeln('• macOS / iOS: $macRemote');
      buffer.writeln('• Android SMB Host: $remoteHost / $shareName');
    }

    return FamilyConnectionCard(
      shareName: shareName,
      windowsPath: winLan,
      macOsUri: macLan,
      lanHost: lanHost,
      remoteHost: remoteHost,
      suggestedUsername: suggestedUsername,
      remoteWindowsPath: winRemote,
      remoteMacOsUri: macRemote,
      shareableText: buffer.toString().trim(),
    );
  }
}
