/// Strongly-typed DTOs for the Virtualization Console:
/// - KVM Virtual Machines & Devices (`vm.*`, `vm.device.*`)
/// - Experimental TrueNAS 25.10 Incus Instances read-only preview (`virt.instance.query`)
library;

/// Single VM virtual hardware device (`vm.device.query` / embedded in `vm.query`).
class VmDeviceDto {
  const VmDeviceDto({
    required this.id,
    required this.vmId,
    required this.dtype,
    this.order = 1000,
    this.attributes = const {},
  });

  final int id;
  final int vmId;
  final String dtype; // DISK, CDROM, NIC, DISPLAY, RAW, PCI, USB
  final int order;
  final Map<String, dynamic> attributes;

  String get path => attributes['path']?.toString() ?? '';
  String get deviceType => attributes['type']?.toString() ?? '';
  String get mac => attributes['mac']?.toString() ?? '';
  String get nicAttach => attributes['nic_attach']?.toString() ?? '';
  int? get port => (attributes['port'] as num?)?.toInt();
  bool get webEnabled => attributes['web'] as bool? ?? false;
  String get resolution => attributes['resolution']?.toString() ?? '';

  String summaryLine() {
    switch (dtype) {
      case 'DISK':
      case 'RAW':
        return '${path.isNotEmpty ? path : 'Disk'} (${deviceType.isEmpty ? 'VIRTIO' : deviceType})';
      case 'CDROM':
        return path.isNotEmpty ? path : 'ISO CD-ROM';
      case 'NIC':
        return '${nicAttach.isNotEmpty ? nicAttach : 'Auto NIC'} • ${deviceType.isEmpty ? 'VIRTIO' : deviceType}${mac.isNotEmpty ? ' • $mac' : ''}';
      case 'DISPLAY':
        return '${deviceType.isEmpty ? 'VNC' : deviceType} :${port ?? 'auto'}${webEnabled ? ' (noVNC Web)' : ''}';
      default:
        return attributes.isEmpty ? dtype : attributes.toString();
    }
  }

  factory VmDeviceDto.fromJson(Map<String, dynamic> json) {
    final attrs = json['attributes'] is Map
        ? Map<String, dynamic>.from(json['attributes'] as Map)
        : const <String, dynamic>{};
    // TrueNAS 25.10 stores `dtype` inside `attributes['dtype']` (Pydantic
    // discriminated union); also accepts flat top-level `dtype` payloads.
    final rawDtype = attrs['dtype']?.toString().trim().isNotEmpty == true
        ? attrs['dtype'].toString().trim()
        : (json['dtype']?.toString().trim().isNotEmpty == true
            ? json['dtype'].toString().trim()
            : 'DISK');
    return VmDeviceDto(
      id: (json['id'] is num) ? (json['id'] as num).toInt() : 0,
      vmId: (json['vm'] is num) ? (json['vm'] as num).toInt() : 0,
      dtype: rawDtype.toUpperCase(),
      order: (json['order'] is num) ? (json['order'] as num).toInt() : 1000,
      attributes: attrs,
    );
  }
}

/// Full KVM Virtual Machine (`vm.query`).
class VirtualMachineDto {
  const VirtualMachineDto({
    required this.id,
    required this.name,
    this.description = '',
    this.vcpus = 2,
    this.cores = 1,
    this.threads = 1,
    this.memoryMiB = 2048,
    this.bootloader = 'UEFI',
    this.cpuMode = 'HOST-PASSTHROUGH',
    this.cpuModel = '',
    this.autostart = false,
    this.status = 'STOPPED',
    this.pid,
    this.devices = const [],
  });

  final int id;
  final String name;
  final String description;
  final int vcpus;
  final int cores;
  final int threads;
  final int memoryMiB;
  final String bootloader; // UEFI, UEFI_CSM
  final String cpuMode; // HOST-PASSTHROUGH, HOST-MODEL, CUSTOM
  final String cpuModel;
  final bool autostart;
  final String status; // RUNNING, STOPPED, SUSPENDED, ERROR
  final int? pid;
  final List<VmDeviceDto> devices;

