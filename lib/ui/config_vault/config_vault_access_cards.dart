import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_toolbar_icon_button.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

/// Topbar/AppBar badge reflecting the active [SessionAccessMode] and allowing
/// client-enforced Read-Only sessions to unlock or re-lock cleanly.
class ReadOnlyModePill extends StatelessWidget {
  const ReadOnlyModePill({
    super.key,
    this.compact = false,
    this.subtleWhenAdmin = false,
  });

  final bool compact;
  final bool subtleWhenAdmin;

  Future<void> _confirmToggle(
    BuildContext context,
    ConnectionViewModel conn,
  ) async {
    if (!conn.isReadOnlySession) {
      await conn.setClientReadOnly(true);
      return;
    }
    await UnlockFullAdminCoordinator.unlockWithConfirmationAndBiometrics(
      context,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final conn = context.watch<ConnectionViewModel>();
    final mode = conn.accessMode;
    final colors = context.semanticColors;
    final guardrailColor = colors.guardrail;

    if (mode == SessionAccessMode.fullAdmin) {
      if (compact) {
        return PoolDeckToolbarIconButton(
          key: const Key('lock_readonly_btn'),
          icon: Icons.shield_outlined,
          tooltip: l10n.readOnlyLockAction,
          ensureMobileTouchTarget: true,
          onPressed: () => _confirmToggle(context, conn),
        );
      }
      if (subtleWhenAdmin) {
        return PoolDeckToolbarIconButton(
          key: const Key('lock_readonly_btn'),
          icon: Icons.shield_outlined,
          tooltip: l10n.readOnlyLockAction,
          onPressed: () => _confirmToggle(context, conn),
        );
      }
      return SizedBox(
        height: 34,
        child: OutlinedButton.icon(
          key: const Key('lock_readonly_btn'),
          onPressed: () => _confirmToggle(context, conn),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(color: colors.cardBorder),
          ),
          icon: const Icon(Icons.shield_outlined, size: 15),
          label: Text(
            l10n.readOnlyLockAction,
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
      );
    }

    final isServerRo = mode == SessionAccessMode.serverReadOnly;
    final isServerDowngraded = conn.isServerDowngradedReadOnly;
    final pillTooltip = isServerRo
        ? l10n.readOnlyBadgeServer
        : (isServerDowngraded
            ? l10n.readOnlyDowngradedUnlockTooltip
            : l10n.readOnlyBadgeClient);
    if (compact) {
      return PoolDeckToolbarIconButton(
        key: const Key('readonly_status_pill'),
        icon: Icons.lock_rounded,
        tooltip: pillTooltip,
        active: true,
        activeColor: guardrailColor,
        activeBackgroundColor: colors.guardrailContainer,
        ensureMobileTouchTarget: true,
        onPressed: isServerRo ? null : () => _confirmToggle(context, conn),
      );
    }
    final badgeText =
        isServerRo ? l10n.readOnlyBadgeServer : l10n.readOnlyBadgeClient;

    return Tooltip(
      message: pillTooltip,
      child: SizedBox(
        height: 34,
        child: OutlinedButton.icon(
          key: const Key('readonly_status_pill'),
          onPressed: isServerRo ? null : () => _confirmToggle(context, conn),
          style: OutlinedButton.styleFrom(
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: colors.guardrailContainer,
            disabledBackgroundColor: colors.guardrailContainer,
            foregroundColor: guardrailColor,
            disabledForegroundColor: guardrailColor,
            side: BorderSide(color: guardrailColor.withValues(alpha: 0.38)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: Icon(
            Icons.lock_outline_rounded,
            size: 15,
            color: guardrailColor,
          ),
          label: Text(
            badgeText,
            style: TextStyle(
              color: guardrailColor,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}

