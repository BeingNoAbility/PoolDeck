import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';

/// Orthogonal health tier used across ZFS pool state, capacity usage, and
/// individual drive telemetry without conflating their visual semantics.
enum PoolOrthogonalTier {
  healthy,
  attention,
  critical,
}

/// Unified per-pool health verdict shared by BOTH Overview (`PoolSummaryTile`)
/// and Storage (`PoolCapacityAndBaysCard`).
///
/// Design invariant (ZFS Domain Separation):
/// - [capacityTier]: strictly reflects capacity ratio (`<80%` healthy,
///   `80–91%` attention, `>=92%` critical).
/// - [zfsPoolTier]: strictly reflects ZFS pool state (`ONLINE` healthy,
///   `DEGRADED` attention, `FAULTED`/`UNAVAIL`/`OFFLINE` critical).
/// - [ringTier]: `max(capacityTier, zfsPoolTier)` — NEVER colored amber solely
///   because a member drive reported a SMART warning while the ZFS pool is
///   `ONLINE` at 36% capacity.
/// - [driveAttentionCount] & [driveCriticalCount]: rendered via an orthogonal
///   drive-health pill side-by-side with `ONLINE` on BOTH Overview and Storage.
class PoolHealthVerdict {
  const PoolHealthVerdict({
    required this.poolName,
    required this.capacityTier,
    required this.zfsPoolTier,
    required this.driveAttentionCount,
    required this.driveCriticalCount,
    required this.memberDiskCount,
    required this.hottestCelsius,
    required this.diskAssessments,
  });

  final String poolName;
  final PoolOrthogonalTier capacityTier;
  final PoolOrthogonalTier zfsPoolTier;
  final int driveAttentionCount;
  final int driveCriticalCount;
  final int memberDiskCount;
  final int? hottestCelsius;
  final Map<String, DiskNativeHealthSummary> diskAssessments;

  PoolOrthogonalTier get ringTier =>
      capacityTier.index >= zfsPoolTier.index ? capacityTier : zfsPoolTier;

  bool get isRingCritical => ringTier == PoolOrthogonalTier.critical;
  bool get isRingAttention => ringTier == PoolOrthogonalTier.attention;

  bool get isZfsFaulted => zfsPoolTier == PoolOrthogonalTier.critical;
  bool get isZfsDegraded => zfsPoolTier == PoolOrthogonalTier.attention;

  int get totalDriveIssueCount => driveAttentionCount + driveCriticalCount;
  bool get hasDriveCritical => driveCriticalCount > 0;
  bool get hasDriveAttention => driveAttentionCount > 0;
  bool get hasAnyDriveIssue => totalDriveIssueCount > 0;
}

/// Complete system-wide health posture aggregating ZFS pool topology, TrueNAS
/// `alert.list`, Layer-1 native drive sensors, and optional Layer-2 Scrutiny.
class SystemHealthReport {
  const SystemHealthReport({
    required this.overallHealth,
    required this.poolsByName,
    required this.diskAssessmentsByDevice,
    required this.totalPhysicalDisks,
    required this.healthyDiskCount,
    required this.attentionDiskCount,
    required this.criticalDiskCount,
    this.hottestDiskName,
    this.hottestDiskCelsius,
    this.topAlertingDiskName,
    this.topAlertingDiskCelsius,
  });

  final OverallHealthLevel overallHealth;
  final Map<String, PoolHealthVerdict> poolsByName;
  final Map<String, DiskNativeHealthSummary> diskAssessmentsByDevice;
  final int totalPhysicalDisks;
  final int healthyDiskCount;
  final int attentionDiskCount;
  final int criticalDiskCount;
  final String? hottestDiskName;
  final int? hottestDiskCelsius;
  final String? topAlertingDiskName;
  final int? topAlertingDiskCelsius;

  PoolHealthVerdict? verdictForPool(String poolName) => poolsByName[poolName];
  int get totalAlertingDiskCount => attentionDiskCount + criticalDiskCount;
}

/// Pure-Dart Single Source of Truth aggregating ZFS pools, active TrueNAS
/// alerts, Layer-1 native drive telemetry, and optional Layer-2 Scrutiny data.
class SystemHealthAggregator {
  const SystemHealthAggregator({
    this.diskEvaluator = const DiskNativeHealthEvaluator(),
  });

  final DiskNativeHealthEvaluator diskEvaluator;

