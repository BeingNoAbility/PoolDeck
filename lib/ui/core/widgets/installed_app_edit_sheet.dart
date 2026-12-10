import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Online configuration viewer & Custom Compose YAML editor powered by official
/// TrueNAS 25.04+/25.10 `app.config` (read-only) and `app.update` (Job API).
///
/// - Custom Compose apps: edits live `custom_compose_config_string` with
///   built-in `ComposeAdapterAndLinter` Red/Yellow security inspection,
///   `DatasetWritePolicy` awareness, Dry-Run preview, and live job progress.
/// - Official Catalog apps: inspects live `app.config` values grouped cleanly
///   in collapsible cards with one-click copy and direct deep-link to TrueNAS's
///   native form editor (`/apps/installed/<app>/edit`).
class InstalledAppEditSheet extends StatefulWidget {
  const InstalledAppEditSheet({
    super.key,
    required this.app,
  });

  final InstalledAppDto app;

  static Future<bool?> show(
    BuildContext context, {
    required InstalledAppDto app,
  }) {
    return showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 680,
      builder: (_) => InstalledAppEditSheet(app: app),
    );
  }

  @override
  State<InstalledAppEditSheet> createState() => _InstalledAppEditSheetState();
}

class _InstalledAppEditSheetState extends State<InstalledAppEditSheet> {
  final _yamlCtrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _ackHighRisk = false;
  String? _loadError;
  String? _saveError;
  Map<String, dynamic> _rawConfig = const {};
  ComposeAnalysisResult? _analysis;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _yamlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final vm = context.read<DashboardViewModel>();
      final cfg = await vm.fetchAppConfig(widget.app.name);
      if (!mounted) return;
      _rawConfig = cfg;
      if (widget.app.customApp) {
        final rawYaml = cfg['custom_compose_config_string']?.toString();
        if (rawYaml != null && rawYaml.trim().isNotEmpty) {
          _yamlCtrl.text = rawYaml;
        } else if (cfg['custom_compose_config'] is Map) {
          _yamlCtrl.text = ComposeAdapterAndLinter.renderYamlMap(
            Map<String, dynamic>.from(cfg['custom_compose_config'] as Map),
          );
        } else if (cfg.isNotEmpty) {
          _yamlCtrl.text = ComposeAdapterAndLinter.renderYamlMap(cfg);
        }
        _runLinter();
      }
      setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = e.toString();
        });
      }
    }
  }

  void _runLinter() {
    final vm = context.read<DashboardViewModel>();
    final usedPorts = Set<int>.from(vm.snapshot?.usedAppPorts ?? const {})
      ..removeAll(widget.app.usedPorts);
    final result = vm.composeAdapter.analyze(
      _yamlCtrl.text,
      usedPorts: usedPorts,
      appNameHint: widget.app.name,
    );
    setState(() {
      _analysis = result;
      if (!result.hasHighRisk) _ackHighRisk = false;
    });
  }

  Future<void> _saveCustomCompose() async {
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    _runLinter();
    final analysis = _analysis;
    if (analysis == null || !analysis.isValidYaml) {
      setState(() {
        _saveError = analysis?.parseError ??
            (isZh
                ? 'YAML 格式无效，请检查缩进以及 services / include 节点。'
                : 'Invalid Compose YAML.');
      });
      return;
    }
    if (analysis.hasHighRisk && !_ackHighRisk) {
      setState(() {
        _saveError = isZh
            ? '检测到高危配置项，请先勾选下方安全确认框。'
            : 'High-risk findings detected — acknowledge the safety box below first.';
      });
      return;
    }

    // Warn if user manually binds a Read-Only Protected dataset without touching ACLs
    final datasets = vm.snapshot?.datasets ?? const [];
    final protectedBinds = <String>[];
    for (final v in analysis.volumeCandidates) {
      if (v.isAlreadyMntPath) {
        final pol = DatasetWritePolicy.evaluateMountPath(
          path: v.resolvedSource,
          datasets: datasets,
        );
        if (pol.isProtected) {
          protectedBinds.add(v.resolvedSource);
        }
      }
    }

    final basePlan = vm.composeAdapter.buildUpdateCustomComposePlan(
      appName: widget.app.name,
      composeYaml: _yamlCtrl.text,
      risks: analysis.risks,
    );
    final plan = protectedBinds.isEmpty
        ? basePlan
        : ExecutionPlan(
            title: basePlan.title,
            summary: basePlan.summary,
            steps: basePlan.steps,
            warnings: [
              ...basePlan.warnings,
              if (isZh)
                '提示：检测到挂载受只读保护数据集（${protectedBinds.join('、')}），本次更新不会自动修改其原生 ACL。'
              else
                'Note: Mounting Read-Only Protected dataset(s) (${protectedBinds.join(', ')}) — native ACLs will NOT be modified.',
            ],
          );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _saveError = null;
    });
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: PoolDeckZhLocalizer.localizePlan(plan, isZh: isZh).title,
        progressStream: vm.updateAppConfig(
          appName: widget.app.name,
          payload: {'custom_compose_config_string': _yamlCtrl.text},
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok == true) {
      await vm.refresh();
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  /// Redacts likely secret fields before displaying or copying catalog config JSON.
  dynamic _redactSensitive(dynamic node, [String? key]) {
    const secretHints = ['password', 'secret', 'token', 'key', 'passphrase'];
    if (key != null) {
      final lower = key.toLowerCase();
      if (secretHints.any(lower.contains)) {
        return '••••••••';
      }
    }
    if (node is Map) {
      return node.map((k, v) => MapEntry(k.toString(), _redactSensitive(v, k.toString())));
    }
    if (node is List) {
      return node.map((e) => _redactSensitive(e)).toList(growable: false);
    }
    return node;
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<DashboardViewModel>();
    final readOnly = vm.isReadOnlySession;
    final isCustom = widget.app.customApp;

    final canSaveCustom = isCustom &&
        !_loading &&
        !_saving &&
        !readOnly &&
        _loadError == null &&
        (_analysis?.isValidYaml ?? true) &&
        (!(_analysis?.hasHighRisk ?? false) || _ackHighRisk);

    return PoolDeckSheetScaffold(
      title: isCustom
          ? (isZh
              ? '编辑 Compose 配置：${widget.app.name}'
              : 'Edit Compose: ${widget.app.name}')
          : (isZh
              ? '应用运行配置：${widget.app.name}'
              : 'App Configuration: ${widget.app.name}'),
      subtitle: isCustom
          ? (isZh
              ? '读取自官方 app.config · 保存前自动执行安全体检与操作确认（零修改系统）'
              : 'Loaded via official app.config · Linted & previewed before app.update')
          : (isZh
              ? '官方目录应用实时配置透视（敏感密码已自动脱敏）'
              : 'Live official catalog configuration snapshot (secrets masked)'),
      icon: isCustom ? Icons.code_rounded : Icons.tune_rounded,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(isZh ? '关闭' : 'Close'),
        ),
        if (!isCustom)
          FilledButton.tonalIcon(
            key: const Key('app_edit_open_native_btn'),
            onPressed: () {
              final base = vm.snapshot?.endpoint.nativeWebUiUri;
              if (base != null) {
                vm.openNativeWebUi(
                  base.resolve('/ui/apps/installed/${widget.app.name}/edit'),
                );
              }
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(
              isZh ? '在 TrueNAS 编辑完整表单' : 'Edit Full Form in TrueNAS',
            ),
          )
        else
          FilledButton.icon(
            key: const Key('app_edit_save_compose_btn'),
            onPressed: canSaveCustom ? _saveCustomCompose : null,
            icon: const Icon(Icons.save_outlined, size: 17),
            label: Text(
              readOnly
                  ? (isZh ? '只读模式（仅查看）' : 'Read-Only (View)')
                  : (isZh ? '预览并应用更新' : 'Preview & Update'),
            ),
          ),
      ],
      body: Column(
        key: const Key('installed_app_edit_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(isZh ? '正在读取当前配置…' : 'Loading live configuration…'),
                ],
              ),
            )
          else if (_loadError != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.criticalContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _loadError!,
                style: TextStyle(color: colors.critical, fontSize: 13),
              ),
            )
          else if (isCustom) ...[
            if (readOnly) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.protectedContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isZh
                      ? '当前处于只读巡检模式：你可以自由查阅或复制当前 Compose YAML，解锁完整管理后即可在线保存更新。'
                      : 'Read-Only Inspection Mode: you can inspect or copy the live Compose YAML; unlock Full Management to apply changes.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.protected,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'docker-compose.yml',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    TextButton.icon(
                      key: const Key('app_edit_lint_btn'),
                      onPressed: _runLinter,
                      icon: const Icon(Icons.fact_check_outlined, size: 15),
                      label: Text(isZh ? '重新体检' : 'Re-Lint'),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _yamlCtrl.text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isZh ? '已复制 Compose YAML' : 'Copied Compose YAML',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: Text(isZh ? '复制' : 'Copy'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              key: const Key('app_edit_yaml_input'),
              controller: _yamlCtrl,
              readOnly: readOnly,
              maxLines: 14,
              minLines: 8,
              onChanged: (_) => _runLinter(),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontFamilyFallback: ['Roboto', 'DejaVu Sans Mono', 'sans-serif'],
                fontSize: 12.5,
                height: 1.38,
              ),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            if (_analysis != null && !_analysis!.isValidYaml) ...[
              const SizedBox(height: 8),
              Text(
                _analysis!.parseError ??
                    (isZh ? 'YAML 语法有误' : 'Invalid Compose YAML'),
                style: TextStyle(color: colors.critical, fontSize: 12.5),
              ),
            ],
            if (_analysis != null && _analysis!.isValidYaml && _analysis!.usesInclude) ...[
              const SizedBox(height: 8),
              Container(
                key: const Key('app_edit_include_notice'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isZh
                      ? '已识别 Docker Compose include 语法（引用 ${_analysis!.includedPaths.length} 个外部文件）：PoolDeck 将原样保留 include 配置；外部文件内定义的服务需在对应宿主机文件中检查。'
                      : 'Detected Docker Compose include (${_analysis!.includedPaths.length} external file(s)): PoolDeck preserves include directives verbatim; services inside external files are not linted inline.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (_analysis != null && _analysis!.risks.isNotEmpty) ...[
              const SizedBox(height: 10),
              Material(
                key: const Key('app_edit_risk_box'),
                color: (_analysis!.hasHighRisk
                        ? colors.criticalContainer
                        : colors.attentionContainer)
                    .withValues(alpha: 0.45),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: (_analysis!.hasHighRisk
                            ? colors.critical
                            : colors.attention)
                        .withValues(alpha: 0.45),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _analysis!.hasHighRisk
                            ? (isZh
                                ? '安全体检发现 ${_analysis!.risks.length} 项风险（含高危项）'
                                : 'Security Linter: ${_analysis!.risks.length} finding(s) incl. High Risk')
                            : (isZh
                                ? '安全体检提示 (${_analysis!.risks.length} 项建议关注)'
                                : 'Security Linter Advisories (${_analysis!.risks.length})'),
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: _analysis!.hasHighRisk
                              ? colors.critical
                              : colors.attention,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final r in _analysis!.risks)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• ${r.localizedTitle(isZh: isZh)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      if (_analysis!.hasHighRisk && !readOnly) ...[
                        const SizedBox(height: 4),
                        CheckboxListTile(
                          key: const Key('app_edit_high_risk_checkbox'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _ackHighRisk,
                          onChanged: (v) =>
                              setState(() => _ackHighRisk = v ?? false),
                          title: Text(
                            isZh
                                ? '我已知晓上述高危容器权限风险并确认应用更新'
                                : 'I understand the high-risk findings above and confirm updating',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            if (_saveError != null) ...[
              const SizedBox(height: 8),
              Text(
                _saveError!,
                style: TextStyle(color: colors.critical, fontSize: 12.5),
              ),
            ],
          ] else ...[
            // Official Catalog app live config read-only inspector
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                isZh
                    ? '官方目录应用采用 TrueNAS 复杂动态表单结构。下方已实时拉取当前运行配置（密码/密钥自动掩码）；如需调整端口或附加存储，可点击下方按钮直达 TrueNAS 官方编辑页，或在应用卡片点「转 Compose」后在此直接编辑 YAML。'
                    : 'Official catalog apps use TrueNAS dynamic form schemas. Live settings are shown below with secrets masked. Use the button below to edit the full native form, or convert to Custom Compose for inline YAML editing.',
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12),
            if (_rawConfig.isEmpty)
              Text(
                isZh ? '未返回可展示的配置项。' : 'No configuration entries returned.',
                style: theme.textTheme.bodySmall,
              )
            else ...[
              for (final entry in _rawConfig.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PoolDeckCollapsibleCard(
                    headerKey: Key('app_cfg_section_${entry.key}'),
                    embedded: true,
                    title: entry.key,
                    summaryText: entry.value is Map
                        ? (isZh
                            ? '${(entry.value as Map).length} 项子参数'
                            : '${(entry.value as Map).length} nested keys')
                        : (entry.value is List
                            ? (isZh
                                ? '${(entry.value as List).length} 条记录'
                                : '${(entry.value as List).length} items')
                            : _redactSensitive(entry.value, entry.key)
                                .toString()),
                    leadingIcon: Icons.tune_rounded,
                    initiallyExpanded: entry.key == 'network' ||
                        entry.key == 'storage' ||
                        entry.key == 'TZ',
                    child: SelectableText(
                      const JsonEncoder.withIndent('  ')
                          .convert(_redactSensitive(entry.value, entry.key)),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontFamilyFallback: [
                          'Roboto',
                          'DejaVu Sans Mono',
                          'sans-serif',
                        ],
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ],
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () {
                    final pretty = const JsonEncoder.withIndent('  ')
                        .convert(_redactSensitive(_rawConfig));
                    Clipboard.setData(ClipboardData(text: pretty));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isZh ? '已复制脱敏配置 JSON' : 'Copied masked config JSON',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: Text(isZh ? '复制完整脱敏 JSON' : 'Copy Masked JSON'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
