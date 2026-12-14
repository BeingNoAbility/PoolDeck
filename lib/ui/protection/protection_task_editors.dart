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
  required bool isZh,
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
        isZh ? '执行频率' : 'Schedule Frequency',
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: Text(isZh ? '每小时' : 'Hourly'),
            selected: preset == _SchedulePreset.hourly,
            onSelected: (_) => onPresetChanged(_SchedulePreset.hourly),
          ),
          ChoiceChip(
            label: Text(isZh ? '每天凌晨 03:00' : 'Daily 03:00'),
            selected: preset == _SchedulePreset.dailyNight,
            onSelected: (_) => onPresetChanged(_SchedulePreset.dailyNight),
          ),
          ChoiceChip(
            label: Text(isZh ? '每周日凌晨' : 'Weekly Sun'),
            selected: preset == _SchedulePreset.weeklySun,
            onSelected: (_) => onPresetChanged(_SchedulePreset.weeklySun),
          ),
          ChoiceChip(
            label: Text(isZh ? '自定义 Cron' : 'Custom'),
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
                  labelText: isZh ? '小时 (0-23 或 *)' : 'Hour (0-23 or *)',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: minuteCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '分钟 (00-59)' : 'Minute (00-59)',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: dowCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '星期 (* / sun / mon)' : 'DOW (* / sun)',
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
      successMessage: isZh ? '定期快照任务已保存' : 'Periodic snapshot task saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final datasets = context.watch<DashboardViewModel>().snapshot?.datasets ?? const [];
    final dsOptions = <String>{
      _dataset,
      ...datasets.map((d) => d.dataset.name),
    }.where((s) => s.isNotEmpty).toList();

    return PoolDeckSheetScaffold(
      icon: Icons.history_rounded,
      title: widget.existing != null
          ? (isZh ? '编辑定期快照任务' : 'Edit Periodic Snapshot Task')
          : (isZh ? '新建定期快照任务' : 'New Periodic Snapshot Task'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('snap_task_dataset_dropdown'),
                initialValue: dsOptions.contains(_dataset) ? _dataset : dsOptions.first,
                decoration: InputDecoration(
                  labelText: isZh ? '保护数据集' : 'Target Dataset',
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
                        labelText: isZh ? '保留时长' : 'Retention Lifetime',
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
                        labelText: isZh ? '单位' : 'Unit',
                      ),
                      items: [
                        DropdownMenuItem(value: 'HOUR', child: Text(isZh ? '小时' : 'Hours')),
                        DropdownMenuItem(value: 'DAY', child: Text(isZh ? '天' : 'Days')),
                        DropdownMenuItem(value: 'WEEK', child: Text(isZh ? '周' : 'Weeks')),
                        DropdownMenuItem(value: 'MONTH', child: Text(isZh ? '月' : 'Months')),
                        DropdownMenuItem(value: 'YEAR', child: Text(isZh ? '年' : 'Years')),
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
                isZh: isZh,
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
                  title: Text(isZh ? '包含所有子数据集 (递归)' : 'Recursive (include child datasets)'),
                  value: _recursive,
                  onChanged: (v) => setState(() => _recursive = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '启用此定时任务' : 'Task enabled'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('snap_task_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
            ? (isZh ? '连通性验证通过：${res.message.isEmpty ? "OK" : res.message}' : 'Verified OK: ${res.message}')
            : (isZh ? '验证失败：${res.message}' : 'Verification failed: ${res.message}');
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
      successMessage: isZh ? '云存储凭证已保存' : 'Cloud storage credential saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final colors = context.semanticColors;
    final keyLabel = switch (_providerType) {
      'B2' => isZh ? 'Account ID / Key ID' : 'Account ID / Key ID',
      'WEBDAV' || 'SFTP' => isZh ? '用户名' : 'Username',
      _ => isZh ? 'Access Key ID' : 'Access Key ID',
    };
    final secretLabel = switch (_providerType) {
      'B2' => isZh ? 'Application Key (自动脱敏)' : 'Application Key (redacted)',
      'WEBDAV' || 'SFTP' => isZh ? '密码 (自动脱敏)' : 'Password (redacted)',
      _ => isZh ? 'Secret Access Key (自动脱敏)' : 'Secret Access Key (redacted)',
    };
    final endpointLabel = switch (_providerType) {
      'WEBDAV' => isZh ? 'WebDAV 地址 (如 https://dav.example.com)' : 'WebDAV URL',
      'SFTP' => isZh ? 'SFTP 主机地址' : 'SFTP Host',
      _ => isZh ? '自定义 Endpoint (阿里云 OSS / MinIO / R2 可填)' : 'Custom Endpoint (optional)',
    };

    return PoolDeckSheetScaffold(
      icon: Icons.key_rounded,
      title: widget.existing != null
          ? (isZh ? '编辑云存储凭证' : 'Edit Cloud Credential')
          : (isZh ? '新增云存储凭证' : 'Add Cloud Credential'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('cloud_cred_name_field'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '凭证名称' : 'Credential Name',
                  hintText: isZh ? '例如：阿里云 OSS 备份 / Backblaze B2' : 'e.g. Backblaze B2 Offsite',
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
                  labelText: isZh ? '云服务类型' : 'Provider Type',
                ),
                items: [
                  DropdownMenuItem(
                    value: 'S3',
                    child: Text(isZh ? 'S3 兼容 (AWS / 阿里云 OSS / 腾讯云 / MinIO / R2)' : 'Amazon S3 / S3-Compatible'),
                  ),
                  const DropdownMenuItem(value: 'B2', child: Text('Backblaze B2')),
                  DropdownMenuItem(
                    value: 'WEBDAV',
                    child: Text(isZh ? 'WebDAV (坚果云 / Nextcloud / Alist)' : 'WebDAV'),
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
                    labelText: isZh
                        ? 'Service Account JSON 密钥内容'
                        : 'Service Account Credentials JSON',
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
                      labelText: isZh ? 'WebDAV 服务端类型 (Vendor)' : 'WebDAV Vendor',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'OTHER', child: Text('Other / Alist / 坚果云')),
                      DropdownMenuItem(value: 'NEXTCLOUD', child: Text('Nextcloud')),
                      DropdownMenuItem(value: 'OWNCLOUD', child: Text('ownCloud')),
                      DropdownMenuItem(value: 'SHAREPOINT', child: Text('SharePoint')),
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
                    labelText: isZh ? '区域 Region (可选，如 oss-cn-shanghai)' : 'Region (optional)',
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
                    label: Text(isZh ? '测试连通性' : 'Verify Connection'),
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
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('cloud_cred_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 3. Cloud Sync Task Editor (`cloudsync.create / update`)
// ═════════════════════════════════════════════════════════════════════════════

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
            isZh ? '请先在凭证库中创建一个云存储凭证' : 'Please add a cloud credential first',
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
      successMessage: isZh ? '云同步任务已保存' : 'Cloud Sync task saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final creds = context.watch<DataProtectionViewModel>().cloudCredentials;

    return PoolDeckSheetScaffold(
      icon: Icons.cloud_sync_outlined,
      title: widget.existing != null
          ? (isZh ? '编辑云同步任务' : 'Edit Cloud Sync Task')
          : (isZh ? '新建云同步任务' : 'New Cloud Sync Task'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('cloudsync_desc_field'),
                controller: _descCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '任务名称' : 'Task Description',
                  hintText: isZh ? '例如：家庭照片异地同步' : 'e.g. Photos Offsite Sync',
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
                          isZh
                              ? '尚未绑定网盘/对象存储账号，点击右侧即可一步添加并校验连通性。'
                              : 'No cloud storage account yet — add & verify one inline right here.',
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
                        label: Text(isZh ? '新建网盘账号' : 'Add Account'),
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
                          labelText: isZh ? '选择云存储账号' : 'Cloud Account',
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
                      tooltip: isZh ? '新建并验证网盘账号' : 'Add & Verify Account',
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
                  labelText: isZh ? '本地目录路径' : 'Local Path',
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
                        labelText: isZh ? '云端 Bucket / 存储桶' : 'Bucket (if S3/B2)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _folderCtrl,
                      decoration: InputDecoration(
                        labelText: isZh ? '远端目录' : 'Remote Folder',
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
                      decoration: InputDecoration(labelText: isZh ? '同步方向' : 'Direction'),
                      items: [
                        DropdownMenuItem(value: 'PUSH', child: Text(isZh ? '上传到云端 (PUSH)' : 'PUSH (Upload)')),
                        DropdownMenuItem(value: 'PULL', child: Text(isZh ? '从云端拉取 (PULL)' : 'PULL (Download)')),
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
                      decoration: InputDecoration(labelText: isZh ? '传输模式' : 'Transfer Mode'),
                      items: [
                        DropdownMenuItem(value: 'COPY', child: Text(isZh ? '增量复制 (COPY 推荐)' : 'COPY (Safe)')),
                        DropdownMenuItem(value: 'SYNC', child: Text(isZh ? '镜像同步 (SYNC 同步删)' : 'SYNC (Mirror)')),
                        DropdownMenuItem(value: 'MOVE', child: Text(isZh ? '移动迁移 (MOVE)' : 'MOVE')),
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
                  title: Text(isZh ? '启用客户端上传加密' : 'Client-side Encryption'),
                  subtitle: Text(
                    isZh ? '文件在离开 NAS 前即加密，云服务商无法窥探' : 'Encrypt files before leaving TrueNAS',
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
                    labelText: isZh ? '加密密码 (自动脱敏)' : 'Encryption Password (redacted)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _encSaltCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: isZh ? '加密盐 Salt (可选，自动脱敏)' : 'Encryption Salt (optional)',
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _buildScheduleSelector(
                isZh: isZh,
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
                  title: Text(isZh ? '启用定时任务' : 'Task enabled'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('cloudsync_save_btn'),
          onPressed: creds.isEmpty ? null : _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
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
            isZh ? 'Restic 加密云备份必须设置仓库加密密码' : 'Restic backup requires an encryption password',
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
      successMessage: isZh ? '加密云备份 (Restic) 任务已保存' : 'Encrypted Cloud Backup saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final creds = context.watch<DataProtectionViewModel>().cloudCredentials;

    return PoolDeckSheetScaffold(
      icon: Icons.enhanced_encryption_outlined,
      title: widget.existing != null
          ? (isZh ? '编辑加密云备份 (Restic)' : 'Edit Encrypted Cloud Backup')
          : (isZh ? '新建加密云备份 (Restic)' : 'New Encrypted Cloud Backup'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('cloudbackup_desc_field'),
                controller: _descCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '任务名称' : 'Description',
                ),
              ),
              const SizedBox(height: 12),
              if (creds.isNotEmpty)
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: creds.any((c) => c.id == _credentialId)
                      ? _credentialId
                      : creds.first.id,
                  decoration: InputDecoration(labelText: isZh ? '云存储凭证' : 'Cloud Credential'),
                  items: creds
                      .map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.providerType})')))
                      .toList(),
                  onChanged: (v) => setState(() => _credentialId = v),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _pathCtrl,
                decoration: InputDecoration(labelText: isZh ? '源目录路径' : 'Source Path'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _bucketCtrl,
                      decoration: InputDecoration(labelText: isZh ? '存储桶 Bucket' : 'Bucket'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _folderCtrl,
                      decoration: InputDecoration(labelText: isZh ? '仓库目录' : 'Repo Folder'),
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
                        labelText: isZh
                            ? (widget.existing == null ? '仓库加密密码 (必填，自动脱敏)' : '重置仓库密码 (留空保持)')
                            : 'Repository Password (redacted)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _keepLastCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: isZh ? '保留最近份数' : 'Keep Last',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildScheduleSelector(
                isZh: isZh,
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
                  title: Text(isZh ? '启用定时任务' : 'Enabled'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('cloudbackup_save_btn'),
          onPressed: creds.isEmpty ? null : _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 5. SSH Keychain Editor (`keychaincredential.*`)
// ═════════════════════════════════════════════════════════════════════════════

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
      successMessage: isZh ? 'SSH 密钥链凭证已保存' : 'SSH keychain credential saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final keyPairs = context
        .watch<DataProtectionViewModel>()
        .keychainCredentials
        .where((k) => k.isSshKeyPair)
        .toList();
    _selectedKeyPairId ??= keyPairs.isNotEmpty ? keyPairs.first.id : null;

    return PoolDeckSheetScaffold(
      icon: Icons.vpn_key_outlined,
      title: isZh ? '新增 SSH 密钥链凭证' : 'Add SSH Keychain Credential',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                    value: 'SSH_KEY_PAIR',
                    label: Text(isZh ? 'SSH 密钥对' : 'SSH Key Pair'),
                  ),
                  ButtonSegment(
                    value: 'SSH_CREDENTIALS',
                    label: Text(isZh ? '远端 SSH 连接' : 'SSH Connection'),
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
                  labelText: isZh ? '凭证名称' : 'Credential Name',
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
                      label: Text(isZh ? '一键生成 Ed25519 密钥对' : 'Generate Key Pair'),
                    ),
                    if (_publicKeyCtrl.text.isNotEmpty)
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _publicKeyCtrl.text));
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: Text(isZh ? '复制公钥' : 'Copy Public Key'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _publicKeyCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: isZh ? '公钥 (Public Key)' : 'Public Key',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _privateKeyCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: isZh ? '私钥 (Private Key，自动脱敏)' : 'Private Key (redacted)',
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
                          labelText: isZh ? '远端 TrueNAS / 主机 IP' : 'Remote Host',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: isZh ? '端口' : 'Port'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _userCtrl,
                  decoration: InputDecoration(labelText: isZh ? 'SSH 用户名' : 'Username'),
                ),
                if (keyPairs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                  isExpanded: true,
                    initialValue: _selectedKeyPairId,
                    decoration: InputDecoration(labelText: isZh ? '选用本地密钥对' : 'Local Key Pair'),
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
                  label: Text(isZh ? '扫描远端主机指纹' : 'Scan Remote Host Key'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _hostKeyCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: isZh ? '远端主机公钥指纹' : 'Remote Host Key',
                  ),
                ),
              ],
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('ssh_kc_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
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
      successMessage: isZh ? 'ZFS 复制任务已保存' : 'ZFS Replication task saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
          ? (isZh ? '编辑 ZFS 复制任务' : 'Edit ZFS Replication Task')
          : (isZh ? '新建 ZFS 复制任务' : 'New ZFS Replication Task'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('repl_name_field'),
                controller: _nameCtrl,
                decoration: InputDecoration(labelText: isZh ? '任务名称' : 'Task Name'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                isExpanded: true,
                      initialValue: _transport,
                      decoration: InputDecoration(labelText: isZh ? '传输方式' : 'Transport'),
                      items: [
                        DropdownMenuItem(value: 'LOCAL', child: Text(isZh ? '本机跨池 (LOCAL)' : 'LOCAL')),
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
                      decoration: InputDecoration(labelText: isZh ? '方向' : 'Direction'),
                      items: [
                        DropdownMenuItem(value: 'PUSH', child: Text(isZh ? '推送 (PUSH)' : 'PUSH')),
                        DropdownMenuItem(value: 'PULL', child: Text(isZh ? '拉取 (PULL)' : 'PULL')),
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
                  decoration: InputDecoration(labelText: isZh ? 'SSH 连接凭证' : 'SSH Connection'),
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
                decoration: InputDecoration(labelText: isZh ? '源数据集' : 'Source Dataset'),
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
                  labelText: isZh ? '目标数据集路径' : 'Target Dataset',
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
                          isZh
                              ? '绑定定期快照任务（推荐：快照完成自动触发推送）'
                              : 'Bind Periodic Snapshot Tasks (Recommended)',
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
                                ? (isZh
                                    ? '匹配快照命名模板 (also_include_naming_schema)'
                                    : 'Snapshot Naming Schema (also_include_naming_schema)')
                                : (isZh
                                    ? '拉取快照命名模板 (naming_schema)'
                                    : 'Pull Snapshot Naming Schema (naming_schema)'),
                            helperText: isZh
                                ? '推送任务需绑定定期快照或指定命名模板'
                                : 'Required when no periodic snapshot task is bound',
                          ),
                        ),
                        const SizedBox(height: 14),
                        _buildScheduleSelector(
                          isZh: isZh,
                          preset: _preset,
                          onPresetChanged: (p) => setState(() => _preset = p),
                          hourCtrl: _hourCtrl,
                          minuteCtrl: _minCtrl,
                          dowCtrl: _dowCtrl,
                        ),
                      ] else
                        Text(
                          isZh
                              ? '已绑定定期快照任务：所选快照完成后将自动触发增量推送（无需单独配置定时计划）。'
                              : 'Bound to periodic snapshot task(s): replication runs automatically after snapshots complete.',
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
                  title: Text(isZh ? '递归包含子数据集' : 'Recursive'),
                  value: _recursive,
                  onChanged: (v) => setState(() => _recursive = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '启用此复制任务' : 'Enabled'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('repl_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 7. Rsync Task Editor (`rsynctask.create / update`)
// ═════════════════════════════════════════════════════════════════════════════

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
      successMessage: isZh ? 'Rsync 任务已保存' : 'Rsync task saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return PoolDeckSheetScaffold(
      icon: Icons.compare_arrows_rounded,
      title: widget.existing != null
          ? (isZh ? '编辑 Rsync 同步任务' : 'Edit Rsync Task')
          : (isZh ? '新建 Rsync 同步任务' : 'New Rsync Task'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('rsync_desc_field'),
                controller: _descCtrl,
                decoration: InputDecoration(labelText: isZh ? '任务说明' : 'Description'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _pathCtrl,
                decoration: InputDecoration(labelText: isZh ? '本地目录路径' : 'Local Path'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                isExpanded: true,
                      initialValue: _mode,
                      decoration: InputDecoration(labelText: isZh ? '模式' : 'Mode'),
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
                      decoration: InputDecoration(labelText: isZh ? '方向' : 'Direction'),
                      items: [
                        DropdownMenuItem(value: 'PUSH', child: Text(isZh ? '推送 (PUSH)' : 'PUSH')),
                        DropdownMenuItem(value: 'PULL', child: Text(isZh ? '拉取 (PULL)' : 'PULL')),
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
                            labelText: isZh
                                ? 'SSH 认证方式（推荐选择密钥链凭证）'
                                : 'SSH Auth (Keychain Credential Recommended)',
                          ),
                          items: [
                            DropdownMenuItem<int?>(
                              value: null,
                              child: Text(
                                isZh
                                    ? '手动主机 + 执行用户私钥 (Private Key)'
                                    : 'Manual Host + User Private Key',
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
                          labelText: isZh ? '远端主机 IP' : 'Remote Host',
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
                          labelText: isZh ? 'SSH 端口' : 'SSH Port',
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
                        labelText: isZh ? '执行用户' : 'User',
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
                      isZh
                          ? '自动扫描远端主机指纹 (ssh_keyscan)'
                          : 'Auto-scan Remote Host Key (ssh_keyscan)',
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
                      ? (isZh ? '远端路径' : 'Remote Path')
                      : (isZh ? '远端模块名' : 'Remote Module'),
                ),
              ),
              const SizedBox(height: 12),
              _buildScheduleSelector(
                isZh: isZh,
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
                  title: Text(isZh ? '压缩传输 (Compress)' : 'Compress transfer'),
                  value: _compress,
                  onChanged: (v) => setState(() => _compress = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '同步删除目标多余文件 (Delete)' : 'Delete extra files on destination'),
                  value: _delete,
                  onChanged: (v) => setState(() => _delete = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '启用此任务' : 'Enabled'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
            ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('rsync_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
          ? (isZh ? '3-2-1 数据保护向导' : '3-2-1 Backup Wizard')
          : (isZh ? '一键备份向导' : 'Backup Wizard'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              Text(
                isPro
                    ? (isZh
                        ? '黄金 3-2-1 法则：3 份数据副本、2 种不同介质、1 份异地/云端留存。选好目录和防线类型，我们帮您自动填好默认安全参数。'
                        : 'Golden 3-2-1 rule: 3 copies, 2 media types, 1 offsite copy. Pick a folder and protection layer to prefill safe defaults.')
                    : (isZh
                        ? '选好需要保护的共享空间和备份方式，我们会自动填好安全的默认频率与保留策略。'
                        : 'Choose a shared space and backup layer to prefill safe default schedules.'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Text(
                isZh ? '第 1 步：选择要保护的数据集' : 'Step 1: Choose Dataset to Protect',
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
                isZh ? '第 2 步：选择要补齐的防线' : 'Step 2: Choose Protection Layer',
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
                        title: Text(isZh ? '本地自动快照 (防误删 / 勒索)' : 'Local Auto-Snapshots'),
                        subtitle: Text(
                          isZh ? '零空间浪费、秒级回滚历史版本' : 'Instant zero-overhead rollback',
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
                              ? (isZh
                                  ? '云端对象存储/网盘同步 (CloudSync)'
                                  : 'Cloud Sync (S3 / B2 / WebDAV)')
                              : (isZh
                                  ? '云端网盘加密同步备份'
                                  : 'Encrypted Cloud Backup'),
                        ),
                        subtitle: Text(
                          isZh ? '定时同步到阿里云 OSS / B2 / WebDAV 异地容灾' : 'Scheduled offsite cloud sync',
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
                          title: Text(isZh ? '端到端加密去重云备份 (Restic)' : 'Encrypted Deduplicated Cloud Backup'),
                          subtitle: Text(
                            isZh ? '自动去重并保留多版本，云服务商无法解密' : 'Multi-version encrypted Restic backup',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      Material(
                        type: MaterialType.transparency,
                        child: RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: 'replication',
                          title: Text(isZh ? 'ZFS 跨池/异地 TrueNAS 增量复制' : 'ZFS Pool / Offsite Replication'),
                          subtitle: Text(
                            isZh ? '块级增量高速复制至另一存储池或异地 TrueNAS' : 'Fast block-level ZFS replication',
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
          child: Text(isZh ? '取消' : 'Cancel'),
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
          label: Text(isZh ? '下一步配置任务' : 'Configure Task'),
        ),
      ],
    );
  }
}
