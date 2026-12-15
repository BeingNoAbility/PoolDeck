import 'dart:async';

import 'package:flutter/foundation.dart';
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
/// - Serial-first matching prevents `/dev/sdX` letter-drift misattribution.
/// - After `/api/summary` hydrates, per-drive deep SMART/NVMe details are
///   prefetched in bounded background concurrency so drive bay cards reflect
///   real SMART 05/C5/C6/199 & NVMe wear immediately without waiting for tap.
class ScrutinyViewModel extends ChangeNotifier
    with SessionScopedNotifierMixin {
  ScrutinyViewModel({
    required this.nasRepository,
    this.clientOverride,
    this.onProfilePersisted,
  });

  final NasRepository nasRepository;
  final ScrutinyRestClient? clientOverride;
  final Future<void> Function(NasServerProfile updated)? onProfilePersisted;

  Uri? _activeEndpoint;
  bool _isAutoDetected = false;
  bool _loadingSummary = false;
  bool _reachable = false;
  String? _lastError;
  DateTime? _lastSyncedAt;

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
  int get trackedDriveCount => _bySerial.isNotEmpty
      ? _bySerial.length
      : _byDeviceName.length;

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
      if (force || !_reachable) {
        await refreshSummary();
      }
      return;
    }

    final nasHost = nasRepository.activeSession?.endpoint.displayHost
            .split(':')
            .first ??
        profile.lanHost;
    final hasCustom =
        profile.scrutinyBaseUrl != null && profile.scrutinyBaseUrl!.trim().isNotEmpty;
    final resolved = ScrutinyEndpointResolver.resolveForSession(
      overrideUrl: profile.scrutinyBaseUrl,
      installedApps: installedApps,
      nasHost: nasHost,
    );

    if (resolved == null) {
      if (_activeEndpoint != null || _bySerial.isNotEmpty) {
        _activeEndpoint = null;
        _reachable = false;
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
      _detailsCache.clear();
    }
    if (force || endpointChanged || !_reachable) {
      await refreshSummary();
    }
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

  /// Fetches `/api/summary` non-blockingly using session-generation scoping.
  Future<bool> refreshSummary() async {
    final client = await _buildClient();
    if (client == null) return false;
    _loadingSummary = true;
    _lastError = null;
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
        _reachable = true;
        _lastError = null;
        _lastSyncedAt = DateTime.now();
        fetchedItems = items;
        ok = true;
      },
      onError: (e) {
        _reachable = false;
        _lastError = e.toString();
      },
      onFinally: () {
        _loadingSummary = false;
        safeNotifyListeners();
      },
    );
    if (ok && fetchedItems.isNotEmpty) {
      unawaited(_prefetchAllDetails(client, fetchedItems));
    }
    return ok;
  }

  /// Prefetches per-drive SMART/NVMe details in bounded concurrency (max 4)
  /// without blocking initial summary rendering so bay colors update immediately.
  Future<void> _prefetchAllDetails(
    ScrutinyRestClient client,
    List<ScrutinyDeviceSummaryDto> items,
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
      if (isDisposed) return;
      final batch = pending.sublist(
        i,
        (i + batchSize).clamp(0, pending.length),
      );
      var anyUpdated = false;
      await Future.wait(
        batch.map((summary) async {
          if (_detailsCache.containsKey(summary.detailKey) ||
              _loadingDetailsKeys.contains(summary.detailKey)) {
            return;
          }
          _loadingDetailsKeys.add(summary.detailKey);
          await runSessionScoped<ScrutinySmartDetailsDto?>(
            () => client.fetchDeviceDetails(summary),
            onData: (details) {
              if (details != null) {
                _detailsCache[summary.detailKey] = details;
                anyUpdated = true;
              }
            },
            onError: (_) {},
            onFinally: () {
              _loadingDetailsKeys.remove(summary.detailKey);
            },
          );
        }),
      );
      if (anyUpdated) {
        safeNotifyListeners();
      }
    }
  }

  /// Matches a TrueNAS physical drive against Scrutiny summaries using strict
  /// serial-number correlation first, falling back to device name only when
  /// serial is unavailable.
  ScrutinyDeviceSummaryDto? matchSummaryForDisk({
    required String deviceName,
    DiskDto? disk,
  }) {
    final sn = disk?.serial.trim().toUpperCase() ?? '';
    if (sn.isNotEmpty && _bySerial.containsKey(sn)) {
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

    _loadingDetailsKeys.add(summary.detailKey);
    safeNotifyListeners();

    ScrutinySmartDetailsDto? fetched;
    await runSessionScoped<ScrutinySmartDetailsDto?>(
      () => client.fetchDeviceDetails(summary),
      onData: (details) {
        if (details != null) {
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
      _detailsCache.clear();
      await syncForSnapshot(installedApps, force: true);
      return (ok: true, error: null);
    }

    final nasHost = nasRepository.activeSession?.endpoint.displayHost
            .split(':')
            .first ??
        profile.lanHost;
    try {
      final validated = ScrutinyEndpointResolver.parseAndValidateUrl(
        trimmed,
        connectedNasHost: nasHost,
      );
      final updated = profile.copyWith(scrutinyBaseUrl: validated.toString());
      nasRepository.syncActiveProfile(updated);
      await nasRepository.vaultService.saveProfile(updated);
      await onProfilePersisted?.call(updated);
      _activeEndpoint = validated;
      _isAutoDetected = false;
      _detailsCache.clear();
      final reached = await refreshSummary();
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
