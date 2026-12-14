import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/domain/use_cases/syncthing_peer_backup_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/core/widgets/container_live_logs_sheet.dart';
import 'package:pooldeck/ui/core/widgets/installed_app_edit_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/storage_mount_picker.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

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
      CuratedAppId.qbittorrent => l10n.localeName.startsWith('zh')
          ? '纯净 BT / PT 下载器，直接保存到你的共享空间（底层走 TrueNAS 官方目录）。'
          : 'Clean BT / PT downloader saving straight to your Shared Space (powered by Official TrueNAS Catalog).',
      CuratedAppId.syncthing => l10n.appsDescSyncthing,
      CuratedAppId.filebrowser => l10n.appsDescFilebrowser,
      CuratedAppId.openlist => l10n.localeName.startsWith('zh')
          ? '多网盘聚合与 WebDAV 挂载入口，将本地 NAS 文件夹与云盘统一展示。'
          : 'Aggregate cloud drives and WebDAV alongside your local NAS folders in one web portal.',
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
        title: plan.title,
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final profile = vm.snapshot?.serverProfile;
    final remoteHost = profile?.remoteDisplayAddress ?? '';
    final hasRemote = remoteHost.isNotEmpty;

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
                      : (isZh
                          ? '配置加密远程回家，离家自动无缝切换（支持 Tailscale / ZeroTier / WireGuard / 自有域名）'
                          : 'Configure encrypted remote access for automatic LAN/Remote failover (Tailscale, ZeroTier, WireGuard, or custom domain).'),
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
                  label: Text(isZh ? '选择组网方案' : 'Browse Mesh VPNs'),
                ),
              OutlinedButton.icon(
                key: const Key('remote_strip_bind_endpoint_btn'),
                onPressed: () => RemoteEndpointBindingSheet.show(context),
                icon: const Icon(Icons.link_rounded, size: 16),
                label: Text(
                  hasRemote
                      ? l10n.appsRemoteManageAction
                      : (isZh ? '直接填远程地址' : 'Bind Remote Address'),
                ),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
                ? (isZh ? '已清除远程地址' : 'Remote endpoint cleared')
                : (isZh
                    ? '远程地址已保存，离家后将自动加密切换连接'
                    : 'Remote endpoint saved for automatic encrypted failover.'),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return PoolDeckSheetScaffold(
      title: isZh ? '绑定远程访问地址' : 'Bind Remote Access Endpoint',
      subtitle: isZh
          ? '适用于 Tailscale / ZeroTier / WireGuard / EasyTier / DDNS / 反向代理，不绑定特定厂商'
          : 'Works with Tailscale, ZeroTier, WireGuard, DDNS, or reverse proxies — vendor-neutral',
      icon: Icons.vpn_lock_rounded,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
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
          label: Text(isZh ? '保存远程地址' : 'Save Endpoint'),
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
              labelText: isZh
                  ? '远程主机名或 VPN IP（留空可清除）'
                  : 'Remote Hostname or VPN IP (empty to clear)',
              hintText: isZh
                  ? '例如 100.88.42.10 或 nas.example.com:8443'
                  : 'e.g. 100.88.42.10 or nas.example.com:8443',
              prefixIcon: const Icon(Icons.public_rounded),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isZh
                ? '留空保存即可清除已绑定的远程地址；如需在 NAS 上部署组网容器，可在「精选场景 → 远程回家」选择 Tailscale 或 ZeroTier。'
                : 'Leave blank to remove the remote endpoint. To deploy a mesh VPN on TrueNAS, pick Tailscale or ZeroTier under Curated → Remote Access.',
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
                    isZh
                        ? '${info.displayName}（${info.appName}）安装成功！'
                        : '${info.displayName} ("${info.appName}") Installed Successfully!',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: healthy,
                        ),
                  ),
                ),
                IconButton(
                  tooltip: isZh ? '关闭提示' : 'Dismiss',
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
                    label: Text(isZh ? '立即打开应用' : 'Open App Now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: info.portalUrl!));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(isZh ? '已复制应用网址' : 'Copied app URL'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(isZh ? '复制网址' : 'Copy URL'),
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
                      isZh
                          ? '初始登录凭证（仅在本次安装后显示，请及时保存）：'
                          : 'Generated Initial Credentials (shown once — save safely):',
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
                            tooltip: isZh ? '复制' : 'Copy',
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: entry.value),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    isZh
                                        ? '已复制 ${entry.key}'
                                        : 'Copied ${entry.key}',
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

/// Interactive status & control card for an installed TrueNAS Docker app.
class InstalledAppCard extends StatelessWidget {
  const InstalledAppCard({
    super.key,
    required this.app,
  });

  final InstalledAppDto app;

  Future<void> _toggle(
    BuildContext context,
    DashboardViewModel vm,
    bool start,
  ) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.curatedAppsUseCase.buildToggleAppPlan(
      app: app,
      start: start,
    );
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
        title: plan.title,
        progressStream: start ? vm.startApp(app.name) : vm.stopApp(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
      final current = vm.snapshot?.installedApps
          .where((a) => a.name == app.name)
          .firstOrNull;
      if (current != null && current.isDeploying) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (context.mounted) await vm.refresh();
      }
    }
  }

  Future<void> _delete(BuildContext context, DashboardViewModel vm) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.curatedAppsUseCase.buildDeleteAppPlan(app: app);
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
        title: plan.title,
        progressStream: vm.deleteApp(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _redeploy(BuildContext context, DashboardViewModel vm) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.curatedAppsUseCase.buildRedeployAppPlan(app);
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
        title: plan.title,
        progressStream: vm.redeployApp(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _upgrade(BuildContext context, DashboardViewModel vm) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final summary = await vm.fetchAppUpgradeSummary(app.name);
    if (!context.mounted) return;
    final basePlan = vm.curatedAppsUseCase.buildUpgradeAppPlan(app);
    final plan = (summary != null && summary.changelog.trim().isNotEmpty)
        ? ExecutionPlan(
            title: basePlan.title,
            summary: basePlan.summary,
            steps: basePlan.steps,
            warnings: [
              ...basePlan.warnings,
              if (summary.upgradeHumanVersion.isNotEmpty)
                'Target version: ${summary.upgradeHumanVersion}',
              summary.changelog.trim(),
            ],
          )
        : basePlan;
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
        title: plan.title,
        progressStream: vm.upgradeApp(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _rollback(BuildContext context, DashboardViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final versions = await vm.fetchAppRollbackVersions(app.name);
    if (!context.mounted) return;
    if (versions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh ? '该应用暂无可回滚的历史版本。' : 'No rollback versions available for this app.',
          ),
        ),
      );
      return;
    }
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(isZh ? '选择回滚版本 (${app.name})' : 'Select Rollback Version'),
        children: [
          for (final v in versions)
            SimpleDialogOption(
              key: Key('rollback_version_$v'),
              onPressed: () => Navigator.of(ctx).pop(v),
              child: Text(v),
            ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.catalogSchemaExtractor.buildRollbackPlan(
      appName: app.name,
      targetVersion: chosen,
    );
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
        title: PoolDeckZhLocalizer.localizePlan(plan, isZh: isZh).title,
        progressStream: vm.rollbackApp(appName: app.name, appVersion: chosen),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _convertToCustom(
    BuildContext context,
    DashboardViewModel vm,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.catalogSchemaExtractor.buildConvertToCustomPlan(app.name);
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
        title: PoolDeckZhLocalizer.localizePlan(plan, isZh: isZh).title,
        progressStream: vm.convertAppToCustom(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _checkOrPullImages(
    BuildContext context,
    DashboardViewModel vm,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final outdated = await vm.checkOutdatedAppImages(app.name);
    if (!context.mounted) return;
    if (outdated.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh ? '「${app.name}」的容器镜像已是最新版本。' : '"${app.name}" images are already up to date.',
          ),
        ),
      );
      return;
    }
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.catalogSchemaExtractor.buildPullImagesPlan(
      appName: app.name,
      outdatedImages: outdated,
    );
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
        title: PoolDeckZhLocalizer.localizePlan(plan, isZh: isZh).title,
        progressStream: vm.pullAppImagesAndRedeploy(app.name, redeploy: true),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _showLogsSheet(
    BuildContext context,
    DashboardViewModel vm,
  ) {
    return ContainerLiveLogsSheet.show(context, appName: app.name);
  }

  Future<void> _editCustomUrl(
    BuildContext context,
    DashboardViewModel vm,
  ) async {
    final l10n = AppLocalizations.of(context);
    final current = vm.customAppUrls[app.name] ?? '';
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _EditCustomAppUrlDialog(
        title: l10n.appCustomUrlDialogTitle(app.name),
        hintText: l10n.appCustomUrlInputHint,
        initialUrl: current,
      ),
    );
    if (updated != null && context.mounted) {
      await vm.saveCustomAppUrl(appName: app.name, url: updated);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.appCustomUrlSavedNotice(app.name))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final readOnly = vm.isReadOnlySession;
    final stateColor = switch (app.state) {
      'RUNNING' => context.semanticColors.healthy,
      'DEPLOYING' || 'STOPPING' => context.semanticColors.attention,
      'CRASHED' => context.semanticColors.critical,
      _ => Theme.of(context).colorScheme.onSurfaceVariant,
    };

    final portalUrl = vm.effectivePortalUrlFor(app);
    final hasCustomUrl = (vm.customAppUrls[app.name] ?? '').isNotEmpty;
    final detectedServices = vm.detectedMatchesForApp(app);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.apps_rounded, color: stateColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    app.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    PoolDeckZhLocalizer.localizeAppState(
                      app.state,
                      isZh: Localizations.localeOf(context).languageCode == 'zh',
                    ),
                    key: Key('app_state_${app.name}'),
                    style: TextStyle(
                      color: stateColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            if (app.version.isNotEmpty || app.usedPorts.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (app.version.isNotEmpty) app.version,
                  if (app.usedPorts.isNotEmpty)
                    (Localizations.localeOf(context).languageCode == 'zh'
                        ? '端口 ${app.usedPorts.join(', ')}'
                        : 'Port ${app.usedPorts.join(', ')}'),
                  if (app.customApp)
                    (Localizations.localeOf(context).languageCode == 'zh'
                        ? '自定义 Compose'
                        : 'Custom Compose')
                  else
                    (Localizations.localeOf(context).languageCode == 'zh'
                        ? 'TrueNAS 官方'
                        : 'TrueNAS Official'),
                ].join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
            if (detectedServices.isNotEmpty || app.upgradeAvailable) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (app.upgradeAvailable)
                    Chip(
                      key: Key('app_upgrade_badge_${app.name}'),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        Icons.system_update_alt_rounded,
                        size: 14,
                        color: context.semanticColors.attention,
                      ),
                      label: Text(
                        l10n.appUpdateAvailableBadge,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.semanticColors.attention,
                        ),
                      ),
                    ),
                  for (final match in detectedServices.take(5))
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        match.displayLabel,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (app.isRunning && portalUrl != null)
                  FilledButton.tonalIcon(
                    key: Key('app_open_url_${app.name}'),
                    onPressed: () {
                      final uri = Uri.tryParse(portalUrl);
                      if (uri != null) vm.openNativeWebUi(uri);
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(l10n.appsOpenWebUiAction),
                  ),
                OutlinedButton.icon(
                  key: Key('app_bind_url_${app.name}'),
                  onPressed: () => _editCustomUrl(context, vm),
                  icon: Icon(
                    hasCustomUrl ? Icons.link_rounded : Icons.add_link_rounded,
                    size: 16,
                  ),
                  label: Text(l10n.appBindCustomUrlAction),
                ),
                OutlinedButton.icon(
                  key: Key('app_toggle_${app.name}'),
                  onPressed: (app.isDeploying || readOnly)
                      ? null
                      : () => _toggle(context, vm, !app.isRunning),
                  icon: Icon(
                    app.isRunning
                        ? Icons.stop_circle_outlined
                        : Icons.play_arrow_rounded,
                    size: 16,
                  ),
                  label: Text(
                    app.isRunning ? l10n.appsStopAction : l10n.appsStartAction,
                  ),
                ),
                OutlinedButton.icon(
                  key: Key('app_restart_${app.name}'),
                  onPressed: (app.isDeploying || readOnly)
                      ? null
                      : () => _redeploy(context, vm),
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: Text(
                    Localizations.localeOf(context).languageCode == 'zh'
                        ? '重启'
                        : 'Restart',
                  ),
                ),
                if (app.upgradeAvailable)
                  FilledButton.icon(
                    key: Key('app_upgrade_${app.name}'),
                    onPressed: (app.isDeploying || readOnly)
                        ? null
                        : () => _upgrade(context, vm),
                    icon: const Icon(Icons.system_update_alt_rounded, size: 16),
                    label: Text(
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? '升级'
                          : 'Upgrade',
                    ),
                  ),
                TextButton.icon(
                  key: Key('app_logs_${app.name}'),
                  onPressed: () => _showLogsSheet(context, vm),
                  icon: const Icon(Icons.terminal_rounded, size: 16),
                  label: Text(
                    Localizations.localeOf(context).languageCode == 'zh'
                        ? '实时日志'
                        : 'Live Logs',
                  ),
                ),
                TextButton.icon(
                  key: Key('app_edit_${app.name}'),
                  onPressed: () =>
                      InstalledAppEditSheet.show(context, app: app),
                  icon: Icon(
                    app.customApp ? Icons.edit_note_rounded : Icons.tune_rounded,
                    size: 16,
                  ),
                  label: Text(
                    Localizations.localeOf(context).languageCode == 'zh'
                        ? (readOnly || !app.customApp ? '查看配置' : '编辑 YAML')
                        : (readOnly || !app.customApp
                            ? 'Config'
                            : 'Edit YAML'),
                  ),
                ),
                if (!app.customApp) ...[
                  TextButton.icon(
                    key: Key('app_rollback_${app.name}'),
                    onPressed: (app.isDeploying || readOnly)
                        ? null
                        : () => _rollback(context, vm),
                    icon: const Icon(Icons.history_rounded, size: 16),
                    label: Text(
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? '回滚'
                          : 'Rollback',
                    ),
                  ),
                  TextButton.icon(
                    key: Key('app_convert_custom_${app.name}'),
                    onPressed: (app.isDeploying || readOnly)
                        ? null
                        : () => _convertToCustom(context, vm),
                    icon: const Icon(Icons.code_rounded, size: 16),
                    label: Text(
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? '转 Compose'
                          : 'To Custom',
                    ),
                  ),
                ] else
                  TextButton.icon(
                    key: Key('app_pull_images_${app.name}'),
                    onPressed: (app.isDeploying || readOnly)
                        ? null
                        : () => _checkOrPullImages(context, vm),
                    icon: const Icon(Icons.cloud_download_outlined, size: 16),
                    label: Text(
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? '检查镜像更新'
                          : 'Check Images',
                    ),
                  ),
                TextButton.icon(
                  key: Key('app_delete_${app.name}'),
                  style: TextButton.styleFrom(
                    foregroundColor: context.semanticColors.critical,
                  ),
                  onPressed: (app.isDeploying || readOnly)
                      ? null
                      : () => _delete(context, vm),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(l10n.appsRemoveAction),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EditCustomAppUrlDialog extends StatefulWidget {
  const _EditCustomAppUrlDialog({
    required this.title,
    required this.hintText,
    required this.initialUrl,
  });

  final String title;
  final String hintText;
  final String initialUrl;

  @override
  State<_EditCustomAppUrlDialog> createState() =>
      _EditCustomAppUrlDialogState();
}

class _EditCustomAppUrlDialogState extends State<_EditCustomAppUrlDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialUrl);
  String? _schemeError;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final raw = _ctrl.text.trim();
    if (raw.isEmpty) {
      Navigator.of(context).pop('');
      return;
    }
    final hasScheme = raw.contains('://') ||
        RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(raw);
    if (hasScheme &&
        !raw.toLowerCase().startsWith('http://') &&
        !raw.toLowerCase().startsWith('https://')) {
      if (!mounted) return;
      final isZh = Localizations.localeOf(context).languageCode == 'zh';
      setState(() {
        _schemeError = isZh
            ? '仅允许 http:// 或 https:// 协议网址。'
            : 'Only http:// and https:// URLs are allowed.';
      });
      return;
    }
    Navigator.of(context).pop(raw);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: TextField(
          key: const Key('custom_app_url_input'),
          controller: _ctrl,
          autofocus: true,
          onChanged: (_) {
            if (_schemeError != null) setState(() => _schemeError = null);
          },
          decoration: InputDecoration(
            hintText: widget.hintText,
            errorText: _schemeError,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('custom_app_url_save_btn'),
          onPressed: _save,
          child: Text(isZh ? '保存网址' : 'Save URL'),
        ),
      ],
    );
  }
}

