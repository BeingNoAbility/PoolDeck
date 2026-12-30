import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';

export 'package:pooldeck/ui/core/controllers/session_access_policy.dart'
    show UnlockFullAdminCoordinator;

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
  String? _promptedChallengeKey;
  bool _tofuDialogOpen = false;
  String? _promptedOtpUser;
  bool _otpDialogOpen = false;
  int? _dismissedLegacyNoticeSessionId;

  bool get _isCurrentRoute => ModalRoute.of(context)?.isCurrent == true;

  Future<void> _openReconnectTofuDialog(
    ConnectionViewModel conn,
    PendingCertificateChallenge challenge, {
    bool requireCurrentRoute = true,
  }) async {
    if (_tofuDialogOpen ||
        TofuTrustDialog.isDialogOpen ||
        !mounted ||
        (requireCurrentRoute && !_isCurrentRoute)) {
      return;
    }
    _tofuDialogOpen = true;
    try {
      await TofuTrustDialog.resolvePendingChallenge(context, conn);
    } finally {
      _tofuDialogOpen = false;
    }
  }

  Future<void> _openSwitchTwoFactorDialog(
    ConnectionViewModel conn,
    String username,
  ) async {
    if (_otpDialogOpen ||
        TwoFactorOtpDialog.isDialogOpen ||
        !mounted ||
        !_isCurrentRoute) {
      return;
    }
    _otpDialogOpen = true;
    try {
      final ok = await TwoFactorOtpDialog.resolvePendingChallenge(
        context,
        conn,
      );
      if (!ok && mounted && conn.pendingTwoFactorChallenge) {
        _promptedOtpUser = null;
      }
    } finally {
      _otpDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final conn = context.watch<ConnectionViewModel>();
    final colors = context.semanticColors;
    final phase = conn.sessionPhase;
    final challenge = conn.pendingCertChallenge;
    final isCurrentRoute = _isCurrentRoute;

    if (challenge != null) {
      final challengeKey =
          '${challenge.certificate.host}:${challenge.certificate.port}:'
          '${challenge.certificate.sha256Fingerprint}';
      if (isCurrentRoute &&
          _promptedChallengeKey != challengeKey &&
          !_tofuDialogOpen &&
          !TofuTrustDialog.isDialogOpen) {
        _promptedChallengeKey = challengeKey;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _isCurrentRoute) {
            _openReconnectTofuDialog(conn, challenge);
          } else if (mounted) {
            _promptedChallengeKey = null;
          }
        });
      }
    } else {
      _promptedChallengeKey = null;
    }

    final otpUser = conn.pendingTwoFactorUsername;
    if (conn.pendingTwoFactorChallenge &&
        otpUser != null &&
        phase != SessionPhase.disconnected) {
      if (isCurrentRoute &&
          _promptedOtpUser != otpUser &&
          !_otpDialogOpen &&
          !TwoFactorOtpDialog.isDialogOpen) {
        _promptedOtpUser = otpUser;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _isCurrentRoute) {
            _openSwitchTwoFactorDialog(conn, otpUser);
          } else if (mounted) {
            _promptedOtpUser = null;
          }
        });
      }
    } else if (!conn.pendingTwoFactorChallenge) {
      _promptedOtpUser = null;
    }

    final showVolatileWarning = conn.vaultService.isUsingVolatileFallback;
    final hasPendingSwitchTofu = challenge != null &&
        phase != SessionPhase.reconnectingNeedsTofu;
    final showPhaseBanner = phase == SessionPhase.reconnecting ||
        phase == SessionPhase.reconnectingNeedsTofu ||
        phase == SessionPhase.disconnected ||
        hasPendingSwitchTofu;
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
              color: colors.attentionContainer,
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
              color: colors.attentionContainer,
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
    final l10n = AppLocalizations.of(context);
    final isSwitchTofu =
        challenge != null && phase != SessionPhase.reconnectingNeedsTofu;
    final isTofuBanner =
        phase == SessionPhase.reconnectingNeedsTofu || isSwitchTofu;
    final isCritical = phase == SessionPhase.disconnected || isTofuBanner;
    final accent = isCritical ? colors.critical : colors.attention;
    final bgColor =
        isCritical ? colors.criticalContainer : colors.attentionContainer;
    final attempt = conn.reconnectAttempt.clamp(1, 5);
    final targetHost = challenge?.certificate.host.trim() ?? '';
    final hostSuffix = targetHost.isNotEmpty ? ' ($targetHost)' : '';
    final String message;
    if (isTofuBanner) {
      message =
          '${l10n.pdUiUntrustedTlsCertificateEncounteredDuring}$hostSuffix';
    } else {
      switch (phase) {
        case SessionPhase.reconnecting:
          message = l10n.pdUiConnectionInterruptedReconnectingAttempt5(
            '$attempt',
          );
        case SessionPhase.disconnected:
          if (conn.pendingTwoFactorChallenge) {
            message = l10n.pdUi2faSessionDisconnectedReturnTo;
          } else if (!conn.canAutoReconnect) {
            message = l10n.pdUiDisconnectedFromTruenasReturnTo;
          } else {
            message = l10n.pdUiDisconnectedFromTruenasDisplayingCached;
          }
        case SessionPhase.reconnectingNeedsTofu:
        case SessionPhase.unauthenticated:
        case SessionPhase.connecting:
        case SessionPhase.connected:
          return const SizedBox.shrink();
      }
    }

    return Container(
      key: const Key('session_connection_status_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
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
              if (phase == SessionPhase.reconnecting && !isSwitchTofu)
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
                  isTofuBanner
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
          _buildPhaseBannerActions(
            conn: conn,
            l10n: l10n,
            phase: phase,
            challenge: challenge,
            isTofuBanner: isTofuBanner,
            isSwitchTofu: isSwitchTofu,
          ),
        ],
      ),
    );
  }

  Widget _buildPhaseBannerActions({
    required ConnectionViewModel conn,
    required AppLocalizations l10n,
    required SessionPhase phase,
    required PendingCertificateChallenge? challenge,
    required bool isTofuBanner,
    required bool isSwitchTofu,
  }) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isTofuBanner && challenge != null)
            TextButton(
              key: const Key('session_banner_verify_tofu_btn'),
              onPressed: () => _openReconnectTofuDialog(
                conn,
                challenge,
                requireCurrentRoute: false,
              ),
              child: Text(l10n.pdUiVerifyCert),
            )
          else if (conn.canAutoReconnect || phase == SessionPhase.reconnecting)
            TextButton(
              key: const Key('session_banner_retry_btn'),
              onPressed: conn.triggerReconnectNow,
              child: Text(l10n.pdUiRetryNow),
            ),
          if (isSwitchTofu)
            TextButton(
              key: const Key('session_banner_cancel_switch_btn'),
              onPressed: conn.dismissPendingCertificate,
              child: Text(l10n.tofuCancel),
            )
          else if (phase == SessionPhase.disconnected && !conn.canAutoReconnect)
            FilledButton.tonal(
              key: const Key('session_banner_logout_btn'),
              onPressed: () => conn.disconnect(),
              child: Text(l10n.pdUiSignOut),
            )
          else
            TextButton(
              key: const Key('session_banner_logout_btn'),
              onPressed: () => conn.disconnect(),
              child: Text(l10n.pdUiSignOut),
            ),
        ],
      );
}
