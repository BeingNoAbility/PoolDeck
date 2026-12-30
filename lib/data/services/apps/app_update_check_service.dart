import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/domain/models/app_runtime_info.dart';
import 'package:pooldeck/domain/use_cases/app_version_comparator.dart';

/// Zero-telemetry, user-initiated GitHub Releases update checker for non-Play
/// PoolDeck builds.
///
/// Security & privacy invariants:
/// - **Zero background traffic**: invoked strictly on manual user click.
/// - **Play Store hard block**: immediately returns
///   [AppUpdateCheckResult.managedByPlayStore] with zero HTTP traffic whenever
///   [AppRuntimeInfo.isPlayStoreBuild] is `true`.
/// - **Standard system CA TLS only**: never uses `TofuCertVerifier` or custom
///   `badCertificateCallback`.
/// - **No redirects, bounded response**: enforces `followRedirects = false`,
///   `maxRedirects = 0`, 10s overall deadline, and 256 KiB streaming cap.
/// - **Minimal zero-telemetry headers**: sends only `Accept`,
///   `X-GitHub-Api-Version`, and static `User-Agent: PoolDeck`.
/// - **Strict origin allowlist**: rejects drafts, prereleases, and any
///   `html_url` outside `https://github.com/BeingNoAbility/PoolDeck/releases/`.
class HttpAppUpdateCheckService implements AppUpdateChecker {
  HttpAppUpdateCheckService({
    Uri? endpointOverride,
    HttpClient Function()? httpClientFactory,
    this.timeout = defaultTimeout,
  })  : _endpoint = endpointOverride ?? defaultLatestReleaseEndpoint,
        _httpClientFactory = httpClientFactory ?? _defaultHttpClient;

  static final Uri defaultLatestReleaseEndpoint = Uri.parse(
    'https://api.github.com/repos/BeingNoAbility/PoolDeck/releases/latest',
  );

  static const Duration defaultTimeout = Duration(seconds: 10);
  static const int kMaxResponseBytes = 256 * 1024;
  static const int kMaxReleaseNotesBytes = 32 * 1024;

  static const String kAcceptHeader = 'application/vnd.github+json';
  static const String kGitHubApiVersionHeader = 'X-GitHub-Api-Version';
  static const String kGitHubApiVersion = '2022-11-28';
  static const String kUserAgent = 'PoolDeck';

  static const String kAllowedReleaseHost = 'github.com';
  static const String kAllowedReleasePathPrefix =
      '/BeingNoAbility/PoolDeck/releases/';

  final Uri _endpoint;
  final HttpClient Function() _httpClientFactory;
  final Duration timeout;

  static HttpClient _defaultHttpClient() => HttpClient();

