import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/storage/time_machine_and_replace_wizards.dart';
import 'package:pooldeck/ui/ops/dataset_edit_and_unlock_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Unified ZFS Datasets Tree (including encrypted dataset unlock/lock &
/// dataset properties) and ZVOL block devices view, housed natively under
/// Storage (`/storage?tab=datasets`) on both Desktop and Mobile.
class StorageDatasetsAndZvolsView extends StatefulWidget {
  const StorageDatasetsAndZvolsView({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  State<StorageDatasetsAndZvolsView> createState() =>
      _StorageDatasetsAndZvolsViewState();
}

class _StorageDatasetsAndZvolsViewState
    extends State<StorageDatasetsAndZvolsView> {
  final Set<String> _expandedTreeIds = {};
  bool _expandSystemGroup = false;

  void _collectExpandableIds(List<DatasetTreeNode> nodes, Set<String> out) {
    for (final n in nodes) {
      out.add(n.space.dataset.name);
      _collectExpandableIds(n.children, out);
    }
  }

  Widget _buildNodeActions(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space, {
    required String id,
    required bool isLocked,
    required bool isEncrypted,
  }) {
    final l10n = AppLocalizations.of(context);
    final policy = SessionAccessPolicy.of(context);
    final canCrypto = policy.canWrite(
      isLocked ? const ['pool.dataset.unlock'] : const ['pool.dataset.lock'],
    );
    final canEditProps = policy.canWrite(const ['pool.dataset.update']);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        if (isEncrypted)
          FilledButton.tonalIcon(
            key: Key('storage_dataset_crypto_btn_$id'),
            onPressed: !canCrypto
                ? null
                : () => DatasetEditAndUnlockSheet.show(
                      context,
                      dataset: space.dataset,
                      initialFocusUnlock: isLocked,
                    ),
            icon: Icon(isLocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded, size: 16),
            label: Text(isLocked ? l10n.stgUnlockDataset : l10n.stgLockDataset),
          ),
        if (!isLocked && space.dataset.mountpoint.startsWith('/mnt/'))
          OutlinedButton.icon(
            onPressed: () => showPoolDeckActionSheet<void>(
              context: context,
              desktopWidth: 620,
              builder: (_) => SpaceFileBrowserSheet(
                space: space,
                initialRootPath: space.dataset.mountpoint,
                titleOverride: id,
              ),
            ),
            icon: const Icon(Icons.folder_open_rounded, size: 16),
            label: Text(l10n.stgBrowse),
          ),
        OutlinedButton.icon(
          onPressed: () => showPoolDeckActionSheet<void>(
            context: context,
            desktopWidth: 580,
            builder: (_) => TimeMachineDialog(space: space),
          ),
          icon: const Icon(Icons.history_rounded, size: 16),
          label: Text(l10n.stgSnapshots),
        ),
        if (!space.guardrail.isReadOnly)
          OutlinedButton.icon(
            onPressed: !canEditProps
                ? null
                : () => DatasetEditAndUnlockSheet.show(context, dataset: space.dataset),
            icon: const Icon(Icons.tune_rounded, size: 16),
            label: Text(l10n.stgProperties),
          ),
      ],
    );
  }