  /// Strips optional `/dev/` prefixes and Linux partition suffixes
  /// (`/dev/nvme3n1p1` -> `nvme3n1`, `nvme0c0n1p1` -> `nvme0c0n1`,
  /// `/dev/sda2` -> `sda`) so pool topology leaf names always correlate cleanly
  /// with `disk.query`.
  static String stripPartitionSuffix(String rawName) {
    final trimmed = rawName.trim().replaceFirst(RegExp(r'^/dev/'), '');
    if (trimmed.isEmpty) return '';
    final nvmeMatch =
        RegExp(r'^(nvme\d+(?:c\d+)?n\d+)p\d+$').firstMatch(trimmed);
    if (nvmeMatch != null) return nvmeMatch.group(1)!;
    final sdMatch = RegExp(r'^([a-z]+)\d+$').firstMatch(trimmed);
    if (sdMatch != null && !trimmed.startsWith('nvme')) {
      return sdMatch.group(1)!;
    }
    return trimmed;
  }

  /// Resolves a physical [DiskDto] for a pool topology member using strict
  /// serial-first matching, then exact device name, then partition-stripped name.
  ///
  /// CRITICAL: Never matches a removed/offline drive purely by Linux letter to
  /// prevent drive-letter drift misattribution after reboot/unplug.
  static DiskDto? matchDiskForMember({
    required VdevDiskMemberDto member,
    required Map<String, DiskDto> bySerial,
    required Map<String, DiskDto> byName,
  }) {
    if (member.isAlreadyOfflineOrMissing) {
      return member.unavailDisk;
    }
    final unavailSerial = member.unavailDisk?.serial.trim().toUpperCase() ?? '';
    if (unavailSerial.isNotEmpty && bySerial.containsKey(unavailSerial)) {
      return bySerial[unavailSerial];
    }
    final memberName = member.diskName?.trim() ?? '';
    if (memberName.isNotEmpty) {
      final exact = byName[memberName];
      if (exact != null) return exact;
      final stripped = stripPartitionSuffix(memberName);
      if (stripped != memberName && byName.containsKey(stripped)) {
        return byName[stripped];
      }
    }
    final fallbackLeaf = member.name.trim();
    if (fallbackLeaf.isNotEmpty) {
      final exact = byName[fallbackLeaf];
      if (exact != null) return exact;
      final stripped = stripPartitionSuffix(fallbackLeaf);
      if (stripped != fallbackLeaf && byName.containsKey(stripped)) {
        return byName[stripped];
      }
    }
    return member.unavailDisk;
  }

  /// Resolves a physical [DiskDto] by raw topology disk name (used when a vdev
  /// reports `diskNames` without full `members` metadata).
  static DiskDto? matchDiskByName({
    required String rawName,
    required Map<String, DiskDto> byName,
  }) {
    final clean = rawName.trim();
    if (clean.isEmpty) return null;
    final exact = byName[clean];
    if (exact != null) return exact;
    final stripped = stripPartitionSuffix(clean);
    if (stripped != clean && byName.containsKey(stripped)) {
      return byName[stripped];
    }
    return null;
  }

