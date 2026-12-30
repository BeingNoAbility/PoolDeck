import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/network_and_automation_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'network_ops_interface_editors.dart';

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
  int? _syncedSessionGen;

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

  void _syncGlobalFields(NetworkGlobalConfigDto cfg, int sessionGen) {
    _hostnameCtrl.text = cfg.hostname;
    _domainCtrl.text = cfg.domain;
    _gw4Ctrl.text = cfg.ipv4Gateway;
    _gw6Ctrl.text = cfg.ipv6Gateway;
    _dns1Ctrl.text = cfg.nameserver1;
    _dns2Ctrl.text = cfg.nameserver2;
    _dns3Ctrl.text = cfg.nameserver3;
    _proxyCtrl.text = cfg.httpProxy;
    _syncedSessionGen = sessionGen;
  }

  String _formatActiveMedia(AppLocalizations l10n, String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    if (lower == 'unknown other' || lower == 'unknown') {
      return l10n.nicLinkStateUnknown;
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = context.watch<NetworkAndAutomationViewModel>();
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context)?.isProMode ?? false;
    final compat = Provider.of<ApiCompatibilityViewModel?>(context);
    final policy = SessionAccessPolicy.of(context);
    final pageDecision = policy.evaluateWrite(
      requiredMethods: const [
        'interface.update',
        'network.configuration.update',
        'staticroute.create',
      ],
    );
    final ifaceLocked = compat?.isAnyMethodLocked(
          const ['interface.create', 'interface.update'],
        ) ??
        false;

    if (!vm.networkLoaded && vm.networkError == null) {
      return SessionScopedLoader<NetworkAndAutomationViewModel>(
        shouldLoad: (v) => !v.networkLoaded && !v.loadingNetwork,
        onLoad: (_, v) => unawaited(v.loadNetwork()),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    if (vm.networkLoaded && _syncedSessionGen != vm.sessionGeneration) {
      _syncGlobalFields(vm.globalConfig, vm.sessionGeneration);
    }

    final countdown = vm.checkinCountdownSeconds;
    final isTestingWindow =
        vm.pendingState.isWaitingCheckin || (countdown != null && countdown > 0);
    final hasPendingDraft = vm.pendingState.hasPendingChanges && !isTestingWindow;

    return SessionScopedLoader<NetworkAndAutomationViewModel>(
      shouldLoad: (v) => !v.networkLoaded && !v.loadingNetwork,
      onLoad: (_, v) => unawaited(v.loadNetwork()),
      child: SingleChildScrollView(
        key: const Key('network_ops_view'),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      child: PoolDeckFormConstrainedBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pageDecision.isLocked)
              OpsReadOnlyNoticeBanner(decision: pageDecision),
            const ApiCompatLockBanner(
              domain: 'network',
              nativeWebUiPath: '/network',
            ),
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
            if (isTestingWindow)
              _buildTestingCountdownRow(context, vm, countdown ?? 0),
            if (hasPendingDraft)
              _buildPendingDraftBanner(context, vm),
            _buildMgmtChannelStrip(
              context,
              vm,
              isPro: isPro,
              ifaceLocked: ifaceLocked,
            ),
            _buildInterfacesCard(context, vm, isPro: isPro),
            const SizedBox(height: 12),
            _buildGlobalNetworkCard(context, vm, isPro: isPro),
            const SizedBox(height: 12),
            if (isPro || vm.staticRoutes.isNotEmpty)
              _buildStaticRoutesCard(context, vm),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildTestingCountdownRow(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
    int countdown,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final policy = SessionAccessPolicy.of(context);
    final canRollback = policy.canWrite(const ['interface.rollback']);
    final canCheckin = policy.canWrite(const ['interface.checkin']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l10n.opsAntiLockoutCountdownSIs(countdown.toString()),
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.attention,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          OutlinedButton(
            key: const Key('network_inline_rollback_btn'),
            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: vm.isBusy || !canRollback
                ? null
                : () async {
                    final ok = await vm.rollbackNetworkChanges();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? l10n.bnrRolledBackToPreviousNetwork
                              : l10n.bnrRollbackFailed(
                                  vm.lastActionError.toString(),
                                ),
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
            child: Text(l10n.bnrRollback),
          ),
          FilledButton(
            key: const Key('network_inline_checkin_btn'),
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: vm.isBusy || !canCheckin
                ? null
                : () async {
                    final ok = await vm.checkinNetworkChanges();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? l10n.bnrNetworkChangesPermanentlySaved
                              : l10n.bnrCheckInFailed(
                                  vm.lastActionError.toString(),
                                ),
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
            child: Text(l10n.bnrKeepChanges),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingDraftBanner(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final policy = SessionAccessPolicy.of(context);
    final canCommit = policy.canWrite(const ['interface.commit']);
    final canRollback = policy.canWrite(const ['interface.rollback']);
    return Container(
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
              Icon(Icons.pending_actions_rounded,
                  color: colors.attention, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.opsYouHaveStagedNetworkInterface,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.attention,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(l10n.opsChangesAreSafelyStagedWithout,
              style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('network_test_commit_btn'),
                onPressed: (!canCommit || vm.isBusy)
                    ? null
                    : () => _testCommitChanges(vm),
                icon: const Icon(Icons.shield_outlined, size: 18),
                label: Text(l10n.opsTestChanges60sAutoRollback),
              ),
              OutlinedButton.icon(
                key: const Key('network_discard_draft_btn'),
                onPressed: (!canRollback || vm.isBusy)
                    ? null
                    : () => _rollbackChanges(vm),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: Text(l10n.opsDiscardDraft),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMgmtChannelStrip(
    BuildContext context,
    NetworkAndAutomationViewModel vm, {
    required bool isPro,
    required bool ifaceLocked,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final policy = SessionAccessPolicy.of(context);
    final canCreateBridge =
        policy.canWrite(const ['interface.create', 'interface.update']);
    final canCreateIface = policy.canWrite(const ['interface.create']);
    final wsNic = vm.pendingState.websocketInterface;
    final wsIp = vm.pendingState.websocketLocalIp;
    return Container(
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
                    ? l10n.opsMgmtNic(wsNic)
                    : l10n.opsMgmtConnected,
                color: colors.healthy,
              ),
              if (wsIp.isNotEmpty)
                SoftBadgePill(label: wsIp, color: theme.colorScheme.primary),
              SoftBadgePill(
                label: l10n.opsInterfaces(vm.interfaces.length.toString()),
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
                  onPressed: !canCreateBridge
                      ? null
                      : () => VmBridgeWizardSheet.show(context),
                  icon: Icon(
                    ifaceLocked
                        ? Icons.lock_outline_rounded
                        : Icons.device_hub_rounded,
                    size: 18,
                  ),
                  label: Text(l10n.opsVmBridgeBr0Wizard),
                ),
                OutlinedButton.icon(
                  key: const Key('network_create_interface_btn'),
                  onPressed: !canCreateIface
                      ? null
                      : () => NetworkInterfaceEditorSheet.show(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.opsNewInterface),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInterfacesCard(
    BuildContext context,
    NetworkAndAutomationViewModel vm, {
    required bool isPro,
  }) {
    final l10n = AppLocalizations.of(context);
    return PoolDeckCollapsibleCard(
      headerKey: const Key('network_interfaces_card'),
      title: isPro
          ? l10n.opsNetworkInterfacesBridges
          : l10n.opsNetworkInterfaceStaticIp,
      summaryText: isPro
          ? l10n.opsInterfaceSStaticIpDhcp(vm.interfaces.length.toString())
          : l10n.opsConfigureStaticLanIpWith,
      leadingIcon: Icons.lan_rounded,
      accentColor: Theme.of(context).colorScheme.primary,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: vm.interfaces
            .map((iface) => _buildInterfaceRow(context, vm, iface, isPro: isPro))
            .toList(growable: false),
      ),
    );
  }

  Widget _buildInterfaceRow(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
    NetworkInterfaceFullDto iface, {
    required bool isPro,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final wsNic = vm.pendingState.websocketInterface;
    final isWsNic = wsNic.isNotEmpty && iface.name == wsNic;
    final ipSummary = iface.displayIps.isNotEmpty
        ? iface.displayIps.join(', ')
        : (iface.ipv4Dhcp ? 'DHCP' : l10n.opsNoIp);
    final mediaLabel = _formatActiveMedia(l10n, iface.activeMedia);
    final statusLabel = isWsNic
        ? l10n.opsMgmtNicLabel
        : (iface.isLinkUp
            ? (mediaLabel.isNotEmpty ? mediaLabel : 'UP')
            : l10n.opsServiceDown);
    final policy = SessionAccessPolicy.of(context);
    final canUpdateIface = policy.canWrite(const ['interface.update']);
    final canDeleteIface = policy.canWrite(const ['interface.delete']);
    final accent = isWsNic
        ? colors.healthy
        : (iface.isLinkUp
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant);

    return PoolDeckCollapsibleRow(
      rowKey: Key('network_iface_row_${iface.id}'),
      title: isPro
          ? '${iface.name} (${iface.type == 'PHYSICAL' ? l10n.opsInterfacePhysical : iface.type})'
          : iface.name,
      summaryHint: ipSummary,
      statusLabel: statusLabel,
      icon: iface.isBridge
          ? Icons.device_hub_rounded
          : Icons.settings_ethernet_rounded,
      accentColor: accent,
      inlineTrailingActions: [
        IconButton(
          key: Key('network_inline_edit_${iface.id}'),
          tooltip: l10n.opsEditInterface,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          visualDensity: VisualDensity.compact,
          onPressed: !canUpdateIface
              ? null
              : () =>
                  NetworkInterfaceEditorSheet.show(context, existing: iface),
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
                label: iface.ipv4Dhcp ? l10n.opsIpv4Dhcp : l10n.opsStaticIp,
                color: theme.colorScheme.primary,
              ),
              if (mediaLabel.isNotEmpty)
                SoftBadgePill(label: mediaLabel, color: colors.healthy),
              if (iface.bridgeMembers.isNotEmpty)
                SoftBadgePill(
                  label: l10n.opsMembers(iface.bridgeMembers.join(', ')),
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
                onPressed: !canUpdateIface
                    ? null
                    : () => NetworkInterfaceEditorSheet.show(
                          context,
                          existing: iface,
                        ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(l10n.opsEditInterface),
              ),
              if (!iface.isPhysical)
                TextButton.icon(
                  key: Key('network_delete_iface_${iface.id}'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: (!canDeleteIface || vm.isBusy)
                      ? null
                      : () => _deleteInterface(vm, iface),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(l10n.opsDelete),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGlobalNetworkCard(
    BuildContext context,
    NetworkAndAutomationViewModel vm, {
    required bool isPro,
  }) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final canEditGlobal = SessionAccessPolicy.of(context)
        .canWrite(const ['network.configuration.update']);
    return PoolDeckCollapsibleCard(
      headerKey: const Key('network_global_card'),
      title: l10n.opsGlobalNetworkHostnameDnsGateway,
      summaryText:
          '${vm.globalConfig.hostname}.${vm.globalConfig.domain} · ${l10n.opsGatewayPrefix(vm.globalConfig.ipv4Gateway.isEmpty ? "--" : vm.globalConfig.ipv4Gateway)} · DNS ${vm.globalConfig.nameserver1.isEmpty ? "--" : vm.globalConfig.nameserver1}',
      leadingIcon: Icons.dns_rounded,
      accentColor: theme.colorScheme.secondary,
      initiallyExpanded: false,
      child: Form(
        key: _globalFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PoolDeckWriteScope(
              locked: !canEditGlobal,
              dimWhenLocked: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildDnsPresetChips(context, l10n, editable: canEditGlobal),
                  const SizedBox(height: 14),
                  ..._buildGlobalNetworkFields(
                    l10n,
                    editable: canEditGlobal,
                    isPro: isPro,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('network_global_save_btn'),
                onPressed: (!canEditGlobal || vm.isBusy)
                    ? null
                    : () => _saveGlobalConfig(vm),
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(l10n.opsPreviewSaveGlobalConfig),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDnsPresetChips(
    BuildContext context,
    AppLocalizations l10n, {
    required bool editable,
  }) {
    final presets = [
      ('dns_preset_alidns', l10n.opsAlidns223555, '223.5.5.5', '223.6.6.6'),
      ('dns_preset_dnspod', l10n.opsDnspod119292929, '119.29.29.29', '223.5.5.5'),
      ('dns_preset_cloudflare', 'Cloudflare (1.1.1.1)', '1.1.1.1', '1.0.0.1'),
      ('dns_preset_google', 'Google (8.8.8.8)', '8.8.8.8', '8.8.4.4'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.opsQuickPublicDnsPresets,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in presets)
              ActionChip(
                key: Key(p.$1),
                label: Text(p.$2),
                onPressed: !editable
                    ? null
                    : () => setState(() {
                          _dns1Ctrl.text = p.$3;
                          _dns2Ctrl.text = p.$4;
                        }),
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildGlobalNetworkFields(
    AppLocalizations l10n, {
    required bool editable,
    required bool isPro,
  }) {
    return [
      Row(
        children: [
          Expanded(
            child: TextFormField(
              key: const Key('network_hostname_field'),
              controller: _hostnameCtrl,
              enabled: editable,
              decoration: InputDecoration(labelText: l10n.opsHostname),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? l10n.opsFieldRequired : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextFormField(
              controller: _domainCtrl,
              enabled: editable,
              decoration: InputDecoration(labelText: l10n.opsDomain),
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
              enabled: editable,
              decoration: InputDecoration(
                labelText: l10n.opsIpv4DefaultGateway,
                hintText: '192.168.1.1',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextFormField(
              controller: _gw6Ctrl,
              enabled: editable,
              decoration: InputDecoration(labelText: l10n.opsIpv6DefaultGateway),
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
              enabled: editable,
              decoration: InputDecoration(labelText: l10n.opsNameserver1),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextFormField(
              controller: _dns2Ctrl,
              enabled: editable,
              decoration: InputDecoration(labelText: l10n.opsNameserver2),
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
                enabled: editable,
                decoration:
                    InputDecoration(labelText: l10n.opsNameserver3Optional),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextFormField(
                controller: _proxyCtrl,
                enabled: editable,
                decoration: InputDecoration(labelText: l10n.opsHttpProxyOptional),
              ),
            ),
          ],
        ),
      ],
    ];
  }

  Widget _buildStaticRoutesCard(
    BuildContext context,
    NetworkAndAutomationViewModel vm,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final policy = SessionAccessPolicy.of(context);
    final canCreateRoute = policy.canWrite(const ['staticroute.create']);
    final canUpdateRoute = policy.canWrite(const ['staticroute.update']);
    final canDeleteRoute = policy.canWrite(const ['staticroute.delete']);
    return PoolDeckCollapsibleCard(
      headerKey: const Key('network_routes_card'),
      title: l10n.opsStaticRoutes,
      summaryText: l10n.opsStaticRouteSForMulti(vm.staticRoutes.length.toString()),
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
                l10n.opsNoCustomStaticRoutesConfigured,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...vm.staticRoutes.map(
              (route) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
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
                      tooltip: l10n.opsEditRoute,
                      onPressed: !canUpdateRoute
                          ? null
                          : () => _StaticRouteEditorSheet.show(
                                context,
                                existing: route,
                              ),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                    IconButton(
                      color: theme.colorScheme.error,
                      tooltip: l10n.opsDeleteRoute,
                      onPressed: (!canDeleteRoute || vm.isBusy)
                          ? null
                          : () => _deleteRoute(vm, route),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('network_add_route_btn'),
              onPressed: !canCreateRoute
                  ? null
                  : () => _StaticRouteEditorSheet.show(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l10n.opsAddStaticRoute),
            ),
          ),
        ],
      ),
    );
  }
}

