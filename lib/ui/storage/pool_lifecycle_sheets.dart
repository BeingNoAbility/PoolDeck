import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// 1. Import Existing ZFS Pool Wizard (`pool.import_find` + `pool.import_pool`).
class PoolImportWizardSheet extends StatefulWidget {
  const PoolImportWizardSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 540,
      builder: (_) => const PoolImportWizardSheet(),
    );
  }

  @override
  State<PoolImportWizardSheet> createState() => _PoolImportWizardSheetState();
}

class _PoolImportWizardSheetState extends State<PoolImportWizardSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!SessionAccessPolicy.of(context, listen: false)
          .canWrite(const ['pool.import_pool'])) {
        return;
      }
      context.read<SharingAndPoolViewModel>().scanImportablePools();
    });
  }

  Future<void> _importPool(ImportablePoolDto pool) async {
    final vm = context.read<SharingAndPoolViewModel>();
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.importPoolOp(pool: pool),
      execute: (op) => vm.executeOperation(
        op,
        onResult: (_) => vm.removeImportablePool(pool.guid),
      ),
      successMessage:
          AppLocalizations.of(context).stgPoolImportedOnline(pool.name),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SharingAndPoolViewModel>();
    final colors = context.semanticColors;
    final canImport =
        SessionAccessPolicy.of(context).canWrite(const ['pool.import_pool']);

    return PoolDeckSheetScaffold(
      icon: Icons.drive_folder_upload_rounded,
      title: AppLocalizations.of(context).stgImportExistingZfsPool,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['pool.import_pool'],
      subtitle: AppLocalizations.of(context).stgScanAndImportUnmountedZfs,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              Text(
                AppLocalizations.of(context).stgScansAttachedDrivesForExported,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              if (vm.loadingImportablePools)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (vm.importablePools.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    AppLocalizations.of(context).stgNoUnimportedZfsPoolsDetected,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              else
                for (final pool in vm.importablePools)
                  Card(
                    key: Key('importable_pool_card_${pool.name}'),
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      pool.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    SoftBadgePill(
                                      label: pool.status,
                                      color: pool.status == 'ONLINE'
                                          ? colors.healthy
                                          : colors.attention,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'GUID: ${pool.guid}${pool.vdevSummary.isNotEmpty ? " • ${pool.vdevSummary}" : ""}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(fontFamily: 'monospace'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton(
                            key: Key('pool_import_confirm_btn_${pool.name}'),
                            onPressed:
                                !canImport ? null : () => _importPool(pool),
                            child: Text(AppLocalizations.of(context).stgImport),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
      ),
      actions: [
        TextButton.icon(
          onPressed: (vm.loadingImportablePools || !canImport)
              ? null
              : () => vm.scanImportablePools(),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(AppLocalizations.of(context).stgRescan),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).uiClose),
        ),
      ],
    );
  }
}

/// 2. Attach Disk to Vdev (Single Stripe → Mirror / Extend Mirror) (`pool.attach`).
class PoolAttachMirrorSheet extends StatefulWidget {
  const PoolAttachMirrorSheet({
    super.key,
    required this.pool,
    required this.allDisks,
  });

  final PoolDto pool;
  final List<DiskDto> allDisks;

  @override
  State<PoolAttachMirrorSheet> createState() => _PoolAttachMirrorSheetState();
}

class _PoolAttachMirrorSheetState extends State<PoolAttachMirrorSheet> {
  VdevTopologyDto? _selectedVdev;
  DiskDto? _selectedDisk;
  bool _submitting = false;

  List<VdevTopologyDto> get _eligibleVdevs => widget.pool.dataVdevs
      .where(
        (v) =>
            v.guid.isNotEmpty &&
            (v.type == 'STRIPE' || v.type == 'DISK' || v.type == 'MIRROR'),
      )
      .toList();

  int _minMemberBytesForVdev(VdevTopologyDto vdev) {
    final byName = {for (final d in widget.allDisks) d.name: d};
    var minSize = 0;
    for (final name in vdev.diskNames) {
      final sz = byName[name]?.sizeBytes ?? 0;
      if (sz > 0 && (minSize == 0 || sz < minSize)) {
        minSize = sz;
      }
    }
    return minSize;
  }

