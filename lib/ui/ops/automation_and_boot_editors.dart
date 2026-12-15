part of 'automation_and_boot_view.dart';

/// Cron Job Create / Edit Sheet (`cronjob.create` / `cronjob.update`).
class _CronJobEditorSheet extends StatefulWidget {
  const _CronJobEditorSheet({this.existing});

  final CronJobFullDto? existing;

  static Future<void> show(BuildContext context, {CronJobFullDto? existing}) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => _CronJobEditorSheet(existing: existing),
    );
  }

  @override
  State<_CronJobEditorSheet> createState() => _CronJobEditorSheetState();
}

class _CronJobEditorSheetState extends State<_CronJobEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _descCtrl;
  late final TextEditingController _cmdCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _minCtrl;
  late final TextEditingController _hourCtrl;
  late final TextEditingController _domCtrl;
  late final TextEditingController _monthCtrl;
  late final TextEditingController _dowCtrl;
  late bool _stdout;
  late bool _stderr;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _cmdCtrl = TextEditingController(text: e?.command ?? '');
    _userCtrl = TextEditingController(text: e?.user ?? 'root');
    final s = e?.schedule ?? const CronScheduleDto();
    _minCtrl = TextEditingController(text: s.minute);
    _hourCtrl = TextEditingController(text: s.hour);
    _domCtrl = TextEditingController(text: s.dom);
    _monthCtrl = TextEditingController(text: s.month);
    _dowCtrl = TextEditingController(text: s.dow);
    _stdout = e?.stdout ?? true;
    _stderr = e?.stderr ?? false;
    _enabled = e?.enabled ?? true;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _cmdCtrl.dispose();
    _userCtrl.dispose();
    _minCtrl.dispose();
    _hourCtrl.dispose();
    _domCtrl.dispose();
    _monthCtrl.dispose();
    _dowCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(String min, String hour, String dom, String month, String dow) {
    setState(() {
      _minCtrl.text = min;
      _hourCtrl.text = hour;
      _domCtrl.text = dom;
      _monthCtrl.text = month;
      _dowCtrl.text = dow;
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<NetworkAndAutomationViewModel>();
    final payload = <String, dynamic>{
      'description': _descCtrl.text.trim(),
      'command': _cmdCtrl.text.trim(),
      'user': _userCtrl.text.trim().isEmpty ? 'root' : _userCtrl.text.trim(),
      'schedule': {
        'minute': _minCtrl.text.trim().isEmpty ? '00' : _minCtrl.text.trim(),
        'hour': _hourCtrl.text.trim().isEmpty ? '03' : _hourCtrl.text.trim(),
        'dom': _domCtrl.text.trim().isEmpty ? '*' : _domCtrl.text.trim(),
        'month': _monthCtrl.text.trim().isEmpty ? '*' : _monthCtrl.text.trim(),
        'dow': _dowCtrl.text.trim().isEmpty ? '*' : _dowCtrl.text.trim(),
      },
      'stdout': _stdout,
      'stderr': _stderr,
      'enabled': _enabled,
    };
    final plan = vm.planSaveCronJob(
      jobId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveCronJob(
          jobId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save cron job failed');
        }
      },
      successMessage: AppLocalizations.of(context).opsCronJobSaved,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<NetworkAndAutomationViewModel>();

    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? (AppLocalizations.of(context).opsAddCronJob)
          : (AppLocalizations.of(context).opsEditCronJob),
      icon: Icons.schedule_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('cron_desc_field'),
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsDescription,
                hintText: AppLocalizations.of(context).opsEGDailyCacheCleanup,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('cron_cmd_field'),
              controller: _cmdCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsShellCommand,
                hintText: '/usr/local/bin/cleanup.sh',
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? (AppLocalizations.of(context).opsCommandIsRequired)
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _userCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsRunAsUser,
                hintText: 'root',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              AppLocalizations.of(context).opsSchedulePresets,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: Text(AppLocalizations.of(context).opsHourly),
                  onPressed: () => _applyPreset('00', '*', '*', '*', '*'),
                ),
                ActionChip(
                  label: Text(AppLocalizations.of(context).opsDaily0300),
                  onPressed: () => _applyPreset('00', '03', '*', '*', '*'),
                ),
                ActionChip(
                  label: Text(AppLocalizations.of(context).opsSundays0200),
                  onPressed: () => _applyPreset('00', '02', '*', '*', 'sun'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _minCtrl,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).opsMin),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _hourCtrl,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).opsHr),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _domCtrl,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).opsDom),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _monthCtrl,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).opsMon),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _dowCtrl,
                    decoration: InputDecoration(labelText: AppLocalizations.of(context).opsDow),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppLocalizations.of(context).opsCronJobEnabled),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  AppLocalizations.of(context).opsHideStdoutAvoidAlertMail,
                ),
                value: _stdout,
                onChanged: (v) => setState(() => _stdout = v),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppLocalizations.of(context).opsHideStderr),
                value: _stderr,
                onChanged: (v) => setState(() => _stderr = v),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('cron_save_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
    );
  }
}

