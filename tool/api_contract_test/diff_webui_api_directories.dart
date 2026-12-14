import 'dart:convert';
import 'dart:io';

/// Developer & CI upgrade radar comparing TrueNAS official `truenas/webui`
/// API directories (`api-call-directory`, `api-job-directory`,
/// `api-event-directory`, `api-call-and-subscribe-directory`) across release
/// branches (e.g. `release/25.10.7` vs `release/27.0.0`, or `--auto-latest`)
/// and cross-referencing every breaking change against PoolDeck's tracked
/// `tool/api_contract_test/required_methods.json`.
///
/// Usage:
///   dart run tool/api_contract_test/diff_webui_api_directories.dart \
///     --from release/25.10.7 --to release/27.0.0
///
/// Automated Upstream Radar (weekly GitHub Action):
///   dart run tool/api_contract_test/diff_webui_api_directories.dart \
///     --auto-latest --fail-on-breaking --markdown-out radar_report.md
///
/// Offline mode (deterministic CI / unit checks):
///   dart run tool/api_contract_test/diff_webui_api_directories.dart \
///     --from-fixture test/fixtures/truenas_25_10_7_contracts_schema.json \
///     --to-fixture test/fixtures/truenas_27_0_0_contracts_schema.json
const List<String> _apiDirectoryFiles = <String>[
  'src/app/interfaces/api/api-call-directory.interface.ts',
  'src/app/interfaces/api/api-job-directory.interface.ts',
  'src/app/interfaces/api/api-event-directory.interface.ts',
  'src/app/interfaces/api/api-call-and-subscribe-directory.interface.ts',
];

class _LineDiffResult {
  const _LineDiffResult({
    required this.fromRef,
    required this.toRef,
    required this.fromTotal,
    required this.toTotal,
    required this.addedTotal,
    required this.removedTotal,
    required this.changedTotal,
    required this.trackedRemoved,
    required this.trackedChanged,
    required this.trackedAdded,
  });

  final String fromRef;
  final String toRef;
  final int fromTotal;
  final int toTotal;
  final int addedTotal;
  final int removedTotal;
  final int changedTotal;
  final List<String> trackedRemoved;
  final List<String> trackedChanged;
  final List<String> trackedAdded;

  bool get hasBreakingDrift =>
      trackedRemoved.isNotEmpty || trackedChanged.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'from': fromRef,
        'to': toRef,
        'from_total': fromTotal,
        'to_total': toTotal,
        'added_total': addedTotal,
        'removed_total': removedTotal,
        'changed_total': changedTotal,
        'has_breaking_drift': hasBreakingDrift,
        'tracked_removed': trackedRemoved,
        'tracked_changed': trackedChanged,
        'tracked_added': trackedAdded,
      };
}

Future<void> main(List<String> args) async {
  var fromRef = 'release/25.10.7';
  var toRef = 'release/27.0.0';
  var manifestPath = 'tool/api_contract_test/required_methods.json';
  var autoLatest = false;
  var failOnBreaking = false;
  var includePrerelease = false;
  String? fromFixture;
  String? toFixture;
  String? markdownOut;
  String? jsonOut;

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--from':
        if (i + 1 < args.length) fromRef = args[++i];
      case '--to':
        if (i + 1 < args.length) toRef = args[++i];
      case '--manifest':
        if (i + 1 < args.length) manifestPath = args[++i];
      case '--from-fixture':
        if (i + 1 < args.length) fromFixture = args[++i];
      case '--to-fixture':
        if (i + 1 < args.length) toFixture = args[++i];
      case '--auto-latest':
        autoLatest = true;
      case '--fail-on-breaking':
        failOnBreaking = true;
      case '--include-prerelease':
        includePrerelease = true;
      case '--markdown-out':
        if (i + 1 < args.length) markdownOut = args[++i];
      case '--json-out':
        if (i + 1 < args.length) jsonOut = args[++i];
    }
  }

  final manifestJson =
      jsonDecode(File(manifestPath).readAsStringSync()) as Map<String, dynamic>;
  final trackedMethods = (manifestJson['required_methods'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .map((m) => m['name'].toString())
      .toSet();

  if (fromFixture != null && toFixture != null) {
    _diffOfflineFixtures(fromFixture, toFixture, trackedMethods);
    return;
  }

  final httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20);
  try {
    final comparisons = <(String, String)>[];
    if (autoLatest) {
      final latest2510 = await _discoverLatestBranch(
        httpClient,
        prefix: 'release/25.10',
        includePrerelease: includePrerelease,
      );
      if (latest2510 != null && latest2510 != 'release/25.10.7') {
        comparisons.add(('release/25.10.7', latest2510));
      }
      final latest27 = await _discoverLatestBranch(
        httpClient,
        prefix: 'release/27.',
        includePrerelease: includePrerelease,
      );
      if (latest27 != null && latest27 != 'release/27.0.0') {
        comparisons.add(('release/27.0.0', latest27));
      }
      final latest28 = await _discoverLatestBranch(
        httpClient,
        prefix: 'release/28.',
        includePrerelease: includePrerelease,
      );
      if (latest28 != null) {
        comparisons.add(('release/27.0.0', latest28));
      }
      if (comparisons.isEmpty) {
        // Still validate current pinned 25.10 -> 27.0 comparison when no newer branches exist.
        comparisons.add(('release/25.10.7', 'release/25.10.7'));
      }
    } else {
      comparisons.add((fromRef, toRef));
    }

    final results = <_LineDiffResult>[];
    for (final (from, to) in comparisons) {
      results.add(
        await _compareBranches(
          httpClient,
          fromRef: from,
          toRef: to,
          trackedMethods: trackedMethods,
        ),
      );
    }

    final md = _formatMarkdownReport(results, trackedMethods.length);
    stdout.write(md);

    if (markdownOut != null) {
      File(markdownOut).writeAsStringSync(md);
    }
    if (jsonOut != null) {
      File(jsonOut).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'generated_at': DateTime.now().toUtc().toIso8601String(),
          'tracked_count': trackedMethods.length,
          'has_breaking_drift': results.any((r) => r.hasBreakingDrift),
          'comparisons': results.map((r) => r.toJson()).toList(),
        }),
      );
    }

    if (failOnBreaking && results.any((r) => r.hasBreakingDrift)) {
      exitCode = 2;
    }
  } finally {
    httpClient.close(force: true);
  }
}

