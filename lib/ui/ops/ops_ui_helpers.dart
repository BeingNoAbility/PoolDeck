import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Risk-graded execution policy for TrueNAS JSON-RPC operations:
/// - [low]: Reversible/safe actions execute directly without a blocking dialog
///   (unless `alwaysPreviewLowRiskRpc` is enabled) and display a SnackBar with
///   a "View RPC" audit trigger.
/// - [medium]: Configuration writes show a single Dry-Run dialog with raw JSON
///   collapsed by default (1-click expandable).
/// - [high]: Destructive/irreversible actions show a single red Dry-Run dialog
///   with danger acknowledgment or exact target-name confirmation.
enum OperationRiskTier {
  low,
  medium,
  high,
}

/// Risk-graded unified operation runner.
Future<bool> runPoolDeckOperation(
  BuildContext context, {
  required ExecutionPlan plan,
  required Future<void> Function() action,
  required String successMessage,
  OperationRiskTier? riskTier,
  String? confirmationTextTarget,
  bool requireDestructiveAck = true,
  Widget? extraOptions,
}) async {
  final prefs = Provider.of<AppPreferencesViewModel?>(context, listen: false);
  final resolvedTier = riskTier ??
      ((plan.hasDestructiveSteps ||
              (confirmationTextTarget?.trim().isNotEmpty ?? false))
          ? OperationRiskTier.high
          : OperationRiskTier.medium);

  final bypassDryRun = resolvedTier == OperationRiskTier.low &&
      !(prefs?.alwaysPreviewLowRiskRpc ?? false);

  if (!bypassDryRun) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: false,
        confirmationTextTarget: confirmationTextTarget,
        requireDestructiveAck: requireDestructiveAck,
        extraOptions: extraOptions,
      ),
    );
    if (confirmed != true || !context.mounted) return false;
  }

  try {
    await action();
    if (!context.mounted) return true;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(successMessage),
        behavior: SnackBarBehavior.floating,
        action: bypassDryRun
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
    return true;
  } catch (e) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context).opsOperationFailed((e).toString()),
        ),
        backgroundColor: Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
    return false;
  }
}

/// Shows [DryRunPreviewDialog] (or runs directly when [riskTier] is
/// [OperationRiskTier.low]) for [plan], executes [action], and surfaces a clean
/// SnackBar result on success or error.
Future<bool> confirmAndRunOpsAction(
  BuildContext context, {
  required ExecutionPlan plan,
  required Future<void> Function() action,
  required String successMessage,
  OperationRiskTier? riskTier,
  String? confirmationTextTarget,
  bool requireDestructiveAck = true,
  Widget? extraOptions,
}) =>
    runPoolDeckOperation(
      context,
      plan: plan,
      action: action,
      successMessage: successMessage,
      riskTier: riskTier,
      confirmationTextTarget: confirmationTextTarget,
      requireDestructiveAck: requireDestructiveAck,
      extraOptions: extraOptions,
    );

/// Compact read-only notice banner shown inside ops panels when connected via
/// Read-Only Inspection Mode or a TrueNAS server read-only role.
class OpsReadOnlyNoticeBanner extends StatelessWidget {
  const OpsReadOnlyNoticeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.visibility_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              AppLocalizations.of(context).opsReadOnlyModeActiveYou,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact rounded status pill used on collapsible headers & status cards.
class SoftBadgePill extends StatelessWidget {
  const SoftBadgePill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
