import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';

/// Anti-Lockout Network Management View (`/system?tab=network`, Mobile `/device/ops/network`).
///
/// Features:
/// - Real-time 60-second two-phase anti-lockout transaction bar (`commit` -> countdown -> `checkin` / `rollback`)
/// - Current active WebSocket NIC detection (`interface.websocket_interface`)
/// - One-click VM Bridge (`br0`) migration wizard
/// - Full interface CRUD, global DNS/gateway presets, and static routes CRUD
class NetworkOpsView extends StatefulWidget {
  const NetworkOpsView({super.key});

  @override
  State<NetworkOpsView> createState() => _NetworkOpsViewState();
}

class _NetworkOpsViewState extends State<NetworkOpsView> {
  final _globalFormKey = GlobalKey<FormState>();
  final _hostnameCtrl = TextEditingController();
  final _domainCtrl = TextEditingController();
  final _gw4Ctrl = TextEditingController();
  final _gw6Ctrl = TextEditingController();
  final _dns1Ctrl = TextEditingController();
  final _dns2Ctrl = TextEditingController();
  final _dns3Ctrl = TextEditingController();
  final _proxyCtrl = TextEditingController();
  bool _globalSynced = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<NetworkAndAutomationViewModel>().loadNetwork();
    });
  }

  @override
  void dispose() {
    _hostnameCtrl.dispose();
    _domainCtrl.dispose();
    _gw4Ctrl.dispose();
    _gw6Ctrl.dispose();
    _dns1Ctrl.dispose();
    _dns2Ctrl.dispose();
    _dns3Ctrl.dispose();
    _proxyCtrl.dispose();
    super.dispose();
  }

  void _syncGlobalFields(NetworkGlobalConfigDto cfg) {
    _hostnameCtrl.text = cfg.hostname;
    _domainCtrl.text = cfg.domain;
    _gw4Ctrl.text = cfg.ipv4Gateway;
    _gw6Ctrl.text = cfg.ipv6Gateway;
    _dns1Ctrl.text = cfg.nameserver1;
    _dns2Ctrl.text = cfg.nameserver2;
    _dns3Ctrl.text = cfg.nameserver3;
    _proxyCtrl.text = cfg.httpProxy;
    _globalSynced = true;
  }

  Future<void> _testCommitChanges(NetworkAndAutomationViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planCommitNetworkChanges(
      checkinTimeoutSeconds: 60,
      isZh: isZh,
    );
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.commitNetworkChanges(checkinTimeoutSeconds: 60);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Commit failed');
        }
      },
      successMessage: isZh
          ? '已进入 60 秒安全测试窗口：请确认连接正常后点击「保持更改」固化'
          : 'Entered 60s test window: click "Keep Changes" once verified',
    );
  }

  Future<void> _checkinChanges(NetworkAndAutomationViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final ok = await vm.checkinNetworkChanges();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (isZh ? '网络更改已永久固化生效' : 'Network changes permanently saved')
              : (isZh
                  ? '固化失败：${vm.lastActionError}'
                  : 'Check-in failed: ${vm.lastActionError}'),
        ),
        backgroundColor: ok ? null : Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _rollbackChanges(NetworkAndAutomationViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final ok = await vm.rollbackNetworkChanges();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (isZh ? '已回滚并恢复先前网络配置' : 'Rolled back to previous network config')
              : (isZh
                  ? '回滚失败：${vm.lastActionError}'
                  : 'Rollback failed: ${vm.lastActionError}'),
        ),
        backgroundColor: ok ? null : Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _saveGlobalConfig(NetworkAndAutomationViewModel vm) async {
    if (!(_globalFormKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final payload = <String, dynamic>{
      'hostname': _hostnameCtrl.text.trim(),
      'domain': _domainCtrl.text.trim(),
      'ipv4gateway': _gw4Ctrl.text.trim(),
      'ipv6gateway': _gw6Ctrl.text.trim(),
      'nameserver1': _dns1Ctrl.text.trim(),
      'nameserver2': _dns2Ctrl.text.trim(),
      'nameserver3': _dns3Ctrl.text.trim(),
      'httpproxy': _proxyCtrl.text.trim(),
    };
    final plan = vm.planUpdateNetworkGlobalConfig(payload: payload, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.updateNetworkGlobalConfig(payload);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Global network save failed');
        }
      },
      successMessage: isZh ? '全局网络设置已更新' : 'Global network settings updated',
    );
  }

  Future<void> _deleteInterface(
    NetworkAndAutomationViewModel vm,
    NetworkInterfaceFullDto iface,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteInterface(iface: iface, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteInterface(iface.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete interface failed');
        }
      },
      successMessage: isZh
          ? '已将删除「${iface.name}」加入暂存队列，请测试应用后生效'
          : 'Staged removal of "${iface.name}" — test changes to apply',
    );
  }

  Future<void> _deleteRoute(
    NetworkAndAutomationViewModel vm,
    StaticRouteDto route,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteStaticRoute(route: route, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteStaticRoute(route.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete route failed');
        }
      },
      successMessage: isZh
          ? '已删除静态路由 ${route.destination}'
          : 'Deleted static route ${route.destination}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    final ifaceLocked = compat?.isAnyMethodLocked(
          const ['interface.create', 'interface.update'],
        ) ??
        false;
    final commitLocked = compat?.isMethodLocked('interface.commit') ?? false;

    if (!vm.networkLoaded && vm.networkError == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (vm.networkLoaded && !_globalSynced) {
      _syncGlobalFields(vm.globalConfig);
    }

    final countdown = vm.checkinCountdownSeconds;
    final isTestingWindow = countdown != null && countdown > 0;
    final hasPendingDraft = vm.pendingState.hasPendingChanges && !isTestingWindow;
    final wsNic = vm.pendingState.websocketInterface;
    final wsIp = vm.pendingState.websocketLocalIp;

    return SingleChildScrollView(
      key: const Key('network_ops_view'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: PoolDeckFormConstrainedBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
        const ApiCompatLockBanner(domain: 'network', nativeWebUiPath: '/network'),
        if (vm.networkError != null)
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
                    Expanded(child: Text(vm.networkError!)),
                    TextButton(
                      onPressed: () => vm.loadNetwork(force: true),
                      child: Text(isZh ? '重试' : 'Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // 0A. LIVE 60-SECOND ANTI-LOCKOUT COUNTDOWN BANNER
        if (isTestingWindow)
          Container(
            key: const Key('network_checkin_banner'),
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.criticalContainer,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.critical, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.timer_rounded, color: colors.critical, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isZh
                            ? '防失联安全测试窗口：剩余 $countdown 秒自动回滚'
                            : 'Anti-Lockout Test Window: Auto-rollback in ${countdown}s',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: colors.critical,
                        ),
                      ),
                    ),
                    SoftBadgePill(
                      label: '${countdown}s',
                      color: colors.critical,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  isZh
                      ? '当前新网络配置正在运行测试。如果您能看到此横幅，说明当前连接正常——请点击「保持更改」永久固化；若发生失联，TrueNAS 将在倒计时结束后自动恢复旧网络。'
                      : 'New network settings are being tested. If you can read this banner, connectivity succeeded — click "Keep Changes" to persist, or wait for automatic rollback.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('network_checkin_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.healthy,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: (vm.isReadOnlySession || vm.isBusy)
                          ? null
                          : () => _checkinChanges(vm),
                      icon: const Icon(Icons.verified_rounded, size: 18),
                      label: Text(
                        isZh ? '网络正常，保持更改' : 'Keep Changes (Check-in)',
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('network_rollback_now_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.critical,
                      ),
                      onPressed: (vm.isReadOnlySession || vm.isBusy)
                          ? null
                          : () => _rollbackChanges(vm),
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: Text(isZh ? '立即回滚' : 'Rollback Now'),
                    ),
                  ],
                ),
              ],
            ),
          ),

        // 0B. PENDING STAGED DRAFT BANNER
        if (hasPendingDraft)
          Container(
            key: const Key('network_pending_banner'),
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.attentionContainer,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.attention, width: 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.pending_actions_rounded,
                      color: colors.attention,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isZh
                            ? '您有尚未应用的网络接口草稿更改'
                            : 'You have staged network interface changes',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: colors.attention,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  isZh
                      ? '更改已安全暂存，尚未中断当前网卡。请点击「测试应用更改」开启 60 秒自动回滚保护测试。'
                      : 'Changes are safely staged without disrupting traffic. Click "Test Changes" to apply with 60-second auto-rollback safety.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('network_test_commit_btn'),
                      onPressed: (vm.isReadOnlySession || vm.isBusy || commitLocked)
                          ? null
                          : () => _testCommitChanges(vm),
                      icon: const Icon(Icons.shield_outlined, size: 18),
                      label: Text(
                        isZh
                            ? '测试应用更改（60 秒自动回滚）'
                            : 'Test Changes (60s Auto-Rollback)',
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('network_discard_draft_btn'),
                      onPressed: (vm.isReadOnlySession || vm.isBusy)
                          ? null
                          : () => _rollbackChanges(vm),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: Text(isZh ? '放弃草稿' : 'Discard Draft'),
                    ),
                  ],
                ),
              ],
            ),
          ),

        // 1. Active Management Channel Strip + Quick Wizards
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: theme.cardTheme.color ?? theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SoftBadgePill(
                    label: wsNic.isNotEmpty
                        ? (isZh ? '当前管理网卡：$wsNic' : 'Mgmt NIC: $wsNic')
                        : (isZh ? '管理通道已连接' : 'Mgmt Connected'),
                    color: colors.healthy,
                  ),
                  if (wsIp.isNotEmpty)
                    SoftBadgePill(
                      label: wsIp,
                      color: theme.colorScheme.primary,
                    ),
                  SoftBadgePill(
                    label: isZh
                        ? '${vm.interfaces.length} 个网络接口'
                        : '${vm.interfaces.length} Interfaces',
                    color: theme.colorScheme.secondary,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  IconButton.outlined(
                    tooltip: isZh ? '刷新网络状态' : 'Refresh network',
                    onPressed: vm.loadingNetwork
                        ? null
                        : () {
                            _globalSynced = false;
                            vm.loadNetwork(force: true);
                          },
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                  if (isPro) ...[
                    FilledButton.tonalIcon(
                      key: const Key('network_bridge_wizard_btn'),
                      onPressed: (vm.isReadOnlySession || ifaceLocked)
                          ? null
                          : () => _VmBridgeWizardSheet.show(context),
                      icon: Icon(
                        ifaceLocked
                            ? Icons.lock_outline_rounded
                            : Icons.device_hub_rounded,
                        size: 18,
                      ),
                      label: Text(
                        isZh ? '虚拟机网桥 br0 向导' : 'VM Bridge br0 Wizard',
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('network_create_interface_btn'),
                      onPressed: (vm.isReadOnlySession || ifaceLocked)
                          ? null
                          : () => _NetworkInterfaceEditorSheet.show(context),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(isZh ? '新建接口' : 'New Interface'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),

        // 2. Network Interfaces Card
        PoolDeckCollapsibleCard(
          headerKey: const Key('network_interfaces_card'),
          title: isPro
              ? (isZh ? '网络接口与网桥 (Interfaces)' : 'Network Interfaces & Bridges')
              : (isZh ? '网卡与静态 IP 设置' : 'Network Interface & Static IP'),
          summaryText: isPro
              ? (isZh
                  ? '共 ${vm.interfaces.length} 个接口 · 支持静态 IP / DHCP / 网桥 / 60 秒防失联提交'
                  : '${vm.interfaces.length} interface(s) · Static IP / DHCP / Bridge with 60s rollback protection')
              : (isZh
                  ? '修改固定局域网 IP，支持 60 秒断连自动回滚保护'
                  : 'Configure static LAN IP with 60s auto-rollback protection'),
          leadingIcon: Icons.lan_rounded,
          accentColor: theme.colorScheme.primary,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: vm.interfaces.map((iface) {
              final isWsNic = wsNic.isNotEmpty && iface.name == wsNic;
              final ipSummary = iface.displayIps.isNotEmpty
                  ? iface.displayIps.join(', ')
                  : (iface.ipv4Dhcp
                      ? 'DHCP'
                      : (isZh ? '未分配 IP' : 'No IP'));
              final statusLabel = isWsNic
                  ? (isZh ? '当前管理通道' : 'Mgmt NIC')
                  : (iface.isLinkUp
                      ? (iface.activeMedia.isNotEmpty ? iface.activeMedia : 'UP')
                      : 'DOWN');
              final accent = isWsNic
                  ? colors.healthy
                  : (iface.isLinkUp
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant);

              return PoolDeckCollapsibleRow(
                rowKey: Key('network_iface_row_${iface.id}'),
                title: isPro ? '${iface.name} (${iface.type})' : iface.name,
                summaryHint: ipSummary,
                statusLabel: statusLabel,
                icon: iface.isBridge
                    ? Icons.device_hub_rounded
                    : Icons.settings_ethernet_rounded,
                accentColor: accent,
                inlineTrailingActions: [
                  IconButton(
                    key: Key('network_inline_edit_${iface.id}'),
                    tooltip: isZh ? '编辑 IP / 参数' : 'Edit Interface',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => _NetworkInterfaceEditorSheet.show(
                              context,
                              existing: iface,
                            ),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                  ),
                ],
                expandedBody: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        SoftBadgePill(
                          label: 'MTU ${iface.mtu}',
                          color: theme.colorScheme.secondary,
                        ),
                        SoftBadgePill(
                          label: iface.ipv4Dhcp
                              ? 'IPv4 DHCP'
                              : (isZh ? '静态 IP' : 'Static IP'),
                          color: theme.colorScheme.primary,
                        ),
                        if (iface.activeMedia.isNotEmpty)
                          SoftBadgePill(
                            label: iface.activeMedia,
                            color: colors.healthy,
                          ),
                        if (iface.bridgeMembers.isNotEmpty)
                          SoftBadgePill(
                            label: isZh
                                ? '桥接成员: ${iface.bridgeMembers.join(", ")}'
                                : 'Members: ${iface.bridgeMembers.join(", ")}',
                            color: theme.colorScheme.tertiary,
                          ),
                      ],
                    ),
                    if (iface.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        iface.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: Key('network_edit_iface_${iface.id}'),
                          onPressed: vm.isReadOnlySession
                              ? null
                              : () => _NetworkInterfaceEditorSheet.show(
                                    context,
                                    existing: iface,
                                  ),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: Text(isZh ? '编辑 IP / 参数' : 'Edit Interface'),
                        ),
                        if (!iface.isPhysical)
                          TextButton.icon(
                            key: Key('network_delete_iface_${iface.id}'),
                            style: TextButton.styleFrom(
                              foregroundColor: theme.colorScheme.error,
                            ),
                            onPressed: (vm.isReadOnlySession || vm.isBusy)
                                ? null
                                : () => _deleteInterface(vm, iface),
                            icon: const Icon(Icons.delete_outline_rounded, size: 16),
                            label: Text(isZh ? '删除接口' : 'Delete'),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(growable: false),
          ),
        ),
        const SizedBox(height: 12),

        // 3. Global Network Configuration (Hostname / DNS / Default Gateway)
        PoolDeckCollapsibleCard(
          headerKey: const Key('network_global_card'),
          title: isZh ? '全局网络设置（主机名 / DNS / 默认网关）' : 'Global Network (Hostname / DNS / Gateway)',
          summaryText:
              '${vm.globalConfig.hostname}.${vm.globalConfig.domain} · GW ${vm.globalConfig.ipv4Gateway.isEmpty ? "--" : vm.globalConfig.ipv4Gateway} · DNS ${vm.globalConfig.nameserver1.isEmpty ? "--" : vm.globalConfig.nameserver1}',
          leadingIcon: Icons.dns_rounded,
          accentColor: theme.colorScheme.secondary,
          initiallyExpanded: false,
          child: Form(
            key: _globalFormKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isZh ? '常用公共 DNS 快捷填入' : 'Quick Public DNS Presets',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      key: const Key('dns_preset_alidns'),
                      label: Text(isZh ? '阿里 DNS (223.5.5.5)' : 'AliDNS (223.5.5.5)'),
                      onPressed: vm.isReadOnlySession
                          ? null
                          : () => setState(() {
                                _dns1Ctrl.text = '223.5.5.5';
                                _dns2Ctrl.text = '223.6.6.6';
                              }),
                    ),
                    ActionChip(
                      key: const Key('dns_preset_dnspod'),
                      label: Text(isZh ? '腾讯 (119.29.29.29)' : 'DNSPod (119.29.29.29)'),
                      onPressed: vm.isReadOnlySession
                          ? null
                          : () => setState(() {
                                _dns1Ctrl.text = '119.29.29.29';
                                _dns2Ctrl.text = '223.5.5.5';
                              }),
                    ),
                    ActionChip(
                      key: const Key('dns_preset_cloudflare'),
                      label: const Text('Cloudflare (1.1.1.1)'),
                      onPressed: vm.isReadOnlySession
                          ? null
                          : () => setState(() {
                                _dns1Ctrl.text = '1.1.1.1';
                                _dns2Ctrl.text = '1.0.0.1';
                              }),
                    ),
                    ActionChip(
                      key: const Key('dns_preset_google'),
                      label: const Text('Google (8.8.8.8)'),
                      onPressed: vm.isReadOnlySession
                          ? null
                          : () => setState(() {
                                _dns1Ctrl.text = '8.8.8.8';
                                _dns2Ctrl.text = '8.8.4.4';
                              }),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('network_hostname_field'),
                        controller: _hostnameCtrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: isZh ? '主机名 (Hostname)' : 'Hostname',
                        ),
                        validator: (v) => (v?.trim().isEmpty ?? true)
                            ? (isZh ? '不能为空' : 'Required')
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _domainCtrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: isZh ? '域名 (Domain)' : 'Domain',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('network_gw4_field'),
                        controller: _gw4Ctrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: isZh ? 'IPv4 默认网关' : 'IPv4 Default Gateway',
                          hintText: '192.168.1.1',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _gw6Ctrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: isZh ? 'IPv6 默认网关' : 'IPv6 Default Gateway',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('network_dns1_field'),
                        controller: _dns1Ctrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: isZh ? '主 DNS (Nameserver 1)' : 'Nameserver 1',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _dns2Ctrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: isZh ? '备 DNS (Nameserver 2)' : 'Nameserver 2',
                        ),
                      ),
                    ),
                  ],
                ),
                if (isPro) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _dns3Ctrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(
                            labelText: isZh
                                ? '第三 DNS (可选)'
                                : 'Nameserver 3 (optional)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _proxyCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(
                            labelText: isZh
                                ? 'HTTP 代理（可选）'
                                : 'HTTP Proxy (optional)',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    key: const Key('network_global_save_btn'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _saveGlobalConfig(vm),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(isZh ? '预览并保存全局网络设置' : 'Preview & Save Global Config'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 4. Static Routes Card (Pro Mode or Smart Presence if configured)
        if (isPro || vm.staticRoutes.isNotEmpty)
        PoolDeckCollapsibleCard(
          headerKey: const Key('network_routes_card'),
          title: isZh ? '静态路由 (Static Routes)' : 'Static Routes',
          summaryText: isZh
              ? '已配置 ${vm.staticRoutes.length} 条静态路由 · 适用于旁路由与跨网段互通'
              : '${vm.staticRoutes.length} static route(s) for multi-subnet & gateway routing',
          leadingIcon: Icons.alt_route_rounded,
          accentColor: theme.colorScheme.tertiary,
          initiallyExpanded: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (vm.staticRoutes.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    isZh ? '暂未配置自定义静态路由。' : 'No custom static routes configured.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ...vm.staticRoutes.map(
                  (route) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.cardBorder),
                      color: theme.colorScheme.surfaceContainerLowest,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${route.destination}  →  ${route.gateway}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (route.description.isNotEmpty)
                                Text(
                                  route.description,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: isZh ? '编辑路由' : 'Edit route',
                          onPressed: vm.isReadOnlySession
                              ? null
                              : () => _StaticRouteEditorSheet.show(
                                    context,
                                    existing: route,
                                  ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        IconButton(
                          tooltip: isZh ? '删除路由' : 'Delete route',
                          onPressed: (vm.isReadOnlySession || vm.isBusy)
                              ? null
                              : () => _deleteRoute(vm, route),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('network_add_route_btn'),
                  onPressed: vm.isReadOnlySession
                      ? null
                      : () => _StaticRouteEditorSheet.show(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(isZh ? '新增静态路由' : 'Add Static Route'),
                ),
              ),
            ],
          ),
        ),
      ],
      ),
      ),
    );
  }
}