/// Guided wizard to deploy an audited Custom Docker Compose app (Immich, Jellyfin, FileBrowser).
class InstallCuratedAppDialog extends StatefulWidget {
  const InstallCuratedAppDialog({
    super.key,
    required this.template,
  });

  final CuratedAppTemplate template;

  @override
  State<InstallCuratedAppDialog> createState() =>
      _InstallCuratedAppDialogState();
}

class _InstallCuratedAppDialogState extends State<InstallCuratedAppDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _portCtrl;
  final _zeroTierNetCtrl = TextEditingController();
  String? _selectedMountPath;
  bool _enableHwTranscoding = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final vm = context.read<DashboardViewModel>();
    final usedPorts = vm.snapshot?.usedAppPorts ?? const <int>{};
    final suggestedPort = widget.template.defaultPort != null
        ? vm.curatedAppsUseCase
            .suggestAvailablePort(widget.template.defaultPort!, usedPorts)
        : 8085;
    _nameCtrl = TextEditingController(text: widget.template.defaultAppName);
    _portCtrl = TextEditingController(text: suggestedPort.toString());

    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
    final preferred = DatasetWritePolicy.defaultWritableSpace(datasets);
    _selectedMountPath = preferred?.dataset.mountpoint;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _portCtrl.dispose();
    _zeroTierNetCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final usedPorts = vm.snapshot?.usedAppPorts ?? const <int>{};
    final parsedPort = int.tryParse(_portCtrl.text.trim());
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];

    if (widget.template.needsMediaFolder && _selectedMountPath != null) {
      final eval = DatasetWritePolicy.evaluateMountPath(
        path: _selectedMountPath!,
        datasets: datasets,
      );
      if (!eval.isValidMntPath || eval.isProtected) {
        final isZh = Localizations.localeOf(context).languageCode == 'zh';
        setState(() {
          _validationError = eval.isProtected
              ? (isZh
                  ? '已拦截：所选路径属于「只读安全保护」数据集（含复杂原生 ACL），禁止自动改权。请改选可写空间。'
                  : 'Blocked automatic ACL mutation on Read-Only Protected dataset. Pick a writable space instead.')
              : 'Mount path must start with /mnt/ and cannot contain "..".';
        });
        return;
      }
    }

    final req = CuratedAppDeployRequest(
      templateId: widget.template.id,
      appName: _nameCtrl.text,
      dataMountPath: _selectedMountPath,
      hostPort: parsedPort,
      zeroTierNetworkId: _zeroTierNetCtrl.text.trim(),
      enableHardwareTranscoding: _enableHwTranscoding,
      timezone: detectLocalIanaTimezone(),
    );

    final built = vm.curatedAppsUseCase.buildCompose(
      req,
      usedPorts: usedPorts,
    );
    if (!built.isValid) {
      setState(() => _validationError = built.errorReason);
      return;
    }
    setState(() => _validationError = null);

    final plan = vm.curatedAppsUseCase.buildDeployAppPlan(
      template: widget.template,
      built: built,
      dataMountPath: _selectedMountPath,
      hostPort: parsedPort,
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: plan.title,
        progressStream: vm.deployCustomComposeApp(
          appName: built.sanitizedAppName,
          composeYaml: built.composeYaml,
          grantServiceUidMountPath: _selectedMountPath,
          serviceRunAsUid: widget.template.serviceRunAsUid,
          serviceRunAsGid: widget.template.serviceRunAsGid,
        ),
      ),
    );
    if (ok == true && mounted) {
      if (built.generatedApiKey != null && built.generatedApiKey!.isNotEmpty) {
        await vm.saveSyncthingApiKey(built.generatedApiKey!);
      }
      final activeHost = vm.snapshot?.endpoint.displayHost.split(':').first;
      final effectivePort = parsedPort ?? widget.template.defaultPort;
      final portalUrl = (activeHost != null &&
              activeHost.isNotEmpty &&
              effectivePort != null)
          ? 'http://$activeHost:$effectivePort'
          : null;
      if (!mounted) return;
      final isZh = Localizations.localeOf(context).languageCode == 'zh';
      vm.setRecentInstallSuccess(
        AppInstallSuccessInfo(
          appName: built.sanitizedAppName,
          displayName: widget.template.displayName,
          portalUrl: portalUrl,
          credentials: built.generatedCredentials,
          clientHint: PoolDeckZhLocalizer.localizeCuratedClientHint(
            widget.template.id.name,
            widget.template.officialClientHint,
            isZh: isZh,
          ),
        ),
      );
      await vm.refresh(forceRefresh: true);
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];

    return PoolDeckSheetScaffold(
      title: l10n.appWizardTitle(widget.template.displayName),
      icon: iconForCuratedApp(widget.template.id),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              Text(
                descriptionForCuratedApp(l10n, widget.template.id),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (isPro) ...[
                const SizedBox(height: 6),
                Text(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '锁定镜像: ${widget.template.pinnedImage}'
                      : 'Image: ${widget.template.pinnedImage}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: kPoolDeckMonoFontFallback,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (_validationError != null) ...[
                Text(
                  PoolDeckZhLocalizer.localizeValidationError(
                    _validationError!,
                    isZh: Localizations.localeOf(context).languageCode == 'zh',
                  ),
                  style: TextStyle(
                    color: context.semanticColors.critical,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                key: const Key('app_wizard_name_input'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: l10n.appWizardNameLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (widget.template.needsMediaFolder) ...[
                const SizedBox(height: 14),
                if (DatasetWritePolicy.writableSpaces(datasets).isEmpty &&
                    datasets.isEmpty)
                  Text(
                    l10n.appWizardNoSpacesHint,
                    style: TextStyle(color: context.semanticColors.attention),
                  )
                else
                  PoolDeckStorageMountPicker(
                    label: l10n.appWizardFolderLabel,
                    datasets: datasets,
                    value: _selectedMountPath ?? '',
                    onChanged: (v) => setState(() => _selectedMountPath = v),
                  ),
              ],
              if (widget.template.needsZeroTierNetworkId) ...[
                const SizedBox(height: 14),
                TextField(
                  key: const Key('app_wizard_zt_network_input'),
                  controller: _zeroTierNetCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.appWizardZeroTierNetLabel,
                    hintText: '8056c2e21c000001',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (widget.template.defaultPort != null) ...[
                const SizedBox(height: 14),
                TextField(
                  key: const Key('app_wizard_port_input'),
                  controller: _portCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.appWizardPortLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (widget.template.id == CuratedAppId.jellyfin ||
                  widget.template.id == CuratedAppId.immich) ...[
                const SizedBox(height: 10),
                SwitchListTile(
                  key: const Key('app_wizard_hw_accel_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    widget.template.id == CuratedAppId.immich
                        ? (Localizations.localeOf(context).languageCode == 'zh'
                            ? '开启核显硬件加速（OpenVINO 人脸识别 + 编解码 /dev/dri）'
                            : 'Enable GPU Hardware Acceleration (OpenVINO ML + /dev/dri)')
                        : l10n.appWizardHwTranscodeToggle,
                  ),
                  value: _enableHwTranscoding,
                  onChanged: (v) => setState(() => _enableHwTranscoding = v),
                ),
              ],
              if (widget.template.officialClientHint.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${l10n.appWizardClientCardTitle}: ${PoolDeckZhLocalizer.localizeCuratedClientHint(widget.template.id.name, widget.template.officialClientHint, isZh: Localizations.localeOf(context).languageCode == 'zh')}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ],
          ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton.icon(
          key: const Key('app_deploy_submit_btn'),
          onPressed:
              (widget.template.needsMediaFolder && datasets.isEmpty)
                  ? null
                  : _submit,
          icon: const Icon(Icons.download_done_rounded, size: 18),
          label: Text(l10n.appWizardDeployAction),
        ),
      ],
    );
  }
}

/// 2-Step Zero-Relay Tailscale Remote Access Wizard:
/// 1) Deploy Tailscale container onto TrueNAS via audited Custom Compose
/// 2) Bind Tailscale MagicDNS / 100.x IP to PoolDeck for auto LAN->Remote failover
class TailscaleRemoteWizardDialog extends StatefulWidget {
  const TailscaleRemoteWizardDialog({super.key});

  @override
  State<TailscaleRemoteWizardDialog> createState() =>
      _TailscaleRemoteWizardDialogState();
}

class _TailscaleRemoteWizardDialogState
    extends State<TailscaleRemoteWizardDialog> {
  final _authKeyCtrl = TextEditingController();
  late final TextEditingController _hostnameCtrl;
  late final TextEditingController _remoteHostCtrl;
  bool _advertiseExitNode = false;
  bool _savingRemote = false;
  bool _testingConn = false;
  String? _error;
  String? _savedBanner;
  String? _probeBanner;
  bool _probeOk = false;

  @override
  void initState() {
    super.initState();
    final vm = context.read<DashboardViewModel>();
    final sysHost = vm.snapshot?.systemInfo.hostname ?? 'truenas';
    final existingRemote =
        vm.snapshot?.serverProfile.remoteDisplayAddress ?? '';
    _hostnameCtrl = TextEditingController(text: sysHost);
    _remoteHostCtrl = TextEditingController(text: existingRemote);
  }

  @override
  void dispose() {
    _authKeyCtrl.dispose();
    _hostnameCtrl.dispose();
    _remoteHostCtrl.dispose();
    super.dispose();
  }

  Future<void> _deployTailscale() async {
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final template = vm.curatedAppsUseCase.templateFor(CuratedAppId.tailscale);

    final built = vm.curatedAppsUseCase.buildCompose(
      CuratedAppDeployRequest(
        templateId: CuratedAppId.tailscale,
        appName: 'tailscale',
        tailscaleAuthKey: _authKeyCtrl.text,
        tailscaleHostname: _hostnameCtrl.text,
        tailscaleAdvertiseExitNode: _advertiseExitNode,
      ),
    );
    if (!built.isValid) {
      setState(() => _error = built.errorReason);
      return;
    }
    setState(() => _error = null);

    final plan = vm.curatedAppsUseCase.buildDeployAppPlan(
      template: template,
      built: built,
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: plan.title,
        progressStream: vm.deployCustomComposeApp(
          appName: built.sanitizedAppName,
          composeYaml: built.composeYaml,
        ),
      ),
    );
    if (ok == true && mounted) {
      _authKeyCtrl.clear();
      setState(() => _step = 1);
      await vm.refresh();
    }
  }

  Future<void> _saveRemoteEndpoint() async {
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final normalized = vm.curatedAppsUseCase
        .normalizeRemoteEndpoint(_remoteHostCtrl.text);
    if (normalized == null) {
      final isZh = Localizations.localeOf(context).languageCode == 'zh';
      setState(() {
        _error = isZh
            ? '请输入有效的 Tailscale MagicDNS 域名或 100.x IP。'
            : 'Enter a valid Tailscale MagicDNS hostname or 100.x IP.';
      });
      return;
    }

    setState(() {
      _savingRemote = true;
      _error = null;
    });
    try {
      await vm.saveRemoteEndpoint(
        remoteHost: normalized.host,
        remotePort: normalized.port,
      );
      if (mounted) {
        setState(() {
          _savedBanner = l10n.tailscaleSavedNotice(normalized.host);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _savingRemote = false);
    }
  }

  Future<void> _testRemoteConnectivity() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DashboardViewModel>();
    final normalized = vm.curatedAppsUseCase
        .normalizeRemoteEndpoint(_remoteHostCtrl.text);
    if (normalized == null) {
      setState(() {
        _error = isZh
            ? '请先输入有效的 Tailscale MagicDNS 域名或 100.x IP。'
            : 'Enter a valid Tailscale MagicDNS hostname or 100.x IP first.';
      });
      return;
    }
    setState(() {
      _testingConn = true;
      _error = null;
      _probeBanner = null;
    });
    final res = await vm.testRemoteConnectivity(
      host: normalized.host,
      port: normalized.port,
    );
    if (mounted) {
      setState(() {
        _testingConn = false;
        _probeOk = res.reachable;
        _probeBanner = res.reachable
            ? (isZh
                ? '连通性正常：${normalized.host}:${normalized.port}（延迟 ${res.latencyMs} ms）'
                : 'Reachable: ${normalized.host}:${normalized.port} (${res.latencyMs} ms)')
            : (isZh
                ? '暂未连通 ${normalized.host}:${normalized.port}：请确认本机已开启 Tailscale 客户端且 NAS 已加入同一 Tailnet。'
                : 'Could not reach ${normalized.host}:${normalized.port}: verify Tailscale is active on this device and NAS.');
      });
    }
  }

  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DashboardViewModel>();
    final dockerReady = vm.snapshot?.dockerStatus?.isConfigured ?? false;

    return PoolDeckSheetScaffold(
      title: l10n.tailscaleWizardTitle,
      icon: Icons.vpn_lock_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              key: const Key('tailscale_step_selector'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment<int>(
                  value: 0,
                  label: Text(
                    isZh ? '1. 部署到 NAS' : '1. Deploy on NAS',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<int>(
                  value: 1,
                  label: Text(
                    isZh ? '2. 绑定远程地址' : '2. Bind Remote Address',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              selected: {_step},
              onSelectionChanged: (s) => setState(() => _step = s.first),
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(
                color: context.semanticColors.critical,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (_savedBanner != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.semanticColors.healthy.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _savedBanner!,
                style: TextStyle(
                  color: context.semanticColors.healthy,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_step == 0) ...[
            // Step 1: Deploy Tailscale Container
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .primaryContainer
                    .withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isZh
                        ? '在 Tailscale 控制台生成一条可复用登录密钥（Reusable Auth Key，相当于给 NAS 签发的加密门禁卡），粘贴到下方即可把 NAS 接入你的私密组网。'
                        : 'Generate a Reusable Auth Key (a revocable join key for your NAS) in the Tailscale console, paste it below, and deploy.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  TextButton.icon(
                    key: const Key('tailscale_open_keys_console_btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => vm.openNativeWebUi(
                      Uri.parse(
                        'https://login.tailscale.com/admin/settings/keys',
                      ),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: Text(
                      isZh
                          ? '打开 Tailscale 密钥控制台'
                          : 'Open Tailscale Keys Console',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tailscaleStep1Title,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('tailscale_auth_key_input'),
              controller: _authKeyCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: l10n.tailscaleAuthKeyLabel,
                hintText: l10n.tailscaleAuthKeyHint,
                helperText: isZh
                    ? '在 Tailscale 控制台勾选 Reusable 后生成的 tskey-auth-... 密钥。'
                    : 'Paste the tskey-auth-... key generated with Reusable enabled.',
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _hostnameCtrl,
              decoration: InputDecoration(
                labelText: l10n.tailscaleHostnameLabel,
                helperText: isZh
                    ? '这台 NAS 在 Tailscale 设备列表里的展示名称。'
                    : 'Display hostname for this NAS inside your Tailscale network.',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.tailscaleExitNodeToggle),
              subtitle: Text(
                isZh
                    ? '开启后，外出时手机或电脑可将流量经由家里 NAS 加密转发（可选）。'
                    : 'Optional: route mobile/laptop traffic through your home NAS when away.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _advertiseExitNode,
              onChanged: (v) => setState(() => _advertiseExitNode = v),
            ),
          ] else ...[
            // Step 2: Bind Remote Endpoint into PoolDeck Profile
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .primaryContainer
                    .withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                isZh
                    ? '将 Tailscale 分配给这台 NAS 的专属域名（MagicDNS，如 truenas.tailxxxx.ts.net）或 100.x 地址填入下方。以后离家时 PoolDeck 会自动切换该加密地址。'
                    : 'Enter the NAS MagicDNS name (e.g. truenas.tailxxxx.ts.net) or 100.x IP from Tailscale. PoolDeck will automatically fail over to it away from home.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tailscaleStep2Title,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('tailscale_remote_host_input'),
              controller: _remoteHostCtrl,
              decoration: InputDecoration(
                labelText: l10n.tailscaleRemoteHostLabel,
                hintText: l10n.tailscaleRemoteHostHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            if (_probeBanner != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: (_probeOk
                          ? context.semanticColors.healthy
                          : context.semanticColors.attention)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _probeBanner!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: _probeOk
                            ? context.semanticColors.healthy
                            : context.semanticColors.attention,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ],
        ],
      ),
      actions: [
        if (_step == 0) ...[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.dryRunCancel),
          ),
          OutlinedButton(
            onPressed: () => setState(() => _step = 1),
            child: Text(isZh ? '已部署？去第 2 步' : 'Next: Bind Address'),
          ),
          FilledButton.icon(
            key: const Key('tailscale_deploy_btn'),
            onPressed: (dockerReady && !vm.isReadOnlySession)
                ? () async {
                    await _deployTailscale();
                    if (mounted && _error == null) {
                      setState(() => _step = 1);
                    }
                  }
                : null,
            icon: const Icon(Icons.cloud_upload_outlined, size: 18),
            label: Text(l10n.tailscaleDeployBtn),
          ),
        ] else ...[
          TextButton(
            onPressed: () => setState(() => _step = 0),
            child: Text(isZh ? '上一步' : 'Back'),
          ),
          OutlinedButton.icon(
            key: const Key('tailscale_test_conn_btn'),
            onPressed: _testingConn ? null : _testRemoteConnectivity,
            icon: _testingConn
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.network_check_rounded, size: 18),
            label: Text(isZh ? '测试连通' : 'Test'),
          ),
          FilledButton.icon(
            key: const Key('tailscale_save_remote_btn'),
            onPressed: _savingRemote ? null : _saveRemoteEndpoint,
            icon: const Icon(Icons.save_rounded, size: 18),
            label: Text(l10n.tailscaleSaveRemoteBtn),
          ),
        ],
      ],
    );
  }
}

/// Focused Encrypted Friend Off-Site Backup pairing wizard powered by
/// Syncthing's stable REST API (`untrusted: true` + `receiveencrypted` +
/// filename obfuscation + content encryption).
class SyncthingPeerBackupDialog extends StatefulWidget {
  const SyncthingPeerBackupDialog({
    super.key,
    this.initialPort = 8384,
  });

  final int initialPort;

  @override
  State<SyncthingPeerBackupDialog> createState() =>
      _SyncthingPeerBackupDialogState();
}

class _SyncthingPeerBackupDialogState extends State<SyncthingPeerBackupDialog> {
  final _apiKeyCtrl = TextEditingController();
  late final TextEditingController _portCtrl;
  final _peerIdCtrl = TextEditingController();
  final _peerNameCtrl = TextEditingController();
  final _folderLabelCtrl = TextEditingController(text: 'FamilyPhotos-Offsite');
  final _customFolderIdCtrl = TextEditingController();
  final _passphraseCtrl = TextEditingController();

  SyncthingBackupRole _role = SyncthingBackupRole.senderToFriend;
  SyncthingOverviewState? _overview;
  bool _useHttps = false;
  bool _obscurePassphrase = true;
  bool _showCustomFolderId = false;
  bool _loading = false;
  bool _submitting = false;
  String? _error;
  String? _successBanner;

  @override
  void initState() {
    super.initState();
    _portCtrl = TextEditingController(text: widget.initialPort.toString());
    // Default to HTTPS (TOFU) whenever managing a remote TrueNAS endpoint so
    // Syncthing API keys and E2E passphrases never traverse remote links in cleartext.
    _useHttps =
        context.read<DashboardViewModel>().snapshot?.endpoint.type ==
            ActiveEndpointType.remote;
    _loadInitial();
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _portCtrl.dispose();
    _peerIdCtrl.dispose();
    _peerNameCtrl.dispose();
    _folderLabelCtrl.dispose();
    _customFolderIdCtrl.dispose();
    _passphraseCtrl.dispose();
    super.dispose();
  }

  Future<SyncthingRestClient> _createClient(
    DashboardViewModel vm,
    String apiKey,
    int port,
  ) async {
    String? pinned;
    final host = vm.snapshot?.endpoint.displayHost.split(':').first;
    if (_useHttps && host != null && host.isNotEmpty) {
      final uri = Uri(scheme: 'https', host: host, port: port);
      pinned = await vm.repository.vaultService
          .getPinnedFingerprint(TofuCertVerifier.serverKeyFor(uri));
    }
    return vm.buildSyncthingClient(
      apiKey: apiKey,
      port: port,
      useHttps: _useHttps,
      pinnedCertFingerprint: pinned,
    );
  }

  Future<bool> _handleSyncthingTofu(
    DashboardViewModel vm,
    TofuCertificateInfo cert, {
    required bool isMismatch,
    String? expectedFingerprint,
    required Uri uri,
  }) async {
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) => TofuTrustDialog(
        certificate: cert,
        previousFingerprint: isMismatch ? expectedFingerprint : null,
      ),
    );
    if (accepted == true) {
      await vm.repository.vaultService.savePinnedFingerprint(
        TofuCertVerifier.serverKeyFor(uri),
        cert.sha256Fingerprint,
      );
      return true;
    }
    return false;
  }

  Future<void> _loadInitial() async {
    final vm = context.read<DashboardViewModel>();
    final savedKey = await vm.loadSyncthingApiKey();
    if (!mounted) return;
    if (savedKey != null && savedKey.isNotEmpty) {
      _apiKeyCtrl.text = savedKey;
    } else if (vm.snapshot?.serverProfile.isDemo == true) {
      _apiKeyCtrl.text = 'demo-syncthing-key';
    }
    if (_apiKeyCtrl.text.isNotEmpty) {
      await _connectSyncthing();
    }
  }

  Future<void> _connectSyncthing() async {
    final vm = context.read<DashboardViewModel>();
    final apiKey = _apiKeyCtrl.text.trim();
    if (apiKey.isEmpty) {
      setState(() => _error = 'Please enter the Syncthing REST API key.');
      return;
    }
    final port = int.tryParse(_portCtrl.text.trim()) ?? widget.initialPort;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await _createClient(vm, apiKey, port);
      final overview = await client.fetchOverview();
      await vm.saveSyncthingApiKey(apiKey);
      if (mounted) {
        setState(() {
          _overview = overview;
          _loading = false;
        });
      }
    } on UntrustedCertificateException catch (e) {
      final uri = e.wsUri ??
          Uri(scheme: 'https', host: e.certificate.host, port: e.certificate.port);
      final ok = await _handleSyncthingTofu(
        vm,
        e.certificate,
        isMismatch: false,
        uri: uri,
      );
      if (ok && mounted) {
        await _connectSyncthing();
        return;
      }
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } on CertificateMismatchException catch (e) {
      final uri = e.wsUri ??
          Uri(scheme: 'https', host: e.certificate.host, port: e.certificate.port);
      final ok = await _handleSyncthingTofu(
        vm,
        e.certificate,
        isMismatch: true,
        expectedFingerprint: e.expectedFingerprint,
        uri: uri,
      );
      if (ok && mounted) {
        await _connectSyncthing();
        return;
      }
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _submitPair() async {
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;

    final req = SyncthingEncryptedPairRequest(
      peerDeviceId: _peerIdCtrl.text,
      peerName: _peerNameCtrl.text,
      folderLabel: _folderLabelCtrl.text,
      customFolderId: _customFolderIdCtrl.text,
      role: _role,
      encryptionPassword: _passphraseCtrl.text,
    );
    final validationErr = vm.syncthingPeerBackupUseCase.validateRequest(req);
    if (validationErr != null) {
      setState(() => _error = validationErr);
      return;
    }
    setState(() {
      _error = null;
      _successBanner = null;
    });

    final plan = vm.syncthingPeerBackupUseCase.buildPairPlan(req);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final port = int.tryParse(_portCtrl.text.trim()) ?? widget.initialPort;
      final client = await _createClient(vm, _apiKeyCtrl.text.trim(), port);
      await vm.syncthingPeerBackupUseCase.applyEncryptedPair(
        client: client,
        request: req,
      );
      final refreshed = await client.fetchOverview();
      if (mounted) {
        setState(() {
          _overview = refreshed;
          _successBanner = l10n.syncthingPairSuccess;
          _submitting = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final overview = _overview;

    return PoolDeckSheetScaffold(
      title: l10n.syncthingDialogTitle,
      icon: Icons.enhanced_encryption_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(
                    color: context.semanticColors.critical,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_successBanner != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        context.semanticColors.healthy.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _successBanner!,
                    style: TextStyle(
                      color: context.semanticColors.healthy,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Connection bar (responsive Wrap for both Desktop & Mobile dialogs)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    child: TextField(
                      key: const Key('syncthing_api_key_input'),
                      controller: _apiKeyCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: l10n.syncthingApiKeyLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 88,
                    child: TextField(
                      controller: _portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Port',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: _loading ? null : _connectSyncthing,
                    child: Text(l10n.syncthingConnectBtn),
                  ),
                  FilterChip(
                    key: const Key('syncthing_use_https_chip'),
                    selected: _useHttps,
                    label: const Text('HTTPS (TOFU)'),
                    onSelected: (v) => setState(() => _useHttps = v),
                  ),
                ],
              ),
              if (!_useHttps) ...[
                const SizedBox(height: 6),
                Text(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '提示：当前使用局域网明文 HTTP 连接 Syncthing GUI；如已在 Syncthing 设置中开启 HTTPS，请勾选上方 HTTPS (TOFU)。'
                      : 'Note: Using plaintext LAN HTTP for Syncthing GUI. Enable HTTPS (TOFU) above if TLS is enabled in Syncthing.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.semanticColors.attention,
                      ),
                ),
              ],
              const SizedBox(height: 14),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (overview != null) ...[
                // My Device ID Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.syncthingMyDeviceIdLabel,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              overview.status.myId,
                              key: const Key('syncthing_my_device_id'),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontFamilyFallback: kPoolDeckMonoFontFallback,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () => Clipboard.setData(
                              ClipboardData(text: overview.status.myId),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (overview.folders.isNotEmpty) ...[
                  Text(
                    'Active Vaults (${overview.folders.length})',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  for (final f in overview.folders)
                    Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          f.isReceiveEncrypted || f.hasEncryptedPeer
                              ? Icons.lock_rounded
                              : Icons.sync_rounded,
                          color: context.semanticColors.healthy,
                        ),
                        title: Text(f.label.isNotEmpty ? f.label : f.id),
                        subtitle: Text('${f.type} • ${f.path}'),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],

                // Encrypted Role Selector
                SegmentedButton<SyncthingBackupRole>(
                  segments: [
                    ButtonSegment(
                      value: SyncthingBackupRole.senderToFriend,
                      label: Text(
                        l10n.syncthingRoleSender,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment(
                      value: SyncthingBackupRole.receiverForFriend,
                      label: Text(
                        l10n.syncthingRoleReceiver,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  selected: {_role},
                  onSelectionChanged: (s) => setState(() => _role = s.first),
                ),
                const SizedBox(height: 12),

                TextField(
                  key: const Key('syncthing_peer_id_input'),
                  controller: _peerIdCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.syncthingPeerIdLabel,
                    hintText: 'ABCDE12-FGHIJ34-...',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('syncthing_peer_name_input'),
                  controller: _peerNameCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.syncthingPeerNameLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('syncthing_folder_label_input'),
                  controller: _folderLabelCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.syncthingFolderLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${Localizations.localeOf(context).languageCode == 'zh' ? '共享 ID：' : 'Shared Folder ID: '}'
                        '${SyncthingEncryptedPairRequest(peerDeviceId: '', peerName: '', folderLabel: _folderLabelCtrl.text, customFolderId: _customFolderIdCtrl.text, role: _role).folderId}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              fontFamilyFallback: const [
                                'Roboto',
                                'DejaVu Sans Mono',
                                'sans-serif',
                              ],
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ),
                    TextButton(
                      key: const Key('syncthing_toggle_custom_id_btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => setState(
                        () => _showCustomFolderId = !_showCustomFolderId,
                      ),
                      child: Text(
                        Localizations.localeOf(context).languageCode == 'zh'
                            ? (_showCustomFolderId ? '收起' : '自定义 ID')
                            : (_showCustomFolderId ? 'Hide' : 'Custom ID'),
                      ),
                    ),
                  ],
                ),
                if (_showCustomFolderId) ...[
                  const SizedBox(height: 6),
                  TextField(
                    key: const Key('syncthing_custom_folder_id_input'),
                    controller: _customFolderIdCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      labelText:
                          Localizations.localeOf(context).languageCode == 'zh'
                              ? '自定义共享 Folder ID（双方必须一致）'
                              : 'Custom Shared Folder ID (must match peer)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                if (_role == SyncthingBackupRole.senderToFriend) ...[
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('syncthing_passphrase_input'),
                    controller: _passphraseCtrl,
                    obscureText: _obscurePassphrase,
                    decoration: InputDecoration(
                      labelText: l10n.syncthingPassphraseLabel,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        key: const Key('syncthing_passphrase_visibility_btn'),
                        icon: Icon(
                          _obscurePassphrase
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassphrase = !_obscurePassphrase,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('syncthing_gen_pass_btn'),
                    onPressed: () {
                      _passphraseCtrl.text = vm.syncthingPeerBackupUseCase
                          .generateStrongEncryptionPassphrase();
                    },
                    icon: const Icon(Icons.key_rounded, size: 16),
                    label: Text(l10n.syncthingGenPassBtn),
                  ),
                ],
              ],
            ],
          ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton.icon(
          key: const Key('syncthing_pair_submit_btn'),
          onPressed: (_overview == null || _submitting || vm.isReadOnlySession)
              ? null
              : _submitPair,
          icon: const Icon(Icons.verified_user_outlined, size: 18),
          label: Text(l10n.syncthingPairSubmitBtn),
        ),
      ],
    );
  }
}
