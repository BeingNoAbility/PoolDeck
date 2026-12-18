part of 'automation_and_boot_view.dart';

extension _AutomationAndBootActions on _AutomationAndBootViewState {
  Future<void> _runCronJob(
    NetworkAndAutomationViewModel vm,
    CronJobFullDto job,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.runCronJobOp(job: job),
      riskTier: OperationRiskTier.low,
      execute: (op) => vm.executeOperation(op),
      successMessage:
          AppLocalizations.of(context).opsTriggeredCronJob(job.displayTitle),
    );
  }

  Future<void> _toggleCronEnabled(
    NetworkAndAutomationViewModel vm,
    CronJobFullDto job,
    bool enabled,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.saveCronJobOp(
        jobId: job.id,
        payload: {'enabled': enabled},
      ),
      riskTier: OperationRiskTier.low,
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage: enabled
          ? AppLocalizations.of(context).cronJobEnabledToast(job.displayTitle)
          : AppLocalizations.of(context).cronJobPausedToast(job.displayTitle),
    );
  }

  Future<void> _deleteCronJob(
    NetworkAndAutomationViewModel vm,
    CronJobFullDto job,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.deleteCronJobOp(job: job),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage:
          AppLocalizations.of(context).opsDeletedCronJob(job.displayTitle),
    );
  }

  Future<void> _deleteInitScript(
    NetworkAndAutomationViewModel vm,
    InitShutdownScriptFullDto script,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.deleteInitScriptOp(script: script),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage: AppLocalizations.of(context)
          .opsDeletedInitShutdownScript(script.displayTitle),
    );
  }

  Future<void> _activateBootEnv(
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto env,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.activateBootEnvOp(env: env),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage: AppLocalizations.of(context)
          .opsSetAsNextBootEnvironment(env.realname),
    );
  }

  Future<void> _toggleBootEnvKeep(
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto env,
  ) async {
    final nextKeep = !env.keep;
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.setBootEnvKeepOp(env: env, keep: nextKeep),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage: nextKeep
          ? AppLocalizations.of(context).opsLockedAgainstPruning(env.realname)
          : AppLocalizations.of(context).opsUnlocked(env.realname),
    );
  }

  Future<void> _cloneBootEnv(
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto source,
  ) async {
    final l10n = AppLocalizations.of(context);
    final targetName = await showPoolDeckInputDialog(
      context: context,
      title: l10n.opsCloneBootEnvironment(source.realname),
      labelText: l10n.opsNewBootEnvironmentName,
      initialValue: '${source.realname}-backup',
      fieldKey: const Key('boot_env_clone_name_field'),
      confirmButtonKey: const Key('boot_env_clone_confirm_btn'),
      confirmLabel: l10n.vaultContinue,
    );
    if (targetName == null || targetName.isEmpty || !mounted) return;

    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.cloneBootEnvOp(
        source: source,
        targetName: targetName,
      ),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage:
          AppLocalizations.of(context).opsClonedBootEnvironment(targetName),
    );
  }

  Future<void> _destroyBootEnv(
    NetworkAndAutomationViewModel vm,
    BootEnvironmentDto env,
  ) async {
    if (!env.canSafelyDelete) return;
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.destroyBootEnvOp(env: env),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage:
          AppLocalizations.of(context).opsDeletedBootEnvironment(env.realname),
    );
  }

  Future<void> _scrubBootPool(NetworkAndAutomationViewModel vm) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.scrubBootPoolOp(),
      execute: (op) => vm.executeOperation(op, reloadAutomation: true),
      successMessage:
          AppLocalizations.of(context).opsStartedBootPoolIntegrityScrub,
    );
  }
}
