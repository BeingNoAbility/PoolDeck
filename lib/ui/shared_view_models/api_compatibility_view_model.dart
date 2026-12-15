import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';

/// Runtime API Compatibility Coordinator:
/// - Calls official read-only `core.get_methods` directly against the user's
///   connected TrueNAS server (100% local, zero silent internet calls).
/// - Diffs PoolDeck's expected contracts against the live server JSON Schema.
/// - Synchronizes breaking write-method locks down into [TrueNasRpcClient] so
///   both UI buttons (greyed-out lock) and transport layer stay protected.
class ApiCompatibilityViewModel extends ChangeNotifier {
  ApiCompatibilityViewModel({
    required this.rpcClient,
    required this.nasRepository,
    this.diffUseCase = const ApiCompatibilityDiffUseCase(),
    this.onCapabilitiesRefined,
  });

  final TrueNasRpcClient rpcClient;
  final NasRepository nasRepository;
  final ApiCompatibilityDiffUseCase diffUseCase;
  final VoidCallback? onCapabilitiesRefined;

  bool _inspecting = false;
  bool _disposed = false;
  int _sessionGeneration = 0;
  ApiCompatibilitySummary _summary = const ApiCompatibilitySummary();

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  bool get inspecting => _inspecting;
  ApiCompatibilitySummary get summary => _summary;
  bool get isInspected => _summary.isInspected;
  bool get hasIncompatibleLocks => _summary.hasIncompatibleLocks;

  bool isMethodLocked(String method) => _summary.isMethodLocked(method);

  bool isAnyMethodLocked(Iterable<String> methods) =>
      methods.any(_summary.isMethodLocked);

  List<ApiMethodCompatReport> lockedReportsForMethods(
    Iterable<String> methods,
  ) =>
      _summary.lockedReportsForMethods(methods);

  List<ApiMethodCompatReport> lockedReportsForDomain(String domain) =>
      _summary.lockedReportsForDomain(domain);

  void clear() {
    _sessionGeneration++;
    _inspecting = false;
    _summary = const ApiCompatibilitySummary();
    rpcClient.clearIncompatibleLocks();
    _safeNotify();
  }

