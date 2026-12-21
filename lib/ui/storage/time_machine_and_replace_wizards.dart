import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

export 'time_machine_dialog.dart';


/// Prominent in-card alert banner for degraded pools with a faulty/missing drive.
/// Displays the drive's model & serial last-6 and launches the 4-Step Replacement
/// Wizard (or opens Native WebUI when the pool is under Read-Only Protection).
class FaultyDriveAlertStrip extends StatelessWidget {
  const FaultyDriveAlertStrip({
    super.key,
    required this.candidate,
  });

  final FaultyDiskCandidate candidate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final canReplace =
        SessionAccessPolicy.of(context).canWrite(const ['pool.replace']);
    final danger = context.semanticColors.critical;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: danger.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.disc_full_rounded, color: danger, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.faultyDriveBannerTitle(candidate.poolName),
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: danger,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.faultyDriveBannerBody(
              candidate.displayDeviceName,
              candidate.serialLast6,
              candidate.member.status,
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          if (candidate.poolIsReadOnly)
            OutlinedButton.icon(
              onPressed: () => vm.openNativeWebUi(candidate.nativeWebUiUri),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(l10n.actionOpenNative),
            )
          else
            FilledButton.icon(
              key: Key('replace_faulty_drive_btn_${candidate.poolName}'),
              style: FilledButton.styleFrom(
                backgroundColor: context.semanticColors.criticalFill,
                foregroundColor: context.semanticColors.onCriticalFill,
              ),
              onPressed: !canReplace
                  ? null
                  : () async {
                      final replaced = await showPoolDeckActionSheet<bool>(
                        context: context,
                        desktopWidth: 580,
                        builder: (_) =>
                            DiskReplacementWizardDialog(candidate: candidate),
                      );
                      if (replaced == true && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              l10n.replaceSuccessBanner(candidate.poolName),
                            ),
                          ),
                        );
                      }
                    },
              icon: const Icon(Icons.build_circle_outlined, size: 18),
              label: Text(l10n.faultyDriveReplaceAction),
            ),
        ],
      ),
    );
  }
}

/// 4-Step Guided Faulty Disk Replacement Wizard:
/// 1) Identify faulty drive by Model & Serial Last-6
/// 2) Safely offline (automatically skipped if already REMOVED/OFFLINE)
/// 3) Choose compatible spare drive (>= faulty capacity)
/// 4) Dry-Run Preview & Live ZFS Resilver Progress
class DiskReplacementWizardDialog extends StatefulWidget {
  const DiskReplacementWizardDialog({
    super.key,
    required this.candidate,
  });

  final FaultyDiskCandidate candidate;

  @override
  State<DiskReplacementWizardDialog> createState() =>
      _DiskReplacementWizardDialogState();
}

