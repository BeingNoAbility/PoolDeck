import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' hide Hmac;
import 'package:path_provider/path_provider.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';

part 'local_file_config_vault_service.dart';
part 'in_memory_config_vault_service.dart';

/// Thrown when a stored Config Vault archive or index fails SHA-256 / HMAC
/// integrity verification (protecting against disk corruption, tampering, or
/// plaintext downgrade attacks before `config.upload`).
class ConfigVaultIntegrityException implements Exception {
  const ConfigVaultIntegrityException(this.message);
  final String message;

  @override
  String toString() => 'ConfigVaultIntegrityException: $message';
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
}

