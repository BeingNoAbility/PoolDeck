import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/mdns_discovery_service.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/connection/connection_form_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/router/app_router.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/storage/scrutiny_fusion_widgets.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:provider/provider.dart';

import '../fakes/strict_demo_server.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _IdleDiscovery implements LanDiscoveryService {
  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 1),
  }) =>
      const Stream.empty();
}

Future<void> _pumpTicks(WidgetTester tester, {int ticks = 8}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('v1.7.0 UI Resilience, Dialog Lifecycle & 360x640x1.35x+Keyboard Matrix', () {
    testWidgets(
      '[V170-P0-02] JobProgressDialog invokes startJob EXACTLY ONCE across 5 Dark/Light theme rebuilds, blocks PopScope while active, and unblocks on premature ConnectionState.done',
      (tester) async {
        final themeMode = ValueNotifier<ThemeMode>(ThemeMode.light);
        addTearDown(themeMode.dispose);
        final jobCtrl = StreamController<TrueNasJobProgress>.broadcast();
        addTearDown(() async {
          if (!jobCtrl.isClosed) await jobCtrl.close();
        });
        var startJobInvocations = 0;

        await tester.pumpWidget(
          ValueListenableBuilder<ThemeMode>(
            valueListenable: themeMode,
            builder: (_, mode, _) => MaterialApp(
              theme: PoolDeckTheme.light(),
              darkTheme: PoolDeckTheme.dark(),
              themeMode: mode,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: FilledButton(
                      key: const Key('open_job_btn'),
                      onPressed: () {
                        showDialog<JobDialogOutcome>(
                          context: ctx,
                          barrierDismissible: false,
                          builder: (_) => JobProgressDialog(
                            title: 'Wipe Disk sdb',
                            startJob: () {
                              startJobInvocations++;
                              return jobCtrl.stream;
                            },
                          ),
                        );
                      },
                      child: const Text('Start'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_job_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(startJobInvocations, 1);

        // Before first job frame & before 8s fallback, system back stays blocked
        expect(
          find.byKey(const Key('job_progress_run_in_background_btn')),
          findsNothing,
        );
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(JobProgressDialog), findsOneWidget);

        // Emit progress and toggle Light <-> Dark 5 times while dialog is mounted
        jobCtrl.add(
          const TrueNasJobProgress(
            jobId: 42,
            method: 'disk.wipe',
            state: 'RUNNING',
            percent: 45,
            description: 'Zeroing sectors…',
          ),
        );
        await tester.pump();
        for (var i = 0; i < 5; i++) {
          themeMode.value = i.isEven ? ThemeMode.dark : ThemeMode.light;
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(
          startJobInvocations,
          1,
          reason: 'Theme rebuilds MUST NOT re-invoke startJob()!',
        );

        // Once job arrives, Run in Background button unlocks without blocking forever
        expect(
          find.byKey(const Key('job_progress_run_in_background_btn')),
          findsOneWidget,
        );

        // Premature stream close without terminal state MUST unblock dialog with OK
        unawaited(jobCtrl.close());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byKey(const Key('job_progress_ok_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('job_progress_ok_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(JobProgressDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '[V170-P0-06] showPoolDeckInputDialog disposes TextEditingController cleanly after exit animation with 0 use-after-dispose errors',
      (tester) async {
        final uiErrors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (d) => uiErrors.add(d.exceptionAsString());

        String? submitted;
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: PoolDeckTheme.light(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('zh'),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: FilledButton(
                      key: const Key('open_input_dialog_btn'),
                      onPressed: () async {
                        submitted = await showPoolDeckInputDialog(
                          context: ctx,
                          title: '添加备注',
                          labelText: '备注',
                          initialValue: '初始值',
                          confirmLabel: '保存',
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.byKey(const Key('open_input_dialog_btn')));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), '配置备份说明');
          await tester.tap(find.text('保存'));
          // Pump mid-exit animation frames explicitly to catch premature dispose!
          await tester.pump(const Duration(milliseconds: 50));
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(submitted, '配置备份说明');
        expect(uiErrors, isEmpty, reason: 'Dialog exit errors: $uiErrors');
      },
    );

    testWidgets(
      '[V170-P0-04 + V170-P0-07] Mobile root sub-routes mount anti-lockout GlobalShellBanners & AppCenterHub /apps -> /apps?tab=marketplace triggers 0 build errors',
      (tester) async {
        final strict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
        await tester.runAsync(strict.server.start);
        addTearDown(strict.server.stop);
        final tmpVault = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('pooldeck_ui_res_'),
        ))!;
        addTearDown(() async {
          if (await tmpVault.exists()) await tmpVault.delete(recursive: true);
        });

        final uiErrors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (d) => uiErrors.add(d.exceptionAsString());

        try {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            PoolDeckApp(
              formFactorOverride: UiFormFactor.mobile,
              vaultServiceOverride: InMemorySecureVaultService(),
              configVaultServiceOverride: LocalFileConfigVaultService(
                rootDirectory: tmpVault,
              ),
              discoveryServiceOverride: _IdleDiscovery(),
              initialLocale: const Locale('zh'),
            ),
          );
          await _pumpTicks(tester, ticks: 6);

          final ctx = tester.element(find.byType(Scaffold).first);
          ctx.read<AppPreferencesViewModel>()
            ..setProMode(true)
            ..setRefreshPreset(DashboardRefreshPreset.manual);
          final connVm = ctx.read<ConnectionViewModel>();
          await tester.runAsync(() async {
            await connVm.connectServer(
              profile: NasServerProfile(
                id: 'mobile-res-25',
                name: 'Mobile Res NAS',
                lanHost: '127.0.0.1',
                lanPort: strict.server.port,
                useTls: false,
              ),
              apiKey: '1-demo-pooldeck-key',
            );
          });
          await _pumpTicks(tester, ticks: 12);

          final router = GoRouter.of(tester.element(find.byType(Scaffold).first));

          // 1. [V170-P0-07] Deep-link /apps -> /apps?tab=marketplace (0 build-phase setState crash!)
          router.go('/apps');
          await _pumpTicks(tester, ticks: 8);
          router.go('/apps?tab=marketplace');
          await _pumpTicks(tester, ticks: 10);

          // 2. [V170-P0-04] Trigger network pending commit + verify anti-lockout banner on all 3 mobile root sub-routes
          final netVm = tester
              .element(find.byType(Scaffold).first)
              .read<NetworkAndAutomationViewModel>();
          await tester.runAsync(() async {
            await netVm.loadNetwork(force: true);
            await netVm.executeOperation(
              netVm.repository.commitNetworkChangesOp(checkinTimeoutSeconds: 60),
              reloadNetwork: true,
            );
          });
          await _pumpTicks(tester, ticks: 6);

          for (final route in const [
            '/device/ops/network',
            '/device/config-vault',
            '/device/protection',
          ]) {
            router.go(route);
            await _pumpTicks(tester, ticks: 14);
            expect(
              find.byKey(const Key('network_checkin_btn')).hitTestable(),
              findsOneWidget,
              reason: 'Anti-lockout Keep Changes button MUST be visible & hittable on $route!',
            );
            expect(
              find.byKey(const Key('network_rollback_now_btn')).hitTestable(),
              findsOneWidget,
              reason: 'Anti-lockout Rollback button MUST be visible & hittable on $route!',
            );
          }

          await tester.runAsync(connVm.disconnect);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 6));
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(uiErrors, isEmpty, reason: 'Mobile resilience UI errors: $uiErrors');
      },
    );

    testWidgets(
      '[V170-P1-14] 360x640 x 1.35x textScale + 260px soft keyboard renders core dialogs & routes with 0 RenderFlex overflows',
      (tester) async {
        final uiErrors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (d) => uiErrors.add(d.exceptionAsString());

        try {
          tester.view.physicalSize = const Size(360, 640);
          tester.view.devicePixelRatio = 1.0;
          tester.view.viewInsets = const FakeViewPadding(bottom: 260);
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
            tester.view.resetViewInsets();
          });

          final rpc = TrueNasRpcClient();
          addTearDown(rpc.dispose);
          final vault = InMemorySecureVaultService();
          final nasRepo = SessionRepository(
            rpcClient: rpc,
            vaultService: vault,
            endpointResolver: EndpointResolver(),
          );
          final connVm = ConnectionViewModel(
            repository: nasRepo,
            vaultService: vault,
            discoveryService: _IdleDiscovery(),
          );
          addTearDown(connVm.dispose);
          final scrutinyVm = ScrutinyViewModel(sessionRepository: nasRepo);
          addTearDown(scrutinyVm.dispose);

          Widget wrapDialogLauncher(Widget dialog) {
            return MultiProvider(
              providers: [
                ChangeNotifierProvider.value(value: connVm),
                ChangeNotifierProvider.value(value: scrutinyVm),
              ],
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 640),
                  viewInsets: EdgeInsets.only(bottom: 260),
                  textScaler: TextScaler.linear(1.35),
                ),
                child: MaterialApp(
                  theme: PoolDeckTheme.light(),
                  localizationsDelegates: const [
                    AppLocalizations.delegate,
                    ...GlobalMaterialLocalizations.delegates,
                  ],
                  supportedLocales: AppLocalizations.supportedLocales,
                  locale: const Locale('zh'),
                  home: Scaffold(
                    body: Builder(
                      builder: (ctx) => Center(
                        child: FilledButton(
                          key: const Key('launch_kbd_dialog_btn'),
                          onPressed: () => showDialog<void>(
                            context: ctx,
                            builder: (_) => dialog,
                          ),
                          child: const Text('Open'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          // 1. QuickPasswordReconnectDialog under 360x640 x 1.35x + 260px keyboard
          await tester.pumpWidget(
            wrapDialogLauncher(
              const QuickPasswordReconnectDialog(
                profile: NasServerProfile(
                  id: 'kbd-test',
                  name: 'Home-TrueNAS-Very-Long-Name-For-Overflow-Test',
                  lanHost: '10.0.0.10',
                  username: 'truenas_admin',
                ),
              ),
            ),
          );
          await tester.tap(find.byKey(const Key('launch_kbd_dialog_btn')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('quick_password_reconnect_dialog')),
            findsOneWidget,
          );
          // Dismiss dialog #1 cleanly before mounting dialog #2
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();

          // 2. ScrutinyEndpointConfigDialog under 360x640 x 1.35x + 260px keyboard
          await tester.pumpWidget(
            wrapDialogLauncher(const ScrutinyEndpointConfigDialog()),
          );
          await tester.tap(find.byKey(const Key('launch_kbd_dialog_btn')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('scrutiny_endpoint_config_dialog')),
            findsOneWidget,
          );
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          uiErrors,
          isEmpty,
          reason: '360x640 x 1.35x + 260px keyboard overflow errors: $uiErrors',
        );
      },
    );

    testWidgets(
      'TofuTrustDialog disables Trust for This Session Only when presented fingerprint is empty (no infinite reopen loop)',
      (tester) async {
        final emptyCert = TofuCertificateInfo(
          host: '10.0.0.10',
          port: 443,
          sha256Fingerprint: '',
          subject: '',
          issuer: '',
          startValidity: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          endValidity: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: PoolDeckTheme.light(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: TofuTrustDialog(
                certificate: emptyCert,
                isKeychainUnavailable: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final btn = tester.widget<OutlinedButton>(
          find.byKey(const Key('tofu_trust_session_only_btn')),
        );
        expect(
          btn.onPressed,
          isNull,
          reason: 'Cannot offer session-only pinning when server TLS probe returned empty fingerprint',
        );
        expect(find.text('—'), findsOneWidget);
      },
    );

    testWidgets(
      '[W2] PoolDeckActionRunner returns typed T, expands DryRun in Pro Mode, deduplicates per-instance, and blocks read-only pre-flight',
      (tester) async {
        final prefs = AppPreferencesViewModel(
          vaultService: InMemorySecureVaultService(),
          initialWorkspaceMode: WorkspaceMode.pro,
        );
        addTearDown(prefs.dispose);
        final runnerA = PoolDeckActionRunner();
        final runnerB = PoolDeckActionRunner();

        const samplePlan = ExecutionPlan(
          titleMessage: LocalizedMessage.literal('Create API Key'),
          summaryMessage: LocalizedMessage.literal('Issue a new device key'),
          steps: [
            ExecutionStep(
              plainTitleMessage: LocalizedMessage.literal('Create key'),
              rpcMethod: 'api_key.create',
              rpcParamsPreview: [
                {'name': 'test-key'},
              ],
            ),
          ],
        );

        String? typedResult;
        var invokeCount = 0;
        final gate = Completer<String>();

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<PoolDeckActionRunner>.value(value: runnerA),
              ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefs),
            ],
            child: MaterialApp(
              theme: PoolDeckTheme.light(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Column(
                    children: [
                      FilledButton(
                        key: const Key('run_typed_btn'),
                        onPressed: () async {
                          typedResult =
                              await PoolDeckActionRunner.of(ctx).run<String>(
                            ctx,
                            plan: samplePlan,
                            action: () async {
                              invokeCount++;
                              return gate.future;
                            },
                            successMessageBuilder: (v) => 'Issued $v',
                          );
                        },
                        child: const Text('Run'),
                      ),
                      FilledButton(
                        key: const Key('run_low_other_runner_btn'),
                        onPressed: () async {
                          await runnerB.run<String>(
                            ctx,
                            plan: samplePlan,
                            riskTier: OperationRiskTier.low,
                            action: () async => 'other-instance',
                          );
                        },
                        child: const Text('OtherRunner'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tap Run -> opens DryRunPreviewDialog with JSON expanded in Pro Mode
        await tester.tap(find.byKey(const Key('run_typed_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(DryRunPreviewDialog), findsOneWidget);
        expect(find.textContaining('api_key.create'), findsOneWidget);

        // 2. While runnerA is in-flight, a duplicate runnerA call is ignored,
        //    but runnerB (separate instance) is completely independent!
        expect(runnerA.inFlightKeys, isNotEmpty);
        expect(runnerB.inFlightKeys, isEmpty);

        // Confirm DryRun -> dialog closes & action starts awaiting gate
        await tester.tap(
          find.descendant(
            of: find.byType(DryRunPreviewDialog),
            matching: find.byType(FilledButton),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DryRunPreviewDialog), findsNothing);
        expect(invokeCount, 1);

        // Duplicate tap while still in-flight is deduplicated by runnerA
        await tester.tap(find.byKey(const Key('run_typed_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(DryRunPreviewDialog), findsNothing);
        expect(invokeCount, 1);

        // Complete typed future -> returns typed result and shows success SnackBar
        gate.complete('key-999');
        await tester.pumpAndSettle();
        expect(typedResult, 'key-999');
        expect(runnerA.inFlightKeys, isEmpty);
        expect(find.text('Issued key-999'), findsOneWidget);

        // 3. Pre-flight Read-Only session blocks BEFORE opening DryRunPreviewDialog
        final roStrict = createStrictDemoServer(versionString: 'TrueNAS-25.10.7');
        await tester.runAsync(roStrict.server.start);
        addTearDown(roStrict.server.stop);
        final roRpc = TrueNasRpcClient();
        addTearDown(roRpc.dispose);
        final roVault = InMemorySecureVaultService();
        final roRepo = SessionRepository(
          rpcClient: roRpc,
          vaultService: roVault,
          endpointResolver: EndpointResolver(),
        );
        final roConn = ConnectionViewModel(
          repository: roRepo,
          vaultService: roVault,
          discoveryService: _IdleDiscovery(),
        );
        addTearDown(roConn.dispose);
        await tester.runAsync(() async {
          await roConn.connectServer(
            profile: NasServerProfile(
              id: 'ro-runner-test',
              name: 'RO Runner',
              lanHost: '127.0.0.1',
              lanPort: roStrict.server.port,
              useTls: false,
            ),
            apiKey: '1-demo-pooldeck-key',
            readOnlyMode: true,
          );
        });
        addTearDown(roConn.disconnect);

        var roInvoked = false;
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<PoolDeckActionRunner>.value(value: PoolDeckActionRunner()),
              ChangeNotifierProvider<ConnectionViewModel>.value(value: roConn),
            ],
            child: MaterialApp(
              theme: PoolDeckTheme.light(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => FilledButton(
                    key: const Key('ro_blocked_btn'),
                    onPressed: () async {
                      await PoolDeckActionRunner.of(ctx).runAction(
                        ctx,
                        plan: samplePlan,
                        action: () async => roInvoked = true,
                      );
                    },
                    child: const Text('MutateRO'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ro_blocked_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(DryRunPreviewDialog), findsNothing);
        expect(roInvoked, isFalse);
        expect(find.byType(SnackBar), findsOneWidget);
      },
    );
  });
}
