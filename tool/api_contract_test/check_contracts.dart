import 'dart:convert';
import 'dart:io';

import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/use_cases/api_compatibility_diff_use_case.dart';

/// CLI contract & parameter-schema verifier that validates PoolDeck's required
/// TrueNAS JSON-RPC 2.0 manifest AND every [kPoolDeckExpectedContracts]
/// parameter/enum/type schema against a captured TrueNAS release fixture.
///
/// Usage:
///   dart run tool/api_contract_test/check_contracts.dart \
///     --fixture test/fixtures/truenas_25_10_7_contracts_schema.json
void main(List<String> args) {
  String fixturePath = 'test/fixtures/truenas_25_10_7_contracts_schema.json';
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
  Map<String, dynamic>? liveMethodSchemas;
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
    liveMethodSchemas = rawMethods.map((k, v) => MapEntry(k.toString(), v));
    availableMethods.addAll(liveMethodSchemas.keys);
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

  final dialect = TrueNasApiDialectFactory.forVersionString(serverVersion);
  final expectedContracts = dialect.expectedContracts;

  stdout.writeln(
    'PoolDeck API Contract & Schema Check vs TrueNAS $serverVersion '
    '[dialect=${dialect.id}] '
    '(${requiredList.length} manifest methods, '
    '${expectedContracts.length} parameter contracts)',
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

  // Deep parameter / enum / type schema check when the fixture carries
  // `core.get_methods` metadata objects (e.g. truenas_25_10_7_contracts_schema.json
  // or truenas_27_0_0_contracts_schema.json).
  if (liveMethodSchemas != null && liveMethodSchemas.isNotEmpty) {
    const diff = ApiCompatibilityDiffUseCase();
    final summary = diff.evaluate(
      serverVersion: serverVersion,
      liveMethods: liveMethodSchemas,
      contracts: expectedContracts,
    );
    final incompatible = summary.reports
        .where((r) => r.severity == ApiCompatSeverity.incompatible)
        .toList();
    if (incompatible.isNotEmpty) {
      stderr.writeln(
        'FAIL: Breaking TrueNAS JSON-RPC parameter/schema incompatibilities detected:',
      );
      for (final report in incompatible) {
        stderr.writeln('  - ${report.method}: ${report.reasons.join('; ')}');
      }
      exit(1);
    }
    stdout.writeln(
      'PASS (Schema Diff): ${summary.compatibleCount}/${summary.totalTracked} '
      'contracts compatible (${summary.noticeCount} optional notices, 0 incompatible).',
    );
  }

  stdout.writeln('PASS: All required TrueNAS JSON-RPC 2.0 contracts satisfied.');
}
