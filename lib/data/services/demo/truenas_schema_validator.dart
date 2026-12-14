import 'dart:convert';

/// A single official TrueNAS JSON Schema or RBAC violation caught before an
/// RPC frame is dispatched in [EmbeddedDemoTrueNasServer] or validated by a
/// Dry-Run [ExecutionPlan] audit.
class TrueNasSchemaViolation {
  const TrueNasSchemaViolation({
    required this.method,
    required this.code,
    required this.path,
    required this.message,
  });

  final String method;

  /// Mirrors TrueNAS JSON-RPC 2.0 error codes:
  /// - `-32601`: Method does not exist on this TrueNAS release
  /// - `-32602`: Invalid parameters (arity, type, enum, regex, required, extra key)
  /// - `-32000`: EACCES RBAC permission denied under a Read-Only session
  final int code;
  final String path;
  final String message;

  @override
  String toString() => '[$code] $method ($path): $message';
}

/// Exception thrown when [StrictTrueNasSchemaValidator.throwOnViolation] is
/// enabled and an RPC call violates the loaded TrueNAS official JSON Schema.
class TrueNasSchemaViolationException implements Exception {
  const TrueNasSchemaViolationException(this.violation);

  final TrueNasSchemaViolation violation;

  @override
  String toString() => 'TrueNasSchemaViolationException: $violation';
}

/// Zero-dependency pure-Dart validator that enforces TrueNAS `middlewared`
/// official `core.get_methods` JSON Schema (`accepts`, `roles`, `is_job`) on
/// every JSON-RPC request.
///
/// Designed to eliminate "mock mirrors bug" false greens in tests: the schema
/// JSON fixtures live strictly under `test/fixtures/` (0 bytes added to
/// production app assets) and are injected into [EmbeddedDemoTrueNasServer]
/// during test runs.
class StrictTrueNasSchemaValidator {
  StrictTrueNasSchemaValidator({
    required this.truenasVersion,
    required Map<String, dynamic> methods,
    this.throwOnViolation = false,
  }) : _methods = Map<String, dynamic>.unmodifiable(methods);

  factory StrictTrueNasSchemaValidator.fromFixtureJson(
    String fixtureJson, {
    bool throwOnViolation = false,
  }) {
    final decoded = jsonDecode(fixtureJson) as Map<String, dynamic>;
    final rawMethods = decoded['methods'];
    if (rawMethods is! Map) {
      throw const FormatException(
        'Schema fixture missing top-level "methods" map.',
      );
    }
    return StrictTrueNasSchemaValidator(
      truenasVersion: decoded['truenas_version']?.toString() ?? 'unknown',
      methods: rawMethods.map((k, v) => MapEntry(k.toString(), v)),
      throwOnViolation: throwOnViolation,
    );
  }

  final String truenasVersion;
  final bool throwOnViolation;
  final Map<String, dynamic> _methods;

  /// Number of validated invocations per RPC method during the current test.
  final Map<String, int> validatedMethodCounts = <String, int>{};

  /// All violations observed since creation or [resetLedger].
  final List<TrueNasSchemaViolation> violations = <TrueNasSchemaViolation>[];

  Set<String> get methodNames => _methods.keys.toSet();

  bool hasMethod(String method) => _methods.containsKey(method);

  bool isJobMethod(String method) {
    final meta = _methods[method];
    return meta is Map && meta['is_job'] == true;
  }

  List<String> rolesForMethod(String method) {
    final meta = _methods[method];
    if (meta is! Map || meta['roles'] is! List) return const [];
    return (meta['roles'] as List<dynamic>).map((e) => e.toString()).toList();
  }

  bool isPermittedForReadOnly(String method) {
    final roles = rolesForMethod(method);
    if (roles.isEmpty) return true;
    return roles.contains('READONLY_ADMIN') ||
        roles.any((r) => r.endsWith('_READ'));
  }

  void resetLedger() {
    validatedMethodCounts.clear();
    violations.clear();
  }

