import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';

export 'package:pooldeck/ui/core/controllers/session_access_policy.dart'
    show UnlockFullAdminCoordinator;
export 'session_connection_status_banner.dart';

/// Interactive 0→1 3-step onboarding strip shown on fresh NAS instances until
/// the user creates a storage pool, adds a family SMB account, and creates a
/// first shared space.
class BeginnerOnboardingChecklistCard extends StatelessWidget {
  const BeginnerOnboardingChecklistCard({
    super.key,
    required this.hasPool,
    required this.hasFamilyMember,
    required this.hasSharedSpace,
    required this.isReadOnly,
    required this.hasUnusedDisks,
    required this.onCreatePool,
    required this.onAddMember,
    required this.onCreateSpace,
    this.onUnlockFullAdmin,
    this.onDismiss,
  });

  final bool hasPool;
  final bool hasFamilyMember;
  final bool hasSharedSpace;
  final bool isReadOnly;
  final bool hasUnusedDisks;
  final VoidCallback onCreatePool;
  final VoidCallback onAddMember;
  final VoidCallback onCreateSpace;
  final VoidCallback? onUnlockFullAdmin;
  final VoidCallback? onDismiss;

  Widget _buildStepTile(
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    required int number,
    required bool done,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback? onTap,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: done
            ? colors.healthyContainer.withValues(alpha: 0.45)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: done
              ? colors.healthy.withValues(alpha: 0.35)
              : colors.cardBorder,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor:
                done ? colors.healthyFill : theme.colorScheme.primaryContainer,
            child: done
                ? Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: colors.onHealthyFill,
                  )
                : Text(
                    '$number',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (!done) ...[
            const SizedBox(width: 8),
            FilledButton.tonal(
              key: Key('checklist_step_${number}_btn'),
              onPressed: onTap,
              child: Text(actionLabel),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReadOnlyUnlockBanner(
    BuildContext context,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.attentionContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.attention.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_open_rounded, size: 18, color: colors.attention),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  AppLocalizations.of(context).pdUiFreshNasDetectedCurrentlyIn,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.attention,
                  ),
                ),
              ),
            ],
          ),
          FilledButton.icon(
            key: const Key('checklist_unlock_full_admin_btn'),
            onPressed: onUnlockFullAdmin,
            icon: const Icon(Icons.admin_panel_settings_outlined, size: 16),
            label: Text(AppLocalizations.of(context).pdUiUnlockFullManagement),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final policy = SessionAccessPolicy.of(context);
    final canCreatePool = !isReadOnly &&
        hasUnusedDisks &&
        policy.canWrite(const ['pool.create']);
    final canAddMember =
        !isReadOnly && policy.canWrite(const ['user.create']);
    final canCreateSpace = !isReadOnly &&
        hasPool &&
        policy.canWrite(const ['pool.dataset.create', 'sharing.smb.create']);
    final doneCount =
        (hasPool ? 1 : 0) + (hasFamilyMember ? 1 : 0) + (hasSharedSpace ? 1 : 0);

    return PoolDeckHoverCard(
      key: const Key('beginner_onboarding_checklist'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquircleIconBadge(
                icon: Icons.auto_awesome_rounded,
                color: theme.colorScheme.primary,
                size: 36,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.pdUi3StepQuickSetupGuide,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      l10n.pdUi3CompletedFinishTheseSteps(doneCount.toString()),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onDismiss != null)
                TextButton(
                  key: const Key('checklist_dismiss_btn'),
                  onPressed: onDismiss,
                  child: Text(l10n.pdUiDismiss),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (isReadOnly && !hasPool && onUnlockFullAdmin != null) ...[
            _buildReadOnlyUnlockBanner(context, theme, colors),
            const SizedBox(height: 12),
          ],
          _buildStepTile(
            theme,
            colors,
            number: 1,
            done: hasPool,
            title: l10n.pdUiCreateAProtectedStoragePool,
            subtitle: l10n.pdUiGroupUnusedDrivesWithDrive,
            actionLabel: l10n.pdUiCreatePool,
            onTap: canCreatePool ? onCreatePool : null,
          ),
          const SizedBox(height: 8),
          _buildStepTile(
            theme,
            colors,
            number: 2,
            done: hasFamilyMember,
            title: l10n.pdUiAddAFamilySmbAccount,
            subtitle: l10n.pdUiTruenasDisablesSmbLoginFor,
            actionLabel: l10n.pdUiAddMember,
            onTap: canAddMember ? onAddMember : null,
          ),
          const SizedBox(height: 8),
          _buildStepTile(
            theme,
            colors,
            number: 3,
            done: hasSharedSpace,
            title: l10n.pdUiCreateYourFirstSharedSpace,
            subtitle: l10n.pdUiCreateAFolderAssignPermissions,
            actionLabel: l10n.pdUiCreateSpace,
            onTap: canCreateSpace ? onCreateSpace : null,
          ),
        ],
      ),
    );
  }
}

