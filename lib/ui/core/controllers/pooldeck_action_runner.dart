import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_detached_job_tracker.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/global_activity_center_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:provider/provider.dart';

export 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
export 'package:pooldeck/ui/core/widgets/pooldeck_status_banners.dart';

/// Risk-graded execution policy for TrueNAS JSON-RPC operations:
/// - [low]: Reversible/safe actions execute directly without a blocking dialog
///   (unless `alwaysPreviewLowRiskRpc` is enabled) and display a SnackBar with
///   a "View RPC" audit trigger in Pro Mode.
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
///    and background-capable streaming TrueNAS `@job` modals [runJob];
/// 5. Session-scoped detached multi-step workflow tracking cancelled on
///    disconnect, server switch, read-only transition, or disposal;
/// 6. Safe root-navigator, responsive-width, non-sticky SnackBar feedback.
class PoolDeckActionRunner {
  PoolDeckActionRunner({Set<String>? inFlightStore})
      : _inFlight = inFlightStore ?? <String>{} {
    _detachedTracker = PoolDeckDetachedJobTracker(inFlightStore: _inFlight);
  }

  final Set<String> _inFlight;
  late final PoolDeckDetachedJobTracker _detachedTracker;

  static const Duration _defaultToastDuration = Duration(seconds: 4);
  static const Duration _backgroundJobToastDuration = Duration(seconds: 5);

  /// Resolves the app-scoped [PoolDeckActionRunner] from [Provider], falling
  /// back to an ephemeral instance in isolated widget tests without [PoolDeckApp].
  static PoolDeckActionRunner of(BuildContext context) {
    return Provider.of<PoolDeckActionRunner?>(context, listen: false) ??
        PoolDeckActionRunner();
  }

  /// Active in-flight deduplication keys (exposed read-only for unit tests).
  Set<String> get inFlightKeys => Set<String>.unmodifiable(_inFlight);

  /// Active detached multi-step background workflows (exposed for unit tests).
  int get detachedJobCount => _detachedTracker.activeCount;

  /// Immediately cancels all detached multi-step background workflows and
  /// advances the session epoch so stale Server A steps or completion toasts
  /// can never leak across disconnect, server switch, or read-only lock.
  void cancelAllDetachedJobs() => _detachedTracker.cancelAll();

  /// Releases all detached background streams when [PoolDeckApp] disposes.
  void dispose() => cancelAllDetachedJobs();

  static double? _resolveSnackBarWidth(double? screenWidth) =>
      (screenWidth != null && screenWidth >= 720.0) ? 520.0 : null;

