import 'dart:convert';
import 'dart:io';

/// Developer / CI multi-version TrueNAS API compatibility tracker.
///
/// Fetches official method indexes & Sphinx `changelog.rst.txt` diffs directly
/// from `https://api.truenas.com/{version}/` (or an offline fixture) and checks
/// PoolDeck's `required_methods.json` across multiple TrueNAS releases
/// (e.g. `v25.10`, `v27.0`, `v27.1`, `v28.0`).
///
/// NOTE: This is strictly a maintainer / CI tool — PoolDeck's client app NEVER
/// calls `api.truenas.com` at runtime (runtime inspection runs 100% locally via
/// `core.get_methods` against the user's own TrueNAS appliance).
///
/// Usage:
///   dart run tool/api_contract_test/sync_official_api_matrix.dart \
///     --versions v25.10,v27.0,v27.1,v28.0
Future<void> main(List<String> args) async {
  var manifestPath = 'tool/api_contract_test/required_methods.json';
  var versions = <String>['v25.10', 'v27.0', 'v27.1', 'v28.0'];
  String? offlineFixturePath;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--manifest' && i + 1 < args.length) {
      manifestPath = args[++i];
    } else if (args[i] == '--versions' && i + 1 < args.length) {
      versions = args[++i]
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    } else if (args[i] == '--offline-fixture' && i + 1 < args.length) {
      offlineFixturePath = args[++i];
    }
  }

  final manifestFile = File(manifestPath);
  if (!manifestFile.existsSync()) {
    stderr.writeln('ERROR: Manifest not found at $manifestPath');
    exit(2);
  }
  final manifest =
      jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
  final requiredMethods = (manifest['required_methods'] as List<dynamic>)
      .cast<Map<String, dynamic>>();
  final requiredNames =
      requiredMethods.map((m) => m['name'].toString()).toSet();

  if (offlineFixturePath != null) {
    final fx = jsonDecode(File(offlineFixturePath).readAsStringSync())
        as Map<String, dynamic>;
    final avail = <String>{};
    final raw = fx['methods'];
    if (raw is List) {
      avail.addAll(raw.map((e) => e.toString()));
    } else if (raw is Map) {
      avail.addAll(raw.keys.map((k) => k.toString()));
    }
    final missing = requiredNames.difference(avail).toList()..sort();
    stdout.writeln(
      'Offline matrix check (${fx['truenas_version'] ?? 'fixture'}): '
      '${requiredNames.length - missing.length}/${requiredNames.length} present '
      '(missing: ${missing.isEmpty ? 'none' : missing.join(', ')})',
    );
    exit(missing.isEmpty ? 0 : 1);
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    stdout.writeln(
      '# PoolDeck Official TrueNAS API Multi-Version Matrix '
      '(${requiredNames.length} tracked methods)',
    );
    stdout.writeln();
    stdout.writeln(
      '| TrueNAS API | Published Entries | Present | Missing | Changelog Schema Changes Affecting PoolDeck |',
    );
    stdout.writeln('| :--- | :---: | :---: | :--- | :---: |');

    for (final ver in versions) {
      final indexHtml = await _httpGet(client, 'https://api.truenas.com/$ver/');
      final methodRegex = RegExp(r'api_methods_([a-zA-Z0-9_.]+)\.html');
      final published = <String>{
        for (final m in methodRegex.allMatches(indexHtml)) m.group(1)!,
      };
      final missing = requiredNames.difference(published).toList()..sort();
      final presentCount = requiredNames.length - missing.length;

      var schemaChangedCount = 0;
      final affectedChanged = <String>[];
      try {
        final changelog = await _httpGet(
          client,
          'https://api.truenas.com/$ver/_sources/changelog.rst.txt',
        );
        final docRefRegex = RegExp(r'`([a-z0-9_.]+)\s*<api_methods_');
        final changed = <String>{
          for (final m in docRefRegex.allMatches(changelog)) m.group(1)!,
        };
        affectedChanged
            .addAll(requiredNames.intersection(changed).toList()..sort());
        schemaChangedCount = affectedChanged.length;
      } catch (_) {}

      final missingStr = missing.isEmpty ? '0' : missing.join(', ');
      stdout.writeln(
        '| `$ver` | ${published.length} | $presentCount / ${requiredNames.length} | $missingStr | $schemaChangedCount |',
      );
    }
  } finally {
    client.close(force: true);
  }
}

Future<String> _httpGet(HttpClient client, String url) async {
  final req = await client.getUrl(Uri.parse(url));
  req.headers.set(HttpHeaders.userAgentHeader, 'PoolDeck-API-Matrix-Tool/1.1');
  final resp = await req.close();
  if (resp.statusCode != HttpStatus.ok) {
    throw HttpException('HTTP ${resp.statusCode} for $url');
  }
  return utf8.decoder.bind(resp).join();
}
