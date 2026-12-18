import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/guardrails/host_path_security_policy.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_analyzer.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_models.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_transformer.dart';

export 'package:pooldeck/domain/use_cases/compose_adapter_models.dart';

/// Universal 4-rule TrueNAS Docker Compose Adapter & Red/Yellow Security Linter.
///
/// Handles arbitrary standard `docker-compose.yml` AND `x-casaos` community
/// Compose manifests with zero per-app hardcoding:
///   1. Non-`/mnt/` host bind paths (incl. `$AppID`) -> Docker named volumes or PoolDeck `/mnt/` spaces
///   2. Host port collision check against `app.used_ports` with auto-suggested free ports
///   3. Optional `PUID`/`PGID` / `user` -> TrueNAS `apps (568:568)` + non-destructive NFSv4 ACL grant
///   4. Red/Yellow Security Linter (privileged, docker.sock, `/` or `/etc`, host network, `:latest`, root, weak passwords)
class ComposeAdapterAndLinter {
  const ComposeAdapterAndLinter();

  static final RegExp validAppNameRegex =
      RegExp(r'^[a-z][a-z0-9-]{0,38}[a-z0-9]$|^[a-z]$');

  /// Matches either an escaped `$$` literal sequence (preserved verbatim for
  /// container runtime shell expansion) or a Compose variable interpolation
  /// (`${VAR}`, `${VAR:-default}`, `${VAR:?err}`, or `$VAR`).
  static final RegExp _composeVarRegex = RegExp(
    r'\$\$|\$\{([A-Za-z_][A-Za-z0-9_]*)(?:(:?[-+?])([^}]*))?\}|\$([A-Za-z_][A-Za-z0-9_]*)',
  );

  static const Set<String> _builtinComposeVars = {
    'AppID',
    'APP_ID',
    'TZ',
    'PUID',
    'PGID',
  };

  static const Set<String> weakPasswords = {
    'admin',
    'password',
    '123456',
    '12345678',
    'changeme',
    'root',
    'qwerty',
    'casaos',
    'pass',
  };

  static const List<String> userDataKeywords = [
    '/media',
    '/downloads',
    '/download',
    '/photos',
    '/pictures',
    '/movies',
    '/tv',
    '/music',
    '/books',
    '/library',
    '/files',
    '/data/media',
    '/data/downloads',
    '/data/gallery',
  ];

  static const int _maxYamlNodes = 10000;
  static const int _maxYamlDepth = 32;
  static int get maxYamlNodes => _maxYamlNodes;
  static int get maxYamlDepth => _maxYamlDepth;

  /// Validates that a decoded YAML graph does not exceed safe alias-expansion
  /// node or nesting budgets (blocking Billion-Laughs YAML anchor bombs).
  static void validateYamlBudget(dynamic decoded) {
    final budget = YamlBudget();
    _toPlainValue(decoded, budget: budget, depth: 0);
  }

  /// Extracts optional `x-casaos` metadata from any Compose YAML map.
  static CasaOsAppMetadata? extractCasaOsMetadata(Map<String, dynamic> root) {
    final raw = root['x-casaos'];
    if (raw is! Map) return null;
    final Map<String, dynamic> meta;
    try {
      meta = toPlainMap(raw);
    } on YamlBudgetExceededException {
      return null;
    }
    String pickLang(dynamic field, List<String> keys) {
      if (field is String) return field.trim();
      if (field is Map) {
        for (final k in keys) {
          for (final e in field.entries) {
            if (e.key.toString().toLowerCase() == k.toLowerCase()) {
              final s = e.value?.toString().trim() ?? '';
              if (s.isNotEmpty) return s;
            }
          }
        }
        for (final v in field.values) {
          final s = v?.toString().trim() ?? '';
          if (s.isNotEmpty) return s;
        }
      }
      return '';
    }

    return CasaOsAppMetadata(
      titleEn: pickLang(meta['title'], ['en_us', 'en']),
      titleZh: pickLang(meta['title'], ['zh_cn', 'zh_hans', 'zh']),
      taglineEn: pickLang(meta['tagline'], ['en_us', 'en']),
      taglineZh: pickLang(meta['tagline'], ['zh_cn', 'zh_hans', 'zh']),
      descriptionEn: pickLang(meta['description'], ['en_us', 'en']),
      descriptionZh: pickLang(meta['description'], ['zh_cn', 'zh_hans', 'zh']),
      category: meta['category']?.toString().trim() ?? '',
      iconUrl: meta['icon']?.toString().trim() ?? '',
      author: meta['author']?.toString().trim() ?? '',
      portMap: meta['port_map']?.toString().trim() ?? '',
      mainService: meta['main']?.toString().trim() ?? '',
    );
  }

