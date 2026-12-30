import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/data/services/apps/external_app_store_service.dart';
import 'package:pooldeck/data/services/demo/embedded_demo_truenas_server.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/disk_natural_sort.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/accounts/users_and_groups_view.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';
import 'package:pooldeck/ui/apps/app_deployment_wizards.dart';
import 'package:pooldeck/ui/apps/official_catalog_install_sheet.dart';
import 'package:pooldeck/ui/connection/connection_form_sheet.dart';
import 'package:pooldeck/ui/connection/server_switcher_menu.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/global_activity_center_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/desktop/desktop_onboarding_page.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/protection/protection_replication_editors.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:pooldeck/ui/sharing/shared_space_components.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';
import 'package:provider/provider.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({Duration duration = const Duration(seconds: 2)}) =>
      const Stream.empty();
}

class _StubCatalogRpcClient extends TrueNasRpcClient {
  _StubCatalogRpcClient(this.appDetailsJson);
  final Map<String, dynamic> appDetailsJson;

  @override
  Future<dynamic> call(String method, [List<dynamic> params = const [], Duration? timeout, bool highPriority = false]) async =>
      method == 'catalog.get_app_details' ? appDetailsJson : super.call(method, params, timeout, highPriority);
}

class _AuthFailedConnectionViewModel extends ConnectionViewModel {
  _AuthFailedConnectionViewModel({
    required super.repository,
    required super.vaultService,
    required super.discoveryService,
    required this.stubAuthFailedProfileId,
    required this.stubErrorMessage,
  });

  final String stubAuthFailedProfileId;
  final String stubErrorMessage;

  @override
  String? get authFailedProfileId => stubAuthFailedProfileId;
  @override
  String? get errorMessage => stubErrorMessage;
}

class _TestStack {
  _TestStack({
    TrueNasRpcClient? rpcOverride,
    bool appsPoolConfigured = false,
    bool simulateDegradedTank = false,
  })  : server = EmbeddedDemoTrueNasServer(
          appsPoolConfigured: appsPoolConfigured,
          simulateDegradedTank: simulateDegradedTank,
        ),
        rpc = rpcOverride ?? TrueNasRpcClient(),
        vault = InMemorySecureVaultService() {
    repo = SessionRepository(rpcClient: rpc, vaultService: vault, endpointResolver: EndpointResolver());
    connVm = ConnectionViewModel(repository: repo, vaultService: vault, discoveryService: _IdleDiscovery());
    prefsVm = AppPreferencesViewModel(vaultService: vault);
    dashVm = DashboardViewModel(
      sessionRepository: repo,
      externalStoreService: ExternalAppStoreService(inMemoryOnly: true),
    );
  }

  final EmbeddedDemoTrueNasServer server;
  final TrueNasRpcClient rpc;
  final InMemorySecureVaultService vault;
  late final SessionRepository repo;
  late final ConnectionViewModel connVm;
  late final AppPreferencesViewModel prefsVm;
  late final DashboardViewModel dashVm;

  List<ChangeNotifierProvider<dynamic>> get baseProviders => [
        ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
        ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
        ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
      ];

  Future<void> connectDemo({String id = 'demo-track-c', bool readOnly = false, String? serverVersion}) async {
    await server.start();
    final profile = NasServerProfile(
      id: id, name: 'Demo NAS', lanHost: '127.0.0.1', lanPort: server.port,
      useTls: false, isDemo: true, defaultReadOnly: readOnly, lastKnownServerVersion: serverVersion,
    );
    await connVm.connectServer(profile: profile, apiKey: '1-demo-pooldeck-key', readOnlyMode: readOnly);
    await dashVm.refresh();
  }

  Future<void> disposeAll(WidgetTester tester, {bool serverStarted = true}) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await connVm.disconnect();
      prefsVm.dispose();
      dashVm.dispose();
      connVm.dispose();
      await rpc.dispose();
      if (serverStarted) await server.stop();
    });
    if (serverStarted) await tester.pump(const Duration(seconds: 6));
  }
}

void _setViewport(WidgetTester tester, Size size, {FakeViewPadding? padding}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (padding != null) {
    tester.view.padding = padding;
    addTearDown(tester.view.resetPadding);
  }
}

