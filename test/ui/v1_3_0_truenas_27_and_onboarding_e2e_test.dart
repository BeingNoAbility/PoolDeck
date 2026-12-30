import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/data_protection_repository.dart';
import 'package:pooldeck/data/repositories/sharing_and_pool_repository.dart';
import 'package:pooldeck/data/repositories/system_ops_repository.dart';
import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/l10n/generated/app_localizations_zh.dart';
import 'package:pooldeck/ui/connection/truenas_install_resources.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/desktop/desktop_onboarding_page.dart';
import 'package:pooldeck/ui/mobile/mobile_onboarding_page.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscoveryService implements LanDiscoveryService {
  int scanCalls = 0;

  @override
  Stream<List<DiscoveredNas>> scan({Duration duration = Duration.zero}) {
    scanCalls++;
    return const Stream.empty();
  }
}

class _DelayedSecureVault extends InMemorySecureVaultService {
  _DelayedSecureVault(this.gate);

  final Completer<void> gate;

  @override
  Future<List<NasServerProfile>> loadProfiles() async {
    await gate.future;
    return super.loadProfiles();
  }
}

class _DelayedBiometricsVault extends InMemorySecureVaultService {
  _DelayedBiometricsVault(this.biometricGate);

  final Completer<void> biometricGate;
  Completer<void>? profilesGate;

  @override
  Future<List<NasServerProfile>> loadProfiles() async {
    final gate = profilesGate;
    if (gate != null) await gate.future;
    return super.loadProfiles();
  }

  @override
  Future<bool> canCheckBiometrics() async {
    await biometricGate.future;
    return super.canCheckBiometrics();
  }
}

class _ThrowingProfilesVault extends InMemorySecureVaultService {
  @override
  Future<List<NasServerProfile>> loadProfiles() async {
    throw PlatformException(code: 'VAULT_UNAVAILABLE', message: 'Keychain busy');
  }
}

class _ControllableDemoConnectionViewModel extends ConnectionViewModel {
  _ControllableDemoConnectionViewModel({
    required super.repository,
    required super.vaultService,
    required super.discoveryService,
  });

  Completer<bool>? demoGate;
  bool _fakeConnecting = false;
  String? _fakeError;
  int demoCalls = 0;

  @override
  bool get isConnecting => _fakeConnecting || super.isConnecting;

  @override
  String? get errorMessage => _fakeError ?? super.errorMessage;

  @override
  Future<bool> connectDemoSandbox({
    bool readOnlyMode = false,
    String? versionString,
    String? displayName,
    bool isPrivilegeElevation = false,
  }) async {
    demoCalls++;
    _fakeConnecting = true;
    _fakeError = null;
    notifyListeners();
    final ok = await (demoGate?.future ?? Future.value(false));
    _fakeConnecting = false;
    if (!ok) {
      _fakeError = 'Demo simulator startup failed';
    }
    notifyListeners();
    return ok;
  }
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 100,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
    if (finder.evaluate().isNotEmpty) return;
  }
  expect(finder, findsAtLeastNWidgets(1));
}

Future<void> _pumpBrief(WidgetTester tester, {int ticks = 10}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
}

