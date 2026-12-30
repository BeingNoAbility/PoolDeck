import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/use_cases/disk_native_health_evaluator.dart';
import 'package:pooldeck/domain/use_cases/disk_replacement_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/storage/scrutiny_fusion_widgets.dart';
import 'package:pooldeck/ui/storage/time_machine_and_replace_wizards.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/storage/pool_capacity_bays_card.dart';

/// Opens the Drive Hardware, 24h Thermal & Scrutiny SMART detail sheet from
/// any screen (Storage bays or Desktop Overview Drive Health Mini Matrix).
void showDriveHardwareDetailModal(
  BuildContext context, {
  required String deviceName,
  DiskDto? disk,
  required String roleLabel,
  String status = 'ONLINE',
  bool needsReplacement = false,
  int readErrors = 0,
  int writeErrors = 0,
  int checksumErrors = 0,
  bool showIoErrors = true,
}) {
  showPoolDeckActionSheet<void>(
    context: context,
    desktopWidth: 540,
    builder: (_) => _DriveHardwareDetailDialog(
      deviceName: deviceName,
      disk: disk,
      roleLabel: roleLabel,
      status: status,
      needsReplacement: needsReplacement,
      readErrors: readErrors,
      writeErrors: writeErrors,
      checksumErrors: checksumErrors,
      showIoErrors: showIoErrors,
    ),
  );
}

void showDriveBayDetailModal(
  BuildContext context, {
  required PoolBayEntry bay,
  required String roleLabel,
}) {
  showDriveHardwareDetailModal(
    context,
    deviceName: bay.deviceName,
    disk: bay.disk,
    roleLabel: roleLabel,
    status: bay.status,
    needsReplacement: bay.needsReplacement,
    readErrors: bay.readErrors,
    writeErrors: bay.writeErrors,
    checksumErrors: bay.checksumErrors,
    showIoErrors: true,
  );
}

void showUnusedDriveDetailModal(
  BuildContext context, {
  required DiskDto disk,
  void Function(DiskDto disk)? onWipeDisk,
}) {
  showPoolDeckActionSheet<void>(
    context: context,
    desktopWidth: 540,
    builder: (sheetCtx) {
      final l10n = AppLocalizations.of(sheetCtx);
      return _DriveHardwareDetailDialog(
        deviceName: disk.name,
        disk: disk,
        roleLabel: disk.hasExportedZpool
            ? l10n.bayExportedZfsPoolDrive
            : l10n.bayUnusedStandbyDrive,
        status: disk.hasExportedZpool
            ? l10n.bayExportedPool(disk.exportedZpool.toString())
            : l10n.bayUnassigned,
        needsReplacement: false,
        readErrors: 0,
        writeErrors: 0,
        checksumErrors: 0,
        showIoErrors: false,
        onWipeDisk: onWipeDisk,
      );
    },
  );
}

class _DriveHardwareDetailDialog extends StatefulWidget {
  const _DriveHardwareDetailDialog({
    required this.deviceName,
    required this.disk,
    required this.roleLabel,
    required this.status,
    required this.needsReplacement,
    required this.readErrors,
    required this.writeErrors,
    required this.checksumErrors,
    required this.showIoErrors,
    this.onWipeDisk,
  });

  final String deviceName;
  final DiskDto? disk;
  final String roleLabel;
  final String status;
  final bool needsReplacement;
  final int readErrors;
  final int writeErrors;
  final int checksumErrors;
  final bool showIoErrors;
  final void Function(DiskDto disk)? onWipeDisk;

  @override
  State<_DriveHardwareDetailDialog> createState() =>
      _DriveHardwareDetailDialogState();
}

