part of 'config_vault_service.dart';

/// File-backed Config Vault using pure `dart:io` + AES-256-GCM at-rest
/// encryption for backups containing TrueNAS secrets (`secretseed`/`pool_keys`).
class LocalFileConfigVaultService implements ConfigVaultService {
  LocalFileConfigVaultService({
    Directory? rootDirectory,
    this.masterKeyProvider,
    this.isVolatileKeyProvider,
  }) : _rootOverride = rootDirectory;

  static const List<int> _encMagicV2 = [0x50, 0x44, 0x56, 0x32]; // 'PDV2' (AAD)
  static final AesGcm _aesGcm = AesGcm.with256bits();

  final Directory? _rootOverride;
  final Future<List<int>> Function()? masterKeyProvider;
  final bool Function()? isVolatileKeyProvider;
  Directory? _cachedBaseDir;

  static Future<void> _chmodPosix(String path, String mode) async {
    // Android internal app storage (/data/user/0/<pkg>/files) is already 0700
    // UID/SELinux isolated by the kernel; avoid spawning chmod per write there.
    if (Platform.isWindows || Platform.isAndroid) return;
    try {
      await Process.run('chmod', [mode, path]);
    } on ProcessException {
      // Ignore only if chmod binary is unavailable in a minimal container.
    }
  }

  static Future<void> _ensurePrivateDir(Directory dir) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
      await _chmodPosix(dir.path, '0700');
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
      await _chmodPosix(tmp.path, '0600');
      await tmp.rename(file.path);
    } catch (_) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } on FileSystemException {
        // Best-effort temp cleanup.
      }
      rethrow;
    }
    await _chmodPosix(file.path, '0600');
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

  static Future<void> _restrictWindowsAcl(String path) async {
    if (!Platform.isWindows) return;
    final user = Platform.environment['USERNAME'];
    if (user == null || user.trim().isEmpty) return;
    try {
      await Process.run('icacls', [
        path,
        '/inheritance:r',
        '/grant:r',
        '$user:(R,W)',
      ]);
    } on ProcessException {
      // Best-effort NTFS ACL hardening if icacls is unavailable.
    }
  }

  Future<Directory> _serverDir(String serverId, {bool create = true}) async {
    // Strip dots too so serverId can NEVER be '.' or '..' or traverse parents.
    final cleaned =
        serverId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_').trim();
    final safeId = (cleaned.isEmpty || cleaned == '.' || cleaned == '..')
        ? 'srv_${sha256.convert(utf8.encode(serverId)).toString().substring(0, 16)}'
        : cleaned;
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

  Future<File> _snapshotsFile(String serverId, {bool create = true}) async =>
      File(
        '${(await _serverDir(serverId, create: create)).path}${Platform.pathSeparator}audit_snapshots.json',
      );

  Future<File> _notesFile(String serverId, {bool create = true}) async => File(
        '${(await _serverDir(serverId, create: create)).path}${Platform.pathSeparator}notes.json',
      );

  Future<File> _customAppUrlsFile(String serverId, {bool create = true}) async =>
      File(
        '${(await _serverDir(serverId, create: create)).path}${Platform.pathSeparator}custom_app_urls.json',
      );

  Future<File> _apiCompatCacheFile(
    String serverId, {
    bool create = true,
  }) async =>
      File(
        '${(await _serverDir(serverId, create: create)).path}${Platform.pathSeparator}api_compat_cache.json',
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
    final isVolatile = isVolatileKeyProvider?.call() == true;
    final envelope = <String, dynamic>{
      'version': 1,
      if (!isVolatile)
        'hmac': await _computeBackupsIndexHmac(serverId, canonical),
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
    final rawText = await file.readAsString();
    final decoded = jsonDecode(rawText);
    if (decoded is! Map<String, dynamic> || decoded['records'] is! List) {
      throw const ConfigVaultIntegrityException(
        'Config Vault backup index is missing the signed envelope structure; '
        'refusing potentially tampered or downgraded backup metadata.',
      );
    }
    final recordsRaw = decoded['records'] as List<dynamic>;
    final storedHmac = decoded['hmac']?.toString().trim() ?? '';
    final isVolatile = isVolatileKeyProvider?.call() == true;
    if (!isVolatile) {
      if (storedHmac.isEmpty) {
        throw const ConfigVaultIntegrityException(
          'Config Vault backup index is missing required HMAC-SHA256 signature; '
          'refusing potentially tampered backup metadata.',
        );
      }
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
    await _ensurePrivateDir(backupsDir);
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
      await _ensurePrivateDir(stagingDir);
      final staged = File(
        '${stagingDir.path}${Platform.pathSeparator}exp_${DateTime.now().microsecondsSinceEpoch}_${++_atomicWriteSeq}',
      );
      try {
        await _writePrivateBytes(staged, plaintext);
        try {
          await staged.rename(outFile.path);
        } on FileSystemException {
          // Cross-filesystem move fallback (e.g. USB drive): write then tighten perms.
          await outFile.writeAsBytes(plaintext, flush: true);
          await _chmodPosix(outFile.path, '0600');
          if (await staged.exists()) await staged.delete();
        }
      } catch (_) {
        try {
          if (await staged.exists()) await staged.delete();
        } on FileSystemException {
          // Best-effort temp cleanup.
        }
        rethrow;
      }
    } else {
      await outFile.writeAsBytes(plaintext, flush: true);
      if (containsSecrets) {
        await _chmodPosix(outFile.path, '0600');
        await _restrictWindowsAcl(outFile.path);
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
    final file = await _snapshotsFile(serverId, create: false);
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
    final file = await _notesFile(serverId, create: false);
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
    final file = await _customAppUrlsFile(serverId, create: false);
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
    final file = await _apiCompatCacheFile(serverId, create: false);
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

  @override
  Future<void> deleteServerData(String serverId) async {
    final cleaned =
        serverId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_').trim();
    final safeId = (cleaned.isEmpty || cleaned == '.' || cleaned == '..')
        ? 'srv_${sha256.convert(utf8.encode(serverId)).toString().substring(0, 16)}'
        : cleaned;
    final base = await _baseDir();
    final baseAbs = base.absolute.path;
    final dir = Directory('$baseAbs${Platform.pathSeparator}$safeId');
    final dirAbs = dir.absolute.path;
    if (!dirAbs.startsWith('$baseAbs${Platform.pathSeparator}')) return;
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }
}

