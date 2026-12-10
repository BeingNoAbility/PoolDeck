import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadExtras());
  }

  Future<void> _loadExtras() async {
    if (!mounted) return;
    final vm = context.read<SharingAndPoolViewModel>();
    final opsVm = context.read<SystemOpsViewModel?>();
    if (opsVm != null && !opsVm.servicesLoaded) {
      unawaited(opsVm.loadServices());
    }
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

  String _presetPlainLabel(SmbPresetDto p, bool isZh) {
    switch (p.key) {
      case 'DEFAULT_SHARE':
        return isZh ? '默认通用共享 (DEFAULT_SHARE)' : 'Default Share (DEFAULT_SHARE)';
      case 'TIMEMACHINE_SHARE':
        return isZh ? 'macOS 时间机器备份 (TIMEMACHINE_SHARE)' : 'macOS Time Machine (TIMEMACHINE_SHARE)';
      case 'MULTIPROTOCOL_SHARE':
        return isZh ? '多协议共享 SMB+NFS (MULTIPROTOCOL_SHARE)' : 'Multi-Protocol SMB+NFS';
      case 'PRIVATE_DATASETS_SHARE':
      case 'PRIVATE_DATASETS':
        return isZh ? '每用户独立私人目录 (PRIVATE_DATASETS_SHARE)' : 'Private User Datasets';
      case 'LEGACY_SHARE':
        return isZh ? '传统兼容共享 (LEGACY_SHARE · 支持访客)' : 'Legacy Share (supports Guest OK)';
      default:
        return '${p.verboseName} (${p.key})';
    }
  }

  Future<void> _saveShareConfig() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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

    final plan = vm.planUpdateSmbShare(
      share: widget.share,
      payload: payload,
      isProtectedDataset: widget.isProtectedDataset,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.updateSmbShare(
          shareId: widget.share.id,
          payload: payload,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Update failed');
      },
      successMessage: isZh ? 'SMB 共享配置已更新' : 'SMB share settings updated',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _saveShareAcl() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planSetSmbShareAcl(
      shareName: widget.share.name,
      entries: _aclEntries,
      isZh: isZh,
    );
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.setSmbShareAcl(
          shareName: widget.share.name,
          entries: _aclEntries,
        );
        if (!saved) throw Exception(vm.lastActionError ?? 'Share ACL update failed');
      },
      successMessage: isZh ? 'SMB Share ACL 已保存' : 'SMB Share ACL saved',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SharingAndPoolViewModel>();
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;

    final presets = vm.smbPresets.isNotEmpty
        ? vm.smbPresets
        : const [
            SmbPresetDto(key: 'DEFAULT_SHARE', verboseName: 'Default share parameters'),
            SmbPresetDto(key: 'LEGACY_SHARE', verboseName: 'Legacy share parameters'),
            SmbPresetDto(key: 'TIMEMACHINE_SHARE', verboseName: 'Multi-user time machine'),
            SmbPresetDto(key: 'MULTIPROTOCOL_SHARE', verboseName: 'Multi-protocol shares'),
            SmbPresetDto(key: 'PRIVATE_DATASETS_SHARE', verboseName: 'Private SMB Datasets'),
          ];
    final effectivePurpose = presets.any((p) => p.key == _purpose)
        ? _purpose
        : presets.first.key;

    return AlertDialog(
      title: Text(
        isZh ? '编辑 SMB 共享「${widget.share.name}」' : 'Edit SMB Share "${widget.share.name}"',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.share.path,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
              ),
              if (widget.isProtectedDataset) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.attention.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.attention.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 18, color: colors.attention),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isZh
                              ? '此共享关联受保护的复杂 ACL 数据集：此处仅编辑 SMB 共享层属性，不会改动底层文件系统 ACL。'
                              : 'Protected dataset: edits here only update SMB share parameters and never overwrite filesystem ACLs.',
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
                  title: Text(isZh ? '启用此 SMB 共享' : 'Share Enabled'),
                  value: _enabled,
                  onChanged: ro ? null : (v) => setState(() => _enabled = v),
                ),
              ),
              TextField(
                key: const Key('smb_edit_name_field'),
                controller: _nameCtrl,
                enabled: !ro,
                decoration: InputDecoration(labelText: isZh ? '共享名称' : 'Share Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('smb_edit_comment_field'),
                controller: _commentCtrl,
                enabled: !ro,
                decoration: InputDecoration(labelText: isZh ? '共享备注说明' : 'Description / Comment'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('smb_edit_purpose_dropdown'),
                isExpanded: true,
                initialValue: effectivePurpose,
                decoration: InputDecoration(
                  labelText: isZh ? '官方用途预设 (Purpose)' : 'Official Purpose Preset',
                ),
                items: presets
                    .map(
                      (p) => DropdownMenuItem(
                        value: p.key,
                        child: Text(
                          _presetPlainLabel(p, isZh),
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
                Builder(
                  builder: (ctx) {
                    final theme = Theme.of(ctx);
                    final opsVm = ctx.watch<SystemOpsViewModel?>();
                    final appleEnabled =
                        opsVm == null || !opsVm.servicesLoaded || opsVm.smbConfig.appleExtensions;
                    if (appleEnabled) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: theme.colorScheme.error.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.apple_rounded,
                              size: 18,
                              color: theme.colorScheme.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isZh
                                    ? 'TrueNAS 25.10 要求先开启全局 SMB「Apple SMB2/3 协议扩展 (aapl_extensions)」才能保存时间机器共享。'
                                    : 'TrueNAS 25.10 requires global SMB Apple SMB2/3 extensions (aapl_extensions) before saving a Time Machine share.',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            if (!ro) ...[
                              const SizedBox(width: 8),
                              FilledButton.tonal(
                                key: const Key('smb_enable_aapl_btn'),
                                onPressed: opsVm.isBusy
                                    ? null
                                    : () async {
                                        final plan = opsVm.planUpdateSmbGlobalConfig(
                                          payload: const {'aapl_extensions': true},
                                          isZh: isZh,
                                        );
                                        await confirmAndRunOpsAction(
                                          ctx,
                                          plan: plan,
                                          action: () => opsVm.executeUpdateSmbGlobalConfig(
                                            const {'aapl_extensions': true},
                                          ),
                                          successMessage: isZh
                                              ? '已启用 Apple SMB2/3 协议扩展。'
                                              : 'Apple SMB2/3 extensions enabled.',
                                        );
                                      },
                                child: Text(isZh ? '一键开启' : 'Enable'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  key: const Key('smb_edit_guestok_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '允许匿名访客访问 (Guest OK)' : 'Allow Guest Access (guestok)'),
                  subtitle: Text(
                    _purpose == 'LEGACY_SHARE'
                        ? (isZh
                            ? '关闭可消除局域网免密读写安全隐患（推荐关闭）'
                            : 'Disable to prevent unauthenticated LAN access (recommended)')
                        : (isZh
                            ? 'TrueNAS 25.10 仅在用途预设为 LEGACY_SHARE 时允许开启匿名访客访问'
                            : 'On TrueNAS 25.10+, Guest OK is only available under the LEGACY_SHARE preset'),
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
                  title: Text(isZh ? '隐藏无权访问的文件与目录 (ABE)' : 'Access-Based Share Enumeration (ABE)'),
                  value: _abe,
                  onChanged: ro ? null : (v) => setState(() => _abe = v),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '在网络邻居中可见 (Browsable)' : 'Browsable to Network Clients'),
                  value: _browsable,
                  onChanged: ro ? null : (v) => setState(() => _browsable = v),
                ),
              ),
              const SizedBox(height: 10),
              // Pro Track: Share-Level ACL
              PoolDeckCollapsibleCard(
                key: const Key('smb_edit_share_acl_card'),
                title: isZh ? '专业设置：SMB 共享级权限 (Share ACL)' : 'Pro: SMB Share ACL',
                summaryText: isZh
                    ? '${_aclEntries.length} 条入口规则（独立于底层 ZFS 文件系统 ACL）'
                    : '${_aclEntries.length} entries (separate from ZFS filesystem ACL)',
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
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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
                                  items: const [
                                    DropdownMenuItem(value: 'FULL', child: Text('FULL')),
                                    DropdownMenuItem(value: 'CHANGE', child: Text('CHANGE')),
                                    DropdownMenuItem(value: 'READ', child: Text('READ')),
                                  ],
                                  onChanged: ro
                                      ? null
                                      : (v) {
                                          if (v == null) return;
                                          final updated = List<SmbShareAclEntryDto>.from(_aclEntries);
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
                            label: Text(isZh ? '仅保存 Share ACL' : 'Save Share ACL'),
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
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('smb_edit_save_btn'),
          onPressed: ro ? null : _saveShareConfig,
          child: Text(isZh ? '预览并保存共享设置' : 'Review & Save'),
        ),
      ],
    );
  }
}
