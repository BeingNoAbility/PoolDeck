import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/global_jobs_and_alerts_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/server_switcher_menu.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

/// Dedicated Mobile Navigation Shell (Material 3 5-Tab Bar aligned 1:1 with
/// Desktop's 5 core NAS domains: Overview, Storage, Shares, Apps, System).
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final conn = context.watch<ConnectionViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.cardBorder),
        ),
        title: LayoutBuilder(
          builder: (ctx, constraints) {
            final showEndpointBadge =
                conn.activeEndpoint != null && constraints.maxWidth >= 260;
            final titleBudget =
                constraints.maxWidth - (showEndpointBadge ? 116 : 0);
            final showLogo = titleBudget >= 104;
            final showChevron = titleBudget >= 56;
            if (constraints.maxWidth < 36) {
              return InkWell(
                key: const Key('mobile_server_switcher_btn'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => ServerSwitcherSheet.show(ctx),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: PoolDeckLogo(size: 24),
                ),
              );
            }
            return Row(
              children: [
                Flexible(
                  child: InkWell(
                    key: const Key('mobile_server_switcher_btn'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => ServerSwitcherSheet.show(ctx),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showLogo) ...[
                            const PoolDeckLogo(size: 26),
                            const SizedBox(width: 7),
                          ],
                          Flexible(
                            child: Text(
                              conn.activeProfile?.name ?? l10n.appTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          if (showChevron) ...[
                            const SizedBox(width: 2),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 17,
                              color:
                                  Theme.of(ctx).colorScheme.onSurfaceVariant,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (showEndpointBadge) ...[
                  const SizedBox(width: 6),
                  ConnectionBadgePill(
                    endpointType: conn.activeEndpoint!.type,
                    compact: true,
                  ),
                ],
              ],
            );
          },
        ),
        actions: [
          const GlobalJobsAndAlertsActions(compact: true),
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: ReadOnlyModePill(compact: true),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Tooltip(
              message: isPro
                  ? (isZh
                      ? '当前专业模式（点击切回简洁模式）'
                      : 'Pro Mode (Tap for Simple Mode)')
                  : (isZh
                      ? '当前简洁模式（点击切到专业模式）'
                      : 'Simple Mode (Tap for Pro Mode)'),
              child: SizedBox(
                height: 28,
                child: OutlinedButton.icon(
                  key: const Key('mobile_workspace_mode_toggle'),
                  onPressed: prefs.toggleWorkspaceMode,
                  style: OutlinedButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: isPro
                        ? colors.proBadgeContainer
                        : colors.neutralBadgeContainer,
                    foregroundColor: isPro
                        ? colors.proBadge
                        : theme.colorScheme.onSurfaceVariant,
                    side: BorderSide(
                      color: isPro
                          ? colors.proBadge.withValues(alpha: 0.4)
                          : colors.cardBorder,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: Icon(
                    isPro ? Icons.tune_rounded : Icons.layers_outlined,
                    size: 13.5,
                  ),
                  label: Text(
                    isPro
                        ? (isZh ? '专业' : 'Pro')
                        : (isZh ? '简洁' : 'Simple'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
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
              label: isZh ? '总览' : 'Home',
            ),
            NavigationDestination(
              icon: const Icon(Icons.storage_outlined),
              selectedIcon: const Icon(Icons.storage_rounded),
              label: isZh ? '存储' : 'Storage',
            ),
            NavigationDestination(
              icon: const Icon(Icons.folder_shared_outlined),
              selectedIcon: const Icon(Icons.folder_shared_rounded),
              label: isZh ? '共享' : 'Shares',
            ),
            NavigationDestination(
              icon: const Icon(Icons.apps_outlined),
              selectedIcon: const Icon(Icons.apps_rounded),
              label: isZh ? '应用' : 'Apps',
            ),
            NavigationDestination(
              icon: const Icon(Icons.tune_outlined),
              selectedIcon: const Icon(Icons.tune_rounded),
              label: isZh ? '系统' : 'System',
            ),
          ],
        ),
      ),
    );
  }
}
