part of 'app_deployment_wizards.dart';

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
        setState(() {
          _validationError = eval.isProtected
              ? (AppLocalizations.of(context).appWizBlockedAutomaticAclMutationOn)
              : 'Mount path must start with /mnt/ and cannot contain "..".';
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
      setState(() => _validationError = built.errorReason);
      return;
    }
    setState(() => _validationError = null);

    final plan = vm.curatedAppsUseCase.buildDeployAppPlan(
      template: widget.template,
      built: built,
      dataMountPath: _selectedMountPath,
      hostPort: parsedPort,
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.deployCustomComposeApp(
          appName: built.sanitizedAppName,
          composeYaml: built.composeYaml,
          grantServiceUidMountPath: _selectedMountPath,
          serviceRunAsUid: widget.template.serviceRunAsUid,
          serviceRunAsGid: widget.template.serviceRunAsGid,
        ),
      ),
    );
    if (ok == true && mounted) {
      if (built.generatedApiKey != null && built.generatedApiKey!.isNotEmpty) {
        await vm.saveSyncthingApiKey(built.generatedApiKey!);
      }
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
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];

    return PoolDeckSheetScaffold(
      title: l10n.appWizardTitle(widget.template.displayName),
      icon: iconForCuratedApp(widget.template.id),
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
                  AppLocalizations.of(context).localizeValidationError(
                    _validationError!,
                  ),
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
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton.icon(
          key: const Key('app_deploy_submit_btn'),
          onPressed:
              (widget.template.needsMediaFolder && datasets.isEmpty)
                  ? null
                  : _submit,
          icon: const Icon(Icons.download_done_rounded, size: 18),
          label: Text(l10n.appWizardDeployAction),
        ),
      ],
    );
  }
}

