import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';

/// Lightweight versioned TrueNAS JSON-RPC protocol dialect.
///
/// Instead of duplicating hundreds of stable RPC methods per TrueNAS release,
/// PoolDeck routes each connected TrueNAS server (`system.version`) to a small
/// delta dialect encapsulating ONLY the ~2-5% of payloads, response fields,
/// capability flags, and schema contracts that evolve across major releases:
///
/// - [TrueNasDialectV2504]: TrueNAS 25.04 (Fangtooth) baseline
/// - [TrueNasDialectV2510]: TrueNAS 25.10 (Goldeye) / 26.x delta
/// - [TrueNasDialectV270]:  TrueNAS 27.0.0+ delta (also fallback for future
///   27.x / 28.0+ builds, protected by live `core.get_methods` schema diffing)
abstract class TrueNasApiDialect {
  const TrueNasApiDialect();

  /// Stable machine-readable identifier included in API compat cache keys.
  String get id;

  /// Human-readable dialect name displayed in Server Capabilities / Diagnostics.
  String get displayName;

  /// Builds the version-specific [ServerCapabilities] matrix.
  ServerCapabilities buildCapabilities(
    TrueNasVersion version, {
    Set<String>? liveMethodNames,
  });

  /// Extracts a ZFS dataset's `comments` property cleanly across TrueNAS 25.x
  /// (top-level `comments`) and TrueNAS 27.0+ (`user_properties.comments`).
  String extractDatasetComments(Map<String, dynamic> json) {
    final top = _extractZfsString(json['comments']);
    if (top.isNotEmpty) return top;
    final userProps = json['user_properties'];
    if (userProps is Map) {
      return _extractZfsString(userProps['comments']);
    }
    return '';
  }

  /// Normalizes global SMB update payloads for `smb.update`.
  ///
  /// - TrueNAS 25.x expects `enable_smb1` (`bool`) and rejects `minimum_protocol`.
  /// - TrueNAS 27.0+ removed `enable_smb1` and requires `minimum_protocol`
  ///   (`"SMB1" | "SMB2" | "SMB3"`).
  Map<String, dynamic> buildSmbUpdatePayload({
    required String netbiosName,
    required String workgroup,
    required String description,
    required bool appleExtensions,
    required bool multichannel,
    required String minimumProtocol,
  }) {
    final proto = minimumProtocol.trim().toUpperCase();
    return <String, dynamic>{
      'netbiosname': netbiosName,
      'workgroup': workgroup,
      'description': description,
      'aapl_extensions': appleExtensions,
      'multichannel': multichannel,
      'enable_smb1': proto == 'SMB1',
    };
  }

  /// Builds positional JSON-RPC arguments for `replication.run`.
  ///
  /// - TrueNAS 25.x: `[taskId]`
  /// - TrueNAS 27.0+: `[taskId, {}]` (2nd `options` object parameter is required)
  List<dynamic> buildReplicationRunArgs(int taskId) => <dynamic>[taskId];

  /// Version-accurate expected RPC contracts evaluated by
  /// [ApiCompatibilityDiffUseCase] against live `core.get_methods` schemas.
  List<ExpectedRpcContract> get expectedContracts => kPoolDeckExpectedContracts;

  static String _extractZfsString(dynamic field) {
    if (field is String) return field;
    if (field is Map && field['value'] != null) {
      return field['value'].toString();
    }
    return '';
  }

  /// Helper for subclasses to replace or append contracts cleanly by method name.
  static List<ExpectedRpcContract> patchContracts(
    List<ExpectedRpcContract> base, {
    Map<String, ExpectedRpcContract> replacements = const {},
    Set<String> removals = const {},
    List<ExpectedRpcContract> additions = const [],
  }) {
    final out = <ExpectedRpcContract>[];
    final existingNames = <String>{};
    for (final c in base) {
      if (removals.contains(c.method)) continue;
      final patched = replacements[c.method] ?? c;
      out.add(patched);
      existingNames.add(patched.method);
    }
    for (final add in additions) {
      if (existingNames.add(add.method)) {
        out.add(add);
      }
    }
    return List.unmodifiable(out);
  }
}

/// TrueNAS 25.04 (Fangtooth) baseline dialect.
class TrueNasDialectV2504 extends TrueNasApiDialect {
  const TrueNasDialectV2504();

  @override
  String get id => 'v25_04';

  @override
  String get displayName => 'TrueNAS 25.04 JSON-RPC Dialect';

  @override
  ServerCapabilities buildCapabilities(
    TrueNasVersion version, {
    Set<String>? liveMethodNames,
  }) {
    final caps = ServerCapabilities(
      version: version,
      adapterName: displayName,
      dialectId: id,
      supportsDiskDetails: false,
      supportsUpdateAvailableVersions: false,
    );
    return liveMethodNames == null
        ? caps
        : caps.refineWithLiveMethods(liveMethodNames);
  }
}

/// TrueNAS 25.10 (Goldeye) & 26.x delta dialect.
class TrueNasDialectV2510 extends TrueNasDialectV2504 {
  const TrueNasDialectV2510();

