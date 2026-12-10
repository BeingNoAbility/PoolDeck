import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' hide Hmac;
import 'package:path_provider/path_provider.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';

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
}

/// File-backed Config Vault using pure `dart:io` + AES-256-GCM at-rest
/// encryption for backups containing TrueNAS secrets (`secretseed`/`pool_keys`).
class LocalFileConfigVaultService implements ConfigVaultService {
  LocalFileConfigVaultService({
    Directory? rootDirectory,
    this.masterKeyProvider,
    this.isVolatileKeyProvider,
  }) : _rootOverride = rootDirectory;

  static const List<int> _encMagicV1 = [0x50, 0x44, 0x56, 0x31]; // 'PDV1'
  static const List<int> _encMagicV2 = [0x50, 0x44, 0x56, 0x32]; // 'PDV2' (AAD)
  static final AesGcm _aesGcm = AesGcm.with256bits();

  final Directory? _rootOverride;
  final Future<List<int>> Function()? masterKeyProvider;
  final bool Function()? isVolatileKeyProvider;
  Directory? _cachedBaseDir;

  static void _chmodPosix(String path, String mode) {
    // Android internal app storage (/data/user/0/<pkg>/files) is already 0700
    // UID/SELinux isolated by the kernel; avoid spawning chmod per write there.
    if (Platform.isWindows || Platform.isAndroid) return;
    try {
      Process.runSync('chmod', [mode, path]);
    } catch (_) {
      // Ignore only if chmod binary is unavailable in a minimal container.
    }
  }

  static void _ensurePrivateDir(Directory dir) {
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _chmodPosix(dir.path, '0700');
  }

  static int _atomicWriteSeq = 0;

  static Future<void> _writePrivateString(File file, String contents) async {
    await _writePrivateBytes(file, utf8.encode(contents));
  }

