import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/scrutiny_view_model.dart';
import 'package:provider/provider.dart';

/// Layer-2 Scrutiny read-only SMART / NVMe telemetry card embedded inside the
/// Drive Hardware Detail modal.
///
/// - When Scrutiny is linked & matches this drive: lazily loads per-drive deep
///   attributes (POH, power cycles, ATA 05/187/188/197/198 or NVMe wear bar,
///   available spare, media errors, TBW).
/// - When Scrutiny is not linked yet: offers a compact 1-tap button to bind a
///   custom/reverse-proxy Scrutiny URL without disturbing Layer-1 native health.
class ScrutinyDriveTelemetryCard extends StatefulWidget {
  const ScrutinyDriveTelemetryCard({
    super.key,
    required this.deviceName,
    this.disk,
  });

  final String deviceName;
  final DiskDto? disk;

  @override
  State<ScrutinyDriveTelemetryCard> createState() =>
      _ScrutinyDriveTelemetryCardState();
}

class _ScrutinyDriveTelemetryCardState
    extends State<ScrutinyDriveTelemetryCard> {
  String? _requestedDetailKey;

  void _ensureDetailsLoaded(
    ScrutinyViewModel vm,
    ScrutinyDeviceSummaryDto summary,
  ) {
    if (_requestedDetailKey == summary.detailKey) return;
    _requestedDetailKey = summary.detailKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(vm.loadDetails(summary));
    });
  }

  @override
  Widget build(BuildContext context) {
    final scrutinyVm = Provider.of<ScrutinyViewModel?>(context);
    if (scrutinyVm == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = context.semanticColors;

    final summary = scrutinyVm.matchSummaryForDisk(
      deviceName: widget.deviceName,
      disk: widget.disk,
    );

    if (summary == null) {
      return Container(
        key: const Key('drive_scrutiny_connect_card'),
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Row(
          children: [
            Icon(
              Icons.insights_rounded,
              size: 16,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                scrutinyVm.isConfigured && !scrutinyVm.isReachable
                    ? (AppLocalizations.of(context).stgScrutinyConfiguredButUnreachableUsing)
                    : (AppLocalizations.of(context).stgNoScrutinyInstanceDetectedLink),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: const Key('configure_scrutiny_url_btn'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: () => ScrutinyEndpointConfigDialog.show(context),
              child: Text(AppLocalizations.of(context).stgLinkUrl),
            ),
          ],
        ),
      );
    }

    _ensureDetailsLoaded(scrutinyVm, summary);
    final details = scrutinyVm.cachedDetailsFor(summary);
    final loadingDetails = scrutinyVm.isLoadingDetails(summary);

    final isCritical = (details?.hasCriticalSignal ?? false) ||
        summary.isSmartFailed;
    final isAttention = !isCritical &&
        ((details?.hasAttentionSignal ?? false) || summary.isScrutinyFailed);
    final accent = isCritical
        ? colors.critical
        : isAttention
            ? colors.attention
            : colors.healthy;
    final bg = isCritical
        ? colors.criticalContainer.withValues(alpha: 0.45)
        : isAttention
            ? colors.attentionContainer.withValues(alpha: 0.45)
            : colors.healthyContainer.withValues(alpha: 0.35);

    final statusLabel = switch (summary.healthStatus) {
      ScrutinyHealthStatus.passed => AppLocalizations.of(context).stgPassed,
      ScrutinyHealthStatus.failedSmart => AppLocalizations.of(context).stgSmartFailed,
      ScrutinyHealthStatus.failedScrutiny =>
        AppLocalizations.of(context).stgScrutinyWarn,
      ScrutinyHealthStatus.failedBoth => AppLocalizations.of(context).stgCritical,
    };

    Widget metricChip(String label, String value, {Color? color}) {
      final effectiveColor = color ?? theme.colorScheme.onSurface;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: color != null
                ? color.withValues(alpha: 0.48)
                : colors.cardBorder,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              value,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: effectiveColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const Key('drive_scrutiny_smart_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.48)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).stgScrutinyDeepSmart((summary.protocol).toString()),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              SoftBadgePill(label: statusLabel, color: accent),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              metricChip(
                AppLocalizations.of(context).stgPowerOn,
                AppLocalizations.of(context)
                    .resolveMessage(summary.powerOnDurationMessage),
              ),
              if (details?.powerCycleCount != null)
                metricChip(
                  AppLocalizations.of(context).stgPowerCycles,
                  '${details!.powerCycleCount}',
                ),
              if (summary.firmware.isNotEmpty)
                metricChip(AppLocalizations.of(context).stgFirmware, summary.firmware),
              if (details?.totalBytesWritten != null &&
                  details!.totalBytesWritten! > 0)
                metricChip(
                  AppLocalizations.of(context).stgTotalWritten,
                  PoolDeckFormatters.formatBytes(details.totalBytesWritten!),
                ),
            ],
          ),
          if (loadingDetails && details == null) ...[
            const SizedBox(height: 8),
            Text(
              AppLocalizations.of(context).stgLoadingDetailedSmartAttributes,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else if (details != null && summary.isNvme) ...[
            const SizedBox(height: 8),
            if (details.nvmeRemainingLifePercent != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).stgNvmeRemainingEnduranceUsed((details.nvmeRemainingLifePercent).toString(), (details.nvmePercentageUsed).toString()),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  key: const Key('scrutiny_nvme_wear_bar'),
                  value: (details.nvmeRemainingLifePercent! / 100.0)
                      .clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor:
                      theme.colorScheme.onSurface.withValues(alpha: 0.12),
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                ),
              ),
              const SizedBox(height: 6),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (details.nvmeAvailableSpare != null)
                  metricChip(
                    AppLocalizations.of(context).stgAvailableSpare,
                    '${details.nvmeAvailableSpare}%',
                    color: details.nvmeAvailableSpare! <=
                            details.effectiveAvailableSpareThreshold
                        ? colors.critical
                        : null,
                  ),
                if (details.nvmeMediaErrors != null)
                  metricChip(
                    AppLocalizations.of(context).stgMediaErrors,
                    '${details.nvmeMediaErrors}',
                    color: details.nvmeMediaErrors! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.nvmeCriticalWarning != null)
                  metricChip(
                    AppLocalizations.of(context).stgCriticalWarn,
                    '${details.nvmeCriticalWarning}',
                    color: details.nvmeCriticalWarning! != 0
                        ? colors.critical
                        : null,
                  ),
              ],
            ),
          ] else if (details != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (details.reallocatedSectors != null)
                  metricChip(
                    AppLocalizations.of(context).stg05Reallocated,
                    '${details.reallocatedSectors}',
                    color: details.reallocatedSectors! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.currentPendingSectors != null)
                  metricChip(
                    AppLocalizations.of(context).stgC5Pending,
                    '${details.currentPendingSectors}',
                    color: details.currentPendingSectors! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.offlineUncorrectable != null)
                  metricChip(
                    AppLocalizations.of(context).stgC6Uncorrectable,
                    '${details.offlineUncorrectable}',
                    color: details.offlineUncorrectable! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.reportedUncorrectable != null)
                  metricChip(
                    AppLocalizations.of(context).stgBbReportedUnc,
                    '${details.reportedUncorrectable}',
                    color: details.reportedUncorrectable! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.commandTimeout != null)
                  metricChip(
                    AppLocalizations.of(context).stgBcCmdTimeout,
                    '${details.commandTimeout}',
                    color: details.commandTimeout! > 0
                        ? colors.attention
                        : null,
                  ),
              ],
            ),
          ],
          if (details != null && details.anomalousAttributes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('scrutiny_anomalous_attrs_box'),
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: accent.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context).stgFlaggedScrutinyAttributes((details.anomalousAttributes.length).toString()),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final attr in details.anomalousAttributes) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        [
                          '• ${AppLocalizations.of(context).resolveMessage(attr.friendlyLabelMessage)}: ${attr.displayValue}',
                          if (attr.statusReason != null &&
                              attr.statusReason!.isNotEmpty)
                            attr.statusReason!,
                        ].join(' — '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: attr.isSmartFailed
                              ? colors.critical
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  scrutinyVm.isAutoDetected
                      ? (AppLocalizations.of(context).stgSourceAutoDetectedScrutinyRead)
                      : (AppLocalizations.of(context).stgSourceCustomScrutiny((scrutinyVm.activeEndpoint).toString())),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ),
              TextButton(
                key: const Key('configure_scrutiny_url_btn'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () => ScrutinyEndpointConfigDialog.show(context),
                child: Text(AppLocalizations.of(context).stgConfigure),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dialog allowing users to point PoolDeck at a custom/reverse-proxy Scrutiny
/// URL (or clear it back to zero-config TrueNAS app auto-discovery).
class ScrutinyEndpointConfigDialog extends StatefulWidget {
  const ScrutinyEndpointConfigDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const ScrutinyEndpointConfigDialog(),
    );
  }

  @override
  State<ScrutinyEndpointConfigDialog> createState() =>
      _ScrutinyEndpointConfigDialogState();
}

