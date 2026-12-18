import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';

/// Exception thrown when a configured Scrutiny URL violates PoolDeck's local-network
/// transport safety policy (e.g. plaintext HTTP pointing to a public internet host).
class UnsafeScrutinyEndpointException implements Exception {
  const UnsafeScrutinyEndpointException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Strictly read-only HTTP client for Scrutiny (`GET /api/summary` and
/// `GET /api/device/<detailKey>/details`).
abstract interface class ScrutinyRestClient {
  Future<List<ScrutinyDeviceSummaryDto>> fetchSummary();

  Future<ScrutinySmartDetailsDto?> fetchDeviceDetails(
    ScrutinyDeviceSummaryDto summary, {
    String durationKey = 'week',
  });
}

/// Resolves and validates a Scrutiny endpoint URL either from a user-configured
/// override (`NasServerProfile.scrutinyBaseUrl`) or automatically from a running
/// Scrutiny app detected in TrueNAS `app.query`.
class ScrutinyEndpointResolver {
  const ScrutinyEndpointResolver._();

  /// Validates that [rawUrl] is a clean `http://` or `https://` URI and refuses
  /// plaintext `http://` targeting public internet hosts (plaintext HTTP is
  /// permitted strictly for RFC1918 LAN IPs, CGNAT/Tailscale `100.64.0.0/10`,
  /// loopback, `.local`/`.lan`/`.home.arpa` hosts, or the connected NAS host).
  static Uri parseAndValidateUrl(
    String rawUrl, {
    String? connectedNasHost,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw const UnsafeScrutinyEndpointException('Scrutiny URL is empty.');
    }
    final normalized =
        trimmed.contains('://') ? trimmed : 'http://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const UnsafeScrutinyEndpointException(
        'Scrutiny URL must start with http:// or https:// and include a valid host.',
      );
    }
    if (uri.scheme == 'http' &&
        !isAllowedPlainHttpHost(uri.host, connectedNasHost: connectedNasHost)) {
      throw const UnsafeScrutinyEndpointException(
        'Plaintext HTTP for Scrutiny is restricted to LAN/Tailscale/loopback hosts; use HTTPS for public domains.',
      );
    }
    // Strip trailing slashes from base path for clean `/api/...` joining.
    final cleanPath = uri.path.replaceAll(RegExp(r'/+$'), '');
    return uri.replace(path: cleanPath, query: null, fragment: null);
  }

  static bool isAllowedPlainHttpHost(
    String host, {
    String? connectedNasHost,
  }) {
    final lower = host.trim().toLowerCase();
    if (lower.isEmpty) return false;
    if (connectedNasHost != null &&
        lower == connectedNasHost.trim().toLowerCase()) {
      return true;
    }
    if (lower == 'localhost' ||
        lower == '::1' ||
        lower.endsWith('.local') ||
        lower.endsWith('.lan') ||
        lower.endsWith('.home.arpa') ||
        lower.endsWith('.ts.net') ||
        !lower.contains('.')) {
      return true;
    }
    final parsed = InternetAddress.tryParse(lower);
    if (parsed != null) {
      if (parsed.isLoopback || parsed.isLinkLocal) return true;
      if (parsed.type == InternetAddressType.IPv4) {
        final b = parsed.rawAddress;
        // 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10 (Tailscale/CGNAT)
        if (b[0] == 10) return true;
        if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
        if (b[0] == 192 && b[1] == 168) return true;
        if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return true;
        if (b[0] == 127) return true;
      } else if (parsed.type == InternetAddressType.IPv6) {
        // fc00::/7 Unique Local Address
        final first = parsed.rawAddress[0];
        if ((first & 0xfe) == 0xfc) return true;
      }
    }
    return false;
  }

