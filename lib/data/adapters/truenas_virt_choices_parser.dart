/// Pure Dart parsers for TrueNAS virtualization choice endpoints across
/// TrueNAS 25.10 (flat maps) and TrueNAS 27.0+ (grouped NIC maps and `[AUTO]`
/// managed LXC bridge sentinels).
library;

/// Returns `true` when [key] is TrueNAS 27.0's `[AUTO]` managed LXC bridge
/// sentinel (case- and whitespace-insensitive).
bool isAutoLxcBridgeKey(String key) => key.trim().toUpperCase() == '[AUTO]';

/// Normalizes `vm.device.nic_attach_choices` responses across TrueNAS versions
/// into a clean `<interfaceName, displayLabel>` map where every key is the
/// exact host interface name expected by `vm.device.create` / `vm.device.update`.
///
/// Supports:
/// - TrueNAS 25.10 flat format: `{"enp0s4": "enp0s4"}` or
///   `{"br0": "br0 (BRIDGE)", "enp0s4": "enp0s4 (PHYSICAL)"}`
/// - TrueNAS 27.0 grouped format:
///   `{"BRIDGE": ["br0"], "MACVLAN": ["enp0s4", "enp0s5"]}` (or nested maps).
///
/// Bridge interfaces are listed first so VM creators default to bridged
/// networking whenever a host bridge exists.
Map<String, String> parseNicAttachChoices(dynamic raw) {
  if (raw is! Map || raw.isEmpty) return const <String, String>{};

  final isGrouped = raw.values.any((v) => v is List || v is Map);
  if (!isGrouped) {
    final flat = <String, String>{};
    raw.forEach((k, v) {
      final iface = k.toString().trim();
      if (iface.isEmpty) return;
      final label = v?.toString().trim() ?? '';
      flat[iface] = label.isEmpty ? iface : label;
    });
    return flat;
  }

  final orderedGroupEntries = <MapEntry<dynamic, dynamic>>[];
  final macvlanEntries = <MapEntry<dynamic, dynamic>>[];
  final otherEntries = <MapEntry<dynamic, dynamic>>[];

  for (final entry in raw.entries) {
    final groupKey = entry.key.toString().trim().toUpperCase();
    if (groupKey == 'BRIDGE') {
      orderedGroupEntries.add(entry);
    } else if (groupKey == 'MACVLAN') {
      macvlanEntries.add(entry);
    } else {
      otherEntries.add(entry);
    }
  }
  orderedGroupEntries
    ..addAll(macvlanEntries)
    ..addAll(otherEntries);

  final out = <String, String>{};
  for (final entry in orderedGroupEntries) {
    final rawGroup = entry.key.toString().trim();
    final groupLabel = _displayGroupLabel(rawGroup);
    final value = entry.value;

    if (value is List) {
      for (final item in value) {
        final iface = item?.toString().trim() ?? '';
        if (iface.isEmpty) continue;
        out.putIfAbsent(
          iface,
          () => groupLabel.isEmpty ? iface : '$iface ($groupLabel)',
        );
      }
    } else if (value is Map) {
      value.forEach((k, v) {
        final iface = k.toString().trim();
        if (iface.isEmpty) return;
        final rawLabel = v?.toString().trim() ?? '';
        final label = (rawLabel.isNotEmpty && rawLabel != iface)
            ? rawLabel
            : (groupLabel.isEmpty ? iface : '$iface ($groupLabel)');
        out.putIfAbsent(iface, () => label);
      });
    } else if (rawGroup.isNotEmpty) {
      final label = value?.toString().trim() ?? '';
      out.putIfAbsent(rawGroup, () => label.isEmpty ? rawGroup : label);
    }
  }

  return out;
}

String _displayGroupLabel(String rawGroup) {
  final upper = rawGroup.trim().toUpperCase();
  return switch (upper) {
    'BRIDGE' => 'Bridge',
    'MACVLAN' => 'MACVLAN',
    _ => rawGroup.trim(),
  };
}
