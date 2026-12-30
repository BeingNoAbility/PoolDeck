/// Pure-Dart snapshot of PoolDeck's runtime version and distribution metadata.
///
/// Kept 100% pure Dart (zero OS I/O or Flutter imports per AG-02) so domain use
/// cases, version comparators, and UI widgets can inspect runtime distribution
/// metadata deterministically across all platforms and unit tests.
class AppRuntimeInfo {
  const AppRuntimeInfo({
    required this.version,
    this.buildNumber = '',
    this.packageName = '',
    this.installerStore,
    this.distributionChannel = '',
    this.isAndroid = false,
  });

  static const String playStorePackageName =
      'io.github.beingnoability.pooldeck';
  static const String playInstallerStore = 'com.android.vending';
  static const String playDistributionChannel = 'play';

  /// Semantic version string (e.g. `2.0.0`).
  final String version;

  /// Build number / versionCode (e.g. `21`), or empty when unavailable.
  final String buildNumber;

  /// Platform application identifier / bundle ID.
  final String packageName;

  /// Store package that installed this build (e.g. `com.android.vending`).
  final String? installerStore;

  /// Compile-time distribution channel (e.g. `play` or `github`).
  final String distributionChannel;

  /// Whether the host platform is Android (supplied by the platform provider).
  final bool isAndroid;

  /// Formatted human-readable version string such as `v2.0.0 (21)` or `v2.0.0`.
  String get displayVersion {
    final cleanVersion = version.trim();
    if (cleanVersion.isEmpty) return '';
    final normalized =
        (cleanVersion.startsWith('v') || cleanVersion.startsWith('V'))
            ? 'v${cleanVersion.substring(1)}'
            : 'v$cleanVersion';
    final cleanBuild = buildNumber.trim();
    if (cleanBuild.isEmpty) return normalized;
    return '$normalized ($cleanBuild)';
  }

  /// Triple fail-safe detector ensuring Google Play builds never invoke
  /// external self-update network checks:
  /// 1. Compile-time `POOLDECK_DIST_CHANNEL=play`
  /// 2. Android Google Play package name (`io.github.beingnoability.pooldeck`)
  /// 3. Runtime Android installer store (`com.android.vending`)
  bool get isPlayStoreBuild =>
      distributionChannel.trim().toLowerCase() == playDistributionChannel ||
      (isAndroid && packageName.trim() == playStorePackageName) ||
      installerStore?.trim() == playInstallerStore;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppRuntimeInfo &&
        other.version == version &&
        other.buildNumber == buildNumber &&
        other.packageName == packageName &&
        other.installerStore == installerStore &&
        other.distributionChannel == distributionChannel &&
        other.isAndroid == isAndroid;
  }

  @override
  int get hashCode => Object.hash(
        version,
        buildNumber,
        packageName,
        installerStore,
        distributionChannel,
        isAndroid,
      );

  @override
  String toString() =>
      'AppRuntimeInfo(version: $version, buildNumber: $buildNumber, '
      'packageName: $packageName, installerStore: $installerStore, '
      'distributionChannel: $distributionChannel, isAndroid: $isAndroid)';
}

/// Platform-agnostic contract for loading [AppRuntimeInfo] at runtime.
abstract interface class AppRuntimeInfoProvider {
  Future<AppRuntimeInfo> load();
}

/// Deterministic in-memory [AppRuntimeInfoProvider] for tests and fallbacks.
class StaticAppRuntimeInfoProvider implements AppRuntimeInfoProvider {
  const StaticAppRuntimeInfoProvider(this.info);

  final AppRuntimeInfo info;

  @override
  Future<AppRuntimeInfo> load() async => info;
}
