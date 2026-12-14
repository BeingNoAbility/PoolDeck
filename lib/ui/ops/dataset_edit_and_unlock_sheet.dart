import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

/// Dataset Properties Editor & Encrypted Dataset Unlock / Lock Sheet (Phase 3.3).
///
/// Supports:
/// - Plain-language presets (General / Media / High-Compression Archive / Database)
/// - Quota (GB/TB or unlimited), Comments, Compression, Recordsize, atime, sync
/// - Passphrase & Hex-Key Unlock (`pool.dataset.unlock`, secret redacted in Dry-Run)
/// - Safe Lock (`pool.dataset.lock`) for unlocked encryption roots
class DatasetEditAndUnlockSheet extends StatefulWidget {
  const DatasetEditAndUnlockSheet({
    super.key,
    required this.dataset,
    this.initialFocusUnlock = false,
  });

  final DatasetDto dataset;
  final bool initialFocusUnlock;

  static Future<void> show(
    BuildContext context, {
    required DatasetDto dataset,
    bool initialFocusUnlock = false,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => DatasetEditAndUnlockSheet(
        dataset: dataset,
        initialFocusUnlock: initialFocusUnlock,
      ),
    );
  }

  @override
  State<DatasetEditAndUnlockSheet> createState() =>
      _DatasetEditAndUnlockSheetState();
}

class _DatasetEditAndUnlockSheetState extends State<DatasetEditAndUnlockSheet> {
  late final TextEditingController _commentsCtrl;
  late final TextEditingController _quotaGbCtrl;
  final _secretCtrl = TextEditingController();

  late bool _unlimitedQuota;
  late String _compression;
  late String _recordSize;
  late String _atime;
  late String _sync;
  bool _recursiveUnlock = true;
  bool _obscureSecret = true;
  late bool _usePassphrase;

  List<String> _compressionChoices = const ['LZ4', 'ZSTD', 'ZSTD-FAST', 'OFF', 'GZIP'];
  List<String> _recordSizeChoices = const ['16K', '32K', '64K', '128K', '256K', '512K', '1M'];

