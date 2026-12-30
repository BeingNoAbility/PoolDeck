import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/network_and_automation_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/app_runtime_info.dart';
import 'package:pooldeck/domain/models/biometric_auth_result.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/domain/use_cases/alert_destination_resolver.dart';
import 'package:pooldeck/domain/use_cases/app_version_comparator.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';
import 'package:pooldeck/ui/apps/installed_app_card.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';
import 'package:pooldeck/ui/connection/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/controllers/alert_navigation_coordinator.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/command_palette_dialog.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_about_and_update_tile.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_status_banners.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_toolbar_icon_button.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/system_pulse_card.dart';
import 'package:pooldeck/ui/desktop/desktop_dashboard_page.dart';
import 'package:pooldeck/ui/desktop/desktop_onboarding_page.dart';
import 'package:pooldeck/ui/mobile/mobile_dashboard_page.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/mobile/mobile_secondary_pages.dart';
import 'package:pooldeck/ui/ops/automation_and_boot_view.dart';
import 'package:pooldeck/ui/ops/network_ops_view.dart';
import 'package:pooldeck/ui/ops/notifications_ops_view.dart';
import 'package:pooldeck/ui/ops/security_2fa_ops_view.dart';
import 'package:pooldeck/ui/ops/services_ops_view.dart';
import 'package:pooldeck/ui/ops/system_general_and_keys_view.dart';
import 'package:pooldeck/ui/protection/data_protection_hub_view.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/pulse_metrics_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/virtualization/virtual_machines_view.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../fakes/strict_demo_server.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) =>
      const Stream.empty();
}

class _SpyUpdateChecker implements AppUpdateChecker {
  _SpyUpdateChecker(this.result);

  AppUpdateCheckResult result;
  int callCount = 0;
  AppRuntimeInfo? lastRuntimeInfo;

  @override
  Future<AppUpdateCheckResult> checkForUpdates(
    AppRuntimeInfo runtimeInfo,
  ) async {
    callCount++;
    lastRuntimeInfo = runtimeInfo;
    return result;
  }
}

class _SwitchTofuConnectionViewModel extends ConnectionViewModel {
  _SwitchTofuConnectionViewModel({
    required super.repository,
    required super.vaultService,
    required super.discoveryService,
  });

  PendingCertificateChallenge? testChallenge;

  @override
  PendingCertificateChallenge? get pendingCertChallenge =>
      testChallenge ?? super.pendingCertChallenge;

  @override
  void dismissPendingCertificate() {
    testChallenge = null;
    super.dismissPendingCertificate();
    notifyListeners();
  }
}

double _channelLinear(double channel) => channel <= 0.03928
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

