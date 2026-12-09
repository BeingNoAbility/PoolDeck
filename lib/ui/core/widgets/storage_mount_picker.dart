import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';

/// Unified Storage Mount Picker shared by Official Catalog, Curated Apps, and
/// Custom Docker Compose wizards.
///
/// Enforces [DatasetWritePolicy] at the UI layer:
/// - Writable PoolDeck / standard spaces are selectable and automatically
///   receive merge-preserving `apps (UID 568)` ACL access.
/// - Read-Only Protected spaces (`guardrail.isReadOnly == true`, e.g. explicit
///   `DENY` ACEs or external service UIDs) are visibly badged with a purple
///   lock and **disabled** for read-write auto-ACL selection.
/// - Supports optional custom `/mnt/<pool>/...` host paths (for non-SMB
///   datasets) with live [DatasetWritePolicy] validation.
class PoolDeckStorageMountPicker extends StatefulWidget {
  const PoolDeckStorageMountPicker({
    super.key,
    required this.label,
    required this.datasets,
    required this.value,
    required this.onChanged,
    this.dropdownKey,
    this.helperText,
    this.emptyOptionLabel,
    this.allowCustomMntPath = true,
    this.readOnlyMount = false,
  });

  final String label;
  final List<DatasetSpaceSummary> datasets;
  final String value;
  final ValueChanged<String> onChanged;
  final Key? dropdownKey;
  final String? helperText;
  final String? emptyOptionLabel;
  final bool allowCustomMntPath;
  final bool readOnlyMount;

  @override
  State<PoolDeckStorageMountPicker> createState() =>
      _PoolDeckStorageMountPickerState();
}

class _PoolDeckStorageMountPickerState
    extends State<PoolDeckStorageMountPicker> {
  static const String _kCustomSentinel = '__pooldeck_custom_mnt__';

  bool _customMode = false;
  late final TextEditingController _customCtrl;

  @override
  void initState() {
    super.initState();
    _customCtrl = TextEditingController();
    _syncFromValue(widget.value);
  }

  @override
  void didUpdateWidget(covariant PoolDeckStorageMountPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_customMode) {
      _syncFromValue(widget.value);
    }
  }

  void _syncFromValue(String val) {
    final norm = DatasetWritePolicy.normalizeMountPath(val);
    if (norm.isEmpty) {
      _customMode = false;
      return;
    }
    final writable = DatasetWritePolicy.writableSpaces(widget.datasets);
    final matchesKnown = writable.any(
      (s) => DatasetWritePolicy.normalizeMountPath(s.dataset.mountpoint) == norm,
    );
    if (!matchesKnown && widget.allowCustomMntPath) {
      _customMode = true;
      if (_customCtrl.text != norm) {
        _customCtrl.text = norm;
      }
    } else {
      _customMode = false;
    }
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final colors = context.semanticColors;
    final writable = DatasetWritePolicy.writableSpaces(widget.datasets);
    final protected = DatasetWritePolicy.protectedSpaces(widget.datasets);

    final normVal = DatasetWritePolicy.normalizeMountPath(widget.value);
    final matchesWritable = writable.any(
      (s) =>
          DatasetWritePolicy.normalizeMountPath(s.dataset.mountpoint) == normVal,
    );

    String dropdownValue;
    if (_customMode && widget.allowCustomMntPath) {
      dropdownValue = _kCustomSentinel;
    } else if (normVal.isEmpty && widget.emptyOptionLabel != null) {
      dropdownValue = '';
    } else if (matchesWritable) {
      dropdownValue = normVal;
    } else if (widget.emptyOptionLabel != null) {
      dropdownValue = '';
    } else if (writable.isNotEmpty) {
      dropdownValue =
          DatasetWritePolicy.normalizeMountPath(writable.first.dataset.mountpoint);
    } else if (widget.allowCustomMntPath) {
      dropdownValue = _kCustomSentinel;
    } else {
      dropdownValue = '';
    }

    final customEval = _customMode && _customCtrl.text.trim().isNotEmpty
        ? DatasetWritePolicy.evaluateMountPath(
            path: _customCtrl.text.trim(),
            datasets: widget.datasets,
          )
        : null;
    final customError = (customEval != null && !customEval.isValidMntPath)
        ? (isZh
            ? '路径必须以 /mnt/<存储池>/ 开头且不得包含 ".."'
            : 'Path must start with /mnt/<pool>/ and cannot contain ".."')
        : (customEval != null && customEval.isProtected && !widget.readOnlyMount)
            ? (isZh
                ? '该路径属于「只读安全保护」数据集（含复杂原生 ACL），已禁止自动改权；请改选可写空间或勾选只读挂载。'
                : 'This path belongs to a Read-Only Protected dataset (complex ACL). Auto-ACL mutation is blocked; pick a writable space or enable read-only mount.')
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: widget.dropdownKey,
          initialValue: dropdownValue,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: widget.label,
            helperText: widget.helperText,
            helperMaxLines: 2,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          items: [
            if (widget.emptyOptionLabel != null)
              DropdownMenuItem<String>(
                value: '',
                child: Text(
                  widget.emptyOptionLabel!,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            for (final s in writable)
              DropdownMenuItem<String>(
                value: DatasetWritePolicy.normalizeMountPath(
                  s.dataset.mountpoint,
                ),
                child: Text(
                  '${s.smbShare?.name ?? s.dataset.name} (${s.dataset.mountpoint})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            for (final p in protected)
              DropdownMenuItem<String>(
                value: '__protected_${p.dataset.id}',
                enabled: false,
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 14,
                      color: colors.protected,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        isZh
                            ? '${p.smbShare?.name ?? p.dataset.name}（只读安全保护 · 禁止自动改权）'
                            : '${p.smbShare?.name ?? p.dataset.name} (Protected · Auto-ACL disabled)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.protected.withValues(alpha: 0.78),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (widget.allowCustomMntPath)
              DropdownMenuItem<String>(
                value: _kCustomSentinel,
                child: Row(
                  children: [
                    const Icon(Icons.folder_outlined, size: 15),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        isZh
                            ? '手动输入 /mnt/ 非共享数据集路径…'
                            : 'Custom /mnt/ dataset path…',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (selected) {
            if (selected == null || selected.startsWith('__protected_')) {
              return;
            }
            if (selected == _kCustomSentinel) {
              setState(() => _customMode = true);
              widget.onChanged(_customCtrl.text.trim());
            } else {
              setState(() => _customMode = false);
              widget.onChanged(selected);
            }
          },
        ),
        if (_customMode && widget.allowCustomMntPath) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _customCtrl,
            decoration: InputDecoration(
              labelText: isZh ? '宿主机绝对路径' : 'Host absolute path',
              hintText: '/mnt/tank/media',
              isDense: true,
              border: const OutlineInputBorder(),
              errorText: customError,
              errorMaxLines: 2,
              helperText: (customEval != null &&
                      customEval.isProtected &&
                      widget.readOnlyMount)
                  ? (isZh
                      ? '只读挂载模式：将原样挂载该受保护路径，绝不触发任何 ACL 修改。'
                      : 'Read-only mount: attaches protected path without touching native ACLs.')
                  : null,
              helperMaxLines: 2,
            ),
            onChanged: (v) {
              setState(() {});
              widget.onChanged(v.trim());
            },
          ),
        ],
      ],
    );
  }
}
