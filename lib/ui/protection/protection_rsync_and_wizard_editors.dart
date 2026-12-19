import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/protection/protection_task_editors.dart';

class RsyncTaskEditorSheet extends StatefulWidget {
  const RsyncTaskEditorSheet({super.key, this.existing});

  final RsyncTaskDto? existing;

  @override
  State<RsyncTaskEditorSheet> createState() => _RsyncTaskEditorSheetState();
}

class _RsyncTaskEditorSheetState extends State<RsyncTaskEditorSheet> {
  late TextEditingController _descCtrl;
  late TextEditingController _pathCtrl;
  late TextEditingController _userCtrl;
  late TextEditingController _remoteHostCtrl;
  late TextEditingController _remotePortCtrl;
  late TextEditingController _remotePathCtrl;
  int? _sshCredId;
  late bool _sshKeyscan;
  late String _mode;
  late String _direction;
  late bool _recursive;
  late bool _compress;
  late bool _delete;
  late bool _enabled;
  late ProtectionSchedulePreset _preset;
  late TextEditingController _hourCtrl;
  late TextEditingController _minCtrl;
  late TextEditingController _dowCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final sshConns = context
        .read<DataProtectionViewModel>()
        .keychainCredentials
        .where((c) => c.isSshConnection)
        .toList(growable: false);
    _descCtrl = TextEditingController(text: e?.desc ?? '');
    _pathCtrl = TextEditingController(text: e?.path ?? '/mnt/tank/photos');
    _userCtrl = TextEditingController(text: e?.user ?? 'root');
    _remoteHostCtrl = TextEditingController(text: e?.remoteHost ?? '');
    _remotePortCtrl = TextEditingController(text: (e?.remotePort ?? 22).toString());
    _remotePathCtrl = TextEditingController(
      text: (e?.mode == 'MODULE' ? e?.remoteModule : e?.remotePath) ?? '/backup',
    );
    _sshCredId = e?.sshCredentialsId ?? (e == null && sshConns.isNotEmpty ? sshConns.first.id : null);
    _sshKeyscan = e?.sshKeyscan ?? false;
    _mode = e?.mode ?? 'SSH';
    _direction = e?.direction ?? 'PUSH';
    _recursive = e?.recursive ?? true;
    _compress = e?.compress ?? true;
    _delete = e?.delete ?? false;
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
    _userCtrl.dispose();
    _remoteHostCtrl.dispose();
    _remotePortCtrl.dispose();
    _remotePathCtrl.dispose();
    _hourCtrl.dispose();
    _minCtrl.dispose();
    _dowCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final vm = context.read<DataProtectionViewModel>();
    final sched = protectionScheduleFromPreset(
      _preset,
      customHour: _hourCtrl.text,
      customMinute: _minCtrl.text,
      customDow: _dowCtrl.text,
    );
    final parsedPort =
        (int.tryParse(_remotePortCtrl.text.trim()) ?? 22).clamp(1, 65535);
    final useKeychainSsh = _mode == 'SSH' && _sshCredId != null;
    final payload = <String, dynamic>{
      'desc': _descCtrl.text.trim(),
      'path': _pathCtrl.text.trim(),
      'user': _userCtrl.text.trim().isEmpty ? 'root' : _userCtrl.text.trim(),
      'mode': _mode,
      'direction': _direction,
      if (!useKeychainSsh) 'remotehost': _remoteHostCtrl.text.trim(),
      if (_mode == 'SSH' && !useKeychainSsh) 'remoteport': parsedPort,
      if (_mode == 'SSH' && useKeychainSsh) 'ssh_credentials': _sshCredId,
      if (_mode == 'SSH' && !useKeychainSsh) 'ssh_keyscan': _sshKeyscan,
      if (_mode == 'SSH') 'remotepath': _remotePathCtrl.text.trim(),
      if (_mode == 'MODULE') 'remotemodule': _remotePathCtrl.text.trim(),
      'recursive': _recursive,
      'compress': _compress,
      'delete': _delete,
      'schedule': sched.toJson(),
      'enabled': _enabled,
    };