/// One-Click VM Bridge (`br0`) Migration Wizard.
class _VmBridgeWizardSheet extends StatefulWidget {
  const _VmBridgeWizardSheet();

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => const _VmBridgeWizardSheet(),
    );
  }

  @override
  State<_VmBridgeWizardSheet> createState() => _VmBridgeWizardSheetState();
}

class _VmBridgeWizardSheetState extends State<_VmBridgeWizardSheet> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedNicId;
  final _bridgeNameCtrl = TextEditingController(text: 'br0');
  final _ipCtrl = TextEditingController();
  final _prefixCtrl = TextEditingController(text: '24');

  @override
  void initState() {
    super.initState();
    final vm = context.read<NetworkAndAutomationViewModel>();
    final physicals = vm.interfaces.where((i) => i.isPhysical).toList();
    if (physicals.isNotEmpty) {
      final preferred = physicals.firstWhere(
        (i) => i.name == vm.pendingState.websocketInterface,
        orElse: () => physicals.first,
      );
      _selectedNicId = preferred.id;
      _prefillFromNic(preferred);
    }
    final existingNames = vm.interfaces.map((e) => e.name).toSet();
    var idx = 0;
    while (existingNames.contains('br$idx')) {
      idx++;
    }
    _bridgeNameCtrl.text = 'br$idx';
  }

  void _prefillFromNic(NetworkInterfaceFullDto nic) {
    final alias = nic.activeAliases.isNotEmpty
        ? nic.activeAliases.first
        : (nic.aliases.isNotEmpty ? nic.aliases.first : null);
    if (alias != null && alias.address.isNotEmpty) {
      _ipCtrl.text = alias.address;
      _prefixCtrl.text = '${alias.netmask}';
    } else {
      _ipCtrl.text = '192.168.1.100';
      _prefixCtrl.text = '24';
    }
  }

  bool _autoCommitTest = true;

  @override
  void dispose() {
    _bridgeNameCtrl.dispose();
    _ipCtrl.dispose();
    _prefixCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<NetworkAndAutomationViewModel>();
    final nic = vm.interfaces.firstWhere((i) => i.id == _selectedNicId);
    final bridgeName = _bridgeNameCtrl.text.trim();
    final alias = NetworkAliasDto(
      type: 'INET',
      address: _ipCtrl.text.trim(),
      netmask: int.tryParse(_prefixCtrl.text.trim()) ?? 24,
    );

    final stagePlan = vm.planCreateVmBridgeWizard(
      physicalNic: nic,
      bridgeName: bridgeName,
      bridgeAlias: alias,
      isZh: isZh,
    );
    final commitPlan = _autoCommitTest
        ? vm.planCommitNetworkChanges(checkinTimeoutSeconds: 60, isZh: isZh)
        : null;
    final combinedPlan = commitPlan == null
        ? stagePlan
        : ExecutionPlan(
            title: isZh
                ? '创建网桥 $bridgeName 并进入 60 秒安全测试'
                : 'Stage Bridge $bridgeName & Enter 60s Test Window',
            summary: isZh
                ? '单次确认将自动清空 ${nic.name} IP、创建网桥 $bridgeName 并立即进入 60 秒防失联自动回滚测试窗口。'
                : 'Stages bridge $bridgeName on ${nic.name} and starts the 60s auto-rollback test window in a single confirmation.',
            steps: [...stagePlan.steps, ...commitPlan.steps],
            warnings: [...stagePlan.warnings, ...commitPlan.warnings],
          );

    final ok = await confirmAndRunOpsAction(
      context,
      plan: combinedPlan,
      riskTier: OperationRiskTier.medium,
      action: () async {
        final staged = await vm.executeCreateVmBridgeWizard(
          physicalNic: nic,
          bridgeName: bridgeName,
          bridgeAlias: alias,
        );
        if (!staged) {
          throw Exception(vm.lastActionError ?? 'Bridge staging failed');
        }
        if (_autoCommitTest) {
          final committed = await vm.commitNetworkChanges(
            checkinTimeoutSeconds: 60,
          );
          if (!committed) {
            throw Exception(vm.lastActionError ?? 'Commit failed');
          }
        }
      },
      successMessage: _autoCommitTest
          ? (isZh
              ? '网桥 $bridgeName 已进入 60 秒安全测试窗口：请确认连接正常后点击「保持更改」固化'
              : 'Bridge $bridgeName entered 60s test window: click "Keep Changes" once verified')
          : (isZh
              ? '网桥 $bridgeName 已暂存！请点击顶部「测试应用更改 (60 秒自动回滚)」完成切换'
              : 'Bridge $bridgeName staged! Click "Test Changes (60s)" at the top to apply'),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final physicals = vm.interfaces.where((i) => i.isPhysical).toList();

    return PoolDeckSheetScaffold(
      title: isZh ? '虚拟机网桥 br0 一键向导' : 'VM Bridge (br0) One-Click Wizard',
      subtitle: isZh
          ? '将物理网卡的 IP 迁移至网桥，解决 TrueNAS 虚拟机无法访问宿主机 SMB/Web 的经典难题'
          : 'Migrates your physical NIC IP to a bridge so VMs can reach the TrueNAS host seamlessly',
      icon: Icons.device_hub_rounded,
      body: physicals.isEmpty
          ? Text(
              isZh
                  ? '未检测到可用于桥接的物理网卡。'
                  : 'No physical network interfaces available for bridging.',
            )
          : Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const Key('bridge_wizard_nic_dropdown'),
                    initialValue: _selectedNicId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: isZh ? '选择要迁移的物理网卡' : 'Physical NIC to Bridge',
                    ),
                    items: physicals
                        .map(
                          (nic) => DropdownMenuItem<String>(
                            value: nic.id,
                            child: Text(
                              '${nic.name}${nic.displayIps.isNotEmpty ? " (${nic.displayIps.first})" : ""}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (v) {
                      if (v == null) return;
                      final found = physicals.firstWhere((n) => n.id == v);
                      setState(() {
                        _selectedNicId = v;
                        _prefillFromNic(found);
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('bridge_wizard_name_field'),
                    controller: _bridgeNameCtrl,
                    decoration: InputDecoration(
                      labelText: isZh ? '新建网桥名称' : 'New Bridge Name',
                      hintText: 'br0',
                    ),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      if (!RegExp(r'^br\d+$').hasMatch(t)) {
                        return isZh
                            ? 'TrueNAS 网桥名必须以 br 开头加数字（如 br0）'
                            : 'Must start with br followed by digits (e.g. br0)';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          key: const Key('bridge_wizard_ip_field'),
                          controller: _ipCtrl,
                          decoration: InputDecoration(
                            labelText: isZh ? '网桥静态 IPv4 地址' : 'Bridge Static IPv4',
                            hintText: '192.168.1.50',
                          ),
                          validator: (v) => (v?.trim().isEmpty ?? true)
                              ? (isZh ? '请填写静态 IP' : 'Required')
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _prefixCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'CIDR',
                            hintText: '24',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      key: const Key('bridge_wizard_auto_commit_switch'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        isZh
                            ? '暂存后直接进入 60 秒防失联测试（单次确认）'
                            : 'Enter 60s anti-lockout test window immediately (single confirmation)',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        isZh
                            ? '若 60 秒内未点击「保持更改」，TrueNAS 将自动回滚原网络配置，绝不失联。'
                            : 'TrueNAS automatically rolls back if you do not click "Keep Changes" within 60 seconds.',
                        style: theme.textTheme.bodySmall,
                      ),
                      value: _autoCommitTest,
                      onChanged: (v) => setState(() => _autoCommitTest = v),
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
        FilledButton.icon(
          key: const Key('bridge_wizard_submit_btn'),
          onPressed: (physicals.isEmpty || vm.isReadOnlySession || vm.isBusy)
              ? null
              : _submit,
          icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
          label: Text(
            _autoCommitTest
                ? (isZh ? '预览并开始 60 秒测试' : 'Review & Start 60s Test')
                : (isZh ? '预览并暂存网桥方案' : 'Preview & Stage Bridge'),
          ),
        ),
      ],
    );
  }
}

/// Create or edit a network interface (`interface.create` / `interface.update`).
class _NetworkInterfaceEditorSheet extends StatefulWidget {
  const _NetworkInterfaceEditorSheet({this.existing});

  final NetworkInterfaceFullDto? existing;

  static Future<void> show(
    BuildContext context, {
    NetworkInterfaceFullDto? existing,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 540,
      builder: (_) => _NetworkInterfaceEditorSheet(existing: existing),
    );
  }

  @override
  State<_NetworkInterfaceEditorSheet> createState() =>
      _NetworkInterfaceEditorSheetState();
}

class _NetworkInterfaceEditorSheetState
    extends State<_NetworkInterfaceEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _type;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _mtuCtrl;
  late final TextEditingController _aliasesCtrl;
  late final TextEditingController _vlanTagCtrl;
  late bool _ipv4Dhcp;
  late bool _ipv6Auto;
  late Set<String> _selectedBridgeMembers;
  String? _vlanParentInterface;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? 'BRIDGE';
    _nameCtrl = TextEditingController(text: e?.name ?? 'br0');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _mtuCtrl = TextEditingController(text: '${e?.mtu ?? 1500}');
    _vlanTagCtrl = TextEditingController(
      text: e?.vlanTag != null ? '${e!.vlanTag}' : '10',
    );
    _ipv4Dhcp = e?.ipv4Dhcp ?? false;
    _ipv6Auto = e?.ipv6Auto ?? false;
    final initialAliases = e?.aliases.isNotEmpty == true
        ? e!.aliases
        : (e?.activeAliases ?? const <NetworkAliasDto>[]);
    _aliasesCtrl = TextEditingController(
      text: initialAliases.map((a) => a.cidr).join('\n'),
    );
    _selectedBridgeMembers = Set<String>.from(e?.bridgeMembers ?? const []);
    final physicals = context
        .read<NetworkAndAutomationViewModel>()
        .interfaces
        .where((i) => i.isPhysical)
        .toList();
    _vlanParentInterface = (e?.vlanParentInterface.isNotEmpty ?? false)
        ? e!.vlanParentInterface
        : (physicals.isNotEmpty ? physicals.first.name : null);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _mtuCtrl.dispose();
    _aliasesCtrl.dispose();
    _vlanTagCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _parseAliases() {
    final result = <Map<String, dynamic>>[];
    final raw = _aliasesCtrl.text
        .split(RegExp(r'[\n,;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    for (final entry in raw) {
      final parts = entry.split('/');
      final ip = parts.first.trim();
      if (ip.isEmpty) continue;
      final isV6 = ip.contains(':');
      final prefix = parts.length > 1
          ? (int.tryParse(parts[1].trim()) ?? (isV6 ? 64 : 24))
          : (isV6 ? 64 : 24);
      result.add({
        'type': isV6 ? 'INET6' : 'INET',
        'address': ip,
        'netmask': prefix,
      });
    }
    return result;
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<NetworkAndAutomationViewModel>();
    final name = _nameCtrl.text.trim();
    final payload = <String, dynamic>{
      if (!_isEdit) 'name': name,
      if (!_isEdit) 'type': _type,
      'description': _descCtrl.text.trim(),
      'ipv4_dhcp': _ipv4Dhcp,
      'ipv6_auto': _ipv6Auto,
      'mtu': int.tryParse(_mtuCtrl.text.trim()) ?? 1500,
      'aliases': _ipv4Dhcp ? const <Map<String, dynamic>>[] : _parseAliases(),
      if (_type == 'BRIDGE')
        'bridge_members': _selectedBridgeMembers.toList(growable: false),
      if (_type == 'VLAN') ...{
        if (_vlanParentInterface != null && _vlanParentInterface!.isNotEmpty)
          'vlan_parent_interface': _vlanParentInterface,
        'vlan_tag': (int.tryParse(_vlanTagCtrl.text.trim()) ?? 10).clamp(1, 4094),
      },
    };
    final isWsNic = vm.pendingState.websocketInterface.isNotEmpty &&
        vm.pendingState.websocketInterface == name;

    final plan = vm.planSaveInterface(
      interfaceId: widget.existing?.id,
      payload: payload,
      isCurrentWebsocketNic: isWsNic,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveInterface(
          interfaceId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save interface failed');
        }
      },
      successMessage: isZh
          ? '接口「$name」已写入暂存队列，请点击顶部「测试应用更改」生效'
          : 'Staged "$name" — click "Test Changes" at the top to apply',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final memberOptions = vm.bridgeMemberChoices.isNotEmpty
        ? vm.bridgeMemberChoices
        : {
            for (final i in vm.interfaces.where((n) => n.isPhysical))
              i.name: i.name,
          };

    return PoolDeckSheetScaffold(
      title: _isEdit
          ? (isZh ? '编辑网络接口 ${widget.existing!.name}' : 'Edit ${widget.existing!.name}')
          : (isZh ? '新建虚拟网络接口' : 'Create Virtual Interface'),
      subtitle: isZh
          ? '修改将先进入安全暂存队列，避免误操作直接断网'
          : 'Changes are staged safely before 60-second test commit',
      icon: Icons.settings_ethernet_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_isEdit) ...[
              DropdownButtonFormField<String>(
                initialValue: _type,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: isZh ? '接口类型' : 'Interface Type',
                ),
                items: const ['BRIDGE', 'VLAN']
                    .map(
                      (t) => DropdownMenuItem<String>(
                        value: t,
                        child: Text(t, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _type = v;
                    if (v == 'VLAN' && _nameCtrl.text.startsWith('br')) {
                      _nameCtrl.text = 'vlan${_vlanTagCtrl.text.trim()}';
                    } else if (v == 'BRIDGE' && _nameCtrl.text.startsWith('vlan')) {
                      _nameCtrl.text = 'br0';
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '接口名称' : 'Interface Name',
                  hintText: _type == 'BRIDGE' ? 'br0' : 'vlan10',
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? (isZh ? '不能为空' : 'Required')
                    : null,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '接口说明' : 'Description',
              ),
            ),
            const SizedBox(height: 10),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(isZh ? '启用 IPv4 DHCP 自动获取' : 'Enable IPv4 DHCP'),
                value: _ipv4Dhcp,
                onChanged: (v) => setState(() => _ipv4Dhcp = v),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(isZh ? '启用 IPv6 自动配置 (SLAAC)' : 'Enable IPv6 Auto (SLAAC)'),
                value: _ipv6Auto,
                onChanged: (v) => setState(() => _ipv6Auto = v),
              ),
            ),
            if (!_ipv4Dhcp) ...[
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('iface_aliases_field'),
                controller: _aliasesCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: isZh
                      ? '静态 IP 别名（每行一个 CIDR，如 192.168.1.50/24）'
                      : 'Static IP Aliases (one CIDR per line)',
                  hintText: '192.168.1.50/24',
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _mtuCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'MTU',
                helperText: isZh ? '标准以太网 1500，巨型帧 9000' : 'Standard 1500, Jumbo 9000',
              ),
            ),
            if (_type == 'VLAN') ...[
              const SizedBox(height: 12),
              if (vm.interfaces.where((i) => i.isPhysical).isNotEmpty)
                DropdownButtonFormField<String>(
                  key: const Key('iface_vlan_parent_dropdown'),
                  initialValue: _vlanParentInterface,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: isZh ? 'VLAN 承载物理网卡 (Parent Interface)' : 'VLAN Parent Interface',
                  ),
                  items: vm.interfaces
                      .where((i) => i.isPhysical)
                      .map(
                        (nic) => DropdownMenuItem<String>(
                          value: nic.name,
                          child: Text(nic.name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (v) {
                    if (v != null) setState(() => _vlanParentInterface = v);
                  },
                ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('iface_vlan_tag_field'),
                controller: _vlanTagCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: isZh ? 'VLAN Tag (1–4094)' : 'VLAN Tag (1-4094)',
                  hintText: '10',
                ),
                validator: (v) {
                  final parsed = int.tryParse(v?.trim() ?? '');
                  if (parsed == null || parsed < 1 || parsed > 4094) {
                    return isZh ? '请输入 1–4094 的有效 VLAN ID' : 'Enter a valid VLAN tag (1-4094)';
                  }
                  return null;
                },
              ),
            ],
            if (_type == 'BRIDGE' && memberOptions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                isZh ? '网桥成员网卡 (Bridge Members)' : 'Bridge Members',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 6),
              ...memberOptions.entries.map(
                (entry) => Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _selectedBridgeMembers.contains(entry.key),
                    title: Text(entry.value),
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedBridgeMembers.add(entry.key);
                        } else {
                          _selectedBridgeMembers.remove(entry.key);
                        }
                      });
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('iface_editor_save_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(isZh ? '预览并暂存' : 'Preview & Stage'),
        ),
      ],
    );
  }
}

/// Static Route create / edit sheet (`staticroute.create` / `update`).
class _StaticRouteEditorSheet extends StatefulWidget {
  const _StaticRouteEditorSheet({this.existing});

  final StaticRouteDto? existing;

  static Future<void> show(BuildContext context, {StaticRouteDto? existing}) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 480,
      builder: (_) => _StaticRouteEditorSheet(existing: existing),
    );
  }

  @override
  State<_StaticRouteEditorSheet> createState() =>
      _StaticRouteEditorSheetState();
}

