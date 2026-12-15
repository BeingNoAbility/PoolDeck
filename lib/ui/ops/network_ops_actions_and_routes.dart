part of 'network_ops_view.dart';

extension _NetworkOpsActions on _NetworkOpsViewState {
  Future<void> _testCommitChanges(NetworkAndAutomationViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planCommitNetworkChanges(
      checkinTimeoutSeconds: 60,
      isZh: isZh,
    );
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.commitNetworkChanges(checkinTimeoutSeconds: 60);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Commit failed');
        }
      },
      successMessage: AppLocalizations.of(context).opsEntered60sTestWindowClick,
    );
  }

  Future<void> _rollbackChanges(NetworkAndAutomationViewModel vm) async {
    final ok = await vm.rollbackNetworkChanges();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (AppLocalizations.of(context).bnrRolledBackToPreviousNetwork)
              : (AppLocalizations.of(context).bnrRollbackFailed((vm.lastActionError).toString())),
        ),
        backgroundColor: ok ? null : Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _saveGlobalConfig(NetworkAndAutomationViewModel vm) async {
    if (!(_globalFormKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final payload = <String, dynamic>{
      'hostname': _hostnameCtrl.text.trim(),
      'domain': _domainCtrl.text.trim(),
      'ipv4gateway': _gw4Ctrl.text.trim(),
      'ipv6gateway': _gw6Ctrl.text.trim(),
      'nameserver1': _dns1Ctrl.text.trim(),
      'nameserver2': _dns2Ctrl.text.trim(),
      'nameserver3': _dns3Ctrl.text.trim(),
      'httpproxy': _proxyCtrl.text.trim(),
    };
    final plan = vm.planUpdateNetworkGlobalConfig(payload: payload, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.updateNetworkGlobalConfig(payload);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Global network save failed');
        }
      },
      successMessage: AppLocalizations.of(context).opsGlobalNetworkSettingsUpdated,
    );
  }

  Future<void> _deleteInterface(
    NetworkAndAutomationViewModel vm,
    NetworkInterfaceFullDto iface,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteInterface(iface: iface, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteInterface(iface.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete interface failed');
        }
      },
      successMessage: AppLocalizations.of(context).opsStagedRemovalOfTestChanges((iface.name).toString()),
    );
  }

  Future<void> _deleteRoute(
    NetworkAndAutomationViewModel vm,
    StaticRouteDto route,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteStaticRoute(route: route, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteStaticRoute(route.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete route failed');
        }
      },
      successMessage: AppLocalizations.of(context).opsDeletedStaticRoute((route.destination).toString()),
    );
  }

}

/// Static Route create / edit sheet (`staticroute.create` / `update`).
class _StaticRouteEditorSheet extends StatefulWidget {
  const _StaticRouteEditorSheet({this.existing});

  final StaticRouteDto? existing;

  static Future<void> show(BuildContext context, {StaticRouteDto? existing}) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 480,
      builder: (_) => _StaticRouteEditorSheet(existing: existing),
    );
  }

  @override
  State<_StaticRouteEditorSheet> createState() =>
      _StaticRouteEditorSheetState();
}

class _StaticRouteEditorSheetState extends State<_StaticRouteEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _destCtrl;
  late final TextEditingController _gwCtrl;
  late final TextEditingController _descCtrl;

  @override
  void initState() {
    super.initState();
    _destCtrl = TextEditingController(text: widget.existing?.destination ?? '');
    _gwCtrl = TextEditingController(text: widget.existing?.gateway ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
  }

  @override
  void dispose() {
    _destCtrl.dispose();
    _gwCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<NetworkAndAutomationViewModel>();
    final payload = <String, dynamic>{
      'destination': _destCtrl.text.trim(),
      'gateway': _gwCtrl.text.trim(),
      'description': _descCtrl.text.trim(),
    };
    final plan = vm.planSaveStaticRoute(
      routeId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveStaticRoute(
          routeId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save static route failed');
        }
      },
      successMessage: AppLocalizations.of(context).opsStaticRouteSaved,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<NetworkAndAutomationViewModel>();
    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? (AppLocalizations.of(context).opsAddStaticRoute)
          : (AppLocalizations.of(context).opsEditStaticRoute),
      icon: Icons.alt_route_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('route_dest_field'),
              controller: _destCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsDestinationCidr,
                hintText: '10.20.0.0/24',
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? (AppLocalizations.of(context).opsRequired4ee)
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('route_gw_field'),
              controller: _gwCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsGatewayIp,
                hintText: '192.168.1.2',
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? (AppLocalizations.of(context).opsRequired5ee)
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsDescriptionOptional,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('route_save_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
    );
  }
}
