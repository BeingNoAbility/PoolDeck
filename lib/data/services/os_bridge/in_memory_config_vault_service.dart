import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';

/// Deterministic in-memory Config Vault for automated unit & widget tests.
class InMemoryConfigVaultService implements ConfigVaultService {
  final Map<String, List<OfficialConfigBackupRecord>> _backups = {};
  final Map<String, List<int>> _backupBytes = {};
  final Map<String, List<ConfigAuditSnapshot>> _snapshots = {};
  final Map<String, Map<String, ConfigNoteEntry>> _notes = {};
  final Map<String, Map<String, String>> _customAppUrls = {};
  final Map<String, Map<String, dynamic>> _apiCompatCaches = {};

  List<int>? readSavedBytes(String backupId) => _backupBytes[backupId];

  @override
  Future<List<OfficialConfigBackupRecord>> loadBackups(String serverId) async =>
      List.unmodifiable(_backups[serverId] ?? const []);

  @override
  Future<OfficialConfigBackupRecord> saveOfficialBackupBytes({
    required String serverId,
    required String hostname,
    required String truenasVersion,
    required String filename,
    required List<int> bytes,
    required bool includesSecretSeed,
    required bool includesPoolKeys,
    String note = '',
  }) async {
    final id = 'bkp-${DateTime.now().millisecondsSinceEpoch}-${_backupBytes.length}';
    final record = OfficialConfigBackupRecord(
      id: id,
      serverId: serverId,
      hostname: hostname,
      truenasVersion: truenasVersion,
      filename: filename,
      localPath: 'memory://$serverId/$filename',
      sizeBytes: bytes.length,
      sha256Hex: sha256.convert(bytes).toString(),
      includesSecretSeed: includesSecretSeed,
      includesPoolKeys: includesPoolKeys,
      createdAt: DateTime.now(),
      isEncrypted: includesSecretSeed || includesPoolKeys,
      note: note,
    );
    _backupBytes[id] = List<int>.from(bytes);
    _backups.putIfAbsent(serverId, () => []).insert(0, record);
    return record;
  }

  @override
  Future<void> updateBackupNote({
    required String serverId,
    required String backupId,
    required String note,
  }) async {
    final list = _backups[serverId];
    if (list == null) return;
    for (var i = 0; i < list.length; i++) {
      if (list[i].id == backupId) {
        list[i] = list[i].copyWith(note: note);
      }
    }
  }

  @override
  Future<List<int>> readOfficialBackupBytes({
    required String serverId,
    required String backupId,
  }) async {
    final bytes = _backupBytes[backupId];
    if (bytes == null) {
      throw StateError('Backup $backupId not found in InMemoryConfigVault.');
    }
    return List<int>.from(bytes);
  }

  @override
  Future<File> exportOfficialBackup({
    required String serverId,
    required String backupId,
    required String destinationPath,
  }) async {
    final bytes = await readOfficialBackupBytes(
      serverId: serverId,
      backupId: backupId,
    );
    return writeExportedBackupFile(
      serverId: serverId,
      destinationPath: destinationPath,
      bytes: bytes,
      containsSecrets: false,
    );
  }

  @override
  Future<File> writeExportedBackupFile({
    required String serverId,
    required String destinationPath,
    required List<int> bytes,
    required bool containsSecrets,
  }) async {
    final file = File(destinationPath);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  @override
  Future<void> deleteBackup({
    required String serverId,
    required String backupId,
  }) async {
    _backups[serverId]?.removeWhere((b) => b.id == backupId);
    _backupBytes.remove(backupId);
  }

  @override
  Future<List<ConfigAuditSnapshot>> loadAuditSnapshots(String serverId) async =>
      List.unmodifiable(_snapshots[serverId] ?? const []);

  @override
  Future<void> saveAuditSnapshot(ConfigAuditSnapshot snapshot) async {
    _snapshots.putIfAbsent(snapshot.serverId, () => []).insert(0, snapshot);
  }

  @override
  Future<Map<String, ConfigNoteEntry>> loadNotes(String serverId) async =>
      Map.unmodifiable(_notes[serverId] ?? const {});

  @override
  Future<void> saveNote({
    required String serverId,
    required ConfigNoteEntry entry,
  }) async {
    _notes.putIfAbsent(serverId, () => {})[entry.targetKey] = entry;
  }

  @override
  Future<void> deleteNote({
    required String serverId,
    required String targetKey,
  }) async {
    _notes[serverId]?.remove(targetKey);
  }

  @override
  Future<Map<String, String>> loadCustomAppUrls(String serverId) async =>
      Map.unmodifiable(_customAppUrls[serverId] ?? const {});

  @override
  Future<void> saveCustomAppUrl({
    required String serverId,
    required String appName,
    required String url,
  }) async {
    _customAppUrls.putIfAbsent(serverId, () => {})[appName] = url.trim();
  }

  @override
  Future<void> deleteCustomAppUrl({
    required String serverId,
    required String appName,
  }) async {
    _customAppUrls[serverId]?.remove(appName);
  }

  @override
  Future<Map<String, dynamic>?> loadApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
  }) async {
    final cached = _apiCompatCaches['$serverId|$serverVersion|$contractFingerprint'];
    return cached != null ? Map<String, dynamic>.from(cached) : null;
  }

  @override
  Future<void> saveApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
    required Map<String, dynamic> summaryJson,
  }) async {
    _apiCompatCaches['$serverId|$serverVersion|$contractFingerprint'] =
        Map<String, dynamic>.from(summaryJson);
  }

  @override
  Future<void> deleteServerData(String serverId) async {
    final removed = _backups.remove(serverId) ?? const [];
    for (final b in removed) {
      _backupBytes.remove(b.id);
    }
    _snapshots.remove(serverId);
    _notes.remove(serverId);
    _customAppUrls.remove(serverId);
    _apiCompatCaches.removeWhere((k, _) => k.startsWith('$serverId|'));
  }

  @override
  Future<String?> resolveServerVaultDirectoryPath(String serverId) async =>
      null;
}
