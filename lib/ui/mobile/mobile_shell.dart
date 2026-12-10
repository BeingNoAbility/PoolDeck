import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/server_switcher_menu.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

/// Dedicated Mobile Navigation Shell (Bottom 4-Tab Bar optimized for thumb reach).
class MobileShell extends StatelessWidget {
  const MobileShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  void _onSelect(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final conn = context.watch<ConnectionViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final colors = context.semanticColors;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.cardBorder),
        ),
        title: Row(
          children: [
            Flexible(
              child: InkWell(
                key: const Key('mobile_server_switcher_btn'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => ServerSwitcherSheet.show(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              colors.heroGradientStart,
                              colors.heroGradientEnd,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.dns_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          conn.activeProfile?.name ?? l10n.appTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (conn.activeEndpoint != null) ...[
              const SizedBox(width: 6),
              ConnectionBadgePill(
                endpointType: conn.activeEndpoint!.type,
                compact: true,
              ),
            ],
          ],
        ),
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: 2),
            child: ReadOnlyModePill(compact: true),
          ),
          IconButton(
            key: const Key('mobile_workspace_mode_toggle'),
            tooltip: prefs.isProMode
                ? (Localizations.localeOf(context).languageCode == 'zh'
                    ? '当前专业模式（点击切回简洁模式）'
                    : 'Pro Mode (Tap for Simple Mode)')
                : (Localizations.localeOf(context).languageCode == 'zh'
                    ? '当前简洁模式（点击切到专业模式）'
                    : 'Simple Mode (Tap for Pro Mode)'),
            icon: Icon(
              prefs.isProMode
                  ? Icons.tune_rounded
                  : Icons.auto_awesome_outlined,
              color: prefs.isProMode
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            onPressed: prefs.toggleTechnicalDetails,
          ),
        ],
      ),
      body: Column(
        children: [
          const SessionConnectionStatusBanner(),
          Expanded(child: navigationShell),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.cardBorder)),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _onSelect,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.dashboard_outlined),
              selectedIcon: const Icon(Icons.dashboard_rounded),
              label: l10n.navOverview,
            ),
            NavigationDestination(
              icon: const Icon(Icons.folder_shared_outlined),
              selectedIcon: const Icon(Icons.folder_shared_rounded),
              label: l10n.navSpaces,
            ),
            NavigationDestination(
              icon: const Icon(Icons.cloud_outlined),
              selectedIcon: const Icon(Icons.cloud_done_rounded),
              label: l10n.navCloudServices,
            ),
            NavigationDestination(
              icon: const Icon(Icons.memory_outlined),
              selectedIcon: const Icon(Icons.memory_rounded),
              label: Localizations.localeOf(context).languageCode == 'zh'
                  ? '管理'
                  : 'Manage',
            ),
          ],
        ),
      ),
    );
  }
}
