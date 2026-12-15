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

/// A single SMART / NVMe attribute flagged with a non-zero Scrutiny status
/// (e.g. ATA SMART 199 UDMA_CRC_Error_Count or vendor wear thresholds).
class ScrutinyAnomalousAttributeDto {
  const ScrutinyAnomalousAttributeDto({
    required this.id,
    required this.status,
    this.value,
    this.rawValue,
    this.rawString,
    this.threshold,
    this.statusReason,
  });

  final String id;
  final int status;
  final int? value;
  final int? rawValue;
  final String? rawString;
  final int? threshold;
  final String? statusReason;

  /// Bit 0 (`status & 1`) indicates manufacturer SMART threshold failure.
  bool get isSmartFailed => (status & 1) != 0;

  /// Human-readable metric value preferring raw count for ATA and `value` for NVMe.
  String get displayValue {
    if (rawValue != null) return '$rawValue';
    if (value != null) return '$value';
    if (rawString != null && rawString!.trim().isNotEmpty) {
      return rawString!.trim();
    }
    return '—';
  }

  /// Friendly localized label for common ATA & NVMe SMART attributes.
  String friendlyLabel({required bool isZh}) {
    final key = id.trim().toLowerCase();
    return switch (key) {
      '5' || 'reallocated_sector_ct' =>
        isZh ? 'SMART 05 重映射扇区' : 'SMART 5 Reallocated Sectors',
      '10' || 'spin_retry_count' =>
        isZh ? 'SMART 0A 主轴重试次数' : 'SMART 10 Spin Retry Count',
      '184' || 'end-to-end_error' =>
        isZh ? 'SMART B8 端到端校验错误' : 'SMART 184 End-to-End Error',
      '187' || 'reported_uncorrect' =>
        isZh ? 'SMART BB 不可纠错扇区' : 'SMART 187 Reported Uncorrectable',
      '188' || 'command_timeout' =>
        isZh ? 'SMART BC 指令超时' : 'SMART 188 Command Timeout',
      '196' || 'reallocated_event_count' =>
        isZh ? 'SMART C4 重映射事件数' : 'SMART 196 Reallocated Events',
      '197' || 'current_pending_sector' =>
        isZh ? 'SMART C5 待映射扇区' : 'SMART 197 Current Pending Sectors',
      '198' || 'offline_uncorrectable' =>
        isZh ? 'SMART C6 脱机不可纠错' : 'SMART 198 Offline Uncorrectable',
      '199' || 'udma_crc_error_count' =>
        isZh ? 'SMART C7 线缆/背板 CRC 错误 (199)' : 'SMART 199 UDMA CRC Errors',
      'available_spare' => isZh ? 'NVMe 可用冗余块' : 'NVMe Available Spare',
      'percentage_used' => isZh ? 'NVMe 已用寿命' : 'NVMe Percentage Used',
      'media_errors' => isZh ? 'NVMe 介质错误' : 'NVMe Media Errors',
      'critical_warning' => isZh ? 'NVMe 严重警告位' : 'NVMe Critical Warning',
      _ => isZh ? 'SMART 属性 $id' : 'SMART Attribute $id',
    };
  }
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

    final rawTemp = (smart['temp'] as num?)?.toInt();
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
      temperatureCelsius: (rawTemp != null && rawTemp > 0) ? rawTemp : null,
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
    this.nvmeAvailableSpareThreshold,
    this.nvmeMediaErrors,
    this.nvmeCriticalWarning,
    this.anomalousAttributes = const [],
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
  final int? nvmeAvailableSpareThreshold; // manufacturer threshold (e.g. 5 or 10)
  final int? nvmeMediaErrors;
  final int? nvmeCriticalWarning;

  /// Any SMART / NVMe attribute flagged with a non-zero Scrutiny `status`
  /// (e.g. SMART 199 UDMA CRC errors), preserving Scrutiny's own `status_reason`.
  final List<ScrutinyAnomalousAttributeDto> anomalousAttributes;

  final DateTime? snapshotDate;

  int get effectivePowerOnHours =>
      powerOnHours ?? summary.powerOnHours ?? -1;

  int get effectiveAvailableSpareThreshold =>
      (nvmeAvailableSpareThreshold != null && nvmeAvailableSpareThreshold! > 0)
          ? nvmeAvailableSpareThreshold!
          : 10;

  bool get hasCriticalAtaDefects =>
      (reallocatedSectors ?? 0) > 0 ||
      (reportedUncorrectable ?? 0) > 0 ||
      (currentPendingSectors ?? 0) > 0 ||
      (offlineUncorrectable ?? 0) > 0;

  bool get hasCriticalNvmeAlert =>
      (nvmeCriticalWarning ?? 0) != 0 ||
      (nvmeMediaErrors ?? 0) > 0 ||
      (nvmePercentageUsed ?? 0) >= 95 ||
      (nvmeAvailableSpare != null &&
          nvmeAvailableSpare! <= effectiveAvailableSpareThreshold);

  bool get hasElevatedNvmeWear =>
      !hasCriticalNvmeAlert && (nvmePercentageUsed ?? 0) >= 80;

  bool get hasCriticalSignal =>
      summary.isSmartFailed ||
      hasCriticalAtaDefects ||
      hasCriticalNvmeAlert ||
      anomalousAttributes.any((a) => a.isSmartFailed);

