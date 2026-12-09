import 'dart:io';

import 'package:pooldeck/data/models/server_profile.dart';

/// Abstraction for fast TCP reachability checks (injectable for unit testing).
typedef TcpReachabilityProbe = Future<bool> Function(
  String host,
  int port,
  Duration timeout,
);

Future<bool> defaultTcpReachabilityProbe(
  String host,
  int port,
  Duration timeout,
) async {
  try {
    final socket = await Socket.connect(host, port, timeout: timeout);
    socket.destroy();
    return true;
  } catch (_) {
    return false;
  }
}

/// Resolves the best endpoint for a [NasServerProfile]:
/// 1. Demo profiles resolve directly to their local loopback sandbox.
/// 2. Regular profiles try LAN first with a short timeout (1.5s); if unreachable
///    and a remote endpoint (e.g. Tailscale MagicDNS/IP) is configured, fail over
///    seamlessly to the encrypted remote endpoint.
class EndpointResolver {
  EndpointResolver({
    this.probe = defaultTcpReachabilityProbe,
    this.lanProbeTimeout = const Duration(milliseconds: 1500),
    this.remoteProbeTimeout = const Duration(milliseconds: 3000),
  });

  final TcpReachabilityProbe probe;
  final Duration lanProbeTimeout;
  final Duration remoteProbeTimeout;

  Future<ResolvedEndpoint> resolve(NasServerProfile profile) async {
    if (profile.isDemo) {
      return ResolvedEndpoint(
        wsUri: profile.buildWebSocketUri(useRemote: false),
        nativeWebUiUri: profile.buildNativeWebUiUri(useRemote: false),
        type: ActiveEndpointType.demo,
        displayHost: '${profile.lanHost}:${profile.lanPort}',
      );
    }

    final hasRemote =
        profile.remoteHost != null && profile.remoteHost!.trim().isNotEmpty;

    final lanReachable = await probe(
      profile.lanHost,
      profile.lanPort,
      lanProbeTimeout,
    );

    if (lanReachable || !hasRemote) {
      return ResolvedEndpoint(
        wsUri: profile.buildWebSocketUri(useRemote: false),
        nativeWebUiUri: profile.buildNativeWebUiUri(useRemote: false),
        type: ActiveEndpointType.lan,
        displayHost: profile.lanHost,
      );
    }

    final remoteReachable = await probe(
      profile.remoteHost!.trim(),
      profile.remotePort,
      remoteProbeTimeout,
    );

    if (remoteReachable) {
      return ResolvedEndpoint(
        wsUri: profile.buildWebSocketUri(useRemote: true),
        nativeWebUiUri: profile.buildNativeWebUiUri(useRemote: true),
        type: ActiveEndpointType.remote,
        displayHost: profile.remoteHost!.trim(),
      );
    }

    // Neither probe answered cleanly: still attempt LAN so concrete error surfaces.
    return ResolvedEndpoint(
      wsUri: profile.buildWebSocketUri(useRemote: false),
      nativeWebUiUri: profile.buildNativeWebUiUri(useRemote: false),
      type: ActiveEndpointType.lan,
      displayHost: profile.lanHost,
    );
  }
}
