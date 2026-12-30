import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

export 'space_and_family_wizards.dart';


/// Reusable visual Family Member permission matrix editor (`Hidden` / `ReadOnly` / `ReadWrite`).
class FamilyPermissionMatrixEditor extends StatelessWidget {
  const FamilyPermissionMatrixEditor({
    super.key,
    required this.familyMembers,
    required this.accessByUid,
    required this.onChanged,
    this.readOnly = false,
  });

  final List<NasUserDto> familyMembers;
  final Map<int, FamilyAccessLevel> accessByUid;
  final void Function(int uid, FamilyAccessLevel level) onChanged;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (familyMembers.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          l10n.familyNoMembersHint,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale =
            MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 3.0);
        final stackControls = constraints.maxWidth < 560 * textScale;
        return Column(
          children: familyMembers.map((user) {
            final current = accessByUid[user.uid] ?? FamilyAccessLevel.hidden;
            final userInfo = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  '@${user.username}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            );
            final control = SegmentedButton<FamilyAccessLevel>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
              ),
              segments: [
                ButtonSegment(
                  value: FamilyAccessLevel.hidden,
                  label: Text(
                    l10n.accessHidden,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment(
                  value: FamilyAccessLevel.readOnly,
                  label: Text(
                    l10n.accessReadOnly,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment(
                  value: FamilyAccessLevel.readWrite,
                  label: Text(
                    l10n.accessReadWrite,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              selected: {current},
              onSelectionChanged:
                  readOnly ? null : (s) => onChanged(user.uid, s.first),
            );
            final guardedControl = PoolDeckWriteScope(
              locked: readOnly,
              dimWhenLocked: false,
              child: control,
            );

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: stackControls
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        userInfo,
                        const SizedBox(height: 6),
                        guardedControl,
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: userInfo),
                        const SizedBox(width: 10),
                        guardedControl,
                      ],
                    ),
            );
          }).toList(),
        );
      },
    );
  }
}

/// Guided ZFS Storage Pool Creation Wizard with live capacity & mixed-disk warnings.
class PoolCreationWizardDialog extends StatefulWidget {
  const PoolCreationWizardDialog({super.key});

  /// Strongly-typed entry point preventing return-type mismatch route crashes.
  static Future<bool?> show(BuildContext context) {
    return showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 580,
      builder: (_) => const PoolCreationWizardDialog(),
    );
  }

  @override
  State<PoolCreationWizardDialog> createState() =>
      _PoolCreationWizardDialogState();
}

class _PoolCreationWizardDialogState extends State<PoolCreationWizardDialog> {
  final _nameCtrl = TextEditingController(text: 'family-pool');
  final Set<String> _selectedDiskNames = {};
  PoolRedundancyProfile _profile = PoolRedundancyProfile.mirror;
  bool _showDangerStripe = false;
  bool _userPickedProfile = false;
  bool _enableAutoTrimForSsd = true;

  String _localizedProfileShort(
    PoolRedundancyProfile profile,
    bool isPro,
  ) {
    if (isPro) return profile.rpcVdevType;
    return switch (profile) {
      PoolRedundancyProfile.mirror => AppLocalizations.of(context).psWizMirrorRedundancy,
      PoolRedundancyProfile.raidz1 => AppLocalizations.of(context).psWiz1DriveTolerance,
      PoolRedundancyProfile.raidz2 => AppLocalizations.of(context).psWiz2DriveTolerance,
      PoolRedundancyProfile.stripe => AppLocalizations.of(context).psWizNoRedundancy,
    };
  }

