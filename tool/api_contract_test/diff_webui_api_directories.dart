import 'dart:convert';
import 'dart:io';

/// Developer / maintainer upgrade radar comparing TrueNAS official `truenas/webui`
/// API directories (`api-call-directory`, `api-job-directory`,
/// `api-event-directory`, `api-call-and-subscribe-directory`) across two release
/// branches (e.g. `release/25.10.7` vs `release/27.0.0`, or future `27.1`/`28.0`)
/// and cross-referencing every breaking change against PoolDeck's tracked
/// `tool/api_contract_test/required_methods.json`.
///
/// Usage:
///   dart run tool/api_contract_test/diff_webui_api_directories.dart \
///     --from release/25.10.7 --to release/27.0.0
///
/// Offline mode (for deterministic CI / unit checks):
///   dart run tool/api_contract_test/diff_webui_api_directories.dart \
///     --from-fixture test/fixtures/truenas_25_10_7_contracts_schema.json \
///     --to-fixture test/fixtures/truenas_27_0_0_contracts_schema.json
Future<void> main(List<String> args) async {
  var fromRef = 'release/25.10.7';
  var toRef = 'release/27.0.0';
  var manifestPath = 'tool/api_contract_test/required_methods.json';
  String? fromFixture;
  String? toFixture;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--from' && i + 1 < args.length) {
      fromRef = args[++i];
    } else if (args[i] == '--to' && i + 1 < args.length) {
      toRef = args[++i];
    } else if (args[i] == '--manifest' && i + 1 < args.length) {
      manifestPath = args[++i];
    } else if (args[i] == '--from-fixture' && i + 1 < args.length) {
      fromFixture = args[++i];
    } else if (args[i] == '--to-fixture' && i + 1 < args.length) {
      toFixture = args[++i];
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

  const files = <String>[
    'src/app/interfaces/api/api-call-directory.interface.ts',
    'src/app/interfaces/api/api-job-directory.interface.ts',
    'src/app/interfaces/api/api-event-directory.interface.ts',
    'src/app/interfaces/api/api-call-and-subscribe-directory.interface.ts',
  ];

  final fromMap = <String, String>{};
  final toMap = <String, String>{};

  for (final file in files) {
    final fromContent = await _fetchGitHubFile(fromRef, file);
    final toContent = await _fetchGitHubFile(toRef, file);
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

  final trackedRemoved = removed.where(trackedMethods.contains).toList();
  final trackedChanged = changed.where(trackedMethods.contains).toList();
  final trackedAdded = added.where(trackedMethods.contains).toList();

  stdout.writeln(
    '# TrueNAS WebUI API Directory Diff ($fromRef -> $toRef)',
  );
  stdout.writeln(
    'Total WebUI entries: ${fromMap.length} -> ${toMap.length} '
    '(+${added.length} added, -${removed.length} removed, ~${changed.length} signature changed)',
  );
  stdout.writeln();
  stdout.writeln(
    '## PoolDeck-Tracked Methods Affected (${trackedMethods.length} tracked)',
  );
  stdout.writeln(
    '- **Removed (${trackedRemoved.length})**: '
    '${trackedRemoved.isEmpty ? 'none' : trackedRemoved.join(', ')}',
  );
  stdout.writeln(
    '- **Signature Changed (${trackedChanged.length})**: '
    '${trackedChanged.isEmpty ? 'none' : trackedChanged.join(', ')}',
  );
  stdout.writeln(
    '- **Newly Available (${trackedAdded.length})**: '
    '${trackedAdded.isEmpty ? 'none' : trackedAdded.join(', ')}',
  );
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

Future<String> _fetchGitHubFile(String ref, String path) async {
  final result = await Process.run('gh', [
    'api',
    'repos/truenas/webui/contents/$path?ref=$ref',
    '--jq',
    '.content',
  ]);
  if (result.exitCode != 0) {
    throw ProcessException(
      'gh',
      ['api', path],
      result.stderr.toString(),
      result.exitCode,
    );
  }
  final b64 = result.stdout.toString().replaceAll(RegExp(r'\s+'), '');
  return utf8.decode(base64.decode(b64));
}

Map<String, String> _extractDirectoryEntries(String tsSource) {
  final out = <String, String>{};
  final entryPattern = RegExp(
    r"^\s*'([a-z0-9_.]+)'\s*:\s*\{([^\n]+)\}",
    multiLine: true,
  );
  for (final m in entryPattern.allMatches(tsSource)) {
    final method = m.group(1)!;
    final signature = m.group(2)!.replaceAll(RegExp(r'\s+'), ' ').trim();
    out[method] = signature;
  }
  return out;
}
