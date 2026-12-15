import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/scrutiny_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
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

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
                    ? (isZh
                        ? '已配置 Scrutiny 但暂不可达（已回退原生遥测）'
                        : 'Scrutiny configured but unreachable (using native telemetry)')
                    : (isZh
                        ? '未检测到 Scrutiny 实例；若已独立部署或经反代暴露，可手动关联只读地址查看 05/C5/C6 与 NVMe 寿命。'
                        : 'No Scrutiny instance detected. Link a custom/LAN Scrutiny URL to view POH, 05/C5/C6 & NVMe wear.'),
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
              child: Text(isZh ? '关联地址' : 'Link URL'),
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
      ScrutinyHealthStatus.passed => isZh ? 'SMART 正常' : 'Passed',
      ScrutinyHealthStatus.failedSmart => isZh ? 'SMART 故障' : 'SMART Failed',
      ScrutinyHealthStatus.failedScrutiny =>
        isZh ? 'Scrutiny 预警' : 'Scrutiny Warn',
      ScrutinyHealthStatus.failedBoth => isZh ? '双重高危' : 'Critical',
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
                fontSize: 10.5,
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
                  isZh
                      ? 'Scrutiny 深度 SMART 遥测 (${summary.protocol})'
                      : 'Scrutiny Deep SMART (${summary.protocol})',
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
                isZh ? '通电时长' : 'Power-On',
                summary.formatPowerOnHours(isZh: isZh),
              ),
              if (details?.powerCycleCount != null)
                metricChip(
                  isZh ? '通电次数' : 'Power Cycles',
                  '${details!.powerCycleCount}',
                ),
              if (summary.firmware.isNotEmpty)
                metricChip(isZh ? '固件' : 'Firmware', summary.firmware),
              if (details?.totalBytesWritten != null &&
                  details!.totalBytesWritten! > 0)
                metricChip(
                  isZh ? '累计写入 (TBW)' : 'Total Written',
                  PoolDeckFormatters.formatBytes(details.totalBytesWritten!),
                ),
            ],
          ),
          if (loadingDetails && details == null) ...[
            const SizedBox(height: 8),
            Text(
              isZh ? '正在拉取完整 SMART 属性明细…' : 'Loading detailed SMART attributes…',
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
                      isZh
                          ? 'NVMe 预估剩余寿命：${details.nvmeRemainingLifePercent}%（已用 ${details.nvmePercentageUsed}%）'
                          : 'NVMe Remaining Endurance: ${details.nvmeRemainingLifePercent}% (${details.nvmePercentageUsed}% used)',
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
                    isZh ? '可用冗余块' : 'Available Spare',
                    '${details.nvmeAvailableSpare}%',
                    color: details.nvmeAvailableSpare! <=
                            details.effectiveAvailableSpareThreshold
                        ? colors.critical
                        : null,
                  ),
                if (details.nvmeMediaErrors != null)
                  metricChip(
                    isZh ? '介质校验错误' : 'Media Errors',
                    '${details.nvmeMediaErrors}',
                    color: details.nvmeMediaErrors! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.nvmeCriticalWarning != null)
                  metricChip(
                    isZh ? '严重警告位' : 'Critical Warn',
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
                    isZh ? '05 重映射扇区' : '05 Reallocated',
                    '${details.reallocatedSectors}',
                    color: details.reallocatedSectors! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.currentPendingSectors != null)
                  metricChip(
                    isZh ? 'C5 待映射扇区' : 'C5 Pending',
                    '${details.currentPendingSectors}',
                    color: details.currentPendingSectors! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.offlineUncorrectable != null)
                  metricChip(
                    isZh ? 'C6 无法修正' : 'C6 Uncorrectable',
                    '${details.offlineUncorrectable}',
                    color: details.offlineUncorrectable! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.reportedUncorrectable != null)
                  metricChip(
                    isZh ? 'BB 报告不可纠错' : 'BB Reported Unc.',
                    '${details.reportedUncorrectable}',
                    color: details.reportedUncorrectable! > 0
                        ? colors.critical
                        : null,
                  ),
                if (details.commandTimeout != null)
                  metricChip(
                    isZh ? 'BC 指令超时' : 'BC Cmd Timeout',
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
                    isZh
                        ? 'Scrutiny 标记的异常属性 (${details.anomalousAttributes.length})'
                        : 'Flagged Scrutiny Attributes (${details.anomalousAttributes.length})',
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
                          '• ${attr.friendlyLabel(isZh: isZh)}: ${attr.displayValue}',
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
                      ? (isZh
                          ? '数据源：自动发现本机 Scrutiny 只读 API'
                          : 'Source: Auto-detected Scrutiny read-only API')
                      : (isZh
                          ? '数据源：自定义 Scrutiny (${scrutinyVm.activeEndpoint})'
                          : 'Source: Custom Scrutiny (${scrutinyVm.activeEndpoint})'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10.5,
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
                child: Text(isZh ? '更改地址' : 'Configure'),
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
    setState(() => _saving = false);
    if (res.ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = res.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    return AlertDialog(
      key: const Key('scrutiny_endpoint_config_dialog'),
      title: Text(
        isZh ? '配置 Scrutiny 只读数据源' : 'Configure Scrutiny Read-Only Endpoint',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isZh
                  ? 'PoolDeck 默认会自动发现本机已安装的 Scrutiny 应用。若 Scrutiny 部署在自定义端口或反代 HTTPS，请填写基础地址（留空则恢复自动发现）：'
                  : 'PoolDeck auto-discovers Scrutiny installed on this TrueNAS. Enter a custom LAN or HTTPS URL below (leave blank to auto-discover):',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('scrutiny_url_field'),
              controller: _urlCtrl,
              decoration: InputDecoration(
                labelText: isZh ? 'Scrutiny 基础地址' : 'Scrutiny Base URL',
                hintText: 'http://192.168.1.50:30080 或 https://scrutiny.home.arpa',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isZh
                  ? '安全策略：纯只读 GET 请求；HTTPS 遵循 TOFU 证书校验；明文 HTTP 仅限局域网 / Tailscale 地址。'
                  : 'Security: Read-only GET only; HTTPS enforces TOFU pinning; plaintext HTTP restricted to LAN/Tailscale hosts.',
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
          child: Text(isZh ? '取消' : 'Cancel'),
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
              : Text(isZh ? '测试并保存' : 'Test & Save'),
        ),
      ],
    );
  }
}
