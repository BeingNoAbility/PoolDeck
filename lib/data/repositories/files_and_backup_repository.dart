import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/dashboard_snapshot_repository.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/repositories/storage_and_spaces_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_http_transfer_client.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/guardrails/guardrail_evaluator.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/config_audit_use_case.dart';

/// Repository owning `/mnt/` filesystem browsing, file upload/download over
/// TOFU-pinned HTTPS `/_upload` & `/_download`, official TrueNAS config
/// backup/restore, and Config Vault audit snapshot capture.
///
/// Security invariants:
/// - Strictly enforces Read-Only Inspection Mode on ALL HTTP `/_upload` paths
///   (`uploadFileToSpace`, `uploadFileStreamToSpace`, `uploadOfficialConfigBackup`,
///   `_uploadMultipartToTrueNas`), `mkdirInSpace`, and `core.download(config.save)`.
/// - Enforces Fail-Closed TOFU TLS pinning and same-origin `/_download/` checks.
/// - Enforces `/mnt/` boundary and `DatasetWritePolicy` + live ACL checks before writes.
class FilesAndBackupRepository {
  FilesAndBackupRepository({
    required this.sessionRepository,
    required this.storageRepository,
    required this.snapshotRepository,
    this.guardrailEvaluator = const GuardrailEvaluator(),
    this.configAuditUseCase = const ConfigAuditUseCase(),
  }) : _transfer = TrueNasHttpTransferClient(
          rpcClient: sessionRepository.rpcClient,
          vaultService: sessionRepository.vaultService,
          resolvePinnedFingerprint:
              sessionRepository.resolvePinnedFingerprintForUri,
        );

  final SessionRepository sessionRepository;
  final StorageAndSpacesRepository storageRepository;
  final DashboardSnapshotRepository snapshotRepository;
  final GuardrailEvaluator guardrailEvaluator;
  final ConfigAuditUseCase configAuditUseCase;
  final TrueNasHttpTransferClient _transfer;

  TrueNasRpcClient get _rpc => sessionRepository.rpcClient;

  static bool isWithinRootBoundary({
    required String targetPath,
    required String rootBoundary,
  }) {
    final root = DatasetWritePolicy.normalizeMountPath(rootBoundary);
    final target = DatasetWritePolicy.normalizeMountPath(targetPath);
    if (!DatasetWritePolicy.isSafeMntPath(root) ||
        !DatasetWritePolicy.isSafeMntPath(target)) {
      return false;
    }
    return DatasetWritePolicy.isSameOrDescendantPath(target, root);
  }

  // --- Filesystem Browsing & Stat ---

