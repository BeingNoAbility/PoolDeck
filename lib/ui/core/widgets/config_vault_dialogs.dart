part of 'config_vault_page.dart';

class _MiniAuditScopeChip extends StatelessWidget {
  const _MiniAuditScopeChip({required this.label});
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

class _DiffRowCard extends StatelessWidget {
  const _DiffRowCard({
    required this.item,
    this.existingNote,
    this.isIgnored = false,
    this.onToggleIgnore,
    required this.onEditNote,
    this.onNavigate,
    this.onOpenNative,
  });

  final ConfigDiffItem item;
  final String? existingNote;
  final bool isIgnored;
  final VoidCallback? onToggleIgnore;
  final VoidCallback onEditNote;
  final VoidCallback? onNavigate;
  final VoidCallback? onOpenNative;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final item = l10n.resolveConfigDiffItem(this.item);
    final sectionLabel = switch (item.section.toLowerCase()) {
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
      _ => item.section.toUpperCase(),
    };
    final (icon, color, badge) = switch (item.changeType) {
      ConfigDiffType.added => (
          Icons.add_circle_outline_rounded,
          context.semanticColors.healthy,
          AppLocalizations.of(context).vaultAdded,
        ),
      ConfigDiffType.removed => (
          Icons.remove_circle_outline_rounded,
          context.semanticColors.critical,
          AppLocalizations.of(context).vaultRemoved,
        ),
      ConfigDiffType.changed => (
          Icons.change_circle_outlined,
          context.semanticColors.attention,
          AppLocalizations.of(context).vaultChanged,
        ),
      ConfigDiffType.baselineWarning => (
          Icons.warning_amber_rounded,
          context.semanticColors.attention,
          isIgnored ? (AppLocalizations.of(context).vaultIgnoredfabf) : (AppLocalizations.of(context).vaultReview),
        ),
      ConfigDiffType.baselineOk => (
          Icons.check_circle_outline_rounded,
          context.semanticColors.healthy,
          isIgnored ? (AppLocalizations.of(context).vaultIgnoredfabf) : (AppLocalizations.of(context).vaultOk),
        ),
    };

    final isDiffItem = item.changeType == ConfigDiffType.added ||
        item.changeType == ConfigDiffType.removed ||
        item.changeType == ConfigDiffType.changed;

    return PoolDeckCollapsibleRow(
      rowKey: Key('audit_row_${item.targetKey}'),
      title: isDiffItem ? '$sectionLabel • ${item.title}' : item.title,
      icon: isIgnored ? Icons.visibility_off_outlined : icon,
      accentColor: color,
      summaryHint: item.summaryValue,
      statusLabel: badge,
      dimmed: isIgnored,
      initiallyExpanded: false,
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.afterValue != null)
            Text(
              AppLocalizations.of(context).vaultCurrent((item.afterValue).toString()),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          if (item.details.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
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
                      AppLocalizations.of(context).vaultAndMore((item.details.length - 8).toString(), (item.details.length).toString()),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
            ),
          ],
          if (item.beforeValue != null) ...[
            const SizedBox(height: 6),
            Text(
              AppLocalizations.of(context).vaultBeforeTarget((item.beforeValue).toString()),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          if (existingNote != null && existingNote!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              AppLocalizations.of(context).vaultNotecf40((existingNote).toString()),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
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
                  label: Text(
                    isIgnored
                        ? (AppLocalizations.of(context).vaultUnignore)
                        : (AppLocalizations.of(context).vaultIgnore),
                  ),
                ),
              if (onNavigate != null &&
                  item.changeType != ConfigDiffType.baselineOk)
                OutlinedButton.icon(
                  onPressed: onNavigate,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: Text(l10n.configVaultFixSafelyAction),
                ),
              if (onOpenNative != null)
                OutlinedButton.icon(
                  onPressed: onOpenNative,
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: Text(
                    AppLocalizations.of(context).vaultOpenTruenasPage,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExportBackupPathDialog extends StatefulWidget {
  const _ExportBackupPathDialog({
    required this.defaultPath,
    required this.isEncrypted,
  });

  final String defaultPath;
  final bool isEncrypted;

  @override
  State<_ExportBackupPathDialog> createState() =>
      _ExportBackupPathDialogState();
}

class _ExportBackupPathDialogState extends State<_ExportBackupPathDialog> {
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
      content: SizedBox(
        width: 460,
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
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).dryRunCancel),
        ),
        FilledButton(
          key: const Key('config_export_confirm_btn'),
          onPressed: () => Navigator.of(context).pop(_pathCtrl.text.trim()),
          child: Text(
            widget.isEncrypted
                ? (AppLocalizations.of(context).vaultDecryptExport)
                : (AppLocalizations.of(context).vaultExportBackup84bf),
          ),
        ),
      ],
    );
  }
}

class _EditConfigNoteDialog extends StatefulWidget {
  const _EditConfigNoteDialog({
    required this.title,
    required this.hintText,
    required this.initialNote,
  });

  final String title;
  final String hintText;
  final String initialNote;

  @override
  State<_EditConfigNoteDialog> createState() => _EditConfigNoteDialogState();
}

class _EditConfigNoteDialogState extends State<_EditConfigNoteDialog> {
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
          child: Text(l10n.dryRunCancel),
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

class _EditConfigNoteWithTargetDialog extends StatefulWidget {
  const _EditConfigNoteWithTargetDialog({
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
  State<_EditConfigNoteWithTargetDialog> createState() =>
      _EditConfigNoteWithTargetDialogState();
}

class _EditConfigNoteWithTargetDialogState
    extends State<_EditConfigNoteWithTargetDialog> {
  late String _selectedKey;
  late String _selectedLabel;
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _selectedKey = widget.targets.first.$1;
    _selectedLabel = widget.targets.first.$2;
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
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              key: const Key('config_note_target_dropdown'),
              initialValue: _selectedKey,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).vaultTargetItem,
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final t in widget.targets)
                  DropdownMenuItem(value: t.$1, child: Text(t.$2)),
              ],
              onChanged: (val) {
                if (val == null) return;
                final match = widget.targets.firstWhere((e) => e.$1 == val);
                setState(() {
                  _selectedKey = match.$1;
                  _selectedLabel = match.$2;
                  _ctrl.text = widget.existingNotes[_selectedKey]?.note ?? '';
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
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton(
          key: const Key('config_note_save_btn'),
          onPressed: () => Navigator.of(context).pop((
            targetKey: _selectedKey,
            label: _selectedLabel,
            note: _ctrl.text,
          )),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
