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

/// Explicit credential persistence strategy decoupled from both authentication
/// method (password vs. pasted API key) and session access mode (Read-Only vs.
/// Full Admin).
enum CredentialPersistenceMode {
  /// Use password once to mint a revocable device-scoped TrueNAS API key
  /// (Full Admin accounts only), store the key in OS keychain, never store password.
  issueDeviceApiKey,

  /// Encrypt and store the user's password in the OS hardware keychain
  /// (zero writes to TrueNAS — no API key created on the NAS).
  savePasswordInKeychain,

  /// Store a user-supplied TrueNAS API key in the OS hardware keychain.
  saveApiKeyInKeychain,

  /// Hold credentials strictly in volatile process RAM for the current run only.
  sessionOnly,
}

CredentialPersistenceMode credentialPersistenceModeFromName(String? raw) {
  for (final m in CredentialPersistenceMode.values) {
    if (m.name == raw) return m;
  }
  return CredentialPersistenceMode.sessionOnly;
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
    this.credentialMode = CredentialPersistenceMode.sessionOnly,
    this.lastConnectedAt,
    this.lastKnownServerVersion,
    this.scrutinyBaseUrl,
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
  final CredentialPersistenceMode credentialMode;
  final DateTime? lastConnectedAt;

  /// Cached TrueNAS version string from the last successful connection (e.g.
  /// `TrueNAS-27.0.0`), used purely as a pre-auth hint (e.g. requesting
  /// `reconnect_token` on 27.0+); always refreshed after `system.version`.
  final String? lastKnownServerVersion;

  /// Optional user-configured Scrutiny Web UI base URL (e.g. reverse proxy
  /// HTTPS or custom LAN port) for Layer-2 read-only SMART/NVMe telemetry.
  final String? scrutinyBaseUrl;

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
    bool clearRemoteHost = false,
    int? remotePort,
    bool? useTls,
    bool? isDemo,
    bool? defaultReadOnly,
    String? username,
    int? apiKeyId,
    bool clearApiKeyId = false,
    CredentialPersistenceMode? credentialMode,
    DateTime? lastConnectedAt,
    String? lastKnownServerVersion,
    String? scrutinyBaseUrl,
    bool clearScrutinyBaseUrl = false,
  }) {
    return NasServerProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      lanHost: lanHost ?? this.lanHost,
      lanPort: lanPort ?? this.lanPort,
      remoteHost: clearRemoteHost ? null : (remoteHost ?? this.remoteHost),
      remotePort: remotePort ?? this.remotePort,
      useTls: useTls ?? this.useTls,
      isDemo: isDemo ?? this.isDemo,
      defaultReadOnly: defaultReadOnly ?? this.defaultReadOnly,
      username: username ?? this.username,
      apiKeyId: clearApiKeyId ? null : (apiKeyId ?? this.apiKeyId),
      credentialMode: credentialMode ?? this.credentialMode,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      lastKnownServerVersion:
          lastKnownServerVersion ?? this.lastKnownServerVersion,
      scrutinyBaseUrl: clearScrutinyBaseUrl
          ? null
          : (scrutinyBaseUrl ?? this.scrutinyBaseUrl),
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
      credentialMode:
          credentialPersistenceModeFromName(json['credentialMode'] as String?),
      lastConnectedAt: json['lastConnectedAt'] != null
          ? DateTime.tryParse(json['lastConnectedAt'] as String)
          : null,
      lastKnownServerVersion: json['lastKnownServerVersion'] as String?,
      scrutinyBaseUrl: json['scrutinyBaseUrl'] as String?,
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
      'credentialMode': credentialMode.name,
      'lastConnectedAt': lastConnectedAt?.toIso8601String(),
      if (lastKnownServerVersion != null)
        'lastKnownServerVersion': lastKnownServerVersion,
      if (scrutinyBaseUrl != null && scrutinyBaseUrl!.trim().isNotEmpty)
        'scrutinyBaseUrl': scrutinyBaseUrl!.trim(),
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
