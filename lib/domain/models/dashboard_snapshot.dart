import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/disk_natural_sort.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';

enum OverallHealthLevel {
  healthy,
  attention,
  critical,
}

class PoolSummary {
  const PoolSummary({
    required this.dto,
    required this.guardrail,
    this.rootDataset,
  });

  final PoolDto dto;
  final GuardrailAssessment guardrail;

  /// Root ZFS dataset for this pool (`pool.dataset.query` entry with no `/`),
  /// giving post-parity effective usable & free space that matches SMB and
  /// the Pool Creation Wizard estimate.
  final DatasetDto? rootDataset;

  int get effectiveUsedBytes =>
      rootDataset != null ? rootDataset!.usedBytes : dto.allocatedBytes;

  int get effectiveFreeBytes =>
      rootDataset != null ? rootDataset!.availableBytes : dto.freeBytes;

  int get effectiveTotalBytes {
    final rd = rootDataset;
    if (rd != null && (rd.usedBytes + rd.availableBytes) > 0) {
      return rd.usedBytes + rd.availableBytes;
    }
    return dto.sizeBytes;
  }

  double get usedRatio => effectiveTotalBytes > 0
      ? (effectiveUsedBytes / effectiveTotalBytes).clamp(0, 1)
      : 0;

  static int _countVdevDisks(List<VdevTopologyDto> vdevs) {
    return vdevs.fold<int>(0, (sum, v) {
      if (v.members.isNotEmpty) return sum + v.members.length;
      if (v.diskNames.isNotEmpty) return sum + v.diskNames.length;
      return sum + 1;
    });
  }

  String get topologyPlainLabel {
    if (dto.dataVdevs.isEmpty) return 'ZFS';
    final parts = <String>[];
    final types = dto.dataVdevs.map((v) => v.type).toSet();
    final totalDataDisks = _countVdevDisks(dto.dataVdevs);
    parts.add(
      totalDataDisks > 0
          ? '${types.join(' + ')} ($totalDataDisks)'
          : types.join(' + '),
    );
    if (dto.specialVdevs.isNotEmpty) {
      parts.add('SPECIAL (${_countVdevDisks(dto.specialVdevs)})');
    }
    if (dto.dedupVdevs.isNotEmpty) {
      parts.add('DEDUP (${_countVdevDisks(dto.dedupVdevs)})');
    }
    if (dto.cacheVdevs.isNotEmpty) {
      parts.add('L2ARC (${_countVdevDisks(dto.cacheVdevs)})');
    }
    if (dto.logVdevs.isNotEmpty) {
      parts.add('SLOG (${_countVdevDisks(dto.logVdevs)})');
    }
    if (dto.spareVdevs.isNotEmpty) {
      parts.add('Spare (${_countVdevDisks(dto.spareVdevs)})');
    }
    return parts.join(' + ');
  }

