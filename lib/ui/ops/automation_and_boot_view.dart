import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';
import 'automation_and_boot_editors.dart';

part 'automation_and_boot_actions.dart';

/// Unified Advanced Automation (`cronjob.*`, `initshutdownscript.*`) &
/// Boot Environments (`boot.environment.*`, `boot.get_state`, `boot.scrub`) view
/// mounted at `/system?tab=automation` (Mobile: `/device/ops/automation`).
class AutomationAndBootView extends StatefulWidget {
  const AutomationAndBootView({super.key});

  @override
  State<AutomationAndBootView> createState() => _AutomationAndBootViewState();
}

class _AutomationAndBootViewState extends State<AutomationAndBootView> {
  String _formatBytes(int bytes) {
    if (bytes <= 0) return '--';
    const gib = 1024 * 1024 * 1024;
    const mib = 1024 * 1024;
    if (bytes >= gib) {
      return '${(bytes / gib).toStringAsFixed(2)} GiB';
    }
    return '${(bytes / mib).toStringAsFixed(1)} MiB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final policy = SessionAccessPolicy.of(context);
    final pageDecision = policy.evaluateWrite(
      requiredMethods: const [
        'cronjob.create',
        'initshutdownscript.create',
        'boot.scrub',
      ],
    );

    if (!vm.automationLoaded && vm.automationError == null) {
      return SessionScopedLoader<NetworkAndAutomationViewModel>(
        shouldLoad: (v) => !v.automationLoaded && !v.loadingAutomation,
        onLoad: (_, v) => unawaited(v.loadAutomation()),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    return SessionScopedLoader<NetworkAndAutomationViewModel>(
      shouldLoad: (v) => !v.automationLoaded && !v.loadingAutomation,
      onLoad: (_, v) => unawaited(v.loadAutomation()),
      child: ListView(
        key: const Key('automation_and_boot_view'),
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (pageDecision.isLocked)
            OpsReadOnlyNoticeBanner(decision: pageDecision),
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
                        child: Text(AppLocalizations.of(context).opsRetry),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          _buildOverviewSummaryStrip(context, vm),
          _buildCronJobsCard(context, vm, policy),
          const SizedBox(height: 12),
          _buildInitScriptsCard(context, vm, policy),
          const SizedBox(height: 12),
          _buildBootEnvironmentsCard(context, vm, policy),
        ],
      ),
    );
  }

  Widget _buildOverviewSummaryStrip(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final bootPool = vm.bootPoolState;
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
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
                label: l10n.opsCronJobs(vm.cronJobs.length.toString()),
                color: theme.colorScheme.primary,
              ),
              SoftBadgePill(
                label: l10n.opsInitScripts(vm.initScripts.length.toString()),
                color: theme.colorScheme.secondary,
              ),
              SoftBadgePill(
                label: l10n.opsBootEnvs(vm.bootEnvs.length.toString()),
                color: colors.neutralBadge,
              ),
              SoftBadgePill(
                label: '${bootPool.name} ${bootPool.status}',
                color: bootPool.healthy ? colors.healthy : colors.attention,
              ),
            ],
          ),
          IconButton.outlined(
            tooltip: l10n.opsRefreshAutomationBoot,
            onPressed: vm.loadingAutomation
                ? null
                : () => vm.loadAutomation(force: true),
            icon: const Icon(Icons.refresh_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildCronJobsCard(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final canCreateCron = policy.canWrite(const ['cronjob.create']);
    return PoolDeckCollapsibleCard(
      headerKey: const Key('auto_cron_card'),
      title: l10n.opsScheduledCronJobs,
      summaryText: l10n.opsJobSCustomCommandsRun(vm.cronJobs.length.toString()),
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
                l10n.opsNoCustomCronJobsConfigured,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...vm.cronJobs.map((job) => _buildCronJobRow(context, vm, job, policy)),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const Key('cron_add_btn'),
              onPressed: !canCreateCron
                  ? null
                  : () => CronJobEditorSheet.show(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l10n.opsAddCronJob),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCronJobRow(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
    CronJobFullDto job,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canUpdateCron = policy.canWrite(const ['cronjob.update']);
    final canRunCron = policy.canWrite(const ['cronjob.run']);
    final canDeleteCron = policy.canWrite(const ['cronjob.delete']);
    return PoolDeckCollapsibleRow(
      rowKey: Key('cron_row_${job.id}'),
      title: job.displayTitle,
      summaryHint: '${l10n.resolveMessage(job.schedule.summaryMessage)} · ${job.user}',
      statusLabel: job.enabled ? null : l10n.opsPaused,
      icon: Icons.terminal_rounded,
      accentColor:
          job.enabled ? colors.healthy : theme.colorScheme.onSurfaceVariant,
      dimmed: !job.enabled,
      inlineTrailingActions: [
        Tooltip(
          message: job.enabled ? l10n.opsPauseCronJob : l10n.opsEnableCronJob,
          child: Switch(
            key: Key('cron_inline_toggle_${job.id}'),
            value: job.enabled,
            onChanged: (!canUpdateCron || vm.isBusy)
                ? null
                : (v) => _toggleCronEnabled(vm, job, v),
          ),
        ),
        IconButton(
          key: Key('cron_inline_run_${job.id}'),
          tooltip: l10n.opsRunNow,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          visualDensity: VisualDensity.compact,
          onPressed: (!canRunCron || vm.isBusy)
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
              style:
                  theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              SoftBadgePill(
                label: l10n.opsUser(job.user),
                color: theme.colorScheme.secondary,
              ),
              SoftBadgePill(
                label: job.stdout ? l10n.opsHideStdout : l10n.opsMailStdout,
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
                onPressed: (!canRunCron || vm.isBusy)
                    ? null
                    : () => _runCronJob(vm, job),
                icon: const Icon(Icons.play_arrow_rounded, size: 17),
                label: Text(l10n.opsRunNow),
              ),
              OutlinedButton.icon(
                key: Key('cron_edit_btn_${job.id}'),
                onPressed: !canUpdateCron
                    ? null
                    : () => CronJobEditorSheet.show(context, existing: job),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(l10n.acctEdit),
              ),
              TextButton.icon(
                key: Key('cron_delete_btn_${job.id}'),
                style:
                    TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                onPressed: (!canDeleteCron || vm.isBusy)
                    ? null
                    : () => _deleteCronJob(vm, job),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(l10n.acctDeleteAction),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInitScriptsCard(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final canCreateInit = policy.canWrite(const ['initshutdownscript.create']);
    return PoolDeckCollapsibleCard(
      headerKey: const Key('auto_init_card'),
      title: l10n.opsInitShutdownScripts,
      summaryText: l10n.opsScriptSPreinitPostinitShutdown(
        vm.initScripts.length.toString(),
      ),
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
                l10n.opsNoInitOrShutdownScripts,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...vm.initScripts
                .map((s) => _buildInitScriptRow(context, vm, s, policy)),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const Key('init_add_btn'),
              onPressed: !canCreateInit
                  ? null
                  : () => InitScriptEditorSheet.show(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l10n.opsAddInitShutdownScript),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInitScriptRow(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
    InitShutdownScriptFullDto script,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canUpdateInit = policy.canWrite(const ['initshutdownscript.update']);
    final canDeleteInit = policy.canWrite(const ['initshutdownscript.delete']);
    final phaseLabel = switch (script.when) {
      'PREINIT' => l10n.opsPreinit,
      'SHUTDOWN' => l10n.opsShutdown,
      _ => l10n.opsPostinit,
    };
    final phaseColor = switch (script.when) {
      'PREINIT' => colors.attention,
      'SHUTDOWN' => colors.critical,
      _ => colors.healthy,
    };
    final bodyText = script.type == 'SCRIPT' ? script.script : script.command;
    return PoolDeckCollapsibleRow(
      rowKey: Key('init_script_row_${script.id}'),
      title: script.displayTitle,
      summaryHint: bodyText,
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
              bodyText,
              style:
                  theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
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
                label: l10n.opsTimeoutS(script.timeout.toString()),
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
                onPressed: !canUpdateInit
                    ? null
                    : () => InitScriptEditorSheet.show(
                          context,
                          existing: script,
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(l10n.acctEdit),
              ),
              TextButton.icon(
                key: Key('init_delete_btn_${script.id}'),
                style:
                    TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                onPressed: (!canDeleteInit || vm.isBusy)
                    ? null
                    : () => _deleteInitScript(vm, script),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(l10n.acctDeleteAction),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBootEnvironmentsCard(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canBootScrub = policy.canWrite(const ['boot.scrub']);
    final bootPool = vm.bootPoolState;
    return PoolDeckCollapsibleCard(
      headerKey: const Key('auto_boot_card'),
      title: l10n.opsBootEnvironmentsBootPool,
      summaryText: l10n.opsBootSnapshotSForInstant(
        bootPool.name,
        bootPool.status,
        vm.bootEnvs.length.toString(),
      ),
      leadingIcon: Icons.history_toggle_off_rounded,
      accentColor: colors.neutralBadge,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                      color:
                          bootPool.healthy ? colors.healthy : colors.attention,
                    ),
                    Text(
                      '${bootPool.name} · ${bootPool.status}',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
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
                  onPressed: (!canBootScrub || vm.isBusy)
                      ? null
                      : () => _scrubBootPool(vm),
                  icon: const Icon(Icons.health_and_safety_outlined, size: 17),
                  label: Text(l10n.opsScrubBootPool),
                ),
              ],
            ),
          ),
          ...vm.bootEnvs
              .map((env) => _buildBootEnvRow(context, vm, env, policy)),
        ],
      ),
    );
  }

  Widget _buildBootEnvRow(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto env,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canActivate = policy.canWrite(const ['boot.environment.activate']);
    final canKeep = policy.canWrite(const ['boot.environment.keep']);
    final canClone = policy.canWrite(const ['boot.environment.clone']);
    final canDestroy = policy.canWrite(const ['boot.environment.destroy']);
    final badgeText = env.active
        ? l10n.opsActive
        : (env.activated
            ? l10n.opsOnReboot
            : (env.keep ? l10n.opsKept : l10n.opsHistory));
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
                SoftBadgePill(label: l10n.opsActiveNow, color: colors.healthy),
              if (env.activated)
                SoftBadgePill(
                  label: l10n.opsNextReboot,
                  color: theme.colorScheme.primary,
                ),
              if (env.keep)
                SoftBadgePill(
                  label: l10n.opsProtectedKeep,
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
                  onPressed: (!canActivate || vm.isBusy)
                      ? null
                      : () => _activateBootEnv(vm, env),
                  icon: const Icon(Icons.restart_alt_rounded, size: 17),
                  label: Text(l10n.opsActivateOnReboot),
                ),
              OutlinedButton.icon(
                key: Key('boot_env_keep_${env.id}'),
                onPressed: (!canKeep || vm.isBusy)
                    ? null
                    : () => _toggleBootEnvKeep(vm, env),
                icon: Icon(
                  env.keep ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                  size: 16,
                ),
                label: Text(env.keep ? l10n.opsUnlock : l10n.opsKeepLock),
              ),
              OutlinedButton.icon(
                key: Key('boot_env_clone_${env.id}'),
                onPressed: (!canClone || vm.isBusy)
                    ? null
                    : () => _cloneBootEnv(vm, env),
                icon: const Icon(Icons.copy_all_rounded, size: 16),
                label: Text(l10n.opsClone),
              ),
              Tooltip(
                message: env.canSafelyDelete
                    ? l10n.opsDeleteHistoricalBootEnvironment
                    : l10n.opsActiveNextBootOrKept,
                child: TextButton.icon(
                  key: Key('boot_env_destroy_${env.id}'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed:
                      (!env.canSafelyDelete || !canDestroy || vm.isBusy)
                          ? null
                          : () => _destroyBootEnv(vm, env),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(l10n.acctDeleteAction),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

