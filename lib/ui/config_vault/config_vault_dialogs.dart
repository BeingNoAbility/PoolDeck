import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/config_backup_models.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';

class MiniAuditScopeChip extends StatelessWidget {
  const MiniAuditScopeChip({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class ConfigDiffRowCard extends StatelessWidget {
  const ConfigDiffRowCard({
    super.key,
    required this.item,
    this.existingNote,
    this.isIgnored = false,
    this.initiallyExpanded = false,
    this.onToggleIgnore,
    required this.onEditNote,
    this.onNavigate,
    this.onOpenNative,
  });

  final ConfigDiffItem item;
  final String? existingNote;
  final bool isIgnored;
  final bool initiallyExpanded;
  final VoidCallback? onToggleIgnore;
  final VoidCallback onEditNote;
  final VoidCallback? onNavigate;
  final VoidCallback? onOpenNative;

  String _sectionLabel(AppLocalizations l10n, String section) {
    return switch (section.toLowerCase()) {
      'pools' => l10n.auditSecPools,
      'spaces' => l10n.auditSecSpaces,
      'users' => l10n.auditSecUsers,
      'snapshots' => l10n.auditSecSnapshots,
      'apps' => l10n.auditSecApps,
      'services' => l10n.auditSecServices,
      'security' => l10n.auditSecSecurity,
      'vms' => l10n.auditSecVms,
      'network' => l10n.auditSecNetwork,
      'cron' => l10n.auditSecCron,
      'scripts' => l10n.auditSecScripts,
      'nfs' => l10n.auditSecNfs,
      'system' => l10n.auditSecSystem,
      _ => section.toUpperCase(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final item = l10n.resolveConfigDiffItem(this.item);
    final sectionLabel = _sectionLabel(l10n, item.section);
    final (icon, color, badge) = switch (item.changeType) {
      ConfigDiffType.added => (
          Icons.add_circle_outline_rounded,
          context.semanticColors.healthy,
          l10n.vaultAdded,
        ),
      ConfigDiffType.removed => (
          Icons.remove_circle_outline_rounded,
          context.semanticColors.critical,
          l10n.vaultRemoved,
        ),
      ConfigDiffType.changed => (
          Icons.change_circle_outlined,
          context.semanticColors.attention,
          l10n.vaultChanged,
        ),
      ConfigDiffType.baselineWarning => (
          Icons.warning_amber_rounded,
          context.semanticColors.attention,
          isIgnored ? l10n.vaultIgnoredBadge : l10n.vaultReview,
        ),
      ConfigDiffType.baselineOk => (
          Icons.check_circle_outline_rounded,
          context.semanticColors.healthy,
          isIgnored ? l10n.vaultIgnoredBadge : l10n.vaultOk,
        ),
    };

    final isDiffItem = item.changeType == ConfigDiffType.added ||
        item.changeType == ConfigDiffType.removed ||
        item.changeType == ConfigDiffType.changed;

    return PoolDeckCollapsibleRow(
      rowKey: Key('audit_row_${item.targetKey}'),
      rememberExpansion: !initiallyExpanded,
      title: isDiffItem ? '$sectionLabel • ${item.title}' : item.title,
      icon: isIgnored ? Icons.visibility_off_outlined : icon,
      accentColor: color,
      summaryHint: item.summaryValue,
      statusLabel: badge,
      dimmed: isIgnored,
      initiallyExpanded: initiallyExpanded,
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.afterValue != null)
            Text(
              l10n.vaultCurrent(item.afterValue.toString()),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          if (item.details.isNotEmpty) _buildDetailsBox(context, l10n, item),
          if (item.beforeValue != null) ...[
            const SizedBox(height: 6),
            Text(
              l10n.vaultBeforeTarget(item.beforeValue.toString()),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          if (existingNote != null && existingNote!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              l10n.vaultNoteWithValue(existingNote.toString()),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ],
          const SizedBox(height: 8),
          _buildActionButtons(l10n, item),
        ],
      ),
    );
  }

  Widget _buildDetailsBox(
    BuildContext context,
    AppLocalizations l10n,
    ConfigDiffItem item,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final d in item.details.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '• $d',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                        fontFamilyFallback: const [
                          'Roboto',
                          'DejaVu Sans Mono',
                          'sans-serif',
                        ],
                      ),
                ),
              ),
            if (item.details.length > 8)
              Text(
                l10n.vaultAndMore((item.details.length - 8).toString()),
                style: Theme.of(context).textTheme.labelSmall,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(AppLocalizations l10n, ConfigDiffItem item) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        TextButton.icon(
          onPressed: onEditNote,
          icon: const Icon(Icons.edit_note_rounded, size: 16),
          label: Text(l10n.configVaultAddNoteAction),
        ),
        if (onToggleIgnore != null)
          TextButton.icon(
            key: Key('audit_ignore_btn_${item.targetKey}'),
            onPressed: onToggleIgnore,
            icon: Icon(
              isIgnored
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 16,
            ),
            label: Text(isIgnored ? l10n.vaultUnignore : l10n.vaultIgnore),
          ),
        if (onNavigate != null && item.changeType != ConfigDiffType.baselineOk)
          OutlinedButton.icon(
            onPressed: onNavigate,
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            label: Text(l10n.configVaultFixSafelyAction),
          ),
        if (onOpenNative != null)
          OutlinedButton.icon(
            onPressed: onOpenNative,
            icon: const Icon(Icons.open_in_new_rounded, size: 15),
            label: Text(l10n.vaultOpenTruenasPage),
          ),
      ],
    );
  }
}

class ExportBackupPathDialog extends StatefulWidget {
  const ExportBackupPathDialog({super.key, 
    required this.defaultPath,
    required this.isEncrypted,
  });

