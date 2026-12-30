import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client_jobs.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

import '../fakes/strict_demo_server.dart';
import '../fakes/test_repository_bundle.dart';

Widget _wrapTestApp({
  required Widget home,
  Locale locale = const Locale('en'),
  ThemeData? theme,
  PoolDeckActionRunner? runner,
  AppPreferencesViewModel? prefs,
  DashboardViewModel? dashVm,
}) {
  Widget app = MaterialApp(
    locale: locale,
    theme: theme ?? PoolDeckTheme.light(),
    darkTheme: PoolDeckTheme.dark(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
  final providers = [
    if (runner != null) Provider<PoolDeckActionRunner>.value(value: runner),
    if (prefs != null)
      ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefs),
    if (dashVm != null)
      ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
  ];
  if (providers.isNotEmpty) {
    app = MultiProvider(providers: providers, child: app);
  }
  return app;
}

const _samplePlan = ExecutionPlan(
  titleMessage: LocalizedMessage.literal('Deploy Test Workflow'),
  summaryMessage: LocalizedMessage.literal('Runs a test background workflow.'),
  steps: [
    ExecutionStep(
      plainTitleMessage: LocalizedMessage.literal('Step 1'),
      rpcMethod: 'app.create',
      rpcParamsPreview: ['demo'],
      isJob: true,
    ),
  ],
);

class _RealLoopbackHttpOverrides extends HttpOverrides {}

void main() {
  setUpAll(() {
    HttpOverrides.global = _RealLoopbackHttpOverrides();
  });
  group('1. TrueNasRpcJobTracker — transient eviction, removed frames, subscribe order & update.run', () {
    test('ignores msg: removed and missing-state frames and awaits subscribe before resolveJobId', () async {
      final eventsCtrl = StreamController<Map<String, dynamic>>.broadcast();
      final stateCtrl = StreamController<RpcConnectionState>.broadcast();
      addTearDown(() async {
        await eventsCtrl.close();
        await stateCtrl.close();
      });

      final callOrder = <String>[];
      final subscribeCompleter = Completer<void>();

      final tracker = TrueNasRpcJobTracker(
        assertMethodAllowed: (_, _) {},
        isConnected: () => true,
        stateStream: () => stateCtrl.stream,
        subscribe: (_) => eventsCtrl.stream,
        ensureSubscribed: (eventName) {
          callOrder.add('subscribe:$eventName');
          return subscribeCompleter.future;
        },
        call: (method, [params = const []]) async {
          callOrder.add('call:$method');
          if (method == 'pool.create') return 101;
          if (method == 'core.get_jobs') {
            return [
              {
                'id': 101,
                'method': 'pool.create',
                'state': 'RUNNING',
                'progress': {'percent': 25, 'description': 'Creating vdevs'},
              },
            ];
          }
          return null;
        },
      );

      final received = <TrueNasJobProgress>[];
      final done = Completer<void>();
      final sub = tracker
          .callJob('pool.create', const [], const Duration(milliseconds: 200))
          .listen(
            received.add,
            onDone: () {
              if (!done.isCompleted) done.complete();
            },
          );
      addTearDown(sub.cancel);

      // Give microtasks time; pool.create must NOT fire before subscribeCompleter finishes.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(callOrder, ['subscribe:core.get_jobs']);

      subscribeCompleter.complete();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(callOrder.take(2).toList(), [
        'subscribe:core.get_jobs',
        'call:pool.create',
      ]);

      // Send bogus `msg: removed`, wrapper without `fields`, and frame lacking `state`.
      eventsCtrl.add({'msg': 'removed', 'collection': 'core.get_jobs', 'id': 101});
      eventsCtrl.add({'msg': 'changed', 'collection': 'core.get_jobs', 'id': 101});
      eventsCtrl.add({
        'msg': 'changed',
        'collection': 'core.get_jobs',
        'id': 101,
        'fields': {'id': 101, 'method': 'pool.create'},
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // None of the bogus frames may be coerced to RUNNING • 0%.
      expect(received, isNotEmpty);
      expect(received.every((p) => p.percent == 25), isTrue);

      // Now send genuine terminal SUCCESS.
      eventsCtrl.add({
        'msg': 'changed',
        'collection': 'core.get_jobs',
        'id': 101,
        'fields': {
          'id': 101,
          'method': 'pool.create',
          'state': 'SUCCESS',
          'progress': {'percent': 100, 'description': 'Done'},
        },
      });
      await done.future.timeout(const Duration(seconds: 2));
      expect(received.last.isSuccess, isTrue);
      expect(received.last.percent, 100);
    });

    test('transient job returning [] 3 consecutive times terminates cleanly in neutral DETACHED state (NEVER SUCCESS, NEVER hang)', () async {
      final eventsCtrl = StreamController<Map<String, dynamic>>.broadcast();
      final stateCtrl = StreamController<RpcConnectionState>.broadcast();
      addTearDown(() async {
        await eventsCtrl.close();
        await stateCtrl.close();
      });

      var pollCount = 0;
      final tracker = TrueNasRpcJobTracker(
        assertMethodAllowed: (_, _) {},
        isConnected: () => true,
        stateStream: () => stateCtrl.stream,
        subscribe: (_) => eventsCtrl.stream,
        call: (method, [params = const []]) async {
          if (method == 'pool.scrub') return 195;
          if (method == 'core.get_jobs') {
            pollCount++;
            if (pollCount == 1) {
              // Matches live TrueNAS 27.0 capture: first poll hits transient job while RUNNING 0%.
              return [
                {
                  'id': 195,
                  'method': 'pool.scrub',
                  'state': 'RUNNING',
                  'progress': {'percent': 0, 'description': ''},
                },
              ];
            }
            // Subsequent polls return [] after TrueNAS job.py:662-664 evicts transient job in finally:.
            return const <dynamic>[];
          }
          return null;
        },
      );

      final events = await tracker
          .callJob(
            'pool.scrub',
            const [1, 'START'],
            const Duration(milliseconds: 25),
          )
          .toList()
          .timeout(const Duration(seconds: 3));

      // 1st poll hit RUNNING 0%; polls 2, 3, 4 returned [] -> 3 consecutive misses -> honest DETACHED!
      expect(pollCount, 4);
      expect(events.length, 2);
      expect(events.first.state, 'RUNNING');
      expect(events.last.state, TrueNasJobProgress.detachedState);
      expect(events.last.isEvictedOrDetached, isTrue);
      expect(events.last.isTerminal, isTrue);
      expect(events.last.isSuccess, isFalse);
      expect(events.last.isFailed, isFalse);
    });

    test('single-flight table deduplicates concurrent update.run jobs', () async {
      final eventsCtrl = StreamController<Map<String, dynamic>>.broadcast();
      final stateCtrl = StreamController<RpcConnectionState>.broadcast();
      addTearDown(() async {
        await eventsCtrl.close();
        await stateCtrl.close();
      });

      final blockJob = Completer<int>();
      final tracker = TrueNasRpcJobTracker(
        assertMethodAllowed: (_, _) {},
        isConnected: () => true,
        stateStream: () => stateCtrl.stream,
        subscribe: (_) => eventsCtrl.stream,
        call: (method, [params = const []]) async {
          if (method == 'update.run') return blockJob.future;
          return const <dynamic>[];
        },
      );

      final sub1 = tracker
          .callJob('update.run', const [
            {'reboot': false},
          ])
          .listen((_) {}, onError: (_) {});
      addTearDown(sub1.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      await expectLater(
        tracker
            .callJob('update.run', const [
              {'reboot': false},
            ])
            .toList(),
        throwsA(
          isA<TrueNasConnectionException>().having(
            (e) => e.message,
            'message',
            contains('update.run'),
          ),
        ),
      );
      blockJob.complete(500);
    });
  });

  group('2. JobProgressDialog — indeterminate 0%, Run in Background, 8s fallback, PopScope & error display', () {
    testWidgets('shows indeterminate bar at 0%, unlocks Run in Background on job arrival, and PopScope returns backgrounded', (tester) async {
      final ctrl = StreamController<TrueNasJobProgress>();
      addTearDown(() async {
        if (!ctrl.isClosed) await ctrl.close();
      });
      JobDialogOutcome? popped;

      await tester.pumpWidget(
        _wrapTestApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('open_dlg'),
                onPressed: () async {
                  popped = await showDialog<JobDialogOutcome>(
                    context: ctx,
                    barrierDismissible: false,
                    builder: (_) => JobProgressDialog(
                      title: 'Scrub Tank',
                      startJob: () => ctrl.stream,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_dlg')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Before job frame & before 8s timeout: no Run in Background button, Back blocked.
      expect(
        find.byKey(const Key('job_progress_run_in_background_btn')),
        findsNothing,
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(JobProgressDialog), findsOneWidget);

      // Emit RUNNING • 0%: MUST stay indeterminate (value == null), NOT frozen 0.0!
      ctrl.add(
        const TrueNasJobProgress(
          jobId: 195,
          method: 'pool.scrub',
          state: 'RUNNING',
          percent: 0,
          description: '',
        ),
      );
      await tester.pump();

      final barAtZero = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(barAtZero.value, isNull);
      expect(
        find.byKey(const Key('job_progress_run_in_background_btn')),
        findsOneWidget,
      );

      // System Back / Esc pops with JobDialogOutcome.backgrounded!
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(popped, JobDialogOutcome.backgrounded);
    });

    testWidgets('unlocks Run in Background after 8s fallback timeout when job == null', (tester) async {
      final ctrl = StreamController<TrueNasJobProgress>();
      addTearDown(() async {
        if (!ctrl.isClosed) await ctrl.close();
      });
      JobDialogOutcome? popped;

      await tester.pumpWidget(
        _wrapTestApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('open_timeout_dlg'),
                onPressed: () async {
                  popped = await showDialog<JobDialogOutcome>(
                    context: ctx,
                    barrierDismissible: false,
                    builder: (_) => JobProgressDialog(
                      title: 'Slow Middleware Job',
                      startJob: () => ctrl.stream,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_timeout_dlg')));
      await tester.pump();
      expect(
        find.byKey(const Key('job_progress_run_in_background_btn')),
        findsNothing,
      );

      await tester.pump(const Duration(seconds: 8));
      expect(
        find.byKey(const Key('job_progress_run_in_background_btn')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('job_progress_run_in_background_btn')));
      await tester.pumpAndSettle();
      expect(popped, JobDialogOutcome.backgrounded);
    });

    testWidgets('FAILED job renders job.error selectable box, copy button, and View Background Jobs; DETACHED renders neutral notice', (tester) async {
      final failCtrl = StreamController<TrueNasJobProgress>();
      addTearDown(() async {
        if (!failCtrl.isClosed) await failCtrl.close();
      });
      JobDialogOutcome? failOutcome;

      await tester.pumpWidget(
        _wrapTestApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('open_fail'),
                onPressed: () async {
                  failOutcome = await showDialog<JobDialogOutcome>(
                    context: ctx,
                    barrierDismissible: false,
                    builder: (_) => JobProgressDialog(
                      title: 'Install FileBrowser',
                      startJob: () => failCtrl.stream,
                    ),
                  );
                },
                child: const Text('Open Fail'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_fail')));
      await tester.pump();

      failCtrl.add(
        const TrueNasJobProgress(
          jobId: 142,
          method: 'app.create',
          state: 'FAILED',
          percent: 0,
          description: '',
          error: '[EINVAL] storage.additional_storage: List should have at least 1 item',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('job_progress_error_box')), findsOneWidget);
      expect(
        find.textContaining('storage.additional_storage: List should have at least 1 item'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('job_progress_copy_error_btn')), findsOneWidget);
      expect(find.byKey(const Key('job_progress_view_jobs_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('job_progress_ok_btn')));
      await tester.pumpAndSettle();
      expect(failOutcome, JobDialogOutcome.completedFailure);

      // Now verify neutral DETACHED state
      final detachedCtrl = StreamController<TrueNasJobProgress>();
      addTearDown(() async {
        if (!detachedCtrl.isClosed) await detachedCtrl.close();
      });
      JobDialogOutcome? detachedOutcome;

      await tester.pumpWidget(
        _wrapTestApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('open_detached'),
                onPressed: () async {
                  detachedOutcome = await showDialog<JobDialogOutcome>(
                    context: ctx,
                    barrierDismissible: false,
                    builder: (_) => JobProgressDialog(
                      title: 'Transient Job',
                      startJob: () => detachedCtrl.stream,
                    ),
                  );
                },
                child: const Text('Open Detached'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_detached')));
      await tester.pump();
      detachedCtrl.add(
        const TrueNasJobProgress(
          jobId: 195,
          method: 'pool.scrub',
          state: TrueNasJobProgress.detachedState,
          percent: 0,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('job_progress_detached_box')), findsOneWidget);
      expect(find.byKey(const Key('job_progress_view_jobs_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('job_progress_ok_btn')));
      await tester.pumpAndSettle();
      expect(detachedOutcome, JobDialogOutcome.detachedUnknown);
    });
  });

  group('3. PoolDeckActionRunner — single vs detached multi-step backgrounding & session cancel', () {
    testWidgets('single @job cancels stream on backgrounding & releases _inFlight with 4s persist:false toast', (tester) async {
      final runner = PoolDeckActionRunner();
      var streamCancelled = false;
      final ctrl = StreamController<TrueNasJobProgress>(
        onCancel: () => streamCancelled = true,
      );
      addTearDown(() async {
        runner.dispose();
        if (!ctrl.isClosed) await ctrl.close();
      });

      bool? runResult;
      await tester.pumpWidget(
        _wrapTestApp(
          runner: runner,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('start_single_job'),
                onPressed: () async {
                  runResult = await PoolDeckActionRunner.of(ctx).runJob(
                    ctx,
                    plan: _samplePlan,
                    riskTier: OperationRiskTier.low,
                    startJob: () => ctrl.stream,
                  );
                },
                child: const Text('Start Single'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('start_single_job')));
      await tester.pump();
      ctrl.add(
        const TrueNasJobProgress(
          jobId: 88,
          method: 'disk.wipe',
          state: 'RUNNING',
          percent: 15,
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('job_progress_run_in_background_btn')));
      await tester.pumpAndSettle();

      expect(runResult, isFalse);
      expect(streamCancelled, isTrue);
      expect(runner.inFlightKeys, isEmpty);
      expect(runner.detachedJobCount, 0);

      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.persist, isFalse);
      expect(bar.duration, const Duration(seconds: 4));
      expect(bar.showCloseIcon, isTrue);
      expect(bar.action, isNotNull);
    });

    testWidgets('detachStreamOnBackground keeps multi-step async* alive, finishes post-steps, and notifies; cancelAllDetachedJobs aborts immediately', (tester) async {
      final runner = PoolDeckActionRunner();
      addTearDown(runner.dispose);

      // Part A: Detached multi-step workflow finishes cleanly in background
      final step2Gate = Completer<void>();
      var postSuccessHookRan = false;
      Stream<TrueNasJobProgress> multiStepWorkflow() async* {
        yield const TrueNasJobProgress(
          jobId: 1,
          method: 'app.create',
          state: 'RUNNING',
          percent: 25,
          description: 'Granting ACL',
        );
        await step2Gate.future;
        postSuccessHookRan = true;
        yield const TrueNasJobProgress(
          jobId: 2,
          method: 'app.create',
          state: 'SUCCESS',
          percent: 100,
          description: 'Deployed',
        );
      }

      await tester.pumpWidget(
        _wrapTestApp(
          runner: runner,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('start_multi'),
                onPressed: () {
                  unawaited(
                    PoolDeckActionRunner.of(ctx).runJob(
                      ctx,
                      plan: _samplePlan,
                      riskTier: OperationRiskTier.low,
                      detachStreamOnBackground: true,
                      successMessage: 'Syncthing deployed cleanly',
                      startJob: multiStepWorkflow,
                    ),
                  );
                },
                child: const Text('Start Multi'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('start_multi')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byKey(const Key('job_progress_run_in_background_btn')));
      await tester.pumpAndSettle();

      // Still active in detached tracker & holding _inFlight dedupe lock!
      expect(runner.detachedJobCount, 1);
      expect(runner.inFlightKeys, isNotEmpty);
      expect(postSuccessHookRan, isFalse);

      // Complete Step 2 in background -> postSuccessHook runs, tracker cleans up, completion toast replaces running toast!
      step2Gate.complete();
      await tester.pumpAndSettle();

      expect(postSuccessHookRan, isTrue);
      expect(runner.detachedJobCount, 0);
      expect(runner.inFlightKeys, isEmpty);
      expect(find.text('Syncthing deployed cleanly'), findsOneWidget);

      // Part B: cancelAllDetachedJobs() immediately cancels active detached stream & suppresses late toast
      var abortedOnDisconnect = false;
      final hangCtrl = StreamController<TrueNasJobProgress>(
        onCancel: () => abortedOnDisconnect = true,
      );
      addTearDown(() async {
        if (!hangCtrl.isClosed) await hangCtrl.close();
      });

      await tester.pumpWidget(
        _wrapTestApp(
          runner: runner,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('start_cancelable'),
                onPressed: () {
                  unawaited(
                    PoolDeckActionRunner.of(ctx).runJob(
                      ctx,
                      plan: _samplePlan,
                      riskTier: OperationRiskTier.low,
                      detachStreamOnBackground: true,
                      successMessage: 'Should never show after disconnect',
                      startJob: () => hangCtrl.stream,
                    ),
                  );
                },
                child: const Text('Start Cancelable'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('start_cancelable')));
      await tester.pump();
      hangCtrl.add(
        const TrueNasJobProgress(
          jobId: 9,
          method: 'app.create',
          state: 'RUNNING',
          percent: 10,
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('job_progress_run_in_background_btn')));
      await tester.pumpAndSettle();
      expect(runner.detachedJobCount, 1);

      // Simulate disconnect / server-switch / entering read-only mode
      runner.cancelAllDetachedJobs();
      await tester.pumpAndSettle();

      expect(abortedOnDisconnect, isTrue);
      expect(runner.detachedJobCount, 0);
      expect(runner.inFlightKeys, isEmpty);
      expect(find.text('Should never show after disconnect'), findsNothing);
    });
  });

  group('4. SnackBar persist:false, rootNav [View RPC], Simple Mode gating, responsive width & Theme', () {
    testWidgets('[View RPC] works after closing caller sheet via rootNav, is hidden in Simple Mode, and 360px phone has zero width assertion crash', (tester) async {
      // Test at narrow 360px mobile width first!
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final simplePrefs = AppPreferencesViewModel(
        vaultService: InMemorySecureVaultService(),
        initialWorkspaceMode: WorkspaceMode.simple,
      );
      addTearDown(simplePrefs.dispose);

      // 1. Simple Mode: [View RPC] MUST be hidden, width MUST be null on 360px phone
      await tester.pumpWidget(
        _wrapTestApp(
          prefs: simplePrefs,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('l1_simple'),
                onPressed: () {
                  PoolDeckActionRunner.of(ctx).runAction(
                    ctx,
                    plan: _samplePlan,
                    riskTier: OperationRiskTier.low,
                    action: () async {},
                    successMessage: 'Snapshot created',
                  );
                },
                child: const Text('Run Simple'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('l1_simple')));
      await tester.pumpAndSettle();

      expect(find.text('Snapshot created'), findsOneWidget);
      expect(find.text('View RPC'), findsNothing);
      final mobileBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(mobileBar.persist, isFalse);
      expect(mobileBar.width, isNull);
      expect(tester.takeException(), isNull);

      // 2. Pro Mode on Desktop (>= 720px): width == 520.0, [View RPC] works even AFTER popping caller sheet!
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final proPrefs = AppPreferencesViewModel(
        vaultService: InMemorySecureVaultService(),
        initialWorkspaceMode: WorkspaceMode.pro,
      );
      addTearDown(proPrefs.dispose);

      await tester.pumpWidget(
        _wrapTestApp(
          prefs: proPrefs,
          theme: PoolDeckTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (rootCtx) => FilledButton(
                key: const Key('open_drawer_route'),
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: rootCtx,
                    builder: (sheetCtx) => FilledButton(
                      key: const Key('run_from_sheet_and_pop'),
                      onPressed: () async {
                        await PoolDeckActionRunner.of(sheetCtx).runAction(
                          sheetCtx,
                          plan: _samplePlan,
                          riskTier: OperationRiskTier.low,
                          action: () async {},
                          successMessage: 'Snapshot from sheet',
                        );
                        if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                      },
                      child: const Text('Take & Close'),
                    ),
                  );
                },
                child: const Text('Open Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_drawer_route')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('run_from_sheet_and_pop')));
      await tester.pumpAndSettle();

      // Sheet is closed, SnackBar is visible with width 520.0 & persist: false!
      expect(find.byKey(const Key('run_from_sheet_and_pop')), findsNothing);
      final desktopBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(desktopBar.persist, isFalse);
      expect(desktopBar.width, 520.0);
      expect(desktopBar.margin, isNull);
      expect(find.text('View RPC'), findsOneWidget);

      // Tapping [View RPC] after sheet closed STILL opens DryRunPreviewDialog via rootNav!
      await tester.tap(find.text('View RPC'));
      await tester.pumpAndSettle();
      expect(find.byType(DryRunPreviewDialog), findsOneWidget);
      expect(find.textContaining('app.create'), findsOneWidget);
    });

    test('Light & Dark themes configure high-contrast SnackBarThemeData without hardcoded width', () {
      final lightSnack = PoolDeckTheme.light().snackBarTheme;
      final darkSnack = PoolDeckTheme.dark().snackBarTheme;

      expect(lightSnack.behavior, SnackBarBehavior.floating);
      expect(lightSnack.showCloseIcon, isTrue);
      expect(lightSnack.width, isNull);
      expect(lightSnack.backgroundColor, const Color(0xFF1E293B));

      expect(darkSnack.behavior, SnackBarBehavior.floating);
      expect(darkSnack.showCloseIcon, isTrue);
      expect(darkSnack.width, isNull);
      expect(darkSnack.backgroundColor, const Color(0xFF1E293B));
      expect(darkSnack.contentTextStyle?.color, const Color(0xFFF8FAFC));
      expect(darkSnack.actionTextColor, const Color(0xFF38BDF8));
    });
  });

  group('5. pool.scrub non-blocking isBackgroundJob: true dispatch', () {
    testWidgets('scrubPoolOp uses isBackgroundJob:true and runPoolScrubFlow dispatches without blocking JobProgressDialog', (tester) async {
      final strict = createStrictDemoServer(versionString: 'TrueNAS-27.0.0');
      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final bundle = TestRepositoryBundle(rpcClient: rpc, vaultService: vault);
      final vm = DashboardViewModel(
        sessionRepository: bundle.session,
        storageRepository: bundle.storage,
        appsRepository: bundle.apps,
        snapshotRepository: bundle.snapshot,
        filesRepository: bundle.files,
      );
      await tester.runAsync(() async {
        await strict.server.start();
        await bundle.session.connect(
          profile: NasServerProfile(
            id: 'scrub-27',
            name: 'TrueNAS 27',
            lanHost: '127.0.0.1',
            lanPort: strict.server.port,
            useTls: false,
          ),
          apiKey: '1-demo-pooldeck-key',
        );
        await vm.refresh(forceRefresh: true);
      });
      final pool = vm.snapshot!.pools.first.dto;

      final op = vm.scrubPoolOp(pool);
      expect(op, isA<SingleRpcCommand<void>>());
      expect(op.isBackgroundJob, isTrue);
      expect(op.rpcMethod, 'pool.scrub');
      expect(op.rpcParams, [pool.id, 'START']);

      final runner = PoolDeckActionRunner();
      addTearDown(runner.dispose);

      await tester.pumpWidget(
        _wrapTestApp(
          runner: runner,
          dashVm: vm,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('trigger_scrub'),
                onPressed: () => runPoolScrubFlow(ctx, vm, pool, false),
                child: const Text('Scrub'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('trigger_scrub')));
      await tester.pumpAndSettle();

      // Dry-Run confirmation is preserved!
      expect(find.byType(DryRunPreviewDialog), findsOneWidget);
      await tester.tap(find.byKey(const Key('dry_run_confirm_btn')));
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byType(SnackBar).evaluate().isNotEmpty) break;
      }

      // MUST NOT lock in JobProgressDialog; instead shows floating non-sticky Toast with [View Background Jobs]!
      expect(find.byType(JobProgressDialog), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      final toast = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(toast.persist, isFalse);
      expect(toast.duration, const Duration(seconds: 4));
      expect(find.text('View Background Jobs'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        vm.dispose();
        await bundle.session.disconnect();
        await rpc.dispose();
        await strict.server.stop();
      });
    });
  });
}
