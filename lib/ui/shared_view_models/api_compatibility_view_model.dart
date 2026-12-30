import 'package:flutter/foundation.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';

/// Runtime API Compatibility Coordinator:
/// - Calls official read-only `core.get_methods` directly against the user's
///   connected TrueNAS server (100% local, zero silent internet calls).
/// - Diffs PoolDeck's expected contracts against the live server JSON Schema.
/// - Synchronizes breaking write-method locks down into [TrueNasRpcClient] so
///   both UI buttons (greyed-out lock) and transport layer stay protected.
class ApiCompatibilityViewModel extends SessionScopedViewModel {
  ApiCompatibilityViewModel({
    required this.rpcClient,
    required this.sessionRepository,
    this.diffUseCase = const ApiCompatibilityDiffUseCase(),
    this.onCapabilitiesRefined,
  });

  final TrueNasRpcClient rpcClient;
  final SessionRepository sessionRepository;
  final ApiCompatibilityDiffUseCase diffUseCase;
  final VoidCallback? onCapabilitiesRefined;

  bool _inspecting = false;
  ApiCompatibilitySummary _summary = const ApiCompatibilitySummary();
  String? _inspectedRbacScope;
  int _inspectSeq = 0;

  bool _isCurrentInspect(int gen, int seq) =>
      isCurrentGeneration(gen) && seq == _inspectSeq;

  bool get inspecting => _inspecting;
  ApiCompatibilitySummary get summary => _summary;
  bool get isInspected => _summary.isInspected;
  bool get hasIncompatibleLocks => _summary.hasIncompatibleLocks;

  bool isMethodLocked(String method) => _summary.isMethodLocked(method);

  bool isMethodRbacRestricted(String method) =>
      _summary.isMethodRbacRestricted(method);

  bool isAnyMethodLocked(Iterable<String> methods) =>
      methods.any(_summary.isMethodLocked);

  List<ApiMethodCompatReport> lockedReportsForMethods(
    Iterable<String> methods,
  ) =>
      _summary.lockedReportsForMethods(methods);

  List<ApiMethodCompatReport> lockedReportsForDomain(String domain) =>
      _summary.lockedReportsForDomain(domain);

  @override
  void onClearState() {
    _inspectSeq++;
    _inspecting = false;
    _summary = const ApiCompatibilitySummary();
    _inspectedRbacScope = null;
    rpcClient.clearIncompatibleLocks();
  }

  /// Lazily queries `core.get_methods` from the connected TrueNAS server and
  /// updates both UI compatibility badges and transport-layer write locks.
  ///
  /// Uses a lightweight (<50 KB) version-keyed cache stored in
  /// [ConfigVaultService] so reconnects to the same TrueNAS version skip
  /// re-downloading the 4.6 MB `core.get_methods` payload (0 B / 0 ms).
  Future<void> inspectConnectedServer({bool force = false}) async {
    if (!sessionRepository.isConnected) return;

    final callerIsFullAdmin = !sessionRepository.isServerDowngradedReadOnly &&
        (sessionRepository.currentUser?.isFullAdmin ??
            (sessionRepository.accessMode != SessionAccessMode.serverReadOnly));
    final rbacScope = computeRbacScopeFingerprint(
      callerIsFullAdmin: callerIsFullAdmin,
      roles: sessionRepository.currentUser?.roles ?? const [],
    );
    final scopeChanged =
        _summary.isInspected && _inspectedRbacScope != rbacScope;

    if (_inspecting && !force && !scopeChanged) return;
    if (_summary.isInspected && !force && !scopeChanged) return;

    final gen = sessionGeneration;
    final seq = ++_inspectSeq;
    if (scopeChanged || (force && _summary.isRbacFiltered && callerIsFullAdmin)) {
      // Clear stale RBAC-filtered or prior-role snapshot immediately when
      // escalating to FULL_ADMIN (e.g. unlocking TrueNAS 27.0+
      // privilege.become_readonly) or switching delegated roles so UI never
      // flashes false serverRbacDenied while core.get_methods runs.
      _summary = const ApiCompatibilitySummary();
      _inspectedRbacScope = null;
      rpcClient.clearIncompatibleLocks();
    }
    _inspecting = true;
    safeNotifyListeners();
    try {
      var version = 'TrueNAS';
      try {
        final v = await rpcClient.call('system.version');
        if (v != null && v.toString().trim().isNotEmpty) {
          version = v.toString().trim();
        }
      } catch (_) {}
      if (!_isCurrentInspect(gen, seq)) return;

      final profile = sessionRepository.activeProfile;
      final dialect = sessionRepository.activeDialect;
      final contractFp = computePoolDeckContractFingerprint(
        dialect.expectedContracts,
        rbacScope,
        dialect.id,
      );
      final canUseCache = !force && profile != null && !profile.isDemo;
      if (canUseCache &&
          await _tryRestoreCachedSummary(
            gen: gen,
            seq: seq,
            serverId: profile.id,
            version: version,
            contractFp: contractFp,
            rbacScope: rbacScope,
            callerIsFullAdmin: callerIsFullAdmin,
          )) {
        return;
      }
      if (!_isCurrentInspect(gen, seq)) return;

      final raw = await rpcClient.call(
        'core.get_methods',
        const [null, 'WS'],
        const Duration(seconds: 25),
      );
      if (!_isCurrentInspect(gen, seq)) return;
      if (raw is Map) {
        final liveMap = raw.map((k, v) => MapEntry(k.toString(), v));
        sessionRepository.refineLiveCapabilities(
          liveMap.keys.toSet(),
          callerIsFullAdmin: callerIsFullAdmin,
        );
        _applyEvaluation(
          serverVersion: version,
          liveMethods: liveMap,
          callerIsFullAdmin: callerIsFullAdmin,
          rbacScope: rbacScope,
        );
        onCapabilitiesRefined?.call();
        if (profile != null && !profile.isDemo && _summary.isInspected) {
          await _persistCacheBestEffort(
            serverId: profile.id,
            version: version,
            contractFp: contractFp,
            liveMap: liveMap,
          );
        }
      } else {
        _summary = ApiCompatibilitySummary(
          serverVersion: version,
          inspectedAt: DateTime.now(),
          isInspected: false,
          inspectionError:
              'core.get_methods returned an unexpected non-map response payload.',
        );
      }
    } catch (e) {
      if (!_isCurrentInspect(gen, seq)) return;
      _summary = ApiCompatibilitySummary(
        serverVersion: _summary.serverVersion,
        inspectedAt: DateTime.now(),
        isInspected: false,
        inspectionError: unwrapPoolDeckErrorMessage(e),
      );
    } finally {
      if (_isCurrentInspect(gen, seq)) {
        _inspecting = false;
        safeNotifyListeners();
      }
    }
  }

