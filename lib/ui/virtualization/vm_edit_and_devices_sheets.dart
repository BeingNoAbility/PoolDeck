import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Edit core compute parameters of an existing VM (`vm.update`).
class VmEditSheet extends StatefulWidget {
  const VmEditSheet({super.key, required this.vm});

  final VirtualMachineDto vm;

  static Future<void> show(BuildContext context, VirtualMachineDto vm) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => VmEditSheet(vm: vm),
    );
  }

  @override
  State<VmEditSheet> createState() => _VmEditSheetState();
}

class _VmEditSheetState extends State<VmEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _vcpusCtrl;
  late final TextEditingController _coresCtrl;
  late final TextEditingController _threadsCtrl;
  late final TextEditingController _memoryCtrl;
  late String _bootloader;
  late bool _autostart;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.vm.name);
    _descCtrl = TextEditingController(text: widget.vm.description);
    _vcpusCtrl = TextEditingController(text: '${widget.vm.vcpus}');
    _coresCtrl = TextEditingController(text: '${widget.vm.cores}');
    _threadsCtrl = TextEditingController(text: '${widget.vm.threads}');
    _memoryCtrl = TextEditingController(text: '${widget.vm.memoryMiB}');
    _bootloader = widget.vm.bootloader;
    _autostart = widget.vm.autostart;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _vcpusCtrl.dispose();
    _coresCtrl.dispose();
    _threadsCtrl.dispose();
    _memoryCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final virtVm = context.read<VirtualizationViewModel>();
    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'description': _descCtrl.text.trim(),
      'vcpus': int.tryParse(_vcpusCtrl.text.trim()) ?? widget.vm.vcpus,
      'cores': int.tryParse(_coresCtrl.text.trim()) ?? widget.vm.cores,
      'threads': int.tryParse(_threadsCtrl.text.trim()) ?? widget.vm.threads,
      'memory': int.tryParse(_memoryCtrl.text.trim()) ?? widget.vm.memoryMiB,
      'bootloader': _bootloader,
      'autostart': _autostart,
    };
    final op = virtVm.repository.saveVmOp(
      vmId: widget.vm.id,
      payload: payload,
    );
    final ok = await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: op,
      execute: (o) => virtVm.executeOperation(o, refreshDashboard: true),
      successMessage: AppLocalizations.of(context).virtVmUpdated((payload['name']).toString()),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final virtVm = context.watch<VirtualizationViewModel>();
    final bootloaders = virtVm.capabilities.bootloaders.isEmpty
        ? const {'UEFI': 'UEFI', 'UEFI_CSM': 'UEFI-CSM'}
        : virtVm.capabilities.bootloaders;

    final canUpdateVm =
        SessionAccessPolicy.of(context).canWrite(const ['vm.update']);

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).virtEditVirtualMachine,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['vm.update'],
      subtitle: widget.vm.name,
      icon: Icons.tune_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('vm_edit_name_field'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtVmName,
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? (AppLocalizations.of(context).opsFieldRequired) : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsDescriptionNote,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _vcpusCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).virtVcpusField,
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      return (n == null || n < 1)
                          ? AppLocalizations.of(context).vmInvalidNumericError
                          : null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _coresCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).virtCoresField,
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      return (n == null || n < 1)
                          ? AppLocalizations.of(context).vmInvalidNumericError
                          : null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _threadsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).virtThreadsField,
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      return (n == null || n < 1)
                          ? AppLocalizations.of(context).vmInvalidNumericError
                          : null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _memoryCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtMemoryMibField,
              ),
              validator: (v) {
                final n = int.tryParse(v?.trim() ?? '');
                return (n == null || n < 128)
                    ? AppLocalizations.of(context).vmInvalidNumericError
                    : null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: bootloaders.containsKey(_bootloader)
                  ? _bootloader
                  : bootloaders.keys.first,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtBootloaderMode,
              ),
              items: bootloaders.entries
                  .map(
                    (e) => DropdownMenuItem<String>(
                      value: e.key,
                      child: Text(e.value, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (v) {
                if (v != null) setState(() => _bootloader = v);
              },
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  AppLocalizations.of(context).virtAutostartOnBootLabel,
                ),
                value: _autostart,
                onChanged: (v) => setState(() => _autostart = v),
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
          key: const Key('vm_edit_save_btn'),
          onPressed: (!canUpdateVm || virtVm.isBusy) ? null : _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
    );
  }
}