  @override
  void initState() {
    super.initState();
    final ds = widget.dataset;
    _commentsCtrl = TextEditingController(text: ds.comments);
    _unlimitedQuota = ds.quotaBytes <= 0;
    final gb = ds.quotaBytes > 0
        ? (ds.quotaBytes / (1024 * 1024 * 1024)).round()
        : 0;
    _quotaGbCtrl = TextEditingController(text: gb > 0 ? gb.toString() : '');
    _compression = ds.compression.isNotEmpty ? ds.compression.toUpperCase() : 'LZ4';
    _recordSize = ds.recordSize.isNotEmpty ? ds.recordSize.toUpperCase() : '128K';
    _atime = ds.atime.isNotEmpty ? ds.atime.toUpperCase() : 'OFF';
    _sync = ds.sync.isNotEmpty ? ds.sync.toUpperCase() : 'STANDARD';
    _usePassphrase = ds.keyFormat.isEmpty || ds.isPassphraseEncrypted;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final choices =
          await context.read<SystemOpsViewModel>().fetchDatasetChoices();
      if (!mounted) return;
      setState(() {
        if (choices.compressions.isNotEmpty) {
          _compressionChoices = choices.compressions;
          if (!_compressionChoices.contains(_compression)) {
            _compressionChoices = [_compression, ..._compressionChoices];
          }
        }
        if (choices.recordSizes.isNotEmpty) {
          _recordSizeChoices = choices.recordSizes;
          if (!_recordSizeChoices.contains(_recordSize)) {
            _recordSizeChoices = [_recordSize, ..._recordSizeChoices];
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _commentsCtrl.dispose();
    _quotaGbCtrl.dispose();
    _secretCtrl.dispose();
    super.dispose();
  }

  void _applyProfilePreset(String comp, String recSize) {
    setState(() {
      _compression = comp;
      _recordSize = recSize;
      if (!_compressionChoices.contains(comp)) {
        _compressionChoices = [comp, ..._compressionChoices];
      }
      if (!_recordSizeChoices.contains(recSize)) {
        _recordSizeChoices = [recSize, ..._recordSizeChoices];
      }
    });
  }

  Future<void> _saveProperties(
    BuildContext context,
    SystemOpsViewModel vm,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    int quotaBytes = 0;
    if (!_unlimitedQuota) {
      final gb = double.tryParse(_quotaGbCtrl.text.trim());
      if (gb == null || gb <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isZh ? '请输入大于 0 的容量上限（GB）。' : 'Please enter a quota greater than 0 GB.',
            ),
          ),
        );
        return;
      }
      quotaBytes = (gb * 1024 * 1024 * 1024).round();
    }

    final spec = DatasetUpdateSpec(
      datasetId: widget.dataset.id,
      comments: _commentsCtrl.text.trim(),
      quotaBytes: quotaBytes,
      compression: _compression,
      recordSize: _recordSize,
      atime: _atime,
      sync: _sync,
    );
    final plan = vm.planUpdateDataset(spec: spec, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateDataset(spec),
      successMessage: isZh
          ? '数据集「${widget.dataset.name}」属性已更新。'
          : 'Updated properties for "${widget.dataset.name}".',
    );
    if (ok && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _unlockDataset(
    BuildContext context,
    SystemOpsViewModel vm,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final secret = _secretCtrl.text;
    if (secret.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh
                ? '请输入加密口令或十六进制密钥。'
                : 'Please enter the encryption passphrase or hex key.',
          ),
        ),
      );
      return;
    }

    final plan = vm.planUnlockDataset(
      datasetId: widget.dataset.id,
      isPassphrase: _usePassphrase,
      recursive: _recursiveUnlock,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUnlockDataset(
        datasetId: widget.dataset.id,
        passphrase: _usePassphrase ? secret : null,
        hexKey: _usePassphrase ? null : secret.trim(),
        recursive: _recursiveUnlock,
      ),
      successMessage: isZh
          ? '加密数据集「${widget.dataset.name}」已成功解锁并挂载！'
          : 'Encrypted dataset "${widget.dataset.name}" unlocked & mounted!',
    );
    if (ok && context.mounted) {
      _secretCtrl.clear();
      Navigator.of(context).pop();
    }
  }

