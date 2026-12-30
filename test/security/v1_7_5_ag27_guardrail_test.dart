import 'package:flutter_test/flutter_test.dart';

import '../../tool/arch_guard/check_architecture.dart' as arch_guard;

void main() {
  group('AG-27 — SessionScopedLoader & initState Guardrail', () {
    test(
      'AG-27(a) bans all 13 SessionScopedViewModel domain loaders inside initState() including nested post-frame/microtask closures and tear-offs',
      () {
        final badDirect = arch_guard.checkLibSourceForTesting(
          path: 'lib/ui/ops/fake_bad_init_view.dart',
          content: '''
class _FakeBadState extends State<FakeBad> {
  @override
  void initState() {
    super.initState();
    vm.loadAll();
    vm.loadNfsAndBlock();
    vm.loadAccounts();
    vm.loadSmbStatus();
    vm.loadWebShare();
    vm.loadS3();
    vm.loadNetwork();
    vm.loadAutomation();
    vm.loadNotifications();
    vm.loadServices();
    vm.loadSecurity();
    vm.loadGeneralAndKeys();
    vm.loadDeepAuditContext();
  }
}
''',
        );
        expect(
          badDirect.where((v) => v.ruleId == 'AG-27').length,
          13,
          reason: 'All 13 domain loader calls in initState() must be caught',
        );

        final badClosures = arch_guard.checkLibSourceForTesting(
          path: 'lib/ui/sharing/fake_bad_closure_view.dart',
          content: '''
class _FakeClosureState extends State<FakeClosure> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<SharingAndPoolViewModel>().loadWebShare();
    });
    Future.microtask(() => context.read<SystemOpsViewModel>().loadServices());
    scheduleMicrotask(vm.loadSecurity);
  }
}
''',
        );
        expect(
          badClosures.where((v) => v.ruleId == 'AG-27').length,
          3,
          reason:
              'Nested addPostFrameCallback, microtask closures, and tear-offs inside initState() must be caught',
        );
      },
    );

    test(
      'AG-27(b) bans declaring _initialLoadRequested boolean fields in lib/ui/ State classes',
      () {
        final badFields = arch_guard.checkLibSourceForTesting(
          path: 'lib/ui/virtualization/fake_bad_flag_view.dart',
          content: '''
class _FakeFlagState extends State<FakeFlag> {
  bool _initialLoadRequested = false;
  var _otherOk = false;
}

class _FakeFlagVarState extends State<FakeFlagVar> {
  var _initialLoadRequested = false;
}
''',
        );
        expect(
          badFields.where((v) => v.ruleId == 'AG-27').length,
          2,
          reason:
              'Declaring _initialLoadRequested in lib/ui/ State classes must be caught',
        );
      },
    );

    test(
      'AG-27 allows SessionScopedLoader<T>, explicit user refresh callbacks, clean initState(), and shared_view_models',
      () {
        final goodUi = arch_guard.checkLibSourceForTesting(
          path: 'lib/ui/virtualization/fake_good_view.dart',
          content: '''
class _FakeGoodState extends State<FakeGood> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
  }

  void _onSearchChanged() {}

  @override
  Widget build(BuildContext context) {
    return SessionScopedLoader<VirtualizationViewModel>(
      onLoad: (_, v) => unawaited(v.loadAll()),
      child: OutlinedButton(
        onPressed: () => context.read<VirtualizationViewModel>().loadAll(force: true),
        child: const Text('Refresh'),
      ),
    );
  }
}
''',
        );
        expect(goodUi.where((v) => v.ruleId == 'AG-27'), isEmpty);

        // lib/ui/shared_view_models/ is explicitly excluded from AG-27.
        final excludedVm = arch_guard.checkLibSourceForTesting(
          path: 'lib/ui/shared_view_models/fake_vm.dart',
          content: '''
class FakeHelper {
  bool _initialLoadRequested = false;
  void initState() {
    loadAll();
  }
  void loadAll() {}
}
''',
        );
        expect(excludedVm.where((v) => v.ruleId == 'AG-27'), isEmpty);
      },
    );
  });
}
