import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:provider/provider.dart';

/// Shared two-segment switcher (`Simple` / `Pro`) replacing the old opaque
/// "Technical Details" toggle across Desktop sidebar, Settings, and Mobile.
class WorkspaceModeSwitcher extends StatelessWidget {
  const WorkspaceModeSwitcher({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final prefs = context.watch<AppPreferencesViewModel>();
    final theme = Theme.of(context);

    return SegmentedButton<WorkspaceMode>(
      key: const Key('workspace_mode_switcher'),
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 12,
          vertical: compact ? 6 : 8,
        ),
        textStyle: (compact
                ? theme.textTheme.labelSmall
                : theme.textTheme.labelMedium)
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      segments: [
        ButtonSegment<WorkspaceMode>(
          value: WorkspaceMode.simple,
          icon: Icon(Icons.auto_awesome_outlined, size: compact ? 14 : 16),
          label: Text(
            isZh ? '简洁模式' : 'Simple',
            key: const Key('workspace_mode_simple'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ButtonSegment<WorkspaceMode>(
          value: WorkspaceMode.pro,
          icon: Icon(Icons.tune_rounded, size: compact ? 14 : 16),
          label: Text(
            isZh ? '专业模式' : 'Pro',
            key: const Key('workspace_mode_pro'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      selected: {prefs.workspaceMode},
      onSelectionChanged: (s) => prefs.setWorkspaceMode(s.first),
    );
  }
}

/// Static, contextual, dismissible 1-line footer signpost guiding Simple-Mode
/// users to Pro Mode when they need advanced TrueNAS capabilities.
///
/// Intentionally static (never auto-scrolling / marquee) to keep the workspace
/// calm, readable, and free from visual distraction.
class ProModeSignpostBanner extends StatelessWidget {
  const ProModeSignpostBanner({
    super.key,
    required this.signpostId,
    required this.messageZh,
    required this.messageEn,
    this.margin = const EdgeInsets.only(top: 16),
  });

  final String signpostId;
  final String messageZh;
  final String messageEn;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<AppPreferencesViewModel>();
    if (prefs.isProMode || prefs.isSignpostDismissed(signpostId)) {
      return const SizedBox.shrink();
    }

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Container(
      key: Key('pro_signpost_$signpostId'),
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.tips_and_updates_outlined,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isZh ? messageZh : messageEn,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: Key('pro_signpost_switch_$signpostId'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: () => prefs.setWorkspaceMode(WorkspaceMode.pro),
            child: Text(
              isZh ? '切到专业模式' : 'Switch to Pro',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
          IconButton(
            key: Key('pro_signpost_dismiss_$signpostId'),
            tooltip: isZh ? '不再提示' : 'Dismiss tip',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: () => prefs.dismissSignpost(signpostId),
            icon: Icon(
              Icons.close_rounded,
              size: 16,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Displayed at the top of a Pro-only route when opened via deep link (e.g.,
/// from a Security Audit jump or Command Palette) while in Simple Mode.
class ProRouteAutoRevealBanner extends StatelessWidget {
  const ProRouteAutoRevealBanner({
    super.key,
    required this.featureTitleZh,
    required this.featureTitleEn,
  });

  final String featureTitleZh;
  final String featureTitleEn;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<AppPreferencesViewModel>();
    if (prefs.isProMode) return const SizedBox.shrink();

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Container(
      key: const Key('pro_route_auto_reveal_banner'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.protectedContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.protected.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.tune_rounded, size: 18, color: colors.protected),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isZh
                  ? '您正通过快捷入口查看专业配置「$featureTitleZh」（当前仍处于简洁模式）。'
                  : 'Viewing pro section "$featureTitleEn" via direct link while in Simple Mode.',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => prefs.setWorkspaceMode(WorkspaceMode.pro),
            child: Text(isZh ? '常驻专业模式' : 'Enable Pro Mode'),
          ),
        ],
      ),
    );
  }
}

/// Compact summary pill uniting Scheduled Scrub + SSD Auto-TRIM + Scheduled
/// S.M.A.R.T. Self-Tests into one plain-language "Storage Auto-Care" strip.
class StorageAutoCareChip extends StatelessWidget {
  const StorageAutoCareChip({
    super.key,
    required this.isHealthyAndConfigured,
    required this.summaryText,
    required this.actionLabel,
    required this.onTap,
    this.compact = false,
  });

  final bool isHealthyAndConfigured;
  final String summaryText;
  final String actionLabel;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final accent = isHealthyAndConfigured ? colors.healthy : colors.attention;
    final bg = isHealthyAndConfigured
        ? colors.healthyContainer.withValues(alpha: 0.55)
        : colors.attentionContainer.withValues(alpha: 0.65);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('storage_auto_care_chip'),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 10 : 12,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(
                isHealthyAndConfigured
                    ? Icons.health_and_safety_rounded
                    : Icons.auto_fix_high_rounded,
                size: 20,
                color: accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  summaryText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                actionLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 18, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}