  @override
  void initState() {
    super.initState();
    final vdevs = _eligibleVdevs;
    if (vdevs.isNotEmpty) {
      _selectedVdev = vdevs.first;
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final vdev = _selectedVdev;
    final disk = _selectedDisk;
    if (vdev == null || disk == null) return;
    final vm = context.read<SharingAndPoolViewModel>();
    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
        context,
        operation: vm.repository.attachDiskToVdevOp(
          pool: widget.pool,
          vdev: vdev,
          newDisk: disk,
        ),
        execute: (op) => vm.executeOperation(op),
        successMessage: AppLocalizations.of(context)
            .stgAttachedToPoolMirror(disk.name, widget.pool.name),
      );
      if (ok && mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final vdevs = _eligibleVdevs;
    final unusedDisks = widget.allDisks
        .where((d) => d.pool == null || d.pool!.isEmpty)
        .toList();
    final minRequired =
        _selectedVdev != null ? _minMemberBytesForVdev(_selectedVdev!) : 0;
    final eligibleDisks = unusedDisks
        .where((d) => minRequired == 0 || d.sizeBytes >= minRequired)
        .toList();
    if (_selectedDisk == null ||
        !eligibleDisks.any((d) => d.name == _selectedDisk!.name)) {
      _selectedDisk = eligibleDisks.isNotEmpty ? eligibleDisks.first : null;
    }

    final attachDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['pool.attach']);

    return AlertDialog(
      title: Text(
        AppLocalizations.of(context).stgAttachMirrorDisk((widget.pool.name).toString()),
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (attachDecision.isLocked)
                OpsReadOnlyNoticeBanner(decision: attachDecision),
              PoolDeckWriteScope(
                locked: attachDecision.isLocked,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
              if (vdevs.isEmpty)
                Text(
                  AppLocalizations.of(context).stgThisPoolUsesRaidzVdevs,
                  style: TextStyle(color: colors.attention, fontSize: 13),
                )
              else ...[
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _selectedVdev?.guid,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).stgTargetDataVdev,
                  ),
                  items: vdevs
                      .map(
                        (v) => DropdownMenuItem(
                          value: v.guid,
                          child: Text(
                            '${v.type} (${v.diskNames.join(", ")})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (guid) {
                    setState(() {
                      _selectedVdev = vdevs.firstWhere((v) => v.guid == guid);
                    });
                  },
                ),
                const SizedBox(height: 12),
                if (eligibleDisks.isEmpty)
                  Text(
                    AppLocalizations.of(context).stgNoUnusedDiskWithCapacity((PoolDeckFormatters.formatBytes(minRequired)).toString()),
                    style: TextStyle(color: colors.critical, fontSize: 13),
                  )
                else
                  DropdownButtonFormField<String>(
                    key: const Key('pool_attach_disk_dropdown'),
                    isExpanded: true,
                    initialValue: _selectedDisk?.name,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).stgUnusedDiskCapacityVerified,
                    ),
                    items: eligibleDisks
                        .map(
                          (d) => DropdownMenuItem(
                            value: d.name,
                            child: Text(
                              '${d.name} • ${PoolDeckFormatters.formatBytes(d.sizeBytes)} (${d.model})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (name) {
                      setState(() {
                        _selectedDisk =
                            eligibleDisks.firstWhere((d) => d.name == name);
                      });
                    },
                  ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.critical.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.critical.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    AppLocalizations.of(context).stgWarningAllExistingDataOn,
                    style: TextStyle(color: colors.critical, fontSize: 12),
                  ),
                ),
              ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('pool_attach_confirm_btn'),
          onPressed: (!_submitting &&
                  attachDecision.isAllowed &&
                  _selectedVdev != null &&
                  _selectedDisk != null)
              ? _submit
              : null,
          child: Text(AppLocalizations.of(context).stgReviewAttach),
        ),
      ],
    );
  }
}

/// 3. Irreversible ZFS Feature Flags Upgrade Dialog (`pool.upgrade`).
class PoolUpgradeDialog extends StatefulWidget {
  const PoolUpgradeDialog({super.key, required this.pool});

  final PoolDto pool;

  @override
  State<PoolUpgradeDialog> createState() => _PoolUpgradeDialogState();
}

class _PoolUpgradeDialogState extends State<PoolUpgradeDialog> {
  bool _ackIrreversible = false;
  bool _submitting = false;