/// Manages all virtual hardware devices (`DISK` / `CDROM` / `NIC` / `DISPLAY` / `RAW`)
/// attached to a single VM (`vm.device.query` / `create` / `update` / `delete`).
class VmDevicesSheet extends StatefulWidget {
  const VmDevicesSheet({super.key, required this.vm});

  final VirtualMachineDto vm;

  static Future<void> show(BuildContext context, VirtualMachineDto vm) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 580,
      builder: (_) => VmDevicesSheet(vm: vm),
    );
  }

  @override
  State<VmDevicesSheet> createState() => _VmDevicesSheetState();
}

class _VmDevicesSheetState extends State<VmDevicesSheet> {
  List<VmDeviceDto> _devices = const [];
  bool _loading = true;
  bool _showAddForm = false;
  int? _editingDeviceId;

  String _dtype = 'DISK';
  final _pathCtrl = TextEditingController();
  String _selectedDiskChoice = '';
  String _selectedNicAttach = '';
  final _macCtrl = TextEditingController();
  String _deviceSubtype = 'VIRTIO';
  bool _webDisplay = true;

  @override
  void initState() {
    super.initState();
    _devices = widget.vm.devices;
    final caps = context.read<VirtualizationViewModel>().capabilities;
    if (caps.diskChoices.isNotEmpty) {
      _selectedDiskChoice = caps.diskChoices.keys.first;
      _pathCtrl.text = _selectedDiskChoice;
    }
    if (caps.nicAttachChoices.isNotEmpty) {
      _selectedNicAttach = caps.nicAttachChoices.keys.first;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    _macCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final virtVm = context.read<VirtualizationViewModel>();
    try {
      final list = await virtVm.fetchVmDevices(widget.vm.id);
      if (mounted) {
        setState(() {
          _devices = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startEdit(VmDeviceDto dev) {
    setState(() {
      _showAddForm = true;
      _editingDeviceId = dev.id;
      _dtype = dev.dtype;
      _pathCtrl.text = dev.path;
      _macCtrl.text = dev.mac;
      _selectedNicAttach = dev.nicAttach.isNotEmpty
          ? dev.nicAttach
          : _selectedNicAttach;
      _deviceSubtype = dev.deviceType.isNotEmpty
          ? dev.deviceType
          : (dev.dtype == 'DISPLAY' ? 'SPICE' : 'VIRTIO');
      _webDisplay = dev.webEnabled;
    });
  }

  Future<void> _saveDevice() async {
    final virtVm = context.read<VirtualizationViewModel>();
    final attrs = <String, dynamic>{'dtype': _dtype};
    switch (_dtype) {
      case 'DISK':
      case 'RAW':
        final p = _pathCtrl.text.trim().isNotEmpty
            ? _pathCtrl.text.trim()
            : _selectedDiskChoice;
        attrs['path'] = p;
        attrs['type'] = _deviceSubtype;
      case 'CDROM':
        attrs['path'] = _pathCtrl.text.trim();
      case 'NIC':
        attrs['type'] = _deviceSubtype;
        final nicChoices = virtVm.capabilities.nicAttachChoices;
        final effectiveNicAttach = _selectedNicAttach.isNotEmpty
            ? _selectedNicAttach
            : (nicChoices.isNotEmpty ? nicChoices.keys.first : '');
        if (effectiveNicAttach.isNotEmpty) {
          attrs['nic_attach'] = effectiveNicAttach;
        }
        if (_macCtrl.text.trim().isNotEmpty) {
          attrs['mac'] = _macCtrl.text.trim();
        }
      case 'DISPLAY':
        final displayType =
            _webDisplay ? 'SPICE' : (_deviceSubtype == 'VNC' ? 'VNC' : 'SPICE');
        attrs['type'] = displayType;
        attrs['bind'] = '0.0.0.0';
        attrs['web'] = displayType == 'SPICE' ? _webDisplay : false;
        attrs['resolution'] = '1280x720';
        attrs['password'] = VirtualizationRepository.generateDisplayPassword();
    }

    final payload = <String, dynamic>{
      'vm': widget.vm.id,
      'attributes': attrs,
    };

    final op = virtVm.repository.saveVmDeviceOp(
      deviceId: _editingDeviceId,
      payload: payload,
    );
    final ok = await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: op,
      execute: virtVm.executeOperation,
      successMessage: AppLocalizations.of(context).virtVmDeviceSaved,
    );
    if (ok && mounted) {
      setState(() {
        _showAddForm = false;
        _editingDeviceId = null;
      });
      await _reload();
    }
  }

  Future<void> _deleteDevice(VmDeviceDto dev) async {
    final virtVm = context.read<VirtualizationViewModel>();
    final op = virtVm.repository.deleteVmDeviceOp(device: dev);
    final ok = await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: op,
      execute: virtVm.executeOperation,
      successMessage: AppLocalizations.of(context).virtDetached((dev.dtype).toString()),
    );
    if (ok && mounted) {
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final virtVm = context.watch<VirtualizationViewModel>();
    final policy = SessionAccessPolicy.of(context);
    final canMutateDevice =
        policy.canWrite(const ['vm.device.create', 'vm.device.update']);
    final canDeleteDevice = policy.canWrite(const ['vm.device.delete']);

    return PoolDeckSheetScaffold(
      title: l10n.virtVmHardwareDevices,
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods: const ['vm.device.create', 'vm.device.update'],
      subtitle: '${widget.vm.name} · ${_devices.length} ${l10n.virtDevicesUnit}',
      icon: Icons.memory_rounded,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_devices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                l10n.virtNoVirtualDevicesAttachedYet,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ..._devices.map(
              (dev) => _buildDeviceRow(
                context,
                l10n,
                dev,
                canEdit: canMutateDevice,
                canDelete: canDeleteDevice,
              ),
            ),
          const SizedBox(height: 8),
          if (!_showAddForm)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('vm_device_add_toggle_btn'),
                onPressed: !canMutateDevice
                    ? null
                    : () => setState(() {
                          _showAddForm = true;
                          _editingDeviceId = null;
                          _dtype = 'DISK';
                          _deviceSubtype = 'VIRTIO';
                        }),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.virtAttachNewDevice),
              ),
            )
          else
            ..._buildDeviceEditorForm(
              context,
              l10n,
              virtVm,
              canSave: canMutateDevice,
            ),
        ],
      ),
      actions: [
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.extStDone),
        ),
      ],
    );
  }

  Widget _buildDeviceRow(
    BuildContext context,
    AppLocalizations l10n,
    VmDeviceDto dev, {
    required bool canEdit,
    required bool canDelete,
  }) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.semanticColors.cardBorder),
        color: theme.colorScheme.surfaceContainerLowest,
      ),
      child: Row(
        children: [
          SoftBadgePill(label: dev.dtype, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              dev.summaryLine(),
              style: theme.textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: l10n.acctEdit,
            onPressed: !canEdit ? null : () => _startEdit(dev),
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            color: theme.colorScheme.error,
            tooltip: l10n.virtRemoveDevice,
            onPressed: !canDelete ? null : () => _deleteDevice(dev),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildDeviceEditorForm(
    BuildContext context,
    AppLocalizations l10n,
    VirtualizationViewModel virtVm, {
    required bool canSave,
  }) {
    final theme = Theme.of(context);
    return [
      const Divider(height: 20),
      Text(
        _editingDeviceId == null
            ? l10n.virtAttachDevice
            : l10n.virtEditDevice(_editingDeviceId.toString()),
        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      PoolDeckWriteScope(
        locked: !canSave,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _dtype,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.virtDeviceType),
              items: const ['DISK', 'CDROM', 'NIC', 'DISPLAY', 'RAW']
                  .map(
                    (d) => DropdownMenuItem<String>(
                      value: d,
                      child: Text(d, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _dtype = v;
                    _deviceSubtype = v == 'DISPLAY' ? 'VNC' : 'VIRTIO';
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            ..._buildDeviceSpecificFields(l10n, virtVm.capabilities),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          TextButton(
            onPressed: () => setState(() {
              _showAddForm = false;
              _editingDeviceId = null;
            }),
            child: Text(l10n.tofuCancel),
          ),
          FilledButton(
            key: const Key('vm_device_save_btn'),
            onPressed: (virtVm.isBusy || !canSave) ? null : _saveDevice,
            child: Text(l10n.virtPreviewSaveDevice),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildDeviceSpecificFields(
    AppLocalizations l10n,
    VmHostCapabilitiesDto caps,
  ) {
    if (_dtype == 'DISK' || _dtype == 'RAW') {
      return [
        if (caps.diskChoices.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            initialValue: caps.diskChoices.containsKey(_selectedDiskChoice)
                ? _selectedDiskChoice
                : caps.diskChoices.keys.first,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.virtSelectZvolDisk),
            items: caps.diskChoices.entries
                .map(
                  (e) => DropdownMenuItem<String>(
                    value: e.key,
                    child: Text(
                      '${e.value} (${e.key})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(growable: false),
            onChanged: (v) {
              if (v != null) {
                setState(() {
                  _selectedDiskChoice = v;
                  _pathCtrl.text = v;
                });
              }
            },
          ),
          const SizedBox(height: 10),
        ],
        TextFormField(
          controller: _pathCtrl,
          decoration: InputDecoration(
            labelText: l10n.virtDiskPath,
            hintText: '/dev/zvol/tank/vm-disk',
          ),
        ),
      ];
    }
    if (_dtype == 'CDROM') {
      return [
        TextFormField(
          controller: _pathCtrl,
          decoration: InputDecoration(
            labelText: l10n.virtIsoImagePath,
            hintText: '/mnt/tank/iso/installer.iso',
          ),
        ),
      ];
    }
    if (_dtype == 'NIC') {
      final nicItems = <String, String>{
        if (_selectedNicAttach.isNotEmpty &&
            !caps.nicAttachChoices.containsKey(_selectedNicAttach))
          _selectedNicAttach: _selectedNicAttach,
        ...caps.nicAttachChoices,
      };
      return [
        if (nicItems.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            key: const Key('vm_device_nic_attach_dropdown'),
            initialValue: nicItems.containsKey(_selectedNicAttach)
                ? _selectedNicAttach
                : nicItems.keys.first,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.virtHostNicBridge),
            items: nicItems.entries
                .map(
                  (e) => DropdownMenuItem<String>(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(growable: false),
            onChanged: (v) {
              if (v != null) setState(() => _selectedNicAttach = v);
            },
          ),
          const SizedBox(height: 10),
        ],
        TextFormField(
          controller: _macCtrl,
          decoration: InputDecoration(labelText: l10n.virtMacAddress),
        ),
      ];
    }
    if (_dtype == 'DISPLAY') {
      return [
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.virtEnableNovncWeb),
            value: _webDisplay,
            onChanged: (v) => setState(() => _webDisplay = v),
          ),
        ),
      ];
    }
    return const [];
  }
}