  @override
  void initState() {
    super.initState();
    final vm = context.read<DashboardViewModel>();
    final existingNames =
        (vm.snapshot?.pools ?? const []).map((p) => p.dto.name).toSet();
    _nameCtrl.text = vm.poolWizard.suggestDefaultPoolName(existingNames);
    final unused = (vm.snapshot?.unusedDisks ?? const [])
        .where((d) => !d.hasExportedZpool)
        .toList();
    final optimal = vm.poolWizard.suggestOptimalProposal(unused);
    if (optimal != null) {
      // Pre-select the largest matched-capacity drive group (zero mixed-size waste).
      for (final d in optimal.disks) {
        _selectedDiskNames.add(d.name);
      }
      _profile = optimal.profile;
    } else if (unused.length >= 2) {
      final sorted = List<DiskDto>.from(unused)
        ..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      for (final d in sorted.take(sorted.length >= 3 ? 3 : 2)) {
        _selectedDiskNames.add(d.name);
      }
      _profile = vm.poolWizard.recommendProfile(
        sorted.where((d) => _selectedDiskNames.contains(d.name)).toList(),
      );
    } else if (unused.length == 1) {
      _selectedDiskNames.add(unused.first.name);
      _showDangerStripe = true;
      _profile = PoolRedundancyProfile.stripe;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _previewAndCreate(
    DashboardViewModel vm,
    List<DiskDto> selectedDisks,
    bool showTech,
  ) async {
    final plan = vm.poolWizard.buildExecutionPlan(
      poolName: _nameCtrl.text.trim(),
      selectedDisks: selectedDisks,
      profile: _profile,
    );

    final ok = await PoolDeckActionRunner.of(context).runJob(
      context,
      plan: plan,
      initiallyExpanded: false,
      requireDestructiveAck: true,
      startJob: () => vm.createPool(
        name: _nameCtrl.text.trim(),
        profile: _profile,
        selectedDisks: selectedDisks,
      ),
    );
    if (ok && mounted) {
      await vm.refresh();
      final allSsd = selectedDisks.isNotEmpty &&
          selectedDisks.every((d) => d.type.toUpperCase() == 'SSD');
      if (allSsd && _enableAutoTrimForSsd && mounted) {
        final opsVm = Provider.of<SystemOpsViewModel?>(context, listen: false);
        final createdPool = vm.snapshot?.pools
            .where((p) => p.dto.name == _nameCtrl.text.trim())
            .firstOrNull;
        if (opsVm != null &&
            createdPool != null &&
            SessionAccessPolicy.of(context, listen: false)
                .canWrite(const ['pool.update'])) {
          try {
            await opsVm.executeOperation(
              opsVm.repository.updatePoolAutoTrimOp(
                pool: createdPool.dto,
                enable: true,
              ),
              refreshDashboard: true,
            );
          } catch (_) {
            // Non-fatal: pool creation already succeeded.
          }
        }
      }
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  Widget _buildDiskPicker(
    BuildContext context,
    DashboardViewModel vm,
    List<DiskDto> unusedDisks,
    List<DiskDto> selectedDisks,
  ) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${l10n.poolWizardSelectDrives} (${selectedDisks.length}/${unusedDisks.length})',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: unusedDisks.map((disk) {
            final selected = _selectedDiskNames.contains(disk.name);
            final shortModel = disk.model.trim().isNotEmpty ? ' • ${disk.model.trim()}' : '';
            return FilterChip(
              key: Key('pool_disk_chip_${disk.name}'),
              selected: selected,
              label: Text(
                '${disk.name} • ${PoolDeckFormatters.formatBytes(disk.sizeBytes)} (${disk.type})$shortModel',
                overflow: TextOverflow.ellipsis,
              ),
              onSelected: (checked) {
                setState(() {
                  if (checked) {
                    _selectedDiskNames.add(disk.name);
                  } else {
                    _selectedDiskNames.remove(disk.name);
                  }
                  if (!_userPickedProfile) {
                    final nowSelected = unusedDisks
                        .where((d) => _selectedDiskNames.contains(d.name))
                        .toList();
                    if (nowSelected.length >= 2) {
                      _profile = vm.poolWizard.recommendProfile(nowSelected);
                    }
                  }
                });
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildCapacityBreakdownCard(
    BuildContext context, {
    required PoolCapacityEstimate estimate,
    required OptimalPoolProposal? optimalProposal,
    required bool isProMode,
    required String? localizedPoolError,
  }) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CapacityBreakdownBar(
            ratio: estimate.efficiencyRatio,
            label: l10n.poolUsableCapacity(
              PoolDeckFormatters.formatBytes(estimate.usableBytes),
            ),
            isWarning: estimate.profile.isDangerous,
          ),
          const SizedBox(height: 6),
          Text(
            l10n.poolRedundancyCapacity(
              PoolDeckFormatters.formatBytes(estimate.redundancyBytes),
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (estimate.hasMixedSizes && !estimate.profile.isDangerous) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: context.semanticColors.attention),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.poolMixedDriveWarning(
                      PoolDeckFormatters.formatBytes(estimate.wastedMixedBytes),
                      PoolDeckFormatters.formatBytes(estimate.smallestDiskBytes),
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.semanticColors.attention,
                        ),
                  ),
                ),
              ],
            ),
            if (optimalProposal != null) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                key: const Key('pool_wizard_apply_optimal_btn'),
                onPressed: () {
                  setState(() {
                    _selectedDiskNames
                      ..clear()
                      ..addAll(optimalProposal.disks.map((d) => d.name));
                    _profile = optimalProposal.profile;
                    _userPickedProfile = false;
                  });
                },
                icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                label: Text(
                  l10n.psWizSwitchToOptimalZeroWaste(
                    optimalProposal.disks.length.toString(),
                    _localizedProfileShort(optimalProposal.profile, isProMode),
                    PoolDeckFormatters.formatBytes(optimalProposal.usableBytes),
                  ),
                ),
              ),
            ],
          ],
          if (localizedPoolError != null) ...[
            const SizedBox(height: 8),
            Text(
              localizedPoolError,
              style: TextStyle(
                color: context.semanticColors.critical,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSsdAndEraseNotice(BuildContext context, List<DiskDto> selectedDisks) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selectedDisks.isNotEmpty &&
            selectedDisks.every((d) => d.type.toUpperCase() == 'SSD')) ...[
          Material(
            color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: CheckboxListTile(
              key: const Key('pool_wizard_ssd_autotrim_checkbox'),
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              controlAffinity: ListTileControlAffinity.leading,
              value: _enableAutoTrimForSsd,
              onChanged: (v) => setState(() => _enableAutoTrimForSsd = v ?? true),
              title: Text(
                l10n.psWizAllSsdNvmePoolDetected,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: context.semanticColors.critical.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: context.semanticColors.critical.withValues(alpha: 0.30)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: context.semanticColors.critical),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.psWizCreatingAPoolErasesExisting,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.semanticColors.critical,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final snapshot = vm.snapshot;
    final unusedDisks = snapshot?.unusedDisks ?? const <DiskDto>[];
    final existingNames = (snapshot?.pools ?? const []).map((p) => p.dto.name).toSet();
    final selectedDisks =
        unusedDisks.where((d) => _selectedDiskNames.contains(d.name)).toList();

    final estimate = vm.poolWizard.calculate(
      poolName: _nameCtrl.text,
      selectedDisks: selectedDisks,
      profile: _profile,
      existingPoolNames: existingNames,
    );
    final optimalProposal = vm.poolWizard.suggestOptimalProposal(unusedDisks);
    final visibleProfiles = [
      PoolRedundancyProfile.mirror,
      PoolRedundancyProfile.raidz1,
      PoolRedundancyProfile.raidz2,
      if (_showDangerStripe) PoolRedundancyProfile.stripe,
    ];
    final localizedPoolError = estimate.validationError == null
        ? null
        : l10n.localizeValidationError(estimate.validationError!);
    final isNameError = estimate.validationError != null &&
        estimate.validationError!.toLowerCase().contains('pool name');

    final canCreatePool =
        SessionAccessPolicy.of(context).canWrite(const ['pool.create']);

    return PoolDeckSheetScaffold(
      title: l10n.poolWizardTitle,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['pool.create'],
      icon: Icons.storage_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('pool_wizard_name_field'),
            controller: _nameCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: l10n.poolWizardNameLabel,
              hintText: l10n.poolWizardNameHint,
              prefixIcon: const Icon(Icons.storage_rounded),
              errorText: isNameError && _nameCtrl.text.isNotEmpty ? localizedPoolError : null,
              errorMaxLines: 2,
            ),
          ),
          const SizedBox(height: 16),
          _buildDiskPicker(context, vm, unusedDisks, selectedDisks),
          const SizedBox(height: 16),
          Text(
            l10n.poolWizardProtectionTitle,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final p in visibleProfiles) ...[
            _ProfileOptionTile(
              profile: p,
              selected: _profile == p,
              enabled: selectedDisks.length >= p.minDisks,
              selectedDiskCount: selectedDisks.length,
              showTechnical: prefs.isProMode,
              onTap: () => setState(() {
                _profile = p;
                _userPickedProfile = true;
              }),
            ),
            const SizedBox(height: 6),
          ],
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.poolShowDangerOptions, style: Theme.of(context).textTheme.bodySmall),
            value: _showDangerStripe,
            onChanged: (v) => setState(() {
              _showDangerStripe = v ?? false;
              if (!_showDangerStripe && _profile == PoolRedundancyProfile.stripe) {
                _profile = PoolRedundancyProfile.mirror;
              }
            }),
          ),
          const SizedBox(height: 12),
          _buildCapacityBreakdownCard(
            context,
            estimate: estimate,
            optimalProposal: optimalProposal,
            isProMode: prefs.isProMode,
            localizedPoolError: localizedPoolError,
          ),
          const SizedBox(height: 12),
          _buildSsdAndEraseNotice(context, selectedDisks),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('pool_wizard_submit_btn'),
          onPressed: (estimate.isValid && canCreatePool)
              ? () => _previewAndCreate(vm, selectedDisks, prefs.isProMode)
              : null,
          child: Text(l10n.poolPreviewAndCreate),
        ),
      ],
    );
  }
}