  /// Validates a single JSON-RPC call against the official TrueNAS schema.
  ///
  /// Returns `null` when valid, or the first [TrueNasSchemaViolation].
  TrueNasSchemaViolation? validateCall({
    required String method,
    required List<dynamic> params,
    required bool isReadOnlySession,
    Set<String> simulatedRemovedMethods = const {},
  }) {
    validatedMethodCounts[method] = (validatedMethodCounts[method] ?? 0) + 1;

    TrueNasSchemaViolation record(TrueNasSchemaViolation v) {
      violations.add(v);
      if (throwOnViolation) {
        throw TrueNasSchemaViolationException(v);
      }
      return v;
    }

    if (simulatedRemovedMethods.contains(method) ||
        !_methods.containsKey(method)) {
      return record(
        TrueNasSchemaViolation(
          method: method,
          code: -32601,
          path: r'$',
          message: 'Method "$method" does not exist on $truenasVersion.',
        ),
      );
    }

    final meta = _methods[method];
    if (meta is! Map) return null;

    if (isReadOnlySession && !isPermittedForReadOnly(method)) {
      return record(
        TrueNasSchemaViolation(
          method: method,
          code: -32000,
          path: r'$',
          message:
              '[EACCES] Method "$method" requires roles ${rolesForMethod(method)} '
              'and is not permitted under READONLY_ADMIN.',
        ),
      );
    }

    final rawAccepts = meta['accepts'];
    if (rawAccepts is! List) return null;

    if (params.length > rawAccepts.length) {
      return record(
        TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: r'$',
          message:
              'Too many positional arguments: got ${params.length}, '
              'schema accepts at most ${rawAccepts.length}.',
        ),
      );
    }

    for (var i = 0; i < rawAccepts.length; i++) {
      final argSchema = rawAccepts[i];
      if (argSchema is! Map) continue;
      final schemaMap = Map<String, dynamic>.from(argSchema);
      final argName = schemaMap['_name_']?.toString() ?? 'arg$i';
      if (i >= params.length) {
        final isRequired = schemaMap['_required_'] == true &&
            !schemaMap.containsKey('default');
        if (isRequired) {
          return record(
            TrueNasSchemaViolation(
              method: method,
              code: -32602,
              path: 'params[$i]($argName)',
              message: 'Missing required positional parameter "$argName".',
            ),
          );
        }
        continue;
      }

      final err = _validateValue(
        method: method,
        value: params[i],
        schema: schemaMap,
        path: 'params[$i]($argName)',
      );
      if (err != null) {
        return record(err);
      }
    }