  Future<void> _lockDataset(
    BuildContext context,
    SystemOpsViewModel vm,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planLockDataset(
      datasetId: widget.dataset.id,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeLockDataset(datasetId: widget.dataset.id),
      successMessage: isZh
          ? '加密数据集「${widget.dataset.name}」已安全锁定卸载。'
          : 'Encrypted dataset "${widget.dataset.name}" locked.',
    );
    if (ok && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final ds = widget.dataset;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ds.locked ? Icons.lock_rounded : Icons.tune_rounded,
                color: ds.locked ? colors.attention : theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ds.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${isZh ? '已用' : 'Used'} ${PoolDeckFormatters.formatBytes(ds.usedBytes)} · '
                      '${isZh ? '可用' : 'Avail'} ${PoolDeckFormatters.formatBytes(ds.availableBytes)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),

          // 1. Encrypted Dataset Unlock / Lock Section
          if (ds.isEncrypted && ds.isEncryptionRoot) ...[
            Card(
              key: const Key('dataset_encryption_card'),
              color: ds.locked
                  ? colors.attention.withValues(alpha: 0.08)
                  : colors.healthy.withValues(alpha: 0.08),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          ds.locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                          size: 18,
                          color: ds.locked ? colors.attention : colors.healthy,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ds.locked
                                ? (isZh
                                    ? 'ZFS 加密数据集已锁定（重启后需手动解锁）'
                                    : 'Encrypted Dataset Locked (Unlock Required)')
                                : (isZh
                                    ? 'ZFS 加密数据集已解锁挂载'
                                    : 'Encrypted Dataset Unlocked'),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (ds.locked) ...[
                      SegmentedButton<bool>(
                        segments: [
                          ButtonSegment(
                            value: true,
                            label: Text(isZh ? '口令解锁' : 'Passphrase'),
                          ),
                          ButtonSegment(
                            value: false,
                            label: Text(isZh ? '64位密钥 (HEX)' : 'Hex Key'),
                          ),
                        ],
                        selected: {_usePassphrase},
                        onSelectionChanged: vm.isReadOnlySession
                            ? null
                            : (s) => setState(() => _usePassphrase = s.first),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('dataset_unlock_secret_input'),
                        controller: _secretCtrl,
                        enabled: !vm.isReadOnlySession,
                        obscureText: _obscureSecret,
                        decoration: InputDecoration(
                          labelText: _usePassphrase
                              ? (isZh ? '输入解锁口令 (Passphrase)' : 'Encryption Passphrase')
                              : (isZh ? '输入 64 位十六进制密钥' : '64-Char Hex Encryption Key'),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureSecret
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _obscureSecret = !_obscureSecret),
                          ),
                        ),
                      ),
                      Material(
                        type: MaterialType.transparency,
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: _recursiveUnlock,
                          onChanged: vm.isReadOnlySession
                              ? null
                              : (v) => setState(() => _recursiveUnlock = v ?? true),
                          title: Text(
                            isZh ? '同时递归解锁子数据集' : 'Also unlock child datasets recursively',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      FilledButton.icon(
                        key: const Key('dataset_unlock_submit_btn'),
                        onPressed: (vm.isReadOnlySession || vm.isBusy)
                            ? null
                            : () => _unlockDataset(context, vm),
                        icon: const Icon(Icons.lock_open_rounded, size: 18),
                        label: Text(isZh ? '预览并解锁挂载' : 'Preview & Unlock'),
                      ),
                    ] else ...[
                      Text(
                        isZh
                            ? '当前密钥已加载在 TrueNAS 内存中，共享与应用可正常访问。'
                            : 'Encryption key is loaded in TrueNAS RAM; shares and apps can access files.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('dataset_lock_submit_btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.critical,
                        ),
                        onPressed: (vm.isReadOnlySession || vm.isBusy)
                            ? null
                            : () => _lockDataset(context, vm),
                        icon: const Icon(Icons.lock_outline_rounded, size: 18),
                        label: Text(isZh ? '安全锁定卸载' : 'Lock & Unmount'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 2. Dataset Properties Form (Quota, Presets, Compression, Recordsize, Comments)
          if (!ds.locked) ...[
            Text(
              isZh ? '容量配额与性能调优' : 'Quota & Performance Tuning',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('dataset_comments_input'),
              controller: _commentsCtrl,
              enabled: !vm.isReadOnlySession,
              decoration: InputDecoration(
                labelText: isZh ? '备注说明 (Comments)' : 'Description / Comments',
              ),
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                key: const Key('dataset_unlimited_quota_switch'),
                contentPadding: EdgeInsets.zero,
                title: Text(isZh ? '不限制容量上限（共享整池剩余空间）' : 'Unlimited Quota (Share Pool Free Space)'),
                value: _unlimitedQuota,
                onChanged: vm.isReadOnlySession
                    ? null
                    : (v) => setState(() => _unlimitedQuota = v),
              ),
            ),
            if (!_unlimitedQuota) ...[
              TextField(
                key: const Key('dataset_quota_gb_input'),
                controller: _quotaGbCtrl,
                enabled: !vm.isReadOnlySession,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: isZh ? '容量上限 (GB)' : 'Dataset Quota (GB)',
                  hintText: '500',
                  suffixText: 'GB',
                ),
              ),
              const SizedBox(height: 10),
            ],
            Text(
              isZh ? '场景一键调优预设（自动设置压缩与块大小）' : 'Scenario Presets (Compression & Recordsize)',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  key: const Key('dataset_preset_general'),
                  label: Text(isZh ? '通用文件 (LZ4 · 128K)' : 'General (LZ4 • 128K)'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _applyProfilePreset('LZ4', '128K'),
                ),
                ActionChip(
                  key: const Key('dataset_preset_media'),
                  label: Text(isZh ? '影音大文件 (LZ4 · 1M)' : 'Media (LZ4 • 1M)'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _applyProfilePreset('LZ4', '1M'),
                ),
                ActionChip(
                  key: const Key('dataset_preset_archive'),
                  label: Text(isZh ? '高压缩冷备 (ZSTD · 128K)' : 'Archive (ZSTD • 128K)'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _applyProfilePreset('ZSTD', '128K'),
                ),
                ActionChip(
                  key: const Key('dataset_preset_db'),
                  label: Text(isZh ? '数据库随机读写 (LZ4 · 16K)' : 'Database (LZ4 • 16K)'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _applyProfilePreset('LZ4', '16K'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: const Key('dataset_compression_dropdown'),
                    initialValue: _compressionChoices.contains(_compression)
                        ? _compression
                        : _compressionChoices.first,
                    decoration: InputDecoration(
                      labelText: isZh ? '压缩算法' : 'Compression',
                    ),
                    items: [
                      for (final c in _compressionChoices)
                        DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: vm.isReadOnlySession
                        ? null
                        : (v) {
                            if (v != null) setState(() => _compression = v);
                          },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: const Key('dataset_recordsize_dropdown'),
                    initialValue: _recordSizeChoices.contains(_recordSize)
                        ? _recordSize
                        : _recordSizeChoices.first,
                    decoration: InputDecoration(
                      labelText: isZh ? '记录块大小 (Recordsize)' : 'Recordsize',
                    ),
                    items: [
                      for (final r in _recordSizeChoices)
                        DropdownMenuItem(value: r, child: Text(r)),
                    ],
                    onChanged: vm.isReadOnlySession
                        ? null
                        : (v) {
                            if (v != null) setState(() => _recordSize = v);
                          },
                  ),
                ),
              ],
            ),
            if (prefs.isProMode) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: const {'ON', 'OFF', 'INHERIT'}.contains(_atime)
                          ? _atime
                          : 'OFF',
                      decoration: const InputDecoration(labelText: 'atime'),
                      items: const [
                        DropdownMenuItem(value: 'OFF', child: Text('OFF')),
                        DropdownMenuItem(value: 'ON', child: Text('ON')),
                        DropdownMenuItem(value: 'INHERIT', child: Text('INHERIT')),
                      ],
                      onChanged: vm.isReadOnlySession
                          ? null
                          : (v) {
                              if (v != null) setState(() => _atime = v);
                            },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: const {'STANDARD', 'ALWAYS', 'DISABLED'}.contains(_sync)
                          ? _sync
                          : 'STANDARD',
                      decoration: const InputDecoration(labelText: 'sync'),
                      items: const [
                        DropdownMenuItem(value: 'STANDARD', child: Text('STANDARD')),
                        DropdownMenuItem(value: 'ALWAYS', child: Text('ALWAYS')),
                        DropdownMenuItem(value: 'DISABLED', child: Text('DISABLED')),
                      ],
                      onChanged: vm.isReadOnlySession
                          ? null
                          : (v) {
                              if (v != null) setState(() => _sync = v);
                            },
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('dataset_edit_save_btn'),
                onPressed: (vm.isReadOnlySession || vm.isBusy)
                    ? null
                    : () => _saveProperties(context, vm),
                icon: const Icon(Icons.save_rounded, size: 18),
                label: Text(isZh ? '预览并保存数据集属性' : 'Preview & Save Dataset'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
