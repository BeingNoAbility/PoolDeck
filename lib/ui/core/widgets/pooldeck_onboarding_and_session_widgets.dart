import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';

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
        color: colors.attention.withValues(alpha: 0.12),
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
  });

  final String username;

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

    return AlertDialog(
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
            maxWidth: (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 420.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.otpDialogBody(widget.username)),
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
          onPressed: () => Navigator.of(context).pop(),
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
    );
  }
}

/// Shared shell-top banner for transient session recovery (`SessionPhase`) and
/// volatile-keychain fallback alerts. Keeps the user on their current screen
/// with cached dashboard data instead of kicking them back to `/onboarding`.
class SessionConnectionStatusBanner extends StatefulWidget {
  const SessionConnectionStatusBanner({super.key});

  @override
  State<SessionConnectionStatusBanner> createState() =>
      _SessionConnectionStatusBannerState();
}

class _SessionConnectionStatusBannerState
    extends State<SessionConnectionStatusBanner> {
  String? _promptedChallengeFp;
  bool _tofuDialogOpen = false;
  int? _dismissedLegacyNoticeSessionId;

  Future<void> _openReconnectTofuDialog(
    ConnectionViewModel conn,
    PendingCertificateChallenge challenge,
  ) async {
    if (_tofuDialogOpen || !mounted) return;
    _tofuDialogOpen = true;
    try {
      await TofuTrustDialog.resolvePendingChallenge(context, conn);
    } finally {
      _tofuDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final conn = context.watch<ConnectionViewModel>();
    final colors = context.semanticColors;
    final phase = conn.sessionPhase;
    final challenge = conn.pendingCertChallenge;

    if (phase == SessionPhase.reconnectingNeedsTofu && challenge != null) {
      final fp = challenge.certificate.sha256Fingerprint;
      if (_promptedChallengeFp != fp && !_tofuDialogOpen) {
        _promptedChallengeFp = fp;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openReconnectTofuDialog(conn, challenge);
        });
      }
    } else if (challenge == null) {
      _promptedChallengeFp = null;
    }

    final showVolatileWarning = conn.vaultService.isUsingVolatileFallback;
    final showPhaseBanner = phase == SessionPhase.reconnecting ||
        phase == SessionPhase.reconnectingNeedsTofu ||
        phase == SessionPhase.disconnected;
    final activeSessionId = conn.repository.activeSessionId;
    final caps = conn.repository.capabilities;
    final showLegacyVersionNotice = conn.isConnected &&
        caps.isBelowRecommendedVersion &&
        _dismissedLegacyNoticeSessionId != activeSessionId;

    if (!showPhaseBanner && !showVolatileWarning && !showLegacyVersionNotice) {
      return const SizedBox.shrink();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showLegacyVersionNotice)
          Container(
            key: const Key('legacy_truenas_version_notice_banner'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: colors.attention.withValues(alpha: 0.12),
              border: Border(
                bottom: BorderSide(color: colors.attention.withValues(alpha: 0.35)),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: colors.attention,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).pdUiTruenasIsOlderThanThe((caps.version.shortLabel).toString()),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.attention,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                IconButton(
                  key: const Key('legacy_version_notice_dismiss_btn'),
                  tooltip: AppLocalizations.of(context).appWizDismissBanner,
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: () => setState(
                    () => _dismissedLegacyNoticeSessionId = activeSessionId,
                  ),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: colors.attention,
                  ),
                ),
              ],
            ),
          ),
        if (showVolatileWarning)
          Container(
            key: const Key('volatile_keychain_warning_banner'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: colors.attention.withValues(alpha: 0.14),
              border: Border(
                bottom: BorderSide(color: colors.attention.withValues(alpha: 0.4)),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.key_off_rounded,
                  size: 16,
                  color: colors.attention,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).pdUiOsKeychainUnavailableRunningIn,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.attention,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
        if (showPhaseBanner)
          _buildPhaseBanner(context, conn, phase, challenge, colors),
      ],
    );
  }

  Widget _buildPhaseBanner(
    BuildContext context,
    ConnectionViewModel conn,
    SessionPhase phase,
    PendingCertificateChallenge? challenge,
    PoolDeckSemanticColors colors,
  ) {
    final isCritical = phase == SessionPhase.disconnected ||
        phase == SessionPhase.reconnectingNeedsTofu;
    final accent = isCritical ? colors.critical : colors.attention;
    final attempt = conn.reconnectAttempt.clamp(1, 5);
    final String message;
    switch (phase) {
      case SessionPhase.reconnecting:
        message = AppLocalizations.of(context).pdUiConnectionInterruptedReconnectingAttempt5((attempt).toString());
      case SessionPhase.reconnectingNeedsTofu:
        message = AppLocalizations.of(context).pdUiUntrustedTlsCertificateEncounteredDuring;
      case SessionPhase.disconnected:
        if (conn.pendingTwoFactorChallenge) {
          message = AppLocalizations.of(context).pdUi2faSessionDisconnectedReturnTo;
        } else if (!conn.canAutoReconnect) {
          message = AppLocalizations.of(context).pdUiDisconnectedFromTruenasReturnTo;
        } else {
          message = AppLocalizations.of(context).pdUiDisconnectedFromTruenasDisplayingCached;
        }
      case SessionPhase.unauthenticated:
      case SessionPhase.connecting:
      case SessionPhase.connected:
        return const SizedBox.shrink();
    }

    return Container(
      key: const Key('session_connection_status_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        border: Border(
          bottom: BorderSide(color: accent.withValues(alpha: 0.4)),
        ),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (phase == SessionPhase.reconnecting)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: accent,
                  ),
                )
              else
                Icon(
                  phase == SessionPhase.reconnectingNeedsTofu
                      ? Icons.gpp_maybe_rounded
                      : Icons.wifi_off_rounded,
                  size: 16,
                  color: accent,
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (phase == SessionPhase.reconnectingNeedsTofu &&
                  challenge != null)
                TextButton(
                  key: const Key('session_banner_verify_tofu_btn'),
                  onPressed: () => _openReconnectTofuDialog(conn, challenge),
                  child: Text(AppLocalizations.of(context).pdUiVerifyCert),
                )
              else if (conn.canAutoReconnect ||
                  phase == SessionPhase.reconnecting)
                TextButton(
                  key: const Key('session_banner_retry_btn'),
                  onPressed: conn.triggerReconnectNow,
                  child: Text(AppLocalizations.of(context).pdUiRetryNow),
                ),
              if (phase == SessionPhase.disconnected && !conn.canAutoReconnect)
                FilledButton.tonal(
                  key: const Key('session_banner_logout_btn'),
                  onPressed: () => conn.disconnect(),
                  child: Text(AppLocalizations.of(context).pdUiSignOut),
                )
              else
                TextButton(
                  key: const Key('session_banner_logout_btn'),
                  onPressed: () => conn.disconnect(),
                  child: Text(AppLocalizations.of(context).pdUiSignOut),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
