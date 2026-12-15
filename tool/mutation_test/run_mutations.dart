import 'dart:async';
import 'dart:io';

/// Zero-dependency sandboxed source-level mutation testing runner for PoolDeck's
/// 12 highest-stakes security & domain safety modules (53 curated mutants).
///
/// Never mutates the live workspace: stages an isolated temporary sandbox
/// reusing `.dart_tool/package_config.json` (zero `pub get` overhead) and runs
/// targeted fast unit tests against each semantic mutant to verify that our
/// test assertions genuinely kill every defect rather than producing false greens.
///
/// Usage:
///   dart run tool/mutation_test/run_mutations.dart
///   dart run tool/mutation_test/run_mutations.dart --jobs 4
///   dart run tool/mutation_test/run_mutations.dart --filter TOFU
class _Mutant {
  const _Mutant({
    required this.id,
    required this.module,
    required this.filePath,
    required this.description,
    required this.target,
    required this.replacement,
    required this.testFiles,
  });

  final String id;
  final String module;
  final String filePath;
  final String description;
  final String target;
  final String replacement;
  final List<String> testFiles;
}

const List<_Mutant> _curatedMutants = [
  // 1. DatasetWritePolicy (6 mutants)
  _Mutant(
    id: 'DWP-01',
    module: 'DatasetWritePolicy',
    filePath: 'lib/domain/guardrails/dataset_write_policy.dart',
    description: 'Bypass HostPathSecurityPolicy.isSafeMntPath delegation',
    target: 'if (!HostPathSecurityPolicy.isSafeMntPath(trimmed)) return false;',
    replacement: 'if (trimmed.isEmpty) return false;',
    testFiles: ['test/domain/guardrails/dataset_write_policy_test.dart'],
  ),
  _Mutant(
    id: 'DWP-02',
    module: 'DatasetWritePolicy',
    filePath: 'lib/domain/guardrails/host_path_security_policy.dart',
    description: 'Bypass /mnt/ prefix requirement in HostPathSecurityPolicy.isSafeMntPath',
    target: "if (!norm.startsWith('/mnt/')) return false;",
    replacement: 'if (norm.isEmpty) return false;',
    testFiles: ['test/domain/guardrails/dataset_write_policy_test.dart'],
  ),
  _Mutant(
    id: 'DWP-03',
    module: 'DatasetWritePolicy',
    filePath: 'lib/domain/guardrails/dataset_write_policy.dart',
    description: 'Remove trailing slash in sibling-prefix boundary check',
    target: r"return t == b || t.startsWith('$b/');",
    replacement: 'return t == b || t.startsWith(b);',
    testFiles: ['test/domain/guardrails/dataset_write_policy_test.dart'],
  ),
  _Mutant(
    id: 'DWP-04',
    module: 'DatasetWritePolicy',
    filePath: 'lib/domain/guardrails/dataset_write_policy.dart',
    description: 'Allow protected dataset in canAutoGrantAcl',
    target: 'bool get canAutoGrantAcl => isValidMntPath && !isProtected;',
    replacement: 'bool get canAutoGrantAcl => isValidMntPath;',
    testFiles: ['test/domain/guardrails/dataset_write_policy_test.dart'],
  ),
  _Mutant(
    id: 'DWP-05',
    module: 'DatasetWritePolicy',
    filePath: 'lib/domain/guardrails/dataset_write_policy.dart',
    description: 'Allow system internal datasets in writableSpaces',
    target:
        '              !d.guardrail.isReadOnly &&\n              !isSystemInternalDatasetName(d.dataset.name) &&',
    replacement: '              !d.guardrail.isReadOnly &&\n              true &&',
    testFiles: ['test/domain/guardrails/dataset_write_policy_test.dart'],
  ),
  _Mutant(
    id: 'DWP-06',
    module: 'DatasetWritePolicy',
    filePath: 'lib/domain/guardrails/dataset_write_policy.dart',
    description: 'Bypass protected-dataset throw in assertAclPathsAllowed',
    target: 'if (res.isProtected) {',
    replacement: 'if (false && res.isProtected) {',
    testFiles: ['test/domain/guardrails/dataset_write_policy_test.dart'],
  ),

  // 2. TofuCertVerifier (5 mutants)
  _Mutant(
    id: 'TOFU-01',
    module: 'TofuCertVerifier',
    filePath: 'lib/data/services/transport/tofu_cert_verifier.dart',
    description: 'Blindly accept untrusted certificates in verifyCallback',
    target: '    return false;\n  }\n}',
    replacement: '    return true;\n  }\n}',
    testFiles: ['test/security/v1_4_1_network_and_session_chaos_test.dart'],
  ),
  _Mutant(
    id: 'TOFU-02',
    module: 'TofuCertVerifier',
    filePath: 'lib/data/services/transport/tofu_cert_verifier.dart',
    description: 'Disable strict pinned SecurityContext(withTrustedRoots: false)',
    target: 'HttpClient(context: SecurityContext(withTrustedRoots: false))',
    replacement: 'HttpClient(context: SecurityContext(withTrustedRoots: true))',
    testFiles: ['test/security/static_security_and_manifest_gate_test.dart'],
  ),
  _Mutant(
    id: 'TOFU-03',
    module: 'TofuCertVerifier',
    filePath: 'lib/data/services/transport/tofu_cert_verifier.dart',
    description: 'Skip pinned fingerprint equality comparison',
    target: 'normalizeFingerprint(pinnedFingerprint) == actual) {',
    replacement: 'actual.isNotEmpty) {',
    testFiles: ['test/security/v1_4_1_network_and_session_chaos_test.dart'],
  ),
  _Mutant(
    id: 'TOFU-04',
    module: 'TofuCertVerifier',
    filePath: 'lib/data/services/transport/tofu_cert_verifier.dart',
    description: 'Swap default HTTPS/HTTP ports in serverKeyFor',
    target: "(uri.scheme == 'wss' || uri.scheme == 'https') ? 443 : 80",
    replacement: "(uri.scheme == 'wss' || uri.scheme == 'https') ? 80 : 443",
    testFiles: ['test/security/static_security_and_manifest_gate_test.dart'],
  ),
  _Mutant(
    id: 'TOFU-05',
    module: 'TofuCertVerifier',
    filePath: 'lib/data/services/transport/tofu_cert_verifier.dart',
    description: 'Drop case normalization in normalizeFingerprint',
    target: 'value.trim().toUpperCase();',
    replacement: 'value.trim();',
    testFiles: ['test/security/static_security_and_manifest_gate_test.dart'],
  ),

  // 3. GuardrailEvaluator (6 mutants)
  _Mutant(
    id: 'GE-01',
    module: 'GuardrailEvaluator',
    filePath: 'lib/domain/guardrails/guardrail_evaluator.dart',
    description: 'Skip SPECIAL vdev Read-Only protection',
    target: 'if (pool.specialVdevs.isNotEmpty) {',
    replacement: 'if (false) {',
    testFiles: ['test/domain/guardrails/guardrail_evaluator_test.dart'],
  ),
  _Mutant(
    id: 'GE-02',
    module: 'GuardrailEvaluator',
    filePath: 'lib/domain/guardrails/guardrail_evaluator.dart',
    description: 'Skip DEDUP vdev Read-Only protection',
    target: 'if (pool.dedupVdevs.isNotEmpty) {',
    replacement: 'if (false) {',
    testFiles: ['test/domain/guardrails/guardrail_evaluator_test.dart'],
  ),
  _Mutant(
    id: 'GE-03',
    module: 'GuardrailEvaluator',
    filePath: 'lib/domain/guardrails/guardrail_evaluator.dart',
    description: 'Ignore explicit DENY ACE in dataset ACL',
    target: "if (entry.type == 'DENY') {",
    replacement: 'if (false) {',
    testFiles: ['test/domain/guardrails/guardrail_evaluator_test.dart'],
  ),
  _Mutant(
    id: 'GE-04',
    module: 'GuardrailEvaluator',
    filePath: 'lib/domain/guardrails/guardrail_evaluator.dart',
    description: 'Ignore encrypted locked dataset protection',
    target: 'if (dataset.locked) {',
    replacement: 'if (false) {',
    testFiles: ['test/domain/guardrails/guardrail_evaluator_test.dart'],
  ),
  _Mutant(
    id: 'GE-05',
    module: 'GuardrailEvaluator',
    filePath: 'lib/domain/guardrails/guardrail_evaluator.dart',
    description: 'Ignore POSIX ACL dataset protection',
    target: 'if (isPosixDataset) {',
    replacement: 'if (false) {',
    testFiles: ['test/domain/guardrails/guardrail_evaluator_test.dart'],
  ),
  _Mutant(
    id: 'GE-06',
    module: 'GuardrailEvaluator',
    filePath: 'lib/domain/guardrails/guardrail_evaluator.dart',
    description: 'Disable Directory Service UID >= 100000 protection',
    target: 'if (entry.id != null && entry.id! >= 100000) {',
    replacement: 'if (entry.id != null && entry.id! >= 999999999) {',
    testFiles: ['test/domain/guardrails/guardrail_evaluator_test.dart'],
  ),

  // 4. DiskNativeHealthEvaluator (5 mutants)
  _Mutant(
    id: 'DNH-01',
    module: 'DiskNativeHealthEvaluator',
    filePath: 'lib/domain/use_cases/disk_native_health_evaluator.dart',
    description: 'Weaken strict device word-boundary regex (sda matches sdaa)',
    target: r"'(^|[^a-zA-Z0-9_])${RegExp.escape(cleanDev)}([^a-zA-Z0-9_]|\$)'",
    replacement: 'RegExp.escape(cleanDev)',
    testFiles: ['test/domain/use_cases/v1_3_0_dialect_and_native_health_test.dart'],
  ),
  _Mutant(
    id: 'DNH-02',
    module: 'DiskNativeHealthEvaluator',
    filePath: 'lib/domain/use_cases/disk_native_health_evaluator.dart',
    description: 'Include already-dismissed TrueNAS alerts in drive correlation',
    target: 'if (alert.dismissed) continue;',
    replacement: 'if (false) continue;',
    testFiles: ['test/domain/use_cases/v1_3_0_dialect_and_native_health_test.dart'],
  ),
  _Mutant(
    id: 'DNH-03',
    module: 'DiskNativeHealthEvaluator',
    filePath: 'lib/domain/use_cases/disk_native_health_evaluator.dart',
    description: 'Disable critical overheat threshold escalation',
    target: 'final isThermalCritical = temp != null && temp >= thresholds.criticalC;',
    replacement: 'final isThermalCritical = temp != null && temp >= thresholds.criticalC + 50;',
    testFiles: ['test/domain/use_cases/v1_3_0_dialect_and_native_health_test.dart'],
  ),
  _Mutant(
    id: 'DNH-04',
    module: 'DiskNativeHealthEvaluator',
    filePath: 'lib/domain/use_cases/disk_native_health_evaluator.dart',
    description: 'Ignore ZFS read/write/checksum error escalation',
    target: '} else if (totalErrs > 0 ||',
    replacement: '} else if (totalErrs > 999999 ||',
    testFiles: ['test/domain/use_cases/v1_3_0_dialect_and_native_health_test.dart'],
  ),
  _Mutant(
    id: 'DNH-05',
    module: 'DiskNativeHealthEvaluator',
    filePath: 'lib/domain/use_cases/disk_native_health_evaluator.dart',
    description: 'Ignore Layer-2 Scrutiny SMART failure escalation',
    target: '(scrutinySummary?.isSmartFailed ?? false);',
    replacement: 'false;',
    testFiles: ['test/domain/use_cases/v1_4_0_scrutiny_and_v27_models_test.dart'],
  ),

  // 5. LocalFileConfigVaultService (6 mutants)
  _Mutant(
    id: 'CV-01',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Allow silent plaintext fallback when expectEncrypted is true',
    target: '      if (expectEncrypted) {\n        throw StateError(',
    replacement: '      if (false) {\n        throw StateError(',
    testFiles: ['test/security/static_security_and_manifest_gate_test.dart'],
  ),
  _Mutant(
    id: 'CV-02',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Strip serverId|backupId AAD binding from AES-256-GCM decrypt',
    target: r"      aad: utf8.encode('$serverId|$backupId')," '\n    );\n  }',
    replacement: '      aad: const [],\n    );\n  }',
    testFiles: ['test/security/static_security_and_manifest_gate_test.dart'],
  ),
  _Mutant(
    id: 'CV-03',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Allow encrypting secret backups with volatile ephemeral key',
    target: "    if (isVolatileKeyProvider?.call() == true) {\n      throw StateError(\n        'OS Keychain is unavailable",
    replacement: "    if (false) {\n      throw StateError(\n        'OS Keychain is unavailable",
    testFiles: ['test/security/static_security_and_manifest_gate_test.dart'],
  ),
  _Mutant(
    id: 'CV-04',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Skip backups.json HMAC-SHA256 verification',
    target: 'if (!_constantTimeHexEquals(storedHmac, expectedHmac)) {',
    replacement: 'if (false) {',
    testFiles: ['test/security/v1_2_1_ga_hardening_adversarial_test.dart'],
  ),
  _Mutant(
    id: 'CV-05',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Skip SHA-256 integrity verification before restore read',
    target: 'if (!_constantTimeHexEquals(actualSha, record.sha256Hex.trim())) {',
    replacement: 'if (false) {',
    testFiles: ['test/security/v1_2_1_ga_hardening_adversarial_test.dart'],
  ),
  _Mutant(
    id: 'CV-06',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Allow missing HMAC field in backups.json envelope',
    target: 'if (storedHmac.isEmpty) {',
    replacement: 'if (false) {',
    testFiles: ['test/security/v1_2_1_ga_hardening_adversarial_test.dart'],
  ),

  // 6. SecureVaultService — Fail-Closed Keychain Semantics (4 mutants)
  _Mutant(
    id: 'SV-01',
    module: 'SecureVaultService',
    filePath: 'lib/data/services/os_bridge/secure_vault_service.dart',
    description: 'Fail-Open biometrics on OS Keychain VaultUnavailable',
    target: '      VaultUnavailable<bool>() => await canCheckBiometrics(),',
    replacement: '      VaultUnavailable<bool>() => false,',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'SV-02',
    module: 'SecureVaultService',
    filePath: 'lib/data/services/os_bridge/secure_vault_service.dart',
    description: 'Overwrite saved profiles after transient keychain read error',
    target:
        "      throw VaultUnavailableException(\n        'OS Keychain is temporarily unavailable; refusing to overwrite persisted server profiles.',\n        cause: existingRes.error,\n      );",
    replacement:
        "      if (false) throw VaultUnavailableException(\n        'OS Keychain is temporarily unavailable; refusing to overwrite persisted server profiles.',\n        cause: existingRes.error,\n      );",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'SV-03',
    module: 'SecureVaultService',
    filePath: 'lib/data/services/os_bridge/secure_vault_service.dart',
    description: 'Regenerate AES master key after transient keychain read error',
    target:
        "        throw VaultUnavailableException(\n          'OS Keychain read failed; refusing to regenerate Config Vault master key.',",
    replacement:
        "        if (false) throw VaultUnavailableException(\n          'OS Keychain read failed; refusing to regenerate Config Vault master key.',",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'SV-04',
    module: 'SecureVaultService',
    filePath: 'lib/data/services/os_bridge/secure_vault_service.dart',
    description: 'Allow password persistence while using volatile fallback',
    target:
        "    if (_usingVolatileFallback) {\n      throw StateError(\n        'OS Keychain is unavailable; refusing to persist password without hardware keychain.',",
    replacement:
        "    if (false) {\n      throw StateError(\n        'OS Keychain is unavailable; refusing to persist password without hardware keychain.',",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),

  // 7. HostPathSecurityPolicy — Canonical POSIX Path & Container Security (5 mutants)
  _Mutant(
    id: 'HPS-01',
    module: 'HostPathSecurityPolicy',
    filePath: 'lib/domain/guardrails/host_path_security_policy.dart',
    description: 'Disable parent traversal rejection in isSafeMntPath',
    target: "if (rawSegments.contains('..')) return false;",
    replacement: 'if (false) return false;',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'HPS-02',
    module: 'HostPathSecurityPolicy',
    filePath: 'lib/domain/guardrails/host_path_security_policy.dart',
    description: 'Allow raw /dev host bind mount in isDangerousHostDevicePath',
    target: "if (norm == '/dev') return true;",
    replacement: "if (norm == '/dev') return false;",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'HPS-03',
    module: 'HostPathSecurityPolicy',
    filePath: 'lib/domain/guardrails/host_path_security_policy.dart',
    description: 'Remove /etc from blocked sensitive host roots',
    target: "      '/etc',\n      '/boot',",
    replacement: "      '/boot',",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'HPS-04',
    module: 'HostPathSecurityPolicy',
    filePath: 'lib/domain/guardrails/host_path_security_policy.dart',
    description: 'Remove /proc from blocked sensitive host roots',
    target: "      '/proc',\n      '/sys',",
    replacement: "      '/sys',",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'HPS-05',
    module: 'HostPathSecurityPolicy',
    filePath: 'lib/domain/guardrails/host_path_security_policy.dart',
    description: 'Stop resolving .. segments in normalizePosixPath',
    target: "      if (part == '..') {",
    replacement: "      if (part == '__never__') {",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),

  // 8. SmartTestScheduleUseCase — Full /dev Paths & Real Exit Codes (4 mutants)
  _Mutant(
    id: 'SMT-01',
    module: 'SmartTestScheduleUseCase',
    filePath: 'lib/domain/use_cases/smart_test_schedule_use_case.dart',
    description: 'Drop -p flag from selected-serial lsblk command',
    target: "d=\\\$(lsblk -dnPpo NAME,SERIAL |",
    replacement: "d=\\\$(lsblk -dnPo NAME,SERIAL |",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'SMT-02',
    module: 'SmartTestScheduleUseCase',
    filePath: 'lib/domain/use_cases/smart_test_schedule_use_case.dart',
    description: 'Drop -p flag from all-disks lsblk command',
    target: "for d in \\\$(lsblk -dnPpo NAME,TYPE,TRAN |",
    replacement: "for d in \\\$(lsblk -dnPo NAME,TYPE,TRAN |",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'SMT-03',
    module: 'SmartTestScheduleUseCase',
    filePath: 'lib/domain/use_cases/smart_test_schedule_use_case.dart',
    description: 'Re-introduce || true hiding smartctl failure exit code',
    target:
        r'''      return 'rc=0; for s in $serialList; do '
          'd=\$(lsblk -dnPpo NAME,SERIAL | awk -v s="\$s" '
          '\'index(\$0,"SERIAL=\\"" s "\\"") '
          '{if (match(\$0,/NAME="[^"]+"/)) {print substr(\$0,RSTART+6,RLENGTH-7); exit}}\'); '
          'if [ -n "\$d" ] && [ -b "\$d" ]; then smartctl -t $cliMode "\$d" || rc=1; fi; done; exit \$rc';''',
    replacement:
        r'''      return 'rc=0; for s in $serialList; do '
          'd=\$(lsblk -dnPpo NAME,SERIAL | awk -v s="\$s" '
          '\'index(\$0,"SERIAL=\\"" s "\\"") '
          '{if (match(\$0,/NAME="[^"]+"/)) {print substr(\$0,RSTART+6,RLENGTH-7); exit}}\'); '
          'if [ -n "\$d" ] && [ -b "\$d" ]; then smartctl -t $cliMode "\$d" || true; fi; done; exit \$rc';''',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'SMT-04',
    module: 'SmartTestScheduleUseCase',
    filePath: 'lib/domain/use_cases/smart_test_schedule_use_case.dart',
    description: 'Disable unsafe drive serial shell-injection rejection',
    target: '        if (!isValidSerial(s)) {',
    replacement: '        if (false) {',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),

  // 9. ScrutinyViewModel — Strict Serial Matching, Single-Flight & Backoff (3 mutants)
  _Mutant(
    id: 'SCR-01',
    module: 'ScrutinyViewModel',
    filePath: 'lib/ui/shared_view_models/scrutiny_view_model.dart',
    description: 'Fall back to /dev/sdX name when serial misses in matchSummaryForDisk',
    target: '    if (sn.isNotEmpty) {\n      return _bySerial[sn];\n    }',
    replacement:
        '    if (sn.isNotEmpty && _bySerial.containsKey(sn)) {\n      return _bySerial[sn];\n    }',
    testFiles: ['test/domain/use_cases/v1_6_0_health_aggregator_and_scrutiny_test.dart'],
  ),
  _Mutant(
    id: 'SCR-02',
    module: 'ScrutinyViewModel',
    filePath: 'lib/ui/shared_view_models/scrutiny_view_model.dart',
    description: 'Disable single-flight deduplication in refreshSummary',
    target: '    if (inflight != null && !invalidateDetails) {\n      return inflight;\n    }',
    replacement: '    if (false) {\n      return inflight!;\n    }',
    testFiles: ['test/domain/use_cases/v1_6_0_health_aggregator_and_scrutiny_test.dart'],
  ),
  _Mutant(
    id: 'SCR-03',
    module: 'ScrutinyViewModel',
    filePath: 'lib/ui/shared_view_models/scrutiny_view_model.dart',
    description: 'Disable offline exponential backoff cooldown in _shouldSkipOfflineRetry',
    target:
        '  bool _shouldSkipOfflineRetry({required bool force}) =>\n      !force && !_reachable && _isWithinOfflineCooldown;',
    replacement:
        '  bool _shouldSkipOfflineRetry({required bool force}) => false;',
    testFiles: ['test/domain/use_cases/v1_6_0_health_aggregator_and_scrutiny_test.dart'],
  ),

  // 10. ExternalAppStoreService — Streaming ZIP Bomb & SSRF Defense (4 mutants)
  _Mutant(
    id: 'EXT-01',
    module: 'ExternalAppStoreService',
    filePath: 'lib/data/services/apps/external_app_store_service.dart',
    description: 'Relax streaming _BoundedOutputStream entry cap against forged ZIP bombs',
    target: '      final bounded = _BoundedOutputStream(\n        maxBytes: effectiveEntryCap,',
    replacement: '      final bounded = _BoundedOutputStream(\n        maxBytes: 1024 * 1024 * 1024,',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'EXT-02',
    module: 'ExternalAppStoreService',
    filePath: 'lib/data/services/apps/external_app_store_service.dart',
    description: 'Allow plaintext HTTP store URLs in isAllowedStoreUri',
    target: "    if (uri.scheme != 'https') return false;",
    replacement: "    if (uri.scheme != 'https' && uri.scheme != 'http') return false;",
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'EXT-03',
    module: 'ExternalAppStoreService',
    filePath: 'lib/data/services/apps/external_app_store_service.dart',
    description: 'Allow RFC1918 192.168.x.x SSRF target in _isPrivateOrLoopbackHost',
    target: '        if (b[0] == 192 && b[1] == 168) return true;',
    replacement: '        if (false) return true;',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'EXT-04',
    module: 'ExternalAppStoreService',
    filePath: 'lib/data/services/apps/external_app_store_service.dart',
    description: 'Allow private/loopback redirect targets in isAllowedStoreUri',
    target: '    if (isRedirectTarget && _isPrivateOrLoopbackHost(host)) {\n      return false;\n    }',
    replacement: '    if (false) {\n      return false;\n    }',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),

  // 11. TrueNasAdapterV25 — Fail-Closed Unused Disk Semantics (2 mutants)
  _Mutant(
    id: 'ADP-01',
    module: 'TrueNasAdapterV25',
    filePath: 'lib/data/adapters/truenas_adapter_v25_storage.dart',
    description: 'Fail-Open isUnused=true when disk.details fails',
    target:
        '        isUnused: hasAuthoritativeUnusedList\n            ? (unusedNames.contains(disk.name) || hasExported)\n            : false,',
    replacement:
        '        isUnused: hasAuthoritativeUnusedList\n            ? (unusedNames.contains(disk.name) || hasExported)\n            : true,',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'ADP-02',
    module: 'TrueNasAdapterV25',
    filePath: 'lib/data/adapters/truenas_adapter_v25_storage.dart',
    description: 'Drop exported_zpool detection from unused disk resolution',
    target: '            ? (unusedNames.contains(disk.name) || hasExported)',
    replacement: '            ? unusedNames.contains(disk.name)',
    testFiles: ['test/data/adapters/truenas_adapter_test.dart'],
  ),

  // 12. SystemHealthAggregator — Unified Posture & Orthogonal Semantics (3 mutants)
  _Mutant(
    id: 'SHA-01',
    module: 'SystemHealthAggregator',
    filePath: 'lib/domain/use_cases/system_health_aggregator.dart',
    description: 'Fail to escalate overallHealth to critical on Scrutiny/SMART critical drive',
    target: '    if (criticalCount > 0 || missingCritical > 0) {\n      overall = OverallHealthLevel.critical;',
    replacement: '    if (missingCritical > 0) {\n      overall = OverallHealthLevel.critical;',
    testFiles: ['test/domain/use_cases/v1_6_0_health_aggregator_and_scrutiny_test.dart'],
  ),
  _Mutant(
    id: 'SHA-02',
    module: 'SystemHealthAggregator',
    filePath: 'lib/domain/use_cases/system_health_aggregator.dart',
    description: 'Fail to escalate overallHealth to attention on warning drive',
    target: '    } else if (attentionCount > 0 && overall == OverallHealthLevel.healthy) {\n      overall = OverallHealthLevel.attention;',
    replacement: '    } else if (false) {\n      overall = OverallHealthLevel.attention;',
    testFiles: ['test/domain/use_cases/v1_6_0_health_aggregator_and_scrutiny_test.dart'],
  ),
  _Mutant(
    id: 'SHA-03',
    module: 'SystemHealthAggregator',
    filePath: 'lib/domain/use_cases/system_health_aggregator.dart',
    description: 'Disable NVMe partition suffix stripping (nvme3n1p1 -> nvme3n1)',
    target: '    if (nvmeMatch != null) return nvmeMatch.group(1)!;',
    replacement: '    if (nvmeMatch != null) return trimmed;',
    testFiles: ['test/domain/use_cases/v1_6_0_health_aggregator_and_scrutiny_test.dart'],
  ),
];

