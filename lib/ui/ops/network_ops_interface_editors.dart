import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// One-Click VM Bridge (`br0`) Migration Wizard.
class VmBridgeWizardSheet extends StatefulWidget {
  const VmBridgeWizardSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => const VmBridgeWizardSheet(),
    );
  }

  @override
  State<VmBridgeWizardSheet> createState() => _VmBridgeWizardSheetState();
}

class _VmBridgeWizardSheetState extends State<VmBridgeWizardSheet> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedNicId;
  final _bridgeNameCtrl = TextEditingController(text: 'br0');
  final _ipCtrl = TextEditingController();
  final _prefixCtrl = TextEditingController(text: '24');

  @override
  void initState() {
    super.initState();
    final vm = context.read<NetworkAndAutomationViewModel>();
    final physicals = vm.interfaces.where((i) => i.isPhysical).toList();
    if (physicals.isNotEmpty) {
      final preferred = physicals.firstWhere(
        (i) => i.name == vm.pendingState.websocketInterface,
        orElse: () => physicals.first,
      );
      _selectedNicId = preferred.id;
      _prefillFromNic(preferred);
    }
    final existingNames = vm.interfaces.map((e) => e.name).toSet();
    var idx = 0;
    while (existingNames.contains('br$idx')) {
      idx++;
    }
    _bridgeNameCtrl.text = 'br$idx';
  }

  void _prefillFromNic(NetworkInterfaceFullDto nic) {
    final alias = nic.activeAliases.isNotEmpty
        ? nic.activeAliases.first
        : (nic.aliases.isNotEmpty ? nic.aliases.first : null);
    if (alias != null && alias.address.isNotEmpty) {
      _ipCtrl.text = alias.address;
      _prefixCtrl.text = '${alias.netmask}';
    } else {
      _ipCtrl.text = '192.168.1.100';
      _prefixCtrl.text = '24';
    }
  }

  bool _autoCommitTest = true;

  @override
  void dispose() {
    _bridgeNameCtrl.dispose();
    _ipCtrl.dispose();
    _prefixCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final vm = context.read<NetworkAndAutomationViewModel>();
    final nic = vm.interfaces
        .where((i) => i.id == _selectedNicId)
        .firstOrNull;
    if (nic == null) return;
    final bridgeName = _bridgeNameCtrl.text.trim();
    final alias = NetworkAliasDto(
      type: 'INET',
      address: _ipCtrl.text.trim(),
      netmask: int.tryParse(_prefixCtrl.text.trim()) ?? 24,
    );

    final stageOp = vm.repository.createVmBridgeWizardOp(
      physicalNic: nic,
      bridgeName: bridgeName,
      bridgeAlias: alias,
    );
    final commitOp = _autoCommitTest
        ? vm.repository.commitNetworkChangesOp(checkinTimeoutSeconds: 60)
        : null;
    final stagePlan = stageOp.toExecutionPlan();
    final commitPlan = commitOp?.toExecutionPlan();
    final combinedPlan = commitPlan == null
        ? stagePlan
        : ExecutionPlan(
            titleMessage: LocalizedMessage.literal(
              AppLocalizations.of(context)
                  .opsStageBridgeEnter60sTest(bridgeName),
            ),
            summaryMessage: LocalizedMessage.literal(
              AppLocalizations.of(context)
                  .opsStagesBridgeOnAndStarts(bridgeName, nic.name),
            ),
            steps: [...stagePlan.steps, ...commitPlan.steps],
            warningMessages: [
              ...stagePlan.warningMessages,
              ...commitPlan.warningMessages,
            ],
          );

    final ok = await PoolDeckActionRunner.of(context).runAction(
      context,
      plan: combinedPlan,
      riskTier: OperationRiskTier.medium,
      action: () async {
        await vm.executeOperation(stageOp, reloadNetwork: true);
        if (commitOp != null) {
          await vm.executeOperation(commitOp, reloadNetwork: true);
        }
      },
      successMessage: _autoCommitTest
          ? AppLocalizations.of(context)
              .opsBridgeEntered60sTestWindow(bridgeName)
          : AppLocalizations.of(context)
              .opsBridgeStagedClickTestChanges(bridgeName),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final physicals = vm.interfaces.where((i) => i.isPhysical).toList();

    final canCreateBridge = SessionAccessPolicy.of(context)
        .canWrite(const ['interface.create', 'interface.update']);

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).opsVmBridgeBr0OneClick,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['interface.create', 'interface.update'],
      subtitle: AppLocalizations.of(context).opsMigratesYourPhysicalNicIp,
      icon: Icons.device_hub_rounded,
      body: physicals.isEmpty
          ? Text(
              AppLocalizations.of(context).opsNoPhysicalNetworkInterfacesAvailable,
            )
          : Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const Key('bridge_wizard_nic_dropdown'),
                    initialValue: _selectedNicId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).opsPhysicalNicToBridge,
                    ),
                    items: physicals
                        .map(
                          (nic) => DropdownMenuItem<String>(
                            value: nic.id,
                            child: Text(
                              '${nic.name}${nic.displayIps.isNotEmpty ? " (${nic.displayIps.first})" : ""}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (v) {
                      if (v == null) return;
                      final found = physicals.firstWhere((n) => n.id == v);
                      setState(() {
                        _selectedNicId = v;
                        _prefillFromNic(found);
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('bridge_wizard_name_field'),
                    controller: _bridgeNameCtrl,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).opsNewBridgeName,
                      hintText: 'br0',
                    ),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      if (!RegExp(r'^br\d+$').hasMatch(t)) {
                        return AppLocalizations.of(context).opsMustStartWithBrFollowed;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          key: const Key('bridge_wizard_ip_field'),
                          controller: _ipCtrl,
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context).opsBridgeStaticIpv4,
                            hintText: '192.168.1.50',
                          ),
                          validator: (v) => (v?.trim().isEmpty ?? true)
                              ? (AppLocalizations.of(context).opsStaticIpRequired)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _prefixCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'CIDR',
                            hintText: '24',
                          ),
                          validator: (v) {
                            final parsed = int.tryParse(v?.trim() ?? '');
                            if (parsed == null || parsed < 1 || parsed > 32) {
                              return AppLocalizations.of(context)
                                  .opsNetmaskInvalidError;
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      key: const Key('bridge_wizard_auto_commit_switch'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        AppLocalizations.of(context).opsEnter60sAntiLockoutTest,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        AppLocalizations.of(context).opsTruenasAutomaticallyRollsBackIf,
                        style: theme.textTheme.bodySmall,
                      ),
                      value: _autoCommitTest,
                      onChanged: (v) => setState(() => _autoCommitTest = v),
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
        FilledButton.icon(
          key: const Key('bridge_wizard_submit_btn'),
          onPressed: (physicals.isEmpty || !canCreateBridge || vm.isBusy)
              ? null
              : _submit,
          icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
          label: Text(
            _autoCommitTest
                ? (AppLocalizations.of(context).opsReviewStart60sTest)
                : (AppLocalizations.of(context).opsPreviewStageBridge),
          ),
        ),
      ],
    );
  }
}

