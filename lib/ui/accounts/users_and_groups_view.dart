import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/m2_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';

/// Unified Local Users & Groups Management View (`/spaces?tab=accounts`).
///
/// Preserves the beginner-friendly "Add Family Member" quick action while
/// exposing full user editing (email, SSH public key — directly closing v0.8.0's
/// SSH anti-lockout guard!, shell, SMB, lock, auxiliary groups, password reset)
/// and full local Group CRUD (including custom GID for Docker PGID alignment).
class UsersAndGroupsView extends StatefulWidget {
  const UsersAndGroupsView({super.key});

  @override
  State<UsersAndGroupsView> createState() => _UsersAndGroupsViewState();
}

class _UsersAndGroupsViewState extends State<UsersAndGroupsView> {
  bool _showBuiltin = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<SharingAndPoolViewModel>().loadAccounts();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final dashVm = context.watch<DashboardViewModel>();
    final vm = context.watch<SharingAndPoolViewModel>();
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;

    if (!vm.accountsLoaded && vm.accountsError == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final allUsers = dashVm.snapshot?.localUsers ?? const <NasUserDto>[];
    final users = _showBuiltin
        ? allUsers
        : allUsers.where((u) => !u.builtin || u.roles.isNotEmpty).toList();
    final groups = _showBuiltin
        ? vm.groups
        : vm.groups.where((g) => !g.builtin).toList();

    return ListView(
      key: const Key('users_and_groups_view_list'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 80),
      children: [
        if (ro) const OpsReadOnlyNoticeBanner(),
        if (vm.accountsError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              vm.accountsError!,
              style: TextStyle(color: colors.critical, fontSize: 12),
            ),
          ),

        // ── Top Filter & Quick Actions Bar ──
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            if (isPro)
              FilterChip(
                key: const Key('accounts_show_builtin_chip'),
                selected: _showBuiltin,
                label: Text(isZh ? '显示系统内置账号与组' : 'Show Built-in Accounts'),
                onSelected: (v) => setState(() => _showBuiltin = v),
              )
            else
              Text(
                isZh
                    ? '为家人或个人设备创建独立共享访问账号'
                    : 'Manage family member accounts for shared folders',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                IconButton(
                  tooltip: isZh ? '刷新账号与用户组' : 'Refresh',
                  onPressed: vm.loadingAccounts
                      ? null
                      : () async {
                          await vm.loadAccounts(force: true);
                          await dashVm.refresh();
                        },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
                FilledButton.tonalIcon(
                  key: const Key('accounts_add_family_btn'),
                  onPressed: ro ? null : () => AddFamilyMemberDialog.show(context),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: Text(isZh ? '快速添加成员' : 'Add Family Member'),
                ),
                if (isPro)
                  OutlinedButton.icon(
                    key: const Key('group_add_btn'),
                    onPressed: ro
                        ? null
                        : () => showDialog<bool>(
                              context: context,
                              builder: (_) => const GroupEditorSheet(),
                            ),
                    icon: const Icon(Icons.group_add_rounded, size: 18),
                    label: Text(isZh ? '新建用户组' : 'Add Group'),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        // ── 1. Local Users Card ──
        PoolDeckCollapsibleCard(
          key: const Key('accounts_users_card'),
          title: isPro
              ? (isZh ? '本地用户 (Local Users)' : 'Local Users')
              : (isZh ? '家庭成员账号' : 'Family Member Accounts'),
          summaryText: isPro
              ? (isZh
                  ? '当前展示 ${users.length} 个账号（支持编辑邮箱、SSH 公钥、Shell 与辅助组）'
                  : '${users.length} accounts (edit email, SSH public key, shell & groups)')
              : (isZh
                  ? '共 ${users.length} 位成员（可修改密码、收件邮箱或临时停用）'
                  : '${users.length} member(s) (edit password, email, or lock access)'),
          leadingIcon: Icons.people_alt_rounded,
          accentColor: theme.colorScheme.primary,
          trailingBadge: SoftBadgePill(
            label: '${users.length}',
            color: theme.colorScheme.primary,
          ),
          initiallyExpanded: true,
          child: Column(
            children: [
              for (final user in users) ...[
                _buildUserRow(context, user, vm, isZh, ro),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        if (isPro) ...[
          const SizedBox(height: 14),

          // ── 2. Local Groups Card (`group.*`) ──
          PoolDeckCollapsibleCard(
            key: const Key('accounts_groups_card'),
            title: isZh ? '本地用户组 (Groups)' : 'Local Groups',
            summaryText: isZh
                ? '当前展示 ${groups.length} 个用户组（支持自定义 GID 对齐 Docker PGID）'
                : '${groups.length} groups (supports custom GID for Docker PGID)',
            leadingIcon: Icons.groups_rounded,
            accentColor: theme.colorScheme.secondary,
            trailingBadge: SoftBadgePill(
              label: '${groups.length}',
              color: theme.colorScheme.secondary,
            ),
            initiallyExpanded: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (groups.isEmpty)
                  Text(
                    isZh ? '暂无自定义用户组。' : 'No custom groups yet.',
                    style: theme.textTheme.bodySmall,
                  ),
                for (final group in groups) ...[
                  _buildGroupRow(context, group, allUsers, vm, isZh, ro),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUserRow(
    BuildContext context,
    NasUserDto user,
    SharingAndPoolViewModel vm,
    bool isZh,
    bool ro,
  ) {
    final colors = context.semanticColors;
    final roleLabel = user.roles.isNotEmpty
        ? user.roles.first
        : (user.smb ? 'SMB' : 'LOCAL');
    final accent = user.locked
        ? colors.critical
        : (user.hasSshPubKey || user.twoFactorConfigured
            ? colors.healthy
            : Theme.of(context).colorScheme.primary);

    final hints = <String>[
      'UID ${user.uid}',
      if (user.email.isNotEmpty) user.email,
      if (user.hasSshPubKey) (isZh ? '已绑 SSH 公钥' : 'SSH Key OK'),
      if (user.twoFactorConfigured) '2FA',
      if (user.locked) (isZh ? '已锁定' : 'Locked'),
    ];

    return PoolDeckCollapsibleRow(
      rowKey: Key('account_user_row_${user.id}'),
      title: user.fullName.isNotEmpty && user.fullName != user.username
          ? '${user.username} (${user.fullName})'
          : user.username,
      icon: user.roles.isNotEmpty
          ? Icons.admin_panel_settings_rounded
          : Icons.person_outline_rounded,
      accentColor: accent,
      statusLabel: roleLabel,
      summaryHint: hints.join(' • '),
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isZh
                ? '登录 Shell：${user.shell} • SMB 认证：${user.smb ? "开启" : "关闭"} • SSH 公钥：${user.hasSshPubKey ? "已配置" : "未配置"}'
                : 'Shell: ${user.shell} • SMB: ${user.smb ? "On" : "Off"} • SSH Key: ${user.hasSshPubKey ? "Set" : "None"}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: Key('user_full_edit_btn_${user.id}'),
                onPressed: ro
                    ? null
                    : () => showDialog<bool>(
                          context: context,
                          builder: (_) => UserFullEditorSheet(user: user),
                        ),
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: Text(
                  isZh ? '编辑完整资料 / SSH 公钥' : 'Edit Profile & SSH Key',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGroupRow(
    BuildContext context,
    NasGroupDto group,
    List<NasUserDto> allUsers,
    SharingAndPoolViewModel vm,
    bool isZh,
    bool ro,
  ) {
    final colors = context.semanticColors;
    final memberNames = allUsers
        .where((u) => group.userIds.contains(u.id))
        .map((u) => u.username)
        .toList();

    return PoolDeckCollapsibleRow(
      rowKey: Key('account_group_row_${group.id}'),
      title: group.name,
      icon: group.builtin ? Icons.shield_outlined : Icons.group_outlined,
      accentColor: group.builtin
          ? Theme.of(context).colorScheme.outline
          : Theme.of(context).colorScheme.secondary,
      statusLabel: 'GID ${group.gid}',
      summaryHint: isZh
          ? '${group.userIds.length} 名成员${group.smb ? " • SMB 组" : ""}${group.builtin ? " • 系统内置" : ""}'
          : '${group.userIds.length} members${group.smb ? " • SMB" : ""}${group.builtin ? " • Built-in" : ""}',
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isZh
                ? '组成员：${memberNames.isEmpty ? "暂无" : memberNames.join(", ")}'
                : 'Members: ${memberNames.isEmpty ? "None" : memberNames.join(", ")}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('group_edit_btn_${group.id}'),
                onPressed: ro || group.builtin
                    ? null
                    : () => showDialog<bool>(
                          context: context,
                          builder: (_) => GroupEditorSheet(existing: group),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(isZh ? '编辑' : 'Edit'),
              ),
              if (!group.builtin)
                TextButton.icon(
                  key: Key('group_delete_btn_${group.id}'),
                  onPressed: ro
                      ? null
                      : () => confirmAndRunOpsAction(
                            context,
                            plan: vm.planDeleteGroup(group: group, isZh: isZh),
                            action: () async {
                              final ok = await vm.deleteGroup(group);
                              if (!ok) {
                                throw Exception(
                                  vm.lastActionError ?? 'Delete group failed',
                                );
                              }
                            },
                            successMessage:
                                isZh ? '用户组已删除' : 'Group deleted',
                          ),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: colors.critical,
                  ),
                  label: Text(
                    isZh ? '删除' : 'Delete',
                    style: TextStyle(color: colors.critical),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Full Local User Editor Sheet (Email, SSH PubKey, Shell, SMB, Lock, Groups)
// ═════════════════════════════════════════════════════════════════════════════

class UserFullEditorSheet extends StatefulWidget {
  const UserFullEditorSheet({super.key, required this.user});

  final NasUserDto user;

  @override
  State<UserFullEditorSheet> createState() => _UserFullEditorSheetState();
}

class _UserFullEditorSheetState extends State<UserFullEditorSheet> {
  late TextEditingController _fullNameCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _sshPubKeyCtrl;
  late TextEditingController _passwordCtrl;
  late String _shell;
  late bool _smb;
  late bool _locked;
  late Set<int> _selectedGroupIds;

  @override
  void initState() {
    super.initState();
    final u = widget.user;
    _fullNameCtrl = TextEditingController(text: u.fullName);
    _emailCtrl = TextEditingController(text: u.email);
    _sshPubKeyCtrl = TextEditingController(text: u.sshPubKey);
    _passwordCtrl = TextEditingController();
    _shell = u.shell.isNotEmpty ? u.shell : '/usr/sbin/nologin';
    _smb = u.smb;
    _locked = u.locked;
    _selectedGroupIds = Set<int>.from(u.auxiliaryGroupIds);
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _sshPubKeyCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SharingAndPoolViewModel>();
    final payload = <String, dynamic>{
      'full_name': _fullNameCtrl.text.trim(),
      'email': _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
      'sshpubkey': _sshPubKeyCtrl.text.trim(),
      'shell': _shell,
      'smb': _smb,
      'locked': _locked,
      'groups': _selectedGroupIds.toList(growable: false),
      if (_passwordCtrl.text.isNotEmpty) 'password': _passwordCtrl.text,
    };

    final plan = vm.planUpdateUserFull(
      user: widget.user,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.updateUserFull(
          userId: widget.user.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Update user failed');
      },
      successMessage: isZh
          ? '用户「${widget.user.username}」配置已更新'
          : 'User "${widget.user.username}" updated',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SharingAndPoolViewModel>();
    final shells = vm.shellChoices.isNotEmpty
        ? vm.shellChoices
        : const {
            '/usr/sbin/nologin': 'nologin',
            '/usr/bin/bash': 'bash',
            '/usr/bin/zsh': 'zsh',
          };
    final effectiveShell =
        shells.containsKey(_shell) ? _shell : shells.keys.first;
    final selectableGroups = vm.groups.where((g) => !g.builtin).toList();

    return AlertDialog(
      title: Text(
        isZh
            ? '编辑用户「${widget.user.username}」'
            : 'Edit User "${widget.user.username}"',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('user_edit_fullname_field'),
                controller: _fullNameCtrl,
                decoration: InputDecoration(labelText: isZh ? '显示全名' : 'Full Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('user_edit_email_field'),
                controller: _emailCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '电子邮箱（接收系统告警）' : 'Email (for system alerts)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('user_edit_sshpubkey_field'),
                controller: _sshPubKeyCtrl,
                maxLines: 3,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: InputDecoration(
                  labelText: isZh ? 'SSH 公钥 (sshpubkey)' : 'SSH Public Key',
                  hintText: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA...',
                  helperText: isZh
                      ? '粘贴公钥保存后，即可启用免密 SSH 登录并满足关闭 SSH 密码防锁死校验。'
                      : 'Allows passwordless SSH login and satisfies the SSH Anti-Lockout Guard.',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('user_edit_shell_dropdown'),
                isExpanded: true,
                initialValue: effectiveShell,
                decoration: InputDecoration(labelText: isZh ? '登录 Shell' : 'Login Shell'),
                items: shells.entries
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(
                          '${e.value} (${e.key})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _shell = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('user_edit_password_field'),
                controller: _passwordCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: isZh ? '重置登录密码（留空则保持原密码）' : 'Reset Password (leave blank to keep)',
                ),
              ),
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '允许 SMB 文件共享认证' : 'SMB Authentication'),
                  value: _smb,
                  onChanged: (v) => setState(() => _smb = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '锁定此账号 (禁止登录)' : 'Lock Account'),
                  value: _locked,
                  onChanged: (v) => setState(() => _locked = v),
                ),
              ),
              if (selectableGroups.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  isZh ? '所属辅助用户组' : 'Auxiliary Groups',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: selectableGroups
                      .map(
                        (g) => FilterChip(
                          label: Text('${g.name} (${g.gid})'),
                          selected: _selectedGroupIds.contains(g.id),
                          onSelected: (sel) {
                            setState(() {
                              if (sel) {
                                _selectedGroupIds.add(g.id);
                              } else {
                                _selectedGroupIds.remove(g.id);
                              }
                            });
                          },
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('user_edit_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Group Create / Edit Sheet (`group.create / group.update`)
// ═════════════════════════════════════════════════════════════════════════════

class GroupEditorSheet extends StatefulWidget {
  const GroupEditorSheet({super.key, this.existing});

  final NasGroupDto? existing;

  @override
  State<GroupEditorSheet> createState() => _GroupEditorSheetState();
}

class _GroupEditorSheetState extends State<GroupEditorSheet> {
  late TextEditingController _nameCtrl;
  late TextEditingController _gidCtrl;
  late bool _smb;
  late Set<int> _memberIds;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _gidCtrl = TextEditingController(text: e != null ? e.gid.toString() : '');
    _smb = e?.smb ?? true;
    _memberIds = Set<int>.from(e?.userIds ?? const <int>[]);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _gidCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SharingAndPoolViewModel>();
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final parsedGid = int.tryParse(_gidCtrl.text.trim());
    final payload = <String, dynamic>{
      'name': name,
      if (widget.existing == null && parsedGid != null) 'gid': parsedGid,
      'smb': _smb,
      'users': _memberIds.toList(growable: false),
    };

    final plan = vm.planSaveGroup(
      groupId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveGroup(
          groupId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Save group failed');
      },
      successMessage: isZh ? '用户组已保存' : 'Group saved',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final users = (context.watch<DashboardViewModel>().snapshot?.localUsers ?? const [])
        .where((u) => !u.builtin || u.roles.isNotEmpty)
        .toList();

    return AlertDialog(
      title: Text(
        widget.existing != null
            ? (isZh ? '编辑用户组「${widget.existing!.name}」' : 'Edit Group "${widget.existing!.name}"')
            : (isZh ? '新建本地用户组' : 'New Local Group'),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('group_name_field'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '用户组名称' : 'Group Name',
                  hintText: isZh ? '例如：media / docker / family' : 'e.g. media / docker',
                ),
              ),
              if (widget.existing == null) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('group_gid_field'),
                  controller: _gidCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: isZh ? '自定义 GID（可选，如对齐 Docker PGID）' : 'Custom GID (optional)',
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '启用 SMB 共享组权限' : 'Samba Authentication (SMB Group)'),
                  value: _smb,
                  onChanged: (v) => setState(() => _smb = v),
                ),
              ),
              if (users.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  isZh ? '选择组成员' : 'Group Members',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: users
                      .map(
                        (u) => FilterChip(
                          label: Text(u.username),
                          selected: _memberIds.contains(u.id),
                          onSelected: (sel) {
                            setState(() {
                              if (sel) {
                                _memberIds.add(u.id);
                              } else {
                                _memberIds.remove(u.id);
                              }
                            });
                          },
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('group_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Review & Save'),
        ),
      ],
    );
  }
}
