part of 'desktop_secondary_pages.dart';

extension _DesktopSpacesDetailInspector on _DesktopSpacesPageState {
  Widget _buildDesktopSpaceInspector({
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
    return
        Expanded(
          child: selectedItem == null || selected == null
              ? Center(
                  child: Text(
                    AppLocalizations.of(context).deskNoSharedSpacesYet,
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      selectedItem.displayName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    if (selectedItem.isSubdirectoryShare)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.neutralBadgeContainer,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons
                                                  .subdirectory_arrow_right_rounded,
                                              size: 13,
                                              color: colors.neutralBadge,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              AppLocalizations.of(context).deskSubfolder((selectedItem.backingDatasetTitle).toString()),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    color: colors.neutralBadge,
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
                                    key: const Key(
                                      'space_detail_plain_description',
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                          fontWeight: FontWeight.w500,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (Provider.of<SystemOpsViewModel?>(
                                        context,
                                        listen: false,
                                      ) !=
                                      null &&
                                  !isSystemInternalDatasetName(
                                    selected.dataset.name,
                                  ) &&
                                  selected.dataset.locked &&
                                  selected.dataset.isEncryptionRoot)
                                FilledButton.icon(
                                  key: Key(
                                    'dataset_unlock_btn_${selected.dataset.id}',
                                  ),
                                  onPressed: () =>
                                      DatasetEditAndUnlockSheet.show(
                                    context,
                                    dataset: selected.dataset,
                                    initialFocusUnlock: true,
                                  ),
                                  icon: const Icon(
                                    Icons.lock_open_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    AppLocalizations.of(context).deskUnlockDataset,
                                  ),
                                )
                              else if (selectedShare != null &&
                                  vm.supportsOneClickSmbMount)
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
                                              ? (AppLocalizations.of(context).deskOpenedShare((selectedShare.name).toString()))
                                              : (AppLocalizations.of(context).deskCouldNotLaunchOsSmb),
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.drive_folder_upload_rounded,
                                    size: 17,
                                  ),
                                  label: Text(l10n.mountSmbAction),
                                ),
                              OutlinedButton.icon(
                                key: const Key('space_browse_files_btn'),
                                onPressed: (!selected.dataset.locked &&
                                        selectedItem.browsePath
                                            .startsWith('/mnt/'))
                                    ? () => showPoolDeckActionSheet<void>(
                                          context: context,
                                          desktopWidth: 620,
                                          builder: (_) => SpaceFileBrowserSheet(
                                            space: selected,
                                            initialRootPath:
                                                selectedItem.browsePath,
                                            titleOverride:
                                                selectedItem.displayName,
                                            smbShareNameOverride:
                                                selectedShare?.name,
                                          ),
                                        )
                                    : null,
                                icon: const Icon(
                                  Icons.folder_open_rounded,
                                  size: 16,
                                ),
                                label: Text(AppLocalizations.of(context).deskBrowseFiles),
                              ),
                              PopupMenuButton<String>(
                                key: const Key('desktop_space_more_menu'),
                                tooltip: AppLocalizations.of(context).deskMoreActions,
                                onSelected: (action) {
                                  switch (action) {
                                    case 'history':
                                      showPoolDeckActionSheet<void>(
                                        context: context,
                                        desktopWidth: 580,
                                        builder: (_) =>
                                            TimeMachineDialog(space: selected),
                                      );
                                    case 'family_card':
                                      if (selectedShare != null) {
                                        _openFamilyCard(
                                          context,
                                          vm,
                                          selectedShare.name,
                                          space: selected,
                                        );
                                      }
                                    case 'edit_share':
                                      if (selectedShare != null) {
                                        showPoolDeckActionSheet<bool>(
                                          context: context,
                                          desktopWidth: 540,
                                          builder: (_) => SmbShareEditSheet(
                                            share: selectedShare,
                                            isProtectedDataset:
                                                selected.guardrail.isReadOnly,
                                          ),
                                        );
                                      }
                                    case 'dataset_props':
                                      DatasetEditAndUnlockSheet.show(
                                        context,
                                        dataset: selected.dataset,
                                      );
                                    case 'delete':
                                      if (!vm.isReadOnlySession) {
                                        _deleteManagedSpace(
                                          context,
                                          vm,
                                          selected,
                                          prefs.isProMode,
                                        );
                                      }
                                  }
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem<String>(
                                    key: const Key('desktop_time_machine_btn'),
                                    value: 'history',
                                    child: ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(
                                        Icons.history_rounded,
                                        size: 18,
                                      ),
                                      title: Text(
                                        AppLocalizations.of(context).timeMachineAction,
                                      ),
                                    ),
                                  ),
                                  if (selectedShare != null)
                                    PopupMenuItem<String>(
                                      key: const Key('desktop_family_card_btn'),
                                      value: 'family_card',
                                      child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(
                                          Icons.share_rounded,
                                          size: 18,
                                        ),
                                        title: Text(l10n.familyCardAction),
                                      ),
                                    ),
                                  if (selectedShare != null && hasSharingPoolVm)
                                    PopupMenuItem<String>(
                                      key: Key(
                                        'smb_edit_btn_${selectedShare.id}',
                                      ),
                                      value: 'edit_share',
                                      child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(
                                          Icons.edit_note_rounded,
                                          size: 18,
                                        ),
                                        title: Text(
                                          AppLocalizations.of(context).deskEditShare,
                                        ),
                                      ),
                                    ),
                                  if (Provider.of<SystemOpsViewModel?>(
                                            context,
                                            listen: false,
                                          ) !=
                                          null &&
                                      !isSystemInternalDatasetName(
                                        selected.dataset.name,
                                      ))
                                    PopupMenuItem<String>(
                                      key: Key(
                                        'dataset_edit_btn_${selected.dataset.id}',
                                      ),
                                      value: 'dataset_props',
                                      child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(
                                          Icons.tune_rounded,
                                          size: 18,
                                        ),
                                        title: Text(
                                          AppLocalizations.of(context).deskDatasetProperties,
                                        ),
                                      ),
                                    ),
                                  if (!selectedItem.isSubdirectoryShare &&
                                      vm.shareSpaceUseCase
                                          .canSafelyDeleteSpace(selected)) ...[
                                    const PopupMenuDivider(),
                                    PopupMenuItem<String>(
                                      key: const Key(
                                        'desktop_delete_space_btn',
                                      ),
                                      value: 'delete',
                                      enabled: !vm.isReadOnlySession,
                                      child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: colors.critical,
                                        ),
                                        title: Text(
                                          AppLocalizations.of(context).deskDeleteSpace,
                                          style: TextStyle(
                                            color: colors.critical,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                                child: Container(
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: colors.cardBorder,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.more_horiz_rounded,
                                    size: 18,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text.rich(
                        TextSpan(
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                          children: selectedItem.isSubdirectoryShare
                              ? [
                                  TextSpan(
                                    text: AppLocalizations.of(context).deskSharePath,
                                  ),
                                  TextSpan(
                                    text: selectedItem.browsePath,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontFamilyFallback:
                                          kPoolDeckMonoFontFallback,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  TextSpan(
                                    text: AppLocalizations.of(context).deskParentDataset,
                                  ),
                                  TextSpan(
                                    text: selected.dataset.name,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontFamilyFallback:
                                          kPoolDeckMonoFontFallback,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ]
                              : [
                                  TextSpan(
                                    text: AppLocalizations.of(context).deskDataset,
                                  ),
                                  TextSpan(
                                    text: selected.dataset.name,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontFamilyFallback:
                                          kPoolDeckMonoFontFallback,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  TextSpan(
                                    text: AppLocalizations.of(context).deskMountpoint,
                                  ),
                                  TextSpan(
                                    text: selected.dataset.mountpoint,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontFamilyFallback:
                                          kPoolDeckMonoFontFallback,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        selectedItem.isSubdirectoryShare
                            ? (AppLocalizations.of(context).deskParentDatasetUsedAvailable((PoolDeckFormatters.formatBytes(selected.dataset.usedBytes)).toString(), (PoolDeckFormatters.formatBytes(selected.dataset.availableBytes)).toString()))
                            : (AppLocalizations.of(context).deskUsedAvailable((PoolDeckFormatters.formatBytes(selected.dataset.usedBytes)).toString(), (PoolDeckFormatters.formatBytes(selected.dataset.availableBytes)).toString())),
                      ),
                      if (!selectedItem.isSubdirectoryShare &&
                          selected.effectiveSmbShares.length > 1) ...[
                        const SizedBox(height: 12),
                        Text(
                          AppLocalizations.of(context).deskSmbSharesHostedInThis((selected.effectiveSmbShares.length).toString()),
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final sub in selected.effectiveSmbShares)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(
                                  Icons.folder_shared_outlined,
                                  size: 15,
                                ),
                                label: Text(sub.name),
                                onPressed: !selected.dataset.locked &&
                                        sub.path.startsWith('/mnt/')
                                    ? () => showPoolDeckActionSheet<void>(
                                          context: context,
                                          desktopWidth: 620,
                                          builder: (_) => SpaceFileBrowserSheet(
                                            space: selected,
                                            initialRootPath: sub.path,
                                            titleOverride: sub.name,
                                            smbShareNameOverride: sub.name,
                                          ),
                                        )
                                    : null,
                              ),
                          ],
                        ),
                      ],
                      if (prefs.isProMode) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          key: const Key('space_tech_details_chips'),
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (selected.dataset.recordSize.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'recordsize: ${selected.dataset.recordSize}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (selected.dataset.compression.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'compression: ${selected.dataset.compression}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (selected.dataset.aclType.isNotEmpty)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'acltype: ${selected.dataset.aclType}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (selected.dataset.isEncrypted)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  selected.dataset.locked
                                      ? 'ENCRYPTED (LOCKED)'
                                      : 'ENCRYPTED',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback:
                                        kPoolDeckMonoFontFallback,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 22),

                      if (selectedItem.isSubdirectoryShare)
                        Card(
                          key: const Key('desktop_subdir_share_info_card'),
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
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      AppLocalizations.of(context).deskSubdirectorySmbShare,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  AppLocalizations.of(context).deskThisSmbShareExportsSubfolder((selectedItem.browsePath).toString(), (selected.dataset.name).toString()),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    if (snap != null)
                                      OutlinedButton.icon(
                                        onPressed: () => vm.openNativeWebUi(
                                          snap.endpoint.nativeWebUiUri
                                              .replace(path: '/sharing/smb'),
                                        ),
                                        icon: const Icon(
                                          Icons.open_in_new_rounded,
                                          size: 16,
                                        ),
                                        label: Text(
                                          AppLocalizations.of(context).deskOpenTruenasSmbSettings,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (selected.guardrail.isReadOnly)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.guardrailReadOnlyLabel,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        color: colors.guardrail,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 6),
                                Text(l10n.guardrailReadOnlyTooltip),
                                const SizedBox(height: 8),
                                for (final reason in AppLocalizations.of(context)
                                    .resolveMessages(
                                      selected.guardrail.reasonMessages,
                                    ))
                                  Text('• $reason'),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () => vm.openNativeWebUi(
                                    selected.guardrail.nativeWebUiUri,
                                  ),
                                  icon: const Icon(Icons.open_in_new_rounded),
                                  label: Text(l10n.actionOpenNative),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        prefs.isProMode
                                            ? (AppLocalizations.of(context).deskUserAccessPermissionsSmbAcl)
                                            : l10n.familyMembersTitle,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    Builder(
                                      builder: (_) {
                                        final isDirty =
                                            _isAccessDirty(selected);
                                        final canSave = isDirty &&
                                            familyMembers.isNotEmpty &&
                                            !vm.isReadOnlySession;
                                        if (canSave) {
                                          return FilledButton.icon(
                                            key: const Key(
                                              'desktop_save_acl_btn',
                                            ),
                                            onPressed: () => _savePermissions(
                                              context,
                                              vm,
                                              selected,
                                              prefs.isProMode,
                                            ),
                                            icon: const Icon(
                                              Icons.save_outlined,
                                              size: 18,
                                            ),
                                            label: Text(
                                              l10n.spaceSavePermissions,
                                            ),
                                          );
                                        }
                                        return SoftBadgePill(
                                          key: const Key(
                                            'desktop_save_acl_btn',
                                          ),
                                          icon: familyMembers.isEmpty
                                              ? Icons.info_outline_rounded
                                              : Icons
                                                  .check_circle_outline_rounded,
                                          label: familyMembers.isEmpty
                                              ? l10n.spaceSavePermissions
                                              : (AppLocalizations.of(context).deskPermissionsSynced),
                                          color: familyMembers.isEmpty
                                              ? colors.neutralBadge
                                              : colors.healthy,
                                        );
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                FamilyPermissionMatrixEditor(
                                  familyMembers: familyMembers,
                                  accessByUid: _currentAccessFor(selected),
                                  onChanged: (uid, level) {
                                    _rebuild(() {
                                      _currentAccessFor(selected)[uid] = level;
                                    });
                                  },
                                ),
                                if (familyMembers.isEmpty &&
                                    vm.canManageFamilyMembers) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    key: const Key(
                                      'desktop_empty_member_quick_add_btn',
                                    ),
                                    onPressed: () =>
                                        AddFamilyMemberDialog.show(context),
                                    icon: const Icon(
                                      Icons.person_add_alt_1_rounded,
                                      size: 16,
                                    ),
                                    label: Text(l10n.familyAddMemberAction),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        );
  }
}
