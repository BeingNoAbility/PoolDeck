import 'package:pooldeck/data/models/truenas_dtos.dart';

/// Read-only security posture snapshot (`auth.twofactor.config` + `ssh.config`).
class SecurityPostureDto {
  const SecurityPostureDto({
    this.twoFactorGlobalEnabled = false,
    this.sshPasswordAuthEnabled,
    this.sshRootLoginEnabled,
  });

  final bool twoFactorGlobalEnabled;
  final bool? sshPasswordAuthEnabled;
  final bool? sshRootLoginEnabled;
}

/// Read-only network interface summary (`interface.query`).
class NetworkInterfaceAuditDto {
  const NetworkInterfaceAuditDto({
    required this.name,
    required this.type,
    required this.linkUp,
    this.mediaSubtype = '',
    this.mtu = 1500,
    this.addresses = const [],
  });

  final String name;
  final String type;
  final bool linkUp;
  final String mediaSubtype;
  final int mtu;
  final List<String> addresses;

  /// True when an active physical link negotiated at 100Mbps or 10Mbps
  /// (common faulty cable / switch-port downgrade symptom).
  bool get isSpeedDowngraded {
    if (!linkUp || type.toUpperCase() != 'PHYSICAL') return false;
    final lower = mediaSubtype.toLowerCase();
    return lower.contains('100base') ||
        lower.contains('10base') ||
        lower == '100mb/s' ||
        lower == '10mb/s';
  }
}

/// Read-only custom Cron job summary (`cronjob.query`).
class CronJobAuditDto {
  const CronJobAuditDto({
    required this.id,
    required this.description,
    required this.command,
    required this.user,
    required this.enabled,
    required this.scheduleLabel,
  });

  final int id;
  final String description;
  final String command;
  final String user;
  final bool enabled;
  final String scheduleLabel;
}

/// Read-only custom Init/Shutdown script summary (`initshutdownscript.query`).
class InitScriptAuditDto {
  const InitScriptAuditDto({
    required this.id,
    required this.when,
    required this.type,
    required this.target,
    required this.enabled,
    this.comment = '',
  });

  final int id;
  final String when;
  final String type;
  final String target;
  final bool enabled;
  final String comment;
}

/// Read-only NFS share summary (`sharing.nfs.query`).
class NfsShareAuditDto {
  const NfsShareAuditDto({
    required this.id,
    required this.path,
    required this.enabled,
    this.networks = const [],
    this.hosts = const [],
    this.comment = '',
  });

  final int id;
  final String path;
  final bool enabled;
  final List<String> networks;
  final List<String> hosts;
  final String comment;

  bool get isUnrestricted => enabled && networks.isEmpty && hosts.isEmpty;
}

/// Lazily fetched deep read-only audit context for Config Vault Security Audit
/// & Pro Configuration Diff (never slows down initial Dashboard load).
class DeepAuditContextDto {
  const DeepAuditContextDto({
    this.uiHttpsRedirect,
    this.activeCertName,
    this.activeCertValidUntil,
    this.enabledAlertServiceNames = const [],
    this.alertServicesQueried = false,
    this.interfaces = const [],
    this.cronJobs = const [],
    this.initScripts = const [],
    this.nfsShares = const [],
    this.fetchedAt,
  });

  final bool? uiHttpsRedirect;
  final String? activeCertName;
  final DateTime? activeCertValidUntil;
  final List<String> enabledAlertServiceNames;
  final bool alertServicesQueried;
  final List<NetworkInterfaceAuditDto> interfaces;
  final List<CronJobAuditDto> cronJobs;
  final List<InitScriptAuditDto> initScripts;
  final List<NfsShareAuditDto> nfsShares;
  final DateTime? fetchedAt;

  int? get activeCertDaysRemaining {
    final until = activeCertValidUntil;
    if (until == null) return null;
    return until.difference(DateTime.now()).inDays;
  }
}

/// Real-time system telemetry parsed from TrueNAS `reporting.get_data`
/// (`cpu`, `memory`, `arcsize`, `interface`) + `system.info.loadavg`.
class SystemMetricsPulseDto {
  const SystemMetricsPulseDto({
    this.cpuHistory = const [],
    this.currentCpuPercent,
    this.memTotalBytes = 0,
    this.memUsedBytes,
    this.memAvailableBytes,
    this.memArcBytes,
    this.netRxBytesPerSec,
    this.netTxBytesPerSec,
    this.interfaceName,
    this.loadAvg = const [],
  });

  /// Recent CPU utilization samples in `[0..100]` (oldest → newest).
  final List<double> cpuHistory;
  final double? currentCpuPercent;
  final int memTotalBytes;
  final int? memUsedBytes;
  final int? memAvailableBytes;
  final int? memArcBytes;
  final double? netRxBytesPerSec;
  final double? netTxBytesPerSec;
  final String? interfaceName;
  final List<double> loadAvg;

