import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/catalog_schema_extractor.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/apps/app_deployment_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/storage/storage_mount_picker.dart';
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
  final Set<String> _revealedPrivateFields = {};
  int _nextMountId = 1;

  CatalogLightFormPlan? _plan;
  bool _enableGpu = false;
  bool _loading = true;
  bool _submitting = false;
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

  bool _isUserFacingLoginPassword(CatalogScalarField f) {
    final hay = '${f.variable} ${f.label} ${f.description}'.toLowerCase();
    return hay.contains('admin') ||
        hay.contains('login') ||
        hay.contains('webui') ||
        hay.contains('user');
  }

  String? _friendlyScalarHelper(CatalogScalarField f) {
    final l10n = AppLocalizations.of(context);
    final lowerLabel = f.label.toLowerCase();
    final lowerVar = f.variable.toLowerCase();
    if (f.isPrivate) {
      if (_isUserFacingLoginPassword(f)) {
        return l10n.catFieldHintAdminPwd;
      }
      if (f.required) {
        return l10n.catFieldHintPrivatePwd;
      }
    }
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
    final vm = context.watch<DashboardViewModel>();
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
    final titleText = _plan?.details.summary.title ??
        widget.initialDisplayTitle ??
        widget.catalogAppName;

    final canInstall =
        SessionAccessPolicy.of(context).canWrite(const ['app.create']);

    return PoolDeckSheetScaffold(
      title: l10n.catInInstallOfficialApp(titleText),
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods: const ['app.create'],
      icon: Icons.verified_rounded,
      isBusy: _submitting,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loadError != null)
            _buildLoadErrorCard(context)
          else if (_plan != null) ...[
            _buildPlanHeader(context, _plan!),
            const SizedBox(height: 14),
            if (_plan!.requiresNativeWebUi)
              _buildNativeWebUiRedirectCard(context, vm, _plan!)
            else
              PoolDeckWriteScope(
                locked: !canInstall,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _buildPlanFormBody(context, l10n, _plan!, datasets),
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
        if (_plan != null && !_plan!.requiresNativeWebUi)
          FilledButton.icon(
            key: const Key('official_app_install_submit_btn'),
            onPressed: (!canInstall || _submitting) ? null : _submit,
            icon: const Icon(Icons.download_done_rounded, size: 18),
            label: Text(l10n.appsInstallAction),
          ),
      ],
    );
  }

  Widget _buildLoadErrorCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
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
            l10n.catInCouldNotLoadOfficialTruenas,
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
                label: Text(l10n.catInRetry),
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
                  label: Text(l10n.catInUseOfflineComposeFallback),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPlanHeader(BuildContext context, CatalogLightFormPlan plan) {
    final l10n = AppLocalizations.of(context);
    final summary = plan.details.summary;
    final usesHostNetwork = summary.risks.any((r) {
      final norm = r.trim().toLowerCase();
      return norm == 'host networking' ||
          norm == 'host_network' ||
          norm.contains('host network');
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.verified_outlined, size: 15),
              label: Text(
                l10n.appHubTruenasOfficialCount(summary.train),
                style: const TextStyle(fontSize: 11),
              ),
            ),
            if (summary.latestHumanVersion.isNotEmpty)
              Text(
                summary.latestHumanVersion,
                style: Theme.of(context).textTheme.labelMedium,
              ),
          ],
        ),
        if (usesHostNetwork) ...[
          const SizedBox(height: 8),
          Container(
            key: const Key('official_host_network_hint'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: context.semanticColors.attentionContainer
                  .withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: context.semanticColors.attention.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.hub_outlined,
                  size: 16,
                  color: context.semanticColors.attention,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.catHostNetworkingPlainHint,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.semanticColors.attention,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (summary.description.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            summary.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _buildNativeWebUiRedirectCard(
    BuildContext context,
    DashboardViewModel vm,
    CatalogLightFormPlan plan,
  ) {
    final l10n = AppLocalizations.of(context);
    return Container(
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
            l10n.catInThisOfficialAppRequiresAdvanced,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          for (final reason in plan.complexSchemaReasons)
            Text('• $reason', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          if (plan.nativeInstallUri != null)
            FilledButton.icon(
              key: const Key('official_open_native_install_btn'),
              onPressed: () => vm.openNativeWebUi(plan.nativeInstallUri),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(l10n.catInOpenNativeTruenasInstallPage),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildPlanFormBody(
    BuildContext context,
    AppLocalizations l10n,
    CatalogLightFormPlan plan,
    List<DatasetSpaceSummary> datasets,
  ) {
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final requiredScalars =
        plan.scalarFields.where((f) => f.required || isPro).toList(growable: false);
    final advancedScalars = isPro
        ? const <CatalogScalarField>[]
        : plan.scalarFields.where((f) => !f.required).toList(growable: false);
    final showAdditionalMountsMain = plan.supportsAdditionalHostMount &&
        (isPro ||
            plan.requiresAdditionalHostMount ||
            _additionalMounts.isNotEmpty);
    final hasAdvancedBucket = !isPro &&
        (advancedScalars.isNotEmpty ||
            plan.hasTimezoneQuestion ||
            (plan.supportsAdditionalHostMount && !showAdditionalMountsMain));

    return [
      if (_validationError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            l10n.localizeValidationError(_validationError!),
            style: TextStyle(
              color: context.semanticColors.critical,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      TextField(
        key: const Key('official_app_name_input'),
        controller: _nameCtrl,
        decoration: InputDecoration(
          labelText: l10n.appWizardNameLabel,
          border: const OutlineInputBorder(),
        ),
      ),
      for (final slot in plan.storageSlots.take(2)) ...[
        const SizedBox(height: 12),
        PoolDeckStorageMountPicker(
          dropdownKey: Key('official_storage_${slot.variable}'),
          label: isPro
              ? l10n.catInStorage(slot.label)
              : l10n.catInSharedSpace(slot.label),
          helperText: isPro
              ? l10n.catInWritableSpacesReceiveMergePreserving
              : l10n.catInPickASharedSpaceFor,
          emptyOptionLabel: isPro
              ? l10n.catInTruenasManagedVolumeIxvolume
              : l10n.catInAutomaticSystemStorageRecommended,
          datasets: datasets,
          value: _storageHostPaths[slot.variable] ?? '',
          onChanged: (v) => setState(() => _storageHostPaths[slot.variable] = v),
        ),
      ],
      if (plan.supportsGpuPassthrough) ...[
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            isPro
                ? l10n.catInPassthroughIgpuGpuHardwareTranscoding
                : l10n.catInEnableHardwareAccelerationRecommended,
          ),
          value: _enableGpu,
          onChanged: (v) => setState(() => _enableGpu = v),
        ),
      ],
      if (plan.primaryWebPort != null) ...[
        const SizedBox(height: 12),
        TextField(
          key: const Key('official_app_port_input'),
          controller: _portCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.catInWebuiPort,
            helperText: plan.primaryWebPort!.hasPortConflict
                ? l10n.catInDefaultPortIsInUse(
                    plan.primaryWebPort!.defaultPort.toString(),
                    plan.primaryWebPort!.suggestedPort.toString(),
                  )
                : null,
            border: const OutlineInputBorder(),
          ),
        ),
      ],
      for (final f in requiredScalars) ...[
        const SizedBox(height: 12),
        _buildScalarField(context, f),
      ],
      if (showAdditionalMountsMain) ...[
        const SizedBox(height: 14),
        _buildAdditionalMountsSection(context, plan, datasets),
      ],
      if (isPro && plan.hasTimezoneQuestion) ...[
        const SizedBox(height: 8),
        TextField(
          controller: _tzCtrl,
          decoration: InputDecoration(
            labelText: l10n.catInTimezoneTz,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      ],
      if (hasAdvancedBucket) ...[
        const SizedBox(height: 14),
        _buildAdvancedParamsCard(context, plan, advancedScalars, datasets),
      ],
    ];
  }

  Widget _buildScalarField(BuildContext context, CatalogScalarField f) {
    final helperText = _friendlyScalarHelper(f);
    if (f.type == 'boolean') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(f.label),
        subtitle: helperText != null
            ? Text(helperText, style: Theme.of(context).textTheme.bodySmall)
            : null,
        value: _boolInputs[f.key] ?? false,
        onChanged: (v) => setState(() => _boolInputs[f.key] = v),
      );
    }
    if (f.isEnum) {
      final validValues = f.enumValues.map((e) => e.value).toList(growable: false);
      final safeEnumValue = validValues.contains(_enumInputs[f.key])
          ? _enumInputs[f.key]
          : validValues.firstOrNull;
      return DropdownButtonFormField<String>(
        initialValue: safeEnumValue,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: f.label,
          helperText: helperText,
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
        ),
        items: f.enumValues
            .map(
              (e) => DropdownMenuItem(
                value: e.value,
                child: Text(e.description, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) setState(() => _enumInputs[f.key] = v);
        },
      );
    }
    final l10n = AppLocalizations.of(context);
    final isRevealed = _revealedPrivateFields.contains(f.key);
    return TextField(
      key: Key('official_field_${f.key}'),
      controller: _scalarCtrls[f.key],
      obscureText: f.isPrivate && !isRevealed,
      decoration: InputDecoration(
        labelText: f.required ? '${f.label} *' : f.label,
        helperText: helperText,
        helperMaxLines: 3,
        border: const OutlineInputBorder(),
        suffixIcon: f.isPrivate
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: Key('official_field_toggle_${f.key}'),
                    tooltip: isRevealed
                        ? l10n.tooltipHidePassword
                        : l10n.tooltipShowPassword,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      isRevealed
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                    ),
                    onPressed: () => setState(() {
                      if (isRevealed) {
                        _revealedPrivateFields.remove(f.key);
                      } else {
                        _revealedPrivateFields.add(f.key);
                      }
                    }),
                  ),
                  IconButton(
                    key: Key('official_field_copy_${f.key}'),
                    tooltip: l10n.appWizCopy,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    onPressed: () {
                      final text = _scalarCtrls[f.key]?.text ?? '';
                      if (text.isNotEmpty) {
                        copyToClipboardWithFeedback(context, text);
                      }
                    },
                  ),
                  IconButton(
                    key: Key('official_field_gen_${f.key}'),
                    tooltip: l10n.catInGenerateStrongSecret,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.key_rounded, size: 18),
                    onPressed: () {
                      setState(() {
                        _scalarCtrls[f.key]?.text =
                            CatalogSchemaExtractor.generateStrongSecret();
                      });
                    },
                  ),
                ],
              )
            : null,
      ),
    );
  }

  Widget _buildAdditionalMountsSection(
    BuildContext context,
    CatalogLightFormPlan plan,
    List<DatasetSpaceSummary> datasets,
  ) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.catInAdditionalStorageMountsMediaData,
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
              label: Text(l10n.catInAddMount),
            ),
          ],
        ),
        if (plan.requiresAdditionalHostMount) ...[
          const SizedBox(height: 6),
          Text(
            l10n.catAdditionalMountRequiredHint,
            key: const Key('official_additional_mount_required_hint'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ] else if (_additionalMounts.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              l10n.catInClickAddMountToAttach,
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
                          key: Key('official_additional_container_path_${row.id}'),
                          controller: row.mountPathCtrl,
                          decoration: InputDecoration(
                            labelText: l10n.catInContainerMountPath,
                            hintText: '/media',
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: l10n.catInRemoveMount,
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        onPressed: () => _removeAdditionalMountRow(row.id),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PoolDeckStorageMountPicker(
                    dropdownKey: row.id == 1
                        ? const Key('official_additional_mount_dropdown')
                        : Key('official_additional_mount_dropdown_${row.id}'),
                    label: l10n.catInHostSpaceDatasetPath,
                    emptyOptionLabel: l10n.catInDoNotMount,
                    datasets: datasets,
                    value: row.hostPath,
                    readOnlyMount: row.readOnly,
                    onChanged: (v) => setState(() => row.hostPath = v),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      l10n.catInReadOnlyMountKeepsExisting,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    value: row.readOnly,
                    onChanged: (v) => setState(() => row.readOnly = v ?? false),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAdvancedParamsCard(
    BuildContext context,
    CatalogLightFormPlan plan,
    List<CatalogScalarField> advancedScalars,
    List<DatasetSpaceSummary> datasets,
  ) {
    final l10n = AppLocalizations.of(context);
    return PoolDeckCollapsibleCard(
      headerKey: const Key('official_advanced_params_card'),
      embedded: true,
      initiallyExpanded: false,
      title: l10n.catInAdvancedParameters,
      summaryText: l10n.catInExtraMountsTimezoneOptionalSettings,
      leadingIcon: Icons.tune_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final f in advancedScalars) ...[
            _buildScalarField(context, f),
            const SizedBox(height: 12),
          ],
          if (plan.supportsAdditionalHostMount &&
              !plan.requiresAdditionalHostMount &&
              _additionalMounts.isEmpty) ...[
            _buildAdditionalMountsSection(context, plan, datasets),
            const SizedBox(height: 12),
          ],
          if (plan.hasTimezoneQuestion)
            TextField(
              controller: _tzCtrl,
              decoration: InputDecoration(
                labelText: l10n.catInTimezoneTz,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
        ],
      ),
    );
  }
}
