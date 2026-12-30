import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/app_runtime_info.dart';
import 'package:pooldeck/domain/use_cases/app_version_comparator.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_markdown_view.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_status_banners.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shared Settings / Device / Onboarding About & Zero-Telemetry Update Check
/// card (FEAT-01).
///
/// Strictly on-demand: NEVER triggers any network call in `initState` or
/// `build`. Network update checks execute only when the user explicitly taps
/// the "Check for Updates" button on non-Play builds.
class PoolDeckAboutAndUpdateTile extends StatefulWidget {
  const PoolDeckAboutAndUpdateTile({
    super.key,
    this.runtimeInfoProvider,
    this.updateChecker,
    this.onOpenUrl,
  });

  final AppRuntimeInfoProvider? runtimeInfoProvider;
  final AppUpdateChecker? updateChecker;
  final Future<bool> Function(Uri uri)? onOpenUrl;

  @override
  State<PoolDeckAboutAndUpdateTile> createState() =>
      _PoolDeckAboutAndUpdateTileState();
}

class _PoolDeckAboutAndUpdateTileState
    extends State<PoolDeckAboutAndUpdateTile> {
  AppRuntimeInfo? _runtimeInfo;
  AppRuntimeInfoProvider? _loadedFromProvider;
  bool _checking = false;
  AppUpdateCheckResult? _lastResult;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = widget.runtimeInfoProvider ??
        Provider.of<AppRuntimeInfoProvider?>(context, listen: false);
    if (!identical(provider, _loadedFromProvider)) {
      _loadedFromProvider = provider;
      _loadRuntimeInfo(provider);
    }
  }

  @override
  void didUpdateWidget(covariant PoolDeckAboutAndUpdateTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.runtimeInfoProvider, oldWidget.runtimeInfoProvider)) {
      final provider = widget.runtimeInfoProvider ??
          Provider.of<AppRuntimeInfoProvider?>(context, listen: false);
      _loadedFromProvider = provider;
      _loadRuntimeInfo(provider);
    }
  }

  Future<void> _loadRuntimeInfo(AppRuntimeInfoProvider? provider) async {
    if (provider == null) {
      _runtimeInfo ??= const AppRuntimeInfo(version: '');
      return;
    }
    try {
      final loaded = await provider.load();
      if (!mounted) return;
      setState(() => _runtimeInfo = loaded);
    } catch (_) {
      if (!mounted) return;
      setState(() => _runtimeInfo ??= const AppRuntimeInfo(version: ''));
    }
  }

  void _ensureTileVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  Future<void> _runManualUpdateCheck(
    AppRuntimeInfo info,
    AppUpdateChecker checker,
  ) async {
    if (_checking || info.isPlayStoreBuild) return;
    setState(() => _checking = true);
    try {
      final result = await checker.checkForUpdates(info);
      if (!mounted) return;
      setState(() {
        _lastResult = result;
        _checking = false;
      });
      _ensureTileVisible();
      if (result.hasUpdate && result.latestRelease != null) {
        await _openReleaseNotesSheet(
          context,
          info: info,
          release: result.latestRelease!,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _lastResult = AppUpdateCheckResult.networkError(
          currentVersion: info.version,
        );
        _checking = false;
      });
      _ensureTileVisible();
    }
  }

  Future<void> _openReleaseNotesSheet(
    BuildContext context, {
    required AppRuntimeInfo info,
    required AppReleaseInfo release,
  }) =>
      showPoolDeckActionSheet<void>(
        context: context,
        desktopWidth: 560,
        builder: (_) => _PoolDeckUpdateAvailableSheet(
          currentInfo: info,
          release: release,
          onOpenUrl: widget.onOpenUrl,
        ),
      );

  String _channelBadgeLabel(AppRuntimeInfo info) {
    if (info.isPlayStoreBuild) return 'Google Play';
    final raw = info.distributionChannel.trim().toLowerCase();
    if (raw == 'github') return 'GitHub';
    if (raw.isEmpty) return '';
    return raw[0].toUpperCase() + raw.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final info = _runtimeInfo ?? const AppRuntimeInfo(version: '');
    final checker = widget.updateChecker ??
        Provider.of<AppUpdateChecker?>(context, listen: false);
    final channelLabel = _channelBadgeLabel(info);

    return Padding(
      key: const Key('pooldeck_about_and_update_tile'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PoolDeckLogo(size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.settingsAbout,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (channelLabel.isNotEmpty)
                          SoftBadgePill(
                            key: const Key('about_channel_badge'),
                            label: channelLabel,
                            color: colors.neutralBadge,
                          ),
                      ],
                    ),
                    if (info.displayVersion.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${l10n.settingsAppVersionLabel}: ${info.displayVersion}',
                        key: const Key('about_version_line'),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      l10n.settingsAboutBody,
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
          if (info.isPlayStoreBuild)
            _buildPlayManagedNotice(theme, colors, l10n)
          else
            _buildManualUpdateSection(context, theme, colors, l10n, info, checker),
        ],
      ),
    );
  }

  Widget _buildPlayManagedNotice(
    ThemeData theme,
    PoolDeckSemanticColors colors,
    AppLocalizations l10n,
  ) =>
      Container(
        key: const Key('about_play_managed_note'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.neutralBadgeContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Row(
          children: [
            Icon(
              Icons.verified_outlined,
              size: 16,
              color: colors.neutralBadge,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.settingsUpdatesManagedByPlay,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.neutralBadge,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildManualUpdateSection(
    BuildContext context,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    AppLocalizations l10n,
    AppRuntimeInfo info,
    AppUpdateChecker? checker,
  ) {
    final result = _lastResult;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const Key('settings_check_updates_btn'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 44),
              ),
              onPressed: (_checking || checker == null)
                  ? null
                  : () => _runManualUpdateCheck(info, checker),
              icon: _checking
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.system_update_alt_rounded, size: 17),
              label: Text(
                _checking
                    ? l10n.settingsCheckingForUpdates
                    : l10n.settingsCheckForUpdates,
              ),
            ),
            if (result != null && result.hasUpdate && result.latestRelease != null)
              FilledButton.tonalIcon(
                key: const Key('settings_view_update_notes_btn'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(44, 44),
                ),
                onPressed: () => _openReleaseNotesSheet(
                  context,
                  info: info,
                  release: result.latestRelease!,
                ),
                icon: const Icon(Icons.new_releases_outlined, size: 17),
                label: Text(l10n.settingsUpdateReleaseNotes),
              ),
          ],
        ),
        if (result != null) ...[
          const SizedBox(height: 10),
          _buildUpdateStatusBanner(theme, colors, l10n, result),
        ],
        const SizedBox(height: 8),
        Row(
          key: const Key('about_zero_telemetry_note'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.privacy_tip_outlined,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                l10n.settingsUpdateZeroTelemetryNote,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildUpdateStatusBanner(
    ThemeData theme,
    PoolDeckSemanticColors colors,
    AppLocalizations l10n,
    AppUpdateCheckResult result,
  ) {
    final (Color fg, Color bg, IconData icon, String message) =
        switch (result.status) {
      AppUpdateCheckStatus.upToDate => (
          colors.healthy,
          colors.healthyContainer,
          Icons.check_circle_outline_rounded,
          l10n.settingsUpToDate,
        ),
      AppUpdateCheckStatus.updateAvailable => (
          colors.attention,
          colors.attentionContainer,
          Icons.system_update_alt_rounded,
          l10n.settingsUpdateAvailableSubtitle(
            result.latestRelease?.version ?? '',
          ),
        ),
      AppUpdateCheckStatus.managedByPlayStore => (
          colors.neutralBadge,
          colors.neutralBadgeContainer,
          Icons.verified_outlined,
          l10n.settingsUpdatesManagedByPlay,
        ),
      AppUpdateCheckStatus.rateLimited => (
          colors.attention,
          colors.attentionContainer,
          Icons.hourglass_top_rounded,
          l10n.settingsUpdateRateLimited,
        ),
      AppUpdateCheckStatus.networkError => (
          colors.critical,
          colors.criticalContainer,
          Icons.wifi_off_rounded,
          l10n.settingsUpdateCheckFailed,
        ),
    };

    return Container(
      key: const Key('about_update_status_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PoolDeckUpdateAvailableSheet extends StatelessWidget {
  const _PoolDeckUpdateAvailableSheet({
    required this.currentInfo,
    required this.release,
    this.onOpenUrl,
  });

  final AppRuntimeInfo currentInfo;
  final AppReleaseInfo release;
  final Future<bool> Function(Uri uri)? onOpenUrl;

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)}';
  }

  Future<void> _openGithubRelease(BuildContext context, Uri uri) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    var opened = false;
    if (uri.scheme == 'https') {
      try {
        final override = onOpenUrl;
        if (override != null) {
          opened = await override(uri);
        } else {
          opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      } catch (_) {
        opened = false;
      }
    }
    if (opened) return;
    try {
      await Clipboard.setData(ClipboardData(text: uri.toString()));
    } catch (_) {
      // Ignore clipboard failures on restricted headless bindings.
    }
    messenger?.showSnackBar(
      SnackBar(content: Text(l10n.onbLinkCopiedFallback)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final releaseUri = release.releaseUri;
    final canLaunchRelease = releaseUri != null && releaseUri.scheme == 'https';
    final currentLabel = currentInfo.displayVersion.isNotEmpty
        ? currentInfo.displayVersion
        : currentInfo.version;
    final latestLabel = release.tagName.trim().isNotEmpty
        ? release.tagName.trim()
        : 'v${release.version}';
    final localizedNotes = release.localizedReleaseNotes(
      Localizations.localeOf(context).languageCode,
    );

    return PoolDeckSheetScaffold(
      title: l10n.settingsUpdateAvailableTitle,
      subtitle: l10n.settingsUpdateAvailableSubtitle(latestLabel),
      icon: Icons.system_update_alt_rounded,
      accessScope: SheetAccessScope.localClientOnly,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (currentLabel.isNotEmpty)
                SoftBadgePill(
                  label: l10n.settingsUpdateCurrentVersion(currentLabel),
                  color: colors.neutralBadge,
                ),
              SoftBadgePill(
                label: l10n.settingsUpdateLatestVersion(latestLabel),
                color: colors.healthy,
              ),
              if (release.publishedAt != null)
                SoftBadgePill(
                  label: l10n.settingsUpdatePublishedAt(
                    _formatDate(release.publishedAt!),
                  ),
                  color: colors.neutralBadge,
                ),
            ],
          ),
          if (localizedNotes.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              l10n.settingsUpdateReleaseNotes,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.cardBorder),
              ),
              child: PoolDeckMarkdownView(
                key: const Key('update_release_notes_markdown'),
                data: localizedNotes,
                onOpenUrl: onOpenUrl,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.uiClose),
        ),
        FilledButton.icon(
          key: const Key('update_open_github_release_btn'),
          onPressed: canLaunchRelease
              ? () => _openGithubRelease(context, releaseUri)
              : null,
          icon: const Icon(Icons.open_in_new_rounded, size: 17),
          label: Text(l10n.settingsOpenGithubRelease),
        ),
      ],
    );
  }
}