  /// Strict origin and path allowlist for GitHub release links (`UPD-02`).
  ///
  /// Permits only `https://github.com/BeingNoAbility/PoolDeck/releases/...`
  /// with no explicit port, no userinfo, and no `..` path traversal segments.
  static bool isAllowedReleaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.contains(r'\') ||
        trimmed.contains('\r') ||
        trimmed.contains('\n')) {
      return false;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return false;
    if (uri.scheme != 'https') return false;
    if (uri.host.toLowerCase() != kAllowedReleaseHost) return false;
    if (uri.hasPort) return false;
    // Also reject explicit default ports such as `:443`, which Dart's Uri
    // normalizes away so `uri.hasPort` becomes `false`.
    if (!trimmed.toLowerCase().startsWith('https://')) return false;
    final afterScheme = trimmed.substring('https://'.length);
    final rawAuthority = afterScheme.split(RegExp(r'[/?#]')).first;
    if (rawAuthority.contains(':')) return false;
    if (uri.userInfo.isNotEmpty) return false;

    final rawPath = uri.path;
    if (rawPath.contains('..')) return false;
    final String decodedPath;
    try {
      decodedPath = Uri.decodeComponent(rawPath);
    } on ArgumentError {
      return false;
    }
    if (decodedPath.contains('..') || decodedPath.contains(r'\')) return false;

    final normalizedPath = uri.normalizePath().path;
    if (normalizedPath.contains('..')) return false;
    if (!normalizedPath.startsWith(kAllowedReleasePathPrefix)) return false;
    return true;
  }

  /// Truncates release notes markdown to at most [maxBytes] UTF-8 bytes (and
  /// characters) cleanly on a Unicode scalar boundary.
  static String truncateReleaseNotes(
    String raw, {
    int maxBytes = kMaxReleaseNotesBytes,
  }) {
    if (raw.isEmpty || maxBytes <= 0) return '';
    final encoded = utf8.encode(raw);
    if (encoded.length <= maxBytes && raw.length <= maxBytes) return raw;

    final cap = encoded.length < maxBytes ? encoded.length : maxBytes;
    var end = cap;
    while (end > 0 && (encoded[end - 1] & 0xC0) == 0x80) {
      end--;
    }
    if (end > 0) {
      final lead = encoded[end - 1];
      final expectedLen = (lead & 0x80) == 0
          ? 1
          : (lead & 0xE0) == 0xC0
              ? 2
              : (lead & 0xF0) == 0xE0
                  ? 3
                  : 4;
      final available = cap - (end - 1);
      if (available < expectedLen) {
        end--;
      } else {
        end = (end - 1) + expectedLen;
      }
    }
    final truncated = utf8.decode(encoded.sublist(0, end));
    return truncated.length <= maxBytes
        ? truncated
        : truncated.substring(0, maxBytes);
  }

  @override
  Future<AppUpdateCheckResult> checkForUpdates(
    AppRuntimeInfo runtimeInfo,
  ) async {
    if (runtimeInfo.isPlayStoreBuild) {
      return AppUpdateCheckResult.managedByPlayStore(
        currentVersion: runtimeInfo.version,
      );
    }

    final deadline = DateTime.now().add(timeout);
    Duration remainingBudget() {
      final rem = deadline.difference(DateTime.now());
      if (rem <= Duration.zero) {
        throw TimeoutException('Update check timed out.', timeout);
      }
      return rem;
    }

    final client = _httpClientFactory();
    client
      ..connectionTimeout = timeout
      ..userAgent = kUserAgent;

    try {
      final req = await client.getUrl(_endpoint).timeout(remainingBudget());
      req.followRedirects = false;
      req.maxRedirects = 0;
      req.headers
        ..set(HttpHeaders.acceptHeader, kAcceptHeader)
        ..set(kGitHubApiVersionHeader, kGitHubApiVersion)
        ..set(HttpHeaders.userAgentHeader, kUserAgent);

      final resp = await req.close().timeout(remainingBudget());

      final isRateLimited = resp.statusCode == HttpStatus.tooManyRequests ||
          (resp.statusCode == HttpStatus.forbidden &&
              resp.headers.value('x-ratelimit-remaining')?.trim() == '0');
      if (isRateLimited) {
        await resp.drain<void>().timeout(remainingBudget());
        return AppUpdateCheckResult.rateLimited(
          currentVersion: runtimeInfo.version,
          errorDetail: 'HTTP ${resp.statusCode}',
        );
      }

      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>().timeout(remainingBudget());
        return AppUpdateCheckResult.networkError(
          currentVersion: runtimeInfo.version,
          errorDetail: 'HTTP ${resp.statusCode}',
        );
      }

      if (resp.contentLength > kMaxResponseBytes) {
        return AppUpdateCheckResult.networkError(
          currentVersion: runtimeInfo.version,
          errorDetail: 'Response exceeds $kMaxResponseBytes byte cap.',
        );
      }

      final builder = BytesBuilder(copy: false);
      var totalBytes = 0;
      await () async {
        await for (final chunk in resp) {
          remainingBudget();
          totalBytes += chunk.length;
          if (totalBytes > kMaxResponseBytes) {
            throw HttpException(
              'Update metadata exceeded $kMaxResponseBytes byte safety cap.',
              uri: _endpoint,
            );
          }
          builder.add(chunk);
        }
      }()
          .timeout(remainingBudget());

      final decoded = jsonDecode(utf8.decode(builder.takeBytes()));
      if (decoded is! Map) {
        return AppUpdateCheckResult.networkError(
          currentVersion: runtimeInfo.version,
          errorDetail: 'Unexpected release payload.',
        );
      }
      return _evaluateReleasePayload(
        Map<String, dynamic>.from(decoded),
        currentVersion: runtimeInfo.version,
      );
    } on TimeoutException catch (e) {
      return AppUpdateCheckResult.networkError(
        currentVersion: runtimeInfo.version,
        errorDetail: e.message ?? 'Request timed out',
      );
    } catch (e) {
      return AppUpdateCheckResult.networkError(
        currentVersion: runtimeInfo.version,
        errorDetail: e.toString(),
      );
    } finally {
      client.close(force: true);
    }
  }

  AppUpdateCheckResult _evaluateReleasePayload(
    Map<String, dynamic> payload, {
    required String currentVersion,
  }) {
    if (payload['draft'] == true || payload['prerelease'] == true) {
      return AppUpdateCheckResult.networkError(
        currentVersion: currentVersion,
        errorDetail: 'Ignored draft or prerelease entry.',
      );
    }

    final tagName = payload['tag_name']?.toString().trim() ?? '';
    final parsedLatest = AppVersionComparator.parse(tagName);
    if (parsedLatest == null) {
      return AppUpdateCheckResult.networkError(
        currentVersion: currentVersion,
        errorDetail: 'Invalid release tag version.',
      );
    }

    final htmlUrl = payload['html_url']?.toString().trim() ?? '';
    if (!isAllowedReleaseUrl(htmlUrl)) {
      return AppUpdateCheckResult.networkError(
        currentVersion: currentVersion,
        errorDetail: 'Rejected disallowed release URL.',
      );
    }

    final publishedRaw = payload['published_at']?.toString().trim() ?? '';
    final publishedAt =
        publishedRaw.isEmpty ? null : DateTime.tryParse(publishedRaw);
    final rawBody = payload['body']?.toString() ?? '';
    final truncatedBody = truncateReleaseNotes(rawBody);

    final release = AppReleaseInfo(
      tagName: tagName,
      version: parsedLatest.canonicalVersion,
      releaseUrl: htmlUrl,
      publishedAt: publishedAt,
      releaseNotesMarkdown: truncatedBody,
    );

    if (AppVersionComparator.isNewer(release.version, currentVersion)) {
      return AppUpdateCheckResult.updateAvailable(
        currentVersion: currentVersion,
        latestRelease: release,
      );
    }
    return AppUpdateCheckResult.upToDate(
      currentVersion: currentVersion,
      latestRelease: release,
    );
  }
}
