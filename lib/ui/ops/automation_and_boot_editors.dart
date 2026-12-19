import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';

/// Cron Job Create / Edit Sheet (`cronjob.create` / `cronjob.update`).
class CronJobEditorSheet extends StatefulWidget {
  const CronJobEditorSheet({super.key, this.existing});

  final CronJobFullDto? existing;

  static Future<void> show(BuildContext context, {CronJobFullDto? existing}) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => CronJobEditorSheet(existing: existing),
    );
  }

  @override
  State<CronJobEditorSheet> createState() => _CronJobEditorSheetState();
}

class _CronJobEditorSheetState extends State<CronJobEditorSheet> {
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
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.saveCronJobOp(
        jobId: widget.existing?.id,
        payload: payload,
      ),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage: AppLocalizations.of(context).opsCronJobSaved,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<NetworkAndAutomationViewModel>();

    final cronMethods = [
      widget.existing == null ? 'cronjob.create' : 'cronjob.update',
    ];
    final canSaveCron = SessionAccessPolicy.of(context).canWrite(cronMethods);

    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? (AppLocalizations.of(context).opsAddCronJob)
          : (AppLocalizations.of(context).opsEditCronJob),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: cronMethods,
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
          onPressed: (!canSaveCron || vm.isBusy) ? null : _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
    );
  }
}

/// Init / Shutdown Script Create / Edit Sheet (`initshutdownscript.*`).
class InitScriptEditorSheet extends StatefulWidget {
  const InitScriptEditorSheet({super.key, this.existing});

  final InitShutdownScriptFullDto? existing;

  static Future<void> show(
    BuildContext context, {
    InitShutdownScriptFullDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => InitScriptEditorSheet(existing: existing),
    );
  }

  @override
  State<InitScriptEditorSheet> createState() => _InitScriptEditorSheetState();
}

class _InitScriptEditorSheetState extends State<InitScriptEditorSheet> {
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
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.saveInitScriptOp(
        scriptId: widget.existing?.id,
        payload: payload,
      ),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage: AppLocalizations.of(context).opsInitShutdownScriptSaved,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<NetworkAndAutomationViewModel>();

    final scriptMethods = [
      widget.existing == null
          ? 'initshutdownscript.create'
          : 'initshutdownscript.update',
    ];
    final canSaveScript =
        SessionAccessPolicy.of(context).canWrite(scriptMethods);

    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? l10n.opsAddInitShutdownScriptAction
          : l10n.opsEditInitShutdownScript,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: scriptMethods,
      icon: Icons.bolt_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._buildQuickTemplates(context, l10n),
            const SizedBox(height: 14),
            ..._buildPhaseAndTypeFields(l10n),
            const SizedBox(height: 12),
            if (_type == 'COMMAND')
              TextFormField(
                key: const Key('init_cmd_field'),
                controller: _cmdCtrl,
                maxLines: 2,
                decoration: InputDecoration(labelText: l10n.opsShellCommandLabel),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? l10n.opsRequired : null,
              )
            else
              TextFormField(
                key: const Key('init_script_path_field'),
                controller: _scriptCtrl,
                decoration: InputDecoration(
                  labelText: l10n.opsScriptPath,
                  hintText: '/mnt/tank/scripts/boot.sh',
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? l10n.opsScriptPathRequired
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
                    decoration: InputDecoration(labelText: l10n.opsComment),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _timeoutCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        InputDecoration(labelText: l10n.opsTimeoutSecondsLabel),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.opsEnabledScript),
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
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('init_save_btn'),
          onPressed: (!canSaveScript || vm.isBusy) ? null : _submit,
          child: Text(l10n.bayPreviewSave),
        ),
      ],
    );
  }

  List<Widget> _buildQuickTemplates(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    return [
      Text(
        l10n.opsUsefulQuickTemplates,
        style: Theme.of(context)
            .textTheme
            .labelMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ActionChip(
            key: const Key('init_template_wol'),
            label: Text(l10n.opsEnableWakeOnLanOn),
            onPressed: () => setState(() {
              _type = 'COMMAND';
              _when = 'POSTINIT';
              _cmdCtrl.text = 'ethtool -s eno1 wol g';
              _commentCtrl.text = l10n.opsEnableWakeOnLan;
            }),
          ),
          ActionChip(
            label: Text(l10n.opsTuneVmSwappiness10),
            onPressed: () => setState(() {
              _type = 'COMMAND';
              _when = 'POSTINIT';
              _cmdCtrl.text = 'sysctl -w vm.swappiness=10';
              _commentCtrl.text = 'Tune vm.swappiness';
            }),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildPhaseAndTypeFields(AppLocalizations l10n) {
    return [
      DropdownButtonFormField<String>(
        initialValue: _when,
        isExpanded: true,
        decoration: InputDecoration(labelText: l10n.opsTriggerPhase),
        items: [
          DropdownMenuItem(
            value: 'PREINIT',
            child: Text(l10n.opsPreInitPreinit, overflow: TextOverflow.ellipsis),
          ),
          DropdownMenuItem(
            value: 'POSTINIT',
            child: Text(
              l10n.opsPostInitPostinit,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          DropdownMenuItem(
            value: 'SHUTDOWN',
            child: Text(
              l10n.opsShutdownShutdown,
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
        decoration: InputDecoration(labelText: l10n.opsType),
        items: [
          DropdownMenuItem(
            value: 'COMMAND',
            child: Text(
              l10n.opsCommandCommand,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          DropdownMenuItem(
            value: 'SCRIPT',
            child: Text(
              l10n.opsScriptFileScript,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
        onChanged: (v) {
          if (v != null) setState(() => _type = v);
        },
      ),
    ];
  }
}
