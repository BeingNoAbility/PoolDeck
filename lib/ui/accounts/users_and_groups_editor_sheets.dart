part of 'users_and_groups_view.dart';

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
  bool _submitting = false;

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
    if (_submitting) return;
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context, listen: false)
            ?.isProMode ??
        false;
    final vm = context.read<SharingAndPoolViewModel>();
    final payload = <String, dynamic>{
      'full_name': _fullNameCtrl.text.trim(),
      'email': _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
      if (isPro) 'sshpubkey': _sshPubKeyCtrl.text.trim(),
      if (isPro) 'shell': _shell,
      'smb': _smb,
      'locked': _locked,
      if (isPro) 'groups': _selectedGroupIds.toList(growable: false),
      if (_passwordCtrl.text.isNotEmpty) 'password': _passwordCtrl.text,
    };

    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
        context,
        operation: vm.repository.updateUserFullOp(
          user: widget.user,
          payload: payload,
        ),
        execute: (op) => vm.executeOperation(op, reloadAccounts: true),
        successMessage:
            AppLocalizations.of(context).acctUserUpdated(widget.user.username),
      );
      if (ok && mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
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

    final canUpdateUser =
        SessionAccessPolicy.of(context).canWrite(const ['user.update']);

    return PoolDeckSheetScaffold(
      icon: Icons.manage_accounts_rounded,
      title: AppLocalizations.of(context).acctEditUser((widget.user.username).toString()),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['user.update'],
      isBusy: _submitting,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              TextField(
                key: const Key('user_edit_fullname_field'),
                controller: _fullNameCtrl,
                decoration: InputDecoration(labelText: AppLocalizations.of(context).acctFullName),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('user_edit_email_field'),
                controller: _emailCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).acctEmailForSystemAlerts,
                ),
              ),
              if (isPro) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('user_edit_sshpubkey_field'),
                  controller: _sshPubKeyCtrl,
                  maxLines: 3,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).acctSshPublicKey,
                    hintText: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA...',
                    helperText: AppLocalizations.of(context).acctAllowsPasswordlessSshLoginAnd,
                    helperMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('user_edit_shell_dropdown'),
                  isExpanded: true,
                  initialValue: effectiveShell,
                  decoration: InputDecoration(labelText: AppLocalizations.of(context).acctLoginShell),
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
              ],
              const SizedBox(height: 10),
              TextField(
                key: const Key('user_edit_password_field'),
                controller: _passwordCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).acctResetPasswordLeaveBlankTo,
                ),
              ),
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    isPro
                        ? (AppLocalizations.of(context).acctSmbAuthentication)
                        : (AppLocalizations.of(context).acctAllowSharedFolderAccess),
                  ),
                  value: _smb,
                  onChanged: (v) => setState(() => _smb = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    isPro
                        ? (AppLocalizations.of(context).acctLockAccount)
                        : (AppLocalizations.of(context).acctPauseMemberAccess),
                  ),
                  value: _locked,
                  onChanged: (v) => setState(() => _locked = v),
                ),
              ),
              if (isPro && selectableGroups.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context).acctAuxiliaryGroups,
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
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('user_edit_save_btn'),
          onPressed: (_submitting || !canUpdateUser) ? null : _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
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
  bool _submitting = false;
  String? _nameError;
  String? _gidError;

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
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    final vm = context.read<SharingAndPoolViewModel>();
    final name = _nameCtrl.text.trim();
    final rawGid = _gidCtrl.text.trim();
    final nameErr = name.isEmpty ? l10n.acctGroupNameRequiredError : null;
    int? parsedGid;
    String? gidErr;
    if (widget.existing == null && rawGid.isNotEmpty) {
      parsedGid = int.tryParse(rawGid);
      if (parsedGid == null || parsedGid <= 0) {
        gidErr = l10n.acctInvalidGidError;
      }
    }
    if (nameErr != null || gidErr != null) {
      setState(() {
        _nameError = nameErr;
        _gidError = gidErr;
      });
      return;
    }
    final payload = <String, dynamic>{
      'name': name,
      if (widget.existing == null && parsedGid != null) 'gid': parsedGid,
      'smb': _smb,
      'users': _memberIds.toList(growable: false),
    };

    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
        context,
        operation: vm.repository.saveGroupOp(
          groupId: widget.existing?.id,
          payload: payload,
        ),
        execute: (op) => vm.executeOperation(
          op,
          reloadAccounts: true,
          refreshDashboard: false,
        ),
        successMessage: AppLocalizations.of(context).acctGroupSaved,
      );
      if (ok && mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = (context.watch<DashboardViewModel>().snapshot?.localUsers ?? const [])
        .where((u) => !u.builtin || u.roles.isNotEmpty)
        .toList();

    final groupMethods = [
      widget.existing != null ? 'group.update' : 'group.create',
    ];
    final canSaveGroup =
        SessionAccessPolicy.of(context).canWrite(groupMethods);

    return PoolDeckSheetScaffold(
      icon: Icons.group_rounded,
      title: widget.existing != null
          ? (AppLocalizations.of(context).acctEditGroup((widget.existing!.name).toString()))
          : (AppLocalizations.of(context).acctNewLocalGroup),
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: groupMethods,
      isBusy: _submitting,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              TextField(
                key: const Key('group_name_field'),
                controller: _nameCtrl,
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).acctGroupName,
                  hintText: AppLocalizations.of(context).acctEGMediaDocker,
                  errorText: _nameError,
                  errorStyle: TextStyle(color: context.semanticColors.critical),
                ),
              ),
              if (widget.existing == null) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('group_gid_field'),
                  controller: _gidCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) {
                    if (_gidError != null) setState(() => _gidError = null);
                  },
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).acctCustomGidOptional,
                    errorText: _gidError,
                    errorStyle: TextStyle(color: context.semanticColors.critical),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLocalizations.of(context).acctSambaAuthenticationSmbGroup),
                  value: _smb,
                  onChanged: (v) => setState(() => _smb = v),
                ),
              ),
              if (users.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context).acctGroupMembers,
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
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('group_save_btn'),
          onPressed: (_submitting || !canSaveGroup) ? null : _submit,
          child: Text(AppLocalizations.of(context).acctReviewSave),
        ),
      ],
    );
  }
}

