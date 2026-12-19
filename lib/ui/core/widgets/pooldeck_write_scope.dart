import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';

/// Locks an editable form subtree against pointer taps, focus traversal, text
/// input, and keyboard Enter submission while preserving parent scroll views.
///
/// Pass an explicit [locked] boolean or supply [requiredMethods] to bind
/// reactively to [SessionAccessPolicy.of].
class PoolDeckWriteScope extends StatelessWidget {
  const PoolDeckWriteScope({
    super.key,
    this.locked,
    this.requiredMethods = const [],
    this.dimWhenLocked = true,
    required this.child,
  });

  final bool? locked;
  final Iterable<String> requiredMethods;
  final bool dimWhenLocked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final effectiveLocked = locked ??
        SessionAccessPolicy.of(context)
            .evaluateWrite(requiredMethods: requiredMethods)
            .isLocked;
    if (!effectiveLocked) return child;

    Widget content = IgnorePointer(
      ignoring: true,
      child: ExcludeFocus(
        excluding: true,
        child: Semantics(
          enabled: false,
          child: child,
        ),
      ),
    );
    if (dimWhenLocked) {
      content = Opacity(
        opacity: 0.64,
        child: content,
      );
    }
    return content;
  }
}