  /// Lazily queries `core.get_methods` from the connected TrueNAS server and
  /// updates both UI compatibility badges and transport-layer write locks.
  ///
  /// Uses a lightweight (<50 KB) version-keyed cache stored in
  /// [ConfigVaultService] so reconnects to the same TrueNAS version skip
  /// re-downloading the 4.6 MB `core.get_methods` payload (0 B / 0 ms).
  Future<void> inspectConnectedServer({bool force = false}) async {
    if (!nasRepository.isConnected) return;
    if (_inspecting && !force) return;
    if (_summary.isInspected && !force) return;

    final gen = _sessionGeneration;
    _inspecting = true;
    _safeNotify();
    try {
      var version = 'TrueNAS';
      try {
        final v = await rpcClient.call('system.version');
        if (v != null && v.toString().trim().isNotEmpty) {
          version = v.toString().trim();
        }
      } catch (_) {}
      if (gen != _sessionGeneration || _disposed) return;

      final profile = nasRepository.activeProfile;
      final dialect = nasRepository.activeDialect;
      final callerIsFullAdmin = !nasRepository.isServerDowngradedReadOnly &&
          (nasRepository.currentUser?.isFullAdmin ??
              (nasRepository.accessMode != SessionAccessMode.serverReadOnly));
      final rbacScope = callerIsFullAdmin ? 'full_admin' : 'rbac_restricted';
      final contractFp = computePoolDeckContractFingerprint(
        dialect.expectedContracts,
        rbacScope,
        dialect.id,
      );
      final canUseCache = !force && profile != null && !profile.isDemo;
      if (canUseCache) {
        try {
          final cachedJson = await nasRepository.configVaultService
              .loadApiCompatCache(
            serverId: profile.id,
            serverVersion: version,
            contractFingerprint: contractFp,
          );
          if (gen != _sessionGeneration || _disposed) return;
          if (cachedJson != null) {
            final restored = ApiCompatibilitySummary.fromJson(
              cachedJson,
              fromCache: true,
            );
            final rawExposed = cachedJson['exposedMethods'];
            if (restored.isInspected &&
                restored.reports.isNotEmpty &&
                rawExposed is List &&
                rawExposed.isNotEmpty) {
              final exposedSet = rawExposed
                  .map((e) => e.toString())
                  .where((e) => e.isNotEmpty)
                  .toSet();
              nasRepository.refineLiveCapabilities(
                exposedSet,
                callerIsFullAdmin: callerIsFullAdmin,
              );
              _summary = restored;
              rpcClient.setIncompatibleLocks(_summary.incompatibleWriteLocks);
              onCapabilitiesRefined?.call();
              return;
            }
          }
        } catch (_) {
          // Cache read failure falls through cleanly to live schema inspection.
        }
      }

      final raw = await rpcClient.call(
        'core.get_methods',
        const [null, 'WS'],
        const Duration(seconds: 25),
      );
      if (gen != _sessionGeneration || _disposed) return;
      if (raw is Map) {
        final liveMap = raw.map((k, v) => MapEntry(k.toString(), v));
        // Refine version-derived capabilities against the connected server's
        // actual exposed methods so unsupported modules are hidden automatically
        // on older or restricted builds.
        nasRepository.refineLiveCapabilities(
          liveMap.keys.toSet(),
          callerIsFullAdmin: callerIsFullAdmin,
        );
        _applyEvaluation(
          serverVersion: version,
          liveMethods: liveMap,
          callerIsFullAdmin: callerIsFullAdmin,
        );
        onCapabilitiesRefined?.call();
        if (profile != null && !profile.isDemo && _summary.isInspected) {
          try {
            final cachePayload = Map<String, dynamic>.from(_summary.toJson())
              ..['exposedMethods'] = (liveMap.keys.toList()..sort());
            await nasRepository.configVaultService.saveApiCompatCache(
              serverId: profile.id,
              serverVersion: version,
              contractFingerprint: contractFp,
              summaryJson: cachePayload,
            );
          } catch (_) {
            // Best-effort cache persistence.
          }
        }
      } else {
        _summary = ApiCompatibilitySummary(
          serverVersion: version,
          inspectedAt: DateTime.now(),
          isInspected: false,
          inspectionError:
              'core.get_methods returned unexpected type (${raw.runtimeType}).',
        );
      }
    } catch (e) {
      if (gen != _sessionGeneration || _disposed) return;
      _summary = ApiCompatibilitySummary(
        serverVersion: _summary.serverVersion,
        inspectedAt: DateTime.now(),
        isInspected: false,
        inspectionError: e.toString(),
      );
    } finally {
      if (gen == _sessionGeneration && !_disposed) {
        _inspecting = false;
        _safeNotify();
      }
    }
  }

  /// Evaluates a supplied live method map (used internally and by deterministic
  /// tests simulating future breaking TrueNAS 28.0 schemas).
  void applyLiveSchemaSnapshot({
    required String serverVersion,
    required Map<String, dynamic> liveMethods,
    bool callerIsFullAdmin = true,
    List<ExpectedRpcContract>? contracts,
  }) {
    _applyEvaluation(
      serverVersion: serverVersion,
      liveMethods: liveMethods,
      callerIsFullAdmin: callerIsFullAdmin,
      contracts: contracts,
    );
    _safeNotify();
  }

  void _applyEvaluation({
    required String serverVersion,
    required Map<String, dynamic> liveMethods,
    bool callerIsFullAdmin = true,
    List<ExpectedRpcContract>? contracts,
  }) {
    final effectiveContracts =
        contracts ?? nasRepository.activeDialect.expectedContracts;
    _summary = diffUseCase.evaluate(
      serverVersion: serverVersion,
      liveMethods: liveMethods,
      contracts: effectiveContracts,
      callerIsFullAdmin: callerIsFullAdmin,
    );
    rpcClient.setIncompatibleLocks(_summary.incompatibleWriteLocks);
  }
}
