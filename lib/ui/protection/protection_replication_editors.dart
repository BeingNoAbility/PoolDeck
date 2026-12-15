part of 'protection_task_editors.dart';

class SshKeychainEditorSheet extends StatefulWidget {
  const SshKeychainEditorSheet({super.key});

  @override
  State<SshKeychainEditorSheet> createState() => _SshKeychainEditorSheetState();
}

class _SshKeychainEditorSheetState extends State<SshKeychainEditorSheet> {
  String _type = 'SSH_KEY_PAIR';
  final _nameCtrl = TextEditingController();
  final _privateKeyCtrl = TextEditingController();
  final _publicKeyCtrl = TextEditingController();
  final _hostCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '22');
  final _userCtrl = TextEditingController(text: 'root');
  final _hostKeyCtrl = TextEditingController();
  int? _selectedKeyPairId;
  bool _working = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _privateKeyCtrl.dispose();
    _publicKeyCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _hostKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateKeyPair() async {
    setState(() => _working = true);
    try {
      final pair = await context.read<DataProtectionViewModel>().generateSshKeyPair();
      if (!mounted) return;
      _privateKeyCtrl.text = pair.privateKey;
      _publicKeyCtrl.text = pair.publicKey;
      setState(() {});
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _scanHostKey() async {
    if (_hostCtrl.text.trim().isEmpty) return;
    setState(() => _working = true);
    try {
      final key = await context.read<DataProtectionViewModel>().scanRemoteSshHostKey(
            host: _hostCtrl.text.trim(),
            port: int.tryParse(_portCtrl.text.trim()) ?? 22,
          );
      if (!mounted) return;
      _hostKeyCtrl.text = key;
      setState(() {});
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DataProtectionViewModel>();
    final payload = _type == 'SSH_KEY_PAIR'
        ? <String, dynamic>{
            'name': _nameCtrl.text.trim().isEmpty ? 'PoolDeck SSH Keypair' : _nameCtrl.text.trim(),
            'type': 'SSH_KEY_PAIR',
            'attributes': {
              'private_key': _privateKeyCtrl.text.trim(),
              'public_key': _publicKeyCtrl.text.trim(),
            },
          }
        : <String, dynamic>{
            'name': _nameCtrl.text.trim().isEmpty
                ? 'SSH ${_hostCtrl.text.trim()}'
                : _nameCtrl.text.trim(),
            'type': 'SSH_CREDENTIALS',
            'attributes': {
              'host': _hostCtrl.text.trim(),
              'port': int.tryParse(_portCtrl.text.trim()) ?? 22,
              'username': _userCtrl.text.trim(),
              if (_selectedKeyPairId != null) 'private_key': _selectedKeyPairId,
              'remote_host_key': _hostKeyCtrl.text.trim(),
            },
          };

    final plan = vm.planSaveKeychainCredential(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveKeychainCredential(payload: payload);
        if (!saved) throw Exception(vm.lastActionError ?? 'Save failed');
      },
      successMessage: AppLocalizations.of(context).protSshKeychainCredentialSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final keyPairs = context
        .watch<DataProtectionViewModel>()
        .keychainCredentials
        .where((k) => k.isSshKeyPair)
        .toList();
    _selectedKeyPairId ??= keyPairs.isNotEmpty ? keyPairs.first.id : null;

    return PoolDeckSheetScaffold(
      icon: Icons.vpn_key_outlined,
      title: AppLocalizations.of(context).protAddSshKeychainCredential,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                    value: 'SSH_KEY_PAIR',
                    label: Text(AppLocalizations.of(context).protSshKeyPair),
                  ),
                  ButtonSegment(
                    value: 'SSH_CREDENTIALS',
                    label: Text(AppLocalizations.of(context).protSshConnection),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('ssh_kc_name_field'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).protCredentialName,
                ),
              ),
              const SizedBox(height: 12),
              if (_type == 'SSH_KEY_PAIR') ...[
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('ssh_kc_keygen_btn'),
                      onPressed: _working ? null : _generateKeyPair,
                      icon: const Icon(Icons.vpn_key_rounded, size: 16),
                      label: Text(AppLocalizations.of(context).protGenerateKeyPair),
                    ),
                    if (_publicKeyCtrl.text.isNotEmpty)
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _publicKeyCtrl.text));
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: Text(AppLocalizations.of(context).protCopyPublicKey),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _publicKeyCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).protPublicKey,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _privateKeyCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).protPrivateKeyRedacted,
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _hostCtrl,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context).protRemoteHost,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: AppLocalizations.of(context).opsPort),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _userCtrl,
                  decoration: InputDecoration(labelText: AppLocalizations.of(context).protUsername),
                ),
                if (keyPairs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                  isExpanded: true,
                    initialValue: _selectedKeyPairId,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).protLocalKeyPair),
                    items: keyPairs
                        .map((k) => DropdownMenuItem(value: k.id, child: Text(k.name)))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedKeyPairId = v),
                  ),
                ],
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _working ? null : _scanHostKey,
                  icon: const Icon(Icons.radar_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).protScanRemoteHostKey),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _hostKeyCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).protRemoteHostKey,
                  ),
                ),
              ],
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('ssh_kc_save_btn'),
          onPressed: _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 6. ZFS Replication Editor (`replication.create / update`)
