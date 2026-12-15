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
import 'package:pooldeck/l10n/generated/app_localizations.dart';

part 'network_ops_interface_editors.dart';
part 'network_ops_actions_and_routes.dart';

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

  @override
  Widget build(BuildContext context) {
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
                      child: Text(AppLocalizations.of(context).opsRetry),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // 0A. LIVE 60-SECOND ANTI-LOCKOUT COUNTDOWN BANNER IS HOISTED GLOBALLY
        // IN `GlobalShellBanners` so it remains visible even after navigating away.
        // Render only a subtle inline note here when testing window is active.
        if (isTestingWindow)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              AppLocalizations.of(context).opsAntiLockoutCountdownSIs((countdown).toString()),
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.attention,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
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
              borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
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
                        AppLocalizations.of(context).opsYouHaveStagedNetworkInterface,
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
                  AppLocalizations.of(context).opsChangesAreSafelyStagedWithout,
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
                        AppLocalizations.of(context).opsTestChanges60sAutoRollback,
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('network_discard_draft_btn'),
                      onPressed: (vm.isReadOnlySession || vm.isBusy)
                          ? null
                          : () => _rollbackChanges(vm),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: Text(AppLocalizations.of(context).opsDiscardDraft),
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
            borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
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
                        ? (AppLocalizations.of(context).opsMgmtNic((wsNic).toString()))
                        : (AppLocalizations.of(context).opsMgmtConnected),
                    color: colors.healthy,
                  ),
                  if (wsIp.isNotEmpty)
                    SoftBadgePill(
                      label: wsIp,
                      color: theme.colorScheme.primary,
                    ),
                  SoftBadgePill(
                    label: AppLocalizations.of(context).opsInterfaces((vm.interfaces.length).toString()),
                    color: theme.colorScheme.secondary,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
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
                        AppLocalizations.of(context).opsVmBridgeBr0Wizard,
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('network_create_interface_btn'),
                      onPressed: (vm.isReadOnlySession || ifaceLocked)
                          ? null
                          : () => _NetworkInterfaceEditorSheet.show(context),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(AppLocalizations.of(context).opsNewInterface),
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
              ? (AppLocalizations.of(context).opsNetworkInterfacesBridges)
              : (AppLocalizations.of(context).opsNetworkInterfaceStaticIp),
          summaryText: isPro
              ? (AppLocalizations.of(context).opsInterfaceSStaticIpDhcp((vm.interfaces.length).toString()))
              : (AppLocalizations.of(context).opsConfigureStaticLanIpWith),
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
                      : (AppLocalizations.of(context).opsNoIp));
              final statusLabel = isWsNic
                  ? (AppLocalizations.of(context).opsMgmtNic5f15)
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
                    tooltip: AppLocalizations.of(context).opsEditInterface,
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
                              : (AppLocalizations.of(context).opsStaticIp),
                          color: theme.colorScheme.primary,
                        ),
                        if (iface.activeMedia.isNotEmpty)
                          SoftBadgePill(
                            label: iface.activeMedia,
                            color: colors.healthy,
                          ),
                        if (iface.bridgeMembers.isNotEmpty)
                          SoftBadgePill(
                            label: AppLocalizations.of(context).opsMembers((iface.bridgeMembers.join(", ")).toString()),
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
                          label: Text(AppLocalizations.of(context).opsEditInterface),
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
                            label: Text(AppLocalizations.of(context).opsDelete),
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
          title: AppLocalizations.of(context).opsGlobalNetworkHostnameDnsGateway,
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
                  AppLocalizations.of(context).opsQuickPublicDnsPresets,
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
                      label: Text(AppLocalizations.of(context).opsAlidns223555),
                      onPressed: vm.isReadOnlySession
                          ? null
                          : () => setState(() {
                                _dns1Ctrl.text = '223.5.5.5';
                                _dns2Ctrl.text = '223.6.6.6';
                              }),
                    ),
                    ActionChip(
                      key: const Key('dns_preset_dnspod'),
                      label: Text(AppLocalizations.of(context).opsDnspod119292929),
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
                          labelText: AppLocalizations.of(context).opsHostname,
                        ),
                        validator: (v) => (v?.trim().isEmpty ?? true)
                            ? (AppLocalizations.of(context).opsRequired2ee)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _domainCtrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context).opsDomain,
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
                          labelText: AppLocalizations.of(context).opsIpv4DefaultGateway,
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
                          labelText: AppLocalizations.of(context).opsIpv6DefaultGateway,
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
                          labelText: AppLocalizations.of(context).opsNameserver1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _dns2Ctrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context).opsNameserver2,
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
                            labelText: AppLocalizations.of(context).opsNameserver3Optional,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _proxyCtrl,
                          enabled: !vm.isReadOnlySession,
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context).opsHttpProxyOptional,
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
                    label: Text(AppLocalizations.of(context).opsPreviewSaveGlobalConfig),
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
          title: AppLocalizations.of(context).opsStaticRoutes,
          summaryText: AppLocalizations.of(context).opsStaticRouteSForMulti((vm.staticRoutes.length).toString()),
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
                    AppLocalizations.of(context).opsNoCustomStaticRoutesConfigured,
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
                          tooltip: AppLocalizations.of(context).opsEditRoute,
                          onPressed: vm.isReadOnlySession
                              ? null
                              : () => _StaticRouteEditorSheet.show(
                                    context,
                                    existing: route,
                                  ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        IconButton(
                          tooltip: AppLocalizations.of(context).opsDeleteRoute,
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
                  label: Text(AppLocalizations.of(context).opsAddStaticRoute),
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

