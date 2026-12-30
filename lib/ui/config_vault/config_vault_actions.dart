import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'config_vault_dialogs.dart';
import 'package:pooldeck/ui/config_vault/config_vault_page.dart';

extension ConfigVaultActionsExtension on ConfigVaultPageState {
  Future<void> downloadOfficialBackup(DashboardViewModel vm) async {
    rebuild(() {
      downloading = true;
      error = null;
      statusBanner = null;
    });
    try {
      final rec = await vm.downloadOfficialConfigBackup(
        includeSecretSeed: includeSecrets,
        includePoolKeys: includeSecrets,
      );
      if (mounted) {
        rebuild(() {
          final encLabel = rec.isEncrypted ? ' • AES-256-GCM' : '';
          statusBanner = AppLocalizations.of(context).vaultSavedOfficialBackupSha256((rec.filename).toString(), (PoolDeckFormatters.formatBytes(rec.sizeBytes)).toString(), (encLabel).toString(), (rec.sha256Hex.substring(0, 12)).toString());
        });
        scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
        scrollToBannerIfNeeded();
      }
    } finally {
      if (mounted) rebuild(() => downloading = false);
    }
  }

  Future<void> downloadDirectToFile(DashboardViewModel vm) async {
    rebuild(() {
      downloading = true;
      error = null;
      statusBanner = null;
    });
    try {
      final raw = await vm.downloadRawOfficialConfigBackupBytes(
        includeSecretSeed: includeSecrets,
        includePoolKeys: includeSecrets,
      );
      if (!mounted) return;
      if (Platform.isAndroid) {
        final mimeType = raw.filename.endsWith('.tar')
            ? 'application/x-tar'
            : 'application/octet-stream';
        final safUri = await vm.exportBytesWithAndroidSaf(
          filename: raw.filename,
          mimeType: mimeType,
          bytes: Uint8List.fromList(raw.bytes),
        );
        if (mounted && safUri != null && safUri.isNotEmpty) {
          rebuild(() {
            statusBanner = AppLocalizations.of(context)
                .vaultExportedOfficialBackupTo(raw.filename);
          });
          scrollToBannerIfNeeded();
        }
        return;
      }
      final defaultBase = await vm.resolveDefaultBackupExportDirectory();
      if (!mounted) return;
      final defaultPath = defaultBase.isNotEmpty
          ? '$defaultBase${Platform.pathSeparator}${raw.filename}'
          : raw.filename;
      final savePick = await vm.pickSaveFileLocation(
        suggestedName: raw.filename,
        initialDirectory: defaultBase.isNotEmpty ? defaultBase : null,
        confirmButtonText: AppLocalizations.of(context).vaultExportBackup,
      );
      String? destPath = savePick.path;
      if (!savePick.usedNative && mounted) {
        destPath = await showDialog<String>(
          context: context,
          builder: (_) => ExportBackupPathDialog(
            defaultPath: defaultPath,
            isEncrypted: false,
          ),
        );
      }
      if (destPath == null || destPath.isEmpty || !mounted) return;
      final outFile = await vm.writeExportedBackupFile(
        destinationPath: destPath,
        bytes: raw.bytes,
        containsSecrets: includeSecrets,
      );
      if (mounted) {
        rebuild(() {
          statusBanner = AppLocalizations.of(context)
              .vaultExportedOfficialBackupTo(outFile.path);
        });
        scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
        scrollToBannerIfNeeded();
      }
    } finally {
      if (mounted) rebuild(() => downloading = false);
    }
  }

