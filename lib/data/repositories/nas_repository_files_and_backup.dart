part of 'nas_repository.dart';

mixin _NasRepositoryFilesAndBackup on _NasRepositoryBase {
  /// Synchronizes edited profile metadata (name, LAN/remote endpoints, TLS,
  /// default access mode, credential mode) into the active session when the
  /// edited profile matches the currently connected server.
  void syncActiveProfile(NasServerProfile updated) {
    final active = _session?.profile;
    if (active == null || active.id != updated.id) return;
    _session = _session?.copyWith(profile: updated);
  }

  /// Saves a Tailscale MagicDNS / encrypted remote endpoint onto the active
  /// profile so PoolDeck automatically fails over from LAN to Remote outside home.
  Future<NasServerProfile?> updateActiveRemoteEndpoint({
    required String remoteHost,
    int remotePort = 443,
  }) async {
    final profile = _activeProfile;
    if (profile == null) return null;
    final updated = profile.copyWith(
      remoteHost: remoteHost.trim(),
      remotePort: remotePort,
    );
    _session = _session?.copyWith(profile: updated);
    if (!updated.isDemo) {
      await vaultService.saveProfile(updated);
      await onProfileMetadataUpdated?.call(updated);
    }
    return updated;
  }

  // --- Official Config Backup Vault, Declarative Audit & Local Notes ---

  /// Downloads an official TrueNAS configuration archive (`config.save` via
  /// `core.download`) using TOFU-pinned HTTPS/HTTP and saves it into
  /// [ConfigVaultService] with SHA-256 verification.
  Future<OfficialConfigBackupRecord> downloadOfficialConfigBackup({
    required DashboardSnapshot currentSnapshot,
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
    String note = '',
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (_accessMode == SessionAccessMode.serverReadOnly) {
      throw const TrueNasAuthException(
        'TrueNAS restricts config.save archive downloads to Full Admin accounts because backups can include encryption keys and secret seeds.',
      );
    }
    if (_accessMode == SessionAccessMode.clientReadOnly) {
      throw const ReadOnlySessionException('core.download(config.save)');
    }

    final ts = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${ts.year}${two(ts.month)}${two(ts.day)}-${two(ts.hour)}${two(ts.minute)}';
    final safeHost = currentSnapshot.systemInfo.hostname
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final ext = (includeSecretSeed || includePoolKeys) ? 'tar' : 'db';
    final filename = '$safeHost-${currentSnapshot.systemInfo.version}-$stamp.$ext';

    final ticket = await adapter.requestOfficialConfigBackupDownload(
      filename: filename,
      includeSecretSeed: includeSecretSeed,
      includePoolKeys: includePoolKeys,
    );

    // Wait for buffered config.save job via unified disconnect-aware job runner.
    await TrueNasJobRunner(rpcClient).awaitJobById(
      ticket.jobId,
      methodLabel: 'config.save',
      timeout: const Duration(seconds: 90),
    );

    final inMemoryDownload =
        rpcClient.activeTransport?.tryDownloadPath(ticket.downloadPath);
    if (inMemoryDownload != null) {
      final bytes = await inMemoryDownload;
      if (bytes.isEmpty) {
        throw const TrueNasConnectionException(
          'Downloaded TrueNAS config backup was empty.',
        );
      }
      return configVaultService.saveOfficialBackupBytes(
        serverId: profile.id,
        hostname: currentSnapshot.systemInfo.hostname,
        truenasVersion: currentSnapshot.systemInfo.version,
        filename: filename,
        bytes: bytes,
        includesSecretSeed: includeSecretSeed,
        includesPoolKeys: includePoolKeys,
        note: note,
      );
    }

    final downloadUri = endpoint.nativeWebUiUri.resolve(ticket.downloadPath);
    final serverKey = TofuCertVerifier.serverKeyFor(endpoint.wsUri);
    final pinnedFp =
        profile.useTls ? await vaultService.getPinnedFingerprint(serverKey) : null;

    TofuCertificateInfo? rejectedCert;
    final httpClient = profile.useTls
        ? rpcClient.certVerifier.createHttpClient(
            pinnedFingerprint: pinnedFp,
            connectionTimeout: const Duration(seconds: 20),
            onRejected: (info) => rejectedCert = info,
          )
        : (HttpClient()..connectionTimeout = const Duration(seconds: 20));

    try {
      const maxConfigBytes = 200 * 1024 * 1024;
      final req = await httpClient
          .getUrl(downloadUri)
          .timeout(const Duration(seconds: 30));
      req.followRedirects = false;
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != HttpStatus.ok) {
        throw TrueNasConnectionException(
          'Config backup download HTTP ${resp.statusCode} for $downloadUri',
        );
      }
      final builder = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in resp.timeout(const Duration(seconds: 45))) {
        total += chunk.length;
        if (total > maxConfigBytes) {
          throw const TrueNasConnectionException(
            'Downloaded TrueNAS config backup exceeded the 200 MB safety limit.',
          );
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        throw const TrueNasConnectionException(
          'Downloaded TrueNAS config backup was empty.',
        );
      }
      return await configVaultService.saveOfficialBackupBytes(
        serverId: profile.id,
        hostname: currentSnapshot.systemInfo.hostname,
        truenasVersion: currentSnapshot.systemInfo.version,
        filename: filename,
        bytes: bytes,
        includesSecretSeed: includeSecretSeed,
        includesPoolKeys: includePoolKeys,
        note: note,
      );
    } on HandshakeException catch (e) {
      if (rejectedCert != null) {
        if (pinnedFp == null || pinnedFp.isEmpty) {
          throw UntrustedCertificateException(
            rejectedCert!,
            wsUri: endpoint.wsUri,
          );
        }
        throw CertificateMismatchException(
          certificate: rejectedCert!,
          expectedFingerprint: pinnedFp,
          wsUri: endpoint.wsUri,
        );
      }
      throw TrueNasConnectionException(
        'TLS handshake failed downloading config backup from ${downloadUri.host}: ${e.message}',
        cause: e,
      );
    } finally {
      httpClient.close(force: true);
    }
  }

  Future<List<FileEntryDto>> listDirectory(String path, {int limit = 250}) {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected.');
    }
    return adapter.listDirectory(path, limit: limit);
  }


  /// Downloads a single file under `/mnt/` via `core.download('filesystem.get')`
  /// over TOFU-pinned HTTPS/HTTP. Permitted in both Read-Only and Full Admin modes.
  Future<Uint8List> downloadSpaceFileBytes({
    required String remotePath,
    required String filename,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (!NasRepository.isWithinRootBoundary(
      targetPath: remotePath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'File download path violates space directory boundary.',
      );
    }

    final ticket = await adapter.requestFileDownload(
      path: remotePath,
      filename: filename,
    );

    final inMemoryDownload =
        rpcClient.activeTransport?.tryDownloadPath(ticket.downloadPath);
    if (inMemoryDownload != null) {
      final raw = await inMemoryDownload;
      if (raw.length > maxBytes) {
        throw TrueNasConnectionException(
          'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB inline limit.',
        );
      }
      return Uint8List.fromList(raw);
    }

    final downloadUri = endpoint.nativeWebUiUri.resolve(ticket.downloadPath);
    final serverKey = TofuCertVerifier.serverKeyFor(endpoint.wsUri);
    final pinnedFp =
        profile.useTls ? await vaultService.getPinnedFingerprint(serverKey) : null;

    TofuCertificateInfo? rejectedCert;
    final httpClient = profile.useTls
        ? rpcClient.certVerifier.createHttpClient(
            pinnedFingerprint: pinnedFp,
            connectionTimeout: const Duration(seconds: 20),
            onRejected: (info) => rejectedCert = info,
          )
        : (HttpClient()..connectionTimeout = const Duration(seconds: 20));

    try {
      final req = await httpClient
          .getUrl(downloadUri)
          .timeout(const Duration(seconds: 30));
      req.followRedirects = false;
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != HttpStatus.ok) {
        throw TrueNasConnectionException(
          'File download HTTP ${resp.statusCode} for $filename',
        );
      }
      final builder = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in resp.timeout(const Duration(seconds: 45))) {
        total += chunk.length;
        if (total > maxBytes) {
          throw TrueNasConnectionException(
            'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB inline limit.',
          );
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    } on HandshakeException catch (e) {
      if (rejectedCert != null) {
        if (pinnedFp == null || pinnedFp.isEmpty) {
          throw UntrustedCertificateException(
            rejectedCert!,
            wsUri: endpoint.wsUri,
          );
        }
        throw CertificateMismatchException(
          certificate: rejectedCert!,
          expectedFingerprint: pinnedFp,
          wsUri: endpoint.wsUri,
        );
      }
      throw TrueNasConnectionException(
        'TLS handshake failed downloading $filename: ${e.message}',
        cause: e,
      );
    } finally {
      httpClient.close(force: true);
    }
  }

  /// Creates a subdirectory inside an editable Shared Space via `filesystem.mkdir`
  /// (`raise_chmod_error: false` for NFSv4 RESTRICTED datasets).
  Future<void> mkdirInSpace({
    required String parentPath,
    required String folderName,
    required String rootBoundary,
  }) async {
    final adapter = _adapter;
    if (adapter == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (isReadOnlySession) {
      throw const ReadOnlySessionException('filesystem.mkdir');
    }
    final cleanName = folderName.trim();
    if (cleanName.isEmpty ||
        cleanName == '.' ||
        cleanName == '..' ||
        cleanName.contains('/') ||
        cleanName.contains(r'\') ||
        cleanName.contains('\x00')) {
      throw const TrueNasConnectionException(
        'Folder name cannot be empty or contain path separators.',
      );
    }
    final normParent = parentPath.endsWith('/') && parentPath.length > 1
        ? parentPath.substring(0, parentPath.length - 1)
        : parentPath.trim();
    final targetPath = '$normParent/$cleanName';
    if (!NasRepository.isWithinRootBoundary(
      targetPath: targetPath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'Target directory violates space directory boundary.',
      );
    }
    _assertSpacePathWritable(targetPath);
    await adapter.mkdirPath(targetPath);
  }

  void _assertSpacePathWritable(String targetPath) {
    if (!DatasetWritePolicy.isSafeMntPath(targetPath)) {
      throw const TrueNasConnectionException(
        'Target path is outside safe /mnt/ boundaries.',
      );
    }
    final norm = DatasetWritePolicy.normalizeMountPath(targetPath);
    final relDataset = norm.startsWith('/mnt/') ? norm.substring(5) : norm;
    if (isSystemInternalDatasetName(relDataset)) {
      throw StateError(
        'Refusing file write to TrueNAS system-internal dataset path "$targetPath".',
      );
    }
    if (_lastDatasetSummaries.isNotEmpty) {
      final policy = DatasetWritePolicy.evaluateMountPath(
        path: targetPath,
        datasets: _lastDatasetSummaries,
      );
      if (policy.isProtected) {
        throw StateError(
          'Refusing file write to Read-Only Protected dataset path "$targetPath".',
        );
      }
    }
  }

  /// Uploads a single file (<= 50 MB) to an editable Shared Space via official
  /// TrueNAS HTTP `POST /_upload` (`filesystem.put`) over TOFU-pinned HTTPS.
  Future<void> uploadFileToSpace({
    required String parentPath,
    required String filename,
    required Uint8List bytes,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (isReadOnlySession) {
      throw const ReadOnlySessionException('filesystem.put');
    }
    if (bytes.length > maxBytes) {
      throw TrueNasConnectionException(
        'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB upload limit.',
      );
    }
    final cleanName = filename.trim();
    if (cleanName.isEmpty ||
        cleanName == '.' ||
        cleanName == '..' ||
        cleanName.contains('/') ||
        cleanName.contains(r'\') ||
        cleanName.contains('\x00')) {
      throw const TrueNasConnectionException(
        'File name cannot be empty or contain path separators.',
      );
    }
    final normParent = parentPath.endsWith('/') && parentPath.length > 1
        ? parentPath.substring(0, parentPath.length - 1)
        : parentPath.trim();
    final targetPath = '$normParent/$cleanName';
    if (!NasRepository.isWithinRootBoundary(
      targetPath: targetPath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'Upload destination violates space directory boundary.',
      );
    }
    _assertSpacePathWritable(targetPath);

    await _uploadMultipartToTrueNas(
      rpcMethod: 'filesystem.put',
      rpcParams: [targetPath, const <String, dynamic>{}],
      filename: cleanName,
      bytes: bytes,
    );
  }

  /// Streams a local [file] (<= [maxBytes]) to an editable Shared Space without
  /// buffering the full file in RAM (prevents 4-5x heap amplification on mobile).
  Future<void> uploadFileStreamToSpace({
    required String parentPath,
    required String filename,
    required File file,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    final adapter = _adapter;
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (isReadOnlySession) {
      throw const ReadOnlySessionException('filesystem.put');
    }
    final byteLen = await file.length();
    if (byteLen > maxBytes) {
      throw TrueNasConnectionException(
        'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB upload limit.',
      );
    }
    final cleanName = filename.trim();
    if (cleanName.isEmpty ||
        cleanName == '.' ||
        cleanName == '..' ||
        cleanName.contains('/') ||
        cleanName.contains(r'\') ||
        cleanName.contains('\x00')) {
      throw const TrueNasConnectionException(
        'File name cannot be empty or contain path separators.',
      );
    }
    final normParent = parentPath.endsWith('/') && parentPath.length > 1
        ? parentPath.substring(0, parentPath.length - 1)
        : parentPath.trim();
    final targetPath = '$normParent/$cleanName';
    if (!NasRepository.isWithinRootBoundary(
      targetPath: targetPath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'Upload destination violates space directory boundary.',
      );
    }
    _assertSpacePathWritable(targetPath);

    await _uploadMultipartToTrueNas(
      rpcMethod: 'filesystem.put',
      rpcParams: [targetPath, const <String, dynamic>{}],
      filename: cleanName,
      fileStream: file.openRead(),
      fileByteLength: byteLen,
    );
  }

  /// Builds a high-risk Dry-Run plan for restoring an official TrueNAS
  /// configuration archive (`.db` or `.tar`) via `POST /_upload` (`config.upload`).
  ExecutionPlan planUploadOfficialConfigBackup({
    required String filename,
    required int byteLength,
    required String hostname,
    required bool isZh,
  }) {
    final kb = (byteLength / 1024).toStringAsFixed(1);
    return ExecutionPlan(
      title: 'Upload & Restore TrueNAS Configuration',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.nasPlanUploadRestoreTruenasConfiguration),
      summary: 'Uploads "$filename" ($kb KB) to "$hostname", replacing all TrueNAS system configuration and triggering an automatic reboot.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.nasPlanUploadsKbToReplacingAll, {'p0': (filename).toString(), 'p1': (kb).toString(), 'p2': (hostname).toString()}),
      warnings: [
        'CRITICAL: Config restore overwrites users, shares, networking, services, and tasks, then reboots TrueNAS automatically.',
      ],
          warningMessages: [
        const LocalizedMessage(OpsPlanL10nKey.nasPlanCriticalConfigRestoreOverwritesUsers),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Upload config archive ($filename) via TOFU HTTPS',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.nasPlanUploadConfigArchiveViaTofu, {'p0': (filename).toString()}),
          rpcMethod: 'config.upload',
          rpcParamsPreview: [
            {'filename': filename, 'size_bytes': byteLength},
          ],
          isDestructive: true,
        ),
      ],
    );
  }

  /// Uploads a TrueNAS configuration archive (`.db` or `.tar`, <= 50 MB) via
  /// official HTTP `POST /_upload` (`config.upload`) over TOFU-pinned HTTPS.
  Future<void> uploadOfficialConfigBackup({
    required Uint8List bytes,
    required String filename,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    if (isReadOnlySession) {
      throw const ReadOnlySessionException('config.upload');
    }
    if (bytes.isEmpty) {
      throw const TrueNasConnectionException('Config archive cannot be empty.');
    }
    if (bytes.length > maxBytes) {
      throw TrueNasConnectionException(
        'Config archive exceeds the ${(maxBytes / (1024 * 1024)).round()} MB limit.',
      );
    }
    final cleanName = filename.trim().isEmpty ? 'truenas-config.tar' : filename.trim();
    await _uploadMultipartToTrueNas(
      rpcMethod: 'config.upload',
      rpcParams: const <dynamic>[],
      filename: cleanName,
      bytes: bytes,
    );
  }

  Future<void> _uploadMultipartToTrueNas({
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    Uint8List? bytes,
    Stream<List<int>>? fileStream,
    int? fileByteLength,
  }) async {
    assert(bytes != null || (fileStream != null && fileByteLength != null));
    final profile = _activeProfile;
    final endpoint = _activeEndpoint;
    if (_adapter == null || profile == null || endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (isReadOnlySession) {
      throw ReadOnlySessionException(rpcMethod);
    }

    final transport = rpcClient.activeTransport;
    if (transport != null && transport.supportsInMemoryHttp) {
      final List<int> memBytes = bytes ??
          await fileStream!
              .fold<BytesBuilder>(
                BytesBuilder(copy: false),
                (b, chunk) => b..add(chunk),
              )
              .then((b) => b.takeBytes());
      final memUpload = transport.tryUploadMultipart(
        rpcMethod: rpcMethod,
        rpcParams: rpcParams,
        filename: filename,
        bytes: memBytes,
      );
      if (memUpload != null) {
        final result = await memUpload;
        final rawJobId = result['job_id'];
        if (rawJobId is num) {
          await TrueNasJobRunner(rpcClient).awaitJobById(
            rawJobId.toInt(),
            methodLabel: rpcMethod,
            timeout: const Duration(seconds: 90),
            allowDisconnectAsReboot: rpcMethod == 'config.upload',
          );
        }
        return;
      }
    }

    // Tiered upload auth:
    // 1. If the session ALREADY holds a user-authorized API key, send it via
    //    `Authorization: Bearer` header (zero tokens in URL query string).
    // 2. For password-only sessions (no API key), request a single-use 60s
    //    ephemeral token via `auth.generate_token([60, {}, false, true])` so
    //    we NEVER secretly mint permanent orphaned API keys on TrueNAS.
    String? bearerKey =
        _activeSessionApiKey ?? await vaultService.getApiKey(profile.id);
    if ((bearerKey == null || bearerKey.isEmpty) && profile.isDemo) {
      bearerKey = '1-demo-pooldeck-key';
    }
    String? ephemeralToken;
    if (bearerKey == null || bearerKey.isEmpty) {
      try {
        final tokenResult = await rpcClient.call('auth.generate_token', [
          60,
          const <String, dynamic>{},
          false,
          true,
        ]);
        if (tokenResult is String && tokenResult.trim().isNotEmpty) {
          ephemeralToken = tokenResult.trim();
        }
      } catch (_) {
        // Handled below by TrueNasAuthException.
      }
    }
    if (ephemeralToken == null && (bearerKey == null || bearerKey.isEmpty)) {
      throw const TrueNasAuthException(
        'Uploading requires an authenticated Full Admin session token or API key.',
      );
    }

    final baseUploadUri = endpoint.nativeWebUiUri.resolve('/_upload');
    final uploadUri = ephemeralToken != null
        ? baseUploadUri.replace(
            queryParameters: <String, String>{
              ...baseUploadUri.queryParameters,
              'auth_token': ephemeralToken,
            },
          )
        : baseUploadUri;
    final serverKey = TofuCertVerifier.serverKeyFor(endpoint.wsUri);
    final pinnedFp =
        profile.useTls ? await vaultService.getPinnedFingerprint(serverKey) : null;

    TofuCertificateInfo? rejectedCert;
    final httpClient = profile.useTls
        ? rpcClient.certVerifier.createHttpClient(
            pinnedFingerprint: pinnedFp,
            connectionTimeout: const Duration(seconds: 30),
            onRejected: (info) => rejectedCert = info,
          )
        : (HttpClient()..connectionTimeout = const Duration(seconds: 30));

    final boundary = '----PoolDeckUpload${DateTime.now().microsecondsSinceEpoch}';
    final metaJson = jsonEncode({
      'method': rpcMethod,
      'params': rpcParams,
    });
    final safeHeaderFile =
        filename.replaceAll(RegExp(r'[\r\n"\\]'), '_').trim();
    final prefixBytes = utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="data"\r\n\r\n'
      '$metaJson\r\n'
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="file"; filename="${safeHeaderFile.isEmpty ? 'upload.bin' : safeHeaderFile}"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    );
    final suffixBytes = utf8.encode('\r\n--$boundary--\r\n');
    final totalLength =
        prefixBytes.length + (bytes?.length ?? fileByteLength!) + suffixBytes.length;

    try {
      final req = await httpClient
          .postUrl(uploadUri)
          .timeout(const Duration(seconds: 30));
      req.followRedirects = false;
      req.contentLength = totalLength;
      if (bearerKey != null && bearerKey.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerKey');
      }
      req.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      req.add(prefixBytes);
      if (fileStream != null) {
        await req
            .addStream(fileStream.timeout(const Duration(seconds: 45)))
            .timeout(const Duration(minutes: 3));
      } else {
        req.add(bytes!);
      }
      req.add(suffixBytes);
      final resp = await req.close().timeout(const Duration(seconds: 60));
      final respText = await utf8.decoder
          .bind(resp.timeout(const Duration(seconds: 45)))
          .join()
          .timeout(const Duration(seconds: 60));
      if (resp.statusCode != HttpStatus.ok) {
        throw TrueNasConnectionException(
          'Upload HTTP ${resp.statusCode}: $respText',
        );
      }
      final parsed = jsonDecode(respText);
      final jobId = parsed is Map ? (parsed['job_id'] as num?)?.toInt() : null;
      if (jobId != null) {
        await TrueNasJobRunner(rpcClient).awaitJobById(
          jobId,
          methodLabel: rpcMethod,
          timeout: const Duration(seconds: 120),
          // TrueNAS immediately reboots after accepting `config.upload`, so an
          // unexpected WS close during job tracking indicates expected reboot.
          allowDisconnectAsReboot: rpcMethod == 'config.upload',
        );
      }
    } on HandshakeException catch (e) {
      if (rejectedCert != null) {
        if (pinnedFp == null || pinnedFp.isEmpty) {
          throw UntrustedCertificateException(
            rejectedCert!,
            wsUri: endpoint.wsUri,
          );
        }
        throw CertificateMismatchException(
          certificate: rejectedCert!,
          expectedFingerprint: pinnedFp,
          wsUri: endpoint.wsUri,
        );
      }
      throw TrueNasConnectionException(
        'TLS handshake failed uploading $filename: ${e.message}',
        cause: e,
      );
    } finally {
      httpClient.close(force: true);
    }
  }

}
