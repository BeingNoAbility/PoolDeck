import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/alert_text_sanitizer.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Aggregated Layer-1 native drive health tier derived strictly from official
/// TrueNAS JSON-RPC telemetry (ZFS vdev errors, thermal sensors, and system
/// SMART/disk alerts) with zero third-party app or SSH dependency.
enum DiskNativeHealthTier {
  healthy,
  attention,
  critical,
}

/// Media-aware disk thermal thresholds (°C) reflecting real hardware physics
/// and manufacturer operating envelopes:
/// - Mechanical HDD: Warm >= 45°C, Critical >= 52°C, Gauge max 65°C
/// - SATA/SAS SSD:   Warm >= 55°C, Critical >= 65°C, Gauge max 80°C
/// - NVMe SSD:       Warm >= 65°C, Critical >= 75°C, Gauge max 90°C
class DiskThermalThresholds {
  const DiskThermalThresholds({
    required this.warmC,
    required this.criticalC,
    required this.gaugeMaxC,
  });

  final int warmC;
  final int criticalC;
  final double gaugeMaxC;

  static const hdd = DiskThermalThresholds(
    warmC: 45,
    criticalC: 52,
    gaugeMaxC: 65.0,
  );
  static const sataSsd = DiskThermalThresholds(
    warmC: 55,
    criticalC: 65,
    gaugeMaxC: 80.0,
  );
  static const nvme = DiskThermalThresholds(
    warmC: 65,
    criticalC: 75,
    gaugeMaxC: 90.0,
  );

  static final RegExp _enterpriseSsdModelRe = RegExp(
    r'\b(mz[a-z0-9]{4,}|pm\d{3,4}[a-z]?|sm\d{3,4}[a-z]?|kcm\d|kpm\d|kcd\d|hfs\d|s[34]\d{3}|d3-s\d{4}|7[345]\d0\s*(pro|max))\b',
    caseSensitive: false,
  );

  static DiskThermalThresholds resolve({
    String? deviceName,
    DiskDto? disk,
    ScrutinyDeviceSummaryDto? scrutinySummary,
  }) {
    final dev = (deviceName ?? disk?.name ?? '').trim().toLowerCase();
    final bus = (disk?.bus ?? '').trim().toUpperCase();
    final sub = (disk?.subsystem ?? '').trim().toLowerCase();
    final type = (disk?.type ?? '').trim().toUpperCase();
    final model = (disk?.model ?? '').trim().toLowerCase();

    final isNvme = (scrutinySummary?.isNvme ?? false) ||
        dev.startsWith('nvme') ||
        bus == 'NVME' ||
        sub == 'nvme' ||
        model.contains('nvme');
    if (isNvme) return nvme;

    final isSsd = type == 'SSD' ||
        (disk?.rotationRate != null && disk!.rotationRate == 0) ||
        model.contains('ssd') ||
        model.contains('solid state') ||
        model.contains('flash') ||
        _enterpriseSsdModelRe.hasMatch(model);
    if (isSsd) return sataSsd;

    return hdd;
  }
}

/// Pure immutable summary of a physical drive's native TrueNAS health signals.
class DiskNativeHealthSummary {
  const DiskNativeHealthSummary({
    required this.deviceName,
    required this.tier,
    required this.zfsReadErrors,
    required this.zfsWriteErrors,
    required this.zfsChecksumErrors,
    required this.isFaultedOrUnavailable,
    required this.isThermalWarm,
    required this.isThermalCritical,
    required this.hasSmartAlert,
    required this.matchedAlerts,
    required this.matchedAlertMessages,
    this.vdevStatus = 'ONLINE',
    this.temperatureCelsius,
    this.thermalThresholds = DiskThermalThresholds.hdd,
    this.scrutinySummary,
    this.scrutinyDetails,
  });

  final String deviceName;
  final DiskNativeHealthTier tier;
  final int zfsReadErrors;
  final int zfsWriteErrors;
  final int zfsChecksumErrors;
  final bool isFaultedOrUnavailable;
  final bool isThermalWarm;
  final bool isThermalCritical;
  final bool hasSmartAlert;
  final List<AlertDto> matchedAlerts;
  final List<String> matchedAlertMessages;
  final String vdevStatus;
  final int? temperatureCelsius;
  final DiskThermalThresholds thermalThresholds;
  final ScrutinyDeviceSummaryDto? scrutinySummary;
  final ScrutinySmartDetailsDto? scrutinyDetails;

  int get totalZfsErrors => zfsReadErrors + zfsWriteErrors + zfsChecksumErrors;
  bool get hasZfsErrors => totalZfsErrors > 0;
  bool get hasAlerts => matchedAlertMessages.isNotEmpty;
  bool get hasScrutinyTelemetry => scrutinySummary != null;