  Future<void> _editBackupNoteDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final l10n = AppLocalizations.of(context);
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => EditConfigNoteDialog(
        title: '${l10n.configVaultAddNoteAction}: ${record.filename}',
        hintText: l10n.configVaultNoteHint,
        initialNote: record.note,
      ),
    );
    if (saved != null && mounted) {
      try {
        await vm.updateBackupNote(record.id, saved);
      } catch (e) {
        if (mounted) {
          rebuild(
            () => error = AppLocalizations.of(context).formatUserError(e),
          );
          scrollToBannerIfNeeded();
        }
      }
    }
  }

  Future<bool> _checkExportBiometricIfNeeded(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
    String exportAuthReason,
    String exportAuthFailedMsg,
  ) async {
    if (!(record.includesSecretSeed || record.includesPoolKeys)) return true;
    final vault = vm.sessionRepository.vaultService;
    if (await vault.isBiometricLockEnabled()) {
      final result = await vault.authenticateBiometricDetailed(exportAuthReason);
      if (!result.authenticated) {
        if (mounted) {
          final msgL10n = AppLocalizations.of(context);
          rebuild(() {
            error = localizeBiometricFailure(
              msgL10n,
              result,
              fallback: exportAuthFailedMsg,
            );
          });
        }
        return false;
      }
    }
    return true;
  }

  Future<void> _exportBackupDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final exportAuthReason =
        AppLocalizations.of(context).vaultAuthenticateToExportATruenas;
    final exportAuthFailedMsg = AppLocalizations.of(context)
        .vaultBiometricAuthenticationFailedExportCancel;

    // Android: prefer zero-dependency native Storage Access Framework
    // (Intent.ACTION_CREATE_DOCUMENT) so users save straight into Downloads,
    // USB, or cloud storage instead of hidden app-private Scoped Storage.
    if (Platform.isAndroid) {
      final allowed = await _checkExportBiometricIfNeeded(
        vm,
        record,
        exportAuthReason,
        exportAuthFailedMsg,
      );
      if (!allowed || !mounted) return;
      try {
        final bytes = await vm.readOfficialConfigBackupBytes(record.id);
        final mimeType = record.filename.endsWith('.tar')
            ? 'application/x-tar'
            : 'application/octet-stream';
        final safUri = await vm.exportBytesWithAndroidSaf(
          filename: record.filename,
          mimeType: mimeType,
          bytes: Uint8List.fromList(bytes),
        );
        if (!mounted) return;
        if (safUri != null && safUri.isNotEmpty) {
          rebuild(() {
            error = null;
            statusBanner = AppLocalizations.of(context).vaultExportedViaSystemFilePicker((record.filename).toString());
          });
          scrollToBannerIfNeeded();
        }
        return;
      } on MissingPluginException {
        // Fallback to path dialog in headless/widget test harnesses.
      } on PlatformException catch (e) {
        if (e.code != 'SAF_UNAVAILABLE') {
          if (mounted) {
            rebuild(
              () => error =
                  e.message ?? AppLocalizations.of(context).formatUserError(e),
            );
            scrollToBannerIfNeeded();
          }
          return;
        }
      } catch (e) {
        if (mounted) {
          rebuild(
            () => error = AppLocalizations.of(context).formatUserError(e),
          );
          scrollToBannerIfNeeded();
        }
        return;
      }
    }

    final defaultBase = await vm.resolveDefaultBackupExportDirectory();
    if (!mounted) return;
    final defaultPath = defaultBase.isNotEmpty
        ? '$defaultBase${Platform.pathSeparator}${record.filename}'
        : record.filename;

    final savePick = await vm.pickSaveFileLocation(
      suggestedName: record.filename,
      initialDirectory: defaultBase.isNotEmpty ? defaultBase : null,
      confirmButtonText: AppLocalizations.of(context).vaultExportBackup,
    );
    String? confirmedPath = savePick.path;
    if (!savePick.usedNative) {
      if (!mounted) return;
      confirmedPath = await showDialog<String>(
        context: context,
        builder: (_) => ExportBackupPathDialog(
          defaultPath: defaultPath,
          isEncrypted: record.isEncrypted,
        ),
      );
    }
    if (confirmedPath == null || confirmedPath.isEmpty || !mounted) return;
    final allowed = await _checkExportBiometricIfNeeded(
      vm,
      record,
      exportAuthReason,
      exportAuthFailedMsg,
    );
    if (!allowed || !mounted) return;

    try {
      final out = await vm.exportOfficialConfigBackup(
        backupId: record.id,
        destinationPath: confirmedPath,
      );
      if (mounted) {
        rebuild(() {
          error = null;
          statusBanner = AppLocalizations.of(context).vaultExportedOfficialBackupTo((out.path).toString());
        });
        scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
        scrollToBannerIfNeeded();
      }
    }
  }

  Future<void> _restoreFromSavedBackup(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final profile = vm.sessionRepository.activeProfile;
    final hostname = vm.snapshot?.systemInfo.hostname ?? 'truenas';
    if (profile == null) return;
    try {
      final rawBytes = await vm.sessionRepository.configVaultService
          .readOfficialBackupBytes(
        serverId: profile.id,
        backupId: record.id,
      );
      if (!mounted) return;
      final uploadName = record.filename.endsWith('.pdenc')
          ? record.filename.substring(0, record.filename.length - 6)
          : record.filename;
      final bytes = Uint8List.fromList(rawBytes);
      final plan = vm.planUploadOfficialConfigBackup(
        filename: uploadName,
        byteLength: bytes.length,
        hostname: hostname,
      );
      final ok = await PoolDeckActionRunner.of(context).runAction(context,
        plan: plan,
        confirmationTextTarget: hostname,
        action: () => vm.uploadOfficialConfigBackup(
          bytes: bytes,
          filename: uploadName,
        ),
        successMessage: AppLocalizations.of(context).vaultUploadedToTruenasSystemWill((uploadName).toString()),
      );
      if (ok && mounted) {
        rebuild(() {
          error = null;
          statusBanner = AppLocalizations.of(context).vaultSubmittedOfficialConfigUploadRestore((uploadName).toString());
        });
        scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
        scrollToBannerIfNeeded();
      }
    }
  }

  Future<void> restoreFromLocalFile(DashboardViewModel vm) async {
    final hostname = vm.snapshot?.systemInfo.hostname ?? 'truenas';
    const maxBytes = 50 * 1024 * 1024;
    String? uploadName;
    Uint8List? uploadBytes;

    if (Platform.isAndroid) {
      try {
        final picked = await vm.pickFileToCacheWithAndroidSaf(
          maxBytes: maxBytes,
        );
        if (picked == null || !mounted) return;
        final cachedFile = File(picked.path);
        try {
          uploadName = picked.name;
          uploadBytes = await cachedFile.readAsBytes();
        } finally {
          try {
            if (await cachedFile.exists()) {
              await cachedFile.delete();
            }
          } catch (_) {}
        }
      } catch (e) {
        if (mounted) {
          rebuild(
            () => error = AppLocalizations.of(context).formatUserError(e),
          );
          scrollToBannerIfNeeded();
        }
        return;
      }
    } else {
      String? localPath;
      final openPick = await vm.pickOpenLocalFile(
        typeGroupLabel: 'TrueNAS Config (.tar, .db)',
        allowedExtensions: const ['tar', 'db'],
        confirmButtonText: AppLocalizations.of(context).vaultSelectConfigArchive,
      );
      if (openPick.usedNative) {
        final pickedFile = openPick.file;
        if (pickedFile == null) return;
        if (pickedFile.length > maxBytes) {
          if (mounted) {
            rebuild(() {
              error = AppLocalizations.of(context).vaultConfigArchiveExceeds50Mb;
            });
            scrollToBannerIfNeeded();
          }
          return;
        }
        uploadBytes = await pickedFile.readAsBytes();
        uploadName = pickedFile.name.isNotEmpty
            ? pickedFile.name
            : pickedFile.path.split(RegExp(r'[\\/]')).last;
      } else {
        if (!mounted) return;
        final l10n = AppLocalizations.of(context);
        localPath = await showPoolDeckInputDialog(
          context: context,
          title: l10n.vaultRestoreTruenasConfigFromFile,
          labelText: l10n.vaultLocalConfigArchivePath,
          hintText: '/path/to/freenas-v1.db or truenas-config.tar',
          fieldKey: const Key('config_restore_local_path_input'),
          confirmButtonKey: const Key('config_restore_local_next_btn'),
          confirmLabel: l10n.vaultContinue,
          allowEmpty: true,
        );
        if (localPath == null || localPath.isEmpty || !mounted) return;
        final file = File(localPath);
        if (!await file.exists()) {
          if (mounted) {
            rebuild(() {
              error = AppLocalizations.of(context).vaultConfigBackupFileNotFound((localPath).toString());
            });
            scrollToBannerIfNeeded();
          }
          return;
        }
        final len = await file.length();
        if (len > maxBytes) {
          if (mounted) {
            rebuild(() {
              error = AppLocalizations.of(context).vaultConfigArchiveExceeds50Mb;
            });
            scrollToBannerIfNeeded();
          }
          return;
        }
        uploadBytes = await file.readAsBytes();
        uploadName = file.uri.pathSegments.where((s) => s.isNotEmpty).last;
      }
    }

    if (!mounted) return;
    final resolvedName = uploadName;
    final resolvedBytes = uploadBytes;
    final plan = vm.planUploadOfficialConfigBackup(
      filename: resolvedName,
      byteLength: resolvedBytes.length,
      hostname: hostname,
    );
    final ok = await PoolDeckActionRunner.of(context).runAction(context,
      plan: plan,
      confirmationTextTarget: hostname,
      action: () => vm.uploadOfficialConfigBackup(
        bytes: resolvedBytes,
        filename: resolvedName,
      ),
      successMessage: AppLocalizations.of(context).vaultUploadedToTruenasSystemWillReboot((resolvedName).toString()),
    );
    if (ok && mounted) {
      rebuild(() {
        error = null;
        statusBanner = AppLocalizations.of(context).vaultSubmittedOfficialConfigUploadRestore((resolvedName).toString());
      });
      scrollToBannerIfNeeded();
    }
  }

  Future<void> _deleteBackupDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final dialogL10n = AppLocalizations.of(dialogCtx);
        return PoolDeckDialog(
          title: Text(dialogL10n.vaultDeleteLocalBackup),
          content: Text(
            dialogL10n.vaultPermanentlyDeleteFromYourLocal(
              record.filename.toString(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(dialogL10n.tofuCancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: dialogCtx.semanticColors.criticalFill,
                foregroundColor: dialogCtx.semanticColors.onCriticalFill,
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(dialogL10n.vaultDelete),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      try {
        await vm.deleteOfficialConfigBackup(record.id);
        if (mounted) {
          rebuild(() {
            statusBanner = AppLocalizations.of(context)
                .vaultDeletedLocalBackup((record.filename).toString());
          });
        }
      } catch (e) {
        if (mounted) {
          rebuild(
            () => error = AppLocalizations.of(context).formatUserError(e),
          );
          scrollToBannerIfNeeded();
        }
      }
    }
  }

  Future<void> addTargetNoteDialog(DashboardViewModel vm) async {
    final snap = vm.snapshot;
    if (snap == null) return;
    final l10n = AppLocalizations.of(context);
    final targets = <(String key, String label)>[
      for (final p in snap.pools) ('pool:${p.dto.name}', 'Pool ${p.dto.name}'),
      for (final s in snap.datasets) ('space:${s.dataset.id}', 'Space ${s.dataset.id}'),
      for (final a in snap.installedApps) ('app:${a.name}', 'App ${a.name}'),
      ('system:${snap.systemInfo.hostname}', 'System ${snap.systemInfo.hostname}'),
    ];
    if (targets.isEmpty) return;

    final result = await showDialog<({String targetKey, String label, String note})>(
      context: context,
      builder: (_) => EditConfigNoteWithTargetDialog(
        title: l10n.configVaultAddNoteAction,
        hintText: l10n.configVaultNoteHint,
        targets: targets,
        existingNotes: vm.configNotes,
      ),
    );
    if (result != null && mounted) {
      try {
        await vm.saveConfigNote(
          targetKey: result.targetKey,
          label: result.label,
          note: result.note,
        );
      } catch (e) {
        if (mounted) {
          rebuild(
            () => error = AppLocalizations.of(context).formatUserError(e),
          );
          scrollToBannerIfNeeded();
        }
      }
    }
  }

  Future<void> captureAudit(DashboardViewModel vm) async {
    rebuild(() {
      capturing = true;
      error = null;
      statusBanner = null;
    });
    try {
      final snap = await vm.captureAuditSnapshot();
      if (mounted) {
        rebuild(() {
          statusBanner = AppLocalizations.of(context).vaultCapturedDeclarativeAuditSnapshotPools((snap.poolSummaries.length).toString(), (snap.spaceSummaries.length).toString(), (snap.appSummaries.length).toString());
        });
        scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        rebuild(() => error = AppLocalizations.of(context).formatUserError(e));
        scrollToBannerIfNeeded();
      }
    } finally {
      if (mounted) rebuild(() => capturing = false);
    }
  }

  Future<void> editNoteDialog({
    required DashboardViewModel vm,
    required String targetKey,
    required String label,
    String initialNote = '',
  }) async {
    final l10n = AppLocalizations.of(context);
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => EditConfigNoteDialog(
        title: '${l10n.configVaultAddNoteAction}: $label',
        hintText: l10n.configVaultNoteHint,
        initialNote: initialNote,
      ),
    );
    if (saved != null && mounted) {
      try {
        await vm.saveConfigNote(
          targetKey: targetKey,
          label: label,
          note: saved,
        );
      } catch (e) {
        if (mounted) {
          rebuild(
            () => error = AppLocalizations.of(context).formatUserError(e),
          );
          scrollToBannerIfNeeded();
        }
      }
    }
  }

  String _fmtDate(DateTime dt) {
    final l = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  Widget buildBackupRecordItem(
    BuildContext context,
    DashboardViewModel vm,
    OfficialConfigBackupRecord b, {
    required bool isCompact,
  }) {
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final badgeColor = b.isEncrypted ? colors.healthy : colors.attention;
    final shaShort = b.sha256Hex.length >= 10
        ? '${b.sha256Hex.substring(0, 10)}…'
        : b.sha256Hex;
    final subtitleText =
        '${_fmtDate(b.createdAt)} • ${PoolDeckFormatters.formatBytes(b.sizeBytes)} • SHA256:$shaShort'
        '${b.note.isNotEmpty ? '\n${l10n.vaultNote}: ${b.note}' : ''}';

    final badge = Container(
      key: Key('config_backup_enc_badge_${b.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        b.isEncrypted ? l10n.vaultAes256Gcm : l10n.vaultUnencryptedDb,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: badgeColor,
        ),
      ),
    );

    final filenameText = Text(
      b.filename,
      key: Key('config_backup_filename_${b.id}'),
      maxLines: isCompact ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontWeight: FontWeight.w600,
        fontFamily: 'monospace',
        fontFamilyFallback: ['Roboto', 'DejaVu Sans Mono', 'sans-serif'],
        fontSize: 13,
      ),
    );

    final actionButtons = _buildBackupActionButtons(context, vm, b);
    if (isCompact) {
      return _buildCompactBackupRecordItem(
        context,
        b: b,
        badgeColor: badgeColor,
        filenameText: filenameText,
        badge: badge,
        subtitleText: subtitleText,
        actionButtons: actionButtons,
      );
    }

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        b.isEncrypted
            ? Icons.enhanced_encryption_outlined
            : Icons.storage_outlined,
        color: badgeColor,
      ),
      title: Row(
        children: [
          Expanded(child: filenameText),
          const SizedBox(width: 6),
          badge,
        ],
      ),
      subtitle: Text(subtitleText),
      trailing: actionButtons,
    );
  }

  Widget _buildBackupActionButtons(
    BuildContext context,
    DashboardViewModel vm,
    OfficialConfigBackupRecord b,
  ) {
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canRestoreConfig = vm.canDownloadOfficialConfigBackup &&
        SessionAccessPolicy.of(context).canWrite(const ['config.upload']);
    return Wrap(
      spacing: 2,
      children: [
        IconButton(
          tooltip: l10n.vaultEditNote,
          icon: const Icon(Icons.edit_note_rounded, size: 18),
          onPressed: () => _editBackupNoteDialog(vm, b),
        ),
        IconButton(
          key: Key('config_restore_backup_${b.id}'),
          color: colors.attention,
          tooltip: l10n.vaultRestoreThisBackupConfigUpload,
          icon: const Icon(Icons.settings_backup_restore_rounded, size: 18),
          onPressed: canRestoreConfig
              ? () => _restoreFromSavedBackup(vm, b)
              : null,
        ),
        IconButton(
          key: Key('config_export_backup_${b.id}'),
          tooltip: l10n.vaultExportToFile,
          icon: const Icon(Icons.save_alt_rounded, size: 18),
          onPressed: () => _exportBackupDialog(vm, b),
        ),
        IconButton(
          key: Key('config_delete_backup_${b.id}'),
          tooltip: l10n.vaultDeleteBackup,
          icon: Icon(
            Icons.delete_outline_rounded,
            size: 18,
            color: colors.critical,
          ),
          onPressed: () => _deleteBackupDialog(vm, b),
        ),
      ],
    );
  }

  Widget _buildCompactBackupRecordItem(
    BuildContext context, {
    required OfficialConfigBackupRecord b,
    required Color badgeColor,
    required Widget filenameText,
    required Widget badge,
    required String subtitleText,
    required Widget actionButtons,
  }) {
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    // Two-row compact layout for <560dp portrait phones so filenames always
    // retain full horizontal width instead of collapsing to 0px beside trailing icons.
    return Container(
      key: Key('config_backup_compact_item_${b.id}'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.cardBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  b.isEncrypted
                      ? Icons.enhanced_encryption_outlined
                      : Icons.storage_outlined,
                  size: 18,
                  color: badgeColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: filenameText),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              badge,
              Text(
                subtitleText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Align(alignment: Alignment.centerRight, child: actionButtons),
        ],
      ),
    );
  }
}
