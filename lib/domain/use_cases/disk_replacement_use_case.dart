import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// A faulty, degraded, or physically removed drive detected inside a ZFS pool.
class FaultyDiskCandidate {
  const FaultyDiskCandidate({
    required this.poolId,
    required this.poolName,
    required this.vdevType,
    required this.member,
    required this.requiredMinBytes,
    required this.poolIsReadOnly,
    this.resolvedDiskInfo,
    this.nativeWebUiUri,
  });

  final int poolId;
  final String poolName;
  final String vdevType;
  final VdevDiskMemberDto member;
  final int requiredMinBytes;
  final bool poolIsReadOnly;
  final DiskDto? resolvedDiskInfo;
  final Uri? nativeWebUiUri;

  /// True when the drive is still attached/online in ZFS and should be taken
  /// offline (`pool.offline`) before physical removal.
  bool get needsOfflineFirst => !member.isAlreadyOfflineOrMissing;

  String get displayDeviceName => member.displayDiskName;

  String get displayModel =>
      resolvedDiskInfo?.model ?? 'Storage Drive (${member.displayDiskName})';

  String get displaySerial => resolvedDiskInfo?.serial ?? '';

  /// Last 6 characters of the physical drive serial number (printed on the
  /// hardware sticker) to prevent accidentally pulling a healthy drive.
  String get serialLast6 {
    final s = displaySerial.trim();
    if (s.isEmpty) return 'N/A';
    if (s.length <= 6) return s.toUpperCase();
    return s.substring(s.length - 6).toUpperCase();
  }

  String get displayBus => resolvedDiskInfo?.bus ?? '';
}

/// Evaluation of an unused spare drive as a candidate replacement for a faulty member.
class ReplacementDiskOption {
  const ReplacementDiskOption({
    required this.disk,
    required this.isEligible,
    this.ineligibleReason,
    this.extraUnusedBytes = 0,
  });

  final DiskDto disk;
  final bool isEligible;
  final String? ineligibleReason;
  final int extraUnusedBytes;
}

/// Orchestrates faulty drive identification, safe replacement capacity checks,
/// offline preparation, and live ZFS resilver replacement plans.
class DiskReplacementUseCase {
  const DiskReplacementUseCase();

  /// Scans all pools and extracts every vdev member (across data, special,
  /// dedup, log/SLOG, cache/L2ARC, and spare vdevs) that needs replacement,
  /// enriching missing drives with TrueNAS `unavail_disk` hardware metadata.
  List<FaultyDiskCandidate> findFaultyDisks({
    required List<PoolSummary> pools,
    required List<DiskDto> allDisks,
  }) {
    final diskByName = {for (final d in allDisks) d.name: d};
    final candidates = <FaultyDiskCandidate>[];

    for (final pool in pools) {
      final allVdevs = <(String, VdevTopologyDto)>[
        for (final v in pool.dto.dataVdevs) (v.type, v),
        for (final v in pool.dto.specialVdevs) ('SPECIAL ${v.type}', v),
        for (final v in pool.dto.dedupVdevs) ('DEDUP ${v.type}', v),
        for (final v in pool.dto.logVdevs) ('SLOG ${v.type}', v),
        for (final v in pool.dto.cacheVdevs) ('L2ARC ${v.type}', v),
        for (final v in pool.dto.spareVdevs) ('SPARE ${v.type}', v),
      ];

      for (final (vdevLabel, vdev) in allVdevs) {
        // Compute smallest healthy sibling size as a fallback minimum capacity
        var siblingMinBytes = 0;
        for (final sibling in vdev.members) {
          final info = sibling.isAlreadyOfflineOrMissing || sibling.diskName == null
              ? sibling.unavailDisk
              : (diskByName[sibling.diskName!] ?? sibling.unavailDisk);
          if (info != null && info.sizeBytes > 0) {
            if (siblingMinBytes == 0 || info.sizeBytes < siblingMinBytes) {
              siblingMinBytes = info.sizeBytes;
            }
          }
        }

        for (final member in vdev.members) {
          if (!member.needsReplacement) continue;
          // Never look up offline/missing drives in live `diskByName` to guard
          // against Linux drive-letter drift after reboot.
          final resolved =
              member.isAlreadyOfflineOrMissing || member.diskName == null
                  ? member.unavailDisk
                  : (diskByName[member.diskName!] ?? member.unavailDisk);
          final requiredMinBytes =
              (resolved != null && resolved.sizeBytes > 0)
                  ? resolved.sizeBytes
                  : siblingMinBytes;

          candidates.add(
            FaultyDiskCandidate(
              poolId: pool.dto.id,
              poolName: pool.dto.name,
              vdevType: vdevLabel,
              member: member,
              requiredMinBytes: requiredMinBytes,
              poolIsReadOnly: pool.guardrail.isReadOnly,
              resolvedDiskInfo: resolved,
              nativeWebUiUri: pool.guardrail.nativeWebUiUri,
            ),
          );
        }
      }
    }

    return candidates;
  }

