import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Full lifecycle editor for an existing SMB Share (`sharing.smb.update`,
/// `sharing.smb.presets`, `sharing.smb.getacl`, `sharing.smb.setacl`).
///
/// Respects [DatasetWritePolicy]: when [isProtectedDataset] is true, explicitly
/// reassures the user that only SMB share-level parameters are updated and the
/// underlying complex ZFS filesystem ACL is never touched.
class SmbShareEditSheet extends StatefulWidget {
  const SmbShareEditSheet({
    super.key,
    required this.share,
    this.isProtectedDataset = false,
  });

  final SmbShareDto share;
  final bool isProtectedDataset;

  @override
  State<SmbShareEditSheet> createState() => _SmbShareEditSheetState();
}

class _SmbShareEditSheetState extends State<SmbShareEditSheet> {
  late TextEditingController _nameCtrl;
  late TextEditingController _commentCtrl;
  late String _purpose;
  late bool _enabled;
  late bool _guestOk;
  late bool _abe;
  late bool _browsable;

  bool _loadingAcl = true;
  List<SmbShareAclEntryDto> _aclEntries = const [];

  @override
  void initState() {
    super.initState();
    final s = widget.share;
    _nameCtrl = TextEditingController(text: s.name);
    _commentCtrl = TextEditingController(text: s.comment);
    _purpose = s.purpose.isEmpty ? 'DEFAULT_SHARE' : s.purpose;
    _enabled = s.enabled;
    _guestOk = s.guestOk;
    _abe = s.accessBasedShareEnumeration;
    _browsable = s.browsable;
  }

  Future<void> _loadPresetsAndAcl(SharingAndPoolViewModel vm) async {
    await vm.loadSmbPresets();
    final acl = await vm.fetchSmbShareAcl(widget.share.name);
    if (!mounted) return;
    setState(() {
      _aclEntries = acl;
      _loadingAcl = false;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  String _presetPlainLabel(SmbPresetDto p) {
    switch (p.key) {
      case 'DEFAULT_SHARE':
        return AppLocalizations.of(context).shrDefaultShareDefaultShare;
      case 'TIMEMACHINE_SHARE':
        return AppLocalizations.of(context).shrMacosTimeMachineTimemachineShare;
      case 'MULTIPROTOCOL_SHARE':
        return AppLocalizations.of(context).shrMultiProtocolSmbNfs;
      case 'PRIVATE_DATASETS_SHARE':
      case 'PRIVATE_DATASETS':
        return AppLocalizations.of(context).shrPrivateUserDatasets;
      case 'LEGACY_SHARE':
        return AppLocalizations.of(context).shrLegacyShareSupportsGuestOk;
      default:
        return '${p.verboseName} (${p.key})';
    }
  }

  Future<void> _saveShareConfig() async {
    final vm = context.read<SharingAndPoolViewModel>();
    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim().isEmpty ? widget.share.name : _nameCtrl.text.trim(),
      'comment': _commentCtrl.text.trim(),
      'purpose': _purpose,
      'enabled': _enabled,
      'access_based_share_enumeration': _abe,
      'browsable': _browsable,
      if (_purpose == 'LEGACY_SHARE')
        'options': <String, dynamic>{
          'purpose': 'LEGACY_SHARE',
          'guestok': _guestOk,
        },
    };

    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateSmbShareOp(
        share: widget.share,
        payload: payload,
        isProtectedDataset: widget.isProtectedDataset,
      ),
      execute: (op) => vm.executeOperation(op),
      successMessage: AppLocalizations.of(context).shrSmbShareSettingsUpdated,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _saveShareAcl() async {
    final vm = context.read<SharingAndPoolViewModel>();
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.setSmbShareAclOp(
        shareName: widget.share.name,
        entries: _aclEntries,
      ),
      execute: (op) => vm.executeOperation(op, refreshDashboard: false),
      successMessage: AppLocalizations.of(context).shrSmbShareAclSaved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SharingAndPoolViewModel>();
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final ro = !policy.canWrite(const ['sharing.smb.update']);
    final aclRo = !policy.canWrite(const ['sharing.smb.setacl']);
    final l10n = AppLocalizations.of(context);
    final presets = _resolvedPresets(vm, l10n);
    final effectivePurpose = presets.any((p) => p.key == _purpose)
        ? _purpose
        : presets.first.key;

    return SessionScopedLoader<SystemOpsViewModel>(
      shouldLoad: (v) => !v.servicesLoaded && !v.loadingServices,
      onLoad: (_, v) => unawaited(v.loadServices()),
      child: SessionScopedLoader<SharingAndPoolViewModel>(
        onLoad: (_, v) => unawaited(_loadPresetsAndAcl(v)),
        child: PoolDeckSheetScaffold(
      icon: Icons.folder_shared_rounded,
      title: l10n.shrEditSmbShare(widget.share.name),
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods: const ['sharing.smb.update'],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.share.path,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(fontFamily: 'monospace'),
          ),
          if (widget.isProtectedDataset) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.attention.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: colors.attention.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, size: 18, color: colors.attention),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.shrProtectedDatasetEditsHereOnly,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const Key('smb_edit_enabled_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.shrShareEnabled),
              value: _enabled,
              onChanged: ro ? null : (v) => setState(() => _enabled = v),
            ),
          ),
          TextField(
            key: const Key('smb_edit_name_field'),
            controller: _nameCtrl,
            enabled: !ro,
            decoration: InputDecoration(labelText: l10n.shrShareName),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('smb_edit_comment_field'),
            controller: _commentCtrl,
            enabled: !ro,
            decoration: InputDecoration(labelText: l10n.shrDescriptionComment),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const Key('smb_edit_purpose_dropdown'),
            isExpanded: true,
            initialValue: effectivePurpose,
            decoration:
                InputDecoration(labelText: l10n.shrOfficialPurposePreset),
            items: presets
                .map(
                  (p) => DropdownMenuItem(
                    value: p.key,
                    child: Text(
                      _presetPlainLabel(p),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: ro
                ? null
                : (v) {
                    if (v != null) setState(() => _purpose = v);
                  },
          ),
          if (_purpose == 'TIMEMACHINE_SHARE')
            _buildAppleExtensionsBanner(context, l10n, ro),
          const SizedBox(height: 8),
          ..._buildShareOptionSwitches(l10n, ro),
          const SizedBox(height: 10),
          _buildShareAclCard(l10n, aclRo),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('smb_edit_save_btn'),
          onPressed: ro ? null : _saveShareConfig,
          child: Text(l10n.shrReviewSave),
        ),
      ],
      ),
      ),
    );
  }

  List<SmbPresetDto> _resolvedPresets(
    SharingAndPoolViewModel vm,
    AppLocalizations l10n,
  ) {
    if (vm.smbPresets.isNotEmpty) return vm.smbPresets;
    return [
      SmbPresetDto(
        key: 'DEFAULT_SHARE',
        verboseName: l10n.smbDefaultShareParams,
      ),
      SmbPresetDto(
        key: 'LEGACY_SHARE',
        verboseName: l10n.smbLegacyShareParams,
      ),
      SmbPresetDto(
        key: 'TIMEMACHINE_SHARE',
        verboseName: l10n.smbMultiUserTimeMachine,
      ),
      const SmbPresetDto(
        key: 'MULTIPROTOCOL_SHARE',
        verboseName: 'Multi-protocol shares',
      ),
      const SmbPresetDto(
        key: 'PRIVATE_DATASETS_SHARE',
        verboseName: 'Private SMB Datasets',
      ),
    ];
  }

  Widget _buildAppleExtensionsBanner(
    BuildContext context,
    AppLocalizations l10n,
    bool ro,
  ) {
    return Builder(
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final opsVm = ctx.watch<SystemOpsViewModel?>();
        final appleEnabled = opsVm == null ||
            !opsVm.servicesLoaded ||
            opsVm.smbConfig.appleExtensions;
        if (appleEnabled) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border:
                  Border.all(color: theme.colorScheme.error.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.apple_rounded,
                    size: 18, color: theme.colorScheme.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.shrEnableGlobalSmbAppleSmb2,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (!ro &&
                    SessionAccessPolicy.of(ctx)
                        .canWrite(const ['smb.update'])) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    key: const Key('smb_enable_aapl_btn'),
                    onPressed: opsVm.isBusy
                        ? null
                        : () => PoolDeckActionRunner.of(ctx)
                                .runOperationAction<void>(
                              ctx,
                              operation: opsVm.repository.updateSmbGlobalConfigOp(
                                payload: const {'aapl_extensions': true},
                              ),
                              execute: (op) => opsVm.executeOperation(
                                op,
                                reloadServices: true,
                              ),
                              successMessage: l10n.shrAppleSmb23ExtensionsEnabled,
                            ),
                    child: Text(l10n.shrEnable),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildShareOptionSwitches(AppLocalizations l10n, bool ro) {
    return [
      Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          key: const Key('smb_edit_guestok_switch'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.shrAllowGuestAccessGuestok),
          subtitle: Text(
            _purpose == 'LEGACY_SHARE'
                ? l10n.shrDisableToPreventUnauthenticatedLan
                : l10n.shrGuestOkIsAvailableUnder,
            style: const TextStyle(fontSize: 12),
          ),
          value: _purpose == 'LEGACY_SHARE' ? _guestOk : false,
          onChanged: (ro || _purpose != 'LEGACY_SHARE')
              ? null
              : (v) => setState(() => _guestOk = v),
        ),
      ),
      Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          key: const Key('smb_edit_abe_switch'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.shrAccessBasedShareEnumerationAbe),
          value: _abe,
          onChanged: ro ? null : (v) => setState(() => _abe = v),
        ),
      ),
      Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.shrBrowsableToNetworkClients),
          value: _browsable,
          onChanged: ro ? null : (v) => setState(() => _browsable = v),
        ),
      ),
    ];
  }

  Widget _buildShareAclCard(AppLocalizations l10n, bool ro) {
    return PoolDeckCollapsibleCard(
      key: const Key('smb_edit_share_acl_card'),
      title: l10n.shrProSmbShareAcl,
      summaryText: l10n.shrEntriesSeparateFromZfsFilesystem(
        _aclEntries.length.toString(),
      ),
      leadingIcon: Icons.admin_panel_settings_outlined,
      child: _loadingAcl
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < _aclEntries.length; i++) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_aclEntries[i].aeWhoStr} (${_aclEntries[i].aeWhoSid})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        key: Key('smb_acl_perm_$i'),
                        value: const {'FULL', 'CHANGE', 'READ'}
                                .contains(_aclEntries[i].aePerm)
                            ? _aclEntries[i].aePerm
                            : 'FULL',
                        items: [
                          DropdownMenuItem(
                              value: 'FULL', child: Text(l10n.smbPermFull)),
                          DropdownMenuItem(
                              value: 'CHANGE', child: Text(l10n.smbPermChange)),
                          DropdownMenuItem(
                              value: 'READ', child: Text(l10n.accessReadOnly)),
                        ],
                        onChanged: ro
                            ? null
                            : (v) {
                                if (v == null) return;
                                final updated =
                                    List<SmbShareAclEntryDto>.from(_aclEntries);
                                updated[i] = SmbShareAclEntryDto(
                                  aeWhoSid: _aclEntries[i].aeWhoSid,
                                  aeWhoStr: _aclEntries[i].aeWhoStr,
                                  aePerm: v,
                                  aeType: _aclEntries[i].aeType,
                                );
                                setState(() => _aclEntries = updated);
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('smb_save_share_acl_btn'),
                  onPressed: ro ? null : _saveShareAcl,
                  icon: const Icon(Icons.save_outlined, size: 16),
                  label: Text(l10n.shrSaveShareAcl),
                ),
              ],
            ),
    );
  }
}
