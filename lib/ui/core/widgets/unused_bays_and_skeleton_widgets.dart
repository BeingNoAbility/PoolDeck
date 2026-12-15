part of 'pool_capacity_bays_card.dart';

/// Dedicated bay tray for unassigned / standby physical drives ready for pool
/// creation or hot-replacement.
class UnusedDriveBaysTray extends StatelessWidget {
  const UnusedDriveBaysTray({
    super.key,
    required this.unusedDisks,
    this.onCreatePool,
    this.onWipeDisk,
    this.compact = false,
  });

  final List<DiskDto> unusedDisks;
  final VoidCallback? onCreatePool;
  final void Function(DiskDto disk)? onWipeDisk;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (unusedDisks.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return PoolDeckHoverCard(
      key: const Key('unused_drive_bays_tray'),
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquircleIconBadge(
                icon: Icons.storage_rounded,
                color: colors.healthy,
                backgroundColor: colors.healthyContainer,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.unusedBaysTitle(unusedDisks.length),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.unusedBaysSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onCreatePool != null && !compact) ...[
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: onCreatePool,
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
                  label: Text(l10n.poolCreateAction),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final disk in unusedDisks)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: Key('unused_disk_slot_${disk.name}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _showUnusedDriveDetailModal(
                      context,
                      disk: disk,
                      onWipeDisk: onWipeDisk,
                    ),
                    child: Container(
                      width: compact ? 150 : 168,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.baySurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: disk.hasExportedZpool
                              ? colors.attention.withValues(alpha: 0.55)
                              : colors.cardBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: disk.hasExportedZpool
                                      ? colors.attention
                                      : colors.healthy,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  disk.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (disk.temperatureCelsius != null)
                                Text(
                                  '${disk.temperatureCelsius}°C',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${PoolDeckFormatters.formatBytes(disk.sizeBytes)}${disk.type != 'UNKNOWN' ? ' • ${disk.type}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            disk.hasExportedZpool
                                ? (AppLocalizations.of(context).bayOldZfsPoolWipeFirst((disk.exportedZpool).toString()))
                                : '${l10n.driveStatusUnused} • ${PoolDeckFormatters.shortSerial(disk.serial)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              color: disk.hasExportedZpool
                                  ? colors.attention
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: disk.hasExportedZpool
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                            ),
                          ),
                          // Only surface the inline yellow wipe button when the
                          // drive actually carries a stale exported ZFS pool
                          // signature. Clean blank drives stay calm and offer
                          // Quick Wipe inside the collapsed "Advanced
                          // Maintenance" section of Drive Hardware Details.
                          if (onWipeDisk != null && disk.hasExportedZpool) ...[
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              child: TextButton.icon(
                                key: Key('wipe_unused_disk_${disk.name}'),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  foregroundColor: colors.attention,
                                ),
                                onPressed: () => onWipeDisk!(disk),
                                icon: const Icon(
                                  Icons.cleaning_services_outlined,
                                  size: 13,
                                ),
                                label: Text(
                                  AppLocalizations.of(context).bayWipeOldPool,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (onCreatePool != null && compact) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onCreatePool,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
                label: Text(l10n.poolCreateAction),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Soft placeholder skeleton shown during the first dashboard snapshot fetch
/// (avoids jarring blank spinner flashes without running an infinite ticker).
class PoolDeckDashboardSkeleton extends StatelessWidget {
  const PoolDeckDashboardSkeleton({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final pad = compact ? 16.0 : 28.0;

    Widget bar({double? width, double height = 14, double radius = 8}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: colors.skeletonBase,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
    }

    return ListView(
      key: const Key('pooldeck_dashboard_skeleton'),
      padding: EdgeInsets.all(pad),
      children: [
        Container(
          height: 92,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.skeletonBase,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.skeletonHighlight,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 180,
                      height: 16,
                      decoration: BoxDecoration(
                        color: colors.skeletonHighlight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 260,
                      height: 12,
                      decoration: BoxDecoration(
                        color: colors.skeletonHighlight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PoolDeckHoverCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: compact ? 84 : 104,
                    height: compact ? 84 : 104,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.skeletonBase,
                        width: 10,
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(width: 140, height: 18),
                        const SizedBox(height: 10),
                        bar(width: 200, height: 13),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            bar(width: 84, height: 22, radius: 999),
                            bar(width: 96, height: 22, radius: 999),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: List.generate(
                  4,
                  (_) => bar(width: compact ? 136 : 154, height: 76, radius: 14),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DrivePowerAndLabelEditorCard extends StatefulWidget {
  const _DrivePowerAndLabelEditorCard({
    required this.disk,
    required this.deviceName,
  });

  final DiskDto disk;
  final String deviceName;

  @override
  State<_DrivePowerAndLabelEditorCard> createState() =>
      _DrivePowerAndLabelEditorCardState();
}

class _DrivePowerAndLabelEditorCardState
    extends State<_DrivePowerAndLabelEditorCard> {
  late String _standby;
  late String _apm;
  late final TextEditingController _descCtrl;

  static const _standbyOptions = [
    'ALWAYS ON',
    '5',
    '10',
    '20',
    '30',
    '60',
    '120',
    '180',
  ];

  static const _apmOptions = [
    'DISABLED',
    '1',
    '64',
    '127',
    '128',
    '192',
    '254',
  ];

  @override
  void initState() {
    super.initState();
    final curStandby = widget.disk.hddStandby.trim().toUpperCase();
    _standby = _standbyOptions.contains(curStandby) ? curStandby : 'ALWAYS ON';
    final curApm = widget.disk.advPowerMgmt.trim().toUpperCase();
    _apm = _apmOptions.contains(curApm) ? curApm : 'DISABLED';
    _descCtrl = TextEditingController(text: widget.disk.description);
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final spec = DiskUpdateSpec(
      identifier: widget.disk.replaceIdentifier,
      diskName: widget.deviceName,
      hddStandby: _standby,
      advPowerMgmt: _apm,
      description: _descCtrl.text.trim(),
    );
    final plan = vm.planUpdateDiskPower(spec: spec, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateDiskPower(spec),
      successMessage: AppLocalizations.of(context).baySavedPowerLabelSettingsFor((widget.deviceName).toString()),
    );
    if (ok && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SystemOpsViewModel>();
    final theme = Theme.of(context);
    return PoolDeckCollapsibleCard(
      key: Key('drive_power_edit_card_${widget.deviceName}'),
      headerKey: Key('drive_power_edit_header_${widget.deviceName}'),
      embedded: true,
      leadingIcon: Icons.power_settings_new_rounded,
      title: AppLocalizations.of(context).bayPowerStandbyBayLabel,
      summaryText: AppLocalizations.of(context).bayStandbyApm((_standby).toString(), (_apm).toString()),
      initiallyExpanded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: Key('drive_desc_input_${widget.deviceName}'),
            controller: _descCtrl,
            enabled: !vm.isReadOnlySession,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).bayDriveDescriptionBayLabel,
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: Key('drive_standby_dropdown_${widget.deviceName}'),
            initialValue: _standby,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).bayHddStandbyTimer,
              isDense: true,
            ),
            items: [
              for (final opt in _standbyOptions)
                DropdownMenuItem(
                  value: opt,
                  child: Text(
                    opt == 'ALWAYS ON'
                        ? (AppLocalizations.of(context).bayAlwaysOnRecommended)
                        : (AppLocalizations.of(context).bayAfterMin((opt).toString())),
                  ),
                ),
            ],
            onChanged: vm.isReadOnlySession
                ? null
                : (v) {
                    if (v != null) setState(() => _standby = v);
                  },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: Key('drive_apm_dropdown_${widget.deviceName}'),
            initialValue: _apm,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).bayAdvancedPowerManagementApm,
              isDense: true,
            ),
            items: [
              for (final opt in _apmOptions)
                DropdownMenuItem(
                  value: opt,
                  child: Text(
                    opt == 'DISABLED'
                        ? (AppLocalizations.of(context).bayDisabledDefault)
                        : 'Level $opt',
                  ),
                ),
            ],
            onChanged: vm.isReadOnlySession
                ? null
                : (v) {
                    if (v != null) setState(() => _apm = v);
                  },
          ),
          const SizedBox(height: 10),
          if (vm.isReadOnlySession)
            Text(
              AppLocalizations.of(context).bayLockedInReadOnlyMode,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                key: Key('drive_power_save_btn_${widget.deviceName}'),
                onPressed: vm.isBusy ? null : () => _save(context, vm),
                icon: const Icon(Icons.save_rounded, size: 16),
                label: Text(AppLocalizations.of(context).bayPreviewSave),
              ),
            ),
        ],
      ),
    );
  }
}
