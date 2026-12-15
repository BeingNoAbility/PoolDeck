#!/usr/bin/env dart
// Permanent zero-allowlist, zero-ratchet CI Architecture, Security & Design-System
// Guardrail Gate (AG-01 .. AG-10) for PoolDeck v1.6.0+.
//
// Usage:
//   dart run tool/arch_guard/check_architecture.dart

import 'dart:io';

class GuardViolation {
  const GuardViolation({
    required this.ruleId,
    required this.filePath,
    required this.line,
    required this.message,
  });

  final String ruleId;
  final String filePath;
  final int line;
  final String message;

  @override
  String toString() => '[$ruleId] $filePath:$line — $message';
}

/// Strips `//` and `/* ... */` comments while preserving exact line breaks
/// and respecting single/double/triple/raw Dart string literals.
String stripDartCommentsPreservingLines(String src) {
  final out = StringBuffer();
  final n = src.length;
  var i = 0;

  while (i < n) {
    final c = src[i];
    // Raw string literal r'...' / r"..." / r'''...''' / r"""..."""
    if (c == 'r' && i + 1 < n && (src[i + 1] == "'" || src[i + 1] == '"')) {
      final q = src[i + 1];
      final triple = i + 3 < n && src.substring(i + 1, i + 4) == q * 3;
      final delim = triple ? q * 3 : q;
      out.write(src.substring(i, i + 1 + delim.length));
      i += 1 + delim.length;
      while (i < n) {
        if (i + delim.length <= n && src.substring(i, i + delim.length) == delim) {
          out.write(delim);
          i += delim.length;
          break;
        }
        out.write(src[i]);
        i++;
      }
      continue;
    }

    // Normal string literal '...' / "..." / '''...''' / """..."""
    if (c == "'" || c == '"') {
      final q = c;
      final triple = i + 2 < n && src.substring(i, i + 3) == q * 3;
      final delim = triple ? q * 3 : q;
      out.write(delim);
      i += delim.length;
      while (i < n) {
        if (!triple && src[i] == r'\' && i + 1 < n) {
          out.write(src[i]);
          out.write(src[i + 1]);
          i += 2;
          continue;
        }
        if (triple && src[i] == r'\' && i + 1 < n) {
          out.write(src[i]);
          out.write(src[i + 1]);
          i += 2;
          continue;
        }
        if (i + delim.length <= n && src.substring(i, i + delim.length) == delim) {
          out.write(delim);
          i += delim.length;
          break;
        }
        out.write(src[i]);
        i++;
      }
      continue;
    }

    // Line comment
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      i += 2;
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }

    // Block comment
    if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      i += 2;
      while (i < n) {
        if (src[i] == '\n') {
          out.write('\n');
          i++;
          continue;
        }
        if (src[i] == '*' && i + 1 < n && src[i + 1] == '/') {
          i += 2;
          break;
        }
        i++;
      }
      continue;
    }

    out.write(c);
    i++;
  }
  return out.toString();
}

int lineNumberForOffset(String text, int offset) {
  var line = 1;
  for (var i = 0; i < offset && i < text.length; i++) {
    if (text.codeUnitAt(i) == 10) line++;
  }
  return line;
}

List<File> listDartFiles(String dirPath) {
  final dir = Directory(dirPath);
  if (!dir.existsSync()) return const [];
  final files = <File>[];
  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      files.add(entity);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  return files;
}

String normalizePath(String p) => p.replaceAll('\\', '/');

