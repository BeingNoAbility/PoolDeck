import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';

/// Aggregated Layer-1 native drive health tier derived strictly from official
/// TrueNAS JSON-RPC telemetry (ZFS vdev errors, thermal sensors, and system
/// SMART/disk alerts) with zero third-party app or SSH dependency.
enum DiskNativeHealthTier {
  healthy,
  attention,
  critical,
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
    this.temperatureCelsius,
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
  final int? temperatureCelsius;
  final ScrutinyDeviceSummaryDto? scrutinySummary;
  final ScrutinySmartDetailsDto? scrutinyDetails;

  int get totalZfsErrors => zfsReadErrors + zfsWriteErrors + zfsChecksumErrors;
  bool get hasZfsErrors => totalZfsErrors > 0;
  bool get hasAlerts => matchedAlertMessages.isNotEmpty;
  bool get hasScrutinyTelemetry => scrutinySummary != null;

  String shortBadgeLabel({required bool isZh}) {
    if (isFaultedOrUnavailable) {
      return isZh ? '盘位故障' : 'Faulted';
    }
    if (hasSmartAlert) {
      return isZh ? 'SMART 告警' : 'SMART Alert';
    }
    if (isThermalCritical) {
      return isZh ? '高温过载' : 'Overheat';
    }
    if (hasAlerts && tier == DiskNativeHealthTier.critical) {
      return isZh ? '硬件告警' : 'Drive Alert';
    }
    if (hasZfsErrors) {
      return isZh ? '校验异常' : 'I/O Errors';
    }
    if (hasAlerts) {
      return isZh ? '系统关注' : 'Alert';
    }
    if (isThermalWarm) {
      return isZh ? '温度偏高' : 'Warm';
    }
    return isZh ? '原生健康' : 'Healthy';
  }

  String headline({required bool isZh}) {
    return switch (tier) {
      DiskNativeHealthTier.critical => isZh
          ? '检测到严重磁盘异常（建议尽快核查并备份）'
          : 'Critical drive anomaly detected — inspect and back up promptly',
      DiskNativeHealthTier.attention => isZh
          ? '存在需关注的硬盘遥测信号'
          : 'Drive telemetry requires attention',
      DiskNativeHealthTier.healthy => isZh
          ? '原生健康遥测正常（无 ZFS 错误、过温或 SMART 系统告警）'
          : 'Native health telemetry normal (no ZFS errors, overheat, or SMART alerts)',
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
      final clean = msg.trim();
      if (clean.isNotEmpty && !messages.contains(clean)) {
        messages.add(clean);
      }
    }
    var hasSmartAlert = false;
    var hasCriticalAlert = false;
    for (final alert in matchedAlerts) {
      final msg = alert.formatted.trim().isNotEmpty
          ? alert.formatted.trim()
          : alert.klass;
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

    final temp = disk?.temperatureCelsius;
    final isThermalCritical = temp != null && temp >= criticalTempThresholdC;
    final isThermalWarm =
        temp != null && temp >= warmTempThresholdC && !isThermalCritical;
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
      temperatureCelsius: temp,
      scrutinySummary: scrutinySummary,
      scrutinyDetails: scrutinyDetails,
    );
  }

  /// Correlates active (non-dismissed) TrueNAS alerts targeting [deviceName]
  /// or [serial] without false substring matches (e.g. `sda` vs `sdaa`).
  List<AlertDto> correlateAlertsForDrive({
    required String deviceName,
    String serial = '',
    required List<AlertDto> activeAlerts,
  }) {
    final cleanDev = deviceName.trim();
    final cleanSerial = serial.trim();
    final devPattern = cleanDev.isNotEmpty
        ? RegExp(
            '(^|[^a-zA-Z0-9_])${RegExp.escape(cleanDev)}([^a-zA-Z0-9_]|\$)',
            caseSensitive: false,
          )
        : null;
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
      final matchesDev = devPattern?.hasMatch(hay) ?? false;
      final matchesSerial = serialPattern?.hasMatch(hay) ?? false;
      if (matchesDev || matchesSerial) {
        out.add(alert);
      }
    }
    return out;
  }
}
