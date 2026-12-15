import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Plain-language ZFS pool redundancy profiles exposed by PoolDeck.
enum PoolRedundancyProfile {
  mirror(
    rpcVdevType: 'MIRROR',
    minDisks: 2,
    isDangerous: false,
  ),
  raidz1(
    rpcVdevType: 'RAIDZ1',
    minDisks: 3,
    isDangerous: false,
  ),
  raidz2(
    rpcVdevType: 'RAIDZ2',
    minDisks: 4,
    isDangerous: false,
  ),
  stripe(
    rpcVdevType: 'STRIPE',
    minDisks: 1,
    isDangerous: true,
  );

  const PoolRedundancyProfile({
    required this.rpcVdevType,
    required this.minDisks,
    required this.isDangerous,
  });

  final String rpcVdevType;
  final int minDisks;
  final bool isDangerous;
}

class PoolCapacityEstimate {
  const PoolCapacityEstimate({
    required this.profile,
    required this.diskCount,
    required this.totalRawBytes,
    required this.usableBytes,
    required this.redundancyBytes,
    required this.wastedMixedBytes,
    required this.smallestDiskBytes,
    required this.largestDiskBytes,
    required this.faultToleranceDisks,
    this.validationError,
  });

  final PoolRedundancyProfile profile;
  final int diskCount;
  final int totalRawBytes;
  final int usableBytes;
  final int redundancyBytes;
  final int wastedMixedBytes;
  final int smallestDiskBytes;
  final int largestDiskBytes;
  final int faultToleranceDisks;
  final String? validationError;

  bool get isValid => validationError == null;
  bool get hasMixedSizes =>
      diskCount >= 2 && smallestDiskBytes > 0 && largestDiskBytes > smallestDiskBytes;

  double get efficiencyRatio =>
      totalRawBytes > 0 ? (usableBytes / totalRawBytes).clamp(0, 1) : 0;
}

/// Recommended zero-waste subset of drives when unused disks have mixed capacities.
class OptimalPoolProposal {
  const OptimalPoolProposal({
    required this.disks,
    required this.profile,
    required this.usableBytes,
  });

  final List<DiskDto> disks;
  final PoolRedundancyProfile profile;
  final int usableBytes;
}

/// Pure domain calculator and ExecutionPlan builder for PoolDeck's guided
/// ZFS pool creation wizard.
class PoolWizardUseCase {
  const PoolWizardUseCase();

  /// Classifies a disk into strict ZFS media classes (`NVME`, `SSD`, `HDD`) so
  /// optimal layout recommendations NEVER mix spinning HDDs with NVMe/SSD drives
  /// inside the same data vdev.
  static String mediaClassOf(DiskDto disk) {
    final bus = disk.bus.toUpperCase();
    final name = disk.name.toLowerCase();
    if (bus.contains('NVME') || name.startsWith('nvme')) return 'NVME';
    if (disk.type.toUpperCase() == 'SSD') return 'SSD';
    return 'HDD';
  }

  /// Suggests a non-colliding default pool name (`family-pool`, `family-pool-2`...).
  String suggestDefaultPoolName(Set<String> existingPoolNames) {
    final lowerExisting =
        existingPoolNames.map((n) => n.trim().toLowerCase()).toSet();
    if (!lowerExisting.contains('family-pool')) return 'family-pool';
    var idx = 2;
    while (lowerExisting.contains('family-pool-$idx')) {
      idx++;
    }
    return 'family-pool-$idx';
  }

