import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

export 'protection_cloud_task_editors.dart';
export 'protection_replication_editors.dart';
export 'protection_rsync_and_wizard_editors.dart';


/// Shared plain-language schedule preset helper for data protection tasks.
enum ProtectionSchedulePreset { hourly, dailyNight, weeklySun, custom }

CronScheduleDto protectionScheduleFromPreset(
  ProtectionSchedulePreset preset, {
  String customHour = '03',
  String customMinute = '00',
  String customDow = '*',
}) {
  switch (preset) {
    case ProtectionSchedulePreset.hourly:
      return const CronScheduleDto(minute: '00', hour: '*');
    case ProtectionSchedulePreset.dailyNight:
      return const CronScheduleDto(minute: '00', hour: '03');
    case ProtectionSchedulePreset.weeklySun:
      return const CronScheduleDto(minute: '00', hour: '03', dow: 'sun');
    case ProtectionSchedulePreset.custom:
      return CronScheduleDto(
        minute: customMinute.trim().isEmpty ? '00' : customMinute.trim(),
        hour: customHour.trim().isEmpty ? '03' : customHour.trim(),
        dow: customDow.trim().isEmpty ? '*' : customDow.trim(),
      );
  }
}

ProtectionSchedulePreset inferProtectionSchedulePreset(CronScheduleDto s) {
  if (s.hour == '*') return ProtectionSchedulePreset.hourly;
  if (s.dow == 'sun' || s.dow == '0') return ProtectionSchedulePreset.weeklySun;
  if (s.dom == '*' && s.dow == '*' && s.hour == '03' && (s.minute == '00' || s.minute == '0')) {
    return ProtectionSchedulePreset.dailyNight;
  }
  return ProtectionSchedulePreset.custom;
}

