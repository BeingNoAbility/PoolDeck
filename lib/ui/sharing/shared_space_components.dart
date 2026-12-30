import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_status_banners.dart';
import 'package:pooldeck/ui/ops/dataset_edit_and_unlock_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/sharing/smb_share_edit_sheet.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';
import 'package:pooldeck/ui/storage/time_machine_and_replace_wizards.dart';
import 'package:provider/provider.dart';

/// Shared Pro-mode dataset technical metadata chips (`recordsize`,
/// `compression`, optional `acltype`, and encryption/lock state) rendered
/// across Desktop and Mobile Spaces views.
class SpaceTechDetailsChips extends StatelessWidget {
  const SpaceTechDetailsChips({
    super.key,
    required this.dataset,
    this.showAclType = false,
    this.useLocalizedLabels = true,
    this.runSpacing = 6,
  });

  final DatasetDto dataset;
  final bool showAclType;
  final bool useLocalizedLabels;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const monoStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: kPoolDeckMonoFontFallback,
      fontSize: 11,
    );
    return Wrap(
      spacing: 6,
      runSpacing: runSpacing,
      children: [
        if (dataset.recordSize.isNotEmpty)
          Chip(
            visualDensity: VisualDensity.compact,
            label: Text(
              useLocalizedLabels
                  ? l10n.datasetRecordSizeLabel(dataset.recordSize)
                  : 'recordsize: ${dataset.recordSize}',
              style: monoStyle,
            ),
          ),
        if (dataset.compression.isNotEmpty)
          Chip(
            visualDensity: VisualDensity.compact,
            label: Text(
              useLocalizedLabels
                  ? l10n.datasetCompressionLabel(dataset.compression)
                  : 'compression: ${dataset.compression}',
              style: monoStyle,
            ),
          ),
        if (showAclType && dataset.aclType.isNotEmpty)
          Chip(
            visualDensity: VisualDensity.compact,
            label: Text('acltype: ${dataset.aclType}', style: monoStyle),
          ),
        if (dataset.isEncrypted)
          Chip(
            visualDensity: VisualDensity.compact,
            label: Text(
              useLocalizedLabels
                  ? (dataset.locked
                      ? l10n.datasetEncryptedLocked
                      : l10n.stgEncrypted)
                  : (dataset.locked ? 'LOCKED' : 'ENCRYPTED'),
              style: monoStyle,
            ),
          ),
      ],
    );
  }
}

/// Shared multi-SMB-share chip bar opening [SpaceFileBrowserSheet] for any
/// share hosted beneath [space].
class SpaceSmbSubSharesChips extends StatelessWidget {
  const SpaceSmbSubSharesChips({
    super.key,
    required this.space,
    this.desktopWidth,
    this.compact = false,
  });

  final DatasetSpaceSummary space;
  final double? desktopWidth;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: compact ? 6 : 8,
      runSpacing: compact ? 4 : 6,
      children: [
        for (final sub in space.effectiveSmbShares)
          ActionChip(
            visualDensity: VisualDensity.compact,
            avatar: Icon(
              Icons.folder_shared_outlined,
              size: compact ? 14 : 15,
            ),
            label: Text(
              sub.name,
              style: compact ? const TextStyle(fontSize: 11.5) : null,
            ),
            onPressed: !space.dataset.locked && sub.path.startsWith('/mnt/')
                ? () => showPoolDeckActionSheet<void>(
                      context: context,
                      desktopWidth: desktopWidth ?? 540,
                      builder: (_) => SpaceFileBrowserSheet(
                        space: space,
                        initialRootPath: sub.path,
                        titleOverride: sub.name,
                        smbShareNameOverride: sub.name,
                      ),
                    )
                : null,
          ),
      ],
    );
  }
}

/// Shared overflow action menu for Shared Spaces across Desktop and Mobile,
/// preserving exact widget keys, capabilities, and sheet sizing per platform.
class SpaceMoreActionsMenu extends StatelessWidget {
  const SpaceMoreActionsMenu({
    super.key,
    required this.vm,
    required this.space,
    required this.share,
    required this.isSubdirectoryShare,
    required this.hasSharingPoolVm,
    required this.tooltip,
    required this.timeMachineItemKey,
    required this.familyCardItemKey,
    required this.datasetEditItemKey,
    required this.deleteItemKey,
    required this.onOpenFamilyCard,
    required this.onDeleteSpace,
    this.snapshot,
    this.includeOpenNative = false,
    this.requireNonReadOnlyToDelete = false,
    this.desktopDialogWidth,
    this.child,
  });

