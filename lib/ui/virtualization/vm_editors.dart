import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

part 'vm_edit_and_devices_sheets.dart';

class _VmPreset {
  const _VmPreset({
    required this.id,
    required this.defaultName,
    required this.vcpus,
    required this.cores,
    required this.memoryMiB,
    required this.bootloader,
    required this.attachDisplay,
  });

  final String id;
  final String defaultName;
  final int vcpus;
  final int cores;
  final int memoryMiB;
  final String bootloader;
  final bool attachDisplay;

  String title(AppLocalizations l10n) => switch (id) {
        'haos' => 'Home Assistant',
        'ubuntu' => 'Ubuntu Linux',
        'win11' => 'Windows 11',
        'openwrt' => l10n.vmPresetTitleOpenwrt,
        _ => id,
      };

  String hint(AppLocalizations l10n) => switch (id) {
        'haos' => l10n.vmPresetHintHaos,
        'ubuntu' => l10n.vmPresetHintUbuntu,
        'win11' => l10n.vmPresetHintWindows,
        'openwrt' => l10n.vmPresetHintOpenwrt,
        _ => '',
      };
}

const _kVmPresets = <_VmPreset>[
  _VmPreset(
    id: 'haos',
    defaultName: 'HomeAssistant',
    vcpus: 1,
    cores: 2,
    memoryMiB: 4096,
    bootloader: 'UEFI',
    attachDisplay: true,
  ),
  _VmPreset(
    id: 'ubuntu',
    defaultName: 'Ubuntu-Server',
    vcpus: 1,
    cores: 2,
    memoryMiB: 4096,
    bootloader: 'UEFI',
    attachDisplay: true,
  ),
  _VmPreset(
    id: 'win11',
    defaultName: 'Windows11-Desktop',
    vcpus: 1,
    cores: 4,
    memoryMiB: 8192,
    bootloader: 'UEFI',
    attachDisplay: true,
  ),
  _VmPreset(
    id: 'openwrt',
    defaultName: 'OpenWrt-Gateway',
    vcpus: 1,
    cores: 2,
    memoryMiB: 1024,
    bootloader: 'UEFI',
    attachDisplay: false,
  ),
];

/// Dual-track Create Virtual Machine Wizard (`vm.create` + initial `vm.device.create`).
class VmCreateWizardSheet extends StatefulWidget {
  const VmCreateWizardSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 580,
      builder: (_) => const VmCreateWizardSheet(),
    );
  }

  @override
  State<VmCreateWizardSheet> createState() => _VmCreateWizardSheetState();
}

class _VmCreateWizardSheetState extends State<VmCreateWizardSheet> {
  final _formKey = GlobalKey<FormState>();
  String _selectedPresetId = 'ubuntu';

  final _nameCtrl = TextEditingController(text: 'Ubuntu-Server');
  final _descCtrl = TextEditingController();
  final _vcpusCtrl = TextEditingController(text: '1');
  final _coresCtrl = TextEditingController(text: '2');
  final _threadsCtrl = TextEditingController(text: '1');
  final _memoryCtrl = TextEditingController(text: '4096');
  String _bootloader = 'UEFI';
  bool _autostart = false;

  // Optional initial virtual devices
  bool _attachNic = true;
  String _selectedNicAttach = '';
  final _macCtrl = TextEditingController();
  bool _generatingMac = false;

  String _selectedDiskPath = '';
  final _isoPathCtrl = TextEditingController();
  bool _attachDisplay = true;

