part of 'protection_task_editors.dart';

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
  late _SchedulePreset _preset;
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
    _preset = _inferPreset(sched);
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DataProtectionViewModel>();
    final sched = _scheduleFromPreset(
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

    final plan = vm.planSaveRsyncTask(
      taskId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveRsyncTask(
          taskId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Save failed');
      },
      successMessage: AppLocalizations.of(context).protRsyncTaskSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return PoolDeckSheetScaffold(
      icon: Icons.compare_arrows_rounded,
      title: widget.existing != null
          ? (AppLocalizations.of(context).protEditRsyncTask)
          : (AppLocalizations.of(context).protNewRsyncTask),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('rsync_desc_field'),
                controller: _descCtrl,
                decoration: InputDecoration(labelText: AppLocalizations.of(context).opsDescription),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _pathCtrl,
                decoration: InputDecoration(labelText: AppLocalizations.of(context).protLocalPath),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                isExpanded: true,
                      initialValue: _mode,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context).protMode),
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
                      decoration: InputDecoration(labelText: AppLocalizations.of(context).protDirectionfd8e),
                      items: [
                        DropdownMenuItem(value: 'PUSH', child: Text(AppLocalizations.of(context).protPush)),
                        DropdownMenuItem(value: 'PULL', child: Text(AppLocalizations.of(context).protPull)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _direction = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_mode == 'SSH')
                Builder(
                  builder: (ctx) {
                    final sshConns = ctx
                        .watch<DataProtectionViewModel>()
                        .keychainCredentials
                        .where((c) => c.isSshConnection)
                        .toList(growable: false);
                    final effectiveCred = sshConns.any((c) => c.id == _sshCredId)
                        ? _sshCredId
                        : null;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<int?>(
                          key: const Key('rsync_ssh_cred_dropdown'),
                          isExpanded: true,
                          initialValue: effectiveCred,
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context).protSshAuthKeychainCredentialRecommended,
                          ),
                          items: [
                            DropdownMenuItem<int?>(
                              value: null,
                              child: Text(
                                AppLocalizations.of(context).protManualHostUserPrivateKey,
                              ),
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
                    );
                  },
                ),
              Row(
                children: [
                  if (_mode != 'SSH' || _sshCredId == null) ...[
                    Expanded(
                      flex: 3,
                      child: TextField(
                        key: const Key('rsync_host_field'),
                        controller: _remoteHostCtrl,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context).protRemoteHost857d,
                        ),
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
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context).protSshPort,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _userCtrl,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).protUser,
                      ),
                    ),
                  ),
                ],
              ),
              if (_mode == 'SSH' && _sshCredId == null)
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      AppLocalizations.of(context).protAutoScanRemoteHostKey,
                    ),
                    value: _sshKeyscan,
                    onChanged: (v) => setState(() => _sshKeyscan = v),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _remotePathCtrl,
                decoration: InputDecoration(
                  labelText: _mode == 'SSH'
                      ? (AppLocalizations.of(context).protRemotePath)
                      : (AppLocalizations.of(context).protRemoteModule),
                ),
              ),
              const SizedBox(height: 12),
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
                  title: Text(AppLocalizations.of(context).protCompressTransfer),
                  value: _compress,
                  onChanged: (v) => setState(() => _compress = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protDeleteExtraFilesOnDestination),
                  value: _delete,
                  onChanged: (v) => setState(() => _delete = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protEnabled3df),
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
          key: const Key('rsync_save_btn'),
          onPressed: _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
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
      _selectedDataset = 'tank/photos';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final datasets = context.watch<DashboardViewModel>().snapshot?.datasets ?? const [];
    final effectiveKind = (!isPro &&
            (_protectionKind == 'cloudbackup' ||
                _protectionKind == 'replication'))
        ? 'snapshot'
        : _protectionKind;

    return PoolDeckSheetScaffold(
      icon: Icons.shield_rounded,
      title: isPro
          ? (AppLocalizations.of(context).prot321BackupWizard05ab)
          : (AppLocalizations.of(context).protBackupWizard),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              Text(
                isPro
                    ? (AppLocalizations.of(context).protGolden321Rule)
                    : (AppLocalizations.of(context).protChooseASharedSpaceAnd),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Text(
                AppLocalizations.of(context).protStep1ChooseDatasetTo,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (datasets.isNotEmpty)
                DropdownButtonFormField<String>(
                isExpanded: true,
                  initialValue: datasets.any((d) => d.dataset.name == _selectedDataset)
                      ? _selectedDataset
                      : datasets.first.dataset.name,
                  items: datasets
                      .map(
                        (d) => DropdownMenuItem(
                          value: d.dataset.name,
                          child: Text(d.dataset.name),
                        ),
                      )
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
              Text(
                AppLocalizations.of(context).protStep2ChooseProtectionLayer,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              RadioGroup<String>(
                groupValue: effectiveKind,
                onChanged: (v) {
                  if (v != null) setState(() => _protectionKind = v);
                },
                child: Column(
                  children: [
                    Material(
                      type: MaterialType.transparency,
                      child: RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: 'snapshot',
                        title: Text(AppLocalizations.of(context).protLocalAutoSnapshots),
                        subtitle: Text(
                          AppLocalizations.of(context).protInstantZeroOverheadRollback,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: 'cloudsync',
                        title: Text(
                          isPro
                              ? (AppLocalizations.of(context).protCloudSyncS3B2Webdav)
                              : (AppLocalizations.of(context).protEncryptedCloudBackup4bb7),
                        ),
                        subtitle: Text(
                          AppLocalizations.of(context).protScheduledOffsiteCloudSync,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    if (isPro) ...[
                      Material(
                        type: MaterialType.transparency,
                        child: RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: 'cloudbackup',
                          title: Text(AppLocalizations.of(context).protEncryptedDeduplicatedCloudBackup),
                          subtitle: Text(
                            AppLocalizations.of(context).protMultiVersionEncryptedResticBackup,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      Material(
                        type: MaterialType.transparency,
                        child: RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: 'replication',
                          title: Text(AppLocalizations.of(context).protZfsPoolOffsiteReplication),
                          subtitle: Text(
                            AppLocalizations.of(context).protFastBlockLevelZfsReplication,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton.icon(
          key: const Key('wizard_321_continue_btn'),
          onPressed: () {
            Navigator.of(context).pop((
              kind: effectiveKind,
              dataset: _selectedDataset,
              path: _selectedPath,
            ));
          },
          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
          label: Text(AppLocalizations.of(context).protConfigureTask),
        ),
      ],
    );
  }
}