  final DashboardViewModel vm;
  final DatasetSpaceSummary space;
  final SmbShareDto? share;
  final bool isSubdirectoryShare;
  final bool hasSharingPoolVm;
  final String tooltip;
  final Key timeMachineItemKey;
  final Key familyCardItemKey;
  final Key datasetEditItemKey;
  final Key deleteItemKey;
  final VoidCallback onOpenFamilyCard;
  final VoidCallback onDeleteSpace;
  final DashboardSnapshot? snapshot;
  final bool includeOpenNative;
  final bool requireNonReadOnlyToDelete;
  final double? desktopDialogWidth;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final hasOpsVm =
        Provider.of<SystemOpsViewModel?>(context, listen: false) != null;
    final canDeleteSpace = SessionAccessPolicy.of(context)
        .canWrite(const ['pool.dataset.delete']);
    final canDelete = !isSubdirectoryShare &&
        (!requireNonReadOnlyToDelete || !space.guardrail.isReadOnly) &&
        vm.shareSpaceUseCase.canSafelyDeleteSpace(space);

    return PopupMenuButton<String>(
      tooltip: tooltip,
      onSelected: (action) {
        switch (action) {
          case 'history':
            showPoolDeckActionSheet<void>(
              context: context,
              desktopWidth: desktopDialogWidth ?? 540,
              builder: (_) => TimeMachineDialog(space: space),
            );
          case 'family_card':
            if (share != null) onOpenFamilyCard();
          case 'edit_share':
            if (share != null) {
              showPoolDeckActionSheet<bool>(
                context: context,
                desktopWidth: 540,
                builder: (_) => SmbShareEditSheet(
                  share: share!,
                  isProtectedDataset: space.guardrail.isReadOnly,
                ),
              );
            }
          case 'dataset_props':
            DatasetEditAndUnlockSheet.show(context, dataset: space.dataset);
          case 'open_native':
            if (isSubdirectoryShare && snapshot != null) {
              vm.openNativeWebUi(
                snapshot!.endpoint.nativeWebUiUri.replace(path: '/sharing/smb'),
              );
            } else {
              vm.openNativeWebUi(space.guardrail.nativeWebUiUri);
            }
          case 'delete':
            if (canDeleteSpace) onDeleteSpace();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          key: timeMachineItemKey,
          value: 'history',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.history_rounded, size: 18),
            title: Text(l10n.timeMachineAction),
          ),
        ),
        if (share != null)
          PopupMenuItem<String>(
            key: familyCardItemKey,
            value: 'family_card',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.share_rounded, size: 18),
              title: Text(l10n.familyCardAction),
            ),
          ),
        if (share != null && hasSharingPoolVm)
          PopupMenuItem<String>(
            key: Key('smb_edit_btn_${share!.id}'),
            value: 'edit_share',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.edit_note_rounded, size: 18),
              title: Text(l10n.deskEditShare),
            ),
          ),
        if (hasOpsVm && !isSystemInternalDatasetName(space.dataset.name))
          PopupMenuItem<String>(
            key: datasetEditItemKey,
            value: 'dataset_props',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.tune_rounded, size: 18),
              title: Text(l10n.deskDatasetProperties),
            ),
          ),
        if (includeOpenNative &&
            (isSubdirectoryShare || space.guardrail.isReadOnly))
          PopupMenuItem<String>(
            value: 'open_native',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.open_in_new_rounded, size: 18),
              title: Text(l10n.actionOpenNative),
            ),
          ),
        if (canDelete) ...[
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            key: deleteItemKey,
            value: 'delete',
            enabled: canDeleteSpace,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: canDeleteSpace ? colors.critical : null,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    l10n.deskDeleteSpace,
                    style: TextStyle(
                      color: canDeleteSpace ? colors.critical : null,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      child: child,
    );
  }
}

