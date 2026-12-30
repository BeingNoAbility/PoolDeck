import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/ops/service_config_sheets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// System Services Control Console:
/// - Start / Stop / Restart / Start-Automatically toggles for all TrueNAS daemons
/// - Native dual-track configuration sheets for UPS, SSH (anti-lockout), SMB, NFS, FTP
class ServicesOpsView extends StatefulWidget {
  const ServicesOpsView({super.key});

  @override
  State<ServicesOpsView> createState() => _ServicesOpsViewState();
}

class _ServicesOpsViewState extends State<ServicesOpsView> {
  static const List<String> _primaryOrder = [
    'cifs',
    'ssh',
    'ups',
    'nfs',
    'ftp',
    'iscsitarget',
    'nvmet',
  ];

  ({String title, String desc, IconData icon}) _metaFor(
    String service,
    AppLocalizations l10n,
  ) {
    return switch (service) {
      'cifs' => (
          title: l10n.svcTitleSmb,
          desc: l10n.svcDescSmb,
          icon: Icons.folder_shared_rounded,
        ),
      'ssh' => (
          title: l10n.svcTitleSsh,
          desc: l10n.svcDescSsh,
          icon: Icons.terminal_rounded,
        ),
      'ups' => (
          title: l10n.svcTitleUps,
          desc: l10n.svcDescUps,
          icon: Icons.battery_charging_full_rounded,
        ),
      'nfs' => (
          title: l10n.svcTitleNfs,
          desc: l10n.svcDescNfs,
          icon: Icons.lan_rounded,
        ),
      'ftp' => (
          title: l10n.svcTitleFtp,
          desc: l10n.svcDescFtp,
          icon: Icons.cloud_upload_outlined,
        ),
      'iscsitarget' => (
          title: l10n.svcTitleIscsi,
          desc: l10n.svcDescIscsi,
          icon: Icons.sd_storage_outlined,
        ),
      'nvmet' => (
          title: l10n.svcTitleNvmeof,
          desc: l10n.svcDescNvmeof,
          icon: Icons.memory_rounded,
        ),
      _ => (
          title: service.toUpperCase(),
          desc: l10n.svcDescGeneric,
          icon: Icons.settings_applications_outlined,
        ),
    };
  }

  bool _hasNativeConfig(String svc) =>
      const {'cifs', 'ssh', 'ups', 'nfs', 'ftp'}.contains(svc);

  void _openConfigSheet(BuildContext context, String svc) {
    switch (svc) {
      case 'ups':
        UpsConfigSheet.show(context);
      case 'ssh':
        SshConfigSheet.show(context);
      case 'cifs':
        SmbGlobalConfigSheet.show(context);
      case 'nfs':
        NfsGlobalConfigSheet.show(context);
      case 'ftp':
        FtpGlobalConfigSheet.show(context);
    }
  }

  String _configBrief(SystemOpsViewModel vm, String svc) {
    switch (svc) {
      case 'ups':
        return vm.upsConfig.configured
            ? '${vm.upsConfig.mode} • ${vm.upsConfig.driver.isEmpty ? vm.upsConfig.remoteHost : vm.upsConfig.driver} • ${vm.upsConfig.shutdownMode}'
            : (AppLocalizations.of(context).opsNotConfigured);
      case 'ssh':
        final l10n = AppLocalizations.of(context);
        return l10n.svcSshConfigBrief(
          '${vm.sshConfig.tcpPort}',
          vm.sshConfig.passwordAuth ? l10n.opsOn : l10n.statusOff,
          vm.sshConfig.rootLogin ? l10n.opsOn : l10n.statusOff,
        );
      case 'cifs':
        final l10n = AppLocalizations.of(context);
        return '${vm.smbConfig.workgroup} • ${l10n.svcSmbBrief(vm.smbConfig.appleExtensions ? l10n.opsOn : l10n.statusOff, vm.smbConfig.multichannel ? l10n.opsOn : l10n.statusOff)}';
      case 'nfs':
        final l10n = AppLocalizations.of(context);
        return '${vm.nfsConfig.protocols.join('/')} • ${l10n.svcNfsBrief(vm.nfsConfig.allowNonRoot ? l10n.opsOn : l10n.statusOff)}';
      case 'ftp':
        final l10n = AppLocalizations.of(context);
        return l10n.svcFtpBrief(
          '${vm.ftpConfig.port}',
          vm.ftpConfig.tls ? l10n.opsOn : l10n.statusOff,
        );
      default:
        return '';
    }
  }