  /// Evaluates all unused drives against [target.requiredMinBytes] so beginners
  /// can never accidentally pick an undersized replacement disk.
  List<ReplacementDiskOption> evaluateReplacementDisks({
    required FaultyDiskCandidate target,
    required List<DiskDto> unusedDisks,
  }) {
    final options = unusedDisks.map((disk) {
      if (target.requiredMinBytes > 0 &&
          disk.sizeBytes < target.requiredMinBytes) {
        return ReplacementDiskOption(
          disk: disk,
          isEligible: false,
          ineligibleReason:
              'Too small (${_fmtBytes(disk.sizeBytes)} < required ${_fmtBytes(target.requiredMinBytes)})',
        );
      }
      final extra = target.requiredMinBytes > 0 &&
              disk.sizeBytes > target.requiredMinBytes
          ? disk.sizeBytes - target.requiredMinBytes
          : 0;
      return ReplacementDiskOption(
        disk: disk,
        isEligible: true,
        extraUnusedBytes: extra,
      );
    }).toList();

    // Sort eligible drives first, preferring exact-size match (smallest sufficient)
    options.sort((a, b) {
      if (a.isEligible != b.isEligible) {
        return a.isEligible ? -1 : 1;
      }
      return a.disk.sizeBytes.compareTo(b.disk.sizeBytes);
    });
    return options;
  }

  ExecutionPlan buildOfflineDiskPlan(FaultyDiskCandidate target) {
    return ExecutionPlan(
      title: 'Safely Offline Faulty Drive (${target.displayDeviceName})',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanOfflineDriveTitle,
        {'p0': target.displayDeviceName},
      ),
      summary:
          'Detaches the failing drive from pool "${target.poolName}" cleanly before you physically pull it out of the chassis.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanOfflineDriveSummary,
        {'p0': target.displayDeviceName},
      ),
      steps: [
        ExecutionStep(
          plainTitle:
              'Take drive ${target.displayDeviceName} (S/N …${target.serialLast6}) offline',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanOfflineDriveStep,
            {'p0': target.displayDeviceName, 'p1': target.poolName},
          ),
          rpcMethod: 'pool.offline',
          rpcParamsPreview: [
            target.poolId,
            {'label': target.member.guid},
          ],
          isDestructive: false,
        ),
      ],
      warnings: [
        'Double-check the physical barcode sticker ends with "${target.serialLast6}" before unplugging any drive.',
        'While offline, pool "${target.poolName}" runs with reduced fault tolerance until rebuilt.',
      ],
    );
  }

  ExecutionPlan buildReplaceDiskPlan({
    required FaultyDiskCandidate target,
    required DiskDto replacementDisk,
    bool force = false,
  }) {
    final warnings = <String>[
      'DESTRUCTIVE ON NEW DRIVE: All existing data on ${replacementDisk.name} (${replacementDisk.model}, ${_fmtBytes(replacementDisk.sizeBytes)}) will be permanently erased.',
      'ZFS will immediately begin rebuilding (resilvering) redundant data onto ${replacementDisk.name}. Keep the NAS powered on until healthy.',
    ];

    if (target.requiredMinBytes > 0 &&
        replacementDisk.sizeBytes > target.requiredMinBytes) {
      final extra = replacementDisk.sizeBytes - target.requiredMinBytes;
      warnings.add(
        'This replacement drive is ${_fmtBytes(extra)} larger than the original drive; the extra capacity remains reserved until all drives in this group are upgraded.',
      );
    }

    return ExecutionPlan(
      title:
          'Replace ${target.displayDeviceName} → ${replacementDisk.name} (${target.poolName})',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanReplaceDriveTitle,
        {
          'p0': target.displayDeviceName,
          'p1': replacementDisk.name,
          'p2': target.poolName,
        },
      ),
      summary:
          'Formats the spare drive and starts ZFS data rebuild (resilver) to restore full redundancy on "${target.poolName}".',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanReplaceDriveSummary,
        {'p0': replacementDisk.name},
      ),
      steps: [
        ExecutionStep(
          plainTitle:
              'Replace faulty member (${target.member.status}) with ${replacementDisk.name} and start rebuild',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanReplaceDriveStep,
            {'p0': target.displayDeviceName, 'p1': replacementDisk.name},
          ),
          rpcMethod: 'pool.replace',
          rpcParamsPreview: [
            target.poolId,
            {
              'label': target.member.guid,
              'disk': replacementDisk.replaceIdentifier,
              'force': force,
            },
          ],
          isDestructive: true,
        ),
      ],
      warnings: warnings,
      warningMessages: [
        LocalizedMessage(
          UseCasePlanL10nKey.ucPlanReplaceDriveWarn,
          {'p0': replacementDisk.name},
        ),
      ],
    );
  }

  String _fmtBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
    var value = bytes.toDouble();
    var idx = 0;
    while (value >= 1000 && idx < units.length - 1) {
      value /= 1000;
      idx++;
    }
    return '${value.toStringAsFixed(idx >= 3 ? 1 : 0)} ${units[idx]}';
  }
}
