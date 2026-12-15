import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

part 'protection_cloud_task_editors.dart';
part 'protection_replication_editors.dart';
part 'protection_rsync_and_wizard_editors.dart';

/// Shared plain-language schedule preset helper for data protection tasks.
enum _SchedulePreset { hourly, dailyNight, weeklySun, custom }

CronScheduleDto _scheduleFromPreset(
  _SchedulePreset preset, {
  String customHour = '03',
  String customMinute = '00',
  String customDow = '*',
}) {
  switch (preset) {
    case _SchedulePreset.hourly:
      return const CronScheduleDto(minute: '00', hour: '*');
    case _SchedulePreset.dailyNight:
      return const CronScheduleDto(minute: '00', hour: '03');
    case _SchedulePreset.weeklySun:
      return const CronScheduleDto(minute: '00', hour: '03', dow: 'sun');
    case _SchedulePreset.custom:
      return CronScheduleDto(
        minute: customMinute.trim().isEmpty ? '00' : customMinute.trim(),
        hour: customHour.trim().isEmpty ? '03' : customHour.trim(),
        dow: customDow.trim().isEmpty ? '*' : customDow.trim(),
      );
  }
}

_SchedulePreset _inferPreset(CronScheduleDto s) {
  if (s.hour == '*') return _SchedulePreset.hourly;
  if (s.dow == 'sun' || s.dow == '0') return _SchedulePreset.weeklySun;
  if (s.dom == '*' && s.dow == '*' && s.hour == '03' && (s.minute == '00' || s.minute == '0')) {
    return _SchedulePreset.dailyNight;
  }
  return _SchedulePreset.custom;
}

Widget _buildScheduleSelector({
  required AppLocalizations l10n,
  required _SchedulePreset preset,
  required ValueChanged<_SchedulePreset> onPresetChanged,
  required TextEditingController hourCtrl,
  required TextEditingController minuteCtrl,
  required TextEditingController dowCtrl,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        l10n.protScheduleFrequency,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: Text(l10n.opsHourly),
            selected: preset == _SchedulePreset.hourly,
            onSelected: (_) => onPresetChanged(_SchedulePreset.hourly),
          ),
          ChoiceChip(
            label: Text(l10n.opsDaily0300),
            selected: preset == _SchedulePreset.dailyNight,
            onSelected: (_) => onPresetChanged(_SchedulePreset.dailyNight),
          ),
          ChoiceChip(
            label: Text(l10n.protWeeklySun),
            selected: preset == _SchedulePreset.weeklySun,
            onSelected: (_) => onPresetChanged(_SchedulePreset.weeklySun),
          ),
          ChoiceChip(
            label: Text(l10n.protCustom),
            selected: preset == _SchedulePreset.custom,
            onSelected: (_) => onPresetChanged(_SchedulePreset.custom),
          ),
        ],
      ),
      if (preset == _SchedulePreset.custom) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: hourCtrl,
                decoration: InputDecoration(
                  labelText: l10n.protHour023Or,
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: minuteCtrl,
                decoration: InputDecoration(
                  labelText: l10n.protMinute0059,
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: dowCtrl,
                decoration: InputDecoration(
                  labelText: l10n.protDowSun,
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
      ],
    ],
  );
}

// ═════════════════════════════════════════════════════════════════════════════
// 1. Periodic Snapshot Task Editor (`pool.snapshottask.create / update`)
// ═════════════════════════════════════════════════════════════════════════════

class SnapshotTaskEditorSheet extends StatefulWidget {
  const SnapshotTaskEditorSheet({
    super.key,
    this.existing,
    this.initialDataset,
  });

  final SnapshotTaskDto? existing;
  final String? initialDataset;

  @override
  State<SnapshotTaskEditorSheet> createState() =>
      _SnapshotTaskEditorSheetState();
}

