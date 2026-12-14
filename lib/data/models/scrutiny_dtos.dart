/// Scrutiny device status bitmask matching `github.com/AnalogJ/scrutiny`:
/// - `0`: Passed
/// - `1`: Failed SMART (manufacturer threshold / smartctl exit)
/// - `2`: Failed Scrutiny (Backblaze / observed failure-rate heuristics)
/// - `3`: Failed Both
enum ScrutinyHealthStatus {
  passed,
  failedSmart,
  failedScrutiny,
  failedBoth,
}

ScrutinyHealthStatus scrutinyHealthStatusFromBitmask(int bitmask) {
  final smartFailed = (bitmask & 1) != 0;
  final scrutinyFailed = (bitmask & 2) != 0;
  if (smartFailed && scrutinyFailed) return ScrutinyHealthStatus.failedBoth;
  if (smartFailed) return ScrutinyHealthStatus.failedSmart;
  if (scrutinyFailed) return ScrutinyHealthStatus.failedScrutiny;
  return ScrutinyHealthStatus.passed;
}

/// Summary record returned by `GET /api/summary` for one physical drive.
///
/// Compatible with both Scrutiny v0.8.x (`wwn`-keyed) and v1.x
/// (`scrutiny_uuid`-keyed) payloads.
class ScrutinyDeviceSummaryDto {
  const ScrutinyDeviceSummaryDto({
    required this.detailKey,
    required this.wwn,
    required this.deviceName,
    required this.serialNumber,
    required this.modelName,
    required this.firmware,
    required this.protocol,
    required this.deviceStatusBitmask,
    this.powerOnHours,
    this.temperatureCelsius,
    this.lastCollectedAt,
    this.archived = false,
  });

  /// Identifier passed to `GET /api/device/<detailKey>/details`.
  /// Prefers `scrutiny_uuid` (v1.x) when non-empty and falls back to `wwn` (v0.8.x).
  final String detailKey;
  final String wwn;
  final String deviceName;
  final String serialNumber;
  final String modelName;
  final String firmware;
  final String protocol; // ATA, NVMe, SCSI
  final int deviceStatusBitmask;
  final int? powerOnHours;
  final int? temperatureCelsius;
  final DateTime? lastCollectedAt;
  final bool archived;

  ScrutinyHealthStatus get healthStatus =>
      scrutinyHealthStatusFromBitmask(deviceStatusBitmask);

  bool get isPassed => deviceStatusBitmask == 0;
  bool get isSmartFailed => (deviceStatusBitmask & 1) != 0;
  bool get isScrutinyFailed => (deviceStatusBitmask & 2) != 0;
  bool get isNvme => protocol.trim().toUpperCase() == 'NVME';
  bool get isAta => protocol.trim().toUpperCase() == 'ATA';

  String get normalizedSerial => serialNumber.trim().toUpperCase();
  String get normalizedDeviceName {
    final trimmed = deviceName.trim();
    if (trimmed.startsWith('/dev/')) return trimmed.substring(5).toLowerCase();
    return trimmed.toLowerCase();
  }

  /// Human-readable power-on duration (e.g. `14,200h · 1.6 年`).
  String formatPowerOnHours({required bool isZh}) {
    final h = powerOnHours;
    if (h == null || h < 0) return '—';
    if (h >= 8760) {
      final yrs = (h / 8760).toStringAsFixed(1);
      return isZh ? '${h}h（约 $yrs 年）' : '${h}h (~$yrs yr)';
    }
    if (h >= 24) {
      final days = (h / 24).round();
      return isZh ? '${h}h（$days 天）' : '${h}h (${days}d)';
    }
    return '${h}h';
  }