  @override
  String get id => 'v25_10';

  @override
  String get displayName => 'TrueNAS 25.10 JSON-RPC Dialect';

  @override
  ServerCapabilities buildCapabilities(
    TrueNasVersion version, {
    Set<String>? liveMethodNames,
  }) {
    final caps = ServerCapabilities(
      version: version,
      adapterName: displayName,
      dialectId: id,
      supportsDiskDetails: true,
      supportsUpdateAvailableVersions: true,
    );
    return liveMethodNames == null
        ? caps
        : caps.refineWithLiveMethods(liveMethodNames);
  }
}

/// TrueNAS 27.0.0+ delta dialect (also serves as forward fallback for future
/// 27.1 / 28.0+ releases with live `core.get_methods` safety-net protection).
class TrueNasDialectV270 extends TrueNasDialectV2510 {
  const TrueNasDialectV270();

  static final List<ExpectedRpcContract> _v27Contracts =
      TrueNasApiDialect.patchContracts(
    kPoolDeckExpectedContracts,
    removals: const {'virt.instance.query'},
    replacements: const {
      'smb.update': ExpectedRpcContract(
        method: 'smb.update',
        domain: 'services',
        isWrite: true,
        payloadArgIndex: 0,
        sentPayloadKeys: {
          'netbiosname': 'string',
          'workgroup': 'string',
          'description': 'string',
          'aapl_extensions': 'boolean',
          'multichannel': 'boolean',
          'minimum_protocol': 'string',
        },
        sentEnumValues: {
          'minimum_protocol': {'SMB1', 'SMB2', 'SMB3'},
        },
        nativeWebUiPath: '/services',
      ),
      'replication.run': ExpectedRpcContract(
        method: 'replication.run',
        domain: 'protection',
        isWrite: true,
        payloadArgIndex: 1,
        sentPayloadKeys: {},
        nativeWebUiPath: '/data-protection',
      ),
    },
    additions: const [
      ExpectedRpcContract(
        method: 'privilege.become_readonly',
        domain: 'security',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/credentials/users',
      ),
      ExpectedRpcContract(
        method: 'app.upgrade_bulk',
        domain: 'apps',
        isWrite: true,
        optional: true,
        nativeWebUiPath: '/apps',
      ),
      ExpectedRpcContract(
        method: 'smb.status',
        domain: 'sharing',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/sharing/smb',
      ),
      ExpectedRpcContract(
        method: 'container.query',
        domain: 'vms',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/instances',
      ),
      ExpectedRpcContract(
        method: 'container.start',
        domain: 'vms',
        isWrite: true,
        optional: true,
        nativeWebUiPath: '/instances',
      ),
      ExpectedRpcContract(
        method: 'container.stop',
        domain: 'vms',
        isWrite: true,
        optional: true,
        payloadArgIndex: 1,
        sentPayloadKeys: {
          'force': 'boolean',
          'force_after_timeout': 'boolean',
        },
        nativeWebUiPath: '/instances',
      ),
      ExpectedRpcContract(
        method: 'container.update',
        domain: 'vms',
        isWrite: true,
        optional: true,
        payloadArgIndex: 1,
        sentPayloadKeys: {
          'description': 'string',
          'memory': 'integer',
          'cpuset': 'string',
          'autostart': 'boolean',
          'shutdown_timeout': 'integer',
        },
        nativeWebUiPath: '/instances',
      ),
      ExpectedRpcContract(
        method: 'container.delete',
        domain: 'vms',
        isWrite: true,
        optional: true,
        payloadArgIndex: 1,
        sentPayloadKeys: {
          'force': 'boolean',
          'recursive': 'boolean',
        },
        nativeWebUiPath: '/instances',
      ),
      ExpectedRpcContract(
        method: 'lxc.config',
        domain: 'vms',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/instances',
      ),
      ExpectedRpcContract(
        method: 'lxc.update',
        domain: 'vms',
        isWrite: true,
        optional: true,
        payloadArgIndex: 0,
        sentPayloadKeys: {
          'preferred_pool': 'string',
          'bridge': 'string',
          'v4_network': 'string',
          'v6_network': 'string',
        },
        nativeWebUiPath: '/instances',
      ),
      ExpectedRpcContract(
        method: 'truesearch.status',
        domain: 'sharing',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'truesearch.query',
        domain: 'sharing',
        isWrite: false,
        optional: true,
        payloadArgIndex: 0,
        sentPayloadKeys: {
          'path': 'string',
          'recursive': 'boolean',
        },
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'webshare.config',
        domain: 'sharing',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'webshare.update',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        payloadArgIndex: 0,
        sentPayloadKeys: {
          'search': 'boolean',
          'passkey': 'string',
          'mcp_enabled': 'boolean',
          'mcp_allow_write': 'boolean',
        },
        sentEnumValues: {
          'passkey': {'ENABLED', 'DISABLED', 'REQUIRED'},
        },
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'sharing.webshare.query',
        domain: 'sharing',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'sharing.webshare.create',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        payloadArgIndex: 0,
        sentPayloadKeys: {
          'name': 'string',
          'path': 'string',
          'enabled': 'boolean',
          'is_home_base': 'boolean',
        },
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'sharing.webshare.update',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        payloadArgIndex: 1,
        sentPayloadKeys: {
          'name': 'string',
          'path': 'string',
          'enabled': 'boolean',
          'is_home_base': 'boolean',
        },
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'sharing.webshare.delete',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 's3.config',
        domain: 'sharing',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 's3.update',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        payloadArgIndex: 0,
        sentPayloadKeys: {
          'region': 'string',
          'managed_root_dataset': 'string',
          'servers': 'integer',
        },
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 's3.accesskey.query',
        domain: 'sharing',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 's3.accesskey.create',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        payloadArgIndex: 0,
        sentPayloadKeys: {
          'name': 'string',
          'username': 'string',
          'enabled': 'boolean',
          'manage_buckets': 'boolean',
        },
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 's3.accesskey.delete',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'sharing.s3.query',
        domain: 'sharing',
        isWrite: false,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'sharing.s3.create',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        payloadArgIndex: 0,
        sentPayloadKeys: {
          'name': 'string',
          'layout': 'string',
          'enabled': 'boolean',
          'owner': 'string',
        },
        sentEnumValues: {
          'layout': {'BUCKET', 'DATASET'},
        },
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'sharing.s3.update',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        payloadArgIndex: 1,
        sentPayloadKeys: {
          'name': 'string',
          'enabled': 'boolean',
          'owner': 'string',
        },
        nativeWebUiPath: '/sharing',
      ),
      ExpectedRpcContract(
        method: 'sharing.s3.delete',
        domain: 'sharing',
        isWrite: true,
        optional: true,
        nativeWebUiPath: '/sharing',
      ),
    ],
  );

