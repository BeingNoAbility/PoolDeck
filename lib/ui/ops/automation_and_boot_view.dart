import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';

/// Unified Advanced Automation (`cronjob.*`, `initshutdownscript.*`) &
/// Boot Environments (`boot.environment.*`, `boot.get_state`, `boot.scrub`) view
/// mounted at `/system?tab=automation` (Mobile: `/device/ops/automation`).
class AutomationAndBootView extends StatefulWidget {
  const AutomationAndBootView({super.key});

  @override
  State<AutomationAndBootView> createState() => _AutomationAndBootViewState();
}

class _AutomationAndBootViewState extends State<AutomationAndBootView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<NetworkAndAutomationViewModel>().loadAutomation();
    });
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '--';
    const gib = 1024 * 1024 * 1024;
    const mib = 1024 * 1024;
    if (bytes >= gib) {
      return '${(bytes / gib).toStringAsFixed(2)} GiB';
    }
    return '${(bytes / mib).toStringAsFixed(1)} MiB';
  }

  Future<void> _runCronJob(
    NetworkAndAutomationViewModel vm,
    CronJobFullDto job,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planRunCronJob(job: job, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      riskTier: OperationRiskTier.low,
      action: () async {
        final ok = await vm.runCronJob(job.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Cron run failed');
        }
      },
      successMessage: isZh
          ? '定时任务「${job.displayTitle}」已触发执行'
          : 'Triggered cron job "${job.displayTitle}"',
    );
  }

  Future<void> _toggleCronEnabled(
    NetworkAndAutomationViewModel vm,
    CronJobFullDto job,
    bool enabled,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final payload = <String, dynamic>{
      'enabled': enabled,
    };
    final plan = vm.planSaveCronJob(
      jobId: job.id,
      payload: payload,
      isZh: isZh,
    );
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      riskTier: OperationRiskTier.low,
      action: () async {
        final ok = await vm.saveCronJob(jobId: job.id, payload: payload);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Cron update failed');
        }
      },
      successMessage: isZh
          ? '定时任务「${job.displayTitle}」已${enabled ? '启用' : '停用'}'
          : 'Cron job "${job.displayTitle}" ${enabled ? 'enabled' : 'paused'}',
    );
  }

  Future<void> _deleteCronJob(
    NetworkAndAutomationViewModel vm,
    CronJobFullDto job,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteCronJob(job: job, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteCronJob(job.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete cron job failed');
        }
      },
      successMessage: isZh
          ? '已删除定时任务「${job.displayTitle}」'
          : 'Deleted cron job "${job.displayTitle}"',
    );
  }

  Future<void> _deleteInitScript(
    NetworkAndAutomationViewModel vm,
    InitShutdownScriptFullDto script,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteInitScript(script: script, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteInitScript(script.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete script failed');
        }
      },
      successMessage: isZh
          ? '已删除开关机脚本「${script.displayTitle}」'
          : 'Deleted init/shutdown script "${script.displayTitle}"',
    );
  }

  Future<void> _activateBootEnv(
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto env,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planActivateBootEnv(env: env, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.activateBootEnv(env.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Activate boot env failed');
        }
      },
      successMessage: isZh
          ? '已将「${env.realname}」设为下次重启生效的启动环境'
          : 'Set "${env.realname}" as next boot environment',
    );
  }

  Future<void> _toggleBootEnvKeep(
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto env,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final nextKeep = !env.keep;
    final plan = vm.planKeepBootEnv(env: env, keep: nextKeep, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.setBootEnvKeep(envId: env.id, keep: nextKeep);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Keep flag update failed');
        }
      },
      successMessage: isZh
          ? (nextKeep
              ? '已锁定保护启动环境「${env.realname}」'
              : '已取消锁定「${env.realname}」')
          : (nextKeep
              ? 'Locked "${env.realname}" against pruning'
              : 'Unlocked "${env.realname}"'),
    );
  }

  Future<void> _cloneBootEnv(
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto source,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final ctrl = TextEditingController(text: '${source.realname}-backup');
    final targetName = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          isZh
              ? '克隆启动环境「${source.realname}」'
              : 'Clone Boot Environment "${source.realname}"',
        ),
        content: TextField(
          key: const Key('boot_env_clone_name_field'),
          controller: ctrl,
          decoration: InputDecoration(
            labelText: isZh ? '新启动环境名称' : 'New Boot Environment Name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            key: const Key('boot_env_clone_confirm_btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(ctrl.text.trim()),
            child: Text(isZh ? '下一步' : 'Continue'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (targetName == null || targetName.isEmpty || !mounted) return;

    final plan = vm.planCloneBootEnv(
      source: source,
      targetName: targetName,
      isZh: isZh,
    );
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.cloneBootEnv(
          sourceId: source.id,
          targetName: targetName,
        );
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Clone boot env failed');
        }
      },
      successMessage: isZh
          ? '已克隆启动环境「$targetName」'
          : 'Cloned boot environment "$targetName"',
    );
  }

  Future<void> _destroyBootEnv(
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto env,
  ) async {
    if (!env.canSafelyDelete) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDestroyBootEnv(env: env, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.destroyBootEnv(env);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Destroy boot env failed');
        }
      },
      successMessage: isZh
          ? '已安全清理历史启动环境「${env.realname}」'
          : 'Deleted boot environment "${env.realname}"',
    );
  }

  Future<void> _scrubBootPool(NetworkAndAutomationViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planScrubBootPool(isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.scrubBootPool();
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Boot scrub failed');
        }
      },
      successMessage: isZh
          ? '已启动系统盘 (boot-pool) Scrub 完整性校验'
          : 'Started boot-pool integrity scrub',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    final cronCreateLocked = compat?.isMethodLocked('cronjob.create') ?? false;
    final bootScrubLocked = compat?.isMethodLocked('boot.scrub') ?? false;

    if (!vm.automationLoaded && vm.automationError == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final bootPool = vm.bootPoolState;

    return ListView(
      key: const Key('automation_and_boot_view'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
        const ApiCompatLockBanner(
          domain: 'automation',
          nativeWebUiPath: '/system/cron',
        ),
        if (vm.automationError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: theme.colorScheme.error),
                    const SizedBox(width: 10),
                    Expanded(child: Text(vm.automationError!)),
                    TextButton(
                      onPressed: () => vm.loadAutomation(force: true),
                      child: Text(isZh ? '重试' : 'Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // 0. Overview Summary Strip
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: theme.cardTheme.color ?? theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SoftBadgePill(
                    label: isZh
                        ? '定时任务 ${vm.cronJobs.length}'
                        : '${vm.cronJobs.length} Cron Jobs',
                    color: theme.colorScheme.primary,
                  ),
                  SoftBadgePill(
                    label: isZh
                        ? '开关机脚本 ${vm.initScripts.length}'
                        : '${vm.initScripts.length} Init Scripts',
                    color: theme.colorScheme.secondary,
                  ),
                  SoftBadgePill(
                    label: isZh
                        ? '启动环境 ${vm.bootEnvs.length}'
                        : '${vm.bootEnvs.length} Boot Envs',
                    color: colors.neutralBadge,
                  ),
                  SoftBadgePill(
                    label: '${bootPool.name} ${bootPool.status}',
                    color: bootPool.healthy ? colors.healthy : colors.attention,
                  ),
                ],
              ),
              IconButton.outlined(
                tooltip: isZh ? '刷新自动化与启动环境' : 'Refresh automation & boot',
                onPressed: vm.loadingAutomation
                    ? null
                    : () => vm.loadAutomation(force: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
        ),

        // 1. Cron Jobs Card (`cronjob.*`)
        PoolDeckCollapsibleCard(
          headerKey: const Key('auto_cron_card'),
          title: isZh ? '定时任务 (Cron Jobs)' : 'Scheduled Cron Jobs',
          summaryText: isZh
              ? '共 ${vm.cronJobs.length} 条任务 · 支持自定义命令、立即测试执行与邮件静默'
              : '${vm.cronJobs.length} job(s) · Custom commands, Run Now, and mail silence toggles',
          leadingIcon: Icons.schedule_rounded,
          accentColor: theme.colorScheme.primary,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (vm.cronJobs.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh ? '暂无自定义定时任务。' : 'No custom cron jobs configured.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ...vm.cronJobs.map(
                  (job) => PoolDeckCollapsibleRow(
                    rowKey: Key('cron_row_${job.id}'),
                    title: job.displayTitle,
                    summaryHint:
                        '${job.schedule.summaryLabel(isZh: isZh)} · ${job.user}',
                    statusLabel: job.enabled
                        ? (isZh ? '已启用' : 'Enabled')
                        : (isZh ? '已停用' : 'Paused'),
                    icon: Icons.terminal_rounded,
                    accentColor: job.enabled
                        ? colors.healthy
                        : theme.colorScheme.onSurfaceVariant,
                    dimmed: !job.enabled,
                    inlineTrailingActions: [
                      Tooltip(
                        message: job.enabled
                            ? (isZh ? '停用定时任务' : 'Pause cron job')
                            : (isZh ? '启用定时任务' : 'Enable cron job'),
                        child: SizedBox(
                          height: 26,
                          child: Transform.scale(
                            scale: 0.74,
                            child: Switch(
                              key: Key('cron_inline_toggle_${job.id}'),
                              value: job.enabled,
                              onChanged: (vm.isReadOnlySession || vm.isBusy)
                                  ? null
                                  : (v) => _toggleCronEnabled(vm, job, v),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('cron_inline_run_${job.id}'),
                        tooltip: isZh ? '立即执行' : 'Run Now',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: (vm.isReadOnlySession || vm.isBusy)
                            ? null
                            : () => _runCronJob(vm, job),
                        icon: const Icon(Icons.play_arrow_rounded, size: 17),
                      ),
                    ],
                    expandedBody: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: SelectableText(
                            job.command,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            SoftBadgePill(
                              label: isZh ? '用户: ${job.user}' : 'User: ${job.user}',
                              color: theme.colorScheme.secondary,
                            ),
                            SoftBadgePill(
                              label: job.stdout
                                  ? (isZh ? '静默标准输出' : 'Hide stdout')
                                  : (isZh ? '发送标准输出邮件' : 'Mail stdout'),
                              color: theme.colorScheme.primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              key: Key('cron_run_btn_${job.id}'),
                              onPressed: (vm.isReadOnlySession || vm.isBusy)
                                  ? null
                                  : () => _runCronJob(vm, job),
                              icon: const Icon(Icons.play_arrow_rounded, size: 17),
                              label: Text(isZh ? '立即执行' : 'Run Now'),
                            ),
                            OutlinedButton.icon(
                              key: Key('cron_edit_btn_${job.id}'),
                              onPressed: vm.isReadOnlySession
                                  ? null
                                  : () => _CronJobEditorSheet.show(
                                        context,
                                        existing: job,
                                      ),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: Text(isZh ? '编辑' : 'Edit'),
                            ),
                            TextButton.icon(
                              key: Key('cron_delete_btn_${job.id}'),
                              style: TextButton.styleFrom(
                                foregroundColor: theme.colorScheme.error,
                              ),
                              onPressed: (vm.isReadOnlySession || vm.isBusy)
                                  ? null
                                  : () => _deleteCronJob(vm, job),
                              icon: const Icon(Icons.delete_outline_rounded, size: 16),
                              label: Text(isZh ? '删除' : 'Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  key: const Key('cron_add_btn'),
                  onPressed: (vm.isReadOnlySession || cronCreateLocked)
                      ? null
                      : () => _CronJobEditorSheet.show(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(isZh ? '新增定时任务' : 'Add Cron Job'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Init / Shutdown Scripts Card (`initshutdownscript.*`)
        PoolDeckCollapsibleCard(
          headerKey: const Key('auto_init_card'),
          title: isZh ? '开关机脚本 (Init / Shutdown Scripts)' : 'Init / Shutdown Scripts',
          summaryText: isZh
              ? '共 ${vm.initScripts.length} 条 · 支持开机前 PREINIT / 开机后 POSTINIT / 关机前 SHUTDOWN'
              : '${vm.initScripts.length} script(s) · PREINIT / POSTINIT / SHUTDOWN lifecycle hooks',
          leadingIcon: Icons.power_settings_new_rounded,
          accentColor: theme.colorScheme.secondary,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (vm.initScripts.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh
                        ? '尚未配置开机或关机脚本（例如开启网卡 Wake-on-LAN）。'
                        : 'No init or shutdown scripts yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ...vm.initScripts.map((script) {
                  final phaseLabel = switch (script.when) {
                    'PREINIT' => isZh ? '开机前 PREINIT' : 'PREINIT',
                    'SHUTDOWN' => isZh ? '关机前 SHUTDOWN' : 'SHUTDOWN',
                    _ => isZh ? '开机后 POSTINIT' : 'POSTINIT',
                  };
                  final phaseColor = switch (script.when) {
                    'PREINIT' => colors.attention,
                    'SHUTDOWN' => colors.critical,
                    _ => colors.healthy,
                  };
                  return PoolDeckCollapsibleRow(
                    rowKey: Key('init_script_row_${script.id}'),
                    title: script.displayTitle,
                    summaryHint: script.type == 'SCRIPT'
                        ? script.script
                        : script.command,
                    statusLabel: phaseLabel,
                    icon: Icons.bolt_rounded,
                    accentColor: phaseColor,
                    dimmed: !script.enabled,
                    expandedBody: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: SelectableText(
                            script.type == 'SCRIPT'
                                ? script.script
                                : script.command,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            SoftBadgePill(
                              label: script.type,
                              color: theme.colorScheme.primary,
                            ),
                            SoftBadgePill(
                              label: isZh
                                  ? '超时 ${script.timeout}s'
                                  : 'Timeout ${script.timeout}s',
                              color: theme.colorScheme.secondary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              key: Key('init_edit_btn_${script.id}'),
                              onPressed: vm.isReadOnlySession
                                  ? null
                                  : () => _InitScriptEditorSheet.show(
                                        context,
                                        existing: script,
                                      ),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: Text(isZh ? '编辑' : 'Edit'),
                            ),
                            TextButton.icon(
                              key: Key('init_delete_btn_${script.id}'),
                              style: TextButton.styleFrom(
                                foregroundColor: theme.colorScheme.error,
                              ),
                              onPressed: (vm.isReadOnlySession || vm.isBusy)
                                  ? null
                                  : () => _deleteInitScript(vm, script),
                              icon: const Icon(Icons.delete_outline_rounded, size: 16),
                              label: Text(isZh ? '删除' : 'Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  key: const Key('init_add_btn'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _InitScriptEditorSheet.show(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(isZh ? '新增开关机脚本' : 'Add Init/Shutdown Script'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Boot Environments & Boot Pool Scrub Card (`boot.environment.*` + `boot.scrub`)
        PoolDeckCollapsibleCard(
          headerKey: const Key('auto_boot_card'),
          title: isZh ? '系统启动环境与启动盘 (Boot Environments)' : 'Boot Environments & Boot Pool',
          summaryText: isZh
              ? '${bootPool.name} ${bootPool.status} · 共 ${vm.bootEnvs.length} 个系统快照，升级翻车一键回滚'
              : '${bootPool.name} ${bootPool.status} · ${vm.bootEnvs.length} boot snapshot(s) for instant OS rollback',
          leadingIcon: Icons.history_toggle_off_rounded,
          accentColor: colors.neutralBadge,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Boot Pool Health & Scrub Row
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.cardBorder),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          Icons.storage_rounded,
                          size: 18,
                          color: bootPool.healthy
                              ? colors.healthy
                              : colors.attention,
                        ),
                        Text(
                          '${bootPool.name} · ${bootPool.status}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (bootPool.diskNames.isNotEmpty)
                          SoftBadgePill(
                            label: bootPool.diskNames.join(', '),
                            color: theme.colorScheme.secondary,
                          ),
                      ],
                    ),
                    OutlinedButton.icon(
                      key: const Key('boot_scrub_btn'),
                      onPressed: (vm.isReadOnlySession ||
                              vm.isBusy ||
                              bootScrubLocked)
                          ? null
                          : () => _scrubBootPool(vm),
                      icon: const Icon(Icons.health_and_safety_outlined, size: 17),
                      label: Text(isZh ? '立即校验启动盘 (Scrub)' : 'Scrub Boot Pool'),
                    ),
                  ],
                ),
              ),

              // Boot Environments List
              ...vm.bootEnvs.map((env) {
                final badgeText = env.active
                    ? (isZh ? '当前运行' : 'Active')
                    : (env.activated
                        ? (isZh ? '下次启动' : 'On Reboot')
                        : (env.keep ? (isZh ? '已锁定' : 'Kept') : (isZh ? '历史版本' : 'History')));
                final badgeColor = env.active
                    ? colors.healthy
                    : (env.activated
                        ? theme.colorScheme.primary
                        : (env.keep ? colors.guardrail : theme.colorScheme.onSurfaceVariant));
                return PoolDeckCollapsibleRow(
                  rowKey: Key('boot_env_row_${env.id}'),
                  title: env.realname,
                  summaryHint:
                      '${_formatBytes(env.rawspaceBytes)}${env.createdText.isNotEmpty ? " · ${env.createdText}" : ""}',
                  statusLabel: badgeText,
                  icon: env.keep ? Icons.lock_rounded : Icons.layers_outlined,
                  accentColor: badgeColor,
                  expandedBody: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (env.active)
                            SoftBadgePill(
                              label: isZh ? '当前运行中 (Active)' : 'Active Now',
                              color: colors.healthy,
                            ),
                          if (env.activated)
                            SoftBadgePill(
                              label: isZh ? '下次重启生效 (On Reboot)' : 'Next Reboot',
                              color: theme.colorScheme.primary,
                            ),
                          if (env.keep)
                            SoftBadgePill(
                              label: isZh ? '已锁定防清理 (Keep)' : 'Protected (Keep)',
                              color: colors.guardrail,
                            ),
                          SoftBadgePill(
                            label: _formatBytes(env.rawspaceBytes),
                            color: theme.colorScheme.secondary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (!env.activated && env.canActivate)
                            FilledButton.tonalIcon(
                              key: Key('boot_env_activate_${env.id}'),
                              onPressed: (vm.isReadOnlySession || vm.isBusy)
                                  ? null
                                  : () => _activateBootEnv(vm, env),
                              icon: const Icon(Icons.restart_alt_rounded, size: 17),
                              label: Text(isZh ? '设为下次启动' : 'Activate on Reboot'),
                            ),
                          OutlinedButton.icon(
                            key: Key('boot_env_keep_${env.id}'),
                            onPressed: (vm.isReadOnlySession || vm.isBusy)
                                ? null
                                : () => _toggleBootEnvKeep(vm, env),
                            icon: Icon(
                              env.keep
                                  ? Icons.lock_open_rounded
                                  : Icons.lock_outline_rounded,
                              size: 16,
                            ),
                            label: Text(
                              env.keep
                                  ? (isZh ? '取消锁定' : 'Unlock')
                                  : (isZh ? '锁定防误删' : 'Keep / Lock'),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: Key('boot_env_clone_${env.id}'),
                            onPressed: (vm.isReadOnlySession || vm.isBusy)
                                ? null
                                : () => _cloneBootEnv(vm, env),
                            icon: const Icon(Icons.copy_all_rounded, size: 16),
                            label: Text(isZh ? '克隆' : 'Clone'),
                          ),
                          Tooltip(
                            message: env.canSafelyDelete
                                ? (isZh ? '删除该历史启动环境' : 'Delete historical boot environment')
                                : (isZh
                                    ? '当前活动、下次启动或已锁定保护的启动环境严禁删除'
                                    : 'Active, next-boot, or kept boot environments cannot be deleted'),
                            child: TextButton.icon(
                              key: Key('boot_env_destroy_${env.id}'),
                              style: TextButton.styleFrom(
                                foregroundColor: theme.colorScheme.error,
                              ),
                              onPressed: (!env.canSafelyDelete ||
                                      vm.isReadOnlySession ||
                                      vm.isBusy)
                                  ? null
                                  : () => _destroyBootEnv(vm, env),
                              icon: const Icon(Icons.delete_outline_rounded, size: 16),
                              label: Text(isZh ? '删除' : 'Delete'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}

/// Cron Job Create / Edit Sheet (`cronjob.create` / `cronjob.update`).
class _CronJobEditorSheet extends StatefulWidget {
  const _CronJobEditorSheet({this.existing});

  final CronJobFullDto? existing;

  static Future<void> show(BuildContext context, {CronJobFullDto? existing}) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => _CronJobEditorSheet(existing: existing),
    );
  }

  @override
  State<_CronJobEditorSheet> createState() => _CronJobEditorSheetState();
}

class _CronJobEditorSheetState extends State<_CronJobEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _descCtrl;
  late final TextEditingController _cmdCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _minCtrl;
  late final TextEditingController _hourCtrl;
  late final TextEditingController _domCtrl;
  late final TextEditingController _monthCtrl;
  late final TextEditingController _dowCtrl;
  late bool _stdout;
  late bool _stderr;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _cmdCtrl = TextEditingController(text: e?.command ?? '');
    _userCtrl = TextEditingController(text: e?.user ?? 'root');
    final s = e?.schedule ?? const CronScheduleDto();
    _minCtrl = TextEditingController(text: s.minute);
    _hourCtrl = TextEditingController(text: s.hour);
    _domCtrl = TextEditingController(text: s.dom);
    _monthCtrl = TextEditingController(text: s.month);
    _dowCtrl = TextEditingController(text: s.dow);
    _stdout = e?.stdout ?? true;
    _stderr = e?.stderr ?? false;
    _enabled = e?.enabled ?? true;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _cmdCtrl.dispose();
    _userCtrl.dispose();
    _minCtrl.dispose();
    _hourCtrl.dispose();
    _domCtrl.dispose();
    _monthCtrl.dispose();
    _dowCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(String min, String hour, String dom, String month, String dow) {
    setState(() {
      _minCtrl.text = min;
      _hourCtrl.text = hour;
      _domCtrl.text = dom;
      _monthCtrl.text = month;
      _dowCtrl.text = dow;
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<NetworkAndAutomationViewModel>();
    final payload = <String, dynamic>{
      'description': _descCtrl.text.trim(),
      'command': _cmdCtrl.text.trim(),
      'user': _userCtrl.text.trim().isEmpty ? 'root' : _userCtrl.text.trim(),
      'schedule': {
        'minute': _minCtrl.text.trim().isEmpty ? '00' : _minCtrl.text.trim(),
        'hour': _hourCtrl.text.trim().isEmpty ? '03' : _hourCtrl.text.trim(),
        'dom': _domCtrl.text.trim().isEmpty ? '*' : _domCtrl.text.trim(),
        'month': _monthCtrl.text.trim().isEmpty ? '*' : _monthCtrl.text.trim(),
        'dow': _dowCtrl.text.trim().isEmpty ? '*' : _dowCtrl.text.trim(),
      },
      'stdout': _stdout,
      'stderr': _stderr,
      'enabled': _enabled,
    };
    final plan = vm.planSaveCronJob(
      jobId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveCronJob(
          jobId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save cron job failed');
        }
      },
      successMessage: isZh ? '定时任务已保存' : 'Cron job saved',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<NetworkAndAutomationViewModel>();

    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? (isZh ? '新增定时任务' : 'Add Cron Job')
          : (isZh ? '编辑定时任务' : 'Edit Cron Job'),
      icon: Icons.schedule_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('cron_desc_field'),
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '任务说明' : 'Description',
                hintText: isZh ? '例如：每日清理临时缓存' : 'e.g. Daily cache cleanup',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('cron_cmd_field'),
              controller: _cmdCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: isZh ? '执行命令 (Shell Command)' : 'Shell Command',
                hintText: '/usr/local/bin/cleanup.sh',
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? (isZh ? '请输入执行命令' : 'Command is required')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _userCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '执行用户' : 'Run As User',
                hintText: 'root',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isZh ? '大白话定时预设' : 'Schedule Presets',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: Text(isZh ? '每小时' : 'Hourly'),
                  onPressed: () => _applyPreset('00', '*', '*', '*', '*'),
                ),
                ActionChip(
                  label: Text(isZh ? '每天凌晨 03:00' : 'Daily 03:00'),
                  onPressed: () => _applyPreset('00', '03', '*', '*', '*'),
                ),
                ActionChip(
                  label: Text(isZh ? '每周日 02:00' : 'Sundays 02:00'),
                  onPressed: () => _applyPreset('00', '02', '*', '*', 'sun'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _minCtrl,
                    decoration: InputDecoration(labelText: isZh ? '分' : 'Min'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _hourCtrl,
                    decoration: InputDecoration(labelText: isZh ? '时' : 'Hr'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _domCtrl,
                    decoration: InputDecoration(labelText: isZh ? '日' : 'DoM'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _monthCtrl,
                    decoration: InputDecoration(labelText: isZh ? '月' : 'Mon'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _dowCtrl,
                    decoration: InputDecoration(labelText: isZh ? '周' : 'DoW'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(isZh ? '启用此定时任务' : 'Enabled'),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isZh ? '隐藏标准输出（避免邮件刷屏）' : 'Hide stdout (avoid alert mail spam)',
                ),
                value: _stdout,
                onChanged: (v) => setState(() => _stdout = v),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(isZh ? '隐藏标准错误输出' : 'Hide stderr'),
                value: _stderr,
                onChanged: (v) => setState(() => _stderr = v),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('cron_save_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
        ),
      ],
    );
  }
}

/// Init / Shutdown Script Create / Edit Sheet (`initshutdownscript.*`).
class _InitScriptEditorSheet extends StatefulWidget {
  const _InitScriptEditorSheet({this.existing});

  final InitShutdownScriptFullDto? existing;

  static Future<void> show(
    BuildContext context, {
    InitShutdownScriptFullDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => _InitScriptEditorSheet(existing: existing),
    );
  }

  @override
  State<_InitScriptEditorSheet> createState() => _InitScriptEditorSheetState();
}

class _InitScriptEditorSheetState extends State<_InitScriptEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _type;
  late String _when;
  late final TextEditingController _cmdCtrl;
  late final TextEditingController _scriptCtrl;
  late final TextEditingController _timeoutCtrl;
  late final TextEditingController _commentCtrl;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? 'COMMAND';
    _when = e?.when ?? 'POSTINIT';
    _cmdCtrl = TextEditingController(text: e?.command ?? '');
    _scriptCtrl = TextEditingController(text: e?.script ?? '');
    _timeoutCtrl = TextEditingController(text: '${e?.timeout ?? 10}');
    _commentCtrl = TextEditingController(text: e?.comment ?? '');
    _enabled = e?.enabled ?? true;
  }

  @override
  void dispose() {
    _cmdCtrl.dispose();
    _scriptCtrl.dispose();
    _timeoutCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<NetworkAndAutomationViewModel>();
    final payload = <String, dynamic>{
      'type': _type,
      'when': _when,
      if (_type == 'COMMAND') 'command': _cmdCtrl.text.trim(),
      if (_type == 'SCRIPT') 'script': _scriptCtrl.text.trim(),
      'timeout': int.tryParse(_timeoutCtrl.text.trim()) ?? 10,
      'comment': _commentCtrl.text.trim(),
      'enabled': _enabled,
    };
    final plan = vm.planSaveInitScript(
      scriptId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveInitScript(
          scriptId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save script failed');
        }
      },
      successMessage: isZh ? '开关机脚本已保存' : 'Init/Shutdown script saved',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<NetworkAndAutomationViewModel>();

    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? (isZh ? '新增开关机脚本' : 'Add Init / Shutdown Script')
          : (isZh ? '编辑开关机脚本' : 'Edit Init / Shutdown Script'),
      icon: Icons.bolt_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isZh ? '常用实用一键模板' : 'Useful Quick Templates',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  key: const Key('init_template_wol'),
                  label: Text(
                    isZh ? '开机启用 Wake-on-LAN' : 'Enable Wake-on-LAN on Boot',
                  ),
                  onPressed: () => setState(() {
                    _type = 'COMMAND';
                    _when = 'POSTINIT';
                    _cmdCtrl.text = 'ethtool -s eno1 wol g';
                    _commentCtrl.text =
                        isZh ? '开机自动启用网卡 Wake-on-LAN' : 'Enable Wake-on-LAN';
                  }),
                ),
                ActionChip(
                  label: Text(isZh ? '开机降低 Swap 倾向' : 'Tune vm.swappiness=10'),
                  onPressed: () => setState(() {
                    _type = 'COMMAND';
                    _when = 'POSTINIT';
                    _cmdCtrl.text = 'sysctl -w vm.swappiness=10';
                    _commentCtrl.text = 'Tune vm.swappiness';
                  }),
                ),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _when,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isZh ? '触发时机 (When)' : 'Trigger Phase',
              ),
              items: [
                DropdownMenuItem(
                  value: 'PREINIT',
                  child: Text(
                    isZh ? '开机前 (PREINIT)' : 'Pre-Init (PREINIT)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 'POSTINIT',
                  child: Text(
                    isZh ? '开机后 (POSTINIT)' : 'Post-Init (POSTINIT)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 'SHUTDOWN',
                  child: Text(
                    isZh ? '关机前 (SHUTDOWN)' : 'Shutdown (SHUTDOWN)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _when = v);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _type,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isZh ? '类型 (Type)' : 'Type',
              ),
              items: [
                DropdownMenuItem(
                  value: 'COMMAND',
                  child: Text(
                    isZh ? '单条命令 (COMMAND)' : 'Command (COMMAND)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 'SCRIPT',
                  child: Text(
                    isZh ? '脚本文件 (SCRIPT)' : 'Script File (SCRIPT)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _type = v);
              },
            ),
            const SizedBox(height: 12),
            if (_type == 'COMMAND')
              TextFormField(
                key: const Key('init_cmd_field'),
                controller: _cmdCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: isZh ? 'Shell 命令' : 'Shell Command',
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? (isZh ? '请输入命令' : 'Required')
                    : null,
              )
            else
              TextFormField(
                key: const Key('init_script_path_field'),
                controller: _scriptCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '脚本绝对路径' : 'Script Path',
                  hintText: '/mnt/tank/scripts/boot.sh',
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? (isZh ? '请输入脚本路径' : 'Required')
                    : null,
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    key: const Key('init_comment_field'),
                    controller: _commentCtrl,
                    decoration: InputDecoration(
                      labelText: isZh ? '备注说明' : 'Comment',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _timeoutCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: isZh ? '超时 (秒)' : 'Timeout (s)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(isZh ? '启用脚本' : 'Enabled'),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('init_save_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
        ),
      ],
    );
  }
}