  /// Displays a floating, auto-dismissing (`persist: false`) 5-second Toast
  /// with a root-navigator `[View Background Jobs]` action opening Activity
  /// Center directly on the Background Jobs tab (`initialTab: 1`).
  void showBackgroundJobSnackBar({
    required ScaffoldMessengerState? messenger,
    required NavigatorState rootNav,
    required AppLocalizations l10n,
    required String message,
    double? screenWidth,
  }) {
    if (messenger == null || !messenger.mounted || message.isEmpty) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          width: _resolveSnackBarWidth(screenWidth),
          duration: _backgroundJobToastDuration,
          persist: false,
          showCloseIcon: true,
          action: SnackBarAction(
            label: l10n.jobProgressViewBackgroundJobs,
            onPressed: () {
              if (!rootNav.mounted) return;
              unawaited(
                GlobalActivityCenterSheet.show(rootNav.context, initialTab: 1),
              );
            },
          ),
        ),
      );
  }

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
    final screenWidth = MediaQuery.maybeSizeOf(context)?.width;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(decision.localizedBannerMessage(l10n)),
          behavior: SnackBarBehavior.floating,
          width: _resolveSnackBarWidth(screenWidth),
          duration: _defaultToastDuration,
          showCloseIcon: true,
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
    final prefs = Provider.of<AppPreferencesViewModel?>(context, listen: false);
    final canShowRpcAudit = showAuditAction && (prefs?.isProMode == true);
    final rootNav = Navigator.of(context, rootNavigator: true);
    final screenWidth = MediaQuery.maybeSizeOf(rootNav.context)?.width ??
        MediaQuery.maybeSizeOf(context)?.width;
    final l10n = AppLocalizations.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          width: _resolveSnackBarWidth(screenWidth),
          duration: _defaultToastDuration,
          persist: false,
          showCloseIcon: true,
          action: canShowRpcAudit
              ? SnackBarAction(
                  label: l10n.opsViewRpc,
                  onPressed: () {
                    if (!rootNav.mounted) return;
                    showDialog<void>(
                      context: rootNav.context,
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
    final scheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.maybeSizeOf(context)?.width;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            l10n.opsOperationFailed(l10n.formatUserError(error)),
            style: TextStyle(color: scheme.onError),
          ),
          backgroundColor: scheme.error,
          closeIconColor: scheme.onError,
          behavior: SnackBarBehavior.floating,
          width: _resolveSnackBarWidth(screenWidth),
          duration: _defaultToastDuration,
          showCloseIcon: true,
        ),
      );
  }

  void _notifyDetachedOutcome({
    required int epochAtStart,
    required NavigatorState rootNav,
    required ScaffoldMessengerState? messenger,
    required String title,
    required String? successMessage,
    required double? screenWidth,
    TrueNasJobProgress? lastProgress,
    Object? streamError,
  }) {
    if (_detachedTracker.sessionEpoch != epochAtStart || !rootNav.mounted) {
      return;
    }
    final activeMessenger = (messenger != null && messenger.mounted)
        ? messenger
        : ScaffoldMessenger.maybeOf(rootNav.context);
    if (activeMessenger == null || !activeMessenger.mounted) return;
    final l10n = AppLocalizations.of(rootNav.context);
    final isFailed = streamError != null || lastProgress?.isFailed == true;
    if (isFailed) {
      final scheme = Theme.of(rootNav.context).colorScheme;
      final detail = streamError != null
          ? l10n.formatUserError(streamError)
          : (lastProgress?.error?.trim().isNotEmpty == true
              ? l10n.formatUserError(lastProgress!.error!.trim())
              : l10n.jobProgressFailedGenericDetail);
      activeMessenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              l10n.opsOperationFailed(detail),
              style: TextStyle(color: scheme.onError),
            ),
            backgroundColor: scheme.error,
            closeIconColor: scheme.onError,
            behavior: SnackBarBehavior.floating,
            width: _resolveSnackBarWidth(screenWidth),
            duration: _defaultToastDuration,
            persist: false,
            showCloseIcon: true,
            action: SnackBarAction(
              label: l10n.jobProgressViewBackgroundJobs,
              textColor: scheme.onError,
              onPressed: () {
                if (!rootNav.mounted) return;
                unawaited(
                  GlobalActivityCenterSheet.show(rootNav.context, initialTab: 1),
                );
              },
            ),
          ),
        );
      return;
    }
    if (lastProgress?.isSuccess == true) {
      final msg = (successMessage != null && successMessage.isNotEmpty)
          ? successMessage
          : l10n.jobBackgroundCompletedToast(title);
      activeMessenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            behavior: SnackBarBehavior.floating,
            width: _resolveSnackBarWidth(screenWidth),
            duration: _defaultToastDuration,
            showCloseIcon: true,
          ),
        );
      return;
    }
    showBackgroundJobSnackBar(
      messenger: activeMessenger,
      rootNav: rootNav,
      l10n: l10n,
      screenWidth: screenWidth,
      message: l10n.jobBackgroundFinishedCheckToast(title),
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
  /// [JobProgressDialog] (with Run-in-Background escape) -> optional Toast.
  ///
  /// Set [detachStreamOnBackground] to `true` for client-orchestrated
  /// multi-step `async*` workflows so backgrounding the modal hands the live
  /// stream subscription to [_detachedTracker] and finishes remaining steps
  /// and post-success hooks safely.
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
    bool detachStreamOnBackground = false,
    Future<bool> Function()? beforeExecute,
    VoidCallback? onBackgrounded,
  }) async {
    if (_blockIfUnauthorized(context, plan, allowInReadOnly: allowInReadOnly)) {
      return false;
    }
    final opKey = _resolveDedupeKey(plan, dedupeKey, confirmationTextTarget);
    if (!_inFlight.add(opKey)) return false;

    var keepInFlightAfterReturn = false;
    DetachableJobBridge? bridge;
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

      final rootNav = Navigator.of(context, rootNavigator: true);
      final messenger = ScaffoldMessenger.maybeOf(context);
      final screenWidth = MediaQuery.maybeSizeOf(context)?.width;
      final l10n = AppLocalizations.of(context);
      final planTitle = l10n.resolvePlan(plan).title;
      final epochAtStart = _detachedTracker.sessionEpoch;

      if (detachStreamOnBackground) {
        bridge = _detachedTracker.createBridge(
          opKey: opKey,
          startJob: startJob,
          onDetachedCompleted: (lastProgress, streamError) {
            _notifyDetachedOutcome(
              epochAtStart: epochAtStart,
              rootNav: rootNav,
              messenger: messenger,
              title: planTitle,
              successMessage: successMessage,
              screenWidth: screenWidth,
              lastProgress: lastProgress,
              streamError: streamError,
            );
          },
        );
      }

      final outcome = await _showGuardedDialog<JobDialogOutcome>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => JobProgressDialog(
          title: AppLocalizations.of(dialogCtx).resolvePlan(plan).title,
          startJob: bridge != null ? bridge.attach : startJob,
        ),
      );

      if (outcome == JobDialogOutcome.backgrounded) {
        onBackgrounded?.call();
        showBackgroundJobSnackBar(
          messenger: messenger,
          rootNav: rootNav,
          l10n: l10n,
          screenWidth: screenWidth,
          message: l10n.jobMovedToBackgroundToast(planTitle),
        );
        if (bridge != null) {
          keepInFlightAfterReturn = _detachedTracker.adoptIfRunning(
            bridge: bridge,
            epochAtStart: epochAtStart,
          );
        }
        return false;
      }

      if (outcome == JobDialogOutcome.completedSuccess && context.mounted) {
        _showSuccessSnackBar(
          context,
          plan: plan,
          message: successMessage,
          showAuditAction: false,
        );
      }
      return outcome == JobDialogOutcome.completedSuccess;
    } finally {
      if (!keepInFlightAfterReturn) {
        bridge?.dispose();
        _inFlight.remove(opKey);
      }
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
