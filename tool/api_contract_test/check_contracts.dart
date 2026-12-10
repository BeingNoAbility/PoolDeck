import 'dart:convert';
import 'dart:io';

/// CLI contract checker that compares PoolDeck's required TrueNAS JSON-RPC 2.0
/// method manifest against a captured TrueNAS release schema fixture.
///
/// Usage:
///   dart run tool/api_contract_test/check_contracts.dart \
///     --fixture test/fixtures/truenas_25_10_live_schema.json
void main(List<String> args) {
  String fixturePath = 'test/fixtures/truenas_25_10_live_schema.json';
  String manifestPath = 'tool/api_contract_test/required_methods.json';

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--fixture' && i + 1 < args.length) {
      fixturePath = args[++i];
    } else if (args[i] == '--manifest' && i + 1 < args.length) {
      manifestPath = args[++i];
    }
  }

  final manifestFile = File(manifestPath);
  final fixtureFile = File(fixturePath);

  if (!manifestFile.existsSync()) {
    stderr.writeln('ERROR: Manifest file not found at $manifestPath');
    exit(2);
  }
  if (!fixtureFile.existsSync()) {
    stderr.writeln('ERROR: Schema fixture file not found at $fixturePath');
    exit(2);
  }

  final manifest =
      jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
  final fixture =
      jsonDecode(fixtureFile.readAsStringSync()) as Map<String, dynamic>;

  final serverVersion = fixture['truenas_version']?.toString() ?? 'unknown';
  final availableMethods = <String>{};
  final rawMethods = fixture['methods'];
  if (rawMethods is List) {
    for (final entry in rawMethods) {
      if (entry is String) {
        availableMethods.add(entry);
      } else if (entry is Map && entry['name'] != null) {
        availableMethods.add(entry['name'].toString());
      }
    }
  } else if (rawMethods is Map) {
    availableMethods.addAll(rawMethods.keys.map((k) => k.toString()));
  }

  final requiredList = (manifest['required_methods'] as List<dynamic>)
      .cast<Map<String, dynamic>>();

  final missingRequired = <String>[];
  final missingOptional = <String>[];

  for (final req in requiredList) {
    final name = req['name'].toString();
    final optional = req['optional'] as bool? ?? false;
    final milestone = req['milestone']?.toString() ?? '?';
    if (!availableMethods.contains(name)) {
      if (optional) {
        missingOptional.add('$name ($milestone)');
      } else {
        missingRequired.add('$name ($milestone)');
      }
    }
  }

  stdout.writeln(
    'PoolDeck API Contract Check vs TrueNAS $serverVersion '
    '(${requiredList.length} tracked methods)',
  );

  if (missingOptional.isNotEmpty) {
    stdout.writeln(
      'WARN (gracefully degraded optional methods missing): '
      '${missingOptional.join(', ')}',
    );
  }

  if (missingRequired.isNotEmpty) {
    stderr.writeln(
      'FAIL: Missing required TrueNAS JSON-RPC methods:\n  - '
      '${missingRequired.join('\n  - ')}',
    );
    exit(1);
  }

  stdout.writeln('PASS: All required TrueNAS JSON-RPC 2.0 contracts satisfied.');
}