  bool get isRunning => status == 'RUNNING';
  bool get isStopped => status == 'STOPPED';
  bool get hasError => status == 'ERROR';
  int get totalLogicalCpus => vcpus * cores * threads;
  bool get hasDisplayDevice => devices.any((d) => d.dtype == 'DISPLAY');

  factory VirtualMachineDto.fromJson(Map<String, dynamic> json) {
    final st = json['status'];
    final stStr = st is Map
        ? (st['state']?.toString() ?? 'STOPPED')
        : (st?.toString() ?? 'STOPPED');
    final pidVal = st is Map ? (st['pid'] as num?)?.toInt() : null;
    final rawDevices = json['devices'];
    final devices = rawDevices is List
        ? rawDevices
            .whereType<Map>()
            .map((e) => VmDeviceDto.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <VmDeviceDto>[];
    return VirtualMachineDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'VM #${json['id'] ?? ''}',
      description: json['description']?.toString() ?? '',
      vcpus: (json['vcpus'] as num?)?.toInt() ?? 1,
      cores: (json['cores'] as num?)?.toInt() ?? 1,
      threads: (json['threads'] as num?)?.toInt() ?? 1,
      memoryMiB: (json['memory'] as num?)?.toInt() ?? 1024,
      bootloader: (json['bootloader']?.toString() ?? 'UEFI').toUpperCase(),
      cpuMode: (json['cpu_mode']?.toString() ?? 'HOST-PASSTHROUGH').toUpperCase(),
      cpuModel: json['cpu_model']?.toString() ?? '',
      autostart: json['autostart'] as bool? ?? false,
      status: stStr.toUpperCase(),
      pid: pidVal,
      devices: devices,
    );
  }
}

/// Host virtualization capabilities (`vm.supports_virtualization`,
/// `vm.get_available_memory`, `vm.maximum_supported_vcpus`, `vm.device.*_choices`).
class VmHostCapabilitiesDto {
  const VmHostCapabilitiesDto({
    this.supportsVirtualization = true,
    this.availableMemoryBytes = 0,
    this.maxSupportedVcpus = 16,
    this.bootloaders = const {'UEFI': 'UEFI', 'UEFI_CSM': 'UEFI-CSM'},
    this.diskChoices = const {},
    this.nicAttachChoices = const {},
  });

  final bool supportsVirtualization;
  final int availableMemoryBytes;
  final int maxSupportedVcpus;
  final Map<String, String> bootloaders;
  final Map<String, String> diskChoices;
  final Map<String, String> nicAttachChoices;

  int get availableMemoryMiB => availableMemoryBytes ~/ (1024 * 1024);
}

/// Experimental TrueNAS 25.10 Incus Instance read-only summary (`virt.instance.query`).
class VirtInstanceReadOnlyDto {
  const VirtInstanceReadOnlyDto({
    required this.id,
    required this.name,
    required this.type,
    required this.status,
    this.autostart = false,
    this.cpu = '',
    this.memoryBytes = 0,
  });

  final String id;
  final String name;
  final String type; // CONTAINER, VM
  final String status; // RUNNING, STOPPED
  final bool autostart;
  final String cpu;
  final int memoryBytes;