  factory ScrutinyDeviceSummaryDto.fromSummaryEntry(
    String mapKey,
    Map<String, dynamic> json,
  ) {
    final dev = json['device'] is Map
        ? Map<String, dynamic>.from(json['device'] as Map)
        : json;
    final smart = json['smart'] is Map
        ? Map<String, dynamic>.from(json['smart'] as Map)
        : const <String, dynamic>{};

    final wwn = dev['wwn']?.toString().trim() ?? '';
    final uuid = dev['scrutiny_uuid']?.toString().trim() ?? '';
    final detailKey = uuid.isNotEmpty
        ? uuid
        : (wwn.isNotEmpty ? wwn : mapKey.trim());

    final rawDate = smart['collector_date']?.toString();
    final collectedAt =
        rawDate != null && rawDate.isNotEmpty ? DateTime.tryParse(rawDate) : null;

    return ScrutinyDeviceSummaryDto(
      detailKey: detailKey,
      wwn: wwn,
      deviceName: dev['device_name']?.toString().trim() ?? '',
      serialNumber: dev['serial_number']?.toString().trim() ?? '',
      modelName: dev['model_name']?.toString().trim() ?? '',
      firmware: dev['firmware']?.toString().trim() ?? '',
      protocol: dev['device_protocol']?.toString().trim() ?? 'ATA',
      deviceStatusBitmask: (dev['device_status'] as num?)?.toInt() ?? 0,
      powerOnHours: (smart['power_on_hours'] as num?)?.toInt(),
      temperatureCelsius: (smart['temp'] as num?)?.toInt(),
      lastCollectedAt: collectedAt,
      archived: dev['archived'] as bool? ?? false,
    );
  }
}

/// Detailed latest SMART / NVMe metrics returned by
/// `GET /api/device/<detailKey>/details?duration_key=week`.
class ScrutinySmartDetailsDto {
  const ScrutinySmartDetailsDto({
    required this.summary,
    this.powerOnHours,
    this.powerCycleCount,
    this.temperatureCelsius,
    this.totalBytesRead,
    this.totalBytesWritten,
    this.reallocatedSectors,
    this.reportedUncorrectable,
    this.commandTimeout,
    this.currentPendingSectors,
    this.offlineUncorrectable,
    this.nvmePercentageUsed,
    this.nvmeAvailableSpare,
    this.nvmeMediaErrors,
    this.nvmeCriticalWarning,
    this.snapshotDate,
  });

  final ScrutinyDeviceSummaryDto summary;
  final int? powerOnHours;
  final int? powerCycleCount;
  final int? temperatureCelsius;
  final int? totalBytesRead;
  final int? totalBytesWritten;

  // High-signal ATA / Backblaze predictors
  final int? reallocatedSectors; // SMART 05 (ID 5)
  final int? reportedUncorrectable; // SMART BB (ID 187)
  final int? commandTimeout; // SMART BC (ID 188)
  final int? currentPendingSectors; // SMART C5 (ID 197)
  final int? offlineUncorrectable; // SMART C6 (ID 198)

  // NVMe health log fields
  final int? nvmePercentageUsed; // 0..100+
  final int? nvmeAvailableSpare; // 0..100 (%)
  final int? nvmeMediaErrors;
  final int? nvmeCriticalWarning;

  final DateTime? snapshotDate;

  int get effectivePowerOnHours =>
      powerOnHours ?? summary.powerOnHours ?? -1;

  bool get hasCriticalAtaDefects =>
      (reallocatedSectors ?? 0) > 0 ||
      (reportedUncorrectable ?? 0) > 0 ||
      (currentPendingSectors ?? 0) > 0 ||
      (offlineUncorrectable ?? 0) > 0;

  bool get hasCriticalNvmeAlert =>
      (nvmeCriticalWarning ?? 0) != 0 ||
      (nvmeMediaErrors ?? 0) > 0 ||
      (nvmePercentageUsed ?? 0) >= 95 ||
      (nvmeAvailableSpare != null && nvmeAvailableSpare! <= 10);

  bool get hasElevatedNvmeWear =>
      !hasCriticalNvmeAlert && (nvmePercentageUsed ?? 0) >= 80;

  bool get hasCriticalSignal =>
      summary.isSmartFailed || hasCriticalAtaDefects || hasCriticalNvmeAlert;

  bool get hasAttentionSignal =>
      !hasCriticalSignal &&
      (summary.isScrutinyFailed ||
          (commandTimeout ?? 0) > 0 ||
          hasElevatedNvmeWear);

  /// Remaining estimated NVMe endurance percentage (clamped 0..100), or null.
  int? get nvmeRemainingLifePercent {
    final used = nvmePercentageUsed;
    if (used == null) return null;
    return (100 - used).clamp(0, 100);
  }

