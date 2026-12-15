import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_toolbar_icon_button.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

part 'config_vault_access_cards.dart';
part 'config_vault_actions.dart';
part 'config_vault_audit_card.dart';
part 'config_vault_dialogs.dart';

/// P0-B Configuration Backup & Audit Vault:
/// 1) 100% official `core.download(config.save)` archive downloads
/// 2) Declarative API JSON Audit Snapshots with Timeline Diff & Safety Baseline
/// 3) Local plain-language Notes (never touching TrueNAS SQLite)
class ConfigVaultPage extends StatefulWidget {
  const ConfigVaultPage({super.key});

  @override
  State<ConfigVaultPage> createState() => _ConfigVaultPageState();
}

class _ConfigVaultPageState extends State<ConfigVaultPage> {
  void _rebuild(VoidCallback fn) => setState(fn);

  final ScrollController _scrollController = ScrollController();
  bool _includeSecrets = true;
  bool _downloading = false;
  bool _capturing = false;
  int _diffTabIndex = 1; // 1 = Safety Baseline (default), 0 = Timeline Diff
  bool _onlyWarnings = false;
  bool _showIgnored = false;
  final Map<String, bool> _domainExpandedOverrides = {};
  String? _statusBanner;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = context.read<DashboardViewModel>();
      vm.loadDeepAuditContext();
      vm.reloadConfigVault();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBannerIfNeeded() {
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
    final backups = vm.configBackups;
    final audits = vm.auditSnapshots;
    final notes = vm.configNotes;

    final liveAudit = snap != null
        ? vm.configAuditUseCase.captureSnapshot(
            snap,
            snapshotTasks: snap.snapshotTasks,
            services: snap.services,
            deepAudit: vm.deepAuditContext,
          )
        : null;

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final timelineDiffs = (liveAudit != null && audits.isNotEmpty)
        ? vm.configAuditUseCase.diffSnapshots(
            previous: audits.first,
            current: liveAudit,
            isChinese: isZh,
          )
        : const <ConfigDiffItem>[];

    final baselineItems = liveAudit != null
        ? vm.configAuditUseCase.evaluateBaselineChecklist(
            liveAudit,
            isChinese: isZh,
            updateCheckPending:
                vm.isCheckingUpdate && snap?.officialUpdate == null,
          )
        : const <ConfigDiffItem>[];

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.all(20),
      children: [
        if (_error != null) ...[
          Card(
            key: const Key('config_vault_error_banner'),
            color: context.semanticColors.critical.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: TextStyle(color: context.semanticColors.critical),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_statusBanner != null) ...[
          Card(
            key: const Key('config_vault_status_banner'),
            color: context.semanticColors.healthy.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _statusBanner!,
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
                  AppLocalizations.of(context).vaultNoteThisBacksUpTruenas,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        ),

        // 1. Official TrueNAS Config Backup Card
        PoolDeckHoverCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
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
              ),
                const SizedBox(height: 6),
                Text(
                  showTech
                      ? l10n.configVaultBackupCardBody
                      : (AppLocalizations.of(context).vaultBackUpYourPoolsShared),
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
                        : (AppLocalizations.of(context).vaultAlsoBackUpSavedCredentials),
                  ),
                  value: _includeSecrets,
                  onChanged: (_downloading || !vm.canDownloadOfficialConfigBackup)
                      ? null
                      : (v) => setState(() => _includeSecrets = v),
                ),
                if (_includeSecrets) ...[
                  if (vm.repository.vaultService.isUsingVolatileFallback) ...[
                    Container(
                      key: const Key('config_vault_volatile_block_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.semanticColors.critical
                            .withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: context.semanticColors.critical
                              .withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        AppLocalizations.of(context).vaultOsKeychainIsUnavailableVolatile,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.semanticColors.critical,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    Container(
                      key: const Key('config_secrets_warning_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.semanticColors.attention
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: context.semanticColors.attention
                              .withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        showTech
                            ? (AppLocalizations.of(context).vaultContainsPasswordSecretseedZfsPool)
                            : (AppLocalizations.of(context).vaultThisBackupIncludesSensitiveKeys),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.semanticColors.attention,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
                if (!vm.canDownloadOfficialConfigBackup) ...[
                  Container(
                    key: const Key('config_server_ro_notice'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.semanticColors.guardrailContainer
                          .withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      vm.accessMode == SessionAccessMode.clientReadOnly
                          ? (AppLocalizations.of(context).vaultClientReadOnlyInspectionMode)
                          : l10n.configVaultServerRoDisabledHint,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.semanticColors.guardrail,
                          ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('config_download_backup_btn'),
                      onPressed: (_downloading ||
                              snap == null ||
                              !vm.canDownloadOfficialConfigBackup ||
                              (_includeSecrets &&
                                  vm.repository.vaultService
                                      .isUsingVolatileFallback))
                          ? null
                          : () => _downloadOfficialBackup(vm),
                      icon: _downloading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_rounded, size: 18),
                      label: Text(l10n.configVaultDownloadAction),
                    ),
                    OutlinedButton.icon(
                      key: const Key('config_restore_from_file_btn'),
                      onPressed: (_downloading ||
                              snap == null ||
                              !vm.canDownloadOfficialConfigBackup)
                          ? null
                          : () => _restoreFromLocalFile(vm),
                      icon: const Icon(
                        Icons.settings_backup_restore_rounded,
                        size: 18,
                      ),
                      label: Text(
                        AppLocalizations.of(context).vaultRestoreFromLocalFileDb,
                      ),
                    ),
                  ],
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
                            _buildBackupRecordItem(
                              context,
                              vm,
                              b,
                              isZh: isZh,
                              isCompact: isCompact,
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
        ),
        const SizedBox(height: 16),

        // 2. Declarative Audit Snapshot & Diff Engine
        _buildAuditDiffCard(
          context: context,
          l10n: l10n,
          vm: vm,
          showTech: showTech,
          snap: snap,
          audits: audits,
          notes: notes,
          liveAudit: liveAudit,
          timelineDiffs: timelineDiffs,
          baselineItems: baselineItems,
        ),
        const SizedBox(height: 16),

        // 3. Local Plain-Language Config Notes
        PoolDeckHoverCard(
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
                        onPressed: () => _addTargetNoteDialog(vm),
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
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _editNoteDialog(
                          vm: vm,
                          targetKey: entry.targetKey,
                          label: entry.label,
                          initialNote: entry.note,
                        ),
                      ),
                    ),
              ],
            ),
        ),
      ],
    );
  }
}

