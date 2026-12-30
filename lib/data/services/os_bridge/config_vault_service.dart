import 'dart:developer' as developer;
import 'dart:io';

import 'package:pooldeck/domain/models/config_backup_models.dart';

export 'in_memory_config_vault_service.dart';
export 'local_file_config_vault_service.dart';

/// Thrown when a stored Config Vault archive or index fails SHA-256 / HMAC
/// integrity verification (protecting against disk corruption, tampering, or
/// plaintext downgrade attacks before `config.upload`).
class ConfigVaultIntegrityException implements Exception {
  const ConfigVaultIntegrityException(this.message);
  final String message;

  @override
  String toString() => 'ConfigVaultIntegrityException: $message';
}

/// Thrown when OS Keychain is temporarily locked/unavailable (volatile session)
/// and the Config Vault refuses to write or trust an unsigned `backups.json`.
class ConfigVaultKeychainUnavailableException extends StateError
    implements Exception {
  ConfigVaultKeychainUnavailableException(super.message, {this.cause});
  final Object? cause;

  @override
  String toString() => 'ConfigVaultKeychainUnavailableException: $message';
}

/// Local persistence for official TrueNAS config backups (`.tar`/`.db`),
/// declarative JSON audit snapshots, and user-authored plain-language notes.
abstract interface class ConfigVaultService {
  Future<List<OfficialConfigBackupRecord>> loadBackups(String serverId);

  Future<OfficialConfigBackupRecord> saveOfficialBackupBytes({
    required String serverId,
    required String hostname,
    required String truenasVersion,
    required String filename,
    required List<int> bytes,
    required bool includesSecretSeed,
    required bool includesPoolKeys,
    String note = '',
  });

  Future<void> updateBackupNote({
    required String serverId,
    required String backupId,
    required String note,
  });

  /// Reads (and decrypts if encrypted at rest) the raw TrueNAS backup archive
  /// bytes for [backupId].
  Future<List<int>> readOfficialBackupBytes({
    required String serverId,
    required String backupId,
  });

  /// Exports a decrypted copy of [backupId] to a user-chosen [destinationPath].
  Future<File> exportOfficialBackup({
    required String serverId,
    required String backupId,
    required String destinationPath,
  });

  /// Writes exported backup [bytes] to [destinationPath], enforcing owner-only
  /// file permissions (`0600` staged in a `0700` directory on POSIX, restricted
  /// ACL on Windows) whenever [containsSecrets] is `true`.
  Future<File> writeExportedBackupFile({
    required String serverId,
    required String destinationPath,
    required List<int> bytes,
    required bool containsSecrets,
  });

  /// Permanently deletes [backupId] from the vault index and removes its file.
  Future<void> deleteBackup({
    required String serverId,
    required String backupId,
  });

  Future<List<ConfigAuditSnapshot>> loadAuditSnapshots(String serverId);

  Future<void> saveAuditSnapshot(ConfigAuditSnapshot snapshot);

  Future<Map<String, ConfigNoteEntry>> loadNotes(String serverId);

  Future<void> saveNote({
    required String serverId,
    required ConfigNoteEntry entry,
  });

  Future<void> deleteNote({
    required String serverId,
    required String targetKey,
  });

  /// Locally stored custom access URLs (e.g. Caddy / reverse-proxy domains)
  /// per installed TrueNAS app name (zero writes to TrueNAS).
  Future<Map<String, String>> loadCustomAppUrls(String serverId);

  Future<void> saveCustomAppUrl({
    required String serverId,
    required String appName,
    required String url,
  });

  Future<void> deleteCustomAppUrl({
    required String serverId,
    required String appName,
  });

