import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

/// Rounded squircle icon container used across cards, wizards, and empty states.
class SquircleIconBadge extends StatelessWidget {
  const SquircleIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.backgroundColor,
    this.size = 42,
    this.iconSize,
    this.borderRadius,
  });

  final IconData icon;
  final Color color;
  final Color? backgroundColor;
  final double size;
  final double? iconSize;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? (size * 0.31);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        icon,
        color: color,
        size: iconSize ?? (size * 0.52),
      ),
    );
  }
}

/// Warm consumer 20px surface card with soft diffused shadow and subtle
/// desktop hover elevation lift.
class PoolDeckHoverCard extends StatefulWidget {
  const PoolDeckHoverCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.borderColor,
    this.borderRadius = 20,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final double borderRadius;
  final Color? backgroundColor;

  @override
  State<PoolDeckHoverCard> createState() => _PoolDeckHoverCardState();
}

class _PoolDeckHoverCardState extends State<PoolDeckHoverCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final surface = widget.backgroundColor ??
        theme.cardTheme.color ??
        theme.colorScheme.surface;
    final defaultBorder = widget.borderColor ?? colors.cardBorder;
    final activeBorder = _hovered
        ? theme.colorScheme.primary.withValues(alpha: 0.42)
        : defaultBorder;
    final radius = BorderRadius.circular(widget.borderRadius);

    final inner = widget.padding != null
        ? Padding(padding: widget.padding!, child: widget.child)
        : widget.child;

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration:
            disableAnimations ? Duration.zero : const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        transform: (!disableAnimations && _hovered && widget.onTap != null)
            ? Matrix4.translationValues(0, -1.5, 0)
            : Matrix4.identity(),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: radius,
          border: Border.all(color: activeBorder),
          boxShadow: [
            BoxShadow(
              color: colors.cardShadow,
              blurRadius: _hovered ? 22 : 14,
              offset: Offset(0, _hovered ? 8 : 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: widget.onTap != null
              ? InkWell(
                  borderRadius: radius,
                  onTap: widget.onTap,
                  child: inner,
                )
              : inner,
        ),
      ),
    );
  }
}

class ConnectionBadgePill extends StatelessWidget {
  const ConnectionBadgePill({
    super.key,
    required this.endpointType,
    this.compact = false,
  });

  final ActiveEndpointType endpointType;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;

    final (label, color, bg, icon) = switch (endpointType) {
      ActiveEndpointType.lan => (
          l10n.connBadgeLan,
          colors.healthy,
          colors.healthyContainer,
          Icons.wifi_rounded,
        ),
      ActiveEndpointType.remote => (
          l10n.connBadgeRemote,
          Theme.of(context).colorScheme.primary,
          Theme.of(context).colorScheme.primaryContainer,
          Icons.vpn_lock_rounded,
        ),
      ActiveEndpointType.demo => (
          l10n.connBadgeDemo,
          colors.protected,
          colors.protectedContainer,
          Icons.science_rounded,
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 13 : 15, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class HealthStatusBanner extends StatelessWidget {
  const HealthStatusBanner({
    super.key,
    required this.level,
    required this.alertCount,
    this.hasNoPools = false,
    this.trailing,
    this.onTapAlerts,
  });

  final OverallHealthLevel level;
  final int alertCount;
  final bool hasNoPools;
  final Widget? trailing;
  final VoidCallback? onTapAlerts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    final (title, subtitle, gradStart, gradEnd, icon) = switch (level) {
      OverallHealthLevel.healthy => (
          l10n.healthAllGoodTitle,
          l10n.healthAllGoodSubtitle,
          colors.heroGradientStart,
          colors.heroGradientEnd,
          Icons.verified_user_rounded,
        ),
      OverallHealthLevel.attention when hasNoPools && alertCount == 0 => (
          isZh ? '新 NAS 待初始化：请先创建存储池' : 'Ready to Set Up Your First Pool',
          isZh
              ? '还没有配置存储池。按下方 3 步开荒引导，几分钟即可安全上线家庭存储空间。'
              : 'No storage pool exists yet. Follow the 3-step setup guide below to bring your first protected space online.',
          colors.attentionGradientStart,
          colors.attentionGradientEnd,
          Icons.rocket_launch_rounded,
        ),
      OverallHealthLevel.attention => (
          l10n.healthAttentionTitle,
          l10n.healthAttentionSubtitle(alertCount == 0 ? 1 : alertCount),
          colors.attentionGradientStart,
          colors.attentionGradientEnd,
          Icons.info_outline_rounded,
        ),
      OverallHealthLevel.critical => (
          l10n.healthCriticalTitle,
          l10n.healthCriticalSubtitle,
          colors.criticalGradientStart,
          colors.criticalGradientEnd,
          Icons.gpp_maybe_rounded,
        ),
    };

    final canTapAlerts = onTapAlerts != null && alertCount > 0;

    final innerContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.22),
              ),
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                    if (canTapAlerts)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isZh ? '点击查看提醒' : 'View alerts',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.90),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 14),
            Theme(
              data: theme.copyWith(
                filledButtonTheme: FilledButtonThemeData(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: gradStart,
                    disabledBackgroundColor: Colors.white.withValues(alpha: 0.35),
                    disabledForegroundColor: Colors.white.withValues(alpha: 0.85),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              child: trailing!,
            ),
          ],
        ],
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [gradStart, gradEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: gradStart.withValues(alpha: 0.24),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: canTapAlerts
          ? Material(
              color: Colors.transparent,
              child: InkWell(
                key: const Key('health_status_banner_alerts_tap'),
                borderRadius: BorderRadius.circular(22),
                onTap: onTapAlerts,
                child: innerContent,
              ),
            )
          : innerContent,
    );
  }
}

