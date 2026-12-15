import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/ops/api_compat_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = context.read<SystemOpsViewModel>();
      vm.loadGeneralAndKeys();
      vm.ensureTimezoneChoicesLoaded();
    });
  }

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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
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
    final plan = vm.planUpdateSystemGeneral(
      payload: payload,
      portsChanged: portsChanged,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateSystemGeneral(payload),
      successMessage: AppLocalizations.of(context).opsSystemGeneralSettingsSaved,
    );
    if (ok && mounted) {
      setState(() => _hydrated = false);
    }
  }

  Future<void> _openAddNtpDialog(
    BuildContext context,
    SystemOpsViewModel vm,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final addrCtrl = TextEditingController();
    var prefer = false;
    var iburst = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(AppLocalizations.of(context).opsAddNtpTimeServer),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [
                      'ntp.aliyun.com',
                      'ntp.tencent.com',
                      'time.cloudflare.com',
                      'pool.ntp.org',
                    ])
                      ActionChip(
                        label: Text(preset, style: const TextStyle(fontSize: 12)),
                        onPressed: () => setModalState(() => addrCtrl.text = preset),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('ntp_address_input'),
                  controller: addrCtrl,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).opsNtpServerHostnameIp,
                    hintText: 'ntp.aliyun.com',
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: prefer,
                    onChanged: (v) => setModalState(() => prefer = v ?? false),
                    title: Text(AppLocalizations.of(context).opsPreferThisServer),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: iburst,
                    onChanged: (v) => setModalState(() => iburst = v ?? true),
                    title: Text(AppLocalizations.of(context).opsEnableIburst),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppLocalizations.of(context).tofuCancel),
            ),
            FilledButton(
              key: const Key('ntp_add_submit_btn'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(AppLocalizations.of(context).opsPreviewAdd),
            ),
          ],
        ),
      ),
    );

    final addr = addrCtrl.text.trim();
    addrCtrl.dispose();
    if (confirmed != true || addr.isEmpty || !context.mounted) return;

    final payload = <String, dynamic>{
      'address': addr,
      'prefer': prefer,
      'iburst': iburst,
      'burst': false,
      'minpoll': 6,
      'maxpoll': 10,
    };
    final plan = vm.planSaveNtpServer(payload: payload, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeSaveNtpServer(payload: payload),
      successMessage: AppLocalizations.of(context).opsAddedNtpServer((addr).toString()),
    );
  }

  Future<void> _openCreateApiKeyDialog(
    BuildContext context,
    SystemOpsViewModel vm,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final nameCtrl = TextEditingController();
    final username =
        vm.currentAdminUser?.username ?? vm.repository.currentUsername ?? 'truenas_admin';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context).opsCreateTruenasApiKey),
        content: TextField(
          key: const Key('apikey_name_input'),
          controller: nameCtrl,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).opsApiKeyName,
            hintText: AppLocalizations.of(context).opsEGHomepageDashboardBackup,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppLocalizations.of(context).tofuCancel),
          ),
          FilledButton(
            key: const Key('apikey_create_submit_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(AppLocalizations.of(context).opsPreviewIssue),
          ),
        ],
      ),
    );

    final keyName = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (confirmed != true || keyName.isEmpty || !context.mounted) return;

    final plan = vm.planCreateApiKey(
      name: keyName,
      username: username,
      isZh: isZh,
    );
    CreatedApiKeyResult? created;
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        created = await vm.executeCreateApiKey(
          name: keyName,
          username: username,
        );
      },
      successMessage: AppLocalizations.of(context).opsIssuedApiKey((keyName).toString()),
    );
    if (ok && created != null && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(AppLocalizations.of(context).opsCopyYourNewApiKey),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context).opsForSecurityThisSecretKey,
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              SelectableText(
                created!.keySecret,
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
              onPressed: () {
                Clipboard.setData(ClipboardData(text: created!.keySecret));
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text(AppLocalizations.of(context).opsCopiedApiKey),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: Text(AppLocalizations.of(context).opsCopyKey),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(AppLocalizations.of(context).opsDone),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final dash = Provider.of<DashboardViewModel?>(context);
    final prefs = context.watch<AppPreferencesViewModel>();
    final colors = context.semanticColors;
    final theme = Theme.of(context);

    _hydrateIfNeeded(vm);

    final allTimezones = <String>{
      ..._quickTimezones,
      _timezone,
      ...vm.timezoneChoices.keys,
    }.toList()
      ..sort();
    final activeKeyId = vm.activeSessionApiKeyId;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 80),
      child: PoolDeckFormConstrainedBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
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
              AppLocalizations.of(context).opsLoadingGeneralSettingsNtpApi,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

        // 1. System General Settings (Timezone, HTTPS Redirect, Ports)
        PoolDeckCollapsibleCard(
          key: const Key('general_settings_card'),
          leadingIcon: Icons.public_rounded,
          title: AppLocalizations.of(context).opsTruenasSystemGeneralHttps,
          summaryText: AppLocalizations.of(context).genTimezoneHttpsSummary(
            _timezone,
            _httpsRedirect
                ? AppLocalizations.of(context).statusEnabled
                : AppLocalizations.of(context).opsOffe3de,
          ),
          trailingBadge: SoftBadgePill(
            label: _httpsRedirect
                ? (AppLocalizations.of(context).opsHttpsForced)
                : (AppLocalizations.of(context).opsHttpAllowed),
            color: _httpsRedirect ? colors.healthy : colors.attention,
          ),
          accentColor: _httpsRedirect ? colors.healthy : colors.attention,
          initiallyExpanded: true,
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
                      onSelected: vm.isReadOnlySession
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
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).opsSystemTimezone,
                ),
                items: [
                  for (final tz in allTimezones)
                    DropdownMenuItem(value: tz, child: Text(tz)),
                ],
                onChanged: vm.isReadOnlySession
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
                  title: Text(
                    AppLocalizations.of(context).opsForceWebuiHttpHttpsRedirect,
                  ),
                  subtitle: Text(
                    AppLocalizations.of(context).opsPreventsAccidentalPlaintextHttpCredential,
                  ),
                  value: _httpsRedirect,
                  onChanged: vm.isReadOnlySession
                      ? null
                      : (v) => setState(() => _httpsRedirect = v),
                ),
              ),
              if (prefs.isProMode) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _httpPortCtrl,
                        enabled: !vm.isReadOnlySession,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'HTTP Port'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _httpsPortCtrl,
                        enabled: !vm.isReadOnlySession,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'HTTPS Port'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const Key('general_settings_save_btn'),
                  onPressed: (vm.isReadOnlySession || vm.isBusy)
                      ? null
                      : () => _saveGeneral(context, vm),
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(AppLocalizations.of(context).opsPreviewSaveGeneral),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. NTP Time Servers
        PoolDeckCollapsibleCard(
          key: const Key('general_ntp_card'),
          leadingIcon: Icons.schedule_rounded,
          title: AppLocalizations.of(context).opsNtpTimeSynchronizationServers,
          summaryText: AppLocalizations.of(context).opsNtpServerSConfiguredKeeps((vm.ntpServers.length).toString()),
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
                      AppLocalizations.of(context).opsClockDrift30sBreaks2fa,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    key: const Key('ntp_add_btn'),
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => _openAddNtpDialog(context, vm),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).opsAdd),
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
                    '${ntp.prefer ? 'Prefer • ' : ''}${ntp.iburst ? 'iBurst' : 'Standard'}',
                  ),
                  trailing: IconButton(
                    key: Key('ntp_delete_${ntp.id}'),
                    tooltip: AppLocalizations.of(context).acctDeletef6fd,
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () async {
                            final plan = vm.planDeleteNtpServer(
                              server: ntp,
                              isZh: isZh,
                            );
                            await confirmAndRunOpsAction(
                              context,
                              plan: plan,
                              action: () => vm.executeDeleteNtpServer(ntp.id),
                              successMessage: AppLocalizations.of(context).opsRemovedNtpServer((ntp.address).toString()),
                            );
                          },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. API Keys Management Center
        PoolDeckCollapsibleCard(
          key: const Key('general_apikeys_card'),
          leadingIcon: Icons.vpn_key_outlined,
          title: AppLocalizations.of(context).opsApiKeysManager,
          summaryText: AppLocalizations.of(context).opsIssuedKeySRevokeUnused((vm.apiKeys.length).toString()),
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
                      AppLocalizations.of(context).opsCleanUpOldDeviceKeys,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    key: const Key('apikey_create_btn'),
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => _openCreateApiKeyDialog(context, vm),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).opsNewKey),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (vm.apiKeys.isEmpty)
                Text(
                  AppLocalizations.of(context).opsNoApiKeysIssuedYet,
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final k in vm.apiKeys)
                  Builder(
                    builder: (context) {
                      final isCurrentSessionKey =
                          activeKeyId != null && k.id == activeKeyId;
                      return ListTile(
                        key: Key('apikey_row_${k.id}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.key_rounded,
                          size: 18,
                          color: isCurrentSessionKey
                              ? colors.healthy
                              : theme.colorScheme.primary,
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
                              SoftBadgePill(
                                label: AppLocalizations.of(context).opsCurrent,
                                color: colors.healthy,
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          'ID #${k.id} • ${k.username}'
                          '${k.createdAt != null ? ' • ${k.createdAt!.toLocal().toString().substring(0, 10)}' : ''}',
                        ),
                        trailing: IconButton(
                          key: Key('apikey_delete_${k.id}'),
                          tooltip: isCurrentSessionKey
                              ? (AppLocalizations.of(context).opsActiveSessionKeyCannotBe)
                              : (AppLocalizations.of(context).opsRevokeKey),
                          onPressed: (vm.isReadOnlySession ||
                                  vm.isBusy ||
                                  isCurrentSessionKey)
                              ? null
                              : () async {
                                  final plan = vm.planDeleteApiKey(
                                    key: k,
                                    isZh: isZh,
                                  );
                                  await confirmAndRunOpsAction(
                                    context,
                                    plan: plan,
                                    action: () => vm.executeDeleteApiKey(k.id),
                                    successMessage: AppLocalizations.of(context).opsRevokedApiKey((k.name).toString()),
                                  );
                                },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: isCurrentSessionKey
                                ? theme.disabledColor
                                : colors.critical,
                          ),
                        ),
                      );
                    },
                  ),
            ],
          ),
        ),
        if (dash?.snapshot != null) ...[
          const SizedBox(height: 14),
          Card(
            key: const Key('general_power_control_card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context).opsNasHostPowerControl,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppLocalizations.of(context).opsGracefullyFlushZfsCachesAnd,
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
                        onPressed: dash!.isReadOnlySession
                            ? null
                            : () => runSystemPowerFlow(
                                  context,
                                  dash,
                                  isShutdown: false,
                                  showTech: prefs.isProMode,
                                ),
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: Text(AppLocalizations.of(context).uiRebootNas),
                      ),
                      OutlinedButton.icon(
                        key: const Key('device_shutdown_nas_btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.critical,
                        ),
                        onPressed: dash.isReadOnlySession
                            ? null
                            : () => runSystemPowerFlow(
                                  context,
                                  dash,
                                  isShutdown: true,
                                  showTech: prefs.isProMode,
                                ),
                        icon: const Icon(
                          Icons.power_settings_new_rounded,
                          size: 18,
                        ),
                        label: Text(AppLocalizations.of(context).uiShutDownNas),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // 5. Server API Compatibility Diagnostics (moved out of Client Preferences)
          const ApiCompatibilityMatrixCard(),
        ],
      ],
      ),
      ),
    );
  }
}