  LocalizedMessage get shortBadgeMessage {
    if (isFaultedOrUnavailable) {
      final upper = vdevStatus.trim().toUpperCase();
      if (upper == 'REMOVED') {
        return const LocalizedMessage(DomainModelL10nKey.diskHealthBadgeRemoved);
      }
      if (upper == 'OFFLINE') {
        return const LocalizedMessage(DomainModelL10nKey.diskHealthBadgeOffline);
      }
      return const LocalizedMessage(DomainModelL10nKey.diskHealthBadgeFaulted);
    }
    if (hasSmartAlert) {
      return const LocalizedMessage(
        DomainModelL10nKey.diskHealthBadgeSmartAlert,
      );
    }
    if (isThermalCritical) {
      return const LocalizedMessage(DomainModelL10nKey.diskHealthBadgeOverheat);
    }
    if (hasAlerts && tier == DiskNativeHealthTier.critical) {
      return const LocalizedMessage(
        DomainModelL10nKey.diskHealthBadgeDriveAlert,
      );
    }
    if (hasZfsErrors) {
      return const LocalizedMessage(DomainModelL10nKey.diskHealthBadgeIoErrors);
    }
    if (hasAlerts) {
      return const LocalizedMessage(DomainModelL10nKey.diskHealthBadgeAlert);
    }
    if (isThermalWarm) {
      return const LocalizedMessage(DomainModelL10nKey.diskHealthBadgeWarm);
    }
    return const LocalizedMessage(DomainModelL10nKey.diskHealthBadgeHealthy);
  }

  LocalizedMessage get headlineMessage {
    return switch (tier) {
      DiskNativeHealthTier.critical => const LocalizedMessage(
          DomainModelL10nKey.diskHealthHeadlineCritical,
        ),
      DiskNativeHealthTier.attention => const LocalizedMessage(
          DomainModelL10nKey.diskHealthHeadlineAttention,
        ),
      DiskNativeHealthTier.healthy => const LocalizedMessage(
          DomainModelL10nKey.diskHealthHeadlineHealthy,
        ),
    };
  }
}

/// Zero-dependency Layer-1 native disk health evaluator.
///
/// Correlates:
/// 1. ZFS vdev member status & read/write/checksum error counters (`pool.query`)
/// 2. Current & 24-hour thermal readings / alerts (`disk.temperatures`, `disk.temperature_agg`)
/// 3. Active TrueNAS system alerts (`alert.list`) matched using strict
///    word-boundary device matching (e.g. `sda` NEVER matches `sdaa`) plus
///    drive serial correlation.
class DiskNativeHealthEvaluator {
  const DiskNativeHealthEvaluator();

  static const int warmTempThresholdC = 45;
  static const int criticalTempThresholdC = 52;

  static final RegExp _smartSignalRegex = RegExp(
    r'\b(smart|nvme|reallocated|uncorrectable|pending[\s_-]?sector|offline[\s_-]?uncorrectable|bad[\s_-]?sector|self[\s_-]?test|media[\s_-]?error|wearout)\b',
    caseSensitive: false,
  );

  DiskNativeHealthSummary evaluate({
    required String deviceName,
    String vdevStatus = 'ONLINE',
    int readErrors = 0,
    int writeErrors = 0,
    int checksumErrors = 0,
    DiskDto? disk,
    List<AlertDto> activeAlerts = const [],
    List<String> extraThermalAlertMessages = const [],
    ScrutinyDeviceSummaryDto? scrutinySummary,
    ScrutinySmartDetailsDto? scrutinyDetails,
  }) {
    final upperStatus = vdevStatus.trim().toUpperCase();
    final isFaulted = const {
      'FAULTED',
      'DEGRADED',
      'OFFLINE',
      'REMOVED',
      'UNAVAIL',
    }.contains(upperStatus);

    final matchedAlerts = correlateAlertsForDrive(
      deviceName: deviceName,
      serial: disk?.serial ?? '',
      activeAlerts: activeAlerts,
    );

    final messages = <String>[];
    for (final msg in extraThermalAlertMessages) {
      final clean = AlertTextSanitizer.toPlainInline(msg);
      if (clean.isNotEmpty && !messages.contains(clean)) {
        messages.add(clean);
      }
    }
    var hasSmartAlert = false;
    var hasCriticalAlert = false;
    for (final alert in matchedAlerts) {
      final rawMsg = alert.formatted.trim().isNotEmpty
          ? alert.formatted
          : alert.klass;
      final msg = AlertTextSanitizer.toPlainInline(rawMsg);
      if (msg.isNotEmpty && !messages.contains(msg)) {
        messages.add(msg);
      }
      final hay = '${alert.klass} ${alert.formatted}';
      if (_smartSignalRegex.hasMatch(hay)) {
        hasSmartAlert = true;
      }
      final lvl = alert.level.trim().toUpperCase();
      if (const {'ERROR', 'CRITICAL', 'ALERT', 'EMERGENCY'}.contains(lvl)) {
        hasCriticalAlert = true;
      }
    }

    final thresholds = DiskThermalThresholds.resolve(
      deviceName: deviceName,
      disk: disk,
      scrutinySummary: scrutinySummary,
    );
    final rawDiskTemp = disk?.temperatureCelsius;
    final temp = (rawDiskTemp != null && rawDiskTemp > 0)
        ? rawDiskTemp
        : (scrutinyDetails?.temperatureCelsius ??
            scrutinySummary?.temperatureCelsius);
    final isThermalCritical = temp != null && temp >= thresholds.criticalC;
    final isThermalWarm =
        temp != null && temp >= thresholds.warmC && !isThermalCritical;
    final totalErrs = readErrors + writeErrors + checksumErrors;

    // Layer-2 Scrutiny escalation when linked.
    final scrutinyCritical = (scrutinyDetails?.hasCriticalSignal ?? false) ||
        (scrutinySummary?.isSmartFailed ?? false);
    final scrutinyAttention = !scrutinyCritical &&
        ((scrutinyDetails?.hasAttentionSignal ?? false) ||
            (scrutinySummary?.isScrutinyFailed ?? false));
    if (scrutinyCritical || scrutinyAttention) {
      hasSmartAlert = true;
    }

    final DiskNativeHealthTier tier;
    if (isFaulted || isThermalCritical || hasCriticalAlert || scrutinyCritical) {
      tier = DiskNativeHealthTier.critical;
    } else if (totalErrs > 0 ||
        hasSmartAlert ||
        messages.isNotEmpty ||
        isThermalWarm ||
        scrutinyAttention) {
      tier = DiskNativeHealthTier.attention;
    } else {
      tier = DiskNativeHealthTier.healthy;
    }

    return DiskNativeHealthSummary(
      deviceName: deviceName,
      tier: tier,
      zfsReadErrors: readErrors,
      zfsWriteErrors: writeErrors,
      zfsChecksumErrors: checksumErrors,
      isFaultedOrUnavailable: isFaulted,
      isThermalWarm: isThermalWarm,
      isThermalCritical: isThermalCritical,
      hasSmartAlert: hasSmartAlert,
      matchedAlerts: matchedAlerts,
      matchedAlertMessages: messages,
      vdevStatus: upperStatus,
      temperatureCelsius: temp,
      thermalThresholds: thresholds,
      scrutinySummary: scrutinySummary,
      scrutinyDetails: scrutinyDetails,
    );
  }

