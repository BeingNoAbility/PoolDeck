import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' hide Hmac;
import 'package:path_provider/path_provider.dart';
import 'package:pooldeck/data/services/os_bridge/config_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/local_file_config_vault_metadata.dart';
import 'package:pooldeck/data/services/os_bridge/vault_read_result.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';

/// File-backed Config Vault using pure `dart:io` + AES-256-GCM at-rest
/// encryption for backups containing TrueNAS secrets (`secretseed`/`pool_keys`).
class LocalFileConfigVaultService implements ConfigVaultService {
  LocalFileConfigVaultService({
    Directory? rootDirectory,
    this.masterKeyProvider,
    this.isVolatileKeyProvider,
  }) : _rootOverride = rootDirectory;

  late final LocalConfigVaultMetadataStore _metadata =
      LocalConfigVaultMetadataStore(
    resolveServerDir: _serverDir,
    withServerLock: _withServerLock,
    writePrivateString: _writePrivateString,
  );

  static const List<int> _encMagicV2 = [0x50, 0x44, 0x56, 0x32]; // 'PDV2' (AAD)
  static final AesGcm _aesGcm = AesGcm.with256bits();

  final Directory? _rootOverride;
  final Future<List<int>> Function()? masterKeyProvider;
  final bool Function()? isVolatileKeyProvider;
  Directory? _cachedBaseDir;
  final Map<String, Future<void>> _serverWriteLocks = {};

  static final RegExp _safeArchiveFileNameRe = RegExp(r'^[a-zA-Z0-9._-]+$');
  static final RegExp _sha256HexRe = RegExp(r'^[0-9a-fA-F]{64}$');

  /// Deterministic lowercase collision-free directory name for [serverId].
  ///
  /// Lowercase ASCII + 128-bit SHA-256 hex suffix eliminates `.`/`:` collisions
  /// AND macOS APFS / Windows NTFS case-folding collisions while remaining
  /// immune to Windows reserved names (`CON`, `NUL`, `PRN`) and `..` traversal.
  static String serverDirNameFor(String serverId) {
    final slugRaw = serverId
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final slug = slugRaw.isEmpty
        ? 'srv'
        : (slugRaw.length > 24 ? slugRaw.substring(0, 24) : slugRaw);
    final digest =
        sha256.convert(utf8.encode(serverId)).toString().substring(0, 32);
    return '${slug}_$digest';
  }

  Future<T> _withServerLock<T>(
    String serverId,
    Future<T> Function() action,
  ) {
    final prev = _serverWriteLocks[serverId] ?? Future<void>.value();
    final completer = Completer<void>();
    final next = completer.future;
    _serverWriteLocks[serverId] = next;
    return prev.then((_) => action()).whenComplete(() {
      if (!completer.isCompleted) completer.complete();
      if (identical(_serverWriteLocks[serverId], next)) {
        _serverWriteLocks.remove(serverId);
      }
    });
  }

