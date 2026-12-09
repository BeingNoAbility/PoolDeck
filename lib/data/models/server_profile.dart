import 'package:pooldeck/data/models/endpoint_address.dart';

/// Connection path currently active for a TrueNAS session.
enum ActiveEndpointType {
  lan,
  remote,
  demo,
}

/// Active privilege & safety mode for the current PoolDeck session.
enum SessionAccessMode {
  /// Full administrative management (all writes still pass through Dry-Run).
  fullAdmin,

  /// Client-enforced Read-Only Inspection Mode: transport whitelist blocks all
  /// write RPCs; user may unlock to [fullAdmin] at any time.
  clientReadOnly,

  /// Server-enforced TrueNAS RBAC Read-Only account (e.g. `READONLY_ADMIN`);
  /// cannot be unlocked client-side.
  serverReadOnly,
}

extension SessionAccessModeX on SessionAccessMode {
  bool get isReadOnly => this != SessionAccessMode.fullAdmin;
  bool get canUnlockToAdmin => this == SessionAccessMode.clientReadOnly;
}

/// Persisted metadata for a saved TrueNAS server (no secrets stored here).
///
/// API keys and TOFU SHA-256 certificate fingerprints are stored separately
/// inside the platform keychain via [SecureVaultService].
class NasServerProfile {
  const NasServerProfile({
    required this.id,
    required this.name,
    required this.lanHost,
    this.lanPort = 443,
    this.remoteHost,
    this.remotePort = 443,
    this.useTls = true,
    this.isDemo = false,
    this.defaultReadOnly = false,
    this.username,
    this.apiKeyId,
    this.lastConnectedAt,
  });

  final String id;
  final String name;
  final String lanHost;
  final int lanPort;
  final String? remoteHost;
  final int remotePort;
  final bool useTls;
  final bool isDemo;
  final bool defaultReadOnly;
  final String? username;

  /// TrueNAS `api_key.create` numeric ID so PoolDeck can cleanly revoke the
  /// minted key via `api_key.delete` when the profile is deleted or unlinked.
  final int? apiKeyId;
  final DateTime? lastConnectedAt;

  Uri get lanWsUri => buildWebSocketUri(useRemote: false);

  Uri? get remoteWsUri =>
      (remoteHost != null && remoteHost!.trim().isNotEmpty)
          ? buildWebSocketUri(useRemote: true)
          : null;

  /// Canonical user-facing LAN `host` or `host:port` (omits only default 443/80).
  String get lanDisplayAddress =>
      EndpointAddress.formatHostPort(lanHost, lanPort, useTls: useTls);

  /// Canonical user-facing Remote `host` or `host:port`, or `null` when unset.
  String? get remoteDisplayAddress {
    final host = remoteHost?.trim();
    if (host == null || host.isEmpty) return null;
    return EndpointAddress.formatHostPort(host, remotePort, useTls: useTls);
  }

  Uri buildWebSocketUri({required bool useRemote}) {
    final host = useRemote && remoteHost != null && remoteHost!.isNotEmpty
        ? remoteHost!
        : lanHost;
    final port = useRemote && remoteHost != null && remoteHost!.isNotEmpty
        ? remotePort
        : lanPort;
    final scheme = useTls ? 'wss' : 'ws';
    return Uri(
      scheme: scheme,
      host: host,
      port: port,
      path: '/api/current',
    );
  }

  Uri buildNativeWebUiUri({required bool useRemote, String path = '/'}) {
    final host = useRemote && remoteHost != null && remoteHost!.isNotEmpty
        ? remoteHost!
        : lanHost;
    final port = useRemote && remoteHost != null && remoteHost!.isNotEmpty
        ? remotePort
        : lanPort;
    final scheme = useTls ? 'https' : 'http';
    final isDefaultPort =
        (scheme == 'https' && port == 443) || (scheme == 'http' && port == 80);
    return Uri(
      scheme: scheme,
      host: host,
      port: isDefaultPort ? null : port,
      path: path,
    );
  }

  NasServerProfile copyWith({
    String? id,
    String? name,
    String? lanHost,
    int? lanPort,
    String? remoteHost,
    int? remotePort,
    bool? useTls,
    bool? isDemo,
    bool? defaultReadOnly,
    String? username,
    int? apiKeyId,
    DateTime? lastConnectedAt,
  }) {
    return NasServerProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      lanHost: lanHost ?? this.lanHost,
      lanPort: lanPort ?? this.lanPort,
      remoteHost: remoteHost ?? this.remoteHost,
      remotePort: remotePort ?? this.remotePort,
      useTls: useTls ?? this.useTls,
      isDemo: isDemo ?? this.isDemo,
      defaultReadOnly: defaultReadOnly ?? this.defaultReadOnly,
      username: username ?? this.username,
      apiKeyId: apiKeyId ?? this.apiKeyId,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
    );
  }

  factory NasServerProfile.fromJson(Map<String, dynamic> json) {
    return NasServerProfile(
      id: json['id'] as String,
      name: json['name'] as String,
      lanHost: json['lanHost'] as String,
      lanPort: (json['lanPort'] as num?)?.toInt() ?? 443,
      remoteHost: json['remoteHost'] as String?,
      remotePort: (json['remotePort'] as num?)?.toInt() ?? 443,
      useTls: json['useTls'] as bool? ?? true,
      isDemo: json['isDemo'] as bool? ?? false,
      defaultReadOnly: json['defaultReadOnly'] as bool? ?? false,
      username: json['username'] as String?,
      apiKeyId: (json['apiKeyId'] as num?)?.toInt(),
      lastConnectedAt: json['lastConnectedAt'] != null
          ? DateTime.tryParse(json['lastConnectedAt'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'lanHost': lanHost,
      'lanPort': lanPort,
      'remoteHost': remoteHost,
      'remotePort': remotePort,
      'useTls': useTls,
      'isDemo': isDemo,
      'defaultReadOnly': defaultReadOnly,
      'username': username,
      'apiKeyId': apiKeyId,
      'lastConnectedAt': lastConnectedAt?.toIso8601String(),
    };
  }
}

class ResolvedEndpoint {
  const ResolvedEndpoint({
    required this.wsUri,
    required this.nativeWebUiUri,
    required this.type,
    required this.displayHost,
  });

  final Uri wsUri;
  final Uri nativeWebUiUri;
  final ActiveEndpointType type;
  final String displayHost;
}
