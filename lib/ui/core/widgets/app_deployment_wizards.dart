import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/syncthing_models.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/syncthing_peer_backup_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/container_live_logs_sheet.dart';
import 'package:pooldeck/ui/core/widgets/installed_app_edit_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/storage_mount_picker.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

part 'installed_app_card.dart';
part 'install_curated_app_dialog.dart';
part 'tailscale_remote_wizard_dialog.dart';
part 'syncthing_peer_backup_dialog.dart';

IconData iconForCuratedApp(CuratedAppId id) => switch (id) {
      CuratedAppId.tailscale => Icons.vpn_lock_rounded,
      CuratedAppId.zerotier => Icons.hub_rounded,
      CuratedAppId.immich => Icons.photo_library_rounded,
      CuratedAppId.jellyfin => Icons.movie_creation_rounded,
      CuratedAppId.qbittorrent => Icons.downloading_rounded,
      CuratedAppId.syncthing => Icons.enhanced_encryption_rounded,
      CuratedAppId.filebrowser => Icons.folder_open_rounded,
      CuratedAppId.openlist => Icons.cloud_sync_rounded,
    };

String descriptionForCuratedApp(AppLocalizations l10n, CuratedAppId id) =>
    switch (id) {
      CuratedAppId.tailscale => l10n.appsDescTailscale,
      CuratedAppId.zerotier => l10n.appsDescZerotier,
      CuratedAppId.immich => l10n.appsDescImmich,
      CuratedAppId.jellyfin => l10n.appsDescJellyfin,
      CuratedAppId.qbittorrent => l10n.appsDescQbittorrent,
      CuratedAppId.syncthing => l10n.appsDescSyncthing,
      CuratedAppId.filebrowser => l10n.appsDescFilebrowser,
      CuratedAppId.openlist => l10n.appsDescOpenlist,
    };

String labelForCategory(AppLocalizations l10n, CloudServiceCategory cat) =>
    switch (cat) {
      CloudServiceCategory.remoteAccess => l10n.catRemoteAccess,
      CloudServiceCategory.photoLibrary => l10n.catPhotoLibrary,
      CloudServiceCategory.mediaCenter => l10n.catMediaCenter,
      CloudServiceCategory.encryptedPeerBackup => l10n.catPeerBackup,
      CloudServiceCategory.webFiles => l10n.catWebFiles,
      CloudServiceCategory.opsAndSecurity => l10n.catOpsAndSecurity,
    };

IconData iconForCategory(CloudServiceCategory cat) => switch (cat) {
      CloudServiceCategory.remoteAccess => Icons.vpn_lock_rounded,
      CloudServiceCategory.photoLibrary => Icons.photo_library_rounded,
      CloudServiceCategory.mediaCenter => Icons.movie_creation_rounded,
      CloudServiceCategory.encryptedPeerBackup =>
        Icons.enhanced_encryption_rounded,
      CloudServiceCategory.webFiles => Icons.folder_open_rounded,
      CloudServiceCategory.opsAndSecurity => Icons.monitor_heart_outlined,
    };

/// Guided 1-click banner shown when TrueNAS Docker Apps Engine has no pool yet.
class AppsPoolSetupBanner extends StatefulWidget {
  const AppsPoolSetupBanner({super.key});

  @override
  State<AppsPoolSetupBanner> createState() => _AppsPoolSetupBannerState();
}

class _AppsPoolSetupBannerState extends State<AppsPoolSetupBanner> {
  String? _selectedPool;

