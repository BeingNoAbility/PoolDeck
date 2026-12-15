import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';

part 'automation_and_boot_actions.dart';
part 'automation_and_boot_editors.dart';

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

  @override
  Widget build(BuildContext context) {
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
                      child: Text(AppLocalizations.of(context).opsRetry),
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
                    label: AppLocalizations.of(context).opsCronJobs((vm.cronJobs.length).toString()),
                    color: theme.colorScheme.primary,
                  ),
                  SoftBadgePill(
                    label: AppLocalizations.of(context).opsInitScripts((vm.initScripts.length).toString()),
                    color: theme.colorScheme.secondary,
                  ),
                  SoftBadgePill(
                    label: AppLocalizations.of(context).opsBootEnvs((vm.bootEnvs.length).toString()),
                    color: colors.neutralBadge,
                  ),
                  SoftBadgePill(
                    label: '${bootPool.name} ${bootPool.status}',
                    color: bootPool.healthy ? colors.healthy : colors.attention,
                  ),
                ],
              ),
              IconButton.outlined(
                tooltip: AppLocalizations.of(context).opsRefreshAutomationBoot,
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
          title: AppLocalizations.of(context).opsScheduledCronJobs,
          summaryText: AppLocalizations.of(context).opsJobSCustomCommandsRun((vm.cronJobs.length).toString()),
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
                    AppLocalizations.of(context).opsNoCustomCronJobsConfigured,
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
                        '${AppLocalizations.of(context).resolveMessage(job.schedule.summaryMessage)} · ${job.user}',
                    statusLabel: job.enabled
                        ? null
                        : (AppLocalizations.of(context).opsPaused),
                    icon: Icons.terminal_rounded,
                    accentColor: job.enabled
                        ? colors.healthy
                        : theme.colorScheme.onSurfaceVariant,
                    dimmed: !job.enabled,
                    inlineTrailingActions: [
                      Tooltip(
                        message: job.enabled
                            ? (AppLocalizations.of(context).opsPauseCronJob)
                            : (AppLocalizations.of(context).opsEnableCronJob),
                        child: Switch(
                          key: Key('cron_inline_toggle_${job.id}'),
                          value: job.enabled,
                          onChanged: (vm.isReadOnlySession || vm.isBusy)
                              ? null
                              : (v) => _toggleCronEnabled(vm, job, v),
                        ),
                      ),
                      IconButton(
                        key: Key('cron_inline_run_${job.id}'),
                        tooltip: AppLocalizations.of(context).opsRunNow,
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
                              label: AppLocalizations.of(context).opsUser((job.user).toString()),
                              color: theme.colorScheme.secondary,
                            ),
                            SoftBadgePill(
                              label: job.stdout
                                  ? (AppLocalizations.of(context).opsHideStdout)
                                  : (AppLocalizations.of(context).opsMailStdout),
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
                              label: Text(AppLocalizations.of(context).opsRunNow),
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
                              label: Text(AppLocalizations.of(context).acctEdit),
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
                              label: Text(AppLocalizations.of(context).acctDeletef6fd),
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
                  label: Text(AppLocalizations.of(context).opsAddCronJob),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Init / Shutdown Scripts Card (`initshutdownscript.*`)
        PoolDeckCollapsibleCard(
          headerKey: const Key('auto_init_card'),
          title: AppLocalizations.of(context).opsInitShutdownScripts,
          summaryText: AppLocalizations.of(context).opsScriptSPreinitPostinitShutdown((vm.initScripts.length).toString()),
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
                    AppLocalizations.of(context).opsNoInitOrShutdownScripts,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ...vm.initScripts.map((script) {
                  final phaseLabel = switch (script.when) {
                    'PREINIT' => AppLocalizations.of(context).opsPreinit,
                    'SHUTDOWN' => AppLocalizations.of(context).opsShutdown,
                    _ => AppLocalizations.of(context).opsPostinit,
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
                              label: AppLocalizations.of(context).opsTimeoutS((script.timeout).toString()),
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
                              label: Text(AppLocalizations.of(context).acctEdit),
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
                              label: Text(AppLocalizations.of(context).acctDeletef6fd),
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
                  label: Text(AppLocalizations.of(context).opsAddInitShutdownScript),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Boot Environments & Boot Pool Scrub Card (`boot.environment.*` + `boot.scrub`)
        PoolDeckCollapsibleCard(
          headerKey: const Key('auto_boot_card'),
          title: AppLocalizations.of(context).opsBootEnvironmentsBootPool,
          summaryText: AppLocalizations.of(context).opsBootSnapshotSForInstant((bootPool.name).toString(), (bootPool.status).toString(), (vm.bootEnvs.length).toString()),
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
                      label: Text(AppLocalizations.of(context).opsScrubBootPool),
                    ),
                  ],
                ),
              ),

              // Boot Environments List
              ...vm.bootEnvs.map((env) {
                final badgeText = env.active
                    ? (AppLocalizations.of(context).opsActive)
                    : (env.activated
                        ? (AppLocalizations.of(context).opsOnReboot)
                        : (env.keep ? (AppLocalizations.of(context).opsKept) : (AppLocalizations.of(context).opsHistory)));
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
                              label: AppLocalizations.of(context).opsActiveNow,
                              color: colors.healthy,
                            ),
                          if (env.activated)
                            SoftBadgePill(
                              label: AppLocalizations.of(context).opsNextReboot,
                              color: theme.colorScheme.primary,
                            ),
                          if (env.keep)
                            SoftBadgePill(
                              label: AppLocalizations.of(context).opsProtectedKeep,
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
                              label: Text(AppLocalizations.of(context).opsActivateOnReboot),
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
                                  ? (AppLocalizations.of(context).opsUnlock)
                                  : (AppLocalizations.of(context).opsKeepLock),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: Key('boot_env_clone_${env.id}'),
                            onPressed: (vm.isReadOnlySession || vm.isBusy)
                                ? null
                                : () => _cloneBootEnv(vm, env),
                            icon: const Icon(Icons.copy_all_rounded, size: 16),
                            label: Text(AppLocalizations.of(context).opsClone),
                          ),
                          Tooltip(
                            message: env.canSafelyDelete
                                ? (AppLocalizations.of(context).opsDeleteHistoricalBootEnvironment)
                                : (AppLocalizations.of(context).opsActiveNextBootOrKept),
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
                              label: Text(AppLocalizations.of(context).acctDeletef6fd),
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