// ═════════════════════════════════════════════════════════════════════════════

class ReplicationTaskEditorSheet extends StatefulWidget {
  const ReplicationTaskEditorSheet({
    super.key,
    this.existing,
    this.initialSourceDataset,
  });

  final ReplicationTaskDto? existing;
  final String? initialSourceDataset;

  @override
  State<ReplicationTaskEditorSheet> createState() =>
      _ReplicationTaskEditorSheetState();
}

class _ReplicationTaskEditorSheetState extends State<ReplicationTaskEditorSheet> {
  late TextEditingController _nameCtrl;
  late String _sourceDataset;
  late TextEditingController _targetDatasetCtrl;
  late String _transport;
  late String _direction;
  int? _sshCredId;
  final Set<int> _selectedSnapshotTaskIds = <int>{};
  late TextEditingController _namingSchemaCtrl;
  late bool _recursive;
  late bool _auto;
  late bool _enabled;
  late _SchedulePreset _preset;
  late TextEditingController _hourCtrl;
  late TextEditingController _minCtrl;
  late TextEditingController _dowCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final datasets = context.read<DashboardViewModel>().snapshot?.datasets ?? const [];
    final defaultSrc = datasets.isNotEmpty ? datasets.first.dataset.name : 'tank/photos';
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _sourceDataset = e != null && e.sourceDatasets.isNotEmpty
        ? e.sourceDatasets.first
        : (widget.initialSourceDataset ?? defaultSrc);
    _targetDatasetCtrl = TextEditingController(
      text: e?.targetDataset ?? 'tank/backups/replica',
    );
    _transport = e?.transport ?? 'LOCAL';
    _direction = e?.direction ?? 'PUSH';
    _sshCredId = e?.sshCredentialsId;
    if (e != null && e.periodicSnapshotTasks.isNotEmpty) {
      _selectedSnapshotTaskIds.addAll(e.periodicSnapshotTasks);
    } else if (e == null && _direction == 'PUSH') {
      // Auto-select matching periodic snapshot task(s) on the source dataset if any exist.
      final snapTasks = context.read<DataProtectionViewModel>().snapshotTasks;
      for (final t in snapTasks) {
        if (t.dataset == _sourceDataset) {
          _selectedSnapshotTaskIds.add(t.id);
        }
      }
    }
    final initialSchema = e != null
        ? (e.direction == 'PULL'
            ? (e.namingSchema.isNotEmpty ? e.namingSchema.first : 'auto-%Y-%m-%d_%H-%M')
            : (e.alsoIncludeNamingSchema.isNotEmpty
                ? e.alsoIncludeNamingSchema.first
                : 'auto-%Y-%m-%d_%H-%M'))
        : 'auto-%Y-%m-%d_%H-%M';
    _namingSchemaCtrl = TextEditingController(text: initialSchema);
    _recursive = e?.recursive ?? true;
    _auto = e?.auto ?? true;
    _enabled = e?.enabled ?? true;
    final sched = e?.schedule ?? const CronScheduleDto();
    _preset = _inferPreset(sched);
    _hourCtrl = TextEditingController(text: sched.hour);
    _minCtrl = TextEditingController(text: sched.minute);
    _dowCtrl = TextEditingController(text: sched.dow);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetDatasetCtrl.dispose();
    _namingSchemaCtrl.dispose();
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
    final schemaText = _namingSchemaCtrl.text.trim().isEmpty
        ? 'auto-%Y-%m-%d_%H-%M'
        : _namingSchemaCtrl.text.trim();
    final hasBoundSnapshots =
        _direction == 'PUSH' && _selectedSnapshotTaskIds.isNotEmpty;
    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim().isEmpty
          ? '$_sourceDataset -> ${_targetDatasetCtrl.text.trim()}'
          : _nameCtrl.text.trim(),
      'direction': _direction,
      'transport': _transport,
      'source_datasets': [_sourceDataset],
      'target_dataset': _targetDatasetCtrl.text.trim(),
      if (_transport != 'LOCAL' && _sshCredId != null)
        'ssh_credentials': _sshCredId,
      if (hasBoundSnapshots)
        'periodic_snapshot_tasks': _selectedSnapshotTaskIds.toList(),
      if (_direction == 'PUSH' && !hasBoundSnapshots)
        'also_include_naming_schema': [schemaText],
      if (_direction == 'PULL') 'naming_schema': [schemaText],
      'recursive': _recursive,
      'auto': _auto,
      'retention_policy': 'SOURCE',
      // TrueNAS 25.10 forbids `schedule` when `periodic_snapshot_tasks` is bound.
      if (!hasBoundSnapshots) 'schedule': sched.toJson(),
      'enabled': _enabled,
    };

    final plan = vm.planSaveReplicationTask(
      taskId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveReplicationTask(
          taskId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Save failed');
      },
      successMessage: AppLocalizations.of(context).protZfsReplicationTaskSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final datasets = context.watch<DashboardViewModel>().snapshot?.datasets ?? const [];
    final dsOptions = <String>{
      _sourceDataset,
      ...datasets.map((d) => d.dataset.name),
    }.where((s) => s.isNotEmpty).toList();
    final sshConns = context
        .watch<DataProtectionViewModel>()
        .keychainCredentials
        .where((k) => k.isSshConnection)
        .toList();

    return PoolDeckSheetScaffold(
      icon: Icons.sync_alt_rounded,
      title: widget.existing != null
          ? (AppLocalizations.of(context).protEditZfsReplicationTask)
          : (AppLocalizations.of(context).protNewZfsReplicationTask),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('repl_name_field'),
                controller: _nameCtrl,
                decoration: InputDecoration(labelText: AppLocalizations.of(context).protTaskName),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                isExpanded: true,
                      initialValue: _transport,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context).protTransport),
                      items: [
                        DropdownMenuItem(value: 'LOCAL', child: Text(AppLocalizations.of(context).protLocal)),
                        const DropdownMenuItem(value: 'SSH', child: Text('SSH')),
                        const DropdownMenuItem(value: 'SSH+NETCAT', child: Text('SSH+NETCAT')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _transport = v);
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
              if (_transport != 'LOCAL' && sshConns.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: sshConns.any((c) => c.id == _sshCredId)
                      ? _sshCredId
                      : sshConns.first.id,
                  decoration: InputDecoration(labelText: AppLocalizations.of(context).protSshConnectionffc7),
                  items: sshConns
                      .map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.host})')))
                      .toList(),
                  onChanged: (v) => setState(() => _sshCredId = v),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: dsOptions.contains(_sourceDataset) ? _sourceDataset : dsOptions.first,
                decoration: InputDecoration(labelText: AppLocalizations.of(context).protSourceDataset),
                items: dsOptions
                    .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _sourceDataset = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('repl_target_field'),
                controller: _targetDatasetCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).protTargetDataseted3d,
                ),
              ),
              const SizedBox(height: 12),
              Builder(
                builder: (ctx) {
                  final snapTasks = ctx.watch<DataProtectionViewModel>().snapshotTasks;
                  final matchingSnaps = snapTasks
                      .where((t) =>
                          t.dataset == _sourceDataset ||
                          _sourceDataset.startsWith('${t.dataset}/'))
                      .toList(growable: false);
                  final bound =
                      _direction == 'PUSH' && _selectedSnapshotTaskIds.isNotEmpty;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_direction == 'PUSH' && matchingSnaps.isNotEmpty) ...[
                        Text(
                          AppLocalizations.of(context).protBindPeriodicSnapshotTasksRecommended,
                          style: Theme.of(ctx)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final st in matchingSnaps)
                              FilterChip(
                                label: Text('${st.dataset} (#${st.id})'),
                                selected: _selectedSnapshotTaskIds.contains(st.id),
                                onSelected: (sel) => setState(() {
                                  if (sel) {
                                    _selectedSnapshotTaskIds.add(st.id);
                                  } else {
                                    _selectedSnapshotTaskIds.remove(st.id);
                                  }
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (!bound) ...[
                        TextField(
                          key: const Key('repl_naming_schema_field'),
                          controller: _namingSchemaCtrl,
                          decoration: InputDecoration(
                            labelText: _direction == 'PUSH'
                                ? (AppLocalizations.of(context).protSnapshotNamingSchemaAlsoInclude)
                                : (AppLocalizations.of(context).protPullSnapshotNamingSchemaNaming),
                            helperText: AppLocalizations.of(context).protRequiredWhenNoPeriodicSnapshot,
                          ),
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
                      ] else
                        Text(
                          AppLocalizations.of(context).protBoundToPeriodicSnapshotTask,
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                              ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protRecursive),
                  value: _recursive,
                  onChanged: (v) => setState(() => _recursive = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protEnabled2df),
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
          key: const Key('repl_save_btn'),
          onPressed: _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 7. Rsync Task Editor (`rsynctask.create / update`)
// ═════════════════════════════════════════════════════════════════════════════

