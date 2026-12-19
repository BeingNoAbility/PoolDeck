import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/dashboard_action_coordinator.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_markdown_view.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Read-only-aware TrueNAS System Update status & release-notes inspection sheet.
///
/// Replaces the broken Overview KPI redirect to `/system?tab=automation` so
/// read-only and up-to-date sessions see live version status, official release
/// notes, contextual lock rationale, and a safe read-only re-check trigger.
class SystemUpdateStatusSheet extends StatelessWidget {
  const SystemUpdateStatusSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const SystemUpdateStatusSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final prefs = Provider.of<AppPreferencesViewModel?>(context);
    final snapshot = vm.snapshot;
    final update = snapshot?.officialUpdate;
    final hasUpdate = update?.isAvailable == true;
    final updateVer = update?.newVersion?.trim() ?? '';
    final changelog = update?.changelog?.trim() ?? '';
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['update.run']);

    final badgeColor = hasUpdate
        ? colors.attention
        : (vm.isCheckingUpdate ? theme.colorScheme.primary : colors.healthy);
    final badgeLabel = hasUpdate
        ? l10n.deskUpdate(updateVer)
        : (vm.isCheckingUpdate ? l10n.deskCheckingUpdates : l10n.deskUpToDate);

    return PoolDeckSheetScaffold(
      key: const Key('system_update_status_sheet'),
      title: l10n.sysUpdateSheetTitle,
      subtitle: snapshot?.systemInfo.hostname,
      accessScope: SheetAccessScope.readOnlyInspect,
      icon: hasUpdate
          ? Icons.system_update_alt_rounded
          : Icons.verified_outlined,
      iconColor: badgeColor,
      headerTrailing: SoftBadgePill(label: badgeLabel, color: badgeColor),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasUpdate && writeDecision.isLocked)
            OpsReadOnlyNoticeBanner(decision: writeDecision),
          _buildVersionSummaryCard(
            theme,
            colors,
            l10n: l10n,
            currentVersion: snapshot?.systemInfo.version ?? 'TrueNAS',
            availableVersion: hasUpdate ? updateVer : null,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.history_toggle_off_rounded,
                size: 16,
                color: colors.healthy,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.deskSafeBootEnvRollback,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (hasUpdate) ...[
            Text(
              l10n.sysUpdateReleaseNotesTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              key: const Key('system_update_release_notes_box'),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.cardBorder),
              ),
              child: changelog.isNotEmpty
                  ? PoolDeckMarkdownView(
                      key: const Key('system_update_release_notes_md'),
                      data: changelog,
                      onOpenUrl: vm.openExternalUrl,
                    )
                  : Text(
                      l10n.sysUpdateReleaseNotesEmpty,
                      style: theme.textTheme.bodySmall,
                    ),
            ),
          ] else if (!vm.isCheckingUpdate) ...[
            Text(
              l10n.sysUpdateUpToDateDetail,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
      actions: [
        OutlinedButton.icon(
          key: const Key('system_update_recheck_btn'),
          onPressed: vm.isCheckingUpdate
              ? null
              : () => vm.checkOfficialUpdate(forceRefresh: true),
          icon: const Icon(Icons.refresh_rounded, size: 17),
          label: Text(l10n.sysUpdateRecheckAction),
        ),
        if (hasUpdate && writeDecision.isAllowed)
          FilledButton.icon(
            key: const Key('system_update_install_btn'),
            onPressed: () => DashboardActionCoordinator.previewAndRunUpdate(
              context,
              vm,
              showTechnicalPreview: prefs?.isProMode ?? false,
            ),
            icon: const Icon(Icons.system_update_alt_rounded, size: 17),
            label: Text(l10n.sysUpdatePreviewInstallAction),
          )
        else ...[
          if (hasUpdate && snapshot != null)
            OutlinedButton.icon(
              key: const Key('system_update_open_webui_btn'),
              onPressed: () => vm.openNativeWebUi(
                snapshot.endpoint.nativeWebUiUri.resolve('/system/update'),
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(l10n.opsOpenNativeTruenasWebui),
            ),
          FilledButton(
            key: const Key('system_update_close_btn'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.uiClose),
          ),
        ],
      ],
    );
  }

  Widget _buildVersionSummaryCard(
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    required AppLocalizations l10n,
    required String currentVersion,
    required String? availableVersion,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.sysUpdateCurrentVersionLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            currentVersion,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFamily: 'monospace',
              fontFamilyFallback: kPoolDeckMonoFontFallback,
            ),
          ),
          if (availableVersion != null && availableVersion.isNotEmpty) ...[
            const Divider(height: 20),
            Text(
              l10n.sysUpdateTargetVersionLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.attention,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            SelectableText(
              availableVersion,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: colors.attention,
                fontFamily: 'monospace',
                fontFamilyFallback: kPoolDeckMonoFontFallback,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