  bool get hasLiveCharts =>
      cpuHistory.isNotEmpty ||
      memUsedBytes != null ||
      memAvailableBytes != null ||
      memArcBytes != null ||
      netRxBytesPerSec != null;

  /// Resolves a mutually-exclusive 3-way RAM distribution matching TrueNAS
  /// SCALE's official dashboard breakdown (`reporting.realtime` / `reporting.get_data`):
  /// - `freeBytes`: available / free RAM (`available` from `reporting.get_data(memory)`).
  /// - `arcBytes`: ZFS ARC cache (`size` / `arc_size` from `reporting.get_data(arcsize)`),
  ///   clamped to `total - free` to guard against minor RRD timestamp skew.
  /// - `servicesBytes`: `total - free - arc` (kernel + OS + apps + VMs).
  ///
  /// Always preserves `servicesBytes + arcBytes + freeBytes == totalBytes` when
  /// `totalBytes > 0`, eliminating ZFS ARC double-counting in Linux `total - available`.
  ({int totalBytes, int servicesBytes, int arcBytes, int freeBytes})
      resolveMemoryBreakdown(int physMemBytes) {
    final total = physMemBytes > 0 ? physMemBytes : memTotalBytes;
    if (total <= 0) {
      return (totalBytes: 0, servicesBytes: 0, arcBytes: 0, freeBytes: 0);
    }
    final free = memAvailableBytes != null
        ? memAvailableBytes!.clamp(0, total)
        : memUsedBytes != null
            ? (total - memUsedBytes!).clamp(0, total)
            : (total - (memArcBytes ?? 0)).clamp(0, total);
    final nonFree = (total - free).clamp(0, total);
    final arc = (memArcBytes ?? 0).clamp(0, nonFree);
    final services = (nonFree - arc).clamp(0, total);
    return (
      totalBytes: total,
      servicesBytes: services,
      arcBytes: arc,
      freeBytes: free,
    );
  }

  /// Enriches a parallel-fetched pulse with [SystemInfoDto] (`loadAvg` and
  /// `physMemBytes`) without requiring a sequential round-trip.
  SystemMetricsPulseDto withSystemInfo(SystemInfoDto info) {
    final total = info.physMemBytes > 0 ? info.physMemBytes : memTotalBytes;
    int? resolvedUsed = memUsedBytes;
    if (memAvailableBytes != null && total > 0) {
      resolvedUsed = (total - memAvailableBytes!).clamp(0, total);
    } else if (resolvedUsed != null && total > 0 && resolvedUsed > total) {
      resolvedUsed = total;
    }
    final resolvedArc = (memArcBytes != null && total > 0)
        ? memArcBytes!.clamp(0, total)
        : memArcBytes;
    return SystemMetricsPulseDto(
      cpuHistory: cpuHistory,
      currentCpuPercent: currentCpuPercent,
      memTotalBytes: total,
      memUsedBytes: resolvedUsed,
      memAvailableBytes: memAvailableBytes,
      memArcBytes: resolvedArc,
      netRxBytesPerSec: netRxBytesPerSec,
      netTxBytesPerSec: netTxBytesPerSec,
      interfaceName: interfaceName,
      loadAvg: info.loadAvg.isNotEmpty ? info.loadAvg : loadAvg,
    );
  }

  /// Merges a lightweight 2-minute incremental `reporting.get_data` pulse
  /// onto the cached rolling sparkline buffer without re-fetching an entire
  /// 1-hour (~369 KB) dataset on every 5s/15s refresh tick.
  SystemMetricsPulseDto mergeIncremental(
    SystemMetricsPulseDto delta, {
    int maxHistoryPoints = 60,
  }) {
    final mergedCpu = <double>[...cpuHistory];
    if (delta.cpuHistory.isNotEmpty) {
      // Append the newest incremental points (typically 1-6 new ticks).
      final takeCount = delta.cpuHistory.length > 6 ? 6 : delta.cpuHistory.length;
      final tail = delta.cpuHistory.sublist(delta.cpuHistory.length - takeCount);
      mergedCpu.addAll(tail);
      if (mergedCpu.length > maxHistoryPoints) {
        mergedCpu.removeRange(0, mergedCpu.length - maxHistoryPoints);
      }
    }
    final nextTotal =
        delta.memTotalBytes > 0 ? delta.memTotalBytes : memTotalBytes;
    final nextAvail = delta.memAvailableBytes ?? memAvailableBytes;
    int? nextUsed = delta.memUsedBytes ?? memUsedBytes;
    if (delta.memAvailableBytes != null && nextTotal > 0) {
      nextUsed = (nextTotal - delta.memAvailableBytes!).clamp(0, nextTotal);
    }
    return SystemMetricsPulseDto(
      cpuHistory: List<double>.unmodifiable(mergedCpu),
      currentCpuPercent: delta.currentCpuPercent ?? currentCpuPercent,
      memTotalBytes: nextTotal,
      memUsedBytes: nextUsed,
      memAvailableBytes: nextAvail,
      memArcBytes: delta.memArcBytes ?? memArcBytes,
      netRxBytesPerSec: delta.netRxBytesPerSec ?? netRxBytesPerSec,
      netTxBytesPerSec: delta.netTxBytesPerSec ?? netTxBytesPerSec,
      interfaceName: delta.interfaceName ?? interfaceName,
      loadAvg: delta.loadAvg.isNotEmpty ? delta.loadAvg : loadAvg,
    );
  }

