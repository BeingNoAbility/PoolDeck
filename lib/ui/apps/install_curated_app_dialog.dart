import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/storage/storage_mount_picker.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/apps/app_deployment_wizards.dart';

/// Guided wizard to deploy an audited Custom Docker Compose app (Immich, Jellyfin, FileBrowser).
class InstallCuratedAppDialog extends StatefulWidget {
  const InstallCuratedAppDialog({
    super.key,
    required this.template,
  });

  final CuratedAppTemplate template;

  @override
  State<InstallCuratedAppDialog> createState() =>
      _InstallCuratedAppDialogState();
}

class _InstallCuratedAppDialogState extends State<InstallCuratedAppDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _portCtrl;
  final _zeroTierNetCtrl = TextEditingController();
  String? _selectedMountPath;
  bool _enableHwTranscoding = false;
  bool _submitting = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final vm = context.read<DashboardViewModel>();
    final usedPorts = vm.snapshot?.usedAppPorts ?? const <int>{};
    final suggestedPort = widget.template.defaultPort != null
        ? vm.curatedAppsUseCase
            .suggestAvailablePort(widget.template.defaultPort!, usedPorts)
        : 8085;
    _nameCtrl = TextEditingController(text: widget.template.defaultAppName);
    _portCtrl = TextEditingController(text: suggestedPort.toString());

    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
    final preferred = DatasetWritePolicy.defaultWritableSpace(datasets);
    _selectedMountPath = preferred?.dataset.mountpoint;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _portCtrl.dispose();
    _zeroTierNetCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final usedPorts = vm.snapshot?.usedAppPorts ?? const <int>{};
    final parsedPort = int.tryParse(_portCtrl.text.trim());
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];

    if (widget.template.needsMediaFolder && _selectedMountPath != null) {
      final eval = DatasetWritePolicy.evaluateMountPath(
        path: _selectedMountPath!,
        datasets: datasets,
      );
      if (!eval.isValidMntPath || eval.isProtected) {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _validationError = eval.isProtected
              ? l10n.appWizBlockedAutomaticAclMutationOn
              : l10n.guardrailReasonInvalidMntPath;
        });
        return;
      }
    }

    final req = CuratedAppDeployRequest(
      templateId: widget.template.id,
      appName: _nameCtrl.text,
      dataMountPath: _selectedMountPath,
      hostPort: parsedPort,
      zeroTierNetworkId: _zeroTierNetCtrl.text.trim(),
      enableHardwareTranscoding: _enableHwTranscoding,
      timezone: detectLocalIanaTimezone(),
    );

    final built = vm.curatedAppsUseCase.buildCompose(
      req,
      usedPorts: usedPorts,
    );
    if (!built.isValid) {
      final l10n = AppLocalizations.of(context);
      setState(() {
        _validationError = built.errorMessage != null
            ? l10n.resolveMessage(built.errorMessage!)
            : l10n.localizeValidationError(built.errorReason ?? '');
      });
      return;
    }
    setState(() {
      _validationError = null;
      _submitting = true;
    });

    try {
      final plan = vm.curatedAppsUseCase.buildDeployAppPlan(
        template: widget.template,
        built: built,
        dataMountPath: _selectedMountPath,
        hostPort: parsedPort,
      );

      final ok = await PoolDeckActionRunner.of(context).runJob(
        context,
        plan: plan,
        initiallyExpanded: showTech,
        detachStreamOnBackground: true,
        startJob: () => vm.deployCustomComposeApp(
          appName: built.sanitizedAppName,
          composeYaml: built.composeYaml,
          grantServiceUidMountPath: _selectedMountPath,
          serviceRunAsUid: widget.template.serviceRunAsUid,
          serviceRunAsGid: widget.template.serviceRunAsGid,
          persistSyncthingApiKeyOnSuccess: built.generatedApiKey,
        ),
      );
      if (ok && mounted) {
        final activeHost = EndpointAddress.extractHost(
          vm.snapshot?.endpoint.displayHost ?? '',
        );
        final effectivePort = parsedPort ?? widget.template.defaultPort;
        final portalUrl = (activeHost.isNotEmpty && effectivePort != null)
            ? Uri(scheme: 'http', host: activeHost, port: effectivePort).toString()
            : null;
        if (!mounted) return;
        vm.setRecentInstallSuccess(
          AppInstallSuccessInfo(
            appName: built.sanitizedAppName,
            displayName: widget.template.displayName,
            portalUrl: portalUrl,
            credentials: built.generatedCredentials,
            clientHint: AppLocalizations.of(context).localizeCuratedClientHint(
              widget.template.id.name,
              widget.template.officialClientHint,
            ),
          ),
        );
        await vm.refresh(forceRefresh: true);
        if (mounted) Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
    final canCreateApp =
        SessionAccessPolicy.of(context).canWrite(const ['app.create']);

    return PoolDeckSheetScaffold(
      title: l10n.appWizardTitle(widget.template.displayName),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['app.create'],
      icon: iconForCuratedApp(widget.template.id),
      isBusy: _submitting,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              Text(
                descriptionForCuratedApp(l10n, widget.template.id),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (isPro) ...[
                const SizedBox(height: 6),
                Text(
                  AppLocalizations.of(context).appWizImage((widget.template.pinnedImage).toString()),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: kPoolDeckMonoFontFallback,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (_validationError != null) ...[
                Text(
                  _validationError!,
                  style: TextStyle(
                    color: context.semanticColors.critical,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                key: const Key('app_wizard_name_input'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: l10n.appWizardNameLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (widget.template.needsMediaFolder) ...[
                const SizedBox(height: 14),
                if (DatasetWritePolicy.writableSpaces(datasets).isEmpty &&
                    datasets.isEmpty)
                  Text(
                    l10n.appWizardNoSpacesHint,
                    style: TextStyle(color: context.semanticColors.attention),
                  )
                else
                  PoolDeckStorageMountPicker(
                    label: l10n.appWizardFolderLabel,
                    datasets: datasets,
                    value: _selectedMountPath ?? '',
                    onChanged: (v) => setState(() => _selectedMountPath = v),
                  ),
              ],
              if (widget.template.needsZeroTierNetworkId) ...[
                const SizedBox(height: 14),
                TextField(
                  key: const Key('app_wizard_zt_network_input'),
                  controller: _zeroTierNetCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.appWizardZeroTierNetLabel,
                    hintText: '8056c2e21c000001',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (widget.template.defaultPort != null) ...[
                const SizedBox(height: 14),
                TextField(
                  key: const Key('app_wizard_port_input'),
                  controller: _portCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.appWizardPortLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (widget.template.id == CuratedAppId.jellyfin ||
                  widget.template.id == CuratedAppId.immich) ...[
                const SizedBox(height: 10),
                SwitchListTile(
                  key: const Key('app_wizard_hw_accel_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    widget.template.id == CuratedAppId.immich
                        ? (AppLocalizations.of(context).appWizEnableGpuHardwareAccelerationOpenvino)
                        : l10n.appWizardHwTranscodeToggle,
                  ),
                  value: _enableHwTranscoding,
                  onChanged: (v) => setState(() => _enableHwTranscoding = v),
                ),
              ],
              if (widget.template.officialClientHint.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${l10n.appWizardClientCardTitle}: ${l10n.localizeCuratedClientHint(widget.template.id.name, widget.template.officialClientHint)}',
                    style: Theme.of(context).textTheme.bodySmall,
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
        FilledButton.icon(
          key: const Key('app_deploy_submit_btn'),
          onPressed: (!canCreateApp ||
                  _submitting ||
                  (widget.template.needsMediaFolder && datasets.isEmpty))
              ? null
              : _submit,
          icon: const Icon(Icons.download_done_rounded, size: 18),
          label: Text(l10n.appWizardDeployAction),
        ),
      ],
    );
  }
}

