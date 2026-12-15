import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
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
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/storage_mount_picker.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

part 'official_catalog_install_actions.dart';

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
  void _rebuild(VoidCallback fn) => setState(fn);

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
    final l10n = AppLocalizations.of(context);
    final lowerLabel = f.label.toLowerCase();
    final lowerVar = f.variable.toLowerCase();
    if (f.isPrivate && f.required) {
      return l10n.catFieldHintPrivatePwd;
    }
    if (!isZh) return null;
    if (lowerLabel.contains('caution') || lowerVar.contains('image')) {
      return l10n.catFieldHintImageVer;
    }
    if (lowerVar.contains('enable_ml') ||
        lowerLabel.contains('machine learning')) {
      return l10n.catFieldHintMl;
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
      title: AppLocalizations.of(context).catInInstallOfficialApp((titleText).toString()),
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
                    AppLocalizations.of(context).catInCouldNotLoadOfficialTruenas,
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
                        label: Text(AppLocalizations.of(context).catInRetry),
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
                            AppLocalizations.of(context).catInUseOfflineComposeFallback,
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
                    AppLocalizations.of(context).appHubTruenasOfficial6b8f((_plan!.details.summary.train).toString()),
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
                      AppLocalizations.of(context).catInThisOfficialAppRequiresAdvanced,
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
                          AppLocalizations.of(context).catInOpenNativeTruenasInstallPage,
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
                    AppLocalizations.of(context).localizeValidationError(
                      _validationError!,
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
                                  AppLocalizations.of(context).catInGenerateStrongSecret,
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
                              AppLocalizations.of(context).catInAdditionalStorageMountsMediaData,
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
                            label: Text(AppLocalizations.of(context).catInAddMount),
                          ),
                        ],
                      ),
                      if (_additionalMounts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            AppLocalizations.of(context).catInClickAddMountToAttach,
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
                                          labelText: AppLocalizations.of(context).catInContainerMountPath,
                                          hintText: '/media',
                                          isDense: true,
                                          border: const OutlineInputBorder(),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      tooltip: AppLocalizations.of(context).catInRemoveMount,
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
                                  label: AppLocalizations.of(context).catInHostSpaceDatasetPath,
                                  emptyOptionLabel:
                                      AppLocalizations.of(context).catInDoNotMount,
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
                                    AppLocalizations.of(context).catInReadOnlyMountKeepsExisting,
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
                          ? (AppLocalizations.of(context).catInStorage((slot.label).toString()))
                          : (AppLocalizations.of(context).catInSharedSpace((slot.label).toString())),
                      helperText: isPro
                          ? (AppLocalizations.of(context).catInWritableSpacesReceiveMergePreserving)
                          : (AppLocalizations.of(context).catInPickASharedSpaceFor),
                      emptyOptionLabel: isPro
                          ? (AppLocalizations.of(context).catInTruenasManagedVolumeIxvolume)
                          : (AppLocalizations.of(context).catInAutomaticSystemStorageRecommended),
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
                            ? (AppLocalizations.of(context).catInPassthroughIgpuGpuHardwareTranscoding)
                            : (AppLocalizations.of(context).catInEnableHardwareAccelerationRecommended),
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
                        labelText: AppLocalizations.of(context).catInWebuiPort,
                        helperText: _plan!.primaryWebPort!.hasPortConflict
                            ? (AppLocalizations.of(context).catInDefaultPortIsInUse((_plan!.primaryWebPort!.defaultPort).toString(), (_plan!.primaryWebPort!.suggestedPort).toString()))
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
                        labelText: AppLocalizations.of(context).catInTimezoneTz,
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
                      title: AppLocalizations.of(context).catInAdvancedParameters,
                      summaryText: AppLocalizations.of(context).catInExtraMountsTimezoneOptionalSettings,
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
                                labelText: AppLocalizations.of(context).catInTimezoneTz,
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
