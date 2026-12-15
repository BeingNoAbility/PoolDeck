/// Canonical immutable value object representing a TrueNAS network endpoint
/// (`host` + `port`).
///
/// Replaces scattered ad-hoc `_splitHostPort` and string interpolations across
/// Onboarding, Saved Servers, Tailscale Remote Access, and Endpoint Resolution
/// so custom ports (e.g. `:28443`) are NEVER silently dropped when saving,
/// displaying, or reconnecting.
class EndpointAddress {
  const EndpointAddress({
    required this.host,
    required this.port,
  });

  final String host;
  final int port;

  /// Parses raw user input such as:
  /// - `192.168.1.50`
  /// - `192.168.1.50:18443`
  /// - `https://nas.tailnet.ts.net:28443/ui`
  /// - `wss://truenas.local:8443/api/current`
  /// - `[fd7a:115c:a1e0::1]:28443`
  /// - `[fd7a:115c:a1e0::1]`
  ///
  /// Returns `null` when [raw] has no host component.
  static EndpointAddress? tryParse(
    String raw, {
    required int defaultPort,
  }) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;

    // Strip optional scheme and any path/query/fragment suffix.
    final schemeMatch = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').firstMatch(cleaned);
    if (schemeMatch != null) {
      cleaned = cleaned.substring(schemeMatch.end);
    }
    final slashIdx = cleaned.indexOf('/');
    if (slashIdx >= 0) {
      cleaned = cleaned.substring(0, slashIdx);
    }
    final queryIdx = cleaned.indexOf('?');
    if (queryIdx >= 0) {
      cleaned = cleaned.substring(0, queryIdx);
    }
    cleaned = cleaned.trim();
    if (cleaned.isEmpty) return null;

    // Bracketed IPv6 literal: `[::1]` or `[::1]:28443`
    if (cleaned.startsWith('[')) {
      final closeIdx = cleaned.indexOf(']');
      if (closeIdx <= 1) return null;
      final ipv6Host = cleaned.substring(1, closeIdx).trim();
      if (ipv6Host.isEmpty) return null;
      final rest = cleaned.substring(closeIdx + 1).trim();
      if (rest.startsWith(':')) {
        final parsed = int.tryParse(rest.substring(1));
        if (parsed != null && parsed >= 1 && parsed <= 65535) {
          return EndpointAddress(host: ipv6Host, port: parsed);
        }
      }
      return EndpointAddress(host: ipv6Host, port: defaultPort);
    }

    // Bare IPv6 address (contains multiple colons without brackets)
    final firstColon = cleaned.indexOf(':');
    final lastColon = cleaned.lastIndexOf(':');
    if (firstColon != -1 && firstColon != lastColon) {
      return EndpointAddress(host: cleaned, port: defaultPort);
    }

    // Standard IPv4 / hostname with optional `:port`
    if (lastColon > 0) {
      final hostPart = cleaned.substring(0, lastColon).trim();
      final portPart = cleaned.substring(lastColon + 1).trim();
      final parsedPort = int.tryParse(portPart);
      if (hostPart.isNotEmpty &&
          parsedPort != null &&
          parsedPort >= 1 &&
          parsedPort <= 65535) {
        return EndpointAddress(host: hostPart, port: parsedPort);
      }
    }

    return EndpointAddress(host: cleaned, port: defaultPort);
  }

  /// Non-null convenience parser falling back to raw trimmed host if input is
  /// non-empty.
  static EndpointAddress parse(
    String raw, {
    required int defaultPort,
  }) {
    return tryParse(raw, defaultPort: defaultPort) ??
        EndpointAddress(host: raw.trim(), port: defaultPort);
  }

  /// Extracts the bare host (IPv4, IPv6 without brackets, or hostname) from a
  /// `host`, `host:port`, `[ipv6]`, or `[ipv6]:port` string without breaking
  /// IPv6 colons (unlike naive `.split(':').first`).
  static String extractHost(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return tryParse(trimmed, defaultPort: 443)?.host ?? trimmed;
  }

  /// Formats `host` or `host:port`, omitting ONLY the canonical default port
  /// (`443` when [useTls] is true, `80` when [useTls] is false).
  String format({required bool useTls}) {
    final cleanHost = host.trim();
    if (cleanHost.isEmpty) return '';
    final defaultPort = useTls ? 443 : 80;
    final isIpv6 = cleanHost.contains(':');
    if (port == defaultPort || port <= 0) {
      return isIpv6 ? '[$cleanHost]' : cleanHost;
    }
    return isIpv6 ? '[$cleanHost]:$port' : '$cleanHost:$port';
  }

  /// Convenience static formatter for persisted `(host, port)` pairs.
  static String formatHostPort(
    String host,
    int port, {
    required bool useTls,
  }) {
    return EndpointAddress(host: host, port: port).format(useTls: useTls);
  }

  @override
  bool operator ==(Object other) =>
      other is EndpointAddress && other.host == host && other.port == port;

  @override
  int get hashCode => Object.hash(host, port);

  @override
  String toString() => format(useTls: true);
}