  /// Parses TrueNAS 25.x Netdata/RRD `reporting.get_data` list payload using
  /// authoritative [graphUnits] from `reporting.graphs` (`vertical_label`)
  /// because TrueNAS 25.x omits inline `units` on `reporting.get_data`.
  factory SystemMetricsPulseDto.fromReportingData(
    List<dynamic> graphs, {
    required List<double> loadAvg,
    required int physMemBytes,
    Map<String, String> graphUnits = const {},
  }) {
    final cpuPoints = <double>[];
    int? memUsed;
    int? memAvail;
    int? memArc;
    double? rxBps;
    double? txBps;
    String? ifaceName;
    double bestIfaceTrafficScore = -1.0;

    for (final item in graphs.whereType<Map>()) {
      final name = (item['name']?.toString() ?? '').toLowerCase();
      final legend = (item['legend'] is List)
          ? (item['legend'] as List)
              .map((e) => e.toString().toLowerCase())
              .toList()
          : const <String>[];
      final rows = (item['data'] is List)
          ? (item['data'] as List).whereType<List>().toList()
          : const <List>[];
      if (legend.isEmpty || rows.isEmpty) continue;

      final declaredUnit =
          (graphUnits[name] ?? item['units']?.toString() ?? '').toLowerCase();

      if (name == 'cpu') {
        final idleIdx = legend.indexWhere((k) => k == 'idle');
        final totalIdx = legend.indexWhere((k) => k == 'cpu' || k == 'usage');
        for (final row in rows) {
          if (row.length < legend.length) continue;
          double? pct;
          if (idleIdx >= 0 && row[idleIdx] is num) {
            pct = (100.0 - (row[idleIdx] as num).toDouble()).clamp(0.0, 100.0);
          } else if (totalIdx >= 0 && row[totalIdx] is num) {
            pct = (row[totalIdx] as num).toDouble().clamp(0.0, 100.0);
          } else {
            var sum = 0.0;
            var hasVal = false;
            for (var i = 1; i < legend.length; i++) {
              final k = legend[i];
              if (k == 'time' || k == 'idle') continue;
              final v = row[i];
              if (v is num) {
                sum += v.toDouble();
                hasVal = true;
              }
            }
            if (hasVal) pct = sum.clamp(0.0, 100.0);
          }
          if (pct != null && pct.isFinite) {
            cpuPoints.add(pct);
          }
        }
      } else if (name == 'memory') {
        for (var r = rows.length - 1; r >= 0; r--) {
          final row = rows[r];
          if (row.length < legend.length) continue;
          final usedIdx = legend.indexWhere(
            (k) => k == 'used' || k == 'active' || k == 'apps',
          );
          final availIdx = legend.indexWhere((k) => k == 'available');
          final freeIdx = legend.indexWhere((k) => k == 'free');
          if (usedIdx >= 0 && row[usedIdx] is num) {
            memUsed = _normalizeMemToBytes(
              (row[usedIdx] as num).toDouble(),
              physMemBytes,
              declaredUnit: declaredUnit,
            );
            break;
          } else if (availIdx >= 0 && row[availIdx] is num) {
            memAvail = _normalizeMemToBytes(
              (row[availIdx] as num).toDouble(),
              physMemBytes,
              declaredUnit: declaredUnit,
            );
            if (physMemBytes > 0) {
              memUsed = (physMemBytes - memAvail).clamp(0, physMemBytes);
            }
            break;
          } else if (freeIdx >= 0 && row[freeIdx] is num) {
            memAvail = _normalizeMemToBytes(
              (row[freeIdx] as num).toDouble(),
              physMemBytes,
              declaredUnit: declaredUnit,
            );
            if (physMemBytes > 0) {
              memUsed = (physMemBytes - memAvail).clamp(0, physMemBytes);
            }
            break;
          }
        }
      } else if (name == 'arcsize') {
        for (var r = rows.length - 1; r >= 0; r--) {
          final row = rows[r];
          if (row.length < legend.length) continue;
          final arcIdx = legend.indexWhere(
            (k) => k.contains('arc') || k == 'size',
          );
          final idx = arcIdx >= 0 ? arcIdx : (legend.length > 1 ? 1 : -1);
          if (idx >= 0 && row[idx] is num) {
            memArc = _normalizeMemToBytes(
              (row[idx] as num).toDouble(),
              physMemBytes,
              declaredUnit: declaredUnit,
            );
            break;
          }
        }
      } else if (name == 'interface') {
        final candName = item['identifier']?.toString();
        final rxIdx = legend.indexWhere(
          (k) => k.contains('receiv') || k == 'rx' || k.contains('in'),
        );
        final txIdx = legend.indexWhere(
          (k) => k.contains('sent') || k == 'tx' || k.contains('out'),
        );
        final scale = _interfaceUnitScale(declaredUnit);
        double? latestRx;
        double? latestTx;
        double recentTotal = 0.0;
        for (var r = rows.length - 1; r >= 0; r--) {
          final row = rows[r];
          if (row.length < legend.length) continue;
          final rxRaw = (rxIdx >= 0 && row[rxIdx] is num)
              ? (row[rxIdx] as num).toDouble().abs()
              : null;
          final txRaw = (txIdx >= 0 && row[txIdx] is num)
              ? (row[txIdx] as num).toDouble().abs()
              : null;
          if (rxRaw != null || txRaw != null) {
            final rxScaled = (rxRaw ?? 0) * scale;
            final txScaled = (txRaw ?? 0) * scale;
            if (latestRx == null && latestTx == null) {
              latestRx = rxScaled;
              latestTx = txScaled;
            }
            recentTotal += rxScaled + txScaled;
          }
        }
        if (latestRx != null || latestTx != null) {
          final latestSum = (latestRx ?? 0) + (latestTx ?? 0);
          final score = latestSum * 1000.0 + recentTotal;
          if (score > bestIfaceTrafficScore) {
            bestIfaceTrafficScore = score;
            ifaceName = candName;
            rxBps = latestRx;
            txBps = latestTx;
          }
        }
      }
    }

    final trimmedCpu = cpuPoints.length > 24
        ? cpuPoints.sublist(cpuPoints.length - 24)
        : cpuPoints;

    return SystemMetricsPulseDto(
      cpuHistory: trimmedCpu,
      currentCpuPercent: trimmedCpu.isNotEmpty ? trimmedCpu.last : null,
      memTotalBytes: physMemBytes,
      memUsedBytes: memUsed,
      memAvailableBytes: memAvail,
      memArcBytes: memArc,
      netRxBytesPerSec: rxBps,
      netTxBytesPerSec: txBps,
      interfaceName: ifaceName,
      loadAvg: loadAvg,
    );
  }

