part of 'config_vault_page.dart';

extension _ConfigVaultActions on _ConfigVaultPageState {
  Future<void> _downloadOfficialBackup(DashboardViewModel vm) async {
    _rebuild(() {
      _downloading = true;
      _error = null;
      _statusBanner = null;
    });
    try {
      final rec = await vm.downloadOfficialConfigBackup(
        includeSecretSeed: _includeSecrets,
        includePoolKeys: _includeSecrets,
      );
      if (mounted) {
        _rebuild(() {
          final encLabel = rec.isEncrypted ? ' • AES-256-GCM' : '';
          _statusBanner = AppLocalizations.of(context).vaultSavedOfficialBackupSha256((rec.filename).toString(), (PoolDeckFormatters.formatBytes(rec.sizeBytes)).toString(), (encLabel).toString(), (rec.sha256Hex.substring(0, 12)).toString());
        });
        _scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        _rebuild(() => _error = e.toString());
        _scrollToBannerIfNeeded();
      }
    } finally {
      if (mounted) _rebuild(() => _downloading = false);
    }
  }

  Future<void> _editBackupNoteDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final l10n = AppLocalizations.of(context);
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _EditConfigNoteDialog(
        title: '${l10n.configVaultAddNoteAction}: ${record.filename}',
        hintText: l10n.configVaultNoteHint,
        initialNote: record.note,
      ),
    );
    if (saved != null && mounted) {
      await vm.updateBackupNote(record.id, saved);
    }
  }

  Future<void> _exportBackupDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {

    final exportAuthReason =
        AppLocalizations.of(context).vaultAuthenticateToExportATruenas;
    final exportAuthFailedMsg = AppLocalizations.of(context)
        .vaultBiometricAuthenticationFailedExportCancel;

    // Biometric gate when exporting secret-containing archives if biometric lock is on.
    Future<bool> checkBiometricIfNeeded() async {
      if (!(record.includesSecretSeed || record.includesPoolKeys)) return true;
      final vault = vm.repository.vaultService;
      if (await vault.isBiometricLockEnabled()) {
        final ok = await vault.authenticateBiometric(exportAuthReason);
        if (!ok) {
          if (mounted) {
            _rebuild(() {
              _error = exportAuthFailedMsg;
            });
          }
          return false;
        }
      }
      return true;
    }

    // Android: prefer zero-dependency native Storage Access Framework
    // (Intent.ACTION_CREATE_DOCUMENT) so users save straight into Downloads,
    // USB, or cloud storage instead of hidden app-private Scoped Storage.
    if (Platform.isAndroid) {
      if (!await checkBiometricIfNeeded() || !mounted) return;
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
          _rebuild(() {
            _error = null;
            _statusBanner = AppLocalizations.of(context).vaultExportedViaSystemFilePicker((record.filename).toString());
          });
          _scrollToBannerIfNeeded();
        }
        return;
      } on MissingPluginException {
        // Fallback to path dialog in headless/widget test harnesses.
      } on PlatformException catch (e) {
        if (e.code != 'SAF_UNAVAILABLE') {
          if (mounted) {
            _rebuild(() => _error = e.message ?? e.toString());
            _scrollToBannerIfNeeded();
          }
          return;
        }
      } catch (e) {
        if (mounted) {
          _rebuild(() => _error = e.toString());
          _scrollToBannerIfNeeded();
        }
        return;
      }
    }

    final defaultBase = await vm.resolveDefaultBackupExportDirectory();
    if (!mounted) return;
    final defaultPath = defaultBase.isNotEmpty
        ? '$defaultBase${Platform.pathSeparator}${record.filename}'
        : record.filename;

    String? confirmedPath;
    var usedNativeSavePicker = !Platform.environment.containsKey('FLUTTER_TEST') &&
        !WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (usedNativeSavePicker) {
      try {
        final location = await getSaveLocation(
          suggestedName: record.filename,
          initialDirectory: defaultBase.isNotEmpty ? defaultBase : null,
          confirmButtonText: AppLocalizations.of(context).vaultExportBackup,
        );
        confirmedPath = location?.path;
      } on MissingPluginException {
        usedNativeSavePicker = false;
      } on UnimplementedError {
        usedNativeSavePicker = false;
      } catch (_) {
        usedNativeSavePicker = false;
      }
    }

    if (!usedNativeSavePicker) {
      if (!mounted) return;
      confirmedPath = await showDialog<String>(
        context: context,
        builder: (_) => _ExportBackupPathDialog(
          defaultPath: defaultPath,
          isEncrypted: record.isEncrypted,
        ),
      );
    }
    if (confirmedPath == null || confirmedPath.isEmpty || !mounted) return;
    if (!await checkBiometricIfNeeded() || !mounted) return;

    try {
      final out = await vm.exportOfficialConfigBackup(
        backupId: record.id,
        destinationPath: confirmedPath,
      );
      if (mounted) {
        _rebuild(() {
          _error = null;
          _statusBanner = AppLocalizations.of(context).vaultExportedOfficialBackupTo((out.path).toString());
        });
        _scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        _rebuild(() => _error = e.toString());
        _scrollToBannerIfNeeded();
      }
    }
  }

  Future<void> _restoreFromSavedBackup(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final profile = vm.repository.activeProfile;
    final hostname = vm.snapshot?.systemInfo.hostname ?? 'truenas';
    if (profile == null) return;
    try {
      final rawBytes = await vm.repository.configVaultService
          .readOfficialBackupBytes(
        serverId: profile.id,
        backupId: record.id,
      );
      if (!mounted) return;
      final uploadName = record.filename.endsWith('.pdenc')
          ? record.filename.substring(0, record.filename.length - 6)
          : record.filename;
      final bytes = Uint8List.fromList(rawBytes);
      final plan = vm.repository.planUploadOfficialConfigBackup(
        filename: uploadName,
        byteLength: bytes.length,
        hostname: hostname,
        isZh: isZh,
      );
      final ok = await confirmAndRunOpsAction(
        context,
        plan: plan,
        confirmationTextTarget: hostname,
        action: () => vm.repository.uploadOfficialConfigBackup(
          bytes: bytes,
          filename: uploadName,
        ),
        successMessage: AppLocalizations.of(context).vaultUploadedToTruenasSystemWill((uploadName).toString()),
      );
      if (ok && mounted) {
        _rebuild(() {
          _error = null;
          _statusBanner = AppLocalizations.of(context).vaultSubmittedOfficialConfigUploadRestore((uploadName).toString());
        });
        _scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        _rebuild(() => _error = e.toString());
        _scrollToBannerIfNeeded();
      }
    }
  }

  Future<void> _restoreFromLocalFile(DashboardViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
          _rebuild(() => _error = e.toString());
          _scrollToBannerIfNeeded();
        }
        return;
      }
    } else {
      String? localPath;
      var usedNativeOpenPicker = !Platform.environment.containsKey('FLUTTER_TEST') &&
          !WidgetsBinding.instance.runtimeType.toString().contains('Test');
      if (usedNativeOpenPicker) {
        try {
          final pickedFile = await openFile(
            acceptedTypeGroups: const [
              XTypeGroup(
                label: 'TrueNAS Config (.tar, .db)',
                extensions: ['tar', 'db'],
              ),
            ],
            confirmButtonText: AppLocalizations.of(context).vaultSelectConfigArchive,
          );
          if (pickedFile == null) return;
          final len = await pickedFile.length();
          if (len > maxBytes) {
            if (mounted) {
              _rebuild(() {
                _error = AppLocalizations.of(context).vaultConfigArchiveExceeds50Mb;
              });
              _scrollToBannerIfNeeded();
            }
            return;
          }
          uploadBytes = await pickedFile.readAsBytes();
          uploadName = pickedFile.name.isNotEmpty
              ? pickedFile.name
              : pickedFile.path.split(RegExp(r'[\\/]')).last;
        } on MissingPluginException {
          usedNativeOpenPicker = false;
        } on UnimplementedError {
          usedNativeOpenPicker = false;
        } catch (_) {
          usedNativeOpenPicker = false;
        }
      }

      if (!usedNativeOpenPicker) {
        if (!mounted) return;
        final pathCtrl = TextEditingController();
        localPath = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              AppLocalizations.of(context).vaultRestoreTruenasConfigFromFile,
            ),
            content: TextField(
              key: const Key('config_restore_local_path_input'),
              controller: pathCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).vaultLocalConfigArchivePath,
                hintText: '/path/to/freenas-v1.db or truenas-config.tar',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(AppLocalizations.of(context).tofuCancel),
              ),
              FilledButton(
                key: const Key('config_restore_local_next_btn'),
                onPressed: () => Navigator.of(ctx).pop(pathCtrl.text.trim()),
                child: Text(AppLocalizations.of(context).vaultContinue),
              ),
            ],
          ),
        );
        pathCtrl.dispose();
        if (localPath == null || localPath.isEmpty || !mounted) return;
        final file = File(localPath);
        if (!await file.exists()) {
          if (mounted) {
            _rebuild(() {
              _error = AppLocalizations.of(context).vaultConfigBackupFileNotFound((localPath).toString());
            });
            _scrollToBannerIfNeeded();
          }
          return;
        }
        final len = await file.length();
        if (len > maxBytes) {
          if (mounted) {
            _rebuild(() {
              _error = AppLocalizations.of(context).vaultConfigArchiveExceeds50Mb;
            });
            _scrollToBannerIfNeeded();
          }
          return;
        }
        uploadBytes = await file.readAsBytes();
        uploadName = file.uri.pathSegments.where((s) => s.isNotEmpty).last;
      }
    }

    if (!mounted || uploadName == null || uploadBytes == null) return;
    final resolvedName = uploadName;
    final resolvedBytes = uploadBytes;
    final plan = vm.repository.planUploadOfficialConfigBackup(
      filename: resolvedName,
      byteLength: resolvedBytes.length,
      hostname: hostname,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      confirmationTextTarget: hostname,
      action: () => vm.repository.uploadOfficialConfigBackup(
        bytes: resolvedBytes,
        filename: resolvedName,
      ),
      successMessage: AppLocalizations.of(context).vaultUploadedToTruenasSystemWillcb63((resolvedName).toString()),
    );
    if (ok && mounted) {
      _rebuild(() {
        _error = null;
        _statusBanner = AppLocalizations.of(context).vaultSubmittedOfficialConfigUploadRestore((resolvedName).toString());
      });
      _scrollToBannerIfNeeded();
    }
  }

  Future<void> _deleteBackupDialog(
    DashboardViewModel vm,
    OfficialConfigBackupRecord record,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context).vaultDeleteLocalBackup),
        content: Text(
          AppLocalizations.of(context).vaultPermanentlyDeleteFromYourLocal((record.filename).toString()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppLocalizations.of(ctx).dryRunCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.semanticColors.critical,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(AppLocalizations.of(context).vaultDelete),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await vm.deleteOfficialConfigBackup(record.id);
      if (mounted) {
        _rebuild(() {
          _statusBanner = AppLocalizations.of(context).vaultDeletedLocalBackup((record.filename).toString());
        });
      }
    }
  }

  Future<void> _addTargetNoteDialog(DashboardViewModel vm) async {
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
      builder: (_) => _EditConfigNoteWithTargetDialog(
        title: l10n.configVaultAddNoteAction,
        hintText: l10n.configVaultNoteHint,
        targets: targets,
        existingNotes: vm.configNotes,
      ),
    );
    if (result != null && mounted) {
      await vm.saveConfigNote(
        targetKey: result.targetKey,
        label: result.label,
        note: result.note,
      );
    }
  }

  Future<void> _captureAudit(DashboardViewModel vm) async {
    _rebuild(() {
      _capturing = true;
      _error = null;
      _statusBanner = null;
    });
    try {
      final snap = await vm.captureAuditSnapshot();
      if (mounted) {
        _rebuild(() {
          _statusBanner = AppLocalizations.of(context).vaultCapturedDeclarativeAuditSnapshotPools((snap.poolSummaries.length).toString(), (snap.spaceSummaries.length).toString(), (snap.appSummaries.length).toString());
        });
        _scrollToBannerIfNeeded();
      }
    } catch (e) {
      if (mounted) {
        _rebuild(() => _error = e.toString());
        _scrollToBannerIfNeeded();
      }
    } finally {
      if (mounted) _rebuild(() => _capturing = false);
    }
  }

  Future<void> _editNoteDialog({
    required DashboardViewModel vm,
    required String targetKey,
    required String label,
    String initialNote = '',
  }) async {
    final l10n = AppLocalizations.of(context);
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _EditConfigNoteDialog(
        title: '${l10n.configVaultAddNoteAction}: $label',
        hintText: l10n.configVaultNoteHint,
        initialNote: initialNote,
      ),
    );
    if (saved != null && mounted) {
      await vm.saveConfigNote(
        targetKey: targetKey,
        label: label,
        note: saved,
      );
    }
  }

  String _fmtDate(DateTime dt) {
    final l = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  Widget _buildBackupRecordItem(
    BuildContext context,
    DashboardViewModel vm,
    OfficialConfigBackupRecord b, {
    required bool isZh,
    required bool isCompact,
  }) {
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final badgeColor = b.isEncrypted ? colors.healthy : colors.attention;
    final badgeLabel = b.isEncrypted
        ? (AppLocalizations.of(context).vaultAes256Gcm)
        : (AppLocalizations.of(context).vaultUnencryptedDb);
    final shaShort = b.sha256Hex.length >= 10
        ? '${b.sha256Hex.substring(0, 10)}…'
        : b.sha256Hex;
    final subtitleText =
        '${_fmtDate(b.createdAt)} • ${PoolDeckFormatters.formatBytes(b.sizeBytes)} • SHA256:$shaShort'
        '${b.note.isNotEmpty ? '\n${AppLocalizations.of(context).vaultNote}: ${b.note}' : ''}';

    final badge = Container(
      key: Key('config_backup_enc_badge_${b.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        badgeLabel,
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
        fontFamilyFallback: [
          'Roboto',
          'DejaVu Sans Mono',
          'sans-serif',
        ],
        fontSize: 13,
      ),
    );

    final actionButtons = Wrap(
      spacing: 2,
      children: [
        IconButton(
          tooltip: AppLocalizations.of(context).vaultEditNote,
          icon: const Icon(Icons.edit_note_rounded, size: 18),
          onPressed: () => _editBackupNoteDialog(vm, b),
        ),
        IconButton(
          key: Key('config_restore_backup_${b.id}'),
          tooltip: AppLocalizations.of(context).vaultRestoreThisBackupConfigUpload,
          icon: Icon(
            Icons.settings_backup_restore_rounded,
            size: 18,
            color: vm.canDownloadOfficialConfigBackup
                ? colors.attention
                : null,
          ),
          onPressed: vm.canDownloadOfficialConfigBackup
              ? () => _restoreFromSavedBackup(vm, b)
              : null,
        ),
        IconButton(
          key: Key('config_export_backup_${b.id}'),
          tooltip: AppLocalizations.of(context).vaultExportToFile,
          icon: const Icon(Icons.save_alt_rounded, size: 18),
          onPressed: () => _exportBackupDialog(vm, b),
        ),
        IconButton(
          key: Key('config_delete_backup_${b.id}'),
          tooltip: AppLocalizations.of(context).vaultDeleteBackup,
          icon: Icon(
            Icons.delete_outline_rounded,
            size: 18,
            color: colors.critical,
          ),
          onPressed: () => _deleteBackupDialog(vm, b),
        ),
      ],
    );

    if (isCompact) {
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
            Align(
              alignment: Alignment.centerRight,
              child: actionButtons,
            ),
          ],
        ),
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

}
