import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/app_deployment_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/storage_mount_picker.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class _AdditionalMountDraft {
  _AdditionalMountDraft({
    required this.id,
    required this.hostPath,
    required String mountPath,
  }) : mountPathCtrl = TextEditingController(text: mountPath);

  final int id;
  String hostPath;
  final TextEditingController mountPathCtrl;
  bool readOnly = false;

  void dispose() => mountPathCtrl.dispose();
}

/// Progressive lightweight installation sheet for official TrueNAS Catalog apps.
///
/// Renders extracted required fields, WebUI port, writable PoolDeck Shared
/// Space bindings (strictly enforced by [DatasetWritePolicy]), dynamic
/// `additional_storage` mounts (e.g. Jellyfin media libraries), and GPU toggle.
class OfficialCatalogInstallSheet extends StatefulWidget {
  const OfficialCatalogInstallSheet({
    super.key,
    required this.catalogAppName,
    this.train,
    this.initialDisplayTitle,
    this.preferredStorageSlot,
    this.preferredAdditionalMountPath,
    this.offlineFallbackTemplate,
  });

  final String catalogAppName;
  final String? train;
  final String? initialDisplayTitle;
  final String? preferredStorageSlot;
  final String? preferredAdditionalMountPath;
  final CuratedAppTemplate? offlineFallbackTemplate;

  static Future<bool?> show(
    BuildContext context, {
    required String catalogAppName,
    String? train,
    String? initialDisplayTitle,
    String? preferredStorageSlot,
    String? preferredAdditionalMountPath,
    CuratedAppTemplate? offlineFallbackTemplate,
  }) {
    return showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 590,
      builder: (_) => OfficialCatalogInstallSheet(
        catalogAppName: catalogAppName,
        train: train,
        initialDisplayTitle: initialDisplayTitle,
        preferredStorageSlot: preferredStorageSlot,
        preferredAdditionalMountPath: preferredAdditionalMountPath,
        offlineFallbackTemplate: offlineFallbackTemplate,
      ),
    );
  }

  @override
  State<OfficialCatalogInstallSheet> createState() =>
      _OfficialCatalogInstallSheetState();
}

