part of 'vm_editors.dart';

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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
    final plan = virtVm.planSaveVm(
      vmId: widget.vm.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await virtVm.saveVm(vmId: widget.vm.id, payload: payload);
        if (!saved) {
          throw Exception(virtVm.lastActionError ?? 'Failed to update VM');
        }
      },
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

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).virtEditVirtualMachine,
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
                  (v?.trim().isEmpty ?? true) ? (AppLocalizations.of(context).opsRequired2ee) : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsDescription255,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _vcpusCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).virtVcpusad0b),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _coresCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).virtCores8c42),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _threadsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).virtThreadsbb12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _memoryCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtMemoryMib2406,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: bootloaders.containsKey(_bootloader)
                  ? _bootloader
                  : bootloaders.keys.first,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtBootloaderc0d7,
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
                  AppLocalizations.of(context).virtAutostartOnBoota6db,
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
          onPressed: (virtVm.isReadOnlySession || virtVm.isBusy) ? null : _submit,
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
        if (_selectedNicAttach.isNotEmpty) {
          attrs['nic_attach'] = _selectedNicAttach;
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

    final plan = virtVm.planSaveVmDevice(
      deviceId: _editingDeviceId,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await virtVm.saveVmDevice(
          deviceId: _editingDeviceId,
          payload: payload,
        );
        if (!saved) {
          throw Exception(virtVm.lastActionError ?? 'Failed to save device');
        }
      },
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final virtVm = context.read<VirtualizationViewModel>();
    final plan = virtVm.planDeleteVmDevice(device: dev, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final deleted = await virtVm.deleteVmDevice(dev.id);
        if (!deleted) {
          throw Exception(virtVm.lastActionError ?? 'Failed to remove device');
        }
      },
      successMessage: AppLocalizations.of(context).virtDetached((dev.dtype).toString()),
    );
    if (ok && mounted) {
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final virtVm = context.watch<VirtualizationViewModel>();
    final caps = virtVm.capabilities;

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).virtVmHardwareDevices,
      subtitle: '${widget.vm.name} · ${_devices.length} ${AppLocalizations.of(context).virtDevices7281}',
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
                AppLocalizations.of(context).virtNoVirtualDevicesAttachedYet,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ..._devices.map(
              (dev) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.semanticColors.cardBorder),
                  color: theme.colorScheme.surfaceContainerLowest,
                ),
                child: Row(
                  children: [
                    SoftBadgePill(
                      label: dev.dtype,
                      color: theme.colorScheme.primary,
                    ),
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
                      tooltip: AppLocalizations.of(context).acctEdit,
                      onPressed: virtVm.isReadOnlySession
                          ? null
                          : () => _startEdit(dev),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                    IconButton(
                      tooltip: AppLocalizations.of(context).virtRemoveDevice,
                      onPressed: virtVm.isReadOnlySession
                          ? null
                          : () => _deleteDevice(dev),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (!_showAddForm)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('vm_device_add_toggle_btn'),
                onPressed: virtVm.isReadOnlySession
                    ? null
                    : () => setState(() {
                          _showAddForm = true;
                          _editingDeviceId = null;
                          _dtype = 'DISK';
                          _deviceSubtype = 'VIRTIO';
                        }),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(AppLocalizations.of(context).virtAttachNewDevice),
              ),
            )
          else ...[
            const Divider(height: 20),
            Text(
              _editingDeviceId == null
                  ? (AppLocalizations.of(context).virtAttachDevice)
                  : (AppLocalizations.of(context).virtEditDevice((_editingDeviceId).toString())),
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _dtype,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtDeviceType,
              ),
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
            if (_dtype == 'DISK' || _dtype == 'RAW') ...[
              if (caps.diskChoices.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: caps.diskChoices.containsKey(_selectedDiskChoice)
                      ? _selectedDiskChoice
                      : caps.diskChoices.keys.first,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).virtSelectZvolDisk,
                  ),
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
                  labelText: AppLocalizations.of(context).virtDiskPath,
                  hintText: '/dev/zvol/tank/vm-disk',
                ),
              ),
            ] else if (_dtype == 'CDROM') ...[
              TextFormField(
                controller: _pathCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).virtIsoImagePath,
                  hintText: '/mnt/tank/iso/installer.iso',
                ),
              ),
            ] else if (_dtype == 'NIC') ...[
              if (caps.nicAttachChoices.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: caps.nicAttachChoices.containsKey(_selectedNicAttach)
                      ? _selectedNicAttach
                      : caps.nicAttachChoices.keys.first,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).virtHostNicBridge,
                  ),
                  items: caps.nicAttachChoices.entries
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
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).virtMacAddress,
                ),
              ),
            ] else if (_dtype == 'DISPLAY') ...[
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).virtEnableNovncWeb),
                  value: _webDisplay,
                  onChanged: (v) => setState(() => _webDisplay = v),
                ),
              ),
            ],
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
                  child: Text(AppLocalizations.of(context).tofuCancel),
                ),
                FilledButton(
                  key: const Key('vm_device_save_btn'),
                  onPressed: virtVm.isBusy ? null : _saveDevice,
                  child: Text(AppLocalizations.of(context).virtPreviewSaveDevice),
                ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).extStDone),
        ),
      ],
    );
  }
}