class _SnapshotTaskEditorSheetState extends State<SnapshotTaskEditorSheet> {
  late String _dataset;
  late TextEditingController _lifetimeValueCtrl;
  late String _lifetimeUnit;
  late bool _recursive;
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
    final defaultDs = datasets.isNotEmpty ? datasets.first.dataset.name : 'tank/photos';
    _dataset = e?.dataset ?? widget.initialDataset ?? defaultDs;
    _lifetimeValueCtrl = TextEditingController(
      text: (e?.lifetimeValue ?? 14).toString(),
    );
    _lifetimeUnit = (e?.lifetimeUnit ?? 'DAY').toUpperCase();
    _recursive = e?.recursive ?? true;
    _enabled = e?.enabled ?? true;
    final sched = e != null
        ? CronScheduleDto(
            minute: e.scheduleMinute,
            hour: e.scheduleHour,
            dom: e.scheduleDom,
            month: e.scheduleMonth,
            dow: e.scheduleDow,
          )
        : const CronScheduleDto();
    _preset = _inferPreset(sched);
    _hourCtrl = TextEditingController(text: sched.hour);
    _minCtrl = TextEditingController(text: sched.minute);
    _dowCtrl = TextEditingController(text: sched.dow);
  }

  @override
  void dispose() {
    _lifetimeValueCtrl.dispose();
    _hourCtrl.dispose();
    _minCtrl.dispose();
    _dowCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DataProtectionViewModel>();
    final lifetimeVal = int.tryParse(_lifetimeValueCtrl.text.trim()) ?? 14;
    final schedule = _scheduleFromPreset(
      _preset,
      customHour: _hourCtrl.text,
      customMinute: _minCtrl.text,
      customDow: _dowCtrl.text,
    );
    final payload = <String, dynamic>{
      'dataset': _dataset,
      'recursive': _recursive,
      'lifetime_value': lifetimeVal.clamp(1, 3650),
      'lifetime_unit': _lifetimeUnit,
      'naming_schema': widget.existing?.namingSchema.isNotEmpty == true
          ? widget.existing!.namingSchema
          : 'auto-%Y-%m-%d_%H-%M',
      'schedule': schedule.toJson(),
      'enabled': _enabled,
    };

    final plan = vm.planSaveSnapshotTask(
      taskId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveSnapshotTask(
          taskId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save failed');
        }
      },
      successMessage: AppLocalizations.of(context).protPeriodicSnapshotTaskSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final datasets = context.watch<DashboardViewModel>().snapshot?.datasets ?? const [];
    final dsOptions = <String>{
      _dataset,
      ...datasets.map((d) => d.dataset.name),
    }.where((s) => s.isNotEmpty).toList();

    return PoolDeckSheetScaffold(
      icon: Icons.history_rounded,
      title: widget.existing != null
          ? (AppLocalizations.of(context).protEditPeriodicSnapshotTask)
          : (AppLocalizations.of(context).protNewPeriodicSnapshotTask),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('snap_task_dataset_dropdown'),
                initialValue: dsOptions.contains(_dataset) ? _dataset : dsOptions.first,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).protTargetDataset,
                ),
                items: dsOptions
                    .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _dataset = v);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('snap_task_lifetime_field'),
                      controller: _lifetimeValueCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).protRetentionLifetime,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                isExpanded: true,
                      initialValue: const {'HOUR', 'DAY', 'WEEK', 'MONTH', 'YEAR'}
                              .contains(_lifetimeUnit)
                          ? _lifetimeUnit
                          : 'DAY',
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).protUnit,
                      ),
                      items: [
                        DropdownMenuItem(value: 'HOUR', child: Text(AppLocalizations.of(context).protHours)),
                        DropdownMenuItem(value: 'DAY', child: Text(AppLocalizations.of(context).protDays)),
                        DropdownMenuItem(value: 'WEEK', child: Text(AppLocalizations.of(context).protWeeks)),
                        DropdownMenuItem(value: 'MONTH', child: Text(AppLocalizations.of(context).protMonths)),
                        DropdownMenuItem(value: 'YEAR', child: Text(AppLocalizations.of(context).protYears)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _lifetimeUnit = v);
                      },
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
              const SizedBox(height: 10),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protRecursiveIncludeChildDatasets),
                  value: _recursive,
                  onChanged: (v) => setState(() => _recursive = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).protTaskEnabled),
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
          key: const Key('snap_task_save_btn'),
          onPressed: _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 2. Cloud Credential Editor (`cloudsync.credentials.*` + `verify`)
// ═════════════════════════════════════════════════════════════════════════════

class CloudCredentialEditorSheet extends StatefulWidget {
  const CloudCredentialEditorSheet({super.key, this.existing});

  final CloudSyncCredentialDto? existing;

  @override
  State<CloudCredentialEditorSheet> createState() =>
      _CloudCredentialEditorSheetState();
}

