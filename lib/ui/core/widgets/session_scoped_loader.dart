import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';
import 'package:provider/provider.dart';

/// Declarative, idempotent session-aware data loader for views backed by a
/// [SessionScopedViewModel].
///
/// Observes [TickerMode.of] (so inactive `IndexedStack` tabs never dispatch
/// background RPCs), [ConnectionViewModel.isConnected] (defaulting to `true`
/// in isolated widget tests without a `ConnectionViewModel` provider), and
/// `vm.sessionGeneration`, scheduling [onLoad] once per session generation via
/// `addPostFrameCallback` with zero `setState` calls (strictly AG-22 safe).
class SessionScopedLoader<T extends SessionScopedViewModel>
    extends StatefulWidget {
  const SessionScopedLoader({
    super.key,
    required this.onLoad,
    required this.child,
    this.isEnabled = true,
    this.shouldLoad,
  });

  final void Function(BuildContext context, T vm) onLoad;
  final bool Function(T vm)? shouldLoad;
  final bool isEnabled;
  final Widget child;

  @override
  State<SessionScopedLoader<T>> createState() => _SessionScopedLoaderState<T>();
}

class _SessionScopedLoaderState<T extends SessionScopedViewModel>
    extends State<SessionScopedLoader<T>> {
  T? _lastVm;
  int? _lastTriggeredGen;
  bool _wasEnabled = false;

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<T?>(context);
    final connected =
        Provider.of<ConnectionViewModel?>(context)?.isConnected ?? true;
    final visible = TickerMode.valuesOf(context).enabled;
    final enabled = widget.isEnabled;

    if (!enabled) {
      _wasEnabled = false;
      return widget.child;
    }

    final becameEnabled = !_wasEnabled;
    if (vm != null && visible && connected) {
      final gen = vm.sessionGeneration;
      final vmOrGenChanged = _lastVm != vm || _lastTriggeredGen != gen;
      if ((vmOrGenChanged || becameEnabled) &&
          (widget.shouldLoad?.call(vm) ?? true)) {
        _lastVm = vm;
        _lastTriggeredGen = gen;
        _wasEnabled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final currentVm = Provider.of<T?>(context, listen: false);
          if (!identical(currentVm, vm) || vm.sessionGeneration != gen) {
            return;
          }
          final stillConnected =
              Provider.of<ConnectionViewModel?>(context, listen: false)
                      ?.isConnected ??
                  true;
          if (!widget.isEnabled ||
              !TickerMode.valuesOf(context).enabled ||
              !stillConnected) {
            if (_lastTriggeredGen == gen) {
              _lastTriggeredGen = null;
              _wasEnabled = false;
            }
            return;
          }
          widget.onLoad(context, vm);
        });
      }
    }

    return widget.child;
  }
}
