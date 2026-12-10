import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';

/// Isolated high-frequency telemetry notifier for 5s / 15s live System Pulse
/// updates (CPU sparkline, RAM/ZFS ARC, NIC throughput).
///
/// Keeping pulse notifications separate from `DashboardViewModel` prevents
/// periodic 5-second telemetry ticks from rebuilding all 6 tabs of the
/// navigation shell and heavy secondary views.
class PulseMetricsViewModel extends ChangeNotifier {
  SystemMetricsPulseDto? _pulse;
  DateTime? _lastUpdatedAt;
  bool _disposed = false;

  SystemMetricsPulseDto? get pulse => _pulse;
  DateTime? get lastUpdatedAt => _lastUpdatedAt;

  void updatePulse(
    SystemMetricsPulseDto? nextPulse, {
    DateTime? updatedAt,
  }) {
    if (_disposed) return;
    _pulse = nextPulse;
    _lastUpdatedAt = updatedAt ?? DateTime.now();
    notifyListeners();
  }

  void clear() {
    if (_disposed) return;
    if (_pulse == null && _lastUpdatedAt == null) return;
    _pulse = null;
    _lastUpdatedAt = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