class CapacityBreakdownBar extends StatelessWidget {
  const CapacityBreakdownBar({
    super.key,
    required this.ratio,
    required this.label,
    this.isWarning = false,
  });

  final double ratio;
  final String label;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final clamped = ratio.clamp(0.0, 1.0);
    final colors = context.semanticColors;
    final barColor = isWarning || clamped > 0.85
        ? colors.attention
        : Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${(clamped * 100).round()}%',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: barColor,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: clamped,
            minHeight: 8,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
      ],
    );
  }
}

class GuardrailBadge extends StatelessWidget {
  const GuardrailBadge({
    super.key,
    required this.assessment,
  });

  final GuardrailAssessment assessment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;

    final (label, fg, bg, icon) = switch (assessment.status) {
      GuardrailStatus.managed => (
          l10n.guardrailManagedLabel,
          colors.healthy,
          colors.healthyContainer,
          Icons.check_circle_outline_rounded,
        ),
      GuardrailStatus.standardEditable => (
          l10n.guardrailEditableLabel,
          Theme.of(context).colorScheme.primary,
          Theme.of(context).colorScheme.primaryContainer,
          Icons.tune_rounded,
        ),
      GuardrailStatus.readOnlyProtected => (
          l10n.guardrailReadOnlyLabel,
          colors.protected,
          colors.protectedContainer,
          Icons.shield_outlined,
        ),
    };

    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );

    if (assessment.isReadOnly) {
      return Tooltip(
        message: assessment.reasons.isNotEmpty
            ? '${l10n.guardrailReadOnlyTooltip}\n• ${assessment.reasons.join('\n• ')}'
            : l10n.guardrailReadOnlyTooltip,
        child: badge,
      );
    }
    return badge;
  }
}

/// Interactive TOFU (Trust-On-First-Use) TLS certificate verification dialog.
///
/// Uses a reassuring blue pairing presentation for first-time local self-signed
/// certificates (with full metadata available), and switches to a high-contrast
/// red security alert showing BOTH the previously trusted fingerprint AND the
/// newly presented fingerprint + Subject/Issuer/Validity on certificate rotation.
class TofuTrustDialog extends StatelessWidget {
  const TofuTrustDialog({
    super.key,
    required this.certificate,
    this.previousFingerprint,
  });

  final TofuCertificateInfo certificate;
  final String? previousFingerprint;

  bool get isMismatch => previousFingerprint != null;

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
    final accent = isMismatch ? colors.critical : theme.colorScheme.primary;
    final accentBg =
        isMismatch ? colors.criticalContainer : theme.colorScheme.primaryContainer;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    final isExpired = certificate.endValidity.year > 1970 &&
        certificate.endValidity.isBefore(DateTime.now());

