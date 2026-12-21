import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/global_shell_banners.dart';
import 'package:pooldeck/ui/desktop/desktop_dashboard_page.dart';
import 'package:pooldeck/ui/desktop/desktop_onboarding_page.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';
import 'package:pooldeck/ui/desktop/desktop_shell.dart';
import 'package:pooldeck/ui/mobile/mobile_dashboard_page.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/mobile/mobile_secondary_pages.dart';
import 'package:pooldeck/ui/mobile/mobile_shell.dart';
import 'package:pooldeck/ui/mobile/mobile_storage_page.dart';
import 'package:pooldeck/ui/ops/system_ops_hub_page.dart';
import 'package:pooldeck/ui/protection/data_protection_hub_view.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/virtualization/virtual_machines_view.dart';

/// Shared width breakpoint separating wide multi-column desktop/tablet shells
/// (including 1280dp landscape Android) from single-column phone shells.
const double kPoolDeckWideLayoutBreakpoint = 900.0;

/// Explicit UI shell form factor (strictly separate UX rather than naive stretching).
enum UiFormFactor {
  mobile,
  desktop,
}

UiFormFactor detectDefaultFormFactor({double? logicalWidth}) {
  final width = logicalWidth ?? _currentViewportLogicalWidth();
  if (width != null && width > 0) {
    return width >= kPoolDeckWideLayoutBreakpoint
        ? UiFormFactor.desktop
        : UiFormFactor.mobile;
  }
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => UiFormFactor.mobile,
    _ => UiFormFactor.desktop,
  };
}

double? _currentViewportLogicalWidth() {
  final views = WidgetsBinding.instance.platformDispatcher.views;
  if (views.isEmpty) return null;
  final view = views.first;
  if (view.physicalSize.width <= 0 || view.devicePixelRatio <= 0) return null;
  return view.physicalSize.width / view.devicePixelRatio;
}

GoRouter createPoolDeckRouter({
  required ConnectionViewModel connectionViewModel,
  required UiFormFactor formFactor,
  String initialLocation = '/onboarding',
}) {
  final isMobile = formFactor == UiFormFactor.mobile;
  final rootNavigatorKey = GlobalKey<NavigatorState>(
    debugLabel: 'pooldeck_root_nav',
  );

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    refreshListenable: connectionViewModel,
    redirect: (context, state) {
      final isOnboarding = state.matchedLocation == '/onboarding';
      // Explicit SessionPhase guard: ONLY redirect to /onboarding when the user
      // has no established session. During transient reconnections, preserve
      // the active route & form context and let the shell show a reconnect bar.
      if (!connectionViewModel.hasActiveSession && !isOnboarding) {
        return '/onboarding';
      }
      if (connectionViewModel.isConnected && isOnboarding) {
        return '/overview';
      }
      // Route `/spaces?tab=tree` cleanly to Storage's Datasets & ZVOLs tab on
      // both platforms, and map Desktop `/virtualization` <-> Mobile `/apps?tab=vms`.
      if (state.uri.path == '/spaces' &&
          state.uri.queryParameters['tab'] == 'tree') {
        return '/storage?tab=datasets';
      }
      if (isMobile && state.uri.path == '/virtualization') {
        return '/apps?tab=vms';
      }
      if (!isMobile &&
          state.uri.path == '/apps' &&
          state.uri.queryParameters['tab'] == 'vms') {
        return '/virtualization';
      }
      if (isMobile && state.uri.path == '/system') {
        final parsed = SystemOpsTab.parse(state.uri.queryParameters['tab']);
        if (parsed == SystemOpsTab.audit) return '/device/config-vault';
        return '/device/ops/${parsed.name}';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => isMobile
            ? const MobileOnboardingPage()
            : const DesktopOnboardingPage(),
      ),
      if (isMobile)
        ..._buildMobileRoutes(rootNavigatorKey)
      else
        _buildDesktopShellRoute(),
    ],
  );
}