  static Future<void> _ensurePrivateDir(Directory dir) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
      await chmodPosixPath(dir.path, '0700');
      await restrictWindowsAclPath(dir.path, isDirectory: true);
    }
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
      await chmodPosixPath(tmp.path, '0600');
      await restrictWindowsAclPath(tmp.path);
      await tmp.rename(file.path);
    } catch (_) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } on FileSystemException catch (e) {
        developer.log(
          'Best-effort temp file cleanup failed for "${tmp.path}".',
          name: 'pooldeck.config_vault',
          error: e,
        );
      }
      rethrow;
    }
    await chmodPosixPath(file.path, '0600');
    await restrictWindowsAclPath(file.path);
  }

  /// Resolves a writable default directory for user-initiated backup exports
  /// across Desktop (Desktop / HOME), Android (app external files / documents),
  /// and iOS (app documents).
  static Future<String> resolveDefaultExportDirectory() async {
    if (Platform.isAndroid) {
      try {
        final ext = await getExternalStorageDirectory();
        if (ext != null) return ext.path;
      } catch (e) {
        developer.log(
          'External storage dir unavailable; falling back.',
          name: 'pooldeck.config_vault',
          error: e,
        );
      }
      try {
        return (await getApplicationDocumentsDirectory()).path;
      } catch (e) {
        developer.log(
          'App documents dir unavailable; falling back to app support dir.',
          name: 'pooldeck.config_vault',
          error: e,
        );
      }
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

  Future<Directory> _baseDir({bool create = true}) async {
    if (_cachedBaseDir != null) {
      if (create) await _ensurePrivateDir(_cachedBaseDir!);
      return _cachedBaseDir!;
    }
    final base = _rootOverride ?? await _resolveDefaultBaseDir();
    if (create) {
      if (_rootOverride == null && !Platform.isAndroid && !Platform.isIOS) {
        // Ensure ~/.pooldeck itself is also 0700 before creating config_vault.
        await _ensurePrivateDir(base.parent);
      }
      await _ensurePrivateDir(base);
    }
    _cachedBaseDir = base;
    return base;
  }

  Future<Directory> _serverDir(String serverId, {bool create = true}) async {
    final safeId = serverDirNameFor(serverId);
    final base = await _baseDir(create: create);
    final baseAbs = base.absolute.path;
    final dir = Directory('$baseAbs${Platform.pathSeparator}$safeId');
    final dirAbs = dir.absolute.path;
    if (!dirAbs.startsWith('$baseAbs${Platform.pathSeparator}')) {
      throw StateError('Refusing ConfigVault path outside vault root.');
    }
    if (create) {
      await _ensurePrivateDir(dir);
    }
    return dir;
  }

  Future<File> _resolveContainedArchiveFile(
    String serverId,
    OfficialConfigBackupRecord record,
  ) async {
    final serverDir = await _serverDir(serverId, create: false);
    final archivesDir =
        Directory('${serverDir.path}${Platform.pathSeparator}archives');
    final explicitName = record.archiveFileName.trim();
    final String candidateName;
    if (explicitName.isNotEmpty) {
      candidateName = explicitName;
    } else {
      // Legacy index record without archiveFileName: enforce strict parent containment
      // on `localPath` before extracting its basename so forged paths are rejected.
      final rawLocal = record.localPath.trim();
      if (rawLocal.isEmpty) {
        throw const ConfigVaultIntegrityException(
          'Backup record is missing a valid archive path.',
        );
      }
      final sep = Platform.pathSeparator;
      final expectedPrefix = '${archivesDir.absolute.path}$sep';
      final rawAbs = File(rawLocal).absolute.path;
      if (!rawAbs.startsWith(expectedPrefix)) {
        throw const ConfigVaultIntegrityException(
          'Backup archive path escapes Config Vault archives directory.',
        );
      }
      candidateName = rawAbs.substring(expectedPrefix.length);
    }

    if (candidateName.isEmpty ||
        candidateName == '.' ||
        candidateName == '..' ||
        candidateName.contains('/') ||
        candidateName.contains(r'\') ||
        !_safeArchiveFileNameRe.hasMatch(candidateName)) {
      throw const ConfigVaultIntegrityException(
        'Backup archive filename contains disallowed path characters.',
      );
    }

    final file =
        File('${archivesDir.absolute.path}${Platform.pathSeparator}$candidateName');
    if (archivesDir.existsSync()) {
      final canonicalArchives = archivesDir.resolveSymbolicLinksSync();
      final sep = Platform.pathSeparator;
      if (file.existsSync()) {
        final canonicalTarget = file.resolveSymbolicLinksSync();
        if (!canonicalTarget.startsWith('$canonicalArchives$sep')) {
          throw const ConfigVaultIntegrityException(
            'Backup archive resolved outside Config Vault archives directory.',
          );
        }
      }
    }
    return file;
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
      throw ConfigVaultKeychainUnavailableException(
        'OS Keychain is unavailable (volatile memory session). Refusing to '
        'encrypt a secret backup with an ephemeral key that cannot be decrypted '
        'after restarting PoolDeck.',
      );
    }
    final keyBytes = await _resolveMasterKey();
    if (isVolatileKeyProvider?.call() == true) {
      throw ConfigVaultKeychainUnavailableException(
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
    if (!isV2) {
      if (expectEncrypted) {
        throw StateError(
          'Encrypted backup archive "$backupId" is missing a valid PDV2 '
          'authentication header; refusing silent plaintext or unauthenticated fallback.',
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
      aad: utf8.encode('$serverId|$backupId'),
    );
  }

  Future<File> _backupsIndexFile(String serverId, {bool create = true}) async =>
      File(
        '${(await _serverDir(serverId, create: create)).path}${Platform.pathSeparator}backups.json',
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
    if (isVolatileKeyProvider?.call() == true) {
      throw ConfigVaultKeychainUnavailableException(
        'OS Keychain is unavailable; refusing to write an unsigned Config Vault backup index.',
      );
    }
    final listJson = records.map((e) => e.toJson()).toList(growable: false);
    final canonical = jsonEncode(listJson);
    final String hmacHex;
    try {
      hmacHex = await _computeBackupsIndexHmac(serverId, canonical);
    } on VaultUnavailableException catch (e) {
      throw ConfigVaultKeychainUnavailableException(
        'OS Keychain is unavailable; refusing to write an unsigned Config Vault backup index.',
        cause: e,
      );
    }
    if (isVolatileKeyProvider?.call() == true) {
      throw ConfigVaultKeychainUnavailableException(
        'OS Keychain fell back to volatile memory; refusing to write an unsigned Config Vault backup index.',
      );
    }
    final envelope = <String, dynamic>{
      'version': 1,
      'hmac': hmacHex,
      'records': listJson,
    };
    await _writePrivateString(
      await _backupsIndexFile(serverId),
      const JsonEncoder.withIndent('  ').convert(envelope),
    );
  }

  @override
  Future<List<OfficialConfigBackupRecord>> loadBackups(String serverId) async {
    final file = await _backupsIndexFile(serverId, create: false);
    if (!file.existsSync()) return const [];
    if (isVolatileKeyProvider?.call() == true) {
      throw ConfigVaultKeychainUnavailableException(
        'OS Keychain is unavailable; cannot verify Config Vault backup index signature.',
      );
    }
    final rawText = await file.readAsString();
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawText);
    } on FormatException {
      throw const ConfigVaultIntegrityException(
        'Config Vault backup index contains malformed JSON; refusing potentially tampered metadata.',
      );
    }
    if (decoded is! Map<String, dynamic> || decoded['records'] is! List) {
      throw const ConfigVaultIntegrityException(
        'Config Vault backup index is missing the signed envelope structure; '
        'refusing potentially tampered or downgraded backup metadata.',
      );
    }
    final recordsRaw = decoded['records'] as List<dynamic>;
    final storedHmac = decoded['hmac']?.toString().trim() ?? '';
    if (storedHmac.isEmpty) {
      throw const ConfigVaultIntegrityException(
        'Config Vault backup index is missing required HMAC-SHA256 signature; '
        'refusing potentially tampered backup metadata.',
      );
    }
    final String expectedHmac;
    try {
      expectedHmac =
          await _computeBackupsIndexHmac(serverId, jsonEncode(recordsRaw));
    } on VaultUnavailableException catch (e) {
      throw ConfigVaultKeychainUnavailableException(
        'OS Keychain is unavailable; cannot verify Config Vault backup index signature.',
        cause: e,
      );
    }
    if (isVolatileKeyProvider?.call() == true) {
      throw ConfigVaultKeychainUnavailableException(
        'OS Keychain fell back to volatile memory; cannot verify Config Vault backup index signature.',
      );
    }
    if (!_constantTimeHexEquals(storedHmac, expectedHmac)) {
      throw const ConfigVaultIntegrityException(
        'Config Vault backup index failed HMAC-SHA256 integrity check; '
        'refusing potentially tampered backup metadata.',
      );
    }
    return recordsRaw
        .whereType<Map<String, dynamic>>()
        .map(OfficialConfigBackupRecord.fromJson)
        .toList();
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
  }) =>
      _withServerLock(serverId, () async {
        final shouldEncrypt = includesSecretSeed || includesPoolKeys;
        if (!shouldEncrypt && isVolatileKeyProvider?.call() == true) {
          throw ConfigVaultKeychainUnavailableException(
            'OS Keychain is unavailable; refusing to save an unsigned Config Vault backup.',
          );
        }
        final id =
            'bkp-${DateTime.now().microsecondsSinceEpoch}-${++_atomicWriteSeq}';
        final digest = sha256.convert(bytes).toString();
        // Encrypt (and validate non-volatile Keychain) BEFORE creating dirs/files.
        final payload = shouldEncrypt
            ? await _encryptBytes(bytes, serverId: serverId, backupId: id)
            : bytes;

        final dir = await _serverDir(serverId);
        final backupsDir =
            Directory('${dir.path}${Platform.pathSeparator}archives');
        await _ensurePrivateDir(backupsDir);
        final safeFileRaw =
            filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_').trim();
        final safeFile =
            (safeFileRaw.isEmpty || safeFileRaw == '.' || safeFileRaw == '..')
                ? 'backup.tar'
                : safeFileRaw;
        final diskName =
            shouldEncrypt ? '${id}_$safeFile.pdenc' : '${id}_$safeFile';
        final outFile =
            File('${backupsDir.path}${Platform.pathSeparator}$diskName');

        await _writePrivateBytes(outFile, payload);

        final record = OfficialConfigBackupRecord(
          id: id,
          serverId: serverId,
          hostname: hostname,
          truenasVersion: truenasVersion,
          filename: filename,
          localPath: outFile.path,
          archiveFileName: diskName,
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
      });

  @override
  Future<void> updateBackupNote({
    required String serverId,
    required String backupId,
    required String note,
  }) =>
      _withServerLock(serverId, () async {
        final existing = (await loadBackups(serverId)).toList();
        for (var i = 0; i < existing.length; i++) {
          if (existing[i].id == backupId) {
            existing[i] = existing[i].copyWith(note: note);
          }
        }
        await _saveBackupsIndex(serverId, existing);
      });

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
    final expectedSha = record.sha256Hex.trim();
    if (!_sha256HexRe.hasMatch(expectedSha)) {
      throw ConfigVaultIntegrityException(
        'Backup archive "$backupId" is missing a valid SHA-256 digest.',
      );
    }
    final file = await _resolveContainedArchiveFile(serverId, record);
    if (!file.existsSync()) {
      throw FileSystemException(
        'Backup archive missing on disk',
        file.path,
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
    final actualSha = sha256.convert(plaintext).toString();
    if (!_constantTimeHexEquals(actualSha, record.sha256Hex.trim())) {
      throw ConfigVaultIntegrityException(
        'Backup archive "$backupId" failed SHA-256 integrity verification '
        '(expected ${expectedSha.substring(0, 12)}…, got ${actualSha.substring(0, 12)}…).',
      );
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
    return writeExportedBackupFile(
      serverId: serverId,
      destinationPath: destinationPath,
      bytes: plaintext,
      containsSecrets: record.includesSecretSeed || record.includesPoolKeys,
    );
  }

  @override
  Future<File> writeExportedBackupFile({
    required String serverId,
    required String destinationPath,
    required List<int> bytes,
    required bool containsSecrets,
  }) async {
    final outFile = File(destinationPath);
    if (!outFile.parent.existsSync()) {
      outFile.parent.createSync(recursive: true);
    }
    if (!containsSecrets) {
      await outFile.writeAsBytes(bytes, flush: true);
      return outFile;
    }
    if (!Platform.isWindows && !Platform.isAndroid) {
      // Stage inside a private 0700 directory with 0600 permissions before
      // moving/copying to minimize umask TOCTOU exposure on shared desktops.
      final stagingDir = Directory(
        '${(await _serverDir(serverId)).path}${Platform.pathSeparator}.export_stage',
      );
      await _ensurePrivateDir(stagingDir);
      final staged = File(
        '${stagingDir.path}${Platform.pathSeparator}exp_${DateTime.now().microsecondsSinceEpoch}_${++_atomicWriteSeq}',
      );
      try {
        await _writePrivateBytes(staged, bytes);
        try {
          await staged.rename(outFile.path);
        } on FileSystemException {
          // Cross-filesystem move fallback (e.g. USB drive): write then tighten perms.
          await outFile.writeAsBytes(bytes, flush: true);
          await chmodPosixPath(outFile.path, '0600');
          if (await staged.exists()) await staged.delete();
        }
      } catch (_) {
        try {
          if (await staged.exists()) await staged.delete();
        } on FileSystemException catch (e) {
          developer.log(
            'Best-effort staged export cleanup failed for "${staged.path}".',
            name: 'pooldeck.config_vault',
            error: e,
          );
        }
        rethrow;
      }
    } else {
      await outFile.writeAsBytes(bytes, flush: true);
      await chmodPosixPath(outFile.path, '0600');
      await restrictWindowsAclPath(outFile.path);
    }
    return outFile;
  }

  @override
  Future<void> deleteBackup({
    required String serverId,
    required String backupId,
  }) =>
      _withServerLock(serverId, () async {
        final existing = (await loadBackups(serverId)).toList();
        final target = existing.where((b) => b.id == backupId).firstOrNull;
        if (target != null) {
          final file = await _resolveContainedArchiveFile(serverId, target);
          if (file.existsSync()) {
            await file.delete();
          }
        }
        existing.removeWhere((b) => b.id == backupId);
        await _saveBackupsIndex(serverId, existing);
      });

  @override
  Future<List<ConfigAuditSnapshot>> loadAuditSnapshots(String serverId) =>
      _metadata.loadAuditSnapshots(serverId);

  @override
  Future<void> saveAuditSnapshot(ConfigAuditSnapshot snapshot) =>
      _metadata.saveAuditSnapshot(snapshot);

  @override
  Future<Map<String, ConfigNoteEntry>> loadNotes(String serverId) =>
      _metadata.loadNotes(serverId);

  @override
  Future<void> saveNote({
    required String serverId,
    required ConfigNoteEntry entry,
  }) =>
      _metadata.saveNote(serverId: serverId, entry: entry);

  @override
  Future<void> deleteNote({
    required String serverId,
    required String targetKey,
  }) =>
      _metadata.deleteNote(serverId: serverId, targetKey: targetKey);

  @override
  Future<Map<String, String>> loadCustomAppUrls(String serverId) =>
      _metadata.loadCustomAppUrls(serverId);

  @override
  Future<void> saveCustomAppUrl({
    required String serverId,
    required String appName,
    required String url,
  }) =>
      _metadata.saveCustomAppUrl(serverId: serverId, appName: appName, url: url);

  @override
  Future<void> deleteCustomAppUrl({
    required String serverId,
    required String appName,
  }) =>
      _metadata.deleteCustomAppUrl(serverId: serverId, appName: appName);

  @override
  Future<Map<String, dynamic>?> loadApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
  }) =>
      _metadata.loadApiCompatCache(
        serverId: serverId,
        serverVersion: serverVersion,
        contractFingerprint: contractFingerprint,
      );

  @override
  Future<void> saveApiCompatCache({
    required String serverId,
    required String serverVersion,
    required String contractFingerprint,
    required Map<String, dynamic> summaryJson,
  }) =>
      _metadata.saveApiCompatCache(
        serverId: serverId,
        serverVersion: serverVersion,
        contractFingerprint: contractFingerprint,
        summaryJson: summaryJson,
      );

  @override
  Future<void> deleteServerData(String serverId) =>
      _withServerLock(serverId, () async {
        final safeId = serverDirNameFor(serverId);
        final base = await _baseDir(create: false);
        final baseAbs = base.absolute.path;
        final dir = Directory('$baseAbs${Platform.pathSeparator}$safeId');
        final dirAbs = dir.absolute.path;
        if (!dirAbs.startsWith('$baseAbs${Platform.pathSeparator}')) return;
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

  @override
  Future<String?> resolveServerVaultDirectoryPath(String serverId) async {
    final dir = await _serverDir(serverId, create: false);
    return dir.path;
  }

  static List<String> buildWindowsIcaclsArgs(
    String path, {
    required String username,
    bool isDirectory = false,
  }) =>
      buildWindowsConfigVaultIcaclsArgs(
        path,
        username: username,
        isDirectory: isDirectory,
      );
}