class _CloudCredentialEditorSheetState extends State<CloudCredentialEditorSheet> {
  late TextEditingController _nameCtrl;
  late String _providerType;
  late TextEditingController _keyIdCtrl;
  late TextEditingController _secretCtrl;
  late TextEditingController _endpointCtrl;
  late TextEditingController _regionCtrl;
  late TextEditingController _gcsJsonCtrl;
  late String _webdavVendor;
  bool _verifying = false;
  String? _verifyResult;
  bool _verifyOk = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    final rawProv = e?.providerType ?? 'S3';
    _providerType = rawProv == 'GCS' ? 'GOOGLE_CLOUD_STORAGE' : rawProv;
    final a = e?.attributes ?? const {};
    _keyIdCtrl = TextEditingController(
      text: (a['access_key_id'] ?? a['account'] ?? a['user'] ?? '').toString(),
    );
    _secretCtrl = TextEditingController(
      text: (a['secret_access_key'] ?? a['key'] ?? a['pass'] ?? '').toString(),
    );
    _endpointCtrl = TextEditingController(
      text: (a['endpoint'] ?? a['url'] ?? a['host'] ?? '').toString(),
    );
    _regionCtrl = TextEditingController(text: (a['region'] ?? '').toString());
    _gcsJsonCtrl = TextEditingController(
      text: (a['service_account_credentials'] ?? '').toString(),
    );
    final rawVendor = a['vendor']?.toString().toUpperCase() ?? 'OTHER';
    _webdavVendor = const {'NEXTCLOUD', 'OWNCLOUD', 'SHAREPOINT', 'OTHER'}
            .contains(rawVendor)
        ? rawVendor
        : 'OTHER';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _keyIdCtrl.dispose();
    _secretCtrl.dispose();
    _endpointCtrl.dispose();
    _regionCtrl.dispose();
    _gcsJsonCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _buildProviderMap() {
    final providerMap = <String, dynamic>{'type': _providerType};
    switch (_providerType) {
      case 'B2':
        providerMap['account'] = _keyIdCtrl.text.trim();
        providerMap['key'] = _secretCtrl.text.trim();
      case 'WEBDAV':
        providerMap['url'] = _endpointCtrl.text.trim();
        providerMap['vendor'] = _webdavVendor;
        providerMap['user'] = _keyIdCtrl.text.trim();
        providerMap['pass'] = _secretCtrl.text.trim();
      case 'SFTP':
        providerMap['host'] = _endpointCtrl.text.trim();
        providerMap['user'] = _keyIdCtrl.text.trim();
        providerMap['pass'] = _secretCtrl.text.trim();
      case 'GOOGLE_CLOUD_STORAGE':
        providerMap['service_account_credentials'] = _gcsJsonCtrl.text.trim();
      default: // S3 / OSS / MinIO / R2
        providerMap['access_key_id'] = _keyIdCtrl.text.trim();
        providerMap['secret_access_key'] = _secretCtrl.text.trim();
        if (_endpointCtrl.text.trim().isNotEmpty) {
          providerMap['endpoint'] = _endpointCtrl.text.trim();
        }
        if (_regionCtrl.text.trim().isNotEmpty) {
          providerMap['region'] = _regionCtrl.text.trim();
        }
    }
    return providerMap;
  }

  Map<String, dynamic> _buildPayload() {
    return <String, dynamic>{
      'name': _nameCtrl.text.trim().isEmpty
          ? '$_providerType Cloud Vault'
          : _nameCtrl.text.trim(),
      'provider': _buildProviderMap(),
    };
  }