  /// Pure-Dart localizable topology message tokens resolved in UI via
  /// `AppLocalizations.resolvePoolTopology`.
  List<LocalizedMessage> topologyFriendlyMessages({
    required bool showTechnical,
  }) {
    if (showTechnical) return [LocalizedMessage.literal(topologyPlainLabel)];
    if (dto.dataVdevs.isEmpty) {
      return const [LocalizedMessage(DomainModelL10nKey.poolTopoDefault)];
    }
    final types = dto.dataVdevs.map((v) => v.type.toUpperCase()).toSet();
    final totalDataDisks = _countVdevDisks(dto.dataVdevs);
    final specialDisks = _countVdevDisks(dto.specialVdevs);
    final dedupDisks = _countVdevDisks(dto.dedupVdevs);
    final cacheDisks = _countVdevDisks(dto.cacheVdevs);
    final logDisks = _countVdevDisks(dto.logVdevs);
    final spareDisks = _countVdevDisks(dto.spareVdevs);

    final LocalizedMessage baseMsg;
    if (types.length == 1) {
      final t = types.first;
      baseMsg = switch (t) {
        'MIRROR' => totalDataDisks >= 3
            ? LocalizedMessage(
                DomainModelL10nKey.poolTopoMultiMirror,
                {'p0': '$totalDataDisks'},
              )
            : LocalizedMessage(
                DomainModelL10nKey.poolTopoDualMirror,
                {'p0': '$totalDataDisks'},
              ),
        'RAIDZ1' => LocalizedMessage(
            DomainModelL10nKey.poolTopoRaidz1,
            {'p0': '$totalDataDisks'},
          ),
        'RAIDZ2' => LocalizedMessage(
            DomainModelL10nKey.poolTopoRaidz2,
            {'p0': '$totalDataDisks'},
          ),
        'RAIDZ3' => LocalizedMessage(
            DomainModelL10nKey.poolTopoRaidz3,
            {'p0': '$totalDataDisks'},
          ),
        'STRIPE' => LocalizedMessage(
            DomainModelL10nKey.poolTopoStripe,
            {'p0': '$totalDataDisks'},
          ),
        _ => LocalizedMessage.literal(topologyPlainLabel),
      };
    } else {
      baseMsg = LocalizedMessage(
        DomainModelL10nKey.poolTopoMixed,
        {'p0': '$totalDataDisks'},
      );
    }

    final extras = <LocalizedMessage>[baseMsg];
    if (specialDisks > 0) {
      extras.add(
        LocalizedMessage(
          DomainModelL10nKey.poolTopoExtraSpecial,
          {'p0': '$specialDisks'},
        ),
      );
    }
    if (dedupDisks > 0) {
      extras.add(
        LocalizedMessage(
          DomainModelL10nKey.poolTopoExtraDedup,
          {'p0': '$dedupDisks'},
        ),
      );
    }
    if (cacheDisks > 0) {
      extras.add(
        LocalizedMessage(
          DomainModelL10nKey.poolTopoExtraCache,
          {'p0': '$cacheDisks'},
        ),
      );
    }
    if (logDisks > 0) {
      extras.add(
        LocalizedMessage(
          DomainModelL10nKey.poolTopoExtraLog,
          {'p0': '$logDisks'},
        ),
      );
    }
    if (spareDisks > 0) {
      extras.add(
        LocalizedMessage(
          DomainModelL10nKey.poolTopoExtraSpare,
          {'p0': '$spareDisks'},
        ),
      );
    }
    return extras;
  }
}

class DatasetSpaceSummary {
  const DatasetSpaceSummary({
    required this.dataset,
    required this.guardrail,
    this.smbShare,
    this.smbShares = const [],
    this.familyAccess = const {},
    this.acl,
  });

  final DatasetDto dataset;
  final GuardrailAssessment guardrail;

  /// Primary SMB share directly attached to this dataset (if any).
  final SmbShareDto? smbShare;

  /// All SMB shares attached to this dataset or its subdirectories.
  final List<SmbShareDto> smbShares;

  final Map<int, FamilyAccessLevel> familyAccess;

  /// Last fetched ACL snapshot (used for merge-preserving updates & conflict checks).
  final FilesystemAclDto? acl;

  List<SmbShareDto> get effectiveSmbShares {
    if (smbShares.isNotEmpty) return smbShares;
    if (smbShare != null) return [smbShare!];
    return const [];
  }

  bool get hasAnySmbShare => effectiveSmbShares.isNotEmpty;

