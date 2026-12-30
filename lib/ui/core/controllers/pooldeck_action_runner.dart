import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:provider/provider.dart';

export 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
export 'package:pooldeck/ui/core/widgets/pooldeck_status_banners.dart';

/// Risk-graded execution policy for TrueNAS JSON-RPC operations:
/// - [low]: Reversible/safe actions execute directly without a blocking dialog
///   (unless `alwaysPreviewLowRiskRpc` is enabled) and display a SnackBar with
///   a "View RPC" audit trigger.
/// - [medium]: Configuration writes show a single Dry-Run dialog with raw JSON
///   collapsed in Simple Mode and expanded in Pro Mode.
/// - [high]: Destructive/irreversible actions show a single red Dry-Run dialog
///   with danger acknowledgment or exact target-name confirmation.
enum OperationRiskTier {
  low,
  medium,
  high,
}

/// Checks whether the active TrueNAS session is read-only (client inspection
/// lock OR server `READONLY_ADMIN` downgrade).
///
/// Set [listen] to `false` when invoking from button callbacks outside `build()`.
bool isPoolDeckReadOnly(BuildContext context, {bool listen = true}) =>
    SessionAccessPolicy.of(context, listen: listen).isReadOnlySession;

/// Single strongly-typed interactive operation execution pipeline for PoolDeck.
///
/// Enforces every interactive safety invariant in one scoped instance:
/// 1. Pre-flight read-only guard BEFORE opening Dry-Run confirmation;
/// 2. Instance-scoped single-flight deduplication (zero global mutable state);
/// 3. Risk-graded Dry-Run confirmation honoring `prefs.isProMode` and
///    `prefs.alwaysPreviewLowRiskRpc`;
/// 4. Strongly-typed return values [run<T>], void/bool mutations [runAction],
///    and streaming TrueNAS `@job` modals [runJob];
/// 5. Safe `context.mounted` / `ScaffoldMessenger.maybeOf` error & audit
///    SnackBar handling immune to `--obfuscate`.
class PoolDeckActionRunner {
  PoolDeckActionRunner({Set<String>? inFlightStore})
      : _inFlight = inFlightStore ?? <String>{};

  final Set<String> _inFlight;

  /// Resolves the app-scoped [PoolDeckActionRunner] from [Provider], falling
  /// back to an ephemeral instance in isolated widget tests without [PoolDeckApp].
  static PoolDeckActionRunner of(BuildContext context) {
    return Provider.of<PoolDeckActionRunner?>(context, listen: false) ??
        PoolDeckActionRunner();
  }

  /// Active in-flight deduplication keys (exposed read-only for unit tests).
  Set<String> get inFlightKeys => Set<String>.unmodifiable(_inFlight);