void main() {
  final violations = <GuardViolation>[];

  final libFiles = listDartFiles('lib');
  final testFiles = listDartFiles('test');

  if (libFiles.isEmpty) {
    stderr.writeln('ERROR: Run tool/arch_guard/check_architecture.dart from repo root.');
    exit(2);
  }

  final uiServiceImportRegex = RegExp(
    r'''^\s*import\s+['"]package:pooldeck/data/(?:services|adapters)/''',
    multiLine: true,
  );
  final processRunSyncRegex = RegExp(r'\bProcess\.runSync\b');
  final naiveHostSplitRegex = RegExp(
    r'''(?:host|endpoint|address|authority|uri|ip|server|target|rawHost|rawAddr|lanHost|remoteHost)[A-Za-z0-9_.\(\)]*\.split\(\s*['"]:['"]\s*\)\.first\b''',
    caseSensitive: false,
  );
  final fontSizeRegex = RegExp(r'\bfontSize\s*:\s*([0-9]+(?:\.[0-9]+)?)');
  final transformScaleSwitchRegex = RegExp(
    r'Transform\.scale\s*\([\s\S]{0,220}?\bSwitch(?:\.adaptive)?\s*\(',
  );
  final rawColorsHueRegex = RegExp(
    r'\bColors\.(?:blue|red|green|orange|amber|teal|purple|indigo|grey|pink|cyan|yellow|lime|brown|deepOrange|deepPurple|lightBlue|lightGreen|blueGrey)\b',
  );
  final borderRadius18Regex = RegExp(r'BorderRadius\.circular\(\s*18(?:\.0)?\s*\)');
  final emptyCatchRegex = RegExp(r'\bcatch\s*\([^)]*\)\s*\{\s*\}');
  final isZhTernaryRegex = RegExp(r'\b(?:isZh|isChinese)\s*\?');
  final cjkRegex = RegExp(r'[\u4e00-\u9fff]');
  final vaultPrefMethodRegex = RegExp(
    r'\b(?:SecureVaultService|KeychainSecureVaultService|InMemorySecureVaultService|vaultService|vault)\b[^\n;]{0,60}\b(?:getPreference|setPreference|deletePreference)\b|\b(?:Future<[^>]+>\s+)?(?:getPreference|setPreference|deletePreference)\s*\(',
  );

  for (final file in libFiles) {
    final path = normalizePath(file.path);
    final raw = file.readAsStringSync();
    final rawLines = raw.split('\n');
    // Trim single trailing empty element from POSIX newline at EOF
    final loc = raw.endsWith('\n') ? rawLines.length - 1 : rawLines.length;
    final code = stripDartCommentsPreservingLines(raw);
    final codeLines = code.split('\n');

    final isGeneratedL10n = path.startsWith('lib/l10n/generated/');
    final isL10nDir = path.startsWith('lib/l10n/');
    final isDemoDir = path.startsWith('lib/data/services/demo/');
    final isUiDir = path.startsWith('lib/ui/');
    final isViewModelDir = path.startsWith('lib/ui/shared_view_models/');
    final isThemeOrQr =
        path == 'lib/ui/core/theme/app_theme.dart' ||
        path == 'lib/ui/core/widgets/qr_code_widget.dart';
    final isCriticalCatchDir =
        path.startsWith('lib/data/services/os_bridge/') ||
        path.startsWith('lib/data/services/transport/') ||
        path.startsWith('lib/domain/guardrails/');

    // AG-01: Single hand-written file hard ceiling <= 800 LOC (zero allowlist)
    if (!isGeneratedL10n && loc > 800) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-01',
          filePath: path,
          line: loc,
          message: 'File has $loc LOC (hard limit is 800 LOC; split semantically).',
        ),
      );
    }

    // AG-02: Zero lib/ui/** (excl. shared_view_models) -> data/services or data/adapters imports
    if (isUiDir && !isViewModelDir) {
      for (final m in uiServiceImportRegex.allMatches(code)) {
        violations.add(
          GuardViolation(
            ruleId: 'AG-02',
            filePath: path,
            line: lineNumberForOffset(code, m.start),
            message:
                'UI layer must not import data/services or data/adapters directly; route through Domain models or ViewModel facade.',
          ),
        );
      }
    }

    // AG-03: Zero synchronous Process.runSync anywhere in lib/
    for (final m in processRunSyncRegex.allMatches(code)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-03',
          filePath: path,
          line: lineNumberForOffset(code, m.start),
          message: 'Process.runSync blocks the UI isolate; use async Process.run.',
        ),
      );
    }

    // AG-04: Zero naive `.split(':').first` host extraction (breaks IPv6)
    for (final m in naiveHostSplitRegex.allMatches(code)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-04',
          filePath: path,
          line: lineNumberForOffset(code, m.start),
          message:
              'Naive `.split(\':\').first` breaks IPv6 literals; use EndpointAddress.extractHost.',
        ),
      );
    }

    // AG-05: No fontSize < 11.0 and no Transform.scale(...Switch) in lib/ui/
    if (isUiDir) {
      for (final m in fontSizeRegex.allMatches(code)) {
        final sz = double.tryParse(m.group(1) ?? '');
        if (sz != null && sz < 11.0) {
          violations.add(
            GuardViolation(
              ruleId: 'AG-05',
              filePath: path,
              line: lineNumberForOffset(code, m.start),
              message: 'fontSize: $sz is below the 11.0dp accessibility floor.',
            ),
          );
        }
      }
      for (final m in transformScaleSwitchRegex.allMatches(code)) {
        violations.add(
          GuardViolation(
            ruleId: 'AG-05',
            filePath: path,
            line: lineNumberForOffset(code, m.start),
            message:
                'Transform.scale around Switch breaks touch targets and visual rhythm; use native Switch sizing.',
          ),
        );
      }
    }

    // AG-06: Zero raw Colors.<hue> and zero BorderRadius.circular(18) in lib/ui/
    if (isUiDir && !isThemeOrQr) {
      for (final m in rawColorsHueRegex.allMatches(code)) {
        violations.add(
          GuardViolation(
            ruleId: 'AG-06',
            filePath: path,
            line: lineNumberForOffset(code, m.start),
            message:
                'Raw ${m.group(0)} bypasses PoolDeckSemanticColors / Theme.colorScheme.',
          ),
        );
      }
      for (final m in borderRadius18Regex.allMatches(code)) {
        violations.add(
          GuardViolation(
            ruleId: 'AG-06',
            filePath: path,
            line: lineNumberForOffset(code, m.start),
            message:
                'BorderRadius.circular(18) is banned; use PoolDeckRadius.card (16) or .dialog (20).',
          ),
        );
      }
    }

    // AG-07: Zero silent empty catch (_) {} in os_bridge, transport, guardrails
    if (isCriticalCatchDir) {
      for (final m in emptyCatchRegex.allMatches(code)) {
        violations.add(
          GuardViolation(
            ruleId: 'AG-07',
            filePath: path,
            line: lineNumberForOffset(code, m.start),
            message:
                'Silent empty `catch (_) {}` is forbidden in security/transport/guardrail modules.',
          ),
        );
      }
    }

    // AG-08: Domain shell command templates with lsblk must pass -p and never use smartctl ... || true
    if (path.startsWith('lib/domain/') && code.contains('lsblk')) {
      for (var i = 0; i < codeLines.length; i++) {
        final lineText = codeLines[i];
        final lsblkFlagMatch = RegExp(r'lsblk\s+-([A-Za-z]+)').firstMatch(lineText);
        if (lsblkFlagMatch != null && !lsblkFlagMatch.group(1)!.contains('p')) {
          violations.add(
            GuardViolation(
              ruleId: 'AG-08',
              filePath: path,
              line: i + 1,
              message: 'lsblk command template must include `-p` (full /dev/... path).',
            ),
          );
        }
        if (lineText.contains('smartctl') && lineText.contains('|| true')) {
          violations.add(
            GuardViolation(
              ruleId: 'AG-08',
              filePath: path,
              line: i + 1,
              message: 'smartctl command must not suppress exit codes with `|| true`.',
            ),
          );
        }
      }
    }

    // AG-09: Zero hardcoded `isZh ?` / `isChinese ?` and zero CJK code literals outside l10n & demo fixtures
    if (!isL10nDir && !isDemoDir) {
      for (var i = 0; i < codeLines.length; i++) {
        final lineText = codeLines[i];
        if (isZhTernaryRegex.hasMatch(lineText)) {
          violations.add(
            GuardViolation(
              ruleId: 'AG-09',
              filePath: path,
              line: i + 1,
              message:
                  'Hardcoded `isZh ?` / `isChinese ?` ternary is forbidden; use AppLocalizations / LocalizedMessage.',
            ),
          );
        }
        if (cjkRegex.hasMatch(lineText)) {
          violations.add(
            GuardViolation(
              ruleId: 'AG-09',
              filePath: path,
              line: i + 1,
              message:
                  'Raw CJK string literal outside lib/l10n/ is forbidden; move copy to app_en.arb + app_zh.arb.',
            ),
          );
        }
      }
    }

    // AG-10: Zero SecureVaultService preference APIs (cold vault vs hot prefs separation)
    for (final m in vaultPrefMethodRegex.allMatches(code)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-10',
          filePath: path,
          line: lineNumberForOffset(code, m.start),
          message:
              'SecureVaultService must not store UI preferences; use UiPreferencesStore.',
        ),
      );
    }
  }

  // AG-10 also scans test/ to ensure no stale preference methods on SecureVaultService remain
  for (final file in testFiles) {
    final path = normalizePath(file.path);
    final code = stripDartCommentsPreservingLines(file.readAsStringSync());
    final testVaultPrefRegex = RegExp(
      r'\b(?:SecureVaultService|KeychainSecureVaultService|InMemorySecureVaultService|vaultService|vault)\b[^\n;]{0,60}\b(?:getPreference|setPreference|deletePreference)\b',
    );
    for (final m in testVaultPrefRegex.allMatches(code)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-10',
          filePath: path,
          line: lineNumberForOffset(code, m.start),
          message:
              'Tests must not reference removed SecureVaultService preference APIs; use UiPreferencesStore.',
        ),
      );
    }
  }

  final checkedCount = libFiles.where((f) => !normalizePath(f.path).startsWith('lib/l10n/generated/')).length;
  if (violations.isEmpty) {
    stdout.writeln(
      'PASS: PoolDeck Architecture Guardrail Gate (AG-01..AG-10) — '
      '$checkedCount hand-written lib/*.dart files + ${testFiles.length} test files verified, 0 violations, 0 allowlists.',
    );
    exit(0);
  }

  stderr.writeln(
    'FAIL: PoolDeck Architecture Guardrail Gate found ${violations.length} violation(s):',
  );
  for (final v in violations) {
    stderr.writeln('  $v');
  }
  exit(1);
}