class _ResetUserPasswordDialog extends StatefulWidget {
  const _ResetUserPasswordDialog({required this.user});
  final NasUserDto user;

  @override
  State<_ResetUserPasswordDialog> createState() =>
      _ResetUserPasswordDialogState();
}

class _ResetUserPasswordDialogState extends State<_ResetUserPasswordDialog> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayName = widget.user.fullName.isNotEmpty
        ? widget.user.fullName
        : widget.user.username;
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['user.update']);
    return AlertDialog(
      title: Text(
        AppLocalizations.of(context).acctResetPasswordTitle((displayName).toString()),
      ),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 380.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (writeDecision.isLocked)
                OpsReadOnlyNoticeBanner(decision: writeDecision),
              PoolDeckWriteScope(
                locked: writeDecision.isLocked,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      key: const Key('account_reset_pw_field'),
                      controller: _passCtrl,
                      obscureText: true,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText:
                            AppLocalizations.of(context).acctNewPasswordMin4Chars,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('account_reset_pw_confirm_field'),
                      controller: _confirmCtrl,
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).acctConfirmNewPassword,
                        errorText: _err,
                        errorStyle: TextStyle(
                          color: context.semanticColors.critical,
                        ),
                      ),
                    ),
                  ],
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
          key: const Key('account_reset_pw_submit_btn'),
          onPressed: writeDecision.isLocked
              ? null
              : () {
                  if (_passCtrl.text.length < 4) {
                    setState(() {
                      _err = AppLocalizations.of(context).acctMinimum4Characters;
                    });
                    return;
                  }
                  if (_passCtrl.text != _confirmCtrl.text) {
                    setState(() {
                      _err = AppLocalizations.of(context).acctPasswordsDoNotMatch;
                    });
                    return;
                  }
                  Navigator.of(context).pop(_passCtrl.text);
                },
          child: Text(AppLocalizations.of(context).acctPreview),
        ),
      ],
    );
  }
}
