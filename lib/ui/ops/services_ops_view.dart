import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<SystemOpsViewModel>().loadServices();
      }
    });
  }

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

  String _configBrief(SystemOpsViewModel vm, String svc, bool isZh) {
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
        return '${vm.smbConfig.workgroup} • Apple:${vm.smbConfig.appleExtensions ? 'ON' : 'OFF'} • Multi:${vm.smbConfig.multichannel ? 'ON' : 'OFF'}';
      case 'nfs':
        return '${vm.nfsConfig.protocols.join('/')} • NonRoot:${vm.nfsConfig.allowNonRoot ? 'ON' : 'OFF'}';
      case 'ftp':
        return 'Port ${vm.ftpConfig.port} • TLS:${vm.ftpConfig.tls ? 'ON' : 'OFF'}';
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planToggleService(service: svc, start: start, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      riskTier: start ? OperationRiskTier.low : OperationRiskTier.medium,
      action: () => vm.executeToggleService(
        serviceName: svc.service,
        start: start,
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
    final theme = Theme.of(context);
    try {
      await vm.executeSetServiceAutostart(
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
          content: Text('$e'),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planRestartService(service: svc, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeRestartService(svc.service),
      successMessage: AppLocalizations.of(context).opsServiceRestarted((svc.service).toString()),
    );
  }

  Widget _buildServiceRow(
    BuildContext context,
    SystemOpsViewModel vm,
    ServiceStatusDto svc,
    bool isZh,
    bool showTech,
  ) {
    final colors = context.semanticColors;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final meta = _metaFor(svc.service, l10n);
    final brief = _configBrief(vm, svc.service, isZh);
    final title = showTech ? '${meta.title} (${svc.service})' : meta.title;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PoolDeckCollapsibleRow(
        rowKey: Key('service_row_${svc.service}'),
        title: title,
        icon: meta.icon,
        accentColor: svc.isRunning ? colors.healthy : theme.colorScheme.outline,
        statusLabel: svc.isRunning
            ? (AppLocalizations.of(context).auditCheckRunning)
            : (AppLocalizations.of(context).auditCheckStopped),
        summaryHint: svc.enabled
            ? (AppLocalizations.of(context).opsAutostart)
            : (AppLocalizations.of(context).opsManual),
        inlineTrailingActions: showTech
            ? [
                Tooltip(
                  message: svc.isRunning
                      ? (AppLocalizations.of(context).opsStopService)
                      : (AppLocalizations.of(context).opsStartService),
                  child: Switch(
                    key: Key('service_inline_run_${svc.service}'),
                    value: svc.isRunning,
                    onChanged: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : (v) => _toggleService(context, vm, svc, v),
                  ),
                ),
                IconButton(
                  key: Key('service_inline_autostart_${svc.service}'),
                  tooltip: svc.enabled
                      ? (AppLocalizations.of(context).opsAutostartOnTapToTurn)
                      : (AppLocalizations.of(context).opsAutostartOffTapToTurn),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 28, height: 28),
                  visualDensity: VisualDensity.compact,
                  onPressed: (vm.isReadOnlySession || vm.isBusy)
                      ? null
                      : () => _setAutostart(context, vm, svc, !svc.enabled),
                  icon: Icon(
                    Icons.autorenew_rounded,
                    size: 16,
                    color: svc.enabled
                        ? colors.healthy
                        : theme.colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.55),
                  ),
                ),
                if (svc.isRunning)
                  IconButton(
                    key: Key('service_inline_restart_${svc.service}'),
                    tooltip: AppLocalizations.of(context).opsRestart,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 28, height: 28),
                    visualDensity: VisualDensity.compact,
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _restartService(context, vm, svc),
                    icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  ),
                if (_hasNativeConfig(svc.service))
                  IconButton(
                    key: Key('service_inline_config_${svc.service}'),
                    tooltip: AppLocalizations.of(context).opsConfigure279,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 28, height: 28),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _openConfigSheet(context, svc.service),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                  ),
              ]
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
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                key: Key('service_autostart_${svc.service}'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(AppLocalizations.of(context).opsStartAutomaticallyAtBoot),
                value: svc.enabled,
                onChanged: (vm.isReadOnlySession || vm.isBusy)
                    ? null
                    : (v) => _setAutostart(context, vm, svc, v),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (svc.isRunning)
                  OutlinedButton.icon(
                    key: Key('service_stop_${svc.service}'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _toggleService(context, vm, svc, false),
                    icon: const Icon(Icons.stop_circle_outlined, size: 16),
                    label: Text(AppLocalizations.of(context).appsStopAction),
                  )
                else
                  FilledButton.tonalIcon(
                    key: Key('service_start_${svc.service}'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _toggleService(context, vm, svc, true),
                    icon: const Icon(Icons.play_arrow_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).appsStartAction),
                  ),
                if (svc.isRunning)
                  OutlinedButton.icon(
                    key: Key('service_restart_${svc.service}'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _restartService(context, vm, svc),
                    icon: const Icon(Icons.restart_alt_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).appWizRestart),
                  ),
                if (_hasNativeConfig(svc.service))
                  FilledButton.icon(
                    key: Key('service_config_${svc.service}'),
                    onPressed: () => _openConfigSheet(context, svc.service),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).opsConfigure279),
                  )
                else if (svc.service == 'iscsitarget' || svc.service == 'nvmet')
                  OutlinedButton.icon(
                    onPressed: () =>
                        context.read<DashboardViewModel>().openNativeWebUi(),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).opsConfigureInWebui),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 80),
      children: [
        if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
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
          _buildServiceRow(context, vm, svc, isZh, prefs.isProMode),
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
                    isZh,
                    prefs.isProMode,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