  /// Auto-detects a Scrutiny base URI from installed TrueNAS apps (preferring
  /// explicit `overrideUrl` if configured on the profile).
  static Uri? resolveForSession({
    String? overrideUrl,
    required List<InstalledAppDto> installedApps,
    required String nasHost,
  }) {
    if (overrideUrl != null && overrideUrl.trim().isNotEmpty) {
      try {
        return parseAndValidateUrl(overrideUrl, connectedNasHost: nasHost);
      } catch (_) {
        return null;
      }
    }
    const detector = AppFingerprintDetector();
    for (final app in installedApps) {
      final matches = detector.detectMatchesForApp(app);
      if (!matches.any((m) => m.fingerprintId == 'scrutiny')) continue;
      // Prefer explicit Web UI portal from TrueNAS app metadata.
      for (final rawPortal in app.portals.values) {
        final portalUri = Uri.tryParse(rawPortal.trim());
        if (portalUri != null &&
            (portalUri.scheme == 'http' || portalUri.scheme == 'https')) {
          final resolvedHost = (portalUri.host.isEmpty ||
                  portalUri.host == '0.0.0.0' ||
                  portalUri.host == '127.0.0.1')
              ? nasHost
              : portalUri.host;
          final candidate = portalUri.replace(
            host: resolvedHost,
            path: portalUri.path.replaceAll(RegExp(r'/+$'), ''),
            query: null,
            fragment: null,
          );
          if (candidate.scheme == 'https' ||
              isAllowedPlainHttpHost(
                candidate.host,
                connectedNasHost: nasHost,
              )) {
            return candidate;
          }
        }
      }
      // Fallback to published Web UI port on the connected NAS host.
      final webPort = app.preferredWebPort;
      if (webPort != null) {
        final candidate = Uri(
          scheme: 'http',
          host: nasHost,
          port: webPort,
        );
        if (isAllowedPlainHttpHost(nasHost, connectedNasHost: nasHost)) {
          return candidate;
        }
      }
    }
    return null;
  }
}

/// Pure `dart:io` read-only Scrutiny REST client:
/// - Strictly HTTP `GET` only; never follows redirects (`followRedirects = false`);
/// - 5-second hard timeout so an offline Scrutiny app never slows PoolDeck;
/// - HTTPS connections enforce TOFU pinning via [TofuCertVerifier].
class HttpScrutinyRestClient implements ScrutinyRestClient {
  HttpScrutinyRestClient({
    required this.baseUri,
    this.certVerifier = const TofuCertVerifier(),
    this.pinnedCertFingerprint,
    this.timeout = const Duration(seconds: 5),
  });

  static const int kMaxResponseBytes = 8 * 1024 * 1024; // 8 MB streaming cap

  final Uri baseUri;
  final TofuCertVerifier certVerifier;
  final String? pinnedCertFingerprint;
  final Duration timeout;