  Future<void> _submit() async {
    if (_submitting) return;
    final vm = context.read<SharingAndPoolViewModel>();
    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
        context,
        operation: vm.repository.upgradePoolOp(pool: widget.pool),
        execute: (op) => vm.executeOperation(
          op,
          onResult: (_) => vm.markPoolUpgraded(widget.pool.id),
        ),
        successMessage: AppLocalizations.of(context)
            .stgZfsFeatureFlagsUpgradedOn(widget.pool.name),
      );
      if (ok && mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final upgradeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['pool.upgrade']);

    return AlertDialog(
      title: Text(
        AppLocalizations.of(context).stgUpgradeZfsFeatureFlags((widget.pool.name).toString()),
      ),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 460.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (upgradeDecision.isLocked)
                OpsReadOnlyNoticeBanner(decision: upgradeDecision),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.critical.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.critical.withValues(alpha: 0.4)),
                ),
                child: Text(
                  AppLocalizations.of(context).stgIrreversibleOneWayUpgradeOnce,
                  style: TextStyle(
                    color: colors.critical,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              PoolDeckWriteScope(
                locked: upgradeDecision.isLocked,
                child: Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    key: const Key('pool_upgrade_ack_checkbox'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      AppLocalizations.of(context).stgIUnderstandThisUpgradeIs,
                      style: const TextStyle(fontSize: 13),
                    ),
                    value: _ackIrreversible,
                    onChanged: (v) =>
                        setState(() => _ackIrreversible = v ?? false),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('pool_upgrade_proceed_btn'),
          onPressed: (!_submitting && upgradeDecision.isAllowed && _ackIrreversible)
              ? _submit
              : null,
          child: Text(AppLocalizations.of(context).stgReviewUpgrade),
        ),
      ],
    );
  }
}

/// 4. Safe Export / Disconnect Pool Dialog (`pool.export`, default `destroy: false`).
class PoolExportDialog extends StatefulWidget {
  const PoolExportDialog({super.key, required this.pool});

  final PoolDto pool;

  @override
  State<PoolExportDialog> createState() => _PoolExportDialogState();
}

class _PoolExportDialogState extends State<PoolExportDialog> {
  bool _cascade = true;
  bool _restartServices = false;
  bool _destroy = false;
  bool _submitting = false;

  Future<void> _submit() async {
    if (_submitting) return;
    final vm = context.read<SharingAndPoolViewModel>();
    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
        context,
        operation: vm.repository.exportPoolOp(
          pool: widget.pool,
          cascade: _cascade,
          restartServices: _restartServices,
          destroy: _destroy,
        ),
        confirmationTextTarget: widget.pool.name,
        execute: (op) => vm.executeOperation(
          op,
          onResult: (_) => vm.removePoolUpgradeCache(widget.pool.id),
        ),
        successMessage: _destroy
            ? AppLocalizations.of(context).stgPoolDestroyed(widget.pool.name)
            : AppLocalizations.of(context)
                .stgPoolExportedSafely(widget.pool.name),
      );
      if (ok && mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final exportDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['pool.export']);

    return AlertDialog(
      title: Text(
        AppLocalizations.of(context).sharePlanExportDisconnectPool((widget.pool.name).toString()),
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (exportDecision.isLocked)
                OpsReadOnlyNoticeBanner(decision: exportDecision),
              PoolDeckWriteScope(
                locked: exportDecision.isLocked,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context).stgDefaultSafeModeDestroyFalse,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(AppLocalizations.of(context).stgDeleteShareConfigsOnThis),
                        value: _cascade,
                        onChanged: (v) => setState(() => _cascade = v),
                      ),
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(AppLocalizations.of(context).stgRestartServicesUsingThisPool),
                        value: _restartServices,
                        onChanged: (v) => setState(() => _restartServices = v),
                      ),
                    ),
                    const Divider(height: 18),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        key: const Key('pool_export_destroy_switch'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          AppLocalizations.of(context).stgDestroyAllDataOnDrives,
                          style: TextStyle(
                            color: colors.critical,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          AppLocalizations.of(context).stgDangerKeepOffUnlessWiping,
                          style: TextStyle(color: colors.critical, fontSize: 11.5),
                        ),
                        value: _destroy,
                        onChanged: (v) => setState(() => _destroy = v),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('pool_export_proceed_btn'),
          style: _destroy
              ? FilledButton.styleFrom(
                  backgroundColor: colors.criticalFill,
                  foregroundColor: colors.onCriticalFill,
                )
              : null,
          onPressed: (_submitting || exportDecision.isLocked)
              ? null
              : _submit,
          child: Text(AppLocalizations.of(context).stgNextConfirmPoolName),
        ),
      ],
    );
  }
}