  @override
  void initState() {
    super.initState();
    final caps = context.read<VirtualizationViewModel>().capabilities;
    if (caps.nicAttachChoices.isNotEmpty) {
      _selectedNicAttach = caps.nicAttachChoices.keys.first;
    }
    if (caps.diskChoices.isNotEmpty) {
      _selectedDiskPath = caps.diskChoices.keys.first;
    }
    if (caps.bootloaders.isNotEmpty &&
        !caps.bootloaders.containsKey(_bootloader)) {
      _bootloader = caps.bootloaders.keys.first;
    }
    // Cap initial preset memory if host has less free memory available.
    if (caps.availableMemoryMiB > 0 && caps.availableMemoryMiB < 4096) {
      final safeMem =
          (caps.availableMemoryMiB ~/ 512) * 512;
      if (safeMem >= 512) {
        _memoryCtrl.text = '$safeMem';
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _vcpusCtrl.dispose();
    _coresCtrl.dispose();
    _threadsCtrl.dispose();
    _memoryCtrl.dispose();
    _macCtrl.dispose();
    _isoPathCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(_VmPreset preset) {
    final caps = context.read<VirtualizationViewModel>().capabilities;
    var mem = preset.memoryMiB;
    if (caps.availableMemoryMiB > 512 && mem > caps.availableMemoryMiB) {
      mem = (caps.availableMemoryMiB ~/ 512) * 512;
    }
    setState(() {
      _selectedPresetId = preset.id;
      _nameCtrl.text = preset.defaultName;
      _vcpusCtrl.text = '${preset.vcpus}';
      _coresCtrl.text = '${preset.cores}';
      _threadsCtrl.text = '1';
      _memoryCtrl.text = '$mem';
      if (caps.bootloaders.containsKey(preset.bootloader)) {
        _bootloader = preset.bootloader;
      }
      _attachDisplay = preset.attachDisplay;
    });
  }

  Future<void> _generateMac() async {
    final vm = context.read<VirtualizationViewModel>();
    if (vm.isReadOnlySession || _generatingMac) return;
    setState(() => _generatingMac = true);
    try {
      final mac = await vm.generateRandomMac();
      if (mounted) {
        setState(() => _macCtrl.text = mac);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).virtMacGenerationFailed((e).toString())),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generatingMac = false);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<VirtualizationViewModel>();
    final name = _nameCtrl.text.trim();
    final vcpus = int.tryParse(_vcpusCtrl.text.trim()) ?? 1;
    final cores = int.tryParse(_coresCtrl.text.trim()) ?? 2;
    final threads = int.tryParse(_threadsCtrl.text.trim()) ?? 1;
    final memoryMiB = int.tryParse(_memoryCtrl.text.trim()) ?? 2048;

    final payload = <String, dynamic>{
      'name': name,
      'description': _descCtrl.text.trim(),
      'vcpus': vcpus,
      'cores': cores,
      'threads': threads,
      'memory': memoryMiB,
      'bootloader': _bootloader,
      'autostart': _autostart,
      'cpu_mode': 'HOST-PASSTHROUGH',
    };

    final initialDevices = <Map<String, dynamic>>[];
    if (_selectedDiskPath.isNotEmpty) {
      initialDevices.add({
        'order': 1001,
        'attributes': {
          'dtype': 'DISK',
          'path': _selectedDiskPath,
          'type': 'VIRTIO',
        },
      });
    }
    if (_isoPathCtrl.text.trim().isNotEmpty) {
      initialDevices.add({
        'order': 1000,
        'attributes': {
          'dtype': 'CDROM',
          'path': _isoPathCtrl.text.trim(),
        },
      });
    }
    if (_attachNic) {
      var mac = _macCtrl.text.trim();
      if (mac.isEmpty && !vm.isReadOnlySession) {
        try {
          mac = await vm.generateRandomMac();
        } catch (_) {}
      }
      if (!mounted) return;
      initialDevices.add({
        'order': 1002,
        'attributes': {
          'dtype': 'NIC',
          'type': 'VIRTIO',
          if (_selectedNicAttach.isNotEmpty) 'nic_attach': _selectedNicAttach,
          if (mac.isNotEmpty) 'mac': mac,
        },
      });
    }
    if (_attachDisplay) {
      // TrueNAS 25.10 requires SPICE for web display access and a non-empty password.
      initialDevices.add({
        'order': 1003,
        'attributes': {
          'dtype': 'DISPLAY',
          'type': 'SPICE',
          'bind': '0.0.0.0',
          'web': true,
          'resolution': '1280x720',
          'password': VirtualizationRepository.generateDisplayPassword(),
        },
      });
    }

    final plan = vm.planSaveVm(
      payload: payload,
      initialDevices: initialDevices,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveVm(
          payload: payload,
          initialDevices: initialDevices,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Failed to create VM');
        }
      },
      successMessage: AppLocalizations.of(context).virtVmCreatedWithDeviceS((name).toString(), (initialDevices.length).toString()),
    );
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = context.watch<VirtualizationViewModel>();
    final caps = vm.capabilities;
    final activePreset = _kVmPresets.firstWhere(
      (p) => p.id == _selectedPresetId,
      orElse: () => _kVmPresets.first,
    );

    final bootloaderItems = caps.bootloaders.isEmpty
        ? const {'UEFI': 'UEFI', 'UEFI_CSM': 'UEFI-CSM'}
        : caps.bootloaders;

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).virtCreateKvmVirtualMachine,
      subtitle: AppLocalizations.of(context).virtStartFromAPlainLanguage,
      icon: Icons.computer_rounded,
      iconColor: theme.colorScheme.primary,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppLocalizations.of(context).virtQuickOsPresets,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _kVmPresets
                  .map(
                    (preset) => ChoiceChip(
                      key: Key('vm_preset_${preset.id}'),
                      label: Text(preset.title(AppLocalizations.of(context))),
                      selected: _selectedPresetId == preset.id,
                      onSelected: (_) => _applyPreset(preset),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 6),
            Text(
              activePreset.hint(AppLocalizations.of(context)),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('vm_create_name_field'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtVmName,
                hintText: 'Ubuntu-Server',
              ),
              validator: (v) {
                final text = v?.trim() ?? '';
                if (text.isEmpty) {
                  return AppLocalizations.of(context).virtPleaseEnterAVmName;
                }
                if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(text)) {
                  return AppLocalizations.of(context).virtLettersDigitsHyphensAndUnderscores;
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtDescriptionOptional,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('vm_create_vcpus_field'),
                    controller: _vcpusCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).virtVcpus,
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      if (n == null || n < 1) {
                        return AppLocalizations.of(context).virtMin1;
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    key: const Key('vm_create_cores_field'),
                    controller: _coresCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).virtCores,
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      if (n == null || n < 1) {
                        return AppLocalizations.of(context).virtMin1;
                      }
                      final vcpus = int.tryParse(_vcpusCtrl.text.trim()) ?? 1;
                      final threads = int.tryParse(_threadsCtrl.text.trim()) ?? 1;
                      if (vcpus * n * threads > caps.maxSupportedVcpus) {
                        return AppLocalizations.of(context).virtMax((caps.maxSupportedVcpus).toString());
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _threadsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).virtThreads,
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      if (n == null || n < 1) {
                        return AppLocalizations.of(context).virtMin1;
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('vm_create_memory_field'),
              controller: _memoryCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtMemoryMib,
                helperText: caps.availableMemoryMiB > 0
                    ? (AppLocalizations.of(context).virtHostAvailableRamGibMib(((caps.availableMemoryMiB / 1024).toStringAsFixed(1)).toString(), (caps.availableMemoryMiB).toString()))
                    : null,
              ),
              validator: (v) {
                final n = int.tryParse(v?.trim() ?? '');
                if (n == null || n < 256) {
                  return AppLocalizations.of(context).virtMinimum256Mib;
                }
                if (caps.availableMemoryMiB > 0 && n > caps.availableMemoryMiB) {
                  return AppLocalizations.of(context).virtExceedsHostAvailableRamMib((caps.availableMemoryMiB).toString());
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: bootloaderItems.containsKey(_bootloader)
                  ? _bootloader
                  : bootloaderItems.keys.first,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtBootloader,
              ),
              items: bootloaderItems.entries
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
                  AppLocalizations.of(context).virtStartAutomaticallyOnNasBoot,
                ),
                value: _autostart,
                onChanged: (v) => setState(() => _autostart = v),
              ),
            ),
            const Divider(height: 22),
            Text(
              AppLocalizations.of(context).virtInitialVirtualHardware,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _selectedDiskPath,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtAttachExistingZvolDiskOptional,
              ),
              items: [
                DropdownMenuItem<String>(
                  value: '',
                  child: Text(
                    AppLocalizations.of(context).virtNoneForNowAttachLater,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ...caps.diskChoices.entries.map(
                  (e) => DropdownMenuItem<String>(
                    value: e.key,
                    child: Text(
                      '${e.value} (${e.key})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _selectedDiskPath = v ?? ''),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _isoPathCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).virtInstallationIsoPathOptional,
                hintText: '/mnt/tank/iso/ubuntu-24.04-live-server-amd64.iso',
              ),
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  AppLocalizations.of(context).virtAttachVirtioNetworkAdapter,
                ),
                value: _attachNic,
                onChanged: (v) => setState(() => _attachNic = v),
              ),
            ),
            if (_attachNic) ...[
              if (caps.nicAttachChoices.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: caps.nicAttachChoices.containsKey(_selectedNicAttach)
                      ? _selectedNicAttach
                      : caps.nicAttachChoices.keys.first,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).virtAttachToHostNicBridge,
                    helperText: AppLocalizations.of(context).virtRecommendedAttachToBr0Bridge,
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('vm_create_mac_field'),
                      controller: _macCtrl,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).virtMacAddressAutoIfEmpty,
                        hintText: '00:a0:98:xx:xx:xx',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: OutlinedButton.icon(
                      key: const Key('vm_random_mac_btn'),
                      onPressed: (vm.isReadOnlySession || _generatingMac)
                          ? null
                          : _generateMac,
                      icon: const Icon(Icons.casino_outlined, size: 16),
                      label: Text(AppLocalizations.of(context).virtRandom),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  AppLocalizations.of(context).virtAttachNovncWebDisplayDevice,
                ),
                subtitle: Text(
                  AppLocalizations.of(context).virtAllowsOpeningTheLiveWeb,
                ),
                value: _attachDisplay,
                onChanged: (v) => setState(() => _attachDisplay = v),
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
          key: const Key('vm_create_submit_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
          label: Text(AppLocalizations.of(context).virtPreviewCreateVm),
        ),
      ],
    );
  }
}