  Future<Map<String, dynamic>?> _getJson(
    String apiPath, {
    Map<String, String>? query,
  }) async {
    final prefix = baseUri.path.replaceAll(RegExp(r'/+$'), '');
    final uri = baseUri.replace(
      path: '$prefix$apiPath',
      queryParameters: query,
    );
    TofuCertificateInfo? rejectedCert;
    final expectedPort = uri.hasPort
        ? uri.port
        : (uri.scheme == 'https' ? 443 : 80);
    final client = uri.scheme == 'https'
        ? certVerifier.createHttpClient(
            pinnedFingerprint: pinnedCertFingerprint,
            connectionTimeout: timeout,
            expectedHost: uri.host,
            expectedPort: expectedPort,
            onRejected: (info) => rejectedCert = info,
          )
        : (HttpClient()..connectionTimeout = timeout);

    try {
      final req = await client.getUrl(uri).timeout(timeout);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(timeout);
      if (resp.contentLength > kMaxResponseBytes) {
        throw HttpException(
          'Scrutiny GET $apiPath response exceeds ${kMaxResponseBytes ~/ (1024 * 1024)} MB safety cap.',
          uri: uri,
        );
      }
      final builder = BytesBuilder(copy: false);
      var totalBytes = 0;
      await () async {
        await for (final chunk in resp) {
          totalBytes += chunk.length;
          if (totalBytes > kMaxResponseBytes) {
            throw HttpException(
              'Scrutiny GET $apiPath response exceeded ${kMaxResponseBytes ~/ (1024 * 1024)} MB safety cap.',
              uri: uri,
            );
          }
          builder.add(chunk);
        }
      }()
          .timeout(timeout);
      final body = utf8.decode(builder.takeBytes(), allowMalformed: true);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException(
          'Scrutiny GET $apiPath failed (${resp.statusCode})',
          uri: uri,
        );
      }
      final decoded = jsonDecode(body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } on HandshakeException {
      if (rejectedCert != null) {
        if (pinnedCertFingerprint != null &&
            pinnedCertFingerprint!.isNotEmpty) {
          throw CertificateMismatchException(
            certificate: rejectedCert!,
            expectedFingerprint: pinnedCertFingerprint!,
            wsUri: uri,
          );
        }
        throw UntrustedCertificateException(
          rejectedCert!,
          wsUri: uri,
        );
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<List<ScrutinyDeviceSummaryDto>> fetchSummary() async {
    final decoded = await _getJson('/api/summary');
    if (decoded == null) return const [];
    final data = decoded['data'];
    if (data is! Map) return const [];
    final rawSummary = data['summary'];
    if (rawSummary is! Map) return const [];

    final out = <ScrutinyDeviceSummaryDto>[];
    for (final entry in rawSummary.entries) {
      if (entry.value is! Map) continue;
      final dto = ScrutinyDeviceSummaryDto.fromSummaryEntry(
        entry.key.toString(),
        Map<String, dynamic>.from(entry.value as Map),
      );
      if (!dto.archived) {
        out.add(dto);
      }
    }
    return out;
  }

  @override
  Future<ScrutinySmartDetailsDto?> fetchDeviceDetails(
    ScrutinyDeviceSummaryDto summary, {
    String durationKey = 'week',
  }) async {
    if (summary.detailKey.trim().isEmpty) return null;
    final encodedKey = Uri.encodeComponent(summary.detailKey.trim());
    final decoded = await _getJson(
      '/api/device/$encodedKey/details',
      query: {'duration_key': durationKey},
    );
    if (decoded == null) return null;
    return ScrutinySmartDetailsDto.fromDetailsResponse(
      fallbackSummary: summary,
      json: decoded,
    );
  }
}

/// Deterministic zero-network Scrutiny client for Demo / automated E2E tests.
class InMemoryDemoScrutinyClient implements ScrutinyRestClient {
  InMemoryDemoScrutinyClient({
    List<ScrutinySmartDetailsDto>? fixtures,
  }) : _fixtures = fixtures ?? _defaultFixtures();

  final List<ScrutinySmartDetailsDto> _fixtures;

  static List<ScrutinySmartDetailsDto> _defaultFixtures() {
    final now = DateTime.now().toUtc();
    const sdbSummary = ScrutinyDeviceSummaryDto(
      detailKey: '11111111-1111-4111-8111-000000000001',
      wwn: '0x50014ee269000001',
      deviceName: 'sdb',
      serialNumber: 'WD-WMC123401',
      modelName: 'WDC WD80EFZZ-68BTXN0',
      firmware: '81.00A81',
      protocol: 'ATA',
      deviceStatusBitmask: 0,
      powerOnHours: 14280,
      temperatureCelsius: 35,
    );
    const sdeSummary = ScrutinyDeviceSummaryDto(
      detailKey: '11111111-1111-4111-8111-000000000004',
      wwn: '0x50014ee269000004',
      deviceName: 'sde',
      serialNumber: 'WD-WMC123404',
      modelName: 'WDC WD80EFZZ-68BTXN0',
      firmware: '81.00A81',
      protocol: 'ATA',
      deviceStatusBitmask: 2, // Failed Scrutiny heuristics (reallocated sectors)
      powerOnHours: 21840,
      temperatureCelsius: 46,
    );
    const nvme0Summary = ScrutinyDeviceSummaryDto(
      detailKey: '11111111-1111-4111-8111-000000000010',
      wwn: 'eui.002538b123456789',
      deviceName: 'nvme0n1',
      serialNumber: 'S64GNX0T1122',
      modelName: 'Samsung 990 PRO 4TB',
      firmware: '4B2QJXD7',
      protocol: 'NVMe',
      deviceStatusBitmask: 0,
      powerOnHours: 6120,
      temperatureCelsius: 39,
    );
    return [
      ScrutinySmartDetailsDto(
        summary: sdbSummary,
        powerOnHours: 14280,
        powerCycleCount: 42,
        temperatureCelsius: 35,
        reallocatedSectors: 0,
        reportedUncorrectable: 0,
        commandTimeout: 0,
        currentPendingSectors: 0,
        offlineUncorrectable: 0,
        snapshotDate: now,
      ),
      ScrutinySmartDetailsDto(
        summary: sdeSummary,
        powerOnHours: 21840,
        powerCycleCount: 89,
        temperatureCelsius: 46,
        reallocatedSectors: 4,
        reportedUncorrectable: 0,
        commandTimeout: 1,
        currentPendingSectors: 2,
        offlineUncorrectable: 0,
        snapshotDate: now,
      ),
      ScrutinySmartDetailsDto(
        summary: nvme0Summary,
        powerOnHours: 6120,
        powerCycleCount: 31,
        temperatureCelsius: 39,
        totalBytesWritten: 48 * 1024 * 1024 * 1024 * 1024, // 48 TBW
        nvmePercentageUsed: 8,
        nvmeAvailableSpare: 100,
        nvmeMediaErrors: 0,
        nvmeCriticalWarning: 0,
        snapshotDate: now,
      ),
    ];
  }

  @override
  Future<List<ScrutinyDeviceSummaryDto>> fetchSummary() async =>
      _fixtures.map((f) => f.summary).toList(growable: false);

  @override
  Future<ScrutinySmartDetailsDto?> fetchDeviceDetails(
    ScrutinyDeviceSummaryDto summary, {
    String durationKey = 'week',
  }) async {
    for (final f in _fixtures) {
      if (f.summary.detailKey == summary.detailKey) return f;
    }
    return null;
  }
}