  final String defaultPath;
  final bool isEncrypted;

  @override
  State<ExportBackupPathDialog> createState() =>
      _ExportBackupPathDialogState();
}

class _ExportBackupPathDialogState extends State<ExportBackupPathDialog> {
  late final TextEditingController _pathCtrl;

  @override
  void initState() {
    super.initState();
    _pathCtrl = TextEditingController(text: widget.defaultPath);
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(AppLocalizations.of(context).vaultExportOfficialConfigBackup),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 460.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.isEncrypted) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        context.semanticColors.attention.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    AppLocalizations.of(context).vaultSecurityNoticeTheExportedTar,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.semanticColors.attention,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                key: const Key('config_export_path_input'),
                controller: _pathCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).vaultDestinationPath,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('config_export_confirm_btn'),
          onPressed: () => Navigator.of(context).pop(_pathCtrl.text.trim()),
          child: Text(
            widget.isEncrypted
                ? (AppLocalizations.of(context).vaultDecryptExport)
                : (AppLocalizations.of(context).vaultExportBackupAction),
          ),
        ),
      ],
    );
  }
}

class EditConfigNoteDialog extends StatefulWidget {
  const EditConfigNoteDialog({super.key, 
    required this.title,
    required this.hintText,
    required this.initialNote,
  });

  final String title;
  final String hintText;
  final String initialNote;

  @override
  State<EditConfigNoteDialog> createState() => _EditConfigNoteDialogState();
}

class _EditConfigNoteDialogState extends State<EditConfigNoteDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: TextField(
          key: const Key('config_note_input'),
          controller: _ctrl,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: widget.hintText,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('config_note_save_btn'),
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}

class EditConfigNoteWithTargetDialog extends StatefulWidget {
  const EditConfigNoteWithTargetDialog({super.key, 
    required this.title,
    required this.hintText,
    required this.targets,
    required this.existingNotes,
  });

  final String title;
  final String hintText;
  final List<(String key, String label)> targets;
  final Map<String, ConfigNoteEntry> existingNotes;

  @override
  State<EditConfigNoteWithTargetDialog> createState() =>
      _EditConfigNoteWithTargetDialogState();
}

class _EditConfigNoteWithTargetDialogState
    extends State<EditConfigNoteWithTargetDialog> {
  late String _selectedKey;
  late String _selectedLabel;
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _selectedKey = widget.targets.isNotEmpty ? widget.targets.first.$1 : '';
    _selectedLabel = widget.targets.isNotEmpty ? widget.targets.first.$2 : '';
    _ctrl = TextEditingController(
      text: widget.existingNotes[_selectedKey]?.note ?? '',
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasTargets = widget.targets.isNotEmpty;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 460.0),
          ),
          child: hasTargets
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      key: const Key('config_note_target_dropdown'),
                      initialValue: _selectedKey,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: l10n.vaultTargetItem,
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        for (final t in widget.targets)
                          DropdownMenuItem(value: t.$1, child: Text(t.$2)),
                      ],
                      onChanged: (val) {
                        if (val == null) return;
                        final match =
                            widget.targets.firstWhere((e) => e.$1 == val);
                        setState(() {
                          _selectedKey = match.$1;
                          _selectedLabel = match.$2;
                          _ctrl.text =
                              widget.existingNotes[_selectedKey]?.note ?? '';
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('config_note_input'),
                      controller: _ctrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: widget.hintText,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                )
              : Text(
                  l10n.vaultNoTargetsForNoteHint,
                  key: const Key('config_note_no_targets_hint'),
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('config_note_save_btn'),
          onPressed: hasTargets
              ? () => Navigator.of(context).pop((
                    targetKey: _selectedKey,
                    label: _selectedLabel,
                    note: _ctrl.text,
                  ))
              : null,
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
