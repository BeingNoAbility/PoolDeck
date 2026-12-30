import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

part 'users_and_groups_editor_sheets.dart';

/// Unified Local Users & Groups Management View (`/spaces?tab=accounts`).
///
/// Preserves the beginner-friendly "Add Family Member" quick action while
/// exposing full user editing (email, SSH public key, shell, SMB, lock,
/// auxiliary groups, and password reset) and full local Group CRUD
/// (including custom GID for Docker PGID alignment).
class UsersAndGroupsView extends StatefulWidget {
  const UsersAndGroupsView({super.key});

  @override
  State<UsersAndGroupsView> createState() => _UsersAndGroupsViewState();
}

class _UsersAndGroupsViewState extends State<UsersAndGroupsView> {
  bool _showBuiltin = false;

  @override
  Widget build(BuildContext context) {
    final dashVm = context.watch<DashboardViewModel>();
    final vm = context.watch<SharingAndPoolViewModel>();
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final pageDecision = policy.evaluateWrite(
      requiredMethods: const ['user.create', 'user.update', 'group.create'],
    );
    final canCreateUser = policy.canWrite(const ['user.create']);
    final canCreateGroup = policy.canWrite(const ['group.create']);

    if (!vm.accountsLoaded && vm.accountsError == null) {
      return SessionScopedLoader<SharingAndPoolViewModel>(
        shouldLoad: (v) => !v.accountsLoaded && !v.loadingAccounts,
        onLoad: (_, v) => unawaited(v.loadAccounts()),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    final allUsers = dashVm.snapshot?.localUsers ?? const <NasUserDto>[];
    final effectiveShowBuiltin = isPro && _showBuiltin;
    final users = effectiveShowBuiltin
        ? allUsers
        : allUsers.where((u) => !u.builtin || u.roles.isNotEmpty).toList();
    final groups = effectiveShowBuiltin
        ? vm.groups
        : vm.groups.where((g) => !g.builtin).toList();

    return SessionScopedLoader<SharingAndPoolViewModel>(
      shouldLoad: (v) => !v.accountsLoaded && !v.loadingAccounts,
      onLoad: (_, v) => unawaited(v.loadAccounts()),
      child: ListView(
        key: const Key('users_and_groups_view_list'),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 80),
        children: [
        if (pageDecision.isLocked)
          OpsReadOnlyNoticeBanner(decision: pageDecision),
        if (vm.accountsError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              vm.accountsError!,
              style: TextStyle(color: colors.critical, fontSize: 12),
            ),
          ),

        // ── Top Filter & Quick Actions Bar ──
        _buildTopActionsBar(
          context,
          dashVm: dashVm,
          vm: vm,
          isPro: isPro,
          canCreateUser: canCreateUser,
          canCreateGroup: canCreateGroup,
        ),
        const SizedBox(height: 14),

        // ── 1. Local Users Card ──
        PoolDeckCollapsibleCard(
          key: const Key('accounts_users_card'),
          title: isPro
              ? (AppLocalizations.of(context).acctLocalUsers)
              : (AppLocalizations.of(context).acctFamilyMemberAccounts),
          summaryText: isPro
              ? (AppLocalizations.of(context).acctAccountsEditEmailSshPublic((users.length).toString()))
              : (AppLocalizations.of(context).acctMemberSEditPasswordEmail((users.length).toString())),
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
                _buildUserRow(context, user, dashVm, vm, policy, isPro),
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
            title: AppLocalizations.of(context).acctLocalGroups,
            summaryText: AppLocalizations.of(context).acctGroupsSupportsCustomGidFor((groups.length).toString()),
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
                    AppLocalizations.of(context).acctNoCustomGroupsYet,
                    style: theme.textTheme.bodySmall,
                  ),
                for (final group in groups) ...[
                  _buildGroupRow(context, group, allUsers, vm, policy),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ],
        ],
      ),
    );
  }

