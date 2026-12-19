import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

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
                  AppLocalizations.of(context).opsApiSchemaDriftGuardWrite((locked.length).toString()),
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
            AppLocalizations.of(context).opsBreakingSchemaDifferencesWereDetected((ver).toString()),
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
                  final ep = dash.sessionRepository.activeEndpoint;
                  final targetUri = (ep != null && fallbackPath != null)
                      ? ep.nativeWebUiUri.resolve(fallbackPath)
                      : null;
                  dash.openNativeWebUi(targetUri);
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: Text(
                  AppLocalizations.of(context).opsOpenNativeTruenasWebui,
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

    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final summary = compat.summary;

    final badgeColor = !summary.isInspected
        ? theme.colorScheme.onSurfaceVariant
        : (summary.incompatibleCount > 0
            ? colors.critical
            : (summary.noticeCount > 0 ? colors.attention : colors.healthy));

    final hasDelegatedWrites = summary.isRbacFiltered &&
        summary.reports.any(
          (r) => r.isWrite && r.severity == ApiCompatSeverity.compatible,
        );

    final badgeText = compat.inspecting
        ? l10n.opsScanning
        : (!summary.isInspected
            ? l10n.opsPending
            : (summary.incompatibleCount > 0
                ? l10n.opsLocked(summary.incompatibleCount.toString())
                : (summary.isRbacFiltered && summary.rbacRestrictedCount > 0
                    ? (hasDelegatedWrites
                        ? l10n.opsRbacScopedOk
                        : l10n.opsRoScopeOk)
                    : l10n.opsCompatible)));

    final filtered = summary.reports.where((r) {
      return switch (_filter) {
        'locked' => r.severity == ApiCompatSeverity.incompatible,
        'rbac' => r.severity == ApiCompatSeverity.rbacRestricted,
        'notice' => r.severity == ApiCompatSeverity.notice,
        'compatible' => r.severity == ApiCompatSeverity.compatible,
        _ => true,
      };
    }).toList(growable: false);

    final summaryLine = summary.isInspected
        ? (summary.isRbacFiltered && summary.rbacRestrictedCount > 0
            ? l10n.opsOkRbacHiddenLockedRead(
                summary.serverVersion,
                summary.compatibleCount.toString(),
                summary.rbacRestrictedCount.toString(),
                summary.incompatibleCount.toString(),
              )
            : l10n.opsOkNoticeLocked(
                summary.serverVersion,
                summary.compatibleCount.toString(),
                summary.noticeCount.toString(),
                summary.incompatibleCount.toString(),
              ))
        : l10n.opsIntrospectsYourConnectedTruenasJson;

    return PoolDeckCollapsibleCard(
      headerKey: const Key('api_compat_matrix_card_header'),
      leadingIcon: Icons.rule_folder_outlined,
      title: l10n.opsLiveTruenasApiCompatibilityMatrix,
      summaryText: summaryLine,
      accentColor: badgeColor,
      initiallyExpanded: summary.incompatibleCount > 0,
      trailingBadge: SoftBadgePill(label: badgeText, color: badgeColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary.isInspected &&
              summary.isRbacFiltered &&
              summary.rbacRestrictedCount > 0)
            _buildRbacNoticeBanner(context, l10n, summary),
          _buildFilterToolbar(context, l10n, compat, summary),
          if (summary.inspectionError != null) ...[
            const SizedBox(height: 10),
            Text(
              l10n.opsLastScanError(summary.inspectionError.toString()),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.error),
            ),
          ],
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            Text(
              l10n.opsNoMethodsMatchTheSelected,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...filtered.map(
              (r) => _buildMethodReportCard(context, l10n, summary, r),
            ),
        ],
      ),
    );
  }

  Widget _buildRbacNoticeBanner(
    BuildContext context,
    AppLocalizations l10n,
    ApiCompatibilitySummary summary,
  ) {
    final colors = context.semanticColors;
    return Container(
      key: const Key('api_compat_rbac_notice_banner'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.guardrailContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.guardrail.withValues(alpha: 0.30)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.admin_panel_settings_outlined,
            size: 18,
            color: colors.guardrail,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              summary.reports.any(
                (r) => r.isWrite && r.severity == ApiCompatSeverity.compatible,
              )
                  ? l10n.opsConnectedWithDelegatedRole(summary.serverVersion)
                  : l10n.opsConnectedWithAReadOnly(summary.serverVersion),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterToolbar(
    BuildContext context,
    AppLocalizations l10n,
    ApiCompatibilityViewModel compat,
    ApiCompatibilitySummary summary,
  ) {
    return Wrap(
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
              label: Text(l10n.appHubAll(summary.totalTracked.toString())),
              selected: _filter == 'all',
              onSelected: (_) => setState(() => _filter = 'all'),
            ),
            ChoiceChip(
              key: const Key('api_compat_filter_locked'),
              label: Text(
                l10n.opsLockedCount(summary.incompatibleCount.toString()),
              ),
              selected: _filter == 'locked',
              onSelected: (_) => setState(() => _filter = 'locked'),
            ),
            if (summary.rbacRestrictedCount > 0)
              ChoiceChip(
                key: const Key('api_compat_filter_rbac'),
                label: Text(
                  l10n.opsRbac(summary.rbacRestrictedCount.toString()),
                ),
                selected: _filter == 'rbac',
                onSelected: (_) => setState(() => _filter = 'rbac'),
              ),
            ChoiceChip(
              label: Text(l10n.actNotice(summary.noticeCount.toString())),
              selected: _filter == 'notice',
              onSelected: (_) => setState(() => _filter = 'notice'),
            ),
            ChoiceChip(
              label: Text(
                l10n.opsCompatibleCount(summary.compatibleCount.toString()),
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
          label: Text(l10n.opsReScanSchema),
        ),
      ],
    );
  }

  Widget _buildMethodReportCard(
    BuildContext context,
    AppLocalizations l10n,
    ApiCompatibilitySummary summary,
    ApiMethodCompatReport r,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final c = switch (r.severity) {
      ApiCompatSeverity.compatible => colors.healthy,
      ApiCompatSeverity.notice => colors.attention,
      ApiCompatSeverity.rbacRestricted => colors.guardrail,
      ApiCompatSeverity.incompatible => colors.critical,
    };
    final icon = switch (r.severity) {
      ApiCompatSeverity.compatible => Icons.check_circle_outline_rounded,
      ApiCompatSeverity.notice => Icons.info_outline_rounded,
      ApiCompatSeverity.rbacRestricted => Icons.admin_panel_settings_outlined,
      ApiCompatSeverity.incompatible => Icons.lock_rounded,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
              r.severity == ApiCompatSeverity.rbacRestricted
                  ? l10n.apiCompatRbacHiddenReason(summary.serverVersion)
                  : r.reasons.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: c,
                fontSize: 11.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
