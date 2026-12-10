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

  /// PoolDeck's minimum baseline: TrueNAS 25.04 (Fangtooth, JSON-RPC 2.0 WSS).
  static const TrueNasVersion minimumSupported = TrueNasVersion(
    major: 25,
    minor: 4,
    patch: 0,
    raw: '25.04.0',
  );

  bool get isSupported => compareTo(minimumSupported) >= 0;

  static final RegExp _versionPattern = RegExp(r'(\d{2})\.(\d{1,2})(?:\.(\d+))?');

  /// Parses strings such as `TrueNAS-SCALE-25.10.1`, `TrueNAS-25.04.0`, `26.04.2`,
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

/// Feature/capability flags negotiated per TrueNAS release to allow clean
/// single-card graceful degradation if future versions alter an endpoint.
class ServerCapabilities {
  const ServerCapabilities({
    required this.version,
    required this.adapterName,
    this.supportsAuthLoginEx = true,
    this.supportsUserLinkedApiKeys = true,
    this.supportsRaidzExpansion = true,
    this.supportsCustomComposeString = true,
    this.supportsDiskTemperatures = true,
    this.supportsOfficialUpdateCheck = true,
  });

  final TrueNasVersion version;
  final String adapterName;
  final bool supportsAuthLoginEx;
  final bool supportsUserLinkedApiKeys;
  final bool supportsRaidzExpansion;
  final bool supportsCustomComposeString;
  final bool supportsDiskTemperatures;
  final bool supportsOfficialUpdateCheck;
}
