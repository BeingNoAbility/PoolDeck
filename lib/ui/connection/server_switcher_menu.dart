import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/connection/connection_form_sheet.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_status_banners.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Unified top-bar / sidebar server switcher & disconnect sheet shared by
/// MobileShell and DesktopShell.
class ServerSwitcherSheet extends StatelessWidget {
  const ServerSwitcherSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 460,
      builder: (_) => const ServerSwitcherSheet(),
    );
  }

  Future<void> _switchTo(
    BuildContext context,
    ConnectionViewModel conn,
    DashboardViewModel dash,
    NasServerProfile target,
  ) async {
    if (conn.hasStoredCredential(target.id)) {
      Navigator.of(context).pop();
      final ok = await conn.switchToSavedProfile(target);
      if (ok && context.mounted) {
        await dash.refresh();
      }
      return;
    }
    Navigator.of(context).pop();
    if (!context.mounted) return;
    await QuickPasswordReconnectDialog.show(context, profile: target);
  }

  static String? _shortServerVersion(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final m = RegExp(r'\d+\.\d+(?:\.\d+)?(?:-[A-Za-z0-9.]+)?').firstMatch(trimmed);
    return m?.group(0) ?? trimmed;
  }

  Widget _buildServerVersionBadge(BuildContext context, String? rawVersion) {
    final ver = _shortServerVersion(rawVersion);
    if (ver == null) return const SizedBox.shrink();
    final colors = context.semanticColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.neutralBadgeContainer,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Text(
        ver,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: colors.neutralBadge,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final conn = context.watch<ConnectionViewModel>();
    final dash = context.watch<DashboardViewModel>();
    final prefs = Provider.of<AppPreferencesViewModel?>(context);
    final active = conn.activeProfile;
    final others = conn.savedProfiles
        .where((p) => p.id != active?.id)
        .toList(growable: false);

    return PoolDeckSheetScaffold(
      title: l10n.uiSwitchOrDisconnectServer,
      accessScope: SheetAccessScope.localClientOnly,
      subtitle: active != null
          ? '${active.name} • ${active.lanDisplayAddress}'
          : null,
      icon: Icons.swap_horiz_rounded,
      actions: [
        OutlinedButton.icon(
          key: const Key('server_switcher_add_btn'),
          onPressed: () {
            Navigator.of(context).pop();
            ConnectionFormSheet.show(context);
          },
          icon: const Icon(Icons.add_rounded, size: 17),
          label: Text(l10n.uiAddServer),
        ),
        FilledButton.tonalIcon(
          key: const Key('server_switcher_disconnect_btn'),
          style: FilledButton.styleFrom(
            foregroundColor: colors.critical,
            backgroundColor: colors.criticalContainer.withValues(alpha: 0.7),
          ),
          onPressed: () async {
            Navigator.of(context).pop();
            await conn.disconnect();
            if (context.mounted) context.go('/onboarding');
          },
          icon: const Icon(Icons.logout_rounded, size: 17),
          label: Text(l10n.uiDisconnect),
        ),
      ],
      body: Column(
        key: const Key('server_switcher_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (active != null) ...[
            ..._buildActiveServerSection(
              context,
              l10n: l10n,
              conn: conn,
              active: active,
            ),
          ],
          ..._buildOtherServersSection(
            context,
            l10n: l10n,
            conn: conn,
            dash: dash,
            others: others,
          ),
          if (active != null && dash.snapshot != null) ...[
            const SizedBox(height: 16),
            _buildDangerPowerCollapsible(
              context,
              l10n: l10n,
              dash: dash,
              prefs: prefs,
              hasOtherServers: others.isNotEmpty,
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildActiveServerSection(
    BuildContext context, {
    required AppLocalizations l10n,
    required ConnectionViewModel conn,
    required NasServerProfile active,
  }) {
    final theme = Theme.of(context);
    final activeVer = active.lastKnownServerVersion;
    return [
      Text(
        l10n.uiCurrentlyConnected,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            SquircleIconBadge(
              icon: active.isDemo ? Icons.science_rounded : Icons.storage_rounded,
              color: theme.colorScheme.primary,
              size: 38,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        active.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (activeVer != null && activeVer.trim().isNotEmpty)
                        _buildServerVersionBadge(context, activeVer),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    active.isDemo
                        ? l10n.uiLocalDemoSandbox
                        : '${active.lanDisplayAddress} • ${credentialBadgeLabel(conn, active, l10n: l10n)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (conn.activeEndpoint != null)
              ConnectionBadgePill(endpointType: conn.activeEndpoint!.type, compact: true),
            if (!active.isDemo)
              IconButton(
                key: const Key('server_switcher_edit_active_btn'),
                visualDensity: VisualDensity.compact,
                tooltip: l10n.uiEditConnection,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () => EditServerProfileSheet.show(context, profile: active),
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
    ];
  }

  Widget _buildDangerPowerCollapsible(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel dash,
    required AppPreferencesViewModel? prefs,
    required bool hasOtherServers,
  }) {
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final powerDecision = policy.evaluateWrite(
      requiredMethods: const ['system.reboot', 'system.shutdown'],
    );
    final canReboot = policy.canWrite(const ['system.reboot']);
    final canShutdown = policy.canWrite(const ['system.shutdown']);
    return PoolDeckCollapsibleCard(
      key: const Key('server_switcher_danger_power_section'),
      headerKey: const Key('server_switcher_danger_power_header'),
      embedded: true,
      rememberExpansion: false,
      initiallyExpanded: !hasOtherServers || powerDecision.isLocked,
      title: l10n.serverSwitcherDangerPowerSection,
      summaryText: l10n.uiHostPowerControl,
      leadingIcon: Icons.power_settings_new_rounded,
      accentColor: colors.critical,
      accentBackgroundColor: colors.criticalContainer,
      headerPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (powerDecision.isLocked)
            OpsReadOnlyNoticeBanner(decision: powerDecision),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('server_switcher_reboot_btn'),
                onPressed: !canReboot
                    ? null
                    : () => runSystemPowerFlow(
                          context,
                          dash,
                          isShutdown: false,
                          showTech: prefs?.isProMode ?? false,
                        ),
                icon: const Icon(Icons.restart_alt_rounded, size: 17),
                label: Text(l10n.uiRebootNas),
              ),
              OutlinedButton.icon(
                key: const Key('server_switcher_shutdown_btn'),
                style: OutlinedButton.styleFrom(foregroundColor: colors.critical),
                onPressed: !canShutdown
                    ? null
                    : () => runSystemPowerFlow(
                          context,
                          dash,
                          isShutdown: true,
                          showTech: prefs?.isProMode ?? false,
                        ),
                icon: const Icon(Icons.power_settings_new_rounded, size: 17),
                label: Text(l10n.uiShutDownNas),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildOtherServersSection(
    BuildContext context, {
    required AppLocalizations l10n,
    required ConnectionViewModel conn,
    required DashboardViewModel dash,
    required List<NasServerProfile> others,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return [
      Text(
        l10n.uiOtherSavedServers(others.length.toString()),
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 6),
      if (others.isEmpty)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Text(
            l10n.uiNoOtherSavedServersYet,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        )
      else
        for (final profile in others)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              key: Key('server_switcher_item_${profile.id}'),
              leading: const Icon(Icons.storage_rounded),
              title: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (profile.lastKnownServerVersion != null &&
                      profile.lastKnownServerVersion!.trim().isNotEmpty)
                    _buildServerVersionBadge(
                      context,
                      profile.lastKnownServerVersion,
                    ),
                ],
              ),
              subtitle: Text(
                '${profile.lanDisplayAddress} • ${credentialBadgeLabel(conn, profile, l10n: l10n)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: Key('server_switcher_edit_${profile.id}'),
                    visualDensity: VisualDensity.compact,
                    tooltip: l10n.uiEditServer,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: conn.isConnecting
                        ? null
                        : () => EditServerProfileSheet.show(
                              context,
                              profile: profile,
                            ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
              onTap: conn.isConnecting
                  ? null
                  : () => _switchTo(context, conn, dash, profile),
            ),
          ),
    ];
  }
}