void _copyDirSync(Directory src, Directory dst, {Set<String> skipNames = const {}}) {
  dst.createSync(recursive: true);
  for (final entity in src.listSync(followLinks: false)) {
    final name = entity.path.split(Platform.pathSeparator).last;
    if (skipNames.contains(name)) continue;
    final targetPath = '${dst.path}${Platform.pathSeparator}$name';
    if (entity is File) {
      entity.copySync(targetPath);
    } else if (entity is Directory) {
      _copyDirSync(entity, Directory(targetPath), skipNames: skipNames);
    }
  }
}

Directory _stageSandbox(Directory repoRoot, int workerIndex) {
  final sandbox = Directory.systemTemp.createTempSync(
    'pooldeck_mut_w${workerIndex}_',
  );
  for (final fileName in const [
    'pubspec.yaml',
    'pubspec.lock',
    'analysis_options.yaml',
    'l10n.yaml',
  ]) {
    final src = File('${repoRoot.path}${Platform.pathSeparator}$fileName');
    if (src.existsSync()) {
      src.copySync('${sandbox.path}${Platform.pathSeparator}$fileName');
    }
  }
  final dartToolSrc = Directory('${repoRoot.path}${Platform.pathSeparator}.dart_tool');
  final dartToolDst = Directory('${sandbox.path}${Platform.pathSeparator}.dart_tool')
    ..createSync(recursive: true);
  if (!File('${dartToolSrc.path}${Platform.pathSeparator}package_config.json').existsSync()) {
    throw StateError(
      'Missing .dart_tool/package_config.json — run `flutter pub get` first.',
    );
  }
  for (final entity in dartToolSrc.listSync(followLinks: false)) {
    if (entity is File) {
      final name = entity.path.split(Platform.pathSeparator).last;
      entity.copySync('${dartToolDst.path}${Platform.pathSeparator}$name');
    }
  }

  // Copy only lib/, test/ (skipping goldens), tool/api_contract_test, and android/ios manifests needed by static gate
  _copyDirSync(
    Directory('${repoRoot.path}${Platform.pathSeparator}lib'),
    Directory('${sandbox.path}${Platform.pathSeparator}lib'),
  );
  _copyDirSync(
    Directory('${repoRoot.path}${Platform.pathSeparator}test'),
    Directory('${sandbox.path}${Platform.pathSeparator}test'),
    skipNames: const {'goldens'},
  );
  for (final extraDir in const ['android', 'assets', 'docs', '.github', 'tool']) {
    final src = Directory('${repoRoot.path}${Platform.pathSeparator}$extraDir');
    if (src.existsSync()) {
      _copyDirSync(
        src,
        Directory('${sandbox.path}${Platform.pathSeparator}$extraDir'),
        skipNames: const {'build', '.gradle', '__pycache__'},
      );
    }
  }
  return sandbox;
}