    return null;
  }

  /// Builds a realistic `core.get_methods` response backed directly by the
  /// official TrueNAS schema fixture (replacing circular self-echo mocks).
  Map<String, dynamic> buildCoreGetMethodsResponse({
    required bool isReadOnlySession,
    Set<String> removedMethods = const {},
    Map<String, dynamic> schemaOverrides = const {},
  }) {
    final out = <String, dynamic>{};
    for (final entry in _methods.entries) {
      final name = entry.key;
      if (removedMethods.contains(name)) continue;
      if (isReadOnlySession && !isPermittedForReadOnly(name)) continue;
      out[name] = entry.value;
    }
    for (final override in schemaOverrides.entries) {
      if (removedMethods.contains(override.key)) continue;
      out[override.key] = override.value;
    }
    return out;
  }

  TrueNasSchemaViolation? _validateValue({
    required String method,
    required dynamic value,
    required Map<String, dynamic> schema,
    required String path,
  }) {
    if (schema.isEmpty) return null;

    // 1. `const` check
    if (schema.containsKey('const')) {
      final expected = schema['const'];
      if (value != expected) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message: 'Expected constant $expected, got ${_describeValue(value)}.',
        );
      }
    }

    // 2. `enum` check
    if (schema['enum'] is List) {
      final allowed = schema['enum'] as List<dynamic>;
      if (!allowed.any((e) => _deepEquals(e, value))) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message:
              'Value ${_describeValue(value)} is not in allowed enum $allowed.',
        );
      }
    }

    // 3. `anyOf` / `oneOf` union schemas (with discriminator-aware diagnostics)
    final unionRaw = schema['oneOf'] ?? schema['anyOf'];
    if (unionRaw is List && unionRaw.isNotEmpty) {
      final variants = unionRaw
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList(growable: false);
      if (variants.isNotEmpty) {
        final discProp = (schema['discriminator'] is Map)
            ? (schema['discriminator'] as Map)['propertyName']?.toString()
            : null;
        if (discProp != null && value is Map) {
          final discVal = value[discProp];
          final matchedVariant = _findDiscriminatorVariant(
            variants,
            discProp,
            discVal,
          );
          if (matchedVariant != null) {
            return _validateValue(
              method: method,
              value: value,
              schema: matchedVariant,
              path: path,
            );
          }
        }

        TrueNasSchemaViolation? firstError;
        for (final variant in variants) {
          final err = _validateValue(
            method: method,
            value: value,
            schema: variant,
            path: path,
          );
          if (err == null) {
            return null;
          }
          firstError ??= err;
        }
        return firstError ??
            TrueNasSchemaViolation(
              method: method,
              code: -32602,
              path: path,
              message:
                  'Value ${_describeValue(value)} did not match any allowed schema variant.',
            );
      }
    }

    // 4. `type` check (string or list of strings)
    final rawType = schema['type'];
    if (rawType != null) {
      final allowedTypes = rawType is List
          ? rawType.map((e) => e.toString()).toList(growable: false)
          : <String>[rawType.toString()];
      final matchesAnyType =
          allowedTypes.any((t) => _matchesJsonType(value, t));
      if (!matchesAnyType) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message:
              'Expected type ${allowedTypes.join("|")}, got ${value.runtimeType} (${_describeValue(value)}).',
        );
      }
    }

    if (value == null) return null;

    // 5. String constraints
    if (value is String) {
      final minLen = schema['minLength'];
      if (minLen is num && value.length < minLen.toInt()) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message:
              'String "$value" length ${value.length} is less than minLength $minLen.',
        );
      }
      final maxLen = schema['maxLength'];
      if (maxLen is num && value.length > maxLen.toInt()) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message:
              'String length ${value.length} exceeds maxLength $maxLen.',
        );
      }
      final pattern = schema['pattern'];
      if (pattern is String && pattern.isNotEmpty) {
        try {
          if (!RegExp(pattern).hasMatch(value)) {
            return TrueNasSchemaViolation(
              method: method,
              code: -32602,
              path: path,
              message:
                  'String "$value" does not match pattern /$pattern/.',
            );
          }
        } catch (_) {
          // Ignore Python-specific regex syntax not supported by JS/Dart RegExp.
        }
      }
      return null;
    }

    // 6. Numeric constraints
    if (value is num) {
      final minVal = schema['minimum'];
      if (minVal is num && value < minVal) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message: 'Value $value is less than minimum $minVal.',
        );
      }
      final maxVal = schema['maximum'];
      if (maxVal is num && value > maxVal) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message: 'Value $value exceeds maximum $maxVal.',
        );
      }
      final exMin = schema['exclusiveMinimum'];
      if (exMin is num && value <= exMin) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message: 'Value $value must be > $exMin.',
        );
      }
      final exMax = schema['exclusiveMaximum'];
      if (exMax is num && value >= exMax) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message: 'Value $value must be < $exMax.',
        );
      }
      return null;
    }

    // 7. Array constraints
    if (value is List) {
      final minItems = schema['minItems'];
      if (minItems is num && value.length < minItems.toInt()) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message:
              'Array length ${value.length} is less than minItems $minItems.',
        );
      }
      final maxItems = schema['maxItems'];
      if (maxItems is num && value.length > maxItems.toInt()) {
        return TrueNasSchemaViolation(
          method: method,
          code: -32602,
          path: path,
          message: 'Array length ${value.length} exceeds maxItems $maxItems.',
        );
      }
      final items = schema['items'];
      if (items is Map) {
        final itemSchema = Map<String, dynamic>.from(items);
        for (var i = 0; i < value.length; i++) {
          final err = _validateValue(
            method: method,
            value: value[i],
            schema: itemSchema,
            path: '$path[$i]',
          );
          if (err != null) return err;
        }
      } else if (items is List && items.isNotEmpty) {
        if (items.length == 1 && items.first is Map) {
          // TrueNAS middlewared emits single-element `items: [{...}]` for
          // homogeneous typed arrays (e.g. `order_by: [{"type": "string"}]`).
          final elemSchema = Map<String, dynamic>.from(items.first as Map);
          for (var i = 0; i < value.length; i++) {
            final err = _validateValue(
              method: method,
              value: value[i],
              schema: elemSchema,
              path: '$path[$i]',
            );
            if (err != null) return err;
          }
        } else {
          for (var i = 0; i < value.length && i < items.length; i++) {
            if (items[i] is! Map) continue;
            final err = _validateValue(
              method: method,
              value: value[i],
              schema: Map<String, dynamic>.from(items[i] as Map),
              path: '$path[$i]',
            );
            if (err != null) return err;
          }
        }
      }
      return null;
    }

    // 8. Object constraints (`required`, `_required_`, `properties`, `additionalProperties`)
    if (value is Map) {
      final propsRaw = schema['properties'];
      final props = propsRaw is Map
          ? propsRaw.map((k, v) => MapEntry(k.toString(), v))
          : const <String, dynamic>{};

      // Standard JSON Schema `required` array
      final requiredKeys = <String>{
        if (schema['required'] is List)
          ...(schema['required'] as List<dynamic>).map((e) => e.toString()),
      };
      // TrueNAS Pydantic per-property `_required_` marker (when no default)
      for (final pEntry in props.entries) {
        final pSchema = pEntry.value;
        if (pSchema is Map &&
            pSchema['_required_'] == true &&
            !pSchema.containsKey('default')) {
          requiredKeys.add(pEntry.key);
        }
      }

      for (final reqKey in requiredKeys) {
        if (!value.containsKey(reqKey)) {
          return TrueNasSchemaViolation(
            method: method,
            code: -32602,
            path: '$path.$reqKey',
            message: 'Missing required object property "$reqKey".',
          );
        }
      }

      final addlProps = schema['additionalProperties'];
      for (final entry in value.entries) {
        final key = entry.key.toString();
        if (props.containsKey(key)) {
          final propSchema = props[key];
          if (propSchema is Map) {
            final err = _validateValue(
              method: method,
              value: entry.value,
              schema: Map<String, dynamic>.from(propSchema),
              path: '$path.$key',
            );
            if (err != null) return err;
          }
        } else if (addlProps == false) {
          return TrueNasSchemaViolation(
            method: method,
            code: -32602,
            path: '$path.$key',
            message:
                'Additional properties are not allowed ("$key" was unexpected).',
          );
        } else if (addlProps is Map) {
          final err = _validateValue(
            method: method,
            value: entry.value,
            schema: Map<String, dynamic>.from(addlProps),
            path: '$path.$key',
          );
          if (err != null) return err;
        }
      }
    }

    return null;
  }

  Map<String, dynamic>? _findDiscriminatorVariant(
    List<Map<String, dynamic>> variants,
    String discProp,
    dynamic discVal,
  ) {
    if (discVal == null) return null;
    for (final v in variants) {
      final props = v['properties'];
      if (props is! Map) continue;
      final propSchema = props[discProp];
      if (propSchema is! Map) continue;
      if (propSchema['const'] == discVal) return v;
      if (propSchema['enum'] is List &&
          (propSchema['enum'] as List).contains(discVal)) {
        return v;
      }
    }
    return null;
  }

  static bool _matchesJsonType(dynamic value, String type) {
    switch (type) {
      case 'null':
        return value == null;
      case 'boolean':
        return value is bool;
      case 'integer':
        return value is int;
      case 'number':
        return value is num;
      case 'string':
        return value is String;
      case 'array':
        return value is List;
      case 'object':
        return value is Map;
      default:
        return true;
    }
  }

  static bool _deepEquals(dynamic a, dynamic b) {
    if (identical(a, b)) return true;
    if (a == b) return true;
    if (a is List && b is List && a.length == b.length) {
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map && a.length == b.length) {
      for (final k in a.keys) {
        if (!b.containsKey(k) || !_deepEquals(a[k], b[k])) return false;
      }
      return true;
    }
    return false;
  }

  static String _describeValue(dynamic value) {
    if (value == null) return 'null';
    final s = value.toString();
    return s.length > 80 ? '${s.substring(0, 77)}...' : s;
  }
}