  @override
  String get id => 'v27_0';

  @override
  String get displayName => 'TrueNAS 27.0+ JSON-RPC Dialect';

  @override
  ServerCapabilities buildCapabilities(
    TrueNasVersion version, {
    Set<String>? liveMethodNames,
  }) {
    final caps = ServerCapabilities(
      version: version,
      adapterName: displayName,
      dialectId: id,
      supportsDiskDetails: true,
      supportsUpdateAvailableVersions: true,
      supportsDatasetUserProperties: true,
      supportsSmbMinimumProtocol: true,
      supportsReplicationRunOptions: true,
      supportsPrivilegeBecomeReadOnly: true,
      supportsReconnectToken: true,
      supportsBulkAppUpgrade: true,
      supportsSmbStatus: true,
      supportsLxcContainers: true,
      supportsTrueSearch: true,
      supportsWebShare: true,
      supportsNativeS3: true,
    );
    return liveMethodNames == null
        ? caps
        : caps.refineWithLiveMethods(liveMethodNames);
  }

  @override
  String extractDatasetComments(Map<String, dynamic> json) {
    final userProps = json['user_properties'];
    if (userProps is Map) {
      final fromUserProps = TrueNasApiDialect._extractZfsString(
        userProps['comments'],
      );
      if (fromUserProps.isNotEmpty) return fromUserProps;
    }
    return TrueNasApiDialect._extractZfsString(json['comments']);
  }

  @override
  Map<String, dynamic> buildSmbUpdatePayload({
    required String netbiosName,
    required String workgroup,
    required String description,
    required bool appleExtensions,
    required bool multichannel,
    required String minimumProtocol,
  }) {
    final proto = switch (minimumProtocol.trim().toUpperCase()) {
      'SMB1' => 'SMB1',
      'SMB3' => 'SMB3',
      _ => 'SMB2',
    };
    return <String, dynamic>{
      'netbiosname': netbiosName,
      'workgroup': workgroup,
      'description': description,
      'aapl_extensions': appleExtensions,
      'multichannel': multichannel,
      'minimum_protocol': proto,
    };
  }

  @override
  List<dynamic> buildReplicationRunArgs(int taskId) => <dynamic>[
        taskId,
        const <String, dynamic>{},
      ];

  @override
  List<ExpectedRpcContract> get expectedContracts => _v27Contracts;
}

/// Resolves the matching [TrueNasApiDialect] for any supported [TrueNasVersion].
class TrueNasApiDialectFactory {
  const TrueNasApiDialectFactory._();

  static const TrueNasDialectV2504 v2504 = TrueNasDialectV2504();
  static const TrueNasDialectV2510 v2510 = TrueNasDialectV2510();
  static const TrueNasDialectV270 v270 = TrueNasDialectV270();

  static TrueNasApiDialect forVersion(TrueNasVersion version) {
    if (version.isAtLeast(27, 0)) {
      return v270;
    }
    if (version.isAtLeast(25, 10)) {
      return v2510;
    }
    return v2504;
  }

  static TrueNasApiDialect forVersionString(String? rawVersion) {
    final parsed = TrueNasVersion.tryParse(rawVersion);
    if (parsed == null) return v2510;
    return forVersion(parsed);
  }
}