Future<void> main(List<String> args) async {
  var jobs = 2;
  String? filter;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--jobs' && i + 1 < args.length) {
      jobs = int.tryParse(args[++i]) ?? 2;
    } else if (args[i] == '--filter' && i + 1 < args.length) {
      filter = args[++i].toLowerCase();
    }
  }
  jobs = jobs.clamp(1, 6);

  final repoRoot = Directory.current;
  final selected = filter == null
      ? _curatedMutants
      : _curatedMutants
          .where(
            (m) =>
                m.id.toLowerCase().contains(filter!) ||
                m.module.toLowerCase().contains(filter),
          )
          .toList();

  if (selected.isEmpty) {
    stderr.writeln('No mutants matched filter "$filter".');
    exit(2);
  }

  // Validate all targets match uniquely BEFORE staging sandboxes
  for (final m in selected) {
    final content = File(m.filePath).readAsStringSync();
    final matches = m.target.allMatches(content).length;
    if (matches != 1) {
      stderr.writeln(
        'FATAL: Mutant ${m.id} target in ${m.filePath} matched $matches times (expected exactly 1)!',
      );
      exit(2);
    }
  }

  final sw = Stopwatch()..start();
  stdout.writeln(
    'PoolDeck Sandboxed Mutation Audit: ${selected.length} curated security/domain mutants '
    'across 12 modules (workers=$jobs, workspace untouched)...',
  );

  final sandboxes = <Directory>[];
  try {
    final workerCount = jobs < selected.length ? jobs : selected.length;
    for (var w = 0; w < workerCount; w++) {
      sandboxes.add(_stageSandbox(repoRoot, w));
    }

    // Mandatory Baseline Sanity Gate: prove the unmutated test files PASS in
    // the sandbox before counting any non-zero exit as a mutant kill!
    final uniqueTestFiles = <String>{
      for (final m in selected) ...m.testFiles,
    }.toList()
      ..sort();
    stdout.writeln(
      '  [BASELINE] Verifying ${uniqueTestFiles.length} unmutated test suite(s) pass in sandbox...',
    );
    final baseSw = Stopwatch()..start();
    final baselineProc = await Process.run(
      'flutter',
      ['test', '--no-pub', '-r', 'compact', ...uniqueTestFiles],
      workingDirectory: sandboxes.first.path,
    );
    baseSw.stop();
    if (baselineProc.exitCode != 0) {
      stderr.writeln(
        'FATAL: Unmutated baseline FAILED inside sandbox (exit=${baselineProc.exitCode})!',
      );
      stderr.writeln(baselineProc.stdout);
      stderr.writeln(baselineProc.stderr);
      exitCode = 2;
      return;
    }
    stdout.writeln(
      '  [BASELINE] PASS (${(baseSw.elapsedMilliseconds / 1000).toStringAsFixed(1)}s) — launching mutation sweep...',
    );

    var cursor = 0;
    final results = <({String id, String module, String description, bool killed, int ms})>[];

    Future<void> runWorker(int workerIdx) async {
      final sandbox = sandboxes[workerIdx];
      while (true) {
        if (cursor >= selected.length) return;
        final m = selected[cursor++];
        final targetFile = File('${sandbox.path}${Platform.pathSeparator}${m.filePath}');
        final original = targetFile.readAsStringSync();
        final mutated = original.replaceFirst(m.target, m.replacement);
        final mSw = Stopwatch()..start();
        var killed = false;
        try {
          targetFile.writeAsStringSync(mutated, flush: true);
          final proc = await Process.run(
            'flutter',
            ['test', '--no-pub', '-r', 'compact', ...m.testFiles],
            workingDirectory: sandbox.path,
          );
          final out = '${proc.stdout}\n${proc.stderr}';
          // Guard against toolchain crash masquerading as a mutant kill.
          // Using `-r compact` guarantees deterministic output locally and on
          // GitHub Actions (`GITHUB_ACTIONS=true` otherwise switches to `-r github`).
          final isGenuineTestFailure = proc.exitCode != 0 &&
              (out.contains('Some tests failed.') ||
                  out.contains('Expected:') ||
                  out.contains('package:matcher') ||
                  out.contains('Compilation failed'));
          if (proc.exitCode != 0 && !isGenuineTestFailure) {
            throw StateError(
              'Toolchain failure while testing mutant ${m.id}:\n$out',
            );
          }
          killed = isGenuineTestFailure;
        } finally {
          targetFile.writeAsStringSync(original, flush: true);
          mSw.stop();
        }
        results.add((
          id: m.id,
          module: m.module,
          description: m.description,
          killed: killed,
          ms: mSw.elapsedMilliseconds,
        ));
        final tag = killed ? 'KILLED  ' : 'SURVIVED';
        stdout.writeln(
          '  [$tag] ${m.id.padRight(7)} (${(mSw.elapsedMilliseconds / 1000).toStringAsFixed(1)}s) '
          '${m.module}: ${m.description}',
        );
      }
    }

    await Future.wait([
      for (var w = 0; w < workerCount; w++) runWorker(w),
    ]);

    sw.stop();
    final killedCount = results.where((r) => r.killed).length;
    final survived = results.where((r) => !r.killed).toList();
    final rate = (killedCount * 100.0 / results.length).toStringAsFixed(1);

    stdout.writeln('');
    stdout.writeln(
      'Mutation Score: $killedCount / ${results.length} killed ($rate%) '
      'in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)}s.',
    );

    if (survived.isNotEmpty) {
      stderr.writeln('FAIL: ${survived.length} critical security/domain mutant(s) SURVIVED:');
      for (final s in survived) {
        stderr.writeln('  - ${s.id} [${s.module}]: ${s.description}');
      }
      exitCode = 1;
    } else {
      stdout.writeln('PASS: 100% of curated critical security & domain mutants killed!');
    }
  } finally {
    for (final sb in sandboxes) {
      try {
        if (sb.existsSync()) sb.deleteSync(recursive: true);
      } catch (_) {}
    }
  }
}