    return AlertDialog(
      icon: Center(
        child: SquircleIconBadge(
          icon: isMismatch
              ? Icons.gpp_maybe_rounded
              : Icons.verified_user_outlined,
          color: accent,
          backgroundColor: accentBg,
          size: 52,
          iconSize: 28,
        ),
      ),
      title: Text(isMismatch ? l10n.tofuMismatchTitle : l10n.tofuTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accentBg.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Text(
                  isMismatch
                      ? l10n.tofuMismatchBody(certificate.host)
                      : (isZh
                          ? '${l10n.tofuBody}\n首次在自家局域网连上新 NAS 出现此提示完全正常（类似第一次配对蓝牙设备）。'
                          : '${l10n.tofuBody}\nSeeing this once on your own home LAN is normal for self-signed NAS devices.'),
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              ),
              if (isExpired) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('tofu_expired_cert_notice'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.attentionContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.attention.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    isZh
                        ? '证书已过期提醒：TrueNAS 默认内置自签名证书到期后不会自动续签。只要确认为您本人的 NAS，点击信任指纹后仍可正常加密直连（也建议抽空在 TrueNAS 后台续签）。'
                        : 'Expired certificate notice: TrueNAS built-in self-signed certificates do not auto-renew. If this is your own NAS, trusting this SHA-256 fingerprint still connects over encrypted TLS.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.attention,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                '${l10n.tofuHostLabel}: ${certificate.host}:${certificate.port}',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${isZh ? '证书主体' : 'Subject'}: ${certificate.subject.isEmpty ? "—" : certificate.subject}',
                key: const Key('tofu_subject_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '${isZh ? '签发方' : 'Issuer'}: ${certificate.issuer.isEmpty ? "—" : certificate.issuer}',
                key: const Key('tofu_issuer_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '${isZh ? '有效期' : 'Valid'}: ${_fmtDate(certificate.startValidity)} → ${_fmtDate(certificate.endValidity)}',
                key: const Key('tofu_validity_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isExpired
                      ? colors.attention
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (isMismatch) ...[
                const SizedBox(height: 12),
                Text(
                  isZh ? '之前信任的旧指纹 (SHA-256)' : 'Previously Trusted Fingerprint (SHA-256)',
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
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontFamilyFallback: ['Roboto', 'DejaVu Sans Mono', 'sans-serif'],
                      fontSize: 11.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                isMismatch
                    ? (isZh ? '当前收到的新指纹 (SHA-256)' : 'Presented New Fingerprint (SHA-256)')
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
                  formatFingerprintLines(certificate.sha256Fingerprint),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: ['Roboto', 'DejaVu Sans Mono', 'sans-serif'],
                    fontSize: 11.5,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          style: isMismatch
              ? FilledButton.styleFrom(backgroundColor: colors.critical)
              : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.tofuTrustAndContinue),
        ),
      ],
    );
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
  });

  final ExecutionPlan plan;
  final bool initiallyExpanded;

  /// When non-null (e.g. deleting a space/member or in-place snapshot rollback),
  /// the user must type this exact name before the red confirm button enables.
  final String? confirmationTextTarget;

  /// When true and [plan.hasDestructiveSteps] is true (without a text target),
  /// requires checking an explicit danger acknowledgment box before running.
  final bool requireDestructiveAck;

  @override
  State<DryRunPreviewDialog> createState() => _DryRunPreviewDialogState();
}

class _DryRunPreviewDialogState extends State<DryRunPreviewDialog> {
  late bool _showRawRpc = widget.initiallyExpanded;
  bool _destructiveAcked = false;
  final _confirmTextCtrl = TextEditingController();

  @override
  void dispose() {
    _confirmTextCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final localizedPlan = PoolDeckZhLocalizer.localizePlan(
      widget.plan,
      isZh: isZh,
    );
    final colors = context.semanticColors;
    final isDestructive = localizedPlan.hasDestructiveSteps;
    final target = widget.confirmationTextTarget?.trim();
    final needsTextConfirm = target != null && target.isNotEmpty;
    final needsCheckboxConfirm =
        isDestructive && !needsTextConfirm && widget.requireDestructiveAck;

    final canConfirm = (!needsTextConfirm ||
            _confirmTextCtrl.text.trim() == target) &&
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
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(localizedPlan.summary),
              const SizedBox(height: 12),
              if (localizedPlan.warnings.isNotEmpty || isDestructive) ...[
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
                        ? Border.all(
                            color: colors.critical.withValues(alpha: 0.45),
                          )
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isDestructive)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            isZh
                                ? '高危操作警告：此操作会删除、覆写或中断数据/服务，执行后不可撤销！'
                                : 'DESTRUCTIVE ACTION: This operation erases, overwrites, or disrupts data/services and cannot be undone!',
                            style:
                                Theme.of(context).textTheme.labelMedium?.copyWith(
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
                                color: isDestructive
                                    ? colors.critical
                                    : colors.attention,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  w,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: isDestructive
                                            ? colors.critical
                                            : null,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _showRawRpc = !_showRawRpc),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        _showRawRpc
                            ? Icons.expand_less_rounded
                            : Icons.code_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${l10n.dryRunTitle} (${l10n.dryRunStepCount(localizedPlan.steps.length)})',
                          style:
                              Theme.of(context).textTheme.labelLarge?.copyWith(
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_showRawRpc) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.dryRunSubtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < localizedPlan.steps.length; i++)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i + 1}. ${localizedPlan.steps[i].plainTitle}',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          '${localizedPlan.steps[i].rpcMethod}(${jsonEncode(localizedPlan.steps[i].rpcParamsPreview)})',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontFamilyFallback: [
                              'Roboto',
                              'DejaVu Sans Mono',
                              'sans-serif',
                            ],
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (needsCheckboxConfirm) ...[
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
                    isZh
                        ? '我已知晓上述高危影响，确认立即执行'
                        : 'I understand the destructive impact and want to proceed',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.critical,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
              if (needsTextConfirm) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('dry_run_confirm_target_input'),
                  controller: _confirmTextCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: isZh
                        ? '请输入 "$target" 以确认高危操作'
                        : 'Type "$target" to confirm',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('dry_run_confirm_btn'),
          style: isDestructive
              ? FilledButton.styleFrom(backgroundColor: colors.critical)
              : null,
          onPressed: canConfirm ? () => Navigator.of(context).pop(true) : null,
          child: Text(
            isDestructive
                ? (isZh ? '确认高危执行' : l10n.dryRunConfirm)
                : l10n.dryRunConfirm,
          ),
        ),
      ],
    );
  }
}

