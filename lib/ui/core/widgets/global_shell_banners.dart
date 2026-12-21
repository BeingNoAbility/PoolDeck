import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Persistent top-of-shell banner stack shared by BOTH [DesktopShell] and
/// [MobileShell]:
/// 1. [SessionConnectionStatusBanner] (reconnecting / offline status)
/// 2. Global 60-second **Network Anti-Lockout Countdown Banner** hoisted out of
///    `NetworkOpsView` so switching to Overview/Storage/Apps NEVER hides the
///    check-in countdown or Keep/Rollback controls!
class GlobalShellBanners extends StatelessWidget {
  const GlobalShellBanners({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SessionConnectionStatusBanner(),
        _GlobalNetworkAntiLockoutBanner(compact: compact),
      ],
    );
  }
}

class _GlobalNetworkAntiLockoutBanner extends StatelessWidget {
  const _GlobalNetworkAntiLockoutBanner({required this.compact});

  final bool compact;

  Future<void> _keepChanges(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
  ) async {
    final ok = await vm.checkinNetworkChanges();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (AppLocalizations.of(context).bnrNetworkChangesPermanentlySaved)
              : (AppLocalizations.of(context).bnrCheckInFailed((vm.lastActionError).toString())),
        ),
        backgroundColor: ok ? null : Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _rollback(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
  ) async {
    final ok = await vm.rollbackNetworkChanges();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (AppLocalizations.of(context).bnrRolledBackToPreviousNetwork)
              : (AppLocalizations.of(context).bnrRollbackFailed((vm.lastActionError).toString())),
        ),
        backgroundColor: ok ? null : Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final netVm = Provider.of<NetworkAndAutomationViewModel?>(context);
    if (netVm == null) return const SizedBox.shrink();
    final countdown = netVm.checkinCountdownSeconds;
    final waitingCheckin =
        netVm.pendingState.isWaitingCheckin || countdown != null;
    if (!waitingCheckin) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final canRollback = policy.canWrite(const ['interface.rollback']);
    final canCheckin = policy.canWrite(const ['interface.checkin']);
    final secs = (countdown ?? 60).clamp(0, 60);
    final progress = (secs / 60.0).clamp(0.0, 1.0);
    final isUrgent = secs <= 15;
    final accent = isUrgent ? colors.critical : colors.attention;
    final bg = isUrgent ? colors.criticalContainer : colors.attentionContainer;

    return Material(
      key: const Key('network_checkin_banner'),
      color: bg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 20,
              vertical: compact ? 8 : 9,
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isUrgent
                          ? Icons.timer_off_outlined
                          : Icons.shield_outlined,
                      size: 18,
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        AppLocalizations.of(context).bnrNetworkAntiLockoutTestS((secs).toString()),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton(
                      key: const Key('network_rollback_now_btn'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: accent,
                        side: (netVm.isBusy || !canRollback)
                            ? null
                            : BorderSide(color: accent.withValues(alpha: 0.55)),
                      ),
                      onPressed: netVm.isBusy || !canRollback
                          ? null
                          : () => _rollback(context, netVm),
                      child: Text(AppLocalizations.of(context).bnrRollback),
                    ),
                    FilledButton(
                      key: const Key('network_checkin_btn'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: isUrgent
                            ? colors.criticalFill
                            : colors.attentionFill,
                        foregroundColor: isUrgent
                            ? colors.onCriticalFill
                            : colors.onAttentionFill,
                      ),
                      onPressed: netVm.isBusy || !canCheckin
                          ? null
                          : () => _keepChanges(context, netVm),
                      child: Text(AppLocalizations.of(context).bnrKeepChanges),
                    ),
                  ],
                ),
              ],
            ),
          ),
          LinearProgressIndicator(
            value: progress,
            minHeight: 3,
            backgroundColor: accent.withValues(alpha: 0.16),
            valueColor: AlwaysStoppedAnimation<Color>(accent),
          ),
        ],
      ),
    );
  }
}
