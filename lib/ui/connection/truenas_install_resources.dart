import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Pure HTTPS URI builders for external TrueNAS installation & tutorial links.
class TrueNasInstallResourceLinks {
  const TrueNasInstallResourceLinks._();

  static final Uri officialDownloadUri =
      Uri.https('www.truenas.com', '/download/');

  static final Uri officialDocsUri = Uri.https('www.truenas.com', '/docs/');

  /// Builds a locale-appropriate video tutorial search URI using the localized
  /// search keyword (`search.bilibili.com` for `zh`, `www.youtube.com` otherwise).
  static Uri videoTutorialSearchUri(Locale locale, AppLocalizations l10n) {
    final query = l10n.onbTutorialSearchQuery;
    if (locale.languageCode.toLowerCase() == 'zh') {
      return Uri.https('search.bilibili.com', '/all', {'keyword': query});
    }
    return Uri.https('www.youtube.com', '/results', {'search_query': query});
  }
}

enum _InstallResourceFeedback {
  queryCopied,
  linkCopiedFallback,
  queryManualFallback,
  linkManualFallback,
}

/// Reusable external TrueNAS install & tutorial resource panel embedded inside
/// [FirstLaunchWelcomeWizard] and [TrueNasInstallResourcesSheet].
class TrueNasInstallResourcesBody extends StatefulWidget {
  const TrueNasInstallResourcesBody({
    super.key,
    this.onTryDemo,
    this.onOpenUrl,
    this.compact = false,
    this.isDemoBusy = false,
  });

  final VoidCallback? onTryDemo;

  /// Optional external URL launcher override (defaults to [DashboardViewModel.openExternalUrl]).
  final Future<bool> Function(Uri uri)? onOpenUrl;
  final bool compact;
  final bool isDemoBusy;

  @override
  State<TrueNasInstallResourcesBody> createState() =>
      _TrueNasInstallResourcesBodyState();
}