/// Shared detail cards for subdirectory shares, read-only guardrail spaces,
/// and editable family/SMB permission matrices.
class SpaceSubdirectoryInfoCard extends StatelessWidget {
  const SpaceSubdirectoryInfoCard({
    super.key,
    required this.item,
    required this.space,
    required this.snapshot,
    required this.vm,
  });

  final SharedSpaceViewItem item;
  final DatasetSpaceSummary space;
  final DashboardSnapshot? snapshot;
  final DashboardViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.subdirectory_arrow_right_rounded,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  l10n.deskSubdirectorySmbShare,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              l10n.deskThisSmbShareExportsSubfolder(
                item.browsePath,
                space.dataset.name,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (snapshot != null)
                  OutlinedButton.icon(
                    onPressed: () => vm.openNativeWebUi(
                      snapshot!.endpoint.nativeWebUiUri
                          .replace(path: '/sharing/smb'),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(l10n.deskOpenTruenasSmbSettings),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SpaceGuardrailReadOnlyCard extends StatelessWidget {
  const SpaceGuardrailReadOnlyCard({
    super.key,
    required this.space,
    required this.vm,
  });

  final DatasetSpaceSummary space;
  final DashboardViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.guardrailReadOnlyLabel,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.guardrail,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(l10n.guardrailReadOnlyTooltip),
            const SizedBox(height: 8),
            for (final reason
                in l10n.resolveMessages(space.guardrail.reasonMessages))
              Text('• $reason'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () =>
                  vm.openNativeWebUi(space.guardrail.nativeWebUiUri),
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text(l10n.actionOpenNative),
            ),
          ],
        ),
      ),
    );
  }
}

class SpacePermissionsCard extends StatelessWidget {
  const SpacePermissionsCard({
    super.key,
    required this.vm,
    required this.isProMode,
    required this.familyMembers,
    required this.accessByUid,
    required this.isDirty,
    required this.onSave,
    required this.onChanged,
  });

  final DashboardViewModel vm;
  final bool isProMode;
  final List<NasUserDto> familyMembers;
  final Map<int, FamilyAccessLevel> accessByUid;
  final bool isDirty;
  final VoidCallback onSave;
  final void Function(int uid, FamilyAccessLevel level) onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final writeDecision = policy.evaluateWrite(
      requiredMethods: const ['filesystem.setacl'],
    );
    final canAddMember = policy.canWrite(const ['user.create']);
    final canSave =
        isDirty && familyMembers.isNotEmpty && writeDecision.isAllowed;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isProMode
                        ? l10n.deskUserAccessPermissionsSmbAcl
                        : l10n.familyMembersTitle,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (writeDecision.isLocked)
                  SoftBadgePill(
                    key: const Key('desktop_save_acl_btn'),
                    icon: writeDecision.icon,
                    label: writeDecision.localizedShortBadge(l10n),
                    color: colors.guardrail,
                  )
                else if (canSave)
                  FilledButton.icon(
                    key: const Key('desktop_save_acl_btn'),
                    onPressed: onSave,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(l10n.spaceSavePermissions),
                  )
                else
                  SoftBadgePill(
                    key: const Key('desktop_save_acl_btn'),
                    icon: familyMembers.isEmpty
                        ? Icons.info_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    label: familyMembers.isEmpty
                        ? l10n.spaceSavePermissions
                        : l10n.deskPermissionsSynced,
                    color: familyMembers.isEmpty
                        ? colors.neutralBadge
                        : colors.healthy,
                  ),
              ],
            ),
            if (writeDecision.isLocked) ...[
              const SizedBox(height: 12),
              OpsReadOnlyNoticeBanner(decision: writeDecision),
            ] else
              const SizedBox(height: 14),
            FamilyPermissionMatrixEditor(
              familyMembers: familyMembers,
              accessByUid: accessByUid,
              readOnly: writeDecision.isLocked,
              onChanged: onChanged,
            ),
            if (familyMembers.isEmpty && canAddMember) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('desktop_empty_member_quick_add_btn'),
                onPressed: () => AddFamilyMemberDialog.show(context),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                label: Text(l10n.familyAddMemberAction),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
