import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// System General Settings (Timezone / Force HTTPS / WebUI Ports),
/// NTP Time Servers, and API Key Manager.
class SystemGeneralAndKeysView extends StatefulWidget {
  const SystemGeneralAndKeysView({super.key});

  @override
  State<SystemGeneralAndKeysView> createState() =>
      _SystemGeneralAndKeysViewState();
}

class _SystemGeneralAndKeysViewState extends State<SystemGeneralAndKeysView> {
  String _timezone = 'Asia/Shanghai';
  bool _httpsRedirect = true;
  final _httpPortCtrl = TextEditingController(text: '80');
  final _httpsPortCtrl = TextEditingController(text: '443');
  bool _hydrated = false;

  static const _quickTimezones = [
    'Asia/Shanghai',
    'Asia/Hong_Kong',
    'Asia/Tokyo',
    'UTC',
    'America/New_York',
    'Europe/London',
  ];

  @override
  void dispose() {
    _httpPortCtrl.dispose();
    _httpsPortCtrl.dispose();
    super.dispose();
  }

  void _hydrateIfNeeded(SystemOpsViewModel vm) {
    if (!vm.generalLoaded || _hydrated) return;
    _hydrated = true;
    _timezone = vm.generalConfig.timezone.isNotEmpty
        ? vm.generalConfig.timezone
        : 'UTC';
    _httpsRedirect = vm.generalConfig.uiHttpsRedirect;
    _httpPortCtrl.text = vm.generalConfig.uiPort.toString();
    _httpsPortCtrl.text = vm.generalConfig.uiHttpsPort.toString();
  }

