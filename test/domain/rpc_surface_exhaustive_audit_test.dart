import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

/// Exhaustive static audit of PoolDeck's entire TrueNAS JSON-RPC surface.
///
/// Scans 100% of `lib/**/*.dart` and enforces 5 permanent CI invariants so new
/// RPC calls can NEVER silently drift out of manifest tracking, RBAC bounds,
/// version capability gates, job calling conventions, or runtime API contract
/// diffing.
void main() {
  late Map<String, dynamic> schema25;
  late Map<String, dynamic> schema27;
  late Map<String, Map<String, dynamic>> manifestByName;
  late Set<String> allLibRpcMethods;
  late Map<String, List<String>> plainCallSites;

  setUpAll(() {
    schema25 = (jsonDecode(
      File('test/fixtures/truenas_25_10_7_contracts_schema.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>)['methods'] as Map<String, dynamic>;
    schema27 = (jsonDecode(
      File('test/fixtures/truenas_27_0_0_contracts_schema.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>)['methods'] as Map<String, dynamic>;

    final manifestJson = jsonDecode(
      File('tool/api_contract_test/required_methods.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    manifestByName = {
      for (final raw
          in (manifestJson['required_methods'] as List<dynamic>)
              .cast<Map<String, dynamic>>())
        raw['name'].toString(): raw,
    };

    final anyRpcBlockPattern = RegExp(
      r'''(?:\.(?:call|callJob|run|runJob|submitJob|startJob|awaitShortJob|dispatchBackgroundJob)\s*(?:<[^>]+>)?\(([^,\)]+)|(?:rpcMethod\s*:|final\s+method\s*=)([^,\);]+)|preFlightMethods\s*:\s*(?:const\s*)?\[([^\]]+)\])''',
    );
    final rpcStringLiteralPattern = RegExp(
      r'''['"]([a-z][a-z0-9_]*\.[a-z0-9_.]+)['"]''',
    );
    final plainCallPattern = RegExp(
      r'''\.call\s*(?:<[^>]+>)?\(\s*['"]([a-z][a-z0-9_]*\.[a-z0-9_.]+)['"]''',
    );

    allLibRpcMethods = <String>{};
    plainCallSites = <String, List<String>>{};

    final libDir = Directory('lib');
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final normalizedPath = entity.path.replaceAll('\\', '/');
      if (normalizedPath.contains('embedded_demo_truenas_server.dart') ||
          normalizedPath.contains('truenas_api_dialect.dart') ||
          normalizedPath.contains('api_compatibility_models.dart')) {
        continue;
      }
      final content = entity.readAsStringSync();
      for (final m in anyRpcBlockPattern.allMatches(content)) {
        final expr = m.group(1) ?? m.group(2) ?? m.group(3)!;
        for (final lit in rpcStringLiteralPattern.allMatches(expr)) {
          allLibRpcMethods.add(lit.group(1)!);
        }
      }
      if (normalizedPath.contains('truenas_rpc_client.dart') ||
          normalizedPath.contains('truenas_job_runner.dart')) {
        continue;
      }
      final lines = content.split('\n');
      for (var i = 0; i < lines.length; i++) {
        for (final m in plainCallPattern.allMatches(lines[i])) {
          plainCallSites
              .putIfAbsent(m.group(1)!, () => <String>[])
              .add('$normalizedPath:${i + 1}');
        }
      }
    }
  });

  group('Phase 1 Exhaustive 266+ RPC Surface Audit', () {
    test('Invariant 1: 100% of RPCs called in lib/ are registered in required_methods.json', () {
      expect(allLibRpcMethods.length, greaterThanOrEqualTo(250));
      final missingFromManifest = allLibRpcMethods
          .where((m) => !manifestByName.containsKey(m))
          .toList()
        ..sort();
      expect(
        missingFromManifest,
        isEmpty,
        reason:
            'Every TrueNAS RPC called in lib/ must be registered in tool/api_contract_test/required_methods.json.',
      );
    });

    test('Invariant 2: All 25.10-absent RPCs in lib/ are marked optional and valid on 27.0', () {
      final unguarded27Only = <String>[];
      final unknownEverywhere = <String>[];
      for (final m in allLibRpcMethods) {
        final in25 = schema25.containsKey(m);
        final in27 = schema27.containsKey(m);
        if (!in25 && !in27) {
          unknownEverywhere.add(m);
        }
        if (!in25 && in27) {
          final isOptional = manifestByName[m]?['optional'] == true;
          if (!isOptional) {
            unguarded27Only.add(m);
          }
        }
      }
      expect(
        unknownEverywhere,
        isEmpty,
        reason: 'Found RPCs in lib/ that do not exist on TrueNAS 25.10.7 OR 27.0.0.',
      );
      expect(
        unguarded27Only,
        isEmpty,
        reason: 'TrueNAS 27.0-only RPCs must be marked optional: true in required_methods.json.',
      );
    });

    test('Invariant 3: 100% of kReadOnlyAllowedMethods permit READONLY_ADMIN / *_READ in official 25.10 & 27.0 schemas', () {
      // Unauthenticated/self-session methods whose official roles list is empty.
      final violations = <String>[];
      for (final m in TrueNasRpcClient.kReadOnlyAllowedMethods) {
        for (final entry in [('25.10.7', schema25), ('27.0.0', schema27)]) {
          final ver = entry.$1;
          final meta = entry.$2[m];
          if (meta is! Map) continue;
          final roles = (meta['roles'] as List<dynamic>? ?? const [])
              .map((r) => r.toString())
              .toList();
          if (roles.isEmpty) continue;
          final permitsReadOnly = roles.contains('READONLY_ADMIN') ||
              roles.any((r) => r.endsWith('_READ'));
          if (!permitsReadOnly) {
            violations.add('$m on $ver requires $roles');
          }
        }
      }
      expect(
        violations,
        isEmpty,
        reason:
            'kReadOnlyAllowedMethods must never contain write-only TrueNAS RPCs.',
      );
    });

    test('Invariant 4: Official is_job=true methods in lib/ use TrueNasJobRunner/callJob (only fire-and-forget reboot/shutdown excepted)', () {
      // `system.reboot` and `system.shutdown` sever the WebSocket immediately;
      // awaiting job completion over the dying socket would always fail.
      const intentionalFireAndForgetJobs = {
        'system.reboot',
        'system.shutdown',
      };

      final allOfficialJobs = <String>{
        for (final e in schema25.entries)
          if (e.value is Map && (e.value as Map)['is_job'] == true) e.key,
        for (final e in schema27.entries)
          if (e.value is Map && (e.value as Map)['is_job'] == true) e.key,
      };
      expect(allOfficialJobs.length, greaterThanOrEqualTo(40));

      final violations = <String>[];
      for (final entry in plainCallSites.entries) {
        if (allOfficialJobs.contains(entry.key) &&
            !intentionalFireAndForgetJobs.contains(entry.key)) {
          violations.add('${entry.key} called via plain .call() at ${entry.value.join(", ")}');
        }
      }
      expect(
        violations,
        isEmpty,
        reason:
            'TrueNAS job methods return a job ID integer and must be executed via TrueNasJobRunner / callJob.',
      );
    });

    test('Invariant 5: 100% of mutating RPCs called in lib/ are covered by TrueNasDialectV270.expectedContracts', () {
      const dialect27 = TrueNasDialectV270();
      final contractedMethods =
          dialect27.expectedContracts.map((c) => c.method).toSet();
      final readOnlySet = TrueNasRpcClient.kReadOnlyAllowedMethods;
      // Transport/auth/upload-only endpoints not part of business CRUD contracts.
      const nonCrudWriteHelpers = {
        'config.upload',
      };

      final uncontractedWrites = allLibRpcMethods
          .where(
            (m) =>
                !readOnlySet.contains(m) &&
                !nonCrudWriteHelpers.contains(m) &&
                !contractedMethods.contains(m),
          )
          .toList()
        ..sort();

      expect(
        uncontractedWrites,
        isEmpty,
        reason:
            'Every mutating TrueNAS RPC called in lib/ must have an ExpectedRpcContract so runtime & CI schema diffing covers 100% of write operations.',
      );
    });

    test('Invariant 6 (v1.4.2): Zero deprecated service.{start,stop,restart}, update.check_available, auth.login or stale 25.04 references in lib/ & manifest', () {
      const forbiddenRpcs = {
        'service.start',
        'service.stop',
        'service.restart',
        'update.check_available',
        'auth.login',
      };
      final usedForbidden =
          allLibRpcMethods.where(forbiddenRpcs.contains).toList()..sort();
      expect(
        usedForbidden,
        isEmpty,
        reason:
            'Deprecated or pre-25.10 RPCs must not be invoked in lib/ (use service.control, update.available_versions, auth.login_ex).',
      );
      expect(
        manifestByName.keys.where(forbiddenRpcs.contains),
        isEmpty,
        reason: 'Deprecated or pre-25.10 RPCs must not remain in required_methods.json.',
      );

      final stale2504Files = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (entity.readAsStringSync().contains('25.04')) {
          stale2504Files.add(entity.path.replaceAll('\\', '/'));
        }
      }
      expect(
        stale2504Files,
        isEmpty,
        reason:
            'PoolDeck minimum baseline is TrueNAS 25.10.0; lib/ must contain zero stale 25.04 references.',
      );
    });

    test('Invariant 7: lib/ & l10n stay strictly present-tense with zero unused ARB keys or defensive copy', () {
      // 7a. No legacy milestone filenames (m2_, m3_, m4_) inside lib/
      final milestoneFiles = <String>[];
      final archaeologyHits = <String>[];
      final defensiveCopyHits = <String>[];

      final archaeologyPattern = RegExp(
        r'(?://[^\n]*(?:\bv[01]\.\d+\b|\bPhase\s+\d+\b|Root Cause #\d+)|PoolDeck\s+v[01]\.\d+)',
      );
      final defensivePatterns = <RegExp>[
        RegExp(r'绝不修改[^\n]*SQLite'),
        RegExp(r'零系统篡改'),
        RegExp(r'零云端绑架'),
        RegExp(r'绝不静默联网'),
        RegExp(r'绝不经由任何云端'),
        RegExp(r'零系统入侵'),
        RegExp(r'零侵入'),
        RegExp(r'TrueNAS\s+25\.10\+?\s*(?:已原生)?移除'),
        RegExp(r'TrueNAS\s+25\.10\+?\s+removed'),
        RegExp(r'M[24]\s+将交付'),
      ];

      final dartCorpus = StringBuffer();
      final domainAndDataCorpus = StringBuffer();
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File) continue;
        final rel = entity.path.replaceAll('\\', '/');
        final basename = rel.split('/').last;
        if (RegExp(r'^m[1-9]_').hasMatch(basename)) {
          milestoneFiles.add(rel);
        }
        if (!rel.endsWith('.dart') && !rel.endsWith('.arb')) continue;
        final content = entity.readAsStringSync();
        if (rel.endsWith('.dart') && !rel.startsWith('lib/l10n/generated/')) {
          // Exclude enum declarations from unused-ARB matching (resolvers map
          // active L10nKey values, which are separately audited below).
          if (!rel.startsWith('lib/domain/models/l10n_keys/')) {
            dartCorpus.writeln(content);
          }
          if (!rel.startsWith('lib/domain/models/l10n_keys/') &&
              !rel.startsWith('lib/ui/core/l10n/')) {
            domainAndDataCorpus.writeln(content);
          }
          for (final line in content.split('\n')) {
            if (line.contains('Scrutiny') || line.contains('scrutiny')) {
              continue;
            }
            if (archaeologyPattern.hasMatch(line)) {
              archaeologyHits.add('$rel: ${line.trim()}');
            }
          }
        }
        for (final pat in defensivePatterns) {
          if (pat.hasMatch(content)) {
            defensiveCopyHits.add('$rel matched ${pat.pattern}');
          }
        }
      }

      // Verify every L10nKey enum member is genuinely used outside l10n_keys/ and resolvers
      final deadL10nKeys = <String>[];
      final activeCodeText = domainAndDataCorpus.toString();
      final l10nKeysDir = Directory('lib/domain/models/l10n_keys');
      if (l10nKeysDir.existsSync()) {
        for (final entity in l10nKeysDir.listSync()) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final enumText = entity.readAsStringSync();
          for (final m in RegExp(r'^\s+([a-z][A-Za-z0-9_]*)\s*[,;]', multiLine: true)
              .allMatches(enumText)) {
            final member = m.group(1)!;
            if (!RegExp('\\.$member\\b').hasMatch(activeCodeText)) {
              deadL10nKeys.add('${entity.path.split('/').last}:$member');
            }
          }
        }
      }
      expect(
        deadL10nKeys,
        isEmpty,
        reason: 'Remove dead L10nKey enum values never emitted by lib/: $deadL10nKeys',
      );

      expect(milestoneFiles, isEmpty,
          reason: 'lib/ must use domain-named files rather than milestone prefixes.');
      expect(archaeologyHits, isEmpty,
          reason: 'lib/ comments/strings must be written in present tense without internal version/phase archaeology.');
      expect(defensiveCopyHits, isEmpty,
          reason: 'User-facing copy must stay calm and present-tense without defensive or historical-removal phrasing.');

      // 7b. ARB key parity & zero unused localization keys
      final enArb = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
          as Map<String, dynamic>;
      final zhArb = jsonDecode(File('lib/l10n/app_zh.arb').readAsStringSync())
          as Map<String, dynamic>;
      final enKeys = enArb.keys.where((k) => !k.startsWith('@')).toSet();
      final zhKeys = zhArb.keys.where((k) => !k.startsWith('@')).toSet();
      expect(zhKeys, equals(enKeys),
          reason: 'app_zh.arb and app_en.arb must declare the exact same key set.');

      final corpusText = dartCorpus.toString();
      final unusedArbKeys = enKeys
          .where((k) => !RegExp('\\b${RegExp.escape(k)}\\b').hasMatch(corpusText))
          .toList()
        ..sort();
      expect(unusedArbKeys, isEmpty,
          reason: 'Remove unused ARB localization keys so l10n stays clean: $unusedArbKeys');
    });

    test(
        'Invariant 8: 100% of SessionAccessPolicy / Sheet UI policy RPCs exist in TrueNAS schemas & manifest (zero typos or deprecated service.{start,stop,restart})',
        () {
      const forbiddenRpcs = {
        'service.start',
        'service.stop',
        'service.restart',
        'update.check_available',
        'auth.login',
      };
      final policyBlockPattern = RegExp(
        r'''(?:evaluateWrite|canWrite|requiredRpcMethods|requiredMethods)\s*[:(][^;{}]*?\]''',
        dotAll: true,
      );
      final literalPattern = RegExp(r'''['"]([a-z][a-z0-9_]*\.[a-z0-9_.]+)['"]''');

      final uiPolicyMethods = <String, List<String>>{};
      final uiDir = Directory('lib/ui');
      for (final entity in uiDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final rel = entity.path.replaceAll('\\', '/');
        final text = entity.readAsStringSync();
        for (final match in policyBlockPattern.allMatches(text)) {
          final line = text.substring(0, match.start).split('\n').length;
          for (final lit in literalPattern.allMatches(match.group(0)!)) {
            final method = lit.group(1)!;
            if (method.startsWith('syncthing.')) continue;
            uiPolicyMethods.putIfAbsent(method, () => <String>[]).add('$rel:$line');
          }
        }
      }

      expect(uiPolicyMethods.length, greaterThanOrEqualTo(100));

      final missingFromSchemas = <String>[];
      final missingFromManifest = <String>[];
      final deprecatedHits = <String>[];
      for (final entry in uiPolicyMethods.entries) {
        final m = entry.key;
        if (!schema25.containsKey(m) && !schema27.containsKey(m)) {
          missingFromSchemas.add('$m -> ${entry.value}');
        }
        if (!manifestByName.containsKey(m)) {
          missingFromManifest.add('$m -> ${entry.value}');
        }
        if (forbiddenRpcs.contains(m)) {
          deprecatedHits.add('$m -> ${entry.value}');
        }
      }

      expect(
        missingFromSchemas,
        isEmpty,
        reason: 'UI policy checks reference non-existent TrueNAS RPCs: $missingFromSchemas',
      );
      expect(
        missingFromManifest,
        isEmpty,
        reason:
            'UI policy checks must match actual RPCs in required_methods.json: $missingFromManifest',
      );
      expect(
        deprecatedHits,
        isEmpty,
        reason:
            'UI policy checks must not reference deprecated RPCs (use service.control, etc.): $deprecatedHits',
      );
    });
  });
}