class _DiskReplacementWizardDialogState
    extends State<DiskReplacementWizardDialog> {
  String? _selectedReplacementName;
  bool _offlinedInWizard = false;
  bool _directHotSpareReplace = false;
  bool _busy = false;
  String? _error;

  Future<void> _offlineDrive() async {
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan =
        vm.diskReplacementUseCase.buildOfflineDiskPlan(widget.candidate);

    await PoolDeckActionRunner.of(context).runAction(
      context,
      plan: plan,
      initiallyExpanded: showTech,
      action: () async {
        if (mounted) {
          setState(() {
            _busy = true;
            _error = null;
          });
        }
        try {
          await vm.offlinePoolDisk(
            poolId: widget.candidate.poolId,
            label: widget.candidate.member.guid,
          );
          if (mounted) setState(() => _offlinedInWizard = true);
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
      onError: (e) {
        if (mounted) {
          setState(
            () => _error = AppLocalizations.of(context).formatUserError(e),
          );
        }
      },
    );
  }

  Future<void> _startReplace(DiskDto replacement) async {
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final plan = vm.diskReplacementUseCase.buildReplaceDiskPlan(
      target: widget.candidate,
      replacementDisk: replacement,
    );

    final ok = await PoolDeckActionRunner.of(context).runJob(
      context,
      plan: plan,
      initiallyExpanded: showTech,
      startJob: () => vm.replacePoolDisk(
        poolId: widget.candidate.poolId,
        label: widget.candidate.member.guid,
        newDiskIdentifier: replacement.replaceIdentifier,
      ),
    );
    if (ok && mounted) {
      await vm.refresh();
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  Widget _buildFaultyDriveCard(BuildContext context, String minSizeLabel) {
    final l10n = AppLocalizations.of(context);
    final danger = context.semanticColors.critical;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: danger.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${widget.candidate.poolName} • ${widget.candidate.vdevType} • ${widget.candidate.displayDeviceName}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                backgroundColor: danger.withValues(alpha: 0.16),
                label: Text(
                  widget.candidate.member.status,
                  style: TextStyle(color: danger, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.candidate.displayModel} • $minSizeLabel'
            '${widget.candidate.displayBus.isNotEmpty ? ' • ${widget.candidate.displayBus}' : ''}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '${l10n.replaceSerialLast6Label}: ',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: danger),
                ),
                child: Text(
                  widget.candidate.serialLast6,
                  key: const Key('replace_serial_last6_badge'),
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: kPoolDeckMonoFontFallback,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    letterSpacing: 1.5,
                    color: danger,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineStepSection(
    BuildContext context,
    DashboardViewModel vm,
    bool needsOffline,
  ) {
    final l10n = AppLocalizations.of(context);
    if (!needsOffline) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: context.semanticColors.healthy.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          l10n.replaceAlreadyOfflineHint(
            _offlinedInWizard ? 'OFFLINE' : widget.candidate.member.status,
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<bool>(
          key: const Key('replace_path_mode_selector'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment<bool>(
              value: false,
              label: Text(l10n.tmWizSwapSameBayOfflineFirst, overflow: TextOverflow.ellipsis),
            ),
            ButtonSegment<bool>(
              value: true,
              label: Text(l10n.tmWizOnlineReplaceToSpareBay, overflow: TextOverflow.ellipsis),
            ),
          ],
          selected: {_directHotSpareReplace},
          onSelectionChanged: (s) => setState(() => _directHotSpareReplace = s.first),
        ),
        const SizedBox(height: 8),
        if (_directHotSpareReplace)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.semanticColors.healthy.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(l10n.tmWizOnlineReplaceKeepsTheAging, style: Theme.of(context).textTheme.bodySmall),
          )
        else
          OutlinedButton.icon(
            key: const Key('replace_offline_btn'),
            onPressed: (_busy ||
                    !SessionAccessPolicy.of(context)
                        .canWrite(const ['pool.offline']))
                ? null
                : _offlineDrive,
            icon: const Icon(Icons.power_settings_new_rounded, size: 18),
            label: Text(l10n.replaceOfflineNowAction),
          ),
      ],
    );
  }

  Widget _buildReplacementCandidateCard(
    BuildContext context,
    ReplacementDiskOption opt,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final selected = opt.isEligible && _selectedReplacementName == opt.disk.name;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        key: Key('replace_candidate_${opt.disk.name}'),
        enabled: opt.isEligible && !_busy,
        selected: selected,
        leading: Icon(
          opt.isEligible
              ? (selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded)
              : Icons.block_rounded,
          color: opt.isEligible ? Theme.of(context).colorScheme.primary : colors.critical,
        ),
        title: Text(
          '${opt.disk.name} • ${PoolDeckFormatters.formatBytes(opt.disk.sizeBytes)}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          opt.isEligible
              ? '${opt.disk.model} (${PoolDeckFormatters.shortSerial(opt.disk.serial)})'
              : (opt.requiredMinBytes != null && opt.disk.sizeBytes < opt.requiredMinBytes!
                  ? l10n.diskReplacementTooSmall(
                      PoolDeckFormatters.formatBytes(opt.disk.sizeBytes),
                      PoolDeckFormatters.formatBytes(opt.requiredMinBytes!),
                    )
                  : (opt.ineligibleReason ?? l10n.replaceIneligibleBadge)),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Chip(
          visualDensity: VisualDensity.compact,
          label: Text(
            opt.isEligible ? l10n.replaceEligibleBadge : l10n.replaceIneligibleBadge,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: opt.isEligible ? colors.healthy : colors.critical,
            ),
          ),
        ),
        onTap: opt.isEligible && !_busy
            ? () => setState(() => _selectedReplacementName = opt.disk.name)
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final vm = context.watch<DashboardViewModel>();
    final unusedDisks = vm.snapshot?.unusedDisks ?? const <DiskDto>[];
    final options = vm.diskReplacementUseCase.evaluateReplacementDisks(
      target: widget.candidate,
      unusedDisks: unusedDisks,
    );
    final eligibleOptions = options.where((o) => o.isEligible).toList();
    if (_selectedReplacementName == null && eligibleOptions.isNotEmpty) {
      _selectedReplacementName = eligibleOptions.first.disk.name;
    }
    final selectedOption =
        eligibleOptions.where((o) => o.disk.name == _selectedReplacementName).firstOrNull;
    final needsOffline = widget.candidate.needsOfflineFirst && !_offlinedInWizard;
    final minSizeLabel = widget.candidate.requiredMinBytes > 0
        ? PoolDeckFormatters.formatBytes(widget.candidate.requiredMinBytes)
        : 'Any';

    final canReplace =
        SessionAccessPolicy.of(context).canWrite(const ['pool.replace']);

    return PoolDeckSheetScaffold(
      title: l10n.replaceWizardTitle,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['pool.replace'],
      icon: Icons.build_circle_outlined,
      iconColor: context.semanticColors.critical,
      iconBg: context.semanticColors.criticalContainer,
      onClose: _busy ? null : () => Navigator.of(context).pop(false),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null) ...[
            Text(_error!, style: TextStyle(color: context.semanticColors.critical)),
            const SizedBox(height: 10),
          ],
          Text(l10n.replaceStep1Title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(l10n.replaceStep1Body, style: theme.textTheme.bodySmall),
          const SizedBox(height: 10),
          _buildFaultyDriveCard(context, minSizeLabel),
          const SizedBox(height: 16),
          Text(l10n.replaceStep2Title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _buildOfflineStepSection(context, vm, needsOffline),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.replaceStep3Title,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: _busy ? null : vm.refresh,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(l10n.dashboardRefresh),
              ),
            ],
          ),
          Text(
            l10n.replaceMinSizeHint(minSizeLabel),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          if (eligibleOptions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                l10n.replaceNoEligibleDrives(minSizeLabel),
                style: TextStyle(color: context.semanticColors.attention),
              ),
            ),
          for (final opt in options) _buildReplacementCandidateCard(context, opt),
          const SizedBox(height: 10),
          Text(l10n.replaceStep4Title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.semanticColors.cardBorder),
            ),
            child: Text(
              l10n.tmWizYourFilesRemainAccessibleDuring,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton.icon(
          key: const Key('replace_start_rebuild_btn'),
          onPressed: (_busy ||
                  selectedOption == null ||
                  !canReplace ||
                  (needsOffline && !_directHotSpareReplace))
              ? null
              : () => _startReplace(selectedOption.disk),
          icon: const Icon(Icons.healing_rounded, size: 18),
          label: Text(l10n.replaceStartAction),
        ),
      ],
    );
  }
}