/// Create or edit a network interface (`interface.create` / `interface.update`).
class NetworkInterfaceEditorSheet extends StatefulWidget {
  const NetworkInterfaceEditorSheet({super.key, this.existing});

  final NetworkInterfaceFullDto? existing;

  static Future<void> show(
    BuildContext context, {
    NetworkInterfaceFullDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => NetworkInterfaceEditorSheet(existing: existing),
    );
  }

  @override
  State<NetworkInterfaceEditorSheet> createState() =>
      _NetworkInterfaceEditorSheetState();
}

class _NetworkInterfaceEditorSheetState
    extends State<NetworkInterfaceEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _type;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _mtuCtrl;
  late final TextEditingController _aliasesCtrl;
  late final TextEditingController _vlanTagCtrl;
  late bool _ipv4Dhcp;
  late bool _ipv6Auto;
  late Set<String> _selectedBridgeMembers;
  String? _vlanParentInterface;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? 'BRIDGE';
    _nameCtrl = TextEditingController(text: e?.name ?? 'br0');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _mtuCtrl = TextEditingController(text: '${e?.mtu ?? 1500}');
    _vlanTagCtrl = TextEditingController(
      text: e?.vlanTag != null ? '${e!.vlanTag}' : '10',
    );
    _ipv4Dhcp = e?.ipv4Dhcp ?? false;
    _ipv6Auto = e?.ipv6Auto ?? false;
    final initialAliases = e?.aliases.isNotEmpty == true
        ? e!.aliases
        : (e?.activeAliases ?? const <NetworkAliasDto>[]);
    _aliasesCtrl = TextEditingController(
      text: initialAliases.map((a) => a.cidr).join('\n'),
    );
    _selectedBridgeMembers = Set<String>.from(e?.bridgeMembers ?? const []);
    final physicals = context
        .read<NetworkAndAutomationViewModel>()
        .interfaces
        .where((i) => i.isPhysical)
        .toList();
    _vlanParentInterface = (e?.vlanParentInterface.isNotEmpty ?? false)
        ? e!.vlanParentInterface
        : (physicals.isNotEmpty ? physicals.first.name : null);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _mtuCtrl.dispose();
    _aliasesCtrl.dispose();
    _vlanTagCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _parseAliases() {
    final result = <Map<String, dynamic>>[];
    final raw = _aliasesCtrl.text
        .split(RegExp(r'[\n,;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    for (final entry in raw) {
      final parts = entry.split('/');
      final ip = parts.first.trim();
      if (ip.isEmpty) continue;
      final isV6 = ip.contains(':');
      final prefix = parts.length > 1
          ? (int.tryParse(parts[1].trim()) ?? (isV6 ? 64 : 24))
          : (isV6 ? 64 : 24);
      result.add({
        'type': isV6 ? 'INET6' : 'INET',
        'address': ip,
        'netmask': prefix,
      });
    }
    return result;
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final vm = context.read<NetworkAndAutomationViewModel>();
    final name = _nameCtrl.text.trim();
    final payload = <String, dynamic>{
      if (!_isEdit) 'name': name,
      if (!_isEdit) 'type': _type,
      'description': _descCtrl.text.trim(),
      'ipv4_dhcp': _ipv4Dhcp,
      'ipv6_auto': _ipv6Auto,
      'mtu': int.tryParse(_mtuCtrl.text.trim()) ?? 1500,
      'aliases': _ipv4Dhcp ? const <Map<String, dynamic>>[] : _parseAliases(),
      if (_type == 'BRIDGE')
        'bridge_members': _selectedBridgeMembers.toList(growable: false),
      if (_type == 'VLAN') ...{
        if (_vlanParentInterface != null && _vlanParentInterface!.isNotEmpty)
          'vlan_parent_interface': _vlanParentInterface,
        'vlan_tag': (int.tryParse(_vlanTagCtrl.text.trim()) ?? 10).clamp(1, 4094),
      },
    };
    final isWsNic = vm.pendingState.websocketInterface.isNotEmpty &&
        vm.pendingState.websocketInterface == name;

    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.saveInterfaceOp(
        interfaceId: widget.existing?.id,
        payload: payload,
        isCurrentWebsocketNic: isWsNic,
      ),
      execute: (op) => vm.executeOperation(op, reloadNetwork: true),
      successMessage:
          AppLocalizations.of(context).opsStagedClickTestChangesAt(name),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final memberOptions = vm.bridgeMemberChoices.isNotEmpty
        ? vm.bridgeMemberChoices
        : {
            for (final i in vm.interfaces.where((n) => n.isPhysical))
              i.name: i.name,
          };

    final ifaceMethods = [_isEdit ? 'interface.update' : 'interface.create'];
    final canSaveIface = SessionAccessPolicy.of(context).canWrite(ifaceMethods);

    return PoolDeckSheetScaffold(
      title: _isEdit
          ? l10n.opsEdit(widget.existing!.name)
          : l10n.opsCreateVirtualInterface,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: ifaceMethods,
      subtitle: l10n.opsChangesAreStagedSafelyBefore,
      icon: Icons.settings_ethernet_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_isEdit) ..._buildCreateTypeAndNameFields(l10n),
            TextFormField(
              controller: _descCtrl,
              decoration:
                  InputDecoration(labelText: l10n.opsDescriptionInterface),
            ),
            const SizedBox(height: 10),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.opsEnableIpv4Dhcp),
                value: _ipv4Dhcp,
                onChanged: (v) => setState(() => _ipv4Dhcp = v),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.opsEnableIpv6AutoSlaac),
                value: _ipv6Auto,
                onChanged: (v) => setState(() => _ipv6Auto = v),
              ),
            ),
            if (!_ipv4Dhcp) ...[
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('iface_aliases_field'),
                controller: _aliasesCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: l10n.opsStaticIpAliasesOneCidr,
                  hintText: '192.168.1.50/24',
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _mtuCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'MTU',
                helperText: l10n.opsStandard1500Jumbo9000,
              ),
            ),
            ..._buildVlanAndBridgeFields(context, l10n, vm, memberOptions),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('iface_editor_save_btn'),
          onPressed: (!canSaveIface || vm.isBusy) ? null : _submit,
          child: Text(l10n.opsPreviewStage),
        ),
      ],
    );
  }

  List<Widget> _buildCreateTypeAndNameFields(AppLocalizations l10n) {
    return [
      DropdownButtonFormField<String>(
        initialValue: _type,
        isExpanded: true,
        decoration: InputDecoration(labelText: l10n.opsInterfaceType),
        items: const ['BRIDGE', 'VLAN']
            .map(
              (t) => DropdownMenuItem<String>(
                value: t,
                child: Text(t, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(growable: false),
        onChanged: (v) {
          if (v == null) return;
          setState(() {
            _type = v;
            if (v == 'VLAN' && _nameCtrl.text.startsWith('br')) {
              _nameCtrl.text = 'vlan${_vlanTagCtrl.text.trim()}';
            } else if (v == 'BRIDGE' && _nameCtrl.text.startsWith('vlan')) {
              _nameCtrl.text = 'br0';
            }
          });
        },
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _nameCtrl,
        decoration: InputDecoration(
          labelText: l10n.opsInterfaceName,
          hintText: _type == 'BRIDGE' ? 'br0' : 'vlan10',
        ),
        validator: (v) =>
            (v?.trim().isEmpty ?? true) ? l10n.opsFieldRequired : null,
      ),
      const SizedBox(height: 12),
    ];
  }

  List<Widget> _buildVlanAndBridgeFields(
    BuildContext context,
    AppLocalizations l10n,
    NetworkAndAutomationViewModel vm,
    Map<String, String> memberOptions,
  ) {
    if (_type == 'VLAN') {
      final physicalNics = vm.interfaces.where((i) => i.isPhysical).toList();
      return [
        const SizedBox(height: 12),
        if (physicalNics.isNotEmpty)
          DropdownButtonFormField<String>(
            key: const Key('iface_vlan_parent_dropdown'),
            initialValue: _vlanParentInterface,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.opsVlanParentInterface),
            items: physicalNics
                .map(
                  (nic) => DropdownMenuItem<String>(
                    value: nic.name,
                    child: Text(nic.name, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(growable: false),
            onChanged: (v) {
              if (v != null) setState(() => _vlanParentInterface = v);
            },
          ),
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('iface_vlan_tag_field'),
          controller: _vlanTagCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.opsVlanTag14094,
            hintText: '10',
          ),
          validator: (v) {
            final parsed = int.tryParse(v?.trim() ?? '');
            if (parsed == null || parsed < 1 || parsed > 4094) {
              return l10n.opsEnterAValidVlanTag;
            }
            return null;
          },
        ),
      ];
    }
    if (_type == 'BRIDGE' && memberOptions.isNotEmpty) {
      return [
        const SizedBox(height: 12),
        Text(
          l10n.opsBridgeMembers,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        ...memberOptions.entries.map(
          (entry) => Material(
            type: MaterialType.transparency,
            child: CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _selectedBridgeMembers.contains(entry.key),
              title: Text(entry.value),
              onChanged: (v) {
                setState(() {
                  if (v == true) {
                    _selectedBridgeMembers.add(entry.key);
                  } else {
                    _selectedBridgeMembers.remove(entry.key);
                  }
                });
              },
            ),
          ),
        ),
      ];
    }
    return const [];
  }
}