  Future<bool> _tryRestoreCachedSummary({
    required int gen,
    required int seq,
    required String serverId,
    required String version,
    required String contractFp,
    required String rbacScope,
    required bool callerIsFullAdmin,
  }) async {
    try {
      final cachedJson =
          await sessionRepository.configVaultService.loadApiCompatCache(
        serverId: serverId,
        serverVersion: version,
        contractFingerprint: contractFp,
      );
      if (!_isCurrentInspect(gen, seq) || cachedJson == null) return false;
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
        sessionRepository.refineLiveCapabilities(
          exposedSet,
          callerIsFullAdmin: callerIsFullAdmin,
        );
        _summary = restored;
        _inspectedRbacScope = rbacScope;
        rpcClient.setIncompatibleLocks(_summary.incompatibleWriteLocks);
        onCapabilitiesRefined?.call();
        return true;
      }
    } catch (_) {
      // Cache read failure falls through cleanly to live schema inspection.
    }
    return false;
  }

  Future<void> _persistCacheBestEffort({
    required String serverId,
    required String version,
    required String contractFp,
    required Map<String, dynamic> liveMap,
  }) async {
    try {
      final cachePayload = Map<String, dynamic>.from(_summary.toJson())
        ..['exposedMethods'] = (liveMap.keys.toList()..sort());
      await sessionRepository.configVaultService.saveApiCompatCache(
        serverId: serverId,
        serverVersion: version,
        contractFingerprint: contractFp,
        summaryJson: cachePayload,
      );
    } catch (_) {
      // Best-effort cache persistence.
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
    _inspectSeq++;
    final rbacScope = computeRbacScopeFingerprint(
      callerIsFullAdmin: callerIsFullAdmin,
      roles: sessionRepository.currentUser?.roles ?? const [],
    );
    _applyEvaluation(
      serverVersion: serverVersion,
      liveMethods: liveMethods,
      callerIsFullAdmin: callerIsFullAdmin,
      rbacScope: rbacScope,
      contracts: contracts,
    );
    safeNotifyListeners();
  }

  void _applyEvaluation({
    required String serverVersion,
    required Map<String, dynamic> liveMethods,
    bool callerIsFullAdmin = true,
    String? rbacScope,
    List<ExpectedRpcContract>? contracts,
  }) {
    final effectiveContracts =
        contracts ?? sessionRepository.activeDialect.expectedContracts;
    _summary = diffUseCase.evaluate(
      serverVersion: serverVersion,
      liveMethods: liveMethods,
      contracts: effectiveContracts,
      callerIsFullAdmin: callerIsFullAdmin,
    );
    _inspectedRbacScope = rbacScope ??
        computeRbacScopeFingerprint(
          callerIsFullAdmin: callerIsFullAdmin,
          roles: sessionRepository.currentUser?.roles ?? const [],
        );
    rpcClient.setIncompatibleLocks(_summary.incompatibleWriteLocks);
  }
}
