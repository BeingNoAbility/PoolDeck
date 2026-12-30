import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/jq_json_preview.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_status_banners.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';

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
  }) {
    const monoStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: ['Roboto', 'DejaVu Sans Mono', 'sans-serif'],
      fontSize: 11.5,
      height: 1.45,
    );
    return [
      if (isMismatch) ...[
        const SizedBox(height: 12),
        Text(
          l10n.pdUiPreviouslyTrustedFingerprintSha256,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurfaceVariant,
          ),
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
            formatFingerprintLines(previousFingerprint!),
            style: monoStyle,
          ),
        ),
      ],
      const SizedBox(height: 10),
      Text(
        isMismatch
            ? l10n.pdUiPresentedNewFingerprintSha256
            : l10n.tofuFingerprintLabel,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: isMismatch ? colors.critical : null,
        ),
      ),
      const SizedBox(height: 4),
      Container(
        key: const Key('tofu_new_fingerprint_box'),
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isMismatch
              ? colors.criticalContainer.withValues(alpha: 0.45)
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: isMismatch
              ? Border.all(color: colors.critical.withValues(alpha: 0.45))
              : null,
        ),
        child: SelectableText(
          hasFingerprint
              ? formatFingerprintLines(certificate.sha256Fingerprint)
              : '—',
          style: monoStyle,
        ),
      ),
    ];
  }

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

/// Progressive Disclosure Dry-Run preview dialog exposing exact JSON-RPC calls.
class DryRunPreviewDialog extends StatefulWidget {
  const DryRunPreviewDialog({
    super.key,
    required this.plan,
    this.initiallyExpanded = false,
    this.confirmationTextTarget,
    this.requireDestructiveAck = true,
    this.extraOptions,
    this.readOnlyPreview = false,
  });

  final ExecutionPlan plan;
  final bool initiallyExpanded;

  /// When non-null (e.g. deleting a space/member or in-place snapshot rollback),
  /// the user must type this exact name before the red confirm button enables.
  final String? confirmationTextTarget;

  /// When true and [plan.hasDestructiveSteps] is true (without a text target),
  /// requires checking an explicit danger acknowledgment box before running.
  final bool requireDestructiveAck;

  /// Optional embedded option widget (e.g., ZVOL destruction toggle inside a
  /// single unified VM-deletion confirmation dialog).
  final Widget? extraOptions;

  /// When true, renders as a read-only post-execution RPC audit viewer.
  final bool readOnlyPreview;

  @override
  State<DryRunPreviewDialog> createState() => _DryRunPreviewDialogState();
}

class _DryRunPreviewDialogState extends State<DryRunPreviewDialog> {
  late bool _showRawRpc = widget.initiallyExpanded;
  bool _destructiveAcked = false;
  bool _copiedAllRpc = false;
  final _confirmTextCtrl = TextEditingController();

