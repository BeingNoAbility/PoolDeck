import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/server_switcher_menu.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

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
  /// `null` follows viewport auto-collapse (`width < 1080`); explicit bool
  /// honors the user's manual toggle.
  bool? _manualCollapsed;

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
    final dash = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isCollapsed = _manualCollapsed ?? (screenWidth < 1080);

    final navItems = [
      (Icons.dashboard_rounded, l10n.navOverview),
      (Icons.storage_rounded, l10n.navStorage),
      (Icons.folder_shared_rounded, l10n.navSpaces),
      (Icons.cloud_done_rounded, l10n.navCloudServices),
      (Icons.archive_rounded, l10n.navConfigVault),
      (Icons.tune_rounded, l10n.navSystemOps),
      (Icons.settings_rounded, l10n.navSettings),
    ];

    final currentTitle = navItems[
            widget.navigationShell.currentIndex.clamp(0, navItems.length - 1)]
        .$2;

    final bindings = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyR, control: true): () {
        if (!dash.isLoading) dash.refresh();
      },
      const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () {
        if (!dash.isLoading) dash.refresh();
      },
      const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
          _selectBranch(0),
      const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
          _selectBranch(1),
      const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
          _selectBranch(2),
      const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
          _selectBranch(3),
      const SingleActivator(LogicalKeyboardKey.digit5, control: true): () =>
          _selectBranch(4),
      const SingleActivator(LogicalKeyboardKey.digit6, control: true): () =>
          _selectBranch(5),
      const SingleActivator(LogicalKeyboardKey.digit7, control: true): () =>
          _selectBranch(6),
      const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () =>
          _selectBranch(0),
      const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () =>
          _selectBranch(1),
      const SingleActivator(LogicalKeyboardKey.digit3, meta: true): () =>
          _selectBranch(2),
      const SingleActivator(LogicalKeyboardKey.digit4, meta: true): () =>
          _selectBranch(3),
      const SingleActivator(LogicalKeyboardKey.digit5, meta: true): () =>
          _selectBranch(4),
      const SingleActivator(LogicalKeyboardKey.digit6, meta: true): () =>
          _selectBranch(5),
      const SingleActivator(LogicalKeyboardKey.digit7, meta: true): () =>
          _selectBranch(6),
    };

    final sidebarSurface = theme.brightness == Brightness.dark
        ? const Color(0xFF111A2C)
        : const Color(0xFFFAFCFF);
    final topbarSurface = theme.brightness == Brightness.dark
        ? const Color(0xFF101829)
        : const Color(0xFFFFFFFF);

    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              // Collapsible Soft Left Sidebar
              AnimatedContainer(
                key: const Key('desktop_sidebar'),
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: isCollapsed ? 76 : 232,
                decoration: BoxDecoration(
                  color: sidebarSurface,
                  border: Border(
                    right: BorderSide(color: colors.cardBorder),
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: LayoutBuilder(
                    builder: (context, sidebarConstraints) {
                      final compactView = sidebarConstraints.maxWidth < 214;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Brand + Collapse Toggle Header
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              compactView ? 12 : 18,
                              18,
                              compactView ? 12 : 12,
                              12,
                            ),
                            child: compactView
                                ? Column(
                                    children: [
                                      _BrandLogoMark(colors: colors, size: 36),
                                      const SizedBox(height: 10),
                                      Tooltip(
                                        message: l10n.sidebarExpandTooltip,
                                        child: IconButton(
                                          key: const Key(
                                            'desktop_sidebar_toggle_btn',
                                          ),
                                          onPressed: () => setState(
                                            () => _manualCollapsed = false,
                                          ),
                                          icon: const Icon(
                                            Icons
                                                .keyboard_double_arrow_right_rounded,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          _BrandLogoMark(
                                            colors: colors,
                                            size: 34,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              l10n.appTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleLarge
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.3,
                                              ),
                                            ),
                                          ),
                                          Tooltip(
                                            message:
                                                l10n.sidebarCollapseTooltip,
                                            child: IconButton(
                                              key: const Key(
                                                'desktop_sidebar_toggle_btn',
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: () => setState(
                                                () => _manualCollapsed = true,
                                              ),
                                              icon: const Icon(
                                                Icons
                                                    .keyboard_double_arrow_left_rounded,
                                                size: 20,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
                                      InkWell(
                                        key: const Key(
                                          'desktop_server_switcher_btn',
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () =>
                                            ServerSwitcherSheet.show(context),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: colors.baySurface,
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            border: Border.all(
                                              color: colors.cardBorder,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      conn.activeProfile?.name ??
                                                          'TrueNAS',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme.labelLarge
                                                          ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                  Icon(
                                                    Icons
                                                        .unfold_more_rounded,
                                                    size: 16,
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              if (conn.activeEndpoint != null)
                                                ConnectionBadgePill(
                                                  endpointType:
                                                      conn.activeEndpoint!.type,
                                                  compact: true,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                          if (compactView && conn.activeEndpoint != null) ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Center(
                                child: Tooltip(
                                  message: conn.activeProfile?.name ?? 'TrueNAS',
                                  child: Container(
                                    width: 40,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: colors.baySurface,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: colors.cardBorder,
                                      ),
                                    ),
                                    child: Icon(
                                      switch (conn.activeEndpoint!.type) {
                                        ActiveEndpointType.lan =>
                                          Icons.wifi_rounded,
                                        ActiveEndpointType.remote =>
                                          Icons.vpn_lock_rounded,
                                        ActiveEndpointType.demo =>
                                          Icons.science_rounded,
                                      },
                                      size: 16,
                                      color: switch (conn.activeEndpoint!.type) {
                                        ActiveEndpointType.lan =>
                                          colors.healthy,
                                        ActiveEndpointType.remote =>
                                          theme.colorScheme.primary,
                                        ActiveEndpointType.demo =>
                                          colors.protected,
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const Divider(height: 1),
                          Expanded(
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              itemCount: navItems.length,
                              itemBuilder: (context, index) {
                                final (icon, label) = navItems[index];
                                final selected =
                                    widget.navigationShell.currentIndex ==
                                        index;
                                final activeBg =
                                    theme.brightness == Brightness.dark
                                        ? const Color(0xFF16324F)
                                        : const Color(0xFFE0F2FE);
                                final fgColor = selected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant;

                                if (compactView) {
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Tooltip(
                                      message: label,
                                      child: Semantics(
                                        button: true,
                                        selected: selected,
                                        label: label,
                                        child: Material(
                                          color: selected
                                              ? activeBg
                                              : Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          child: InkWell(
                                            key: Key('desktop_nav_item_$index'),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            onTap: () => _selectBranch(index),
                                            child: SizedBox(
                                              height: 44,
                                              child: Center(
                                                child: Icon(
                                                  icon,
                                                  size: 21,
                                                  color: fgColor,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Material(
                                    color: selected
                                        ? activeBg
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                    child: InkWell(
                                      key: Key('desktop_nav_item_$index'),
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => _selectBranch(index),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              icon,
                                              size: 20,
                                              color: fgColor,
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme.bodyMedium
                                                    ?.copyWith(
                                                  color: selected
                                                      ? theme
                                                          .colorScheme.primary
                                                      : theme
                                                          .colorScheme.onSurface,
                                                  fontWeight: selected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const Divider(height: 1),
                          Padding(
                            padding: EdgeInsets.all(compactView ? 10 : 12),
                            child: compactView
                                ? Column(
                                    children: [
                                      Tooltip(
                                        message: l10n.transparencyToggleLabel,
                                        child: IconButton(
                                          onPressed:
                                              prefs.toggleTechnicalDetails,
                                          icon: Icon(
                                            prefs.showTechnicalDetails
                                                ? Icons.code_rounded
                                                : Icons.code_off_rounded,
                                            color: prefs.showTechnicalDetails
                                                ? theme.colorScheme.primary
                                                : theme.colorScheme
                                                    .onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Tooltip(
                                        message: l10n.dashboardDisconnect,
                                        child: IconButton(
                                          key: const Key(
                                            'desktop_disconnect_compact_btn',
                                          ),
                                          onPressed: () => runDisconnectFlow(
                                            context,
                                            conn,
                                            dash,
                                          ),
                                          icon: const Icon(
                                            Icons.logout_rounded,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    children: [
                                      SwitchListTile(
                                        dense: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        title: Text(
                                          l10n.transparencyToggleLabel,
                                          style: theme.textTheme.labelMedium,
                                        ),
                                        value: prefs.showTechnicalDetails,
                                        onChanged:
                                            prefs.setShowTechnicalDetails,
                                      ),
                                      const SizedBox(height: 6),
                                      SizedBox(
                                        width: double.infinity,
                                        child: OutlinedButton.icon(
                                          key: const Key(
                                            'desktop_disconnect_btn',
                                          ),
                                          onPressed: () => runDisconnectFlow(
                                            context,
                                            conn,
                                            dash,
                                          ),
                                          icon: const Icon(
                                            Icons.logout_rounded,
                                            size: 16,
                                          ),
                                          label: Text(l10n.dashboardDisconnect),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),

              // Main Workspace Area
              Expanded(
                child: Column(
                  children: [
                    Container(
                      height: 68,
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      decoration: BoxDecoration(
                        color: topbarSurface,
                        border: Border(
                          bottom: BorderSide(color: colors.cardBorder),
                        ),
                      ),
                      child: Row(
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
                          const ReadOnlyModePill(),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: dash.openNativeWebUi,
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 16,
                            ),
                            label: Text(l10n.dashboardOpenNativeUi),
                          ),
                          const SizedBox(width: 10),
                          FilledButton.tonalIcon(
                            onPressed: dash.isLoading ? null : dash.refresh,
                            icon: dash.isLoading
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(l10n.dashboardRefresh),
                          ),
                        ],
                      ),
                    ),
                    const SessionConnectionStatusBanner(),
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
}

class _BrandLogoMark extends StatelessWidget {
  const _BrandLogoMark({
    required this.colors,
    required this.size,
  });

  final PoolDeckSemanticColors colors;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.heroGradientStart, colors.heroGradientEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.30),
        boxShadow: [
          BoxShadow(
            color: colors.heroGradientStart.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(
        Icons.dns_rounded,
        color: Colors.white,
        size: size * 0.56,
      ),
    );
  }
}
