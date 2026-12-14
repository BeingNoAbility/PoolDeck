import 'package:pooldeck/data/services/transport/json_rpc_models.dart';

/// Parsed major.minor(.patch) TrueNAS release version.
class TrueNasVersion implements Comparable<TrueNasVersion> {
  const TrueNasVersion({
    required this.major,
    required this.minor,
    this.patch = 0,
    required this.raw,
  });

  final int major;
  final int minor;
  final int patch;
  final String raw;

  /// PoolDeck's recommended baseline: TrueNAS 25.10 (Pydantic JSON-RPC 2.0 WSS).
  static const TrueNasVersion minimumSupported = TrueNasVersion(
    major: 25,
    minor: 10,
    patch: 0,
    raw: '25.10.0',
  );

  bool get isSupported => compareTo(minimumSupported) >= 0;
  bool get isBelowRecommended => !isSupported;

  bool isAtLeast(int targetMajor, [int targetMinor = 0, int targetPatch = 0]) {
    if (major != targetMajor) return major > targetMajor;
    if (minor != targetMinor) return minor > targetMinor;
    return patch >= targetPatch;
  }

  static final RegExp _versionPattern = RegExp(r'(\d{2})\.(\d{1,2})(?:\.(\d+))?');

  /// Parses strings such as `TrueNAS-SCALE-25.10.8`, `TrueNAS-26.04.0`,
  /// or TrueNAS 27+/28+ single-digit minor strings like `TrueNAS-27.0` / `TrueNAS-28.0-BETA`.
  factory TrueNasVersion.parse(String raw) {
    final match = _versionPattern.firstMatch(raw);
    if (match == null) {
      throw TrueNasUnsupportedVersionException(raw);
    }
    return TrueNasVersion(
      major: int.parse(match.group(1)!),
      minor: int.parse(match.group(2)!),
      patch: match.group(3) != null ? int.parse(match.group(3)!) : 0,
      raw: raw,
    );
  }

  /// Best-effort parser that returns `null` instead of throwing when a stored
  /// version hint is empty or unparseable.
  static TrueNasVersion? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return TrueNasVersion.parse(raw);
    } catch (_) {
      return null;
    }
  }

  String get shortLabel {
    final minorStr = major >= 27 ? '$minor' : minor.toString().padLeft(2, '0');
    return '${major.toString().padLeft(2, '0')}.$minorStr.$patch';
  }

  @override
  int compareTo(TrueNasVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  @override
  String toString() => raw;
}

/// Feature & protocol capability matrix negotiated per TrueNAS release and
/// optionally refined by live `core.get_methods` inspection.
///
/// Architectural contract:
/// - TrueNAS 25.10 releases cleanly HIDE 27.0+ UI surfaces whose capability
///   flag is `false` instead of displaying lock warnings.
/// - Unknown future releases (e.g. 28.0-BETA) fall back to the newest dialect
///   and rely on `ApiCompatibilityDiffUseCase` as the live schema safety net.
class ServerCapabilities {
  const ServerCapabilities({
    required this.version,
    required this.adapterName,
    this.dialectId = 'v25_10',
    this.supportsAuthLoginEx = true,
    this.supportsUserLinkedApiKeys = true,
    this.supportsRaidzExpansion = true,
    this.supportsCustomComposeString = true,
    this.supportsDiskTemperatures = true,
    this.supportsOfficialUpdateCheck = true,
    this.supportsNvmeOf = true,
    this.supportsDatasetUserProperties = false,
    this.supportsSmbMinimumProtocol = false,
    this.supportsReplicationRunOptions = false,
    this.supportsPrivilegeBecomeReadOnly = false,
    this.supportsReconnectToken = false,
    this.supportsBulkAppUpgrade = false,
    this.supportsSmbStatus = false,
    this.supportsLxcContainers = false,
    this.supportsTrueSearch = false,
    this.supportsWebShare = false,
    this.supportsNativeS3 = false,
  });

  final TrueNasVersion version;
  final String adapterName;
  final String dialectId;
  final bool supportsAuthLoginEx;
  final bool supportsUserLinkedApiKeys;
  final bool supportsRaidzExpansion;
  final bool supportsCustomComposeString;
  final bool supportsDiskTemperatures;
  final bool supportsOfficialUpdateCheck;
  final bool supportsNvmeOf;

