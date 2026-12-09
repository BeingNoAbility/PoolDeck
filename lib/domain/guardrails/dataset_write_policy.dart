import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';

/// Raised whenever a UI wizard, use case, or repository attempts to schedule or
/// execute `filesystem.setacl` on a Read-Only Protected dataset (or any path
/// inside it) or on an unsafe non-`/mnt/` path.
class ProtectedDatasetAclException implements Exception {
  const ProtectedDatasetAclException({
    required this.path,
    this.datasetName,
    this.guardrail,
    required this.message,
  });

  final String path;
  final String? datasetName;
  final GuardrailAssessment? guardrail;
  final String message;

  @override
  String toString() => message;
}

/// Result of evaluating whether a host mount path is eligible for automatic
/// app service account ACL grants (`filesystem.setacl` for UID 568 / PUID).
class DatasetMountPolicyResult {
  const DatasetMountPolicyResult({
    required this.normalizedPath,
    required this.isValidMntPath,
    required this.isProtected,
    this.matchedDataset,
  });

  final String normalizedPath;
  final bool isValidMntPath;
  final bool isProtected;
  final DatasetSpaceSummary? matchedDataset;

  /// True ONLY when [normalizedPath] is a valid `/mnt/...` path AND does not
  /// belong to any Read-Only Protected dataset.
  bool get canAutoGrantAcl => isValidMntPath && !isProtected;

  List<String> localizedReasons({required bool isZh}) {
    final g = matchedDataset?.guardrail;
    if (g != null) return g.localizedReasons(isZh: isZh);
    if (!isValidMntPath) {
      return [
        isZh
            ? '宿主机挂载路径必须位于 /mnt/<存储池>/... 下且不得包含 .. 路径穿越。'
            : 'Host mount path must reside under /mnt/<pool>/... and cannot contain "..".',
      ];
    }
    return const [];
  }
}

/// Single Source of Truth governing dataset/path write & ACL-mutation
/// eligibility across ALL PoolDeck app wizards, use cases, and repositories.
///
/// Architectural invariant:
/// - Protected datasets (`guardrail.isReadOnly == true`, e.g. explicit DENY
///   ACEs, POSIX ACLs, locked encrypted datasets, external service/directory
///   identities) MUST NEVER receive automatic `filesystem.setacl` mutations from
///   any Official Catalog, Curated Compose, or Custom Compose install flow.
/// - Subdirectories inherit their deepest matching parent dataset's protection
///   using strict trailing-slash path boundaries (`/mnt/tank/a` never matches
///   `/mnt/tank/a2`).
class DatasetWritePolicy {
  const DatasetWritePolicy();