  @override
  void dispose() {
    _confirmTextCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final localizedPlan = l10n.resolvePlan(widget.plan);
    final colors = context.semanticColors;
    final isDestructive = localizedPlan.hasDestructiveSteps;
    final target = widget.confirmationTextTarget?.trim();
    final needsTextConfirm = target != null && target.isNotEmpty;
    final needsCheckboxConfirm =
        isDestructive && !needsTextConfirm && widget.requireDestructiveAck;

    final accessDecision = widget.readOnlyPreview
        ? const AccessDecision.allowed()
        : SessionAccessPolicy.of(context).evaluateWrite(
            requiredMethods: widget.plan.steps.map((s) => s.rpcMethod),
          );
    final canConfirm = accessDecision.isAllowed &&
        (!needsTextConfirm || _confirmTextCtrl.text.trim() == target) &&
        (!needsCheckboxConfirm || _destructiveAcked);

    return AlertDialog(
      title: Row(
        children: [
          if (isDestructive) ...[
            Icon(
              Icons.warning_amber_rounded,
              color: colors.critical,
              size: 24,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              localizedPlan.title,
              style: isDestructive
                  ? TextStyle(
                      color: colors.critical,
                      fontWeight: FontWeight.w800,
                    )
                  : null,
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (accessDecision.isLocked)
                OpsReadOnlyNoticeBanner(decision: accessDecision),
              Text(localizedPlan.summary),
              const SizedBox(height: 12),
              if (localizedPlan.warnings.isNotEmpty || isDestructive) ...[
                _buildWarningsBanner(context, localizedPlan, colors, isDestructive),
                const SizedBox(height: 12),
              ],
              if (widget.extraOptions != null) ...[
                widget.extraOptions!,
                const SizedBox(height: 12),
              ],
              _buildRawRpcToggleRow(context, l10n, localizedPlan),
              if (_showRawRpc)
                _buildRawRpcStepsSection(context, l10n, localizedPlan, colors),
              if (!widget.readOnlyPreview && needsCheckboxConfirm) ...[
                const SizedBox(height: 10),
                CheckboxListTile(
                  key: const Key('dry_run_destructive_ack_checkbox'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _destructiveAcked,
                  onChanged: (v) =>
                      setState(() => _destructiveAcked = v ?? false),
                  title: Text(
                    AppLocalizations.of(context).pdUiIUnderstandTheDestructiveImpact,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.critical,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
              if (!widget.readOnlyPreview && needsTextConfirm) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('dry_run_confirm_target_input'),
                  controller: _confirmTextCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: AppLocalizations.of(context).pdUiTypeToConfirm((target).toString()),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: widget.readOnlyPreview
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(AppLocalizations.of(context).uiClose),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.tofuCancel),
              ),
              FilledButton(
                key: const Key('dry_run_confirm_btn'),
                style: isDestructive
                    ? FilledButton.styleFrom(
                        backgroundColor: colors.criticalFill,
                        foregroundColor: colors.onCriticalFill,
                      )
                    : null,
                onPressed:
                    canConfirm ? () => Navigator.of(context).pop(true) : null,
                child: Text(
                  isDestructive
                      ? l10n.dryRunConfirmDestructive
                      : l10n.dryRunConfirm,
                ),
              ),
            ],
    );
  }

  Widget _buildWarningsBanner(
    BuildContext context,
    ExecutionPlan localizedPlan,
    PoolDeckSemanticColors colors,
    bool isDestructive,
  ) =>
      Container(
        key: Key(
          isDestructive
              ? 'dry_run_destructive_banner'
              : 'dry_run_warning_banner',
        ),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDestructive
              ? colors.critical.withValues(alpha: 0.10)
              : colors.attentionContainer,
          borderRadius: BorderRadius.circular(12),
          border: isDestructive
              ? Border.all(color: colors.critical.withValues(alpha: 0.45))
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isDestructive)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  AppLocalizations.of(context).pdUiDestructiveActionThisOperationErases,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colors.critical,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
            ...localizedPlan.warnings.map(
              (w) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isDestructive
                          ? Icons.error_outline_rounded
                          : Icons.info_outline_rounded,
                      size: 16,
                      color: isDestructive ? colors.critical : colors.attention,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        w,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: isDestructive ? colors.critical : null,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildRawRpcToggleRow(
    BuildContext context,
    AppLocalizations l10n,
    ExecutionPlan localizedPlan,
  ) =>
      Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _showRawRpc = !_showRawRpc),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      _showRawRpc ? Icons.expand_less_rounded : Icons.code_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${l10n.dryRunTitle} (${l10n.dryRunStepCount(localizedPlan.steps.length)})',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_showRawRpc && localizedPlan.steps.length > 1)
            TextButton.icon(
              key: const Key('dry_run_copy_all_btn'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: () async {
                final allPayload = JqJsonFormatter.format([
                  for (final step in localizedPlan.steps)
                    {'method': step.rpcMethod, 'params': step.rpcParamsPreview},
                ]);
                await Clipboard.setData(ClipboardData(text: allPayload));
                if (!mounted) return;
                setState(() => _copiedAllRpc = true);
                await Future<void>.delayed(const Duration(milliseconds: 1400));
                if (mounted) setState(() => _copiedAllRpc = false);
              },
              icon: Icon(
                _copiedAllRpc ? Icons.check_rounded : Icons.copy_all_rounded,
                size: 15,
              ),
              label: Text(
                _copiedAllRpc
                    ? (AppLocalizations.of(context).uiCopied)
                    : (AppLocalizations.of(context).pdUiCopyAll),
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
        ],
      );

  Widget _buildRawRpcStepsSection(
    BuildContext context,
    AppLocalizations l10n,
    ExecutionPlan localizedPlan,
    PoolDeckSemanticColors colors,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          Text(
            l10n.dryRunSubtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < localizedPlan.steps.length; i++) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${i + 1}. ${localizedPlan.steps[i].plainTitle}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: JqJsonPreview(
                key: Key('dry_run_step_jq_$i'),
                data: localizedPlan.steps[i].rpcParamsPreview,
                maxHeight: 240,
                copyButtonKey: Key('dry_run_step_copy_$i'),
                copyPayloadOverride: JqJsonFormatter.format({
                  'method': localizedPlan.steps[i].rpcMethod,
                  'params': localizedPlan.steps[i].rpcParamsPreview,
                }),
                headerLeading: Text(
                  localizedPlan.steps[i].rpcMethod,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: kPoolDeckMonoFontFallback,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: localizedPlan.steps[i].isDestructive
                        ? colors.critical
                        : Theme.of(context).colorScheme.primary,
                  ),
                ),
                headerBadges: [
                  if (localizedPlan.steps[i].isJob)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primaryContainer
                            .withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'JOB',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  if (localizedPlan.steps[i].isDestructive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.criticalContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        AppLocalizations.of(context).pdUiDestructive,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: colors.critical,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
}