  /// Computes the highest-usable-capacity matched-media & matched-size drive
  /// group from [availableDisks] (bucketing by `(mediaClass, 5% capacity)`),
  /// excluding zero-size phantoms and unwiped `exported_zpool` disks.
  OptimalPoolProposal? suggestOptimalProposal(List<DiskDto> availableDisks) {
    final cleanDisks = availableDisks
        .where((d) => !d.isPhantomZeroSize && !d.hasExportedZpool)
        .toList();
    if (cleanDisks.isEmpty) return null;
    final sorted = List<DiskDto>.from(cleanDisks)
      ..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));

    // Group disks by BOTH media class (HDD vs SSD vs NVMe) AND 5% capacity.
    final buckets = <List<DiskDto>>[];
    for (final disk in sorted) {
      final mc = mediaClassOf(disk);
      List<DiskDto>? matched;
      for (final bucket in buckets) {
        final ref = bucket.first.sizeBytes;
        if (mediaClassOf(bucket.first) == mc &&
            ref > 0 &&
            (ref - disk.sizeBytes).abs() <= ref * 0.05) {
          matched = bucket;
          break;
        }
      }
      if (matched != null) {
        matched.add(disk);
      } else {
        buckets.add([disk]);
      }
    }

    OptimalPoolProposal? best;
    for (final bucket in buckets) {
      if (bucket.length < 2) continue;
      final prof = recommendProfile(bucket);
      final est = calculate(
        poolName: 'pool',
        selectedDisks: bucket,
        profile: prof,
      );
      if (best == null ||
          est.usableBytes > best.usableBytes ||
          (est.usableBytes == best.usableBytes &&
              bucket.length < best.disks.length)) {
        best = OptimalPoolProposal(
          disks: List<DiskDto>.unmodifiable(bucket),
          profile: prof,
          usableBytes: est.usableBytes,
        );
      }
    }
    return best;
  }

  /// Builds a destructive Dry-Run plan to QUICK-wipe partition tables and stale
  /// ZFS labels on an unused/reclaimed disk (`disk.wipe`).
  ExecutionPlan buildWipeDiskPlan(DiskDto disk) {
    return ExecutionPlan(
      title: 'Quick-Wipe Unused Drive "${disk.name}"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanWipeTitle,
        {'p0': disk.name},
      ),
      summary:
          'Clears old partition tables and stale ZFS metadata on ${disk.name} (${disk.model}, S/N ${disk.serial}) so it can be cleanly added to a new pool.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanWipeSummary,
        {'p0': disk.name},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Quick-wipe drive ${disk.name} (QUICK mode)',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanWipeStep,
            {'p0': disk.name},
          ),
          rpcMethod: 'disk.wipe',
          rpcParamsPreview: [disk.name, 'QUICK', true],
          isDestructive: true,
        ),
      ],
      warnings: [
        'ALL residual partitions and data on ${disk.name} (${disk.model}) will be permanently destroyed!',
      ],
      warningMessages: [
        LocalizedMessage(
          UseCasePlanL10nKey.ucPlanWipeWarn,
          {'p0': disk.name},
        ),
      ],
    );
  }

  static final RegExp _poolNamePattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,47}$');
  static const Set<String> _reservedNames = {
    'mirror',
    'raidz',
    'raidz1',
    'raidz2',
    'raidz3',
    'spare',
    'log',
    'cache',
    'special',
    'dedup',
    'boot-pool',
  };

  /// Recommends the safest plain-language redundancy layout for [selectedDisks].
  PoolRedundancyProfile recommendProfile(List<DiskDto> selectedDisks) {
    final n = selectedDisks.length;
    if (n >= 6) return PoolRedundancyProfile.raidz2;
    if (n >= 3) return PoolRedundancyProfile.raidz1;
    if (n == 2) return PoolRedundancyProfile.mirror;
    return PoolRedundancyProfile.stripe;
  }

  /// Validates pool name, disk count, and calculates authentic ZFS usable vs
  /// parity/mirror capacity (including mixed-drive capacity bottleneck loss).
  PoolCapacityEstimate calculate({
    required String poolName,
    required List<DiskDto> selectedDisks,
    required PoolRedundancyProfile profile,
    Set<String> existingPoolNames = const {},
  }) {
    final trimmed = poolName.trim();
    String? error;
    if (trimmed.isEmpty) {
      error = 'Pool name cannot be empty.';
    } else if (!_poolNamePattern.hasMatch(trimmed)) {
      error =
          'Pool name must start with a letter and contain only letters, digits, "_", "-", or ".".';
    } else if (_reservedNames.contains(trimmed.toLowerCase())) {
      error = '"$trimmed" is a reserved ZFS keyword.';
    } else if (existingPoolNames
        .map((e) => e.toLowerCase())
        .contains(trimmed.toLowerCase())) {
      error = 'A storage pool named "$trimmed" already exists.';
    } else if (selectedDisks.length < profile.minDisks) {
      error =
          '${profile.rpcVdevType} requires at least ${profile.minDisks} drive(s).';
    }

    if (selectedDisks.isEmpty) {
      return PoolCapacityEstimate(
        profile: profile,
        diskCount: 0,
        totalRawBytes: 0,
        usableBytes: 0,
        redundancyBytes: 0,
        wastedMixedBytes: 0,
        smallestDiskBytes: 0,
        largestDiskBytes: 0,
        faultToleranceDisks: 0,
        validationError: error ?? 'Select at least one unused drive.',
      );
    }

    final sizes = selectedDisks.map((d) => d.sizeBytes).toList()..sort();
    final smallest = sizes.first;
    final largest = sizes.last;
    final totalRaw = sizes.fold<int>(0, (a, b) => a + b);
    final wastedMixed = sizes.fold<int>(0, (acc, s) => acc + (s - smallest));
    final alignedTotal = smallest * selectedDisks.length;

    final (usable, faultTolerance) = switch (profile) {
      PoolRedundancyProfile.mirror => (smallest, selectedDisks.length - 1),
      PoolRedundancyProfile.raidz1 => (
          selectedDisks.length >= 2 ? smallest * (selectedDisks.length - 1) : 0,
          1,
        ),
      PoolRedundancyProfile.raidz2 => (
          selectedDisks.length >= 3 ? smallest * (selectedDisks.length - 2) : 0,
          2,
        ),
      PoolRedundancyProfile.stripe => (totalRaw, 0),
    };

    final redundancy =
        profile == PoolRedundancyProfile.stripe ? 0 : (alignedTotal - usable);

    return PoolCapacityEstimate(
      profile: profile,
      diskCount: selectedDisks.length,
      totalRawBytes: totalRaw,
      usableBytes: usable < 0 ? 0 : usable,
      redundancyBytes: redundancy < 0 ? 0 : redundancy,
      wastedMixedBytes:
          profile == PoolRedundancyProfile.stripe ? 0 : wastedMixed,
      smallestDiskBytes: smallest,
      largestDiskBytes: largest,
      faultToleranceDisks: faultTolerance < 0 ? 0 : faultTolerance,
      validationError: error,
    );
  }

  /// Builds a transparent Dry-Run [ExecutionPlan] before formatting drives.
  ExecutionPlan buildExecutionPlan({
    required String poolName,
    required List<DiskDto> selectedDisks,
    required PoolRedundancyProfile profile,
  }) {
    final diskNames = selectedDisks.map((d) => d.name).toList();
    final estimate = calculate(
      poolName: poolName,
      selectedDisks: selectedDisks,
      profile: profile,
    );

    final warnings = <String>[
      'All existing data on ${diskNames.join(', ')} will be permanently erased.',
      if (estimate.hasMixedSizes && profile != PoolRedundancyProfile.stripe)
        'Mixed drive sizes detected: ZFS aligns each drive to the smallest drive size in the group.',
      if (profile.isDangerous)
        'WARNING: Zero-redundancy STRIPE has NO drive failure protection. Losing any single drive loses the entire pool!',
    ];
    final warningMessages = <LocalizedMessage>[
      const LocalizedMessage(UseCasePlanL10nKey.ucPlanCreatePoolWarnErase),
      if (estimate.hasMixedSizes && profile != PoolRedundancyProfile.stripe)
        const LocalizedMessage(
          UseCasePlanL10nKey.ucPlanCreatePoolWarnMixedSize,
        ),
      if (profile == PoolRedundancyProfile.mirror && selectedDisks.length >= 3)
        const LocalizedMessage(
          UseCasePlanL10nKey.ucPlanCreatePoolWarnNwayMirror,
        ),
      if (profile.isDangerous)
        const LocalizedMessage(UseCasePlanL10nKey.ucPlanCreatePoolWarnStripe),
    ];

    final trimmedPool = poolName.trim();
    return ExecutionPlan(
      title: 'Create Storage Pool "$trimmedPool"',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanCreatePoolTitle,
        {'p0': trimmedPool},
      ),
      summary:
          'Format ${selectedDisks.length} drive(s) as ${profile.rpcVdevType} and bring ZFS pool "$trimmedPool" online.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanCreatePoolSummary,
        {
          'p0': '${selectedDisks.length}',
          'p1': profile.rpcVdevType,
          'p2': trimmedPool,
        },
      ),
      steps: [
        ExecutionStep(
          plainTitle:
              'Create ${profile.rpcVdevType} storage pool "$trimmedPool" on ${diskNames.join(', ')}',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanCreatePoolStep,
            {
              'p0': profile.rpcVdevType,
              'p1': trimmedPool,
              'p2': diskNames.join(', '),
            },
          ),
          rpcMethod: 'pool.create',
          rpcParamsPreview: [
            {
              'name': trimmedPool,
              'encryption': false,
              'topology': {
                'data': [
                  {
                    'type': profile.rpcVdevType,
                    'disks': diskNames,
                  },
                ],
              },
            },
          ],
          isDestructive: true,
        ),
      ],
      warnings: warnings,
      warningMessages: warningMessages,
    );
  }
}