class _OfficialCatalogInstallSheetState
    extends State<OfficialCatalogInstallSheet> {
  final _nameCtrl = TextEditingController();
  final _portCtrl = TextEditingController();
  final _tzCtrl = TextEditingController();
  final Map<String, TextEditingController> _scalarCtrls = {};
  final Map<String, bool> _boolInputs = {};
  final Map<String, String> _enumInputs = {};
  final Map<String, String> _storageHostPaths = {};
  final List<_AdditionalMountDraft> _additionalMounts = [];
  int _nextMountId = 1;

  CatalogLightFormPlan? _plan;
  bool _enableGpu = false;
  bool _loading = true;
  String? _loadError;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.catalogAppName;
    _loadSchema();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _portCtrl.dispose();
    _tzCtrl.dispose();
    for (final c in _scalarCtrls.values) {
      c.dispose();
    }
    for (final m in _additionalMounts) {
      m.dispose();
    }
    super.dispose();
  }

  String? _friendlyScalarHelper(CatalogScalarField f, {required bool isZh}) {
    if (!isZh) {
      if (f.isPrivate && f.required) {
        return 'Auto-generated strong random secret used internally by the app.';
      }
      return null;
    }
    final lowerLabel = f.label.toLowerCase();
    final lowerVar = f.variable.toLowerCase();
    if (f.isPrivate && f.required) {
      return '已自动生成高强度随机密码供应用内部托管，通常无需手动记录。';
    }
    if (lowerLabel.contains('caution') || lowerVar.contains('image')) {
      return '保持官方默认推荐版本即可，切勿随意跨大版本降级。';
    }
    if (lowerVar.contains('enable_ml') || lowerLabel.contains('machine learning')) {
      return '开启本地人脸识别与智能搜图（会占用部分内存与 CPU/核显）。';
    }
    return null;
  }

  void _addAdditionalMountRow(List<DatasetSpaceSummary> datasets) {
    final defaultSpace = DatasetWritePolicy.defaultWritableSpace(datasets);
    final idx = _additionalMounts.length;
    final defaultContainerPath = idx == 0 ? '/media' : '/data${idx + 1}';
    setState(() {
      _additionalMounts.add(
        _AdditionalMountDraft(
          id: _nextMountId++,
          hostPath: defaultSpace?.dataset.mountpoint ?? '',
          mountPath: defaultContainerPath,
        ),
      );
    });
  }

  void _removeAdditionalMountRow(int id) {
    final idx = _additionalMounts.indexWhere((m) => m.id == id);
    if (idx < 0) return;
    final removed = _additionalMounts.removeAt(idx);
    removed.dispose();
    setState(() {});
  }

  Future<void> _loadSchema() async {
    final vm = context.read<DashboardViewModel>();
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final plan = await vm.fetchOfficialCatalogFormPlan(
        appName: widget.catalogAppName,
        train: widget.train,
      );
      if (!mounted) return;
      _tzCtrl.text = plan.defaultTimezone;
      if (plan.primaryWebPort != null) {
        _portCtrl.text = plan.primaryWebPort!.suggestedPort.toString();
      }
      for (final c in _scalarCtrls.values) {
        c.dispose();
      }
      _scalarCtrls.clear();
      _boolInputs.clear();
      _enumInputs.clear();
      for (final f in plan.scalarFields) {
        if (f.type == 'boolean') {
          _boolInputs[f.key] = f.defaultValue as bool? ?? false;
        } else if (f.isEnum) {
          _enumInputs[f.key] = f.defaultValue?.toString() ??
              (f.enumValues.isNotEmpty ? f.enumValues.first.value : '');
        } else {
          var initVal = f.defaultValue?.toString() ?? '';
          if (f.required && f.isPrivate && initVal.isEmpty) {
            initVal = CatalogSchemaExtractor.generateStrongSecret();
          }
          _scalarCtrls[f.key] = TextEditingController(text: initVal);
        }
      }

      // Pre-select ONLY a writable PoolDeck space (never a Read-Only Protected space).
      final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
      final defaultSpace = DatasetWritePolicy.defaultWritableSpace(datasets);
      final prefSlot =
          widget.preferredStorageSlot ?? plan.primaryDataStorageSlot?.variable;
      if (prefSlot != null && defaultSpace != null) {
        _storageHostPaths[prefSlot] = defaultSpace.dataset.mountpoint;
      }

      for (final m in _additionalMounts) {
        m.dispose();
      }
      _additionalMounts.clear();
      if (widget.preferredAdditionalMountPath != null &&
          plan.supportsAdditionalHostMount) {
        _additionalMounts.add(
          _AdditionalMountDraft(
            id: _nextMountId++,
            hostPath: defaultSpace?.dataset.mountpoint ?? '',
            mountPath: widget.preferredAdditionalMountPath!,
          ),
        );
      }

      setState(() {
        _plan = plan;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    final plan = _plan;
    if (plan == null) return;
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];

    final scalarInputs = <String, dynamic>{};
    for (final f in plan.scalarFields) {
      if (f.type == 'boolean') {
        scalarInputs[f.key] = _boolInputs[f.key] ?? false;
      } else if (f.isEnum) {
        scalarInputs[f.key] = _enumInputs[f.key] ?? '';
      } else if (f.type == 'int') {
        scalarInputs[f.key] =
            int.tryParse(_scalarCtrls[f.key]?.text.trim() ?? '');
      } else {
        scalarInputs[f.key] = _scalarCtrls[f.key]?.text.trim() ?? '';
      }
    }

    final parsedPort = plan.primaryWebPort != null
        ? int.tryParse(_portCtrl.text.trim())
        : null;
    final hostPaths = <String, String>{
      for (final e in _storageHostPaths.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
    };
    final extraMounts = <CatalogAdditionalMount>[
      for (final row in _additionalMounts)
        if (row.hostPath.trim().isNotEmpty)
          CatalogAdditionalMount(
            hostPath: row.hostPath.trim(),
            mountPath: row.mountPathCtrl.text.trim(),
            readOnly: row.readOnly,
          ),
    ];

    final built = vm.catalogSchemaExtractor.buildValues(
      plan: plan,
      appName: _nameCtrl.text,
      timezone: _tzCtrl.text,
      scalarInputs: scalarInputs,
      webPort: parsedPort,
      storageHostPaths: hostPaths,
      additionalMounts: extraMounts,
      datasets: datasets,
      enableGpuPassthrough: _enableGpu,
      usedPorts: vm.snapshot?.usedAppPorts ?? const {},
    );
    if (!built.isValid) {
      setState(() => _validationError = built.validationError);
      return;
    }
    setState(() => _validationError = null);

    final execPlan = vm.catalogSchemaExtractor.buildInstallPlan(
      summary: plan.details.summary,
      built: built,
      webPort: parsedPort,
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: execPlan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: PoolDeckZhLocalizer.localizePlan(execPlan, isZh: isZh).title,
        progressStream: vm.installCatalogApp(
          appName: built.appName,
          catalogApp: plan.details.summary.name,
          train: plan.details.summary.train,
          values: built.values,
          grantAclMountPaths: built.grantAclMountPaths,
        ),
      ),
    );
    if (ok == true && mounted) {
      final host = vm.snapshot?.endpoint.displayHost.split(':').first;
      final portalUrl = (host != null && host.isNotEmpty && parsedPort != null)
          ? 'http://$host:$parsedPort'
          : null;
      vm.setRecentInstallSuccess(
        AppInstallSuccessInfo(
          appName: built.appName,
          displayName: plan.details.summary.title,
          portalUrl: portalUrl,
          clientHint: isZh
              ? '已通过 TrueNAS 官方应用商店完成安装，后续可直接享有官方一键升级与版本回滚。'
              : 'Installed via the official TrueNAS Catalog with native upgrade and rollback support.',
        ),
      );
      await vm.refresh(forceRefresh: true);
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DashboardViewModel>();
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
    final titleText = _plan?.details.summary.title ??
        widget.initialDisplayTitle ??
        widget.catalogAppName;

    return PoolDeckSheetScaffold(
      title: isZh ? '安装官方应用：$titleText' : 'Install Official App: $titleText',
      icon: Icons.verified_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loadError != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.semanticColors.attention.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isZh
                        ? '暂未能从 TrueNAS 读取官方应用表单（可能尚未同步官方目录或 NAS 处于离线内网）。'
                        : 'Could not load official TrueNAS Catalog schema (catalog may not be synced yet or NAS is offline).',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(_loadError!, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _loadSchema,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(isZh ? '重试读取' : 'Retry'),
                      ),
                      if (widget.offlineFallbackTemplate != null)
                        FilledButton.tonalIcon(
                          key: const Key('official_fallback_compose_btn'),
                          onPressed: () {
                            Navigator.of(context).pop(false);
                            showPoolDeckActionSheet<void>(
                              context: context,
                              desktopWidth: 560,
                              builder: (_) => InstallCuratedAppDialog(
                                template: widget.offlineFallbackTemplate!,
                              ),
                            );
                          },
                          icon: const Icon(Icons.offline_bolt_rounded, size: 16),
                          label: Text(
                            isZh ? '改用内置 Compose 离线安装' : 'Use Offline Compose Fallback',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ] else if (_plan != null) ...[
            Row(
              children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.verified_outlined, size: 15),
                  label: Text(
                    isZh
                        ? 'TrueNAS 官方 (${_plan!.details.summary.train})'
                        : 'TrueNAS Official (${_plan!.details.summary.train})',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                const SizedBox(width: 8),
                if (_plan!.details.summary.latestHumanVersion.isNotEmpty)
                  Text(
                    _plan!.details.summary.latestHumanVersion,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
              ],
            ),
            if (_plan!.details.summary.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _plan!.details.summary.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 14),
            if (_plan!.requiresNativeWebUi) ...[
              Container(
                key: const Key('official_native_webui_redirect_card'),
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.semanticColors.attention.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZh
                          ? '该官方应用包含高级条件配置项，建议直达 TrueNAS 原生安装页完成配置：'
                          : 'This official app requires advanced conditional fields. Complete installation in TrueNAS Native WebUI:',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    for (final reason in _plan!.complexSchemaReasons)
                      Text('• $reason', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 10),
                    if (_plan!.nativeInstallUri != null)
                      FilledButton.icon(
                        key: const Key('official_open_native_install_btn'),
                        onPressed: () => vm.openNativeWebUi(_plan!.nativeInstallUri),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: Text(
                          isZh ? '直达 TrueNAS 原生安装页' : 'Open Native TrueNAS Install Page',
                        ),
                      ),
                  ],
                ),
              ),
            ] else ...[
              if (_validationError != null) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    PoolDeckZhLocalizer.localizeValidationError(
                      _validationError!,
                      isZh: isZh,
                    ),
                    style: TextStyle(
                      color: context.semanticColors.critical,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              ...() {
                final isPro = Provider.of<AppPreferencesViewModel?>(context)
                        ?.isProMode ??
                    false;
                final requiredScalars = _plan!.scalarFields
                    .where((f) => f.required || isPro)
                    .toList(growable: false);
                final advancedScalars = isPro
                    ? const <CatalogScalarField>[]
                    : _plan!.scalarFields
                        .where((f) => !f.required)
                        .toList(growable: false);

                Widget buildScalarField(CatalogScalarField f) {
                  if (f.type == 'boolean') {
                    return SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(f.label),
                      subtitle: _friendlyScalarHelper(f, isZh: isZh) != null
                          ? Text(
                              _friendlyScalarHelper(f, isZh: isZh)!,
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          : null,
                      value: _boolInputs[f.key] ?? false,
                      onChanged: (v) => setState(() => _boolInputs[f.key] = v),
                    );
                  }
                  if (f.isEnum) {
                    return DropdownButtonFormField<String>(
                      initialValue: _enumInputs[f.key],
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: f.label,
                        helperText: _friendlyScalarHelper(f, isZh: isZh),
                        helperMaxLines: 2,
                        border: const OutlineInputBorder(),
                      ),
                      items: f.enumValues
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.value,
                              child: Text(
                                e.description,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _enumInputs[f.key] = v);
                      },
                    );
                  }
                  return TextField(
                    key: Key('official_field_${f.key}'),
                    controller: _scalarCtrls[f.key],
                    obscureText: f.isPrivate,
                    decoration: InputDecoration(
                      labelText: f.required ? '${f.label} *' : f.label,
                      helperText: _friendlyScalarHelper(f, isZh: isZh),
                      helperMaxLines: 2,
                      border: const OutlineInputBorder(),
                      suffixIcon: f.isPrivate
                          ? IconButton(
                              tooltip:
                                  isZh ? '重新生成强密码' : 'Generate strong secret',
                              icon: const Icon(Icons.key_rounded, size: 18),
                              onPressed: () {
                                _scalarCtrls[f.key]?.text =
                                    CatalogSchemaExtractor
                                        .generateStrongSecret();
                              },
                            )
                          : null,
                    ),
                  );
                }

                Widget buildAdditionalMountsSection() {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isZh
                                  ? '附加存储挂载（媒体库 / 资料目录）'
                                  : 'Additional Storage Mounts (Media / Data)',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('official_add_additional_storage_btn'),
                            onPressed: () => _addAdditionalMountRow(datasets),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: Text(isZh ? '添加挂载' : 'Add Mount'),
                          ),
                        ],
                      ),
                      if (_additionalMounts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            isZh
                                ? '如需将电影、照片或下载共享空间挂载进容器（如 /media），点击「添加挂载」即可配置。'
                                : 'Click "Add Mount" to attach Shared Spaces or /mnt/ folders into the container (e.g. /media).',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      for (final row in _additionalMounts) ...[
                        const SizedBox(height: 8),
                        Card(
                          key: Key('official_additional_mount_row_${row.id}'),
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        key: Key(
                                          'official_additional_container_path_${row.id}',
                                        ),
                                        controller: row.mountPathCtrl,
                                        decoration: InputDecoration(
                                          labelText: isZh
                                              ? '容器内挂载路径'
                                              : 'Container Mount Path',
                                          hintText: '/media',
                                          isDense: true,
                                          border: const OutlineInputBorder(),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      tooltip: isZh ? '移除此挂载' : 'Remove mount',
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () =>
                                          _removeAdditionalMountRow(row.id),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                PoolDeckStorageMountPicker(
                                  dropdownKey: row.id == 1
                                      ? const Key(
                                          'official_additional_mount_dropdown',
                                        )
                                      : Key(
                                          'official_additional_mount_dropdown_${row.id}',
                                        ),
                                  label: isZh
                                      ? '宿主机共享空间 / 数据集路径'
                                      : 'Host Space / Dataset Path',
                                  emptyOptionLabel:
                                      isZh ? '暂不挂载' : 'Do not mount',
                                  datasets: datasets,
                                  value: row.hostPath,
                                  readOnlyMount: row.readOnly,
                                  onChanged: (v) =>
                                      setState(() => row.hostPath = v),
                                ),
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: Text(
                                    isZh
                                        ? '只读挂载（不修改目录权限，适合影音/归档资料库）'
                                        : 'Read-only mount (keeps existing ACLs unchanged; ideal for media libraries)',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  value: row.readOnly,
                                  onChanged: (v) => setState(
                                    () => row.readOnly = v ?? false,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                }

                final hasAdvancedBucket = !isPro &&
                    (advancedScalars.isNotEmpty ||
                        _plan!.hasTimezoneQuestion ||
                        (_plan!.supportsAdditionalHostMount &&
                            _additionalMounts.isEmpty));

                return <Widget>[
                  TextField(
                    key: const Key('official_app_name_input'),
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.appWizardNameLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  // Primary bindable storage slots (3-field Simple Mode priority)
                  for (final slot in _plan!.storageSlots.take(2)) ...[
                    const SizedBox(height: 12),
                    PoolDeckStorageMountPicker(
                      dropdownKey: Key('official_storage_${slot.variable}'),
                      label: isPro
                          ? (isZh
                              ? '存储挂载：${slot.label}'
                              : 'Storage: ${slot.label}')
                          : (isZh
                              ? '存放数据的共享空间（${slot.label}）'
                              : 'Shared Space (${slot.label})'),
                      helperText: isPro
                          ? (isZh
                              ? '选择可写空间将自动无损授予 apps (UID 568) 读写权限；受保护复杂 ACL 目录已自动锁定'
                              : 'Writable spaces receive merge-preserving apps (UID 568) access; protected ACL datasets stay locked')
                          : (isZh
                              ? '选择已有共享空间即可安全存放数据；受保护目录已自动锁定防误改'
                              : 'Pick a shared space for app data; protected folders stay locked'),
                      emptyOptionLabel: isPro
                          ? (isZh
                              ? 'TrueNAS 自动管理卷 (ixVolume)'
                              : 'TrueNAS Managed Volume (ixVolume)')
                          : (isZh
                              ? '由系统自动管理数据目录（推荐）'
                              : 'Automatic System Storage (Recommended)'),
                      datasets: datasets,
                      value: _storageHostPaths[slot.variable] ?? '',
                      onChanged: (v) {
                        setState(() => _storageHostPaths[slot.variable] = v);
                      },
                    ),
                  ],
                  if (_plan!.supportsGpuPassthrough) ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        isPro
                            ? (isZh
                                ? '直通核显 / GPU 硬件转码'
                                : 'Passthrough iGPU / GPU Hardware Transcoding')
                            : (isZh
                                ? '开启硬件加速（推荐，影音/相册更流畅）'
                                : 'Enable Hardware Acceleration (Recommended)'),
                      ),
                      value: _enableGpu,
                      onChanged: (v) => setState(() => _enableGpu = v),
                    ),
                  ],
                  if (_plan!.primaryWebPort != null) ...[
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('official_app_port_input'),
                      controller: _portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: isZh ? 'Web 访问端口' : 'WebUI Port',
                        helperText: _plan!.primaryWebPort!.hasPortConflict
                            ? (isZh
                                ? '默认端口 ${_plan!.primaryWebPort!.defaultPort} 已被占用，已自动避让为 ${_plan!.primaryWebPort!.suggestedPort}'
                                : 'Default port ${_plan!.primaryWebPort!.defaultPort} is in use; auto-selected ${_plan!.primaryWebPort!.suggestedPort}')
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                  for (final f in requiredScalars) ...[
                    const SizedBox(height: 12),
                    buildScalarField(f),
                  ],
                  if (_plan!.supportsAdditionalHostMount &&
                      (isPro || _additionalMounts.isNotEmpty)) ...[
                    const SizedBox(height: 14),
                    buildAdditionalMountsSection(),
                  ],
                  if (isPro && _plan!.hasTimezoneQuestion) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _tzCtrl,
                      decoration: InputDecoration(
                        labelText: isZh ? '时区 (TZ)' : 'Timezone (TZ)',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                  if (hasAdvancedBucket) ...[
                    const SizedBox(height: 14),
                    PoolDeckCollapsibleCard(
                      headerKey: const Key('official_advanced_params_card'),
                      embedded: true,
                      initiallyExpanded: false,
                      title: isZh ? '高级参数' : 'Advanced Parameters',
                      summaryText: isZh
                          ? '附加目录挂载、时区及可选配置（默认已自动预设）'
                          : 'Extra mounts, timezone & optional settings (pre-filled)',
                      leadingIcon: Icons.tune_rounded,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final f in advancedScalars) ...[
                            buildScalarField(f),
                            const SizedBox(height: 12),
                          ],
                          if (_plan!.supportsAdditionalHostMount &&
                              _additionalMounts.isEmpty) ...[
                            buildAdditionalMountsSection(),
                            const SizedBox(height: 12),
                          ],
                          if (_plan!.hasTimezoneQuestion)
                            TextField(
                              controller: _tzCtrl,
                              decoration: InputDecoration(
                                labelText: isZh ? '时区 (TZ)' : 'Timezone (TZ)',
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ];
              }(),
            ],
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.dryRunCancel),
        ),
        if (_plan != null && !_plan!.requiresNativeWebUi)
          FilledButton.icon(
            key: const Key('official_app_install_submit_btn'),
            onPressed: vm.isReadOnlySession ? null : _submit,
            icon: const Icon(Icons.download_done_rounded, size: 18),
            label: Text(l10n.appsInstallAction),
          ),
      ],
    );
  }
}