/// Compact pre-login version footer pill placed on Desktop & Mobile Onboarding
/// screens (NEVER on `_buildLockSurface`). Tapping opens the About & Update
/// sheet so users can inspect version or check for updates before signing in.
class PoolDeckVersionFooterBadge extends StatefulWidget {
  const PoolDeckVersionFooterBadge({
    super.key,
    this.runtimeInfoProvider,
    this.updateChecker,
    this.onOpenUrl,
  });

  final AppRuntimeInfoProvider? runtimeInfoProvider;
  final AppUpdateChecker? updateChecker;
  final Future<bool> Function(Uri uri)? onOpenUrl;

  @override
  State<PoolDeckVersionFooterBadge> createState() =>
      _PoolDeckVersionFooterBadgeState();
}

class _PoolDeckVersionFooterBadgeState
    extends State<PoolDeckVersionFooterBadge> {
  AppRuntimeInfo? _runtimeInfo;
  AppRuntimeInfoProvider? _loadedFromProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = widget.runtimeInfoProvider ??
        Provider.of<AppRuntimeInfoProvider?>(context, listen: false);
    if (!identical(provider, _loadedFromProvider)) {
      _loadedFromProvider = provider;
      _load(provider);
    }
  }

  Future<void> _load(AppRuntimeInfoProvider? provider) async {
    if (provider == null) return;
    try {
      final info = await provider.load();
      if (!mounted) return;
      setState(() => _runtimeInfo = info);
    } catch (_) {
      // Fall back gracefully to generic About label.
    }
  }

  void _openAboutSheet(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => PoolDeckSheetScaffold(
        title: l10n.settingsAbout,
        icon: Icons.info_outline_rounded,
        accessScope: SheetAccessScope.localClientOnly,
        body: PoolDeckAboutAndUpdateTile(
          runtimeInfoProvider: widget.runtimeInfoProvider,
          updateChecker: widget.updateChecker,
          onOpenUrl: widget.onOpenUrl,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.uiClose),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final versionText = _runtimeInfo?.displayVersion ?? '';
    final label = versionText.isNotEmpty
        ? '${l10n.appTitle} $versionText'
        : l10n.settingsAbout;

    return TextButton.icon(
      key: const Key('onboarding_version_footer_badge'),
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: colors.neutralBadge,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      onPressed: () => _openAboutSheet(context),
      icon: const Icon(Icons.info_outline_rounded, size: 15),
      label: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: colors.neutralBadge,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
    );
  }
}
