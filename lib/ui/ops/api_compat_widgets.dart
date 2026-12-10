import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Displays an automatic high-contrast lock notice whenever runtime
/// `core.get_methods` schema introspection detected breaking API changes
/// (removed method, new required param without default, or type/enum break)
/// on the connected TrueNAS version for [domain] or [methods].
class ApiCompatLockBanner extends StatelessWidget {
  const ApiCompatLockBanner({
    super.key,
    this.domain,
    this.methods,
    this.nativeWebUiPath,
  });

  final String? domain;
  final Iterable<String>? methods;
  final String? nativeWebUiPath;

  @override
  Widget build(BuildContext context) {
    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    if (compat == null || !compat.isInspected) return const SizedBox.shrink();

    final locked = methods != null
        ? compat.lockedReportsForMethods(methods!)
        : (domain != null
            ? compat.lockedReportsForDomain(domain!)
            : const <ApiMethodCompatReport>[]);
    if (locked.isEmpty) return const SizedBox.shrink();

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    final ver = compat.summary.serverVersion.isNotEmpty
        ? compat.summary.serverVersion
        : 'TrueNAS';
    final fallbackPath = nativeWebUiPath ?? locked.first.nativeWebUiPath;

    return Container(
      key: const Key('api_compat_lock_banner'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.criticalContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.critical, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.gpp_maybe_rounded, color: colors.critical, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isZh
                      ? 'API 版本变动防误写保护（已自动置灰加锁 ${locked.length} 个接口）'
                      : 'API Schema Drift Guard (${locked.length} write RPC(s) auto-locked)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.critical,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isZh
                ? '本机运行的 $ver 与当前 PoolDeck 客户端存在破坏性接口参数变动，为防止向 NAS 发送异常参数，对应写入操作已自动置灰加锁：'
                : 'Breaking schema differences were detected on $ver; affected write actions are locked to prevent malformed requests:',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          ...locked.take(4).map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '• ${r.method}: ${r.reasons.join("; ")}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
          if (dash != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('api_compat_open_native_btn'),
                onPressed: () {
                  final ep = dash.repository.activeEndpoint;
                  final targetUri = (ep != null && fallbackPath != null)
                      ? ep.nativeWebUiUri.resolve(fallbackPath)
                      : null;
                  dash.openNativeWebUi(targetUri);
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: Text(
                  isZh ? '前往原版 TrueNAS WebUI 操作' : 'Open Native TrueNAS WebUI',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Interactive collapsible card showing the live `core.get_methods` API
/// compatibility audit matrix for the connected TrueNAS appliance.
///
/// Mounted inside System Ops -> General (`/system?tab=general`).
class ApiCompatibilityMatrixCard extends StatefulWidget {
  const ApiCompatibilityMatrixCard({super.key});

  @override
  State<ApiCompatibilityMatrixCard> createState() =>
      _ApiCompatibilityMatrixCardState();
}

class _ApiCompatibilityMatrixCardState
    extends State<ApiCompatibilityMatrixCard> {
  String _filter = 'all'; // all | locked | notice | compatible

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final compat =
          Provider.of<ApiCompatibilityViewModel?>(context, listen: false);
      if (compat != null && !compat.isInspected && !compat.inspecting) {
        compat.inspectConnectedServer();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    if (compat == null) return const SizedBox.shrink();

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final summary = compat.summary;

    final badgeColor = !summary.isInspected
        ? theme.colorScheme.onSurfaceVariant
        : (summary.incompatibleCount > 0
            ? colors.critical
            : (summary.noticeCount > 0 ? colors.attention : colors.healthy));

    final badgeText = compat.inspecting
        ? (isZh ? '检测中…' : 'Scanning…')
        : (!summary.isInspected
            ? (isZh ? '未核验' : 'Pending')
            : (summary.incompatibleCount > 0
                ? (isZh
                    ? '已锁定 ${summary.incompatibleCount} 项'
                    : '${summary.incompatibleCount} Locked')
                : (isZh ? '全部兼容' : 'Compatible')));

    final filtered = summary.reports.where((r) {
      switch (_filter) {
        case 'locked':
          return r.severity == ApiCompatSeverity.incompatible;
        case 'notice':
          return r.severity == ApiCompatSeverity.notice;
        case 'compatible':
          return r.severity == ApiCompatSeverity.compatible;
        default:
          return true;
      }
    }).toList(growable: false);

    return PoolDeckCollapsibleCard(
      headerKey: const Key('api_compat_matrix_card_header'),
      leadingIcon: Icons.rule_folder_outlined,
      title: isZh
          ? '本机 API 版本兼容性自检 (core.get_methods)'
          : 'Live TrueNAS API Compatibility Matrix',
      summaryText: summary.isInspected
          ? (isZh
              ? '${summary.serverVersion} · 兼容 ${summary.compatibleCount} / 提醒 ${summary.noticeCount} / 已加锁 ${summary.incompatibleCount}（纯本地零外网）'
              : '${summary.serverVersion} · ${summary.compatibleCount} OK / ${summary.noticeCount} Notice / ${summary.incompatibleCount} Locked (100% local)')
          : (isZh
              ? '连接后自动对比本机实时 JSON Schema，遇破坏性变更自动置灰加锁防误写'
              : 'Introspects your connected TrueNAS JSON Schema locally and auto-locks breaking write RPCs'),
      accentColor: badgeColor,
      initiallyExpanded: summary.incompatibleCount > 0,
      trailingBadge: SoftBadgePill(label: badgeText, color: badgeColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    key: const Key('api_compat_filter_all'),
                    label: Text(
                      isZh
                          ? '全部 (${summary.totalTracked})'
                          : 'All (${summary.totalTracked})',
                    ),
                    selected: _filter == 'all',
                    onSelected: (_) => setState(() => _filter = 'all'),
                  ),
                  ChoiceChip(
                    key: const Key('api_compat_filter_locked'),
                    label: Text(
                      isZh
                          ? '不兼容已锁 (${summary.incompatibleCount})'
                          : 'Locked (${summary.incompatibleCount})',
                    ),
                    selected: _filter == 'locked',
                    onSelected: (_) => setState(() => _filter = 'locked'),
                  ),
                  ChoiceChip(
                    label: Text(
                      isZh
                          ? '提醒 (${summary.noticeCount})'
                          : 'Notice (${summary.noticeCount})',
                    ),
                    selected: _filter == 'notice',
                    onSelected: (_) => setState(() => _filter = 'notice'),
                  ),
                  ChoiceChip(
                    label: Text(
                      isZh
                          ? '兼容 (${summary.compatibleCount})'
                          : 'Compatible (${summary.compatibleCount})',
                    ),
                    selected: _filter == 'compatible',
                    onSelected: (_) => setState(() => _filter = 'compatible'),
                  ),
                ],
              ),
              OutlinedButton.icon(
                key: const Key('api_compat_rescan_btn'),
                onPressed: compat.inspecting
                    ? null
                    : () => compat.inspectConnectedServer(force: true),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(isZh ? '重新核验本机 Schema' : 'Re-scan Schema'),
              ),
            ],
          ),
          if (summary.inspectionError != null) ...[
            const SizedBox(height: 10),
            Text(
              isZh
                  ? '最近一次核验未完成：${summary.inspectionError}'
                  : 'Last scan error: ${summary.inspectionError}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            Text(
              isZh ? '当前筛选条件下无记录。' : 'No methods match the selected filter.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...filtered.map((r) {
              final c = switch (r.severity) {
                ApiCompatSeverity.compatible => colors.healthy,
                ApiCompatSeverity.notice => colors.attention,
                ApiCompatSeverity.incompatible => colors.critical,
              };
              final icon = switch (r.severity) {
                ApiCompatSeverity.compatible => Icons.check_circle_outline_rounded,
                ApiCompatSeverity.notice => Icons.info_outline_rounded,
                ApiCompatSeverity.incompatible => Icons.lock_rounded,
              };
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: r.severity == ApiCompatSeverity.incompatible
                        ? colors.critical.withValues(alpha: 0.5)
                        : colors.cardBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 16, color: c),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            r.method,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SoftBadgePill(label: r.domain, color: c),
                      ],
                    ),
                    if (r.reasons.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        r.reasons.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
