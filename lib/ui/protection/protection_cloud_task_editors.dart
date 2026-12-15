part of 'protection_task_editors.dart';

class CloudSyncTaskEditorSheet extends StatefulWidget {
  const CloudSyncTaskEditorSheet({
    super.key,
    this.existing,
    this.initialPath,
  });

  final CloudSyncTaskDto? existing;
  final String? initialPath;

  @override
  State<CloudSyncTaskEditorSheet> createState() =>
      _CloudSyncTaskEditorSheetState();
}

class _CloudSyncTaskEditorSheetState extends State<CloudSyncTaskEditorSheet> {
  late TextEditingController _descCtrl;
  late TextEditingController _pathCtrl;
  late TextEditingController _bucketCtrl;
  late TextEditingController _folderCtrl;
  late TextEditingController _encPassCtrl;
  late TextEditingController _encSaltCtrl;
  int? _credentialId;
  late String _direction;
  late String _transferMode;
  late bool _encryption;
  late bool _enabled;
  late _SchedulePreset _preset;
  late TextEditingController _hourCtrl;
  late TextEditingController _minCtrl;
  late TextEditingController _dowCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final creds = context.read<DataProtectionViewModel>().cloudCredentials;
    final datasets = context.read<DashboardViewModel>().snapshot?.datasets ?? const [];
    final defaultPath = datasets.isNotEmpty
        ? datasets.first.dataset.mountpoint
        : '/mnt/tank/photos';
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _pathCtrl = TextEditingController(
      text: e?.path ?? widget.initialPath ?? defaultPath,
    );
    _bucketCtrl = TextEditingController(text: e?.bucket ?? '');
    _folderCtrl = TextEditingController(text: e?.folder ?? '/backup');
    _encPassCtrl = TextEditingController();
    _encSaltCtrl = TextEditingController();
    _credentialId = e?.credentialsId ?? (creds.isNotEmpty ? creds.first.id : null);
    _direction = e?.direction ?? 'PUSH';
    _transferMode = e?.transferMode ?? 'COPY';
    _encryption = e?.encryption ?? false;
    _enabled = e?.enabled ?? true;
    final sched = e?.schedule ?? const CronScheduleDto();
    _preset = _inferPreset(sched);
    _hourCtrl = TextEditingController(text: sched.hour);
    _minCtrl = TextEditingController(text: sched.minute);
    _dowCtrl = TextEditingController(text: sched.dow);
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _pathCtrl.dispose();
    _bucketCtrl.dispose();
    _folderCtrl.dispose();
    _encPassCtrl.dispose();
    _encSaltCtrl.dispose();
    _hourCtrl.dispose();
    _minCtrl.dispose();
    _dowCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DataProtectionViewModel>();
    if (_credentialId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).protPleaseAddACloudCredential,
          ),
        ),
      );
      return;
    }
    final sched = _scheduleFromPreset(
      _preset,
      customHour: _hourCtrl.text,
      customMinute: _minCtrl.text,
      customDow: _dowCtrl.text,
    );
    final payload = <String, dynamic>{
      'description': _descCtrl.text.trim().isEmpty
          ? 'Cloud Sync ${_pathCtrl.text.trim()}'
          : _descCtrl.text.trim(),
      'direction': _direction,
      'transfer_mode': _transferMode,
      'path': _pathCtrl.text.trim(),
      'credentials': _credentialId,
      'attributes': <String, dynamic>{
        if (_bucketCtrl.text.trim().isNotEmpty) 'bucket': _bucketCtrl.text.trim(),
        'folder': _folderCtrl.text.trim(),
      },
      'encryption': _encryption,
      if (_encryption && _encPassCtrl.text.isNotEmpty)
        'encryption_password': _encPassCtrl.text,
      if (_encryption && _encSaltCtrl.text.isNotEmpty)
        'encryption_salt': _encSaltCtrl.text,
      'schedule': sched.toJson(),
      'enabled': _enabled,
    };

    final plan = vm.planSaveCloudSyncTask(
      taskId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveCloudSyncTask(
          taskId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Save failed');
      },
      successMessage: AppLocalizations.of(context).protCloudSyncTaskSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final creds = context.watch<DataProtectionViewModel>().cloudCredentials;

    return PoolDeckSheetScaffold(
      icon: Icons.cloud_sync_outlined,
      title: widget.existing != null
          ? (AppLocalizations.of(context).protEditCloudSyncTask)
          : (AppLocalizations.of(context).protNewCloudSyncTask),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('cloudsync_desc_field'),
                controller: _descCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).protTaskDescription,
                  hintText: AppLocalizations.of(context).protEGPhotosOffsiteSync,
                ),
              ),
              const SizedBox(height: 12),
              if (creds.isEmpty)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.semanticColors.attentionContainer
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppLocalizations.of(context).protNoCloudStorageAccountYet,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        key: const Key('cloudsync_inline_add_cred_btn'),
                        onPressed: () async {
                          final dpVm = context.read<DataProtectionViewModel>();
                          final beforeIds = creds.map((c) => c.id).toSet();
                          final created = await showPoolDeckActionSheet<bool>(
                            context: context,
                            desktopWidth: 520,
                            builder: (_) => const CloudCredentialEditorSheet(),
                          );
                          if (created == true && mounted) {
                            final after = dpVm.cloudCredentials;
                            final added = after
                                .where((c) => !beforeIds.contains(c.id))
                                .firstOrNull;
                            if (added != null) {
                              setState(() => _credentialId = added.id);
                            } else if (after.isNotEmpty) {
                              setState(() => _credentialId = after.last.id);
                            }
                          }
                        },
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: Text(AppLocalizations.of(context).protAddAccount),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        isExpanded: true,
                        key: const Key('cloudsync_cred_dropdown'),
                        initialValue: creds.any((c) => c.id == _credentialId)
                            ? _credentialId
                            : creds.first.id,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context).protCloudAccount,
                        ),
                        items: creds
                            .map(
                              (c) => DropdownMenuItem(
                                value: c.id,
                                child: Text('${c.name} (${c.providerType})'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _credentialId = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      key: const Key('cloudsync_inline_add_cred_btn'),
                      tooltip: AppLocalizations.of(context).protAddVerifyAccount,
                      onPressed: () async {
                        final dpVm = context.read<DataProtectionViewModel>();
                        final beforeIds = creds.map((c) => c.id).toSet();
                        final created = await showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 520,
                          builder: (_) => const CloudCredentialEditorSheet(),
                        );
                        if (created == true && mounted) {
                          final after = dpVm.cloudCredentials;
                          final added = after
                              .where((c) => !beforeIds.contains(c.id))
                              .firstOrNull;
                          if (added != null) {
                            setState(() => _credentialId = added.id);
                          }
                        }
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('cloudsync_path_field'),
                controller: _pathCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).protLocalPath,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('cloudsync_bucket_field'),
                      controller: _bucketCtrl,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).protBucketIfS3B2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _folderCtrl,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).protRemoteFolder,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                isExpanded: true,
                      initialValue: _direction,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context).protDirection),
                      items: [
                        DropdownMenuItem(value: 'PUSH', child: Text(AppLocalizations.of(context).protPushUpload)),
                        DropdownMenuItem(value: 'PULL', child: Text(AppLocalizations.of(context).protPullDownload)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _direction = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                isExpanded: true,
                      initialValue: _transferMode,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context).bayTransferMode),
                      items: [
                        DropdownMenuItem(value: 'COPY', child: Text(AppLocalizations.of(context).protCopySafe)),
                        DropdownMenuItem(value: 'SYNC', child: Text(AppLocalizations.of(context).protSyncMirror)),
                        DropdownMenuItem(value: 'MOVE', child: Text(AppLocalizations.of(context).protMove)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _transferMode = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  key: const Key('cloudsync_encryption_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protClientSideEncryption),
                  subtitle: Text(
                    AppLocalizations.of(context).protEncryptFilesBeforeLeavingTruenas,
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: _encryption,
                  onChanged: (v) => setState(() => _encryption = v),
                ),
              ),
              if (_encryption) ...[
                TextField(
                  key: const Key('cloudsync_enc_pass_field'),
                  controller: _encPassCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).protEncryptionPasswordRedacted,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _encSaltCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).protEncryptionSaltOptional,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _buildScheduleSelector(
                l10n: AppLocalizations.of(context),
                preset: _preset,
                onPresetChanged: (p) => setState(() => _preset = p),
                hourCtrl: _hourCtrl,
                minuteCtrl: _minCtrl,
                dowCtrl: _dowCtrl,
              ),
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protTaskEnabledaa44),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('cloudsync_save_btn'),
          onPressed: creds.isEmpty ? null : _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 4. Encrypted Cloud Backup (Restic) Editor (`cloud_backup.create / update`)
// ═════════════════════════════════════════════════════════════════════════════

class CloudBackupTaskEditorSheet extends StatefulWidget {
  const CloudBackupTaskEditorSheet({
    super.key,
    this.existing,
    this.initialPath,
  });

  final CloudBackupTaskDto? existing;
  final String? initialPath;

  @override
  State<CloudBackupTaskEditorSheet> createState() =>
      _CloudBackupTaskEditorSheetState();
}

class _CloudBackupTaskEditorSheetState extends State<CloudBackupTaskEditorSheet> {
  late TextEditingController _descCtrl;
  late TextEditingController _pathCtrl;
  late TextEditingController _bucketCtrl;
  late TextEditingController _folderCtrl;
  late TextEditingController _passwordCtrl;
  late TextEditingController _keepLastCtrl;
  int? _credentialId;
  late bool _enabled;
  late _SchedulePreset _preset;
  late TextEditingController _hourCtrl;
  late TextEditingController _minCtrl;
  late TextEditingController _dowCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final creds = context.read<DataProtectionViewModel>().cloudCredentials;
    final datasets = context.read<DashboardViewModel>().snapshot?.datasets ?? const [];
    final defaultPath = datasets.isNotEmpty
        ? datasets.first.dataset.mountpoint
        : '/mnt/tank/photos';
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _pathCtrl = TextEditingController(
      text: e?.path ?? widget.initialPath ?? defaultPath,
    );
    _bucketCtrl = TextEditingController(text: e?.bucket ?? '');
    _folderCtrl = TextEditingController(text: e?.folder ?? 'restic');
    _passwordCtrl = TextEditingController();
    _keepLastCtrl = TextEditingController(text: (e?.keepLast ?? 14).toString());
    _credentialId = e?.credentialsId ?? (creds.isNotEmpty ? creds.first.id : null);
    _enabled = e?.enabled ?? true;
    final sched = e?.schedule ?? const CronScheduleDto();
    _preset = _inferPreset(sched);
    _hourCtrl = TextEditingController(text: sched.hour);
    _minCtrl = TextEditingController(text: sched.minute);
    _dowCtrl = TextEditingController(text: sched.dow);
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _pathCtrl.dispose();
    _bucketCtrl.dispose();
    _folderCtrl.dispose();
    _passwordCtrl.dispose();
    _keepLastCtrl.dispose();
    _hourCtrl.dispose();
    _minCtrl.dispose();
    _dowCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DataProtectionViewModel>();
    if (_credentialId == null) return;
    if (widget.existing == null && _passwordCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).protResticBackupRequiresAnEncryption,
          ),
        ),
      );
      return;
    }
    final sched = _scheduleFromPreset(
      _preset,
      customHour: _hourCtrl.text,
      customMinute: _minCtrl.text,
      customDow: _dowCtrl.text,
    );
    final payload = <String, dynamic>{
      'description': _descCtrl.text.trim().isEmpty
          ? 'Encrypted Backup ${_pathCtrl.text.trim()}'
          : _descCtrl.text.trim(),
      'path': _pathCtrl.text.trim(),
      'credentials': _credentialId,
      'attributes': <String, dynamic>{
        if (_bucketCtrl.text.trim().isNotEmpty) 'bucket': _bucketCtrl.text.trim(),
        'folder': _folderCtrl.text.trim(),
      },
      if (_passwordCtrl.text.trim().isNotEmpty) 'password': _passwordCtrl.text.trim(),
      'keep_last': (int.tryParse(_keepLastCtrl.text.trim()) ?? 14).clamp(1, 365),
      'schedule': sched.toJson(),
      'enabled': _enabled,
    };

    final plan = vm.planSaveCloudBackupTask(
      taskId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveCloudBackupTask(
          taskId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Save failed');
      },
      successMessage: AppLocalizations.of(context).protEncryptedCloudBackupSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final creds = context.watch<DataProtectionViewModel>().cloudCredentials;

    return PoolDeckSheetScaffold(
      icon: Icons.enhanced_encryption_outlined,
      title: widget.existing != null
          ? (AppLocalizations.of(context).protEditEncryptedCloudBackup)
          : (AppLocalizations.of(context).protNewEncryptedCloudBackup),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('cloudbackup_desc_field'),
                controller: _descCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).protDescription,
                ),
              ),
              const SizedBox(height: 12),
              if (creds.isNotEmpty)
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: creds.any((c) => c.id == _credentialId)
                      ? _credentialId
                      : creds.first.id,
                  decoration: InputDecoration(labelText: AppLocalizations.of(context).protCloudCredential),
                  items: creds
                      .map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.providerType})')))
                      .toList(),
                  onChanged: (v) => setState(() => _credentialId = v),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _pathCtrl,
                decoration: InputDecoration(labelText: AppLocalizations.of(context).protSourcePath),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _bucketCtrl,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context).protBucket),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _folderCtrl,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context).protRepoFolder),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      key: const Key('cloudbackup_password_field'),
                      controller: _passwordCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: widget.existing == null
                            ? AppLocalizations.of(context).protResticPwdRequired
                            : AppLocalizations.of(context).protResticPwdReset,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _keepLastCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).protKeepLast,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildScheduleSelector(
                l10n: AppLocalizations.of(context),
                preset: _preset,
                onPresetChanged: (p) => setState(() => _preset = p),
                hourCtrl: _hourCtrl,
                minuteCtrl: _minCtrl,
                dowCtrl: _dowCtrl,
              ),
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protEnableddf17),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('cloudbackup_save_btn'),
          onPressed: creds.isEmpty ? null : _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 5. SSH Keychain Editor (`keychaincredential.*`)
// ═════════════════════════════════════════════════════════════════════════════

