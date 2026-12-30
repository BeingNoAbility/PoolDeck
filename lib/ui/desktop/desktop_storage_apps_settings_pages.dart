import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/connection/truenas_install_resources.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_about_and_update_tile.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/recommended_care_pack_sheet.dart';
import 'package:pooldeck/ui/protection/data_protection_hub_view.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/storage/pool_lifecycle_sheets.dart';
import 'package:pooldeck/ui/storage/smart_self_tests_card.dart';
import 'package:pooldeck/ui/storage/storage_datasets_and_zvols_view.dart';
import 'package:provider/provider.dart';

class DesktopStoragePage extends StatefulWidget {
  const DesktopStoragePage({
    super.key,
    this.initialTab,
    this.focusPool,
    this.focusSection,
    this.focusTask,
    this.focusNonce,
  });

  final String? initialTab;
  final String? focusPool;
  final String? focusSection;
  final String? focusTask;
  final Object? focusNonce;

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
    final nonceChanged =
        widget.focusNonce != null && widget.focusNonce != oldWidget.focusNonce;
    if ((widget.initialTab != oldWidget.initialTab || nonceChanged) &&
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
            preferChinaRegion:
                Localizations.localeOf(context).languageCode == 'zh',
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
                          onPressed: SessionAccessPolicy.of(context)
                                  .canWrite(const ['pool.import_pool'])
                              ? () => PoolImportWizardSheet.show(context)
                              : null,
                          icon: const Icon(
                            Icons.drive_folder_upload_rounded,
                            size: 18,
                          ),
                          label: Text(AppLocalizations.of(context).deskImportPool),
                        ),
                      if (snapshot.unusedDisks.isNotEmpty)
                        FilledButton.icon(
                          key: const Key('desktop_storage_create_pool_btn'),
                          onPressed: SessionAccessPolicy.of(context)
                                  .canWrite(const ['pool.create'])
                              ? () => _openCreatePoolSheet(context)
                              : null,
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
            'protection' => DataProtectionHubView(
                focusSection: widget.focusSection,
                focusTask: widget.focusTask,
                focusNonce: widget.focusNonce,
              ),
            _ => _buildPoolsTabBody(
                context,
                l10n: l10n,
                vm: vm,
                prefs: prefs,
                snapshot: snapshot,
                theme: theme,
                isPro: isPro,
                hasSharingPoolVm: hasSharingPoolVm,
                careAssessment: careAssessment,
                exportedZpoolDisks: exportedZpoolDisks,
              ),
          },
        ),
      ],
    );
  }

  Widget _buildExportedZpoolBanner(
    BuildContext context,
    ThemeData theme,
    int count,
  ) =>
      Container(
        key: const Key('desktop_exported_zpool_smart_banner'),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.35),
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
                AppLocalizations.of(context)
                    .deskDriveSCarryAnExisting(count.toString()),
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.tonalIcon(
              key: const Key('desktop_exported_banner_import_btn'),
              onPressed: SessionAccessPolicy.of(context)
                      .canWrite(const ['pool.import_pool'])
                  ? () => PoolImportWizardSheet.show(context)
                  : null,
              icon: const Icon(Icons.drive_folder_upload_rounded, size: 17),
              label: Text(AppLocalizations.of(context).deskImportPool),
            ),
          ],
        ),
      );

  Widget _buildPoolsTabBody(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required DashboardSnapshot snapshot,
    required ThemeData theme,
    required bool isPro,
    required bool hasSharingPoolVm,
    required CarePackAssessment? careAssessment,
    required List<DiskDto> exportedZpoolDisks,
  }) =>
      SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasSharingPoolVm && exportedZpoolDisks.isNotEmpty)
              _buildExportedZpoolBanner(context, theme, exportedZpoolDisks.length),
            Text(
              l10n.dashboardPoolsTitle,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < snapshot.pools.length; i++) ...[
              PoolCapacityAndBaysCard(
                pool: snapshot.pools[i],
                allDisks: snapshot.physicalDisks,
                scrubTask: snapshot.scrubTaskForPool(snapshot.pools[i].dto.name),
                faultyCandidates: vm.faultyDisksForPool(snapshot.pools[i].dto.id),
                isProMode: prefs.isProMode,
                showGuardrailReasons: true,
                expandBaysByDefault: widget.focusPool != null
                    ? snapshot.pools[i].dto.name == widget.focusPool
                    : (i == 0 ? null : false),
                onRunScrub: SessionAccessPolicy.of(context)
                        .canWrite(const ['pool.scrub'])
                    ? () => runPoolScrubFlow(
                          context,
                          vm,
                          snapshot.pools[i].dto,
                          prefs.isProMode,
                        )
                    : null,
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
                onCreatePool: SessionAccessPolicy.of(context)
                        .canWrite(const ['pool.create'])
                    ? () => _openCreatePoolSheet(context)
                    : null,
                onWipeDisk: SessionAccessPolicy.of(context)
                        .canWrite(const ['disk.wipe'])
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
                isHealthyAndConfigured: careAssessment?.isFullyCovered ?? false,
                summaryText: (careAssessment?.isFullyCovered ?? false)
                    ? (AppLocalizations.of(context).deskStorageAutoCareActiveScrub)
                    : (AppLocalizations.of(context).deskStorageAutoCareScheduledDisk(
                        (careAssessment?.pendingCount ?? 1).toString(),
                      )),
                actionLabel: AppLocalizations.of(context).deskManageAction,
                onTap: () => RecommendedCarePackSheet.show(context),
              ),
              const SizedBox(height: 16),
            ],
            ProModeSignpostBanner(
              signpostId: 'storage_pro',
              message: AppLocalizations.of(context).signpostStoragePro,
            ),
          ],
        ),
      );
}


