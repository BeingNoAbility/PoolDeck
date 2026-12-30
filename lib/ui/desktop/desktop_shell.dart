import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/navigation/pooldeck_nav_registry.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/command_palette_dialog.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/global_activity_center_sheet.dart';
import 'package:pooldeck/ui/core/widgets/global_jobs_and_alerts_sheets.dart';
import 'package:pooldeck/ui/core/widgets/global_shell_banners.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_toolbar_icon_button.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/connection/server_switcher_menu.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';

part 'desktop_shell_helpers.dart';

/// Dedicated Desktop Workspace Shell with collapsible soft Sidebar (232px <->
/// 76px icon rail), desktop keyboard shortcuts (Ctrl/Meta+R, Ctrl/Meta+1..6),
/// and a crisp cloud-white Top Toolbar.
class DesktopShell extends StatefulWidget {
  const DesktopShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  void _rebuild(VoidCallback fn) => setState(fn);

  final ScrollController _sidebarScrollCtrl = ScrollController();

  /// `null` follows viewport auto-collapse (`width < 1080`); explicit bool
  /// honors the user's manual toggle.
  bool? _manualCollapsed;

  @override
  void dispose() {
    _sidebarScrollCtrl.dispose();
    super.dispose();
  }

  void _selectBranch(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final conn = context.watch<ConnectionViewModel>();
    final dashLoading = context.select<DashboardViewModel, bool>(
      (vm) => vm.isLoading,
    );
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final mediaSize = MediaQuery.sizeOf(context);
    final screenWidth = mediaSize.width;
    final mediaPad = MediaQuery.paddingOf(context);
    final isCompactHeight = mediaSize.height < 520;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final persistedCollapsed = prefs.desktopSidebarCollapsed;
    final isCollapsed =
        _manualCollapsed ?? (persistedCollapsed ? true : screenWidth < 1080);

    final dashVmCount = context.select<DashboardViewModel, int>(
      (vm) => vm.snapshot?.vms.length ?? 0,
    );
    final lxcCount = context.select<VirtualizationViewModel?, int>(
      (v) => v?.lxcContainers.length ?? 0,
    );
    final showVirtualizationNav = isPro ||
        (dashVmCount + lxcCount) > 0 ||
        widget.navigationShell.currentIndex == 6;

    final navItems = PoolDeckNavRegistry.buildDesktopNavItems(
      l10n: l10n,
      showVirtualizationNav: showVirtualizationNav,
    );

    final currentTitle = navItems
            .where((item) => item.branchIndex == widget.navigationShell.currentIndex)
            .firstOrNull
            ?.label ??
        l10n.navOverview;

    final bindings = PoolDeckNavRegistry.buildDesktopShortcuts(
      navItems: navItems,
      onSelectBranch: _selectBranch,
      onOpenCommandPalette: _openCommandPalette,
      onContextAwareRefresh: _triggerContextAwareRefresh,
      onToggleSidebar: () => _toggleSidebar(prefs, isCollapsed),
      onOpenJobs: () => GlobalActivityCenterSheet.show(context, initialTab: 1),
      onOpenAlerts: () => GlobalActivityCenterSheet.show(context, initialTab: 0),
      onToggleReadOnlyLock: _toggleReadOnlyShortcut,
    );
    final searchShortcut = PoolDeckNavRegistry.shortcutHint('K');

    final sidebarSurface = colors.sidebarSurface;
    final topbarSurface = theme.colorScheme.surface;

    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              _buildDesktopSidebar(
                context,
                l10n: l10n,
                conn: conn,
                prefs: prefs,
                isPro: isPro,
                theme: theme,
                colors: colors,
                disableAnimations: disableAnimations,
                isCollapsed: isCollapsed,
                isCompactHeight: isCompactHeight,
                mediaPad: mediaPad,
                navItems: navItems,
                sidebarSurface: sidebarSurface,
              ),
              Expanded(
                child: Column(
                  children: [
                    _buildDesktopTopbar(
                      context,
                      l10n: l10n,
                      isPro: isPro,
                      dashLoading: dashLoading,
                      theme: theme,
                      colors: colors,
                      topbarSurface: topbarSurface,
                      mediaPad: mediaPad,
                      currentTitle: currentTitle,
                      searchShortcut: searchShortcut,
                    ),
                    const GlobalShellBanners(),
                    Expanded(child: widget.navigationShell),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopSidebar(
    BuildContext context, {
    required AppLocalizations l10n,
    required ConnectionViewModel conn,
    required AppPreferencesViewModel prefs,
    required bool isPro,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required bool disableAnimations,
    required bool isCollapsed,
    required bool isCompactHeight,
    required EdgeInsets mediaPad,
    required List<PoolDeckNavItem> navItems,
    required Color sidebarSurface,
  }) =>
      AnimatedContainer(
        key: const Key('desktop_sidebar'),
        duration:
            disableAnimations ? Duration.zero : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        width: (isCollapsed ? 76 : 204) + mediaPad.left,
        decoration: BoxDecoration(
          color: sidebarSurface,
          border: Border(right: BorderSide(color: colors.cardBorder)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            key: const Key('desktop_sidebar_safe_padding'),
            padding: EdgeInsets.only(
              top: mediaPad.top,
              left: mediaPad.left,
              bottom: mediaPad.bottom,
            ),
            child: LayoutBuilder(
              builder: (context, sidebarConstraints) {
                final compactView = sidebarConstraints.maxWidth < 188;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSidebarHeader(
                      context,
                      l10n: l10n,
                      conn: conn,
                      prefs: prefs,
                      theme: theme,
                      colors: colors,
                      compactView: compactView,
                      isCompactHeight: isCompactHeight,
                    ),
                    if (compactView && conn.activeEndpoint != null)
                      _buildCompactEndpointIndicator(
                        conn,
                        theme,
                        colors,
                        isCompactHeight: isCompactHeight,
                      ),
                    const Divider(height: 1),
                    Expanded(
                      child: Scrollbar(
                        key: const Key('desktop_sidebar_scrollbar'),
                        controller: _sidebarScrollCtrl,
                        thumbVisibility: true,
                        child: ListView.builder(
                          key: const Key('desktop_sidebar_nav_list'),
                          controller: _sidebarScrollCtrl,
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: isCompactHeight ? 6 : 12,
                          ),
                          itemCount: navItems.length,
                          itemBuilder: (context, index) => _buildSidebarNavItem(
                            item: navItems[index],
                            compactView: compactView,
                            isCompactHeight: isCompactHeight,
                            theme: theme,
                            colors: colors,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _buildSidebarFooter(
                      context,
                      l10n: l10n,
                      conn: conn,
                      prefs: prefs,
                      isPro: isPro,
                      theme: theme,
                      compactView: compactView,
                      isCompactHeight: isCompactHeight,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

  Widget _buildSidebarHeader(
    BuildContext context, {
    required AppLocalizations l10n,
    required ConnectionViewModel conn,
    required AppPreferencesViewModel prefs,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required bool compactView,
    required bool isCompactHeight,
  }) =>
      Padding(
        padding: EdgeInsets.fromLTRB(
          compactView ? 12 : 18,
          isCompactHeight ? 8 : 18,
          12,
          isCompactHeight ? 6 : 12,
        ),
        child: compactView
            ? Column(
                children: [
                  _BrandLogoMark(
                    colors: colors,
                    size: isCompactHeight ? 28 : 36,
                  ),
                  SizedBox(height: isCompactHeight ? 4 : 10),
                  IconButton(
                    key: const Key('desktop_sidebar_toggle_btn'),
                    tooltip: l10n.sidebarExpandTooltip,
                    visualDensity: isCompactHeight
                        ? VisualDensity.compact
                        : VisualDensity.standard,
                    constraints: isCompactHeight
                        ? const BoxConstraints(minWidth: 34, minHeight: 34)
                        : null,
                    padding: isCompactHeight ? EdgeInsets.zero : null,
                    onPressed: () => _toggleSidebar(prefs, true),
                    icon: const Icon(
                      Icons.keyboard_double_arrow_right_rounded,
                      size: 20,
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _BrandLogoMark(
                        colors: colors,
                        size: isCompactHeight ? 24 : 28,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.appTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('desktop_sidebar_toggle_btn'),
                        tooltip: l10n.sidebarCollapseTooltip,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onPressed: () => _toggleSidebar(prefs, false),
                        icon: const Icon(
                          Icons.keyboard_double_arrow_left_rounded,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: isCompactHeight ? 8 : 14),
                  _buildSidebarServerSwitcherCard(
                    context,
                    conn: conn,
                    theme: theme,
                    colors: colors,
                    isCompactHeight: isCompactHeight,
                  ),
                ],
              ),
      );

  Widget _buildSidebarServerSwitcherCard(
    BuildContext context, {
    required ConnectionViewModel conn,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required bool isCompactHeight,
  }) =>
      InkWell(
        key: const Key('desktop_server_switcher_btn'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => ServerSwitcherSheet.show(context),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: isCompactHeight ? 6 : 10,
          ),
          decoration: BoxDecoration(
            color: colors.baySurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      conn.activeProfile?.name ?? 'TrueNAS',
                      maxLines: isCompactHeight ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.unfold_more_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              SizedBox(height: isCompactHeight ? 4 : 6),
              if (conn.activeEndpoint != null)
                ConnectionBadgePill(
                  endpointType: conn.activeEndpoint!.type,
                  compact: true,
                ),
            ],
          ),
        ),
      );

  Widget _buildCompactEndpointIndicator(
    ConnectionViewModel conn,
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    required bool isCompactHeight,
  }) =>
      Padding(
        padding: EdgeInsets.only(bottom: isCompactHeight ? 6 : 10),
        child: Center(
          child: Tooltip(
            message: conn.activeProfile?.name ?? 'TrueNAS',
            child: Container(
              width: 40,
              height: isCompactHeight ? 26 : 30,
              decoration: BoxDecoration(
                color: colors.baySurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Icon(
                switch (conn.activeEndpoint!.type) {
                  ActiveEndpointType.lan => Icons.wifi_rounded,
                  ActiveEndpointType.remote => Icons.vpn_lock_rounded,
                  ActiveEndpointType.demo => Icons.science_rounded,
                },
                size: 16,
                color: switch (conn.activeEndpoint!.type) {
                  ActiveEndpointType.lan => colors.healthy,
                  ActiveEndpointType.remote => theme.colorScheme.primary,
                  ActiveEndpointType.demo => colors.sandbox,
                },
              ),
            ),
          ),
        ),
      );

  Widget _buildSidebarNavItem({
    required PoolDeckNavItem item,
    required bool compactView,
    required bool isCompactHeight,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
  }) {
    final selected = widget.navigationShell.currentIndex == item.branchIndex;
    final activeBg = colors.sidebarSelectedBg;
    final fgColor = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    if (compactView) {
      return Padding(
        padding: EdgeInsets.only(bottom: isCompactHeight ? 3 : 6),
        child: Tooltip(
          message: item.label,
          child: Semantics(
            button: true,
            selected: selected,
            label: item.label,
            child: Material(
              color: selected ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                key: item.key,
                borderRadius: BorderRadius.circular(10),
                onTap: () => _selectBranch(item.branchIndex),
                child: SizedBox(
                  height: isCompactHeight ? 34 : 42,
                  child: Center(
                    child: Icon(item.icon, size: 20, color: fgColor),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: isCompactHeight ? 2 : 4),
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        child: Material(
          color: selected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: item.key,
            borderRadius: BorderRadius.circular(10),
            onTap: () => _selectBranch(item.branchIndex),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: isCompactHeight ? 6 : 9.5,
              ),
              child: Row(
                children: [
                  Icon(item.icon, size: 19, color: fgColor),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebarFooter(
    BuildContext context, {
    required AppLocalizations l10n,
    required ConnectionViewModel conn,
    required AppPreferencesViewModel prefs,
    required bool isPro,
    required ThemeData theme,
    required bool compactView,
    required bool isCompactHeight,
  }) =>
      Padding(
        padding: isCompactHeight
            ? EdgeInsets.symmetric(horizontal: compactView ? 8 : 10, vertical: 6)
            : EdgeInsets.all(compactView ? 10 : 12),
        child: compactView
            ? Column(
                children: [
                  IconButton(
                    key: const Key('desktop_compact_workspace_mode_btn'),
                    tooltip: isPro
                        ? (AppLocalizations.of(context).deskProModeClickForSimple)
                        : (AppLocalizations.of(context).deskSimpleModeClickForPro),
                    visualDensity: isCompactHeight
                        ? VisualDensity.compact
                        : VisualDensity.standard,
                    constraints: isCompactHeight
                        ? const BoxConstraints(minWidth: 34, minHeight: 34)
                        : null,
                    padding: isCompactHeight ? EdgeInsets.zero : null,
                    onPressed: () => prefs.setWorkspaceMode(
                      isPro ? WorkspaceMode.simple : WorkspaceMode.pro,
                    ),
                    icon: Icon(
                      isPro
                          ? Icons.layers_outlined
                          : Icons.auto_awesome_outlined,
                      color: isPro
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  SizedBox(height: isCompactHeight ? 2 : 4),
                  IconButton(
                    key: const Key('desktop_disconnect_compact_btn'),
                    tooltip: l10n.dashboardDisconnect,
                    visualDensity: isCompactHeight
                        ? VisualDensity.compact
                        : VisualDensity.standard,
                    constraints: isCompactHeight
                        ? const BoxConstraints(minWidth: 34, minHeight: 34)
                        : null,
                    padding: isCompactHeight ? EdgeInsets.zero : null,
                    onPressed: () => runDisconnectFlow(
                      context,
                      conn,
                      context.read<DashboardViewModel>(),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 20),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const WorkspaceModeSwitcher(compact: true),
                  SizedBox(height: isCompactHeight ? 6 : 8),
                  SizedBox(
                    width: double.infinity,
                    height: isCompactHeight ? 32 : 36,
                    child: OutlinedButton.icon(
                      key: const Key('desktop_disconnect_btn'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => runDisconnectFlow(
                        context,
                        conn,
                        context.read<DashboardViewModel>(),
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 16),
                      label: Text(
                        AppLocalizations.of(context).uiDisconnect,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
      );

  Widget _buildDesktopTopbar(
    BuildContext context, {
    required AppLocalizations l10n,
    required bool isPro,
    required bool dashLoading,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required Color topbarSurface,
    required EdgeInsets mediaPad,
    required String currentTitle,
    required String searchShortcut,
  }) =>
      Container(
        key: const Key('desktop_topbar'),
        height: 56 + mediaPad.top,
        padding: EdgeInsets.fromLTRB(24, mediaPad.top, 24 + mediaPad.right, 0),
        decoration: BoxDecoration(
          color: topbarSurface,
          border: Border(bottom: BorderSide(color: colors.cardBorder)),
        ),
        child: LayoutBuilder(
          builder: (context, barConstraints) {
            final compactActions = barConstraints.maxWidth < 1120;
            final veryCompact = barConstraints.maxWidth < 880;
            return Row(
              children: [
                Expanded(
                  child: Text(
                    currentTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (veryCompact)
                  PoolDeckToolbarIconButton(
                    key: const Key('desktop_command_palette_btn'),
                    icon: Icons.search_rounded,
                    tooltip: AppLocalizations.of(context)
                        .deskSearch((searchShortcut).toString()),
                    onPressed: _openCommandPalette,
                  )
                else
                  SizedBox(
                    height: 34,
                    child: OutlinedButton.icon(
                      key: const Key('desktop_command_palette_btn'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        side: BorderSide(color: colors.cardBorder),
                      ),
                      onPressed: _openCommandPalette,
                      icon: const Icon(Icons.search_rounded, size: 15),
                      label: Text(
                        AppLocalizations.of(context)
                            .deskSearch((searchShortcut).toString()),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                const GlobalJobsAndAlertsActions(),
                const SizedBox(width: 8),
                ReadOnlyModePill(subtleWhenAdmin: !isPro),
                const SizedBox(width: 8),
                _buildWebUiButton(
                  context,
                  l10n: l10n,
                  theme: theme,
                  colors: colors,
                  iconOnly: !isPro || compactActions,
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: l10n.dashboardRefresh,
                  child: SizedBox(
                    height: 34,
                    child: OutlinedButton(
                      key: const Key('desktop_refresh_btn'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(34, 34),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        side: dashLoading
                            ? null
                            : BorderSide(color: colors.cardBorder),
                      ),
                      onPressed:
                          dashLoading ? null : _triggerContextAwareRefresh,
                      child: dashLoading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 17),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );

  Widget _buildWebUiButton(
    BuildContext context, {
    required AppLocalizations l10n,
    required ThemeData theme,
    required PoolDeckSemanticColors colors,
    required bool iconOnly,
  }) {
    final style = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      minimumSize: iconOnly ? const Size(34, 34) : null,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: BorderSide(color: colors.cardBorder),
      foregroundColor: theme.colorScheme.onSurfaceVariant,
    );
    if (iconOnly) {
      return Tooltip(
        message: l10n.dashboardOpenNativeUi,
        child: SizedBox(
          height: 34,
          child: OutlinedButton(
            style: style,
            onPressed: () =>
                context.read<DashboardViewModel>().openNativeWebUi(),
            child: const Icon(Icons.open_in_new_rounded, size: 16),
          ),
        ),
      );
    }
    return SizedBox(
      height: 34,
      child: OutlinedButton.icon(
        style: style,
        onPressed: () => context.read<DashboardViewModel>().openNativeWebUi(),
        icon: const Icon(Icons.open_in_new_rounded, size: 15),
        label: Text(
          AppLocalizations.of(context).deskWebui,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }
}

