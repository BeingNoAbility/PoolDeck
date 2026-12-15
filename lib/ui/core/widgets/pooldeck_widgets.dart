import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/jq_json_preview.dart';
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

/// Surface card adapting to Simple (18px warm soft shadow) and Pro (12px crisp
/// 1px border) visual density with subtle desktop hover lift.
class PoolDeckHoverCard extends StatefulWidget {
  const PoolDeckHoverCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.borderColor,
    this.borderRadius,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final double? borderRadius;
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
    final isCompactPro = context.isCompactProTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final surface = widget.backgroundColor ??
        theme.cardTheme.color ??
        theme.colorScheme.surface;
    final defaultBorder = widget.borderColor ?? colors.cardBorder;
    final activeBorder = _hovered
        ? theme.colorScheme.primary.withValues(alpha: 0.42)
        : defaultBorder;
    final radius = BorderRadius.circular(
      widget.borderRadius ?? context.poolDeckCardRadius,
    );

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
          boxShadow: isCompactPro
              ? (_hovered && widget.onTap != null
                  ? [
                      BoxShadow(
                        color: colors.cardShadow,
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null)
              : [
                  BoxShadow(
                    color: colors.cardShadow,
                    blurRadius: _hovered ? 18 : 10,
                    offset: Offset(0, _hovered ? 6 : 3),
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

/// Constrains single-column desktop forms and settings views to a comfortable
/// reading width (default 920px, left-aligned) so inputs never stretch across
/// ultra-wide monitors.
class PoolDeckFormConstrainedBody extends StatelessWidget {
  const PoolDeckFormConstrainedBody({
    super.key,
    required this.child,
    this.maxWidth = 920,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Renders static, non-interactive metadata segments separated by crisp middots
/// so read-only facts are visually distinct from clickable action buttons.
class PoolDeckMetaDotRow extends StatelessWidget {
  const PoolDeckMetaDotRow({
    super.key,
    required this.items,
  });

  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sepColor = theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0)
            Text(
              '•',
              style: theme.textTheme.bodySmall?.copyWith(color: sepColor),
            ),
          items[i],
        ],
      ],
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
          colors.sandbox,
          colors.sandboxContainer,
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
        borderRadius: BorderRadius.circular(endpointType == ActiveEndpointType.demo ? 8 : 999),
        border: endpointType == ActiveEndpointType.demo
            ? Border.all(color: color.withValues(alpha: 0.45))
            : null,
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

    final (title, subtitle, accentColor, icon) = switch (level) {
      OverallHealthLevel.healthy => (
          l10n.healthAllGoodTitle,
          l10n.healthAllGoodSubtitle,
          colors.healthy,
          Icons.verified_user_rounded,
        ),
      OverallHealthLevel.attention when hasNoPools && alertCount == 0 => (
          isZh ? '新 NAS 待初始化：请先创建存储池' : 'Ready to Set Up Your First Pool',
          isZh
              ? '按下方 3 步开荒引导，几分钟即可安全上线家庭存储空间。'
              : 'Follow the 3-step setup guide below to create your first pool.',
          theme.colorScheme.primary,
          Icons.rocket_launch_rounded,
        ),
      OverallHealthLevel.attention => (
          l10n.healthAttentionTitle,
          l10n.healthAttentionSubtitle(alertCount == 0 ? 1 : alertCount),
          colors.attention,
          Icons.info_outline_rounded,
        ),
      OverallHealthLevel.critical => (
          l10n.healthCriticalTitle,
          l10n.healthCriticalSubtitle,
          colors.critical,
          Icons.gpp_maybe_rounded,
        ),
    };

    final canTapAlerts = onTapAlerts != null && alertCount > 0;
    final surface = theme.cardTheme.color ?? theme.colorScheme.surface;
    final radius = BorderRadius.circular(context.isCompactProTheme ? 10 : 12);

    final innerContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 24,
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Icon(icon, color: accentColor, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: LayoutBuilder(
              builder: (ctx, c) {
                final inlineSub = c.maxWidth >= 480;
                if (inlineSub) {
                  return Row(
                    children: [
                      Flexible(
                        flex: 0,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (canTapAlerts) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: accentColor.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isZh ? '查看 $alertCount 条告警' : 'View $alertCount alert(s)',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: accentColor,
                  ),
                ],
              ),
            ),
          ],
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );

    return Container(
      key: const Key('health_status_banner'),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: radius,
        border: Border.all(
          color: level == OverallHealthLevel.healthy
              ? colors.cardBorder
              : accentColor.withValues(alpha: 0.32),
        ),
      ),
      child: canTapAlerts
          ? Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('health_status_banner_alerts_tap'),
                borderRadius: radius,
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
    this.hideStandardEditable = false,
  });

  final GuardrailAssessment assessment;
  final bool hideStandardEditable;

  @override
  Widget build(BuildContext context) {
    if (hideStandardEditable &&
        assessment.status == GuardrailStatus.standardEditable) {
      return const SizedBox.shrink();
    }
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
          colors.neutralBadge,
          colors.neutralBadgeContainer,
          Icons.tune_rounded,
        ),
      GuardrailStatus.readOnlyProtected => (
          l10n.guardrailReadOnlyLabel,
          colors.guardrail,
          colors.guardrailContainer,
          Icons.shield_outlined,
        ),
    };

    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: assessment.isReadOnly
            ? Border.all(color: fg.withValues(alpha: 0.25))
            : null,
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
        constraints: const BoxConstraints(maxWidth: 620),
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
              if (widget.extraOptions != null) ...[
                widget.extraOptions!,
                const SizedBox(height: 12),
              ],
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
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                      color:
                                          Theme.of(context).colorScheme.primary,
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
                            {
                              'method': step.rpcMethod,
                              'params': step.rpcParamsPreview,
                            },
                        ]);
                        await Clipboard.setData(ClipboardData(text: allPayload));
                        if (!mounted) return;
                        setState(() => _copiedAllRpc = true);
                        await Future<void>.delayed(
                          const Duration(milliseconds: 1400),
                        );
                        if (mounted) {
                          setState(() => _copiedAllRpc = false);
                        }
                      },
                      icon: Icon(
                        _copiedAllRpc
                            ? Icons.check_rounded
                            : Icons.copy_all_rounded,
                        size: 15,
                      ),
                      label: Text(
                        _copiedAllRpc
                            ? (isZh ? '已复制' : 'Copied')
                            : (isZh ? '复制全部' : 'Copy all'),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                ],
              ),
              if (_showRawRpc) ...[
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
                                fontSize: 9.5,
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
                              isZh ? '高危' : 'DESTRUCTIVE',
                              style: TextStyle(
                                fontSize: 9.5,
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
              if (!widget.readOnlyPreview && needsTextConfirm) ...[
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
      actions: widget.readOnlyPreview
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(isZh ? '关闭' : 'Close'),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.dryRunCancel),
              ),
              FilledButton(
                key: const Key('dry_run_confirm_btn'),
                style: isDestructive
                    ? FilledButton.styleFrom(backgroundColor: colors.critical)
                    : null,
                onPressed:
                    canConfirm ? () => Navigator.of(context).pop(true) : null,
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
              if (onDismiss != null)
                TextButton(
                  key: const Key('checklist_dismiss_btn'),
                  onPressed: onDismiss,
                  child: Text(isZh ? '不再提示' : 'Dismiss'),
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

/// Interactive ops & protection summary strip rendered on Overview ONLY when
/// UPS, ZFS Replication, Cloud Sync, or KVM/LXC virtualization are configured.
/// Every item routes natively inside PoolDeck (zero external WebUI kick-outs).
class OpsProtectionSummaryStrip extends StatelessWidget {
  const OpsProtectionSummaryStrip({
    super.key,
    required this.snapshot,
    this.onNavigate,
  });

  final DashboardSnapshot snapshot;

  /// Optional navigation override for tests; defaults to GoRouter `context.go`.
  final ValueChanged<String>? onNavigate;

  void _go(BuildContext context, String location) {
    if (onNavigate != null) {
      onNavigate!(location);
      return;
    }
    GoRouter.maybeOf(context)?.go(location);
  }

  @override
  Widget build(BuildContext context) {
    if (!snapshot.hasOpsProtectionStripData) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final ups = snapshot.upsStatus;
    final runningVms = snapshot.vms.where((v) => v.isRunning).length;
    final errorVmList =
        snapshot.vms.where((v) => v.hasError).toList(growable: false);
    final errorVms = errorVmList.length;
    final replErrors = snapshot.replications.where((r) => r.hasError).length;
    final cloudErrors = snapshot.cloudSyncs.where((c) => c.hasError).length;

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

    Widget buildLinkButton({
      Key? key,
      required IconData icon,
      required Color iconColor,
      required String label,
      required String route,
      bool danger = false,
    }) {
      return SizedBox(
        height: 30,
        child: OutlinedButton.icon(
          key: key,
          onPressed: () => _go(context, route),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: danger ? colors.critical.withValues(alpha: 0.08) : null,
            foregroundColor: danger ? colors.critical : theme.colorScheme.onSurface,
            side: BorderSide(
              color: danger
                  ? colors.critical.withValues(alpha: 0.45)
                  : colors.cardBorder,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: TextStyle(
              fontSize: 12,
              fontWeight: danger ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
          icon: Icon(icon, size: 15, color: iconColor),
          label: Text(label),
        ),
      );
    }

    return Wrap(
      key: const Key('ops_protection_strip'),
      spacing: 8,
      runSpacing: 6,
      children: [
        if (ups != null && ups.configured)
          buildLinkButton(
            key: const Key('ops_ups_summary_btn'),
            icon: Icons.battery_charging_full_rounded,
            iconColor: colors.healthy,
            label: l10n.opsUpsConfigured(
              PoolDeckZhLocalizer.localizeUpsMode(ups.mode, isZh: isZh),
            ),
            route: '/system?tab=notifications',
          ),
        if (snapshot.replications.isNotEmpty)
          buildLinkButton(
            key: const Key('ops_replication_summary_btn'),
            icon: replErrors > 0 ? Icons.sync_problem_rounded : Icons.sync_rounded,
            iconColor: replErrors > 0 ? colors.critical : colors.healthy,
            label: l10n.opsReplicationStatus(snapshot.replications.length),
            route: '/storage?tab=protection',
            danger: replErrors > 0,
          ),
        if (snapshot.cloudSyncs.isNotEmpty)
          buildLinkButton(
            key: const Key('ops_cloudsync_summary_btn'),
            icon: cloudErrors > 0
                ? Icons.cloud_off_rounded
                : Icons.cloud_done_outlined,
            iconColor: cloudErrors > 0 ? colors.critical : colors.healthy,
            label: l10n.opsCloudSyncStatus(snapshot.cloudSyncs.length),
            route: '/storage?tab=protection',
            danger: cloudErrors > 0,
          ),
        if (snapshot.vms.isNotEmpty)
          buildLinkButton(
            key: const Key('ops_vm_summary_chip'),
            icon: Icons.developer_board_rounded,
            iconColor: theme.colorScheme.primary,
            label: l10n.opsVmsSummary(runningVms, snapshot.vms.length),
            route: '/virtualization',
          ),
        if (errorVms > 0)
          buildLinkButton(
            key: const Key('ops_vm_error_chip'),
            icon: Icons.error_outline_rounded,
            iconColor: colors.critical,
            label: vmErrorChipLabel(),
            route: '/virtualization',
            danger: true,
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
