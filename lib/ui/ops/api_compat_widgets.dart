import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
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
                  final ep = dash.repository.activeEndpoint;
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

    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final summary = compat.summary;

    final badgeColor = !summary.isInspected
        ? theme.colorScheme.onSurfaceVariant
        : (summary.incompatibleCount > 0
            ? colors.critical
            : (summary.noticeCount > 0 ? colors.attention : colors.healthy));

    final badgeText = compat.inspecting
        ? (AppLocalizations.of(context).opsScanning)
        : (!summary.isInspected
            ? (AppLocalizations.of(context).opsPending)
            : (summary.incompatibleCount > 0
                ? (AppLocalizations.of(context).opsLocked((summary.incompatibleCount).toString()))
                : (summary.isRbacFiltered && summary.rbacRestrictedCount > 0
                    ? (AppLocalizations.of(context).opsRoScopeOk)
                    : (AppLocalizations.of(context).opsCompatible))));

    final filtered = summary.reports.where((r) {
      switch (_filter) {
        case 'locked':
          return r.severity == ApiCompatSeverity.incompatible;
        case 'rbac':
          return r.severity == ApiCompatSeverity.rbacRestricted;
        case 'notice':
          return r.severity == ApiCompatSeverity.notice;
        case 'compatible':
          return r.severity == ApiCompatSeverity.compatible;
        default:
          return true;
      }
    }).toList(growable: false);

    final summaryLine = summary.isInspected
        ? (summary.isRbacFiltered && summary.rbacRestrictedCount > 0
            ? (AppLocalizations.of(context).opsOkRbacHiddenLockedRead((summary.serverVersion).toString(), (summary.compatibleCount).toString(), (summary.rbacRestrictedCount).toString(), (summary.incompatibleCount).toString()))
            : (AppLocalizations.of(context).opsOkNoticeLocked((summary.serverVersion).toString(), (summary.compatibleCount).toString(), (summary.noticeCount).toString(), (summary.incompatibleCount).toString())))
        : (AppLocalizations.of(context).opsIntrospectsYourConnectedTruenasJson);

    return PoolDeckCollapsibleCard(
      headerKey: const Key('api_compat_matrix_card_header'),
      leadingIcon: Icons.rule_folder_outlined,
      title: AppLocalizations.of(context).opsLiveTruenasApiCompatibilityMatrix,
      summaryText: summaryLine,
      accentColor: badgeColor,
      initiallyExpanded: summary.incompatibleCount > 0,
      trailingBadge: SoftBadgePill(label: badgeText, color: badgeColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary.isInspected &&
              summary.isRbacFiltered &&
              summary.rbacRestrictedCount > 0) ...[
            Container(
              key: const Key('api_compat_rbac_notice_banner'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.guardrailContainer.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colors.guardrail.withValues(alpha: 0.30),
                ),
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
                      AppLocalizations.of(context).opsConnectedWithAReadOnly((summary.serverVersion).toString()),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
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
                      AppLocalizations.of(context).appHubAll((summary.totalTracked).toString()),
                    ),
                    selected: _filter == 'all',
                    onSelected: (_) => setState(() => _filter = 'all'),
                  ),
                  ChoiceChip(
                    key: const Key('api_compat_filter_locked'),
                    label: Text(
                      AppLocalizations.of(context).opsLocked7b43((summary.incompatibleCount).toString()),
                    ),
                    selected: _filter == 'locked',
                    onSelected: (_) => setState(() => _filter = 'locked'),
                  ),
                  if (summary.rbacRestrictedCount > 0)
                    ChoiceChip(
                      key: const Key('api_compat_filter_rbac'),
                      label: Text(
                        AppLocalizations.of(context).opsRbac((summary.rbacRestrictedCount).toString()),
                      ),
                      selected: _filter == 'rbac',
                      onSelected: (_) => setState(() => _filter = 'rbac'),
                    ),
                  ChoiceChip(
                    label: Text(
                      AppLocalizations.of(context).actNotice((summary.noticeCount).toString()),
                    ),
                    selected: _filter == 'notice',
                    onSelected: (_) => setState(() => _filter = 'notice'),
                  ),
                  ChoiceChip(
                    label: Text(
                      AppLocalizations.of(context).opsCompatible6c96((summary.compatibleCount).toString()),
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
                label: Text(AppLocalizations.of(context).opsReScanSchema),
              ),
            ],
          ),
          if (summary.inspectionError != null) ...[
            const SizedBox(height: 10),
            Text(
              AppLocalizations.of(context).opsLastScanError((summary.inspectionError).toString()),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            Text(
              AppLocalizations.of(context).opsNoMethodsMatchTheSelected,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...filtered.map((r) {
              final c = switch (r.severity) {
                ApiCompatSeverity.compatible => colors.healthy,
                ApiCompatSeverity.notice => colors.attention,
                ApiCompatSeverity.rbacRestricted => colors.guardrail,
                ApiCompatSeverity.incompatible => colors.critical,
              };
              final icon = switch (r.severity) {
                ApiCompatSeverity.compatible => Icons.check_circle_outline_rounded,
                ApiCompatSeverity.notice => Icons.info_outline_rounded,
                ApiCompatSeverity.rbacRestricted =>
                  Icons.admin_panel_settings_outlined,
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
                        r.severity == ApiCompatSeverity.rbacRestricted
                            ? AppLocalizations.of(context)
                                .apiCompatRbacHiddenReason(
                                summary.serverVersion,
                              )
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
            }),
        ],
      ),
    );
  }
}
