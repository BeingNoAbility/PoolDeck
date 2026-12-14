import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';

/// Capability-gated TrueNAS 27.0+ Native S3 Object Storage section
/// (`sharing.s3.*`, `s3.accesskey.*`, `s3.config`) mounted inside
/// [NfsAndBlockSharesView].
///
/// Renders [SizedBox.shrink] on TrueNAS 25.04 / 25.10 (zero lock clutter).
class NativeS3Section extends StatefulWidget {
  const NativeS3Section({super.key});

  @override
  State<NativeS3Section> createState() => _NativeS3SectionState();
}

class _NativeS3SectionState extends State<NativeS3Section> {
  bool _initialLoadRequested = false;

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<SharingAndPoolViewModel?>(context);
    if (vm == null || !vm.supportsNativeS3) {
      return const SizedBox.shrink();
    }

    if (!_initialLoadRequested) {
      _initialLoadRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(vm.loadS3());
      });
    }

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;
    final cfg = vm.s3Config;
    final buckets = vm.s3Buckets;
    final keys = vm.s3AccessKeys;

    final listenerSummary = (cfg != null && cfg.listeners.isNotEmpty)
        ? cfg.listeners
            .map((l) => '${l.address}:${l.port}${l.tls ? " (TLS)" : ""}')
            .join(', ')
        : '0.0.0.0:9000';

    return Column(
      key: const Key('native_s3_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        // ── 1. Native S3 Buckets Card ──
        PoolDeckCollapsibleCard(
          key: const Key('s3_buckets_card'),
          headerKey: const Key('s3_buckets_card_header'),
          leadingIcon: Icons.cloud_queue_rounded,
          accentColor: colors.protected,
          title: isZh
              ? '原生 S3 对象存储桶 (TrueNAS 27.0+)'
              : 'Native S3 Object Buckets (27.0+)',
          summaryText: !vm.s3Loaded && vm.loadingS3
              ? (isZh ? '正在读取 S3 存储桶与密钥…' : 'Loading S3 buckets & keys…')
              : (isZh
                  ? '${buckets.length} 个存储桶 • 监听 $listenerSummary${cfg?.region.isNotEmpty == true ? " • 区域 ${cfg!.region}" : ""}'
                  : '${buckets.length} bucket(s) • $listenerSummary${cfg?.region.isNotEmpty == true ? " • ${cfg!.region}" : ""}'),
          trailingBadge: SoftBadgePill(
            label: '${buckets.length}',
            color: buckets.isNotEmpty ? colors.healthy : colors.protected,
          ),
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isZh
                          ? '每个原生 S3 存储桶直接映射到 ZFS 数据集，原生继承快照、配额与复制，并支持以只读叠加（DATASET）模式共享现有 SMB/NFS 数据。'
                          : 'Each bucket maps directly to a ZFS dataset inheriting snapshots & quotas, or exposes existing SMB/NFS datasets read-only via DATASET layout.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: isZh ? '刷新' : 'Refresh',
                    onPressed: vm.loadingS3
                        ? null
                        : () => vm.loadS3(force: true),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                ],
              ),
              if (vm.s3Error != null) ...[
                const SizedBox(height: 6),
                Text(
                  vm.s3Error!,
                  style: TextStyle(color: colors.critical, fontSize: 12),
                ),
              ],
              const SizedBox(height: 10),
              if (buckets.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh ? '暂无原生 S3 存储桶。' : 'No native S3 buckets configured.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final bucket in buckets)
                  Container(
                    key: Key('s3_bucket_row_${bucket.id}'),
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
                                    bucket.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SoftBadgePill(
                                    label: bucket.isReadOnlyDatasetOverlay
                                        ? (isZh ? 'DATASET 只读叠加' : 'DATASET RO')
                                        : (isZh ? 'BUCKET 读写' : 'BUCKET RW'),
                                    color: bucket.isReadOnlyDatasetOverlay
                                        ? colors.attention
                                        : colors.healthy,
                                  ),
                                  if (!bucket.enabled)
                                    SoftBadgePill(
                                      label: isZh ? '已停用' : 'Disabled',
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${bucket.dataset}  •  ${isZh ? "归属" : "Owner"}: ${bucket.owner}',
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
                            key: Key('s3_bucket_edit_btn_${bucket.id}'),
                            tooltip: isZh ? '编辑' : 'Edit',
                            onPressed: () => S3BucketEditorSheet.show(
                              context,
                              existing: bucket,
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                          ),
                          IconButton(
                            key: Key('s3_bucket_delete_btn_${bucket.id}'),
                            tooltip: isZh ? '注销存储桶' : 'Deregister bucket',
                            onPressed: () =>
                                _deleteBucket(context, vm, bucket),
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
                    key: const Key('s3_add_bucket_btn'),
                    onPressed: ro
                        ? null
                        : () => S3BucketEditorSheet.show(context),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: Text(isZh ? '新建 S3 存储桶' : 'Create S3 Bucket'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('s3_global_config_btn'),
                    onPressed: (ro || cfg == null)
                        ? null
                        : () => S3GlobalConfigSheet.show(
                              context,
                              initial: cfg,
                            ),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(isZh ? 'S3 服务端口与全局配置' : 'S3 Service Settings'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 2. SigV4 Access Keys Card ──
        PoolDeckCollapsibleCard(
          key: const Key('s3_accesskeys_card'),
          headerKey: const Key('s3_accesskeys_card_header'),
          leadingIcon: Icons.vpn_key_outlined,
          accentColor: theme.colorScheme.primary,
          title: isZh ? 'S3 SigV4 访问密钥' : 'S3 SigV4 Access Keys',
          summaryText: isZh
              ? '共 ${keys.length} 组密钥 • 仅用于 S3 客户端签名（不可登录 TrueNAS 管理端）'
              : '${keys.length} access key(s) • S3 SigV4 only (cannot access TrueNAS API)',
          trailingBadge: SoftBadgePill(
            label: '${keys.length}',
            color: theme.colorScheme.primary,
          ),
          initiallyExpanded: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (keys.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh ? '尚未签发 S3 访问密钥。' : 'No S3 access keys issued yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final keyItem in keys)
                  Container(
                    key: Key('s3_key_row_${keyItem.id}'),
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
                                    keyItem.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SoftBadgePill(
                                    label: keyItem.status,
                                    color: keyItem.isUsable
                                        ? colors.healthy
                                        : colors.critical,
                                  ),
                                  if (keyItem.manageBuckets)
                                    SoftBadgePill(
                                      label: isZh ? '可管理桶' : 'Manage Buckets',
                                      color: colors.attention,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${keyItem.accessKey}  •  ${keyItem.username ?? "—"}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!ro)
                          IconButton(
                            key: Key('s3_key_delete_btn_${keyItem.id}'),
                            tooltip: isZh ? '吊销密钥' : 'Revoke key',
                            onPressed: () =>
                                _deleteAccessKey(context, vm, keyItem),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colors.critical,
                            ),
                          ),
                      ],
                    ),
                  ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  key: const Key('s3_create_key_btn'),
                  onPressed: ro
                      ? null
                      : () => S3AccessKeyCreateDialog.show(context),
                  icon: const Icon(Icons.key_rounded, size: 17),
                  label: Text(isZh ? '签发新 S3 密钥' : 'Issue S3 Access Key'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _deleteBucket(
    BuildContext context,
    SharingAndPoolViewModel vm,
    S3BucketDto bucket,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteS3Bucket(bucket: bucket, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteS3Bucket(bucket.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete S3 bucket failed');
        }
      },
      successMessage: isZh
          ? '已注销 S3 存储桶「${bucket.name}」（底层 ZFS 数据完好保留）'
          : 'Deregistered S3 bucket "${bucket.name}" (ZFS dataset intact)',
    );
  }

  Future<void> _deleteAccessKey(
    BuildContext context,
    SharingAndPoolViewModel vm,
    S3AccessKeyDto accessKey,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteS3AccessKey(accessKey: accessKey, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteS3AccessKey(accessKey.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete S3 key failed');
        }
      },
      successMessage: isZh
          ? '已吊销 S3 访问密钥「${accessKey.name}」'
          : 'Revoked S3 access key "${accessKey.name}"',
    );
  }
}

/// Sheet to create or update a TrueNAS 27.0+ native S3 bucket.
class S3BucketEditorSheet extends StatefulWidget {
  const S3BucketEditorSheet({super.key, this.existing});
  final S3BucketDto? existing;

  static Future<void> show(
    BuildContext context, {
    S3BucketDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => S3BucketEditorSheet(existing: existing),
    );
  }

  @override
  State<S3BucketEditorSheet> createState() => _S3BucketEditorSheetState();
}

class _S3BucketEditorSheetState extends State<S3BucketEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _datasetCtrl;
  late final TextEditingController _ownerCtrl;
  late String _layout;
  late bool _enabled;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _datasetCtrl = TextEditingController(text: widget.existing?.dataset ?? '');
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    final defaultOwner = widget.existing?.owner ??
        dash?.repository.activeSession?.currentUser.username ??
        'truenas_admin';
    _ownerCtrl = TextEditingController(text: defaultOwner);
    _layout = widget.existing?.layout ?? 'BUCKET';
    _enabled = widget.existing?.enabled ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _datasetCtrl.dispose();
    _ownerCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final name = _nameCtrl.text.trim();
    final owner = _ownerCtrl.text.trim();
    final dataset = _datasetCtrl.text.trim();
    if (!S3BucketDto.isValidBucketName(name)) {
      setState(
        () => _error = isZh
            ? '桶名须为 3–63 位小写字母、数字、点或连字符，不能含连续点或 IP 地址'
            : 'Bucket name must be 3–63 lowercase DNS characters (a-z, 0-9, ., -), no ".." or IP',
      );
      return;
    }
    if (owner.isEmpty) {
      setState(() => _error = isZh ? '请填写归属账号' : 'Owner username is required');
      return;
    }
    if (widget.existing == null && _layout == 'DATASET' && dataset.isEmpty) {
      setState(
        () => _error = isZh
            ? 'DATASET 只读叠加模式必须指定已有 ZFS 数据集名（如 tank/photos）'
            : 'DATASET layout requires an existing ZFS dataset name (e.g. tank/photos)',
      );
      return;
    }

    final isEdit = widget.existing != null;
    final payload = <String, dynamic>{
      'name': name,
      'enabled': _enabled,
      'owner': owner,
      if (!isEdit) 'layout': _layout,
      if (!isEdit && dataset.isNotEmpty) 'dataset': dataset,
    };

    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planSaveS3Bucket(
      existingId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveS3Bucket(
          existingId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save S3 bucket failed');
        }
      },
      successMessage:
          isZh ? '已保存 S3 存储桶「$name」' : 'Saved S3 bucket "$name"',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final isEdit = widget.existing != null;
    return PoolDeckSheetScaffold(
      key: const Key('s3_bucket_editor_sheet'),
      title: isEdit
          ? (isZh ? '编辑 S3 存储桶' : 'Edit S3 Bucket')
          : (isZh ? '新建 S3 存储桶' : 'Create S3 Bucket'),
      icon: Icons.cloud_queue_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('s3_bucket_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('s3_bucket_name_field'),
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: isZh ? '存储桶名称（小写 DNS 规范）' : 'Bucket Name (lowercase DNS)',
              hintText: 'my-backup-bucket',
            ),
          ),
          const SizedBox(height: 10),
          if (!isEdit) ...[
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const Key('s3_bucket_layout_dropdown'),
              initialValue: _layout,
              decoration: InputDecoration(
                labelText: isZh ? '存储布局模式' : 'Bucket Layout',
              ),
              items: [
                DropdownMenuItem(
                  value: 'BUCKET',
                  child: Text(
                    isZh ? 'BUCKET（标准读写原生 S3 桶）' : 'BUCKET (Standard Read/Write)',
                  ),
                ),
                DropdownMenuItem(
                  value: 'DATASET',
                  child: Text(
                    isZh
                        ? 'DATASET（将已有 SMB/NFS 数据集暴露为只读 S3）'
                        : 'DATASET (Read-Only Overlay on Existing Dataset)',
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _layout = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('s3_bucket_dataset_field'),
              controller: _datasetCtrl,
              decoration: InputDecoration(
                labelText: _layout == 'DATASET'
                    ? (isZh ? '已有 ZFS 数据集名（必填）' : 'Existing ZFS Dataset (Required)')
                    : (isZh
                        ? '目标 ZFS 数据集名（留空则自动建在托管根数据集下）'
                        : 'Target ZFS Dataset (blank = auto under managed root)'),
                hintText: _layout == 'DATASET' ? 'tank/photos' : 'tank/s3/my-bucket',
              ),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            key: const Key('s3_bucket_owner_field'),
            controller: _ownerCtrl,
            decoration: InputDecoration(
              labelText: isZh ? '归属账号（Owner）' : 'Bucket Owner Username',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(isZh ? '启用此存储桶' : 'Enabled'),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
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

/// Dialog to issue a new SigV4 S3 Access Key and reveal its one-time secret.
class S3AccessKeyCreateDialog extends StatefulWidget {
  const S3AccessKeyCreateDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const S3AccessKeyCreateDialog(),
    );
  }

  @override
  State<S3AccessKeyCreateDialog> createState() =>
      _S3AccessKeyCreateDialogState();
}

class _S3AccessKeyCreateDialogState extends State<S3AccessKeyCreateDialog> {
  final _nameCtrl = TextEditingController();
  late final TextEditingController _userCtrl;
  bool _manageBuckets = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    _userCtrl = TextEditingController(
      text: dash?.repository.activeSession?.currentUser.username ??
          'truenas_admin',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _userCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final name = _nameCtrl.text.trim();
    final username = _userCtrl.text.trim();
    if (name.isEmpty || username.isEmpty) {
      setState(
        () => _error = isZh ? '请填写密钥名称与所属账号' : 'Name and username are required',
      );
      return;
    }
    final payload = <String, dynamic>{
      'name': name,
      'username': username,
      'enabled': true,
      'manage_buckets': _manageBuckets,
    };
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planCreateS3AccessKey(payload: payload, isZh: isZh);
    S3CreatedAccessKeyDto? created;
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        created = await vm.createS3AccessKey(payload);
        if (created == null) {
          throw Exception(vm.lastActionError ?? 'Create S3 access key failed');
        }
      },
      successMessage: isZh ? '已签发 S3 密钥「$name」' : 'Issued S3 key "$name"',
    );
    if (!ok || !mounted || created == null) return;
    Navigator.of(context).pop();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _OneTimeS3SecretDialog(created: created!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return AlertDialog(
      key: const Key('s3_create_key_dialog'),
      title: Text(isZh ? '签发 S3 SigV4 访问密钥' : 'Issue S3 SigV4 Access Key'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('s3_key_name_field'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '密钥备注名' : 'Key Name',
                hintText: 'Restic-Backup',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('s3_key_user_field'),
              controller: _userCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '关联 TrueNAS 账号' : 'Bound Username',
              ),
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _manageBuckets,
                onChanged: (v) => setState(() => _manageBuckets = v ?? false),
                title: Text(
                  isZh ? '允许经 S3 协议创建/删除存储桶' : 'Allow managing buckets via S3',
                ),
              ),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('s3_key_create_submit_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并签发' : 'Preview & Issue'),
        ),
      ],
    );
  }
}

class _OneTimeS3SecretDialog extends StatelessWidget {
  const _OneTimeS3SecretDialog({required this.created});
  final S3CreatedAccessKeyDto created;

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    return AlertDialog(
      key: const Key('s3_accesskey_secret_reveal_dialog'),
      title: Text(
        isZh ? '请立即保存 S3 Secret（仅显示一次）' : 'Save Your S3 Secret (Shown Once)',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isZh
                  ? '关闭此窗口后，Secret 将不会再展示，也不会写入 PoolDeck 本地存储或日志。'
                  : 'Once closed, this Secret cannot be retrieved again and is never stored by PoolDeck.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Text('Access Key ID', style: theme.textTheme.labelMedium),
            SelectableText(
              created.key.accessKey,
              key: const Key('s3_revealed_access_key'),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            const SizedBox(height: 10),
            Text('Secret Access Key', style: theme.textTheme.labelMedium),
            SelectableText(
              created.secret,
              key: const Key('s3_revealed_secret_key'),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(
              ClipboardData(
                text:
                    'Access Key: ${created.key.accessKey}\nSecret: ${created.secret}',
              ),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: Text(isZh ? '复制密钥对' : 'Copy Pair'),
        ),
        FilledButton(
          key: const Key('s3_secret_reveal_done_btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '我已妥善保存' : 'I Have Saved It'),
        ),
      ],
    );
  }
}

/// Global S3 service configuration sheet (`s3.config` / `s3.update`).
class S3GlobalConfigSheet extends StatefulWidget {
  const S3GlobalConfigSheet({super.key, required this.initial});
  final S3GlobalConfigDto initial;

  static Future<void> show(
    BuildContext context, {
    required S3GlobalConfigDto initial,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => S3GlobalConfigSheet(initial: initial),
    );
  }

  @override
  State<S3GlobalConfigSheet> createState() => _S3GlobalConfigSheetState();
}

class _S3GlobalConfigSheetState extends State<S3GlobalConfigSheet> {
  late final TextEditingController _regionCtrl;
  late final TextEditingController _managedRootCtrl;
  late final TextEditingController _serversCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _regionCtrl = TextEditingController(text: widget.initial.region);
    _managedRootCtrl =
        TextEditingController(text: widget.initial.managedRootDataset);
    _serversCtrl = TextEditingController(text: widget.initial.servers.toString());
  }

  @override
  void dispose() {
    _regionCtrl.dispose();
    _managedRootCtrl.dispose();
    _serversCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final servers = int.tryParse(_serversCtrl.text.trim());
    if (servers == null || servers < 1 || servers > 12) {
      setState(
        () => _error = isZh
            ? '工作线程数（servers）须为 1–12 之间的整数'
            : 'Reactor threads (servers) must be between 1 and 12',
      );
      return;
    }
    final payload = <String, dynamic>{
      'region': _regionCtrl.text.trim(),
      'managed_root_dataset': _managedRootCtrl.text.trim(),
      'servers': servers,
    };
    final vm = context.read<SharingAndPoolViewModel>();
    final plan = vm.planUpdateS3Config(payload: payload, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.updateS3Config(payload);
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Update S3 config failed');
        }
      },
      successMessage: isZh ? '已保存 S3 全局服务配置' : 'Saved S3 service settings',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return PoolDeckSheetScaffold(
      key: const Key('s3_global_config_sheet'),
      title: isZh ? '原生 S3 服务全局配置' : 'Native S3 Service Settings',
      icon: Icons.tune_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('s3_config_save_btn'),
          onPressed: _save,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('s3_region_field'),
            controller: _regionCtrl,
            decoration: InputDecoration(
              labelText: isZh ? 'S3 区域名（Region）' : 'S3 Region',
              hintText: 'us-east-1',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('s3_managed_root_field'),
            controller: _managedRootCtrl,
            decoration: InputDecoration(
              labelText: isZh
                  ? '托管根数据集（如 tank/s3，供 CreateBucket 自动建桶）'
                  : 'Managed Root Dataset (e.g. tank/s3)',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('s3_servers_field'),
            controller: _serversCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: isZh ? 'io_uring 工作线程数（1–12）' : 'Reactor Threads (1–12)',
            ),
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
