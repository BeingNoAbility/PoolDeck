import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Capability-gated collapsible WebShare management card for TrueNAS 27.0+.
///
/// Renders [SizedBox.shrink] on TrueNAS 25.10 (zero lock clutter).
class WebShareCard extends StatelessWidget {
  const WebShareCard({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<SharingAndPoolViewModel?>(context);
    if (vm == null || !vm.supportsWebShare) {
      return SessionScopedLoader<SharingAndPoolViewModel>(
        isEnabled: false,
        shouldLoad: (v) => !v.webShareLoaded && !v.loadingWebShare,
        onLoad: (_, v) => unawaited(v.loadWebShare()),
        child: const SizedBox.shrink(),
      );
    }

    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final policy = SessionAccessPolicy.of(context);
    final webShareDecision = policy.evaluateWrite(
      requiredMethods: const [
        'sharing.webshare.create',
        'sharing.webshare.update',
        'sharing.webshare.delete',
        'webshare.update',
      ],
    );
    final cfg = vm.webShareConfig;
    final shares = vm.webShares;
    final tsStatus = vm.trueSearchStatus;

    final summaryText = !vm.webShareLoaded && vm.loadingWebShare
        ? l10n.shrLoadingWebshareConfiguration
        : l10n.webshareSummaryCount(
            '${shares.length}',
            cfg?.searchEnabled == true ? l10n.webshareTrueSearchTag : '',
            cfg?.mcpEnabled == true ? l10n.webshareMcpTag : '',
          );

    return SessionScopedLoader<SharingAndPoolViewModel>(
      isEnabled: true,
      shouldLoad: (v) => !v.webShareLoaded && !v.loadingWebShare,
      onLoad: (_, v) => unawaited(v.loadWebShare()),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
      child: PoolDeckCollapsibleCard(
        key: const Key('webshare_card'),
        headerKey: const Key('webshare_card_header'),
        leadingIcon: Icons.language_rounded,
        accentColor: theme.colorScheme.primary,
        title: l10n.shrWebshareBrowserShares,
        summaryText: summaryText,
        trailingBadge: SoftBadgePill(
          label: '${shares.length}',
          color: shares.isNotEmpty ? colors.healthy : theme.colorScheme.primary,
        ),
        initiallyExpanded: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (webShareDecision.isLocked)
              OpsReadOnlyNoticeBanner(decision: webShareDecision),
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.shrBrowserNativeFileSharingBacked,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.actRefresh,
                  onPressed: vm.loadingWebShare
                      ? null
                      : () => vm.loadWebShare(force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
            if (tsStatus != null) ...[
              const SizedBox(height: 6),
              _buildStatusBadges(context, l10n, tsStatus, cfg),
            ],
            if (vm.webShareError != null) ...[
              const SizedBox(height: 8),
              Text(
                vm.webShareError!,
                style: TextStyle(color: colors.critical, fontSize: 12),
              ),
            ],
            const SizedBox(height: 10),
            if (shares.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  l10n.shrNoWebshareEntriesConfiguredYet,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final share in shares)
                _buildShareRow(context, vm, share, policy),
            _buildCardActions(context, l10n, cfg, policy),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildStatusBadges(
    BuildContext context,
    AppLocalizations l10n,
    TrueSearchStatusDto tsStatus,
    WebShareConfigDto? cfg,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        SoftBadgePill(
          label: tsStatus.running
              ? l10n.shrTruesearchReadyIndexed(tsStatus.totalEntries.toString())
              : l10n.shrTruesearchStopped,
          color: tsStatus.running ? colors.healthy : colors.attention,
        ),
        if (cfg != null)
          SoftBadgePill(
            label: l10n.shrPasskey(cfg.passkeyPolicy),
            color: theme.colorScheme.primary,
          ),
        if (cfg?.mcpEnabled == true)
          SoftBadgePill(
            label: cfg!.mcpAllowWrite
                ? l10n.shrAiMcpCreate
                : l10n.shrAiMcpReadOnly,
            color: cfg.mcpAllowWrite ? colors.attention : colors.neutralBadge,
          ),
      ],
    );
  }

  Widget _buildShareRow(
    BuildContext context,
    SharingAndPoolViewModel vm,
    WebShareEntryDto share,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canEdit = policy.canWrite(const ['sharing.webshare.update']);
    final canDelete = policy.canWrite(const ['sharing.webshare.delete']);
    return Container(
      key: Key('webshare_row_${share.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      share.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SoftBadgePill(
                      label: share.enabled
                          ? l10n.opsEnabledStatus
                          : l10n.opsDisabled,
                      color: share.enabled
                          ? colors.healthy
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    if (share.isHomeBase)
                      SoftBadgePill(
                        label: l10n.shrHomeBase,
                        color: colors.neutralBadge,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  share.path,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (canEdit)
            IconButton(
              key: Key('webshare_edit_btn_${share.id}'),
              tooltip: l10n.acctEdit,
              onPressed: () =>
                  WebShareEditorSheet.show(context, existing: share),
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
          if (canDelete)
            IconButton(
              key: Key('webshare_delete_btn_${share.id}'),
              tooltip: l10n.acctDeleteAction,
              onPressed: () => _deleteShare(context, vm, share),
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: colors.critical,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCardActions(
    BuildContext context,
    AppLocalizations l10n,
    WebShareConfigDto? cfg,
    SessionAccessPolicy policy,
  ) {
    final canCreate = policy.canWrite(const ['sharing.webshare.create']);
    final canUpdateCfg = policy.canWrite(const ['webshare.update']);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          key: const Key('webshare_add_btn'),
          onPressed:
              canCreate ? () => WebShareEditorSheet.show(context) : null,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: Text(l10n.shrAddWebshare),
        ),
        OutlinedButton.icon(
          key: const Key('webshare_global_config_btn'),
          onPressed: (!canUpdateCfg || cfg == null)
              ? null
              : () => WebShareGlobalConfigSheet.show(context, initial: cfg),
          icon: const Icon(Icons.tune_rounded, size: 16),
          label: Text(l10n.shrSearchPasskeyMcp),
        ),
        OutlinedButton.icon(
          key: const Key('webshare_open_browser_btn'),
          onPressed: () {
            final dash = Provider.of<DashboardViewModel?>(
              context,
              listen: false,
            );
            dash?.openNativeWebUi();
          },
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(l10n.shrOpenWebui),
        ),
      ],
    );
  }

  Future<void> _deleteShare(
    BuildContext context,
    SharingAndPoolViewModel vm,
    WebShareEntryDto share,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.webShareAndS3.deleteWebShareOp(share: share),
      execute: (op) => vm.executeOperation(
        op,
        reloadWebShare: true,
        refreshDashboard: false,
      ),
      successMessage:
          AppLocalizations.of(context).shrDeletedWebshare(share.name),
    );
  }
}

/// Sheet for creating or editing a TrueNAS 27.0+ WebShare entry.
class WebShareEditorSheet extends StatefulWidget {
  const WebShareEditorSheet({super.key, this.existing});
  final WebShareEntryDto? existing;

  static Future<void> show(
    BuildContext context, {
    WebShareEntryDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => WebShareEditorSheet(existing: existing),
    );
  }

  @override
  State<WebShareEditorSheet> createState() => _WebShareEditorSheetState();
}

class _WebShareEditorSheetState extends State<WebShareEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _pathCtrl;
  late bool _enabled;
  late bool _isHomeBase;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _pathCtrl = TextEditingController(
      text: widget.existing?.path ?? '/mnt/tank/',
    );
    _enabled = widget.existing?.enabled ?? true;
    _isHomeBase = widget.existing?.isHomeBase ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _pathCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final name = _nameCtrl.text.trim();
    final path = _pathCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = AppLocalizations.of(context).shrNameIsRequired);
      return;
    }
    if (!path.startsWith('/mnt/') || path.contains('..')) {
      setState(
        () => _error = AppLocalizations.of(context).shrPathMustStartWithMnt,
      );
      return;
    }
    final vm = context.read<SharingAndPoolViewModel>();
    final payload = <String, dynamic>{
      'name': name,
      'path': path,
      'enabled': _enabled,
      'is_home_base': _isHomeBase,
    };
    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
        context,
        operation: vm.repository.webShareAndS3.saveWebShareOp(
          existingId: widget.existing?.id,
          payload: payload,
        ),
        execute: (op) => vm.executeOperation(
          op,
          reloadWebShare: true,
          refreshDashboard: false,
        ),
        successMessage: AppLocalizations.of(context).shrSavedWebshare(name),
      );
      if (ok && mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final requiredMethods = [
      isEdit ? 'sharing.webshare.update' : 'sharing.webshare.create',
    ];
    final canSave = SessionAccessPolicy.of(context).canWrite(requiredMethods);
    return PoolDeckSheetScaffold(
      key: const Key('webshare_editor_sheet'),
      title: isEdit
          ? (AppLocalizations.of(context).shrEditWebshare)
          : (AppLocalizations.of(context).shrNewWebshare),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: requiredMethods,
      icon: Icons.language_rounded,
      isBusy: _submitting,
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('webshare_save_btn'),
          onPressed: (_submitting || !canSave) ? null : _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('webshare_name_field'),
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).shrShareName,
              hintText: 'FamilyDocs',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('webshare_path_field'),
            controller: _pathCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).shrZfsPathMnt,
              hintText: '/mnt/tank/documents',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(AppLocalizations.of(context).shrEnabledShare),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(AppLocalizations.of(context).shrUserHomeBase),
            subtitle: Text(
              AppLocalizations.of(context).shrAtMostOneWebshareMay,
            ),
            value: _isHomeBase,
            onChanged: (v) => setState(() => _isHomeBase = v),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Global TrueNAS 27.0+ WebShare settings sheet (TrueSearch indexing, Passkey,
/// and WebShare AI MCP server toggle).
class WebShareGlobalConfigSheet extends StatefulWidget {
  const WebShareGlobalConfigSheet({super.key, required this.initial});
  final WebShareConfigDto initial;

  static Future<void> show(
    BuildContext context, {
    required WebShareConfigDto initial,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => WebShareGlobalConfigSheet(initial: initial),
    );
  }

  @override
  State<WebShareGlobalConfigSheet> createState() =>
      _WebShareGlobalConfigSheetState();
}

class _WebShareGlobalConfigSheetState extends State<WebShareGlobalConfigSheet> {
  late bool _search;
  late String _passkey;
  late bool _mcpEnabled;
  late bool _mcpAllowWrite;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _search = widget.initial.searchEnabled;
    _passkey = widget.initial.passkeyPolicy;
    _mcpEnabled = widget.initial.mcpEnabled;
    _mcpAllowWrite = widget.initial.mcpAllowWrite;
  }

  Future<void> _save() async {
    if (_submitting) return;
    final vm = context.read<SharingAndPoolViewModel>();
    final allowedGroups = widget.initial.mcpAllowedGroups.isNotEmpty
        ? widget.initial.mcpAllowedGroups
        : const ['truenas_webshare'];
    final payload = <String, dynamic>{
      'search': _search,
      'passkey': _passkey,
      'mcp_enabled': _mcpEnabled,
      if (_mcpEnabled) 'mcp_allowed_groups': allowedGroups,
      'mcp_allow_write': _mcpEnabled ? _mcpAllowWrite : false,
    };
    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context)
          .runOperationAction<WebShareConfigDto>(
        context,
        operation: vm.repository.webShareAndS3.updateWebShareConfigOp(
          payload: payload,
        ),
        execute: (op) => vm.executeOperation(op, refreshDashboard: false),
        successMessage:
            AppLocalizations.of(context).shrSavedGlobalWebshareSettings,
      );
      if (ok && mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave =
        SessionAccessPolicy.of(context).canWrite(const ['webshare.update']);
    return PoolDeckSheetScaffold(
      key: const Key('webshare_global_config_sheet'),
      title: AppLocalizations.of(context).shrWebshareAiMcpSettings,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['webshare.update'],
      icon: Icons.tune_rounded,
      isBusy: _submitting,
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('webshare_config_save_btn'),
          onPressed: (_submitting || !canSave) ? null : _save,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const Key('webshare_search_switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(AppLocalizations.of(context).shrEnableTruesearchIndexing),
            subtitle: Text(
              AppLocalizations.of(context).shrBuildsLocalSpotlightCompatibleIndex,
            ),
            value: _search,
            onChanged: (v) => setState(() => _search = v),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('webshare_passkey_dropdown'),
            initialValue: _passkey,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).shrPasskeyPolicy,
            ),
            items: [
              DropdownMenuItem(
                value: 'ENABLED',
                child: Text(AppLocalizations.of(context).shrEnabledOptional),
              ),
              DropdownMenuItem(
                value: 'REQUIRED',
                child: Text(AppLocalizations.of(context).shrRequired),
              ),
              DropdownMenuItem(
                value: 'DISABLED',
                child: Text(AppLocalizations.of(context).shrDisabled),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _passkey = v);
            },
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            key: const Key('webshare_mcp_switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              AppLocalizations.of(context).shrEnableWebshareAiMcpServer,
            ),
            subtitle: Text(
              AppLocalizations.of(context).shrLetsAuthorizedUsersConnectAn,
            ),
            value: _mcpEnabled,
            onChanged: (v) => setState(() => _mcpEnabled = v),
          ),
          if (_mcpEnabled)
            SwitchListTile(
              key: const Key('webshare_mcp_write_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                AppLocalizations.of(context).shrAllowAiAssistantToCreate,
              ),
              subtitle: Text(
                AppLocalizations.of(context).shrEvenWhenEnabledTruenasStrictly,
              ),
              value: _mcpAllowWrite,
              onChanged: (v) => setState(() => _mcpAllowWrite = v),
            ),
        ],
      ),
    );
  }
}