  static Future<void> _writePrivateBytes(File file, List<int> bytes) async {
    final seq = ++_atomicWriteSeq;
    final tmp = File(
      '${file.path}.tmp.${DateTime.now().microsecondsSinceEpoch}.$seq',
    );
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      _chmodPosix(tmp.path, '0600');
      await tmp.rename(file.path);
    } catch (_) {
      try {
        if (tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
      rethrow;
    }
    _chmodPosix(file.path, '0600');
  }

  /// Resolves a writable default directory for user-initiated backup exports
  /// across Desktop (Desktop / HOME), Android (app external files / documents),
  /// and iOS (app documents).
  static Future<String> resolveDefaultExportDirectory() async {
    if (Platform.isAndroid) {
      try {
        final ext = await getExternalStorageDirectory();
        if (ext != null) return ext.path;
      } catch (_) {}
      try {
        return (await getApplicationDocumentsDirectory()).path;
      } catch (_) {}
      return (await getApplicationSupportDirectory()).path;
    }
    if (Platform.isIOS) {
      return (await getApplicationDocumentsDirectory()).path;
    }
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        '';
    if (home.isNotEmpty) {
      final desktopDir = Directory('$home${Platform.pathSeparator}Desktop');
      if (desktopDir.existsSync()) return desktopDir.path;
      return home;
    }
    try {
      return (await getApplicationDocumentsDirectory()).path;
    } catch (_) {
      return '';
    }
  }

  Future<Directory> _baseDir() async {
    if (_cachedBaseDir != null) {
      _ensurePrivateDir(_cachedBaseDir!);
      return _cachedBaseDir!;
    }
    final base = _rootOverride ?? await _resolveDefaultBaseDir();
    if (_rootOverride == null && !Platform.isAndroid && !Platform.isIOS) {
      // Ensure ~/.pooldeck itself is also 0700 before creating config_vault.
      _ensurePrivateDir(base.parent);
    }
    _ensurePrivateDir(base);
    _cachedBaseDir = base;
    return base;
  }

  static void _restrictWindowsAcl(String path) {
    if (!Platform.isWindows) return;
    final user = Platform.environment['USERNAME'];
    if (user == null || user.trim().isEmpty) return;
    try {
      Process.runSync('icacls', [
        path,
        '/inheritance:r',
        '/grant:r',
        '$user:(R,W)',
      ]);
    } catch (_) {
      // Best-effort NTFS ACL hardening if icacls is unavailable.
    }
  }

  Future<Directory> _serverDir(String serverId) async {
    // Strip dots too so serverId can NEVER be '.' or '..' or traverse parents.
    final cleaned =
        serverId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_').trim();
    final safeId = (cleaned.isEmpty || cleaned == '.' || cleaned == '..')
        ? 'srv_${sha256.convert(utf8.encode(serverId)).toString().substring(0, 16)}'
        : cleaned;
    final base = await _baseDir();
    final baseAbs = base.absolute.path;
    final dir = Directory('$baseAbs${Platform.pathSeparator}$safeId');
    final dirAbs = dir.absolute.path;
    if (!dirAbs.startsWith('$baseAbs${Platform.pathSeparator}')) {
      throw StateError('Refusing ConfigVault path outside vault root.');
    }
    _ensurePrivateDir(dir);
    return dir;
  }

  Future<Directory> _resolveDefaultBaseDir() async {
    // On mobile platforms (Android/iOS), HOME is unset or read-only rootfs;
    // always store inside the OS-enforced private application support sandbox.
    if (Platform.isAndroid || Platform.isIOS) {
      final support = await getApplicationSupportDirectory();
      return Directory(
        '${support.path}${Platform.pathSeparator}config_vault',
      );
    }
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'];
    if (home != null && home.trim().isNotEmpty) {
      return Directory(
        '$home${Platform.pathSeparator}.pooldeck${Platform.pathSeparator}config_vault',
      );
    }
    // Sandboxed desktop fallback (e.g. Flatpak/Snap without HOME): still uses
    // the private app-support directory and NEVER falls back to /tmp.
    try {
      final support = await getApplicationSupportDirectory();
      return Directory(
        '${support.path}${Platform.pathSeparator}config_vault',
      );
    } catch (_) {
      throw StateError(
        'Unable to locate private home or app-support directory; '
        'refusing to store TrueNAS config backups in a shared temp directory.',
      );
    }
  }

  Future<List<int>> _resolveMasterKey() async {
    if (masterKeyProvider != null) {
      return masterKeyProvider!();
    }
    // Standalone fallback (e.g. unit tests without Keychain): keep a 0600 key
    // inside the private vault root rather than skipping encryption.
    final base = await _baseDir();
    final keyFile = File('${base.path}${Platform.pathSeparator}.vault.key');
    if (keyFile.existsSync()) {
      final decoded = base64Decode((await keyFile.readAsString()).trim());
      if (decoded.length == 32) return decoded;
    }
    final rng = Random.secure();
    final key = List<int>.generate(32, (_) => rng.nextInt(256));
    await _writePrivateString(keyFile, base64Encode(key));
    return key;
  }

  bool _hasMagic(List<int> raw, List<int> magic) =>
      raw.length >= 32 &&
      raw[0] == magic[0] &&
      raw[1] == magic[1] &&
      raw[2] == magic[2] &&
      raw[3] == magic[3];

  Future<List<int>> _encryptBytes(
    List<int> plaintext, {
    required String serverId,
    required String backupId,
  }) async {
    if (isVolatileKeyProvider?.call() == true) {
      throw StateError(
        'OS Keychain is unavailable (volatile memory session). Refusing to '
        'encrypt a secret backup with an ephemeral key that cannot be decrypted '
        'after restarting PoolDeck.',
      );
    }
    final keyBytes = await _resolveMasterKey();
    if (isVolatileKeyProvider?.call() == true) {
      throw StateError(
        'OS Keychain fell back to volatile memory while loading the vault '
        'master key. Refusing to write an unrecoverable encrypted archive.',
      );
    }
    final secretKey = SecretKey(keyBytes);
    final nonce = _aesGcm.newNonce();
    final aad = utf8.encode('$serverId|$backupId');
    final box = await _aesGcm.encrypt(
      plaintext,
      secretKey: secretKey,
      nonce: nonce,
      aad: aad,
    );
    return <int>[
      ..._encMagicV2,
      ...box.nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ];
  }

  Future<List<int>> _decryptBytes(
    List<int> raw, {
    required String serverId,
    required String backupId,
    required bool expectEncrypted,
  }) async {
    final isV2 = _hasMagic(raw, _encMagicV2);
    final isV1 = !isV2 && _hasMagic(raw, _encMagicV1);
    if (!isV2 && !isV1) {
      if (expectEncrypted) {
        throw StateError(
          'Encrypted backup archive "$backupId" is missing a valid PDV1/PDV2 '
          'authentication header; refusing silent plaintext fallback.',
        );
      }
      return raw;
    }
    final keyBytes = await _resolveMasterKey();
    final secretKey = SecretKey(keyBytes);
    final nonce = raw.sublist(4, 16);
    final mac = Mac(raw.sublist(raw.length - 16));
    final cipherText = raw.sublist(16, raw.length - 16);
    return _aesGcm.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: mac),
      secretKey: secretKey,
      aad: isV2 ? utf8.encode('$serverId|$backupId') : const <int>[],
    );
  }

  Future<File> _backupsIndexFile(String serverId) async => File(
        '${(await _serverDir(serverId)).path}${Platform.pathSeparator}backups.json',
      );

  Future<File> _snapshotsFile(String serverId) async => File(
        '${(await _serverDir(serverId)).path}${Platform.pathSeparator}audit_snapshots.json',
      );

  Future<File> _notesFile(String serverId) async => File(
        '${(await _serverDir(serverId)).path}${Platform.pathSeparator}notes.json',
      );

  Future<File> _customAppUrlsFile(String serverId) async => File(
        '${(await _serverDir(serverId)).path}${Platform.pathSeparator}custom_app_urls.json',
      );

  Future<File> _apiCompatCacheFile(String serverId) async => File(
        '${(await _serverDir(serverId)).path}${Platform.pathSeparator}api_compat_cache.json',
      );

  Future<String> _computeBackupsIndexHmac(
    String serverId,
    String canonicalRecordsJson,
  ) async {
    final masterKey = await _resolveMasterKey();
    final macKey = sha256.convert([
      ...masterKey,
      ...utf8.encode('|pooldeck-vault-index-v1|$serverId'),
    ]).bytes;
    final hmac = Hmac(sha256, macKey);
    return hmac.convert(utf8.encode(canonicalRecordsJson)).toString();
  }

  static bool _constantTimeHexEquals(String a, String b) {
    final aBytes = utf8.encode(a.toLowerCase());
    final bBytes = utf8.encode(b.toLowerCase());
    if (aBytes.length != bBytes.length) return false;
    var diff = 0;
    for (var i = 0; i < aBytes.length; i++) {
      diff |= aBytes[i] ^ bBytes[i];
    }
    return diff == 0;
  }

  Future<void> _saveBackupsIndex(
    String serverId,
    List<OfficialConfigBackupRecord> records,
  ) async {
    final listJson = records.map((e) => e.toJson()).toList(growable: false);
    final canonical = jsonEncode(listJson);
    String? mac;
    if (isVolatileKeyProvider?.call() != true) {
      try {
        mac = await _computeBackupsIndexHmac(serverId, canonical);
      } catch (_) {}
    }
    final envelope = mac != null
        ? <String, dynamic>{
            'version': 1,
            'hmac': mac,
            'records': listJson,
          }
        : listJson;
    await _writePrivateString(
      await _backupsIndexFile(serverId),
      const JsonEncoder.withIndent('  ').convert(envelope),
    );
  }

  @override
  Future<List<OfficialConfigBackupRecord>> loadBackups(String serverId) async {
    final file = await _backupsIndexFile(serverId);
    if (!file.existsSync()) return const [];
    final rawText = await file.readAsString();
    final decoded = jsonDecode(rawText);
    if (decoded is Map<String, dynamic> && decoded['records'] is List) {
      final recordsRaw = decoded['records'] as List<dynamic>;
      final storedHmac = decoded['hmac']?.toString().trim() ?? '';
      if (storedHmac.isNotEmpty) {
        final expectedHmac =
            await _computeBackupsIndexHmac(serverId, jsonEncode(recordsRaw));
        if (!_constantTimeHexEquals(storedHmac, expectedHmac)) {
          throw const ConfigVaultIntegrityException(
            'Config Vault backup index failed HMAC-SHA256 integrity check; '
            'refusing potentially tampered backup metadata.',
          );
        }
      }
      return recordsRaw
          .whereType<Map<String, dynamic>>()
          .map(OfficialConfigBackupRecord.fromJson)
          .toList();
    }
    if (decoded is List<dynamic>) {
      // Legacy unsigned list format — read gracefully and upgrade on next write.
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(OfficialConfigBackupRecord.fromJson)
          .toList();
    }
    return const [];
  }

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
    final dir = await _serverDir(serverId);
    final backupsDir =
        Directory('${dir.path}${Platform.pathSeparator}archives');
    _ensurePrivateDir(backupsDir);
    final safeFile =
        filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_').trim();
    final id =
        'bkp-${DateTime.now().microsecondsSinceEpoch}-${++_atomicWriteSeq}';
    final shouldEncrypt = includesSecretSeed || includesPoolKeys;
    final diskName = shouldEncrypt ? '${id}_$safeFile.pdenc' : '${id}_$safeFile';
    final outFile = File('${backupsDir.path}${Platform.pathSeparator}$diskName');

    final digest = sha256.convert(bytes).toString();
    final payload = shouldEncrypt
        ? await _encryptBytes(bytes, serverId: serverId, backupId: id)
        : bytes;
    await _writePrivateBytes(outFile, payload);

    final record = OfficialConfigBackupRecord(
      id: id,
      serverId: serverId,
      hostname: hostname,
      truenasVersion: truenasVersion,
      filename: filename,
      localPath: outFile.path,
      sizeBytes: bytes.length,
      sha256Hex: digest,
      includesSecretSeed: includesSecretSeed,
      includesPoolKeys: includesPoolKeys,
      createdAt: DateTime.now(),
      isEncrypted: shouldEncrypt,
      note: note,
    );

    final existing = (await loadBackups(serverId)).toList();
    existing.insert(0, record);
    await _saveBackupsIndex(serverId, existing);
    return record;
  }

  @override
  Future<void> updateBackupNote({
    required String serverId,
    required String backupId,
    required String note,
  }) async {
    final existing = (await loadBackups(serverId)).toList();
    for (var i = 0; i < existing.length; i++) {
      if (existing[i].id == backupId) {
        existing[i] = existing[i].copyWith(note: note);
      }
    }
    await _saveBackupsIndex(serverId, existing);
  }

  @override
  Future<List<int>> readOfficialBackupBytes({
    required String serverId,
    required String backupId,
  }) async {
    final backups = await loadBackups(serverId);
    final record = backups.where((b) => b.id == backupId).firstOrNull;
    if (record == null) {
      throw StateError('Backup record $backupId not found in Config Vault.');
    }
    final file = File(record.localPath);
    if (!file.existsSync()) {
      throw FileSystemException(
        'Backup archive missing on disk',
        record.localPath,
      );
    }
    final raw = await file.readAsBytes();
    final plaintext = record.isEncrypted
        ? await _decryptBytes(
            raw,
            serverId: serverId,
            backupId: backupId,
            expectEncrypted: true,
          )
        : raw;
    if (record.sha256Hex.trim().isNotEmpty) {
      final actualSha = sha256.convert(plaintext).toString();
      if (!_constantTimeHexEquals(actualSha, record.sha256Hex.trim())) {
        throw ConfigVaultIntegrityException(
          'Backup archive "$backupId" failed SHA-256 integrity verification '
          '(expected ${record.sha256Hex.substring(0, 12)}…, got ${actualSha.substring(0, 12)}…).',
        );
      }
    }
    return plaintext;
  }

  @override
  Future<File> exportOfficialBackup({
    required String serverId,
    required String backupId,
    required String destinationPath,
  }) async {
    final backups = await loadBackups(serverId);
    final record = backups.where((b) => b.id == backupId).firstOrNull;
    if (record == null) {
      throw StateError('Backup record $backupId not found in Config Vault.');
    }
    final plaintext = await readOfficialBackupBytes(
      serverId: serverId,
      backupId: backupId,
    );
    final outFile = File(destinationPath);
    if (!outFile.parent.existsSync()) {
      outFile.parent.createSync(recursive: true);
    }
    final containsSecrets = record.includesSecretSeed || record.includesPoolKeys;
    if (containsSecrets && !Platform.isWindows && !Platform.isAndroid) {
      // Stage inside a private 0700 directory with 0600 permissions before
      // moving/copying to minimize umask TOCTOU exposure on shared desktops.
      final stagingDir = Directory(
        '${(await _serverDir(serverId)).path}${Platform.pathSeparator}.export_stage',
      );
      _ensurePrivateDir(stagingDir);
      final staged = File(
        '${stagingDir.path}${Platform.pathSeparator}exp_${DateTime.now().microsecondsSinceEpoch}_${++_atomicWriteSeq}',
      );
      try {
        await _writePrivateBytes(staged, plaintext);
        try {
          await staged.rename(outFile.path);
        } catch (_) {
          // Cross-filesystem move fallback (e.g. USB drive): write then tighten perms.
          await outFile.writeAsBytes(plaintext, flush: true);
          _chmodPosix(outFile.path, '0600');
          if (staged.existsSync()) staged.deleteSync();
        }
      } catch (_) {
        try {
          if (staged.existsSync()) staged.deleteSync();
        } catch (_) {}
        rethrow;
      }
    } else {
      await outFile.writeAsBytes(plaintext, flush: true);
      if (containsSecrets) {
        _chmodPosix(outFile.path, '0600');
        _restrictWindowsAcl(outFile.path);
      }
    }
    return outFile;
  }

  @override
  Future<void> deleteBackup({
    required String serverId,
    required String backupId,
  }) async {
    final existing = (await loadBackups(serverId)).toList();
    final target = existing.where((b) => b.id == backupId).firstOrNull;
    if (target != null) {
      final file = File(target.localPath);
      if (file.existsSync()) {
        await file.delete();
      }
    }
    existing.removeWhere((b) => b.id == backupId);
    await _saveBackupsIndex(serverId, existing);
  }

  @override
  Future<List<ConfigAuditSnapshot>> loadAuditSnapshots(String serverId) async {
    final file = await _snapshotsFile(serverId);
    if (!file.existsSync()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ConfigAuditSnapshot.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveAuditSnapshot(ConfigAuditSnapshot snapshot) async {
    final existing = (await loadAuditSnapshots(snapshot.serverId)).toList();
    existing.insert(0, snapshot);
    // Keep most recent 30 audit snapshots locally
    final trimmed = existing.take(30).toList();
    await _writePrivateString(
      await _snapshotsFile(snapshot.serverId),
      const JsonEncoder.withIndent('  ')
          .convert(trimmed.map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<Map<String, ConfigNoteEntry>> loadNotes(String serverId) async {
    final file = await _notesFile(serverId);
    if (!file.existsSync()) return const {};
    try {
      final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(
          k,
          ConfigNoteEntry.fromJson(Map<String, dynamic>.from(v as Map)),
        ),
      );
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> saveNote({
    required String serverId,
    required ConfigNoteEntry entry,
  }) async {
    final notes = Map<String, ConfigNoteEntry>.from(await loadNotes(serverId));
    notes[entry.targetKey] = entry;
    await _writePrivateString(
      await _notesFile(serverId),
      const JsonEncoder.withIndent('  ')
          .convert(notes.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  @override
  Future<void> deleteNote({
    required String serverId,
    required String targetKey,
  }) async {
    final notes = Map<String, ConfigNoteEntry>.from(await loadNotes(serverId));
    notes.remove(targetKey);
    await _writePrivateString(
      await _notesFile(serverId),
      const JsonEncoder.withIndent('  ')
          .convert(notes.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  @override
  Future<Map<String, String>> loadCustomAppUrls(String serverId) async {
    final file = await _customAppUrlsFile(serverId);
    if (!file.existsSync()) return const {};
    try {
      final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> saveCustomAppUrl({
    required String serverId,
    required String appName,
    required String url,
  }) async {
    final map = Map<String, String>.from(await loadCustomAppUrls(serverId));
    map[appName] = url.trim();
    await _writePrivateString(
      await _customAppUrlsFile(serverId),
      const JsonEncoder.withIndent('  ').convert(map),
    );
  }

  @override
  Future<void> deleteCustomAppUrl({
    required String serverId,
    required String appName,
  }) async {
    final map = Map<String, String>.from(await loadCustomAppUrls(serverId));
    map.remove(appName);
    await _writePrivateString(
      await _customAppUrlsFile(serverId),
      const JsonEncoder.withIndent('  ').convert(map),
    );
  }

  @override
  Future<Map<String, dynamic>?> loadApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
  }) async {
    final file = await _apiCompatCacheFile(serverId);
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
    } catch (_) {
      return null;
    }
  }

  @override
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
    await _writePrivateString(
      await _apiCompatCacheFile(serverId),
      jsonEncode(payload),
    );
  }
}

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
}
