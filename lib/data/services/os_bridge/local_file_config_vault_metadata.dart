import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:pooldeck/domain/models/config_backup_models.dart';

/// Standalone collaborator persisting non-archive per-server metadata files
/// (`audit_snapshots.json`, `notes.json`, `custom_app_urls.json`, and
/// `api_compat_cache.json`) inside each server's Config Vault directory.
class LocalConfigVaultMetadataStore {
  LocalConfigVaultMetadataStore({
    required this.resolveServerDir,
    required this.withServerLock,
    required this.writePrivateString,
  });

  final Future<Directory> Function(String serverId, {bool create})
      resolveServerDir;
  final Future<T> Function<T>(String serverId, Future<T> Function() action)
      withServerLock;
  final Future<void> Function(File file, String contents) writePrivateString;

  Future<File> _fileFor(
    String serverId,
    String fileName, {
    bool create = true,
  }) async =>
      File(
        '${(await resolveServerDir(serverId, create: create)).path}${Platform.pathSeparator}$fileName',
      );

  Future<List<ConfigAuditSnapshot>> loadAuditSnapshots(String serverId) async {
    final file = await _fileFor(serverId, 'audit_snapshots.json', create: false);
    if (!file.existsSync()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ConfigAuditSnapshot.fromJson)
          .toList();
    } catch (e) {
      developer.log(
        'Failed to parse audit_snapshots.json for "$serverId"; returning empty list.',
        name: 'pooldeck.config_vault',
        error: e,
      );
      return const [];
    }
  }

  Future<void> saveAuditSnapshot(ConfigAuditSnapshot snapshot) =>
      withServerLock(snapshot.serverId, () async {
        final existing = (await loadAuditSnapshots(snapshot.serverId)).toList();
        existing.insert(0, snapshot);
        final trimmed = existing.take(30).toList();
        await writePrivateString(
          await _fileFor(snapshot.serverId, 'audit_snapshots.json'),
          const JsonEncoder.withIndent('  ')
              .convert(trimmed.map((e) => e.toJson()).toList()),
        );
      });

  Future<Map<String, ConfigNoteEntry>> loadNotes(String serverId) async {
    final file = await _fileFor(serverId, 'notes.json', create: false);
    if (!file.existsSync()) return const {};
    try {
      final decoded =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(
          k,
          ConfigNoteEntry.fromJson(Map<String, dynamic>.from(v as Map)),
        ),
      );
    } catch (e) {
      developer.log(
        'Failed to parse notes.json for "$serverId"; returning empty map.',
        name: 'pooldeck.config_vault',
        error: e,
      );
      return const {};
    }
  }

  Future<void> saveNote({
    required String serverId,
    required ConfigNoteEntry entry,
  }) =>
      withServerLock(serverId, () async {
        final notes =
            Map<String, ConfigNoteEntry>.from(await loadNotes(serverId));
        notes[entry.targetKey] = entry;
        await writePrivateString(
          await _fileFor(serverId, 'notes.json'),
          const JsonEncoder.withIndent('  ')
              .convert(notes.map((k, v) => MapEntry(k, v.toJson()))),
        );
      });

  Future<void> deleteNote({
    required String serverId,
    required String targetKey,
  }) =>
      withServerLock(serverId, () async {
        final notes =
            Map<String, ConfigNoteEntry>.from(await loadNotes(serverId));
        notes.remove(targetKey);
        await writePrivateString(
          await _fileFor(serverId, 'notes.json'),
          const JsonEncoder.withIndent('  ')
              .convert(notes.map((k, v) => MapEntry(k, v.toJson()))),
        );
      });

  Future<Map<String, String>> loadCustomAppUrls(String serverId) async {
    final file = await _fileFor(serverId, 'custom_app_urls.json', create: false);
    if (!file.existsSync()) return const {};
    try {
      final decoded =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (e) {
      developer.log(
        'Failed to parse custom_app_urls.json for "$serverId"; returning empty map.',
        name: 'pooldeck.config_vault',
        error: e,
      );
      return const {};
    }
  }

  Future<void> saveCustomAppUrl({
    required String serverId,
    required String appName,
    required String url,
  }) =>
      withServerLock(serverId, () async {
        final map = Map<String, String>.from(await loadCustomAppUrls(serverId));
        map[appName] = url.trim();
        await writePrivateString(
          await _fileFor(serverId, 'custom_app_urls.json'),
          const JsonEncoder.withIndent('  ').convert(map),
        );
      });

  Future<void> deleteCustomAppUrl({
    required String serverId,
    required String appName,
  }) =>
      withServerLock(serverId, () async {
        final map = Map<String, String>.from(await loadCustomAppUrls(serverId));
        map.remove(appName);
        await writePrivateString(
          await _fileFor(serverId, 'custom_app_urls.json'),
          const JsonEncoder.withIndent('  ').convert(map),
        );
      });

  Future<Map<String, dynamic>?> loadApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
  }) async {
    final file =
        await _fileFor(serverId, 'api_compat_cache.json', create: false);
    if (!file.existsSync()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      if (decoded['serverVersion']?.toString() != serverVersion) return null;
      if (decoded['contractFingerprint']?.toString() != contractFingerprint) {
        return null;
      }
      final summary = decoded['summary'];
      if (summary is! Map) return null;
      return Map<String, dynamic>.from(summary);
    } catch (e) {
      developer.log(
        'Failed to parse api_compat_cache.json for "$serverId".',
        name: 'pooldeck.config_vault',
        error: e,
      );
      return null;
    }
  }

  Future<void> saveApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
    required Map<String, dynamic> summaryJson,
  }) async {
    final payload = {
      'serverVersion': serverVersion,
      'contractFingerprint': contractFingerprint,
      'cachedAt': DateTime.now().toIso8601String(),
      'summary': summaryJson,
    };
    await writePrivateString(
      await _fileFor(serverId, 'api_compat_cache.json'),
      jsonEncode(payload),
    );
  }
}