  bool get hasAttentionSignal =>
      !hasCriticalSignal &&
      (summary.isScrutinyFailed ||
          (commandTimeout ?? 0) > 0 ||
          hasElevatedNvmeWear ||
          anomalousAttributes.isNotEmpty);

  /// Remaining estimated NVMe endurance percentage (clamped 0..100), or null.
  int? get nvmeRemainingLifePercent {
    final used = nvmePercentageUsed;
    if (used == null) return null;
    return (100 - used).clamp(0, 100);
  }

  /// Reads an ATA SMART integer attribute, preferring `raw_value` over normalized `value`.
  static int? _readAtaAttrInt(
    Map<String, dynamic> attrs,
    List<String> keys,
  ) {
    for (final k in keys) {
      final entry = attrs[k];
      if (entry is Map) {
        if (entry['raw_value'] is num) {
          return (entry['raw_value'] as num).toInt();
        }
        if (entry['value'] is num) {
          return (entry['value'] as num).toInt();
        }
      } else if (entry is num) {
        return entry.toInt();
      }
    }
    return null;
  }

  /// Reads an NVMe SMART integer attribute strictly from `value` first (falling
  /// back to `raw_value`). Scrutiny's Go backend leaves `transformed_value` at
  /// its zero-value `0` for all NVMe attributes, so it must NEVER be preferred.
  static int? _readNvmeAttrInt(
    Map<String, dynamic> attrs,
    List<String> keys,
  ) {
    for (final k in keys) {
      final entry = attrs[k];
      if (entry is Map) {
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

  static int? _readAttrThreshold(
    Map<String, dynamic> attrs,
    List<String> keys,
  ) {
    for (final k in keys) {
      final entry = attrs[k];
      if (entry is Map && entry['thresh'] is num) {
        final t = (entry['thresh'] as num).toInt();
        if (t > 0) return t;
      }
    }
    return null;
  }

  static int? _resolveTemperatureCelsius(
    Map<String, dynamic> latest,
    Map<String, dynamic> attrs,
    int? fallbackSummaryTemp,
  ) {
    final top = (latest['temp'] as num?)?.toInt();
    if (top != null && top > 0) return top;
    final attr194 = attrs['194'];
    if (attr194 is Map) {
      final transformed = (attr194['transformed_value'] as num?)?.toInt();
      if (transformed != null && transformed > 0) return transformed;
    }
    final nvmeTemp = _readNvmeAttrInt(attrs, const ['temperature']);
    if (nvmeTemp != null && nvmeTemp > 0) return nvmeTemp;
    if (fallbackSummaryTemp != null && fallbackSummaryTemp > 0) {
      return fallbackSummaryTemp;
    }
    return null;
  }

  static List<ScrutinyAnomalousAttributeDto> _extractAnomalousAttributes(
    Map<String, dynamic> attrs,
  ) {
    final out = <ScrutinyAnomalousAttributeDto>[];
    for (final entry in attrs.entries) {
      final val = entry.value;
      if (val is! Map) continue;
      final status = (val['status'] as num?)?.toInt() ?? 0;
      if (status == 0) continue;
      final threshNum = (val['thresh'] as num?)?.toInt();
      out.add(
        ScrutinyAnomalousAttributeDto(
          id: entry.key.toString(),
          status: status,
          value: (val['value'] as num?)?.toInt(),
          rawValue: (val['raw_value'] as num?)?.toInt(),
          rawString: val['raw_string']?.toString(),
          threshold: (threshNum != null && threshNum >= 0) ? threshNum : null,
          statusReason: val['status_reason']?.toString().trim(),
        ),
      );
    }
    out.sort((a, b) => a.id.compareTo(b.id));
    return out;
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
      temperatureCelsius: _resolveTemperatureCelsius(
        latest,
        attrs,
        effectiveSummary.temperatureCelsius,
      ),
      totalBytesRead: (latest['total_bytes_read'] as num?)?.toInt(),
      totalBytesWritten: (latest['total_bytes_written'] as num?)?.toInt(),
      reallocatedSectors:
          _readAtaAttrInt(attrs, const ['5', 'Reallocated_Sector_Ct']),
      reportedUncorrectable:
          _readAtaAttrInt(attrs, const ['187', 'Reported_Uncorrect']),
      commandTimeout: _readAtaAttrInt(attrs, const ['188', 'Command_Timeout']),
      currentPendingSectors:
          _readAtaAttrInt(attrs, const ['197', 'Current_Pending_Sector']),
      offlineUncorrectable:
          _readAtaAttrInt(attrs, const ['198', 'Offline_Uncorrectable']),
      nvmePercentageUsed: _readNvmeAttrInt(attrs, const ['percentage_used']),
      nvmeAvailableSpare: _readNvmeAttrInt(attrs, const ['available_spare']),
      nvmeAvailableSpareThreshold:
          _readAttrThreshold(attrs, const ['available_spare']),
      nvmeMediaErrors: _readNvmeAttrInt(attrs, const ['media_errors']),
      nvmeCriticalWarning: _readNvmeAttrInt(attrs, const ['critical_warning']),
      anomalousAttributes: _extractAnomalousAttributes(attrs),
      snapshotDate: DateTime.tryParse(latest['date']?.toString() ?? '') ??
          effectiveSummary.lastCollectedAt,
    );
  }
}
