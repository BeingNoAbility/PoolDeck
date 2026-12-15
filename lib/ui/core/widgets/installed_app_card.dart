part of 'app_deployment_wizards.dart';

/// Interactive status & control card for an installed TrueNAS Docker app.
class InstalledAppCard extends StatelessWidget {
  const InstalledAppCard({
    super.key,
    required this.app,
    this.expanded,
    this.onExpansionChanged,
  });

  final InstalledAppDto app;
  final bool? expanded;
  final ValueChanged<bool>? onExpansionChanged;

  Future<void> _toggle(
    BuildContext context,
    DashboardViewModel vm,
    bool start,
  ) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.curatedAppsUseCase.buildToggleAppPlan(
      app: app,
      start: start,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: start ? vm.startApp(app.name) : vm.stopApp(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
      final current = vm.snapshot?.installedApps
          .where((a) => a.name == app.name)
          .firstOrNull;
      if (current != null && current.isDeploying) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (context.mounted) await vm.refresh();
      }
    }
  }

  Future<void> _delete(BuildContext context, DashboardViewModel vm) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.curatedAppsUseCase.buildDeleteAppPlan(app: app);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.deleteApp(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _redeploy(BuildContext context, DashboardViewModel vm) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.curatedAppsUseCase.buildRedeployAppPlan(app);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.redeployApp(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _upgrade(BuildContext context, DashboardViewModel vm) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final summary = await vm.fetchAppUpgradeSummary(app.name);
    if (!context.mounted) return;
    final basePlan = vm.curatedAppsUseCase.buildUpgradeAppPlan(app);
    final plan = (summary != null && summary.changelog.trim().isNotEmpty)
        ? ExecutionPlan(
            title: basePlan.title,
            summary: basePlan.summary,
            steps: basePlan.steps,
            warnings: [
              ...basePlan.warnings,
              if (summary.upgradeHumanVersion.isNotEmpty)
                'Target version: ${summary.upgradeHumanVersion}',
              summary.changelog.trim(),
            ],
          )
        : basePlan;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.upgradeApp(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _rollback(BuildContext context, DashboardViewModel vm) async {
    final versions = await vm.fetchAppRollbackVersions(app.name);
    if (!context.mounted) return;
    if (versions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).appWizNoRollbackVersionsAvailableFor,
          ),
        ),
      );
      return;
    }
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(AppLocalizations.of(context).appWizSelectRollbackVersion((app.name).toString())),
        children: [
          for (final v in versions)
            SimpleDialogOption(
              key: Key('rollback_version_$v'),
              onPressed: () => Navigator.of(ctx).pop(v),
              child: Text(v),
            ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.catalogSchemaExtractor.buildRollbackPlan(
      appName: app.name,
      targetVersion: chosen,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.rollbackApp(appName: app.name, appVersion: chosen),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _convertToCustom(
    BuildContext context,
    DashboardViewModel vm,
  ) async {
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.catalogSchemaExtractor.buildConvertToCustomPlan(app.name);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.convertAppToCustom(app.name),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _checkOrPullImages(
    BuildContext context,
    DashboardViewModel vm,
  ) async {
    final outdated = await vm.checkOutdatedAppImages(app.name);
    if (!context.mounted) return;
    if (outdated.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).appWizImagesAreAlreadyUpTo((app.name).toString()),
          ),
        ),
      );
      return;
    }
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.catalogSchemaExtractor.buildPullImagesPlan(
      appName: app.name,
      outdatedImages: outdated,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: AppLocalizations.of(context).resolvePlan(plan).title,
        progressStream: vm.pullAppImagesAndRedeploy(app.name, redeploy: true),
      ),
    );
    if (ok == true && context.mounted) {
      await vm.refresh();
    }
  }

  Future<void> _showLogsSheet(
    BuildContext context,
    DashboardViewModel vm,
  ) {
    return ContainerLiveLogsSheet.show(context, appName: app.name);
  }

  Future<void> _editCustomUrl(
    BuildContext context,
    DashboardViewModel vm,
  ) async {
    final l10n = AppLocalizations.of(context);
    final current = vm.customAppUrls[app.name] ?? '';
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _EditCustomAppUrlDialog(
        title: l10n.appCustomUrlDialogTitle(app.name),
        hintText: l10n.appCustomUrlInputHint,
        initialUrl: current,
      ),
    );
    if (updated != null && context.mounted) {
      await vm.saveCustomAppUrl(appName: app.name, url: updated);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.appCustomUrlSavedNotice(app.name))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final readOnly = vm.isReadOnlySession;
    final stateColor = switch (app.state) {
      'RUNNING' => context.semanticColors.healthy,
      'DEPLOYING' || 'STOPPING' => context.semanticColors.attention,
      'CRASHED' => context.semanticColors.critical,
      _ => Theme.of(context).colorScheme.onSurfaceVariant,
    };

    final portalUrl = vm.effectivePortalUrlFor(app);
    final hasCustomUrl = (vm.customAppUrls[app.name] ?? '').isNotEmpty;
    final detectedServices = vm.detectedMatchesForApp(app);
    final stateLabel = AppLocalizations.of(context).localizeAppState(
      app.state,
    );

    final summaryParts = <String>[
      if (app.upgradeAvailable)
        (AppLocalizations.of(context).appWizUpdateReady),
      if (app.usedPorts.isNotEmpty)
        (AppLocalizations.of(context).appWizPort((app.usedPorts.take(2).join(', ')).toString())),
      if (app.version.isNotEmpty) app.version,
      if (app.customApp)
        (AppLocalizations.of(context).appWizCompose)
      else
        (AppLocalizations.of(context).appWizOfficial),
    ];

    return PoolDeckCollapsibleCard(
      headerKey: Key('app_card_header_${app.name}'),
      persistKey: 'app_card_${app.name}',
      initiallyExpanded: false,
      expanded: expanded,
      onExpansionChanged: onExpansionChanged,
      title: app.name,
      summaryText: summaryParts.join(' · '),
      leadingIcon: Icons.apps_rounded,
      accentColor: stateColor,
      headerPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      trailingBadge: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: stateColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          stateLabel,
          key: Key('app_state_${app.name}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: stateColor,
            fontWeight: FontWeight.w700,
            fontSize: 11,
          ),
        ),
      ),
      inlineHeaderActions: [
        if (app.isRunning && portalUrl != null)
          IconButton(
            key: Key('app_open_url_${app.name}'),
            tooltip: l10n.appsOpenWebUiAction,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: BoxConstraints.tightFor(
              width: MediaQuery.sizeOf(context).width < 600 ? 44 : 32,
              height: MediaQuery.sizeOf(context).width < 600 ? 44 : 32,
            ),
            onPressed: () {
              final uri = Uri.tryParse(portalUrl);
              if (uri != null) vm.openNativeWebUi(uri);
            },
            icon: Icon(
              Icons.open_in_new_rounded,
              size: 17,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        if (!(MediaQuery.sizeOf(context).width < 600 && app.isRunning))
          IconButton(
            key: Key('app_toggle_${app.name}'),
            tooltip: app.isRunning ? l10n.appsStopAction : l10n.appsStartAction,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            onPressed: (app.isDeploying || readOnly)
                ? null
                : () => _toggle(context, vm, !app.isRunning),
            icon: Icon(
              app.isRunning
                  ? Icons.stop_circle_outlined
                  : Icons.play_arrow_rounded,
              size: 18,
              color: (app.isDeploying || readOnly)
                  ? Theme.of(context).disabledColor
                  : (app.isRunning
                      ? context.semanticColors.attention
                      : context.semanticColors.healthy),
            ),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (detectedServices.isNotEmpty || app.upgradeAvailable) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (app.upgradeAvailable)
                  Chip(
                    key: Key('app_upgrade_badge_${app.name}'),
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      Icons.system_update_alt_rounded,
                      size: 14,
                      color: context.semanticColors.attention,
                    ),
                    label: Text(
                      l10n.appUpdateAvailableBadge,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: context.semanticColors.attention,
                      ),
                    ),
                  ),
                for (final match in detectedServices.take(5))
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      match.displayLabel,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (MediaQuery.sizeOf(context).width < 600 && app.isRunning)
                OutlinedButton.icon(
                  key: Key('app_toggle_${app.name}'),
                  onPressed: (app.isDeploying || readOnly)
                      ? null
                      : () => _toggle(context, vm, false),
                  icon: Icon(
                    Icons.stop_circle_outlined,
                    size: 16,
                    color: (app.isDeploying || readOnly)
                        ? Theme.of(context).disabledColor
                        : context.semanticColors.attention,
                  ),
                  label: Text(l10n.appsStopAction),
                ),
              OutlinedButton.icon(
                key: Key('app_bind_url_${app.name}'),
                onPressed: () => _editCustomUrl(context, vm),
                icon: Icon(
                  hasCustomUrl ? Icons.link_rounded : Icons.add_link_rounded,
                  size: 16,
                ),
                label: Text(l10n.appBindCustomUrlAction),
              ),
              OutlinedButton.icon(
                key: Key('app_restart_${app.name}'),
                onPressed: (app.isDeploying || readOnly)
                    ? null
                    : () => _redeploy(context, vm),
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: Text(AppLocalizations.of(context).appWizRestart),
              ),
              if (app.upgradeAvailable)
                FilledButton.icon(
                  key: Key('app_upgrade_${app.name}'),
                  onPressed: (app.isDeploying || readOnly)
                      ? null
                      : () => _upgrade(context, vm),
                  icon: const Icon(Icons.system_update_alt_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).appWizUpgrade),
                ),
              TextButton.icon(
                key: Key('app_logs_${app.name}'),
                onPressed: () => _showLogsSheet(context, vm),
                icon: const Icon(Icons.terminal_rounded, size: 16),
                label: Text(AppLocalizations.of(context).appWizLiveLogs),
              ),
              TextButton.icon(
                key: Key('app_edit_${app.name}'),
                onPressed: () => InstalledAppEditSheet.show(context, app: app),
                icon: Icon(
                  app.customApp ? Icons.edit_note_rounded : Icons.tune_rounded,
                  size: 16,
                ),
                label: Text(
                  (readOnly || !app.customApp ? (AppLocalizations.of(context).appWizConfig) : (AppLocalizations.of(context).appWizEditYaml)),
                ),
              ),
              if (!app.customApp) ...[
                TextButton.icon(
                  key: Key('app_rollback_${app.name}'),
                  onPressed: (app.isDeploying || readOnly)
                      ? null
                      : () => _rollback(context, vm),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).appWizRollback),
                ),
                TextButton.icon(
                  key: Key('app_convert_custom_${app.name}'),
                  onPressed: (app.isDeploying || readOnly)
                      ? null
                      : () => _convertToCustom(context, vm),
                  icon: const Icon(Icons.code_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).appWizToCustom),
                ),
              ] else
                TextButton.icon(
                  key: Key('app_pull_images_${app.name}'),
                  onPressed: (app.isDeploying || readOnly)
                      ? null
                      : () => _checkOrPullImages(context, vm),
                  icon: const Icon(Icons.cloud_download_outlined, size: 16),
                  label: Text(AppLocalizations.of(context).appWizCheckImages),
                ),
              TextButton.icon(
                key: Key('app_delete_${app.name}'),
                style: TextButton.styleFrom(
                  foregroundColor: context.semanticColors.critical,
                ),
                onPressed: (app.isDeploying || readOnly)
                    ? null
                    : () => _delete(context, vm),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(l10n.appsRemoveAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditCustomAppUrlDialog extends StatefulWidget {
  const _EditCustomAppUrlDialog({
    required this.title,
    required this.hintText,
    required this.initialUrl,
  });

  final String title;
  final String hintText;
  final String initialUrl;

  @override
  State<_EditCustomAppUrlDialog> createState() =>
      _EditCustomAppUrlDialogState();
}

class _EditCustomAppUrlDialogState extends State<_EditCustomAppUrlDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialUrl);
  String? _schemeError;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final raw = _ctrl.text.trim();
    if (raw.isEmpty) {
      Navigator.of(context).pop('');
      return;
    }
    final hasScheme = raw.contains('://') ||
        RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(raw);
    if (hasScheme &&
        !raw.toLowerCase().startsWith('http://') &&
        !raw.toLowerCase().startsWith('https://')) {
      if (!mounted) return;
      setState(() {
        _schemeError = AppLocalizations.of(context).appWizOnlyHttpAndHttpsUrls;
      });
      return;
    }
    Navigator.of(context).pop(raw);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: TextField(
          key: const Key('custom_app_url_input'),
          controller: _ctrl,
          autofocus: true,
          onChanged: (_) {
            if (_schemeError != null) setState(() => _schemeError = null);
          },
          decoration: InputDecoration(
            hintText: widget.hintText,
            errorText: _schemeError,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('custom_app_url_save_btn'),
          onPressed: _save,
          child: Text(AppLocalizations.of(context).appWizSaveUrl),
        ),
      ],
    );
  }
}