  Future<void> _initializePool(
    BuildContext context,
    DashboardViewModel vm,
    String poolName,
  ) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.curatedAppsUseCase.buildConfigureAppsPoolPlan(poolName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.configureAppsPool(poolName),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final pools = vm.snapshot?.pools ?? const <PoolSummary>[];
    if (pools.isEmpty) return const SizedBox.shrink();

    final effectivePool =
        pools.any((p) => p.dto.name == _selectedPool) ? _selectedPool! : pools.first.dto.name;

    return Card(
      color: context.semanticColors.attention.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.widgets_outlined,
                  color: context.semanticColors.attention,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.appsPoolUnconfiguredTitle,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              l10n.appsPoolUnconfiguredBody,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: effectivePool,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: l10n.appsPoolSelectLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: pools
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.dto.name,
                            child: Text(p.dto.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedPool = v);
                    },
                  ),
                ),
                FilledButton.icon(
                  key: const Key('apps_init_pool_btn'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _initializePool(context, vm, effectivePool),
                  icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                  label: Text(l10n.appsPoolEnableAction),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Brand-neutral compact status strip for configuring remote NAS access.
///
/// Replaces the former Tailscale-branded hero banner so Tailscale, ZeroTier,
/// WireGuard, EasyTier, DDNS, and custom domains are treated as equals.
class RemoteAccessStatusStrip extends StatelessWidget {
  const RemoteAccessStatusStrip({
    super.key,
    required this.onExploreRemoteOptions,
  });

  final VoidCallback onExploreRemoteOptions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final prefs = Provider.of<AppPreferencesViewModel?>(context);
    final profile = vm.snapshot?.serverProfile;
    final remoteHost = profile?.remoteDisplayAddress ?? '';
    final hasRemote = remoteHost.isNotEmpty;
    if (!hasRemote && (prefs?.remoteBannerDismissed == true || prefs?.isProMode == true)) {
      return const SizedBox.shrink();
    }

    return Container(
      key: const Key('remote_access_status_strip'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: hasRemote
            ? colors.healthyContainer.withValues(alpha: 0.45)
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasRemote
              ? colors.healthy.withValues(alpha: 0.35)
              : colors.cardBorder,
        ),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasRemote
                    ? Icons.check_circle_rounded
                    : Icons.vpn_lock_rounded,
                size: 18,
                color: hasRemote ? colors.healthy : theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  hasRemote
                      ? l10n.appsRemoteConfiguredBadge(remoteHost)
                      : (AppLocalizations.of(context).appWizConfigureEncryptedRemoteAccessFor),
                  key: hasRemote
                      ? const Key('remote_endpoint_configured_chip')
                      : null,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: hasRemote ? colors.healthy : null,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (!hasRemote)
                FilledButton.tonalIcon(
                  key: const Key('remote_strip_pick_vpn_btn'),
                  onPressed: onExploreRemoteOptions,
                  icon: const Icon(Icons.hub_outlined, size: 16),
                  label: Text(AppLocalizations.of(context).appWizBrowseMeshVpns),
                ),
              OutlinedButton.icon(
                key: const Key('remote_strip_bind_endpoint_btn'),
                onPressed: () => RemoteEndpointBindingSheet.show(context),
                icon: const Icon(Icons.link_rounded, size: 16),
                label: Text(
                  hasRemote
                      ? l10n.appsRemoteManageAction
                      : (AppLocalizations.of(context).appWizBindRemoteAddress),
                ),
              ),
              if (!hasRemote && prefs != null)
                IconButton(
                  key: const Key('remote_strip_dismiss_btn'),
                  tooltip: AppLocalizations.of(context).appWizDismiss,
                  visualDensity: VisualDensity.compact,
                  onPressed: prefs.dismissRemoteBanner,
                  icon: const Icon(Icons.close_rounded, size: 16),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Brand-neutral sheet for binding any remote IP / VPN hostname / DDNS domain
/// (with optional custom port) to the active PoolDeck server profile without
/// forcing installation of any specific VPN container.
class RemoteEndpointBindingSheet extends StatefulWidget {
  const RemoteEndpointBindingSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => const RemoteEndpointBindingSheet(),
    );
  }

  @override
  State<RemoteEndpointBindingSheet> createState() =>
      _RemoteEndpointBindingSheetState();
}

class _RemoteEndpointBindingSheetState
    extends State<RemoteEndpointBindingSheet> {
  late final TextEditingController _remoteCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile =
        context.read<DashboardViewModel>().snapshot?.serverProfile;
    _remoteCtrl =
        TextEditingController(text: profile?.remoteDisplayAddress ?? '');
  }

  @override
  void dispose() {
    _remoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final vm = context.read<DashboardViewModel>();
    final raw = _remoteCtrl.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await vm.saveRemoteEndpoint(remoteHost: raw);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            raw.isEmpty
                ? (AppLocalizations.of(context).appWizRemoteEndpointCleared)
                : (AppLocalizations.of(context).appWizRemoteEndpointSavedForAutomatic),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).appWizBindRemoteAccessEndpoint,
      subtitle: AppLocalizations.of(context).appWizWorksWithTailscaleZerotierWireguard,
      icon: Icons.vpn_lock_rounded,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton.icon(
          key: const Key('remote_binding_save_btn'),
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined, size: 16),
          label: Text(AppLocalizations.of(context).appWizSaveEndpoint),
        ),
      ],
      body: Column(
        key: const Key('remote_endpoint_binding_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('remote_binding_host_input'),
            controller: _remoteCtrl,
            autofocus: true,
            onSubmitted: (_) => _saving ? null : _save(),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).appWizRemoteHostnameOrVpnIp,
              hintText: AppLocalizations.of(context).appWizEG1008842,
              prefixIcon: const Icon(Icons.public_rounded),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            AppLocalizations.of(context).appWizLeaveBlankToRemoveThe,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Best-effort local IANA timezone detection so deployed containers default to
/// the user's actual timezone (e.g. `Asia/Shanghai`) instead of hardcoded `UTC`.
String detectLocalIanaTimezone() {
  final envTz = Platform.environment['TZ']?.trim();
  if (envTz != null && envTz.contains('/')) return envTz;
  try {
    final etcTz = File('/etc/timezone');
    if (etcTz.existsSync()) {
      final line = etcTz.readAsStringSync().trim();
      if (line.contains('/')) return line;
    }
  } catch (_) {}
  final offsetHours = DateTime.now().timeZoneOffset.inHours;
  return switch (offsetHours) {
    8 => 'Asia/Shanghai',
    9 => 'Asia/Tokyo',
    7 => 'Asia/Bangkok',
    1 => 'Europe/Berlin',
    2 => 'Europe/Helsinki',
    -5 => 'America/New_York',
    -6 => 'America/Chicago',
    -7 => 'America/Denver',
    -8 => 'America/Los_Angeles',
    _ => 'UTC',
  };
}

/// Pinned post-install connection & initial credentials card shown immediately
/// after deploying an audited Custom Compose app so users never lose generated
/// passwords (FileBrowser / PhotoPrism / Syncthing) and can launch in 1 click.
class AppInstallSuccessBanner extends StatelessWidget {
  const AppInstallSuccessBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DashboardViewModel>();
    final info = vm.recentInstallSuccess;
    if (info == null) return const SizedBox.shrink();
    final healthy = context.semanticColors.healthy;

    return Card(
      key: const Key('app_install_success_card'),
      margin: const EdgeInsets.only(bottom: 16),
      color: healthy.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: healthy.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.celebration_rounded, color: healthy, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).appWizInstalledSuccessfully((info.displayName).toString(), (info.appName).toString()),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: healthy,
                        ),
                  ),
                ),
                IconButton(
                  tooltip: AppLocalizations.of(context).appWizDismiss70af,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: vm.dismissRecentInstallSuccess,
                ),
              ],
            ),
            if (info.portalUrl != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SelectableText(
                    info.portalUrl!,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontFamilyFallback: [
                        'Roboto',
                        'DejaVu Sans Mono',
                        'sans-serif',
                      ],
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('app_install_success_open_btn'),
                    onPressed: () {
                      final uri = Uri.tryParse(info.portalUrl!);
                      if (uri != null) vm.openNativeWebUi(uri);
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).appWizOpenAppNow),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: info.portalUrl!));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(AppLocalizations.of(context).appWizCopiedAppUrl),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).appWizCopyUrl),
                  ),
                ],
              ),
            ],
            if (info.credentials.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context).appWizGeneratedInitialCredentialsShownOnce,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 6),
                    for (final entry in info.credentials.entries)
                      Row(
                        children: [
                          Text(
                            '${entry.key}: ',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Expanded(
                            child: SelectableText(
                              entry.value,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontFamilyFallback: [
                                  'Roboto',
                                  'DejaVu Sans Mono',
                                  'sans-serif',
                                ],
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: AppLocalizations.of(context).appWizCopy,
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: entry.value),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppLocalizations.of(context).appWizCopied((entry.key).toString()),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
            if (info.clientHint.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                info.clientHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