  Future<void> _verify() async {
    final vm = context.read<DataProtectionViewModel>();
    setState(() {
      _verifying = true;
      _verifyResult = null;
    });
    try {
      final res = await vm.verifyCloudCredential(_buildProviderMap());
      if (!mounted) return;
      setState(() {
        _verifyOk = res.valid;
        _verifyResult = res.valid
            ? (AppLocalizations.of(context).protVerifiedOk((res.message).toString(), (res.message.isEmpty ? "OK" : res.message).toString()))
            : (AppLocalizations.of(context).protVerificationFailed((res.message).toString()));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifyOk = false;
        _verifyResult = e.toString();
      });
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DataProtectionViewModel>();
    final payload = _buildPayload();
    final plan = vm.planSaveCloudCredential(
      credentialId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveCloudCredential(
          credentialId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Save failed');
      },
      successMessage: AppLocalizations.of(context).protCloudStorageCredentialSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final keyLabel = switch (_providerType) {
      'B2' => AppLocalizations.of(context).protAccountIdKeyId,
      'WEBDAV' || 'SFTP' => AppLocalizations.of(context).connUsername,
      _ => AppLocalizations.of(context).protAccessKeyId,
    };
    final secretLabel = switch (_providerType) {
      'B2' => AppLocalizations.of(context).protApplicationKeyRedacted,
      'WEBDAV' || 'SFTP' => AppLocalizations.of(context).protPasswordRedacted,
      _ => AppLocalizations.of(context).protSecretAccessKeyRedacted,
    };
    final endpointLabel = switch (_providerType) {
      'WEBDAV' => AppLocalizations.of(context).protWebdavUrl,
      'SFTP' => AppLocalizations.of(context).protSftpHost,
      _ => AppLocalizations.of(context).protCustomEndpointOptional,
    };

    return PoolDeckSheetScaffold(
      icon: Icons.key_rounded,
      title: widget.existing != null
          ? (AppLocalizations.of(context).protEditCloudCredential)
          : (AppLocalizations.of(context).protAddCloudCredential),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('cloud_cred_name_field'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).protCredentialName,
                  hintText: AppLocalizations.of(context).protEGBackblazeB2Offsite,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const Key('cloud_cred_provider_dropdown'),
                initialValue: const {
                  'S3',
                  'B2',
                  'WEBDAV',
                  'SFTP',
                  'GOOGLE_CLOUD_STORAGE',
                }.contains(_providerType)
                    ? _providerType
                    : 'S3',
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).protProviderType,
                ),
                items: [
                  DropdownMenuItem(
                    value: 'S3',
                    child: Text(AppLocalizations.of(context).protAmazonS3S3Compatible),
                  ),
                  const DropdownMenuItem(value: 'B2', child: Text('Backblaze B2')),
                  DropdownMenuItem(
                    value: 'WEBDAV',
                    child: Text(AppLocalizations.of(context).protWebdav),
                  ),
                  const DropdownMenuItem(value: 'SFTP', child: Text('SFTP / SSH')),
                  const DropdownMenuItem(
                    value: 'GOOGLE_CLOUD_STORAGE',
                    child: Text('Google Cloud Storage'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _providerType = v);
                },
              ),
              if (_providerType == 'GOOGLE_CLOUD_STORAGE') ...[
                const SizedBox(height: 12),
                TextField(
                  key: const Key('cloud_cred_gcs_json_field'),
                  controller: _gcsJsonCtrl,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).protServiceAccountCredentialsJson,
                    hintText: '{"type": "service_account", ...}',
                  ),
                ),
              ] else ...[
                const SizedBox(height: 12),
                TextField(
                  key: const Key('cloud_cred_key_id_field'),
                  controller: _keyIdCtrl,
                  decoration: InputDecoration(labelText: keyLabel),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('cloud_cred_secret_field'),
                  controller: _secretCtrl,
                  obscureText: true,
                  decoration: InputDecoration(labelText: secretLabel),
                ),
                if (_providerType != 'B2') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _endpointCtrl,
                    decoration: InputDecoration(labelText: endpointLabel),
                  ),
                ],
                if (_providerType == 'WEBDAV') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _webdavVendor,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).protWebdavVendor,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'OTHER',
                        child: Text(
                          AppLocalizations.of(context).protWebdavOtherLabel,
                        ),
                      ),
                      const DropdownMenuItem(
                        value: 'NEXTCLOUD',
                        child: Text('Nextcloud'),
                      ),
                      const DropdownMenuItem(
                        value: 'OWNCLOUD',
                        child: Text('ownCloud'),
                      ),
                      const DropdownMenuItem(
                        value: 'SHAREPOINT',
                        child: Text('SharePoint'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _webdavVendor = v);
                    },
                  ),
                ],
              ],
              if (_providerType == 'S3') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _regionCtrl,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).protRegionOptional,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  OutlinedButton.icon(
                    key: const Key('cloud_cred_verify_btn'),
                    onPressed: _verifying ? null : _verify,
                    icon: _verifying
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.verified_user_outlined, size: 16),
                    label: Text(AppLocalizations.of(context).protVerifyConnection),
                  ),
                ],
              ),
              if (_verifyResult != null) ...[
                const SizedBox(height: 8),
                Text(
                  _verifyResult!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _verifyOk ? colors.healthy : colors.critical,
                    fontWeight: FontWeight.w600,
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
          key: const Key('cloud_cred_save_btn'),
          onPressed: _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 3. Cloud Sync Task Editor (`cloudsync.create / update`)
// ═════════════════════════════════════════════════════════════════════════════