/// Streams a live TrueNAS background job progress modal until terminal state.
class JobProgressDialog extends StatelessWidget {
  const JobProgressDialog({
    super.key,
    required this.title,
    required this.progressStream,
  });

  final String title;
  final Stream<TrueNasJobProgress> progressStream;

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final displayTitle = PoolDeckZhLocalizer.localizePlan(
      ExecutionPlan(title: title, summary: '', steps: const []),
      isZh: isZh,
    ).title;

    return StreamBuilder<TrueNasJobProgress>(
      stream: progressStream,
      builder: (context, snapshot) {
        final job = snapshot.data;
        final isDone = job?.isTerminal == true || snapshot.hasError;
        final pct = (job?.percent ?? 0) / 100.0;

        return AlertDialog(
          title: Text(displayTitle),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: job == null ? null : pct.clamp(0.0, 1.0),
                ),
                const SizedBox(height: 12),
                Text(
                  snapshot.hasError
                      ? PoolDeckZhLocalizer.localizeConnectionError(
                          snapshot.error.toString(),
                          isZh: isZh,
                        )
                      : (job != null
                          ? PoolDeckZhLocalizer.localizeJobDescription(
                              job.description ?? '',
                              isZh: isZh,
                            )
                          : (isZh
                              ? '正在等待 TrueNAS 后台任务响应…'
                              : 'Waiting for TrueNAS middleware...')),
                ),
                if (job != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${PoolDeckZhLocalizer.localizeJobState(job.state, isZh: isZh)} • ${job.percent.round()}%',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (isDone)
              FilledButton(
                onPressed: () => Navigator.of(context).pop(job?.isSuccess ?? false),
                child: Text(isZh ? '确定' : 'OK'),
              ),
          ],
        );
      },
    );
  }
}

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

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final doneCount =
        (hasPool ? 1 : 0) + (hasFamilyMember ? 1 : 0) + (hasSharedSpace ? 1 : 0);

    Widget buildStep({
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
                  done ? colors.healthy : theme.colorScheme.primaryContainer,
              child: done
                  ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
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
                      isZh ? '新手 0→1 三步开荒指南' : '3-Step Quick Setup Guide',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      isZh
                          ? '已完成 $doneCount / 3 步 • 按顺序完成即可全家人连上 NAS'
                          : '$doneCount / 3 completed • Finish these steps to get your family connected',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isReadOnly && !hasPool && onUnlockFullAdmin != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.attention.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colors.attention.withValues(alpha: 0.35),
                ),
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
                      Icon(
                        Icons.lock_open_rounded,
                        size: 18,
                        color: colors.attention,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          isZh
                              ? '检测到新装空机，当前处于只读巡检保护模式'
                              : 'Fresh NAS detected — currently in Read-Only Inspection mode',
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
                    icon: const Icon(Icons.admin_panel_settings_outlined,
                        size: 16),
                    label: Text(
                      isZh ? '切换到完整管理并开始建池' : 'Unlock Full Management',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          buildStep(
            number: 1,
            done: hasPool,
            title: isZh ? '创建受保护的存储池' : 'Create a Protected Storage Pool',
            subtitle: isZh
                ? '将空闲硬盘组成冗余阵列，坏盘也不丢照片与资料。'
                : 'Group unused drives with drive-failure protection.',
            actionLabel: isZh ? '去建池' : 'Create Pool',
            onTap: (!isReadOnly && hasUnusedDisks) ? onCreatePool : null,
          ),
          const SizedBox(height: 8),
          buildStep(
            number: 2,
            done: hasFamilyMember,
            title: isZh ? '添加家庭日常 SMB 账号' : 'Add a Family SMB Account',
            subtitle: isZh
                ? 'TrueNAS 管理员默认不可连文件共享，给家人创建专属读写账号。'
                : 'TrueNAS disables SMB login for admin; create a daily member account.',
            actionLabel: isZh ? '添加成员' : 'Add Member',
            onTap: !isReadOnly ? onAddMember : null,
          ),
          const SizedBox(height: 8),
          buildStep(
            number: 3,
            done: hasSharedSpace,
            title: isZh ? '创建首个家庭共享空间' : 'Create Your First Shared Space',
            subtitle: isZh
                ? '一站式建文件夹、配权限并发布电脑/手机可直接访问的 SMB 共享。'
                : 'Create a folder, assign permissions, and publish an SMB share in one step.',
            actionLabel: isZh ? '新建空间' : 'Create Space',
            onTap: (!isReadOnly && hasPool) ? onCreateSpace : null,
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
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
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
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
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

/// Lightweight read-only ops & protection capsule strip rendered on Overview
/// ONLY when UPS, ZFS Replication, Cloud Sync, or KVM VMs are configured.
class OpsProtectionSummaryStrip extends StatelessWidget {
  const OpsProtectionSummaryStrip({
    super.key,
    required this.snapshot,
    required this.onOpenNativeWebUi,
  });

  final DashboardSnapshot snapshot;
  final Future<bool> Function([Uri? overrideUri]) onOpenNativeWebUi;

  @override
  Widget build(BuildContext context) {
    if (!snapshot.hasOpsProtectionStripData) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final ups = snapshot.upsStatus;
    final runningVms = snapshot.vms.where((v) => v.isRunning).length;
    final errorVmList =
        snapshot.vms.where((v) => v.hasError).toList(growable: false);
    final errorVms = errorVmList.length;
    final replErrors = snapshot.replications.where((r) => r.hasError).length;
    final cloudErrors = snapshot.cloudSyncs.where((c) => c.hasError).length;

    void openVmOverview() {
      VmOverviewSheet.show(
        context,
        snapshot: snapshot,
        onOpenNativeWebUi: onOpenNativeWebUi,
      );
    }

    String vmErrorChipLabel() {
      if (errorVmList.length == 1) {
        return isZh
            ? '虚拟机状态异常：${errorVmList.first.name}'
            : 'VM error: ${errorVmList.first.name}';
      }
      if (errorVmList.length == 2) {
        return isZh
            ? '虚拟机状态异常：${errorVmList[0].name}、${errorVmList[1].name}'
            : 'VM errors: ${errorVmList[0].name}, ${errorVmList[1].name}';
      }
      return l10n.opsVmErrorAlert(errorVms);
    }

    return PoolDeckHoverCard(
      key: const Key('ops_protection_strip'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquircleIconBadge(
                icon: Icons.shield_outlined,
                color: Theme.of(context).colorScheme.primary,
                size: 28,
                iconSize: 16,
                borderRadius: 9,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.opsStripTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (ups != null && ups.configured)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      Icons.battery_charging_full_rounded,
                      size: 16,
                      color: colors.healthy,
                    ),
                    label: Text(
                      l10n.opsUpsConfigured(
                        PoolDeckZhLocalizer.localizeUpsMode(
                          ups.mode,
                          isZh: Localizations.localeOf(context).languageCode ==
                              'zh',
                        ),
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                if (snapshot.replications.isNotEmpty)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      replErrors > 0
                          ? Icons.sync_problem_rounded
                          : Icons.sync_rounded,
                      size: 16,
                      color: replErrors > 0 ? colors.critical : colors.healthy,
                    ),
                    label: Text(
                      l10n.opsReplicationStatus(snapshot.replications.length),
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () => onOpenNativeWebUi(
                      snapshot.endpoint.nativeWebUiUri
                          .replace(path: '/data-protection'),
                    ),
                  ),
                if (snapshot.cloudSyncs.isNotEmpty)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      cloudErrors > 0
                          ? Icons.cloud_off_rounded
                          : Icons.cloud_done_outlined,
                      size: 16,
                      color: cloudErrors > 0 ? colors.critical : colors.healthy,
                    ),
                    label: Text(
                      l10n.opsCloudSyncStatus(snapshot.cloudSyncs.length),
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () => onOpenNativeWebUi(
                      snapshot.endpoint.nativeWebUiUri
                          .replace(path: '/data-protection'),
                    ),
                  ),
                if (snapshot.vms.isNotEmpty)
                  ActionChip(
                    key: const Key('ops_vm_summary_chip'),
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      Icons.computer_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    label: Text(
                      l10n.opsVmsSummary(runningVms, snapshot.vms.length),
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: openVmOverview,
                  ),
                if (errorVms > 0)
                  ActionChip(
                    key: const Key('ops_vm_error_chip'),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: colors.critical.withValues(alpha: 0.12),
                    side: BorderSide(color: colors.critical.withValues(alpha: 0.5)),
                    avatar: Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: colors.critical,
                    ),
                    label: Text(
                      vmErrorChipLabel(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.critical,
                      ),
                    ),
                    onPressed: openVmOverview,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Transparent read-only VM diagnostic sheet showing every KVM VM reported by
/// TrueNAS `vm.query`, including exact `status.state` / `domain_state` / `pid`
/// and plain-language guidance when a powered-off VM reports `ERROR`.
class VmOverviewSheet extends StatelessWidget {
  const VmOverviewSheet({
    super.key,
    required this.snapshot,
    required this.onOpenNativeWebUi,
  });

  final DashboardSnapshot snapshot;
  final Future<bool> Function([Uri? overrideUri]) onOpenNativeWebUi;

  static Future<void> show(
    BuildContext context, {
    required DashboardSnapshot snapshot,
    required Future<bool> Function([Uri? overrideUri]) onOpenNativeWebUi,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 580,
      builder: (_) => VmOverviewSheet(
        snapshot: snapshot,
        onOpenNativeWebUi: onOpenNativeWebUi,
      ),
    );
  }

  String _formatRam(int memoryMiB) {
    if (memoryMiB <= 0) return '—';
    if (memoryMiB >= 1024) {
      final gib = memoryMiB / 1024;
      final text =
          memoryMiB % 1024 == 0 ? gib.toStringAsFixed(0) : gib.toStringAsFixed(1);
      return '$text GiB';
    }
    return '$memoryMiB MiB';
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vms = snapshot.vms;
    final errorVms = vms.where((v) => v.hasError).toList(growable: false);
    final hasStoppedError = errorVms.any((v) => v.isStoppedDomainError);

    return PoolDeckSheetScaffold(
      title: isZh ? '虚拟机状态总览' : 'Virtual Machines Overview',
      subtitle: isZh
          ? '实时同步自 TrueNAS `vm.query`（只读查看）'
          : 'Live status reported by TrueNAS `vm.query` (read-only)',
      icon: Icons.computer_rounded,
      actions: [
        OutlinedButton.icon(
          key: const Key('vm_overview_open_native_btn'),
          onPressed: () {
            onOpenNativeWebUi(
              snapshot.endpoint.nativeWebUiUri.replace(path: '/vm'),
            );
          },
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(isZh ? '打开 TrueNAS 虚拟机管理' : 'Open TrueNAS VMs'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '关闭' : 'Close'),
        ),
      ],
      body: Column(
        key: const Key('vm_overview_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (errorVms.isNotEmpty) ...[
            Container(
              key: const Key('vm_overview_error_hint'),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.attentionContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colors.attention.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: colors.attention,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      hasStoppedError
                          ? (isZh
                              ? '为什么提示异常？TrueNAS 底层 libvirt 对「${errorVms.map((v) => v.name).join('、')}」返回了 ERROR 状态（当前无运行进程 PID）。这通常发生在已关机的虚拟机上，例如直通 PCIe/USB 设备变动、驱动绑定冲突或域状态检查报错，不会影响其他正在正常运行的虚拟机；可点击下方按钮在 TrueNAS 原生后台核对设备直通配置。'
                              : 'Why is an error shown? TrueNAS libvirt reported ERROR (with no live PID) for ${errorVms.map((v) => v.name).join(', ')}. On powered-off VMs this is commonly caused by PCIe/USB passthrough device changes or libvirt domain checks and does not affect your other running VMs. Open TrueNAS VMs to review device attachments.')
                          : (isZh
                              ? 'TrueNAS 底层对「${errorVms.map((v) => v.name).join('、')}」返回了 ERROR 状态，建议打开 TrueNAS 原生虚拟机页面查看详细日志。'
                              : 'TrueNAS reported ERROR for ${errorVms.map((v) => v.name).join(', ')}. Open the native TrueNAS VM screen for full libvirt logs.'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          for (final vm in vms) ...[
            Builder(
              builder: (context) {
                final (badgeLabel, badgeFg, badgeBg, icon) = vm.isRunning
                    ? (
                        isZh ? '运行中' : 'Running',
                        colors.healthy,
                        colors.healthyContainer,
                        Icons.play_circle_outline_rounded,
                      )
                    : vm.hasError
                        ? (
                            isZh ? 'TrueNAS 报告异常' : 'Reported ERROR',
                            colors.critical,
                            colors.criticalContainer,
                            Icons.error_outline_rounded,
                          )
                        : (
                            isZh ? '已关机' : 'Stopped',
                            theme.colorScheme.onSurfaceVariant,
                            theme.colorScheme.surfaceContainerHighest,
                            Icons.power_settings_new_rounded,
                          );

                final metaParts = <String>[
                  '${vm.vcpus} vCPU',
                  _formatRam(vm.memoryMiB),
                  if (vm.autostart) (isZh ? '开机自启' : 'Autostart'),
                  if (vm.pid != null) 'PID ${vm.pid}',
                  if (vm.hasError && vm.pid == null)
                    (isZh ? '未运行 (PID 无)' : 'Not running (no PID)'),
                ];

                return Card(
                  key: Key('vm_overview_item_${vm.name}'),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                vm.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(icon, size: 14, color: badgeFg),
                                  const SizedBox(width: 4),
                                  Text(
                                    badgeLabel,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: badgeFg,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          metaParts.join('  •  '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (vm.hasError && vm.domainState != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            'TrueNAS status: ${vm.status} (domain_state: ${vm.domainState})',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontFamilyFallback: const [
                                'Roboto',
                                'DejaVu Sans Mono',
                                'sans-serif',
                              ],
                              color: colors.critical,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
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
      final approved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TofuTrustDialog(
          certificate: challenge.certificate,
          previousFingerprint: challenge.expectedFingerprint,
        ),
      );
      if (!mounted) return;
      if (approved == true) {
        await conn.acceptPendingCertificateAndRetry();
      } else {
        conn.dismissPendingCertificate();
      }
    } finally {
      _tofuDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final conn = context.watch<ConnectionViewModel>();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
                    isZh
                        ? '当前 TrueNAS 版本（${caps.version.shortLabel}）低于推荐的 25.10，部分功能可能受限或不可用，建议升级系统。'
                        : 'TrueNAS ${caps.version.shortLabel} is older than the recommended 25.10 baseline. Some features may be limited or unavailable; upgrading is recommended.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.attention,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                IconButton(
                  key: const Key('legacy_version_notice_dismiss_btn'),
                  tooltip: isZh ? '关闭提示' : 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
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
                    isZh
                        ? '系统密钥链不可用，当前为临时内存会话（已禁止生成退出后无法解密的本地加密备份）'
                        : 'OS Keychain unavailable — running in volatile memory mode (encrypted local backups disabled to prevent data loss).',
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
          _buildPhaseBanner(context, conn, phase, challenge, isZh, colors),
      ],
    );
  }

  Widget _buildPhaseBanner(
    BuildContext context,
    ConnectionViewModel conn,
    SessionPhase phase,
    PendingCertificateChallenge? challenge,
    bool isZh,
    PoolDeckSemanticColors colors,
  ) {
    final isCritical = phase == SessionPhase.disconnected ||
        phase == SessionPhase.reconnectingNeedsTofu;
    final accent = isCritical ? colors.critical : colors.attention;
    final attempt = conn.reconnectAttempt.clamp(1, 5);
    final String message;
    switch (phase) {
      case SessionPhase.reconnecting:
        message = isZh
            ? '连接中断，正在自动重连（第 $attempt/5 次）…当前页数据已保留'
            : 'Connection interrupted — reconnecting (attempt $attempt/5)… current view preserved';
      case SessionPhase.reconnectingNeedsTofu:
        message = isZh
            ? '自动切换通道时遇到未信任的 TLS 证书，请核验指纹后继续重连'
            : 'Untrusted TLS certificate encountered during reconnect — verify fingerprint to resume';
      case SessionPhase.disconnected:
        if (conn.pendingTwoFactorChallenge) {
          message = isZh
              ? '2FA 会话已断开，需重新输入动态验证码，请返回登录页重新连接'
              : '2FA session disconnected — return to sign in with a fresh OTP code';
        } else if (!conn.canAutoReconnect) {
          message = isZh
              ? '与 TrueNAS 的连接已断开且需重新认证，请返回登录页重新连接'
              : 'Disconnected from TrueNAS — return to sign in to re-authenticate';
        } else {
          message = isZh
              ? '与 TrueNAS 的连接已断开，当前显示离线缓存数据'
              : 'Disconnected from TrueNAS — displaying cached data';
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
                  child: Text(isZh ? '验证证书' : 'Verify cert'),
                )
              else if (conn.canAutoReconnect ||
                  phase == SessionPhase.reconnecting)
                TextButton(
                  key: const Key('session_banner_retry_btn'),
                  onPressed: conn.triggerReconnectNow,
                  child: Text(isZh ? '立即重试' : 'Retry now'),
                ),
              if (phase == SessionPhase.disconnected && !conn.canAutoReconnect)
                FilledButton.tonal(
                  key: const Key('session_banner_logout_btn'),
                  onPressed: () => conn.disconnect(),
                  child: Text(isZh ? '返回登录' : 'Sign out'),
                )
              else
                TextButton(
                  key: const Key('session_banner_logout_btn'),
                  onPressed: () => conn.disconnect(),
                  child: Text(isZh ? '返回登录' : 'Sign out'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
