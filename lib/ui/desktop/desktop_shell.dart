import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/command_palette_dialog.dart';
import 'package:pooldeck/ui/core/widgets/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/server_switcher_menu.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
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

  void _openCommandPalette() {
    PoolDeckCommandPalette.show(
      context,
      onTriggerAction: (actionId) {
        if (!mounted) return;
        if (actionId == 'open_care_pack') {
          RecommendedCarePackSheet.show(context);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final conn = context.watch<ConnectionViewModel>();
    final dashLoading = context.select<DashboardViewModel, bool>(
      (vm) => vm.isLoading,
    );
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isCollapsed = _manualCollapsed ?? (screenWidth < 1080);

    final navItems = [
      (Icons.dashboard_rounded, l10n.navOverview),
      (
        Icons.storage_rounded,
        isPro
            ? l10n.navStorage
            : (isZh ? '存储与备份' : 'Storage & Backup'),
      ),
      (
        Icons.folder_shared_rounded,
        isPro
            ? l10n.navSpaces
            : (isZh ? '共享与成员' : 'Shares & Family'),
      ),
      (Icons.cloud_done_rounded, l10n.navCloudServices),
      (
        Icons.tune_rounded,
        isPro
            ? l10n.navSystemOps
            : (isZh ? '系统管理' : 'System'),
      ),
      (
        Icons.settings_rounded,
        isZh ? '偏好设置' : 'Preferences',
      ),
    ];

    final currentTitle = navItems[
            widget.navigationShell.currentIndex.clamp(0, navItems.length - 1)]
        .$2;

    final bindings = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyK, control: true):
          _openCommandPalette,
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
          _openCommandPalette,
      const SingleActivator(LogicalKeyboardKey.keyR, control: true): () {
        final d = context.read<DashboardViewModel>();
        if (!d.isLoading) d.refresh();
      },
      const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () {
        final d = context.read<DashboardViewModel>();
        if (!d.isLoading) d.refresh();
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
                                        message: isPro
                                            ? (isZh
                                                ? '当前：专业模式（点击切回简洁模式）'
                                                : 'Pro Mode (click for Simple Mode)')
                                            : (isZh
                                                ? '当前：简洁模式（点击开启专业模式）'
                                                : 'Simple Mode (click for Pro Mode)'),
                                        child: IconButton(
                                          key: const Key(
                                            'desktop_compact_workspace_mode_btn',
                                          ),
                                          onPressed: () => prefs.setWorkspaceMode(
                                            isPro
                                                ? WorkspaceMode.simple
                                                : WorkspaceMode.pro,
                                          ),
                                          icon: Icon(
                                            isPro
                                                ? Icons.tune_rounded
                                                : Icons.auto_awesome_outlined,
                                            color: isPro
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
                                            context.read<DashboardViewModel>(),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const WorkspaceModeSwitcher(
                                        compact: true,
                                      ),
                                      const SizedBox(height: 8),
                                      SizedBox(
                                        width: double.infinity,
                                        child: OutlinedButton.icon(
                                          key: const Key(
                                            'desktop_disconnect_btn',
                                          ),
                                          onPressed: () => runDisconnectFlow(
                                            context,
                                            conn,
                                            context.read<DashboardViewModel>(),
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
                      child: LayoutBuilder(
                        builder: (context, barConstraints) {
                          // Prevent right-hand action buttons from crushing the
                          // page title on 1024–1280px desktop viewports (especially
                          // with longer English labels).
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
                                Tooltip(
                                  message: isZh ? '速查 Ctrl+K' : 'Search ⌘K',
                                  child: IconButton.outlined(
                                    key: const Key('desktop_command_palette_btn'),
                                    onPressed: _openCommandPalette,
                                    icon: const Icon(Icons.search_rounded, size: 18),
                                  ),
                                )
                              else
                                OutlinedButton.icon(
                                  key: const Key('desktop_command_palette_btn'),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                  ),
                                  onPressed: _openCommandPalette,
                                  icon: const Icon(Icons.search_rounded, size: 16),
                                  label: Text(
                                    isZh ? '速查 Ctrl+K' : 'Search ⌘K',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              const SizedBox(width: 10),
                              const ReadOnlyModePill(),
                              const SizedBox(width: 10),
                              if (compactActions)
                                Tooltip(
                                  message: l10n.dashboardOpenNativeUi,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: () => context
                                        .read<DashboardViewModel>()
                                        .openNativeWebUi(),
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 16,
                                    ),
                                    label: Text(isZh ? '原版后台' : 'WebUI'),
                                  ),
                                )
                              else
                                OutlinedButton.icon(
                                  onPressed: () => context
                                      .read<DashboardViewModel>()
                                      .openNativeWebUi(),
                                  icon: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 16,
                                  ),
                                  label: Text(l10n.dashboardOpenNativeUi),
                                ),
                              const SizedBox(width: 10),
                              FilledButton.tonalIcon(
                                onPressed: dashLoading
                                    ? null
                                    : () => context
                                        .read<DashboardViewModel>()
                                        .refresh(),
                                icon: dashLoading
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
                          );
                        },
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
    return PoolDeckLogo(size: size, showShadow: true);
  }
}
