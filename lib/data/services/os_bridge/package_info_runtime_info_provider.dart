import 'dart:developer' as developer;
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:pooldeck/domain/models/app_runtime_info.dart';

/// Compile-time distribution channel supplied via
/// `--dart-define=POOLDECK_DIST_CHANNEL=play|github`.
const String kPoolDeckDistributionChannel = String.fromEnvironment(
  'POOLDECK_DIST_CHANNEL',
  defaultValue: '',
);

/// OS-backed [AppRuntimeInfoProvider] reading runtime application metadata via
/// `package_info_plus` while propagating the host platform flag and compile-time
/// distribution channel into pure-Dart [AppRuntimeInfo].
class PackageInfoRuntimeInfoProvider implements AppRuntimeInfoProvider {
  PackageInfoRuntimeInfoProvider({
    Future<PackageInfo> Function()? packageInfoLoader,
    String? distributionChannelOverride,
    this.isAndroidOverride,
    this.fallbackVersion = '',
    this.fallbackBuildNumber = '',
    this.fallbackPackageName = '',
  })  : _packageInfoLoader = packageInfoLoader ?? PackageInfo.fromPlatform,
        _distributionChannel =
            distributionChannelOverride ?? kPoolDeckDistributionChannel;

  final Future<PackageInfo> Function() _packageInfoLoader;
  final String _distributionChannel;
  final bool? isAndroidOverride;
  final String fallbackVersion;
  final String fallbackBuildNumber;
  final String fallbackPackageName;

  @override
  Future<AppRuntimeInfo> load() async {
    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    try {
      final info = await _packageInfoLoader();
      return AppRuntimeInfo(
        version: info.version,
        buildNumber: info.buildNumber,
        packageName: info.packageName,
        installerStore: info.installerStore,
        distributionChannel: _distributionChannel,
        isAndroid: isAndroid,
      );
    } catch (e, st) {
      developer.log(
        'PackageInfo unavailable; falling back to minimal AppRuntimeInfo.',
        name: 'pooldeck.runtime_info',
        error: e,
        stackTrace: st,
      );
      return AppRuntimeInfo(
        version: fallbackVersion,
        buildNumber: fallbackBuildNumber,
        packageName: fallbackPackageName,
        distributionChannel: _distributionChannel,
        isAndroid: isAndroid,
      );
    }
  }
}