Future<_LineDiffResult> _compareBranches(
  HttpClient client, {
  required String fromRef,
  required String toRef,
  required Set<String> trackedMethods,
}) async {
  final fromMap = <String, String>{};
  final toMap = <String, String>{};

  for (final file in _apiDirectoryFiles) {
    final fromContent = await _fetchRawGitHubFile(client, fromRef, file);
    final toContent = fromRef == toRef
        ? fromContent
        : await _fetchRawGitHubFile(client, toRef, file);
    fromMap.addAll(_extractDirectoryEntries(fromContent));
    toMap.addAll(_extractDirectoryEntries(toContent));
  }

  final removed = fromMap.keys.where((k) => !toMap.containsKey(k)).toList()
    ..sort();
  final added = toMap.keys.where((k) => !fromMap.containsKey(k)).toList()
    ..sort();
  final changed = fromMap.keys
      .where((k) => toMap.containsKey(k) && fromMap[k] != toMap[k])
      .toList()
    ..sort();

  return _LineDiffResult(
    fromRef: fromRef,
    toRef: toRef,
    fromTotal: fromMap.length,
    toTotal: toMap.length,
    addedTotal: added.length,
    removedTotal: removed.length,
    changedTotal: changed.length,
    trackedRemoved: removed.where(trackedMethods.contains).toList(),
    trackedChanged: changed.where(trackedMethods.contains).toList(),
    trackedAdded: added.where(trackedMethods.contains).toList(),
  );
}

String _formatMarkdownReport(List<_LineDiffResult> results, int trackedCount) {
  final buf = StringBuffer();
  for (final r in results) {
    buf.writeln('# TrueNAS WebUI API Directory Diff (${r.fromRef} -> ${r.toRef})');
    buf.writeln(
      'Total WebUI entries: ${r.fromTotal} -> ${r.toTotal} '
      '(+${r.addedTotal} added, -${r.removedTotal} removed, ~${r.changedTotal} signature changed)',
    );
    buf.writeln();
    buf.writeln('## PoolDeck-Tracked Methods Affected ($trackedCount tracked)');
    buf.writeln(
      '- **Removed (${r.trackedRemoved.length})**: '
      '${r.trackedRemoved.isEmpty ? 'none' : r.trackedRemoved.join(', ')}',
    );
    buf.writeln(
      '- **Signature Changed (${r.trackedChanged.length})**: '
      '${r.trackedChanged.isEmpty ? 'none' : r.trackedChanged.join(', ')}',
    );
    buf.writeln(
      '- **Newly Available (${r.trackedAdded.length})**: '
      '${r.trackedAdded.isEmpty ? 'none' : r.trackedAdded.join(', ')}',
    );
    buf.writeln();
  }
  return buf.toString();
}

