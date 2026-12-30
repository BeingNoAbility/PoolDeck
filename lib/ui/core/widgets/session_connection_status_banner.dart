import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/connection/connection_profile_edit_sheets.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_onboarding_and_session_widgets.dart';
import 'package:pooldeck/ui/core/widgets/tofu_trust_dialog.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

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

  Future<void> _openUpdateCredentialsSheet(
    BuildContext context,
    ConnectionViewModel conn,
    NasServerProfile profile,
  ) async {
    final updated = await EditServerProfileSheet.show(
      context,
      profile: profile,
    );
    if (updated != null &&
        mounted &&
        !conn.isConnected &&
        conn.hasStoredCredential(updated.id)) {
      unawaited(conn.triggerReconnectNow());
    }
  }

  @override
  Widget build(BuildContext context) {
    final conn = context.watch<ConnectionViewModel>();
    final colors = context.semanticColors;
    final phase = conn.sessionPhase;
    final challenge = conn.pendingCertChallenge;
    final isBackgroundChallenge =
        challenge != null && challenge.origin != ChallengeOrigin.manualConnect;
    final isCurrentRoute = _isCurrentRoute;

    if (isBackgroundChallenge) {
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
    if (conn.pendingTwoFactorChallenge && otpUser != null) {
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
    final hasReconnectAuthFailure = conn.hasReconnectAuthFailure;
    final hasPendingSwitchTofu =
        isBackgroundChallenge && phase != SessionPhase.reconnectingNeedsTofu;
    final showPhaseBanner = phase == SessionPhase.reconnecting ||
        (phase == SessionPhase.reconnectingNeedsTofu && isBackgroundChallenge) ||
        phase == SessionPhase.disconnected ||
        hasPendingSwitchTofu ||
        hasReconnectAuthFailure;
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
    final isBackgroundChallenge =
        challenge != null && challenge.origin != ChallengeOrigin.manualConnect;
    final isSwitchTofu =
        isBackgroundChallenge && phase != SessionPhase.reconnectingNeedsTofu;
    final isTofuBanner =
        isBackgroundChallenge &&
        (phase == SessionPhase.reconnectingNeedsTofu || isSwitchTofu);
    final isAuthFailedBanner = !isTofuBanner && conn.hasReconnectAuthFailure;
    final isCritical =
        phase == SessionPhase.disconnected || isTofuBanner || isAuthFailedBanner;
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
    } else if (isAuthFailedBanner) {
      final detail = conn.errorMessage?.trim() ?? '';
      message = detail.isNotEmpty
          ? '${l10n.bannerAuthFailedTitle} — $detail'
          : l10n.bannerAuthFailedTitle;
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
              if (phase == SessionPhase.reconnecting &&
                  !isSwitchTofu &&
                  !isAuthFailedBanner)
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
                      : (isAuthFailedBanner
                          ? Icons.key_off_rounded
                          : Icons.wifi_off_rounded),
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
            context: context,
            conn: conn,
            l10n: l10n,
            phase: phase,
            challenge: challenge,
            isTofuBanner: isTofuBanner,
            isSwitchTofu: isSwitchTofu,
            isAuthFailedBanner: isAuthFailedBanner,
          ),
        ],
      ),
    );
  }

  Widget _buildPhaseBannerActions({
    required BuildContext context,
    required ConnectionViewModel conn,
    required AppLocalizations l10n,
    required SessionPhase phase,
    required PendingCertificateChallenge? challenge,
    required bool isTofuBanner,
    required bool isSwitchTofu,
    required bool isAuthFailedBanner,
  }) {
    final authFailedTarget = conn.authFailedProfile ?? conn.activeProfile;
    return Row(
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
        else if (isAuthFailedBanner)
          FilledButton.tonal(
            key: const Key('session_banner_update_credentials_btn'),
            onPressed: authFailedTarget == null
                ? null
                : () => _openUpdateCredentialsSheet(
                      context,
                      conn,
                      authFailedTarget,
                    ),
            child: Text(l10n.bannerUpdateCredentialsAction),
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
        else if (phase == SessionPhase.disconnected &&
            !conn.canAutoReconnect &&
            !isAuthFailedBanner)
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
}
