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

  ({String titleZh, String titleEn, String descZh, String descEn, IconData icon})
      _metaFor(String service) {
    return switch (service) {
      'cifs' => (
          titleZh: 'SMB 文件共享',
          titleEn: 'SMB File Sharing',
          descZh: 'Windows / macOS / 手机局域网共享访问',
          descEn: 'Windows / macOS / LAN file sharing',
          icon: Icons.folder_shared_rounded,
        ),
      'ssh' => (
          titleZh: 'SSH 远程终端',
          titleEn: 'SSH Secure Shell',
          descZh: '命令行运维与 SFTP 传输（建议禁用密码登录）',
          descEn: 'Remote shell & SFTP (key-only recommended)',
          icon: Icons.terminal_rounded,
        ),
      'ups' => (
          titleZh: 'UPS 断电保护',
          titleEn: 'UPS Power Protection',
          descZh: '市电停电时自动安全刷盘关机，守护 ZFS 阵列',
          descEn: 'Clean auto-shutdown on battery power outages',
          icon: Icons.battery_charging_full_rounded,
        ),
      'nfs' => (
          titleZh: 'NFS 网络文件系统',
          titleEn: 'NFS File Sharing',
          descZh: 'Linux / Proxmox / K8s / 影音播放器高速挂载',
          descEn: 'High-speed Linux / Proxmox / media mounts',
          icon: Icons.lan_rounded,
        ),
      'ftp' => (
          titleZh: 'FTP 文件传输',
          titleEn: 'FTP File Transfer',
          descZh: '传统 FTP / FTPS 传输服务（局域网按需启用）',
          descEn: 'Legacy FTP / FTPS transfer daemon',
          icon: Icons.cloud_upload_outlined,
        ),
      'iscsitarget' => (
          titleZh: 'iSCSI 块存储目标',
          titleEn: 'iSCSI Block Target',
          descZh: 'SAN 块级存储共享（完整向导规划于高阶版本）',
          descEn: 'SAN block target (advanced wizard planned)',
          icon: Icons.sd_storage_outlined,
        ),
      'nvmet' => (
          titleZh: 'NVMe-oF 块存储',
          titleEn: 'NVMe-oF Target',
          descZh: '高速 NVMe 网络块存储（NVMe-oF）',
          descEn: 'High-speed NVMe over Fabrics target',
          icon: Icons.memory_rounded,
        ),
      _ => (
          titleZh: service.toUpperCase(),
          titleEn: service.toUpperCase(),
          descZh: 'TrueNAS 系统守护服务',
          descEn: 'TrueNAS system service',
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
            : (isZh ? '未配置驱动或从机' : 'Not configured');
      case 'ssh':
        return isZh
            ? '端口 ${vm.sshConfig.tcpPort} · 密码登录:${vm.sshConfig.passwordAuth ? '开' : '关'} · Root:${vm.sshConfig.rootLogin ? '开' : '关'}'
            : 'Port ${vm.sshConfig.tcpPort} • Pass:${vm.sshConfig.passwordAuth ? 'ON' : 'OFF'} • Root:${vm.sshConfig.rootLogin ? 'ON' : 'OFF'}';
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
      successMessage: isZh
          ? '服务「${svc.service}」已${start ? '启动' : '停止'}。'
          : 'Service "${svc.service}" ${start ? 'started' : 'stopped'}.',
    );
  }

  Future<void> _setAutostart(
    BuildContext context,
    SystemOpsViewModel vm,
    ServiceStatusDto svc,
    bool enable,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
            isZh
                ? '已将「${svc.service}」开机自启设为 ${enable ? '开启' : '关闭'}。'
                : 'Set "${svc.service}" autostart to ${enable ? 'ON' : 'OFF'}.',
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
      successMessage: isZh
          ? '服务「${svc.service}」已重启。'
          : 'Service "${svc.service}" restarted.',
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
    final meta = _metaFor(svc.service);
    final brief = _configBrief(vm, svc.service, isZh);
    final title = showTech
        ? '${isZh ? meta.titleZh : meta.titleEn} (${svc.service})'
        : (isZh ? meta.titleZh : meta.titleEn);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PoolDeckCollapsibleRow(
        rowKey: Key('service_row_${svc.service}'),
        title: title,
        icon: meta.icon,
        accentColor: svc.isRunning ? colors.healthy : theme.colorScheme.outline,
        statusLabel: svc.isRunning
            ? (isZh ? '运行中' : 'Running')
            : (isZh ? '已停止' : 'Stopped'),
        summaryHint: svc.enabled
            ? (isZh ? '开机自启' : 'Autostart')
            : (isZh ? '手动启动' : 'Manual'),
        inlineTrailingActions: showTech
            ? [
                Tooltip(
                  message: svc.isRunning
                      ? (isZh ? '停止服务' : 'Stop service')
                      : (isZh ? '启动服务' : 'Start service'),
                  child: SizedBox(
                    height: 26,
                    child: Transform.scale(
                      scale: 0.74,
                      child: Switch(
                        key: Key('service_inline_run_${svc.service}'),
                        value: svc.isRunning,
                        onChanged: (vm.isReadOnlySession || vm.isBusy)
                            ? null
                            : (v) => _toggleService(context, vm, svc, v),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: Key('service_inline_autostart_${svc.service}'),
                  tooltip: svc.enabled
                      ? (isZh ? '已开启开机自启（点击关闭）' : 'Autostart ON (tap to turn off)')
                      : (isZh ? '已关闭开机自启（点击开启）' : 'Autostart OFF (tap to turn on)'),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 28, height: 28),
                  visualDensity: VisualDensity.compact,
                  onPressed: (vm.isReadOnlySession || vm.isBusy)
                      ? null
                      : () => _setAutostart(context, vm, svc, !svc.enabled),
                  icon: Icon(
                    Icons.power_settings_new_rounded,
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
                    tooltip: isZh ? '重启服务' : 'Restart',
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
                    tooltip: isZh ? '配置参数' : 'Configure',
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
              isZh ? meta.descZh : meta.descEn,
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
                title: Text(isZh ? '开机自动启动' : 'Start Automatically at Boot'),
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
                    label: Text(isZh ? '停止' : 'Stop'),
                  )
                else
                  FilledButton.tonalIcon(
                    key: Key('service_start_${svc.service}'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _toggleService(context, vm, svc, true),
                    icon: const Icon(Icons.play_arrow_rounded, size: 16),
                    label: Text(isZh ? '启动' : 'Start'),
                  ),
                if (svc.isRunning)
                  OutlinedButton.icon(
                    key: Key('service_restart_${svc.service}'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _restartService(context, vm, svc),
                    icon: const Icon(Icons.restart_alt_rounded, size: 16),
                    label: Text(isZh ? '重启' : 'Restart'),
                  ),
                if (_hasNativeConfig(svc.service))
                  FilledButton.icon(
                    key: Key('service_config_${svc.service}'),
                    onPressed: () => _openConfigSheet(context, svc.service),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(isZh ? '配置参数' : 'Configure'),
                  )
                else if (svc.service == 'iscsitarget' || svc.service == 'nvmet')
                  OutlinedButton.icon(
                    onPressed: () =>
                        context.read<DashboardViewModel>().openNativeWebUi(),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(isZh ? '在 WebUI 精配' : 'Configure in WebUI'),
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
              isZh ? '正在读取系统服务状态…' : 'Loading TrueNAS system services…',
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
                        isZh ? 'TrueNAS 系统服务总控台' : 'TrueNAS System Services',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isZh
                            ? '运行中 $runningCount/${vm.services.length} · 开机自启 $autostartCount 项'
                            : '$runningCount/${vm.services.length} running • $autostartCount autostart',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: isZh ? '刷新' : 'Refresh',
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
            title: isZh ? '更多后台系统服务' : 'More Background Services',
            summaryText: isZh
                ? '共 ${otherServices.length} 项辅助守护服务'
                : '${otherServices.length} auxiliary system daemon(s)',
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