Widget buildProtectionScheduleSelector({
  required AppLocalizations l10n,
  required ProtectionSchedulePreset preset,
  required ValueChanged<ProtectionSchedulePreset> onPresetChanged,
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
            selected: preset == ProtectionSchedulePreset.hourly,
            onSelected: (_) => onPresetChanged(ProtectionSchedulePreset.hourly),
          ),
          ChoiceChip(
            label: Text(l10n.opsDaily0300),
            selected: preset == ProtectionSchedulePreset.dailyNight,
            onSelected: (_) => onPresetChanged(ProtectionSchedulePreset.dailyNight),
          ),
          ChoiceChip(
            label: Text(l10n.protWeeklySun),
            selected: preset == ProtectionSchedulePreset.weeklySun,
            onSelected: (_) => onPresetChanged(ProtectionSchedulePreset.weeklySun),
          ),
          ChoiceChip(
            label: Text(l10n.protCustom),
            selected: preset == ProtectionSchedulePreset.custom,
            onSelected: (_) => onPresetChanged(ProtectionSchedulePreset.custom),
          ),
        ],
      ),
      if (preset == ProtectionSchedulePreset.custom) ...[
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
  late ProtectionSchedulePreset _preset;
  late TextEditingController _hourCtrl;
  late TextEditingController _minCtrl;
  late TextEditingController _dowCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final datasets = context.read<DashboardViewModel>().snapshot?.datasets ?? const [];
    final defaultDs = datasets.isNotEmpty ? datasets.first.dataset.name : '';
    final initialDs = widget.initialDataset?.trim();
    _dataset = e?.dataset ??
        ((initialDs != null && initialDs.isNotEmpty) ? initialDs : defaultDs);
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
    _preset = inferProtectionSchedulePreset(sched);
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
    final vm = context.read<DataProtectionViewModel>();
    final lifetimeVal = int.tryParse(_lifetimeValueCtrl.text.trim()) ?? 14;
    final schedule = protectionScheduleFromPreset(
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

    final ok = await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: vm.repository.saveSnapshotTaskOp(
        taskId: widget.existing?.id,
        payload: payload,
      ),
      execute: vm.executeOperation,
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

    final snapMethods = [
      widget.existing != null
          ? 'pool.snapshottask.update'
          : 'pool.snapshottask.create',
    ];
    final canSaveSnap = SessionAccessPolicy.of(context).canWrite(snapMethods);

    return PoolDeckSheetScaffold(
      icon: Icons.history_rounded,
      title: widget.existing != null
          ? (AppLocalizations.of(context).protEditPeriodicSnapshotTask)
          : (AppLocalizations.of(context).protNewPeriodicSnapshotTask),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: snapMethods,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dsOptions.isEmpty)
            Container(
              key: const Key('snap_task_no_datasets_notice'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .errorContainer
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                AppLocalizations.of(context).protNoDatasetsAvailableHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          else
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
              buildProtectionScheduleSelector(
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
          onPressed: (dsOptions.isEmpty || !canSaveSnap) ? null : _submit,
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
    if (!SessionAccessPolicy.of(context, listen: false)
        .canWrite(const ['cloudsync.credentials.verify'])) {
      return;
    }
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
            ? AppLocalizations.of(context).protVerifiedOk(
                res.message.isEmpty ? 'OK' : res.message,
              )
            : (AppLocalizations.of(context).protVerificationFailed((res.message).toString()));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifyOk = false;
        _verifyResult = AppLocalizations.of(context).formatUserError(e);
      });
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _submit() async {
    final vm = context.read<DataProtectionViewModel>();
    final payload = _buildPayload();
    final ok = await PoolDeckActionRunner.of(context).runOperationAction(
      context,
      operation: vm.repository.saveCloudCredentialOp(
        credentialId: widget.existing?.id,
        payload: payload,
      ),
      execute: (o) => vm.executeOperation(o, refreshDashboard: false),
      successMessage: AppLocalizations.of(context).protCloudStorageCredentialSaved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;

    final credMethods = [
      widget.existing != null
          ? 'cloudsync.credentials.update'
          : 'cloudsync.credentials.create',
    ];
    final canSaveCred = SessionAccessPolicy.of(context).canWrite(credMethods);

    return PoolDeckSheetScaffold(
      icon: Icons.key_rounded,
      title: widget.existing != null ? l10n.protEditCloudCredential : l10n.protAddCloudCredential,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: credMethods,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('cloud_cred_name_field'),
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: l10n.protCredentialName,
              hintText: l10n.protEGBackblazeB2Offsite,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('cloud_cred_provider_dropdown'),
            initialValue: const {'S3', 'B2', 'WEBDAV', 'SFTP', 'GOOGLE_CLOUD_STORAGE'}
                    .contains(_providerType)
                ? _providerType
                : 'S3',
            decoration: InputDecoration(labelText: l10n.protProviderType),
            items: [
              DropdownMenuItem(value: 'S3', child: Text(l10n.protAmazonS3S3Compatible)),
              const DropdownMenuItem(value: 'B2', child: Text('Backblaze B2')),
              DropdownMenuItem(value: 'WEBDAV', child: Text(l10n.protWebdav)),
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
          _buildProviderSpecificFields(context),
          const SizedBox(height: 14),
          Row(
            children: [
              OutlinedButton.icon(
                key: const Key('cloud_cred_verify_btn'),
                onPressed: (_verifying || !canSaveCred) ? null : _verify,
                icon: _verifying
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.verified_user_outlined, size: 16),
                label: Text(l10n.protVerifyConnection),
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
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('cloud_cred_save_btn'),
          onPressed: !canSaveCred ? null : _submit,
          child: Text(l10n.acctReviewSave),
        ),
      ],
    );
  }

  Widget _buildProviderSpecificFields(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final keyLabel = switch (_providerType) {
      'B2' => l10n.protAccountIdKeyId,
      'WEBDAV' || 'SFTP' => l10n.connUsername,
      _ => l10n.protAccessKeyId,
    };
    final secretLabel = switch (_providerType) {
      'B2' => l10n.protApplicationKeyRedacted,
      'WEBDAV' || 'SFTP' => l10n.protPasswordRedacted,
      _ => l10n.protSecretAccessKeyRedacted,
    };
    final endpointLabel = switch (_providerType) {
      'WEBDAV' => l10n.protWebdavUrl,
      'SFTP' => l10n.protSftpHost,
      _ => l10n.protCustomEndpointOptional,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_providerType == 'GOOGLE_CLOUD_STORAGE') ...[
          const SizedBox(height: 12),
          TextField(
            key: const Key('cloud_cred_gcs_json_field'),
            controller: _gcsJsonCtrl,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: l10n.protServiceAccountCredentialsJson,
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
              decoration: InputDecoration(labelText: l10n.protWebdavVendor),
              items: [
                DropdownMenuItem(value: 'OTHER', child: Text(l10n.protWebdavOtherLabel)),
                const DropdownMenuItem(value: 'NEXTCLOUD', child: Text('Nextcloud')),
                const DropdownMenuItem(value: 'OWNCLOUD', child: Text('ownCloud')),
                const DropdownMenuItem(value: 'SHAREPOINT', child: Text('SharePoint')),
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
            decoration: InputDecoration(labelText: l10n.protRegionOptional),
          ),
        ],
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 3. Cloud Sync Task Editor (`cloudsync.create / update`)
// ═════════════════════════════════════════════════════════════════════════════