/// Interactive 6-digit TOTP (2FA) prompt triggered when TrueNAS `auth.login_ex`
/// replies with `OTP_REQUIRED`.
class TwoFactorOtpDialog extends StatefulWidget {
  const TwoFactorOtpDialog({
    super.key,
    required this.username,
    this.errorMessage,
  });

  final String username;
  final String? errorMessage;

  /// Explicit non-null pop value emitted when the user taps Cancel or presses
  /// Back/ESC, distinguishing user cancellation from a `null` pop caused by
  /// GoRouter replacing the underlying route during `/overview -> /onboarding`.
  static const String kCancelledSentinel = '';

  static NavigatorState? _activeDialogRootNav;

  /// Whether a [TwoFactorOtpDialog] is currently active on screen.
  static bool get isDialogOpen {
    final nav = _activeDialogRootNav;
    if (nav == null) return false;
    if (!nav.mounted) {
      _activeDialogRootNav = null;
      return false;
    }
    return true;
  }

  /// Presents [TwoFactorOtpDialog] for [ConnectionViewModel.pendingTwoFactorChallenge]
  /// with a static re-entry guard so at most one 2FA dialog can ever be stacked.
  ///
  /// Intentionally does NOT gate `conn.submitTwoFactorCode` or
  /// `conn.dismissTwoFactorChallenge` behind `context.mounted`: a server switch
  /// hitting 2FA clears any ghost session and redirects to `/onboarding`, which
  /// may unmount the caller widget while the root-navigator dialog stays open.
  static Future<bool> resolvePendingChallenge(
    BuildContext context,
    ConnectionViewModel conn,
  ) async {
    final username = conn.pendingTwoFactorUsername;
    if (username == null || isDialogOpen || !context.mounted) return false;
    final rootNav = Navigator.of(context, rootNavigator: true);
    _activeDialogRootNav = rootNav;
    final String? code;
    try {
      code = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TwoFactorOtpDialog(
          username: username,
          errorMessage: conn.errorMessage,
        ),
      );
    } finally {
      if (identical(_activeDialogRootNav, rootNav)) {
        _activeDialogRootNav = null;
      }
    }
    if (code == null) {
      // Dialog route was evicted by Navigator page replacement (e.g. GoRouter
      // switching /overview -> /onboarding), NOT explicitly cancelled by user.
      // Keep pendingTwoFactorChallenge intact and wake the new route to show it.
      if (conn.pendingTwoFactorChallenge && !conn.isDisposed) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => conn.notifyPendingTwoFactorIfActive(),
        );
      }
      return false;
    }
    if (code.trim().isNotEmpty) {
      return conn.submitTwoFactorCode(code.trim());
    }
    conn.dismissTwoFactorChallenge();
    return false;
  }

  @override
  State<TwoFactorOtpDialog> createState() => _TwoFactorOtpDialogState();
}

class _TwoFactorOtpDialogState extends State<TwoFactorOtpDialog> {
  final _otpCtrl = TextEditingController();

  @override
  void dispose() {
    _otpCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(TwoFactorOtpDialog.kCancelledSentinel);
        }
      },
      child: AlertDialog(
        title: Row(
          children: [
            Icon(Icons.phonelink_lock_rounded, color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(l10n.otpDialogTitle)),
          ],
        ),
        content: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
                  (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 420.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.otpDialogBody(widget.username)),
                if (widget.errorMessage != null &&
                    widget.errorMessage!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    l10n.localizeConnectionError(widget.errorMessage!),
                    key: const Key('otp_error_text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  key: const Key('otp_code_input'),
                  controller: _otpCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  maxLength: 8,
                  decoration: InputDecoration(
                    labelText: l10n.otpCodeLabel,
                    hintText: '123456',
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: (_) {
                    final code = _otpCtrl.text.trim();
                    if (code.isNotEmpty) Navigator.of(context).pop(code);
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.otpUseApiKeyHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(TwoFactorOtpDialog.kCancelledSentinel),
            child: Text(l10n.tofuCancel),
          ),
          FilledButton(
            key: const Key('otp_submit_btn'),
            onPressed: () {
              final code = _otpCtrl.text.trim();
              if (code.isNotEmpty) Navigator.of(context).pop(code);
            },
            child: Text(l10n.otpSubmitAction),
          ),
        ],
      ),
    );
  }
}