  SystemHealthReport evaluate({
    required DashboardSnapshot snapshot,
    ScrutinyDeviceSummaryDto? Function(String deviceName, DiskDto? disk)?
        matchScrutinySummary,
    ScrutinySmartDetailsDto? Function(ScrutinyDeviceSummaryDto summary)?
        lookupScrutinyDetails,
  }) {
    final physDisks = snapshot.physicalDisks;
    final diskByName = <String, DiskDto>{for (final d in physDisks) d.name: d};
    final diskBySerial = <String, DiskDto>{
      for (final d in physDisks)
        if (d.serial.trim().isNotEmpty) d.serial.trim().toUpperCase(): d,
    };
    final allAssessments = <String, DiskNativeHealthSummary>{};

    DiskNativeHealthSummary assessDisk({
      required String deviceName,
      DiskDto? disk,
      String vdevStatus = 'ONLINE',
      int readErrors = 0,
      int writeErrors = 0,
      int checksumErrors = 0,
    }) {
      final scrutinySum = matchScrutinySummary?.call(deviceName, disk);
      final scrutinyDet = scrutinySum != null
          ? lookupScrutinyDetails?.call(scrutinySum)
          : null;
      return diskEvaluator.evaluate(
        deviceName: deviceName,
        disk: disk,
        vdevStatus: vdevStatus,
        readErrors: readErrors,
        writeErrors: writeErrors,
        checksumErrors: checksumErrors,
        activeAlerts: snapshot.activeAlerts,
        scrutinySummary: scrutinySum,
        scrutinyDetails: scrutinyDet,
      );
    }

    // 1. Evaluate every pool's member topology and compute orthogonal verdicts
    final poolsByName = <String, PoolHealthVerdict>{
      for (final pool in snapshot.pools)
        pool.dto.name: _evaluatePoolVerdict(
          pool: pool,
          physDisks: physDisks,
          diskByName: diskByName,
          diskBySerial: diskBySerial,
          allAssessments: allAssessments,
          assessDisk: assessDisk,
        ),
    };

    // 2. Evaluate all physical disks + offline/missing pool members
    final summary = _summarizeDiskHealth(
      physDisks: physDisks,
      diskByName: diskByName,
      poolsByName: poolsByName,
      allAssessments: allAssessments,
      assessDisk: assessDisk,
    );

    // 3. Fuse overall system health posture: NEVER report healthy when ANY
    //    physical disk (Layer-1 or Layer-2 Scrutiny) or missing vdev member is
    //    critical/attention!
    var overall = snapshot.overallHealth;
    final attentionCount = summary.attentionCount;
    final totalCriticalDisks = summary.criticalCount + summary.missingCritical;
    if (totalCriticalDisks > 0 ||
        poolsByName.values
            .any((p) => p.zfsPoolTier == PoolOrthogonalTier.critical)) {
      overall = OverallHealthLevel.critical;
    } else if (attentionCount > 0 && overall == OverallHealthLevel.healthy) {
      overall = OverallHealthLevel.attention;
    }

    return SystemHealthReport(
      overallHealth: overall,
      poolsByName: Map.unmodifiable(poolsByName),
      diskAssessmentsByDevice: Map.unmodifiable(allAssessments),
      totalPhysicalDisks: physDisks.length,
      healthyDiskCount: summary.healthyCount,
      attentionDiskCount: summary.attentionCount,
      criticalDiskCount: totalCriticalDisks,
      hottestDiskName: summary.hottestName,
      hottestDiskCelsius: summary.hottestTemp,
      topAlertingDiskName: summary.topAlertName,
      topAlertingDiskCelsius: summary.topAlertTemp,
    );
  }

  PoolHealthVerdict _evaluatePoolVerdict({
    required PoolSummary pool,
    required List<DiskDto> physDisks,
    required Map<String, DiskDto> diskByName,
    required Map<String, DiskDto> diskBySerial,
    required Map<String, DiskNativeHealthSummary> allAssessments,
    required DiskNativeHealthSummary Function({
      required String deviceName,
      DiskDto? disk,
      String vdevStatus,
      int readErrors,
      int writeErrors,
      int checksumErrors,
    }) assessDisk,
  }) {
    final statusUpper = pool.dto.status.toUpperCase();
    final zfsTier = (statusUpper == 'FAULTED' ||
            statusUpper == 'UNAVAIL' ||
            statusUpper == 'OFFLINE' ||
            statusUpper == 'SUSPENDED' ||
            statusUpper == 'REMOVED')
        ? PoolOrthogonalTier.critical
        : (statusUpper == 'DEGRADED' || !pool.dto.healthy)
            ? PoolOrthogonalTier.attention
            : PoolOrthogonalTier.healthy;
    final ratio = pool.usedRatio.clamp(0.0, 1.0);
    final capTier = ratio >= 0.92
        ? PoolOrthogonalTier.critical
        : (ratio >= 0.80
            ? PoolOrthogonalTier.attention
            : PoolOrthogonalTier.healthy);

    final poolDiskAssessments = <String, DiskNativeHealthSummary>{};
    final seenInPool = <String>{};
    var poolAttention = 0;
    var poolCritical = 0;
    var memberCount = 0;
    int? poolHot;

    void recordMember({
      required String canonicalName,
      required DiskDto? matched,
      required String vdevStatus,
      int readErrors = 0,
      int writeErrors = 0,
      int checksumErrors = 0,
    }) {
      if (!seenInPool.add(canonicalName.toLowerCase())) return;
      memberCount++;
      final assessment = assessDisk(
        deviceName: canonicalName,
        disk: matched,
        vdevStatus: vdevStatus,
        readErrors: readErrors,
        writeErrors: writeErrors,
        checksumErrors: checksumErrors,
      );
      poolDiskAssessments[canonicalName] = assessment;
      if (matched != null) allAssessments[matched.name] = assessment;
      final temp = assessment.temperatureCelsius;
      if (temp != null && temp > 0 && (poolHot == null || temp > poolHot!)) {
        poolHot = temp;
      }
      if (assessment.tier == DiskNativeHealthTier.critical) {
        poolCritical++;
      } else if (assessment.tier == DiskNativeHealthTier.attention) {
        poolAttention++;
      }
    }

    final allVdevs = <VdevTopologyDto>[
      ...pool.dto.dataVdevs,
      ...pool.dto.specialVdevs,
      ...pool.dto.dedupVdevs,
      ...pool.dto.cacheVdevs,
      ...pool.dto.logVdevs,
      ...pool.dto.spareVdevs,
    ];
    for (final vdev in allVdevs) {
      if (vdev.members.isNotEmpty) {
        for (final m in vdev.members) {
          final matched = matchDiskForMember(
            member: m,
            bySerial: diskBySerial,
            byName: diskByName,
          );
          recordMember(
            canonicalName: matched?.name ?? m.displayDiskName,
            matched: matched,
            vdevStatus: m.status,
            readErrors: m.readErrors,
            writeErrors: m.writeErrors,
            checksumErrors: m.checksumErrors,
          );
        }
      } else {
        for (final rawName in vdev.diskNames) {
          final matched = matchDiskByName(rawName: rawName, byName: diskByName);
          recordMember(
            canonicalName: matched?.name ?? rawName,
            matched: matched,
            vdevStatus: vdev.status,
          );
        }
      }
    }
    for (final disk in physDisks) {
      if (disk.pool == pool.dto.name) {
        recordMember(
          canonicalName: disk.name,
          matched: disk,
          vdevStatus: 'ONLINE',
        );
      }
    }

    return PoolHealthVerdict(
      poolName: pool.dto.name,
      capacityTier: capTier,
      zfsPoolTier: zfsTier,
      driveAttentionCount: poolAttention,
      driveCriticalCount: poolCritical,
      memberDiskCount: memberCount,
      hottestCelsius: poolHot,
      diskAssessments: Map.unmodifiable(poolDiskAssessments),
    );
  }

