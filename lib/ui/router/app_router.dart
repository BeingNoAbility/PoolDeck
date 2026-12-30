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

class _StaticValueListenable<T> implements ValueListenable<T> {
  const _StaticValueListenable(this.value);

  @override
  final T value;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// Resolves the active top-of-stack URI from [router], descending through any
/// `context.push` [ImperativeRouteMatch] entries that `RouteMatchList.uri`
/// intentionally omits.
Uri resolveCurrentRouterUri(GoRouter router) {
  var config = router.routerDelegate.currentConfiguration;
  while (config.isNotEmpty) {
    final last = config.last;
    if (last is ImperativeRouteMatch) {
      config = last.matches;
    } else {
      break;
    }
  }
  return config.uri;
}

/// Maps form-factor-specific locations cleanly when resizing across the 900dp
/// breakpoint. Returns `null` when [uri] is already valid on [target].
///
/// Desktop -> Mobile preserves `/storage?tab=protection` natively because
/// [MobileStoragePage] owns the Protection tab directly.
String? mapLocationAcrossFormFactors(Uri uri, UiFormFactor target) {
  final path = uri.path;
  final qp = uri.queryParameters;
  final tab = qp['tab'];

  if (path == '/spaces' && tab == 'tree') {
    return '/storage?tab=datasets';
  }

  if (target == UiFormFactor.mobile) {
    if (path == '/settings') return '/device';
    if (path == '/virtualization') return '/apps?tab=vms';
    if (path == '/system') {
      final parsed = SystemOpsTab.parse(tab);
      if (parsed == SystemOpsTab.audit) return '/device/config-vault';
      return '/device/ops/${parsed.name}';
    }
    return null;
  }

  if (path == '/device') return '/settings';
  if (path == '/device/config-vault') return '/system?tab=audit';
  if (path == '/device/protection') {
    final storageQuery = <String, String>{
      'tab': 'protection',
      if ((qp['section'] ?? '').isNotEmpty) 'section': qp['section']!,
      if ((qp['task'] ?? '').isNotEmpty) 'task': qp['task']!,
    };
    return Uri(path: '/storage', queryParameters: storageQuery).toString();
  }
  if (path.startsWith('/device/ops/')) {
    final rawTab = path.substring('/device/ops/'.length);
    final parsed = SystemOpsTab.parse(rawTab);
    return '/system?tab=${parsed.name}';
  }
  if (path == '/apps' && tab == 'vms') {
    return '/virtualization';
  }
  return null;
}

GoRouter createPoolDeckRouter({
  required ConnectionViewModel connectionViewModel,
  UiFormFactor? formFactor,
  ValueListenable<UiFormFactor>? formFactorListenable,
  String initialLocation = '/onboarding',
}) {
  final listenable = formFactorListenable ??
      _StaticValueListenable<UiFormFactor>(
        formFactor ?? detectDefaultFormFactor(),
      );
  final rootNavigatorKey = GlobalKey<NavigatorState>(
    debugLabel: 'pooldeck_root_nav',
  );
  final refreshListenable = Listenable.merge([
    connectionViewModel,
    listenable,
  ]);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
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
      return mapLocationAcrossFormFactors(state.uri, listenable.value);
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => ValueListenableBuilder<UiFormFactor>(
          valueListenable: listenable,
          builder: (_, ff, _) => ff == UiFormFactor.mobile
              ? const MobileOnboardingPage()
              : const DesktopOnboardingPage(),
        ),
      ),
      _buildUnifiedShellRoute(
        rootNavigatorKey: rootNavigatorKey,
        formFactorListenable: listenable,
      ),
    ],
  );
}