  /// Sanitizes an arbitrary store/folder name into a valid TrueNAS app name.
  static String sanitizeAppName(String raw) {
    var s = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9-]+'), '-');
    s = s.replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    if (s.isEmpty) return 'custom-app';
    if (!RegExp(r'^[a-z]').hasMatch(s)) {
      s = 'app-$s';
    }
    if (s.length > 38) {
      s = s.substring(0, 38).replaceAll(RegExp(r'-+$'), '');
    }
    return s;
  }

  /// Analyzes arbitrary standard or `x-casaos` Docker Compose YAML against all 4 rules.
  ComposeAnalysisResult analyze(
    String rawYaml, {
    Set<int> usedPorts = const {},
    String? appNameHint,
  }) {
    return analyzeComposeYaml(
      rawYaml,
      usedPorts: usedPorts,
      appNameHint: appNameHint,
    );
  }

  /// Applies user choices for all 4 rules and emits clean TrueNAS Custom Compose YAML.
  AdaptedComposeResult adapt({
    required String rawYaml,
    required String appName,
    Set<int> usedPorts = const {},
    Map<String, ComposeVolumeChoice> volumeChoices = const {},
    Map<String, int> portOverrides = const {},
    bool convertPermissionsToApps568 = false,
    String timezone = 'Asia/Shanghai',
  }) {
    return adaptComposeYaml(
      rawYaml: rawYaml,
      appName: appName,
      usedPorts: usedPorts,
      volumeChoices: volumeChoices,
      portOverrides: portOverrides,
      convertPermissionsToApps568: convertPermissionsToApps568,
      timezone: timezone,
    );
  }

  /// Builds a transparent Dry-Run ExecutionPlan for deploying the adapted Compose.
  ExecutionPlan buildDeployPlan({
    required AdaptedComposeResult adapted,
    String? displayTitle,
  }) {
    final label = (displayTitle != null && displayTitle.trim().isNotEmpty)
        ? displayTitle.trim()
        : adapted.sanitizedAppName;
    final steps = <ExecutionStep>[
      for (final p in adapted.grantAclMountPaths)
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanGrantAppAclStep,
            {'p0': p},
          ),
          rpcMethod: 'filesystem.setacl',
          rpcParamsPreview: [
            {'path': p, 'uid': 568, 'perms': 'MODIFY'},
          ],
        ),
      ExecutionStep(
        plainTitleMessage: LocalizedMessage(
          UseCasePlanL10nKey.ucPlanDeployComposeStep,
          {'p0': adapted.sanitizedAppName},
        ),
        rpcMethod: 'app.create',
        rpcParamsPreview: [
          {
            'app_name': adapted.sanitizedAppName,
            'custom_app': true,
            'custom_compose_config_string': adapted.adaptedYaml,
          },
        ],
        isDestructive: adapted.hasHighRisk,
      ),
    ];

    final warningMessages = <LocalizedMessage>[
      for (final r in adapted.risks) r.descriptionMessage,
    ];

    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeployComposeTitle,
        {'p0': label},
      ),
      summaryMessage: const LocalizedMessage(
        UseCasePlanL10nKey.ucPlanDeployComposeSummary,
      ),
      steps: steps,
      warningMessages: warningMessages,
    );
  }

  // --- Internal Parsing & Clean YAML Emitter Helpers ---

  static Map<String, dynamic> toPlainMap(
    Map raw, {
    YamlBudget? budget,
    int depth = 0,
  }) {
    final b = budget ?? YamlBudget();
    b.consume(depth);
    final out = <String, dynamic>{};
    // Apply explicit keys first so they take precedence over YAML 1.1 merge
    // keys (`<<: *anchor` or `<<: [*a, *b]`), matching Docker Compose semantics.
    for (final entry in raw.entries) {
      final key = entry.key.toString();
      if (key == '<<') continue;
      out[key] = _toPlainValue(entry.value, budget: b, depth: depth + 1);
    }
    if (raw.containsKey('<<')) {
      final mergeVal = raw['<<'];
      void mergeMap(Map m) {
        final plain = toPlainMap(m, budget: b, depth: depth + 1);
        for (final e in plain.entries) {
          out.putIfAbsent(e.key, () => e.value);
        }
      }

      if (mergeVal is Map) {
        mergeMap(mergeVal);
      } else if (mergeVal is List) {
        for (final item in mergeVal) {
          if (item is Map) mergeMap(item);
        }
      }
    }
    return out;
  }

  static dynamic _toPlainValue(
    dynamic value, {
    YamlBudget? budget,
    int depth = 0,
  }) {
    final b = budget ?? YamlBudget();
    b.consume(depth);
    if (value is Map) return toPlainMap(value, budget: b, depth: depth + 1);
    if (value is List) {
      return [
        for (final item in value)
          _toPlainValue(item, budget: b, depth: depth + 1),
      ];
    }
    return value;
  }

  static List<String> splitColonOutsideBraces(String input) =>
      splitComposeColonOutsideBraces(input);

  static String expandVarDefaultsForAudit(String input) =>
      expandComposeVarDefaultsForAudit(input, _composeVarRegex);

  static bool containsNonBuiltinComposeVar(String input) =>
      containsNonBuiltinComposeVarHelper(
        input,
        _composeVarRegex,
        _builtinComposeVars,
      );

  static Map<String, String> parseEnvMap(dynamic rawEnv) {
    final out = <String, String>{};
    if (rawEnv is List) {
      for (final item in rawEnv) {
        final s = item.toString();
        final idx = s.indexOf('=');
        if (idx > 0) {
          out[s.substring(0, idx).trim()] = s.substring(idx + 1).trim();
        }
      }
    } else if (rawEnv is Map) {
      for (final e in rawEnv.entries) {
        out[e.key.toString().trim()] = e.value?.toString().trim() ?? '';
      }
    }
    return out;
  }

  static ({String source, String target, bool readOnly})? parseVolumeItem(
    dynamic item,
  ) {
    if (item is String) {
      final parts = splitColonOutsideBraces(item);
      if (parts.length < 2) return null;
      final source = parts[0].trim();
      final target = parts[1].trim();
      final mode = parts.length >= 3 ? parts[2].trim().toLowerCase() : '';
      return (
        source: source,
        target: target,
        readOnly: mode.split(',').contains('ro'),
      );
    }
    if (item is Map) {
      final type = item['type']?.toString().toLowerCase() ?? 'bind';
      final src = item['source']?.toString().trim() ?? '';
      final dst = item['target']?.toString().trim() ?? '';
      if (src.isEmpty || dst.isEmpty) return null;
      if (type != 'bind' &&
          !isHostBindPath(src) &&
          !containsNonBuiltinComposeVar(src)) {
        return null;
      }
      return (
        source: src,
        target: dst,
        readOnly: item['read_only'] == true,
      );
    }
    return null;
  }

  static dynamic substituteInVolumeRaw(
    dynamic item,
    String appId,
    String timezone,
  ) {
    if (item is String) {
      return substituteBuiltinVars(item, appId: appId, timezone: timezone);
    }
    if (item is Map) {
      final m = toPlainMap(item);
      if (m['source'] is String) {
        m['source'] = substituteBuiltinVars(
          m['source'] as String,
          appId: appId,
          timezone: timezone,
        );
      }
      return m;
    }
    return item;
  }

  static ({int? hostPort, String containerPort, String? protocol})?
      parsePortItem(dynamic item) {
    if (item is String || item is num) {
      var raw = item.toString().trim();
      String? proto;
      final slashIdx = raw.lastIndexOf('/');
      if (slashIdx > 0) {
        proto = raw.substring(slashIdx + 1).trim();
        raw = raw.substring(0, slashIdx);
      }
      final parts = raw.split(':');
      if (parts.length == 2) {
        final hp = int.tryParse(parts[0].trim());
        return (hostPort: hp, containerPort: parts[1].trim(), protocol: proto);
      }
      if (parts.length == 3) {
        final hp = int.tryParse(parts[1].trim());
        return (hostPort: hp, containerPort: parts[2].trim(), protocol: proto);
      }
      return null;
    }
    if (item is Map) {
      final pub = item['published'];
      final target = item['target']?.toString().trim() ?? '';
      if (target.isEmpty) return null;
      final hp = pub is num ? pub.toInt() : int.tryParse(pub?.toString() ?? '');
      return (
        hostPort: hp,
        containerPort: target,
        protocol: item['protocol']?.toString().trim(),
      );
    }
    return null;
  }

  static String substituteAppId(String input, String appId) {
    if (!input.contains(r'$')) return input;
    return input.replaceAllMapped(_composeVarRegex, (m) {
      final full = m.group(0)!;
      if (full == r'$$') return r'$$';
      final name = m.group(1) ?? m.group(4);
      if (name == 'AppID' || name == 'APP_ID') return appId;
      return full;
    });
  }

  static String substituteBuiltinVars(
    String input, {
    required String appId,
    required String timezone,
  }) {
    if (!input.contains(r'$')) return input;
    return input.replaceAllMapped(_composeVarRegex, (m) {
      final full = m.group(0)!;
      if (full == r'$$') return r'$$';
      final name = m.group(1) ?? m.group(4);
      if (name == null) return full;
      return switch (name) {
        'AppID' || 'APP_ID' => appId,
        'TZ' => timezone,
        'PUID' || 'PGID' => '568',
        _ => full,
      };
    });
  }

  static dynamic substituteBuiltinVarsInValue(
    dynamic value, {
    required String appId,
    required String timezone,
  }) {
    if (value is String) {
      return substituteBuiltinVars(value, appId: appId, timezone: timezone);
    }
    if (value is List) {
      return value
          .map(
            (e) => substituteBuiltinVarsInValue(
              e,
              appId: appId,
              timezone: timezone,
            ),
          )
          .toList();
    }
    if (value is Map) {
      final out = <String, dynamic>{};
      for (final e in value.entries) {
        out[e.key.toString()] = substituteBuiltinVarsInValue(
          e.value,
          appId: appId,
          timezone: timezone,
        );
      }
      return out;
    }
    return value;
  }

  static void collectUnresolvedPlaceholders(
    dynamic value,
    Set<String> out,
  ) {
    if (value is String) {
      if (!value.contains(r'$')) return;
      for (final m in _composeVarRegex.allMatches(value)) {
        if (m.group(0) == r'$$') continue;
        final name = m.group(1) ?? m.group(4);
        if (name == null || _builtinComposeVars.contains(name)) continue;
        final op = m.group(2);
        // Docker Compose `${VAR:-default}` / `${VAR-default}` already has a
        // fallback value and will not silently expand to an unexpected empty string.
        if (op == ':-' || op == '-') continue;
        out.add(name);
      }
      return;
    }
    if (value is List) {
      for (final item in value) {
        collectUnresolvedPlaceholders(item, out);
      }
      return;
    }
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString();
        if (key == 'x-casaos') continue;
        collectUnresolvedPlaceholders(entry.value, out);
      }
    }
  }

  static bool isHostBindPath(String source) {
    final s = source.trim();
    if (s.isEmpty) return false;
    return s.startsWith('/') ||
        s.startsWith('./') ||
        s.startsWith('../') ||
        s.startsWith('~/') ||
        s == '.' ||
        s == '..' ||
        s.contains('/');
  }

  static bool isRelativeOrTraversalBindPath(String source) {
    final norm = source.trim().replaceAll(r'\', '/');
    return norm == '.' ||
        norm == './' ||
        norm == '..' ||
        norm.startsWith('../') ||
        norm.split('/').contains('..');
  }

  static bool isDockerSock(String path) =>
      HostPathSecurityPolicy.isDockerSocketPath(path);

  static bool isSensitiveHostRootPath(String path) =>
      HostPathSecurityPolicy.isSensitiveHostSystemPath(path);

  static bool isSystemSafeWhitelist(String path) =>
      HostPathSecurityPolicy.isReadOnlyTimeFile(path) ||
      HostPathSecurityPolicy.isSafeScopedVirtualDevice(path);

  static String buildNamedVolumeName(
    String appName,
    String containerTarget,
    Set<String> usedNames,
  ) {
    final segs = containerTarget
        .split('/')
        .map((s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ''))
        .where((s) => s.isNotEmpty)
        .toList();
    final suffix = segs.isNotEmpty ? segs.last : 'data';
    var base = '${appName}_$suffix';
    var cand = base;
    var n = 2;
    while (!usedNames.add(cand)) {
      cand = '${base}_$n';
      n++;
    }
    return cand;
  }

  static int nextFreePort(int preferred, Set<int> reserved) {
    var cand = preferred;
    while (reserved.contains(cand) && cand < 65000) {
      cand++;
    }
    return cand;
  }

  /// Renders any Dart Map structure into clean, deterministic Compose YAML.
  static String renderYamlMap(Map<String, dynamic> root) {
    final buf = StringBuffer();
    _writeMap(buf, root, 0);
    return buf.toString();
  }

  /// Builds a transparent Dry-Run preview for updating an existing Custom
  /// Compose app via official TrueNAS `app.update`.
  ExecutionPlan buildUpdateCustomComposePlan({
    required String appName,
    required String composeYaml,
    List<ComposeRiskFinding> risks = const [],
  }) {
    final warningMessages = <LocalizedMessage>[
      for (final r in risks) r.descriptionMessage,
    ];
    return ExecutionPlan(
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpdateComposeTitle,
        {'p0': appName},
      ),
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpdateComposeSummary,
        {'p0': appName},
      ),
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanUpdateComposeStep,
            {'p0': appName},
          ),
          rpcMethod: 'app.update',
          rpcParamsPreview: [
            appName,
            {'custom_compose_config_string': composeYaml},
          ],
          isDestructive: risks.any((r) => r.isHigh),
        ),
      ],
      warningMessages: warningMessages,
    );
  }

  static String emitYamlDocument(Map<String, dynamic> root) {
    final buf = StringBuffer('# adapted-by: pooldeck (TrueNAS Compose Adapter)\n');
    _writeMap(buf, root, 0);
    return buf.toString();
  }

  static void _writeMap(StringBuffer buf, Map<String, dynamic> map, int indent) {
    final pad = '  ' * indent;
    for (final entry in map.entries) {
      final k = entry.key;
      final v = entry.value;
      if (v == null) {
        buf.writeln('$pad$k:');
      } else if (v is Map) {
        final plain = toPlainMap(v);
        if (plain.isEmpty) {
          buf.writeln('$pad$k: {}');
        } else {
          buf.writeln('$pad$k:');
          _writeMap(buf, plain, indent + 1);
        }
      } else if (v is List) {
        if (v.isEmpty) {
          buf.writeln('$pad$k: []');
        } else {
          buf.writeln('$pad$k:');
          _writeList(buf, v, indent + 1);
        }
      } else {
        buf.writeln('$pad$k: ${_formatScalar(v)}');
      }
    }
  }

  static void _writeList(StringBuffer buf, List<dynamic> list, int indent) {
    final pad = '  ' * indent;
    for (final item in list) {
      if (item is Map) {
        final plain = toPlainMap(item);
        if (plain.isEmpty) {
          buf.writeln('$pad- {}');
        } else {
          final entries = plain.entries.toList();
          final first = entries.first;
          if (first.value is Map || first.value is List) {
            buf.writeln('$pad- ${first.key}:');
            if (first.value is Map) {
              _writeMap(buf, toPlainMap(first.value as Map), indent + 2);
            } else {
              _writeList(buf, first.value as List, indent + 2);
            }
          } else {
            buf.writeln('$pad- ${first.key}: ${_formatScalar(first.value)}');
          }
          if (entries.length > 1) {
            final rest = Map<String, dynamic>.fromEntries(entries.skip(1));
            _writeMap(buf, rest, indent + 1);
          }
        }
      } else if (item is List) {
        buf.writeln('$pad- [${item.map(_formatScalar).join(', ')}]');
      } else {
        buf.writeln('$pad- ${_formatScalar(item)}');
      }
    }
  }

  static List<String> extractIncludePaths(dynamic rawInclude) {
    if (rawInclude is! List) return const [];
    final paths = <String>[];
    for (final item in rawInclude) {
      if (item is String) {
        final s = item.trim();
        if (s.isNotEmpty) paths.add(s);
      } else if (item is Map) {
        final rawPath = item['path'];
        if (rawPath is String) {
          final s = rawPath.trim();
          if (s.isNotEmpty) paths.add(s);
        } else if (rawPath is List) {
          for (final p in rawPath) {
            final s = p?.toString().trim() ?? '';
            if (s.isNotEmpty) paths.add(s);
          }
        }
      }
    }
    return paths;
  }

  static String inferAppNameFromIncludePaths(List<String> includedPaths) {
    if (includedPaths.isEmpty) return 'custom-stack';
    final segs = includedPaths.first
        .replaceAll(r'\', '/')
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();
    if (segs.isEmpty) return 'custom-stack';
    final file = segs.last.toLowerCase();
    final stem = file.replaceFirst(RegExp(r'\.(ya?ml)$'), '');
    if (stem != 'docker-compose' && stem != 'compose' && stem.isNotEmpty) {
      return stem;
    }
    if (segs.length >= 2) {
      return segs[segs.length - 2];
    }
    return 'custom-stack';
  }

  static String _formatScalar(dynamic value) {
    if (value == null) return 'null';
    if (value is bool || value is num) return value.toString();
    final s = value.toString();
    if (s.isEmpty) return '""';
    final needsQuote = s.contains(':') ||
        s.contains('#') ||
        s.contains('"') ||
        s.contains("'") ||
        s.contains('\n') ||
        s.startsWith(' ') ||
        s.endsWith(' ') ||
        s.startsWith('{') ||
        s.startsWith('[') ||
        s.startsWith('*') ||
        s.startsWith('&') ||
        s.startsWith('!') ||
        s == 'true' ||
        s == 'false' ||
        s == 'null' ||
        num.tryParse(s) != null;
    if (!needsQuote) return s;
    final escaped = s
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', r'\n');
    return '"$escaped"';
  }
}