  ({
    int healthyCount,
    int attentionCount,
    int criticalCount,
    int missingCritical,
    String? hottestName,
    int? hottestTemp,
    String? topAlertName,
    int? topAlertTemp,
  }) _summarizeDiskHealth({
    required List<DiskDto> physDisks,
    required Map<String, DiskDto> diskByName,
    required Map<String, PoolHealthVerdict> poolsByName,
    required Map<String, DiskNativeHealthSummary> allAssessments,
    required DiskNativeHealthSummary Function({
      required String deviceName,
      DiskDto? disk,
      String vdevStatus,
      int readErrors,
      int writeErrors,
      int checksumErrors,
    }) assessDisk,
  }) {
    var healthyCount = 0;
    var attentionCount = 0;
    var criticalCount = 0;
    String? hottestName;
    int? hottestTemp;
    String? topAlertName;
    int? topAlertTemp;
    var topAlertTier = DiskNativeHealthTier.healthy;

    for (final disk in physDisks) {
      final assessment = allAssessments[disk.name] ??
          assessDisk(deviceName: disk.name, disk: disk);
      allAssessments[disk.name] = assessment;
      final temp = assessment.temperatureCelsius;
      if (temp != null && temp > 0 && (hottestTemp == null || temp > hottestTemp)) {
        hottestTemp = temp;
        hottestName = disk.name;
      }
      switch (assessment.tier) {
        case DiskNativeHealthTier.healthy:
          healthyCount++;
        case DiskNativeHealthTier.attention:
          attentionCount++;
          if (topAlertTier == DiskNativeHealthTier.healthy) {
            topAlertTier = DiskNativeHealthTier.attention;
            topAlertName = disk.name;
            topAlertTemp = temp;
          }
        case DiskNativeHealthTier.critical:
          criticalCount++;
          if (topAlertTier != DiskNativeHealthTier.critical) {
            topAlertTier = DiskNativeHealthTier.critical;
            topAlertName = disk.name;
            topAlertTemp = temp;
          }
      }
    }

    var missingCritical = 0;
    for (final verdict in poolsByName.values) {
      for (final entry in verdict.diskAssessments.entries) {
        if (!diskByName.containsKey(entry.key) &&
            entry.value.tier == DiskNativeHealthTier.critical) {
          missingCritical++;
          if (topAlertTier != DiskNativeHealthTier.critical) {
            topAlertTier = DiskNativeHealthTier.critical;
            topAlertName = entry.key;
            topAlertTemp = entry.value.temperatureCelsius;
          }
        }
      }
    }

    return (
      healthyCount: healthyCount,
      attentionCount: attentionCount,
      criticalCount: criticalCount,
      missingCritical: missingCritical,
      hottestName: hottestName,
      hottestTemp: hottestTemp,
      topAlertName: topAlertName,
      topAlertTemp: topAlertTemp,
    );
  }
}