  factory VirtInstanceReadOnlyDto.fromJson(Map<String, dynamic> json) {
    return VirtInstanceReadOnlyDto(
      id: json['id']?.toString() ?? json['name']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Instance',
      type: (json['type']?.toString() ?? 'CONTAINER').toUpperCase(),
      status: (json['status']?.toString() ?? 'STOPPED').toUpperCase(),
      autostart: json['autostart'] as bool? ?? false,
      cpu: json['cpu']?.toString() ?? '',
      memoryBytes: (json['memory'] as num?)?.toInt() ?? 0,
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// TrueNAS 27.0+ Production LXC Containers (`container.*` / `lxc.*`)
// ═════════════════════════════════════════════════════════════════════════════

class LxcContainerDeviceDto {
  const LxcContainerDeviceDto({
    required this.id,
    required this.dtype,
    required this.attributes,
  });

  final int id;
  final String dtype; // FILESYSTEM, GPU, NIC, USB
  final Map<String, dynamic> attributes;

  String summaryLabel() {
    return switch (dtype) {
      'FILESYSTEM' =>
        '${attributes['source'] ?? ''} → ${attributes['target'] ?? ''}',
      'GPU' =>
        'GPU ${attributes['gpu_type'] ?? ''} (${attributes['pci_address'] ?? ''})',
      'NIC' =>
        'NIC ${attributes['type'] ?? 'VIRTIO'} → ${attributes['nic_attach'] ?? 'auto'}',
      'USB' => 'USB ${attributes['product'] ?? attributes['device'] ?? '#$id'}',
      _ => '$dtype #$id',
    };
  }

  factory LxcContainerDeviceDto.fromJson(Map<String, dynamic> json) {
    final attrs = json['attributes'] is Map
        ? Map<String, dynamic>.from(json['attributes'] as Map)
        : const <String, dynamic>{};
    return LxcContainerDeviceDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      dtype: (attrs['dtype']?.toString() ??
              json['dtype']?.toString() ??
              'UNKNOWN')
          .toUpperCase(),
      attributes: attrs,
    );
  }
}

class LxcContainerDto {
  const LxcContainerDto({
    required this.id,
    required this.uuid,
    required this.name,
    this.description = '',
    this.cpuset,
    this.memoryMiB,
    this.autostart = true,
    this.time = 'LOCAL',
    this.shutdownTimeout = 90,
    this.dataset = '',
    this.init = '/sbin/init',
    this.defaultNetwork,
    this.devices = const [],
    this.status = 'STOPPED',
    this.pid,
  });

  final int id;
  final String uuid;
  final String name;
  final String description;
  final String? cpuset;
  final int? memoryMiB; // null means host-unlimited
  final bool autostart;
  final String time;
  final int shutdownTimeout;
  final String dataset;
  final String init;
  final String? defaultNetwork;
  final List<LxcContainerDeviceDto> devices;
  final String status; // RUNNING, STOPPED, ERROR
  final int? pid;

  bool get isRunning => status == 'RUNNING';

  factory LxcContainerDto.fromJson(Map<String, dynamic> json) {
    final st = json['status'];
    final stateStr = st is Map
        ? (st['state']?.toString() ?? 'STOPPED')
        : (st?.toString() ?? 'STOPPED');
    final pidVal = st is Map ? (st['pid'] as num?)?.toInt() : null;
    final rawDevices = json['devices'];
    final devices = rawDevices is List
        ? rawDevices
            .whereType<Map>()
            .map(
              (m) => LxcContainerDeviceDto.fromJson(
                Map<String, dynamic>.from(m),
              ),
            )
            .toList(growable: false)
        : const <LxcContainerDeviceDto>[];
    return LxcContainerDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      uuid: json['uuid']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Container',
      description: json['description']?.toString() ?? '',
      cpuset: json['cpuset']?.toString(),
      memoryMiB: (json['memory'] as num?)?.toInt(),
      autostart: json['autostart'] as bool? ?? true,
      time: (json['time']?.toString() ?? 'LOCAL').toUpperCase(),
      shutdownTimeout: (json['shutdown_timeout'] as num?)?.toInt() ?? 90,
      dataset: json['dataset']?.toString() ?? '',
      init: json['init']?.toString() ?? '/sbin/init',
      defaultNetwork: json['default_network']?.toString(),
      devices: devices,
      status: stateStr.toUpperCase(),
      pid: pidVal,
    );
  }
}

class LxcGlobalConfigDto {
  const LxcGlobalConfigDto({
    this.id = 1,
    this.preferredPool,
    this.bridge,
    this.v4Network = '',
    this.v6Network = '',
  });

  final int id;
  final String? preferredPool;
  final String? bridge;
  final String v4Network;
  final String v6Network;

  factory LxcGlobalConfigDto.fromJson(Map<String, dynamic> json) {
    String? nonEmptyOrNull(Object? raw) {
      final s = raw?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return LxcGlobalConfigDto(
      id: (json['id'] as num?)?.toInt() ?? 1,
      preferredPool: nonEmptyOrNull(json['preferred_pool']),
      bridge: nonEmptyOrNull(json['bridge']),
      v4Network: json['v4_network']?.toString() ?? '',
      v6Network: json['v6_network']?.toString() ?? '',
    );
  }
}
