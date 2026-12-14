import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';

/// Capability-gated collapsible WebShare management card for TrueNAS 27.0+.
///
/// Renders [SizedBox.shrink] on TrueNAS 25.04 / 25.10 (zero lock clutter).
class WebShareCard extends StatefulWidget {
  const WebShareCard({super.key});

  @override
  State<WebShareCard> createState() => _WebShareCardState();
}

class _WebShareCardState extends State<WebShareCard> {
  bool _initialLoadRequested = false;

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<SharingAndPoolViewModel?>(context);
    if (vm == null || !vm.supportsWebShare) {
      return const SizedBox.shrink();
    }

    if (!_initialLoadRequested) {
      _initialLoadRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(vm.loadWebShare());
      });
    }

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;
    final cfg = vm.webShareConfig;
    final shares = vm.webShares;
    final tsStatus = vm.trueSearchStatus;

    final summaryText = !vm.webShareLoaded && vm.loadingWebShare
        ? (isZh ? '正在读取 WebShare 共享配置…' : 'Loading WebShare configuration…')
        : (isZh
            ? '${shares.length} 个网页共享${cfg?.searchEnabled == true ? " • TrueSearch 已启" : ""}${cfg?.mcpEnabled == true ? " • AI MCP 已启" : ""}'
            : '${shares.length} WebShare(s)${cfg?.searchEnabled == true ? " • TrueSearch On" : ""}${cfg?.mcpEnabled == true ? " • AI MCP On" : ""}');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PoolDeckCollapsibleCard(
        key: const Key('webshare_card'),
        headerKey: const Key('webshare_card_header'),
        leadingIcon: Icons.language_rounded,
        accentColor: theme.colorScheme.primary,
        title: isZh ? 'WebShare 网页文件共享 (27.0+)' : 'WebShare Browser Shares (27.0+)',
        summaryText: summaryText,
        trailingBadge: SoftBadgePill(
          label: '${shares.length}',
          color: shares.isNotEmpty ? colors.healthy : theme.colorScheme.primary,
        ),
        initiallyExpanded: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isZh
                        ? '免挂载 SMB/NFS，直接在浏览器浏览和上传文件，并原生联动 TrueSearch 索引与可选 AI MCP 助手接入。'
                        : 'Browser-native file sharing backed by TrueSearch indexing and optional AI MCP server access.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: isZh ? '刷新' : 'Refresh',
                  onPressed: vm.loadingWebShare
                      ? null
                      : () => vm.loadWebShare(force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
            if (tsStatus != null) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  SoftBadgePill(
                    label: tsStatus.running
                        ? (isZh
                            ? 'TrueSearch 运行中 (${tsStatus.totalEntries} 条索引)'
                            : 'TrueSearch Ready (${tsStatus.totalEntries} indexed)')
                        : (isZh ? 'TrueSearch 未启动' : 'TrueSearch Stopped'),
                    color: tsStatus.running ? colors.healthy : colors.attention,
                  ),
                  if (cfg != null)
                    SoftBadgePill(
                      label: isZh
                          ? 'Passkey: ${cfg.passkeyPolicy}'
                          : 'Passkey: ${cfg.passkeyPolicy}',
                      color: theme.colorScheme.primary,
                    ),
                  if (cfg?.mcpEnabled == true)
                    SoftBadgePill(
                      label: cfg!.mcpAllowWrite
                          ? (isZh ? 'AI MCP (可建新文件)' : 'AI MCP (Create)')
                          : (isZh ? 'AI MCP (只读)' : 'AI MCP (Read-Only)'),
                      color: cfg.mcpAllowWrite
                          ? colors.attention
                          : colors.protected,
                    ),
                ],
              ),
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
                  isZh ? '暂无 WebShare 共享条目。' : 'No WebShare entries configured yet.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final share in shares)
                Container(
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
                                      ? (isZh ? '已启用' : 'Enabled')
                                      : (isZh ? '已停用' : 'Disabled'),
                                  color: share.enabled
                                      ? colors.healthy
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                if (share.isHomeBase)
                                  SoftBadgePill(
                                    label: isZh ? '用户主目录根' : 'Home Base',
                                    color: colors.protected,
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
                      if (!ro) ...[
                        IconButton(
                          key: Key('webshare_edit_btn_${share.id}'),
                          tooltip: isZh ? '编辑' : 'Edit',
                          onPressed: () => WebShareEditorSheet.show(
                            context,
                            existing: share,
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        IconButton(
                          key: Key('webshare_delete_btn_${share.id}'),
                          tooltip: isZh ? '删除' : 'Delete',
                          onPressed: () => _deleteShare(context, vm, share),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: colors.critical,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('webshare_add_btn'),
                  onPressed: ro
                      ? null
                      : () => WebShareEditorSheet.show(context),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(isZh ? '新建 WebShare' : 'Add WebShare'),
                ),
                OutlinedButton.icon(
                  key: const Key('webshare_global_config_btn'),
                  onPressed: (ro || cfg == null)
                      ? null
                      : () => WebShareGlobalConfigSheet.show(
                            context,
                            initial: cfg,
                          ),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: Text(
                    isZh ? '索引 / Passkey / AI MCP 设置' : 'Search / Passkey / MCP',
                  ),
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
                  label: Text(isZh ? '浏览器打开' : 'Open WebUI'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteShare(
    BuildContext context,
    SharingAndPoolViewModel vm,
    WebShareEntryDto share,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteWebShare(share: share, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteWebShare(share.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete WebShare failed');
        }
      },
      successMessage: isZh
          ? '已删除 WebShare 共享「${share.name}」'
          : 'Deleted WebShare "${share.name}"',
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final name = _nameCtrl.text.trim();
    final path = _pathCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = isZh ? '请填写共享名称' : 'Name is required');
      return;
    }
    if (!path.startsWith('/mnt/') || path.contains('..')) {
      setState(
        () => _error = isZh
            ? '路径必须位于 /mnt/<pool>/ 下且不能包含 ..'
            : 'Path must start with /mnt/ without ..',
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
    final plan = vm.planSaveWebShare(
      existingId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveWebShare(
          existingId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save WebShare failed');
        }
      },
      successMessage: isZh ? '已保存 WebShare「$name」' : 'Saved WebShare "$name"',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final isEdit = widget.existing != null;
    return PoolDeckSheetScaffold(
      key: const Key('webshare_editor_sheet'),
      title: isEdit
          ? (isZh ? '编辑 WebShare 共享' : 'Edit WebShare')
          : (isZh ? '新建 WebShare 共享' : 'New WebShare'),
      icon: Icons.language_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('webshare_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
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
              labelText: isZh ? '共享名称' : 'Share Name',
              hintText: 'FamilyDocs',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('webshare_path_field'),
            controller: _pathCtrl,
            decoration: InputDecoration(
              labelText: isZh ? 'ZFS 目录路径（/mnt/...）' : 'ZFS Path (/mnt/...)',
              hintText: '/mnt/tank/documents',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(isZh ? '启用此共享' : 'Enabled'),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(isZh ? '设为用户主目录根（is_home_base）' : 'User Home Base'),
            subtitle: Text(
              isZh
                  ? '全系统至多可将一个 WebShare 设为用户主目录根目录'
                  : 'At most one WebShare may act as the user home base path',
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

  @override
  void initState() {
    super.initState();
    _search = widget.initial.searchEnabled;
    _passkey = widget.initial.passkeyPolicy;
    _mcpEnabled = widget.initial.mcpEnabled;
    _mcpAllowWrite = widget.initial.mcpAllowWrite;
  }

  Future<void> _save() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
    final plan = vm.planUpdateWebShareConfig(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.updateWebShareConfig(payload);
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Update WebShare config failed');
        }
      },
      successMessage:
          isZh ? '已保存 WebShare 全局设置' : 'Saved global WebShare settings',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return PoolDeckSheetScaffold(
      key: const Key('webshare_global_config_sheet'),
      title: isZh ? 'WebShare 全局与 AI MCP 设置' : 'WebShare & AI MCP Settings',
      icon: Icons.tune_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('webshare_config_save_btn'),
          onPressed: _save,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const Key('webshare_search_switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(isZh ? '启用 TrueSearch 文件索引' : 'Enable TrueSearch Indexing'),
            subtitle: Text(
              isZh
                  ? '为所有 WebShare 共享构建本地检索索引，支持毫秒级模糊搜文件'
                  : 'Builds local Spotlight-compatible index across WebShare folders',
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
              labelText: isZh ? 'Passkey 通行密钥认证策略' : 'Passkey Policy',
            ),
            items: [
              DropdownMenuItem(
                value: 'ENABLED',
                child: Text(isZh ? '允许使用 Passkey（推荐）' : 'ENABLED (Optional)'),
              ),
              DropdownMenuItem(
                value: 'REQUIRED',
                child: Text(isZh ? '强制仅限 Passkey 登录' : 'REQUIRED'),
              ),
              DropdownMenuItem(
                value: 'DISABLED',
                child: Text(isZh ? '禁用 Passkey' : 'DISABLED'),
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
              isZh ? '启用 WebShare AI 助手 (MCP 服务)' : 'Enable WebShare AI MCP Server',
            ),
            subtitle: Text(
              isZh
                  ? '允许授权组用户通过 Model Context Protocol 将 AI 助手连接到自己的 WebShare 文件'
                  : 'Lets authorized users connect an AI assistant to their WebShare files via MCP',
            ),
            value: _mcpEnabled,
            onChanged: (v) => setState(() => _mcpEnabled = v),
          ),
          if (_mcpEnabled)
            SwitchListTile(
              key: const Key('webshare_mcp_write_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                isZh
                    ? '允许 AI 助手新建文件/目录（默认只读）'
                    : 'Allow AI Assistant to Create New Files (Read-Only by Default)',
              ),
              subtitle: Text(
                isZh
                    ? '即使开启也只能创建新文件，TrueNAS 服务端硬性禁止 AI 覆盖、改名或删除已有文件'
                    : 'Even when enabled, TrueNAS strictly forbids overwriting, renaming, or deleting existing files',
              ),
              value: _mcpAllowWrite,
              onChanged: (v) => setState(() => _mcpAllowWrite = v),
            ),
        ],
      ),
    );
  }
}
