import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:pooldeck/data/services/apps/syncthing_rest_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

/// Role played by THIS TrueNAS in an encrypted friend off-site backup pair.
enum SyncthingBackupRole {
  /// Encrypt my files + obfuscate filenames locally, then replicate ciphertext
  /// onto my friend's untrusted NAS.
  senderToFriend,

  /// Dedicate an isolated encrypted vault folder (`receiveencrypted`) to hold
  /// my friend's ciphertext — I cannot read their filenames or file contents.
  receiverForFriend,
}

/// Request payload for pairing a friend's NAS for encrypted off-site sync.
class SyncthingEncryptedPairRequest {
  const SyncthingEncryptedPairRequest({
    required this.peerDeviceId,
    required this.peerName,
    required this.folderLabel,
    required this.role,
    this.customFolderId,
    this.containerSubPath = '/var/syncthing/data',
    this.encryptionPassword = '',
  });

  final String peerDeviceId;
  final String peerName;
  final String folderLabel;
  final SyncthingBackupRole role;

  /// Optional explicit shared Folder ID agreed between both peers.
  final String? customFolderId;
  final String containerSubPath;
  final String encryptionPassword;

  String get normalizedDeviceId => peerDeviceId.trim().toUpperCase();

  /// Deterministic role-agnostic Folder ID so sender and receiver share the
  /// exact same Syncthing Folder ID (`vault-<slug>` or hash fallback for
  /// non-ASCII labels like Chinese).
  String get folderId {
    final explicit = customFolderId?.trim() ?? '';
    if (explicit.isNotEmpty) {
      final safeExplicit = explicit
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9._-]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
      if (safeExplicit.isNotEmpty) return safeExplicit;
    }
    final trimmed = folderLabel.trim();
    final slug = trimmed
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.isNotEmpty) {
      return 'vault-$slug';
    }
    // Deterministic UTF-8 hash fallback for purely non-ASCII labels (e.g. CJK).
    if (trimmed.isNotEmpty) {
      final hash = sha256.convert(utf8.encode(trimmed)).toString().substring(0, 8);
      return 'vault-u$hash';
    }
    return 'vault-backup';
  }

  String get syncthingFolderType =>
      role == SyncthingBackupRole.receiverForFriend
          ? 'receiveencrypted'
          : 'sendonly';
}

/// Orchestrates Syncthing's Encrypted Friend Off-site Backup workflow
/// (content encryption + filename obfuscation via Syncthing's untrusted device
/// protocol) with transparent Dry-Run preview and secret redaction.
class SyncthingPeerBackupUseCase {
  const SyncthingPeerBackupUseCase();

  /// Basic format check for a 56-character Syncthing Device ID (ignoring hyphens/spaces).
  bool isValidDeviceId(String raw) {
    final compact = raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    return compact.length >= 50 &&
        compact.length <= 60 &&
        RegExp(r'^[A-Z2-7]+$').hasMatch(compact);
  }

  String generateStrongEncryptionPassphrase() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final rng = Random.secure();
    final parts = List.generate(
      4,
      (_) => List.generate(5, (_) => chars[rng.nextInt(chars.length)]).join(),
    );
    return parts.join('-');
  }

  String? validateRequest(SyncthingEncryptedPairRequest req) {
    if (!isValidDeviceId(req.peerDeviceId)) {
      return 'Invalid Syncthing Device ID (expected 56-character Base32 ID like XXXXX-XXXXX-...).';
    }
    if (req.peerName.trim().isEmpty) {
      return 'Please give this friend NAS a recognizable nickname.';
    }
    if (req.folderLabel.trim().isEmpty) {
      return 'Please provide a backup folder name.';
    }
    if (req.role == SyncthingBackupRole.senderToFriend &&
        req.encryptionPassword.trim().length < 8) {
      return 'Encryption password must be at least 8 characters to protect filenames and file contents.';
    }
    return null;
  }

  ExecutionPlan buildPairPlan(SyncthingEncryptedPairRequest req) {
    final isSender = req.role == SyncthingBackupRole.senderToFriend;
    final peer = req.peerName.trim();
    final folder = req.folderLabel.trim();
    return ExecutionPlan(
      title: isSender
          ? 'Pair Encrypted Off-site Backup → $peer'
          : 'Host Encrypted Vault for $peer',
      titleMessage: isSender
          ? LocalizedMessage(
              UseCasePlanL10nKey.ucPlanSyncthingPairTitle,
              {'p0': peer},
            )
          : LocalizedMessage(
              UseCasePlanL10nKey.ucPlanSyncthingHostTitle,
              {'p0': peer},
            ),
      summary: isSender
          ? 'Pairs your friend\'s NAS as an UNTRUSTED encrypted vault. Both file contents and filenames are encrypted before leaving your NAS.'
          : 'Creates a Receive-Encrypted vault folder so your friend can store encrypted backups on your NAS without exposing any filenames or files to you.',
      summaryMessage: isSender
          ? LocalizedMessage(
              UseCasePlanL10nKey.ucPlanSyncthingPairSummary,
              {'p0': peer},
            )
          : LocalizedMessage(
              UseCasePlanL10nKey.ucPlanSyncthingHostSummary,
              {'p0': peer},
            ),
      steps: [
        ExecutionStep(
          plainTitle:
              'Register friend device "$peer" (untrusted encrypted: $isSender)',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanSyncthingAddDeviceStep,
            {'p0': peer},
          ),
          rpcMethod: 'syncthing.PUT /rest/config/devices/${req.normalizedDeviceId}',
          rpcParamsPreview: [
            {
              'deviceID': req.normalizedDeviceId,
              'name': peer,
              'untrusted': isSender,
            },
          ],
        ),
        ExecutionStep(
          plainTitle:
              'Configure ${req.syncthingFolderType} folder "$folder" (${req.containerSubPath})',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanSyncthingShareFolderStep,
            {'p0': folder},
          ),
          rpcMethod: 'syncthing.PUT /rest/config/folders/${req.folderId}',
          rpcParamsPreview: [
            {
              'id': req.folderId,
              'label': folder,
              'path': req.containerSubPath,
              'type': req.syncthingFolderType,
              'peer': req.normalizedDeviceId,
              if (isSender) 'encryptionPassword': '***REDACTED_PASSPHRASE***',
            },
          ],
        ),
      ],
      warnings: isSender
          ? const [
              'Save your encryption passphrase safely! Your friend CANNOT recover your files without this passphrase.',
            ]
          : const [
              'Your friend will configure their own encryption password on their NAS; files stored here appear as encrypted unreadable blocks.',
            ],
    );
  }

  Future<void> applyEncryptedPair({
    required SyncthingRestClient client,
    required SyncthingEncryptedPairRequest request,
  }) async {
    final err = validateRequest(request);
    if (err != null) {
      throw ArgumentError(err);
    }
    final isSender = request.role == SyncthingBackupRole.senderToFriend;
    await client.upsertPeerDevice(
      deviceId: request.normalizedDeviceId,
      name: request.peerName.trim(),
      untrusted: isSender,
    );
    await client.upsertEncryptedFolder(
      folderId: request.folderId,
      label: request.folderLabel.trim(),
      containerPath: request.containerSubPath,
      peerDeviceId: request.normalizedDeviceId,
      folderType: request.syncthingFolderType,
      encryptionPassword: isSender ? request.encryptionPassword.trim() : '',
    );
  }
}
