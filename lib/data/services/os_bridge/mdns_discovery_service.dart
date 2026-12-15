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

/// Cross-platform mDNS discovery backed by `bonsoir` (Android/iOS/macOS/Win/Linux).
class MdnsDiscoveryService implements LanDiscoveryService {
  static const List<String> _serviceTypes = ['_http._tcp', '_smb._tcp'];

  @override
  Stream<List<DiscoveredNas>> scan({
    Duration duration = const Duration(seconds: 6),
  }) async* {
    final found = <String, DiscoveredNas>{};
    final controller = StreamController<List<DiscoveredNas>>();
    final discoveries = <BonsoirDiscovery>[];
    final subs = <StreamSubscription<BonsoirDiscoveryEvent>>[];

    void emitSorted() {
      if (controller.isClosed) return;
      final list = found.values.toList()
        ..sort((a, b) {
          if (a.isLikelyTrueNas != b.isLikelyTrueNas) {
            return a.isLikelyTrueNas ? -1 : 1;
          }
          return a.name.compareTo(b.name);
        });
      controller.add(list);
    }

    Future<void> startType(String type) async {
      try {
        final discovery = BonsoirDiscovery(type: type, printLogs: false);
        discoveries.add(discovery);
        await discovery.initialize();

        final sub = discovery.eventStream?.listen((event) {
          if (event is BonsoirDiscoveryServiceFoundEvent) {
            discovery.serviceResolver.resolveService(event.service);
          } else if (event is BonsoirDiscoveryServiceResolvedEvent) {
            final svc = event.service;
            final address = _pickBestAddress(svc);
            if (address == null) return;

            final lowerName = svc.name.toLowerCase();
            final lowerHost = (svc.hostname ?? '').toLowerCase();
            final likely = lowerName.contains('truenas') ||
                lowerHost.contains('truenas') ||
                lowerName.contains('nas');

            // Filter out noisy non-NAS LAN devices advertised on `_http._tcp`
            // (e.g. printers, IoT casts, random UUID devices), while always
            // keeping SMB file servers and TrueNAS/NAS-named HTTP hosts.
            if (type == '_http._tcp' && !likely) {
              return;
            }

            // Normalize management HTTPS port to 443 when discovered via SMB.
            final mgmtPort = type == '_smb._tcp' ? 443 : (svc.port > 0 ? svc.port : 443);
            final useTls = !(type == '_http._tcp' && mgmtPort == 80);

            found[address] = DiscoveredNas(
              name: svc.name,
              host: address,
              port: mgmtPort,
              serviceType: type,
              isLikelyTrueNas: likely,
              recommendedUseTls: useTls,
            );
            emitSorted();
          }
        });
        if (sub != null) subs.add(sub);
        await discovery.start();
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
      timer.cancel();
      for (final sub in subs) {
        await sub.cancel();
      }
      for (final discovery in discoveries) {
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
    }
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