class _ScrutinyEndpointConfigDialogState
    extends State<ScrutinyEndpointConfigDialog> {
  late final TextEditingController _urlCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final scrutinyVm = context.read<ScrutinyViewModel>();
    final saved = scrutinyVm.nasRepository.activeProfile?.scrutinyBaseUrl ?? '';
    _urlCtrl = TextEditingController(text: saved);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final scrutinyVm = context.read<ScrutinyViewModel>();
    final apps =
        Provider.of<DashboardViewModel?>(context, listen: false)
            ?.snapshot
            ?.installedApps ??
        const <InstalledAppDto>[];
    final res = await scrutinyVm.saveCustomEndpoint(
      _urlCtrl.text.trim(),
      installedApps: apps,
    );
    if (!mounted) return;
    if (!res.ok && scrutinyVm.pendingCertChallenge != null) {
      final trusted = await showDialog<bool>(
        context: context,
        builder: (_) => TofuTrustDialog(
          certificate: scrutinyVm.pendingCertChallenge!,
          previousFingerprint: scrutinyVm.pendingCertExpectedFingerprint,
        ),
      );
      if (!mounted) return;
      if (trusted == true) {
        final retried = await scrutinyVm.acceptPendingCertificateAndRetry();
        if (!mounted) return;
        setState(() => _saving = false);
        if (retried) {
          Navigator.of(context).pop();
        } else {
          setState(() => _error = scrutinyVm.lastError);
        }
        return;
      }
      scrutinyVm.clearPendingCertChallenge();
    }
    setState(() => _saving = false);
    if (res.ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = res.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const Key('scrutiny_endpoint_config_dialog'),
      title: Text(
        AppLocalizations.of(context).stgConfigureScrutinyReadOnlyEndpoint,
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context).stgPooldeckAutoDiscoversScrutinyInstalled,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('scrutiny_url_field'),
              controller: _urlCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).stgScrutinyBaseUrl,
                hintText: AppLocalizations.of(context).scrutinyUrlHint,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              AppLocalizations.of(context).stgSecurityReadOnlyGetOnly,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const Key('scrutiny_url_error_text'),
                style: TextStyle(
                  color: theme.colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('scrutiny_url_save_btn'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(AppLocalizations.of(context).stgTestSave),
        ),
      ],
    );
  }
}
