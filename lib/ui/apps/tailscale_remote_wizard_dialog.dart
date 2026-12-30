import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// 2-Step Zero-Relay Tailscale Remote Access Wizard:
/// 1) Deploy Tailscale container onto TrueNAS via audited Custom Compose
/// 2) Bind Tailscale MagicDNS / 100.x IP to PoolDeck for auto LAN->Remote failover
class TailscaleRemoteWizardDialog extends StatefulWidget {
  const TailscaleRemoteWizardDialog({super.key});

  @override
  State<TailscaleRemoteWizardDialog> createState() =>
      _TailscaleRemoteWizardDialogState();
}

class _TailscaleRemoteWizardDialogState
    extends State<TailscaleRemoteWizardDialog> {
  final _authKeyCtrl = TextEditingController();
  late final TextEditingController _hostnameCtrl;
  late final TextEditingController _remoteHostCtrl;
  bool _advertiseExitNode = false;
  bool _savingRemote = false;
  bool _testingConn = false;
  String? _error;
  String? _savedBanner;
  String? _probeBanner;
  bool _probeOk = false;

  @override
  void initState() {
    super.initState();
    final vm = context.read<DashboardViewModel>();
    final sysHost = vm.snapshot?.systemInfo.hostname ?? 'truenas';
    final existingRemote =
        vm.snapshot?.serverProfile.remoteDisplayAddress ?? '';
    _hostnameCtrl = TextEditingController(text: sysHost);
    _remoteHostCtrl = TextEditingController(text: existingRemote);
  }

  @override
  void dispose() {
    _authKeyCtrl.dispose();
    _hostnameCtrl.dispose();
    _remoteHostCtrl.dispose();
    super.dispose();
  }

  Future<void> _deployTailscale() async {
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;
    final template = vm.curatedAppsUseCase.templateFor(CuratedAppId.tailscale);

    final built = vm.curatedAppsUseCase.buildCompose(
      CuratedAppDeployRequest(
        templateId: CuratedAppId.tailscale,
        appName: 'tailscale',
        tailscaleAuthKey: _authKeyCtrl.text,
        tailscaleHostname: _hostnameCtrl.text,
        tailscaleAdvertiseExitNode: _advertiseExitNode,
      ),
    );
    if (!built.isValid) {
      setState(() => _error = built.errorReason);
      return;
    }
    setState(() => _error = null);

    final plan = vm.curatedAppsUseCase.buildDeployAppPlan(
      template: template,
      built: built,
    );

    final ok = await PoolDeckActionRunner.of(context).runJob(
      context,
      plan: plan,
      initiallyExpanded: showTech,
      detachStreamOnBackground: true,
      startJob: () => vm.deployCustomComposeApp(
        appName: built.sanitizedAppName,
        composeYaml: built.composeYaml,
      ),
    );
    if (ok && mounted) {
      _authKeyCtrl.clear();
      setState(() => _step = 1);
      await vm.refresh();
    }
  }

  Future<void> _saveRemoteEndpoint() async {
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final normalized = vm.curatedAppsUseCase
        .normalizeRemoteEndpoint(_remoteHostCtrl.text);
    if (normalized == null) {
      setState(() {
        _error = AppLocalizations.of(context).appWizEnterAValidTailscaleMagicdns;
      });
      return;
    }

    setState(() {
      _savingRemote = true;
      _error = null;
    });
    try {
      await vm.saveRemoteEndpoint(
        remoteHost: normalized.host,
        remotePort: normalized.port,
      );
      if (mounted) {
        setState(() {
          _savedBanner = l10n.tailscaleSavedNotice(normalized.host);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppLocalizations.of(context).formatUserError(e));
    } finally {
      if (mounted) setState(() => _savingRemote = false);
    }
  }

  Future<void> _testRemoteConnectivity() async {
    final vm = context.read<DashboardViewModel>();
    final normalized = vm.curatedAppsUseCase
        .normalizeRemoteEndpoint(_remoteHostCtrl.text);
    if (normalized == null) {
      setState(() {
        _error = AppLocalizations.of(context).appWizEnterAValidTailscaleMagicdnsHint;
      });
      return;
    }
    setState(() {
      _testingConn = true;
      _error = null;
      _probeBanner = null;
    });
    final res = await vm.testRemoteConnectivity(
      host: normalized.host,
      port: normalized.port,
    );
    if (mounted) {
      setState(() {
        _testingConn = false;
        _probeOk = res.reachable;
        _probeBanner = res.reachable
            ? (AppLocalizations.of(context).appWizReachableMs((normalized.host).toString(), (normalized.port).toString(), (res.latencyMs).toString()))
            : (AppLocalizations.of(context).appWizCouldNotReachVerifyTailscale((normalized.host).toString(), (normalized.port).toString()));
      });
    }
  }

  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final dockerReady = vm.snapshot?.dockerStatus?.isConfigured ?? false;
    final canDeploy =
        SessionAccessPolicy.of(context).canWrite(const ['app.create']);

    return PoolDeckSheetScaffold(
      title: l10n.tailscaleWizardTitle,
      accessScope: SheetAccessScope.inspectableWithWrites,
      requiredRpcMethods: const ['app.create'],
      icon: Icons.vpn_lock_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              key: const Key('tailscale_step_selector'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment<int>(
                  value: 0,
                  label: Text(
                    l10n.appWiz1DeployOnNas,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<int>(
                  value: 1,
                  label: Text(
                    l10n.appWiz2BindRemoteAddress,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              selected: {_step},
              onSelectionChanged: (s) => setState(() => _step = s.first),
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(
                color: context.semanticColors.critical,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (_savedBanner != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.semanticColors.healthy.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _savedBanner!,
                style: TextStyle(
                  color: context.semanticColors.healthy,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_step == 0)
            PoolDeckWriteScope(
              locked: !canDeploy,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _buildStep1Deploy(context, l10n, vm),
              ),
            )
          else
            ..._buildStep2BindRemote(context, l10n),
        ],
      ),
      actions: _buildActions(context, l10n, vm, dockerReady, canDeploy),
    );
  }

  List<Widget> _buildStep1Deploy(
    BuildContext context,
    AppLocalizations l10n,
    DashboardViewModel vm,
  ) {
    return [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .primaryContainer
              .withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.appWizGenerateAReusableAuthKey,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              key: const Key('tailscale_open_keys_console_btn'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => vm.openNativeWebUi(
                Uri.parse('https://login.tailscale.com/admin/settings/keys'),
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 15),
              label: Text(l10n.appWizOpenTailscaleKeysConsole),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        l10n.tailscaleStep1Title,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('tailscale_auth_key_input'),
        controller: _authKeyCtrl,
        obscureText: true,
        decoration: InputDecoration(
          labelText: l10n.tailscaleAuthKeyLabel,
          hintText: l10n.tailscaleAuthKeyHint,
          helperText: l10n.appWizPasteTheTskeyAuthKey,
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _hostnameCtrl,
        decoration: InputDecoration(
          labelText: l10n.tailscaleHostnameLabel,
          helperText: l10n.appWizDisplayHostnameForThisNas,
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 4),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.tailscaleExitNodeToggle),
        subtitle: Text(
          l10n.appWizOptionalRouteMobileLaptopTraffic,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        value: _advertiseExitNode,
        onChanged: (v) => setState(() => _advertiseExitNode = v),
      ),
    ];
  }

  List<Widget> _buildStep2BindRemote(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    return [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .primaryContainer
              .withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          l10n.appWizEnterTheNasMagicdnsName,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      const SizedBox(height: 12),
      Text(
        l10n.tailscaleStep2Title,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('tailscale_remote_host_input'),
        controller: _remoteHostCtrl,
        decoration: InputDecoration(
          labelText: l10n.tailscaleRemoteHostLabel,
          hintText: l10n.tailscaleRemoteHostHint,
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 10),
      if (_probeBanner != null)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: (_probeOk
                    ? context.semanticColors.healthy
                    : context.semanticColors.attention)
                .withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            _probeBanner!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: _probeOk
                      ? context.semanticColors.healthy
                      : context.semanticColors.attention,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
    ];
  }

  List<Widget> _buildActions(
    BuildContext context,
    AppLocalizations l10n,
    DashboardViewModel vm,
    bool dockerReady,
    bool canDeploy,
  ) {
    if (_step == 0) {
      return [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        OutlinedButton(
          onPressed: () => setState(() => _step = 1),
          child: Text(l10n.appWizNextBindAddress),
        ),
        FilledButton.icon(
          key: const Key('tailscale_deploy_btn'),
          onPressed: (dockerReady && canDeploy)
              ? () async {
                  await _deployTailscale();
                  if (mounted && _error == null) {
                    setState(() => _step = 1);
                  }
                }
              : null,
          icon: const Icon(Icons.cloud_upload_outlined, size: 18),
          label: Text(l10n.tailscaleDeployBtn),
        ),
      ];
    }
    return [
      TextButton(
        onPressed: () => setState(() => _step = 0),
        child: Text(l10n.appWizBack),
      ),
      OutlinedButton.icon(
        key: const Key('tailscale_test_conn_btn'),
        onPressed: _testingConn ? null : _testRemoteConnectivity,
        icon: _testingConn
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.network_check_rounded, size: 18),
        label: Text(l10n.appWizTest),
      ),
      FilledButton.icon(
        key: const Key('tailscale_save_remote_btn'),
        onPressed: _savingRemote ? null : _saveRemoteEndpoint,
        icon: const Icon(Icons.save_rounded, size: 18),
        label: Text(l10n.tailscaleSaveRemoteBtn),
      ),
    ];
  }
}

