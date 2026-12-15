part of 'automation_and_boot_view.dart';

extension _AutomationAndBootActions on _AutomationAndBootViewState {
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
      successMessage: AppLocalizations.of(context).opsTriggeredCronJob((job.displayTitle).toString()),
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
      successMessage: enabled
          ? AppLocalizations.of(context).cronJobEnabledToast(job.displayTitle)
          : AppLocalizations.of(context).cronJobPausedToast(job.displayTitle),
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
      successMessage: AppLocalizations.of(context).opsDeletedCronJob((job.displayTitle).toString()),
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
      successMessage: AppLocalizations.of(context).opsDeletedInitShutdownScript((script.displayTitle).toString()),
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
      successMessage: AppLocalizations.of(context).opsSetAsNextBootEnvironment((env.realname).toString()),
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
      successMessage: (nextKeep ? (AppLocalizations.of(context).opsLockedAgainstPruning((env.realname).toString())) : (AppLocalizations.of(context).opsUnlocked((env.realname).toString()))),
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
          AppLocalizations.of(context).opsCloneBootEnvironment((source.realname).toString()),
        ),
        content: TextField(
          key: const Key('boot_env_clone_name_field'),
          controller: ctrl,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).opsNewBootEnvironmentName,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(AppLocalizations.of(context).tofuCancel),
          ),
          FilledButton(
            key: const Key('boot_env_clone_confirm_btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(ctrl.text.trim()),
            child: Text(AppLocalizations.of(context).vaultContinue),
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
      successMessage: AppLocalizations.of(context).opsClonedBootEnvironment((targetName).toString()),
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
      successMessage: AppLocalizations.of(context).opsDeletedBootEnvironment((env.realname).toString()),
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
      successMessage: AppLocalizations.of(context).opsStartedBootPoolIntegrityScrub,
    );
  }

}
