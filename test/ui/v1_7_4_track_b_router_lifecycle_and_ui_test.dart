import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/apps_and_catalog_repository.dart';
import 'package:pooldeck/data/services/demo/in_memory_demo_rpc_transport.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/ui_preferences_store.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/biometric_auth_result.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/ui/apps/container_live_logs_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_job_progress_dialog.dart';
import 'package:pooldeck/ui/mobile/mobile_shell.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 2),
  }) =>
      const Stream.empty();
}

class _VaultUnavailableBiometricVault extends InMemorySecureVaultService {
  @override
  Future<VaultReadResult<bool>> readBiometricLockResult() async =>
      const VaultUnavailable<bool>('Simulated keychain locked');
}

class _FakeObfuscatedError extends PoolDeckException {
  const _FakeObfuscatedError(super.message);

  @override
  String get errorTypeName => '_ZX';
}

class _StubLiveLogsAppsRepo extends AppsAndCatalogRepository {
  _StubLiveLogsAppsRepo({
    required super.sessionRepository,
    required super.storageRepository,
    required this.containers,
    required this.streamFactory,
  });

  final List<ContainerInfoDto> containers;
  final Stream<ContainerLogLineDto> Function(int attempt) streamFactory;
  int subscribeAttempts = 0;

  @override
  Future<List<ContainerInfoDto>> fetchAppContainers(String appName) async =>
      containers;

  @override
  Stream<ContainerLogLineDto> subscribeContainerLogs({
    required String appName,
    required String containerId,
    int tailLines = 200,
  }) {
    subscribeAttempts++;
    return streamFactory(subscribeAttempts);
  }
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 80,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
}