RouteBase _buildUnifiedShellRoute({
  required GlobalKey<NavigatorState> rootNavigatorKey,
  required ValueListenable<UiFormFactor> formFactorListenable,
}) {
  final shellContainerKey = GlobalKey(debugLabel: 'pooldeck_shell_stack');
  return StatefulShellRoute(
    builder: (context, state, navigationShell) =>
        ValueListenableBuilder<UiFormFactor>(
      valueListenable: formFactorListenable,
      builder: (_, ff, _) => ff == UiFormFactor.mobile
          ? MobileShell(navigationShell: navigationShell)
          : DesktopShell(navigationShell: navigationShell),
    ),
    navigatorContainerBuilder: (context, navigationShell, children) =>
        Semantics(
      key: shellContainerKey,
      container: true,
      child: IndexedStack(
        index: navigationShell.currentIndex,
        children: [
          for (var i = 0; i < children.length; i++)
            Offstage(
              offstage: i != navigationShell.currentIndex,
              child: TickerMode(
                enabled: i == navigationShell.currentIndex,
                child: children[i],
              ),
            ),
        ],
      ),
    ),
    branches: [
      ..._buildPrimaryAdaptiveBranches(formFactorListenable),
      ..._buildFormFactorSpecificBranches(rootNavigatorKey),
    ],
  );
}

List<StatefulShellBranch> _buildPrimaryAdaptiveBranches(
  ValueListenable<UiFormFactor> formFactorListenable,
) =>
    [
      // Branch 0: Overview
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/overview',
            builder: (_, _) => ValueListenableBuilder<UiFormFactor>(
              valueListenable: formFactorListenable,
              builder: (_, ff, _) => ff == UiFormFactor.mobile
                  ? const MobileDashboardPage()
                  : const DesktopDashboardPage(),
            ),
          ),
        ],
      ),
      // Branch 1: Storage
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/storage',
            builder: (_, state) => ValueListenableBuilder<UiFormFactor>(
              valueListenable: formFactorListenable,
              builder: (_, ff, _) => ff == UiFormFactor.mobile
                  ? MobileStoragePage(
                      initialTab: state.uri.queryParameters['tab'],
                      focusPool: state.uri.queryParameters['pool'],
                      focusSection: state.uri.queryParameters['section'],
                      focusTask: state.uri.queryParameters['task'],
                      focusNonce: state.extra,
                    )
                  : DesktopStoragePage(
                      initialTab: state.uri.queryParameters['tab'],
                      focusPool: state.uri.queryParameters['pool'],
                      focusSection: state.uri.queryParameters['section'],
                      focusTask: state.uri.queryParameters['task'],
                      focusNonce: state.extra,
                    ),
            ),
          ),
        ],
      ),
      // Branch 2: Spaces / Shares
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/spaces',
            builder: (_, state) => ValueListenableBuilder<UiFormFactor>(
              valueListenable: formFactorListenable,
              builder: (_, ff, _) => ff == UiFormFactor.mobile
                  ? MobileSpacesPage(
                      initialTab: state.uri.queryParameters['tab'],
                      focusNonce: state.extra,
                    )
                  : DesktopSpacesPage(
                      initialTab: state.uri.queryParameters['tab'],
                      focusShare: state.uri.queryParameters['share'],
                      focusNonce: state.extra,
                    ),
            ),
          ),
        ],
      ),
      // Branch 3: Apps
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/apps',
            builder: (_, state) => ValueListenableBuilder<UiFormFactor>(
              valueListenable: formFactorListenable,
              builder: (_, ff, _) => ff == UiFormFactor.mobile
                  ? MobileAppsPage(
                      initialTab: state.uri.queryParameters['tab'],
                      focusApp: state.uri.queryParameters['app'],
                      focusNonce: state.extra,
                    )
                  : DesktopAppsPage(
                      initialTab: state.uri.queryParameters['tab'],
                      focusApp: state.uri.queryParameters['app'],
                      focusNonce: state.extra,
                    ),
            ),
          ),
        ],
      ),
    ];

List<StatefulShellBranch> _buildFormFactorSpecificBranches(
  GlobalKey<NavigatorState> rootNavigatorKey,
) =>
    [
      // Branch 4: System Ops (Desktop)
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
      // Branch 5: Settings / Preferences (Desktop)
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/settings',
            builder: (_, _) => const DesktopSettingsPage(),
          ),
        ],
      ),
      // Branch 6: Virtualization (Desktop)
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
      // Branch 7: Device Hub & Mobile Root Sub-Routes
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
                  final tab = SystemOpsTab.parse(state.pathParameters['tab']);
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
    ];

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