double _contrastRatio(Color fg, Color bg) {
  final l1 = 0.2126 * _channelLinear(fg.r) +
      0.7152 * _channelLinear(fg.g) +
      0.0722 * _channelLinear(fg.b);
  final l2 = 0.2126 * _channelLinear(bg.r) +
      0.7152 * _channelLinear(bg.g) +
      0.0722 * _channelLinear(bg.b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

Widget _wrapApp({
  Key? appKey,
  required Widget child,
  ThemeData? theme,
  Locale locale = const Locale('en'),
  double textScale = 1.0,
  EdgeInsets padding = EdgeInsets.zero,
  List<SingleChildWidget> providers = const [],
}) {
  final app = MaterialApp(
    key: appKey,
    locale: locale,
    theme: theme ?? PoolDeckTheme.light(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (ctx, w) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(
        textScaler: TextScaler.linear(textScale),
        padding: padding,
        viewPadding: padding,
      ),
      child: w!,
    ),
    home: Scaffold(body: child),
  );
  if (providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 60,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
}

Future<void> _teardownApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(seconds: 30));
}

Future<({
  TrueNasRpcClient rpc,
  InMemorySecureVaultService vault,
  SessionRepository repo,
  ConnectionViewModel conn,
  AppPreferencesViewModel prefs,
  DashboardViewModel dash,
  PulseMetricsViewModel pulse,
  SystemOpsViewModel ops,
  NetworkAndAutomationViewModel net,
  DataProtectionViewModel dp,
  SharingAndPoolViewModel sp,
  VirtualizationViewModel virt,
  ApiCompatibilityViewModel compat,
})> _connectDemoStack(
  WidgetTester tester, {
  bool readOnly = false,
}) async {
  final tempDir = Directory.systemTemp.createTempSync('pooldeck_track_c_');
  final strict = createStrictDemoServer(appsPoolConfigured: true);
  final server = strict.server;
  await tester.runAsync(server.start);
  addTearDown(() async {
    await tester.runAsync(server.stop);
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  final rpc = TrueNasRpcClient();
  final vault = InMemorySecureVaultService();
  final prefsStore = InMemoryUiPreferencesStore();
  final configVault = LocalFileConfigVaultService(
    rootDirectory: tempDir,
    masterKeyProvider: vault.getOrCreateVaultMasterKey,
  );
  final repo = SessionRepository(
    rpcClient: rpc,
    vaultService: vault,
    endpointResolver: EndpointResolver(),
    configVaultService: configVault,
  );
  final conn = ConnectionViewModel(
    repository: repo,
    vaultService: vault,
    discoveryService: _IdleDiscovery(),
  );
  final prefs = AppPreferencesViewModel(
    vaultService: vault,
    prefsStore: prefsStore,
    initialLocale: const Locale('en'),
  );
  final pulse = PulseMetricsViewModel();
  final dash = DashboardViewModel(
    sessionRepository: repo,
    prefsStore: prefsStore,
    externalStoreService: ExternalAppStoreService(inMemoryOnly: true),
    pulseMetricsViewModel: pulse,
    enableDemoPeriodicTimers: false,
  );
  final ops = SystemOpsViewModel(
    repository: SystemOpsRepository(rpcClient: rpc, sessionRepository: repo),
    dashboardViewModel: dash,
  );
  final net = NetworkAndAutomationViewModel(
    repository: NetworkAndAutomationRepository(
      rpcClient: rpc,
      sessionRepository: repo,
    ),
    dashboardViewModel: dash,
  );
  final dp = DataProtectionViewModel(
    repository: DataProtectionRepository(
      rpcClient: rpc,
      sessionRepository: repo,
    ),
    dashboardViewModel: dash,
  );
  final sp = SharingAndPoolViewModel(
    repository: SharingAndPoolRepository(
      rpcClient: rpc,
      sessionRepository: repo,
    ),
    dashboardViewModel: dash,
  );
  final virt = VirtualizationViewModel(
    repository: VirtualizationRepository(
      rpcClient: rpc,
      sessionRepository: repo,
    ),
    dashboardViewModel: dash,
  );
  final compat = ApiCompatibilityViewModel(
    rpcClient: rpc,
    sessionRepository: repo,
  );

  addTearDown(() async {
    compat.dispose();
    virt.dispose();
    sp.dispose();
    dp.dispose();
    net.dispose();
    ops.dispose();
    pulse.dispose();
    dash.dispose();
    prefs.dispose();
    conn.dispose();
    await tester.runAsync(rpc.dispose);
  });

  await tester.runAsync(
    () => conn.connectServer(
      profile: NasServerProfile(
        id: 'track-c-demo',
        name: 'Demo Lab NAS',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
      ),
      apiKey: '1-demo-pooldeck-key',
      readOnlyMode: readOnly,
    ),
  );
  await tester.runAsync(() => dash.refresh(forceRefresh: true));
  await tester.runAsync(() => ops.loadServices(force: true));
  await tester.runAsync(() => ops.loadNotifications(force: true));
  await tester.runAsync(() => ops.loadSecurity(force: true));
  await tester.runAsync(() => ops.loadGeneralAndKeys(force: true));
  await tester.runAsync(() => net.loadNetwork(force: true));
  await tester.runAsync(() => net.loadAutomation(force: true));
  await tester.runAsync(() => dp.loadAll(force: true));
  await tester.runAsync(() => sp.loadAccounts(force: true));
  await tester.runAsync(() => virt.loadAll(force: true));

  return (
    rpc: rpc,
    vault: vault,
    repo: repo,
    conn: conn,
    prefs: prefs,
    dash: dash,
    pulse: pulse,
    ops: ops,
    net: net,
    dp: dp,
    sp: sp,
    virt: virt,
    compat: compat,
  );
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('UX-01 WCAG 2.2 AA Contrast & Alert Badge Non-Occlusion', () {
    testWidgets(
      'PoolDeckToolbarIconButton alert badge uses criticalFill/onCriticalFill (>= 4.5:1) and never covers bell icon at 2.0x',
      (tester) async {
        for (final theme in [PoolDeckTheme.light(), PoolDeckTheme.dark()]) {
          await tester.pumpWidget(
            _wrapApp(
              theme: theme,
              textScale: 2.0,
              child: Center(
                child: PoolDeckToolbarIconButton(
                  key: const Key('test_alert_btn'),
                  icon: Icons.notifications_outlined,
                  tooltip: 'Alerts',
                  badgeCount: 12,
                  ensureMobileTouchTarget: true,
                  onPressed: () {},
                ),
              ),
            ),
          );
          await tester.pump();

          final badgeContainer = tester.widget<Container>(
            find.byKey(const Key('toolbar_icon_alert_badge')),
          );
          final deco = badgeContainer.decoration! as BoxDecoration;
          final badgeText = tester.widget<Text>(find.text('12'));
          final ratio = _contrastRatio(badgeText.style!.color!, deco.color!);
          expect(ratio, greaterThanOrEqualTo(4.5));

          // Verify bell icon is not fully covered by the badge at 2.0x
          final iconRect = tester.getRect(find.byIcon(Icons.notifications_outlined));
          final badgeRect = tester.getRect(
            find.byKey(const Key('toolbar_icon_alert_badge')),
          );
          final overlap = iconRect.intersect(badgeRect);
          final iconArea = iconRect.width * iconRect.height;
          final overlapArea = overlap.isEmpty ? 0.0 : overlap.width * overlap.height;
          expect(
            overlapArea / iconArea,
            lessThan(0.35),
            reason: 'Alert badge must not occlude bell icon at 2.0x',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'SoftBadgePill and PoolDeckCollapsibleRow normalize outline->neutralBadge and attention->attentionContainer (>= 4.5:1)',
      (tester) async {
        for (final theme in [PoolDeckTheme.light(), PoolDeckTheme.dark()]) {
          final colors = theme.extension<PoolDeckSemanticColors>()!;
          await tester.pumpWidget(
            _wrapApp(
              appKey: UniqueKey(),
              theme: theme,
              child: Column(
                children: [
                  SoftBadgePill(
                    key: const Key('pill_attention'),
                    label: 'Warning',
                    color: colors.attention,
                  ),
                  SoftBadgePill(
                    key: const Key('pill_outline'),
                    label: 'Stopped',
                    color: theme.colorScheme.outline,
                  ),
                  PoolDeckCollapsibleRow(
                    rowKey: const Key('row_outline'),
                    title: 'Service',
                    icon: Icons.settings,
                    accentColor: theme.colorScheme.outline,
                    statusLabel: 'Inactive',
                    expandedBody: const Text('Body'),
                  ),
                ],
              ),
            ),
          );
          await tester.pump();

          final attText = tester.widget<Text>(find.text('Warning'));
          final attContainer = tester.widget<Container>(
            find.descendant(
              of: find.byKey(const Key('pill_attention')),
              matching: find.byType(Container),
            ),
          );
          final attBg = (attContainer.decoration! as BoxDecoration).color!;
          expect(attBg, colors.attentionContainer);
          expect(_contrastRatio(attText.style!.color!, attBg), greaterThanOrEqualTo(4.5));

          final outText = tester.widget<Text>(find.text('Stopped'));
          final outContainer = tester.widget<Container>(
            find.descendant(
              of: find.byKey(const Key('pill_outline')),
              matching: find.byType(Container),
            ),
          );
          final outBg = (outContainer.decoration! as BoxDecoration).color!;
          expect(outText.style!.color, colors.neutralBadge);
          expect(outBg, colors.neutralBadgeContainer);
          expect(_contrastRatio(outText.style!.color!, outBg), greaterThanOrEqualTo(4.5));

          final rowStatusText = tester.widget<Text>(find.text('Inactive'));
          expect(rowStatusText.style!.color, colors.neutralBadge);
        }
      },
    );
  });

  group('UX-02 & UX-03 Responsive Layout, Zero Double-Dimming & 1.5x/2.0x Zero Overflow', () {
    testWidgets(
      'DesktopOnboardingPage 900x700 @ 1.0x renders saved profile without narrow 1-char vertical wrap',
      (tester) async {
        tester.view.physicalSize = const Size(900, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final vault = InMemorySecureVaultService();
        final profile = NasServerProfile(
          id: 'lab-2510',
          name: 'TrueNAS Lab 25.10',
          lanHost: '192.0.2.10',
          lanPort: 443,
          useTls: true,
        );
        await vault.saveProfile(profile);
        await vault.saveApiKey(profile.id, '1-demo-key');

        final rpc = TrueNasRpcClient();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final conn = ConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );
        final prefs = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: InMemoryUiPreferencesStore(),
        );
        await tester.runAsync(prefs.initialize);
        prefs.setAutoReconnectLastServer(false);
        prefs.completeWelcomeGuide();
        await tester.runAsync(conn.initialize);
        addTearDown(() async {
          prefs.dispose();
          conn.dispose();
          await tester.runAsync(rpc.dispose);
        });

        await tester.pumpWidget(
          _wrapApp(
            appKey: UniqueKey(),
            providers: [
              ChangeNotifierProvider.value(value: conn),
              ChangeNotifierProvider.value(value: prefs),
              Provider<AppRuntimeInfoProvider>.value(
                value: const StaticAppRuntimeInfoProvider(
                  AppRuntimeInfo(
                    version: '1.7.4',
                    buildNumber: '22',
                    distributionChannel: 'github',
                  ),
                ),
              ),
            ],
            child: const DesktopOnboardingPage(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('TrueNAS Lab 25.10'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        final titleRect = tester.getRect(find.text('TrueNAS Lab 25.10'));
        expect(titleRect.width, greaterThanOrEqualTo(120));

        await tester.scrollUntilVisible(
          find.byKey(const Key('onboarding_version_footer_badge')),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('onboarding_version_footer_badge')),
          findsOneWidget,
        );
        expect(find.textContaining('v1.7.4 (22)'), findsOneWidget);
        await tester.tap(find.byKey(const Key('onboarding_version_footer_badge')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pooldeck_about_and_update_tile')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FamilyPermissionMatrixEditor uses dimWhenLocked:false and zero overflow at 1.5x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = prev);

        final users = [
          const NasUserDto(
            id: 10,
            uid: 3001,
            username: 'mynetshare',
            fullName: 'Family Member One',
            smb: true,
          ),
        ];

        await tester.pumpWidget(
          _wrapApp(
            textScale: 1.5,
            child: SizedBox(
              width: 580,
              child: FamilyPermissionMatrixEditor(
                familyMembers: users,
                accessByUid: const {3001: FamilyAccessLevel.readWrite},
                onChanged: (_, _) {},
                readOnly: true,
              ),
            ),
          ),
        );
        await tester.pump();

        final writeScope = tester.widget<PoolDeckWriteScope>(
          find.byType(PoolDeckWriteScope),
        );
        expect(writeScope.dimWhenLocked, isFalse);
        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'PoolCapacityRing(size: 42) has zero overflow at 2.0x text scale',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = prev);

        await tester.pumpWidget(
          _wrapApp(
            textScale: 2.0,
            child: const Center(
              child: PoolCapacityRing(
                ratio: 0.60,
                size: 42,
                strokeWidth: 4.5,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(FittedBox), findsOneWidget);
        expect(find.text('60%'), findsOneWidget);
        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'AppCenterHub Marketplace has zero overflow at 2.0x on both Mobile 360x640 and Desktop 1280x720',
      (tester) async {
        final stack = await _connectDemoStack(tester);
        await tester.runAsync(() => stack.dash.loadOfficialCatalog(forceRefresh: true));

        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = prev);

        for (final (size, compact) in [
          (const Size(360, 640), true),
          (const Size(1280, 720), false),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            _wrapApp(
              textScale: 2.0,
              providers: [
                ChangeNotifierProvider.value(value: stack.conn),
                ChangeNotifierProvider.value(value: stack.prefs),
                ChangeNotifierProvider.value(value: stack.dash),
                ChangeNotifierProvider.value(value: stack.compat),
              ],
              child: AppCenterHub(
                isCompactMobile: compact,
                initialTab: 'marketplace',
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(errors, isEmpty, reason: 'Overflow on size=$size compact=$compact');
        }
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });

  group('UX-04 Touch Targets >= 44dp on Mobile & >= 32dp Desktop Pulse', () {
    testWidgets(
      'SystemPulseCard, MobileSpacesContent, InstalledAppCard, VirtualMachinesView, and FirstLaunchWelcomeWizard meet target minimums',
      (tester) async {
        final stack = await _connectDemoStack(tester);

        // 1. SystemPulseCard: mobile >= 44dp, desktop >= 32dp
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapApp(
            child: SingleChildScrollView(
              child: SystemPulseCard(
                snapshot: stack.dash.snapshot!,
                compact: true,
                refreshPreset: DashboardRefreshPreset.balanced,
                onRefreshPresetChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pump();
        final mobilePulseSize = tester.getSize(
          find.byKey(const Key('pulse_refresh_preset_btn')),
        );
        expect(mobilePulseSize.height, greaterThanOrEqualTo(44.0));

        tester.view.physicalSize = const Size(1280, 800);
        await tester.pumpWidget(
          _wrapApp(
            child: SingleChildScrollView(
              child: SystemPulseCard(
                snapshot: stack.dash.snapshot!,
                compact: false,
                refreshPreset: DashboardRefreshPreset.balanced,
                onRefreshPresetChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pump();
        final desktopPulseSize = tester.getSize(
          find.byKey(const Key('pulse_refresh_preset_btn')),
        );
        expect(desktopPulseSize.height, greaterThanOrEqualTo(32.0));

        // 2. Mobile 360x640 targets: spaces quick browse, installed app toggle, VM quick buttons, welcome back
        tester.view.physicalSize = const Size(360, 640);

        // MobileSpacesContent quick browse
        await tester.pumpWidget(
          _wrapApp(
            providers: [
              ChangeNotifierProvider.value(value: stack.conn),
              ChangeNotifierProvider.value(value: stack.prefs),
              ChangeNotifierProvider.value(value: stack.dash),
              ChangeNotifierProvider.value(value: stack.sp),
              ChangeNotifierProvider.value(value: stack.compat),
            ],
            child: const MobileSpacesPage(),
          ),
        );
        await tester.pumpAndSettle();
        final browseFinders = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>)
                  .value
                  .startsWith('mobile_quick_browse_'),
        );
        expect(browseFinders, findsWidgets);
        final browseSize = tester.getSize(browseFinders.first);
        expect(browseSize.width, greaterThanOrEqualTo(44.0));
        expect(browseSize.height, greaterThanOrEqualTo(44.0));

        // InstalledAppCard app_toggle_* (stopped app shown on narrow phone)
        const stoppedApp = InstalledAppDto(
          id: 'jellyfin',
          name: 'jellyfin',
          state: 'STOPPED',
          version: '10.9.0',
          upgradeAvailable: false,
          portals: {},
        );
        await tester.pumpWidget(
          _wrapApp(
            providers: [
              ChangeNotifierProvider.value(value: stack.conn),
              ChangeNotifierProvider.value(value: stack.prefs),
              ChangeNotifierProvider.value(value: stack.dash),
              ChangeNotifierProvider.value(value: stack.compat),
            ],
            child: const SingleChildScrollView(
              child: InstalledAppCard(app: stoppedApp),
            ),
          ),
        );
        await tester.pump();
        final toggleSize = tester.getSize(
          find.byKey(const Key('app_toggle_jellyfin')),
        );
        expect(toggleSize.width, greaterThanOrEqualTo(44.0));
        expect(toggleSize.height, greaterThanOrEqualTo(44.0));

        // VirtualMachinesView quick power & console buttons
        await tester.pumpWidget(
          _wrapApp(
            appKey: UniqueKey(),
            providers: [
              ChangeNotifierProvider.value(value: stack.conn),
              ChangeNotifierProvider.value(value: stack.prefs),
              ChangeNotifierProvider.value(value: stack.dash),
              ChangeNotifierProvider.value(value: stack.virt),
              ChangeNotifierProvider.value(value: stack.compat),
            ],
            child: const SingleChildScrollView(child: VirtualMachinesView()),
          ),
        );
        await tester.pumpAndSettle();
        final vmPowerFinders = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>)
                  .value
                  .startsWith('vm_quick_power_btn_'),
        );
        expect(vmPowerFinders, findsWidgets);
        final vmPowerSize = tester.getSize(vmPowerFinders.first);
        expect(vmPowerSize.width, greaterThanOrEqualTo(44.0));
        expect(vmPowerSize.height, greaterThanOrEqualTo(44.0));

        // FirstLaunchWelcomeWizard welcome_back_btn >= 44x44 & PopScope
        await tester.pumpWidget(
          _wrapApp(
            child: SingleChildScrollView(
              child: FirstLaunchWelcomeWizard(
                compact: true,
                onReadyToConnect: ({required bool readOnlyMode}) {},
                onTryDemo: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('welcome_branch_have_truenas')));
        await tester.pumpAndSettle();

        final backSize = tester.getSize(
          find.byKey(const Key('welcome_back_btn')),
        );
        expect(backSize.width, greaterThanOrEqualTo(44.0));
        expect(backSize.height, greaterThanOrEqualTo(44.0));
        await _teardownApp(tester);
      },
    );
  });

  group('UX-05 Edge-to-Edge Bottom Insets & Predictive Back PopScope', () {
    testWidgets(
      'All 8 mobile sub-route views and MobileOnboardingPage incorporate MediaQuery.padding.bottom into scroll padding',
      (tester) async {
        const simBottom = 34.0;
        final stack = await _connectDemoStack(tester);
        final providers = <SingleChildWidget>[
          ChangeNotifierProvider.value(value: stack.conn),
          ChangeNotifierProvider.value(value: stack.prefs),
          ChangeNotifierProvider.value(value: stack.dash),
          ChangeNotifierProvider.value(value: stack.ops),
          ChangeNotifierProvider.value(value: stack.net),
          ChangeNotifierProvider.value(value: stack.dp),
          ChangeNotifierProvider.value(value: stack.sp),
          ChangeNotifierProvider.value(value: stack.virt),
          ChangeNotifierProvider.value(value: stack.compat),
        ];

        final subRoutes = <(String, Widget, double)>[
          ('ServicesOpsView', const ServicesOpsView(), 80.0),
          ('DataProtectionHubView', const DataProtectionHubView(), 80.0),
          ('ConfigVaultPage', const ConfigVaultPage(), 20.0),
          ('NotificationsOpsView', const NotificationsOpsView(), 80.0),
          ('NetworkOpsView', const NetworkOpsView(), 32.0),
          ('AutomationAndBootView', const AutomationAndBootView(), 32.0),
          ('Security2faOpsView', const Security2faOpsView(), 80.0),
          ('SystemGeneralAndKeysView', const SystemGeneralAndKeysView(), 80.0),
        ];

        for (final (name, widget, baseBottom) in subRoutes) {
          await tester.pumpWidget(
            _wrapApp(
              padding: const EdgeInsets.only(bottom: simBottom),
              providers: providers,
              child: widget,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          double? actualBottom;
          final listViews = tester.widgetList<ListView>(find.byType(ListView));
          if (listViews.isNotEmpty) {
            actualBottom = listViews.first.padding?.resolve(TextDirection.ltr).bottom;
          } else {
            final scrolls = tester.widgetList<SingleChildScrollView>(
              find.byType(SingleChildScrollView),
            );
            expect(scrolls, isNotEmpty, reason: '$name should render scrollable');
            actualBottom = scrolls.first.padding?.resolve(TextDirection.ltr).bottom;
          }
          expect(
            actualBottom,
            greaterThanOrEqualTo(baseBottom + simBottom),
            reason: '$name bottom padding must include MediaQuery.padding.bottom',
          );
        }

        // MobileOnboardingPage uses SafeArea(bottom: false) + bottom scroll inset
        await tester.pumpWidget(
          _wrapApp(
            padding: const EdgeInsets.only(bottom: simBottom),
            providers: providers,
            child: const MobileOnboardingPage(),
          ),
        );
        await tester.pump();
        final safeArea = tester.widget<SafeArea>(find.byType(SafeArea).first);
        expect(safeArea.bottom, isFalse);
        final onboardingScroll = tester.widget<SingleChildScrollView>(
          find.byType(SingleChildScrollView).first,
        );
        expect(
          onboardingScroll.padding!.resolve(TextDirection.ltr).bottom,
          greaterThanOrEqualTo(24.0 + simBottom),
        );
        await _teardownApp(tester);
      },
    );

    testWidgets(
      'FirstLaunchWelcomeWizard PopScope steps back from Step 2 to Step 1 without exiting',
      (tester) async {
        await tester.pumpWidget(
          _wrapApp(
            child: SingleChildScrollView(
              child: FirstLaunchWelcomeWizard(
                onReadyToConnect: ({required bool readOnlyMode}) {},
                onTryDemo: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        final popScopeFinder = find.byWidgetPredicate((w) => w is PopScope);
        // Step 1: canPop == true
        expect(
          (tester.widget(popScopeFinder.last) as PopScope).canPop,
          isTrue,
        );

        // Advance to Step 2: canPop == false
        await tester.tap(find.byKey(const Key('welcome_branch_have_truenas')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('welcome_access_readonly')), findsOneWidget);
        expect(
          (tester.widget(popScopeFinder.last) as PopScope).canPop,
          isFalse,
        );

        // System back triggers PopScope and returns to Step 1
        final handled = await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(handled, isTrue);
        expect(find.byKey(const Key('welcome_branch_have_truenas')), findsOneWidget);
      },
    );
  });

  group('UX-06 Shortcuts (Ctrl+Shift+L bidirectional & NumpadEnter)', () {
    testWidgets(
      'CommandPaletteDialog executes selected command on LogicalKeyboardKey.numpadEnter',
      (tester) async {
        final stack = await _connectDemoStack(tester);
        String? navigatedTo;
        final router = GoRouter(
          initialLocation: '/overview',
          routes: [
            GoRoute(
              path: '/overview',
              builder: (ctx, _) => Scaffold(
                body: Center(
                  child: FilledButton(
                    key: const Key('open_palette_btn'),
                    onPressed: () => PoolDeckCommandPalette.show(ctx),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/storage',
              builder: (_, s) {
                navigatedTo = s.uri.toString();
                return const Scaffold(body: Text('Storage'));
              },
            ),
            GoRoute(
              path: '/spaces',
              builder: (_, s) {
                navigatedTo = s.uri.toString();
                return const Scaffold(body: Text('Spaces'));
              },
            ),
            GoRoute(
              path: '/apps',
              builder: (_, s) {
                navigatedTo = s.uri.toString();
                return const Scaffold(body: Text('Apps'));
              },
            ),
            GoRoute(
              path: '/system',
              builder: (_, s) {
                navigatedTo = s.uri.toString();
                return const Scaffold(body: Text('System'));
              },
            ),
            GoRoute(
              path: '/settings',
              builder: (_, s) {
                navigatedTo = s.uri.toString();
                return const Scaffold(body: Text('Settings'));
              },
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: stack.conn),
              ChangeNotifierProvider.value(value: stack.prefs),
              ChangeNotifierProvider.value(value: stack.dash),
              ChangeNotifierProvider.value(value: stack.compat),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: PoolDeckTheme.light(),
              locale: const Locale('en'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_palette_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('command_palette_input')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('command_palette_input')),
          'Storage',
        );
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('command_palette_input')), findsNothing);
        expect(navigatedTo, startsWith('/storage'));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DesktopShell Ctrl+Shift+L locks with SnackBar feedback and unlocks via UnlockFullAdminCoordinator',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: InMemorySecureVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntilFound(tester, find.text('tank'));
        await tester.pumpAndSettle();

        final l10n = await AppLocalizations.delegate.load(const Locale('en'));

        // First press Ctrl+Shift+L -> locks to Read-Only & shows SnackBar
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(
          find.text(l10n.shortcutReadOnlyLockedNotice),
          findsOneWidget,
        );

        // Second press Ctrl+Shift+L -> opens UnlockFullAdminCoordinator confirm dialog
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('confirm_unlock_admin_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirm_unlock_admin_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('confirm_unlock_admin_btn')), findsNothing);

        await _teardownApp(tester);
      },
    );
  });

  group('UX-07 Overview Alert Deep-Link Without Popping Root Route', () {
    testWidgets(
      'Desktop & Mobile inline overview alert cards navigate to destination without popping root route',
      (tester) async {
        final stack = await _connectDemoStack(tester);
        String? navigatedLocation;

        GoRouter buildTestRouter(Widget overviewPage) => GoRouter(
              initialLocation: '/overview',
              routes: [
                GoRoute(
                  path: '/overview',
                  builder: (_, _) => Scaffold(body: overviewPage),
                ),
                GoRoute(
                  path: '/storage',
                  builder: (_, state) {
                    navigatedLocation = state.uri.toString();
                    return const Scaffold(
                      key: Key('navigated_storage_page'),
                      body: Text('Storage Destination'),
                    );
                  },
                ),
                GoRoute(
                  path: '/system',
                  builder: (_, state) {
                    navigatedLocation = state.uri.toString();
                    return const Scaffold(
                      key: Key('navigated_system_page'),
                      body: Text('System Destination'),
                    );
                  },
                ),
              ],
            );

        final activeAlerts = stack.dash.snapshot!.activeAlerts;
        final linkableAlert = activeAlerts.firstWhere(
          (a) => AlertDestinationResolver.resolve(a) is RouteAlertDestination,
        );

        // Desktop overview alert card tap
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final desktopRouter = buildTestRouter(const DesktopDashboardPage());
        addTearDown(desktopRouter.dispose);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: stack.conn),
              ChangeNotifierProvider.value(value: stack.prefs),
              ChangeNotifierProvider.value(value: stack.dash),
              ChangeNotifierProvider.value(value: stack.pulse),
              ChangeNotifierProvider.value(value: stack.ops),
              ChangeNotifierProvider.value(value: stack.net),
              ChangeNotifierProvider.value(value: stack.compat),
            ],
            child: MaterialApp.router(
              routerConfig: desktopRouter,
              theme: PoolDeckTheme.light(),
              locale: const Locale('en'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final desktopAlertCard = find.byKey(Key('alert_card_${linkableAlert.uuid}'));
        await tester.ensureVisible(desktopAlertCard);
        await tester.tap(desktopAlertCard);
        await tester.pumpAndSettle();
        expect(navigatedLocation, isNotNull);
        expect(tester.takeException(), isNull);

        // Mobile overview alert card tap
        navigatedLocation = null;
        tester.view.physicalSize = const Size(390, 844);
        final mobileRouter = buildTestRouter(const MobileDashboardPage());
        addTearDown(mobileRouter.dispose);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: stack.conn),
              ChangeNotifierProvider.value(value: stack.prefs),
              ChangeNotifierProvider.value(value: stack.dash),
              ChangeNotifierProvider.value(value: stack.pulse),
              ChangeNotifierProvider.value(value: stack.ops),
              ChangeNotifierProvider.value(value: stack.net),
              ChangeNotifierProvider.value(value: stack.compat),
            ],
            child: MaterialApp.router(
              routerConfig: mobileRouter,
              theme: PoolDeckTheme.light(),
              locale: const Locale('en'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final mobileAlertCard = find.byKey(
          Key('mobile_alert_card_${linkableAlert.uuid}'),
        );
        await tester.scrollUntilVisible(mobileAlertCard, 250);
        await tester.tap(mobileAlertCard);
        await tester.pumpAndSettle();
        expect(navigatedLocation, isNotNull);
        expect(tester.takeException(), isNull);
      },
    );

    test('AlertNavigationCoordinator.destinationLabel covers all AlertDestinationKind values', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      for (final kind in AlertDestinationKind.values) {
        final dest = kind == AlertDestinationKind.systemUpdate
            ? SheetAlertDestination(kind: kind)
            : RouteAlertDestination(kind: kind, route: '/overview');
        expect(AlertNavigationCoordinator.destinationLabel(l10n, dest), isNotEmpty);
      }
    });
  });

  group('ARCH-07 SessionConnectionStatusBanner Switch TOFU & ARCH-09 Biometric Error Mapping', () {
    testWidgets(
      'SessionConnectionStatusBanner triggers TOFU dialog and shows target host even while SessionPhase.connected',
      (tester) async {
        final strict = createStrictDemoServer();
        final server = strict.server;
        await tester.runAsync(server.start);
        addTearDown(() => tester.runAsync(server.stop));

        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final repo = SessionRepository(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final conn = _SwitchTofuConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );
        addTearDown(() async {
          conn.dispose();
          await tester.runAsync(rpc.dispose);
        });

        await tester.runAsync(
          () => conn.connectServer(
            profile: NasServerProfile(
              id: 'server-a',
              name: 'Server A',
              lanHost: '127.0.0.1',
              lanPort: server.port,
              useTls: false,
            ),
            apiKey: '1-demo-pooldeck-key',
          ),
        );
        expect(conn.sessionPhase, SessionPhase.connected);

        // Simulate switching to Server B hitting an untrusted TLS cert while Server A stays connected
        conn.testChallenge = PendingCertificateChallenge(
          certificate: TofuCertificateInfo(
            host: '192.0.2.20',
            port: 443,
            sha256Fingerprint: 'AA:BB:CC:DD:EE:FF:00:11',
            subject: 'CN=server-b.example',
            issuer: 'CN=server-b.example',
            startValidity: DateTime(2026),
            endValidity: DateTime(2030),
          ),
          wsUri: Uri.parse('wss://192.0.2.20:443/api/current'),
        );

        await tester.pumpWidget(
          _wrapApp(
            providers: [ChangeNotifierProvider<ConnectionViewModel>.value(value: conn)],
            child: const SessionConnectionStatusBanner(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byKey(const Key('session_connection_status_banner')), findsOneWidget);
        expect(find.textContaining('192.0.2.20'), findsWidgets);
        expect(find.byType(TofuTrustDialog), findsOneWidget);
      },
    );

    testWidgets(
      'ARCH-09 localizeBiometricFailure maps all reasons and JustInTimeBiometricPromptBanner surfaces lockedOut SnackBar',
      (tester) async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(
          localizeBiometricFailure(
            l10n,
            const BiometricAuthResult.failure(BiometricAuthFailureReason.canceled),
            fallback: 'fallback',
          ),
          l10n.bioErrCanceled,
        );
        expect(
          localizeBiometricFailure(
            l10n,
            const BiometricAuthResult.failure(BiometricAuthFailureReason.notEnrolled),
            fallback: 'fallback',
          ),
          l10n.bioErrNotEnrolled,
        );
        expect(
          localizeBiometricFailure(
            l10n,
            const BiometricAuthResult.failure(BiometricAuthFailureReason.lockedOut),
            fallback: 'fallback',
          ),
          l10n.bioErrLockedOut,
        );
        expect(
          localizeBiometricFailure(
            l10n,
            const BiometricAuthResult.failure(BiometricAuthFailureReason.unavailable),
            fallback: 'fallback',
          ),
          l10n.bioErrUnavailable,
        );
        expect(
          localizeBiometricFailure(
            l10n,
            const BiometricAuthResult.failure(BiometricAuthFailureReason.failed),
            fallback: 'fallback',
          ),
          'fallback',
        );

        final stack = await _connectDemoStack(tester);
        stack.vault.biometricSupported = true;
        stack.vault.biometricAuthResult = false;
        stack.vault.biometricFailureReason = BiometricAuthFailureReason.lockedOut;
        await stack.prefs.initialize();

        await tester.pumpWidget(
          _wrapApp(
            providers: [
              ChangeNotifierProvider.value(value: stack.conn),
              ChangeNotifierProvider.value(value: stack.prefs),
            ],
            child: const JustInTimeBiometricPromptBanner(),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('jit_biometric_enable_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('jit_biometric_enable_btn')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.bioErrLockedOut), findsOneWidget);
      },
    );
  });

  group('FEAT-01 App Version Display & Zero-Telemetry Update Check UI', () {
    const githubInfo = AppRuntimeInfo(
      version: '1.7.3',
      buildNumber: '21',
      packageName: 'io.github.beingnoability.pooldeck.github',
      distributionChannel: 'github',
    );
    const playInfo = AppRuntimeInfo(
      version: '1.7.3',
      buildNumber: '21',
      packageName: AppRuntimeInfo.playStorePackageName,
      installerStore: AppRuntimeInfo.playInstallerStore,
      distributionChannel: AppRuntimeInfo.playDistributionChannel,
      isAndroid: true,
    );
    final bilingualRelease = AppReleaseInfo(
      tagName: 'v1.7.4',
      version: '1.7.4',
      releaseUrl: 'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.7.4',
      publishedAt: DateTime.utc(2026, 12, 30),
      releaseNotesMarkdown: '''
### English
- Hardened TLS security and WCAG 2.2 contrast.

### 简体中文
- 加固 TLS 安全与 WCAG 2.2 对比度。
''',
    );

    testWidgets(
      'Zero auto-fetch on mount; manual tap opens localized Markdown release sheet and launches exact releaseUri',
      (tester) async {
        for (final locale in [const Locale('en'), const Locale('zh')]) {
          final spy = _SpyUpdateChecker(
            AppUpdateCheckResult.updateAvailable(
              currentVersion: '1.7.3',
              latestRelease: bilingualRelease,
            ),
          );
          Uri? launchedUri;

          await tester.pumpWidget(
            _wrapApp(
              appKey: UniqueKey(),
              locale: locale,
              child: PoolDeckAboutAndUpdateTile(
                runtimeInfoProvider: const StaticAppRuntimeInfoProvider(githubInfo),
                updateChecker: spy,
                onOpenUrl: (uri) async {
                  launchedUri = uri;
                  return true;
                },
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Zero auto-network check on initState/build!
          expect(spy.callCount, 0);
          expect(find.byKey(const Key('about_version_badge')), findsNothing);
          expect(find.byKey(const Key('about_version_line')), findsOneWidget);
          expect(find.textContaining('v1.7.3 (21)'), findsOneWidget);
          expect(find.byKey(const Key('about_zero_telemetry_note')), findsOneWidget);

          // Explicit tap triggers check and opens localized release notes sheet
          await tester.tap(find.byKey(const Key('settings_check_updates_btn')));
          await tester.pumpAndSettle();

          expect(spy.callCount, 1);
          expect(find.byKey(const Key('update_release_notes_markdown')), findsOneWidget);
          if (locale.languageCode == 'en') {
            expect(
              find.textContaining('Hardened TLS security'),
              findsOneWidget,
            );
          } else {
            expect(
              find.textContaining('加固 TLS 安全'),
              findsOneWidget,
            );
          }

          await tester.tap(find.byKey(const Key('update_open_github_release_btn')));
          await tester.pumpAndSettle();
          expect(launchedUri, bilingualRelease.releaseUri);
        }
      },
    );

    testWidgets(
      'Google Play build hides Check for Updates button and never invokes checker or external GitHub button',
      (tester) async {
        final spy = _SpyUpdateChecker(
          const AppUpdateCheckResult.managedByPlayStore(currentVersion: '1.7.3'),
        );

        await tester.pumpWidget(
          _wrapApp(
            child: PoolDeckAboutAndUpdateTile(
              runtimeInfoProvider: const StaticAppRuntimeInfoProvider(playInfo),
              updateChecker: spy,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(spy.callCount, 0);
        expect(find.byKey(const Key('settings_check_updates_btn')), findsNothing);
        expect(find.byKey(const Key('update_open_github_release_btn')), findsNothing);
        expect(find.byKey(const Key('about_play_managed_note')), findsOneWidget);
        expect(find.byKey(const Key('about_version_badge')), findsNothing);
        expect(find.byKey(const Key('about_version_line')), findsOneWidget);
        expect(find.textContaining('v1.7.3 (21)'), findsOneWidget);
      },
    );

    testWidgets(
      'Handles missing providers safely, upToDate/rateLimited/networkError banners, and 360x640 @ 2.0x zero overflow with >=44dp button',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = prev);

        // Missing providers must not throw ProviderNotFoundException
        await tester.pumpWidget(
          _wrapApp(child: const PoolDeckAboutAndUpdateTile()),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pooldeck_about_and_update_tile')), findsOneWidget);

        // 360px @ 2.0x responsive check + status banners
        final spy = _SpyUpdateChecker(
          const AppUpdateCheckResult.upToDate(currentVersion: '1.7.3'),
        );
        await tester.pumpWidget(
          _wrapApp(
            textScale: 2.0,
            child: SingleChildScrollView(
              child: PoolDeckAboutAndUpdateTile(
                runtimeInfoProvider: const StaticAppRuntimeInfoProvider(githubInfo),
                updateChecker: spy,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btnSize = tester.getSize(
          find.byKey(const Key('settings_check_updates_btn')),
        );
        expect(btnSize.width, greaterThanOrEqualTo(44.0));
        expect(btnSize.height, greaterThanOrEqualTo(44.0));

        await tester.tap(find.byKey(const Key('settings_check_updates_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('about_update_status_banner')), findsOneWidget);

        spy.result = const AppUpdateCheckResult.rateLimited(currentVersion: '1.7.3');
        await tester.tap(find.byKey(const Key('settings_check_updates_btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('rate limit'), findsOneWidget);

        spy.result = const AppUpdateCheckResult.networkError(currentVersion: '1.7.3');
        await tester.tap(find.byKey(const Key('settings_check_updates_btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Could not check'), findsOneWidget);
        expect(errors, isEmpty);
      },
    );
  });
}