Future<void> _teardownApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('ARCH-01: Single static GoRouter across 900dp breakpoint', () {
    test(
      'MobileShell.selectedTabIndexForBranch safely maps all 8 canonical branches without -1 assertions',
      () {
        expect(MobileShell.selectedTabIndexForBranch(0), equals(0));
        expect(MobileShell.selectedTabIndexForBranch(1), equals(1));
        expect(MobileShell.selectedTabIndexForBranch(2), equals(2));
        expect(MobileShell.selectedTabIndexForBranch(3), equals(3));
        expect(MobileShell.selectedTabIndexForBranch(4), equals(4));
        expect(MobileShell.selectedTabIndexForBranch(5), equals(4));
        expect(MobileShell.selectedTabIndexForBranch(6), equals(3));
        expect(MobileShell.selectedTabIndexForBranch(7), equals(4));
        expect(MobileShell.selectedTabIndexForBranch(-1), equals(0));
        expect(MobileShell.selectedTabIndexForBranch(99), equals(4));
      },
    );

    test(
      'mapLocationAcrossFormFactors preserves Desktop -> Mobile /storage?tab=protection natively and maps cross-platform routes',
      () {
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/storage?tab=protection&section=replication&task=t1'),
            UiFormFactor.mobile,
          ),
          isNull,
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/device/protection?section=replication&task=t1'),
            UiFormFactor.desktop,
          ),
          equals('/storage?tab=protection&section=replication&task=t1'),
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/device/ops/network'),
            UiFormFactor.desktop,
          ),
          equals('/system?tab=network'),
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/device/config-vault'),
            UiFormFactor.desktop,
          ),
          equals('/system?tab=audit'),
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/device'),
            UiFormFactor.desktop,
          ),
          equals('/settings'),
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/settings'),
            UiFormFactor.mobile,
          ),
          equals('/device'),
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/system?tab=audit'),
            UiFormFactor.mobile,
          ),
          equals('/device/config-vault'),
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/system?tab=network'),
            UiFormFactor.mobile,
          ),
          equals('/device/ops/network'),
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/virtualization'),
            UiFormFactor.mobile,
          ),
          equals('/apps?tab=vms'),
        );
        expect(
          mapLocationAcrossFormFactors(
            Uri.parse('/apps?tab=vms'),
            UiFormFactor.desktop,
          ),
          equals('/virtualization'),
        );
      },
    );

    testWidgets(
      'Real cross-900dp didChangeMetrics() (NO formFactorOverride) keeps active Dry-Run dialog alive, clears _inFlight on cancel, and allows re-trigger',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: InMemorySecureVaultService(),
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        final demoBtn = find.byKey(const Key('welcome_branch_try_demo'));
        await _pumpUntilFound(tester, demoBtn);
        await tester.tap(demoBtn);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('global_alerts_drawer_btn')),
          maxTries: 100,
        );

        final ctx =
            tester.element(find.byKey(const Key('global_alerts_drawer_btn')));
        final runner = PoolDeckActionRunner.of(ctx);
        const plan = ExecutionPlan(
          titleMessage: LocalizedMessage.literal('Resize Test Action'),
          summaryMessage: LocalizedMessage.literal('Verify cross-900dp modal'),
          steps: [
            ExecutionStep(
              plainTitleMessage: LocalizedMessage.literal('Update config'),
              rpcMethod: 'system.general.update',
              rpcParamsPreview: [{}],
            ),
          ],
        );

        var executedCount = 0;
        final firstRun = runner.runAction(
          ctx,
          plan: plan,
          dedupeKey: 'resize-dry-run',
          allowInReadOnly: true,
          action: () async => executedCount++,
        );
        await _pumpUntilFound(tester, find.text('Resize Test Action'));
        expect(runner.inFlightKeys, contains('resize-dry-run'));

        // Resize Desktop (1100) -> Mobile (700) -> Desktop (1100) while Dry-Run is open!
        tester.view.physicalSize = const Size(700, 800);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.text('Resize Test Action'), findsOneWidget);
        expect(find.byKey(const Key('mobile_server_switcher_btn')), findsOneWidget);

        // UX-04: verify mobile_server_switcher_btn touch target height >= 44dp!
        final switcherSize =
            tester.getSize(find.byKey(const Key('mobile_server_switcher_btn')));
        expect(switcherSize.height, greaterThanOrEqualTo(44.0));

        tester.view.physicalSize = const Size(1100, 800);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.text('Resize Test Action'), findsOneWidget);

        // Cancel the dialog -> _inFlight MUST clear to 0!
        final cancelBtn = find.text(AppLocalizationsEn().tofuCancel);
        expect(cancelBtn, findsOneWidget);
        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();

        expect(await firstRun, isFalse);
        expect(runner.inFlightKeys, isEmpty);
        expect(executedCount, equals(0));

        // Second trigger of the exact same dedupeKey succeeds cleanly!
        final ctx2 =
            tester.element(find.byKey(const Key('global_alerts_drawer_btn')));
        final secondRun = runner.runAction(
          ctx2,
          plan: plan,
          dedupeKey: 'resize-dry-run',
          allowInReadOnly: true,
          action: () async => executedCount++,
        );
        await _pumpUntilFound(tester, find.text('Resize Test Action'));
        final confirmBtn = find.byKey(const Key('dry_run_confirm_btn'));
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();

        expect(await secondRun, isTrue);
        expect(executedCount, equals(1));
        expect(runner.inFlightKeys, isEmpty);

        await _teardownApp(tester);
      },
    );

    testWidgets(
      'Real cross-900dp didChangeMetrics() clears context.push(/device/ops/network) mobile scaffold ghost when widened to Desktop',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          PoolDeckApp(
            vaultServiceOverride: InMemorySecureVaultService(),
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );

        final demoBtn = find.byKey(const Key('welcome_branch_try_demo'));
        await _pumpUntilFound(tester, demoBtn);
        await tester.tap(demoBtn);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('mobile_server_switcher_btn')),
          maxTries: 100,
        );

        // Imperatively push `/device/ops/network` onto rootNavigatorKey (exact production behavior).
        final mobCtx =
            tester.element(find.byKey(const Key('mobile_server_switcher_btn')));
        unawaited(GoRouter.of(mobCtx).push('/device/ops/network'));
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('mobile_ops_network_back_btn')),
          maxTries: 80,
        );
        expect(
          find.byKey(const Key('mobile_ops_network_back_btn')),
          findsOneWidget,
        );

        // Widen viewport to Desktop (1100x800) -> MUST clear pushed mobile AppBar ghost!
        tester.view.physicalSize = const Size(1100, 800);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('desktop_sidebar')),
          maxTries: 80,
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(
          find.byKey(const Key('mobile_ops_network_back_btn')),
          findsNothing,
        );
        expect(find.byKey(const Key('desktop_sidebar')), findsOneWidget);

        // Shrink back from Desktop `/system?tab=network` -> Mobile must NOT crash NavigationBar!
        tester.view.physicalSize = const Size(390, 844);
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('mobile_ops_network_back_btn')),
          maxTries: 80,
        );
        expect(
          find.byKey(const Key('mobile_ops_network_back_btn')),
          findsOneWidget,
        );

        await _teardownApp(tester);
      },
    );

    testWidgets(
      'PoolDeckActionRunner _DialogLifecycleGuard releases _inFlight on abnormal Navigator unmount and never truncates normal Navigator.pop(true)',
      (tester) async {
        final runner = PoolDeckActionRunner();
        final showHost = ValueNotifier<bool>(true);
        addTearDown(showHost.dispose);

        const plan = ExecutionPlan(
          titleMessage: LocalizedMessage.literal('Guard Plan'),
          summaryMessage: LocalizedMessage.literal('Guard Summary'),
          steps: [
            ExecutionStep(
              plainTitleMessage: LocalizedMessage.literal('Write step'),
              rpcMethod: 'system.general.update',
              rpcParamsPreview: [{}],
            ),
          ],
        );

        late BuildContext capturedCtx;
        await tester.pumpWidget(
          ValueListenableBuilder<bool>(
            valueListenable: showHost,
            builder: (_, visible, _) {
              if (!visible) return const SizedBox.shrink();
              return MaterialApp(
                locale: const Locale('en'),
                theme: PoolDeckTheme.light(),
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(
                  body: Builder(
                    builder: (ctx) {
                      capturedCtx = ctx;
                      return const Text('Host');
                    },
                  ),
                ),
              );
            },
          ),
        );

        // 1. Abnormal Navigator teardown while Dry-Run dialog is open.
        final abortedFuture = runner.runAction(
          capturedCtx,
          plan: plan,
          dedupeKey: 'abnormal-teardown',
          allowInReadOnly: true,
          action: () async {},
        );
        await tester.pumpAndSettle();
        expect(runner.inFlightKeys, contains('abnormal-teardown'));

        showHost.value = false;
        await tester.pumpAndSettle();

        expect(await abortedFuture, isFalse);
        expect(runner.inFlightKeys, isEmpty);

        // 2. Remount host and confirm normally -> Navigator.pop(true) MUST NOT be truncated!
        showHost.value = true;
        await tester.pumpAndSettle();

        var ran = false;
        final confirmedFuture = runner.runAction(
          capturedCtx,
          plan: plan,
          dedupeKey: 'abnormal-teardown',
          allowInReadOnly: true,
          action: () async => ran = true,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
        await tester.pumpAndSettle();

        expect(await confirmedFuture, isTrue);
        expect(ran, isTrue);
        expect(runner.inFlightKeys, isEmpty);
      },
    );
  });

  group('SEC-01, ARCH-09 & UX-05: Lock surface diagnostics, biometric failure reasons, and SystemUiOverlayStyle', () {
    testWidgets(
      'Vault-unavailable lock surface preserves BIO-01 isolation and renders appKeychainDiagnosticHint without Demo bypass',
      (tester) async {
        final vault = _VaultUnavailableBiometricVault();
        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.mobile,
            vaultServiceOverride: vault,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('app_biometric_lock_overlay')),
        );

        expect(
          find.byKey(const Key('app_keychain_diagnostic_hint')),
          findsOneWidget,
        );
        expect(
          find.text(AppLocalizationsEn().appKeychainDiagnosticHint),
          findsOneWidget,
        );
        expect(
          find.text(AppLocalizationsEn().appRetryKeychain),
          findsOneWidget,
        );
        // BIO-01: NO Demo bypass and NO router/onboarding mounted.
        expect(find.byKey(const Key('welcome_branch_try_demo')), findsNothing);
        expect(find.byKey(const Key('mobile_server_switcher_btn')), findsNothing);

        await _teardownApp(tester);
      },
    );

    testWidgets(
      'Lock surface displays localized BiometricAuthFailureReason messages via authenticateBiometricDetailed',
      (tester) async {
        final l10n = AppLocalizationsEn();
        final cases = <(BiometricAuthFailureReason, String)>[
          (BiometricAuthFailureReason.canceled, l10n.bioErrCanceled),
          (BiometricAuthFailureReason.notEnrolled, l10n.bioErrNotEnrolled),
          (BiometricAuthFailureReason.lockedOut, l10n.bioErrLockedOut),
          (BiometricAuthFailureReason.unavailable, l10n.bioErrUnavailable),
        ];

        final vault = InMemorySecureVaultService()..biometricAuthResult = false;
        await vault.setBiometricLockEnabled(true);

        await tester.pumpWidget(
          PoolDeckApp(
            formFactorOverride: UiFormFactor.mobile,
            vaultServiceOverride: vault,
            prefsStoreOverride: InMemoryUiPreferencesStore(),
            configVaultServiceOverride: InMemoryConfigVaultService(),
            discoveryServiceOverride: _IdleDiscovery(),
            initialLocale: const Locale('en'),
          ),
        );
        await _pumpUntilFound(
          tester,
          find.byKey(const Key('app_biometric_unlock_btn')),
        );

        for (final (reason, expectedText) in cases) {
          vault.biometricFailureReason = reason;
          await tester.tap(find.byKey(const Key('app_biometric_unlock_btn')));
          await tester.pumpAndSettle();
          expect(find.text(expectedText), findsOneWidget);
        }

        await _teardownApp(tester);
      },
    );

    testWidgets(
      'UX-05: PoolDeckApp syncs AnnotatedRegion<SystemUiOverlayStyle> with Light and Dark ThemeMode',
      (tester) async {
        for (final (mode, expectedIconBrightness) in const [
          (ThemeMode.light, Brightness.dark),
          (ThemeMode.dark, Brightness.light),
        ]) {
          await tester.pumpWidget(
            PoolDeckApp(
              formFactorOverride: UiFormFactor.mobile,
              vaultServiceOverride: InMemorySecureVaultService(),
              prefsStoreOverride: InMemoryUiPreferencesStore(),
              configVaultServiceOverride: InMemoryConfigVaultService(),
              discoveryServiceOverride: _IdleDiscovery(),
              initialLocale: const Locale('en'),
              initialThemeMode: mode,
            ),
          );
          await _pumpUntilFound(
            tester,
            find.byKey(const Key('welcome_branch_try_demo')),
          );

          final regions = tester
              .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
                find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
              )
              .where((r) =>
                  r.value.systemNavigationBarColor == Colors.transparent &&
                  r.value.statusBarIconBrightness == expectedIconBrightness &&
                  r.value.systemNavigationBarIconBrightness ==
                      expectedIconBrightness);
          expect(regions, isNotEmpty);

          await _teardownApp(tester);
        }
      },
    );
  });

  group('ARCH-04 & ARCH-08: ContainerLiveLogsSheet & JobProgressDialog', () {
    testWidgets(
      'ContainerLiveLogsSheet formats stream error via formatUserError, shows disconnected banner onDone/onError, and reconnects on tap',
      (tester) async {
        final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
        final rpc = TrueNasRpcClient();
        final vault = InMemorySecureVaultService();
        final bundle = TestRepositoryBundle(
          rpcClient: rpc,
          vaultService: vault,
          configVaultService: InMemoryConfigVaultService(),
        );
        final connVm = ConnectionViewModel(
          repository: bundle.session,
          vaultService: vault,
          discoveryService: _IdleDiscovery(),
        );
        await tester.runAsync(() async {
          await bundle.session.connect(
            profile: const NasServerProfile(
              id: 'logs-demo',
              name: 'Demo',
              lanHost: 'demo.pooldeck.local',
              lanPort: 443,
              useTls: false,
              isDemo: true,
            ),
            username: demo.server.validUsername,
            password: demo.server.validPassword,
            customTransport: InMemoryDemoRpcTransport(demo.server),
          );
        });

        final ctrl1 = StreamController<ContainerLogLineDto>();
        final ctrl2 = StreamController<ContainerLogLineDto>();
        final stubAppsRepo = _StubLiveLogsAppsRepo(
          sessionRepository: bundle.session,
          storageRepository: bundle.storage,
          containers: const [
            ContainerInfoDto(
              id: 'abc123456789',
              serviceName: 'web',
              state: 'RUNNING',
            ),
          ],
          streamFactory: (attempt) => attempt == 1 ? ctrl1.stream : ctrl2.stream,
        );
        final dashVm = DashboardViewModel(
          sessionRepository: bundle.session,
          storageRepository: bundle.storage,
          appsRepository: stubAppsRepo,
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<ConnectionViewModel>.value(value: connVm),
              ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
            ],
            child: MaterialApp(
              locale: const Locale('en'),
              theme: PoolDeckTheme.light(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: ContainerLiveLogsSheet(appName: 'immich'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(stubAppsRepo.subscribeAttempts, equals(1));

        // Emit error & close stream -> banner + clean formatUserError (no `_ZX:` prefix).
        ctrl1.addError(const _FakeObfuscatedError('Container log stream ended'));
        await ctrl1.close();
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('live_logs_disconnected_banner')),
          findsOneWidget,
        );
        expect(
          find.text(AppLocalizationsEn().appLogsStreamDisconnected),
          findsOneWidget,
        );
        expect(find.text('Container log stream ended'), findsOneWidget);
        expect(find.textContaining('_ZX'), findsNothing);

        // Tap Reconnect -> triggers attempt #2 and hides disconnected banner!
        await tester.tap(find.byKey(const Key('live_logs_reconnect_btn')));
        await tester.pumpAndSettle();
        expect(stubAppsRepo.subscribeAttempts, equals(2));
        expect(
          find.byKey(const Key('live_logs_disconnected_banner')),
          findsNothing,
        );

        ctrl2.add(const ContainerLogLineDto(data: 'live-log-line-after-reconnect'));
        await tester.pumpAndSettle();
        expect(find.text('live-log-line-after-reconnect'), findsOneWidget);

        await _teardownApp(tester);
        await tester.runAsync(() async {
          await ctrl2.close();
          dashVm.dispose();
          connVm.dispose();
          await rpc.dispose();
          await demo.server.stop();
        });
      },
    );

    testWidgets(
      'JobProgressDialog renders formatUserError cleanly without obfuscated class prefixes',
      (tester) async {
        final streamCtrl = StreamController<TrueNasJobProgress>();

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            theme: PoolDeckTheme.light(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: JobProgressDialog(
                title: 'Pool Scrub',
                startJob: () => streamCtrl.stream,
              ),
            ),
          ),
        );
        await tester.pump();

        streamCtrl.addError(
          const _FakeObfuscatedError('Disk I/O stalled during scrub'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Disk I/O stalled during scrub'), findsOneWidget);
        expect(find.textContaining('_ZX'), findsNothing);

        await streamCtrl.close();
      },
    );
  });
}
