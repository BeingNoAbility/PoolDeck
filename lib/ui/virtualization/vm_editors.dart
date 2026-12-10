import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/virtualization_dtos.dart';
import 'package:pooldeck/data/repositories/virtualization_repository.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';

class _VmPreset {
  const _VmPreset({
    required this.id,
    required this.zhTitle,
    required this.enTitle,
    required this.zhHint,
    required this.enHint,
    required this.defaultName,
    required this.vcpus,
    required this.cores,
    required this.memoryMiB,
    required this.bootloader,
    required this.attachDisplay,
  });

  final String id;
  final String zhTitle;
  final String enTitle;
  final String zhHint;
  final String enHint;
  final String defaultName;
  final int vcpus;
  final int cores;
  final int memoryMiB;
  final String bootloader;
  final bool attachDisplay;
}

const _kVmPresets = <_VmPreset>[
  _VmPreset(
    id: 'haos',
    zhTitle: 'Home Assistant',
    enTitle: 'Home Assistant',
    zhHint: '智能家居中枢推荐：2 vCPU / 4 GiB / UEFI / noVNC',
    enHint: 'Smart Home hub: 2 vCPU / 4 GiB / UEFI / noVNC',
    defaultName: 'HomeAssistant',
    vcpus: 1,
    cores: 2,
    memoryMiB: 4096,
    bootloader: 'UEFI',
    attachDisplay: true,
  ),
  _VmPreset(
    id: 'ubuntu',
    zhTitle: 'Ubuntu Linux',
    enTitle: 'Ubuntu Linux',
    zhHint: '通用 Linux 服务：2 vCPU / 4 GiB / UEFI / VirtIO',
    enHint: 'General Linux server: 2 vCPU / 4 GiB / UEFI / VirtIO',
    defaultName: 'Ubuntu-Server',
    vcpus: 1,
    cores: 2,
    memoryMiB: 4096,
    bootloader: 'UEFI',
    attachDisplay: true,
  ),
  _VmPreset(
    id: 'win11',
    zhTitle: 'Windows 11',
    enTitle: 'Windows 11',
    zhHint: '桌面/办公虚拟机：4 vCPU / 8 GiB / UEFI / noVNC',
    enHint: 'Desktop VM: 4 vCPU / 8 GiB / UEFI / noVNC',
    defaultName: 'Windows11-Desktop',
    vcpus: 1,
    cores: 4,
    memoryMiB: 8192,
    bootloader: 'UEFI',
    attachDisplay: true,
  ),
  _VmPreset(
    id: 'openwrt',
    zhTitle: '软路由 OpenWrt',
    enTitle: 'OpenWrt Router',
    zhHint: '轻量旁路由：2 vCPU / 1 GiB / UEFI / VirtIO 网卡',
    enHint: 'Lightweight gateway: 2 vCPU / 1 GiB / UEFI / VirtIO NIC',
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
        final isZh = Localizations.localeOf(context).languageCode == 'zh';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isZh ? '生成 MAC 失败：$e' : 'MAC generation failed: $e'),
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
      successMessage: isZh
          ? '虚拟机「$name」已创建（含 ${initialDevices.length} 个硬件设备）'
          : 'VM "$name" created with ${initialDevices.length} device(s)',
    );
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
      title: isZh ? '新建 KVM 虚拟机' : 'Create KVM Virtual Machine',
      subtitle: isZh
          ? '选择大白话场景预设一键配齐，也可按需微调虚拟硬件参数'
          : 'Start from a plain-language preset or fine-tune virtual hardware',
      icon: Icons.computer_rounded,
      iconColor: theme.colorScheme.primary,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isZh ? '快捷系统预设' : 'Quick OS Presets',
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
                      label: Text(isZh ? preset.zhTitle : preset.enTitle),
                      selected: _selectedPresetId == preset.id,
                      onSelected: (_) => _applyPreset(preset),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 6),
            Text(
              isZh ? activePreset.zhHint : activePreset.enHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('vm_create_name_field'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '虚拟机名称' : 'VM Name',
                hintText: 'Ubuntu-Server',
              ),
              validator: (v) {
                final text = v?.trim() ?? '';
                if (text.isEmpty) {
                  return isZh ? '请输入虚拟机名称' : 'Please enter a VM name';
                }
                if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(text)) {
                  return isZh
                      ? '仅支持字母、数字、横杠和下划线'
                      : 'Letters, digits, hyphens, and underscores only';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '用途备注（可选）' : 'Description (optional)',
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
                      labelText: isZh ? '虚拟 CPU 插槽' : 'vCPUs',
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      if (n == null || n < 1) {
                        return isZh ? '至少 1' : 'Min 1';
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
                      labelText: isZh ? '核心数' : 'Cores',
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      if (n == null || n < 1) {
                        return isZh ? '至少 1' : 'Min 1';
                      }
                      final vcpus = int.tryParse(_vcpusCtrl.text.trim()) ?? 1;
                      final threads = int.tryParse(_threadsCtrl.text.trim()) ?? 1;
                      if (vcpus * n * threads > caps.maxSupportedVcpus) {
                        return isZh
                            ? '上限 ${caps.maxSupportedVcpus}'
                            : 'Max ${caps.maxSupportedVcpus}';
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
                      labelText: isZh ? '线程数' : 'Threads',
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      if (n == null || n < 1) {
                        return isZh ? '至少 1' : 'Min 1';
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
                labelText: isZh ? '内存大小 (MiB)' : 'Memory (MiB)',
                helperText: caps.availableMemoryMiB > 0
                    ? (isZh
                        ? '宿主机当前可用空闲内存约 ${(caps.availableMemoryMiB / 1024).toStringAsFixed(1)} GiB (${caps.availableMemoryMiB} MiB)'
                        : 'Host available RAM: ~${(caps.availableMemoryMiB / 1024).toStringAsFixed(1)} GiB (${caps.availableMemoryMiB} MiB)')
                    : null,
              ),
              validator: (v) {
                final n = int.tryParse(v?.trim() ?? '');
                if (n == null || n < 256) {
                  return isZh ? '至少需要 256 MiB 内存' : 'Minimum 256 MiB';
                }
                if (caps.availableMemoryMiB > 0 && n > caps.availableMemoryMiB) {
                  return isZh
                      ? '超出宿主机当前空闲内存 (${caps.availableMemoryMiB} MiB)'
                      : 'Exceeds host available RAM (${caps.availableMemoryMiB} MiB)';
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
                labelText: isZh ? '引导固件 (Bootloader)' : 'Bootloader',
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
                  isZh ? '随 TrueNAS 开机自动启动' : 'Start automatically on NAS boot',
                ),
                value: _autostart,
                onChanged: (v) => setState(() => _autostart = v),
              ),
            ),
            const Divider(height: 22),
            Text(
              isZh ? '一步挂载初始虚拟硬件' : 'Initial Virtual Hardware',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _selectedDiskPath,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isZh ? '挂载现有 ZVOL 虚拟磁盘（可选）' : 'Attach existing ZVOL disk (optional)',
              ),
              items: [
                DropdownMenuItem<String>(
                  value: '',
                  child: Text(
                    isZh ? '暂不挂载磁盘（稍后在设备管理中添加）' : 'None for now (attach later)',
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
                labelText: isZh ? '系统安装 ISO 镜像路径（可选）' : 'Installation ISO path (optional)',
                hintText: '/mnt/tank/iso/ubuntu-24.04-live-server-amd64.iso',
              ),
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isZh ? '挂载 VirtIO 虚拟网卡' : 'Attach VirtIO Network Adapter',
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
                    labelText: isZh ? '桥接/绑定物理网卡或网桥' : 'Attach to host NIC / Bridge',
                    helperText: isZh
                        ? '推荐绑定网桥 br0 以让虚拟机与 NAS 宿主机直接互通'
                        : 'Recommended: attach to br0 bridge for VM-to-host communication',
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
                        labelText: isZh ? 'MAC 地址（留空自动生成）' : 'MAC Address (auto if empty)',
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
                      label: Text(isZh ? '随机生成' : 'Random'),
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
                  isZh
                      ? '启用 noVNC 网页显示设备'
                      : 'Attach noVNC Web Display Device',
                ),
                subtitle: Text(
                  isZh
                      ? '开机后可直接点击「网页控制台」远程操作虚拟机屏幕'
                      : 'Allows opening the live web console directly from PoolDeck',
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
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton.icon(
          key: const Key('vm_create_submit_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
          label: Text(isZh ? '预览并创建虚拟机' : 'Preview & Create VM'),
        ),
      ],
    );
  }
}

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
      successMessage: isZh
          ? '虚拟机「${payload['name']}」配置已更新'
          : 'VM "${payload['name']}" updated',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final virtVm = context.watch<VirtualizationViewModel>();
    final bootloaders = virtVm.capabilities.bootloaders.isEmpty
        ? const {'UEFI': 'UEFI', 'UEFI_CSM': 'UEFI-CSM'}
        : virtVm.capabilities.bootloaders;

    return PoolDeckSheetScaffold(
      title: isZh ? '编辑虚拟机配置' : 'Edit Virtual Machine',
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
                labelText: isZh ? '虚拟机名称' : 'VM Name',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? (isZh ? '不能为空' : 'Required') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '备注说明' : 'Description',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _vcpusCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: isZh ? 'vCPU' : 'vCPUs'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _coresCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: isZh ? '核心' : 'Cores'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _threadsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: isZh ? '线程' : 'Threads'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _memoryCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isZh ? '内存 (MiB)' : 'Memory (MiB)',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: bootloaders.containsKey(_bootloader)
                  ? _bootloader
                  : bootloaders.keys.first,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isZh ? '引导模式' : 'Bootloader',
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
                  isZh ? '随 NAS 开机自启' : 'Autostart on boot',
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
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('vm_edit_save_btn'),
          onPressed: (virtVm.isReadOnlySession || virtVm.isBusy) ? null : _submit,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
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
      successMessage: isZh ? '虚拟硬件设备已保存' : 'VM device saved',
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
      successMessage: isZh ? '已解除挂载设备 (${dev.dtype})' : 'Detached ${dev.dtype}',
    );
    if (ok && mounted) {
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final virtVm = context.watch<VirtualizationViewModel>();
    final caps = virtVm.capabilities;

    return PoolDeckSheetScaffold(
      title: isZh ? '虚拟硬件设备管理' : 'VM Hardware Devices',
      subtitle: '${widget.vm.name} · ${_devices.length} ${isZh ? "项设备" : "devices"}',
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
                isZh ? '当前尚未挂载硬件设备。' : 'No virtual devices attached yet.',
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
                      tooltip: isZh ? '编辑' : 'Edit',
                      onPressed: virtVm.isReadOnlySession
                          ? null
                          : () => _startEdit(dev),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                    IconButton(
                      tooltip: isZh ? '移除设备' : 'Remove device',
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
                label: Text(isZh ? '挂载新硬件设备' : 'Attach New Device'),
              ),
            )
          else ...[
            const Divider(height: 20),
            Text(
              _editingDeviceId == null
                  ? (isZh ? '新增硬件设备' : 'Attach Device')
                  : (isZh ? '编辑硬件设备 #$_editingDeviceId' : 'Edit Device #$_editingDeviceId'),
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _dtype,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isZh ? '设备类型' : 'Device Type',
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
                    labelText: isZh ? '选择 ZVOL 磁盘' : 'Select ZVOL Disk',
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
                  labelText: isZh ? '设备路径' : 'Disk Path',
                  hintText: '/dev/zvol/tank/vm-disk',
                ),
              ),
            ] else if (_dtype == 'CDROM') ...[
              TextFormField(
                controller: _pathCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? 'ISO 镜像路径' : 'ISO Image Path',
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
                    labelText: isZh ? '宿主机网卡 / 网桥' : 'Host NIC / Bridge',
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
                  labelText: isZh ? 'MAC 地址' : 'MAC Address',
                ),
              ),
            ] else if (_dtype == 'DISPLAY') ...[
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '开启 noVNC 网页访问' : 'Enable noVNC Web'),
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
                  child: Text(isZh ? '取消' : 'Cancel'),
                ),
                FilledButton(
                  key: const Key('vm_device_save_btn'),
                  onPressed: virtVm.isBusy ? null : _saveDevice,
                  child: Text(isZh ? '预览并保存设备' : 'Preview & Save Device'),
                ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '完成' : 'Done'),
        ),
      ],
    );
  }
}