  static double _interfaceUnitScale(String declaredUnit) {
    if (declaredUnit.contains('kilobit') || declaredUnit.contains('kbit')) {
      return 125.0; // 1 kbit/s = 125 bytes/s
    }
    if (declaredUnit.contains('megabit') || declaredUnit.contains('mbit')) {
      return 125000.0;
    }
    if (declaredUnit.contains('gigabit') || declaredUnit.contains('gbit')) {
      return 125000000.0;
    }
    if (declaredUnit.contains('megabyte') || declaredUnit.contains('mib')) {
      return 1048576.0;
    }
    if (declaredUnit.contains('kilobyte') ||
        declaredUnit.contains('kib') ||
        declaredUnit.contains('kb/s')) {
      return 1024.0;
    }
    if (declaredUnit.contains('byte') || declaredUnit == 'b/s') {
      return 1.0;
    }
    // TrueNAS 25.x Netdata interface graphs report Kilobits/s when omitted.
    return 125.0;
  }

  static int _normalizeMemToBytes(
    double value,
    int physMemBytes, {
    String declaredUnit = '',
  }) {
    if (!value.isFinite || value <= 0) return 0;
    double bytes = value;
    if (declaredUnit.contains('gib') || declaredUnit.contains('gigabyte')) {
      bytes = value * 1024 * 1024 * 1024;
    } else if (declaredUnit.contains('mib') ||
        declaredUnit.contains('megabyte')) {
      bytes = value * 1024 * 1024;
    } else if (declaredUnit.contains('kib') ||
        declaredUnit.contains('kilobyte')) {
      bytes = value * 1024;
    } else if (!declaredUnit.contains('byte')) {
      // Only fall back to heuristic MiB scaling when no explicit Bytes unit
      // was declared by `reporting.graphs` (never corrupt small byte values!).
      if (physMemBytes > 1024 * 1024 * 1024 && value < 2 * 1024 * 1024) {
        bytes = value * 1024 * 1024;
      }
    }
    final rounded = bytes.round();
    if (physMemBytes > 0) {
      return rounded.clamp(0, physMemBytes);
    }
    return rounded;
  }
}