  Future<void> _toggleService(
    BuildContext context,
    SystemOpsViewModel vm,
    ServiceStatusDto svc,
    bool start,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.toggleServiceOp(service: svc, start: start),
      riskTier: start ? OperationRiskTier.low : OperationRiskTier.medium,
      execute: (op) => vm.executeOperation(
        op,
        reloadServices: true,
        refreshDashboard: true,
      ),
      successMessage: start
          ? AppLocalizations.of(context).svcToggleStarted(svc.service)
          : AppLocalizations.of(context).svcToggleStopped(svc.service),
    );
  }

  Future<void> _setAutostart(
    BuildContext context,
    SystemOpsViewModel vm,
    ServiceStatusDto svc,
    bool enable,
  ) async {
    final decision = SessionAccessPolicy.of(context, listen: false)
        .evaluateWrite(requiredMethods: const ['service.update']);
    if (decision.isLocked) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            decision.localizedBannerMessage(AppLocalizations.of(context)),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final theme = Theme.of(context);
    try {
      await vm.setServiceAutostart(
        service: svc,
        enable: enable,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enable
                ? AppLocalizations.of(context).svcAutostartOn(svc.service)
                : AppLocalizations.of(context).svcAutostartOff(svc.service),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).formatUserError(e)),
          backgroundColor: theme.colorScheme.error,
        ),
      );
    }
  }

  Future<void> _restartService(
    BuildContext context,
    SystemOpsViewModel vm,
    ServiceStatusDto svc,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.restartServiceOp(service: svc),
      execute: (op) => vm.executeOperation(op, reloadServices: true),
      successMessage:
          AppLocalizations.of(context).opsServiceRestarted(svc.service),
    );
  }

  Widget _buildServiceRow(
    BuildContext context,
    SystemOpsViewModel vm,
    ServiceStatusDto svc,
    bool showTech,
  ) {
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final meta = _metaFor(svc.service, l10n);
    final brief = _configBrief(vm, svc.service);
    final policy = SessionAccessPolicy.of(context);
    final canUpdateService = policy.canWrite(const ['service.update']);
    final title = showTech ? '${meta.title} (${svc.service})' : meta.title;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PoolDeckCollapsibleRow(
        rowKey: Key('service_row_${svc.service}'),
        title: title,
        icon: meta.icon,
        accentColor: svc.isRunning ? colors.healthy : colors.neutralBadge,
        statusLabel: svc.isRunning
            ? l10n.auditCheckRunning
            : l10n.auditCheckStopped,
        summaryHint: svc.enabled ? l10n.opsAutostart : l10n.opsManual,
        inlineTrailingActions: showTech
            ? _buildServiceInlineActions(context, l10n, vm, svc, policy)
            : const [],
        expandedBody: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              meta.desc,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (brief.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                brief,
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 10),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                key: Key('service_autostart_${svc.service}'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.opsStartAutomaticallyAtBoot),
                value: svc.enabled,
                onChanged: (!canUpdateService || vm.isBusy)
                    ? null
                    : (v) => _setAutostart(context, vm, svc, v),
              ),
            ),
            const SizedBox(height: 6),
            _buildServiceExpandedActions(context, l10n, vm, svc, policy),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildServiceInlineActions(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
    ServiceStatusDto svc,
    SessionAccessPolicy policy,
  ) {
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final canControl = policy.canWrite(const ['service.control']);
    final canUpdate = policy.canWrite(const ['service.update']);
    return [
      Tooltip(
        message: svc.isRunning ? l10n.opsStopService : l10n.opsStartService,
        child: Switch(
          key: Key('service_inline_run_${svc.service}'),
          value: svc.isRunning,
          onChanged: (!canControl || vm.isBusy)
              ? null
              : (v) => _toggleService(context, vm, svc, v),
        ),
      ),
      IconButton(
        key: Key('service_inline_autostart_${svc.service}'),
        color: svc.enabled
            ? colors.healthy
            : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
        tooltip: svc.enabled
            ? l10n.opsAutostartOnTapToTurn
            : l10n.opsAutostartOffTapToTurn,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 28, height: 28),
        visualDensity: VisualDensity.compact,
        onPressed: (!canUpdate || vm.isBusy)
            ? null
            : () => _setAutostart(context, vm, svc, !svc.enabled),
        icon: const Icon(Icons.autorenew_rounded, size: 16),
      ),
      if (svc.isRunning)
        IconButton(
          key: Key('service_inline_restart_${svc.service}'),
          tooltip: l10n.opsRestart,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          visualDensity: VisualDensity.compact,
          onPressed: (!canControl || vm.isBusy)
              ? null
              : () => _restartService(context, vm, svc),
          icon: const Icon(Icons.restart_alt_rounded, size: 16),
        ),
      if (_hasNativeConfig(svc.service))
        IconButton(
          key: Key('service_inline_config_${svc.service}'),
          tooltip: l10n.opsConfigureParams,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          visualDensity: VisualDensity.compact,
          onPressed: () => _openConfigSheet(context, svc.service),
          icon: const Icon(Icons.tune_rounded, size: 16),
        ),
    ];
  }

  Widget _buildServiceExpandedActions(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
    ServiceStatusDto svc,
    SessionAccessPolicy policy,
  ) {
    final canControl = policy.canWrite(const ['service.control']);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (svc.isRunning)
          OutlinedButton.icon(
            key: Key('service_stop_${svc.service}'),
            onPressed: (!canControl || vm.isBusy)
                ? null
                : () => _toggleService(context, vm, svc, false),
            icon: const Icon(Icons.stop_circle_outlined, size: 16),
            label: Text(l10n.appsStopAction),
          )
        else
          FilledButton.tonalIcon(
            key: Key('service_start_${svc.service}'),
            onPressed: (!canControl || vm.isBusy)
                ? null
                : () => _toggleService(context, vm, svc, true),
            icon: const Icon(Icons.play_arrow_rounded, size: 16),
            label: Text(l10n.appsStartAction),
          ),
        if (svc.isRunning)
          OutlinedButton.icon(
            key: Key('service_restart_${svc.service}'),
            onPressed: (!canControl || vm.isBusy)
                ? null
                : () => _restartService(context, vm, svc),
            icon: const Icon(Icons.restart_alt_rounded, size: 16),
            label: Text(l10n.appWizRestart),
          ),
        if (_hasNativeConfig(svc.service))
          FilledButton.icon(
            key: Key('service_config_${svc.service}'),
            onPressed: () => _openConfigSheet(context, svc.service),
            icon: const Icon(Icons.tune_rounded, size: 16),
            label: Text(l10n.opsConfigureParams),
          )
        else if (svc.service == 'iscsitarget' || svc.service == 'nvmet')
          OutlinedButton.icon(
            onPressed: () =>
                context.read<DashboardViewModel>().openNativeWebUi(),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(l10n.opsConfigureInWebui),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SystemOpsViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    final byName = {for (final s in vm.services) s.service: s};
    final primaryServices = <ServiceStatusDto>[
      for (final name in _primaryOrder)
        if (byName.containsKey(name)) byName[name]!,
    ];
    final otherServices = vm.services
        .where((s) => !_primaryOrder.contains(s.service))
        .toList(growable: false);

    final runningCount = vm.services.where((s) => s.isRunning).length;
    final autostartCount = vm.services.where((s) => s.enabled).length;

    final serviceDecision = SessionAccessPolicy.of(context).evaluateWrite(
      requiredMethods: const [
        'service.control',
        'service.update',
      ],
    );

    return SessionScopedLoader<SystemOpsViewModel>(
      shouldLoad: (v) => !v.servicesLoaded && !v.loadingServices,
      onLoad: (_, v) => unawaited(v.loadServices()),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        80 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (serviceDecision.isLocked)
          OpsReadOnlyNoticeBanner(decision: serviceDecision),
        if (vm.loadingServices && !vm.servicesLoaded)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              AppLocalizations.of(context).opsLoadingTruenasSystemServices,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        Card(
          key: const Key('services_summary_card'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.miscellaneous_services_rounded, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocalizations.of(context).opsTruenasSystemServices,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppLocalizations.of(context).opsRunningAutostart((runningCount).toString(), (vm.services.length).toString(), (autostartCount).toString()),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: AppLocalizations.of(context).actRefresh,
                  onPressed: vm.loadingServices
                      ? null
                      : () => vm.loadServices(force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final svc in primaryServices)
          _buildServiceRow(context, vm, svc, prefs.isProMode),
        if (otherServices.isNotEmpty) ...[
          const SizedBox(height: 8),
          PoolDeckCollapsibleCard(
            key: const Key('services_other_group_card'),
            leadingIcon: Icons.apps_outage_outlined,
            title: AppLocalizations.of(context).opsMoreBackgroundServices,
            summaryText: AppLocalizations.of(context).opsAuxiliarySystemDaemonS((otherServices.length).toString()),
            trailingBadge: SoftBadgePill(
              label: '${otherServices.length}',
              color: colors.neutralBadge,
            ),
            initiallyExpanded: false,
            child: Column(
              children: [
                for (final svc in otherServices)
                  _buildServiceRow(
                    context,
                    vm,
                    svc,
                    prefs.isProMode,
                  ),
              ],
            ),
          ),
        ],
      ],
      ),
    );
  }
}
