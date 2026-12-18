import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

/// Isolated high-frequency telemetry notifier for 5s / 15s live System Pulse
/// updates (CPU sparkline, RAM/ZFS ARC, NIC throughput).
///
/// Keeping pulse notifications separate from `DashboardViewModel` prevents
/// periodic 5-second telemetry ticks from rebuilding all 6 tabs of the
/// navigation shell and heavy secondary views.
class PulseMetricsViewModel extends SessionScopedViewModel {
  SystemMetricsPulseDto? _pulse;
  DateTime? _lastUpdatedAt;

  SystemMetricsPulseDto? get pulse => _pulse;
  DateTime? get lastUpdatedAt => _lastUpdatedAt;

  void updatePulse(
    SystemMetricsPulseDto? nextPulse, {
    DateTime? updatedAt,
  }) {
    if (isDisposed) return;
    _pulse = nextPulse;
    _lastUpdatedAt = updatedAt ?? DateTime.now();
    safeNotifyListeners();
  }

  @override
  void onClearState() {
    _pulse = null;
    _lastUpdatedAt = null;
  }
}
