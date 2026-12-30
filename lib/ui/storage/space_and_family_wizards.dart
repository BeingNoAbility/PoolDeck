import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';

/// 4-in-1 Shared Space Creation Wizard (Dataset + Family ACL + SMB + Daily Snapshots).
class CreateSpaceWizardDialog extends StatefulWidget {
  const CreateSpaceWizardDialog({super.key});

  /// Strongly-typed entry point returning the created share name (or null).
  static Future<String?> show(BuildContext context) {
    return showPoolDeckActionSheet<String>(
      context: context,
      desktopWidth: 580,
      builder: (_) => const CreateSpaceWizardDialog(),
    );
  }

  @override
  State<CreateSpaceWizardDialog> createState() =>
      _CreateSpaceWizardDialogState();
}

class _CreateSpaceWizardDialogState extends State<CreateSpaceWizardDialog> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _inlineUserCtrl = TextEditingController();
  final _inlineFullNameCtrl = TextEditingController();
  final _inlinePassCtrl = TextEditingController();
  bool _showInlineAddMember = false;
  bool _creatingInlineMember = false;
  String? _inlineMemberError;
  String? _selectedPool;
  bool _enableDailySnapshots = true;
  final Map<int, FamilyAccessLevel> _accessByUid = {};

  @override
  void initState() {
    super.initState();
    final snap = context.read<DashboardViewModel>().snapshot;
    if (snap != null) {
      if (snap.pools.isNotEmpty) {
        _selectedPool = snap.pools.first.dto.name;
      }
      for (final member in snap.familyMembers) {
        _accessByUid[member.uid] = FamilyAccessLevel.readWrite;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _inlineUserCtrl.dispose();
    _inlineFullNameCtrl.dispose();
    _inlinePassCtrl.dispose();
    super.dispose();
  }

  Future<void> _previewAndCreate(
    DashboardViewModel vm,
    ShareSpaceRequest req,
    bool showTech,
  ) async {
    final plan = vm.shareSpaceUseCase.buildCreatePlan(req);
    final ok = await PoolDeckActionRunner.of(context).runJob(
      context,
      plan: plan,
      initiallyExpanded: false,
      requireDestructiveAck: true,
      detachStreamOnBackground: true,
      startJob: () => vm.createSharedSpace(req),
    );

    if (ok && mounted) {
      await vm.refresh();
      if (mounted) Navigator.of(context).pop(req.spaceName.trim());
    }
  }

  Future<void> _submitInlineFamilyMember(DashboardViewModel vm) async {
    final l10n = AppLocalizations.of(context);
    final u = _inlineUserCtrl.text.trim();
    final fullName =
        _inlineFullNameCtrl.text.trim().isEmpty ? u : _inlineFullNameCtrl.text.trim();
    final p = _inlinePassCtrl.text;
    if (!RegExp(r'^[a-z_][a-z0-9_-]{1,31}$').hasMatch(u)) {
      setState(() => _inlineMemberError = l10n.psWizUse232LowercaseAscii);
      return;
    }
    if (p.length < 4) {
      setState(() => _inlineMemberError = l10n.psWizPasswordMustBeAtLeast);
      return;
    }
    final plan = ExecutionPlan(
      titleMessage: LocalizedMessage.literal(
        l10n.psWizCreateFamilyMember(fullName),
      ),
      summaryMessage: LocalizedMessage.literal(
        l10n.psWizCreatesALocalSmbEnabled(u),
      ),
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage.literal(
            l10n.psWizCreateLocalSmbUser(u, fullName),
          ),
          rpcMethod: 'user.create',
          rpcParamsPreview: [
            {
              'username': u,
              'full_name': fullName,
              'password': '••••••',
              'smb': true,
              'group_create': true,
            },
          ],
        ),
      ],
    );
    final created = await PoolDeckActionRunner.of(context).run<NasUserDto>(
      context,
      plan: plan,
      initiallyExpanded: false,
      requireDestructiveAck: true,
      action: () {
        if (mounted) {
          setState(() {
            _creatingInlineMember = true;
            _inlineMemberError = null;
          });
        }
        return vm.createFamilyMember(
          username: u,
          fullName: fullName,
          password: p,
        );
      },
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _inlineMemberError = AppLocalizations.of(context).formatUserError(e);
          _creatingInlineMember = false;
        });
      },
    );
    if (created == null || !mounted) return;
    setState(() {
      _accessByUid[created.uid] = FamilyAccessLevel.readWrite;
      _inlineUserCtrl.clear();
      _inlineFullNameCtrl.clear();
      _inlinePassCtrl.clear();
      _showInlineAddMember = false;
      _creatingInlineMember = false;
    });
  }

  Widget _buildSpaceNameAndPresets(BuildContext context, String? validationError) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final preset in [
              (slug: 'photos', label: l10n.spacePresetPhotos),
              (slug: 'media', label: l10n.spacePresetMedia),
              (slug: 'docs', label: l10n.spacePresetDocs),
              (slug: 'backup', label: l10n.spacePresetBackup),
            ])
              ActionChip(
                key: Key('space_preset_${preset.slug}'),
                visualDensity: VisualDensity.compact,
                label: Text('${preset.label} (${preset.slug})', style: const TextStyle(fontSize: 12)),
                onPressed: () => setState(() {
                  _nameCtrl.text = preset.slug;
                  if (_descCtrl.text.trim().isEmpty) _descCtrl.text = preset.label;
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('space_wizard_name_field'),
          controller: _nameCtrl,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: l10n.spaceNameLabel,
            hintText: l10n.spaceNameHint,
            helperText: l10n.psWizUseLettersNumbersHyphensOr,
            helperMaxLines: 2,
            prefixIcon: const Icon(Icons.folder_shared_rounded),
            errorText: (validationError != null && _nameCtrl.text.isNotEmpty)
                ? l10n.localizeValidationError(validationError)
                : null,
            errorStyle: TextStyle(color: context.semanticColors.critical),
            errorMaxLines: 2,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _descCtrl,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: l10n.spaceDescLabel,
            prefixIcon: const Icon(Icons.notes_rounded),
          ),
        ),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.spaceDailySnapshotsToggle),
          subtitle: Text(l10n.spaceDailySnapshotsHint, style: Theme.of(context).textTheme.bodySmall),
          value: _enableDailySnapshots,
          onChanged: (v) => setState(() => _enableDailySnapshots = v),
        ),
      ],
    );
  }

  Widget _buildNoFamilyMemberTipCard(
    BuildContext context,
    DashboardViewModel vm, {
    required bool canAddMember,
  }) {
    final l10n = AppLocalizations.of(context);
    return Container(
      key: const Key('space_wizard_no_family_tip'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: context.semanticColors.attention.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.semanticColors.attention.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.psWizTipTruenasDisablesSmbLogin,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.semanticColors.attention,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            key: const Key('space_wizard_quick_add_family_btn'),
            onPressed: !canAddMember
                ? null
                : () => setState(
                      () => _showInlineAddMember = !_showInlineAddMember,
                    ),
            icon: Icon(
              _showInlineAddMember ? Icons.expand_less_rounded : Icons.person_add_alt_1_rounded,
              size: 16,
            ),
            label: Text(
              _showInlineAddMember ? l10n.spaceQuickCreateCollapse : l10n.spaceQuickCreateExpand,
            ),
          ),
          if (_showInlineAddMember && canAddMember) ...[
            const SizedBox(height: 10),
            TextField(
              key: const Key('space_inline_member_user_field'),
              controller: _inlineUserCtrl,
              decoration: InputDecoration(isDense: true, labelText: l10n.spaceQuickUserHint),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _inlineFullNameCtrl,
              decoration: InputDecoration(isDense: true, labelText: l10n.spaceQuickNickHint),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('space_inline_member_pass_field'),
              controller: _inlinePassCtrl,
              obscureText: true,
              decoration: InputDecoration(
                isDense: true,
                labelText: l10n.spaceQuickPwdHint,
                errorText: _inlineMemberError,
                errorStyle: TextStyle(color: context.semanticColors.critical),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('space_inline_member_submit_btn'),
              onPressed: (_creatingInlineMember || !canAddMember)
                  ? null
                  : () => _submitInlineFamilyMember(vm),
              child: Text(l10n.psWizCreateGrantReadWrite),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final snap = vm.snapshot;
    final pools = snap?.pools ?? const [];
    final familyMembers = snap?.familyMembers ?? const <NasUserDto>[];
    final existingShares = (snap?.datasets ?? const [])
        .map((d) => d.smbShare?.name ?? '')
        .where((n) => n.isNotEmpty)
        .toSet();

    final req = ShareSpaceRequest(
      poolName: _selectedPool ?? (pools.isNotEmpty ? pools.first.dto.name : ''),
      spaceName: _nameCtrl.text,
      description: _descCtrl.text,
      accessByUid: Map.of(_accessByUid),
      enableDailySnapshots: _enableDailySnapshots,
    );
    final validationError = pools.isEmpty
        ? l10n.spaceCreatePoolFirst
        : vm.shareSpaceUseCase.validate(req, existingShareNames: existingShares);

    final policy = SessionAccessPolicy.of(context);
    final canCreateSpace = policy.canWrite(
      const ['pool.dataset.create', 'sharing.smb.create'],
    );
    final canAddMember = policy.canWrite(const ['user.create']);

    return PoolDeckSheetScaffold(
      title: l10n.spaceWizardTitle,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['pool.dataset.create', 'sharing.smb.create'],
      icon: Icons.folder_shared_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pools.isNotEmpty)
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _selectedPool ?? pools.first.dto.name,
              decoration: InputDecoration(
                labelText: l10n.spacePoolLabel,
                prefixIcon: const Icon(Icons.storage_rounded),
              ),
              items: pools
                  .map(
                    (p) => DropdownMenuItem(
                      value: p.dto.name,
                      child: Text(
                        l10n.psWizFree(
                          p.dto.name,
                          PoolDeckFormatters.formatBytes(p.effectiveFreeBytes),
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _selectedPool = v),
            ),
          const SizedBox(height: 12),
          _buildSpaceNameAndPresets(context, validationError),
          const Divider(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.familyMembersTitle,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: canAddMember
                    ? () async {
                        final added = await showPoolDeckActionSheet<NasUserDto>(
                          context: context,
                          desktopWidth: 460,
                          builder: (_) => const AddFamilyMemberDialog(),
                        );
                        if (added != null && mounted) {
                          setState(
                            () => _accessByUid[added.uid] =
                                FamilyAccessLevel.readWrite,
                          );
                        }
                      }
                    : null,
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                label: Text(l10n.familyAddMemberAction),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (familyMembers.isEmpty)
            _buildNoFamilyMemberTipCard(
              context,
              vm,
              canAddMember: canAddMember,
            ),
          FamilyPermissionMatrixEditor(
            familyMembers: familyMembers,
            accessByUid: _accessByUid,
            onChanged: (uid, level) => setState(() => _accessByUid[uid] = level),
          ),
          if (validationError != null && pools.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              l10n.localizeValidationError(validationError),
              style: TextStyle(
                color: context.semanticColors.critical,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('space_wizard_submit_btn'),
          onPressed: (validationError == null && canCreateSpace)
              ? () => _previewAndCreate(vm, req, prefs.isProMode)
              : null,
          child: Text(l10n.spacePreviewAndCreate),
        ),
      ],
    );
  }
}

/// Quick modal to create a local SMB-enabled TrueNAS family user account.
class AddFamilyMemberDialog extends StatefulWidget {
  const AddFamilyMemberDialog({super.key});

  /// Strongly-typed entry point returning the created [NasUserDto] (or null).
  static Future<NasUserDto?> show(BuildContext context) {
    return showPoolDeckActionSheet<NasUserDto>(
      context: context,
      desktopWidth: 480,
      builder: (_) => const AddFamilyMemberDialog(),
    );
  }

  @override
  State<AddFamilyMemberDialog> createState() => _AddFamilyMemberDialogState();
}

class _AddFamilyMemberDialogState extends State<AddFamilyMemberDialog> {
  static final RegExp _validUnixUsername =
      RegExp(r'^[a-z_][a-z0-9_-]{0,30}$');

  final _userCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _saving = false;
  String? _usernameError;
  String? _error;

  @override
  void dispose() {
    _userCtrl.dispose();
    _nameCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  String? _validateUsername(String raw) {
    final u = raw.trim();
    if (u.isEmpty) return null;
    if (!_validUnixUsername.hasMatch(u)) {
      return AppLocalizations.of(context).psWizUseLowercaseAsciiLettersDigits;
    }
    return null;
  }

  Future<void> _submit() async {
    final username = _userCtrl.text.trim();
    final fullName = _nameCtrl.text.trim();
    final pass = _passCtrl.text;
    final confirm = _confirmPassCtrl.text;

    final userErr = _validateUsername(username);
    if (username.isEmpty || userErr != null) {
      setState(() {
        _usernameError = userErr ??
            (AppLocalizations.of(context).psWizPleaseEnterAValidLogin);
      });
      return;
    }
    if (fullName.isEmpty) {
      setState(() {
        _error = AppLocalizations.of(context).psWizPleaseEnterTheMemberDisplay;
      });
      return;
    }
    if (pass.length < 4) {
      setState(() {
        _error = AppLocalizations.of(context).psWizPasswordMinLengthError;
      });
      return;
    }
    if (pass != confirm) {
      setState(() {
        _error = AppLocalizations.of(context).psWizPasswordsDoNotMatch;
      });
      return;
    }

    // Honor PoolDeck's 100% write-preview promise with strict secret redaction:
    // the password is ALWAYS masked as '••••••' in Dry-Run preview!
    final plan = ExecutionPlan(
      titleMessage: LocalizedMessage.literal(
        AppLocalizations.of(context).psWizCreateFamilyMember((fullName).toString()),
      ),
      summaryMessage: LocalizedMessage.literal(
        AppLocalizations.of(context).psWizCreatesALocalSmbEnabled((username).toString()),
      ),
      steps: [
        ExecutionStep(
          plainTitleMessage: LocalizedMessage.literal(
            AppLocalizations.of(context).psWizCreateLocalSmbUser((username).toString(), (fullName).toString()),
          ),
          rpcMethod: 'user.create',
          rpcParamsPreview: [
            {
              'username': username,
              'full_name': fullName,
              'password': '••••••',
              'smb': true,
              'group_create': true,
            },
          ],
        ),
      ],
    );
    final created = await PoolDeckActionRunner.of(context).run<NasUserDto>(
      context,
      plan: plan,
      initiallyExpanded: false,
      requireDestructiveAck: true,
      action: () {
        if (mounted) {
          setState(() {
            _saving = true;
            _error = null;
            _usernameError = null;
          });
        }
        return context.read<DashboardViewModel>().createFamilyMember(
              username: username,
              fullName: fullName,
              password: pass,
            );
      },
      onError: (e) {
        if (mounted) {
          setState(() {
            _saving = false;
            _error = AppLocalizations.of(context).formatUserError(e);
          });
        }
      },
    );
    if (created != null && mounted) {
      Navigator.of(context).pop(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canCreateUser =
        SessionAccessPolicy.of(context).canWrite(const ['user.create']);
    return PoolDeckSheetScaffold(
      title: l10n.familyAddMemberTitle,
      accessScope: SheetAccessScope.writeForm,
      requiredRpcMethods: const ['user.create'],
      icon: Icons.person_add_alt_1_rounded,
      isBusy: _saving,
      onClose: _saving ? null : () => Navigator.of(context).pop(),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('add_family_username_field'),
            controller: _userCtrl,
            textInputAction: TextInputAction.next,
            onChanged: (v) =>
                setState(() => _usernameError = _validateUsername(v)),
            decoration: InputDecoration(
              labelText: l10n.familyUsernameLabel,
              hintText: AppLocalizations.of(context).psWizEGAlexLowercaseAscii,
              errorText: _usernameError,
              errorStyle: TextStyle(color: context.semanticColors.critical),
              errorMaxLines: 2,
              prefixIcon: const Icon(Icons.alternate_email_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('add_family_fullname_field'),
            controller: _nameCtrl,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: l10n.familyFullNameLabel,
              hintText: AppLocalizations.of(context).psWizEGAlexChen,
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('add_family_password_field'),
            controller: _passCtrl,
            textInputAction: TextInputAction.next,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: l10n.familyPasswordLabel,
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                key: const Key('add_family_pass_visibility_btn'),
                tooltip: _obscurePassword
                    ? l10n.tooltipShowPassword
                    : l10n.tooltipHidePassword,
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('add_family_confirm_password_field'),
            controller: _confirmPassCtrl,
            textInputAction: TextInputAction.done,
            onSubmitted: (_saving || !canCreateUser) ? null : (_) => _submit(),
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).psWizConfirmPassword,
              prefixIcon: const Icon(Icons.lock_reset_rounded),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(
                color: context.semanticColors.critical,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('add_family_submit_btn'),
          onPressed: (_saving || _usernameError != null || !canCreateUser)
              ? null
              : _submit,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.familyAddMemberAction),
        ),
      ],
    );
  }
}

/// Displays and copies a ready-to-send Family Connection Card for SMB shares.
class FamilyConnectionCardDialog extends StatelessWidget {
  const FamilyConnectionCardDialog({
    super.key,
    required this.card,
  });

  final FamilyConnectionCard card;

  static Future<void> show(
    BuildContext context, {
    required FamilyConnectionCard card,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => FamilyConnectionCardDialog(card: card),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final formattedCard = l10n.formatFamilyConnectionCard(card);
    return AlertDialog(
      icon: Icon(
        Icons.share_rounded,
        color: Theme.of(context).colorScheme.primary,
        size: 32,
      ),
      title: Text('${l10n.familyCardTitle}: ${card.shareName}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SelectableText(
            formattedCard,
            style: const TextStyle(height: 1.5, fontSize: 13),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            AppLocalizations.of(context).uiClose,
          ),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: formattedCard));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.familyCardCopied)),
              );
              Navigator.of(context).pop();
            }
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: Text(l10n.familyCardCopyAction),
        ),
      ],
    );
  }
}
