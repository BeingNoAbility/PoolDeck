import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/domain/models/app_runtime_info.dart';
import 'package:pooldeck/domain/models/biometric_auth_result.dart';
import 'package:pooldeck/domain/use_cases/app_version_comparator.dart';

void main() {
  group('AppRuntimeInfo', () {
    test('formats displayVersion with and without buildNumber', () {
      const withBuild = AppRuntimeInfo(version: '1.7.3', buildNumber: '21');
      expect(withBuild.displayVersion, 'v1.7.3 (21)');

      const withoutBuild = AppRuntimeInfo(version: '1.7.3', buildNumber: '');
      expect(withoutBuild.displayVersion, 'v1.7.3');

      const withPrefix = AppRuntimeInfo(version: 'V1.7.4', buildNumber: '22');
      expect(withPrefix.displayVersion, 'v1.7.4 (22)');

      const emptyVersion = AppRuntimeInfo(version: '  ', buildNumber: '22');
      expect(emptyVersion.displayVersion, '');
    });

    test('enforces triple fail-safe isPlayStoreBuild detection', () {
      // 1. Compile-time play channel triggers even on non-Android.
      const byChannel = AppRuntimeInfo(
        version: '1.7.4',
        packageName: 'io.github.beingnoability.pooldeck.github',
        distributionChannel: 'play',
        isAndroid: false,
      );
      expect(byChannel.isPlayStoreBuild, isTrue);

      // 2. Android + canonical Play packageName triggers even without define/installerStore.
      const byAndroidPkg = AppRuntimeInfo(
        version: '1.7.4',
        packageName: 'io.github.beingnoability.pooldeck',
        distributionChannel: '',
        isAndroid: true,
      );
      expect(byAndroidPkg.isPlayStoreBuild, isTrue);

      // Non-Android with canonical bundle ID (e.g. Linux/macOS) is NOT Play.
      const desktopBundle = AppRuntimeInfo(
        version: '1.7.4',
        packageName: 'io.github.beingnoability.pooldeck',
        distributionChannel: 'github',
        isAndroid: false,
      );
      expect(desktopBundle.isPlayStoreBuild, isFalse);

      // 3. Runtime Play installerStore triggers regardless of channel or packageName.
      const byInstallerStore = AppRuntimeInfo(
        version: '1.7.4',
        packageName: 'io.github.beingnoability.pooldeck.github',
        installerStore: 'com.android.vending',
        distributionChannel: 'github',
        isAndroid: true,
      );
      expect(byInstallerStore.isPlayStoreBuild, isTrue);

      // GitHub sideload APK on Android is NOT Play.
      const androidGithub = AppRuntimeInfo(
        version: '1.7.4',
        packageName: 'io.github.beingnoability.pooldeck.github',
        installerStore: null,
        distributionChannel: 'github',
        isAndroid: true,
      );
      expect(androidGithub.isPlayStoreBuild, isFalse);
    });
  });

  group('AppVersionComparator', () {
    test('parses valid SemVer strings with v prefix, pre-release, and build metadata', () {
      final parsed = AppVersionComparator.parse('v1.7.4-rc.1+22');
      expect(parsed, isNotNull);
      expect(parsed!.major, 1);
      expect(parsed.minor, 7);
      expect(parsed.patch, 4);
      expect(parsed.preRelease, ['rc', '1']);
      expect(parsed.buildMetadata, '22');
      expect(parsed.isPreRelease, isTrue);
      expect(parsed.canonicalVersion, '1.7.4-rc.1');

      final stable = AppVersionComparator.parse('1.7.3+21');
      expect(stable, isNotNull);
      expect(stable!.isPreRelease, isFalse);
      expect(stable.buildMetadata, '21');
    });

    test('rejects malformed SemVer strings', () {
      for (final bad in [
        '',
        '   ',
        'v',
        '1.7',
        '1.7.3.4',
        '01.7.3',
        '1.7.3-',
        '1.7.3+',
        '1.7.3-rc..1',
        'not-a-version',
      ]) {
        expect(AppVersionComparator.parse(bad), isNull, reason: 'input="$bad"');
      }
      expect(
        () => AppVersionComparator.compare('bad', '1.7.3'),
        throwsFormatException,
      );
      expect(AppVersionComparator.isNewer('bad', '1.7.3'), isFalse);
      expect(AppVersionComparator.isNewer('1.7.4', 'bad'), isFalse);
    });

    test('orders SemVer 2.0.0 precedence accurately including pre-releases and build metadata', () {
      expect(AppVersionComparator.compare('v1.7.3+21', '1.7.3+99'), 0);
      expect(AppVersionComparator.isNewer('v1.7.3', '1.7.3+21'), isFalse);
      expect(AppVersionComparator.isNewer('v1.7.4', '1.7.3+21'), isTrue);
      expect(AppVersionComparator.isNewer('1.7.4-rc.1', '1.7.4'), isFalse);
      expect(AppVersionComparator.isNewer('1.7.4', '1.7.4-rc.1'), isTrue);

      const ordered = [
        '1.7.3',
        '1.7.4-1',
        '1.7.4-alpha',
        '1.7.4-alpha.1',
        '1.7.4-alpha.beta',
        '1.7.4-beta',
        '1.7.4-beta.2',
        '1.7.4-beta.11',
        '1.7.4-rc.1',
        '1.7.4',
        '1.8.0-rc.1',
        '1.8.0',
        '2.0.0',
      ];
      for (var i = 0; i < ordered.length - 1; i++) {
        expect(
          AppVersionComparator.compare(ordered[i], ordered[i + 1]),
          lessThan(0),
          reason: '${ordered[i]} should be < ${ordered[i + 1]}',
        );
        expect(
          AppVersionComparator.isNewer(ordered[i + 1], ordered[i]),
          isTrue,
        );
        expect(
          AppVersionComparator.isNewer(ordered[i], ordered[i + 1]),
          isFalse,
        );
      }
    });
  });

  group('AppReleaseInfo & PlayManagedUpdateChecker', () {
    test('localizedReleaseNotes extracts matching English or Chinese section', () {
      const release = AppReleaseInfo(
        tagName: 'v1.7.4',
        version: '1.7.4',
        releaseUrl: 'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.7.4',
        releaseNotesMarkdown: '''
### English
- Fixed macOS Keychain access.
- Added on-demand version check.

#### Security
- Blocked symlink ZIP entries.

### 简体中文
- 修复 macOS 钥匙串访问。
- 新增零遥测按需更新检测。

#### 安全加固
- 拒绝 ZIP 符号链接条目。
''',
      );

      final enNotes = release.localizedReleaseNotes('en');
      expect(enNotes, contains('Fixed macOS Keychain access.'));
      expect(enNotes, contains('#### Security'));
      expect(enNotes, isNot(contains('修复 macOS 钥匙串访问')));

      final zhNotes = release.localizedReleaseNotes('zh_CN');
      expect(zhNotes, contains('修复 macOS 钥匙串访问。'));
      expect(zhNotes, contains('#### 安全加固'));
      expect(zhNotes, isNot(contains('Fixed macOS Keychain access.')));
    });

    test('localizedReleaseNotes ignores headings inside fenced code blocks and falls back to full markdown', () {
      const singleLang = AppReleaseInfo(
        tagName: 'v1.7.4',
        version: '1.7.4',
        releaseUrl: 'https://github.com/BeingNoAbility/PoolDeck/releases/tag/v1.7.4',
        releaseNotesMarkdown: '''
### What's Changed
```markdown
### English
fake heading inside code fence
```
- General release item
''',
      );

      expect(
        singleLang.localizedReleaseNotes('en'),
        contains("What's Changed"),
      );
      expect(
        singleLang.localizedReleaseNotes('zh'),
        contains('General release item'),
      );
    });

    test('PlayManagedUpdateChecker always returns managedByPlayStore with zero I/O', () async {
      const checker = PlayManagedUpdateChecker();
      const info = AppRuntimeInfo(version: '1.7.4', distributionChannel: 'play');
      final result = await checker.checkForUpdates(info);

      expect(result.status, AppUpdateCheckStatus.managedByPlayStore);
      expect(result.isManagedByPlayStore, isTrue);
      expect(result.hasUpdate, isFalse);
      expect(result.currentVersion, '1.7.4');
      expect(result.latestRelease, isNull);
    });
  });

  group('BiometricAuthResult & SecureVaultService compatibility', () {
    test('InMemorySecureVaultService.authenticateBiometricDetailed delegates and maps failure reason', () async {
      final vault = InMemorySecureVaultService();

      vault.biometricAuthResult = true;
      final ok = await vault.authenticateBiometricDetailed('Unlock');
      expect(ok, const BiometricAuthResult.success());
      expect(vault.biometricAuthCalls, 1);

      vault.biometricAuthResult = false;
      vault.biometricFailureReason = BiometricAuthFailureReason.canceled;
      final canceled = await vault.authenticateBiometricDetailed('Unlock');
      expect(
        canceled,
        const BiometricAuthResult.failure(BiometricAuthFailureReason.canceled),
      );
      expect(vault.biometricAuthCalls, 2);
    });
  });
}