List<RouteBase> _buildMobileRoutes(GlobalKey<NavigatorState> rootNavigatorKey) =>
    [
      GoRoute(
        path: '/system',
        redirect: (_, state) {
          final parsed = SystemOpsTab.parse(state.uri.queryParameters['tab']);
          if (parsed == SystemOpsTab.audit) return '/device/config-vault';
          return '/device/ops/${parsed.name}';
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MobileShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/overview',
                builder: (_, _) => const MobileDashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/storage',
                builder: (_, state) => MobileStoragePage(
                  initialTab: state.uri.queryParameters['tab'],
                  focusPool: state.uri.queryParameters['pool'],
                  focusSection: state.uri.queryParameters['section'],
                  focusTask: state.uri.queryParameters['task'],
                  focusNonce: state.extra,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/spaces',
                builder: (_, state) => MobileSpacesPage(
                  initialTab: state.uri.queryParameters['tab'],
                  focusNonce: state.extra,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/apps',
                builder: (_, state) => MobileAppsPage(
                  initialTab: state.uri.queryParameters['tab'],
                  focusApp: state.uri.queryParameters['app'],
                  focusNonce: state.extra,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/device',
                builder: (_, _) => const MobileDevicePage(),
                routes: [
                  GoRoute(
                    path: 'config-vault',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (ctx, _) => _MobileSubRouteScaffold(
                      backButtonKey: const Key('mobile_config_vault_back_btn'),
                      fallbackRoute: '/device',
                      title: AppLocalizations.of(ctx).navConfigVault,
                      body: const ConfigVaultPage(),
                    ),
                  ),
                  GoRoute(
                    path: 'protection',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (ctx, state) => _MobileSubRouteScaffold(
                      backButtonKey: const Key('mobile_protection_back_btn'),
                      fallbackRoute: '/storage?tab=protection',
                      title: AppLocalizations.of(ctx).storageTabProtection,
                      body: DataProtectionHubView(
                        focusSection: state.uri.queryParameters['section'],
                        focusTask: state.uri.queryParameters['task'],
                        focusNonce: state.extra,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'ops/:tab',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (ctx, state) {
                      final tab =
                          SystemOpsTab.parse(state.pathParameters['tab']);
                      return _MobileSubRouteScaffold(
                        backButtonKey: Key('mobile_ops_${tab.name}_back_btn'),
                        fallbackRoute: '/device',
                        title: MobileSingleSystemOpsBody.titleFor(ctx, tab),
                        body: MobileSingleSystemOpsBody(tab: tab),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ];

RouteBase _buildDesktopShellRoute() => StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          DesktopShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/overview',
              builder: (_, _) => const DesktopDashboardPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/storage',
              builder: (_, state) => DesktopStoragePage(
                initialTab: state.uri.queryParameters['tab'],
                focusPool: state.uri.queryParameters['pool'],
                focusSection: state.uri.queryParameters['section'],
                focusTask: state.uri.queryParameters['task'],
                focusNonce: state.extra,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/spaces',
              builder: (_, state) => DesktopSpacesPage(
                initialTab: state.uri.queryParameters['tab'],
                focusShare: state.uri.queryParameters['share'],
                focusNonce: state.extra,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/apps',
              builder: (_, state) => DesktopAppsPage(
                initialTab: state.uri.queryParameters['tab'],
                focusApp: state.uri.queryParameters['app'],
                focusNonce: state.extra,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/system',
              builder: (_, state) => SystemOpsHubPage(
                initialTab: state.uri.queryParameters['tab'],
                focusNonce: state.extra,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (_, _) => const DesktopSettingsPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/virtualization',
              builder: (_, _) => const SingleChildScrollView(
                padding: EdgeInsets.all(24),
                child: PoolDeckFormConstrainedBody(
                  maxWidth: 1040,
                  child: VirtualMachinesView(),
                ),
              ),
            ),
          ],
        ),
      ],
    );

/// Shared root-navigator Scaffold for mobile sub-routes so global banners
/// (reconnect status & 60s network anti-lockout Keep Changes / Rollback) stay
/// permanently accessible even outside [MobileShell].
class _MobileSubRouteScaffold extends StatelessWidget {
  const _MobileSubRouteScaffold({
    required this.backButtonKey,
    required this.fallbackRoute,
    required this.title,
    required this.body,
  });

  final Key backButtonKey;
  final String fallbackRoute;
  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: backButtonKey,
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(fallbackRoute);
            }
          },
        ),
        title: Text(title),
      ),
      body: Column(
        children: [
          const GlobalShellBanners(compact: true),
          Expanded(child: body),
        ],
      ),
    );
  }
}
