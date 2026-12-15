part of 'official_catalog_install_sheet.dart';

extension _OfficialCatalogInstallActions on _OfficialCatalogInstallSheetState {
  Future<void> _loadSchema() async {
    final vm = context.read<DashboardViewModel>();
    _rebuild(() {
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

      _rebuild(() {
        _plan = plan;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      _rebuild(() {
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
      _rebuild(() => _validationError = built.validationError);
      return;
    }
    _rebuild(() => _validationError = null);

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
        title: AppLocalizations.of(context).resolvePlan(execPlan).title,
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
      final host = EndpointAddress.extractHost(
        vm.snapshot?.endpoint.displayHost ?? '',
      );
      final portalUrl = (host.isNotEmpty && parsedPort != null)
          ? Uri(scheme: 'http', host: host, port: parsedPort).toString()
          : null;
      vm.setRecentInstallSuccess(
        AppInstallSuccessInfo(
          appName: built.appName,
          displayName: plan.details.summary.title,
          portalUrl: portalUrl,
          clientHint: AppLocalizations.of(context).catInInstalledViaTheOfficialTruenas,
        ),
      );
      await vm.refresh(forceRefresh: true);
      if (mounted) Navigator.of(context).pop(true);
    }
  }

}