class DesktopAppsPage extends StatelessWidget {
  const DesktopAppsPage({
    super.key,
    this.initialTab,
    this.focusApp,
    this.focusNonce,
  });

  final String? initialTab;
  final String? focusApp;
  final Object? focusNonce;

  @override
  Widget build(BuildContext context) {
    return AppCenterHub(
      isCompactMobile: false,
      initialTab: initialTab,
      focusApp: focusApp,
      focusNonce: focusNonce,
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
                ..._buildPreferencesTiles(context, l10n, prefs, dash),
                ..._buildSecurityAndMaintenanceTiles(context, l10n, prefs),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResponsiveSettingRow(
    BuildContext context, {
    Key? key,
    IconData? leadingIcon,
    required String title,
    String? subtitle,
    FontWeight? titleWeight,
    required Widget control,
  }) {
    final theme = Theme.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isStacked = constraints.maxWidth < 520 * textScale;
          final header = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leadingIcon != null) ...[
                Icon(
                  leadingIcon,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: titleWeight,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );

          if (isStacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                header,
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: control,
                  ),
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: header),
              const SizedBox(width: 16),
              control,
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buildPreferencesTiles(
    BuildContext context,
    AppLocalizations l10n,
    AppPreferencesViewModel prefs,
    DashboardViewModel dash,
  ) =>
      [
        _buildResponsiveSettingRow(
          context,
          key: const Key('settings_workspace_mode_tile'),
          leadingIcon: Icons.layers_outlined,
          title: AppLocalizations.of(context).deskWorkspaceMode,
          titleWeight: FontWeight.w700,
          subtitle: prefs.isProMode
              ? (AppLocalizations.of(context).deskProModeAllTruenasAdmin)
              : (AppLocalizations.of(context).deskSimpleModeCalmPlainLanguage),
          control: const WorkspaceModeSwitcher(compact: true),
        ),
        if (prefs.isProMode) ...[
          const Divider(height: 1),
          SwitchListTile(
            key: const Key('settings_always_preview_rpc_switch'),
            secondary: const Icon(Icons.code_rounded),
            title: Text(AppLocalizations.of(context).deskAlwaysPreviewLowRiskRpc),
            subtitle: Text(
              AppLocalizations.of(context).deskWhenOffReversibleActionsRun,
            ),
            value: prefs.alwaysPreviewLowRiskRpc,
            onChanged: prefs.setAlwaysPreviewLowRiskRpc,
          ),
        ],
        const Divider(height: 1),
        _buildResponsiveSettingRow(
          context,
          key: const Key('settings_refresh_preset_tile'),
          leadingIcon: Icons.autorenew_rounded,
          title: AppLocalizations.of(context).deskAutoRefreshFrequency,
          subtitle: AppLocalizations.of(context).deskLightPulseRefreshesCpuRam,
          control: DropdownButton<DashboardRefreshPreset>(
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
        _buildResponsiveSettingRow(
          context,
          title: l10n.settingsLanguage,
          control: SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'system', label: Text(l10n.settingsThemeSystem)),
              const ButtonSegment(value: 'en', label: Text('English')),
              ButtonSegment(
                value: 'zh',
                label: Text(AppLocalizations.of(context).langOptionChinese),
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
        _buildResponsiveSettingRow(
          context,
          title: l10n.settingsAppearance,
          control: SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(value: ThemeMode.system, label: Text(l10n.settingsThemeSystem)),
              ButtonSegment(value: ThemeMode.light, label: Text(l10n.settingsThemeLight)),
              ButtonSegment(value: ThemeMode.dark, label: Text(l10n.settingsThemeDark)),
            ],
            selected: {prefs.themeMode},
            onSelectionChanged: (s) => prefs.setThemeMode(s.first),
          ),
        ),
      ];

  List<Widget> _buildSecurityAndMaintenanceTiles(
    BuildContext context,
    AppLocalizations l10n,
    AppPreferencesViewModel prefs,
  ) =>
      [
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
            title: Text(AppLocalizations.of(context).deskScreenCaptureProtection),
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
          subtitle: Text(AppLocalizations.of(context).deskInspectOrClearSavedNas),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => openSavedServersAndTofuSheet(context, desktopWidth: 580),
        ),
        const Divider(height: 1),
        ListTile(
          key: const Key('settings_reset_card_folds_btn'),
          leading: const Icon(Icons.unfold_less_double_rounded),
          title: Text(AppLocalizations.of(context).deskResetAllCardFoldStates),
          subtitle: Text(
            AppLocalizations.of(context).deskClearRememberedExpandCollapseStates,
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () {
            prefs.clearCardExpansionStates();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppLocalizations.of(context).deskAllCardFoldStatesHave),
              ),
            );
          },
        ),
        const Divider(height: 1),
        ListTile(
          key: const Key('settings_reopen_welcome_guide_btn'),
          leading: const Icon(Icons.menu_book_outlined),
          title: Text(l10n.settingsInstallResourcesTitle),
          subtitle: Text(l10n.settingsInstallResourcesSubtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => TrueNasInstallResourcesSheet.show(context),
        ),
        const Divider(height: 1),
        const PoolDeckPrivacyPolicyTile(),
        const Divider(height: 1),
        const PoolDeckAboutAndUpdateTile(),
      ];
}