  Widget _buildTopActionsBar(
    BuildContext context, {
    required DashboardViewModel dashVm,
    required SharingAndPoolViewModel vm,
    required bool isPro,
    required bool canCreateUser,
    required bool canCreateGroup,
  }) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        if (isPro)
          FilterChip(
            key: const Key('accounts_show_builtin_chip'),
            selected: _showBuiltin,
            label: Text(AppLocalizations.of(context).acctShowBuiltInAccounts),
            onSelected: (v) => setState(() => _showBuiltin = v),
          )
        else
          Text(
            AppLocalizations.of(context).acctManageFamilyMemberAccountsFor,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            IconButton(
              tooltip: AppLocalizations.of(context).acctRefresh,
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
              onPressed: canCreateUser
                  ? () => AddFamilyMemberDialog.show(context)
                  : null,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: Text(AppLocalizations.of(context).acctAddFamilyMember),
            ),
            if (isPro)
              OutlinedButton.icon(
                key: const Key('group_add_btn'),
                onPressed: !canCreateGroup
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 520,
                          builder: (_) => const GroupEditorSheet(),
                        ),
                icon: const Icon(Icons.group_add_rounded, size: 18),
                label: Text(AppLocalizations.of(context).acctAddGroup),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _resetUserPassword(
    BuildContext context,
    NasUserDto user,
    DashboardViewModel dashVm,
    SharingAndPoolViewModel vm,
  ) async {
    final newPass = await showDialog<String>(
      context: context,
      builder: (_) => _ResetUserPasswordDialog(user: user),
    );
    if (newPass == null || !context.mounted) return;

    final plan = dashVm.shareSpaceUseCase.buildUpdateFamilyPasswordPlan(user);
    await PoolDeckActionRunner.of(context).runAction(context,
      plan: plan,
      action: () async {
        await dashVm.updateFamilyMemberPassword(
          userId: user.id,
          newPassword: newPass,
        );
        await vm.loadAccounts(force: true);
      },
      successMessage: AppLocalizations.of(context).acctUpdatedPasswordFor((user.username).toString()),
    );
  }

  Future<void> _deleteUserAccount(
    BuildContext context,
    NasUserDto user,
    DashboardViewModel dashVm,
    SharingAndPoolViewModel vm,
  ) async {
    final plan = dashVm.shareSpaceUseCase.buildDeleteFamilyMemberPlan(user);
    await PoolDeckActionRunner.of(context).runAction(context,
      plan: plan,
      confirmationTextTarget: user.username,
      action: () async {
        await dashVm.deleteFamilyMember(user.id);
        await vm.loadAccounts(force: true);
      },
      successMessage: AppLocalizations.of(context).acctDeletedAccount((user.username).toString()),
    );
  }

  Widget _buildUserRow(
    BuildContext context,
    NasUserDto user,
    DashboardViewModel dashVm,
    SharingAndPoolViewModel vm,
    SessionAccessPolicy policy,
    bool isPro,
  ) {
    final colors = context.semanticColors;
    final canUpdateUser = policy.canWrite(const ['user.update']);
    final canDeleteUser = policy.canWrite(const ['user.delete']);
    final roleLabel = isPro
        ? (user.roles.isNotEmpty
            ? user.roles.first
            : (user.smb ? 'SMB' : 'LOCAL'))
        : (user.roles.isNotEmpty
            ? (AppLocalizations.of(context).acctAdmin)
            : (user.smb
                ? (AppLocalizations.of(context).acctMember)
                : (AppLocalizations.of(context).acctLocal)));
    final accent = user.locked
        ? colors.critical
        : (user.hasSshPubKey || user.twoFactorConfigured
            ? colors.healthy
            : Theme.of(context).colorScheme.primary);

    final hints = <String>[
      if (isPro) 'UID ${user.uid}',
      if (user.email.isNotEmpty) user.email,
      if (isPro && user.hasSshPubKey) (AppLocalizations.of(context).acctSshKeyOk),
      if (user.twoFactorConfigured) '2FA',
      if (user.locked) (AppLocalizations.of(context).acctLocked),
      if (!isPro && user.email.isEmpty && !user.locked)
        user.smb
            ? (AppLocalizations.of(context).acctSharedFoldersEnabled)
            : (AppLocalizations.of(context).acctSharingOff),
    ];
    final canDelete = !user.builtin && user.roles.isEmpty;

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
            isPro
                ? AppLocalizations.of(context).acctUserProMeta(
                    user.shell,
                    user.smb
                        ? AppLocalizations.of(context).opsOn
                        : AppLocalizations.of(context).statusOff,
                    user.hasSshPubKey
                        ? AppLocalizations.of(context).acctUserSshSet
                        : AppLocalizations.of(context).acctUserSshNone,
                  )
                : AppLocalizations.of(context).acctUserSimpleMeta(
                    user.smb
                        ? AppLocalizations.of(context).statusEnabled
                        : AppLocalizations.of(context).statusClosed,
                    user.locked
                        ? AppLocalizations.of(context).acctUserLocked
                        : AppLocalizations.of(context).acctUserActive,
                  ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: Key('user_full_edit_btn_${user.id}'),
                onPressed: !canUpdateUser
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 540,
                          builder: (_) => UserFullEditorSheet(user: user),
                        ),
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: Text(
                  isPro
                      ? (AppLocalizations.of(context).acctEditProfileSshKey)
                      : (AppLocalizations.of(context).acctEditMember),
                ),
              ),
              OutlinedButton.icon(
                key: Key('account_reset_pw_btn_${user.id}'),
                onPressed: !canUpdateUser
                    ? null
                    : () => _resetUserPassword(context, user, dashVm, vm),
                icon: const Icon(Icons.key_rounded, size: 16),
                label: Text(AppLocalizations.of(context).acctResetPassword),
              ),
              if (canDelete)
                TextButton.icon(
                  key: Key('account_delete_user_btn_${user.id}'),
                  style: TextButton.styleFrom(foregroundColor: colors.critical),
                  onPressed: !canDeleteUser
                      ? null
                      : () => _deleteUserAccount(context, user, dashVm, vm),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).acctDelete),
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
    SessionAccessPolicy policy,
  ) {
    final colors = context.semanticColors;
    final canUpdateGroup = policy.canWrite(const ['group.update']);
    final canDeleteGroup = policy.canWrite(const ['group.delete']);
    final memberNames = allUsers
        .where((u) => group.userIds.contains(u.id))
        .map((u) => u.username)
        .toList();

    return PoolDeckCollapsibleRow(
      rowKey: Key('account_group_row_${group.id}'),
      title: group.name,
      icon: group.builtin ? Icons.shield_outlined : Icons.group_outlined,
      accentColor: group.builtin
          ? colors.neutralBadge
          : Theme.of(context).colorScheme.secondary,
      statusLabel: 'GID ${group.gid}',
      summaryHint: AppLocalizations.of(context).acctGroupSummary(
        '${group.userIds.length}',
        group.smb ? AppLocalizations.of(context).acctGroupSmbTag : '',
        group.builtin ? AppLocalizations.of(context).acctGroupBuiltinTag : '',
      ),
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).acctGroupMembersList(
              memberNames.isEmpty
                  ? AppLocalizations.of(context).acctGroupMembersNone
                  : memberNames.join(', '),
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('group_edit_btn_${group.id}'),
                onPressed: (!canUpdateGroup || group.builtin)
                    ? null
                    : () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 520,
                          builder: (_) => GroupEditorSheet(existing: group),
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(AppLocalizations.of(context).acctEdit),
              ),
              if (!group.builtin)
                TextButton.icon(
                  key: Key('group_delete_btn_${group.id}'),
                  style: TextButton.styleFrom(foregroundColor: colors.critical),
                  onPressed: !canDeleteGroup
                      ? null
                      : () => PoolDeckActionRunner.of(context)
                              .runOperationAction<void>(
                            context,
                            operation: vm.repository.deleteGroupOp(group: group),
                            execute: (op) => vm.executeOperation(
                              op,
                              reloadAccounts: true,
                              refreshDashboard: false,
                            ),
                            successMessage:
                                AppLocalizations.of(context).acctGroupDeleted,
                          ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).acctDeleteAction),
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

