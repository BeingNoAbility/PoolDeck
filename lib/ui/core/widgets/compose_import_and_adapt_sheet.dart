import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/storage_mount_picker.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Standard Docker Compose & `x-casaos` import wizard running the universal
/// 4-rule TrueNAS Compose Adapter + Red/Yellow Security Linter.
class ComposeImportAndAdaptSheet extends StatefulWidget {
  const ComposeImportAndAdaptSheet({
    super.key,
    this.initialYaml = '',
    this.initialAppName,
    this.initialTitle,
  });

  final String initialYaml;
  final String? initialAppName;
  final String? initialTitle;

  static Future<bool?> show(
    BuildContext context, {
    String initialYaml = '',
    String? initialAppName,
    String? initialTitle,
  }) {
    return showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 680,
      builder: (_) => ComposeImportAndAdaptSheet(
        initialYaml: initialYaml,
        initialAppName: initialAppName,
        initialTitle: initialTitle,
      ),
    );
  }

  @override
  State<ComposeImportAndAdaptSheet> createState() =>
      _ComposeImportAndAdaptSheetState();
}

class _ComposeImportAndAdaptSheetState
    extends State<ComposeImportAndAdaptSheet> {
  final _yamlCtrl = TextEditingController();
  final _appNameCtrl = TextEditingController();
  final _finalYamlCtrl = TextEditingController();
  final Map<String, TextEditingController> _portCtrls = {};
  final Map<String, ComposeVolumeStrategy> _volStrategies = {};
  final Map<String, String> _volSpacePaths = {};

  ComposeAnalysisResult? _analysis;
  bool _convertTo568 = true;
  bool _highRiskAcknowledged = false;
  bool _showEditableFinalYaml = false;
  bool _userEditedFinalYaml = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _yamlCtrl.text = widget.initialYaml;
    if (widget.initialAppName != null && widget.initialAppName!.isNotEmpty) {
      _appNameCtrl.text =
          ComposeAdapterAndLinter.sanitizeAppName(widget.initialAppName!);
    }
    if (widget.initialYaml.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runAnalysis(resetChoices: true);
      });
    }
  }

  @override
  void dispose() {
    _yamlCtrl.dispose();
    _appNameCtrl.dispose();
    _finalYamlCtrl.dispose();
    for (final c in _portCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _runAnalysis({bool resetChoices = false}) {
    final vm = context.read<DashboardViewModel>();
    final usedPorts = vm.snapshot?.usedAppPorts ?? const <int>{};
    final res = vm.composeAdapter.analyze(
      _yamlCtrl.text,
      usedPorts: usedPorts,
      appNameHint:
          _appNameCtrl.text.trim().isNotEmpty ? _appNameCtrl.text.trim() : null,
    );

    if (resetChoices) {
      for (final c in _portCtrls.values) {
        c.dispose();
      }
      _portCtrls.clear();
      _volStrategies.clear();
      _volSpacePaths.clear();
      _highRiskAcknowledged = false;
      _userEditedFinalYaml = false;
    }

    if (res.isValidYaml) {
      if (_appNameCtrl.text.trim().isEmpty) {
        _appNameCtrl.text = res.suggestedAppName;
      }
      final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
      final defaultSpacePath =
          DatasetWritePolicy.defaultWritableSpace(datasets)?.dataset.mountpoint ??
              '';

      for (final v in res.volumeCandidates) {
        if (!_volStrategies.containsKey(v.id)) {
          final rec = v.recommendedStrategy == ComposeVolumeStrategy.managedSpace &&
                  defaultSpacePath.isEmpty
              ? ComposeVolumeStrategy.namedVolume
              : v.recommendedStrategy;
          _volStrategies[v.id] = rec;
          _volSpacePaths[v.id] = defaultSpacePath;
        }
      }
      for (final p in res.portCandidates) {
        _portCtrls.putIfAbsent(
          p.id,
          () => TextEditingController(text: p.suggestedPort.toString()),
        );
      }
    }

    setState(() {
      _analysis = res;
      _validationError = null;
    });
    _refreshFinalYamlPreview();
  }

  AdaptedComposeResult? _buildAdapted() {
    final analysis = _analysis;
    if (analysis == null || !analysis.isValidYaml) return null;
    final vm = context.read<DashboardViewModel>();
    final usedPorts = vm.snapshot?.usedAppPorts ?? const <int>{};

    final volChoices = <String, ComposeVolumeChoice>{};
    for (final v in analysis.volumeCandidates) {
      final strat = _volStrategies[v.id] ?? ComposeVolumeStrategy.namedVolume;
      volChoices[v.id] = ComposeVolumeChoice(
        strategy: strat,
        managedSpacePath:
            strat == ComposeVolumeStrategy.managedSpace ? _volSpacePaths[v.id] : null,
      );
    }
    final portOverrides = <String, int>{};
    for (final p in analysis.portCandidates) {
      final parsed = int.tryParse(_portCtrls[p.id]?.text.trim() ?? '');
      if (parsed != null) portOverrides[p.id] = parsed;
    }

    return vm.composeAdapter.adapt(
      rawYaml: _yamlCtrl.text,
      appName: _appNameCtrl.text,
      usedPorts: usedPorts,
      volumeChoices: volChoices,
      portOverrides: portOverrides,
      convertPermissionsToApps568:
          analysis.hasNon568PermissionHint && _convertTo568,
    );
  }

  void _refreshFinalYamlPreview() {
    if (_userEditedFinalYaml) return;
    final adapted = _buildAdapted();
    if (adapted != null && adapted.isValid) {
      _finalYamlCtrl.text = adapted.adaptedYaml;
    }
  }

  Future<void> _deploy() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;

    final adapted = _buildAdapted();
    if (adapted == null || !adapted.isValid) {
      setState(() {
        _validationError =
            adapted?.errorReason ?? (isZh ? '请先输入有效的 Compose YAML。' : 'Enter valid Compose YAML first.');
      });
      return;
    }

    final finalYaml = _userEditedFinalYaml && _finalYamlCtrl.text.trim().isNotEmpty
        ? _finalYamlCtrl.text
        : adapted.adaptedYaml;

    // Re-check high risk on final YAML in case user manually edited YAML
    final finalCheck = vm.composeAdapter.analyze(
      finalYaml,
      usedPorts: vm.snapshot?.usedAppPorts ?? const {},
      appNameHint: adapted.sanitizedAppName,
    );
    if (!finalCheck.isValidYaml) {
      setState(() => _validationError = finalCheck.parseError);
      return;
    }
    if (finalCheck.hasHighRisk && !_highRiskAcknowledged) {
      setState(() {
        _validationError = isZh
            ? '检测到高危权限项，请先勾选下方安全确认框后再部署。'
            : 'High-risk permissions detected. Tick the risk acknowledgement checkbox first.';
      });
      return;
    }

    // Enforce DatasetWritePolicy across all planned ACL grant paths so
    // Read-Only Protected datasets can never receive automatic `filesystem.setacl`.
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
    final List<String> verifiedAclPaths;
    try {
      verifiedAclPaths = DatasetWritePolicy.assertAclPathsAllowed(
        paths: adapted.grantAclMountPaths,
        datasets: datasets,
      );
    } on ProtectedDatasetAclException catch (e) {
      setState(() {
        _validationError = isZh
            ? '已拦截：挂载路径 ${e.path} 属于「只读安全保护」数据集（含复杂原生 ACL），禁止自动改权。请改选可写空间或转为 Docker 命名卷。'
            : e.message;
      });
      return;
    }

    final finalBundle = AdaptedComposeResult(
      isValid: true,
      sanitizedAppName: adapted.sanitizedAppName,
      adaptedYaml: finalYaml,
      grantAclMountPaths: verifiedAclPaths,
      risks: finalCheck.risks,
      primaryWebPort: adapted.primaryWebPort,
    );

    final plan = vm.composeAdapter.buildDeployPlan(
      adapted: finalBundle,
      displayTitle: widget.initialTitle ??
          _analysis?.casaOsMeta?.displayTitle(
            isZh: isZh,
            fallback: adapted.sanitizedAppName,
          ),
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => JobProgressDialog(
        title: PoolDeckZhLocalizer.localizePlan(plan, isZh: isZh).title,
        progressStream: vm.deployAdaptedComposeApp(
          appName: finalBundle.sanitizedAppName,
          composeYaml: finalBundle.adaptedYaml,
          grantAclMountPaths: finalBundle.grantAclMountPaths,
        ),
      ),
    );
    if (ok == true && mounted) {
      final host = vm.snapshot?.endpoint.displayHost.split(':').first;
      final port = finalBundle.primaryWebPort;
      vm.setRecentInstallSuccess(
        AppInstallSuccessInfo(
          appName: finalBundle.sanitizedAppName,
          displayName: widget.initialTitle ?? finalBundle.sanitizedAppName,
          portalUrl: (host != null && host.isNotEmpty && port != null)
              ? 'http://$host:$port'
              : null,
          clientHint: isZh
              ? '已完成 TrueNAS 路径与端口适配并部署，可在「实时日志」查看容器启动进度。'
              : 'Adapted for TrueNAS and deployed. Open Live Logs to monitor startup.',
        ),
      );
      await vm.refresh(forceRefresh: true);
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<DashboardViewModel>();
    final datasets = vm.snapshot?.datasets ?? const <DatasetSpaceSummary>[];
    final writableSpaces = DatasetWritePolicy.writableSpaces(datasets);
    final analysis = _analysis;
    var sectionIndex = 0;
    String nextSectionHeading(String title) => '${++sectionIndex}. $title';

    return PoolDeckSheetScaffold(
      title: widget.initialTitle != null && widget.initialTitle!.isNotEmpty
          ? (isZh ? '适配并安装：${widget.initialTitle}' : 'Adapt & Install: ${widget.initialTitle}')
          : (isZh ? '导入 Docker Compose' : 'Import Docker Compose'),
      icon: Icons.integration_instructions_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isZh
                ? '粘贴任意标准 docker-compose.yml（兼容 CasaOS / LinuxServer 等 x-casaos 模板），PoolDeck 将自动执行 4 条 TrueNAS 适配与安全体检规则。'
                : 'Paste any standard docker-compose.yml (including CasaOS / LinuxServer x-casaos manifests). PoolDeck automatically runs 4 TrueNAS adaptation & security lint rules.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('compose_yaml_input'),
            controller: _yamlCtrl,
            maxLines: 7,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: kPoolDeckMonoFontFallback,
              fontSize: 12,
            ),
            decoration: InputDecoration(
              labelText: 'docker-compose.yml',
              hintText: 'services:\n  app:\n    image: ...\n# or:\ninclude:\n  - /mnt/pool/stacks/app/compose.yaml',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              key: const Key('compose_analyze_btn'),
              onPressed: () => _runAnalysis(resetChoices: true),
              icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
              label: Text(isZh ? '解析并体检' : 'Analyze & Adapt'),
            ),
          ),
          if (_validationError != null) ...[
            const SizedBox(height: 8),
            Text(
              PoolDeckZhLocalizer.localizeValidationError(
                _validationError!,
                isZh: isZh,
              ),
              style: TextStyle(
                color: context.semanticColors.critical,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (analysis != null && !analysis.isValidYaml) ...[
            const SizedBox(height: 10),
            Text(
              analysis.parseError ?? 'Invalid YAML',
              style: TextStyle(color: context.semanticColors.critical),
            ),
          ],
          if (analysis != null && analysis.isValidYaml) ...[
            const Divider(height: 24),
            TextField(
              key: const Key('compose_app_name_input'),
              controller: _appNameCtrl,
              onChanged: (_) => _refreshFinalYamlPreview(),
              decoration: InputDecoration(
                labelText: l10n.appWizardNameLabel,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (analysis.usesInclude) ...[
              const SizedBox(height: 10),
              Container(
                key: const Key('compose_import_include_notice'),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isZh
                      ? '已识别 Docker Compose include 语法（引用 ${analysis.includedPaths.length} 个外部文件）：部署时将原样保留 include 配置；被引用外部文件内部的服务需在宿主机对应路径维护。'
                      : 'Detected Docker Compose include (${analysis.includedPaths.length} external file(s)): include directives are preserved verbatim; services inside external files are managed at those host paths.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],

            // Rule 1: Volume mapping
            if (analysis.volumeCandidates.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                nextSectionHeading(
                  isZh ? '存储路径适配（TrueNAS 路径规则）' : 'Storage Path Adaptation',
                ),
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final v in analysis.volumeCandidates)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${v.resolvedSource} → ${v.containerTarget}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontFamilyFallback: kPoolDeckMonoFontFallback,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<ComposeVolumeStrategy>(
                          key: Key('compose_vol_strategy_${v.id}'),
                          initialValue: _volStrategies[v.id] ??
                              ComposeVolumeStrategy.namedVolume,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: ComposeVolumeStrategy.namedVolume,
                              child: Text(
                                isZh
                                    ? '转为 Docker 命名卷 (${v.suggestedNamedVolume} · 推荐配置卷)'
                                    : 'Docker Named Volume (${v.suggestedNamedVolume})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (writableSpaces.isNotEmpty)
                              DropdownMenuItem(
                                value: ComposeVolumeStrategy.managedSpace,
                                child: Text(
                                  isZh
                                      ? '绑定到 PoolDeck 托管空间 (/mnt/...)'
                                      : 'Bind to PoolDeck Shared Space (/mnt/...)',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            if (v.isAlreadyMntPath)
                              DropdownMenuItem(
                                value: ComposeVolumeStrategy.keepOriginal,
                                child: Text(
                                  isZh ? '保留原 /mnt/ 路径' : 'Keep original /mnt/ path',
                                ),
                              ),
                          ],
                          onChanged: (strat) {
                            if (strat == null) return;
                            setState(() => _volStrategies[v.id] = strat);
                            _refreshFinalYamlPreview();
                          },
                        ),
                        if (_volStrategies[v.id] ==
                                ComposeVolumeStrategy.managedSpace &&
                            datasets.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          PoolDeckStorageMountPicker(
                            label: isZh ? '选择目标共享空间' : 'Target Shared Space',
                            datasets: datasets,
                            value: _volSpacePaths[v.id] ?? '',
                            readOnlyMount: v.readOnly,
                            onChanged: (p) {
                              setState(() => _volSpacePaths[v.id] = p);
                              _refreshFinalYamlPreview();
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],

            // Rule 2: Port collision checks
            if (analysis.portCandidates.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                nextSectionHeading(isZh ? '端口防撞检查' : 'Port Collision Check'),
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final p in analysis.portCandidates)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    key: Key('compose_port_${p.id}'),
                    controller: _portCtrls[p.id],
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _refreshFinalYamlPreview(),
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: '${p.serviceName} → :${p.containerPort}',
                      helperText: p.hasConflict
                          ? (isZh
                              ? '原端口 ${p.hostPort} 为特权端口 (<1024) 或与已装应用 / TrueNAS 保留端口冲突，已自动建议空闲端口 ${p.suggestedPort}'
                              : 'Original port ${p.hostPort} is privileged (<1024) or collided with an app/TrueNAS reserved port; suggested free port ${p.suggestedPort}')
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
            ],

            // Rule 3: UID/GID 568 permission switch
            if (analysis.hasNon568PermissionHint) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('compose_uid568_switch'),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  nextSectionHeading(
                    isZh
                        ? '切换为 TrueNAS apps (568:568) 并自动补挂载目录 ACL'
                        : 'Switch to TrueNAS apps (568:568) & grant mount ACL',
                  ),
                ),
                subtitle: Text(
                  analysis.detectedNon568Details.join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                value: _convertTo568,
                onChanged: (v) {
                  setState(() => _convertTo568 = v);
                  _refreshFinalYamlPreview();
                },
              ),
            ],

            // Rule 4: Red / Yellow Security Linter report
            if (analysis.risks.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                nextSectionHeading(isZh ? '安全体检报告' : 'Security Linter Report'),
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final r in analysis.risks)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (r.isHigh
                            ? context.semanticColors.critical
                            : context.semanticColors.attention)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.localizedTitle(isZh: isZh),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: r.isHigh
                              ? context.semanticColors.critical
                              : context.semanticColors.attention,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        r.localizedDescription(isZh: isZh),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              if (analysis.hasHighRisk)
                CheckboxListTile(
                  key: const Key('compose_high_risk_confirm_checkbox'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _highRiskAcknowledged,
                  onChanged: (v) =>
                      setState(() => _highRiskAcknowledged = v ?? false),
                  title: Text(
                    isZh
                        ? '我已确认以上红标高危权限并信任该镜像来源'
                        : 'I understand these high-risk permissions and trust this image source',
                    style: TextStyle(
                      color: context.semanticColors.critical,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
            ],

            // Unresolved custom env placeholders advisory
            if (analysis.unresolvedEnvPlaceholders.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                key: const Key('compose_unresolved_vars_notice'),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.semanticColors.attention
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZh
                          ? '提示：检测到需手动填写的变量占位符 (${analysis.unresolvedEnvPlaceholders.length} 项)'
                          : 'Notice: Unresolved placeholder variables (${analysis.unresolvedEnvPlaceholders.length})',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: context.semanticColors.attention,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isZh
                          ? '该模板包含未提供默认值的环境变量：${analysis.unresolvedEnvPlaceholders.join('、')}。TrueNAS 部署时不会自动填充这些值，建议先在下方最终 YAML 中填入实际配置再部署。'
                          : 'This template references variables without defaults: ${analysis.unresolvedEnvPlaceholders.join(', ')}. TrueNAS will expand them to empty strings unless you fill them in the Final YAML below before deploying.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (!_showEditableFinalYaml) ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        key: const Key('compose_open_yaml_for_vars_btn'),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          _refreshFinalYamlPreview();
                          setState(() => _showEditableFinalYaml = true);
                        },
                        icon: const Icon(Icons.edit_note_rounded, size: 16),
                        label: Text(
                          isZh ? '展开最终 YAML 填写变量' : 'Open Final YAML to Fill',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // Editable final adapted YAML toggle
            const SizedBox(height: 6),
            TextButton.icon(
              key: const Key('compose_toggle_final_yaml_btn'),
              onPressed: () {
                _refreshFinalYamlPreview();
                setState(() => _showEditableFinalYaml = !_showEditableFinalYaml);
              },
              icon: Icon(
                _showEditableFinalYaml
                    ? Icons.expand_less_rounded
                    : Icons.code_rounded,
                size: 16,
              ),
              label: Text(
                isZh ? '查看 / 微调最终生成的 TrueNAS YAML' : 'Inspect / Edit Final TrueNAS YAML',
              ),
            ),
            if (_showEditableFinalYaml)
              TextField(
                key: const Key('compose_final_yaml_preview'),
                controller: _finalYamlCtrl,
                maxLines: 9,
                onChanged: (_) => _userEditedFinalYaml = true,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: kPoolDeckMonoFontFallback,
                  fontSize: 12,
                ),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                ),
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton.icon(
          key: const Key('compose_deploy_submit_btn'),
          onPressed: (vm.isReadOnlySession ||
                  analysis == null ||
                  !analysis.isValidYaml ||
                  (analysis.hasHighRisk && !_highRiskAcknowledged))
              ? null
              : _deploy,
          icon: const Icon(Icons.rocket_launch_rounded, size: 16),
          label: Text(isZh ? '预览并部署' : 'Preview & Deploy'),
        ),
      ],
    );
  }
}