/// 5. Embedded Collapsible Pool Lifecycle Card (mounted inside `PoolMaintenanceSheet`).
class PoolLifecycleSectionCard extends StatefulWidget {
  const PoolLifecycleSectionCard({
    super.key,
    required this.pool,
    required this.allDisks,
  });

  final PoolDto pool;
  final List<DiskDto> allDisks;

  @override
  State<PoolLifecycleSectionCard> createState() =>
      _PoolLifecycleSectionCardState();
}

class _PoolLifecycleSectionCardState extends State<PoolLifecycleSectionCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = Provider.of<SharingAndPoolViewModel?>(context, listen: false);
      vm?.checkPoolIsUpgraded(widget.pool.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<SharingAndPoolViewModel?>(context);
    if (vm == null) return const SizedBox.shrink();
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final canExpand = policy.canWrite(const ['pool.expand']);
    final canAttach = policy.canWrite(const ['pool.attach']);
    final canUpgrade = policy.canWrite(const ['pool.upgrade']);
    final canExport = policy.canWrite(const ['pool.export']);
    final upgraded = vm.isPoolUpgraded(widget.pool.id);

    return PoolDeckCollapsibleCard(
      key: const Key('pool_maint_lifecycle_card'),
      leadingIcon: Icons.published_with_changes_rounded,
      title: AppLocalizations.of(context).stgPoolLifecycleOperations,
      summaryText: AppLocalizations.of(context).stgExpandAttachMirrorZfsUpgrade,
      trailingBadge: upgraded == false
          ? SoftBadgePill(
              label: AppLocalizations.of(context).stgZfsUpgrade,
              color: colors.attention,
            )
          : null,
      accentColor: upgraded == false
          ? colors.attention
          : Theme.of(context).colorScheme.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (upgraded == false) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: colors.attention.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.attention.withValues(alpha: 0.35)),
              ),
              child: Text(
                AppLocalizations.of(context).stgNewOpenzfsFeatureFlagsAre,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const Key('pool_lifecycle_expand_btn'),
                onPressed: !canExpand
                    ? null
                    : () => PoolDeckActionRunner.of(context)
                            .runOperationAction<void>(
                          context,
                          operation: vm.repository.expandPoolOp(
                            pool: widget.pool,
                          ),
                          execute: (op) => vm.executeOperation(op),
                          successMessage: AppLocalizations.of(context)
                              .stgPoolExpanded(widget.pool.name),
                        ),
                icon: const Icon(Icons.open_in_full_rounded, size: 16),
                label: Text(AppLocalizations.of(context).stgExpandPool),
              ),
              OutlinedButton.icon(
                key: const Key('pool_lifecycle_attach_btn'),
                onPressed: !canAttach
                    ? null
                    : () => showDialog<bool>(
                          context: context,
                          builder: (_) => PoolAttachMirrorSheet(
                            pool: widget.pool,
                            allDisks: widget.allDisks,
                          ),
                        ),
                icon: const Icon(Icons.add_link_rounded, size: 16),
                label: Text(AppLocalizations.of(context).stgAttachMirror),
              ),
              if (upgraded == false)
                OutlinedButton.icon(
                  key: const Key('pool_lifecycle_upgrade_btn'),
                  onPressed: !canUpgrade
                      ? null
                      : () => showDialog<bool>(
                            context: context,
                            builder: (_) => PoolUpgradeDialog(pool: widget.pool),
                          ),
                  icon: const Icon(Icons.system_update_alt_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).stgUpgradeZfs),
                ),
              OutlinedButton.icon(
                key: const Key('pool_lifecycle_export_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.critical,
                ),
                onPressed: !canExport
                    ? null
                    : () async {
                        final exported = await showDialog<bool>(
                          context: context,
                          builder: (_) => PoolExportDialog(pool: widget.pool),
                        );
                        if (exported == true && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                icon: const Icon(Icons.eject_rounded, size: 16),
                label: Text(AppLocalizations.of(context).stgExportPool),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
