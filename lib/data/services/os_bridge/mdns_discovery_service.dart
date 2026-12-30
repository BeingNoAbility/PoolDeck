import 'dart:async';
import 'dart:developer' as developer;

import 'package:bonsoir/bonsoir.dart';

/// A candidate NAS discovered on the local network via mDNS / DNS-SD.
class DiscoveredNas {
  const DiscoveredNas({
    required this.name,
    required this.host,
    required this.port,
    required this.serviceType,
    this.isLikelyTrueNas = false,
    this.recommendedUseTls = true,
  });

  final String name;
  final String host;
  final int port;
  final String serviceType;
  final bool isLikelyTrueNas;
  final bool recommendedUseTls;
}

abstract interface class LanDiscoveryService {
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  });
}

/// Factory hook for creating a [BonsoirDiscovery] instance per service type
/// (overridable in deterministic unit tests).
typedef BonsoirDiscoveryFactory = BonsoirDiscovery Function(String type);

/// Cross-platform mDNS discovery backed by `bonsoir` (Android/iOS/macOS/Win/Linux).
class MdnsDiscoveryService implements LanDiscoveryService {
  MdnsDiscoveryService({
    BonsoirDiscoveryFactory? discoveryFactory,
  }) : _discoveryFactory = discoveryFactory ?? _defaultDiscoveryFactory;

  static const List<String> _serviceTypes = ['_http._tcp', '_smb._tcp'];

  static BonsoirDiscovery _defaultDiscoveryFactory(String type) =>
      BonsoirDiscovery(type: type, printLogs: false);

  final BonsoirDiscoveryFactory _discoveryFactory;

  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) async* {
    final found = <String, DiscoveredNas>{};
    final controller = StreamController<List<DiscoveredNas>>();
    final discoveries = <BonsoirDiscovery>[];
    final subs = <StreamSubscription<BonsoirDiscoveryEvent>>[];
    var cancelled = false;

    void emitSorted() {
      if (cancelled || controller.isClosed) return;
      final list = found.values.toList()
        ..sort((a, b) {
          if (a.isLikelyTrueNas != b.isLikelyTrueNas) {
            return a.isLikelyTrueNas ? -1 : 1;
          }
          return a.name.compareTo(b.name);
        });
      controller.add(list);
    }

    Future<void> safeStop(BonsoirDiscovery discovery) async {
      try {
        await discovery.stop();
      } catch (e) {
        developer.log(
          'mDNS discovery stop cleanup failed.',
          name: 'pooldeck.mdns',
          error: e,
        );
      }
    }

    Future<void> startType(String type) async {
      try {
        if (cancelled || controller.isClosed) return;
        final discovery = _discoveryFactory(type);
        discoveries.add(discovery);
        await discovery.initialize();
        if (cancelled || controller.isClosed) {
          await safeStop(discovery);
          return;
        }

        final sub = discovery.eventStream?.listen((event) {
          if (cancelled || controller.isClosed) return;
          if (event is BonsoirDiscoveryServiceFoundEvent) {
            discovery.serviceResolver.resolveService(event.service);
          } else if (event is BonsoirDiscoveryServiceResolvedEvent) {
            final nas = _buildDiscoveredNas(type, event.service);
            if (nas == null) return;
            found[nas.host] = nas;
            emitSorted();
          }
        });
        if (sub != null) {
          if (cancelled || controller.isClosed) {
            await sub.cancel();
            await safeStop(discovery);
            return;
          }
          subs.add(sub);
        }
        await discovery.start();
        if (cancelled || controller.isClosed) {
          await sub?.cancel();
          await safeStop(discovery);
        }
      } catch (e) {
        developer.log(
          'mDNS discovery start failed for $type (multicast may be restricted).',
          name: 'pooldeck.mdns',
          error: e,
        );
      }
    }

    for (final type in _serviceTypes) {
      unawaited(startType(type));
    }

    final timer = Timer(duration, () {
      if (!controller.isClosed) {
        controller.close();
      }
    });

    try {
      await for (final batch in controller.stream) {
        yield batch;
      }
    } finally {
      cancelled = true;
      timer.cancel();
      if (!controller.isClosed) {
        await controller.close();
      }
      for (final sub in List.of(subs)) {
        await sub.cancel();
      }
      for (final discovery in List.of(discoveries)) {
        await safeStop(discovery);
      }
    }
  }

  DiscoveredNas? _buildDiscoveredNas(String type, BonsoirService svc) {
    final address = _pickBestAddress(svc);
    if (address == null) return null;

    final lowerName = svc.name.toLowerCase();
    final lowerHost = (svc.hostname ?? '').toLowerCase();
    final likely = lowerName.contains('truenas') ||
        lowerHost.contains('truenas') ||
        lowerName.contains('nas');

    // Filter out noisy non-NAS LAN devices advertised on `_http._tcp`
    // (e.g. printers, IoT casts, random UUID devices), while always
    // keeping SMB file servers and TrueNAS/NAS-named HTTP hosts.
    if (type == '_http._tcp' && !likely) {
      return null;
    }

    // Normalize management HTTPS port to 443 when discovered via SMB.
    final mgmtPort =
        type == '_smb._tcp' ? 443 : (svc.port > 0 ? svc.port : 443);
    final useTls = !(type == '_http._tcp' && mgmtPort == 80);

    return DiscoveredNas(
      name: svc.name,
      host: address,
      port: mgmtPort,
      serviceType: type,
      isLikelyTrueNas: likely,
      recommendedUseTls: useTls,
    );
  }

  String? _pickBestAddress(BonsoirService service) {
    // Prefer IPv4 addresses over link-local IPv6, falling back to mDNS hostname.
    for (final addr in service.hostAddresses) {
      if (!addr.contains(':')) {
        return addr;
      }
    }
    if (service.hostname != null && service.hostname!.isNotEmpty) {
      return service.hostname!.endsWith('.')
          ? service.hostname!.substring(0, service.hostname!.length - 1)
          : service.hostname;
    }
    return service.hostAddresses.isNotEmpty ? service.hostAddresses.first : null;
  }
}
