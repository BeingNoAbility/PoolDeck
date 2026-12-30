import 'package:pooldeck/domain/models/app_runtime_info.dart';

/// Parsed SemVer 2.0.0 representation supporting optional pre-release
/// identifiers and ignored build metadata.
class ParsedSemVer implements Comparable<ParsedSemVer> {
  const ParsedSemVer({
    required this.major,
    required this.minor,
    required this.patch,
    this.preRelease = const <String>[],
    this.buildMetadata,
  });

  static final RegExp _digitsOnly = RegExp(r'^[0-9]+$');

  final int major;
  final int minor;
  final int patch;
  final List<String> preRelease;
  final String? buildMetadata;

  bool get isPreRelease => preRelease.isNotEmpty;

  String get canonicalVersion {
    final core = '$major.$minor.$patch';
    if (preRelease.isEmpty) return core;
    return '$core-${preRelease.join('.')}';
  }

  @override
  int compareTo(ParsedSemVer other) {
    final majorCmp = major.compareTo(other.major);
    if (majorCmp != 0) return majorCmp;
    final minorCmp = minor.compareTo(other.minor);
    if (minorCmp != 0) return minorCmp;
    final patchCmp = patch.compareTo(other.patch);
    if (patchCmp != 0) return patchCmp;

    // SemVer 2.0.0 §11.3: a normal version has higher precedence than a
    // pre-release version with the same major.minor.patch.
    if (preRelease.isEmpty && other.preRelease.isEmpty) return 0;
    if (preRelease.isEmpty) return 1;
    if (other.preRelease.isEmpty) return -1;

    final sharedLen = preRelease.length < other.preRelease.length
        ? preRelease.length
        : other.preRelease.length;
    for (var i = 0; i < sharedLen; i++) {
      final left = preRelease[i];
      final right = other.preRelease[i];
      if (left == right) continue;
      final leftNum = _digitsOnly.hasMatch(left);
      final rightNum = _digitsOnly.hasMatch(right);
      if (leftNum && rightNum) {
        final cmp = BigInt.parse(left).compareTo(BigInt.parse(right));
        if (cmp != 0) return cmp;
      } else if (leftNum != rightNum) {
        // SemVer 2.0.0 §11.4.3: numeric identifiers always have lower
        // precedence than non-numeric identifiers.
        return leftNum ? -1 : 1;
      } else {
        final cmp = left.compareTo(right);
        if (cmp != 0) return cmp;
      }
    }
    return preRelease.length.compareTo(other.preRelease.length);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ParsedSemVer) return false;
    if (major != other.major ||
        minor != other.minor ||
        patch != other.patch ||
        buildMetadata != other.buildMetadata ||
        preRelease.length != other.preRelease.length) {
      return false;
    }
    for (var i = 0; i < preRelease.length; i++) {
      if (preRelease[i] != other.preRelease[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        major,
        minor,
        patch,
        Object.hashAll(preRelease),
        buildMetadata,
      );

  @override
  String toString() =>
      buildMetadata == null ? canonicalVersion : '$canonicalVersion+$buildMetadata';
}

/// Pure-Dart SemVer 2.0.0 parser and precedence comparator.
class AppVersionComparator {
  const AppVersionComparator._();

  static final RegExp _coreSegmentRegex = RegExp(r'^(0|[1-9][0-9]*)$');
  static final RegExp _identRegex = RegExp(r'^[0-9A-Za-z-]+$');

  /// Parses [raw] (with optional leading `v`/`V`, `-pre.release`, and `+build`)
  /// into a [ParsedSemVer], returning `null` if invalid.
  static ParsedSemVer? parse(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      trimmed = trimmed.substring(1);
    }
    if (trimmed.isEmpty) return null;

    String? buildMetadata;
    final plusIdx = trimmed.indexOf('+');
    if (plusIdx >= 0) {
      buildMetadata = trimmed.substring(plusIdx + 1);
      trimmed = trimmed.substring(0, plusIdx);
      if (buildMetadata.isEmpty) return null;
      final buildParts = buildMetadata.split('.');
      if (buildParts.any((p) => !_identRegex.hasMatch(p))) return null;
    }

    var preRelease = const <String>[];
    final dashIdx = trimmed.indexOf('-');
    if (dashIdx >= 0) {
      final rawPre = trimmed.substring(dashIdx + 1);
      trimmed = trimmed.substring(0, dashIdx);
      if (rawPre.isEmpty) return null;
      final preParts = rawPre.split('.');
      if (preParts.any((p) => !_identRegex.hasMatch(p))) return null;
      preRelease = List<String>.unmodifiable(preParts);
    }

    final coreParts = trimmed.split('.');
    if (coreParts.length != 3) return null;
    if (coreParts.any((p) => !_coreSegmentRegex.hasMatch(p))) return null;

    final major = int.tryParse(coreParts[0]);
    final minor = int.tryParse(coreParts[1]);
    final patch = int.tryParse(coreParts[2]);
    if (major == null || minor == null || patch == null) return null;

    return ParsedSemVer(
      major: major,
      minor: minor,
      patch: patch,
      preRelease: preRelease,
      buildMetadata: buildMetadata,
    );
  }

  /// Compares two SemVer strings according to SemVer 2.0.0 precedence rules.
  ///
  /// Throws a [FormatException] if either version string is not valid SemVer.
  static int compare(String a, String b) {
    final parsedA = parse(a);
    if (parsedA == null) {
      throw FormatException('Invalid SemVer version: "$a"');
    }
    final parsedB = parse(b);
    if (parsedB == null) {
      throw FormatException('Invalid SemVer version: "$b"');
    }
    return parsedA.compareTo(parsedB);
  }

  /// Returns `true` strictly when both [latest] and [current] parse as valid
  /// SemVer strings and [latest] has strictly higher precedence than [current].
  static bool isNewer(String latest, String current) {
    final parsedLatest = parse(latest);
    final parsedCurrent = parse(current);
    if (parsedLatest == null || parsedCurrent == null) return false;
    return parsedLatest.compareTo(parsedCurrent) > 0;
  }
}

/// Pure-Dart metadata describing a published PoolDeck release.
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.releaseUrl,
    this.publishedAt,
    this.releaseNotesMarkdown = '',
  });

  static final RegExp _atxHeadingRegex = RegExp(r'^(#{1,6})\s+(.+?)\s*#*$');
  static final RegExp _englishHeadingRegex = RegExp(
    r'(?:^|[\s\-_/:(\[])english(?:$|[\s\-_/:)\]])',
    caseSensitive: false,
  );
  static final RegExp _chineseAsciiHeadingRegex = RegExp(
    r'(?:^|[\s\-_/:(\[])(?:chinese|zh(?:-cn|-hans|-hant|-tw)?)(?:$|[\s\-_/:)\]])',
    caseSensitive: false,
  );
  static final RegExp _horizontalRuleRegex =
      RegExp(r'^\s*(?:---+|\*\*\*+|___+)\s*$');

  final String tagName;
  final String version;
  final String releaseUrl;
  final DateTime? publishedAt;
  final String releaseNotesMarkdown;

  Uri? get releaseUri => Uri.tryParse(releaseUrl);

  /// Extracts the language-matching Markdown section (`### English` vs Chinese
  /// section heading) when present, falling back to the full Markdown body.
  String localizedReleaseNotes(String languageCode) {
    final trimmedAll = releaseNotesMarkdown.trim();
    if (trimmedAll.isEmpty) return '';

    final lines = trimmedAll
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');

    final headings = <({int line, int level, String? lang})>[];
    String? activeFence;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmedLine = line.trimLeft();
      if (activeFence == null) {
        if (trimmedLine.startsWith('```')) {
          activeFence = '```';
          continue;
        }
        if (trimmedLine.startsWith('~~~')) {
          activeFence = '~~~';
          continue;
        }
      } else {
        if (trimmedLine.startsWith(activeFence)) {
          activeFence = null;
        }
        continue;
      }

      final match = _atxHeadingRegex.firstMatch(trimmedLine);
      if (match == null) continue;
      final level = match.group(1)!.length;
      final text = match.group(2)!.trim();
      final lang = _classifyLanguageHeading(text);
      headings.add((line: i, level: level, lang: lang));
    }

    final targetLang =
        languageCode.trim().toLowerCase().startsWith('zh') ? 'zh' : 'en';

    for (var h = 0; h < headings.length; h++) {
      final current = headings[h];
      if (current.lang != targetLang) continue;
      var endLine = lines.length;
      for (var next = h + 1; next < headings.length; next++) {
        if (headings[next].level <= current.level) {
          endLine = headings[next].line;
          break;
        }
      }
      final sectionLines = lines.sublist(current.line + 1, endLine);
      while (sectionLines.isNotEmpty && sectionLines.first.trim().isEmpty) {
        sectionLines.removeAt(0);
      }
      while (sectionLines.isNotEmpty &&
          (sectionLines.last.trim().isEmpty ||
              _horizontalRuleRegex.hasMatch(sectionLines.last))) {
        sectionLines.removeLast();
      }
      final extracted = sectionLines.join('\n').trim();
      if (extracted.isNotEmpty) return extracted;
    }

    return trimmedAll;
  }

  static String? _classifyLanguageHeading(String headingText) {
    if (_englishHeadingRegex.hasMatch(headingText)) return 'en';
    if (_chineseAsciiHeadingRegex.hasMatch(headingText)) return 'zh';
    // Match Chinese section headings via Unicode scalar values (U+4E2D, U+6587)
    // to keep domain source 100% free of raw CJK literals (AG-09).
    final runes = headingText.runes.toList(growable: false);
    for (var i = 0; i + 1 < runes.length; i++) {
      if (runes[i] == 0x4E2D && runes[i + 1] == 0x6587) {
        return 'zh';
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppReleaseInfo &&
        other.tagName == tagName &&
        other.version == version &&
        other.releaseUrl == releaseUrl &&
        other.publishedAt == publishedAt &&
        other.releaseNotesMarkdown == releaseNotesMarkdown;
  }

  @override
  int get hashCode => Object.hash(
        tagName,
        version,
        releaseUrl,
        publishedAt,
        releaseNotesMarkdown,
      );

  @override
  String toString() =>
      'AppReleaseInfo(tagName: $tagName, version: $version, '
      'releaseUrl: $releaseUrl, publishedAt: $publishedAt)';
}

/// Outcome category for an on-demand PoolDeck app update check.
enum AppUpdateCheckStatus {
  upToDate,
  updateAvailable,
  managedByPlayStore,
  rateLimited,
  networkError,
}

/// Pure-Dart result object returned by [AppUpdateChecker.checkForUpdates].
class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.latestRelease,
    this.errorDetail,
  });

  const AppUpdateCheckResult.upToDate({
    required this.currentVersion,
    this.latestRelease,
  })  : status = AppUpdateCheckStatus.upToDate,
        errorDetail = null;

  const AppUpdateCheckResult.updateAvailable({
    required this.currentVersion,
    required AppReleaseInfo this.latestRelease,
  })  : status = AppUpdateCheckStatus.updateAvailable,
        errorDetail = null;

  const AppUpdateCheckResult.managedByPlayStore({
    required this.currentVersion,
  })  : status = AppUpdateCheckStatus.managedByPlayStore,
        latestRelease = null,
        errorDetail = null;

  const AppUpdateCheckResult.rateLimited({
    required this.currentVersion,
    this.errorDetail,
  })  : status = AppUpdateCheckStatus.rateLimited,
        latestRelease = null;

  const AppUpdateCheckResult.networkError({
    required this.currentVersion,
    this.errorDetail,
  })  : status = AppUpdateCheckStatus.networkError,
        latestRelease = null;

  final AppUpdateCheckStatus status;
  final String currentVersion;
  final AppReleaseInfo? latestRelease;
  final String? errorDetail;

  bool get hasUpdate =>
      status == AppUpdateCheckStatus.updateAvailable && latestRelease != null;

  bool get isManagedByPlayStore =>
      status == AppUpdateCheckStatus.managedByPlayStore;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppUpdateCheckResult &&
        other.status == status &&
        other.currentVersion == currentVersion &&
        other.latestRelease == latestRelease &&
        other.errorDetail == errorDetail;
  }

  @override
  int get hashCode =>
      Object.hash(status, currentVersion, latestRelease, errorDetail);

  @override
  String toString() =>
      'AppUpdateCheckResult(status: $status, currentVersion: $currentVersion, '
      'latestRelease: $latestRelease, errorDetail: $errorDetail)';
}

/// Pure-Dart contract for on-demand PoolDeck version checks.
abstract interface class AppUpdateChecker {
  Future<AppUpdateCheckResult> checkForUpdates(AppRuntimeInfo runtimeInfo);
}

/// Zero-I/O [AppUpdateChecker] selected at compile time for Google Play builds
/// so HTTP update logic and external endpoints are AOT tree-shaken out.
class PlayManagedUpdateChecker implements AppUpdateChecker {
  const PlayManagedUpdateChecker();

  @override
  Future<AppUpdateCheckResult> checkForUpdates(
    AppRuntimeInfo runtimeInfo,
  ) async {
    return AppUpdateCheckResult.managedByPlayStore(
      currentVersion: runtimeInfo.version,
    );
  }
}
