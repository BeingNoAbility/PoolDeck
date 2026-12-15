import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/apps/scrutiny_rest_client.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_notifier_mixin.dart';

/// Session-scoped Layer-2 Scrutiny read-only telemetry ViewModel.
///
/// Design invariants:
/// - Completely optional & non-blocking: if Scrutiny is not installed or is
///   unreachable, PoolDeck continues smoothly on Layer-1 native TrueNAS health.
/// - Strict serial-first matching: when a physical disk reports a non-empty
///   serial number, ONLY `_bySerial[sn]` is consulted (zero `/dev/sdX`
///   letter-drift fallback!). Device-name matching is used solely when no
///   serial number is available.
/// - Single-flight deduplication (`_summaryInFlight`) prevents HTTP storms on
///   rapid dashboard updates; offline endpoints apply exponential backoff
///   (60s -> 120s -> 240s -> max 300s); online endpoints re-sync automatically
///   once the 5-minute TTL elapses and refresh per-drive SMART details cleanly
///   by generation without permanently freezing stale telemetry.
/// - Self-signed HTTPS Scrutiny endpoints surface a structured TOFU certificate
///   challenge so users can inspect & pin the fingerprint via [TofuTrustDialog].
class ScrutinyViewModel extends ChangeNotifier
    with SessionScopedNotifierMixin {
  ScrutinyViewModel({
    required this.nasRepository,
    this.clientOverride,
    this.onProfilePersisted,
    this.syncTtl = const Duration(minutes: 5),
    this.baseOfflineBackoff = const Duration(seconds: 60),
    this.maxOfflineBackoff = const Duration(minutes: 5),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final NasRepository nasRepository;
  final ScrutinyRestClient? clientOverride;
  final Future<void> Function(NasServerProfile updated)? onProfilePersisted;
  final Duration syncTtl;
  final Duration baseOfflineBackoff;
  final Duration maxOfflineBackoff;
  final DateTime Function() _clock;

  Uri? _activeEndpoint;
  bool _isAutoDetected = false;
  bool _loadingSummary = false;
  bool _reachable = false;
  String? _lastError;
  DateTime? _lastSyncedAt;
  DateTime? _nextRetryAfter;
  int _consecutiveFailures = 0;
  int _detailsGeneration = 0;
  Future<bool>? _summaryInFlight;

  TofuCertificateInfo? _pendingCertChallenge;
  String? _pendingCertServerKey;
  String? _pendingCertExpectedFp;

  final Map<String, ScrutinyDeviceSummaryDto> _bySerial = {};
  final Map<String, ScrutinyDeviceSummaryDto> _byDeviceName = {};
  final Map<String, ScrutinySmartDetailsDto> _detailsCache = {};
  final Set<String> _loadingDetailsKeys = {};

  Uri? get activeEndpoint => _activeEndpoint;
  bool get isAutoDetected => _isAutoDetected;
  bool get isConfigured => _activeEndpoint != null || clientOverride != null;
  bool get isLoadingSummary => _loadingSummary;
  bool get isReachable => _reachable;
  String? get lastError => _lastError;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  DateTime? get nextRetryAfter => _nextRetryAfter;
  int get consecutiveFailures => _consecutiveFailures;
  TofuCertificateInfo? get pendingCertChallenge => _pendingCertChallenge;
  String? get pendingCertExpectedFingerprint => _pendingCertExpectedFp;
  int get trackedDriveCount =>
      _bySerial.isNotEmpty ? _bySerial.length : _byDeviceName.length;

  bool get _isWithinOfflineCooldown {
    final until = _nextRetryAfter;
    if (until == null) return false;
    return _clock().isBefore(until);
  }

  bool get _isTtlExpired {
    final synced = _lastSyncedAt;
    if (synced == null) return true;
    return _clock().difference(synced) >= syncTtl;
  }

  void clearPendingCertChallenge() {
    if (_pendingCertChallenge == null) return;
    _pendingCertChallenge = null;
    _pendingCertServerKey = null;
    _pendingCertExpectedFp = null;
    safeNotifyListeners();
  }

  bool _shouldSkipOfflineRetry({required bool force}) =>
      !force && !_reachable && _isWithinOfflineCooldown;

  /// Resolves the best Scrutiny endpoint for the current connected NAS and
  /// triggers a silent background summary sync when configured.
  Future<void> syncForSnapshot(
    List<InstalledAppDto> installedApps, {
    bool force = false,
  }) async {
    final profile = nasRepository.activeProfile;
    if (profile == null) return;

    if (clientOverride != null) {
      _activeEndpoint = Uri.parse('http://127.0.0.1:8080');
      _isAutoDetected = true;
      if (force || !_reachable || _isTtlExpired) {
        if (_shouldSkipOfflineRetry(force: force)) return;
        await refreshSummary(invalidateDetails: force || _isTtlExpired);
      }
      return;
    }

    final displayHost = nasRepository.activeSession?.endpoint.displayHost;
    final nasHost = displayHost != null
        ? EndpointAddress.extractHost(displayHost)
        : EndpointAddress.extractHost(profile.lanHost);
    final hasCustom = profile.scrutinyBaseUrl != null &&
        profile.scrutinyBaseUrl!.trim().isNotEmpty;
    final resolved = ScrutinyEndpointResolver.resolveForSession(
      overrideUrl: profile.scrutinyBaseUrl,
      installedApps: installedApps,
      nasHost: nasHost,
    );

    if (resolved == null) {
      if (_activeEndpoint != null || _bySerial.isNotEmpty) {
        _activeEndpoint = null;
        _reachable = false;
        _lastSyncedAt = null;
        _nextRetryAfter = null;
        _consecutiveFailures = 0;
        _bySerial.clear();
        _byDeviceName.clear();
        _detailsCache.clear();
        safeNotifyListeners();
      }
      return;
    }

    final endpointChanged = _activeEndpoint != resolved;
    _activeEndpoint = resolved;
    _isAutoDetected = !hasCustom;
    if (endpointChanged) {
      _detailsGeneration++;
      _detailsCache.clear();
      _nextRetryAfter = null;
      _consecutiveFailures = 0;
      _pendingCertChallenge = null;
      _pendingCertServerKey = null;
      _pendingCertExpectedFp = null;
    }

    if (!force && !endpointChanged) {
      if (_shouldSkipOfflineRetry(force: force)) {
        return;
      }
      if (_reachable && !_isTtlExpired) {
        return;
      }
    }

    await refreshSummary(
      invalidateDetails: force || endpointChanged || _isTtlExpired,
    );
  }

  Future<ScrutinyRestClient?> _buildClient() async {
    if (clientOverride != null) return clientOverride;
    final endpoint = _activeEndpoint;
    if (endpoint == null) return null;
    String? pinnedFp;
    if (endpoint.scheme == 'https') {
      final key = TofuCertVerifier.serverKeyFor(endpoint);
      pinnedFp = await nasRepository.vaultService.getPinnedFingerprint(key);
      if (pinnedFp == null) {
        final nasUri = nasRepository.activeSession?.endpoint.wsUri;
        if (nasUri != null &&
            nasUri.host.toLowerCase() == endpoint.host.toLowerCase()) {
          pinnedFp = await nasRepository.vaultService.getPinnedFingerprint(
            TofuCertVerifier.serverKeyFor(nasUri),
          );
        }
      }
    }
    return HttpScrutinyRestClient(
      baseUri: endpoint,
      pinnedCertFingerprint: pinnedFp,
    );
  }

  /// Fetches `/api/summary` non-blockingly using single-flight deduplication
  /// and session-generation scoping.
  Future<bool> refreshSummary({bool invalidateDetails = false}) {
    final inflight = _summaryInFlight;
    if (inflight != null && !invalidateDetails) {
      return inflight;
    }
    final future = _runRefreshSummary(
      invalidateDetails: invalidateDetails,
      waitForPrevious: inflight,
    );
    _summaryInFlight = future;
    future.whenComplete(() {
      if (identical(_summaryInFlight, future)) {
        _summaryInFlight = null;
      }
    });
    return future;
  }

  Future<bool> _runRefreshSummary({
    required bool invalidateDetails,
    Future<bool>? waitForPrevious,
  }) async {
    if (waitForPrevious != null) {
      try {
        await waitForPrevious;
      } catch (_) {}
    }
    final client = await _buildClient();
    if (client == null) return false;
    _loadingSummary = true;
    _lastError = null;
    _pendingCertChallenge = null;
    _pendingCertServerKey = null;
    _pendingCertExpectedFp = null;
    safeNotifyListeners();

    var ok = false;
    List<ScrutinyDeviceSummaryDto> fetchedItems = const [];
    await runSessionScoped<List<ScrutinyDeviceSummaryDto>>(
      client.fetchSummary,
      onData: (items) {
        _bySerial.clear();
        _byDeviceName.clear();
        for (final item in items) {
          if (item.normalizedSerial.isNotEmpty) {
            _bySerial[item.normalizedSerial] = item;
          }
          if (item.normalizedDeviceName.isNotEmpty) {
            _byDeviceName[item.normalizedDeviceName] = item;
          }
        }
        if (invalidateDetails) {
          _detailsGeneration++;
          _detailsCache.clear();
        }
        _reachable = true;
        _lastError = null;
        _lastSyncedAt = _clock();
        _consecutiveFailures = 0;
        _nextRetryAfter = null;
        fetchedItems = items;
        ok = true;
      },
      onError: (e) {
        _reachable = false;
        _lastError = e.toString();
        _consecutiveFailures++;
        final multiplier = 1 << (_consecutiveFailures - 1).clamp(0, 4);
        final rawBackoff = Duration(
          milliseconds: baseOfflineBackoff.inMilliseconds * multiplier,
        );
        final clampedBackoff = rawBackoff > maxOfflineBackoff
            ? maxOfflineBackoff
            : rawBackoff;
        _nextRetryAfter = _clock().add(clampedBackoff);

        if (e is UntrustedCertificateException) {
          _pendingCertChallenge = e.certificate;
          _pendingCertServerKey = TofuCertVerifier.serverKeyFor(
            e.wsUri ?? _activeEndpoint!,
          );
          _pendingCertExpectedFp = null;
        } else if (e is CertificateMismatchException) {
          _pendingCertChallenge = e.certificate;
          _pendingCertServerKey = TofuCertVerifier.serverKeyFor(
            e.wsUri ?? _activeEndpoint!,
          );
          _pendingCertExpectedFp = e.expectedFingerprint;
        }
      },
      onFinally: () {
        _loadingSummary = false;
        safeNotifyListeners();
      },
    );
    if (ok && fetchedItems.isNotEmpty) {
      unawaited(_prefetchAllDetails(client, fetchedItems, _detailsGeneration));
    }
    return ok;
  }

  /// Pins the pending self-signed Scrutiny HTTPS certificate fingerprint in the
  /// OS Keychain TOFU store and immediately retries `/api/summary`.
  Future<bool> acceptPendingCertificateAndRetry() async {
    final cert = _pendingCertChallenge;
    final key = _pendingCertServerKey;
    if (cert == null || key == null) return false;
    await nasRepository.vaultService.savePinnedFingerprint(
      key,
      cert.sha256Fingerprint,
    );
    _pendingCertChallenge = null;
    _pendingCertServerKey = null;
    _pendingCertExpectedFp = null;
    _nextRetryAfter = null;
    _consecutiveFailures = 0;
    return refreshSummary(invalidateDetails: true);
  }

  /// Prefetches per-drive SMART/NVMe details in bounded concurrency (max 4)
  /// without blocking initial summary rendering so bay colors update immediately.
  Future<void> _prefetchAllDetails(
    ScrutinyRestClient client,
    List<ScrutinyDeviceSummaryDto> items,
    int detailsGen,
  ) async {
    final pending = items
        .where(
          (item) =>
              item.detailKey.trim().isNotEmpty &&
              !_detailsCache.containsKey(item.detailKey) &&
              !_loadingDetailsKeys.contains(item.detailKey),
        )
        .toList(growable: false);
    if (pending.isEmpty) return;

    const batchSize = 4;
    for (var i = 0; i < pending.length; i += batchSize) {
      if (isDisposed || detailsGen != _detailsGeneration) return;
      final batch = pending.sublist(
        i,
        (i + batchSize).clamp(0, pending.length),
      );
      var anyUpdated = false;
      await Future.wait(
        batch.map((summary) async {
          if (detailsGen != _detailsGeneration) return;
          if (_detailsCache.containsKey(summary.detailKey) ||
              _loadingDetailsKeys.contains(summary.detailKey)) {
            return;
          }
          _loadingDetailsKeys.add(summary.detailKey);
          await runSessionScoped<ScrutinySmartDetailsDto?>(
            () => client.fetchDeviceDetails(summary),
            onData: (details) {
              if (details != null && detailsGen == _detailsGeneration) {
                _detailsCache[summary.detailKey] = details;
                anyUpdated = true;
              }
            },
            onError: (err) {
              developer.log(
                'Scrutiny detail prefetch failed for ${summary.deviceName} (${summary.detailKey})',
                name: 'pooldeck.scrutiny',
                error: err,
              );
            },
            onFinally: () {
              _loadingDetailsKeys.remove(summary.detailKey);
            },
          );
        }),
      );
      if (anyUpdated && detailsGen == _detailsGeneration) {
        safeNotifyListeners();
      }
    }
  }

  /// Matches a TrueNAS physical drive against Scrutiny summaries using strict
  /// serial-number correlation.
  ///
  /// Safety invariant: when [disk] has a non-empty serial number, ONLY
  /// `_bySerial[sn]` is checked (returning `null` on miss rather than falling
  /// back to Linux `/dev/sdX` device letters, which can drift across reboots
  /// and misattribute bad-sector alerts to a healthy disk).
  ScrutinyDeviceSummaryDto? matchSummaryForDisk({
    required String deviceName,
    DiskDto? disk,
  }) {
    final sn = disk?.serial.trim().toUpperCase() ?? '';
    if (sn.isNotEmpty) {
      return _bySerial[sn];
    }
    final cleanDev = deviceName.trim().toLowerCase();
    if (cleanDev.isNotEmpty && _byDeviceName.containsKey(cleanDev)) {
      return _byDeviceName[cleanDev];
    }
    return null;
  }

  ScrutinySmartDetailsDto? cachedDetailsFor(ScrutinyDeviceSummaryDto summary) =>
      _detailsCache[summary.detailKey];

  bool isLoadingDetails(ScrutinyDeviceSummaryDto summary) =>
      _loadingDetailsKeys.contains(summary.detailKey);

  /// Lazily loads deep SMART / NVMe attribute details for a single drive when
  /// the user opens its hardware detail modal.
  Future<ScrutinySmartDetailsDto?> loadDetails(
    ScrutinyDeviceSummaryDto summary, {
    bool force = false,
  }) async {
    if (!force && _detailsCache.containsKey(summary.detailKey)) {
      return _detailsCache[summary.detailKey];
    }
    final client = await _buildClient();
    if (client == null) return null;

    final detailsGen = _detailsGeneration;
    _loadingDetailsKeys.add(summary.detailKey);
    safeNotifyListeners();

    ScrutinySmartDetailsDto? fetched;
    await runSessionScoped<ScrutinySmartDetailsDto?>(
      () => client.fetchDeviceDetails(summary),
      onData: (details) {
        if (details != null && detailsGen == _detailsGeneration) {
          _detailsCache[summary.detailKey] = details;
          fetched = details;
        }
      },
      onError: (_) {
        // Degrade quietly; summary stays intact.
      },
      onFinally: () {
        _loadingDetailsKeys.remove(summary.detailKey);
        safeNotifyListeners();
      },
    );
    return fetched;
  }

  /// Validates, persists, and immediately probes a custom Scrutiny base URL
  /// for the active server profile (pass empty string to clear override and
  /// return to automatic app-portal discovery).
  Future<({bool ok, String? error})> saveCustomEndpoint(
    String rawUrl, {
    required List<InstalledAppDto> installedApps,
  }) async {
    final profile = nasRepository.activeProfile;
    if (profile == null) {
      return (ok: false, error: 'No active server profile');
    }
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      final updated = profile.copyWith(clearScrutinyBaseUrl: true);
      nasRepository.syncActiveProfile(updated);
      await nasRepository.vaultService.saveProfile(updated);
      await onProfilePersisted?.call(updated);
      _activeEndpoint = null;
      _reachable = false;
      _lastSyncedAt = null;
      _nextRetryAfter = null;
      _consecutiveFailures = 0;
      _detailsGeneration++;
      _detailsCache.clear();
      await syncForSnapshot(installedApps, force: true);
      return (ok: true, error: null);
    }

    final displayHost = nasRepository.activeSession?.endpoint.displayHost;
    final nasHost = displayHost != null
        ? EndpointAddress.extractHost(displayHost)
        : EndpointAddress.extractHost(profile.lanHost);
    try {
      final validated = ScrutinyEndpointResolver.parseAndValidateUrl(
        trimmed,
        connectedNasHost: nasHost,
      );
      final updated = profile.copyWith(scrutinyBaseUrl: validated.toString());
      // Update endpoint & reset backoff BEFORE notifying profile listeners so
      // any concurrent `_onDashboardUpdated` -> `syncForSnapshot` sees the new
      // endpoint as already active instead of racing a duplicate refresh.
      _activeEndpoint = validated;
      _isAutoDetected = false;
      _nextRetryAfter = null;
      _consecutiveFailures = 0;
      _detailsGeneration++;
      _detailsCache.clear();
      nasRepository.syncActiveProfile(updated);
      await nasRepository.vaultService.saveProfile(updated);
      await onProfilePersisted?.call(updated);
      final reached = await refreshSummary(invalidateDetails: true);
      return (
        ok: reached,
        error: reached ? null : (_lastError ?? 'Unable to reach Scrutiny API'),
      );
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  void clear() {
    advanceSessionGeneration();
    _activeEndpoint = null;
    _isAutoDetected = false;
    _loadingSummary = false;
    _reachable = false;
    _lastError = null;
    _lastSyncedAt = null;
    _nextRetryAfter = null;
    _consecutiveFailures = 0;
    _detailsGeneration++;
    _summaryInFlight = null;
    _pendingCertChallenge = null;
    _pendingCertServerKey = null;
    _pendingCertExpectedFp = null;
    _bySerial.clear();
    _byDeviceName.clear();
    _detailsCache.clear();
    _loadingDetailsKeys.clear();
    safeNotifyListeners();
  }

  @override
  void dispose() {
    markDisposed();
    super.dispose();
  }
}
