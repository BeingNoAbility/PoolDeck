import 'package:pooldeck/domain/models/api_compatibility_models.dart';

/// Pure, zero-side-effect semantic JSON-Schema compatibility diff engine.
///
/// Compares PoolDeck's [ExpectedRpcContract] declarations against the live
/// `core.get_methods` map returned directly by the user's connected TrueNAS
/// appliance (100% local, zero silent external internet requests).
///
/// Anti-false-positive policy:
/// - New return fields added by newer TrueNAS versions -> COMPATIBLE
/// - New optional input parameters (not `required` or with default) -> COMPATIBLE
/// - Missing required method, newly added `required` input key not supplied by
///   PoolDeck, removed sent key (`additionalProperties == false`), incompatible
///   type change, or removed enum value -> INCOMPATIBLE (auto-locked!)
class ApiCompatibilityDiffUseCase {
  const ApiCompatibilityDiffUseCase();

  ApiCompatibilitySummary evaluate({
    required String serverVersion,
    required Map<String, dynamic> liveMethods,
    List<ExpectedRpcContract> contracts = kPoolDeckExpectedContracts,
    bool callerIsFullAdmin = true,
    DateTime? now,
  }) {
    final reports = <ApiMethodCompatReport>[];

    for (final contract in contracts) {
      final rawMeta = liveMethods[contract.method];
      if (rawMeta == null) {
        if (contract.optional) {
          reports.add(
            ApiMethodCompatReport(
              method: contract.method,
              domain: contract.domain,
              isWrite: contract.isWrite,
              severity: ApiCompatSeverity.notice,
              reasons: [
                'Optional method "${contract.method}" is not exposed on $serverVersion (gracefully hidden).',
              ],
              nativeWebUiPath: contract.nativeWebUiPath,
            ),
          );
          continue;
        }
        // TrueNAS filters `core.get_methods` by the authenticated account's
        // RBAC roles: a READONLY_ADMIN or partial-role account does not receive
        // unauthorized write methods. Classify those as `rbacRestricted` rather
        // than falsely claiming a TrueNAS version incompatibility!
        if (!callerIsFullAdmin && contract.isWrite) {
          reports.add(
            ApiMethodCompatReport(
              method: contract.method,
              domain: contract.domain,
              isWrite: contract.isWrite,
              severity: ApiCompatSeverity.rbacRestricted,
              reasons: [
                'Hidden from core.get_methods by current account RBAC permissions (not a $serverVersion API incompatibility).',
              ],
              nativeWebUiPath: contract.nativeWebUiPath,
            ),
          );
          continue;
        }
        reports.add(
          ApiMethodCompatReport(
            method: contract.method,
            domain: contract.domain,
            isWrite: contract.isWrite,
            severity: ApiCompatSeverity.incompatible,
            reasons: [
              'Method "${contract.method}" is unavailable on $serverVersion.',
            ],
            nativeWebUiPath: contract.nativeWebUiPath,
          ),
        );
        continue;
      }

      final meta = rawMeta is Map
          ? Map<String, dynamic>.from(rawMeta)
          : const <String, dynamic>{};
      final roles = _parseStringList(meta['roles']);
      final breakingReasons = <String>[];

      if (contract.payloadArgIndex != null &&
          contract.sentPayloadKeys.isNotEmpty) {
        final accepts = meta['accepts'];
        if (accepts is List) {
          final idx = contract.payloadArgIndex!;
          if (idx >= accepts.length) {
            breakingReasons.add(
              'Expected payload argument at index $idx, but $serverVersion accepts only ${accepts.length} argument(s).',
            );
          } else {
            final objectBranches = _extractObjectSchemaBranches(accepts[idx]);
            if (objectBranches.length == 1) {
              _diffPayloadObjectSchema(
                contract: contract,
                objectSchema: objectBranches.first,
                serverVersion: serverVersion,
                breakingReasons: breakingReasons,
              );
            } else if (objectBranches.length > 1) {
              // Multi-branch discriminated union (e.g. pool.dataset.create
              // FILESYSTEM | VOLUME): compatible if ANY branch accepts the
              // contract without breaking errors.
              List<String>? bestReasons;
              for (final branch in objectBranches) {
                final candidateReasons = <String>[];
                _diffPayloadObjectSchema(
                  contract: contract,
                  objectSchema: branch,
                  serverVersion: serverVersion,
                  breakingReasons: candidateReasons,
                );
                if (candidateReasons.isEmpty) {
                  bestReasons = const [];
                  break;
                }
                if (bestReasons == null ||
                    candidateReasons.length < bestReasons.length) {
                  bestReasons = candidateReasons;
                }
              }
              if (bestReasons != null) {
                breakingReasons.addAll(bestReasons);
              }
            }
          }
        }
      }

      reports.add(
        ApiMethodCompatReport(
          method: contract.method,
          domain: contract.domain,
          isWrite: contract.isWrite,
          severity: breakingReasons.isNotEmpty
              ? ApiCompatSeverity.incompatible
              : ApiCompatSeverity.compatible,
          reasons: breakingReasons,
          serverRoles: roles,
          nativeWebUiPath: contract.nativeWebUiPath,
        ),
      );
    }

    return ApiCompatibilitySummary(
      serverVersion: serverVersion,
      inspectedAt: now ?? DateTime.now(),
      totalServerMethods: liveMethods.length,
      reports: List.unmodifiable(reports),
      isInspected: true,
      isRbacFiltered: !callerIsFullAdmin,
    );
  }

