import 'dart:async';
import 'dart:io';

/// Zero-dependency sandboxed source-level mutation testing runner for PoolDeck's
/// highest-stakes security, protocol, concurrency & domain safety modules (116 curated mutants).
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
    testFiles: ['test/security/v1_4_1_network_and_session_chaos_test.dart'],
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
    target: r"${uri.hasPort ? uri.port : ((uri.scheme == 'wss' || uri.scheme == 'https') ? 443 : 80)}'",
    replacement: r"${uri.hasPort ? uri.port : ((uri.scheme == 'wss' || uri.scheme == 'https') ? 80 : 443)}'",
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
    target: r"'(^|[^a-zA-Z0-9_])${RegExp.escape(cleanDev)}(?:[0-9]+)?([^a-zA-Z0-9_]|\$)'",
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
    target: "    if (isVolatileKeyProvider?.call() == true) {\n      throw ConfigVaultKeychainUnavailableException(\n        'OS Keychain is unavailable (volatile memory session).",
    replacement: "    if (false) {\n      throw ConfigVaultKeychainUnavailableException(\n        'OS Keychain is unavailable (volatile memory session).",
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
          'if [ -n "\$d" ] && [ -b "\$d" ]; then smartctl -t $cliMode "\$d" || rc=1; else rc=1; fi; done; exit \$rc';''',
    replacement:
        r'''      return 'rc=0; for s in $serialList; do '
          'd=\$(lsblk -dnPpo NAME,SERIAL | awk -v s="\$s" '
          '\'index(\$0,"SERIAL=\\"" s "\\"") '
          '{if (match(\$0,/NAME="[^"]+"/)) {print substr(\$0,RSTART+6,RLENGTH-7); exit}}\'); '
          'if [ -n "\$d" ] && [ -b "\$d" ]; then smartctl -t $cliMode "\$d" || true; else rc=1; fi; done; exit \$rc';''',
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
    description: 'Allow RFC1918 192.168.x.x SSRF target in isPrivateOrLoopbackAddress',
    target: '      if (b[0] == 192 && b[1] == 168) return true;',
    replacement: '      if (false) return true;',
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

  // 11. StorageAndSpacesRepository — Fail-Closed Unused Disk Semantics (2 mutants)
  _Mutant(
    id: 'ADP-01',
    module: 'StorageAndSpacesRepository',
    filePath: 'lib/data/repositories/storage_and_spaces_repository.dart',
    description: 'Fail-Open isUnused=true when disk.details fails',
    target:
        '        isUnused: unusedResult.hasAuthoritative\n            ? (unusedResult.names.contains(disk.name) || hasExported)\n            : false,',
    replacement:
        '        isUnused: unusedResult.hasAuthoritative\n            ? (unusedResult.names.contains(disk.name) || hasExported)\n            : true,',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'ADP-02',
    module: 'StorageAndSpacesRepository',
    filePath: 'lib/data/repositories/storage_and_spaces_repository.dart',
    description: 'Drop exported_zpool detection from unused disk resolution',
    target: '            ? (unusedResult.names.contains(disk.name) || hasExported)',
    replacement: '            ? unusedResult.names.contains(disk.name)',
    testFiles: ['test/data/adapters/truenas_adapter_test.dart'],
  ),

  // 12. SystemHealthAggregator — Unified Posture & Orthogonal Semantics (3 mutants)
  _Mutant(
    id: 'SHA-01',
    module: 'SystemHealthAggregator',
    filePath: 'lib/domain/use_cases/system_health_aggregator.dart',
    description: 'Fail to escalate overallHealth to critical on Scrutiny/SMART critical drive',
    target: '    if (totalCriticalDisks > 0 ||\n        poolsByName.values\n            .any((p) => p.zfsPoolTier == PoolOrthogonalTier.critical)) {',
    replacement: '    if (summary.missingCritical > 0 ||\n        poolsByName.values\n            .any((p) => p.zfsPoolTier == PoolOrthogonalTier.critical)) {',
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

  // 13. TrueNasJobRunner & RPC Job Stream Integrity (2 mutants)
  _Mutant(
    id: 'JOB-01',
    module: 'TrueNasJobRunner',
    filePath: 'lib/data/services/transport/truenas_job_runner.dart',
    description: 'Swallow TrueNasJobFailedException when allowDisconnectAsReboot is true',
    target: '    } on TrueNasConnectionException {\n      if (allowDisconnectAsReboot) {\n        return null;\n      }',
    replacement: '    } catch (_) {\n      if (allowDisconnectAsReboot) {\n        return null;\n      }',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'JOB-02',
    module: 'TrueNasRpcClientJobs',
    filePath: 'lib/data/services/transport/truenas_rpc_client_jobs.dart',
    description: 'Drop pre-listener job error when !controller.hasListener',
    target: '      if (!controller.isClosed) {\n        // Single-subscription StreamController buffers errors until `await for`\n        // attaches; NEVER drop errors when `!controller.hasListener`.\n        controller.addError(error);\n        unawaited(controller.close());\n      }',
    replacement: '      if (!controller.isClosed) {\n        if (controller.hasListener) controller.addError(error);\n        unawaited(controller.close());\n      }',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),

  // 14. ConfigVault v1.7.0 Hardening (2 mutants)
  _Mutant(
    id: 'CV-07',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Allow saving unencrypted official backup while OS Keychain is volatile',
    target: '        if (!shouldEncrypt && isVolatileKeyProvider?.call() == true) {',
    replacement: '        if (false) {',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'CV-08',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Disable canonical symlink containment check in _resolveContainedArchiveFile',
    target: r"        if (!canonicalTarget.startsWith('$canonicalArchives$sep')) {",
    replacement: '        if (false) {',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),

  // 15. ExternalAppStore, Scrutiny & OS Bridge Security (5 mutants)
  _Mutant(
    id: 'EXT-05',
    module: 'ExternalAppStoreService',
    filePath: 'lib/data/services/apps/external_app_store_service.dart',
    description: 'Skip FQDN trailing-dot stripping in _normalizeHost (SSRF bypass)',
    target: r"rawHost.trim().toLowerCase().replaceFirst(RegExp(r'\.+$'), '');",
    replacement: 'rawHost.trim().toLowerCase();',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'EXT-06',
    module: 'ExternalAppStoreService',
    filePath: 'lib/data/services/apps/external_app_store_service.dart',
    description: 'Allow unspecified 0.0.0.0 / :: address in isPrivateOrLoopbackAddress',
    target: '    if (b.every((x) => x == 0)) return true; // 0.0.0.0 and :: unspecified',
    replacement: '    if (false) return true;',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'SCR-04',
    module: 'ScrutinyRestClient',
    filePath: 'lib/data/services/apps/scrutiny_rest_client.dart',
    description: 'Disable 8 MB streaming response cap against unbounded Scrutiny OOM',
    target: '          if (totalBytes > kMaxResponseBytes) {',
    replacement: '          if (false) {',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'SV-05',
    module: 'SecureVaultService',
    filePath: 'lib/data/services/os_bridge/secure_vault_service.dart',
    description: 'Skip authoritative keychain write in setBiometricLockEnabled',
    target: "  Future<void> setBiometricLockEnabled(bool enabled) async {\n    await _writeAuthoritativeOrThrow(_biometricKey, enabled ? 'true' : 'false');\n  }",
    replacement: "  Future<void> setBiometricLockEnabled(bool enabled) async {\n    if (enabled) {\n      await _writeAuthoritativeOrThrow(_biometricKey, 'true');\n    }\n  }",
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'SMB-01',
    module: 'OsBridgeService',
    filePath: 'lib/data/services/os_bridge/smb_mounter_service.dart',
    description: 'Weaken HTTP/HTTPS URI allowlist to prefix match (allows httpexploit://)',
    target: "(uri.scheme == 'http' || uri.scheme == 'https') &&",
    replacement: "uri.scheme.startsWith('http') &&",
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),

  // 16. TrueNasSessionClient & RPC Concurrency/Protocol Guardrails (5 mutants)
  _Mutant(
    id: 'ADP-03',
    module: 'TrueNasSessionClient',
    filePath: 'lib/data/adapters/truenas_session_client.dart',
    description: 'Send disallowed reconnect_token in auth.login_ex_continue login_options',
    target: '                _loginOptionsPayload(requestReconnectToken: false),',
    replacement: '                _loginOptionsPayload(requestReconnectToken: true),',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'RPC-01',
    module: 'TrueNasRpcClient',
    filePath: 'lib/data/services/transport/truenas_rpc_client.dart',
    description: 'Drop _transportEpoch guard on stale connect() catch cleanup',
    target: '    } catch (e) {\n      if (connectEpoch == _transportEpoch) {\n        await _cleanupTransport();',
    replacement: '    } catch (e) {\n      if (true) {\n        await _cleanupTransport();',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'RPC-02',
    module: 'TrueNasRpcClient',
    filePath: 'lib/data/services/transport/truenas_rpc_client.dart',
    description: 'Bypass kReadOnlyAllowedMethods whitelist enforcement',
    target: '    if (!TrueNasRpcClient.kReadOnlyAllowedMethods.contains(method)) {\n      throw ReadOnlySessionException(method);',
    replacement: '    if (false) {\n      throw ReadOnlySessionException(method);',
    testFiles: ['test/data/services/transport/readonly_guard_test.dart'],
  ),
  _Mutant(
    id: 'RPC-03',
    module: 'TrueNasRpcClient',
    filePath: 'lib/data/services/transport/truenas_rpc_client.dart',
    description: 'Bypass ApiSchemaIncompatibleException runtime method lock',
    target: '    if (incompatReasons != null) {\n      throw ApiSchemaIncompatibleException(',
    replacement: '    if (false && incompatReasons != null) {\n      throw ApiSchemaIncompatibleException(',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'RPC-04',
    module: 'TrueNasRpcClient',
    filePath: 'lib/data/services/transport/truenas_rpc_client.dart',
    description: 'Leak Server A push subscriptions across disconnect()',
    target: '    await _closeAllSubscriptions();\n  }',
    replacement: '  }',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),

  // 17. ComposeAdapter & Linter Security (3 mutants)
  _Mutant(
    id: 'CMP-01',
    module: 'ComposeAdapterAndLinter',
    filePath: 'lib/domain/use_cases/compose_adapter_and_linter.dart',
    description: 'Disable YAML anchor-bomb node budget limit',
    target: '  static const int _maxYamlNodes = 10000;',
    replacement: '  static const int _maxYamlNodes = 100000000;',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'CMP-02',
    module: 'ComposeAdapterAnalyzer',
    filePath: 'lib/domain/use_cases/compose_adapter_analyzer.dart',
    description: 'Skip cgroup: host container escape detection',
    target: "for (final nsKey in const ['pid', 'ipc', 'uts', 'userns_mode', 'cgroup']) {",
    replacement: "for (final nsKey in const ['pid', 'ipc', 'uts', 'userns_mode']) {",
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'CMP-03',
    module: 'ComposeAdapterAndLinter',
    filePath: 'lib/domain/use_cases/compose_adapter_and_linter.dart',
    description: 'Skip AppID placeholder substitution in Compose adaptation',
    target: "      if (name == 'AppID' || name == 'APP_ID') return appId;",
    replacement: "      if (false) return appId;",
    testFiles: ['test/domain/use_cases/compose_adapter_and_external_store_test.dart'],
  ),

  // 18. EndpointResolver Failover (2 mutants)
  _Mutant(
    id: 'EPR-01',
    module: 'EndpointResolver',
    filePath: 'lib/data/services/transport/endpoint_resolver.dart',
    description: 'Disable automatic LAN -> Remote failover when LAN is unreachable',
    target: '    if (remoteReachable) {\n      return ResolvedEndpoint(\n        wsUri: profile.buildWebSocketUri(useRemote: true),',
    replacement: '    if (false) {\n      return ResolvedEndpoint(\n        wsUri: profile.buildWebSocketUri(useRemote: true),',
    testFiles: ['test/data/transport/truenas_rpc_client_test.dart'],
  ),
  _Mutant(
    id: 'EPR-02',
    module: 'EndpointResolver',
    filePath: 'lib/data/services/transport/endpoint_resolver.dart',
    description: 'Bypass Demo sandbox short-circuit in EndpointResolver.resolve',
    target: '    if (profile.isDemo) {\n      return ResolvedEndpoint(',
    replacement: '    if (false) {\n      return ResolvedEndpoint(',
    testFiles: ['test/data/transport/truenas_rpc_client_test.dart'],
  ),

  // 19. SessionScopedViewModel & Biometric Foreground Gate (3 mutants)
  _Mutant(
    id: 'SSN-01',
    module: 'SessionScopedViewModel',
    filePath: 'lib/ui/shared_view_models/session_scoped_view_model.dart',
    description: 'Allow stale cross-server generation responses in isCurrentGeneration',
    target: '  bool isCurrentGeneration(int gen) => !isDisposed && gen == _sessionGeneration;',
    replacement: '  bool isCurrentGeneration(int gen) => !isDisposed;',
    testFiles: ['test/ui/v1_7_0_view_models_unit_test.dart'],
  ),
  _Mutant(
    id: 'SSN-02',
    module: 'SessionScopedViewModel',
    filePath: 'lib/ui/shared_view_models/session_scoped_view_model.dart',
    description: 'Call notifyListeners after dispose in safeNotifyListeners',
    target: '    if (!_disposed) {\n      notifyListeners();',
    replacement: '    if (true) {\n      notifyListeners();',
    testFiles: ['test/ui/v1_7_0_view_models_unit_test.dart'],
  ),
  _Mutant(
    id: 'BIO-01',
    module: 'PoolDeckAppBiometricGate',
    filePath: 'lib/app.dart',
    description: 'Mount main router while biometric gate is still locked on cold start',
    target: '          if (_biometricLocked && !_hasUnlockedSessionOnce) {',
    replacement: '          if (false) {',
    testFiles: ['test/security/v1_6_0_zero_trust_security_pocs_test.dart'],
  ),
  _Mutant(
    id: 'TOFU-06',
    module: 'ConnectionViewModelTofuRecovery',
    filePath: 'lib/ui/shared_view_models/connection_view_model.dart',
    description: 'Forget to downgrade credentialMode to sessionOnly on Keychain-unavailable TOFU recovery',
    target: '      readOnlyMode: _retryReadOnlyMode,\n      credentialMode: CredentialPersistenceMode.sessionOnly,',
    replacement: '      readOnlyMode: _retryReadOnlyMode,\n      credentialMode: _retryCredentialMode,',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'EXT-07',
    module: 'ExternalAppStoreService',
    filePath: 'lib/data/services/apps/external_app_store_service.dart',
    description: 'Skip DNS-resolved private IP SSRF rejection in _resolveAndValidatePublicAddresses',
    target: '      for (final addr in resolved) {\n        if (isPrivateOrLoopbackAddress(addr)) {',
    replacement: '      for (final addr in resolved) {\n        if (false && isPrivateOrLoopbackAddress(addr)) {',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'CV-09',
    module: 'LocalFileConfigVaultService',
    filePath: 'lib/data/services/os_bridge/local_file_config_vault_service.dart',
    description: 'Write direct secret backup export without 0600 owner-only permissions',
    target: '    if (!containsSecrets) {\n      await outFile.writeAsBytes(bytes, flush: true);\n      return outFile;\n    }',
    replacement: '    if (true) {\n      await outFile.writeAsBytes(bytes, flush: true);\n      return outFile;\n    }',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),

  // 20-22. Wave 0 / Wave 3 / Wave 4 Security & Obfuscation Guardrails (4 mutants)
  _Mutant(
    id: 'CV-10',
    module: 'ConfigVaultService',
    filePath: 'lib/data/services/os_bridge/config_vault_service.dart',
    description: 'Regress Windows icacls Modify (M)/(OI)(CI)(M) rights back to (R,W) breaking atomic rename/delete',
    target: r"      '$username:${isDirectory ? '(OI)(CI)(M)' : '(M)'}',",
    replacement: r"      '$username:${isDirectory ? '(OI)(CI)(R,W)' : '(R,W)'}',",
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'OBF-01',
    module: 'PoolDeckL10nResolver',
    filePath: 'lib/ui/core/l10n/l10n_message_resolver.dart',
    description: 'Drop PoolDeckException direct unwrapping in formatUserError (breaks under --obfuscate)',
    target: '    if (error is PoolDeckException) {',
    replacement: '    if (false && error is PoolDeckException) {',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'CMD-01',
    module: 'SingleRpcCommand',
    filePath: 'lib/data/repositories/nas_operation.dart',
    description: 'Disable sensitive preview secret redaction in SingleRpcCommand.toExecutionPlan',
    target: '    final preview = redactPreview\n        ? (redactSensitiveRpcPreview(rawPreview) as List<dynamic>)\n        : rawPreview;',
    replacement: '    final preview = rawPreview;',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),
  _Mutant(
    id: 'HTTP-01',
    module: 'TrueNasHttpTransferClient',
    filePath: 'lib/data/services/transport/truenas_http_transfer_client.dart',
    description: 'Remove central assertMethodAllowed read-only guard before HTTP /_upload',
    target: '    rpcClient.assertMethodAllowed(rpcMethod, rpcParams);',
    replacement: '    // mutated: read-only /_upload guard removed',
    testFiles: ['test/security/v1_7_0_security_protocol_and_concurrency_regression_test.dart'],
  ),

  // 23. PoolDeckMarkdownParser & PoolDeckBoundedTableSyntax (6 mutants)
  _Mutant(
    id: 'MD-01',
    module: 'PoolDeckMarkdownParser',
    filePath: 'lib/domain/models/pooldeck_markdown_parser.dart',
    description: 'Allow non-HTTP schemes (e.g. smb:/file:/javascript:) in isSafeHttpUri',
    target: "    if (scheme != 'http' && scheme != 'https') return false;",
    replacement: '    if (scheme.isEmpty) return false;',
    testFiles: ['test/ui/pooldeck_markdown_view_test.dart'],
  ),
  _Mutant(
    id: 'MD-02',
    module: 'PoolDeckMarkdownParser',
    filePath: 'lib/domain/models/pooldeck_markdown_parser.dart',
    description: 'Skip raw authority @ and backslash phishing check in isSafeHttpUri',
    target: r"        if (rawAuthority.contains('@') || rawAuthority.contains(r'\')) {",
    replacement: '        if (false) {',
    testFiles: ['test/ui/pooldeck_markdown_view_test.dart'],
  ),
  _Mutant(
    id: 'MD-03',
    module: 'PoolDeckMarkdownParser',
    filePath: 'lib/domain/models/pooldeck_markdown_parser.dart',
    description: 'Allow percent-encoded ASCII (%40/%5C) in hostnames inside _isSafeHost',
    target: '        if (hi < 8 || lo < 0) return false;',
    replacement: '        if (hi < 0 || lo < 0) return false;',
    testFiles: ['test/ui/pooldeck_markdown_view_test.dart'],
  ),
  _Mutant(
    id: 'MD-04',
    module: 'PoolDeckMarkdownParser',
    filePath: 'lib/domain/models/pooldeck_markdown_parser.dart',
    description: 'Disable UTF-16 high-surrogate boundary step-back in _sliceSafely',
    target: '      if (prevUnit >= 0xD800 && prevUnit <= 0xDBFF) {',
    replacement: '      if (false && prevUnit >= 0xD800 && prevUnit <= 0xDBFF) {',
    testFiles: ['test/ui/pooldeck_markdown_view_test.dart'],
  ),
  _Mutant(
    id: 'MD-05',
    module: 'PoolDeckMarkdownParser',
    filePath: 'lib/domain/models/pooldeck_markdown_parser.dart',
    description: 'Allow empty task-list checkboxes to bypass kMaxBlocks budget in _mapList',
    target: '        } else if (item.checked != null) {\n          if (!_tryConsumeBlock()) break;\n          items.add(item);',
    replacement: '        } else if (item.checked != null) {\n          items.add(item);',
    testFiles: ['test/ui/pooldeck_markdown_view_test.dart'],
  ),
  _Mutant(
    id: 'MD-06',
    module: 'PoolDeckBoundedTableSyntax',
    filePath: 'lib/domain/models/pooldeck_markdown_table_syntax.dart',
    description: 'Stop consuming remaining rows when table budget trips (leaks raw pipe paragraphs)',
    target: '      if (rows.length >= maxRows || _totalCells + keptCols > maxCells) {\n        wasTruncated = true;\n        _consumeRemainingRows(parser);\n        break;',
    replacement: '      if (rows.length >= maxRows || _totalCells + keptCols > maxCells) {\n        wasTruncated = true;\n        break;',
    testFiles: ['test/ui/pooldeck_markdown_view_test.dart'],
  ),

  // 31. AlertDestinationResolver (5 mutants)
  _Mutant(
    id: 'ADR-01',
    module: 'AlertDestinationResolver',
    filePath: 'lib/domain/use_cases/alert_destination_resolver.dart',
    description: 'Bypass HasUpdate class routing to SystemUpdateStatusSheet',
    target: "    if (keyLower == 'hasupdate' ||\n        keyLower == 'updateavailable' ||\n        keyLower.startsWith('systemupdate')) {",
    replacement: "    if (false && (keyLower == 'hasupdate' ||\n        keyLower == 'updateavailable' ||\n        keyLower.startsWith('systemupdate'))) {",
    testFiles: ['test/ui/ui_ergonomics_disabled_colors_and_audit_filter_test.dart'],
  ),
  _Mutant(
    id: 'ADR-02',
    module: 'AlertDestinationResolver',
    filePath: 'lib/domain/use_cases/alert_destination_resolver.dart',
    description: 'Allow bare SMART/disk args to leak into &pool= query param',
    target: '    if (allowBarePoolArg) {\n      final bare = _readFromArgs(args, const [\'pool\', \'volume\']);\n      if (bare != null &&\n          _validPoolNameRe.hasMatch(bare) &&',
    replacement: '    if (true || allowBarePoolArg) {\n      final bare = _readFromArgs(args, const [\'pool\', \'volume\']);\n      if (bare != null &&',
    testFiles: ['test/ui/ui_ergonomics_disabled_colors_and_audit_filter_test.dart'],
  ),
  _Mutant(
    id: 'ADR-03',
    module: 'AlertTextSanitizer',
    filePath: 'lib/domain/models/alert_text_sanitizer.dart',
    description: 'Skip HTML tag stripping in AlertTextSanitizer._stripAllTags',
    target: "  static String _stripAllTags(String text) => text.replaceAll(_htmlTagRe, '');",
    replacement: '  static String _stripAllTags(String text) => text;',
    testFiles: ['test/ui/ui_ergonomics_disabled_colors_and_audit_filter_test.dart'],
  ),
  _Mutant(
    id: 'ADR-04',
    module: 'AlertDestinationResolver',
    filePath: 'lib/domain/use_cases/alert_destination_resolver.dart',
    description: 'Bypass app-update guard before system-update fallback regex',
    target: '    if (_fbAppCtxRe.hasMatch(text) && _fbUpdateWordRe.hasMatch(text)) {',
    replacement: '    if (false && _fbAppCtxRe.hasMatch(text) && _fbUpdateWordRe.hasMatch(text)) {',
    testFiles: ['test/ui/ui_ergonomics_disabled_colors_and_audit_filter_test.dart'],
  ),
  _Mutant(
    id: 'ADR-05',
    module: 'AlertDestinationResolver',
    filePath: 'lib/domain/use_cases/alert_destination_resolver.dart',
    description: 'Bypass exact-ID-only guard for numeric focusTask in resolveBestMatchingTaskId',
    target: '    if (_digitsOnlyRe.hasMatch(raw)) {',
    replacement: '    if (false && _digitsOnlyRe.hasMatch(raw)) {',
    testFiles: ['test/ui/ui_ergonomics_disabled_colors_and_audit_filter_test.dart'],
  ),

  // 32. v1.7.4 Remediation & FEAT-01 Guardrails (12 mutants)
  _Mutant(
    id: 'WS302-01',
    module: 'TrueNasRpcClient',
    filePath: 'lib/data/services/transport/truenas_rpc_client.dart',
    description: 'Bypass NoRedirectHttpClient wrapping in TrueNasRpcClient.connect() (allows TLS->HTTP 302 WS downgrade)',
    target: '        customClient: NoRedirectHttpClient(client),',
    replacement: '        customClient: client,',
    testFiles: ['test/security/v1_7_4_track_b_transport_and_concurrency_test.dart'],
  ),
  _Mutant(
    id: 'ZIP-01',
    module: 'ExternalAppStoreService',
    filePath: 'lib/data/services/apps/external_app_store_service.dart',
    description: 'Bypass Unix S_IFLNK Central Directory symlink pre-scan check before ZipDecoder',
    target: '      if (isUnixSymlinkZipHeader(header)) {',
    replacement: '      if (false && isUnixSymlinkZipHeader(header)) {',
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'CMP-04',
    module: 'HostPathSecurityPolicy',
    filePath: 'lib/domain/guardrails/host_path_security_policy.dart',
    description: 'Remove /data (TrueNAS SQLite DB & secret seed) from blocked sensitive host roots',
    target: "      '/data',\n      '/etc',",
    replacement: "      '/etc',",
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'CMP-05',
    module: 'HostPathSecurityPolicy',
    filePath: 'lib/domain/guardrails/host_path_security_policy.dart',
    description: 'Remove sensitive /var/db & /var/lib/docker host paths from blocked sensitive roots',
    target: "      '/var/db',\n      '/var/lib/docker',",
    replacement: "      '/var/run',",
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'CMP-06',
    module: 'ComposeAdapterAnalyzer',
    filePath: 'lib/domain/use_cases/compose_adapter_analyzer.dart',
    description: 'Bypass writable /var/log high-risk audit in _auditServiceVolumes',
    target: '      if (HostPathSecurityPolicy.isWritableVarLogPath(\n        normalizedSrc,\n        isReadOnly: parsed.readOnly,\n      )) {',
    replacement: '      if (false && HostPathSecurityPolicy.isWritableVarLogPath(\n        normalizedSrc,\n        isReadOnly: parsed.readOnly,\n      )) {',
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'CMP-07',
    module: 'ComposeAdapterAnalyzer',
    filePath: 'lib/domain/use_cases/compose_adapter_analyzer.dart',
    description: 'Drop read-only /var/log:ro preservation (falls through into named-volume rewrite)',
    target: '      if (HostPathSecurityPolicy.isVarLogPath(normalizedSrc) &&\n          parsed.readOnly) {',
    replacement: '      if (false && HostPathSecurityPolicy.isVarLogPath(normalizedSrc) &&\n          parsed.readOnly) {',
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'CMP-08',
    module: 'ComposeAdapterAnalyzer',
    filePath: 'lib/domain/use_cases/compose_adapter_analyzer.dart',
    description: 'Skip build: and extends: high-risk auditing in _auditServiceSecurity',
    target: '    _auditServiceBuildAndExtends(svcName, svc, risks);',
    replacement: '    // mutated: skipped _auditServiceBuildAndExtends',
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'CMP-09',
    module: 'ComposeAdapterAnalyzer',
    filePath: 'lib/domain/use_cases/compose_adapter_analyzer.dart',
    description: 'Drop systempaths=unconfined detection from security_opt audit',
    target: "            s.contains('systempaths:unconfined') ||\n            s.contains('systempaths=unconfined') ||",
    replacement: '',
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'REC-01',
    module: 'SessionRepository',
    filePath: 'lib/data/repositories/session_repository.dart',
    description: 'Skip _connectEpoch invalidation in disconnect() (allows in-flight reconnect to resurrect zombie session)',
    target: '  Future<void> disconnect({bool revokeApiKey = false}) async {\n    _connectEpoch++;',
    replacement: '  Future<void> disconnect({bool revokeApiKey = false}) async {\n    // mutated: skipped _connectEpoch++',
    testFiles: ['test/security/v1_7_4_track_b_transport_and_concurrency_test.dart'],
  ),
  _Mutant(
    id: 'APIC-01',
    module: 'ApiCompatibilityViewModel',
    filePath: 'lib/ui/shared_view_models/api_compatibility_view_model.dart',
    description: 'Bypass _inspectSeq monotonic ordering guard in _isCurrentInspect',
    target: '      isCurrentGeneration(gen) && seq == _inspectSeq;',
    replacement: '      isCurrentGeneration(gen);',
    testFiles: ['test/security/v1_7_4_track_b_transport_and_concurrency_test.dart'],
  ),
  _Mutant(
    id: 'UPD-01',
    module: 'HttpAppUpdateCheckService',
    filePath: 'lib/data/services/apps/app_update_check_service.dart',
    description: 'Bypass isPlayStoreBuild zero-network short-circuit in checkForUpdates',
    target: '    if (runtimeInfo.isPlayStoreBuild) {',
    replacement: '    if (false && runtimeInfo.isPlayStoreBuild) {',
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'UPD-02',
    module: 'HttpAppUpdateCheckService',
    filePath: 'lib/data/services/apps/app_update_check_service.dart',
    description: 'Bypass isAllowedReleaseUrl origin/path allowlist in _evaluateReleasePayload',
    target: '    if (!isAllowedReleaseUrl(htmlUrl)) {',
    replacement: '    if (false && !isAllowedReleaseUrl(htmlUrl)) {',
    testFiles: ['test/security/v1_7_4_track_a_sec_platform_and_update_test.dart'],
  ),
  _Mutant(
    id: 'PRIV-01',
    module: 'SessionRepository',
    filePath: 'lib/data/repositories/session_repository.dart',
    description: 'Mint reconnect_token during Read-Only connect on TrueNAS 27 (causes become_readonly token tainting)',
    target: '    final requestReconnectToken =\n        !readOnlyMode && hintVersion != null && hintVersion.isAtLeast(27, 0);',
    replacement: '    final requestReconnectToken =\n        hintVersion != null && hintVersion.isAtLeast(27, 0);',
    testFiles: ['test/security/v1_7_5_blocker2_readonly_unlock_and_ux_regression_test.dart'],
  ),
  _Mutant(
    id: 'PRIV-02',
    module: 'SessionRepository',
    filePath: 'lib/data/repositories/session_repository_auth.dart',
    description: 'Overwrite persisted defaultReadOnly on disk during transparent reconnect while temporarily locked in RO',
    target: '      defaultReadOnly: (!persistDefaultReadOnly || isTransparentReconnect)\n          ? persistedDefaultReadOnly\n          : readOnlyMode,',
    replacement: '      defaultReadOnly: !persistDefaultReadOnly\n          ? persistedDefaultReadOnly\n          : readOnlyMode,',
    testFiles: ['test/security/v1_7_5_blocker2_readonly_unlock_and_ux_regression_test.dart'],
  ),
  _Mutant(
    id: 'PRIV-03',
    module: 'ConnectionProfileHelper',
    filePath: 'lib/ui/shared_view_models/connection_profile_helper.dart',
    description: 'Skip primary-credential fallback in reconnectWithBestCredential when tainted TOKEN_PLAIN lands on serverReadOnly',
    target: '        if (repository.accessMode == SessionAccessMode.serverReadOnly &&\n            hasPrimaryCredential) {\n          token = null;\n        } else {',
    replacement: '        if (false && repository.accessMode == SessionAccessMode.serverReadOnly &&\n            hasPrimaryCredential) {\n          token = null;\n        } else {',
    testFiles: ['test/security/v1_7_5_blocker2_readonly_unlock_and_ux_regression_test.dart'],
  ),

  // 33. v1.7.5 Staging Auth, Session Lock, AUTH-01, VM 27.0, Snapshots & HTML Hygiene (+8 mutants)
  _Mutant(
    id: 'STAG-01',
    module: 'SessionStagingHelper',
    filePath: 'lib/data/repositories/session_staging_helper.dart',
    description: 'Skip best-effort api_key.delete revocation on staging failure or stale connect epoch',
    target: '  if (provisionedApiKeyId != null &&\n      bootstrapClient != null &&\n      stagingRpc.isConnected) {',
    replacement: '  if (provisionedApiKeyId != null &&\n      bootstrapClient != null &&\n      false) {',
    testFiles: ['test/security/v1_7_5_track_a_staging_auth_and_session_lock_test.dart'],
  ),
  _Mutant(
    id: 'STAG-02',
    module: 'SessionStagingHelper',
    filePath: 'lib/data/repositories/session_staging_helper.dart',
    description: 'Fail to close/dispose staging WebSocket on TwoFactorRequiredException or staging failure',
    target: '  await stagingRpc.dispose();\n}',
    replacement: '  // mutated: staging WS leaked without dispose\n}',
    testFiles: ['test/security/v1_7_5_track_a_staging_auth_and_session_lock_test.dart'],
  ),
  _Mutant(
    id: 'STAG-03',
    module: 'SessionRepository',
    filePath: 'lib/data/repositories/session_repository.dart',
    description: 'Bypass staging for same-server elevation, prematurely relaxing primary rpcClient.readOnlyEnforced before atomic handoff',
    target: '    final useStaging =\n        (isSwitchingServer || isSameServerElevation) && customTransport == null;',
    replacement: '    final useStaging = isSwitchingServer && customTransport == null;',
    testFiles: ['test/security/v1_7_5_track_a_staging_auth_and_session_lock_test.dart'],
  ),
  _Mutant(
    id: 'PRIV-04',
    module: 'SessionRepository',
    filePath: 'lib/data/repositories/session_repository_auth.dart',
    description: 'Ignore !persistDefaultReadOnly in _persistProfileAndCredentials, letting in-memory RO switch lock poison disk defaultReadOnly',
    target: '      defaultReadOnly: (!persistDefaultReadOnly || isTransparentReconnect)\n          ? persistedDefaultReadOnly\n          : readOnlyMode,',
    replacement: '      defaultReadOnly: isTransparentReconnect\n          ? persistedDefaultReadOnly\n          : readOnlyMode,',
    testFiles: ['test/security/v1_7_5_track_a_staging_auth_and_session_lock_test.dart'],
  ),
  _Mutant(
    id: 'AUTH-01',
    module: 'ConnectionViewModelReconnect',
    filePath: 'lib/ui/shared_view_models/connection_view_model_reconnect.dart',
    description: 'Bypass on TrueNasAuthException 0-retry stop-loss in _attemptAutoReconnectOnce',
    target: '    } on TrueNasAuthException catch (e) {\n      if (_isStaleReconnectEpoch(epoch)) return;\n      _cancelAutoReconnect();\n      _errorMessage = unwrapPoolDeckErrorMessage(e);\n      _authFailedProfileId = profile.id;\n      _volatileReconnectToken = null;\n      _volatileSessionPassword = null;\n      _volatileSessionApiKey = null;\n      notifyListeners();\n      return;',
    replacement: '    } on FormatException catch (_) {\n      return;',
    testFiles: ['test/security/v1_7_5_track_a_staging_auth_and_session_lock_test.dart'],
  ),
  _Mutant(
    id: 'VM27-01',
    module: 'TrueNasVirtChoicesParser',
    filePath: 'lib/data/adapters/truenas_virt_choices_parser.dart',
    description: 'Degrade TrueNAS 27 grouped NIC map back to v.toString() / map key "MACVLAN" in parseNicAttachChoices',
    target: '  final isGrouped = raw.values.any((v) => v is List || v is Map);',
    replacement: '  final isGrouped = false;',
    testFiles: ['test/ui/v1_7_5_track_b_session_loader_vm27_and_snapshots_test.dart'],
  ),
  _Mutant(
    id: 'SNAP-01',
    module: 'SnapshotTimeMachineRepository',
    filePath: 'lib/data/repositories/snapshot_time_machine_repository.dart',
    description: 'Omit extra.properties (creation/createtxg) and restore -id truncation in fetchSnapshots',
    target: "    final queryOptions = <String, dynamic>{\n      'extra': const {\n        'properties': ['creation', 'used', 'referenced', 'createtxg'],\n      },\n    };",
    replacement: "    final queryOptions = <String, dynamic>{\n      'order_by': ['-id'],\n      'limit': limit,\n    };",
    testFiles: ['test/ui/v1_7_5_track_b_session_loader_vm27_and_snapshots_test.dart'],
  ),
  _Mutant(
    id: 'HTML-01',
    module: 'AlertTextSanitizer',
    filePath: 'lib/domain/models/alert_text_sanitizer.dart',
    description: 'Bypass <[^>]+> and <br><ul><li> HTML tag stripping in AlertTextSanitizer.toPlainMultiline',
    target: "    text = text\n        .replaceAll(_listContainerTagRe, '')\n        .replaceAll(_multilineBreakTagRe, '\\n')\n        .replaceAll(_listItemOpenRe, '\\n• ');\n    text = _stripAllTags(text);",
    replacement: '    // mutated: bypassed HTML tag stripping so <br><ul><li> leaks into alerts',
    testFiles: ['test/ui/phase0_foundation_primitives_test.dart'],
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
    'PRIVACY.md',
    '.gitignore',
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
  for (final extraDir in const [
    'android',
    'linux',
    'macos',
    'ios',
    'windows',
    'assets',
    'docs',
    '.github',
    'tool',
  ]) {
    final src = Directory('${repoRoot.path}${Platform.pathSeparator}$extraDir');
    if (src.existsSync()) {
      _copyDirSync(
        src,
        Directory('${sandbox.path}${Platform.pathSeparator}$extraDir'),
        skipNames: const {
          'build',
          '.gradle',
          '__pycache__',
          'ephemeral',
          'Pods',
          'key.properties',
          'play-key.properties',
        },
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

  final moduleCount = selected.map((m) => m.module).toSet().length;
  final workerCount = jobs < selected.length ? jobs : selected.length;
  final mutantWord = selected.length == 1 ? 'mutant' : 'mutants';
  final moduleWord = moduleCount == 1 ? 'module' : 'modules';
  final sw = Stopwatch()..start();
  stdout.writeln(
    'PoolDeck Sandboxed Mutation Audit: ${selected.length} curated security/domain $mutantWord '
    'across $moduleCount $moduleWord (workers=$workerCount, workspace untouched)...',
  );

  final sandboxes = <Directory>[];
  try {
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
          // A compilation error is an INVALID mutant definition — NEVER count it
          // as a killed mutant! Fail loudly so broken targets/replacements cannot
          // inflate the mutation score with fake kills.
          if (out.contains('Compilation failed')) {
            throw StateError(
              'Mutant ${m.id} caused a compilation failure (fake kill forbidden):\n$out',
            );
          }
          // Guard against toolchain crash masquerading as a mutant kill.
          // Using `-r compact` guarantees deterministic output locally and on
          // GitHub Actions (`GITHUB_ACTIONS=true` otherwise switches to `-r github`).
          final isGenuineTestFailure = proc.exitCode != 0 &&
              (out.contains('Some tests failed.') ||
                  out.contains('Expected:') ||
                  out.contains('package:matcher'));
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