/// Init / Shutdown Script Create / Edit Sheet (`initshutdownscript.*`).
class _InitScriptEditorSheet extends StatefulWidget {
  const _InitScriptEditorSheet({this.existing});

  final InitShutdownScriptFullDto? existing;

  static Future<void> show(
    BuildContext context, {
    InitShutdownScriptFullDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => _InitScriptEditorSheet(existing: existing),
    );
  }

  @override
  State<_InitScriptEditorSheet> createState() => _InitScriptEditorSheetState();
}

class _InitScriptEditorSheetState extends State<_InitScriptEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _type;
  late String _when;
  late final TextEditingController _cmdCtrl;
  late final TextEditingController _scriptCtrl;
  late final TextEditingController _timeoutCtrl;
  late final TextEditingController _commentCtrl;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? 'COMMAND';
    _when = e?.when ?? 'POSTINIT';
    _cmdCtrl = TextEditingController(text: e?.command ?? '');
    _scriptCtrl = TextEditingController(text: e?.script ?? '');
    _timeoutCtrl = TextEditingController(text: '${e?.timeout ?? 10}');
    _commentCtrl = TextEditingController(text: e?.comment ?? '');
    _enabled = e?.enabled ?? true;
  }

  @override
  void dispose() {
    _cmdCtrl.dispose();
    _scriptCtrl.dispose();
    _timeoutCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<NetworkAndAutomationViewModel>();
    final payload = <String, dynamic>{
      'type': _type,
      'when': _when,
      if (_type == 'COMMAND') 'command': _cmdCtrl.text.trim(),
      if (_type == 'SCRIPT') 'script': _scriptCtrl.text.trim(),
      'timeout': int.tryParse(_timeoutCtrl.text.trim()) ?? 10,
      'comment': _commentCtrl.text.trim(),
      'enabled': _enabled,
    };
    final plan = vm.planSaveInitScript(
      scriptId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveInitScript(
          scriptId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save script failed');
        }
      },
      successMessage: AppLocalizations.of(context).opsInitShutdownScriptSaved,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<NetworkAndAutomationViewModel>();

    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? (AppLocalizations.of(context).opsAddInitShutdownScript808d)
          : (AppLocalizations.of(context).opsEditInitShutdownScript),
      icon: Icons.bolt_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppLocalizations.of(context).opsUsefulQuickTemplates,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  key: const Key('init_template_wol'),
                  label: Text(
                    AppLocalizations.of(context).opsEnableWakeOnLanOn,
                  ),
                  onPressed: () => setState(() {
                    _type = 'COMMAND';
                    _when = 'POSTINIT';
                    _cmdCtrl.text = 'ethtool -s eno1 wol g';
                    _commentCtrl.text =
                        AppLocalizations.of(context).opsEnableWakeOnLan;
                  }),
                ),
                ActionChip(
                  label: Text(AppLocalizations.of(context).opsTuneVmSwappiness10),
                  onPressed: () => setState(() {
                    _type = 'COMMAND';
                    _when = 'POSTINIT';
                    _cmdCtrl.text = 'sysctl -w vm.swappiness=10';
                    _commentCtrl.text = 'Tune vm.swappiness';
                  }),
                ),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _when,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsTriggerPhase,
              ),
              items: [
                DropdownMenuItem(
                  value: 'PREINIT',
                  child: Text(
                    AppLocalizations.of(context).opsPreInitPreinit,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 'POSTINIT',
                  child: Text(
                    AppLocalizations.of(context).opsPostInitPostinit,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 'SHUTDOWN',
                  child: Text(
                    AppLocalizations.of(context).opsShutdownShutdown,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _when = v);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _type,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).opsType,
              ),
              items: [
                DropdownMenuItem(
                  value: 'COMMAND',
                  child: Text(
                    AppLocalizations.of(context).opsCommandCommand,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 'SCRIPT',
                  child: Text(
                    AppLocalizations.of(context).opsScriptFileScript,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _type = v);
              },
            ),
            const SizedBox(height: 12),
            if (_type == 'COMMAND')
              TextFormField(
                key: const Key('init_cmd_field'),
                controller: _cmdCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).opsShellCommandb1cc,
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? (AppLocalizations.of(context).opsRequired)
                    : null,
              )
            else
              TextFormField(
                key: const Key('init_script_path_field'),
                controller: _scriptCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).opsScriptPath,
                  hintText: '/mnt/tank/scripts/boot.sh',
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? (AppLocalizations.of(context).opsRequiredeed6)
                    : null,
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    key: const Key('init_comment_field'),
                    controller: _commentCtrl,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).opsComment,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _timeoutCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).opsTimeoutS5584,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppLocalizations.of(context).opsEnableddf17),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('init_save_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
    );
  }
}