  /// True when connected to a TrueNAS release older than [TrueNasVersion.minimumSupported].
  /// PoolDeck still connects gracefully, displays a dismissible upgrade notice,
  /// hides unavailable feature modules, and locks incompatible write RPCs.
  bool get isBelowRecommendedVersion => version.isBelowRecommended;

  /// TrueNAS 27.0+ (dataset `comments` & custom ZFS props moved under `user_properties`).
  final bool supportsDatasetUserProperties;

  /// TrueNAS 27.0+ (`smb.config/update` uses `minimum_protocol` instead of `enable_smb1`).
  final bool supportsSmbMinimumProtocol;

  /// TrueNAS 27.0+ (`replication.run` requires 2nd `options` object parameter).
  final bool supportsReplicationRunOptions;

  /// TrueNAS 27.0+ (`privilege.become_readonly` irreversibly downgrades WS session).
  final bool supportsPrivilegeBecomeReadOnly;

  /// TrueNAS 27.0+ (`auth.login_ex` supports `login_options.reconnect_token` + `TOKEN_PLAIN`).
  final bool supportsReconnectToken;

  /// TrueNAS 27.0+ (`app.upgrade_bulk` sequential multi-app upgrade job).
  final bool supportsBulkAppUpgrade;

  /// TrueNAS 27.0+ (`smb.status` active SMB sessions & open file locks).
  final bool supportsSmbStatus;

  /// TrueNAS 27.0+ production LXC containers (`container.*` / `lxc.*`).
  final bool supportsLxcContainers;

  /// TrueNAS 27.0+ TrueSearch Spotlight-compatible file index (`truesearch.query`).
  final bool supportsTrueSearch;

  /// TrueNAS 27.0+ WebShare browser file sharing (`sharing.webshare.*` / `webshare.*`).
  final bool supportsWebShare;

  /// TrueNAS 27.0+ native S3-compatible object storage (`s3.*` / `sharing.s3.*`).
  final bool supportsNativeS3;

  /// Refines version-negotiated capabilities against the live method set
  /// returned by `core.get_methods` so unsupported features are automatically
  /// hidden on older or restricted TrueNAS builds.
  ///
  /// Read-only query capabilities are refined for all sessions; write-only
  /// capabilities are only refined when [callerIsFullAdmin] is true so RBAC
  /// filtering under `READONLY_ADMIN` does not misclassify write capabilities.
  ServerCapabilities refineWithLiveMethods(
    Set<String> liveMethods, {
    bool callerIsFullAdmin = true,
  }) {
    if (liveMethods.isEmpty) return this;
    return ServerCapabilities(
      version: version,
      adapterName: adapterName,
      dialectId: dialectId,
      supportsAuthLoginEx: supportsAuthLoginEx,
      supportsUserLinkedApiKeys: supportsUserLinkedApiKeys,
      supportsRaidzExpansion: supportsRaidzExpansion,
      supportsCustomComposeString: supportsCustomComposeString,
      supportsDiskTemperatures: supportsDiskTemperatures &&
          liveMethods.contains('disk.temperatures'),
      supportsOfficialUpdateCheck: supportsOfficialUpdateCheck &&
          liveMethods.contains('update.available_versions'),
      supportsNvmeOf: supportsNvmeOf &&
          liveMethods.contains('nvmet.subsys.query'),
      supportsDatasetUserProperties: supportsDatasetUserProperties,
      supportsSmbMinimumProtocol: supportsSmbMinimumProtocol,
      supportsReplicationRunOptions: supportsReplicationRunOptions,
      supportsPrivilegeBecomeReadOnly: supportsPrivilegeBecomeReadOnly &&
          (!callerIsFullAdmin ||
              liveMethods.contains('privilege.become_readonly')),
      supportsReconnectToken: supportsReconnectToken,
      supportsBulkAppUpgrade: supportsBulkAppUpgrade &&
          (!callerIsFullAdmin || liveMethods.contains('app.upgrade_bulk')),
      supportsSmbStatus:
          supportsSmbStatus && liveMethods.contains('smb.status'),
      supportsLxcContainers:
          supportsLxcContainers && liveMethods.contains('container.query'),
      supportsTrueSearch:
          supportsTrueSearch && liveMethods.contains('truesearch.query'),
      supportsWebShare:
          supportsWebShare && liveMethods.contains('sharing.webshare.query'),
      supportsNativeS3:
          supportsNativeS3 && liveMethods.contains('sharing.s3.query'),
    );
  }
}