Future<String?> _discoverLatestBranch(
  HttpClient client, {
  required String prefix,
  required bool includePrerelease,
}) async {
  final uri = Uri.parse(
    'https://api.github.com/repos/truenas/webui/git/matching-refs/heads/$prefix',
  );
  final req = await client.getUrl(uri);
  req.headers.set('User-Agent', 'PoolDeck-API-Radar');
  req.headers.set('Accept', 'application/vnd.github+json');
  final token = Platform.environment['GITHUB_TOKEN']?.trim();
  if (token != null && token.isNotEmpty) {
    req.headers.set('Authorization', 'Bearer $token');
  }
  final resp = await req.close();
  final body = await utf8.decoder.bind(resp).join();
  if (resp.statusCode != 200) {
    throw HttpException(
      'GitHub matching-refs failed (${resp.statusCode}) for $prefix: $body',
      uri: uri,
    );
  }
  final list = jsonDecode(body) as List<dynamic>;
  final branches = <String>[];
  for (final item in list.whereType<Map>()) {
    final ref = item['ref']?.toString() ?? '';
    if (!ref.startsWith('refs/heads/')) continue;
    final name = ref.substring('refs/heads/'.length);
    if (!includePrerelease &&
        RegExp(r'-(RC|BETA|ALPHA)', caseSensitive: false).hasMatch(name)) {
      continue;
    }
    branches.add(name);
  }
  if (branches.isEmpty) return null;
  branches.sort(_compareReleaseBranchNames);
  return branches.last;
}

int _compareReleaseBranchNames(String a, String b) {
  List<int> parseParts(String s) {
    final clean = s.replaceFirst('release/', '').split('-').first;
    return clean
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList(growable: false);
  }

  final pa = parseParts(a);
  final pb = parseParts(b);
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return a.compareTo(b);
}

Future<String> _fetchRawGitHubFile(
  HttpClient client,
  String ref,
  String path,
) async {
  final uri = Uri.parse(
    'https://raw.githubusercontent.com/truenas/webui/$ref/$path',
  );
  final req = await client.getUrl(uri);
  req.headers.set('User-Agent', 'PoolDeck-API-Radar');
  final token = Platform.environment['GITHUB_TOKEN']?.trim();
  if (token != null && token.isNotEmpty) {
    req.headers.set('Authorization', 'Bearer $token');
  }
  final resp = await req.close();
  final body = await utf8.decoder.bind(resp).join();
  if (resp.statusCode != 200) {
    throw HttpException(
      'Failed to fetch $uri (${resp.statusCode})',
      uri: uri,
    );
  }
  return body;
}

void _diffOfflineFixtures(
  String fromFixturePath,
  String toFixturePath,
  Set<String> trackedMethods,
) {
  final fromJson = jsonDecode(File(fromFixturePath).readAsStringSync())
      as Map<String, dynamic>;
  final toJson = jsonDecode(File(toFixturePath).readAsStringSync())
      as Map<String, dynamic>;
  final fromMethods = (fromJson['methods'] as Map).cast<String, dynamic>();
  final toMethods = (toJson['methods'] as Map).cast<String, dynamic>();

  final removed = fromMethods.keys
      .where((k) => !toMethods.containsKey(k) && trackedMethods.contains(k))
      .toList()
    ..sort();
  final added = toMethods.keys
      .where((k) => !fromMethods.containsKey(k) && trackedMethods.contains(k))
      .toList()
    ..sort();
  final jobFlipped = fromMethods.keys
      .where(
        (k) =>
            toMethods.containsKey(k) &&
            trackedMethods.contains(k) &&
            (fromMethods[k] as Map)['is_job'] !=
                (toMethods[k] as Map)['is_job'],
      )
      .toList()
    ..sort();

  stdout.writeln(
    'Offline Schema Diff (${fromJson['truenas_version']} -> ${toJson['truenas_version']}): '
    'removed=${removed.length} (${removed.join(', ')}), '
    'added=${added.length}, job_flipped=${jobFlipped.length} (${jobFlipped.join(', ')})',
  );
}

/// Brace-balanced TypeScript directory extractor handling both single-line and
/// multi-line `ApiCallDirectory` / `ApiJobDirectory` entries cleanly.
Map<String, String> _extractDirectoryEntries(String tsSource) {
  final out = <String, String>{};
  final headerPattern = RegExp(
    r"^\s*'([a-zA-Z0-9_.]+)'\s*:\s*\{",
    multiLine: true,
  );
  for (final m in headerPattern.allMatches(tsSource)) {
    final method = m.group(1)!;
    final openBrace = m.end - 1;
    var depth = 0;
    var end = openBrace;
    while (end < tsSource.length) {
      final ch = tsSource.codeUnitAt(end);
      if (ch == 0x7B /* { */) {
        depth++;
      } else if (ch == 0x7D /* } */) {
        depth--;
        if (depth == 0) break;
      }
      end++;
    }
    if (depth == 0 && end > openBrace) {
      final body = tsSource
          .substring(openBrace + 1, end)
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      out[method] = body;
    }
  }
  return out;
}
