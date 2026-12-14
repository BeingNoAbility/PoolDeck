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
      successMessage: isZh
          ? '系统常规设置已保存！'
          : 'System general settings saved!',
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
          title: Text(isZh ? '添加 NTP 时间服务器' : 'Add NTP Time Server'),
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
                    labelText: isZh ? '服务器域名或 IP' : 'NTP Server Hostname / IP',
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
                    title: Text(isZh ? '设为首选服务器 (Prefer)' : 'Prefer this server'),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: iburst,
                    onChanged: (v) => setModalState(() => iburst = v ?? true),
                    title: Text(isZh ? '启用快速初始同步 (iBurst)' : 'Enable iBurst'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(isZh ? '取消' : 'Cancel'),
            ),
            FilledButton(
              key: const Key('ntp_add_submit_btn'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(isZh ? '预览并添加' : 'Preview & Add'),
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
      successMessage: isZh ? '已添加 NTP 服务器「$addr」。' : 'Added NTP server "$addr".',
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
        title: Text(isZh ? '签发新的 TrueNAS API Key' : 'Create TrueNAS API Key'),
        content: TextField(
          key: const Key('apikey_name_input'),
          controller: nameCtrl,
          decoration: InputDecoration(
            labelText: isZh ? '密钥用途名称' : 'API Key Name',
            hintText: isZh ? '例如：Homepage 看板 / 备份脚本' : 'e.g. Homepage Dashboard / Backup Script',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            key: const Key('apikey_create_submit_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isZh ? '预览并签发' : 'Preview & Issue'),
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
      successMessage: isZh ? '已签发 API Key「$keyName」！' : 'Issued API Key "$keyName"!',
    );
    if (ok && created != null && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isZh ? '请立即复制并保存此 API Key' : 'Copy Your New API Key Now'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isZh
                    ? '出于安全考虑，此明文密钥仅展示这一次，关闭弹窗后无法再次查看：'
                    : 'For security, this secret key is shown ONLY ONCE and cannot be retrieved again:',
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
                    content: Text(isZh ? '已复制 API Key' : 'Copied API Key'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: Text(isZh ? '复制密钥' : 'Copy Key'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isZh ? '我已妥善保存' : 'Done'),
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
              isZh ? '正在读取系统常规、NTP 与 API 密钥…' : 'Loading general settings, NTP & API keys…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

        // 1. System General Settings (Timezone, HTTPS Redirect, Ports)
        PoolDeckCollapsibleCard(
          key: const Key('general_settings_card'),
          leadingIcon: Icons.public_rounded,
          title: isZh ? 'TrueNAS 系统常规与管理安全' : 'TrueNAS System General & HTTPS',
          summaryText: isZh
              ? '时区：$_timezone · 强制 HTTPS：${_httpsRedirect ? '已开启' : '未开启'}'
              : 'Timezone: $_timezone • Force HTTPS: ${_httpsRedirect ? 'ON' : 'OFF'}',
          trailingBadge: SoftBadgePill(
            label: _httpsRedirect
                ? (isZh ? 'HTTPS 已强制' : 'HTTPS Forced')
                : (isZh ? '未强制 HTTPS' : 'HTTP Allowed'),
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
                  labelText: isZh ? '系统时区 (Timezone)' : 'System Timezone',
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
                    isZh
                        ? '管理后台强制 HTTP 自动跳转 HTTPS（推荐）'
                        : 'Force WebUI HTTP -> HTTPS Redirect (Recommended)',
                  ),
                  subtitle: Text(
                    isZh
                        ? '防止局域网误用明文 HTTP 访问管理端暴露管理员凭据。'
                        : 'Prevents accidental plaintext HTTP credential exposure on your LAN.',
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
                  label: Text(isZh ? '预览并保存常规设置' : 'Preview & Save General'),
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
          title: isZh ? 'NTP 网络时间同步服务器' : 'NTP Time Synchronization Servers',
          summaryText: isZh
              ? '已配置 ${vm.ntpServers.length} 个 NTP 服务器（保证 2FA 与证书时间精准）'
              : '${vm.ntpServers.length} NTP server(s) configured (keeps 2FA & TLS clocks synced)',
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
                      isZh
                          ? '时钟偏移超过 30 秒会导致 2FA 动态码失败，建议至少保留 2 个稳定 NTP 节点。'
                          : 'Clock drift >30s breaks 2FA TOTP codes; keep at least 2 reliable NTP peers.',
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
                    label: Text(isZh ? '添加' : 'Add'),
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
                    tooltip: isZh ? '删除' : 'Delete',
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
                              successMessage: isZh
                                  ? '已移除 NTP 服务器「${ntp.address}」。'
                                  : 'Removed NTP server "${ntp.address}".',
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
          title: isZh ? 'API 密钥管理中心 (API Keys)' : 'API Keys Manager',
          summaryText: isZh
              ? '共 ${vm.apiKeys.length} 把已签发密钥 · 支持撤销旧设备遗留密钥'
              : '${vm.apiKeys.length} issued key(s) • Revoke unused device keys safely',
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
                      isZh
                          ? '可在此清理卸载或更换手机后遗留的旧密钥，或为 Homepage / 自动化脚本签发独立密钥。'
                          : 'Clean up old device keys or mint dedicated keys for integrations like Homepage.',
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
                    label: Text(isZh ? '新建密钥' : 'New Key'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (vm.apiKeys.isEmpty)
                Text(
                  isZh ? '暂无已签发的 API 密钥。' : 'No API keys issued yet.',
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
                                label: isZh ? '当前会话' : 'Current',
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
                              ? (isZh ? '当前正在使用此密钥，不可直接撤销' : 'Active session key cannot be revoked here')
                              : (isZh ? '撤销此密钥' : 'Revoke key'),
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
                                    successMessage: isZh
                                        ? '已撤销 API 密钥「${k.name}」。'
                                        : 'Revoked API key "${k.name}".',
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
                    isZh ? '主机电源控制（安全刷盘）' : 'NAS Host Power Control',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isZh
                        ? '通过 TrueNAS 官方中间件安全刷盘并重启或关闭服务器（需输入主机名二次确认）。'
                        : 'Gracefully flush ZFS caches and reboot or shut down TrueNAS (requires hostname confirmation).',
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
                        label: Text(isZh ? '重启 NAS' : 'Reboot NAS'),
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
                        label: Text(isZh ? '安全关机' : 'Shut Down NAS'),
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