class _TrueNasInstallResourcesBodyState
    extends State<TrueNasInstallResourcesBody> {
  _InstallResourceFeedback? _feedback;
  Uri? _manualFallbackUri;
  int _actionSeq = 0;

  Future<bool> _copyToClipboard(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _openLink(Uri uri) async {
    final seq = ++_actionSeq;
    var opened = false;
    try {
      if (widget.onOpenUrl != null) {
        opened = await widget.onOpenUrl!(uri);
      } else {
        final dashVm = Provider.of<DashboardViewModel?>(context, listen: false);
        if (dashVm != null) {
          opened = await dashVm.openExternalUrl(uri);
        }
      }
    } catch (_) {
      opened = false;
    }
    if (!mounted || seq != _actionSeq) return;
    if (!opened) {
      final copied = await _copyToClipboard(uri.toString());
      if (!mounted || seq != _actionSeq) return;
      setState(() {
        if (copied) {
          _feedback = _InstallResourceFeedback.linkCopiedFallback;
          _manualFallbackUri = null;
        } else {
          _feedback = _InstallResourceFeedback.linkManualFallback;
          _manualFallbackUri = uri;
        }
      });
    } else if (_feedback != null || _manualFallbackUri != null) {
      setState(() {
        _feedback = null;
        _manualFallbackUri = null;
      });
    }
  }

  Future<void> _copySearchQuery(String query) async {
    final seq = ++_actionSeq;
    final copied = await _copyToClipboard(query);
    if (!mounted || seq != _actionSeq) return;
    setState(() {
      _manualFallbackUri = null;
      _feedback = copied
          ? _InstallResourceFeedback.queryCopied
          : _InstallResourceFeedback.queryManualFallback;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final videoUri =
        TrueNasInstallResourceLinks.videoTutorialSearchUri(locale, l10n);

    return Column(
      key: const Key('truenas_install_resources_body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.all(widget.compact ? 10 : 12),
          decoration: BoxDecoration(
            color: colors.neutralBadgeContainer,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: colors.neutralBadge,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.onbInstallPrereqNote,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: widget.compact ? 8 : 10),
        _buildResourceTile(
          tileKey: const Key('install_res_video_search'),
          theme: theme,
          colors: colors,
          icon: Icons.ondemand_video_rounded,
          accentColor: colors.attention,
          accentBg: colors.attentionContainer,
          title: l10n.onbSearchVideoTutorials,
          subtitle: l10n.onbSearchVideoTutorialsSubtitle,
          onTap: () => _openLink(videoUri),
          trailingExtra: IconButton(
            key: const Key('install_res_copy_query_btn'),
            tooltip: l10n.onbCopySearchQuery,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.copy_rounded,
              size: 17,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: () => _copySearchQuery(l10n.onbTutorialSearchQuery),
          ),
        ),
        const SizedBox(height: 8),
        _buildResourceTile(
          tileKey: const Key('install_res_official_download'),
          theme: theme,
          colors: colors,
          icon: Icons.download_rounded,
          accentColor: theme.colorScheme.primary,
          accentBg: theme.colorScheme.primaryContainer,
          title: l10n.onbOfficialDownloadTitle,
          subtitle: l10n.onbOfficialDownloadSubtitle,
          onTap: () => _openLink(TrueNasInstallResourceLinks.officialDownloadUri),
        ),
        const SizedBox(height: 8),
        _buildResourceTile(
          tileKey: const Key('install_res_official_docs'),
          theme: theme,
          colors: colors,
          icon: Icons.menu_book_rounded,
          accentColor: colors.healthy,
          accentBg: colors.healthyContainer,
          title: l10n.onbOfficialDocsTitle,
          subtitle: l10n.onbOfficialDocsSubtitle,
          onTap: () => _openLink(TrueNasInstallResourceLinks.officialDocsUri),
        ),
        if (_feedback != null) ...[
          const SizedBox(height: 10),
          _buildFeedbackBanner(l10n, theme, colors),
        ],
        if (widget.onTryDemo != null) ...[
          SizedBox(height: widget.compact ? 10 : 12),
          FilledButton.tonalIcon(
            key: const Key('install_guide_try_demo_btn'),
            style: FilledButton.styleFrom(iconColor: colors.sandbox),
            onPressed: widget.isDemoBusy ? null : widget.onTryDemo,
            icon: const Icon(Icons.science_rounded, size: 17),
            label: Text(l10n.onbTryBuiltInDemoFirst),
          ),
        ],
      ],
    );
  }

  Widget _buildFeedbackBanner(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final isManualFallback =
        _feedback == _InstallResourceFeedback.linkManualFallback ||
            _feedback == _InstallResourceFeedback.queryManualFallback;
    final feedbackText = switch (_feedback!) {
      _InstallResourceFeedback.queryCopied => l10n.onbSearchQueryCopied,
      _InstallResourceFeedback.linkCopiedFallback => l10n.onbLinkCopiedFallback,
      _InstallResourceFeedback.queryManualFallback ||
      _InstallResourceFeedback.linkManualFallback =>
        l10n.onbManualCopyFallback,
    };
    final manualText = switch (_feedback!) {
      _InstallResourceFeedback.linkManualFallback =>
        _manualFallbackUri?.toString(),
      _InstallResourceFeedback.queryManualFallback =>
        l10n.onbTutorialSearchQuery,
      _ => null,
    };
    final accent = isManualFallback ? colors.attention : colors.healthy;
    final bg =
        isManualFallback ? colors.attentionContainer : colors.healthyContainer;

    return Container(
      key: const Key('install_res_feedback_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              isManualFallback
                  ? Icons.info_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 16,
              color: accent,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  feedbackText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (manualText != null && manualText.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  SelectableText(
                    manualText,
                    key: const Key('install_res_manual_fallback_text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResourceTile({
    required Key tileKey,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required IconData icon,
    required Color accentColor,
    required Color accentBg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailingExtra,
  }) {
    final radius = BorderRadius.circular(12);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: radius,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                key: tileKey,
                onTap: onTap,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 10 : 12,
                    vertical: widget.compact ? 9 : 11,
                  ),
                  child: Row(
                    children: [
                      SquircleIconBadge(
                        icon: icon,
                        color: accentColor,
                        backgroundColor: accentBg,
                        size: widget.compact ? 32 : 36,
                        iconSize: widget.compact ? 16 : 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (trailingExtra != null) ...[
              Container(width: 1, height: 28, color: colors.cardBorder),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: trailingExtra,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Modal adaptive sheet wrapper exposing external TrueNAS install & docs
/// resources from Settings.
class TrueNasInstallResourcesSheet extends StatelessWidget {
  const TrueNasInstallResourcesSheet({
    super.key,
    this.onTryDemo,
    this.onOpenUrl,
  });

  final VoidCallback? onTryDemo;
  final Future<bool> Function(Uri uri)? onOpenUrl;

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onTryDemo,
    Future<bool> Function(Uri uri)? onOpenUrl,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => TrueNasInstallResourcesSheet(
        onTryDemo: onTryDemo,
        onOpenUrl: onOpenUrl,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PoolDeckSheetScaffold(
      key: const Key('truenas_install_resources_sheet'),
      title: l10n.onbInstallResourcesTitle,
      accessScope: SheetAccessScope.localClientOnly,
      icon: Icons.menu_book_rounded,
      body: TrueNasInstallResourcesBody(onOpenUrl: onOpenUrl),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.uiClose),
        ),
        if (onTryDemo != null)
          FilledButton.icon(
            key: const Key('install_guide_try_demo_btn'),
            onPressed: () {
              Navigator.of(context).pop();
              onTryDemo?.call();
            },
            icon: const Icon(Icons.science_rounded, size: 16),
            label: Text(l10n.onbTryBuiltInDemoFirst),
          ),
      ],
    );
  }
}

/// Shared Settings entry exposing PoolDeck's public Privacy Policy inside the
/// app (required for Google Play compliance alongside the store listing URL).
class PoolDeckPrivacyPolicyTile extends StatelessWidget {
  const PoolDeckPrivacyPolicyTile({
    super.key,
    this.onOpenUrl,
  });

  static final Uri privacyPolicyUri = Uri.parse(
    'https://github.com/BeingNoAbility/PoolDeck/blob/main/PRIVACY.md',
  );

  final Future<bool> Function(Uri uri)? onOpenUrl;

  Future<void> _openPrivacyPolicy(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    var opened = false;
    try {
      final override = onOpenUrl;
      if (override != null) {
        opened = await override(privacyPolicyUri);
      } else {
        final dashVm =
            Provider.of<DashboardViewModel?>(context, listen: false);
        if (dashVm != null) {
          opened = await dashVm.openExternalUrl(privacyPolicyUri);
        }
      }
    } catch (_) {
      opened = false;
    }
    if (opened) return;
    try {
      await Clipboard.setData(ClipboardData(text: privacyPolicyUri.toString()));
    } catch (_) {
      // Ignore clipboard failures on restricted headless bindings.
    }
    if (messenger != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.onbLinkCopiedFallback)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      key: const Key('settings_privacy_policy_btn'),
      leading: const Icon(Icons.privacy_tip_outlined),
      title: Text(l10n.settingsPrivacyPolicy),
      subtitle: Text(l10n.settingsPrivacyPolicySubtitle),
      trailing: const Icon(Icons.open_in_new_rounded, size: 18),
      onTap: () => _openPrivacyPolicy(context),
    );
  }
}
