import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/pool_wizard_use_case.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

/// Reusable visual Family Member permission matrix editor (`Hidden` / `ReadOnly` / `ReadWrite`).
class FamilyPermissionMatrixEditor extends StatelessWidget {
  const FamilyPermissionMatrixEditor({
    super.key,
    required this.familyMembers,
    required this.accessByUid,
    required this.onChanged,
  });

  final List<NasUserDto> familyMembers;
  final Map<int, FamilyAccessLevel> accessByUid;
  final void Function(int uid, FamilyAccessLevel level) onChanged;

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
        final stackControls = constraints.maxWidth < 560;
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
              onSelectionChanged: (s) => onChanged(user.uid, s.first),
            );

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: stackControls
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        userInfo,
                        const SizedBox(height: 6),
                        control,
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: userInfo),
                        const SizedBox(width: 10),
                        control,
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
  bool _wipeDataAcked = false;
  bool _enableAutoTrimForSsd = true;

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

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: plan.title,
        progressStream: vm.createPool(
          name: _nameCtrl.text.trim(),
          profile: _profile,
          selectedDisks: selectedDisks,
        ),
      ),
    );
    if (ok == true && mounted) {
      await vm.refresh();
      final allSsd = selectedDisks.isNotEmpty &&
          selectedDisks.every((d) => d.type.toUpperCase() == 'SSD');
      if (allSsd && _enableAutoTrimForSsd && mounted) {
        final opsVm = Provider.of<SystemOpsViewModel?>(context, listen: false);
        final createdPool = vm.snapshot?.pools
            .where((p) => p.dto.name == _nameCtrl.text.trim())
            .firstOrNull;
        if (opsVm != null && createdPool != null && !opsVm.isReadOnlySession) {
          try {
            await opsVm.executeUpdatePoolAutoTrim(
              poolId: createdPool.dto.id,
              enable: true,
            );
          } catch (_) {
            // Non-fatal: pool creation already succeeded.
          }
        }
      }
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final snapshot = vm.snapshot;
    final unusedDisks = snapshot?.unusedDisks ?? const <DiskDto>[];
    final existingNames =
        (snapshot?.pools ?? const []).map((p) => p.dto.name).toSet();

    final selectedDisks = unusedDisks
        .where((d) => _selectedDiskNames.contains(d.name))
        .toList();

    final estimate = vm.poolWizard.calculate(
      poolName: _nameCtrl.text,
      selectedDisks: selectedDisks,
      profile: _profile,
      existingPoolNames: existingNames,
    );
    final optimalProposal = vm.poolWizard.suggestOptimalProposal(unusedDisks);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    final visibleProfiles = [
      PoolRedundancyProfile.mirror,
      PoolRedundancyProfile.raidz1,
      PoolRedundancyProfile.raidz2,
      if (_showDangerStripe) PoolRedundancyProfile.stripe,
    ];

    final localizedPoolError = estimate.validationError == null
        ? null
        : PoolDeckZhLocalizer.localizeValidationError(
            estimate.validationError!,
            isZh: isZh,
          );
    final isNameError = estimate.validationError != null &&
        estimate.validationError!.toLowerCase().contains('pool name');

    return PoolDeckSheetScaffold(
      title: l10n.poolWizardTitle,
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
                  // Render pool-name validation directly on the top field so
                  // 10-drive bare-metal setups never push errors below the fold.
                  errorText:
                      isNameError && _nameCtrl.text.isNotEmpty ? localizedPoolError : null,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${l10n.poolWizardSelectDrives} (${selectedDisks.length}/${unusedDisks.length})',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: unusedDisks.map((disk) {
                  final selected = _selectedDiskNames.contains(disk.name);
                  final shortModel = disk.model.trim().isNotEmpty
                      ? ' • ${disk.model.trim()}'
                      : '';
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
                            _profile =
                                vm.poolWizard.recommendProfile(nowSelected);
                          }
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.poolWizardProtectionTitle,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final p in visibleProfiles) ...[
                _ProfileOptionTile(
                  profile: p,
                  selected: _profile == p,
                  enabled: selectedDisks.length >= p.minDisks,
                  selectedDiskCount: selectedDisks.length,
                  showTechnical: prefs.showTechnicalDetails,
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
                title: Text(
                  l10n.poolShowDangerOptions,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                value: _showDangerStripe,
                onChanged: (v) => setState(() {
                  _showDangerStripe = v ?? false;
                  if (!_showDangerStripe &&
                      _profile == PoolRedundancyProfile.stripe) {
                    _profile = PoolRedundancyProfile.mirror;
                  }
                }),
              ),
              const SizedBox(height: 12),

              // Live Capacity Breakdown Card
              Container(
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
                        PoolDeckFormatters.formatBytes(
                          estimate.redundancyBytes,
                        ),
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (estimate.hasMixedSizes &&
                        !estimate.profile.isDangerous) ...[
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: context.semanticColors.attention,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              l10n.poolMixedDriveWarning(
                                PoolDeckFormatters.formatBytes(
                                  estimate.wastedMixedBytes,
                                ),
                                PoolDeckFormatters.formatBytes(
                                  estimate.smallestDiskBytes,
                                ),
                              ),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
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
                                ..addAll(
                                  optimalProposal.disks.map((d) => d.name),
                                );
                              _profile = optimalProposal.profile;
                              _userPickedProfile = false;
                            });
                          },
                          icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                          label: Text(
                            isZh
                                ? '一键切换最优零浪费方案（仅选 ${optimalProposal.disks.length} 块同容量盘 • ${optimalProposal.profile.rpcVdevType} • 可用 ${PoolDeckFormatters.formatBytes(optimalProposal.usableBytes)}）'
                                : 'Switch to Optimal Zero-Waste Layout (${optimalProposal.disks.length} matched drives • ${optimalProposal.profile.rpcVdevType} • ${PoolDeckFormatters.formatBytes(optimalProposal.usableBytes)} usable)',
                          ),
                        ),
                      ],
                    ],
                    if (localizedPoolError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        localizedPoolError,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (selectedDisks.isNotEmpty &&
                  selectedDisks.every((d) => d.type.toUpperCase() == 'SSD')) ...[
                Material(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: CheckboxListTile(
                    key: const Key('pool_wizard_ssd_autotrim_checkbox'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _enableAutoTrimForSsd,
                    onChanged: (v) =>
                        setState(() => _enableAutoTrimForSsd = v ?? true),
                    title: Text(
                      isZh
                          ? '检测到全 SSD/NVMe 盘：建池后自动开启 ZFS Auto-TRIM 优化（推荐）'
                          : 'All-SSD/NVMe pool detected: enable ZFS Auto-TRIM after creation (Recommended)',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Material(
                color: context.semanticColors.critical.withValues(alpha: 0.08),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color:
                        context.semanticColors.critical.withValues(alpha: 0.35),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: CheckboxListTile(
                    key: const Key('pool_wizard_wipe_ack_checkbox'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _wipeDataAcked,
                    onChanged: (v) =>
                        setState(() => _wipeDataAcked = v ?? false),
                    title: Text(
                      isZh
                          ? '我已知晓：创建存储池将永久格式化并清空所选硬盘上的全部旧数据！'
                          : 'I understand creating this pool will permanently wipe all existing data on the selected drives.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.semanticColors.critical,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ),
              ),
            ],
          ),
      footerHint: (estimate.isValid && !_wipeDataAcked)
          ? Row(
              key: const Key('pool_wizard_ack_footer_hint'),
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: context.semanticColors.attention,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isZh
                        ? '请先向下勾选红框“清空旧数据确认”，即可预览并创建存储池。'
                        : 'Scroll down and tick the data-wipe acknowledgement to enable pool creation.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.semanticColors.attention,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            )
          : null,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('pool_wizard_submit_btn'),
          onPressed: (estimate.isValid && _wipeDataAcked)
              ? () => _previewAndCreate(
                    vm,
                    selectedDisks,
                    prefs.showTechnicalDetails,
                  )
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final (title, desc) = switch (profile) {
      PoolRedundancyProfile.mirror => (
          selectedDiskCount >= 3
              ? (isZh
                  ? '多盘全镜像（$selectedDiskCount 副本，仅 1 盘容量）'
                  : '$selectedDiskCount-Way Mirror ($selectedDiskCount copies, 1-drive usable)')
              : l10n.poolProfileMirrorTitle,
          selectedDiskCount >= 3
              ? (isZh
                  ? '所有硬盘保存同一份完整数据，允许坏 ${selectedDiskCount - 1} 块盘，但可用空间仅等于最小单盘容量（非 RAID10）。'
                  : 'All $selectedDiskCount drives store identical copies (survives ${selectedDiskCount - 1} failures), giving 1-drive usable capacity (not striped RAID10).')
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

/// 4-in-1 Shared Space Creation Wizard (Dataset + Family ACL + SMB + Daily Snapshots).
class CreateSpaceWizardDialog extends StatefulWidget {
  const CreateSpaceWizardDialog({super.key});

  /// Strongly-typed entry point returning the created share name (or null).
  static Future<String?> show(BuildContext context) {
    return showPoolDeckActionSheet<String>(
      context: context,
      desktopWidth: 580,
      builder: (_) => const CreateSpaceWizardDialog(),
    );
  }

  @override
  State<CreateSpaceWizardDialog> createState() =>
      _CreateSpaceWizardDialogState();
}

class _CreateSpaceWizardDialogState extends State<CreateSpaceWizardDialog> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String? _selectedPool;
  bool _enableDailySnapshots = true;
  final Map<int, FamilyAccessLevel> _accessByUid = {};

  @override
  void initState() {
    super.initState();
    final snap = context.read<DashboardViewModel>().snapshot;
    if (snap != null) {
      if (snap.pools.isNotEmpty) {
        _selectedPool = snap.pools.first.dto.name;
      }
      for (final member in snap.familyMembers) {
        _accessByUid[member.uid] = FamilyAccessLevel.readWrite;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _previewAndCreate(
    DashboardViewModel vm,
    ShareSpaceRequest req,
    bool showTech,
  ) async {
    final plan = vm.shareSpaceUseCase.buildCreatePlan(req);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: plan.title,
        progressStream: vm.createSharedSpace(req),
      ),
    );

    if (ok == true && mounted) {
      await vm.refresh();
      if (mounted) Navigator.of(context).pop(req.spaceName.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final snap = vm.snapshot;
    final pools = snap?.pools ?? const [];
    final familyMembers = snap?.familyMembers ?? const <NasUserDto>[];
    final existingShares = (snap?.datasets ?? const [])
        .map((d) => d.smbShare?.name ?? '')
        .where((n) => n.isNotEmpty)
        .toSet();

    final req = ShareSpaceRequest(
      poolName: _selectedPool ?? (pools.isNotEmpty ? pools.first.dto.name : ''),
      spaceName: _nameCtrl.text,
      description: _descCtrl.text,
      accessByUid: Map.of(_accessByUid),
      enableDailySnapshots: _enableDailySnapshots,
    );
    final validationError = pools.isEmpty
        ? 'Create a storage pool first.'
        : vm.shareSpaceUseCase.validate(
            req,
            existingShareNames: existingShares,
          );

    return PoolDeckSheetScaffold(
      title: l10n.spaceWizardTitle,
      icon: Icons.folder_shared_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              if (pools.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: _selectedPool ?? pools.first.dto.name,
                  decoration: InputDecoration(
                    labelText: l10n.spacePoolLabel,
                    prefixIcon: const Icon(Icons.storage_rounded),
                  ),
                  items: pools
                      .map(
                        (p) {
                          final isZh =
                              Localizations.localeOf(context).languageCode ==
                                  'zh';
                          final freeStr = PoolDeckFormatters.formatBytes(
                            p.effectiveFreeBytes,
                          );
                          return DropdownMenuItem(
                            value: p.dto.name,
                            child: Text(
                              isZh
                                  ? '${p.dto.name}（$freeStr 可用）'
                                  : '${p.dto.name} ($freeStr free)',
                            ),
                          );
                        },
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedPool = v),
                ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('space_wizard_name_field'),
                controller: _nameCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: l10n.spaceNameLabel,
                  hintText: l10n.spaceNameHint,
                  helperText: Localizations.localeOf(context).languageCode == 'zh'
                      ? '仅支持英文字母、数字、连字符 (-) 和下划线 (_)，中文可写在下方备注中'
                      : 'Use letters, numbers, hyphens (-), or underscores (_); add plain notes below',
                  helperMaxLines: 2,
                  prefixIcon: const Icon(Icons.folder_shared_rounded),
                  errorText: (validationError != null &&
                          _nameCtrl.text.isNotEmpty)
                      ? PoolDeckZhLocalizer.localizeValidationError(
                          validationError,
                          isZh: Localizations.localeOf(context).languageCode ==
                              'zh',
                        )
                      : null,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descCtrl,
                decoration: InputDecoration(
                  labelText: l10n.spaceDescLabel,
                  prefixIcon: const Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.spaceDailySnapshotsToggle),
                subtitle: Text(
                  l10n.spaceDailySnapshotsHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                value: _enableDailySnapshots,
                onChanged: (v) => setState(() => _enableDailySnapshots = v),
              ),
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.familyMembersTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final added = await showPoolDeckActionSheet<NasUserDto>(
                        context: context,
                        desktopWidth: 460,
                        builder: (_) => const AddFamilyMemberDialog(),
                      );
                      if (added != null && mounted) {
                        setState(() {
                          _accessByUid[added.uid] = FamilyAccessLevel.readWrite;
                        });
                      }
                    },
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                    label: Text(l10n.familyAddMemberAction),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (familyMembers.isEmpty) ...[
                Container(
                  key: const Key('space_wizard_no_family_tip'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: context.semanticColors.attention
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.semanticColors.attention
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Localizations.localeOf(context).languageCode == 'zh'
                            ? '温馨提示：TrueNAS 管理员（truenas_admin）默认禁止登录 SMB 共享，建议先创建一个家庭日常账号（如 xiaoming）用来在手机和电脑挂载文件夹。'
                            : 'Tip: TrueNAS disables SMB login for truenas_admin by default. Create your first family SMB account (e.g. alex) so Windows, Mac & phones can sign in.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.semanticColors.attention,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        key: const Key('space_wizard_quick_add_family_btn'),
                        onPressed: () async {
                          final added =
                              await showPoolDeckActionSheet<NasUserDto>(
                            context: context,
                            desktopWidth: 460,
                            builder: (_) => const AddFamilyMemberDialog(),
                          );
                          if (added != null && mounted) {
                            setState(() {
                              _accessByUid[added.uid] =
                                  FamilyAccessLevel.readWrite;
                            });
                          }
                        },
                        icon: const Icon(
                          Icons.person_add_alt_1_rounded,
                          size: 16,
                        ),
                        label: Text(
                          Localizations.localeOf(context).languageCode == 'zh'
                              ? '先创建第一个家庭账号'
                              : 'Create First Family Account',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              FamilyPermissionMatrixEditor(
                familyMembers: familyMembers,
                accessByUid: _accessByUid,
                onChanged: (uid, level) =>
                    setState(() => _accessByUid[uid] = level),
              ),
              // Render only pool-level errors here; name validation errors are
              // already shown directly on `space_wizard_name_field` above.
              if (validationError != null && pools.isEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  PoolDeckZhLocalizer.localizeValidationError(
                    validationError,
                    isZh: Localizations.localeOf(context).languageCode == 'zh',
                  ),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('space_wizard_submit_btn'),
          onPressed: validationError == null
              ? () => _previewAndCreate(vm, req, prefs.showTechnicalDetails)
              : null,
          child: Text(l10n.spacePreviewAndCreate),
        ),
      ],
    );
  }
}

/// Quick modal to create a local SMB-enabled TrueNAS family user account.
class AddFamilyMemberDialog extends StatefulWidget {
  const AddFamilyMemberDialog({super.key});

  /// Strongly-typed entry point returning the created [NasUserDto] (or null).
  static Future<NasUserDto?> show(BuildContext context) {
    return showPoolDeckActionSheet<NasUserDto>(
      context: context,
      desktopWidth: 480,
      builder: (_) => const AddFamilyMemberDialog(),
    );
  }

  @override
  State<AddFamilyMemberDialog> createState() => _AddFamilyMemberDialogState();
}

class _AddFamilyMemberDialogState extends State<AddFamilyMemberDialog> {
  static final RegExp _validUnixUsername =
      RegExp(r'^[a-z_][a-z0-9_-]{0,30}$');

  final _userCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _saving = false;
  String? _usernameError;
  String? _error;

  @override
  void dispose() {
    _userCtrl.dispose();
    _nameCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  String? _validateUsername(String raw, bool isZh) {
    final u = raw.trim();
    if (u.isEmpty) return null;
    if (!_validUnixUsername.hasMatch(u)) {
      return isZh
          ? '仅支持小写英文字母、数字、下划线或短横线（如 xiaoming），不可含中文或空格；中文请填在下方“显示姓名”。'
          : 'Use lowercase ASCII letters, digits, _ or - only (e.g. alex), starting with a letter.';
    }
    return null;
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final username = _userCtrl.text.trim();
    final fullName = _nameCtrl.text.trim();
    final pass = _passCtrl.text;
    final confirm = _confirmPassCtrl.text;

    final userErr = _validateUsername(username, isZh);
    if (username.isEmpty || userErr != null) {
      setState(() {
        _usernameError = userErr ??
            (isZh ? '请输入英文登录名。' : 'Please enter a valid login username.');
      });
      return;
    }
    if (fullName.isEmpty) {
      setState(() {
        _error = isZh ? '请输入成员显示姓名。' : 'Please enter the member display name.';
      });
      return;
    }
    if (pass.length < 4) {
      setState(() {
        _error = isZh
            ? '密码至少需要 4 位字符。'
            : 'Password must be at least 4 characters.';
      });
      return;
    }
    if (pass != confirm) {
      setState(() {
        _error = isZh
            ? '两次输入的密码不一致，请重新核对。'
            : 'Passwords do not match.';
      });
      return;
    }

    // Honor PoolDeck's 100% write-preview promise with strict secret redaction:
    // the password is ALWAYS masked as '••••••' in Dry-Run preview!
    bool showTech = false;
    try {
      showTech = context.read<AppPreferencesViewModel>().showTechnicalDetails;
    } catch (_) {}
    final plan = ExecutionPlan(
      title: isZh ? '添加家庭成员账号：$fullName' : 'Create Family Member: $fullName',
      summary: isZh
          ? '将在 TrueNAS 上创建一个本地 SMB 文件共享账号（登录名：$username），密码已脱敏隐藏，不赋予系统管理员权限。'
          : 'Creates a local SMB-enabled TrueNAS user ($username) for shared folders without system admin privileges. Password is redacted.',
      steps: [
        ExecutionStep(
          plainTitle: isZh
              ? '创建本地 SMB 用户 $username（$fullName）'
              : 'Create local SMB user $username ($fullName)',
          rpcMethod: 'user.create',
          rpcParamsPreview: [
            {
              'username': username,
              'full_name': fullName,
              'password': '••••••',
              'smb': true,
              'group_create': true,
            },
          ],
        ),
      ],
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
      _usernameError = null;
    });
    try {
      final created = await context.read<DashboardViewModel>().createFamilyMember(
            username: username,
            fullName: fullName,
            password: pass,
          );
      if (mounted) Navigator.of(context).pop(created);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return PoolDeckSheetScaffold(
      title: l10n.familyAddMemberTitle,
      icon: Icons.person_add_alt_1_rounded,
      onClose: _saving ? null : () => Navigator.of(context).pop(),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('add_family_username_field'),
            controller: _userCtrl,
            onChanged: (v) =>
                setState(() => _usernameError = _validateUsername(v, isZh)),
            decoration: InputDecoration(
              labelText: l10n.familyUsernameLabel,
              hintText: isZh ? '例如：xiaoming（仅小写英文/数字）' : 'e.g. alex (lowercase ASCII)',
              errorText: _usernameError,
              errorMaxLines: 2,
              prefixIcon: const Icon(Icons.alternate_email_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('add_family_fullname_field'),
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: l10n.familyFullNameLabel,
              hintText: isZh ? '例如：小明（支持中文）' : 'e.g. Alex Chen',
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('add_family_password_field'),
            controller: _passCtrl,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: l10n.familyPasswordLabel,
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                key: const Key('add_family_pass_visibility_btn'),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('add_family_confirm_password_field'),
            controller: _confirmPassCtrl,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: isZh ? '确认密码' : 'Confirm Password',
              prefixIcon: const Icon(Icons.lock_reset_rounded),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('add_family_submit_btn'),
          onPressed: (_saving || _usernameError != null) ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.familyAddMemberAction),
        ),
      ],
    );
  }
}

/// Modal to manage existing family SMB members (reset password or delete).
class ManageFamilyMembersDialog extends StatefulWidget {
  const ManageFamilyMembersDialog({super.key});

  /// Strongly-typed entry point for managing family SMB accounts.
  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const ManageFamilyMembersDialog(),
    );
  }

  @override
  State<ManageFamilyMembersDialog> createState() =>
      _ManageFamilyMembersDialogState();
}

class _ManageFamilyMembersDialogState extends State<ManageFamilyMembersDialog> {
  String? _status;
  String? _error;

  Future<void> _resetPassword(NasUserDto user) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().showTechnicalDetails;

    final newPass = await showDialog<String>(
      context: context,
      builder: (_) => _ResetFamilyPasswordDialog(user: user),
    );
    if (newPass == null || !mounted) return;

    final plan = vm.shareSpaceUseCase.buildUpdateFamilyPasswordPlan(user);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await vm.updateFamilyMemberPassword(userId: user.id, newPassword: newPass);
      if (mounted) {
        setState(() {
          _error = null;
          _status = isZh
              ? '已更新 ${user.username} 的密码。'
              : 'Updated password for ${user.username}.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _deleteMember(NasUserDto user) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().showTechnicalDetails;
    final plan = vm.shareSpaceUseCase.buildDeleteFamilyMemberPlan(user);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
        confirmationTextTarget: user.username,
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await vm.deleteFamilyMember(user.id);
      if (mounted) {
        setState(() {
          _error = null;
          _status = isZh
              ? '已删除家庭账号 ${user.username}。'
              : 'Deleted family account ${user.username}.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DashboardViewModel>();
    final members = vm.snapshot?.familyMembers ?? const <NasUserDto>[];
    final readOnly = vm.isReadOnlySession;

    return PoolDeckSheetScaffold(
      title: isZh ? '管理家庭 SMB 账号' : 'Manage Family Accounts',
      icon: Icons.manage_accounts_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(color: context.semanticColors.critical),
            ),
            const SizedBox(height: 8),
          ],
          if (_status != null) ...[
            Text(
              _status!,
              style: TextStyle(
                color: context.semanticColors.healthy,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (members.isEmpty)
            Text(
              isZh
                  ? '暂无家庭账号，请先添加一个家庭成员。'
                  : 'No family accounts yet. Add a member first.',
            )
          else
            for (final m in members)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.person_outline_rounded),
                  title: Text(
                    m.fullName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text('${m.username} • UID ${m.uid}'),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        key: Key('reset_family_pw_${m.username}'),
                        tooltip: isZh ? '修改密码' : 'Reset password',
                        icon: const Icon(Icons.key_rounded, size: 18),
                        onPressed: readOnly ? null : () => _resetPassword(m),
                      ),
                      IconButton(
                        key: Key('delete_family_user_${m.username}'),
                        tooltip: isZh ? '删除成员' : 'Delete member',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: readOnly
                              ? null
                              : context.semanticColors.critical,
                        ),
                        onPressed: readOnly ? null : () => _deleteMember(m),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}

class _ResetFamilyPasswordDialog extends StatefulWidget {
  const _ResetFamilyPasswordDialog({required this.user});
  final NasUserDto user;

  @override
  State<_ResetFamilyPasswordDialog> createState() =>
      _ResetFamilyPasswordDialogState();
}

class _ResetFamilyPasswordDialogState extends State<_ResetFamilyPasswordDialog> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return AlertDialog(
      title: Text(
        isZh
            ? '修改密码：${widget.user.fullName}'
            : 'Reset Password: ${widget.user.fullName}',
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _passCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText:
                    isZh ? '新密码（至少 4 位）' : 'New Password (min 4 chars)',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _confirmCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: isZh ? '确认新密码' : 'Confirm New Password',
                errorText: _err,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).dryRunCancel),
        ),
        FilledButton(
          onPressed: () {
            if (_passCtrl.text.length < 4) {
              setState(() {
                _err = isZh ? '密码至少 4 位' : 'Minimum 4 characters';
              });
              return;
            }
            if (_passCtrl.text != _confirmCtrl.text) {
              setState(() {
                _err = isZh ? '两次密码不一致' : 'Passwords do not match';
              });
              return;
            }
            Navigator.of(context).pop(_passCtrl.text);
          },
          child: Text(isZh ? '下一步预览' : 'Preview'),
        ),
      ],
    );
  }
}

/// Displays and copies a ready-to-send Family Connection Card for SMB shares.
class FamilyConnectionCardDialog extends StatelessWidget {
  const FamilyConnectionCardDialog({
    super.key,
    required this.card,
  });

  final FamilyConnectionCard card;

  static Future<void> show(
    BuildContext context, {
    required FamilyConnectionCard card,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => FamilyConnectionCardDialog(card: card),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      icon: Icon(
        Icons.share_rounded,
        color: Theme.of(context).colorScheme.primary,
        size: 32,
      ),
      title: Text('${l10n.familyCardTitle}: ${card.shareName}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SelectableText(
            card.shareableText,
            style: const TextStyle(height: 1.5, fontSize: 13),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            Localizations.localeOf(context).languageCode == 'zh'
                ? '关闭'
                : 'Close',
          ),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: card.shareableText));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.familyCardCopied)),
              );
              Navigator.of(context).pop();
            }
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: Text(l10n.familyCardCopyAction),
        ),
      ],
    );
  }
}