class _DriveHardwareDetailDialogState
    extends State<_DriveHardwareDetailDialog> {
  static const _healthEvaluator = DiskNativeHealthEvaluator();
  DiskThermalStatsDto? _thermalStats;
  bool _loadingThermal = false;
  List<AlertDto> _activeAlerts = const [];

  @override
  void initState() {
    super.initState();
    _loadDiagnostics();
  }

  void _loadDiagnostics() {
    DashboardViewModel? vm;
    try {
      vm = Provider.of<DashboardViewModel>(context, listen: false);
    } catch (_) {
      vm = null;
    }
    if (vm == null) return;

    _activeAlerts = vm.snapshot?.activeAlerts ?? const <AlertDto>[];

    if (!vm.sessionRepository.isConnected) return;
    _loadingThermal = true;
    unawaited(_fetchThermalStats(vm));
  }

  Future<void> _fetchThermalStats(DashboardViewModel vm) async {
    try {
      final stats = await vm.fetchDiskThermalStats(widget.deviceName);
      if (!mounted) return;
      setState(() {
        _thermalStats = stats;
        _loadingThermal = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingThermal = false;
      });
    }
  }

  String _formatStandby(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '—';
    final upper = trimmed.toUpperCase();
    if (upper == 'ALWAYS ON') {
      return AppLocalizations.of(context).bayAlwaysOnNoSpindown;
    }
    final mins = int.tryParse(trimmed);
    if (mins != null && mins > 0) {
      return AppLocalizations.of(context).bayStandbyAfterMin((mins).toString());
    }
    return trimmed;
  }

  String _formatApm(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '—';
    final upper = trimmed.toUpperCase();
    if (upper == 'DISABLED') {
      return AppLocalizations.of(context).bayDisabledMaxPerformance;
    }
    return trimmed;
  }

  Widget _buildDetailRow(
    BuildContext context,
    ThemeData theme,
    String label,
    String value, {
    bool mono = false,
    bool copyable = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFamily: mono ? 'monospace' : null,
                fontFamilyFallback: mono ? kPoolDeckMonoFontFallback : null,
              ),
            ),
          ),
          if (copyable && value.isNotEmpty && value != '—')
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: AppLocalizations.of(context).appWizCopy,
              icon: const Icon(Icons.copy_rounded, size: 16),
              onPressed: () => copyToClipboardWithFeedback(context, value),
            ),
        ],
      ),
    );
  }

  Widget _buildTempStatChip(
    ThemeData theme,
    PoolDeckSemanticColors colors,
    String label,
    double? value, {
    Color? accent,
  }) {
    final fg = accent ?? theme.colorScheme.onSurface;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value != null ? '${value.toStringAsFixed(1)}°C' : '—',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: fg,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSpecsRows(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    DiskDto? disk,
    DiskNativeHealthSummary nativeHealth,
  ) {
    final mediaBusParts = <String>[
      if (disk != null && disk.type != 'UNKNOWN') disk.type,
      if (disk != null && disk.bus.isNotEmpty) disk.bus,
      if (disk != null &&
          disk.subsystem.isNotEmpty &&
          disk.subsystem.toLowerCase() != disk.bus.toLowerCase())
        disk.subsystem.toUpperCase(),
    ];
    final rpmDisplay = disk == null
        ? '—'
        : disk.rotationRate != null
            ? '${disk.rotationRate} RPM'
            : (disk.type == 'SSD' ? l10n.baySolidStateNoSpindle : '—');
    final hasPowerMeta = disk != null &&
        (disk.transferMode.isNotEmpty ||
            disk.hddStandby.isNotEmpty ||
            disk.advPowerMgmt.isNotEmpty);

    return [
      _buildDetailRow(context, theme, l10n.bayVdevRole, widget.roleLabel),
      _buildDetailRow(
        context,
        theme,
        l10n.bayZfsStatus,
        l10n.localizeDiskStatus(widget.status),
      ),
      _buildDetailRow(
        context,
        theme,
        l10n.bayModel,
        (disk != null && disk.model.isNotEmpty) ? disk.model : '—',
      ),
      _buildDetailRow(
        context,
        theme,
        l10n.bayFullSerial,
        (disk != null && disk.serial.isNotEmpty) ? disk.serial : '—',
        mono: true,
        copyable: true,
      ),
      _buildDetailRow(
        context,
        theme,
        l10n.bayMediaBus,
        mediaBusParts.isNotEmpty ? mediaBusParts.join(' • ') : '—',
      ),
      _buildDetailRow(context, theme, l10n.baySpindleRpm, rpmDisplay),
      _buildDetailRow(
        context,
        theme,
        l10n.bayCapacity,
        (disk != null && disk.sizeBytes > 0)
            ? PoolDeckFormatters.formatBytes(disk.sizeBytes)
            : '—',
      ),
      _buildDetailRow(
        context,
        theme,
        l10n.bayTemperature,
        nativeHealth.temperatureCelsius != null
            ? l10n.bayCWarnCCritC(
                nativeHealth.temperatureCelsius.toString(),
                nativeHealth.thermalThresholds.warmC.toString(),
                nativeHealth.thermalThresholds.criticalC.toString(),
              )
            : l10n.bayNA,
      ),
      if (widget.showIoErrors)
        _buildDetailRow(
          context,
          theme,
          l10n.bayZfsIOErrors,
          l10n.driveIoErrorsSummary(
            widget.readErrors.toString(),
            widget.writeErrors.toString(),
            widget.checksumErrors.toString(),
          ),
          mono: true,
        ),
      if (hasPowerMeta) ...[
        const SizedBox(height: 8),
        Divider(height: 1, color: colors.cardBorder),
        const SizedBox(height: 8),
        Text(
          l10n.bayPowerBusPolicy,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 4),
        if (disk.transferMode.isNotEmpty)
          _buildDetailRow(context, theme, l10n.bayTransferMode, disk.transferMode),
        if (disk.hddStandby.isNotEmpty)
          _buildDetailRow(
            context,
            theme,
            l10n.bayHddStandby,
            _formatStandby(disk.hddStandby),
          ),
        if (disk.advPowerMgmt.isNotEmpty)
          _buildDetailRow(
            context,
            theme,
            l10n.bayAdvPowerMgmt,
            _formatApm(disk.advPowerMgmt),
          ),
      ],
    ];
  }

  Widget _buildThermalSection(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    DiskNativeHealthSummary nativeHealth,
  ) {
    return SizedBox(
      key: const Key('drive_thermal_stats_section'),
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.bay24HourThermalTelemetry,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          if (_thermalStats != null && _thermalStats!.hasRange)
            Row(
              children: [
                _buildTempStatChip(
                  theme,
                  colors,
                  l10n.bay24hMin,
                  _thermalStats!.minC,
                  accent: colors.healthy,
                ),
                const SizedBox(width: 8),
                _buildTempStatChip(
                  theme,
                  colors,
                  l10n.bay24hAvg,
                  _thermalStats!.avgC,
                ),
                const SizedBox(width: 8),
                _buildTempStatChip(
                  theme,
                  colors,
                  l10n.bay24hPeak,
                  _thermalStats!.maxC,
                  accent: (_thermalStats!.maxC ?? 0) >=
                          nativeHealth.thermalThresholds.criticalC
                      ? colors.critical
                      : (_thermalStats!.maxC ?? 0) >=
                              nativeHealth.thermalThresholds.warmC
                          ? colors.attention
                          : null,
                ),
              ],
            )
          else
            Text(
              _loadingThermal
                  ? l10n.bayFetching24hTemperatureHistory
                  : l10n.bayNo24hTemperatureAggregateRecorded,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNativeHealthCard(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    DiskNativeHealthSummary nativeHealth,
  ) {
    final combinedAlerts = nativeHealth.matchedAlertMessages;
    final healthColor = switch (nativeHealth.tier) {
      DiskNativeHealthTier.critical => colors.critical,
      DiskNativeHealthTier.attention => colors.attention,
      DiskNativeHealthTier.healthy => colors.healthy,
    };
    final healthBg = switch (nativeHealth.tier) {
      DiskNativeHealthTier.critical =>
        colors.criticalContainer.withValues(alpha: 0.72),
      DiskNativeHealthTier.attention =>
        colors.attentionContainer.withValues(alpha: 0.72),
      DiskNativeHealthTier.healthy =>
        colors.healthyContainer.withValues(alpha: 0.45),
    };
    return Container(
      key: const Key('drive_native_health_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: healthBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: healthColor.withValues(alpha: 0.48)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                nativeHealth.tier == DiskNativeHealthTier.healthy
                    ? Icons.verified_outlined
                    : Icons.health_and_safety_rounded,
                size: 16,
                color: healthColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.bayNativeDiskHealth(
                    l10n.resolveMessage(nativeHealth.shortBadgeMessage),
                  ),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: healthColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.resolveMessage(nativeHealth.headlineMessage),
            style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (combinedAlerts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              key: const Key('drive_detail_alerts_banner'),
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final msg in combinedAlerts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        '• ${l10n.localizeAlertText(rawText: msg)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            l10n.bayAggregatedFromOfficialTruenasTelemetry,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdvancedWipeCard(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    DiskDto disk,
  ) =>
      PoolDeckCollapsibleCard(
        key: Key('drive_detail_advanced_${widget.deviceName}'),
        headerKey: Key('drive_detail_advanced_header_${widget.deviceName}'),
        leadingIcon: Icons.build_circle_outlined,
        accentColor: colors.attention,
        accentBackgroundColor: colors.attentionContainer,
        title: l10n.bayAdvancedMaintenance,
        subtitle: l10n.bayOnlyNeededWhenRepurposingDrives,
        initiallyExpanded: false,
        embedded: true,
        headerPadding: const EdgeInsets.all(12),
        contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.bayQuickWipeClearsPartitionTables,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: Key('wipe_unused_disk_detail_${widget.deviceName}'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.attention,
                side: BorderSide(color: colors.attention.withValues(alpha: 0.65)),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                widget.onWipeDisk!(disk);
              },
              icon: const Icon(Icons.cleaning_services_outlined, size: 16),
              label: Text(l10n.bayQuickWipeUnusedDrive),
            ),
          ],
        ),
      );

  FaultyDiskCandidate? _findReplacementCandidate(DashboardViewModel? vm) {
    if (!widget.needsReplacement || vm == null) return null;
    final targetDev = widget.deviceName.trim().toLowerCase();
    final targetSerial = widget.disk?.serial.trim().toUpperCase() ?? '';
    for (final pool in vm.snapshot?.pools ?? const []) {
      for (final c in vm.faultyDisksForPool(pool.dto.id)) {
        final cDev = c.displayDeviceName.trim().toLowerCase();
        final cDiskName = (c.member.diskName ?? '').trim().toLowerCase();
        final cGuid = c.member.guid.trim().toLowerCase();
        if (cDev == targetDev ||
            cDiskName == targetDev ||
            cGuid == targetDev ||
            (targetSerial.isNotEmpty &&
                c.serialLast6.isNotEmpty &&
                targetSerial.endsWith(c.serialLast6.toUpperCase()))) {
          return c;
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final disk = widget.disk;
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    final dashVm = Provider.of<DashboardViewModel?>(context);
    final scrutinyVm = Provider.of<ScrutinyViewModel?>(context);
    final replacementCandidate = _findReplacementCandidate(dashVm);
    final canReplace =
        SessionAccessPolicy.of(context).canWrite(const ['pool.replace']);
    final scrutinySummary = scrutinyVm?.matchSummaryForDisk(
      deviceName: widget.deviceName,
      disk: disk,
    );
    final scrutinyDetails = scrutinySummary != null
        ? scrutinyVm?.cachedDetailsFor(scrutinySummary)
        : null;
    final nativeHealth = _healthEvaluator.evaluate(
      deviceName: widget.deviceName,
      vdevStatus: widget.status,
      readErrors: widget.readErrors,
      writeErrors: widget.writeErrors,
      checksumErrors: widget.checksumErrors,
      disk: disk,
      activeAlerts: _activeAlerts,
      extraThermalAlertMessages: _thermalStats?.alertMessages ?? const [],
      scrutinySummary: scrutinySummary,
      scrutinyDetails: scrutinyDetails,
    );

    return KeyedSubtree(
      key: Key('drive_bay_detail_dialog_${widget.deviceName}'),
      child: PoolDeckSheetScaffold(
        icon: widget.needsReplacement
            ? Icons.disc_full_rounded
            : Icons.storage_rounded,
        iconColor:
            widget.needsReplacement ? colors.critical : theme.colorScheme.primary,
        title: l10n.bayDriveHardwareDetails(widget.deviceName),
        accessScope: SheetAccessScope.readOnlyInspect,
        subtitle: widget.roleLabel,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ..._buildSpecsRows(context, l10n, theme, colors, disk, nativeHealth),
            const SizedBox(height: 10),
            Divider(height: 1, color: colors.cardBorder),
            const SizedBox(height: 10),
            _buildThermalSection(l10n, theme, colors, nativeHealth),
            const SizedBox(height: 10),
            _buildNativeHealthCard(l10n, theme, colors, nativeHealth),
            const SizedBox(height: 10),
            ScrutinyDriveTelemetryCard(deviceName: widget.deviceName, disk: disk),
            if (disk != null &&
                Provider.of<SystemOpsViewModel?>(context, listen: false) !=
                    null) ...[
              const SizedBox(height: 12),
              DrivePowerAndLabelEditorCard(
                disk: disk,
                deviceName: widget.deviceName,
              ),
            ],
            if (widget.onWipeDisk != null && disk != null) ...[
              const SizedBox(height: 12),
              _buildAdvancedWipeCard(context, l10n, theme, colors, disk),
            ],
          ],
        ),
        actions: [
          if (widget.needsReplacement && replacementCandidate != null)
            if (replacementCandidate.poolIsReadOnly)
              OutlinedButton.icon(
                key: const Key('drive_detail_replace_native_btn'),
                onPressed: () => dashVm?.openNativeWebUi(
                  replacementCandidate.nativeWebUiUri,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(l10n.actionOpenNative),
              )
            else
              FilledButton.icon(
                key: const Key('drive_detail_replace_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.criticalFill,
                  foregroundColor: colors.onCriticalFill,
                ),
                onPressed: !canReplace
                    ? null
                    : () async {
                        final rootNav = Navigator.of(context, rootNavigator: true);
                        final hostCtx = rootNav.context;
                        final messenger = ScaffoldMessenger.maybeOf(hostCtx);
                        final successMsg = l10n.replaceSuccessBanner(
                          replacementCandidate.poolName,
                        );
                        Navigator.of(context).pop();
                        final replaced = await showPoolDeckActionSheet<bool>(
                          context: hostCtx,
                          desktopWidth: 580,
                          builder: (_) => DiskReplacementWizardDialog(
                            candidate: replacementCandidate,
                          ),
                        );
                        if (replaced == true && hostCtx.mounted) {
                          messenger?.showSnackBar(
                            SnackBar(content: Text(successMsg)),
                          );
                        }
                      },
                icon: const Icon(Icons.build_circle_outlined, size: 18),
                label: Text(l10n.faultyDriveReplaceAction),
              ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.uiClose),
          ),
        ],
      ),
    );
  }
}