class _StaticRouteEditorSheetState extends State<_StaticRouteEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _destCtrl;
  late final TextEditingController _gwCtrl;
  late final TextEditingController _descCtrl;

  @override
  void initState() {
    super.initState();
    _destCtrl = TextEditingController(text: widget.existing?.destination ?? '');
    _gwCtrl = TextEditingController(text: widget.existing?.gateway ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
  }

  @override
  void dispose() {
    _destCtrl.dispose();
    _gwCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.read<NetworkAndAutomationViewModel>();
    final payload = <String, dynamic>{
      'destination': _destCtrl.text.trim(),
      'gateway': _gwCtrl.text.trim(),
      'description': _descCtrl.text.trim(),
    };
    final plan = vm.planSaveStaticRoute(
      routeId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final saved = await vm.saveStaticRoute(
          routeId: widget.existing?.id,
          payload: payload,
        );
        if (!saved) {
          throw Exception(vm.lastActionError ?? 'Save static route failed');
        }
      },
      successMessage: isZh ? '静态路由已保存' : 'Static route saved',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<NetworkAndAutomationViewModel>();
    return PoolDeckSheetScaffold(
      title: widget.existing == null
          ? (isZh ? '新增静态路由' : 'Add Static Route')
          : (isZh ? '编辑静态路由' : 'Edit Static Route'),
      icon: Icons.alt_route_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('route_dest_field'),
              controller: _destCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '目标网段 (CIDR)' : 'Destination (CIDR)',
                hintText: '10.20.0.0/24',
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? (isZh ? '请输入目标网段' : 'Required')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('route_gw_field'),
              controller: _gwCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '下一跳网关 IP' : 'Gateway IP',
                hintText: '192.168.1.2',
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? (isZh ? '请输入网关 IP' : 'Required')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '备注说明（可选）' : 'Description (optional)',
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
          key: const Key('route_save_btn'),
          onPressed: (vm.isReadOnlySession || vm.isBusy) ? null : _submit,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
        ),
      ],
    );
  }
}
