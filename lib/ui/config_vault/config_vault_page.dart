import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'config_vault_actions.dart';
import 'config_vault_audit_card.dart';

export 'config_vault_access_cards.dart';

/// Exclusive filter mode for the Safety Baseline audit checklist.
enum AuditBaselineFilter {
  all,
  attention,
  ignored,
}


/// P0-B Configuration Backup & Audit Vault:
/// 1) 100% official `core.download(config.save)` archive downloads
/// 2) Declarative API JSON Audit Snapshots with Timeline Diff & Safety Baseline
/// 3) Local plain-language Notes (never touching TrueNAS SQLite)
class ConfigVaultPage extends StatefulWidget {
  const ConfigVaultPage({super.key});

  @override
  State<ConfigVaultPage> createState() => ConfigVaultPageState();
}

class ConfigVaultPageState extends State<ConfigVaultPage> {
  void rebuild(VoidCallback fn) => setState(fn);

  final ScrollController _scrollController = ScrollController();
  bool includeSecrets = true;
  bool downloading = false;
  bool capturing = false;
  int diffTabIndex = 1; // 1 = Safety Baseline (default), 0 = Timeline Diff
  AuditBaselineFilter baselineFilter = AuditBaselineFilter.all;
  final Map<String, bool> domainExpandedOverrides = {};
  String? statusBanner;
  String? error;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void scrollToBannerIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.offset > 0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final showTech = context.watch<AppPreferencesViewModel>().isProMode;
    final snap = vm.snapshot;
    final auditReport = vm.liveAuditReport;

