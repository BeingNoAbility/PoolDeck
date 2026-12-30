import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/global_jobs_and_alerts_sheets.dart';
import 'package:pooldeck/ui/core/widgets/global_shell_banners.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/connection/server_switcher_menu.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

/// Dedicated Mobile Navigation Shell (Material 3 5-Tab Bar aligned 1:1 with
/// Desktop's 5 core NAS domains: Overview, Storage, Shares, Apps, System).
///
/// Ergonomic 390px AppBar contract:
/// - Left: compact 2-line server switcher (Line 1: Logo + server name + ▾;
///   Line 2: permanent LAN / Encrypted Remote / Local Sandbox channel status).
/// - Right: strictly 3 `>= 44dp` touch targets:
///   1. Activity Center Bell (2-tab Alerts | Jobs)
///   2. Permanent 1-Tap Read-Only Lock Shield
///   3. Simple / Pro Workspace Mode Switcher
class MobileShell extends StatelessWidget {
  const MobileShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  static const List<int> mobileBranchIndices = [0, 1, 2, 3, 7];

  /// Maps any canonical 8-branch [StatefulShellRoute] index to a valid
  /// 5-destination [NavigationBar] tab index (`0..4`), preventing `-1`
  /// assertions during transient Desktop -> Mobile breakpoint transitions.
  static int selectedTabIndexForBranch(int branchIndex) {
    return switch (branchIndex) {
      0 => 0,
      1 => 1,
      2 => 2,
      3 || 6 => 3,
      4 || 5 || 7 => 4,
      _ => branchIndex.clamp(0, mobileBranchIndices.length - 1),
    };
  }

  void _onSelect(int tabIndex) {
    final targetBranch =
        mobileBranchIndices[tabIndex.clamp(0, mobileBranchIndices.length - 1)];
    navigationShell.goBranch(
      targetBranch,
      initialLocation: targetBranch == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final conn = context.watch<ConnectionViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    final endpointType = conn.activeEndpoint?.type;
    final (channelLabel, channelColor, channelIcon) = switch (endpointType) {
      ActiveEndpointType.lan => (
          AppLocalizations.of(context).mobLanDirect,
          colors.healthy,
          Icons.circle,
        ),
      ActiveEndpointType.remote => (
          AppLocalizations.of(context).mobRemoteTls,
          theme.colorScheme.primary,
          Icons.vpn_lock_rounded,
        ),
      ActiveEndpointType.demo => (
          AppLocalizations.of(context).mobLocalSandbox,
          colors.sandbox,
          Icons.science_rounded,
        ),
      null => (
          AppLocalizations.of(context).mobOffline,
          theme.colorScheme.onSurfaceVariant,
          Icons.cloud_off_rounded,
        ),
    };

    final selectedTab =
        selectedTabIndexForBranch(navigationShell.currentIndex);

    return PopScope(
      key: const Key('mobile_shell_pop_scope'),
      canPop: selectedTab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selectedTab != 0) {
          _onSelect(0);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 58,
          titleSpacing: 10,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: colors.cardBorder),
          ),
          title: _buildServerSwitcherTitle(
            context,
            l10n: l10n,
            conn: conn,
            theme: theme,
            endpointType: endpointType,
            channelLabel: channelLabel,
            channelColor: channelColor,
            channelIcon: channelIcon,
          ),
          actions: [
            const GlobalJobsAndAlertsActions(compact: true),
            const ReadOnlyModePill(compact: true),
            _buildWorkspaceModeToggle(
              l10n: l10n,
              prefs: prefs,
              theme: theme,
              colors: colors,
              isPro: isPro,
            ),
          ],
        ),
        body: Column(
          children: [
            const GlobalShellBanners(compact: true),
            Expanded(child: navigationShell),
          ],
        ),
        bottomNavigationBar: _buildBottomNavBar(l10n, colors, selectedTab),
      ),
    );
  }

  Widget _buildServerSwitcherTitle(
    BuildContext context, {
    required AppLocalizations l10n,
    required ConnectionViewModel conn,
    required ThemeData theme,
    required ActiveEndpointType? endpointType,
    required String channelLabel,
    required Color channelColor,
    required IconData channelIcon,
  }) {
    return Semantics(
      button: true,
      label: conn.activeProfile?.name ?? l10n.appTitle,
      child: InkWell(
        key: const Key('mobile_server_switcher_btn'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => ServerSwitcherSheet.show(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Row(
            children: [
              const PoolDeckLogo(size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            conn.activeProfile?.name ?? l10n.appTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              height: 1.15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          channelIcon,
                          size: endpointType == ActiveEndpointType.lan ? 7 : 11,
                          color: channelColor,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            channelLabel,
                            key: const Key('mobile_channel_status_label'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: channelColor,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildWorkspaceModeToggle({
    required AppLocalizations l10n,
    required AppPreferencesViewModel prefs,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required bool isPro,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Tooltip(
        message:
            isPro ? l10n.mobProModeTapForSimple : l10n.mobSimpleModeTapForPro,
        child: Semantics(
          button: true,
          label: isPro ? l10n.mobProMode : l10n.mobSimpleMode,
          child: InkWell(
            key: const Key('mobile_workspace_mode_toggle'),
            borderRadius: BorderRadius.circular(10),
            onTap: prefs.toggleWorkspaceMode,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Center(
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: isPro
                        ? colors.proBadgeContainer
                        : colors.neutralBadgeContainer,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isPro
                          ? colors.proBadge.withValues(alpha: 0.45)
                          : colors.cardBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPro ? Icons.tune_rounded : Icons.view_cozy_outlined,
                        size: 14,
                        color: isPro
                            ? colors.proBadge
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isPro ? l10n.mobPro : l10n.mobSimple,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isPro
                              ? colors.proBadge
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavBar(
    AppLocalizations l10n,
    PoolDeckSemanticColors colors,
    int selectedTab,
  ) {
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.cardBorder)),
      ),
      child: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: _onSelect,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: l10n.mobHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.storage_outlined),
            selectedIcon: const Icon(Icons.storage_rounded),
            label: l10n.uiStorage,
          ),
          NavigationDestination(
            icon: const Icon(Icons.folder_shared_outlined),
            selectedIcon: const Icon(Icons.folder_shared_rounded),
            label: l10n.uiShares,
          ),
          NavigationDestination(
            icon: const Icon(Icons.apps_outlined),
            selectedIcon: const Icon(Icons.apps_rounded),
            label: l10n.uiApps,
          ),
          NavigationDestination(
            icon: const Icon(Icons.tune_outlined),
            selectedIcon: const Icon(Icons.tune_rounded),
            label: l10n.uiSystem,
          ),
        ],
      ),
    );
  }
}
