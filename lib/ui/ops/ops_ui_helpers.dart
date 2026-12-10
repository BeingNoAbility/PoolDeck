import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:provider/provider.dart';

/// Shows [DryRunPreviewDialog] for [plan], executes [action] on confirmation,
/// and surfaces a clean SnackBar result on success or error.
Future<bool> confirmAndRunOpsAction(
  BuildContext context, {
  required ExecutionPlan plan,
  required Future<void> Function() action,
  required String successMessage,
  String? confirmationTextTarget,
  bool requireDestructiveAck = true,
}) async {
  final prefs = context.read<AppPreferencesViewModel>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => DryRunPreviewDialog(
      plan: plan,
      initiallyExpanded: prefs.showTechnicalDetails,
      confirmationTextTarget: confirmationTextTarget,
      requireDestructiveAck: requireDestructiveAck,
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  try {
    await action();
    if (!context.mounted) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(successMessage),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return true;
  } catch (e) {
    if (!context.mounted) return false;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isZh ? '操作未完成：$e' : 'Operation failed: $e',
        ),
        backgroundColor: Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
    return false;
  }
}

/// Compact read-only notice banner shown inside ops panels when connected via
/// Read-Only Inspection Mode or a TrueNAS server read-only role.
class OpsReadOnlyNoticeBanner extends StatelessWidget {
  const OpsReadOnlyNoticeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
              isZh
                  ? '当前处于只读模式：可完整巡检所有 TrueNAS 系统配置，保存与测试写入按钮已锁定保护。'
                  : 'Read-Only Mode active: you can inspect all TrueNAS settings safely; write & test actions are locked.',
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
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