  static final RegExp _citedSerialRegex = RegExp(
    r'\bserial(?:\s+(?:number|no\.?))?\s*[:=#]?\s*([A-Za-z0-9._-]{6,})',
    caseSensitive: false,
  );

  /// Correlates active (non-dismissed) TrueNAS alerts targeting [deviceName]
  /// or [serial] without false substring matches (e.g. `sda` vs `sdaa`),
  /// supporting partition suffixes (`/dev/sda2`, `/dev/nvme0n1p1`, `nvme0c0n1p1`)
  /// and suppressing Linux drive-letter drift when an alert explicitly cites a
  /// different disk serial number.
  List<AlertDto> correlateAlertsForDrive({
    required String deviceName,
    String serial = '',
    required List<AlertDto> activeAlerts,
  }) {
    final cleanDev = deviceName.trim().replaceFirst(RegExp(r'^/dev/'), '');
    final cleanSerial = serial.trim();
    final RegExp? devPattern;
    if (cleanDev.isEmpty) {
      devPattern = null;
    } else if (cleanDev.toLowerCase().startsWith('nvme')) {
      devPattern = RegExp(
        '(^|[^a-zA-Z0-9_])${RegExp.escape(cleanDev)}(?:p[0-9]+)?([^a-zA-Z0-9_]|\$)',
        caseSensitive: false,
      );
    } else {
      devPattern = RegExp(
        '(^|[^a-zA-Z0-9_])${RegExp.escape(cleanDev)}(?:[0-9]+)?([^a-zA-Z0-9_]|\$)',
        caseSensitive: false,
      );
    }
    final serialPattern = cleanSerial.length >= 6
        ? RegExp(
            '(^|[^a-zA-Z0-9_])${RegExp.escape(cleanSerial)}([^a-zA-Z0-9_]|\$)',
            caseSensitive: false,
          )
        : null;

    final out = <AlertDto>[];
    for (final alert in activeAlerts) {
      if (alert.dismissed) continue;
      final hay = '${alert.formatted} ${alert.klass}';
      final matchesSerial = serialPattern?.hasMatch(hay) ?? false;
      if (matchesSerial) {
        out.add(alert);
        continue;
      }
      final matchesDev = devPattern?.hasMatch(hay) ?? false;
      if (!matchesDev) continue;

      // Drive-letter drift protection: if the alert explicitly names a
      // different drive serial number than this disk's serial, do NOT blame
      // the replacement disk now occupying the old `/dev/sdX` letter.
      if (cleanSerial.length >= 6) {
        final citedSerials = _citedSerialRegex
            .allMatches(hay)
            .map((m) => m.group(1)!.trim().toUpperCase())
            .toList(growable: false);
        if (citedSerials.isNotEmpty &&
            !citedSerials.contains(cleanSerial.toUpperCase())) {
          continue;
        }
      }
      out.add(alert);
    }
    return out;
  }
}
