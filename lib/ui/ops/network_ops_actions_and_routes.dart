part of 'network_ops_view.dart';

extension _NetworkOpsActions on _NetworkOpsViewState {
  Future<void> _testCommitChanges(NetworkAndAutomationViewModel vm) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.commitNetworkChangesOp(
        checkinTimeoutSeconds: 60,
      ),
      execute: (op) => vm.executeOperation(op, reloadNetwork: true),
      successMessage:
          AppLocalizations.of(context).opsEntered60sTestWindowClick,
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
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateNetworkGlobalConfigOp(payload: payload),
      execute: (op) => vm.executeOperation(
        op,
        reloadNetwork: true,
        refreshDashboard: true,
      ),
      successMessage:
          AppLocalizations.of(context).opsGlobalNetworkSettingsUpdated,
    );
  }

  Future<void> _deleteInterface(
    NetworkAndAutomationViewModel vm,
    NetworkInterfaceFullDto iface,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.deleteInterfaceOp(iface: iface),
      execute: (op) => vm.executeOperation(op, reloadNetwork: true),
      successMessage: AppLocalizations.of(context)
          .opsStagedRemovalOfTestChanges(iface.name),
    );
  }

  Future<void> _deleteRoute(
    NetworkAndAutomationViewModel vm,
    StaticRouteDto route,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.deleteStaticRouteOp(route: route),
      execute: (op) => vm.executeOperation(op, reloadNetwork: true),
      successMessage: AppLocalizations.of(context)
          .opsDeletedStaticRoute(route.destination),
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
    final vm = context.read<NetworkAndAutomationViewModel>();
    final payload = <String, dynamic>{
      'destination': _destCtrl.text.trim(),
      'gateway': _gwCtrl.text.trim(),
      'description': _descCtrl.text.trim(),
    };
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.saveStaticRouteOp(
        routeId: widget.existing?.id,
        payload: payload,
      ),
      execute: (op) => vm.executeOperation(op, reloadNetwork: true),
      successMessage: AppLocalizations.of(context).opsStaticRouteSaved,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final routeMethods = [
      widget.existing == null ? 'staticroute.create' : 'staticroute.update',
    ];
    final canSaveRoute = SessionAccessPolicy.of(context).canWrite(routeMethods);
    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? (AppLocalizations.of(context).opsAddStaticRoute)
          : (AppLocalizations.of(context).opsEditStaticRoute),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: routeMethods,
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
                  ? (AppLocalizations.of(context).opsTargetNetworkRequired)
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
                  ? (AppLocalizations.of(context).opsGatewayIpRequired)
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
          onPressed: (!canSaveRoute || vm.isBusy) ? null : _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
    );
  }
}