  /// Normalizes slashes and removes trailing `/` (except root `/`).
  static String normalizeMountPath(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+'), '/');
    if (trimmed.length > 1 && trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  /// True when [rawPath] is a clean, non-traversal path under `/mnt/<pool>...`.
  static bool isSafeMntPath(String rawPath) {
    final norm = normalizeMountPath(rawPath);
    if (!norm.startsWith('/mnt/') || norm.length <= 5) return false;
    if (norm.contains('\u0000') || norm.contains('\n') || norm.contains('\r')) {
      return false;
    }
    final segments = norm.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) return false; // requires at least /mnt/<pool>
    if (segments.any((s) => s == '..' || s == '.')) return false;
    return true;
  }

  /// Strict directory boundary comparison (`target == base` or `target` inside
  /// `base/`). Prevents sibling-prefix bypasses such as `/mnt/tank/photo2`
  /// matching `/mnt/tank/photo`.
  static bool isSameOrDescendantPath(String targetPath, String basePath) {
    final t = normalizeMountPath(targetPath);
    final b = normalizeMountPath(basePath);
    if (b.isEmpty) return false;
    return t == b || t.startsWith('$b/');
  }

  /// Evaluates [path] against the live [datasets] snapshot using deepest-prefix
  /// matching so nested subdirectories inherit parent ACL protection.
  static DatasetMountPolicyResult evaluateMountPath({
    required String path,
    required List<DatasetSpaceSummary> datasets,
  }) {
    final norm = normalizeMountPath(path);
    final valid = isSafeMntPath(norm);
    if (!valid) {
      return DatasetMountPolicyResult(
        normalizedPath: norm,
        isValidMntPath: false,
        isProtected: false,
      );
    }

    DatasetSpaceSummary? deepestMatch;
    var deepestLen = -1;
    for (final ds in datasets) {
      final mp = normalizeMountPath(ds.dataset.mountpoint);
      if (!isSafeMntPath(mp)) continue;
      if (isSameOrDescendantPath(norm, mp) && mp.length > deepestLen) {
        deepestMatch = ds;
        deepestLen = mp.length;
      }
    }

    final isProtected = deepestMatch?.guardrail.isReadOnly ?? false;
    return DatasetMountPolicyResult(
      normalizedPath: norm,
      isValidMntPath: true,
      isProtected: isProtected,
      matchedDataset: deepestMatch,
    );
  }

  /// Returns ONLY Shared Spaces eligible for automatic ACL grant & app writes.
  static List<DatasetSpaceSummary> writableSpaces(
    List<DatasetSpaceSummary> datasets,
  ) {
    return datasets
        .where(
          (d) =>
              !d.guardrail.isReadOnly &&
              !isSystemInternalDatasetName(d.dataset.name) &&
              isSafeMntPath(d.dataset.mountpoint),
        )
        .toList(growable: false);
  }

  /// Returns Read-Only Protected Shared Spaces (for disabled lock badges in UI),
  /// excluding TrueNAS internal `ix-apps`/`.system` subtrees so mount pickers
  /// stay clean and focused on user data.
  static List<DatasetSpaceSummary> protectedSpaces(
    List<DatasetSpaceSummary> datasets,
  ) {
    return datasets
        .where(
          (d) =>
              d.guardrail.isReadOnly &&
              !isSystemInternalDatasetName(d.dataset.name) &&
              isSafeMntPath(d.dataset.mountpoint),
        )
        .toList(growable: false);
  }

  /// Picks the default pre-selected Shared Space for an app mount slot.
  /// NEVER falls back to a Read-Only Protected dataset.
  static DatasetSpaceSummary? defaultWritableSpace(
    List<DatasetSpaceSummary> datasets,
  ) {
    final writable = writableSpaces(datasets);
    return writable.isEmpty ? null : writable.first;
  }

  /// Defense-in-depth validator invoked by BOTH use cases AND `NasRepository`
  /// before any `filesystem.setacl` call. Throws [ProtectedDatasetAclException]
  /// if any path is unsafe or belongs to a Read-Only Protected dataset.
  static List<String> assertAclPathsAllowed({
    required Iterable<String> paths,
    required List<DatasetSpaceSummary> datasets,
  }) {
    final clean = <String>[];
    for (final raw in paths) {
      if (raw.trim().isEmpty) continue;
      final res = evaluateMountPath(path: raw, datasets: datasets);
      if (!res.isValidMntPath) {
        throw ProtectedDatasetAclException(
          path: res.normalizedPath,
          message:
              'Blocked ACL mutation on invalid path "${res.normalizedPath}": must reside under /mnt/<pool>/.',
        );
      }
      if (res.isProtected) {
        final dsName =
            res.matchedDataset?.smbShare?.name ?? res.matchedDataset?.dataset.name;
        throw ProtectedDatasetAclException(
          path: res.normalizedPath,
          datasetName: dsName,
          guardrail: res.matchedDataset?.guardrail,
          message:
              'Blocked automatic filesystem.setacl on Read-Only Protected dataset "${dsName ?? res.normalizedPath}" (${res.normalizedPath}). Manage complex ACLs directly in TrueNAS WebUI.',
        );
      }
      if (!clean.contains(res.normalizedPath)) {
        clean.add(res.normalizedPath);
      }
    }
    return clean;
  }
}