  /// Presents a dialog guarded against abnormal [Navigator] teardown (where
  /// Flutter disposes the dialog widget tree without completing `showDialog`'s
  /// `Future`). Races `dialogFuture` against a post-microtask disposal
  /// completer so normal `Navigator.pop(result)` values ALWAYS win without
  /// truncation, while abnormal unmounts still resolve cleanly to `null` and
  /// call `dialogFuture.ignore()` so `_inFlight` can never deadlock.
  Future<T?> _showGuardedDialog<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
  }) async {
    final disposedCompleter = Completer<T?>();
    var dialogSettled = false;

    final dialogFuture = showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (dialogCtx) => _DialogLifecycleGuard(
        onDisposed: () {
          scheduleMicrotask(() {
            scheduleMicrotask(() {
              if (!dialogSettled && !disposedCompleter.isCompleted) {
                disposedCompleter.complete(null);
              }
            });
          });
        },
        child: Builder(builder: builder),
      ),
    );

    final trackedDialog = dialogFuture.then<T?>(
      (value) {
        dialogSettled = true;
        return value;
      },
      onError: (Object error, StackTrace stackTrace) {
        dialogSettled = true;
        Error.throwWithStackTrace(error, stackTrace);
      },
    );

    final result = await Future.any<T?>([
      trackedDialog,
      disposedCompleter.future,
    ]);
    if (!dialogSettled) {
      trackedDialog.ignore();
      dialogFuture.ignore();
    }
    return result;
  }

  String _resolveDedupeKey(
    ExecutionPlan plan,
    String? dedupeKey,
    String? confirmationTextTarget,
  ) {
    if (dedupeKey != null && dedupeKey.isNotEmpty) return dedupeKey;
    final stepsSig = plan.steps
        .map((s) => '${s.rpcMethod}:${s.rpcParamsPreview}')
        .join(';');
    final titleSig =
        plan.titleMessage.key?.toString() ?? plan.titleMessage.literalText ?? '';
    return '$titleSig|$stepsSig|${confirmationTextTarget ?? ''}';
  }

  bool _blockIfUnauthorized(
    BuildContext context,
    ExecutionPlan plan, {
    bool allowInReadOnly = false,
  }) {
    if (allowInReadOnly) return false;
    final decision = SessionAccessPolicy.of(context, listen: false)
        .evaluateWrite(requiredMethods: plan.steps.map((s) => s.rpcMethod));
    if (decision.isAllowed) return false;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(decision.localizedBannerMessage(l10n)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    return true;
  }

  Future<({bool confirmed, bool bypassDryRun})> _confirmPlan(
    BuildContext context, {
    required ExecutionPlan plan,
    OperationRiskTier? riskTier,
    String? confirmationTextTarget,
    bool requireDestructiveAck = true,
    Widget? extraOptions,
    bool? initiallyExpanded,
  }) async {
    final prefs = Provider.of<AppPreferencesViewModel?>(context, listen: false);
    final resolvedTier = riskTier ??
        ((plan.hasDestructiveSteps ||
                (confirmationTextTarget?.trim().isNotEmpty ?? false))
            ? OperationRiskTier.high
            : OperationRiskTier.medium);

    final bypassDryRun = resolvedTier == OperationRiskTier.low &&
        !(prefs?.alwaysPreviewLowRiskRpc ?? false);
    if (bypassDryRun) {
      return (confirmed: true, bypassDryRun: true);
    }

    final expanded = initiallyExpanded ?? (prefs?.isProMode ?? false);
    final confirmed = await _showGuardedDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: expanded,
        confirmationTextTarget: confirmationTextTarget,
        requireDestructiveAck: requireDestructiveAck,
        extraOptions: extraOptions,
      ),
    );
    return (
      confirmed: confirmed == true && context.mounted,
      bypassDryRun: false,
    );
  }

  void _showSuccessSnackBar(
    BuildContext context, {
    required ExecutionPlan plan,
    required String? message,
    required bool showAuditAction,
  }) {
    if (message == null || message.isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        action: showAuditAction
            ? SnackBarAction(
                label: AppLocalizations.of(context).opsViewRpc,
                onPressed: () {
                  if (!context.mounted) return;
                  showDialog<void>(
                    context: context,
                    builder: (_) => DryRunPreviewDialog(
                      plan: plan,
                      initiallyExpanded: true,
                      readOnlyPreview: true,
                    ),
                  );
                },
              )
            : null,
      ),
    );
  }

  void _showErrorSnackBar(BuildContext context, Object error) {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(l10n.opsOperationFailed(l10n.formatUserError(error))),
        backgroundColor: Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Executes a typed non-streaming operation returning [T?].
  ///
  /// Returns the non-null result on success, or `null` when blocked by
  /// read-only mode, deduplicated while in flight, cancelled in Dry-Run, or
  /// failed with an error (already surfaced via SnackBar).
  Future<T?> run<T>(
    BuildContext context, {
    required ExecutionPlan plan,
    required Future<T> Function() action,
    String Function(T result)? successMessageBuilder,
    String? successMessage,
    OperationRiskTier? riskTier,
    String? confirmationTextTarget,
    bool requireDestructiveAck = true,
    Widget? extraOptions,
    String? dedupeKey,
    bool? initiallyExpanded,
    bool allowInReadOnly = false,
    Future<bool> Function()? beforeExecute,
    void Function(Object error)? onError,
  }) async {
    if (_blockIfUnauthorized(context, plan, allowInReadOnly: allowInReadOnly)) {
      return null;
    }
    final opKey = _resolveDedupeKey(plan, dedupeKey, confirmationTextTarget);
    if (!_inFlight.add(opKey)) return null;
    try {
      final gate = await _confirmPlan(
        context,
        plan: plan,
        riskTier: riskTier,
        confirmationTextTarget: confirmationTextTarget,
        requireDestructiveAck: requireDestructiveAck,
        extraOptions: extraOptions,
        initiallyExpanded: initiallyExpanded,
      );
      if (!gate.confirmed || !context.mounted) return null;
      if (beforeExecute != null) {
        final okToProceed = await beforeExecute();
        if (!okToProceed || !context.mounted) return null;
      }
      if (_blockIfUnauthorized(
        context,
        plan,
        allowInReadOnly: allowInReadOnly,
      )) {
        return null;
      }

      try {
        final result = await action();
        if (context.mounted) {
          final msg = successMessageBuilder != null
              ? successMessageBuilder(result)
              : successMessage;
          _showSuccessSnackBar(
            context,
            plan: plan,
            message: msg,
            showAuditAction: gate.bypassDryRun,
          );
        }
        return result;
      } catch (e) {
        if (onError != null) {
          onError(e);
        } else if (context.mounted) {
          _showErrorSnackBar(context, e);
        }
        return null;
      }
    } finally {
      _inFlight.remove(opKey);
    }
  }

  /// Executes a write operation whose [ExecutionPlan] and [extraOptions] react
  /// to stateful checkboxes/inputs toggled inside the Dry-Run confirmation.
  Future<T?> runStateful<T>(
    BuildContext context, {
    required ExecutionPlan Function(
      BuildContext dialogCtx,
      StateSetter setDialogState,
    ) planBuilder,
    required Widget Function(
      BuildContext dialogCtx,
      StateSetter setDialogState,
    ) extraOptionsBuilder,
    required Future<T> Function() action,
    String Function(T result)? successMessageBuilder,
    String? successMessage,
    String? confirmationTextTarget,
    bool requireDestructiveAck = true,
    String? dedupeKey,
    bool? initiallyExpanded,
    bool allowInReadOnly = false,
    Future<bool> Function()? beforeExecute,
    void Function(Object error)? onError,
  }) async {
    final initialPlan = planBuilder(context, (_) {});
    if (_blockIfUnauthorized(
      context,
      initialPlan,
      allowInReadOnly: allowInReadOnly,
    )) {
      return null;
    }
    final opKey =
        _resolveDedupeKey(initialPlan, dedupeKey, confirmationTextTarget);
    if (!_inFlight.add(opKey)) return null;
    try {
      final prefs =
          Provider.of<AppPreferencesViewModel?>(context, listen: false);
      final expanded = initiallyExpanded ?? (prefs?.isProMode ?? false);
      var latestPlan = initialPlan;
      final confirmed = await _showGuardedDialog<bool>(
        context: context,
        builder: (_) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            latestPlan = planBuilder(dialogCtx, setDialogState);
            return DryRunPreviewDialog(
              plan: latestPlan,
              initiallyExpanded: expanded,
              confirmationTextTarget: confirmationTextTarget,
              requireDestructiveAck: requireDestructiveAck,
              extraOptions: extraOptionsBuilder(dialogCtx, setDialogState),
            );
          },
        ),
      );
      if (confirmed != true || !context.mounted) return null;
      if (_blockIfUnauthorized(
        context,
        latestPlan,
        allowInReadOnly: allowInReadOnly,
      )) {
        return null;
      }
      if (beforeExecute != null) {
        final okToProceed = await beforeExecute();
        if (!okToProceed || !context.mounted) return null;
      }
      try {
        final result = await action();
        if (context.mounted) {
          final msg = successMessageBuilder != null
              ? successMessageBuilder(result)
              : successMessage;
          _showSuccessSnackBar(
            context,
            plan: latestPlan,
            message: msg,
            showAuditAction: false,
          );
        }
        return result;
      } catch (e) {
        if (onError != null) {
          onError(e);
        } else if (context.mounted) {
          _showErrorSnackBar(context, e);
        }
        return null;
      }
    } finally {
      _inFlight.remove(opKey);
    }
  }

  /// Executes a typed [NasOperation<T>] directly, guaranteeing Dry-Run preview
  /// and wire execution come from the exact same command object.
  Future<T?> runOperation<T>(
    BuildContext context, {
    required NasOperation<T> operation,
    required Future<T> Function(NasOperation<T> op) execute,
    String Function(T result)? successMessageBuilder,
    String? successMessage,
    OperationRiskTier? riskTier,
    String? confirmationTextTarget,
    bool requireDestructiveAck = true,
    Widget? extraOptions,
    String? dedupeKey,
    bool? initiallyExpanded,
    bool allowInReadOnly = false,
  }) =>
      run<T>(
        context,
        plan: operation.toExecutionPlan(),
        action: () => execute(operation),
        successMessageBuilder: successMessageBuilder,
        successMessage: successMessage,
        riskTier: riskTier,
        confirmationTextTarget: confirmationTextTarget,
        requireDestructiveAck: requireDestructiveAck,
        extraOptions: extraOptions,
        dedupeKey: dedupeKey,
        initiallyExpanded: initiallyExpanded,
        allowInReadOnly: allowInReadOnly,
      );

  /// Executes a [NasOperation] whose return value is ignored, returning `true`
  /// on success and `false` on read-only block, cancellation, or error.
  Future<bool> runOperationAction<T>(
    BuildContext context, {
    required NasOperation<T> operation,
    required Future<T> Function(NasOperation<T> op) execute,
    String? successMessage,
    OperationRiskTier? riskTier,
    String? confirmationTextTarget,
    bool requireDestructiveAck = true,
    Widget? extraOptions,
    String? dedupeKey,
    bool? initiallyExpanded,
    bool allowInReadOnly = false,
  }) =>
      runAction(
        context,
        plan: operation.toExecutionPlan(),
        action: () => execute(operation),
        successMessage: successMessage,
        riskTier: riskTier,
        confirmationTextTarget: confirmationTextTarget,
        requireDestructiveAck: requireDestructiveAck,
        extraOptions: extraOptions,
        dedupeKey: dedupeKey,
        initiallyExpanded: initiallyExpanded,
        allowInReadOnly: allowInReadOnly,
      );

  /// Convenience wrapper over [run] for `Future<void>` operations returning
  /// `true` when executed cleanly and `false` otherwise.
  Future<bool> runAction(
    BuildContext context, {
    required ExecutionPlan plan,
    required Future<void> Function() action,
    String? successMessage,
    OperationRiskTier? riskTier,
    String? confirmationTextTarget,
    bool requireDestructiveAck = true,
    Widget? extraOptions,
    String? dedupeKey,
    bool? initiallyExpanded,
    bool allowInReadOnly = false,
    Future<bool> Function()? beforeExecute,
    void Function(Object error)? onError,
  }) async {
    final result = await run<bool>(
      context,
      plan: plan,
      action: () async {
        await action();
        return true;
      },
      successMessage: successMessage,
      riskTier: riskTier,
      confirmationTextTarget: confirmationTextTarget,
      requireDestructiveAck: requireDestructiveAck,
      extraOptions: extraOptions,
      dedupeKey: dedupeKey,
      initiallyExpanded: initiallyExpanded,
      allowInReadOnly: allowInReadOnly,
      beforeExecute: beforeExecute,
      onError: onError,
    );
    return result == true;
  }

  /// Executes a streaming TrueNAS `@job` operation:
  /// pre-flight read-only check -> Dry-Run confirmation -> lazy
  /// [JobProgressDialog] -> optional success SnackBar.
  Future<bool> runJob(
    BuildContext context, {
    required ExecutionPlan plan,
    required Stream<TrueNasJobProgress> Function() startJob,
    String? successMessage,
    OperationRiskTier? riskTier,
    String? confirmationTextTarget,
    bool requireDestructiveAck = true,
    Widget? extraOptions,
    String? dedupeKey,
    bool? initiallyExpanded,
    bool allowInReadOnly = false,
    Future<bool> Function()? beforeExecute,
  }) async {
    if (_blockIfUnauthorized(context, plan, allowInReadOnly: allowInReadOnly)) {
      return false;
    }
    final opKey = _resolveDedupeKey(plan, dedupeKey, confirmationTextTarget);
    if (!_inFlight.add(opKey)) return false;
    try {
      final gate = await _confirmPlan(
        context,
        plan: plan,
        riskTier: riskTier,
        confirmationTextTarget: confirmationTextTarget,
        requireDestructiveAck: requireDestructiveAck,
        extraOptions: extraOptions,
        initiallyExpanded: initiallyExpanded,
      );
      if (!gate.confirmed || !context.mounted) return false;
      if (beforeExecute != null) {
        final okToProceed = await beforeExecute();
        if (!okToProceed || !context.mounted) return false;
      }
      if (_blockIfUnauthorized(
        context,
        plan,
        allowInReadOnly: allowInReadOnly,
      )) {
        return false;
      }

      final ok = await _showGuardedDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => JobProgressDialog(
          title: AppLocalizations.of(dialogCtx).resolvePlan(plan).title,
          startJob: startJob,
        ),
      );
      if (ok == true && context.mounted) {
        _showSuccessSnackBar(
          context,
          plan: plan,
          message: successMessage,
          showAuditAction: false,
        );
      }
      return ok == true;
    } finally {
      _inFlight.remove(opKey);
    }
  }
}

class _DialogLifecycleGuard extends StatefulWidget {
  const _DialogLifecycleGuard({
    required this.onDisposed,
    required this.child,
  });

  final VoidCallback onDisposed;
  final Widget child;

  @override
  State<_DialogLifecycleGuard> createState() => _DialogLifecycleGuardState();
}

class _DialogLifecycleGuardState extends State<_DialogLifecycleGuard> {
  @override
  void dispose() {
    widget.onDisposed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
