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
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Dataset Properties Editor & Encrypted Dataset Unlock / Lock Sheet.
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
              AppLocalizations.of(context).opsPleaseEnterAQuotaGreater,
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
      successMessage: AppLocalizations.of(context).opsUpdatedPropertiesFor((widget.dataset.name).toString()),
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
            AppLocalizations.of(context).opsPleaseEnterTheEncryptionPassphrase,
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
      successMessage: AppLocalizations.of(context).opsEncryptedDatasetUnlockedMounted((widget.dataset.name).toString()),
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
      successMessage: AppLocalizations.of(context).opsEncryptedDatasetLocked((widget.dataset.name).toString()),
    );
    if (ok && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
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
                      '${AppLocalizations.of(context).opsUsed} ${PoolDeckFormatters.formatBytes(ds.usedBytes)} · '
                      '${AppLocalizations.of(context).opsAvail} ${PoolDeckFormatters.formatBytes(ds.availableBytes)}',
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
                                ? (AppLocalizations.of(context).opsEncryptedDatasetLockedUnlockRequired)
                                : (AppLocalizations.of(context).opsEncryptedDatasetUnlocked),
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
                            label: Text(AppLocalizations.of(context).opsPassphrase),
                          ),
                          ButtonSegment(
                            value: false,
                            label: Text(AppLocalizations.of(context).opsHexKey),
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
                              ? (AppLocalizations.of(context).opsEncryptionPassphrase)
                              : (AppLocalizations.of(context).ops64CharHexEncryptionKey),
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
                            AppLocalizations.of(context).opsAlsoUnlockChildDatasetsRecursively,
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
                        label: Text(AppLocalizations.of(context).opsPreviewUnlock),
                      ),
                    ] else ...[
                      Text(
                        AppLocalizations.of(context).opsEncryptionKeyIsLoadedIn,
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
                        label: Text(AppLocalizations.of(context).opsLockUnmount),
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
              AppLocalizations.of(context).opsQuotaPerformanceTuning,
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
                labelText: AppLocalizations.of(context).opsDescriptionComments,
              ),
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                key: const Key('dataset_unlimited_quota_switch'),
                contentPadding: EdgeInsets.zero,
                title: Text(AppLocalizations.of(context).opsUnlimitedQuotaSharePoolFree),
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
                  labelText: AppLocalizations.of(context).opsDatasetQuotaGb,
                  hintText: '500',
                  suffixText: 'GB',
                ),
              ),
              const SizedBox(height: 10),
            ],
            Text(
              AppLocalizations.of(context).opsScenarioPresetsCompressionRecordsize,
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
                  label: Text(AppLocalizations.of(context).opsGeneralLz4128k),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _applyProfilePreset('LZ4', '128K'),
                ),
                ActionChip(
                  key: const Key('dataset_preset_media'),
                  label: Text(AppLocalizations.of(context).opsMediaLz41m),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _applyProfilePreset('LZ4', '1M'),
                ),
                ActionChip(
                  key: const Key('dataset_preset_archive'),
                  label: Text(AppLocalizations.of(context).opsArchiveZstd128k),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _applyProfilePreset('ZSTD', '128K'),
                ),
                ActionChip(
                  key: const Key('dataset_preset_db'),
                  label: Text(AppLocalizations.of(context).opsDatabaseLz416k),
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
                      labelText: AppLocalizations.of(context).opsCompression,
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
                      labelText: AppLocalizations.of(context).opsRecordsize,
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
                label: Text(AppLocalizations.of(context).opsPreviewSaveDataset),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