  Widget _buildTreeNode(
    BuildContext context,
    DashboardViewModel vm,
    DatasetTreeNode node, {
    required bool isPro,
    int depth = 0,
  }) {
    final l10n = AppLocalizations.of(context);
    final space = node.space;
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final id = space.dataset.name;
    final isLocked = space.dataset.locked;
    final isEncrypted = space.dataset.isEncryptionRoot || isLocked;

    final summaryParts = <String>[
      PoolDeckFormatters.formatBytes(space.dataset.usedBytes),
      if (space.dataset.availableBytes > 0)
        l10n.bayFreeAmount(PoolDeckFormatters.formatBytes(space.dataset.availableBytes)),
      if (isEncrypted) isLocked ? l10n.stgEncryptedLocked : l10n.stgEncrypted,
      if (space.smbShares.isNotEmpty) l10n.stgShareS('${space.smbShares.length}'),
      if (node.children.isNotEmpty) l10n.stgChildRen('${node.children.length}'),
    ];

    return Padding(
      padding: EdgeInsets.only(left: depth == 0 ? 0 : (widget.compact ? 12 : 18), bottom: 8),
      child: PoolDeckCollapsibleCard(
        headerKey: Key('storage_dataset_node_$id'),
        embedded: depth > 0,
        leadingIcon: isLocked
            ? Icons.lock_rounded
            : isEncrypted
                ? Icons.enhanced_encryption_outlined
                : space.guardrail.isReadOnly
                    ? Icons.shield_outlined
                    : Icons.account_tree_outlined,
        accentColor: isLocked
            ? colors.attention
            : space.guardrail.isReadOnly
                ? colors.guardrail
                : theme.colorScheme.primary,
        title: depth == 0 ? id : id.split('/').last,
        summaryText: summaryParts.join(' • '),
        trailingBadge: GuardrailBadge(assessment: space.guardrail, hideStandardEditable: !isPro),
        expanded: _expandedTreeIds.contains(id),
        onExpansionChanged: (v) {
          setState(() {
            if (v) {
              _expandedTreeIds.add(id);
            } else {
              _expandedTreeIds.remove(id);
            }
          });
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (space.dataset.mountpoint.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  space.dataset.mountpoint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            _buildNodeActions(
              context,
              vm,
              space,
              id: id,
              isLocked: isLocked,
              isEncrypted: isEncrypted,
            ),
            if (node.children.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final child in node.children)
                _buildTreeNode(context, vm, child, isPro: isPro, depth: depth + 1),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildZvolsSection(BuildContext context, DashboardSnapshot snapshot) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${l10n.storageZvolsTitle} (${snapshot.zvols.length})',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        if (snapshot.zvols.isEmpty)
          PoolDeckHoverCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              l10n.stgNoZvolBlockVolumesPresent,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: snapshot.zvols
                .map(
                  (zvol) => SizedBox(
                    width: widget.compact ? double.infinity : 296,
                    child: PoolDeckHoverCard(
                      key: Key('storage_zvol_${zvol.id}'),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          SquircleIconBadge(
                            icon: Icons.sd_storage_outlined,
                            color: theme.colorScheme.primary,
                            size: 36,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  zvol.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${PoolDeckFormatters.formatBytes(zvol.usedBytes)} • ZVOL',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final isPro = context.watch<AppPreferencesViewModel>().isProMode;
    final snapshot = vm.snapshot;
    if (snapshot == null) return const SizedBox.shrink();

    final datasetTree = snapshot.datasetTree;
    final allExpandable = <String>{};
    _collectExpandableIds(datasetTree.userRoots, allExpandable);
    _collectExpandableIds(datasetTree.systemRoots, allExpandable);
    final anyExpanded = _expandedTreeIds.isNotEmpty || _expandSystemGroup;

    return SingleChildScrollView(
      key: const Key('storage_datasets_and_zvols_view'),
      padding: EdgeInsets.all(widget.compact ? 16 : 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.stgZfsDatasets('${snapshot.datasets.length}'),
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    l10n.stgManageQuotasCompressionEncryptedUnlock,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (allExpandable.isNotEmpty)
                    OutlinedButton.icon(
                      key: const Key('storage_datasets_toggle_expand_btn'),
                      onPressed: () {
                        setState(() {
                          if (anyExpanded) {
                            _expandedTreeIds.clear();
                            _expandSystemGroup = false;
                          } else {
                            _expandedTreeIds.addAll(allExpandable);
                            _expandSystemGroup = true;
                          }
                        });
                      },
                      icon: Icon(
                        anyExpanded ? Icons.unfold_less_rounded : Icons.unfold_more_rounded,
                        size: 16,
                      ),
                      label: Text(anyExpanded ? l10n.vaultCollapseAll : l10n.vaultExpandAll),
                    ),
                  if (snapshot.pools.isNotEmpty)
                    FilledButton.tonalIcon(
                      key: const Key('storage_create_dataset_space_btn'),
                      onPressed: SessionAccessPolicy.of(context).canWrite(
                        const ['pool.dataset.create', 'sharing.smb.create'],
                      )
                          ? () => CreateSpaceWizardDialog.show(context)
                          : null,
                      icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                      label: Text(l10n.stgNewSpaceDataset),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (datasetTree.userRoots.isEmpty)
            PoolDeckHoverCard(
              padding: const EdgeInsets.all(18),
              child: Text(
                l10n.stgNoUserDatasetsFoundOn,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final root in datasetTree.userRoots)
              _buildTreeNode(context, vm, root, isPro: isPro),
          if (datasetTree.systemRoots.isNotEmpty) ...[
            const SizedBox(height: 6),
            PoolDeckCollapsibleCard(
              headerKey: const Key('storage_system_datasets_group'),
              title: l10n.deskSystemInternalDatasets('${datasetTree.systemRoots.length}'),
              summaryText: l10n.stgIxAppsSystemReadOnly,
              leadingIcon: Icons.shield_outlined,
              accentColor: colors.guardrail,
              expanded: _expandSystemGroup,
              onExpansionChanged: (v) => setState(() => _expandSystemGroup = v),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final sys in datasetTree.systemRoots)
                    _buildTreeNode(context, vm, sys, isPro: isPro, depth: 1),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          _buildZvolsSection(context, snapshot),
        ],
      ),
    );
  }
}
