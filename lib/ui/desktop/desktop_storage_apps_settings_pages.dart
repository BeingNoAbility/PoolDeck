part of 'desktop_secondary_pages.dart';

class DesktopStoragePage extends StatefulWidget {
  const DesktopStoragePage({
    super.key,
    this.initialTab,
    this.focusPool,
  });

  final String? initialTab;
  final String? focusPool;

  @override
  State<DesktopStoragePage> createState() => _DesktopStoragePageState();
}

class _DesktopStoragePageState extends State<DesktopStoragePage> {
  late String _activeTab;

  String _normalizeTab(String? raw) => switch (raw?.trim().toLowerCase()) {
        'datasets' || 'tree' || 'zvols' => 'datasets',
        'protection' || 'backup' => 'protection',
        _ => 'pools',
      };

  @override
  void initState() {
    super.initState();
    _activeTab = _normalizeTab(widget.initialTab);
  }

  @override
  void didUpdateWidget(covariant DesktopStoragePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null) {
      _activeTab = _normalizeTab(widget.initialTab);
    }
  }

  void _openCreatePoolSheet(BuildContext context) {
    PoolCreationWizardDialog.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final snapshot = vm.snapshot;
    if (snapshot == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final isPro = prefs.isProMode;
    final hasSharingPoolVm =
        Provider.of<SharingAndPoolViewModel?>(context, listen: false) != null;
    final opsVm = Provider.of<SystemOpsViewModel?>(context);
    final netAutoVm = Provider.of<NetworkAndAutomationViewModel?>(context);
    final careAssessment = (opsVm != null && netAutoVm != null)
        ? const RecommendedCarePackUseCase().assess(
            snapshot: snapshot,
            generalConfig: opsVm.generalConfig,
            ntpServers: opsVm.ntpServers,
            cronJobs: netAutoVm.cronJobs,
            isZh: isZh,
          )
        : null;

    final exportedZpoolDisks =
        snapshot.unusedDisks.where((d) => d.hasExportedZpool).toList();
    final showDatasetsTab = isPro || _activeTab == 'datasets';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(26, 18, 26, 10),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<String>(
                  key: const Key('desktop_storage_tab_selector'),
                  segments: [
                    ButtonSegment(
                      value: 'pools',
                      icon: const Icon(Icons.storage_rounded, size: 16),
                      label: Text(
                        isPro
                            ? l10n.storageTabPools
                            : (AppLocalizations.of(context).deskPoolsBays),
                      ),
                    ),
                    if (showDatasetsTab)
                      ButtonSegment(
                        value: 'datasets',
                        icon: const Icon(Icons.account_tree_outlined, size: 16),
                        label: Text(
                          AppLocalizations.of(context).deskDatasetsZvols,
                        ),
                      ),
                    ButtonSegment(
                      value: 'protection',
                      icon: const Icon(Icons.verified_user_outlined, size: 16),
                      label: Text(
                        isPro
                            ? l10n.storageTabProtection
                            : (AppLocalizations.of(context).deskBackupSync),
                      ),
                    ),
                  ],
                  selected: {_activeTab},
                  onSelectionChanged: (s) =>
                      setState(() => _activeTab = s.first),
                ),
                if (_activeTab == 'pools')
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (hasSharingPoolVm)
                        OutlinedButton.icon(
                          key: const Key('desktop_storage_import_pool_btn'),
                          onPressed: () => PoolImportWizardSheet.show(context),
                          icon: const Icon(
                            Icons.drive_folder_upload_rounded,
                            size: 18,
                          ),
                          label: Text(AppLocalizations.of(context).deskImportPool),
                        ),
                      if (snapshot.unusedDisks.isNotEmpty)
                        FilledButton.icon(
                          key: const Key('desktop_storage_create_pool_btn'),
                          onPressed: vm.isReadOnlySession
                              ? null
                              : () => _openCreatePoolSheet(context),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(l10n.poolCreateAction),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (_activeTab) {
            'datasets' => const StorageDatasetsAndZvolsView(),
            'protection' => const DataProtectionHubView(),
            _ => SingleChildScrollView(
                padding: const EdgeInsets.all(26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasSharingPoolVm && exportedZpoolDisks.isNotEmpty) ...[
                      Container(
                        key: const Key('desktop_exported_zpool_smart_banner'),
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer
                              .withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.drive_folder_upload_rounded,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                AppLocalizations.of(context).deskDriveSCarryAnExisting((exportedZpoolDisks.length).toString()),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.tonalIcon(
                              onPressed: () => PoolImportWizardSheet.show(context),
                              icon: const Icon(Icons.drive_folder_upload_rounded, size: 17),
                              label: Text(AppLocalizations.of(context).deskImportPool),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Text(
                      l10n.dashboardPoolsTitle,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < snapshot.pools.length; i++) ...[
                      PoolCapacityAndBaysCard(
                        pool: snapshot.pools[i],
                        allDisks: snapshot.physicalDisks,
                        scrubTask:
                            snapshot.scrubTaskForPool(snapshot.pools[i].dto.name),
                        faultyCandidates:
                            vm.faultyDisksForPool(snapshot.pools[i].dto.id),
                        isProMode: prefs.isProMode,
                        showGuardrailReasons: true,
                        expandBaysByDefault: widget.focusPool != null
                            ? snapshot.pools[i].dto.name == widget.focusPool
                            : (i == 0 ? null : false),
                        onRunScrub: vm.isReadOnlySession
                            ? null
                            : () => runPoolScrubFlow(
                                  context,
                                  vm,
                                  snapshot.pools[i].dto,
                                  prefs.isProMode,
                                ),
                        onOpenNativeWebUi: snapshot.pools[i].guardrail.isReadOnly
                            ? () => vm.openNativeWebUi(
                                  snapshot.pools[i].guardrail.nativeWebUiUri,
                                )
                            : null,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (snapshot.unusedDisks.isNotEmpty) ...[
                      UnusedDriveBaysTray(
                        unusedDisks: snapshot.unusedDisks,
                        onCreatePool: vm.canCreatePool
                            ? () => _openCreatePoolSheet(context)
                            : null,
                        onWipeDisk: vm.canWipeUnusedDisks
                            ? (disk) => runWipeUnusedDiskFlow(
                                  context,
                                  vm,
                                  disk,
                                  prefs.isProMode,
                                )
                            : null,
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (isPro) ...[
                      const SmartSelfTestsCard(),
                      const SizedBox(height: 16),
                    ] else if (snapshot.pools.isNotEmpty) ...[
                      StorageAutoCareChip(
                        isHealthyAndConfigured:
                            careAssessment?.isFullyCovered ?? false,
                        summaryText: (careAssessment?.isFullyCovered ?? false)
                            ? (AppLocalizations.of(context).deskStorageAutoCareActiveScrub)
                            : (AppLocalizations.of(context).deskStorageAutoCareScheduledDisk((careAssessment?.pendingCount ?? 1).toString())),
                        actionLabel: AppLocalizations.of(context).deskManagebf58,
                        onTap: () => RecommendedCarePackSheet.show(context),
                      ),
                      const SizedBox(height: 16),
                    ],
                    ProModeSignpostBanner(
                      signpostId: 'storage_pro',
                      message:
                          AppLocalizations.of(context).signpostStoragePro,
                    ),
                  ],
                ),
              ),
          },
        ),
      ],
    );
  }
}


class DesktopAppsPage extends StatelessWidget {
  const DesktopAppsPage({
    super.key,
    this.initialTab,
    this.focusApp,
  });

  final String? initialTab;
  final String? focusApp;

  @override
  Widget build(BuildContext context) {
    return AppCenterHub(
      isCompactMobile: false,
      initialTab: initialTab,
      focusApp: focusApp,
    );
  }
}

class DesktopSettingsPage extends StatelessWidget {
  const DesktopSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prefs = context.watch<AppPreferencesViewModel>();
    final dash = context.watch<DashboardViewModel>();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Card(
            child: Column(
              children: [
                ListTile(
                  key: const Key('settings_workspace_mode_tile'),
                  leading: const Icon(Icons.layers_outlined),
                  title: Text(
                    AppLocalizations.of(context).deskWorkspaceMode,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    prefs.isProMode
                        ? (AppLocalizations.of(context).deskProModeAllTruenasAdmin)
                        : (AppLocalizations.of(context).deskSimpleModeCalmPlainLanguage),
                  ),
                  trailing: const WorkspaceModeSwitcher(compact: true),
                ),
                if (prefs.isProMode) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    key: const Key('settings_always_preview_rpc_switch'),
                    secondary: const Icon(Icons.code_rounded),
                    title: Text(
                      AppLocalizations.of(context).deskAlwaysPreviewLowRiskRpc,
                    ),
                    subtitle: Text(
                      AppLocalizations.of(context).deskWhenOffReversibleActionsRun,
                    ),
                    value: prefs.alwaysPreviewLowRiskRpc,
                    onChanged: prefs.setAlwaysPreviewLowRiskRpc,
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_refresh_preset_tile'),
                  leading: const Icon(Icons.autorenew_rounded),
                  title: Text(
                    AppLocalizations.of(context).deskAutoRefreshFrequency,
                  ),
                  subtitle: Text(
                    AppLocalizations.of(context).deskLightPulseRefreshesCpuRam,
                  ),
                  trailing: DropdownButton<DashboardRefreshPreset>(
                    key: const Key('settings_refresh_preset_dropdown'),
                    value: prefs.refreshPreset,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final p in DashboardRefreshPreset.values)
                        DropdownMenuItem(
                          value: p,
                          child: Text(
                            p.shortBadge(AppLocalizations.of(context)),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                    onChanged: (p) {
                      if (p == null) return;
                      prefs.setRefreshPreset(p);
                      dash.setRefreshPreset(p);
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(l10n.settingsLanguage),
                  trailing: SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'system',
                        label: Text(l10n.settingsThemeSystem),
                      ),
                      const ButtonSegment(value: 'en', label: Text('English')),
                      ButtonSegment(
                        value: 'zh',
                        label: Text(
                          AppLocalizations.of(context).langOptionChinese,
                        ),
                      ),
                    ],
                    selected: {prefs.locale?.languageCode ?? 'system'},
                    onSelectionChanged: (s) {
                      final code = s.first;
                      prefs.setLocale(code == 'system' ? null : Locale(code));
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(l10n.settingsAppearance),
                  trailing: SegmentedButton<ThemeMode>(
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text(l10n.settingsThemeSystem),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text(l10n.settingsThemeLight),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text(l10n.settingsThemeDark),
                      ),
                    ],
                    selected: {prefs.themeMode},
                    onSelectionChanged: (s) => prefs.setThemeMode(s.first),
                  ),
                ),
                if (prefs.biometricSupported) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    title: Text(l10n.settingsBiometricLock),
                    value: prefs.biometricLockEnabled,
                    onChanged: prefs.setBiometricLockEnabled,
                  ),
                ],
                if (Platform.isAndroid) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    key: const Key('desktop_flag_secure_switch'),
                    title: Text(
                      AppLocalizations.of(context).deskScreenCaptureProtection,
                    ),
                    subtitle: Text(
                      AppLocalizations.of(context).deskBlockScreenshotsScreenRecordingAnd,
                    ),
                    value: prefs.screenCaptureProtectionEnabled,
                    onChanged: prefs.setScreenCaptureProtectionEnabled,
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  key: const Key('open_servers_tofu_manager_btn'),
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text(
                    prefs.isProMode
                        ? (AppLocalizations.of(context).devOpsSavedServersTrustedTlsCertificates)
                        : (AppLocalizations.of(context).devOpsSavedServersTrustedCertificates),
                  ),
                  subtitle: Text(
                    AppLocalizations.of(context).deskInspectOrClearSavedNas,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openSavedServersAndTofuSheet(
                    context,
                    desktopWidth: 580,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_reset_card_folds_btn'),
                  leading: const Icon(Icons.unfold_less_double_rounded),
                  title: Text(
                    AppLocalizations.of(context).deskResetAllCardFoldStates,
                  ),
                  subtitle: Text(
                    AppLocalizations.of(context).deskClearRememberedExpandCollapseStates,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    prefs.clearCardExpansionStates();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          AppLocalizations.of(context).deskAllCardFoldStatesHave,
                        ),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_reopen_welcome_guide_btn'),
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(
                    AppLocalizations.of(context).deskReopenQuickStartGuide,
                  ),
                  subtitle: Text(
                    AppLocalizations.of(context).deskReviewThe3StepTruenas,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => TrueNasInstallGuideSheet.show(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const PoolDeckLogo(size: 32),
                  title: Text(l10n.settingsAbout),
                  subtitle: Text(l10n.settingsAboutBody),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
