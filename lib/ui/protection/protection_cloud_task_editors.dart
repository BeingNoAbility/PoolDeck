import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/protection/protection_task_editors.dart';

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
  late ProtectionSchedulePreset _preset;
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
    _preset = inferProtectionSchedulePreset(sched);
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
    final sched = protectionScheduleFromPreset(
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

    final ok = await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: vm.repository.saveCloudSyncTaskOp(
        taskId: widget.existing?.id,
        payload: payload,
      ),
      execute: vm.executeOperation,
      successMessage: AppLocalizations.of(context).protCloudSyncTaskSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _addCloudCredentialInline(List<CloudSyncCredentialDto> creds) async {
    if (!SessionAccessPolicy.of(context, listen: false)
        .canWrite(const ['cloudsync.credentials.create'])) {
      return;
    }
    final dpVm = context.read<DataProtectionViewModel>();
    final beforeIds = creds.map((c) => c.id).toSet();
    final created = await showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const CloudCredentialEditorSheet(),
    );
    if (created == true && mounted) {
      final after = dpVm.cloudCredentials;
      final added = after.where((c) => !beforeIds.contains(c.id)).firstOrNull;
      if (added != null) {
        setState(() => _credentialId = added.id);
      } else if (after.isNotEmpty) {
        setState(() => _credentialId = after.last.id);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final creds = context.watch<DataProtectionViewModel>().cloudCredentials;
    final l10n = AppLocalizations.of(context);

    final syncMethods = [
      widget.existing != null ? 'cloudsync.update' : 'cloudsync.create',
    ];
    final canSaveSync = SessionAccessPolicy.of(context).canWrite(syncMethods);

    return PoolDeckSheetScaffold(
      icon: Icons.cloud_sync_outlined,
      title: widget.existing != null ? l10n.protEditCloudSyncTask : l10n.protNewCloudSyncTask,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: syncMethods,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('cloudsync_desc_field'),
            controller: _descCtrl,
            decoration: InputDecoration(
              labelText: l10n.protTaskDescription,
              hintText: l10n.protEGPhotosOffsiteSync,
            ),
          ),
          const SizedBox(height: 12),
          _buildCredentialSelector(context, creds),
          const SizedBox(height: 12),
          TextField(
            key: const Key('cloudsync_path_field'),
            controller: _pathCtrl,
            decoration: InputDecoration(labelText: l10n.protLocalPath),
          ),
          const SizedBox(height: 12),
          _buildTransferAndEncryptionFields(context),
          const SizedBox(height: 14),
          buildProtectionScheduleSelector(
            l10n: l10n,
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
              title: Text(l10n.protTaskEnabledSchedule),
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('cloudsync_save_btn'),
          onPressed: (creds.isEmpty || !canSaveSync) ? null : _submit,
          child: Text(l10n.acctReviewSave),
        ),
      ],
    );
  }

  Widget _buildCredentialSelector(
    BuildContext context,
    List<CloudSyncCredentialDto> creds,
  ) {
    final l10n = AppLocalizations.of(context);
    if (creds.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: context.semanticColors.attentionContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(l10n.protNoCloudStorageAccountYet, style: const TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              key: const Key('cloudsync_inline_add_cred_btn'),
              onPressed: () => _addCloudCredentialInline(creds),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(l10n.protAddAccount),
            ),
          ],
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: DropdownButtonFormField<int>(
            isExpanded: true,
            key: const Key('cloudsync_cred_dropdown'),
            initialValue: creds.any((c) => c.id == _credentialId) ? _credentialId : creds.first.id,
            decoration: InputDecoration(labelText: l10n.protCloudAccount),
            items: creds
                .map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.providerType})')))
                .toList(),
            onChanged: (v) => setState(() => _credentialId = v),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          key: const Key('cloudsync_inline_add_cred_btn'),
          tooltip: l10n.protAddVerifyAccount,
          onPressed: () => _addCloudCredentialInline(creds),
          icon: const Icon(Icons.add_rounded, size: 18),
        ),
      ],
    );
  }

  Widget _buildTransferAndEncryptionFields(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('cloudsync_bucket_field'),
                controller: _bucketCtrl,
                decoration: InputDecoration(labelText: l10n.protBucketIfS3B2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _folderCtrl,
                decoration: InputDecoration(labelText: l10n.protRemoteFolder),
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
                decoration: InputDecoration(labelText: l10n.protDirection),
                items: [
                  DropdownMenuItem(value: 'PUSH', child: Text(l10n.protPushUpload)),
                  DropdownMenuItem(value: 'PULL', child: Text(l10n.protPullDownload)),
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
                decoration: InputDecoration(labelText: l10n.bayTransferMode),
                items: [
                  DropdownMenuItem(value: 'COPY', child: Text(l10n.protCopySafe)),
                  DropdownMenuItem(value: 'SYNC', child: Text(l10n.protSyncMirror)),
                  DropdownMenuItem(value: 'MOVE', child: Text(l10n.protMove)),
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
            title: Text(l10n.protClientSideEncryption),
            subtitle: Text(l10n.protEncryptFilesBeforeLeavingTruenas, style: const TextStyle(fontSize: 12)),
            value: _encryption,
            onChanged: (v) => setState(() => _encryption = v),
          ),
        ),
        if (_encryption) ...[
          TextField(
            key: const Key('cloudsync_enc_pass_field'),
            controller: _encPassCtrl,
            obscureText: true,
            decoration: InputDecoration(labelText: l10n.protEncryptionPasswordRedacted),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _encSaltCtrl,
            obscureText: true,
            decoration: InputDecoration(labelText: l10n.protEncryptionSaltOptional),
          ),
        ],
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
  late ProtectionSchedulePreset _preset;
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
    _preset = inferProtectionSchedulePreset(sched);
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
    final sched = protectionScheduleFromPreset(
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

    final ok = await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: vm.repository.saveCloudBackupTaskOp(
        taskId: widget.existing?.id,
        payload: payload,
      ),
      execute: vm.executeOperation,
      successMessage: AppLocalizations.of(context).protEncryptedCloudBackupSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final creds = context.watch<DataProtectionViewModel>().cloudCredentials;

    final backupMethods = [
      widget.existing != null ? 'cloud_backup.update' : 'cloud_backup.create',
    ];
    final canSaveBackup =
        SessionAccessPolicy.of(context).canWrite(backupMethods);

    return PoolDeckSheetScaffold(
      icon: Icons.enhanced_encryption_outlined,
      title: widget.existing != null
          ? (AppLocalizations.of(context).protEditEncryptedCloudBackup)
          : (AppLocalizations.of(context).protNewEncryptedCloudBackup),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: backupMethods,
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
              buildProtectionScheduleSelector(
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
                  title: Text(AppLocalizations.of(context).protEnabledScheduled),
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
          onPressed: (creds.isEmpty || !canSaveBackup) ? null : _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 5. SSH Keychain Editor (`keychaincredential.*`)
// ═════════════════════════════════════════════════════════════════════════════

