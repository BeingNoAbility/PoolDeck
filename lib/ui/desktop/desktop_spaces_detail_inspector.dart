import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/ops/dataset_edit_and_unlock_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/sharing/shared_space_components.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/desktop/desktop_secondary_pages.dart';

extension DesktopSpacesDetailInspectorExtension on DesktopSpacesPageState {
  Widget buildDesktopSpaceInspector({
    required BuildContext context,
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required PoolDeckSemanticColors colors,
    required DashboardSnapshot? snap,
    required SharedSpaceViewItem? selectedItem,
    required DatasetSpaceSummary? selected,
    required SmbShareDto? selectedShare,
    required List<NasUserDto> familyMembers,
    required bool hasSharingPoolVm,
  }) {
    return Expanded(
      child: selectedItem == null || selected == null
          ? Center(
              child: Text(AppLocalizations.of(context).deskNoSharedSpacesYet),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInspectorHeader(
                    context,
                    l10n: l10n,
                    vm: vm,
                    prefs: prefs,
                    colors: colors,
                    selectedItem: selectedItem,
                    selected: selected,
                    selectedShare: selectedShare,
                    hasSharingPoolVm: hasSharingPoolVm,
                  ),
                  const SizedBox(height: 14),
                  _buildInspectorPathSummary(context, selectedItem, selected),
                  const SizedBox(height: 8),
                  Text(
                    selectedItem.isSubdirectoryShare
                        ? (AppLocalizations.of(context).deskParentDatasetUsedAvailable(
                            (PoolDeckFormatters.formatBytes(selected.dataset.usedBytes)).toString(),
                            (PoolDeckFormatters.formatBytes(selected.dataset.availableBytes)).toString(),
                          ))
                        : (AppLocalizations.of(context).deskUsedAvailable(
                            (PoolDeckFormatters.formatBytes(selected.dataset.usedBytes)).toString(),
                            (PoolDeckFormatters.formatBytes(selected.dataset.availableBytes)).toString(),
                          )),
                  ),
                  if (!selectedItem.isSubdirectoryShare &&
                      selected.effectiveSmbShares.length > 1) ...[
                    const SizedBox(height: 12),
                    Text(
                      AppLocalizations.of(context).deskSmbSharesHostedInThis(
                        (selected.effectiveSmbShares.length).toString(),
                      ),
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    SpaceSmbSubSharesChips(space: selected, desktopWidth: 620),
                  ],
                  if (prefs.isProMode) ...[
                    const SizedBox(height: 10),
                    SpaceTechDetailsChips(
                      key: const Key('space_tech_details_chips'),
                      dataset: selected.dataset,
                      showAclType: true,
                      useLocalizedLabels: true,
                    ),
                  ],
                  const SizedBox(height: 22),
                  if (selectedItem.isSubdirectoryShare)
                    SpaceSubdirectoryInfoCard(
                      key: const Key('desktop_subdir_share_info_card'),
                      item: selectedItem,
                      space: selected,
                      snapshot: snap,
                      vm: vm,
                    )
                  else if (selected.guardrail.isReadOnly)
                    SpaceGuardrailReadOnlyCard(space: selected, vm: vm)
                  else
                    SpacePermissionsCard(
                      vm: vm,
                      isProMode: prefs.isProMode,
                      familyMembers: familyMembers,
                      accessByUid: currentAccessFor(selected),
                      isDirty: isAccessDirty(selected),
                      onSave: () => savePermissions(
                        context,
                        vm,
                        selected,
                        prefs.isProMode,
                      ),
                      onChanged: (uid, level) {
                        rebuild(() {
                          currentAccessFor(selected)[uid] = level;
                        });
                      },
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildInspectorHeader(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required PoolDeckSemanticColors colors,
    required SharedSpaceViewItem selectedItem,
    required DatasetSpaceSummary selected,
    required SmbShareDto? selectedShare,
    required bool hasSharingPoolVm,
  }) =>
      LayoutBuilder(
        builder: (ctx, headerConstraints) {
          final stackHeader = headerConstraints.maxWidth < 640;
          final titleBlock = _buildInspectorTitleBlock(
            ctx,
            prefs: prefs,
            colors: colors,
            selectedItem: selectedItem,
            selected: selected,
          );
          final actionsWrap = _buildInspectorActionsWrap(
            context,
            l10n: l10n,
            vm: vm,
            prefs: prefs,
            colors: colors,
            selectedItem: selectedItem,
            selected: selected,
            selectedShare: selectedShare,
            hasSharingPoolVm: hasSharingPoolVm,
          );
          if (stackHeader) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [titleBlock, const SizedBox(height: 10), actionsWrap],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: titleBlock),
              const SizedBox(width: 12),
              Flexible(child: actionsWrap),
            ],
          );
        },
      );

  Widget _buildInspectorTitleBlock(
    BuildContext ctx, {
    required AppPreferencesViewModel prefs,
    required PoolDeckSemanticColors colors,
    required SharedSpaceViewItem selectedItem,
    required DatasetSpaceSummary selected,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                selectedItem.displayName,
                style: Theme.of(ctx)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (selectedItem.isSubdirectoryShare)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colors.neutralBadgeContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.subdirectory_arrow_right_rounded,
                        size: 13,
                        color: colors.neutralBadge,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          AppLocalizations.of(ctx).deskSubfolder(
                            selectedItem.backingDatasetTitle.toString(),
                          ),
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.neutralBadge,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              GuardrailBadge(
                assessment: selected.guardrail,
                hideStandardEditable: !prefs.isProMode,
              ),
            ],
          ),
          if (selectedItem.plainDescription.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              selectedItem.plainDescription,
              key: const Key('space_detail_plain_description'),
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ],
      );

