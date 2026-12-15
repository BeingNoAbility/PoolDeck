import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/use_cases/recommended_care_pack_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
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
  });

  final String? initialTab;
  final String? focusPool;

  @override
  State<MobileStoragePage> createState() => _MobileStoragePageState();
}

class _MobileStoragePageState extends State<MobileStoragePage> {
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
  void didUpdateWidget(covariant MobileStoragePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null) {
      _activeTab = _normalizeTab(widget.initialTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
            isZh: isZh,
          )
        : null;
    final exportedZpoolDisks =
        snapshot.unusedDisks.where((d) => d.hasExportedZpool).toList();
    final showDatasetsTab = isPro || _activeTab == 'datasets';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<String>(
              key: const Key('mobile_storage_tab_selector'),
              segments: [
                ButtonSegment(
                  value: 'pools',
                  icon: const Icon(Icons.storage_rounded, size: 15),
                  label: Text(
                    isPro
                        ? (isZh ? '池与盘位' : 'Pools')
                        : (isZh ? '硬盘与空间' : 'Pools'),
                    key: const Key('mobile_storage_tab_pools'),
                  ),
                ),
                if (showDatasetsTab)
                  ButtonSegment(
                    value: 'datasets',
                    icon: const Icon(Icons.account_tree_outlined, size: 15),
                    label: Text(
                      isZh ? '数据集' : 'Datasets',
                      key: const Key('mobile_storage_tab_datasets'),
                    ),
                  ),
                ButtonSegment(
                  value: 'protection',
                  icon: const Icon(Icons.verified_user_outlined, size: 15),
                  label: Text(
                    isPro
                        ? (isZh ? '数据保护' : 'Protection')
                        : (isZh ? '备份与同步' : 'Backup'),
                    key: const Key('mobile_storage_tab_protection'),
                  ),
                ),
              ],
              selected: {_activeTab},
              onSelectionChanged: (s) => setState(() => _activeTab = s.first),
            ),
          ),
        ),
        Divider(height: 1, color: colors.cardBorder),
        Expanded(
          child: PoolDeckSwipeableTabs<String>(
            pageViewKey: const Key('mobile_storage_swipe_pages'),
            values: [
              'pools',
              if (showDatasetsTab) 'datasets',
              'protection',
            ],
            activeValue: _activeTab,
            onChanged: (next) => setState(() => _activeTab = next),
            itemBuilder: (context, tab) => switch (tab) {
              'datasets' => const StorageDatasetsAndZvolsView(compact: true),
              'protection' => const DataProtectionHubView(),
              _ => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    // Smart Presence banner when attached drives contain an unimported ZFS pool
                    if (hasSharingPoolVm && exportedZpoolDisks.isNotEmpty) ...[
                      Container(
                        key: const Key('mobile_exported_zpool_smart_banner'),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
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
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isZh
                                    ? '检测到 ${exportedZpoolDisks.length} 块硬盘带有离线 ZFS 存储池，可直接无损导入上线。'
                                    : '${exportedZpoolDisks.length} drive(s) contain an existing exported ZFS pool ready to import.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: () => PoolImportWizardSheet.show(context),
                              child: Text(isZh ? '立即导入' : 'Import'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    // Pool actions header
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.dashboardPoolsTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (hasSharingPoolVm)
                              OutlinedButton.icon(
                                key: const Key('mobile_import_pool_btn'),
                                onPressed: () =>
                                    PoolImportWizardSheet.show(context),
                                icon: const Icon(
                                  Icons.drive_folder_upload_rounded,
                                  size: 16,
                                ),
                                label: Text(isZh ? '导入旧池' : 'Import'),
                              ),
                            if (snapshot.unusedDisks.isNotEmpty)
                              FilledButton.icon(
                                key: const Key('mobile_storage_create_pool_btn'),
                                onPressed: vm.isReadOnlySession
                                    ? null
                                    : () => PoolCreationWizardDialog.show(context),
                                icon: const Icon(Icons.add_rounded, size: 17),
                                label: Text(l10n.poolCreateAction),
                              ),
                          ],
                        ),
                      ],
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
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              l10n.dashboardNoPoolsBody(
                                snapshot.unusedDisks.length,
                              ),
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
                          scrubTask:
                              snapshot.scrubTaskForPool(snapshot.pools[i].dto.name),
                          faultyCandidates:
                              vm.faultyDisksForPool(snapshot.pools[i].dto.id),
                          compact: true,
                          isProMode: isPro,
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
                                    isPro,
                                  ),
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
                        onCreatePool: vm.canCreatePool
                            ? () => PoolCreationWizardDialog.show(context)
                            : null,
                        onWipeDisk: vm.canWipeUnusedDisks
                            ? (disk) => runWipeUnusedDiskFlow(
                                  context,
                                  vm,
                                  disk,
                                  isPro,
                                )
                            : null,
                      ),
                      const SizedBox(height: 14),
                    ],
                    // Standalone Mobile S.M.A.R.T. Scheduled Self-Tests entry!
                    if (isPro) ...[
                      const SmartSelfTestsCard(),
                      const SizedBox(height: 14),
                    ] else if (snapshot.pools.isNotEmpty) ...[
                      StorageAutoCareChip(
                        isHealthyAndConfigured:
                            careAssessment?.isFullyCovered ?? false,
                        summaryText: (careAssessment?.isFullyCovered ?? false)
                            ? (isZh
                                ? '存储自动养护运行中：月度数据校验、固态盘优化与定时硬盘体检均已就绪'
                                : 'Storage Auto-Care active: Scrub, Auto-TRIM & SMART self-tests ready')
                            : (isZh
                                ? '存储自动养护与硬盘定期体检（还有 ${careAssessment?.pendingCount ?? 1} 项推荐开启）'
                                : 'Storage Auto-Care & Scheduled Disk Self-Tests (${careAssessment?.pendingCount ?? 1} pending)'),
                        actionLabel: isZh ? '查看 / 配置' : 'Manage',
                        onTap: () => RecommendedCarePackSheet.show(context),
                      ),
                      const SizedBox(height: 14),
                    ],
                  ],
                ),
              ),
          },
          ),
        ),
      ],
    );
  }
}