  /// User-written plain-language remark with PoolDeck's internal marker
  /// (`[PoolDeck]` / `pooldeck:managed`) cleanly stripped.
  /// Returns `''` when the remark merely repeats the space's own display title.
  String get plainDescription {
    final raw = dataset.comments.trim().isNotEmpty
        ? dataset.comments.trim()
        : (smbShare?.comment.trim() ?? '');
    if (raw.isEmpty) return '';
    final cleaned = raw
        .replaceAll(RegExp(r'\[PoolDeck\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'pooldeck:managed', caseSensitive: false), '')
        .replaceAll(RegExp(r'^\s*[-·|:]+\s*'), '')
        .replaceAll(RegExp(r'\s*[-·|:]+\s*$'), '')
        .trim();
    final title = (smbShare?.name ?? dataset.name.split('/').last).trim();
    if (cleaned.isEmpty || cleaned.toLowerCase() == title.toLowerCase()) {
      return '';
    }
    return cleaned;
  }
}

/// First-class Spaces presentation item representing either:
/// - a ZFS dataset (with its root SMB share if present), OR
/// - a subdirectory SMB share exported beneath a backing ZFS dataset.
class SharedSpaceViewItem {
  const SharedSpaceViewItem({
    required this.backingDataset,
    this.focusedShare,
  });

  final DatasetSpaceSummary backingDataset;
  final SmbShareDto? focusedShare;

  static String normalizePath(String path) {
    final trimmed = path.trim();
    if (trimmed.length > 1 && trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  /// True when [focusedShare] points to a subdirectory inside [backingDataset]
  /// instead of the dataset root mountpoint itself.
  bool get isSubdirectoryShare {
    final share = focusedShare;
    if (share == null) return false;
    final sharePath = normalizePath(share.path);
    final dsPath = normalizePath(backingDataset.dataset.mountpoint);
    return dsPath.isNotEmpty &&
        sharePath.isNotEmpty &&
        sharePath != dsPath &&
        sharePath.startsWith('$dsPath/');
  }

  /// Stable UI selection key distinguishing root datasets and sibling
  /// subdirectory SMB shares hosted under the same dataset.
  String get itemKey => focusedShare != null
      ? 'smb:${focusedShare!.id}:${backingDataset.dataset.id}'
      : 'ds:${backingDataset.dataset.id}';

  String get displayName =>
      focusedShare?.name ??
      backingDataset.smbShare?.name ??
      backingDataset.dataset.name;

  String get browsePath {
    final share = focusedShare;
    if (share != null && share.path.trim().isNotEmpty) {
      return normalizePath(share.path);
    }
    return normalizePath(backingDataset.dataset.mountpoint);
  }

  String get backingDatasetTitle =>
      backingDataset.smbShare?.name ??
      backingDataset.dataset.name.split('/').last;

  String get relativeSubpath {
    if (!isSubdirectoryShare) return '';
    final dsPath = normalizePath(backingDataset.dataset.mountpoint);
    final sharePath = browsePath;
    if (sharePath.startsWith('$dsPath/')) {
      return sharePath.substring(dsPath.length + 1);
    }
    return sharePath;
  }

  String get plainDescription {
    if (isSubdirectoryShare) {
      final raw = focusedShare?.comment.trim() ?? '';
      if (raw.isEmpty) return '';
      final cleaned = raw
          .replaceAll(RegExp(r'\[PoolDeck\]', caseSensitive: false), '')
          .replaceAll(RegExp(r'pooldeck:managed', caseSensitive: false), '')
          .replaceAll(RegExp(r'^\s*[-·|:]+\s*'), '')
          .replaceAll(RegExp(r'\s*[-·|:]+\s*$'), '')
          .trim();
      if (cleaned.isEmpty ||
          cleaned.toLowerCase() == displayName.toLowerCase()) {
        return '';
      }
      return cleaned;
    }
    return backingDataset.plainDescription;
  }
}

/// Hierarchical ZFS dataset node for true parent-child collapsible tree views,
/// pairing each dataset with its child datasets and subdirectory SMB shares.
class DatasetTreeNode {
  const DatasetTreeNode({
    required this.space,
    this.children = const [],
    this.subdirectoryShares = const [],
  });

  final DatasetSpaceSummary space;
  final List<DatasetTreeNode> children;
  final List<SmbShareDto> subdirectoryShares;

  bool get hasExpandableChildren =>
      children.isNotEmpty || subdirectoryShares.isNotEmpty;

  int get totalDescendantCount => children.fold<int>(
        children.length,
        (sum, child) => sum + child.totalDescendantCount,
      );

  bool get isSystemInternal => isSystemInternalDatasetName(space.dataset.name);
}

class DashboardSnapshot {
  const DashboardSnapshot({
    required this.serverProfile,
    required this.endpoint,
    required this.systemInfo,
    required this.adapterName,
    required this.pools,
    required this.disks,
    required this.datasets,
    required this.alerts,
    required this.fetchedAt,
    this.localUsers = const [],
    this.officialUpdate,
    this.dockerStatus,
    this.installedApps = const [],
    this.usedAppPorts = const {},
    this.services = const [],
    this.snapshotTasks = const [],
    this.zvols = const [],
    this.allSmbShares = const [],
    this.scrubTasks = const [],
    this.upsStatus,
    this.replications = const [],
    this.cloudSyncs = const [],
    this.vms = const [],
    this.securityPosture,
    this.systemPulse,
  });

  final NasServerProfile serverProfile;
  final ResolvedEndpoint endpoint;
  final SystemInfoDto systemInfo;
  final String adapterName;
  final List<PoolSummary> pools;
  final List<DiskDto> disks;
  final List<DatasetSpaceSummary> datasets;
  final List<AlertDto> alerts;
  final List<NasUserDto> localUsers;
  final DateTime fetchedAt;
  final UpdateAvailabilityDto? officialUpdate;
  final DockerStatusDto? dockerStatus;
  final List<InstalledAppDto> installedApps;
  final Set<int> usedAppPorts;
  final List<ServiceStatusDto> services;
  final List<SnapshotTaskDto> snapshotTasks;
  final List<DatasetDto> zvols;
  final List<SmbShareDto> allSmbShares;
  final List<ScrubTaskDto> scrubTasks;
  final UpsStatusDto? upsStatus;
  final List<ReplicationSummaryDto> replications;
  final List<CloudSyncSummaryDto> cloudSyncs;
  final List<VmSummaryDto> vms;
  final SecurityPostureDto? securityPosture;
  final SystemMetricsPulseDto? systemPulse;

  DashboardSnapshot copyWith({
    UpdateAvailabilityDto? officialUpdate,
    SystemMetricsPulseDto? systemPulse,
  }) {
    return DashboardSnapshot(
      serverProfile: serverProfile,
      endpoint: endpoint,
      systemInfo: systemInfo,
      adapterName: adapterName,
      pools: pools,
      disks: disks,
      datasets: datasets,
      alerts: alerts,
      localUsers: localUsers,
      fetchedAt: fetchedAt,
      officialUpdate: officialUpdate ?? this.officialUpdate,
      dockerStatus: dockerStatus,
      installedApps: installedApps,
      usedAppPorts: usedAppPorts,
      services: services,
      snapshotTasks: snapshotTasks,
      zvols: zvols,
      allSmbShares: allSmbShares,
      scrubTasks: scrubTasks,
      upsStatus: upsStatus,
      replications: replications,
      cloudSyncs: cloudSyncs,
      vms: vms,
      securityPosture: securityPosture,
      systemPulse: systemPulse ?? this.systemPulse,
    );
  }

  /// All SMB-shared spaces as first-class items, expanding both dataset-root
  /// shares and subdirectory SMB shares beneath a parent dataset (with each
  /// dataset's root share listed first, followed by its subdirectory shares).
  List<SharedSpaceViewItem> get sharedSpaceItems {
    final items = <SharedSpaceViewItem>[];
    final seenShareIds = <int>{};
    for (final ds in datasets) {
      final shares = ds.effectiveSmbShares;
      if (shares.isEmpty) continue;
      final dsMount = SharedSpaceViewItem.normalizePath(ds.dataset.mountpoint);
      final sorted = [...shares]..sort((a, b) {
          final aIsRoot = SharedSpaceViewItem.normalizePath(a.path) == dsMount;
          final bIsRoot = SharedSpaceViewItem.normalizePath(b.path) == dsMount;
          if (aIsRoot != bIsRoot) return aIsRoot ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      for (final share in sorted) {
        if (seenShareIds.add(share.id)) {
          items.add(
            SharedSpaceViewItem(
              backingDataset: ds,
              focusedShare: share,
            ),
          );
        }
      }
    }
    return items;
  }

  /// True parent-child ZFS dataset hierarchy split into user datasets and
  /// system-internal datasets (`ix-apps`, `.system`, etc.) so All-Datasets views
  /// render clean nested collapsible cards instead of flat indented walls.
  ({List<DatasetTreeNode> userRoots, List<DatasetTreeNode> systemRoots})
      get datasetTree {
    final byName = <String, DatasetSpaceSummary>{
      for (final ds in datasets) ds.dataset.name: ds,
    };
    final childMap = <String, List<String>>{};
    final rootNames = <String>[];

    for (final ds in datasets) {
      final name = ds.dataset.name;
      final lastSlash = name.lastIndexOf('/');
      final parentName = lastSlash > 0 ? name.substring(0, lastSlash) : null;
      if (parentName != null && byName.containsKey(parentName)) {
        childMap.putIfAbsent(parentName, () => []).add(name);
      } else {
        rootNames.add(name);
      }
    }

    DatasetTreeNode buildNode(String name) {
      final ds = byName[name]!;
      final childNames = [...(childMap[name] ?? const <String>[])]..sort();
      final dsMount = SharedSpaceViewItem.normalizePath(ds.dataset.mountpoint);
      final subShares = ds.effectiveSmbShares.where((s) {
        final p = SharedSpaceViewItem.normalizePath(s.path);
        return dsMount.isNotEmpty && p != dsMount && p.startsWith('$dsMount/');
      }).toList(growable: false);
      return DatasetTreeNode(
        space: ds,
        children: childNames.map(buildNode).toList(growable: false),
        subdirectoryShares: subShares,
      );
    }

    rootNames.sort();
    final userRoots = <DatasetTreeNode>[];
    final systemRoots = <DatasetTreeNode>[];
    for (final r in rootNames) {
      final node = buildNode(r);
      if (node.isSystemInternal) {
        systemRoots.add(node);
      } else {
        userRoots.add(node);
      }
    }
    return (userRoots: userRoots, systemRoots: systemRoots);
  }

  /// Non-admin, non-privileged local SMB family members ready for permission assignment.
  List<NasUserDto> get familyMembers => localUsers
      .where((u) => !u.builtin && !u.isAdmin && !u.isPrivilegedAccount)
      .toList(growable: false);

  List<AlertDto> get activeAlerts =>
      alerts.where((a) => !a.dismissed).toList(growable: false);

  /// Real storage drives excluding 0 GiB virtual/empty-slot phantom devices,
  /// sorted in natural device order (`sda, sdb, ..., nvme0n1, nvme1n1`).
  List<DiskDto> get physicalDisks {
    final list = disks.where((d) => !d.isPhantomZeroSize).toList()
      ..sort((a, b) => compareDiskDeviceNames(a.name, b.name));
    return List.unmodifiable(list);
  }

  List<DiskDto> get unusedDisks {
    final list = disks
        .where((d) => d.isUnused && !d.isPhantomZeroSize)
        .toList()
      ..sort((a, b) => compareDiskDeviceNames(a.name, b.name));
    return List.unmodifiable(list);
  }

  ScrubTaskDto? scrubTaskForPool(String poolName) {
    for (final t in scrubTasks) {
      if (t.poolName == poolName) return t;
    }
    return null;
  }

  bool get hasOpsProtectionStripData =>
      (upsStatus?.configured ?? false) ||
      replications.isNotEmpty ||
      cloudSyncs.isNotEmpty ||
      vms.isNotEmpty;

  OverallHealthLevel get overallHealth {
    final hasFaultedPool = pools.any(
      (p) =>
          !p.dto.healthy ||
          p.dto.status == 'FAULTED' ||
          p.dto.status == 'OFFLINE' ||
          p.dto.faultyMembers.isNotEmpty,
    );
    final hasCriticalAlert = activeAlerts.any(
      (a) => a.level == 'CRITICAL' || a.level == 'ALERT' || a.level == 'ERROR',
    );
    if (hasFaultedPool || hasCriticalAlert) {
      return OverallHealthLevel.critical;
    }

    if (pools.isEmpty) {
      return OverallHealthLevel.attention;
    }

    final hasDegradedPool = pools.any(
      (p) => p.dto.status == 'DEGRADED' || p.dto.ioErrorMembers.isNotEmpty,
    );
    final hasWarningAlert = activeAlerts.any((a) => a.level == 'WARNING');
    final hasHotDrive = disks.any((d) {
      final t = d.temperatureCelsius;
      if (t == null || t <= 0) return false;
      return t >= DiskThermalThresholds.resolve(disk: d).criticalC;
    });
    if (hasDegradedPool || hasWarningAlert || hasHotDrive) {
      return OverallHealthLevel.attention;
    }

    return OverallHealthLevel.healthy;
  }
}