    return SessionScopedLoader<DashboardViewModel>(
      shouldLoad: (v) => !v.isLoadingDeepAudit,
      onLoad: (_, v) {
        unawaited(v.loadDeepAuditContext());
        unawaited(v.reloadConfigVault());
      },
      child: ListView(
        controller: _scrollController,
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          ..._buildStatusAndScopeBanners(context, l10n),
          _buildOfficialBackupCard(
            context,
            l10n: l10n,
            vm: vm,
            showTech: showTech,
            snap: snap,
            backups: vm.configBackups,
          ),
          const SizedBox(height: 16),
          buildAuditDiffCard(
            context: context,
            l10n: l10n,
            vm: vm,
            showTech: showTech,
            snap: snap,
            audits: vm.auditSnapshots,
            notes: vm.configNotes,
            liveAudit: auditReport?.liveAudit,
            timelineDiffs: auditReport?.timelineDiffs ?? const <ConfigDiffItem>[],
            baselineItems: auditReport?.baselineItems ?? const <ConfigDiffItem>[],
          ),
          const SizedBox(height: 16),
          _buildConfigNotesCard(
            context,
            l10n: l10n,
            vm: vm,
            snap: snap,
            notes: vm.configNotes,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildStatusAndScopeBanners(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    return [
      if (error != null) ...[
        Card(
          key: const Key('config_vault_error_banner'),
          color: context.semanticColors.criticalContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              error!,
              style: TextStyle(color: context.semanticColors.critical),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (statusBanner != null) ...[
        Card(
          key: const Key('config_vault_status_banner'),
          color: context.semanticColors.healthyContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              statusBanner!,
              style: TextStyle(
                color: context.semanticColors.healthy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
      // Plain-language scope clarification so newcomers never confuse OS
      // config backup (a few MB) with photo/document data backup.
      Container(
        key: const Key('config_vault_scope_callout'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.semanticColors.cardBorder),
        ),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.vaultNoteThisBacksUpTruenas,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _buildOfficialBackupCard(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required bool showTech,
    required DashboardSnapshot? snap,
    required List<OfficialConfigBackupRecord> backups,
  }) {
    final isVolatileOrNoKeychain =
        vm.sessionRepository.vaultService.isUsingVolatileFallback ||
            vm.configVaultErrorKind == ConfigVaultErrorKind.keychainUnavailable;
    final saveDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['config.save']);
    final canSaveConfig =
        vm.canDownloadOfficialConfigBackup && saveDecision.isAllowed;
    final canRestoreConfig = vm.canDownloadOfficialConfigBackup &&
        SessionAccessPolicy.of(context).canWrite(const ['config.upload']);
    return PoolDeckHoverCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildBackupCardHeader(context, l10n),
          const SizedBox(height: 6),
          Text(
            showTech
                ? l10n.configVaultBackupCardBody
                : l10n.vaultBackUpYourPoolsShared,
            key: const Key('config_vault_backup_body_text'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            key: const Key('config_include_secrets_switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              showTech
                  ? l10n.configVaultIncludeSecrets
                  : l10n.vaultAlsoBackUpSavedCredentials,
            ),
            value: includeSecrets,
            onChanged: (downloading || !canSaveConfig)
                ? null
                : (v) => setState(() => includeSecrets = v),
          ),
          if (isVolatileOrNoKeychain)
            _buildVolatileKeychainBanner(
              context,
              l10n,
              vm,
              snap,
              canSaveConfig: canSaveConfig,
            )
          else if (vm.configVaultErrorKind ==
              ConfigVaultErrorKind.integrityMismatch)
            _buildIntegrityMismatchBanner(
              context,
              l10n,
              vm,
              snap,
              canRestoreConfig: canRestoreConfig,
            )
          else if (includeSecrets)
            _buildSecretsWarningBanner(context, l10n, showTech),
          if (!canSaveConfig)
            _buildReadOnlyNoticeBanner(
              context,
              l10n,
              vm,
              decision: saveDecision,
            ),
          const SizedBox(height: 4),
          _buildBackupCardActions(
            context,
            l10n: l10n,
            vm: vm,
            snap: snap,
            isVolatileOrNoKeychain: isVolatileOrNoKeychain,
            canSaveConfig: canSaveConfig,
            canRestoreConfig: canRestoreConfig,
          ),
          const SizedBox(height: 14),
          Text(
            l10n.configVaultBackupsListTitle(backups.length),
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (backups.isEmpty)
            Text(
              l10n.configVaultNoBackups,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 560;
                return Column(
                  children: [
                    for (final b in backups)
                      buildBackupRecordItem(context, vm, b, isCompact: isCompact),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildBackupCardHeader(BuildContext context, AppLocalizations l10n) {
    return Row(
      children: [
        SquircleIconBadge(
          icon: Icons.archive_outlined,
          color: Theme.of(context).colorScheme.primary,
          size: 40,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            l10n.configVaultBackupCardTitle,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildVolatileKeychainBanner(
    BuildContext context,
    AppLocalizations l10n,
    DashboardViewModel vm,
    DashboardSnapshot? snap, {
    required bool canSaveConfig,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        key: const Key('config_vault_volatile_block_banner'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.semanticColors.attentionContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: context.semanticColors.attention.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.vaultKeychainUnavailableTitle,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: context.semanticColors.attention,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.vaultKeychainUnavailableBody,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('config_vault_retry_keychain_btn'),
                  onPressed: downloading ? null : () => vm.reloadConfigVault(),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(l10n.tofuRetryKeychainButton),
                ),
                OutlinedButton.icon(
                  key: const Key('config_vault_direct_save_btn'),
                  onPressed: (downloading || snap == null || !canSaveConfig)
                      ? null
                      : () => downloadDirectToFile(vm),
                  icon: const Icon(Icons.save_alt_rounded, size: 16),
                  label: Text(l10n.vaultDirectSaveBackupAction),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIntegrityMismatchBanner(
    BuildContext context,
    AppLocalizations l10n,
    DashboardViewModel vm,
    DashboardSnapshot? snap, {
    required bool canRestoreConfig,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        key: const Key('config_vault_integrity_mismatch_banner'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.semanticColors.criticalContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: context.semanticColors.critical.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              vm.configVaultErrorDetail ??
                  l10n.vaultOsKeychainIsUnavailableVolatile,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.semanticColors.critical,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('config_vault_integrity_restore_btn'),
                  onPressed: (downloading || snap == null || !canRestoreConfig)
                      ? null
                      : () => restoreFromLocalFile(vm),
                  icon: const Icon(
                    Icons.settings_backup_restore_rounded,
                    size: 16,
                  ),
                  label: Text(l10n.vaultIntegrityRestoreFromFileAction),
                ),
                OutlinedButton.icon(
                  key: const Key('config_vault_copy_folder_btn'),
                  onPressed: () async {
                    final dirPath = await vm.resolveConfigVaultDirectoryPath();
                    if (!context.mounted || dirPath == null) return;
                    await copyToClipboardWithFeedback(context, dirPath);
                  },
                  icon: const Icon(Icons.folder_copy_outlined, size: 16),
                  label: Text(l10n.vaultOpenFolderAction),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecretsWarningBanner(
    BuildContext context,
    AppLocalizations l10n,
    bool showTech,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        key: const Key('config_secrets_warning_banner'),
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: context.semanticColors.attentionContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: context.semanticColors.attention.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          showTech
              ? l10n.vaultContainsPasswordSecretseedZfsPool
              : l10n.vaultThisBackupIncludesSensitiveKeys,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.semanticColors.attention,
                fontWeight: FontWeight.w600,
              ),
        ),
      ),
    );
  }

  Widget _buildReadOnlyNoticeBanner(
    BuildContext context,
    AppLocalizations l10n,
    DashboardViewModel vm, {
    required AccessDecision decision,
  }) {
    final text = decision.lockReason == AccessLockReason.serverRbacDenied ||
            decision.lockReason == AccessLockReason.apiIncompatible
        ? decision.localizedBannerMessage(l10n)
        : (vm.accessMode == SessionAccessMode.clientReadOnly
            ? l10n.vaultClientReadOnlyInspectionMode
            : l10n.configVaultServerRoDisabledHint);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        key: const Key('config_server_ro_notice'),
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: context.semanticColors.guardrailContainer.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: context.semanticColors.guardrail),
        ),
      ),
    );
  }

  Widget _buildBackupCardActions(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required DashboardSnapshot? snap,
    required bool isVolatileOrNoKeychain,
    required bool canSaveConfig,
    required bool canRestoreConfig,
  }) {
    final saveDisabled = downloading || snap == null || !canSaveConfig;
    final restoreDisabled = downloading || snap == null || !canRestoreConfig;
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          key: const Key('config_download_backup_btn'),
          onPressed: saveDisabled
              ? null
              : () => isVolatileOrNoKeychain
                  ? downloadDirectToFile(vm)
                  : downloadOfficialBackup(vm),
          icon: downloading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_rounded, size: 18),
          label: Text(
            isVolatileOrNoKeychain
                ? l10n.vaultDirectSaveBackupAction
                : l10n.configVaultDownloadAction,
          ),
        ),
        OutlinedButton.icon(
          key: const Key('config_restore_from_file_btn'),
          onPressed: restoreDisabled ? null : () => restoreFromLocalFile(vm),
          icon: const Icon(Icons.settings_backup_restore_rounded, size: 18),
          label: Text(l10n.vaultRestoreFromLocalFileDb),
        ),
      ],
    );
  }

  Widget _buildConfigNotesCard(
    BuildContext context, {
    required AppLocalizations l10n,
    required DashboardViewModel vm,
    required DashboardSnapshot? snap,
    required Map<String, ConfigNoteEntry> notes,
  }) {
    return PoolDeckHoverCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SquircleIconBadge(
                icon: Icons.edit_note_rounded,
                color: context.semanticColors.neutralBadge,
                backgroundColor: context.semanticColors.neutralBadgeContainer,
                size: 36,
              ),
              Text(
                l10n.configVaultNotesTitle(notes.length),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (snap != null)
                OutlinedButton.icon(
                  key: const Key('config_add_pool_note_btn'),
                  onPressed: () => addTargetNoteDialog(vm),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: Text(l10n.configVaultAddNoteAction),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (notes.isEmpty)
            Text(
              l10n.configVaultNoteHint,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            for (final entry in notes.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.sticky_note_2_outlined),
                title: Text(
                  entry.label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(entry.note),
                trailing: IconButton(
                  tooltip: l10n.vaultEditNote,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => editNoteDialog(
                    vm: vm,
                    targetKey: entry.targetKey,
                    label: entry.label,
                    initialNote: entry.note,
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

