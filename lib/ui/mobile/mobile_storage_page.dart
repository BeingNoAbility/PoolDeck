import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_swipe_tab_bar.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_swipeable_tabs.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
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

/// Dedicated Mobile Storage tab (`/storage`) giving phone users 1:1 parity with
/// Desktop Storage: Pools & Drive Bays, standalone S.M.A.R.T. self-tests,
/// Import Existing Pool (with Smart Presence auto-banner), [Pro] Datasets &
/// ZVOLs, and 3-2-1 Backup & Sync.
class MobileStoragePage extends StatefulWidget {
  const MobileStoragePage({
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
  State<MobileStoragePage> createState() => _MobileStoragePageState();
}

class _MobileStoragePageState extends State<MobileStoragePage> {
  late String _activeTab;
  late final PageController _pageController;

  String _normalizeTab(String? raw) => switch (raw?.trim().toLowerCase()) {
        'datasets' || 'tree' || 'zvols' => 'datasets',
        'protection' || 'backup' => 'protection',
        _ => 'pools',
      };

  @override
  void initState() {
    super.initState();
    _activeTab = _normalizeTab(widget.initialTab);
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context, listen: false)
            ?.isProMode ??
            false;
    final showDatasets = isPro || _activeTab == 'datasets';
    final tabs = <String>[
      'pools',
      if (showDatasets) 'datasets',
      'protection',
    ];
    final initialIdx = tabs.indexOf(_activeTab);
    _pageController = PageController(
      initialPage: initialIdx >= 0 ? initialIdx : 0,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MobileStoragePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nonceChanged =
        widget.focusNonce != null && widget.focusNonce != oldWidget.focusNonce;
    if ((widget.initialTab != oldWidget.initialTab || nonceChanged) &&
        widget.initialTab != null) {
      _activeTab = _normalizeTab(widget.initialTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final snapshot = vm.snapshot;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }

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
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: PoolDeckSwipeTabBar<String>(
            key: const Key('mobile_storage_tab_selector'),
            pageController: _pageController,
            selectedValue: _activeTab,
            onSelected: (next) => setState(() => _activeTab = next),
            items: [
              PoolDeckSwipeTabItem(
                value: 'pools',
                key: const Key('mobile_storage_tab_pools'),
                label: isPro
                    ? (AppLocalizations.of(context).bayBays)
                    : (AppLocalizations.of(context).mobPools),
              ),
              if (showDatasetsTab)
                PoolDeckSwipeTabItem(
                  value: 'datasets',
                  key: const Key('mobile_storage_tab_datasets'),
                  label: AppLocalizations.of(context).mobDatasets,
                ),
              PoolDeckSwipeTabItem(
                value: 'protection',
                key: const Key('mobile_storage_tab_protection'),
                label: isPro
                    ? (AppLocalizations.of(context).mobProtection)
                    : (AppLocalizations.of(context).mobBackup),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: colors.cardBorder),
        Expanded(
          child: PoolDeckSwipeableTabs<String>(
            pageViewKey: const Key('mobile_storage_swipe_pages'),
            controller: _pageController,
            values: [
              'pools',
              if (showDatasetsTab) 'datasets',
              'protection',
            ],
            activeValue: _activeTab,
            onChanged: (next) => setState(() => _activeTab = next),
            itemBuilder: (context, tab) => switch (tab) {
              'datasets' => const StorageDatasetsAndZvolsView(compact: true),
              'protection' => DataProtectionHubView(
                  focusSection: widget.focusSection,
                  focusTask: widget.focusTask,
                  focusNonce: widget.focusNonce,
                ),
              _ => _buildMobilePoolsTab(
                  context,
                  l10n: l10n,
                  theme: theme,
                  vm: vm,
                  snapshot: snapshot,
                  isPro: isPro,
                  hasSharingPoolVm: hasSharingPoolVm,
                  careAssessment: careAssessment,
                  exportedZpoolDisks: exportedZpoolDisks,
                ),
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMobilePoolsTab(
    BuildContext context, {
    required AppLocalizations l10n,
    required ThemeData theme,
    required DashboardViewModel vm,
    required DashboardSnapshot snapshot,
    required bool isPro,
    required bool hasSharingPoolVm,
    required CarePackAssessment? careAssessment,
    required List<DiskDto> exportedZpoolDisks,
  }) =>
      RefreshIndicator(
        onRefresh: vm.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            if (hasSharingPoolVm && exportedZpoolDisks.isNotEmpty)
              _buildExportedZpoolBanner(context, theme, exportedZpoolDisks.length),
            _buildMobilePoolsHeader(
              context,
              l10n: l10n,
              theme: theme,
              vm: vm,
              snapshot: snapshot,
              hasSharingPoolVm: hasSharingPoolVm,
            ),
            const SizedBox(height: 12),
            if (snapshot.pools.isEmpty)
              PoolDeckHoverCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.dashboardNoPoolsTitle,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.dashboardNoPoolsBody(snapshot.unusedDisks.length),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              )
            else
              for (var i = 0; i < snapshot.pools.length; i++) ...[
                PoolCapacityAndBaysCard(
                  pool: snapshot.pools[i],
                  allDisks: snapshot.physicalDisks,
                  scrubTask: snapshot.scrubTaskForPool(snapshot.pools[i].dto.name),
                  faultyCandidates: vm.faultyDisksForPool(snapshot.pools[i].dto.id),
                  compact: true,
                  isProMode: isPro,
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
                            isPro,
                          )
                      : null,
                  onOpenNativeWebUi: snapshot.pools[i].guardrail.isReadOnly
                      ? () => vm.openNativeWebUi(
                            snapshot.pools[i].guardrail.nativeWebUiUri,
                          )
                      : null,
                ),
                const SizedBox(height: 12),
              ],
            if (snapshot.unusedDisks.isNotEmpty) ...[
              UnusedDriveBaysTray(
                unusedDisks: snapshot.unusedDisks,
                compact: true,
                onCreatePool: SessionAccessPolicy.of(context)
                        .canWrite(const ['pool.create'])
                    ? () => PoolCreationWizardDialog.show(context)
                    : null,
                onWipeDisk: SessionAccessPolicy.of(context)
                        .canWrite(const ['disk.wipe'])
                    ? (disk) => runWipeUnusedDiskFlow(context, vm, disk, isPro)
                    : null,
              ),
              const SizedBox(height: 14),
            ],
            if (isPro) ...[
              const SmartSelfTestsCard(),
              const SizedBox(height: 14),
            ] else if (snapshot.pools.isNotEmpty) ...[
              StorageAutoCareChip(
                isHealthyAndConfigured: careAssessment?.isFullyCovered ?? false,
                summaryText: (careAssessment?.isFullyCovered ?? false)
                    ? l10n.deskStorageAutoCareActiveScrub
                    : l10n.deskStorageAutoCareScheduledDisk(
                        (careAssessment?.pendingCount ?? 1).toString(),
                      ),
                actionLabel: l10n.mobManage,
                onTap: () => RecommendedCarePackSheet.show(context),
              ),
              const SizedBox(height: 14),
            ],
          ],
        ),
      );

  Widget _buildMobilePoolsHeader(
    BuildContext context, {
    required AppLocalizations l10n,
    required ThemeData theme,
    required DashboardViewModel vm,
    required DashboardSnapshot snapshot,
    required bool hasSharingPoolVm,
  }) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l10n.dashboardPoolsTitle,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (hasSharingPoolVm)
                OutlinedButton.icon(
                  key: const Key('mobile_import_pool_btn'),
                  onPressed: SessionAccessPolicy.of(context)
                          .canWrite(const ['pool.import_pool'])
                      ? () => PoolImportWizardSheet.show(context)
                      : null,
                  icon: const Icon(Icons.drive_folder_upload_rounded, size: 16),
                  label: Text(l10n.mobImportPoolAction),
                ),
              if (snapshot.unusedDisks.isNotEmpty)
                FilledButton.icon(
                  key: const Key('mobile_storage_create_pool_btn'),
                  onPressed: SessionAccessPolicy.of(context)
                          .canWrite(const ['pool.create'])
                      ? () => PoolCreationWizardDialog.show(context)
                      : null,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(l10n.poolCreateAction),
                ),
            ],
          ),
        ],
      );

  Widget _buildExportedZpoolBanner(
    BuildContext context,
    ThemeData theme,
    int diskCount,
  ) =>
      Container(
        key: const Key('mobile_exported_zpool_smart_banner'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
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
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                AppLocalizations.of(context).mobDriveSContainAnExisting(
                  diskCount.toString(),
                ),
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              key: const Key('mobile_exported_banner_import_btn'),
              onPressed: SessionAccessPolicy.of(context)
                      .canWrite(const ['pool.import_pool'])
                  ? () => PoolImportWizardSheet.show(context)
                  : null,
              child: Text(AppLocalizations.of(context).mobImport),
            ),
          ],
        ),
      );
}
