import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';

/// User decision returned by [TofuTrustDialog] when running in
/// Keychain-Unavailable verification mode.
enum TofuTrustDecision {
  cancel,
  retryKeychain,
  trustSessionOnly,
}

/// Interactive TOFU (Trust-On-First-Use) TLS certificate verification dialog.
class TofuTrustDialog extends StatelessWidget {
  const TofuTrustDialog({
    super.key,
    required this.certificate,
    this.previousFingerprint,
    this.isKeychainUnavailable = false,
  });

  final TofuCertificateInfo certificate;
  final String? previousFingerprint;
  final bool isKeychainUnavailable;

  bool get isMismatch => !isKeychainUnavailable && previousFingerprint != null;

  static NavigatorState? _activeDialogRootNav;

  /// Whether a [TofuTrustDialog] is currently active on screen.
  static bool get isDialogOpen {
    final nav = _activeDialogRootNav;
    if (nav == null) return false;
    if (!nav.mounted) {
      _activeDialogRootNav = null;
      return false;
    }
    return true;
  }

  /// Presents the appropriate TOFU or Keychain-Unavailable dialog for
  /// [ConnectionViewModel.pendingCertChallenge] and applies the user's choice.
  ///
  /// Enforces a static re-entry guard so mathematically at most one
  /// [TofuTrustDialog] can ever be stacked on screen.
  static Future<bool> resolvePendingChallenge(
    BuildContext context,
    ConnectionViewModel conn,
  ) async {
    final challenge = conn.pendingCertChallenge;
    if (challenge == null || isDialogOpen || !context.mounted) return false;
    final rootNav = Navigator.of(context, rootNavigator: true);
    _activeDialogRootNav = rootNav;
    try {
      if (challenge.isKeychainUnavailable) {
        final decision = await showDialog<TofuTrustDecision>(
          context: context,
          barrierDismissible: false,
          builder: (_) => TofuTrustDialog(
            certificate: challenge.certificate,
            isKeychainUnavailable: true,
          ),
        );
        if (decision == TofuTrustDecision.retryKeychain) {
          return await conn.retryKeychainAndConnect();
        }
        if (decision == TofuTrustDecision.trustSessionOnly) {
          return await conn.acceptPendingCertificateForSessionOnlyAndRetry();
        }
        conn.dismissPendingCertificate();
        return false;
      }
      final trusted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TofuTrustDialog(
          certificate: challenge.certificate,
          previousFingerprint: challenge.expectedFingerprint,
        ),
      );
      if (trusted == true) {
        return await conn.acceptPendingCertificateAndRetry();
      }
      conn.dismissPendingCertificate();
      return false;
    } finally {
      if (identical(_activeDialogRootNav, rootNav)) {
        _activeDialogRootNav = null;
      }
    }
  }

  /// Formats a colon-delimited SHA-256 hex fingerprint onto clean 8-byte lines
  /// (`AA:BB:CC:DD:EE:FF:00:11`) so a single hex byte is never split mid-pair
  /// across wrapped lines.
  static String formatFingerprintLines(
    String fingerprint, {
    int pairsPerLine = 8,
  }) {
    final trimmed = fingerprint.trim();
    if (!trimmed.contains(':')) return trimmed;
    final parts = trimmed.split(':').where((p) => p.isNotEmpty).toList();
    if (parts.length <= pairsPerLine) return parts.join(':');
    final lines = <String>[];
    for (var i = 0; i < parts.length; i += pairsPerLine) {
      final end = (i + pairsPerLine < parts.length)
          ? i + pairsPerLine
          : parts.length;
      lines.add(parts.sublist(i, end).join(':'));
    }
    return lines.join('\n');
  }

  String _fmtDate(DateTime dt) {
    final l = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final accent = isKeychainUnavailable
        ? colors.attention
        : (isMismatch ? colors.critical : theme.colorScheme.primary);
    final accentBg = isKeychainUnavailable
        ? colors.attentionContainer
        : (isMismatch
            ? colors.criticalContainer
            : theme.colorScheme.primaryContainer);

    final isExpired = certificate.endValidity.year > 1970 &&
        certificate.endValidity.isBefore(DateTime.now());
    final hasFingerprint = certificate.sha256Fingerprint.trim().isNotEmpty;

    return AlertDialog(
      icon: Center(
        child: SquircleIconBadge(
          icon: isKeychainUnavailable
              ? Icons.key_off_rounded
              : (isMismatch
                  ? Icons.gpp_maybe_rounded
                  : Icons.verified_user_outlined),
          color: accent,
          backgroundColor: accentBg,
          size: 52,
          iconSize: 28,
        ),
      ),
      title: Text(
        isKeychainUnavailable
            ? l10n.tofuKeychainUnavailableTitle
            : (isMismatch ? l10n.tofuMismatchTitle : l10n.tofuTitle),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildNoticeBanner(
                l10n,
                theme,
                colors,
                accent: accent,
                accentBg: accentBg,
              ),
              if (isExpired) _buildExpiredBanner(l10n, theme, colors),
              const SizedBox(height: 14),
              ..._buildCertificateMetaLines(
                l10n,
                theme,
                colors,
                isExpired: isExpired,
              ),
              ..._buildFingerprintBoxes(
                l10n,
                theme,
                colors,
                hasFingerprint: hasFingerprint,
              ),
            ],
          ),
        ),
      ),
      actions: _buildDialogActions(
        context,
        l10n,
        colors,
        hasFingerprint: hasFingerprint,
      ),
    );
  }

  Widget _buildNoticeBanner(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    required Color accent,
    required Color accentBg,
  }) {
    return Container(
      key: isKeychainUnavailable
          ? const Key('tofu_keychain_unavailable_notice')
          : null,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accentBg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isKeychainUnavailable
                ? l10n.tofuKeychainUnavailableBody
                : (isMismatch
                    ? l10n.tofuMismatchBody(certificate.host)
                    : l10n.pdUiSeeingThisOnceOnYour(l10n.tofuBody.toString())),
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
          if (isMismatch) ...[
            const SizedBox(height: 8),
            Text(
              l10n.tofuMismatchMitmRisk,
              key: const Key('tofu_mismatch_mitm_risk_text'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.critical,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ],
          if (isKeychainUnavailable &&
              defaultTargetPlatform == TargetPlatform.linux) ...[
            const SizedBox(height: 6),
            Text(
              l10n.tofuKeychainLinuxHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.attention,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExpiredBanner(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        key: const Key('tofu_expired_cert_notice'),
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.attentionContainer.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.attention.withValues(alpha: 0.4)),
        ),
        child: Text(
          l10n.pdUiExpiredCertificateNoticeTruenasBuilt,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.attention,
            height: 1.35,
          ),
        ),
      ),
    );
  }

  List<Widget> _buildCertificateMetaLines(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    required bool isExpired,
  }) =>
      [
        Text(
          '${l10n.tofuHostLabel}: ${certificate.host}:${certificate.port}',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${l10n.pdUiSubject}: ${certificate.subject.isEmpty ? "—" : certificate.subject}',
          key: const Key('tofu_subject_text'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          '${l10n.pdUiIssuer}: ${certificate.issuer.isEmpty ? "—" : certificate.issuer}',
          key: const Key('tofu_issuer_text'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          '${l10n.pdUiValid}: ${_fmtDate(certificate.startValidity)} → ${_fmtDate(certificate.endValidity)}',
          key: const Key('tofu_validity_text'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: isExpired
                ? colors.attention
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ];

  List<Widget> _buildFingerprintBoxes(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    required bool hasFingerprint,
  }) =>
      [
        _TofuFingerprintSection(
          isMismatch: isMismatch,
          previousFingerprint: previousFingerprint,
          presentedFingerprint:
              hasFingerprint ? certificate.sha256Fingerprint : null,
        ),
      ];

  List<Widget> _buildDialogActions(
    BuildContext context,
    AppLocalizations l10n,
    PoolDeckSemanticColors colors, {
    required bool hasFingerprint,
  }) {
    if (isKeychainUnavailable) {
      return [
        TextButton(
          onPressed: () => Navigator.of(context).pop(TofuTrustDecision.cancel),
          child: Text(l10n.tofuCancel),
        ),
        OutlinedButton(
          key: const Key('tofu_trust_session_only_btn'),
          onPressed: hasFingerprint
              ? () => Navigator.of(context)
                  .pop(TofuTrustDecision.trustSessionOnly)
              : null,
          child: Text(l10n.tofuTrustSessionOnlyButton),
        ),
        FilledButton(
          key: const Key('tofu_retry_keychain_btn'),
          onPressed: () =>
              Navigator.of(context).pop(TofuTrustDecision.retryKeychain),
          child: Text(l10n.tofuRetryKeychainButton),
        ),
      ];
    }
    return [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(l10n.tofuCancel),
      ),
      FilledButton(
        style: isMismatch
            ? FilledButton.styleFrom(
                backgroundColor: colors.criticalFill,
                foregroundColor: colors.onCriticalFill,
              )
            : null,
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(l10n.tofuTrustAndContinue),
      ),
    ];
  }
}

class _TofuFingerprintSection extends StatefulWidget {
  const _TofuFingerprintSection({
    required this.isMismatch,
    required this.previousFingerprint,
    required this.presentedFingerprint,
  });

  final bool isMismatch;
  final String? previousFingerprint;
  final String? presentedFingerprint;

  @override
  State<_TofuFingerprintSection> createState() =>
      _TofuFingerprintSectionState();
}

class _TofuFingerprintSectionState extends State<_TofuFingerprintSection> {
  String? _copiedSlot;

  Future<void> _copy(String slot, String fingerprint) async {
    await Clipboard.setData(ClipboardData(text: fingerprint.trim()));
    if (!mounted) return;
    setState(() => _copiedSlot = slot);
  }

  Widget _buildHeaderRow({
    required BuildContext context,
    required AppLocalizations l10n,
    required String title,
    required Color? titleColor,
    required String? fingerprint,
    required String slot,
    required Key buttonKey,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final copied = _copiedSlot == slot;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: titleColor,
            ),
          ),
        ),
        if (fingerprint != null && fingerprint.trim().isNotEmpty)
          TextButton.icon(
            key: buttonKey,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => _copy(slot, fingerprint),
            icon: Icon(
              copied ? Icons.check_rounded : Icons.copy_rounded,
              size: 15,
              color: copied ? colors.healthy : null,
            ),
            label: Text(
              l10n.devOpsCopyFingerprint,
              style: theme.textTheme.labelSmall?.copyWith(
                color: copied ? colors.healthy : null,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    const monoStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: ['Roboto', 'DejaVu Sans Mono', 'sans-serif'],
      fontSize: 11.5,
      height: 1.45,
    );
    final prev = widget.previousFingerprint;
    final presented = widget.presentedFingerprint;
    final hasPresented = presented != null && presented.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.isMismatch && prev != null) ...[
          const SizedBox(height: 12),
          _buildHeaderRow(
            context: context,
            l10n: l10n,
            title: l10n.pdUiPreviouslyTrustedFingerprintSha256,
            titleColor: theme.colorScheme.onSurfaceVariant,
            fingerprint: prev,
            slot: 'previous',
            buttonKey: const Key('tofu_copy_previous_fingerprint_btn'),
          ),
          const SizedBox(height: 4),
          Container(
            key: const Key('tofu_previous_fingerprint_box'),
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              TofuTrustDialog.formatFingerprintLines(prev),
              style: monoStyle,
            ),
          ),
        ],
        const SizedBox(height: 10),
        _buildHeaderRow(
          context: context,
          l10n: l10n,
          title: widget.isMismatch
              ? l10n.pdUiPresentedNewFingerprintSha256
              : l10n.tofuFingerprintLabel,
          titleColor: widget.isMismatch ? colors.critical : null,
          fingerprint: presented,
          slot: 'presented',
          buttonKey: const Key('tofu_copy_new_fingerprint_btn'),
        ),
        const SizedBox(height: 4),
        Container(
          key: const Key('tofu_new_fingerprint_box'),
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: widget.isMismatch
                ? colors.criticalContainer.withValues(alpha: 0.45)
                : theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
            border: widget.isMismatch
                ? Border.all(color: colors.critical.withValues(alpha: 0.45))
                : null,
          ),
          child: SelectableText(
            hasPresented
                ? TofuTrustDialog.formatFingerprintLines(presented)
                : '—',
            style: monoStyle,
          ),
        ),
        if (_copiedSlot != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.check_circle_outline_rounded,
                  size: 14, color: colors.healthy),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.tofuFingerprintCopied,
                  key: const Key('tofu_fingerprint_copied_feedback'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.healthy,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