  Widget _buildInspectorActionsWrap(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required AppPreferencesViewModel prefs,
    required PoolDeckSemanticColors colors,
    required SharedSpaceViewItem selectedItem,
    required DatasetSpaceSummary selected,
    required SmbShareDto? selectedShare,
    required bool hasSharingPoolVm,
  }) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (Provider.of<SystemOpsViewModel?>(context, listen: false) != null &&
              !isSystemInternalDatasetName(selected.dataset.name) &&
              selected.dataset.locked &&
              selected.dataset.isEncryptionRoot)
            FilledButton.icon(
              key: Key('dataset_unlock_btn_${selected.dataset.id}'),
              onPressed: SessionAccessPolicy.of(context)
                      .canWrite(const ['pool.dataset.unlock'])
                  ? () => DatasetEditAndUnlockSheet.show(
                        context,
                        dataset: selected.dataset,
                        initialFocusUnlock: true,
                      )
                  : null,
              icon: const Icon(Icons.lock_open_rounded, size: 16),
              label: Text(AppLocalizations.of(context).deskUnlockDataset),
            )
          else if (selectedShare != null && vm.supportsOneClickSmbMount)
            FilledButton.icon(
              key: const Key('desktop_mount_smb_btn'),
              onPressed: () async {
                final ok = await vm.mountSmbShare(
                  selectedShare.name,
                  space: selected,
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? (AppLocalizations.of(context)
                              .deskOpenedShare((selectedShare.name).toString()))
                          : (AppLocalizations.of(context).deskCouldNotLaunchOsSmb),
                    ),
                  ),
                );
                if (!ok) {
                  openFamilyCard(
                    context,
                    vm,
                    selectedShare.name,
                    space: selected,
                  );
                }
              },
              icon: const Icon(Icons.drive_folder_upload_rounded, size: 17),
              label: Text(l10n.mountSmbAction),
            ),
          OutlinedButton.icon(
            key: const Key('space_browse_files_btn'),
            onPressed: (!selected.dataset.locked &&
                    selectedItem.browsePath.startsWith('/mnt/'))
                ? () => showPoolDeckActionSheet<void>(
                      context: context,
                      desktopWidth: 620,
                      builder: (_) => SpaceFileBrowserSheet(
                        space: selected,
                        initialRootPath: selectedItem.browsePath,
                        titleOverride: selectedItem.displayName,
                        smbShareNameOverride: selectedShare?.name,
                      ),
                    )
                : null,
            icon: const Icon(Icons.folder_open_rounded, size: 16),
            label: Text(AppLocalizations.of(context).deskBrowseFiles),
          ),
          SpaceMoreActionsMenu(
            key: const Key('desktop_space_more_menu'),
            vm: vm,
            space: selected,
            share: selectedShare,
            isSubdirectoryShare: selectedItem.isSubdirectoryShare,
            hasSharingPoolVm: hasSharingPoolVm,
            tooltip: l10n.deskMoreActions,
            timeMachineItemKey: const Key('desktop_time_machine_btn'),
            familyCardItemKey: const Key('desktop_family_card_btn'),
            datasetEditItemKey: Key('dataset_edit_btn_${selected.dataset.id}'),
            deleteItemKey: const Key('desktop_delete_space_btn'),
            desktopDialogWidth: 580,
            onOpenFamilyCard: () => openFamilyCard(
              context,
              vm,
              selectedShare!.name,
              space: selected,
            ),
            onDeleteSpace: () =>
                deleteManagedSpace(context, vm, selected, prefs.isProMode),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Icon(
                Icons.more_horiz_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );

  Widget _buildInspectorPathSummary(
    BuildContext context,
    SharedSpaceViewItem selectedItem,
    DatasetSpaceSummary selected,
  ) {
    final monoStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: kPoolDeckMonoFontFallback,
      color: Theme.of(context).colorScheme.onSurface,
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
        children: selectedItem.isSubdirectoryShare
            ? [
                TextSpan(text: AppLocalizations.of(context).deskSharePath),
                TextSpan(text: selectedItem.browsePath, style: monoStyle),
                TextSpan(text: AppLocalizations.of(context).deskParentDataset),
                TextSpan(text: selected.dataset.name, style: monoStyle),
              ]
            : [
                TextSpan(text: AppLocalizations.of(context).deskDataset),
                TextSpan(text: selected.dataset.name, style: monoStyle),
                TextSpan(text: AppLocalizations.of(context).deskMountpoint),
                TextSpan(text: selected.dataset.mountpoint, style: monoStyle),
              ],
      ),
    );
  }
}
