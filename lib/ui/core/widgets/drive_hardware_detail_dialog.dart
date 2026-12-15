part of 'pool_capacity_bays_card.dart';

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

void _showDriveBayDetailModal(
  BuildContext context, {
  required _PoolBayEntry bay,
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

void _showUnusedDriveDetailModal(
  BuildContext context, {
  required DiskDto disk,
  void Function(DiskDto disk)? onWipeDisk,
}) {
  showPoolDeckActionSheet<void>(
    context: context,
    desktopWidth: 540,
    builder: (_) => _DriveHardwareDetailDialog(
      deviceName: disk.name,
      disk: disk,
      roleLabel: disk.hasExportedZpool
          ? (AppLocalizations.of(context).bayExportedZfsPoolDrive)
          : (AppLocalizations.of(context).bayUnusedStandbyDrive),
      status: disk.hasExportedZpool
          ? (AppLocalizations.of(context).bayExportedPool((disk.exportedZpool).toString()))
          : (AppLocalizations.of(context).bayUnassigned),
      needsReplacement: false,
      readErrors: 0,
      writeErrors: 0,
      checksumErrors: 0,
      showIoErrors: false,
      onWipeDisk: onWipeDisk,
    ),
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

    if (!vm.repository.isConnected) return;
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

  String _formatStandby(String raw, bool isZh) {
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

  String _formatApm(String raw, bool isZh) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '—';
    final upper = trimmed.toUpperCase();
    if (upper == 'DISABLED') {
      return AppLocalizations.of(context).bayDisabledMaxPerformance;
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final disk = widget.disk;
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    Widget row(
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
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: AppLocalizations.of(context).appWizCopy,
                icon: const Icon(Icons.copy_rounded, size: 15),
                onPressed: () => Clipboard.setData(ClipboardData(text: value)),
              ),
          ],
        ),
      );
    }

    Widget tempStatChip(String label, double? value, {Color? accent}) {
      final fg = accent ?? theme.colorScheme.onSurface;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.45),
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
            : (disk.type == 'SSD'
                ? (AppLocalizations.of(context).baySolidStateNoSpindle)
                : '—');

    final scrutinyVm = Provider.of<ScrutinyViewModel?>(context);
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

    final hasPowerMeta = disk != null &&
        (disk.transferMode.isNotEmpty ||
            disk.hddStandby.isNotEmpty ||
            disk.advPowerMgmt.isNotEmpty);

    return KeyedSubtree(
      key: Key('drive_bay_detail_dialog_${widget.deviceName}'),
      child: PoolDeckSheetScaffold(
        icon: widget.needsReplacement
            ? Icons.disc_full_rounded
            : Icons.storage_rounded,
        iconColor: widget.needsReplacement
            ? colors.critical
            : theme.colorScheme.primary,
        title: AppLocalizations.of(context).bayDriveHardwareDetails((widget.deviceName).toString()),
        subtitle: widget.roleLabel,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
              row(AppLocalizations.of(context).bayVdevRole, widget.roleLabel),
              row(
                AppLocalizations.of(context).bayZfsStatus,
                AppLocalizations.of(context).localizeDiskStatus(
                  widget.status,
                ),
              ),
              row(
                AppLocalizations.of(context).bayModel,
                (disk != null && disk.model.isNotEmpty) ? disk.model : '—',
              ),
              row(
                AppLocalizations.of(context).bayFullSerial,
                (disk != null && disk.serial.isNotEmpty) ? disk.serial : '—',
                mono: true,
                copyable: true,
              ),
              row(
                AppLocalizations.of(context).bayMediaBus,
                mediaBusParts.isNotEmpty ? mediaBusParts.join(' • ') : '—',
              ),
              row(AppLocalizations.of(context).baySpindleRpm, rpmDisplay),
              row(
                AppLocalizations.of(context).bayCapacity,
                (disk != null && disk.sizeBytes > 0)
                    ? PoolDeckFormatters.formatBytes(disk.sizeBytes)
                    : '—',
              ),
              row(
                AppLocalizations.of(context).bayTemperature,
                nativeHealth.temperatureCelsius != null
                    ? (AppLocalizations.of(context).bayCWarnCCritC((nativeHealth.temperatureCelsius).toString(), (nativeHealth.thermalThresholds.warmC).toString(), (nativeHealth.thermalThresholds.criticalC).toString()))
                    : (AppLocalizations.of(context).bayNA),
              ),
              if (widget.showIoErrors)
                row(
                  AppLocalizations.of(context).bayZfsIOErrors,
                  'Read: ${widget.readErrors}  •  Write: ${widget.writeErrors}  •  Checksum: ${widget.checksumErrors}',
                  mono: true,
                ),
              if (hasPowerMeta) ...[
                const SizedBox(height: 8),
                Divider(height: 1, color: colors.cardBorder),
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context).bayPowerBusPolicy,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                if (disk.transferMode.isNotEmpty)
                  row(AppLocalizations.of(context).bayTransferMode, disk.transferMode),
                if (disk.hddStandby.isNotEmpty)
                  row(
                    AppLocalizations.of(context).bayHddStandby,
                    _formatStandby(disk.hddStandby, isZh),
                  ),
                if (disk.advPowerMgmt.isNotEmpty)
                  row(
                    AppLocalizations.of(context).bayAdvPowerMgmt,
                    _formatApm(disk.advPowerMgmt, isZh),
                  ),
              ],
              const SizedBox(height: 10),
              Divider(height: 1, color: colors.cardBorder),
              const SizedBox(height: 10),
              SizedBox(
                key: const Key('drive_thermal_stats_section'),
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context).bay24HourThermalTelemetry,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_thermalStats != null && _thermalStats!.hasRange)
                      Row(
                        children: [
                          tempStatChip(
                            AppLocalizations.of(context).bay24hMin,
                            _thermalStats!.minC,
                            accent: colors.healthy,
                          ),
                          const SizedBox(width: 8),
                          tempStatChip(
                            AppLocalizations.of(context).bay24hAvg,
                            _thermalStats!.avgC,
                          ),
                          const SizedBox(width: 8),
                          tempStatChip(
                            AppLocalizations.of(context).bay24hPeak,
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
                    else if (_loadingThermal)
                      Text(
                        AppLocalizations.of(context).bayFetching24hTemperatureHistory,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Text(
                        AppLocalizations.of(context).bayNo24hTemperatureAggregateRecorded,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                key: const Key('drive_native_health_card'),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: healthBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: healthColor.withValues(alpha: 0.48),
                  ),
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
                            AppLocalizations.of(context).bayNativeDiskHealth((AppLocalizations.of(context).resolveMessage(nativeHealth.shortBadgeMessage)).toString()),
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
                      AppLocalizations.of(context)
                          .resolveMessage(nativeHealth.headlineMessage),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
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
                                  '• $msg',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      AppLocalizations.of(context).bayAggregatedFromOfficialTruenasTelemetry,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ScrutinyDriveTelemetryCard(
                deviceName: widget.deviceName,
                disk: disk,
              ),
              if (disk != null &&
                  Provider.of<SystemOpsViewModel?>(context, listen: false) !=
                      null) ...[
                const SizedBox(height: 12),
                _DrivePowerAndLabelEditorCard(
                  disk: disk,
                  deviceName: widget.deviceName,
                ),
              ],
              if (widget.onWipeDisk != null && disk != null) ...[
                const SizedBox(height: 12),
                PoolDeckCollapsibleCard(
                  key: Key('drive_detail_advanced_${widget.deviceName}'),
                  headerKey:
                      Key('drive_detail_advanced_header_${widget.deviceName}'),
                  leadingIcon: Icons.build_circle_outlined,
                  accentColor: colors.attention,
                  accentBackgroundColor: colors.attentionContainer,
                  title: AppLocalizations.of(context).bayAdvancedMaintenance,
                  subtitle: AppLocalizations.of(context).bayOnlyNeededWhenRepurposingDrives,
                  initiallyExpanded: false,
                  embedded: true,
                  headerPadding: const EdgeInsets.all(12),
                  contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocalizations.of(context).bayQuickWipeClearsPartitionTables,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: Key('wipe_unused_disk_detail_${widget.deviceName}'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.attention,
                          side: BorderSide(
                            color: colors.attention.withValues(alpha: 0.65),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onWipeDisk!(disk);
                        },
                        icon: const Icon(
                          Icons.cleaning_services_outlined,
                          size: 16,
                        ),
                        label: Text(
                          AppLocalizations.of(context).bayQuickWipeUnusedDrive,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppLocalizations.of(context).uiClose),
          ),
        ],
      ),
    );
  }
}