  /// Loads a compact (<50 KB) cached `ApiCompatibilitySummary` JSON snapshot
  /// keyed by `(serverId, serverVersion, contractFingerprint)` so subsequent
  /// reconnects skip downloading the 4.6 MB `core.get_methods` schema.
  Future<Map<String, dynamic>?> loadApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
  });

  Future<void> saveApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
    required Map<String, dynamic> summaryJson,
  });

  /// Deletes all locally cached artifacts (API compat cache, notes, custom app
  /// URLs, audit history, and encrypted backups) for a deleted server profile.
  Future<void> deleteServerData(String serverId);

  /// Returns the local filesystem directory backing [serverId]'s Config Vault
  /// (for disaster-recovery "Open Vault Folder" actions), or `null` for in-memory
  /// implementations.
  Future<String?> resolveServerVaultDirectoryPath(String serverId) async => null;
}

/// Formats the Windows `icacls` security principal as `USERDOMAIN\USERNAME`
/// when [userDomain] is non-empty and [username] is not already qualified.
String resolveWindowsConfigVaultPrincipal({
  required String username,
  String? userDomain,
}) {
  final cleanUser = username.trim();
  if (cleanUser.isEmpty) return '';
  if (cleanUser.contains(r'\')) return cleanUser;
  final cleanDomain = userDomain?.trim() ?? '';
  if (cleanDomain.isEmpty) return cleanUser;
  return '$cleanDomain\\$cleanUser';
}

/// Builds Windows `icacls` arguments that restrict access to [username] (or
/// `USERDOMAIN\USERNAME` when [userDomain] is supplied) while keeping minimal
/// Modify `(M)` rights (required for atomic `rename()` / `delete()`) and
/// `(OI)(CI)(M)` inheritance on directories.
List<String> buildWindowsConfigVaultIcaclsArgs(
  String path, {
  required String username,
  String? userDomain,
  bool isDirectory = false,
}) {
  final principal = resolveWindowsConfigVaultPrincipal(
    username: username,
    userDomain: userDomain,
  );
  return _formatWindowsIcaclsArgs(
    path,
    username: principal.isEmpty ? username : principal,
    isDirectory: isDirectory,
  );
}

List<String> _formatWindowsIcaclsArgs(
  String path, {
  required String username,
  required bool isDirectory,
}) =>
    <String>[
      path,
      '/inheritance:r',
      '/grant:r',
      '$username:${isDirectory ? '(OI)(CI)(M)' : '(M)'}',
    ];

Future<void> chmodPosixPath(String path, String mode) async {
  // Android internal app storage (/data/user/0/<pkg>/files) is already 0700
  // UID/SELinux isolated by the kernel; avoid spawning chmod per write there.
  if (Platform.isWindows || Platform.isAndroid) return;
  try {
    final result = await Process.run('chmod', [mode, path]);
    if (result.exitCode != 0) {
      developer.log(
        'chmod $mode failed for "$path" (exit=${result.exitCode}): ${result.stderr}',
        name: 'pooldeck.config_vault',
      );
    }
  } on ProcessException catch (e) {
    developer.log(
      'chmod binary unavailable while hardening "$path".',
      name: 'pooldeck.config_vault',
      error: e,
    );
  }
}

Future<void> restrictWindowsAclPath(
  String path, {
  bool isDirectory = false,
}) async {
  if (!Platform.isWindows) return;
  final user = Platform.environment['USERNAME'];
  if (user == null || user.trim().isEmpty) return;
  try {
    final result = await Process.run(
      'icacls',
      buildWindowsConfigVaultIcaclsArgs(
        path,
        username: user,
        userDomain: Platform.environment['USERDOMAIN'],
        isDirectory: isDirectory,
      ),
    );
    if (result.exitCode != 0) {
      developer.log(
        'icacls hardening failed for "$path" (exit=${result.exitCode}): ${result.stderr}',
        name: 'pooldeck.config_vault',
      );
    }
  } on ProcessException catch (e) {
    developer.log(
      'icacls unavailable while hardening "$path".',
      name: 'pooldeck.config_vault',
      error: e,
    );
  }
}