Map<String, dynamic> _fileBrowserSchemaJson({bool useMinItems = false}) => {
      'name': 'filebrowser-quantum',
      'title': 'FileBrowser Quantum',
      'train': 'community',
      'latest_version': '1.0.0',
      'risks': [{'key': 'host_network', 'label': 'Host Networking'}],
      'versions': {
        '1.0.0': {
          'values': {'TZ': 'Etc/UTC'},
          'schema': {
            'questions': [
              {
                'variable': 'fb',
                'label': 'Credentials',
                'schema': {
                  'type': 'dict',
                  'attrs': [
                    {'variable': 'admin_password', 'label': 'Admin Password', 'schema': {'type': 'string', 'required': true, 'private': true}},
                    {'variable': 'db_password', 'label': 'Database Password', 'schema': {'type': 'string', 'required': true, 'private': true}},
                  ],
                },
              },
              {
                'variable': 'storage',
                'label': 'Storage',
                'schema': {
                  'type': 'dict',
                  'attrs': [
                    {
                      'variable': 'additional_storage',
                      'label': 'Additional Storage',
                      'schema': {'type': 'list', if (useMinItems) 'min_items': 1 else 'empty': false},
                    },
                  ],
                },
              },
            ],
          },
        },
      },
    };

Widget _wrapTestApp({
  required Widget child,
  List<ChangeNotifierProvider<dynamic>> providers = const [],
  Locale locale = const Locale('en'),
  ThemeData? theme,
  MediaQueryData? mediaQueryOverride,
}) {
  final app = MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
    theme: theme ?? PoolDeckTheme.light(),
    home: mediaQueryOverride != null
        ? MediaQuery(data: mediaQueryOverride, child: Scaffold(body: child))
        : Scaffold(body: child),
  );
  return providers.isEmpty ? app : MultiProvider(providers: providers, child: app);
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() predicate, {int maxTries = 100}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.pump(const Duration(milliseconds: 25));
    if (predicate()) break;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  HttpOverrides? prevOverrides;
  setUpAll(() {
    prevOverrides = HttpOverrides.current;
    HttpOverrides.global = _LoopbackHttpOverrides();
  });
  tearDownAll(() => HttpOverrides.global = prevOverrides);

  group('Track C.1 — DesktopShell Android 15 Edge-to-Edge & Compact Rail', () {
    testWidgets(
      'respects MediaQuery.paddingOf, mounts visible Scrollbar, reaches all nav items on 960x405 landscape, and uses layers_outlined for collapsed Pro toggle',
      (tester) async {
        _setViewport(tester, const Size(960, 405), padding: const FakeViewPadding(left: 36, top: 28, right: 20, bottom: 16));
        final app = PoolDeckApp(
          vaultServiceOverride: InMemorySecureVaultService(),
          prefsStoreOverride: InMemoryUiPreferencesStore({'workspace_mode': 'pro'}),
          configVaultServiceOverride: InMemoryConfigVaultService(),
          discoveryServiceOverride: _IdleDiscovery(),
          initialLocale: const Locale('en'),
        );
        await tester.pumpWidget(app);
        await _pumpUntil(tester, () => find.byKey(const Key('welcome_branch_try_demo')).evaluate().isNotEmpty);
        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntil(tester, () => find.byKey(const Key('desktop_sidebar')).evaluate().isNotEmpty);

        expect(tester.getSize(find.byKey(const Key('desktop_topbar'))).height, equals(84.0));
        expect(
          tester.widget<Padding>(find.byKey(const Key('desktop_sidebar_safe_padding'))).padding,
          equals(const EdgeInsets.only(top: 28, left: 36, bottom: 16)),
        );
        expect(tester.widget<Scrollbar>(find.byKey(const Key('desktop_sidebar_scrollbar'))).thumbVisibility, isTrue);
        final modeBtn = tester.widget<IconButton>(find.byKey(const Key('desktop_compact_workspace_mode_btn')));
        expect((modeBtn.icon as Icon).icon, equals(Icons.layers_outlined));

        await tester.drag(find.byKey(const Key('desktop_sidebar_nav_list')), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('desktop_nav_item_5')), findsOneWidget);

        final ctx = tester.element(find.byType(Navigator).first);
        await tester.runAsync(Provider.of<ConnectionViewModel>(ctx, listen: false).disconnect);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 6));
        await tester.pump(const Duration(seconds: 6));
      },
    );
  });

  group('Track C.2 — PoolDeckSheetScaffold Non-Obstructing Cue, Esc & Form Validation', () {
    testWidgets(
      'PoolDeckSheetScaffold renders non-obstructing scroll cue above actions and closes on Escape only when no TextField has focus',
      (tester) async {
        _setViewport(tester, const Size(1200, 540));
        final l10n = AppLocalizationsEn();
        await tester.pumpWidget(
          _wrapTestApp(
            child: Builder(
              builder: (ctx) => ElevatedButton(
                key: const Key('open_tall_sheet_btn'),
                onPressed: () => showPoolDeckActionSheet<void>(
                  context: ctx,
                  builder: (_) => PoolDeckSheetScaffold(
                    title: 'Tall Sheet',
                    accessScope: SheetAccessScope.localClientOnly,
                    body: Column(
                      children: [
                        const TextField(key: Key('sheet_sample_input')),
                        for (var i = 0; i < 18; i++) SizedBox(height: 48, child: Text('Row $i')),
                      ],
                    ),
                    actions: [FilledButton(onPressed: () => Navigator.of(ctx).maybePop(), child: const Text('Done'))],
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_tall_sheet_btn')));
        await tester.pumpAndSettle();

        final scrollCue = find.byKey(const Key('sheet_scroll_down_pill'));
        expect(scrollCue, findsOneWidget);
        expect(find.text(l10n.uiScrollForMore), findsOneWidget);
        expect(find.byKey(const Key('sheet_scroll_bottom_fade')), findsOneWidget);
        final scrollRect = tester.getRect(find.byType(SingleChildScrollView).last);
        expect(tester.getRect(scrollCue).top, greaterThanOrEqualTo(scrollRect.bottom - 1.0));

        await tester.tap(scrollCue);
        await tester.pumpAndSettle();
        expect(scrollCue, findsNothing);

        await tester.ensureVisible(find.byKey(const Key('sheet_sample_input')));
        await tester.tap(find.byKey(const Key('sheet_sample_input')));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pooldeck_desktop_side_sheet')), findsOneWidget);

        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pooldeck_desktop_side_sheet')), findsNothing);
      },
    );

    testWidgets(
      'ConnectionFormSheet pins submit button, validates host/password/API key inline, and toggles password eye on Connect & Edit Server',
      (tester) async {
        _setViewport(tester, const Size(390, 620));
        final l10n = AppLocalizationsEn();
        final stack = _TestStack();

        await tester.pumpWidget(_wrapTestApp(providers: stack.baseProviders, child: const ConnectionFormSheet()));
        await tester.pumpAndSettle();

        final submitFinder = find.byKey(const Key('connection_submit_btn'));
        expect(submitFinder, findsOneWidget);
        expect(tester.getRect(submitFinder).bottom, lessThanOrEqualTo(620.0));

        await tester.tap(submitFinder);
        await tester.pumpAndSettle();
        expect(find.text(l10n.connHostRequiredError), findsOneWidget);
        expect(find.text(l10n.connPasswordRequiredError), findsOneWidget);

        final pwdField = find.byKey(const Key('mobile_password_field'));
        expect(tester.widget<TextField>(pwdField).obscureText, isTrue);
        await tester.ensureVisible(find.byKey(const Key('connection_password_visibility_btn')));
        await tester.tap(find.byKey(const Key('connection_password_visibility_btn')));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(pwdField).obscureText, isFalse);

        await tester.ensureVisible(find.text(l10n.onboardingAuthModeApiKey));
        await tester.tap(find.text(l10n.onboardingAuthModeApiKey));
        await tester.pumpAndSettle();
        await tester.tap(submitFinder);
        await tester.pumpAndSettle();
        expect(find.text(l10n.connApiKeyRequiredError), findsOneWidget);

        const editProfile = NasServerProfile(id: 'srv-edit-eye', name: 'Edit NAS', lanHost: '192.168.1.90', lanPort: 443, useTls: true);
        await tester.pumpWidget(
          _wrapTestApp(providers: stack.baseProviders, child: const EditServerProfileSheet(profile: editProfile)),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('edit_profile_cred_action_dropdown')));
        await tester.tap(find.byKey(const Key('edit_profile_cred_action_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.connSaveANewPasswordTo).last);
        await tester.pumpAndSettle();
        final editPwd = find.byKey(const Key('edit_profile_new_password_input'));
        expect(tester.widget<TextField>(editPwd).obscureText, isTrue);
        await tester.ensureVisible(find.byKey(const Key('edit_profile_password_visibility_btn')));
        await tester.tap(find.byKey(const Key('edit_profile_password_visibility_btn')));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(editPwd).obscureText, isFalse);

        await stack.disposeAll(tester, serverStarted: false);
      },
    );

    testWidgets(
      'GroupEditorSheet blocks empty group name & invalid GID with dark-mode critical inline errors',
      (tester) async {
        final l10n = AppLocalizationsEn();
        final stack = _TestStack();
        final sharingVm = SharingAndPoolViewModel(
          repository: SharingAndPoolRepository(rpcClient: stack.rpc, sessionRepository: stack.repo),
          dashboardViewModel: stack.dashVm,
        );
        await tester.pumpWidget(
          _wrapTestApp(
            theme: PoolDeckTheme.dark(),
            providers: [
              ChangeNotifierProvider<DashboardViewModel>.value(value: stack.dashVm),
              ChangeNotifierProvider<SharingAndPoolViewModel>.value(value: sharingVm),
            ],
            child: const GroupEditorSheet(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('group_save_btn')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.acctGroupNameRequiredError), findsOneWidget);

        await tester.enterText(find.byKey(const Key('group_name_field')), 'media');
        await tester.enterText(find.byKey(const Key('group_gid_field')), '-42');
        await tester.tap(find.byKey(const Key('group_save_btn')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.acctInvalidGidError), findsOneWidget);

        final gidField = tester.widget<TextField>(find.byKey(const Key('group_gid_field')));
        final ctx = tester.element(find.byKey(const Key('group_gid_field')));
        expect(gidField.decoration?.errorStyle?.color, equals(ctx.semanticColors.critical));

        sharingVm.dispose();
        await stack.disposeAll(tester, serverStarted: false);
      },
    );
  });

  group('Track C.3 — Official Market Password Reveal/Copy, minItems > 0 & Host Networking', () {
    test('CatalogQuestionDto parses min_items/empty:false and localizes Host Networking risk', () {
      final details = CatalogAppDetailsDto.fromJson(_fileBrowserSchemaJson(useMinItems: true));
      const extractor = CatalogSchemaExtractor();
      final plan = extractor.extract(details);
      expect(plan.supportsAdditionalHostMount, isTrue);
      expect(plan.requiresAdditionalHostMount, isTrue);

      final missingMount = extractor.buildValues(
        plan: plan,
        appName: 'filebrowser',
        scalarInputs: const {'fb.admin_password': 'StrongPass123!', 'fb.db_password': 'DbPass456!'},
      );
      expect(missingMount.isValid, isFalse);
      expect(
        AppLocalizationsEn().localizeValidationError(missingMount.validationError!),
        equals(AppLocalizationsEn().catAdditionalMountRequiredError),
      );

      final validBuilt = extractor.buildValues(
        plan: plan,
        appName: 'filebrowser',
        scalarInputs: const {'fb.admin_password': 'StrongPass123!', 'fb.db_password': 'DbPass456!'},
        additionalMounts: const [CatalogAdditionalMount(hostPath: '/mnt/tank/files', mountPath: '/data')],
      );
      expect(validBuilt.isValid, isTrue);
      final execPlan = extractor.buildInstallPlan(summary: details.summary, built: validBuilt);
      expect(
        AppLocalizationsZh().resolveMessages(execPlan.warningMessages),
        contains(AppLocalizationsZh().catHostNetworkingPlainHint),
      );
    });

    testWidgets(
      'OfficialCatalogInstallSheet reveals/copies admin password, shows honest hint, exposes required mount outside Advanced, and blocks empty mount submit',
      (tester) async {
        _setViewport(tester, const Size(1000, 900));
        final l10n = AppLocalizationsEn();
        final stack = _TestStack(rpcOverride: _StubCatalogRpcClient(_fileBrowserSchemaJson()), appsPoolConfigured: true);
        await tester.runAsync(() => stack.connectDemo(id: 'cat-stub'));

        await tester.pumpWidget(
          _wrapTestApp(
            providers: stack.baseProviders,
            child: const OfficialCatalogInstallSheet(catalogAppName: 'filebrowser-quantum', train: 'community'),
          ),
        );
        await _pumpUntil(tester, () => find.byKey(const Key('official_host_network_hint')).evaluate().isNotEmpty);

        expect(find.text(l10n.catHostNetworkingPlainHint), findsOneWidget);
        expect(find.text(l10n.catFieldHintAdminPwd), findsOneWidget);
        expect(find.text(l10n.catFieldHintPrivatePwd), findsOneWidget);

        final adminField = find.byKey(const Key('official_field_fb.admin_password'));
        expect(tester.widget<TextField>(adminField).obscureText, isTrue);
        await tester.tap(find.byKey(const Key('official_field_toggle_fb.admin_password')));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(adminField).obscureText, isFalse);
        expect(find.byKey(const Key('official_field_copy_fb.admin_password')), findsOneWidget);

        expect(find.text(l10n.catAdditionalMountRequiredHint), findsOneWidget);
        expect(find.byKey(const Key('official_additional_mount_row_1')), findsOneWidget);

        await tester.ensureVisible(find.byIcon(Icons.delete_outline_rounded).first);
        await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('official_app_install_submit_btn')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.catAdditionalMountRequiredError), findsOneWidget);

        await stack.disposeAll(tester);
      },
    );
  });

  group('Track C.4 — AppCenterHub Auto-Switch, Signpost & InstalledAppCard Fixed Slot #1', () {
    testWidgets(
      'InstalledAppCard keeps Start/Stop pinned in slot #1 on width < 600 for RUNNING and STOPPED',
      (tester) async {
        _setViewport(tester, const Size(520, 800));
        final stack = _TestStack();
        const runningApp = InstalledAppDto(
          id: 'immich', name: 'immich', state: 'RUNNING', version: '1.120.0', upgradeAvailable: false, portals: {'Web UI': 'http://192.168.1.10:2283'},
        );
        const stoppedApp = InstalledAppDto(
          id: 'immich', name: 'immich', state: 'STOPPED', version: '1.120.0', upgradeAvailable: false, portals: {},
        );

        await tester.pumpWidget(_wrapTestApp(providers: stack.baseProviders, child: const InstalledAppCard(app: runningApp, expanded: true)));
        await tester.pumpAndSettle();
        final runStopRect = tester.getRect(find.byKey(const Key('app_toggle_immich')));
        final runBindRect = tester.getRect(find.byKey(const Key('app_bind_url_immich')));
        expect(runStopRect.left, lessThan(runBindRect.left));

        await tester.pumpWidget(_wrapTestApp(providers: stack.baseProviders, child: const InstalledAppCard(app: stoppedApp, expanded: true)));
        await tester.pumpAndSettle();
        final stopStartRect = tester.getRect(find.byKey(const Key('app_expanded_toggle_immich')));
        final stopBindRect = tester.getRect(find.byKey(const Key('app_bind_url_immich')));
        expect(stopStartRect.left, lessThan(stopBindRect.left));
        expect(stopStartRect.topLeft.dx, closeTo(runStopRect.topLeft.dx, 1.0));
        expect(stopStartRect.topLeft.dy, closeTo(runStopRect.topLeft.dy, 1.0));

        await stack.disposeAll(tester, serverStarted: false);
      },
    );

    testWidgets(
      'AppCenterHub hides VMs Pro-Mode signpost when VMs tab is visible and auto-switches to Installed after featured install',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        final stack = _TestStack(appsPoolConfigured: true);
        final virtVm = VirtualizationViewModel(
          repository: VirtualizationRepository(rpcClient: stack.rpc, sessionRepository: stack.repo),
          dashboardViewModel: stack.dashVm,
        );
        await tester.runAsync(() => stack.connectDemo(id: 'hub-mob'));

        await tester.pumpWidget(
          _wrapTestApp(
            providers: [...stack.baseProviders, ChangeNotifierProvider<VirtualizationViewModel>.value(value: virtVm)],
            child: const AppCenterHub(isCompactMobile: true, initialTab: 'scenarios'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app_center_tab_vms')), findsOneWidget);
        expect(find.byKey(const Key('pro_signpost_apps_pro')), findsNothing);

        final installBtn = find.byKey(const Key('mobile_install_app_filebrowser'));
        await tester.ensureVisible(installBtn);
        await tester.pumpAndSettle();
        await tester.tap(installBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('app_deploy_submit_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
        await _pumpUntil(tester, () => find.byKey(const Key('job_progress_ok_btn')).evaluate().isNotEmpty);
        await tester.tap(find.byKey(const Key('job_progress_ok_btn')));
        await _pumpUntil(tester, () => find.byKey(const Key('app_card_header_filebrowser')).evaluate().isNotEmpty);
        expect(find.byKey(const Key('app_card_header_filebrowser')), findsOneWidget);
        expect(stack.dashVm.recentInstallSuccess?.appName, equals('filebrowser'));
        expect(find.byType(AppInstallSuccessBanner), findsOneWidget);

        virtVm.dispose();
        await stack.disposeAll(tester);
      },
    );
  });

  group('Track C.5 — Status Coherence, Zero-Flash Card, Switcher & Onboarding', () {
    testWidgets(
      'HealthStatusBanner offline/info states, GuardrailBadge RO lock & PoolDeckHoverCard instant surface color',
      (tester) async {
        final l10n = AppLocalizationsEn();
        await tester.pumpWidget(
          _wrapTestApp(
            child: const Column(
              children: [
                HealthStatusBanner(level: OverallHealthLevel.healthy, alertCount: 0, isOfflineStale: true),
                PoolDeckHoverCard(child: Text('Zero Flash Card')),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.healthOfflineStaleTitle), findsOneWidget);
        expect(find.text(l10n.healthOfflineStaleSubtitle), findsOneWidget);
        expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
        expect(find.byIcon(Icons.verified_user_rounded), findsNothing);
        final anim = tester.widget<AnimatedContainer>(
          find.descendant(of: find.byType(PoolDeckHoverCard), matching: find.byType(AnimatedContainer)),
        );
        expect((anim.decoration as BoxDecoration).color, isNull);

        await tester.pumpWidget(
          _wrapTestApp(child: const HealthStatusBanner(level: OverallHealthLevel.healthy, alertCount: 2)),
        );
        await tester.pumpAndSettle();
        expect(find.text(l10n.healthAllGoodWithInfoSubtitle(2)), findsOneWidget);

        final stack = _TestStack();
        await tester.runAsync(() => stack.connectDemo(id: 'ro-guard', readOnly: true));
        await tester.pumpWidget(
          _wrapTestApp(
            providers: stack.baseProviders,
            child: GuardrailBadge(
              assessment: GuardrailAssessment(
                status: GuardrailStatus.standardEditable,
                reasons: const [],
                nativeWebUiUri: Uri.parse('http://127.0.0.1'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(l10n.guardrailSessionReadOnlyLabel), findsOneWidget);
        expect(find.text(l10n.guardrailEditableLabel), findsNothing);

        await stack.disposeAll(tester);
      },
    );

    testWidgets(
      'ServerSwitcherSheet shows version badges and sinks Host Power into collapsible bottom section',
      (tester) async {
        _setViewport(tester, const Size(1000, 800));
        final l10n = AppLocalizationsEn();
        final stack = _TestStack();
        const profileB = NasServerProfile(
          id: 'srv-b', name: 'TrueNAS 27', lanHost: '192.168.1.27', lanPort: 443, useTls: true, lastKnownServerVersion: '27.0.0',
        );
        await tester.runAsync(() async {
          await stack.vault.saveProfile(profileB);
          await stack.connVm.initialize();
          await stack.connectDemo(id: 'srv-a', serverVersion: 'TrueNAS-SCALE-25.10.7');
        });

        await tester.pumpWidget(_wrapTestApp(providers: stack.baseProviders, child: const ServerSwitcherSheet()));
        await tester.pumpAndSettle();

        expect(find.text('27.0.0'), findsOneWidget);
        expect(find.text(l10n.serverSwitcherDangerPowerSection), findsOneWidget);
        final otherRect = tester.getRect(find.byKey(const Key('server_switcher_item_srv-b')));
        final powerRect = tester.getRect(find.byKey(const Key('server_switcher_danger_power_header')));
        expect(powerRect.top, greaterThan(otherRect.bottom));
        expect(find.byKey(const Key('server_switcher_reboot_btn')), findsNothing);

        await tester.tap(find.byKey(const Key('server_switcher_danger_power_header')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('server_switcher_reboot_btn')), findsOneWidget);

        await stack.disposeAll(tester);
      },
    );

    testWidgets(
      'Desktop & Mobile Onboarding pages render version badges, primary FilledButton Connect CTA, and Update Credentials button on auth failure',
      (tester) async {
        _setViewport(tester, const Size(1280, 720));
        final l10n = AppLocalizationsEn();
        final vault = InMemorySecureVaultService();
        const saved = NasServerProfile(
          id: 'srv-auth-fail', name: 'Home NAS', lanHost: '192.168.1.50', lanPort: 443, useTls: true, lastKnownServerVersion: 'TrueNAS-SCALE-25.10.7',
        );
        await vault.saveProfile(saved);
        final rpc = TrueNasRpcClient();
        final repo = SessionRepository(rpcClient: rpc, vaultService: vault, endpointResolver: EndpointResolver());
        final connVm = _AuthFailedConnectionViewModel(
          repository: repo,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
          stubAuthFailedProfileId: saved.id,
          stubErrorMessage: 'Invalid credentials',
        );
        final prefsVm = AppPreferencesViewModel(vaultService: vault);
        final dashVm = DashboardViewModel(
          sessionRepository: repo,
          externalStoreService: ExternalAppStoreService(inMemoryOnly: true),
        );
        await tester.runAsync(() async {
          await connVm.initialize();
          await prefsVm.initialize();
        });
        final providers = [
          ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
          ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
          ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
        ];

        await tester.pumpWidget(_wrapTestApp(providers: providers, child: const DesktopOnboardingPage()));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.byKey(const Key('onboarding_update_credentials_btn')), 120, scrollable: find.byType(Scrollable).first);
        expect(find.byKey(const Key('desktop_saved_version_srv-auth-fail')), findsOneWidget);
        expect(find.text('25.10.7'), findsOneWidget);
        expect(find.text(l10n.bannerUpdateCredentialsAction), findsOneWidget);

        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpWidget(_wrapTestApp(providers: providers, child: const MobileOnboardingPage()));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('mobile_saved_version_srv-auth-fail')), findsOneWidget);
        expect(find.byKey(const Key('onboarding_update_credentials_btn')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          prefsVm.dispose();
          dashVm.dispose();
          connVm.dispose();
          await rpc.dispose();
        });
      },
    );
  });

  group('Track C.6 — Disk Natural Sort, REMOVED/OFFLINE, 2.0x Wrap, Ring & Bucket 3 Polish', () {
    test('compareDiskDeviceNames and DashboardSnapshot sort physical & unused disks naturally', () {
      final names = ['sdj', 'sdaa', 'sda', 'nvme10n1', 'nvme2n1', 'nvme0n1', 'sdb']..sort(compareDiskDeviceNames);
      expect(names, equals(['nvme0n1', 'nvme2n1', 'nvme10n1', 'sda', 'sdb', 'sdj', 'sdaa']));

      final snap = DashboardSnapshot(
        serverProfile: const NasServerProfile(id: 'p1', name: 'NAS', lanHost: '127.0.0.1', lanPort: 443, useTls: true),
        endpoint: ResolvedEndpoint(
          type: ActiveEndpointType.lan,
          wsUri: Uri.parse('wss://127.0.0.1/api/current'),
          nativeWebUiUri: Uri.parse('https://127.0.0.1'),
          displayHost: '127.0.0.1',
        ),
        systemInfo: const SystemInfoDto(hostname: 'nas', version: '25.10.7', uptimeSeconds: 100, cores: 4, physMemBytes: 16000000000, cpuModel: 'Test CPU'),
        adapterName: 'TrueNAS 25.10',
        pools: const [],
        disks: const [
          DiskDto(name: 'sdaa', model: 'WD', serial: 'SNAA', sizeBytes: 4000000000000, isUnused: true),
          DiskDto(name: 'nvme10n1', model: 'NVMe', serial: 'SN10', sizeBytes: 1000000000000, isUnused: true),
          DiskDto(name: 'sdb', model: 'WD', serial: 'SNB', sizeBytes: 4000000000000, isUnused: true),
          DiskDto(name: 'nvme1n1', model: 'NVMe', serial: 'SN1', sizeBytes: 1000000000000, isUnused: true),
          DiskDto(name: 'sda', model: 'WD', serial: 'SNA', sizeBytes: 4000000000000, isUnused: true),
        ],
        datasets: const [],
        alerts: const [],
        fetchedAt: DateTime(2026),
      );
      expect(snap.physicalDisks.map((d) => d.name).toList(), equals(['nvme1n1', 'nvme10n1', 'sda', 'sdb', 'sdaa']));
      expect(snap.unusedDisks.map((d) => d.name).toList(), equals(['nvme1n1', 'nvme10n1', 'sda', 'sdb', 'sdaa']));
    });

    test('DiskNativeHealthEvaluator distinguishes REMOVED & OFFLINE from FAULTED and strips HTML', () {
      const evaluator = DiskNativeHealthEvaluator();
      final removed = evaluator.evaluate(
        deviceName: 'sdb',
        vdevStatus: 'REMOVED',
        activeAlerts: const [
          AlertDto(
            uuid: 'a1', level: 'CRITICAL', klass: 'VolumeStatus',
            formatted: 'Pool tank state is DEGRADED:<br><ul><li>Disk sdb REMOVED</li></ul>', dismissed: false,
          ),
        ],
      );
      expect(removed.shortBadgeMessage.key, equals(DomainModelL10nKey.diskHealthBadgeRemoved));
      expect(AppLocalizationsZh().resolveMessage(removed.shortBadgeMessage), equals(AppLocalizationsZh().diskHealthBadgeRemoved));
      expect(removed.matchedAlertMessages.first, isNot(contains('<br>')));
      expect(evaluator.evaluate(deviceName: 'sdc', vdevStatus: 'OFFLINE').shortBadgeMessage.key, equals(DomainModelL10nKey.diskHealthBadgeOffline));
      expect(evaluator.evaluate(deviceName: 'sdd', vdevStatus: 'FAULTED').shortBadgeMessage.key, equals(DomainModelL10nKey.diskHealthBadgeFaulted));
    });

    test('wire_status_l10n_resolver localizes TrueNAS & demo alerts cleanly in EN and ZH', () {
      final en = AppLocalizationsEn();
      final zh = AppLocalizationsZh();
      const update = AlertDto(uuid: 'u1', level: 'INFO', klass: 'HasUpdate', formatted: 'A new system update is available.', dismissed: false);
      const degraded = AlertDto(uuid: 'd1', level: 'CRITICAL', klass: 'VolumeStatus', formatted: 'Pool "main" state is DEGRADED.', dismissed: false);
      const scrub = AlertDto(uuid: 's1', level: 'WARNING', klass: 'ScrubNotice', formatted: 'Monthly data health check (ZFS scrub) on pool "tank" has not run in 35 days.', dismissed: false);
      const smart = AlertDto(uuid: 't1', level: 'NOTICE', klass: 'SMART', formatted: 'Drive sde (WD Red Plus 8TB) reached 46°C during last evening backup.', dismissed: false);

      expect(en.localizeAlertMessage(update), equals(en.alertLocalizedSystemUpdateAvailable));
      expect(zh.localizeAlertMessage(update), equals(zh.alertLocalizedSystemUpdateAvailable));
      expect(en.localizeAlertMessage(degraded), equals(en.alertLocalizedPoolDegraded('main')));
      expect(zh.localizeAlertMessage(degraded), equals(zh.alertLocalizedPoolDegraded('main')));
      expect(en.localizeAlertMessage(scrub), equals(en.alertLocalizedDemoScrubPending('tank')));
      expect(zh.localizeAlertMessage(scrub), equals(zh.alertLocalizedDemoScrubPending('tank')));
      expect(en.localizeAlertMessage(smart), equals(en.alertLocalizedDemoSmartTemp('sde')));
      expect(zh.localizeAlertMessage(smart), equals(zh.alertLocalizedDemoSmartTemp('sde')));
    });

    testWidgets(
      'PoolBayGridSection wraps role chip at 2.0x scale & localizes Simple I/O, PoolCapacityRing renders target % immediately, SpaceTechDetailsChips localizes compression',
      (tester) async {
        final l10nZh = AppLocalizationsZh();
        const bays = [
          PoolBayEntry(role: PoolBayRole.data, deviceName: 'sda', status: 'ONLINE', needsReplacement: false, readErrors: 1, writeErrors: 2, checksumErrors: 3),
        ];
        const ds = DatasetDto(
          id: 'tank/photos', name: 'tank/photos', pool: 'tank', mountpoint: '/mnt/tank/photos',
          usedBytes: 1024, availableBytes: 4096, comments: '', aclType: 'NFSV4', aclMode: 'PASSTHROUGH', recordSize: '128K', compression: 'lz4',
        );

        await tester.pumpWidget(
          _wrapTestApp(
            locale: const Locale('zh'),
            mediaQueryOverride: const MediaQueryData(size: Size(390, 844), textScaler: TextScaler.linear(2.0)),
            child: const SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PoolCapacityRing(ratio: 0.65),
                  PoolBayGridSection(poolName: 'tank', bays: bays, activeAlerts: [], scrutinyVm: null, isProMode: false, compact: true),
                  SpaceTechDetailsChips(dataset: ds),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('65%'), findsOneWidget);

        await tester.pumpAndSettle();
        final nameRect = tester.getRect(find.text('sda'));
        final chipRect = tester.getRect(find.byKey(const Key('drive_bay_role_chip_sda')));
        expect(chipRect.top, greaterThanOrEqualTo(nameRect.bottom - 1.0));
        expect(find.text(l10nZh.bayIoErrorsCompact(1, 2, 3)), findsOneWidget);
        expect(find.text(l10nZh.datasetCompressionLabel('lz4')), findsOneWidget);
      },
    );

    testWidgets(
      'DriveHardwareDetailDialog offers Guided Drive Replacement, GlobalActivityCenterSheet uses notifications_off_outlined dismiss icon, and ReplicationTaskEditorSheet defaults target path to first pool',
      (tester) async {
        _setViewport(tester, const Size(1000, 800));
        final stack = _TestStack(simulateDegradedTank: true);
        final protVm = DataProtectionViewModel(
          repository: DataProtectionRepository(rpcClient: stack.rpc, sessionRepository: stack.repo),
          dashboardViewModel: stack.dashVm,
        );
        await tester.runAsync(() => stack.connectDemo(id: 'degraded-demo'));
        final faulty = stack.dashVm.faultyDisksForPool(stack.dashVm.snapshot!.pools.first.dto.id).first;

        await tester.pumpWidget(
          _wrapTestApp(
            providers: stack.baseProviders,
            child: Builder(
              builder: (ctx) => ElevatedButton(
                key: const Key('open_drive_detail_btn'),
                onPressed: () => showDriveHardwareDetailModal(
                  ctx, deviceName: faulty.displayDeviceName, roleLabel: 'Data', status: faulty.member.status, needsReplacement: true,
                ),
                child: const Text('Inspect'),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_drive_detail_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('drive_detail_replace_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('sheet_close_btn')));
        await tester.pumpAndSettle();

        await tester.pumpWidget(_wrapTestApp(providers: stack.baseProviders, child: const GlobalActivityCenterSheet(initialTab: 0)));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.notifications_off_outlined), findsWidgets);
        expect(find.byIcon(Icons.check_rounded), findsNothing);

        await tester.pumpWidget(
          _wrapTestApp(
            providers: [...stack.baseProviders, ChangeNotifierProvider<DataProtectionViewModel>.value(value: protVm)],
            child: const ReplicationTaskEditorSheet(),
          ),
        );
        await tester.pumpAndSettle();
        final firstPool = stack.dashVm.snapshot!.pools.first.dto.name;
        expect(tester.widget<TextField>(find.byKey(const Key('repl_target_field'))).controller?.text, equals('$firstPool/backups/replica'));

        protVm.dispose();
        await stack.disposeAll(tester);
      },
    );
  });
}