  static int? _readAttrInt(
    Map<String, dynamic> attrs,
    List<String> keys, {
    bool preferRaw = true,
  }) {
    for (final k in keys) {
      final entry = attrs[k];
      if (entry is Map) {
        if (preferRaw && entry['raw_value'] is num) {
          return (entry['raw_value'] as num).toInt();
        }
        if (entry['transformed_value'] is num && !preferRaw) {
          return (entry['transformed_value'] as num).toInt();
        }
        if (entry['value'] is num) {
          return (entry['value'] as num).toInt();
        }
        if (entry['raw_value'] is num) {
          return (entry['raw_value'] as num).toInt();
        }
      } else if (entry is num) {
        return entry.toInt();
      }
    }
    return null;
  }

  factory ScrutinySmartDetailsDto.fromDetailsResponse({
    required ScrutinyDeviceSummaryDto fallbackSummary,
    required Map<String, dynamic> json,
  }) {
    final data = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : json;
    final devMap = data['device'] is Map
        ? Map<String, dynamic>.from(data['device'] as Map)
        : null;
    final effectiveSummary = devMap != null
        ? ScrutinyDeviceSummaryDto.fromSummaryEntry(
            fallbackSummary.detailKey,
            {
              'device': devMap,
              'smart': {
                'power_on_hours': fallbackSummary.powerOnHours,
                'temp': fallbackSummary.temperatureCelsius,
                if (fallbackSummary.lastCollectedAt != null)
                  'collector_date':
                      fallbackSummary.lastCollectedAt!.toIso8601String(),
              },
            },
          )
        : fallbackSummary;

    final rawResults = data['smart_results'];
    Map<String, dynamic>? latest;
    if (rawResults is List && rawResults.isNotEmpty) {
      // Scrutiny returns smart_results ordered newest-first (or oldest-first on
      // some DB queries); pick the entry with the newest ISO timestamp safely.
      DateTime? bestTs;
      for (final item in rawResults.whereType<Map>()) {
        final mapped = Map<String, dynamic>.from(item);
        final ts = DateTime.tryParse(mapped['date']?.toString() ?? '');
        if (latest == null ||
            (ts != null && (bestTs == null || ts.isAfter(bestTs)))) {
          latest = mapped;
          bestTs = ts;
        }
      }
    }

    if (latest == null) {
      return ScrutinySmartDetailsDto(
        summary: effectiveSummary,
        powerOnHours: effectiveSummary.powerOnHours,
        temperatureCelsius: effectiveSummary.temperatureCelsius,
        snapshotDate: effectiveSummary.lastCollectedAt,
      );
    }

    final rawAttrs = latest['attrs'];
    final attrs = rawAttrs is Map
        ? rawAttrs.map((k, v) => MapEntry(k.toString(), v))
        : const <String, dynamic>{};

    return ScrutinySmartDetailsDto(
      summary: effectiveSummary,
      powerOnHours: (latest['power_on_hours'] as num?)?.toInt() ??
          effectiveSummary.powerOnHours,
      powerCycleCount: (latest['power_cycle_count'] as num?)?.toInt(),
      temperatureCelsius: (latest['temp'] as num?)?.toInt() ??
          effectiveSummary.temperatureCelsius,
      totalBytesRead: (latest['total_bytes_read'] as num?)?.toInt(),
      totalBytesWritten: (latest['total_bytes_written'] as num?)?.toInt(),
      reallocatedSectors: _readAttrInt(attrs, const ['5', 'Reallocated_Sector_Ct']),
      reportedUncorrectable:
          _readAttrInt(attrs, const ['187', 'Reported_Uncorrect']),
      commandTimeout: _readAttrInt(attrs, const ['188', 'Command_Timeout']),
      currentPendingSectors:
          _readAttrInt(attrs, const ['197', 'Current_Pending_Sector']),
      offlineUncorrectable:
          _readAttrInt(attrs, const ['198', 'Offline_Uncorrectable']),
      nvmePercentageUsed: _readAttrInt(
        attrs,
        const ['percentage_used'],
        preferRaw: false,
      ),
      nvmeAvailableSpare: _readAttrInt(
        attrs,
        const ['available_spare'],
        preferRaw: false,
      ),
      nvmeMediaErrors: _readAttrInt(
        attrs,
        const ['media_errors'],
        preferRaw: false,
      ),
      nvmeCriticalWarning: _readAttrInt(
        attrs,
        const ['critical_warning'],
        preferRaw: false,
      ),
      snapshotDate: DateTime.tryParse(latest['date']?.toString() ?? '') ??
          effectiveSummary.lastCollectedAt,
    );
  }
}