class _ProfileOptionTile extends StatelessWidget {
  const _ProfileOptionTile({
    required this.profile,
    required this.selected,
    required this.enabled,
    required this.selectedDiskCount,
    required this.showTechnical,
    required this.onTap,
  });

  final PoolRedundancyProfile profile;
  final bool selected;
  final bool enabled;
  final int selectedDiskCount;
  final bool showTechnical;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (title, desc) = switch (profile) {
      PoolRedundancyProfile.mirror => (
          selectedDiskCount >= 3
              ? (AppLocalizations.of(context).psWizWayMirrorCopies1Drive((selectedDiskCount).toString()))
              : l10n.poolProfileMirrorTitle,
          selectedDiskCount >= 3
              ? (AppLocalizations.of(context).psWizAllDrivesStoreIdenticalCopies((selectedDiskCount).toString(), (selectedDiskCount - 1).toString()))
              : l10n.poolProfileMirrorDesc,
        ),
      PoolRedundancyProfile.raidz1 => (
          l10n.poolProfileRaidz1Title,
          l10n.poolProfileRaidz1Desc,
        ),
      PoolRedundancyProfile.raidz2 => (
          l10n.poolProfileRaidz2Title,
          l10n.poolProfileRaidz2Desc,
        ),
      PoolRedundancyProfile.stripe => (
          l10n.poolProfileStripeTitle,
          l10n.poolProfileStripeDesc,
        ),
    };

    final borderColor = selected
        ? (profile.isDangerous
            ? context.semanticColors.critical
            : Theme.of(context).colorScheme.primary)
        : Theme.of(context).colorScheme.outlineVariant;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 18,
                    color: borderColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                showTechnical ? '$desc [ZFS ${profile.rpcVdevType}]' : desc,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