  void _diffPayloadObjectSchema({
    required ExpectedRpcContract contract,
    required Map<String, dynamic> objectSchema,
    required String serverVersion,
    required List<String> breakingReasons,
  }) {
    final rawProps = objectSchema['properties'];
    final props = rawProps is Map
        ? rawProps.map((k, v) => MapEntry(k.toString(), v))
        : const <String, dynamic>{};
    final additionalProps = objectSchema['additionalProperties'];

    // 1. Check server-required keys (supports both JSON Schema `required: [...]`
    //    and TrueNAS middleware per-property `_required_: true`).
    final requiredKeys = <String>{..._parseStringList(objectSchema['required'])};
    for (final entry in props.entries) {
      if (entry.value is Map && (entry.value as Map)['_required_'] == true) {
        requiredKeys.add(entry.key);
      }
    }

    for (final reqKey in requiredKeys) {
      if (contract.sentPayloadKeys.containsKey(reqKey)) continue;
      final propSchema = props[reqKey];
      final hasDefault = propSchema is Map && propSchema.containsKey('default');
      if (!hasDefault) {
        breakingReasons.add(
          'New required parameter "$reqKey" on $serverVersion is not supplied by PoolDeck.',
        );
      }
    }

    // 2. Check every key PoolDeck sends against live schema properties/types/enums.
    if (props.isEmpty) return;

    for (final entry in contract.sentPayloadKeys.entries) {
      final sentKey = entry.key;
      final expectedType = entry.value;
      if (!props.containsKey(sentKey)) {
        if (additionalProps == false) {
          breakingReasons.add(
            'Parameter "$sentKey" is no longer accepted by $serverVersion.',
          );
        }
        continue;
      }

      final propSchema = props[sentKey];
      if (propSchema is! Map) continue;
      final propMap = Map<String, dynamic>.from(propSchema);

      if (!_schemaAcceptsType(propMap, expectedType)) {
        final actualDesc = _describeSchemaTypes(propMap);
        breakingReasons.add(
          'Parameter "$sentKey" type changed on $serverVersion (PoolDeck sends $expectedType, server expects $actualDesc).',
        );
      }

      final expectedEnums = contract.sentEnumValues[sentKey];
      if (expectedEnums != null && expectedEnums.isNotEmpty) {
        final serverEnums = _extractEnumValues(propMap);
        if (serverEnums != null) {
          final missingEnums = expectedEnums
              .where((v) => !serverEnums.contains(v))
              .toList(growable: false);
          if (missingEnums.isNotEmpty) {
            breakingReasons.add(
              'Parameter "$sentKey" no longer allows enum value(s) ${missingEnums.join(", ")} on $serverVersion.',
            );
          }
        }
      }
    }
  }

  List<Map<String, dynamic>> _extractObjectSchemaBranches(dynamic raw) {
    if (raw is! Map) return const [];
    final map = Map<String, dynamic>.from(raw);
    if (map['properties'] is Map) return [map];
    final out = <Map<String, dynamic>>[];
    for (final unionKey in const ['anyOf', 'oneOf']) {
      final branches = map[unionKey];
      if (branches is List) {
        for (final b in branches) {
          if (b is Map && b['properties'] is Map) {
            out.add(Map<String, dynamic>.from(b));
          }
        }
      }
    }
    return out;
  }

  bool _schemaAcceptsType(Map<String, dynamic> schema, String expectedType) {
    // No explicit type constraint or `$ref` -> assume compatible (avoid false positive).
    final hasType = schema.containsKey('type');
    final hasAnyOf = schema['anyOf'] is List;
    final hasOneOf = schema['oneOf'] is List;
    if (!hasType && !hasAnyOf && !hasOneOf) return true;

    if (hasType && _rawTypeMatches(schema['type'], expectedType)) {
      return true;
    }
    for (final unionKey in const ['anyOf', 'oneOf']) {
      final branches = schema[unionKey];
      if (branches is List) {
        for (final b in branches) {
          if (b is Map) {
            final bm = Map<String, dynamic>.from(b);
            if (!bm.containsKey('type') ||
                _rawTypeMatches(bm['type'], expectedType)) {
              return true;
            }
          }
        }
      }
    }
    return false;
  }

  bool _rawTypeMatches(dynamic rawType, String expected) {
    if (rawType is List) {
      return rawType.any((t) => _singleTypeMatches(t.toString(), expected));
    }
    if (rawType is String) {
      return _singleTypeMatches(rawType, expected);
    }
    return true;
  }

  bool _singleTypeMatches(String serverType, String expected) {
    final s = serverType.toLowerCase();
    final e = expected.toLowerCase();
    if (s == e) return true;
    if (s == 'any') return true;
    if (s == 'number' && e == 'integer') return true;
    return false;
  }

  String _describeSchemaTypes(Map<String, dynamic> schema) {
    final found = <String>{};
    void collect(dynamic node) {
      if (node is! Map) return;
      final t = node['type'];
      if (t is String) found.add(t);
      if (t is List) {
        for (final x in t) {
          found.add(x.toString());
        }
      }
      for (final u in const ['anyOf', 'oneOf']) {
        if (node[u] is List) {
          for (final b in node[u] as List) {
            collect(b);
          }
        }
      }
    }

    collect(schema);
    return found.isEmpty ? 'unknown' : found.join(' | ');
  }

  Set<String>? _extractEnumValues(Map<String, dynamic> schema) {
    if (schema['enum'] is List) {
      return (schema['enum'] as List).map((e) => e.toString()).toSet();
    }
    for (final u in const ['anyOf', 'oneOf']) {
      if (schema[u] is List) {
        final merged = <String>{};
        var sawEnum = false;
        for (final b in schema[u] as List) {
          if (b is Map && b['enum'] is List) {
            sawEnum = true;
            merged.addAll((b['enum'] as List).map((e) => e.toString()));
          }
        }
        if (sawEnum) return merged;
      }
    }
    return null;
  }

  List<String> _parseStringList(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
  }
}