Future<void> _settleSheetAnimation(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _cleanupApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('1. TrueNAS 27.0.0 Full-Stack Protocol, Auth & P0 Features (Live Loopback)', () {
    test('end-to-end 27.0.0 dialect: become_readonly + unlock re-auth, reconnect_token, user_properties.comments, minimum_protocol, 2-arg replication.run, bulk upgrade & smb.status', () async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      final server = strict.server;
      final validator = strict.validator;
      await server.start();
      addTearDown(() {
        expect(
          validator.violations,
          isEmpty,
          reason:
              'v1.3.0 27.0.0 full-stack suite violated official TrueNAS 27.0.0 schema: ${validator.violations}',
        );
      });
      final vault = InMemorySecureVaultService();
      final rpc = TrueNasRpcClient();
      final bundle = TestRepositoryBundle(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final nasRepo = bundle.session;
      final opsRepo = SystemOpsRepository(rpcClient: rpc, sessionRepository: nasRepo);
      final protectionRepo = DataProtectionRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      final sharingRepo = SharingAndPoolRepository(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );
      final connVm = ConnectionViewModel(
        repository: nasRepo,
        discoveryService: _IdleDiscoveryService(),
        vaultService: vault,
      );
      final compatVm = ApiCompatibilityViewModel(
        rpcClient: rpc,
        sessionRepository: nasRepo,
      );

      addTearDown(() async {
        connVm.dispose();
        compatVm.dispose();
        await nasRepo.disconnect();
        await server.stop();
      });

      final profile = NasServerProfile(
        id: 'truenas-27-lab',
        name: 'TrueNAS 27 Lab',
        lanHost: '127.0.0.1',
        lanPort: server.port,
        useTls: false,
        defaultReadOnly: true,
        username: 'truenas_admin',
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );

      // 1. Connect in Read-Only mode with saved password -> engages privilege.become_readonly
      final connected = await connVm.connectServer(
        profile: profile,
        username: 'truenas_admin',
        password: 'demo-password',
        readOnlyMode: true,
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );
      expect(connected, isTrue);
      expect(nasRepo.activeDialect, isA<TrueNasDialectV270>());
      expect(nasRepo.capabilities.supportsPrivilegeBecomeReadOnly, isTrue);
      expect(nasRepo.capabilities.supportsBulkAppUpgrade, isTrue);
      expect(nasRepo.capabilities.supportsSmbStatus, isTrue);
      expect(nasRepo.capabilities.supportsSmbMinimumProtocol, isTrue);
      expect(nasRepo.activeSession?.serverDowngradedReadOnly, isTrue);
      expect(nasRepo.activeSession?.reconnectToken, isNull);
      expect(server.downgradedReadOnlyCount, greaterThanOrEqualTo(1));

      // 2. API Compatibility inspection in server-downgraded Read-Only mode must have ZERO false locks
      await compatVm.inspectConnectedServer(force: true);
      expect(compatVm.summary.isInspected, isTrue);
      expect(compatVm.summary.incompatibleCount, 0);
      expect(compatVm.summary.isRbacFiltered, isTrue);
      expect(
        compatVm.summary.reportFor('pool.create')?.severity,
        ApiCompatSeverity.rbacRestricted,
      );

      // 3. Managed spaces preserved via user_properties.comments on 27.0
      final snap = await bundle.snapshot.fetchDashboardSnapshot();
      final photosDs =
          snap.datasets.firstWhere((d) => d.dataset.name == 'tank/photos');
      expect(photosDs.dataset.comments, contains('[PoolDeck]'));
      expect(
        snap.installedApps.any((a) => a.name == 'immich' && a.upgradeAvailable),
        isTrue,
      );

      // 4. smb.status works safely in Read-Only mode (SHARING_SMB_READ)
      final smbLive = await sharingRepo.fetchSmbStatus();
      expect(smbLive, isNotNull);
      expect(smbLive!.sessions, isNotEmpty);
      expect(smbLive.openLocks, isNotEmpty);

      // 5. Unlock Full Admin transparently re-authenticates WebSocket session on 27.0+
      final unlocked = await connVm.setClientReadOnly(false);
      expect(unlocked, isTrue);
      expect(nasRepo.accessMode, SessionAccessMode.fullAdmin);
      expect(nasRepo.isReadOnlySession, isFalse);
      expect(nasRepo.activeSession?.serverDowngradedReadOnly, isFalse);
      expect(nasRepo.activeSession?.reconnectToken, isNotNull);

      // 6. SMB global config reads/writes minimum_protocol (never enable_smb1)
      final smbCfg = await opsRepo.fetchSmbGlobalConfig();
      expect(smbCfg.usesMinimumProtocol, isTrue);
      expect(smbCfg.minimumProtocol, 'SMB2');
      final smbPayload = opsRepo.buildSmbUpdatePayload(
        netbiosName: smbCfg.netbiosName,
        workgroup: smbCfg.workgroup,
        description: 'PoolDeck 27.0 SMB3',
        appleExtensions: true,
        multichannel: true,
        minimumProtocol: 'SMB3',
      );
      expect(smbPayload['minimum_protocol'], 'SMB3');
      expect(smbPayload.containsKey('enable_smb1'), isFalse);
      await opsRepo.runOperation(
        opsRepo.updateSmbGlobalConfigOp(payload: smbPayload),
      );
      final updatedSmb = await opsRepo.fetchSmbGlobalConfig();
      expect(updatedSmb.minimumProtocol, 'SMB3');

      // 7. replication.run sends 2-arg [id, {}] cleanly on 27.0
      final replTasks = await protectionRepo.fetchReplicationTasks();
      expect(replTasks, isNotEmpty);
      await protectionRepo.runOperation(
        protectionRepo.runReplicationTaskOp(task: replTasks.first),
      );

      // 8. app.upgrade_bulk upgrades upgradable apps cleanly
      final bulkProgress = await bundle.apps.upgradeAppsBulk(['immich']).toList();
      expect(bulkProgress.last.isSuccess, isTrue);
      expect(server.lastBulkUpgradeCount, 1);
      final snapAfterUpgrade = await bundle.snapshot.fetchDashboardSnapshot();
      expect(
        snapAfterUpgrade.installedApps
            .firstWhere((a) => a.name == 'immich')
            .upgradeAvailable,
        isFalse,
      );

      // 9. Reconnect token fast-resume: profile cached lastKnownServerVersion
      //    (TrueNAS-27.0.0), fresh login receives reconnect_token, and
      //    triggerReconnectNow() uses TOKEN_PLAIN without resending password!
      final refreshedProfile =
          (await vault.loadProfiles()).firstWhere((p) => p.id == profile.id);
      expect(refreshedProfile.lastKnownServerVersion, 'TrueNAS-27.0.0');
      final reLogin = await connVm.connectServer(
        profile: refreshedProfile,
        readOnlyMode: false,
      );
      expect(reLogin, isTrue);
      expect(nasRepo.activeSession?.reconnectToken, isNotNull);
      await connVm.triggerReconnectNow();
      expect(connVm.hasActiveSession, isTrue);
      expect(server.lastReconnectTokenAuthCount, greaterThanOrEqualTo(1));
    });
  });

  group('2. Stepped First-Launch Onboarding Wizard, External Install Resources & Returning-User Bypass', () {
    test('TrueNasInstallResourceLinks builds safe HTTPS URIs per locale', () {
      final zhL10n = AppLocalizationsZh();
      final enL10n = AppLocalizationsEn();

      final zhVideo = TrueNasInstallResourceLinks.videoTutorialSearchUri(
        const Locale('zh'),
        zhL10n,
      );
      expect(zhVideo.scheme, 'https');
      expect(zhVideo.host, 'search.bilibili.com');
      expect(zhVideo.path, '/all');
      expect(zhVideo.queryParameters['keyword'], zhL10n.onbTutorialSearchQuery);
      expect(zhVideo.queryParameters['keyword'], contains('TrueNAS SCALE 25.10'));
      expect(OsBridgeService.isSafeHttpUri(zhVideo), isTrue);

      final zhCnVideo = TrueNasInstallResourceLinks.videoTutorialSearchUri(
        const Locale('zh', 'CN'),
        zhL10n,
      );
      expect(zhCnVideo.host, 'search.bilibili.com');
      expect(OsBridgeService.isSafeHttpUri(zhCnVideo), isTrue);

      final enVideo = TrueNasInstallResourceLinks.videoTutorialSearchUri(
        const Locale('en'),
        enL10n,
      );
      expect(enVideo.scheme, 'https');
      expect(enVideo.host, 'www.youtube.com');
      expect(enVideo.path, '/results');
      expect(
        enVideo.queryParameters['search_query'],
        enL10n.onbTutorialSearchQuery,
      );
      expect(
        enVideo.queryParameters['search_query'],
        contains('25.10'),
      );
      expect(OsBridgeService.isSafeHttpUri(enVideo), isTrue);

      final dl = TrueNasInstallResourceLinks.officialDownloadUri;
      final docs = TrueNasInstallResourceLinks.officialDocsUri;
      expect(dl.toString(), 'https://www.truenas.com/download/');
      expect(docs.toString(), 'https://www.truenas.com/docs/');
      expect(OsBridgeService.isSafeHttpUri(dl), isTrue);
      expect(OsBridgeService.isSafeHttpUri(docs), isTrue);
    });

    testWidgets(
      'TrueNasInstallResourcesBody works in isolation without Scaffold or DashboardViewModel and renders inline feedback banner',
      (tester) async {
        final openedUris = <Uri>[];
        final copiedTexts = <String>[];
        var shouldSucceed = false;

        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<dynamic, dynamic>?;
              final text = args?['text']?.toString();
              if (text != null) copiedTexts.add(text);
              return null;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            theme: PoolDeckTheme.light(),
            home: Material(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TrueNasInstallResourcesBody(
                  onOpenUrl: (uri) async {
                    openedUris.add(uri);
                    return shouldSucceed;
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Failing external launch copies URL to clipboard and shows inline feedback banner (no Scaffold crash)
        await tester.tap(find.byKey(const Key('install_res_official_download')));
        await tester.pumpAndSettle();
        expect(openedUris.single.toString(), 'https://www.truenas.com/download/');
        expect(copiedTexts.last, 'https://www.truenas.com/download/');
        expect(find.byKey(const Key('install_res_feedback_banner')), findsOneWidget);

        // 2. Copy keyword button writes localized search query and updates inline feedback banner
        await tester.tap(find.byKey(const Key('install_res_copy_query_btn')));
        await tester.pumpAndSettle();
        expect(copiedTexts.last, 'TrueNAS SCALE 25.10 安装教程');
        expect(find.byKey(const Key('install_res_feedback_banner')), findsOneWidget);

        // 3. Official docs tap with failing launcher also falls back to clipboard
        await tester.tap(find.byKey(const Key('install_res_official_docs')));
        await tester.pumpAndSettle();
        expect(openedUris.last.toString(), 'https://www.truenas.com/docs/');
        expect(copiedTexts.last, 'https://www.truenas.com/docs/');
        expect(find.byKey(const Key('install_res_feedback_banner')), findsOneWidget);

        // 4. Successful external launch invokes video URI and clears previous banner
        shouldSucceed = true;
        await tester.tap(find.byKey(const Key('install_res_video_search')));
        await tester.pumpAndSettle();
        expect(openedUris.last.host, 'search.bilibili.com');
        expect(find.byKey(const Key('install_res_feedback_banner')), findsNothing);
      },
    );

    testWidgets(
      'TrueNasInstallResourcesBody handles throwing launcher, double-failure manual fallback, async race & mid-banner ZH<->EN switch',
      (tester) async {
        final copiedTexts = <String>[];
        var clipboardFails = false;
        var locale = const Locale('zh');
        late StateSetter setHostState;
        Completer<bool>? slowOpenCompleter;
        var throwOnOpen = true;

        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              if (clipboardFails) {
                throw PlatformException(code: 'NO_CLIPBOARD');
              }
              final args = call.arguments as Map<dynamic, dynamic>?;
              final text = args?['text']?.toString();
              if (text != null) copiedTexts.add(text);
              return null;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return MaterialApp(
                locale: locale,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                theme: PoolDeckTheme.light(),
                home: Material(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: TrueNasInstallResourcesBody(
                      onOpenUrl: (uri) async {
                        final pending = slowOpenCompleter;
                        if (pending != null) {
                          return pending.future;
                        }
                        if (throwOnOpen) {
                          throw PlatformException(code: 'BROWSER_FAIL');
                        }
                        return false;
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        // 1. Throwing onOpenUrl is caught gracefully and falls back to clipboard
        await tester.tap(find.byKey(const Key('install_res_official_download')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(copiedTexts.single, 'https://www.truenas.com/download/');
        expect(find.byKey(const Key('install_res_feedback_banner')), findsOneWidget);
        expect(find.textContaining('未能自动拉起浏览器'), findsOneWidget);

        // 2. Mid-banner locale switch ZH -> EN re-localizes banner text dynamically
        setHostState(() => locale = const Locale('en'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Could not open browser automatically'),
          findsOneWidget,
        );

        // 3. Double failure (open fails + clipboard throws) shows manual SelectableText fallback
        throwOnOpen = false;
        clipboardFails = true;
        await tester.tap(find.byKey(const Key('install_res_official_docs')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('install_res_feedback_banner')), findsOneWidget);
        expect(
          find.byKey(const Key('install_res_manual_fallback_text')),
          findsOneWidget,
        );
        expect(find.text('https://www.truenas.com/docs/'), findsOneWidget);

        // 4. Copy search keyword when clipboard throws shows localized SelectableText query & re-localizes EN -> ZH
        await tester.tap(find.byKey(const Key('install_res_copy_query_btn')));
        await tester.pumpAndSettle();
        expect(
          find.text('TrueNAS Community Edition 25.10 install tutorial'),
          findsOneWidget,
        );
        setHostState(() => locale = const Locale('zh'));
        await tester.pumpAndSettle();
        expect(find.text('TrueNAS SCALE 25.10 安装教程'), findsOneWidget);

        // 5. Slow earlier external launch returning true must NOT erase a newer copy banner
        clipboardFails = false;
        final pendingOpen = Completer<bool>();
        slowOpenCompleter = pendingOpen;
        await tester.tap(find.byKey(const Key('install_res_video_search')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('install_res_copy_query_btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('已复制搜索关键词'), findsOneWidget);
        pendingOpen.complete(true);
        await tester.pumpAndSettle();
        expect(find.textContaining('已复制搜索关键词'), findsOneWidget);
      },
    );

    test(
      'ConnectionViewModel.initialize marks isInitialized=true even when SecureVault throws',
      () async {
        final vault = _ThrowingProfilesVault();
        final rpc = TrueNasRpcClient();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          endpointResolver: EndpointResolver(),
        );
        final vm = ConnectionViewModel(
          repository: bundle.session,
          vaultService: vault,
          discoveryService: _IdleDiscoveryService(),
        );
        addTearDown(() async {
          vm.dispose();
          await bundle.session.disconnect();
        });

        await vm.initialize();
        expect(vm.isInitialized, isTrue);
        expect(vm.savedProfiles, isEmpty);
      },
    );

    testWidgets(
      'Desktop (1280x720 ZH/EN): stepped wizard branches, mid-wizard locale switch, RO+Pro handoff, Skip/Reopen & Demo non-RO isolation',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final copiedTexts = <String>[];
        final launchedUrls = <String>[];
        const urlLauncherChannel =
            MethodChannel('plugins.flutter.io/url_launcher');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          urlLauncherChannel,
          (call) async {
            if (call.method == 'launch' || call.method == 'launchUrl') {
              final args = call.arguments as Map<dynamic, dynamic>?;
              final url = args?['url']?.toString();
              if (url != null) launchedUrls.add(url);
              return false;
            }
            return false;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            urlLauncherChannel,
            null,
          ),
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<dynamic, dynamic>?;
              final text = args?['text']?.toString();
              if (text != null) copiedTexts.add(text);
              return null;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore();
        final discovery = _IdleDiscoveryService();
        try {
          await tester.pumpWidget(
            PoolDeckApp(
              formFactorOverride: UiFormFactor.desktop,
              vaultServiceOverride: vault,
              prefsStoreOverride: prefsStore,
              configVaultServiceOverride: InMemoryConfigVaultService(),
              discoveryServiceOverride: discovery,
              initialLocale: const Locale('zh'),
            ),
          );

          await _pumpUntilFound(
            tester,
            find.byKey(const Key('first_launch_welcome_card')),
          );
          expect(find.byKey(const Key('welcome_skip_btn')), findsOneWidget);
          expect(find.byKey(const Key('welcome_branch_have_truenas')), findsOneWidget);
          expect(find.byKey(const Key('welcome_branch_try_demo')), findsOneWidget);
          expect(find.byKey(const Key('welcome_branch_install_guide')), findsOneWidget);
          // Competing manual form & standalone Demo card stay hidden while wizard is active
          expect(find.byKey(const Key('connection_host_field')), findsNothing);
          expect(find.byKey(const Key('desktop_demo_connect_btn')), findsNothing);

          // 1. Step 1 -> Not installed yet -> inline resources + copy keyword + Back to Step 1
          await tester.tap(find.byKey(const Key('welcome_branch_install_guide')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('truenas_install_resources_body')), findsOneWidget);
          expect(find.byKey(const Key('install_res_video_search')), findsOneWidget);
          expect(find.byKey(const Key('install_res_official_download')), findsOneWidget);
          expect(find.byKey(const Key('install_res_official_docs')), findsOneWidget);
          expect(find.byKey(const Key('install_guide_try_demo_btn')), findsOneWidget);

          await tester.tap(find.byKey(const Key('install_res_copy_query_btn')));
          await tester.pumpAndSettle();
          expect(copiedTexts.single, 'TrueNAS SCALE 25.10 安装教程');
          expect(find.byKey(const Key('install_res_feedback_banner')), findsOneWidget);

          // Exercise full DashboardViewModel.openExternalUrl -> OsBridgeService -> Clipboard fallback
          await tester.tap(find.byKey(const Key('install_res_official_download')));
          await tester.pumpAndSettle();
          expect(launchedUrls, contains('https://www.truenas.com/download/'));
          expect(copiedTexts.last, 'https://www.truenas.com/download/');
          expect(find.byKey(const Key('install_res_feedback_banner')), findsOneWidget);

          await tester.tap(find.byKey(const Key('welcome_back_btn')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('welcome_branch_have_truenas')), findsOneWidget);

          // 2. Step 1 -> Have TrueNAS -> Step 2 -> switch locale ZH -> EN -> ZH mid-wizard
          await tester.tap(find.byKey(const Key('welcome_branch_have_truenas')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('welcome_access_readonly')), findsOneWidget);
          expect(find.byKey(const Key('welcome_access_admin')), findsOneWidget);

          await tester.tap(find.text('EN'));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('welcome_access_readonly')), findsOneWidget);
          expect(find.text('How would you like to connect first?'), findsOneWidget);

          await tester.tap(find.text('中文'));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('welcome_access_readonly')), findsOneWidget);
          expect(find.text('首次连接希望使用哪种权限？'), findsOneWidget);

          // 3. Step 2 (Read-Only) -> Step 3 -> Back -> Step 2 (Read-Only) -> Step 3 (Pro)
          await tester.tap(find.byKey(const Key('welcome_access_readonly')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('welcome_mode_simple')), findsOneWidget);
          expect(find.byKey(const Key('welcome_mode_pro')), findsOneWidget);

          await tester.tap(find.byKey(const Key('welcome_back_btn')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('welcome_access_readonly')), findsOneWidget);

          await tester.tap(find.byKey(const Key('welcome_access_readonly')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_mode_pro')));
          await tester.pumpAndSettle();

          final rootCtx = tester.element(find.byType(Navigator).first);
          final prefsVm = rootCtx.read<AppPreferencesViewModel>();
          expect(prefsVm.workspaceMode, WorkspaceMode.pro);
          expect(prefsVm.hasCompletedWelcomeGuide, isTrue);
          expect(await prefsStore.getString('welcome_guide_completed'), 'true');
          expect(find.byKey(const Key('first_launch_welcome_card')), findsNothing);
          expect(find.byKey(const Key('connection_host_field')), findsOneWidget);
          expect(find.byKey(const Key('onboarding_reopen_welcome_btn')), findsOneWidget);
          expect(discovery.scanCalls, greaterThanOrEqualTo(1));

          final accessToggleAfterWizard = tester.widget<SegmentedButton<bool>>(
            find.byKey(const Key('connection_access_mode_toggle')),
          );
          expect(accessToggleAfterWizard.selected, {true});

          // 4. Reopen Quick Start -> Skip resets uncommitted RO mode back to default Full Admin
          await tester.tap(find.byKey(const Key('onboarding_reopen_welcome_btn')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('first_launch_welcome_card')), findsOneWidget);

          await tester.tap(find.byKey(const Key('welcome_skip_btn')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('first_launch_welcome_card')), findsNothing);
          final accessToggleAfterSkip = tester.widget<SegmentedButton<bool>>(
            find.byKey(const Key('connection_access_mode_toggle')),
          );
          expect(accessToggleAfterSkip.selected, {false});

          // 5. Reopen -> Step 2 (Full Admin) -> Step 3 (Simple) pre-selects Full Admin
          await tester.tap(find.byKey(const Key('onboarding_reopen_welcome_btn')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_branch_have_truenas')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_access_admin')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_mode_simple')));
          await tester.pumpAndSettle();
          expect(prefsVm.workspaceMode, WorkspaceMode.simple);
          final accessToggleAfterAdmin = tester.widget<SegmentedButton<bool>>(
            find.byKey(const Key('connection_access_mode_toggle')),
          );
          expect(accessToggleAfterAdmin.selected, {false});

          // 6. Reopen -> complete with Read-Only -> Reopen -> Install Resources -> "Try Built-in Demo First" must STILL enter interactive (non-RO) Demo
          await tester.tap(find.byKey(const Key('onboarding_reopen_welcome_btn')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_branch_have_truenas')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_access_readonly')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_mode_simple')));
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('onboarding_reopen_welcome_btn')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_branch_install_guide')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('install_guide_try_demo_btn')));
          await _pumpUntilFound(tester, find.byType(HealthStatusBanner));

          final connVm = tester.element(find.byType(Navigator).first).read<ConnectionViewModel>();
          expect(connVm.isReadOnlySession, isFalse);
          expect(find.byKey(const Key('readonly_status_pill')), findsNothing);
        } finally {
          await _cleanupApp(tester);
        }
      },
    );

    testWidgets(
      'Mobile (390x844 ZH): above-the-fold Step 1, RO handoff persists across sheet cancel/reopen with auto-expanded LAN scan, Skip clears RO, Demo & Settings resources work',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final vault = InMemorySecureVaultService();
        final prefsStore = InMemoryUiPreferencesStore();
        final discovery = _IdleDiscoveryService();
        try {
          await tester.pumpWidget(
            PoolDeckApp(
              formFactorOverride: UiFormFactor.mobile,
              vaultServiceOverride: vault,
              prefsStoreOverride: prefsStore,
              configVaultServiceOverride: InMemoryConfigVaultService(),
              discoveryServiceOverride: discovery,
              initialLocale: const Locale('zh'),
            ),
          );

          await _pumpUntilFound(
            tester,
            find.byKey(const Key('first_launch_welcome_card')),
          );
          expect(find.byKey(const Key('welcome_branch_have_truenas')), findsOneWidget);
          final tryDemo = find.byKey(const Key('welcome_branch_try_demo'));
          final installGuide = find.byKey(const Key('welcome_branch_install_guide'));
          expect(tryDemo, findsOneWidget);
          expect(installGuide, findsOneWidget);
          expect(find.byKey(const Key('mobile_demo_connect_btn')), findsNothing);
          // All 3 Step 1 options sit cleanly above the fold on 390x844 in ZH & EN
          expect(tester.getBottomLeft(tryDemo).dy, lessThan(844));
          expect(tester.getBottomLeft(installGuide).dy, lessThanOrEqualTo(844));

          // Switch to EN on Step 1 and verify all 3 options STILL fit cleanly above 844px
          await tester.tap(find.text('EN'));
          await tester.pumpAndSettle();
          expect(
            tester.getBottomLeft(find.byKey(const Key('welcome_branch_install_guide'))).dy,
            lessThanOrEqualTo(844),
          );
          await tester.tap(find.text('中文'));
          await tester.pumpAndSettle();

          // 1. Step 1 -> Have TrueNAS -> Step 2 (Read-Only) -> Step 3 (Simple)
          await tester.tap(find.byKey(const Key('welcome_branch_have_truenas')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_access_readonly')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('welcome_mode_simple')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('connection_form_sheet_body')),
          );
          await _settleSheetAnimation(tester);

          expect(discovery.scanCalls, greaterThanOrEqualTo(1));
          final sheetAccessToggle = tester.widget<SegmentedButton<bool>>(
            find.byKey(const Key('connection_access_mode_toggle')),
          );
          expect(sheetAccessToggle.selected, {true});
          // LAN scan collapsible card opens expanded even after fast empty scan stream!
          expect(find.text('扫描局域网 NAS'), findsOneWidget);

          // 2. Cancel sheet -> Reopen via "+ Add TrueNAS Server" preserves Read-Only preference
          await tester.tap(find.text('取消'));
          await _settleSheetAnimation(tester);
          await _pumpBrief(tester);
          expect(find.byKey(const Key('connection_form_sheet_body')), findsNothing);
          expect(find.byKey(const Key('mobile_reopen_welcome_btn')), findsOneWidget);

          await tester.tap(find.byKey(const Key('mobile_new_connection_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('connection_form_sheet_body')),
          );
          await _settleSheetAnimation(tester);
          final reopenedAccessToggle = tester.widget<SegmentedButton<bool>>(
            find.byKey(const Key('connection_access_mode_toggle')),
          );
          expect(reopenedAccessToggle.selected, {true});

          // 3. Cancel sheet -> Reopen Quick Start -> Skip clears Read-Only preference
          await tester.tap(find.text('取消'));
          await _settleSheetAnimation(tester);
          await _pumpBrief(tester);

          final reopenBtn = find.byKey(const Key('mobile_reopen_welcome_btn'));
          await tester.ensureVisible(reopenBtn);
          await tester.tap(reopenBtn);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('first_launch_welcome_card')), findsOneWidget);

          await tester.tap(find.byKey(const Key('welcome_skip_btn')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('mobile_new_connection_btn')));
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('connection_form_sheet_body')),
          );
          await _settleSheetAnimation(tester);
          final skippedAccessToggle = tester.widget<SegmentedButton<bool>>(
            find.byKey(const Key('connection_access_mode_toggle')),
          );
          expect(skippedAccessToggle.selected, {false});

          await tester.tap(find.text('取消'));
          await _settleSheetAnimation(tester);
          await _pumpBrief(tester);

          // 4. Enter Demo cleanly -> zero JIT biometric prompt + Mobile Settings opens Install Resources sheet
          final demoBtn = find.byKey(const Key('mobile_demo_connect_btn'));
          await tester.ensureVisible(demoBtn);
          await tester.tap(demoBtn);
          await _pumpUntilFound(tester, find.byType(HealthStatusBanner));
          expect(await prefsStore.getString('welcome_guide_completed'), 'true');
          expect(find.byKey(const Key('jit_biometric_prompt_banner')), findsNothing);

          final rootCtx = tester.element(find.byType(Navigator).first);
          rootCtx.go('/device');
          await _pumpUntilFound(tester, find.byType(ListView));
          final settingsResTile =
              find.byKey(const Key('settings_reopen_welcome_guide_btn'));
          await tester.scrollUntilVisible(
            settingsResTile,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(settingsResTile);
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('truenas_install_resources_sheet')),
          );
          await _settleSheetAnimation(tester);
          await tester.tap(find.text('关闭'));
          await _settleSheetAnimation(tester);
          await _pumpBrief(tester);
        } finally {
          await _cleanupApp(tester);
        }
      },
    );

    testWidgets(
      'Narrow Mobile (360x740 with 1.3x textScaler in ZH & EN): all wizard steps & install resources render with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        for (final locale in [const Locale('zh'), const Locale('en')]) {
          final vault = InMemorySecureVaultService();
          final prefsStore = InMemoryUiPreferencesStore();
          try {
            await tester.pumpWidget(
              MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 740),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: PoolDeckApp(
                  formFactorOverride: UiFormFactor.mobile,
                  vaultServiceOverride: vault,
                  prefsStoreOverride: prefsStore,
                  configVaultServiceOverride: InMemoryConfigVaultService(),
                  discoveryServiceOverride: _IdleDiscoveryService(),
                  initialLocale: locale,
                ),
              ),
            );

            await _pumpUntilFound(
              tester,
              find.byKey(const Key('first_launch_welcome_card')),
            );
            final haveNas = find.byKey(const Key('welcome_branch_have_truenas'));
            await tester.ensureVisible(haveNas);
            await tester.tap(haveNas);
            await tester.pumpAndSettle();

            final roChoice = find.byKey(const Key('welcome_access_readonly'));
            await tester.ensureVisible(roChoice);
            await tester.tap(roChoice);
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('welcome_mode_simple')), findsOneWidget);

            // Back -> Step 2 -> Back -> Step 1 -> Install Resources
            final backBtn = find.byKey(const Key('welcome_back_btn'));
            await tester.ensureVisible(backBtn);
            await tester.tap(backBtn);
            await tester.pumpAndSettle();
            await tester.ensureVisible(backBtn);
            await tester.tap(backBtn);
            await tester.pumpAndSettle();
            final installBranch =
                find.byKey(const Key('welcome_branch_install_guide'));
            await tester.ensureVisible(installBranch);
            await tester.tap(installBranch);
            await tester.pumpAndSettle();
            expect(
              find.byKey(const Key('truenas_install_resources_body')),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          } finally {
            await _cleanupApp(tester);
          }
        }
      },
    );

    testWidgets(
      'Frame-1 zero-flash gating while ConnectionViewModel.initialize() is pending (Desktop & Mobile)',
      (tester) async {
        addTearDown(tester.view.reset);

        for (final entry in <(UiFormFactor, Size)>[
          (UiFormFactor.desktop, const Size(1280, 720)),
          (UiFormFactor.mobile, const Size(390, 844)),
        ]) {
          tester.view.physicalSize = entry.$2;
          tester.view.devicePixelRatio = 1.0;

          // 1. Returning user with saved server & welcome completed: Reopen Quick Start must NEVER flash
          final returningGate = Completer<void>();
          final returningVault = _DelayedSecureVault(returningGate);
          await returningVault.saveProfile(
            const NasServerProfile(
              id: 'existing-nas',
              name: 'My Home NAS',
              lanHost: '192.0.2.50',
              lanPort: 443,
            ),
          );
          try {
            await tester.pumpWidget(
              PoolDeckApp(
                formFactorOverride: entry.$1,
                vaultServiceOverride: returningVault,
                prefsStoreOverride: InMemoryUiPreferencesStore({
                  'welcome_guide_completed': 'true',
                }),
                configVaultServiceOverride: InMemoryConfigVaultService(),
                discoveryServiceOverride: _IdleDiscoveryService(),
                initialLocale: const Locale('en'),
              ),
            );
            await _pumpBrief(tester, ticks: 4);
            expect(find.byKey(const Key('onboarding_reopen_welcome_btn')), findsNothing);
            expect(find.byKey(const Key('mobile_reopen_welcome_btn')), findsNothing);
            expect(find.byKey(const Key('first_launch_welcome_card')), findsNothing);
            returningGate.complete();
            await _pumpBrief(tester, ticks: 6);
            expect(find.byKey(const Key('onboarding_reopen_welcome_btn')), findsNothing);
            expect(find.byKey(const Key('mobile_reopen_welcome_btn')), findsNothing);
          } finally {
            if (!returningGate.isCompleted) returningGate.complete();
            await _cleanupApp(tester);
          }

          // 2. Brand-new user before vm.initialize() completes: manual form & Demo CTA must NOT flash
          final newUserGate = Completer<void>();
          final newUserVault = _DelayedSecureVault(newUserGate);
          try {
            await tester.pumpWidget(
              PoolDeckApp(
                formFactorOverride: entry.$1,
                vaultServiceOverride: newUserVault,
                prefsStoreOverride: InMemoryUiPreferencesStore(),
                configVaultServiceOverride: InMemoryConfigVaultService(),
                discoveryServiceOverride: _IdleDiscoveryService(),
                initialLocale: const Locale('en'),
              ),
            );
            await _pumpBrief(tester, ticks: 4);
            expect(find.byKey(const Key('connection_host_field')), findsNothing);
            expect(find.byKey(const Key('desktop_demo_connect_btn')), findsNothing);
            expect(find.byKey(const Key('mobile_new_connection_btn')), findsNothing);
            expect(find.byKey(const Key('first_launch_welcome_card')), findsNothing);
            newUserGate.complete();
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('first_launch_welcome_card')),
            );
          } finally {
            if (!newUserGate.isCompleted) newUserGate.complete();
            await _cleanupApp(tester);
          }
        }
      },
    );

    testWidgets(
      'Returning user with saved server bypasses wizard and hides Reopen Quick Start on Desktop and Mobile',
      (tester) async {
        addTearDown(tester.view.reset);
        for (final entry in <(UiFormFactor, Size)>[
          (UiFormFactor.desktop, const Size(1280, 720)),
          (UiFormFactor.mobile, const Size(390, 844)),
        ]) {
          tester.view.physicalSize = entry.$2;
          tester.view.devicePixelRatio = 1.0;

          final vault = InMemorySecureVaultService();
          final prefsStore = InMemoryUiPreferencesStore();
          await vault.saveProfile(
            const NasServerProfile(
              id: 'existing-nas',
              name: 'My Home NAS',
              lanHost: '192.0.2.50',
              lanPort: 443,
            ),
          );

          try {
            await tester.pumpWidget(
              PoolDeckApp(
                formFactorOverride: entry.$1,
                vaultServiceOverride: vault,
                prefsStoreOverride: prefsStore,
                configVaultServiceOverride: InMemoryConfigVaultService(),
                discoveryServiceOverride: _IdleDiscoveryService(),
                initialLocale: const Locale('zh'),
              ),
            );

            await _pumpBrief(tester, ticks: 12);
            expect(
              find.byKey(const Key('first_launch_welcome_card')),
              findsNothing,
            );
            expect(
              find.byKey(const Key('onboarding_reopen_welcome_btn')),
              findsNothing,
            );
            expect(
              find.byKey(const Key('mobile_reopen_welcome_btn')),
              findsNothing,
            );
            expect(
              await prefsStore.getString('welcome_guide_completed'),
              'true',
            );
          } finally {
            await _cleanupApp(tester);
          }
        }
      },
    );

    testWidgets(
      'Returning user keeps primary form, Demo card & Add Server CTA visible when vm.initialize() completes with saved profiles before prefs.initialize() finishes (Desktop & Mobile)',
      (tester) async {
        addTearDown(tester.view.reset);

        for (final entry in <(UiFormFactor, Size)>[
          (UiFormFactor.desktop, const Size(1280, 720)),
          (UiFormFactor.mobile, const Size(390, 844)),
        ]) {
          final isDesktop = entry.$1 == UiFormFactor.desktop;
          tester.view.physicalSize = entry.$2;
          tester.view.devicePixelRatio = 1.0;

          // 1. Returning user with saved server: vm.initialize() completes BEFORE prefs.initialize() finishes
          final returningBioGate = Completer<void>();
          final returningVault = _DelayedBiometricsVault(returningBioGate);
          await returningVault.saveProfile(
            const NasServerProfile(
              id: 'existing-nas',
              name: 'My Home NAS',
              lanHost: '192.0.2.50',
              lanPort: 443,
            ),
          );
          final returningPrefsStore = InMemoryUiPreferencesStore({
            'auto_reconnect_last_server': 'false',
          });
          final returningRpc = TrueNasRpcClient();
          final returningBundle = TestRepositoryBundle(
            rpcClient: returningRpc,
            vaultService: returningVault,
            endpointResolver: EndpointResolver(),
          );
          final returningConnVm = ConnectionViewModel(
            repository: returningBundle.session,
            vaultService: returningVault,
            discoveryService: _IdleDiscoveryService(),
          );
          final returningPrefsVm = AppPreferencesViewModel(
            vaultService: returningVault,
            prefsStore: returningPrefsStore,
            initialLocale: const Locale('en'),
          );

          final returningProfilesGate = Completer<void>();
          Future<void>? returningPrefsInit;
          try {
            // Kick off prefs.initialize() (blocked on biometric check) while vm.initialize() finishes first
            returningPrefsInit = returningPrefsVm.initialize();
            await returningConnVm.initialize();
            expect(returningConnVm.isInitialized, isTrue);
            expect(returningConnVm.savedProfiles, isNotEmpty);
            expect(returningPrefsVm.isInitialized, isFalse);
            expect(returningPrefsVm.hasCompletedWelcomeGuide, isFalse);

            // Pause initState's follow-up vm.initialize() so hasCompletedWelcomeGuide
            // stays false across Frame 1+ while prefs.initialize() is still pending.
            returningVault.profilesGate = returningProfilesGate;

            await tester.pumpWidget(
              MultiProvider(
                providers: [
                  ChangeNotifierProvider.value(value: returningPrefsVm),
                  ChangeNotifierProvider.value(value: returningConnVm),
                ],
                child: MaterialApp(
                  locale: const Locale('en'),
                  localizationsDelegates: const [
                    AppLocalizations.delegate,
                    ...GlobalMaterialLocalizations.delegates,
                  ],
                  supportedLocales: AppLocalizations.supportedLocales,
                  theme: PoolDeckTheme.light(),
                  home: isDesktop
                      ? const DesktopOnboardingPage()
                      : const MobileOnboardingPage(),
                ),
              ),
            );
            await _pumpBrief(tester, ticks: 2);

            // While prefs.initialize() is still pending and hasCompletedWelcomeGuide is false,
            // returning user with saved profiles MUST immediately see primary form / Demo / Add Server CTA.
            expect(returningPrefsVm.isInitialized, isFalse);
            expect(returningPrefsVm.hasCompletedWelcomeGuide, isFalse);
            expect(find.byKey(const Key('first_launch_welcome_card')), findsNothing);
            if (isDesktop) {
              expect(
                find.byKey(const Key('desktop_connect_saved_existing-nas')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('desktop_demo_connect_btn')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('connection_host_field')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('onboarding_reopen_welcome_btn')),
                findsNothing,
              );
            } else {
              expect(
                find.byKey(const Key('mobile_saved_servers_card')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('mobile_demo_connect_btn')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('mobile_new_connection_btn')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('mobile_reopen_welcome_btn')),
                findsNothing,
              );
            }

            // Release follow-up vm.initialize(): post-frame callback marks welcome complete while prefs.initialize() is still pending
            returningProfilesGate.complete();
            await _pumpBrief(tester, ticks: 4);
            expect(returningPrefsVm.isInitialized, isFalse);
            expect(returningPrefsVm.hasCompletedWelcomeGuide, isTrue);

            // Toggle auto-reconnect switch while prefs.initialize() is still awaiting biometrics:
            // completing initialize() must NOT clobber the user's pre-init toggle back to false!
            final autoSwitch = find.byKey(
              Key(
                isDesktop
                    ? 'desktop_auto_reconnect_switch'
                    : 'mobile_auto_reconnect_switch',
              ),
            );
            if (isDesktop) {
              await tester.scrollUntilVisible(
                autoSwitch,
                200,
                scrollable: find.byType(Scrollable).first,
              );
            } else {
              await tester.ensureVisible(autoSwitch);
            }
            await tester.tap(autoSwitch);
            await tester.pump();
            expect(returningPrefsVm.autoReconnectLastServer, isTrue);

            // Complete prefs.initialize(): welcome completion & pre-init switch toggle must survive
            returningBioGate.complete();
            await tester.runAsync(() => returningPrefsInit!);
            await _pumpBrief(tester, ticks: 4);
            expect(returningPrefsVm.isInitialized, isTrue);
            expect(returningPrefsVm.hasCompletedWelcomeGuide, isTrue);
            expect(returningPrefsVm.autoReconnectLastServer, isTrue);
            expect(
              await returningPrefsStore.getString('welcome_guide_completed'),
              'true',
            );
            expect(
              await returningPrefsStore.getString('auto_reconnect_last_server'),
              'true',
            );
            expect(find.byKey(const Key('first_launch_welcome_card')), findsNothing);
            if (isDesktop) {
              expect(
                find.byKey(const Key('desktop_demo_connect_btn')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('connection_host_field')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('onboarding_reopen_welcome_btn')),
                findsNothing,
              );
            } else {
              expect(
                find.byKey(const Key('mobile_new_connection_btn')),
                findsOneWidget,
              );
              expect(
                find.byKey(const Key('mobile_reopen_welcome_btn')),
                findsNothing,
              );
            }
          } finally {
            if (!returningProfilesGate.isCompleted) {
              returningProfilesGate.complete();
            }
            if (!returningBioGate.isCompleted) returningBioGate.complete();
            if (returningPrefsInit != null) {
              await tester.runAsync(() => returningPrefsInit!);
            }
            await _cleanupApp(tester);
            returningConnVm.dispose();
            returningPrefsVm.dispose();
            await returningBundle.session.disconnect();
            await returningRpc.dispose();
          }

          // 2. Brand-new user (0 saved profiles) when vm.initialize() finishes BEFORE prefs.initialize():
          // primary form / Demo / Add Server CTA MUST stay hidden until prefs.initialize() finishes, then show wizard.
          final freshBioGate = Completer<void>();
          final freshVault = _DelayedBiometricsVault(freshBioGate);
          final freshRpc = TrueNasRpcClient();
          final freshBundle = TestRepositoryBundle(
            rpcClient: freshRpc,
            vaultService: freshVault,
            endpointResolver: EndpointResolver(),
          );
          final freshConnVm = ConnectionViewModel(
            repository: freshBundle.session,
            vaultService: freshVault,
            discoveryService: _IdleDiscoveryService(),
          );
          final freshPrefsVm = AppPreferencesViewModel(
            vaultService: freshVault,
            prefsStore: InMemoryUiPreferencesStore(),
            initialLocale: const Locale('en'),
          );

          Future<void>? freshPrefsInit;
          try {
            freshPrefsInit = freshPrefsVm.initialize();
            await freshConnVm.initialize();
            expect(freshConnVm.isInitialized, isTrue);
            expect(freshConnVm.savedProfiles, isEmpty);
            expect(freshPrefsVm.isInitialized, isFalse);

            await tester.pumpWidget(
              MultiProvider(
                providers: [
                  ChangeNotifierProvider.value(value: freshPrefsVm),
                  ChangeNotifierProvider.value(value: freshConnVm),
                ],
                child: MaterialApp(
                  locale: const Locale('en'),
                  localizationsDelegates: const [
                    AppLocalizations.delegate,
                    ...GlobalMaterialLocalizations.delegates,
                  ],
                  supportedLocales: AppLocalizations.supportedLocales,
                  theme: PoolDeckTheme.light(),
                  home: isDesktop
                      ? const DesktopOnboardingPage()
                      : const MobileOnboardingPage(),
                ),
              ),
            );

            expect(find.byKey(const Key('connection_host_field')), findsNothing);
            expect(find.byKey(const Key('desktop_demo_connect_btn')), findsNothing);
            expect(find.byKey(const Key('mobile_new_connection_btn')), findsNothing);
            expect(find.byKey(const Key('first_launch_welcome_card')), findsNothing);

            freshBioGate.complete();
            await tester.runAsync(() => freshPrefsInit!);
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('first_launch_welcome_card')),
            );
          } finally {
            if (!freshBioGate.isCompleted) freshBioGate.complete();
            if (freshPrefsInit != null) {
              await tester.runAsync(() => freshPrefsInit!);
            }
            await _cleanupApp(tester);
            freshConnVm.dispose();
            freshPrefsVm.dispose();
            await freshBundle.session.disconnect();
            await freshRpc.dispose();
          }
        }
      },
    );

    test(
      'AppPreferencesViewModel.initialize preserves in-flight resetWelcomeGuide and preference mutations against stale loadAll snapshot',
      () async {
        final bioGate = Completer<void>();
        final vault = _DelayedBiometricsVault(bioGate);
        final prefsStore = InMemoryUiPreferencesStore({
          'welcome_guide_completed': 'true',
          'auto_reconnect_last_server': 'false',
          'locale': 'en',
          'workspace_mode': 'simple',
        });
        final prefs = AppPreferencesViewModel(
          vaultService: vault,
          prefsStore: prefsStore,
        );
        addTearDown(() {
          if (!bioGate.isCompleted) bioGate.complete();
          prefs.dispose();
        });

        final initFuture = prefs.initialize();
        // Let prefsStore.loadAll() complete before mutating while biometrics check is still pending.
        await Future<void>.delayed(Duration.zero);
        expect(prefs.isInitialized, isFalse);

        prefs.resetWelcomeGuide();
        prefs.setAutoReconnectLastServer(true);
        prefs.setLocale(const Locale('zh'));
        prefs.setWorkspaceMode(WorkspaceMode.pro);

        bioGate.complete();
        await initFuture;

        expect(prefs.isInitialized, isTrue);
        expect(prefs.hasCompletedWelcomeGuide, isFalse);
        expect(prefs.autoReconnectLastServer, isTrue);
        expect(prefs.locale, const Locale('zh'));
        expect(prefs.workspaceMode, WorkspaceMode.pro);
        expect(await prefsStore.getString('welcome_guide_completed'), 'false');
        expect(await prefsStore.getString('auto_reconnect_last_server'), 'true');
        expect(await prefsStore.getString('locale'), 'zh');
        expect(await prefsStore.getString('workspace_mode'), 'pro');
      },
    );

    testWidgets(
      'Tapping Try Demo inside wizard keeps wizard mounted without flashing manual form / CTAs while connecting, preserves wizard + shows error on failure, and persists welcome completion on success (Desktop & Mobile)',
      (tester) async {
        addTearDown(tester.view.reset);

        for (final entry in <(UiFormFactor, Size)>[
          (UiFormFactor.desktop, const Size(1280, 720)),
          (UiFormFactor.mobile, const Size(390, 844)),
        ]) {
          final isDesktop = entry.$1 == UiFormFactor.desktop;
          tester.view.physicalSize = entry.$2;
          tester.view.devicePixelRatio = 1.0;

          // 1. Controlled in-flight Demo connection + failure: wizard MUST stay mounted
          // with zero flash, ignore duplicate/skip taps while busy, and show error on failure.
          final vault = InMemorySecureVaultService();
          final prefsStore = InMemoryUiPreferencesStore();
          final rpc = TrueNasRpcClient();
          final bundle = TestRepositoryBundle(
            rpcClient: rpc,
            vaultService: vault,
            endpointResolver: EndpointResolver(),
          );
          final connVm = _ControllableDemoConnectionViewModel(
            repository: bundle.session,
            vaultService: vault,
            discoveryService: _IdleDiscoveryService(),
          );
          final prefsVm = AppPreferencesViewModel(
            vaultService: vault,
            prefsStore: prefsStore,
            initialLocale: const Locale('en'),
          );
          final demoGate = Completer<bool>();
          connVm.demoGate = demoGate;
          try {
            await prefsVm.initialize();
            await connVm.initialize();
            await tester.pumpWidget(
              MultiProvider(
                providers: [
                  ChangeNotifierProvider.value(value: prefsVm),
                  ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
                ],
                child: MaterialApp(
                  locale: const Locale('en'),
                  localizationsDelegates: const [
                    AppLocalizations.delegate,
                    ...GlobalMaterialLocalizations.delegates,
                  ],
                  supportedLocales: AppLocalizations.supportedLocales,
                  theme: PoolDeckTheme.light(),
                  home: isDesktop
                      ? const DesktopOnboardingPage()
                      : const MobileOnboardingPage(),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('first_launch_welcome_card')), findsOneWidget);

            await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
            await tester.pump();

            // While connectDemoSandbox is in-flight: wizard stays mounted, zero flash,
            // welcome not prematurely marked complete, and duplicate/skip taps are blocked.
            expect(connVm.isConnecting, isTrue);
            expect(connVm.demoCalls, 1);
            expect(prefsVm.hasCompletedWelcomeGuide, isFalse);
            expect(find.byKey(const Key('first_launch_welcome_card')), findsOneWidget);
            expect(find.byKey(const Key('connection_host_field')), findsNothing);
            expect(find.byKey(const Key('desktop_demo_connect_btn')), findsNothing);
            expect(find.byKey(const Key('mobile_new_connection_btn')), findsNothing);
            expect(find.byKey(const Key('onboarding_reopen_welcome_btn')), findsNothing);
            expect(find.byKey(const Key('mobile_reopen_welcome_btn')), findsNothing);

            await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
            await tester.tap(find.byKey(const Key('welcome_skip_btn')));
            await tester.pump();
            expect(connVm.demoCalls, 1);
            expect(prefsVm.hasCompletedWelcomeGuide, isFalse);

            // Simulate Demo failure: wizard remains usable, welcome stays incomplete, error renders.
            demoGate.complete(false);
            await tester.pumpAndSettle();
            expect(connVm.isConnecting, isFalse);
            expect(prefsVm.hasCompletedWelcomeGuide, isFalse);
            expect(await prefsStore.getString('welcome_guide_completed'), isNull);
            expect(find.byKey(const Key('first_launch_welcome_card')), findsOneWidget);
            expect(find.text('Demo simulator startup failed'), findsOneWidget);
          } finally {
            if (!demoGate.isCompleted) demoGate.complete(false);
            await _cleanupApp(tester);
            connVm.dispose();
            prefsVm.dispose();
            await bundle.session.disconnect();
            await rpc.dispose();
          }

          // 2. Full-stack PoolDeckApp Demo launch succeeds -> GoRouter navigates to /overview
          // and welcome_guide_completed is persisted as 'true'.
          final appVault = InMemorySecureVaultService();
          final appPrefsStore = InMemoryUiPreferencesStore();
          try {
            await tester.pumpWidget(
              PoolDeckApp(
                formFactorOverride: entry.$1,
                vaultServiceOverride: appVault,
                prefsStoreOverride: appPrefsStore,
                configVaultServiceOverride: InMemoryConfigVaultService(),
                discoveryServiceOverride: _IdleDiscoveryService(),
                initialLocale: const Locale('en'),
              ),
            );
            await _pumpUntilFound(
              tester,
              find.byKey(const Key('first_launch_welcome_card')),
            );
            await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
            await _pumpUntilFound(tester, find.byType(HealthStatusBanner));
            expect(
              await appPrefsStore.getString('welcome_guide_completed'),
              'true',
            );
          } finally {
            await _cleanupApp(tester);
          }
        }
      },
    );
  });

  group('3. Dual-Version UI Gating (27.0.0 vs 25.10.7), Native Disk Health Badges & JIT Biometric Prompt', () {
    testWidgets('Desktop (1280x720 ZH) on TrueNAS 27.0.0: JIT Biometric banner, Native Disk Health bay badge, Upgrade All & Live SMB Sessions visible with 0 overflow', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final strict27 = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      final server27 = strict27.server;
      final validator27 = strict27.validator;
      await tester.runAsync(server27.start);
      addTearDown(() {
        expect(
          validator27.violations,
          isEmpty,
          reason:
              'v1.3.0 27.0.0 Desktop UI violated official TrueNAS 27.0.0 schema: ${validator27.violations}',
        );
      });

      final vault = InMemorySecureVaultService();
      final profile27 = NasServerProfile(
        id: 'lab-27-ui',
        name: 'TrueNAS 27.0 Lab',
        lanHost: '127.0.0.1',
        lanPort: server27.port,
        useTls: false,
        username: 'truenas_admin',
        credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
      );
      await vault.saveProfile(profile27);
      await vault.savePassword(profile27.id, 'demo-password');

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: vault,
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );
        await _pumpBrief(tester, ticks: 8);

        // Connect cleanly via Provider to our live 27.0.0 loopback server
        final rootCtx = tester.element(find.byType(Navigator).first);
        final connVm = rootCtx.read<ConnectionViewModel>();
        final dashVm = rootCtx.read<DashboardViewModel>();
        final prefsVm = rootCtx.read<AppPreferencesViewModel>();
        await tester.runAsync(() async {
          final ok = await connVm.connectServer(
            profile: profile27,
            readOnlyMode: false,
          );
          expect(ok, isTrue);
          await dashVm.refresh();
        });
        rootCtx.go('/overview');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('jit_biometric_prompt_banner')),
        );

        // 1. Just-in-Time Biometric Prompt enables lock in 1 tap
        await tester.tap(find.byKey(const Key('jit_biometric_enable_btn')));
        await _pumpBrief(tester, ticks: 8);
        expect(vault.biometricAuthCalls, greaterThanOrEqualTo(1));
        expect(prefsVm.biometricLockEnabled, isTrue);
        expect(
          find.byKey(const Key('jit_biometric_prompt_banner')),
          findsNothing,
        );

        // 2. Native Disk Health badge on sde (on /storage, first pool <= 8 bays auto-expanded!)
        rootCtx.go('/storage');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('drive_bay_health_badge_sde')),
        );
        await _settleSheetAnimation(tester);
        final sdeSlot = find.byKey(const Key('drive_bay_slot_sde'));
        await tester.ensureVisible(sdeSlot);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(sdeSlot);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('drive_native_health_card')),
        );
        await _settleSheetAnimation(tester);
        expect(
          find.byKey(const Key('drive_detail_alerts_banner')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('sheet_close_btn')).last);
        await _settleSheetAnimation(tester);
        await _pumpBrief(tester);

        // 3. App Center shows 27.0+ Upgrade All button
        rootCtx.go('/apps');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('apps_upgrade_all_btn')),
        );

        // 4. Shared Spaces shows 27.0+ Live SMB Sessions collapsible card
        rootCtx.go('/spaces');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('smb_live_sessions_card')),
        );

        // 5. Settings exposes TrueNAS Install & Docs Resources sheet
        rootCtx.go('/settings');
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('settings_reopen_welcome_guide_btn')),
        );
        await tester.ensureVisible(
          find.byKey(const Key('settings_reopen_welcome_guide_btn')),
        );
        await tester.tap(
          find.byKey(const Key('settings_reopen_welcome_guide_btn')),
        );
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('truenas_install_resources_sheet')),
        );
        await _settleSheetAnimation(tester);
        await tester.tap(find.text('关闭'));
        await _settleSheetAnimation(tester);
        await _pumpBrief(tester);
      } finally {
        await _cleanupApp(tester);
        await tester.runAsync(server27.stop);
      }
    });

    testWidgets('Desktop (1280x720 ZH) on TrueNAS 25.10.7: 27.0-only surfaces cleanly hidden with 0 locks & 0 overflow', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      try {
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.desktop,
            vaultServiceOverride: InMemorySecureVaultService(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscoveryService(),
            initialLocale: const Locale('zh'),
          ),
        );

        await _pumpUntilFound(
          tester,
          find.byKey(const Key('welcome_branch_try_demo')),
        );
        await tester.tap(find.byKey(const Key('welcome_branch_try_demo')));
        await _pumpUntilFound(
          tester,
          find.byType(HealthStatusBanner),
        );

        final rootCtx = tester.element(find.byType(Navigator).first);
        // 25.10.7 Demo: Apps must NOT show 27.0-only Upgrade All button
        rootCtx.go('/apps');
        await _pumpBrief(tester, ticks: 10);
        expect(find.byKey(const Key('apps_upgrade_all_btn')), findsNothing);

        // 25.10.7 Demo: Spaces must NOT show 27.0-only Live SMB Sessions card
        rootCtx.go('/spaces');
        await _pumpBrief(tester, ticks: 10);
        expect(find.byKey(const Key('smb_live_sessions_card')), findsNothing);
      } finally {
        await _cleanupApp(tester);
      }
    });
  });
}