    final ok = await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: vm.repository.saveRsyncTaskOp(
        taskId: widget.existing?.id,
        payload: payload,
      ),
      execute: (o) => vm.executeOperation(o, refreshDashboard: false),
      successMessage: AppLocalizations.of(context).protRsyncTaskSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rsyncMethods = [
      widget.existing != null ? 'rsynctask.update' : 'rsynctask.create',
    ];
    final canSaveRsync = SessionAccessPolicy.of(context).canWrite(rsyncMethods);
    return PoolDeckSheetScaffold(
      icon: Icons.compare_arrows_rounded,
      title: widget.existing != null ? l10n.protEditRsyncTask : l10n.protNewRsyncTask,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: rsyncMethods,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('rsync_desc_field'),
            controller: _descCtrl,
            decoration: InputDecoration(labelText: l10n.opsDescription),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pathCtrl,
            decoration: InputDecoration(labelText: l10n.protLocalPath),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _mode,
                  decoration: InputDecoration(labelText: l10n.protMode),
                  items: const [
                    DropdownMenuItem(value: 'SSH', child: Text('SSH')),
                    DropdownMenuItem(value: 'MODULE', child: Text('MODULE')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _mode = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _direction,
                  decoration: InputDecoration(labelText: l10n.protReplicationDirection),
                  items: [
                    DropdownMenuItem(value: 'PUSH', child: Text(l10n.protPush)),
                    DropdownMenuItem(value: 'PULL', child: Text(l10n.protPull)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _direction = v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildRemoteConnectionFields(context),
          const SizedBox(height: 12),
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
              title: Text(l10n.protCompressTransfer),
              value: _compress,
              onChanged: (v) => setState(() => _compress = v),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.protDeleteExtraFilesOnDestination),
              value: _delete,
              onChanged: (v) => setState(() => _delete = v),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.protEnabledTask),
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
          key: const Key('rsync_save_btn'),
          onPressed: !canSaveRsync ? null : _submit,
          child: Text(l10n.acctReviewSave),
        ),
      ],
    );
  }

  Widget _buildRemoteConnectionFields(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sshConns = context
        .watch<DataProtectionViewModel>()
        .keychainCredentials
        .where((c) => c.isSshConnection)
        .toList(growable: false);
    final effectiveCred = sshConns.any((c) => c.id == _sshCredId) ? _sshCredId : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_mode == 'SSH') ...[
          DropdownButtonFormField<int?>(
            key: const Key('rsync_ssh_cred_dropdown'),
            isExpanded: true,
            initialValue: effectiveCred,
            decoration: InputDecoration(
              labelText: l10n.protSshAuthKeychainCredentialRecommended,
            ),
            items: [
              DropdownMenuItem<int?>(
                value: null,
                child: Text(l10n.protManualHostUserPrivateKey),
              ),
              for (final c in sshConns)
                DropdownMenuItem<int?>(
                  value: c.id,
                  child: Text('${c.name} (${c.host})'),
                ),
            ],
            onChanged: (v) => setState(() => _sshCredId = v),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            if (_mode != 'SSH' || _sshCredId == null) ...[
              Expanded(
                flex: 3,
                child: TextField(
                  key: const Key('rsync_host_field'),
                  controller: _remoteHostCtrl,
                  decoration: InputDecoration(labelText: l10n.protRemoteHostIp),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (_mode == 'SSH' && _sshCredId == null) ...[
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('rsync_port_field'),
                  controller: _remotePortCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l10n.protSshPort),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              flex: 2,
              child: TextField(
                controller: _userCtrl,
                decoration: InputDecoration(labelText: l10n.protUser),
              ),
            ),
          ],
        ),
        if (_mode == 'SSH' && _sshCredId == null)
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.protAutoScanRemoteHostKey),
              value: _sshKeyscan,
              onChanged: (v) => setState(() => _sshKeyscan = v),
            ),
          ),
        const SizedBox(height: 10),
        TextField(
          controller: _remotePathCtrl,
          decoration: InputDecoration(
            labelText: _mode == 'SSH' ? l10n.protRemotePath : l10n.protRemoteModule,
          ),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 8. Plain-Language 3-2-1 One-Click Backup Wizard
// ═════════════════════════════════════════════════════════════════════════════

class ThreeTwoOneBackupWizardSheet extends StatefulWidget {
  const ThreeTwoOneBackupWizardSheet({super.key});

  @override
  State<ThreeTwoOneBackupWizardSheet> createState() =>
      _ThreeTwoOneBackupWizardSheetState();
}

class _ThreeTwoOneBackupWizardSheetState
    extends State<ThreeTwoOneBackupWizardSheet> {
  String _selectedDataset = '';
  String _selectedPath = '/mnt/tank/photos';
  String _protectionKind = 'snapshot'; // snapshot, cloudsync, cloudbackup, replication

  @override
  void initState() {
    super.initState();
    final datasets = context.read<DashboardViewModel>().snapshot?.datasets ?? const [];
    if (datasets.isNotEmpty) {
      _selectedDataset = datasets.first.dataset.name;
      _selectedPath = datasets.first.dataset.mountpoint;
    } else {
      _selectedDataset = '';
      _selectedPath = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isPro = Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final datasets = context.watch<DashboardViewModel>().snapshot?.datasets ?? const [];
    final effectiveKind = (!isPro &&
            (_protectionKind == 'cloudbackup' || _protectionKind == 'replication'))
        ? 'snapshot'
        : _protectionKind;

    final requiredMethods = switch (effectiveKind) {
      'cloudsync' => const ['cloudsync.create'],
      'cloudbackup' => const ['cloud_backup.create'],
      'replication' => const ['replication.create'],
      _ => const ['pool.snapshottask.create'],
    };
    final canConfigureBackup =
        SessionAccessPolicy.of(context).canWrite(requiredMethods);

    return PoolDeckSheetScaffold(
      icon: Icons.shield_rounded,
      title: isPro ? l10n.prot321BackupWizardTitle : l10n.protBackupWizard,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: requiredMethods,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isPro ? l10n.protGolden321Rule : l10n.protChooseASharedSpaceAnd,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          Text(l10n.protStep1ChooseDatasetTo, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (datasets.isEmpty)
            Container(
              key: const Key('wizard_321_no_datasets_notice'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(l10n.protNoDatasetsAvailableHint, style: Theme.of(context).textTheme.bodySmall),
            )
          else
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: datasets.any((d) => d.dataset.name == _selectedDataset)
                  ? _selectedDataset
                  : datasets.first.dataset.name,
              items: datasets
                  .map((d) => DropdownMenuItem(value: d.dataset.name, child: Text(d.dataset.name)))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                final found = datasets.firstWhere((d) => d.dataset.name == v);
                setState(() {
                  _selectedDataset = found.dataset.name;
                  _selectedPath = found.dataset.mountpoint;
                });
              },
            ),
          const SizedBox(height: 16),
          Text(l10n.protStep2ChooseProtectionLayer, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _buildProtectionLayerRadios(context, effectiveKind, isPro),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton.icon(
          key: const Key('wizard_321_continue_btn'),
          onPressed: (datasets.isEmpty || !canConfigureBackup)
              ? null
              : () {
                  Navigator.of(context).pop((
                    kind: effectiveKind,
                    dataset: _selectedDataset.isNotEmpty
                        ? _selectedDataset
                        : datasets.first.dataset.name,
                    path: _selectedPath.isNotEmpty
                        ? _selectedPath
                        : datasets.first.dataset.mountpoint,
                  ));
                },
          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
          label: Text(l10n.protConfigureTask),
        ),
      ],
    );
  }

  Widget _buildProtectionLayerRadios(
    BuildContext context,
    String effectiveKind,
    bool isPro,
  ) {
    final l10n = AppLocalizations.of(context);
    Widget option(String value, String title, String subtitle) => Material(
          type: MaterialType.transparency,
          child: RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            value: value,
            title: Text(title),
            subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
          ),
        );
    return RadioGroup<String>(
      groupValue: effectiveKind,
      onChanged: (v) {
        if (v != null) setState(() => _protectionKind = v);
      },
      child: Column(
        children: [
          option('snapshot', l10n.protLocalAutoSnapshots, l10n.protInstantZeroOverheadRollback),
          option(
            'cloudsync',
            isPro ? l10n.protCloudSyncS3B2Webdav : l10n.protEncryptedCloudBackupOption,
            l10n.protScheduledOffsiteCloudSync,
          ),
          if (isPro) ...[
            option('cloudbackup', l10n.protEncryptedDeduplicatedCloudBackup, l10n.protMultiVersionEncryptedResticBackup),
            option('replication', l10n.protZfsPoolOffsiteReplication, l10n.protFastBlockLevelZfsReplication),
          ],
        ],
      ),
    );
  }
}