  Future<List<FileEntryDto>> listDirectory(
    String path, {
    int limit = 250,
  }) async {
    sessionRepository.requireClient();
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'filesystem.listdir',
        error: const JsonRpcError(
          code: -32602,
          message: 'Directory browsing is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final raw = await _rpc.call('filesystem.listdir', [
      normalized,
      const <dynamic>[],
      {'limit': limit},
    ]);
    if (raw is! List) return const [];
    final entries = raw
        .whereType<Map<String, dynamic>>()
        .map(FileEntryDto.fromJson)
        .where((e) => e.name.isNotEmpty)
        .toList();
    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  Future<FileStatDto> statPath(String path) async {
    sessionRepository.requireClient();
    final normalized = path.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'filesystem.stat',
        error: const JsonRpcError(
          code: -32602,
          message: 'File inspection is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final raw = await _rpc.call('filesystem.stat', [normalized]);
    if (raw is Map) {
      return FileStatDto.fromJson(Map<String, dynamic>.from(raw));
    }
    throw TrueNasConnectionException(
      'Unexpected response from filesystem.stat($normalized).',
    );
  }

  // --- Official Config Backup & Audit Snapshots ---

  Future<ConfigAuditSnapshot> captureAndSaveAuditSnapshot(
    DashboardSnapshot snapshot, {
    DeepAuditContextDto? deepAudit,
  }) async {
    final effectiveDeep =
        deepAudit ?? await snapshotRepository.fetchDeepAuditContext();
    final audit = configAuditUseCase.captureSnapshot(
      snapshot,
      snapshotTasks: snapshot.snapshotTasks,
      services: snapshot.services,
      deepAudit: effectiveDeep,
    );
    await sessionRepository.configVaultService.saveAuditSnapshot(audit);
    return audit;
  }

  Future<OfficialConfigBackupRecord> downloadOfficialConfigBackup({
    required DashboardSnapshot currentSnapshot,
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
    String note = '',
  }) async {
    final profile = sessionRepository.activeProfile;
    if (profile == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    final raw = await downloadRawOfficialConfigBackupBytes(
      currentSnapshot: currentSnapshot,
      includeSecretSeed: includeSecretSeed,
      includePoolKeys: includePoolKeys,
    );
    return sessionRepository.configVaultService.saveOfficialBackupBytes(
      serverId: profile.id,
      hostname: currentSnapshot.systemInfo.hostname,
      truenasVersion: currentSnapshot.systemInfo.version,
      filename: raw.filename,
      bytes: raw.bytes,
      includesSecretSeed: includeSecretSeed,
      includesPoolKeys: includePoolKeys,
      note: note,
    );
  }

  Future<({String filename, List<int> bytes})>
      downloadRawOfficialConfigBackupBytes({
    required DashboardSnapshot currentSnapshot,
    bool includeSecretSeed = true,
    bool includePoolKeys = true,
  }) async {
    final profile = sessionRepository.activeProfile;
    final endpoint = sessionRepository.activeEndpoint;
    if (sessionRepository.client == null ||
        profile == null ||
        endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (sessionRepository.accessMode == SessionAccessMode.serverReadOnly) {
      throw const TrueNasAuthException(
        'TrueNAS restricts config.save archive downloads to Full Admin accounts because backups can include encryption keys and secret seeds.',
      );
    }
    if (sessionRepository.accessMode == SessionAccessMode.clientReadOnly) {
      throw const ReadOnlySessionException('core.download(config.save)');
    }

    final ts = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${ts.year}${two(ts.month)}${two(ts.day)}-${two(ts.hour)}${two(ts.minute)}';
    final safeHost = currentSnapshot.systemInfo.hostname
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final ext = (includeSecretSeed || includePoolKeys) ? 'tar' : 'db';
    final filename =
        '$safeHost-${currentSnapshot.systemInfo.version}-$stamp.$ext';

    final rawTicket = await _rpc.call('core.download', [
      'config.save',
      [
        {'secretseed': includeSecretSeed, 'pool_keys': includePoolKeys},
      ],
      filename,
      true,
    ]);
    if (rawTicket is! List || rawTicket.length < 2) {
      throw const TrueNasConnectionException(
        'Unexpected response from TrueNAS core.download(config.save).',
      );
    }
    await TrueNasJobRunner(_rpc).awaitJobById(
      (rawTicket[0] as num).toInt(),
      methodLabel: 'config.save',
      timeout: const Duration(seconds: 90),
    );

    final bytes = await _transfer.downloadValidatedBytes(
      profile: profile,
      endpoint: endpoint,
      downloadPath: rawTicket[1].toString(),
      maxBytes: 200 * 1024 * 1024,
      exceededMessage:
          'Downloaded TrueNAS config backup exceeded the 200 MB safety limit.',
      httpErrorPrefix: 'Config backup download',
      actionLabel:
          'downloading config backup from ${endpoint.nativeWebUiUri.host}',
      requireNonEmpty: true,
    );
    return (filename: filename, bytes: bytes);
  }

  // --- Space File Download, Mkdir & Upload ---

  Future<Uint8List> downloadSpaceFileBytes({
    required String remotePath,
    required String filename,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    final profile = sessionRepository.activeProfile;
    final endpoint = sessionRepository.activeEndpoint;
    if (sessionRepository.client == null ||
        profile == null ||
        endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (!isWithinRootBoundary(
      targetPath: remotePath,
      rootBoundary: rootBoundary,
    )) {
      throw const TrueNasConnectionException(
        'File download path violates space directory boundary.',
      );
    }
    final normalized = remotePath.trim();
    if (!DatasetWritePolicy.isSafeMntPath(normalized)) {
      throw TrueNasRpcException(
        method: 'core.download',
        error: const JsonRpcError(
          code: -32602,
          message: 'File downloads are restricted to mounted /mnt/ paths.',
        ),
      );
    }
    final rawTicket = await _rpc.call('core.download', [
      'filesystem.get',
      [normalized],
      filename,
      false,
    ]);
    if (rawTicket is! List || rawTicket.length < 2) {
      throw const TrueNasConnectionException(
        'Unexpected response from TrueNAS core.download(filesystem.get).',
      );
    }
    return _transfer.downloadValidatedBytes(
      profile: profile,
      endpoint: endpoint,
      downloadPath: rawTicket[1].toString(),
      maxBytes: maxBytes,
      exceededMessage:
          'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB inline limit.',
      httpErrorPrefix: 'File download ($filename)',
      actionLabel: 'downloading $filename',
      requireNonEmpty: false,
    );
  }

  Future<void> mkdirInSpace({
    required String parentPath,
    required String folderName,
    required String rootBoundary,
  }) async {
    sessionRepository.requireClient();
    if (sessionRepository.isReadOnlySession) {
      throw const ReadOnlySessionException('filesystem.mkdir');
    }
    final targetPath = _resolveValidatedChildPath(
      parentPath: parentPath,
      childName: folderName,
      rootBoundary: rootBoundary,
      emptyError: 'Folder name cannot be empty or contain path separators.',
      boundaryError: 'Target directory violates space directory boundary.',
    );
    await _assertSpacePathWritable(targetPath, rootBoundary: rootBoundary);
    if (!DatasetWritePolicy.isSafeMntPath(targetPath)) {
      throw TrueNasRpcException(
        method: 'filesystem.mkdir',
        error: const JsonRpcError(
          code: -32602,
          message: 'Directory creation is restricted to mounted /mnt/ paths.',
        ),
      );
    }
    await _rpc.call('filesystem.mkdir', [
      {
        'path': targetPath,
        'options': {'raise_chmod_error': false},
      },
    ]);
  }

  Future<void> uploadFileToSpace({
    required String parentPath,
    required String filename,
    required Uint8List bytes,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    _assertUploadPreconditions(
      byteLength: bytes.length,
      maxBytes: maxBytes,
      rpcMethod: 'filesystem.put',
    );
    final targetPath = _resolveValidatedChildPath(
      parentPath: parentPath,
      childName: filename,
      rootBoundary: rootBoundary,
      emptyError: 'File name cannot be empty or contain path separators.',
      boundaryError: 'Upload destination violates space directory boundary.',
    );
    await _assertSpacePathWritable(targetPath, rootBoundary: rootBoundary);

    await _uploadMultipartToTrueNas(
      rpcMethod: 'filesystem.put',
      rpcParams: [targetPath, const <String, dynamic>{}],
      filename: filename.trim(),
      bytes: bytes,
    );
  }

  Future<void> uploadFileStreamToSpace({
    required String parentPath,
    required String filename,
    required File file,
    required String rootBoundary,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    if (sessionRepository.client == null ||
        sessionRepository.activeProfile == null ||
        sessionRepository.activeEndpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (sessionRepository.isReadOnlySession) {
      throw const ReadOnlySessionException('filesystem.put');
    }
    final byteLen = await file.length();
    if (byteLen > maxBytes) {
      throw TrueNasConnectionException(
        'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB upload limit.',
      );
    }
    final targetPath = _resolveValidatedChildPath(
      parentPath: parentPath,
      childName: filename,
      rootBoundary: rootBoundary,
      emptyError: 'File name cannot be empty or contain path separators.',
      boundaryError: 'Upload destination violates space directory boundary.',
    );
    await _assertSpacePathWritable(targetPath, rootBoundary: rootBoundary);

    await _uploadMultipartToTrueNas(
      rpcMethod: 'filesystem.put',
      rpcParams: [targetPath, const <String, dynamic>{}],
      filename: filename.trim(),
      fileStream: file.openRead(),
      fileByteLength: byteLen,
    );
  }

  ExecutionPlan planUploadOfficialConfigBackup({
    required String filename,
    required int byteLength,
    required String hostname,
  }) {
    final kb = (byteLength / 1024).toStringAsFixed(1);
    return ExecutionPlan(
      titleMessage: const LocalizedMessage(
        OpsPlanL10nKey.nasPlanUploadRestoreTruenasConfiguration,
      ),
      summaryMessage: LocalizedMessage(
        OpsPlanL10nKey.nasPlanUploadsKbToReplacingAll,
        {'p0': filename, 'p1': kb, 'p2': hostname},
      ),
      warningMessages: const [
        LocalizedMessage(
          OpsPlanL10nKey.nasPlanCriticalConfigRestoreOverwritesUsers,
        ),
      ],
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage(
            OpsPlanL10nKey.nasPlanUploadConfigArchiveViaTofu,
            {'p0': filename},
          ),
          rpcMethod: 'config.upload',
          rpcParamsPreview: [
            {'filename': filename, 'size_bytes': byteLength},
          ],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> uploadOfficialConfigBackup({
    required Uint8List bytes,
    required String filename,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    if (sessionRepository.isReadOnlySession) {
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
    final cleanName =
        filename.trim().isEmpty ? 'truenas-config.tar' : filename.trim();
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
    final profile = sessionRepository.activeProfile;
    final endpoint = sessionRepository.activeEndpoint;
    if (sessionRepository.client == null ||
        profile == null ||
        endpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (sessionRepository.isReadOnlySession) {
      throw ReadOnlySessionException(rpcMethod);
    }
    await _transfer.uploadMultipart(
      profile: profile,
      endpoint: endpoint,
      activeSessionApiKey: sessionRepository.activeSessionApiKey,
      rpcMethod: rpcMethod,
      rpcParams: rpcParams,
      filename: filename,
      bytes: bytes,
      fileStream: fileStream,
      fileByteLength: fileByteLength,
    );
  }

  void _assertUploadPreconditions({
    required int byteLength,
    required int maxBytes,
    required String rpcMethod,
  }) {
    if (sessionRepository.client == null ||
        sessionRepository.activeProfile == null ||
        sessionRepository.activeEndpoint == null) {
      throw const TrueNasConnectionException('Not connected to TrueNAS.');
    }
    if (sessionRepository.isReadOnlySession) {
      throw ReadOnlySessionException(rpcMethod);
    }
    if (byteLength > maxBytes) {
      throw TrueNasConnectionException(
        'File exceeds the ${(maxBytes / (1024 * 1024)).round()} MB upload limit.',
      );
    }
  }

  String _resolveValidatedChildPath({
    required String parentPath,
    required String childName,
    required String rootBoundary,
    required String emptyError,
    required String boundaryError,
  }) {
    final cleanName = childName.trim();
    if (cleanName.isEmpty ||
        cleanName == '.' ||
        cleanName == '..' ||
        cleanName.contains('/') ||
        cleanName.contains(r'\') ||
        cleanName.contains('\x00')) {
      throw TrueNasConnectionException(emptyError);
    }
    final normParent = parentPath.endsWith('/') && parentPath.length > 1
        ? parentPath.substring(0, parentPath.length - 1)
        : parentPath.trim();
    final targetPath = '$normParent/$cleanName';
    if (!isWithinRootBoundary(
      targetPath: targetPath,
      rootBoundary: rootBoundary,
    )) {
      throw TrueNasConnectionException(boundaryError);
    }
    return targetPath;
  }

  Future<void> _assertSpacePathWritable(
    String targetPath, {
    required String rootBoundary,
  }) async {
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
    final cachedDatasets = storageRepository.lastDatasetSummaries;
    if (cachedDatasets.isNotEmpty) {
      final policy = DatasetWritePolicy.evaluateMountPath(
        path: targetPath,
        datasets: cachedDatasets,
      );
      if (policy.isProtected) {
        throw StateError(
          'Refusing file write to Read-Only Protected dataset path "$targetPath".',
        );
      }
      if (policy.matchedDataset != null && policy.matchedDataset!.acl != null) {
        return;
      }
    }
    sessionRepository.requireClient();
    final probePath = DatasetWritePolicy.normalizeMountPath(rootBoundary);
    final liveAcl = await storageRepository.fetchAcl(probePath);
    if (liveAcl == null) {
      throw StateError(
        'Unable to verify ACL safety on "$probePath"; refusing file write (fail-closed).',
      );
    }
    final relProbe =
        probePath.startsWith('/mnt/') ? probePath.substring(5) : probePath;
    final syntheticDs = DatasetDto(
      id: relProbe,
      name: relProbe,
      pool: relProbe.split('/').first,
      mountpoint: probePath,
      usedBytes: 0,
      availableBytes: 0,
      aclType: liveAcl.aclType,
      aclMode: 'RESTRICTED',
      comments: '',
    );
    final liveGuardrail = guardrailEvaluator.evaluateDataset(
      dataset: syntheticDs,
      acl: liveAcl,
      baseWebUiUri:
          sessionRepository.activeEndpoint?.nativeWebUiUri ??
          Uri.parse('https://localhost'),
    );
    if (liveGuardrail.isReadOnly) {
      throw StateError(
        'Refusing file write to Read-Only Protected dataset path "$targetPath": '
        '${liveGuardrail.reasons.join('; ')}',
      );
    }
  }
}