  Future<void> _saveGeneral(BuildContext context, SystemOpsViewModel vm) async {
    final httpPort = (int.tryParse(_httpPortCtrl.text.trim()) ?? 80).clamp(1, 65535);
    final httpsPort =
        (int.tryParse(_httpsPortCtrl.text.trim()) ?? 443).clamp(1, 65535);
    final portsChanged = httpPort != vm.generalConfig.uiPort ||
        httpsPort != vm.generalConfig.uiHttpsPort;
    final payload = <String, dynamic>{
      'timezone': _timezone,
      'ui_httpsredirect': _httpsRedirect,
      'ui_port': httpPort,
      'ui_httpsport': httpsPort,
    };
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.security.updateSystemGeneralOp(
        payload: payload,
        portsChanged: portsChanged,
      ),
      execute: (op) => vm.executeOperation(
        op,
        reloadGeneral: true,
        refreshDashboard: true,
      ),
      successMessage:
          AppLocalizations.of(context).opsSystemGeneralSettingsSaved,
    );
    if (ok && mounted) {
      setState(() => _hydrated = false);
    }
  }

  Future<void> _openAddNtpDialog(
    BuildContext context,
    SystemOpsViewModel vm,
  ) async {
    final result = await showDialog<({String address, bool prefer, bool iburst})>(
      context: context,
      builder: (_) => const _AddNtpServerDialog(),
    );
    if (result == null || result.address.isEmpty || !context.mounted) return;

    final payload = <String, dynamic>{
      'address': result.address,
      'prefer': result.prefer,
      'iburst': result.iburst,
      'burst': false,
      'minpoll': 6,
      'maxpoll': 10,
    };
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.security.saveNtpServerOp(payload: payload),
      execute: (op) => vm.executeOperation(op, reloadGeneral: true),
      successMessage:
          AppLocalizations.of(context).opsAddedNtpServer(result.address),
    );
  }

  Future<void> _openCreateApiKeyDialog(
    BuildContext context,
    SystemOpsViewModel vm,
  ) async {
    final l10n = AppLocalizations.of(context);
    final username =
        vm.currentAdminUser?.username ?? vm.repository.currentUsername ?? 'truenas_admin';

    final keyName = await showPoolDeckInputDialog(
      context: context,
      title: l10n.opsCreateTruenasApiKey,
      labelText: l10n.opsApiKeyName,
      hintText: l10n.opsEGHomepageDashboardBackup,
      fieldKey: const Key('apikey_name_input'),
      confirmButtonKey: const Key('apikey_create_submit_btn'),
      confirmLabel: l10n.opsPreviewIssue,
    );
    if (keyName == null || keyName.isEmpty || !context.mounted) return;

    final created =
        await PoolDeckActionRunner.of(context).runOperation<CreatedApiKeyResult>(
      context,
      operation: vm.repository.security.createApiKeyOp(
        name: keyName,
        username: username,
      ),
      execute: (op) => vm.executeOperation(op, reloadGeneral: true),
      successMessage: AppLocalizations.of(context).opsIssuedApiKey(keyName),
    );
    if (created != null && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) {
          final dialogL10n = AppLocalizations.of(dialogCtx);
          return PoolDeckDialog(
            title: Text(dialogL10n.opsCopyYourNewApiKey),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dialogL10n.opsForSecurityThisSecretKey,
                  style: Theme.of(dialogCtx).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                SelectableText(
                  created.keySecret,
                  key: const Key('apikey_created_secret_text'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            actions: [
              OutlinedButton.icon(
                onPressed: () => copyToClipboardWithFeedback(
                  dialogCtx,
                  created.keySecret,
                  message: dialogL10n.opsCopiedApiKey,
                ),
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(dialogL10n.opsCopyKey),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: Text(dialogL10n.opsDone),
              ),
            ],
          );
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<SystemOpsViewModel>();
    final dash = Provider.of<DashboardViewModel?>(context);
    final isPro = context.watch<AppPreferencesViewModel>().isProMode;
    final theme = Theme.of(context);
    final policy = SessionAccessPolicy.of(context);
    final pageDecision = policy.evaluateWrite(
      requiredMethods: const [
        'system.general.update',
        'system.ntpserver.create',
        'api_key.create',
      ],
    );

    _hydrateIfNeeded(vm);

    return SessionScopedLoader<SystemOpsViewModel>(
      shouldLoad: (v) =>
          (!v.generalLoaded && !v.loadingGeneral) || v.timezoneChoices.isEmpty,
      onLoad: (_, v) {
        _hydrated = false;
        unawaited(v.loadGeneralAndKeys());
        unawaited(v.ensureTimezoneChoicesLoaded());
      },
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        80 + MediaQuery.paddingOf(context).bottom,
      ),
      child: PoolDeckFormConstrainedBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pageDecision.isLocked)
              OpsReadOnlyNoticeBanner(decision: pageDecision),
            const ApiCompatLockBanner(
              methods: [
                'system.general.update',
                'system.ntpserver.create',
                'api_key.create',
              ],
              nativeWebUiPath: '/system/general',
            ),
            if (vm.loadingGeneral && !vm.generalLoaded)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  l10n.opsLoadingGeneralSettingsNtpApi,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            _buildGeneralSettingsCard(context, l10n, vm, isPro: isPro),
            const SizedBox(height: 14),
            _buildNtpServersCard(context, l10n, vm),
            const SizedBox(height: 14),
            _buildApiKeysCard(context, l10n, vm),
            if (dash?.snapshot != null) ...[
              const SizedBox(height: 14),
              _buildPowerControlCard(context, l10n, dash!, isPro: isPro),
              const SizedBox(height: 14),
              const ApiCompatibilityMatrixCard(),
            ],
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildGeneralSettingsCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required bool isPro,
  }) {
    final colors = context.semanticColors;
    final canEditGeneral = SessionAccessPolicy.of(context)
        .canWrite(const ['system.general.update']);
    final allTimezones = <String>{
      ..._quickTimezones,
      _timezone,
      ...vm.timezoneChoices.keys,
    }.toList()
      ..sort();
    return PoolDeckCollapsibleCard(
      key: const Key('general_settings_card'),
      leadingIcon: Icons.public_rounded,
      title: l10n.opsTruenasSystemGeneralHttps,
      summaryText: l10n.genTimezoneHttpsSummary(
        _timezone,
        _httpsRedirect ? l10n.statusEnabled : l10n.opsStatusOff,
      ),
      trailingBadge: SoftBadgePill(
        label: _httpsRedirect ? l10n.opsHttpsForced : l10n.opsHttpAllowed,
        color: _httpsRedirect ? colors.healthy : colors.attention,
      ),
      accentColor: _httpsRedirect ? colors.healthy : colors.attention,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildGeneralSettingsFields(
            l10n,
            allTimezones: allTimezones,
            isPro: isPro,
            canEditGeneral: canEditGeneral,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('general_settings_save_btn'),
              onPressed: (!canEditGeneral || vm.isBusy)
                  ? null
                  : () => _saveGeneral(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(l10n.opsPreviewSaveGeneral),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGeneralSettingsFields(
    AppLocalizations l10n, {
    required List<String> allTimezones,
    required bool isPro,
    required bool canEditGeneral,
  }) {
    return PoolDeckWriteScope(
      locked: !canEditGeneral,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tz in _quickTimezones)
                ChoiceChip(
                  label: Text(tz, style: const TextStyle(fontSize: 12)),
                  selected: _timezone == tz,
                  onSelected: !canEditGeneral
                      ? null
                      : (_) => setState(() => _timezone = tz),
                ),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const Key('general_timezone_dropdown'),
            initialValue: allTimezones.contains(_timezone)
                ? _timezone
                : allTimezones.first,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.opsSystemTimezone),
            items: [
              for (final tz in allTimezones)
                DropdownMenuItem(value: tz, child: Text(tz)),
            ],
            onChanged: !canEditGeneral
                ? null
                : (v) {
                    if (v != null) setState(() => _timezone = v);
                  },
          ),
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const Key('general_https_redirect_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.opsForceWebuiHttpHttpsRedirect),
              subtitle: Text(
                l10n.opsPreventsAccidentalPlaintextHttpCredential,
              ),
              value: _httpsRedirect,
              onChanged: !canEditGeneral
                  ? null
                  : (v) => setState(() => _httpsRedirect = v),
            ),
          ),
          if (isPro) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('general_http_port_input'),
                    controller: _httpPortCtrl,
                    enabled: canEditGeneral,
                    keyboardType: TextInputType.number,
                    decoration:
                        InputDecoration(labelText: l10n.opsHttpPortLabel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const Key('general_https_port_input'),
                    controller: _httpsPortCtrl,
                    enabled: canEditGeneral,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.opsHttpsPortLabel,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNtpServersCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final canCreateNtp = policy.canWrite(const ['system.ntpserver.create']);
    final canDeleteNtp = policy.canWrite(const ['system.ntpserver.delete']);
    return PoolDeckCollapsibleCard(
      key: const Key('general_ntp_card'),
      leadingIcon: Icons.schedule_rounded,
      title: l10n.opsNtpTimeSynchronizationServers,
      summaryText: l10n.opsNtpServerSConfiguredKeeps(
        vm.ntpServers.length.toString(),
      ),
      trailingBadge: SoftBadgePill(
        label: '${vm.ntpServers.length}',
        color: theme.colorScheme.primary,
      ),
      initiallyExpanded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.opsClockDrift30sBreaks2fa,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                key: const Key('ntp_add_btn'),
                onPressed: !canCreateNtp
                    ? null
                    : () => _openAddNtpDialog(context, vm),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(l10n.opsAdd),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final ntp in vm.ntpServers)
            ListTile(
              key: Key('ntp_row_${ntp.id}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                ntp.prefer ? Icons.star_rounded : Icons.access_time_rounded,
                size: 18,
                color: ntp.prefer ? colors.healthy : theme.colorScheme.primary,
              ),
              title: Text(
                ntp.address,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${ntp.prefer ? l10n.opsNtpPreferPrefix : ''}${ntp.iburst ? 'iBurst' : l10n.opsStandardLabel}',
              ),
              trailing: IconButton(
                key: Key('ntp_delete_${ntp.id}'),
                tooltip: l10n.acctDeleteAction,
                onPressed: (!canDeleteNtp || vm.isBusy)
                    ? null
                    : () => PoolDeckActionRunner.of(context)
                            .runOperationAction<void>(
                          context,
                          operation: vm.repository.security
                              .deleteNtpServerOp(server: ntp),
                          execute: (op) =>
                              vm.executeOperation(op, reloadGeneral: true),
                          successMessage: l10n.opsRemovedNtpServer(ntp.address),
                        ),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildApiKeysCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final activeKeyId = vm.activeSessionApiKeyId;
    return PoolDeckCollapsibleCard(
      key: const Key('general_apikeys_card'),
      leadingIcon: Icons.vpn_key_outlined,
      title: l10n.opsApiKeysManager,
      summaryText: l10n.opsIssuedKeySRevokeUnused(vm.apiKeys.length.toString()),
      trailingBadge: SoftBadgePill(
        label: '${vm.apiKeys.length}',
        color: theme.colorScheme.primary,
      ),
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.opsCleanUpOldDeviceKeys,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                key: const Key('apikey_create_btn'),
                onPressed: SessionAccessPolicy.of(context)
                        .canWrite(const ['api_key.create'])
                    ? () => _openCreateApiKeyDialog(context, vm)
                    : null,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(l10n.opsNewKey),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (vm.apiKeys.isEmpty)
            Text(l10n.opsNoApiKeysIssuedYet, style: theme.textTheme.bodySmall)
          else
            for (final k in vm.apiKeys)
              _buildApiKeyTile(
                context,
                l10n,
                vm,
                k,
                isCurrentSessionKey: activeKeyId != null && k.id == activeKeyId,
                colors: colors,
              ),
        ],
      ),
    );
  }

  Widget _buildApiKeyTile(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
    ApiKeyDto k, {
    required bool isCurrentSessionKey,
    required PoolDeckSemanticColors colors,
  }) {
    final theme = Theme.of(context);
    return ListTile(
      key: Key('apikey_row_${k.id}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        Icons.key_rounded,
        size: 18,
        color: isCurrentSessionKey ? colors.healthy : theme.colorScheme.primary,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              k.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (isCurrentSessionKey) ...[
            const SizedBox(width: 6),
            SoftBadgePill(label: l10n.opsCurrent, color: colors.healthy),
          ],
        ],
      ),
      subtitle: Text(
        'ID #${k.id} • ${k.username}'
        '${k.createdAt != null ? ' • ${k.createdAt!.toLocal().toString().substring(0, 10)}' : ''}',
      ),
      trailing: IconButton(
        key: Key('apikey_delete_${k.id}'),
        color: colors.critical,
        tooltip: isCurrentSessionKey
            ? l10n.opsActiveSessionKeyCannotBe
            : l10n.opsRevokeKey,
        onPressed: (!SessionAccessPolicy.of(context)
                    .canWrite(const ['api_key.delete']) ||
                vm.isBusy ||
                isCurrentSessionKey)
            ? null
            : () => PoolDeckActionRunner.of(context).runOperationAction<void>(
                  context,
                  operation: vm.repository.security.deleteApiKeyOp(key: k),
                  execute: (op) => vm.executeOperation(op, reloadGeneral: true),
                  successMessage: l10n.opsRevokedApiKey(k.name),
                ),
        icon: const Icon(Icons.delete_outline_rounded, size: 18),
      ),
    );
  }

  Widget _buildPowerControlCard(
    BuildContext context,
    AppLocalizations l10n,
    DashboardViewModel dash, {
    required bool isPro,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    final canReboot = policy.canWrite(const ['system.reboot']);
    final canShutdown = policy.canWrite(const ['system.shutdown']);
    return Card(
      key: const Key('general_power_control_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.opsNasHostPowerControl,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.opsGracefullyFlushZfsCachesAnd,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('device_reboot_nas_btn'),
                  onPressed: !canReboot
                      ? null
                      : () => runSystemPowerFlow(
                            context,
                            dash,
                            isShutdown: false,
                            showTech: isPro,
                          ),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: Text(l10n.uiRebootNas),
                ),
                OutlinedButton.icon(
                  key: const Key('device_shutdown_nas_btn'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.critical,
                  ),
                  onPressed: !canShutdown
                      ? null
                      : () => runSystemPowerFlow(
                            context,
                            dash,
                            isShutdown: true,
                            showTech: isPro,
                          ),
                  icon: const Icon(Icons.power_settings_new_rounded, size: 18),
                  label: Text(l10n.uiShutDownNas),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddNtpServerDialog extends StatefulWidget {
  const _AddNtpServerDialog();

  @override
  State<_AddNtpServerDialog> createState() => _AddNtpServerDialogState();
}

class _AddNtpServerDialogState extends State<_AddNtpServerDialog> {
  static const _presets = [
    'ntp.aliyun.com',
    'ntp.tencent.com',
    'time.cloudflare.com',
    'pool.ntp.org',
  ];

  final _addrCtrl = TextEditingController();
  bool _prefer = false;
  bool _iburst = true;

  @override
  void dispose() {
    _addrCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((
      address: _addrCtrl.text.trim(),
      prefer: _prefer,
      iburst: _iburst,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['system.ntpserver.create']);
    return PoolDeckDialog(
      title: Text(l10n.opsAddNtpTimeServer),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (writeDecision.isLocked)
            OpsReadOnlyNoticeBanner(decision: writeDecision),
          PoolDeckWriteScope(
            locked: writeDecision.isLocked,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in _presets)
                      ActionChip(
                        label:
                            Text(preset, style: const TextStyle(fontSize: 12)),
                        onPressed: () =>
                            setState(() => _addrCtrl.text = preset),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('ntp_address_input'),
                  controller: _addrCtrl,
                  textInputAction: TextInputAction.done,
                  onSubmitted: writeDecision.isLocked ? null : (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: l10n.opsNtpServerHostnameIp,
                    hintText: 'ntp.aliyun.com',
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _prefer,
                    onChanged: (v) => setState(() => _prefer = v ?? false),
                    title: Text(l10n.opsPreferThisServer),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _iburst,
                    onChanged: (v) => setState(() => _iburst = v ?? true),
                    title: Text(l10n.opsEnableIburst),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        FilledButton(
          key: const Key('ntp_add_submit_btn'),
          onPressed: writeDecision.isLocked ? null : _submit,
          child: Text(l10n.opsPreviewAdd),
        ),
      ],
    );
  }
}
