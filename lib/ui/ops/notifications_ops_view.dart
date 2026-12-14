import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/ops/service_config_sheets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

/// Unified Notifications & Alerts Center:
/// - 3-step live notification pipeline status (SMTP -> Admin Email -> Alert Channels)
/// - Plain-language SMTP presets (QQ / 163 / Gmail / Outlook / Custom) + Test Email
/// - Collapsible Alert Services CRUD (Email / Telegram / Slack / Mattermost / Custom JSON)
/// - Collapsible Alert Classes level/frequency overrides (`alertclasses.*`)
class NotificationsOpsView extends StatefulWidget {
  const NotificationsOpsView({super.key});

  @override
  State<NotificationsOpsView> createState() => _NotificationsOpsViewState();
}

class _NotificationsOpsViewState extends State<NotificationsOpsView> {
  final _fromEmailCtrl = TextEditingController();
  final _fromNameCtrl = TextEditingController();
  final _serverCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '587');
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _adminEmailCtrl = TextEditingController();

  String _selectedPresetId = 'custom';
  String _security = 'TLS';
  bool _smtpAuth = true;
  bool _syncAdminEmail = true;
  bool _autoCreateEmailAlert = false;
  bool _hydratedFromServer = false;
  bool _obscurePass = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ops = context.read<SystemOpsViewModel>();
      ops.loadNotifications();
      ops.loadServices();
    });
  }

  @override
  void dispose() {
    _fromEmailCtrl.dispose();
    _fromNameCtrl.dispose();
    _serverCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _adminEmailCtrl.dispose();
    super.dispose();
  }

  void _hydrateIfNeeded(SystemOpsViewModel vm) {
    if (!vm.notificationsLoaded || _hydratedFromServer) return;
    _hydratedFromServer = true;
    final cfg = vm.mailConfig;
    _fromEmailCtrl.text = cfg.fromEmail;
    _fromNameCtrl.text = cfg.fromName.isEmpty ? 'TrueNAS' : cfg.fromName;
    _serverCtrl.text = cfg.outgoingServer;
    _portCtrl.text = cfg.port.toString();
    _userCtrl.text = cfg.user;
    _security = const {'PLAIN', 'SSL', 'TLS'}.contains(cfg.security)
        ? cfg.security
        : 'TLS';
    _smtpAuth = cfg.smtp;

    final admin = vm.currentAdminUser;
    if (admin != null && admin.email.isNotEmpty) {
      _adminEmailCtrl.text = admin.email;
    } else if (cfg.fromEmail.isNotEmpty) {
      _adminEmailCtrl.text = cfg.fromEmail;
    }

    // Match preset if outgoing server matches a well-known provider.
    _selectedPresetId = 'custom';
    for (final p in MailProviderPreset.presets) {
      if (p.server.isNotEmpty &&
          p.server.toLowerCase() == cfg.outgoingServer.toLowerCase()) {
        _selectedPresetId = p.id;
        break;
      }
    }

    final hasEmailChannel = vm.alertServices.any(
      (a) => a.type.toLowerCase() == 'mail' && a.enabled,
    );
    _autoCreateEmailAlert = !hasEmailChannel;
  }

  void _applyPreset(MailProviderPreset preset) {
    setState(() {
      _selectedPresetId = preset.id;
      if (preset.server.isNotEmpty) {
        _serverCtrl.text = preset.server;
        _portCtrl.text = preset.port.toString();
        _security = preset.security;
        _smtpAuth = true;
      }
    });
  }

  Future<void> _saveMailConfig(BuildContext context, SystemOpsViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final fromEmail = _fromEmailCtrl.text.trim();
    final server = _serverCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 587;
    if (server.isEmpty || fromEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh
                ? '请至少填写发件人邮箱地址与 SMTP 服务器地址。'
                : 'Please fill in both From Email and Outgoing SMTP Server.',
          ),
        ),
      );
      return;
    }

    final payload = <String, dynamic>{
      'fromemail': fromEmail,
      'fromname': _fromNameCtrl.text.trim().isEmpty
          ? 'TrueNAS'
          : _fromNameCtrl.text.trim(),
      'outgoingserver': server,
      'port': port,
      'security': _security,
      'smtp': _smtpAuth,
      if (_smtpAuth)
        'user': _userCtrl.text.trim().isEmpty
            ? fromEmail
            : _userCtrl.text.trim(),
      if (_smtpAuth && _passCtrl.text.isNotEmpty) 'pass': _passCtrl.text,
    };

    final admin = vm.currentAdminUser;
    final effectiveAdminEmail = _adminEmailCtrl.text.trim().isNotEmpty
        ? _adminEmailCtrl.text.trim()
        : fromEmail;
    final adminEmailToSave = _syncAdminEmail && effectiveAdminEmail.isNotEmpty
        ? effectiveAdminEmail
        : null;
    final shouldCreateAlert = _autoCreateEmailAlert &&
        !vm.alertServices.any((a) => a.type.toLowerCase() == 'mail' && a.enabled);

    final plan = vm.planUpdateMailConfig(
      mailPayload: payload,
      adminUserId: adminEmailToSave != null ? admin?.id : null,
      adminUsername: admin?.username,
      adminEmail: adminEmailToSave,
      createDefaultEmailAlertService: shouldCreateAlert,
      isZh: isZh,
    );

    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateMailConfig(
        mailPayload: payload,
        adminUserId: adminEmailToSave != null ? admin?.id : null,
        adminEmail: adminEmailToSave,
        createDefaultEmailAlertService: shouldCreateAlert,
      ),
      successMessage: isZh
          ? '发信邮箱与告警通知链路已保存！建议点击「发送测试邮件」验证连通性。'
          : 'Email & alert notification settings saved! Click "Send Test Email" to verify.',
    );
    if (ok && mounted) {
      _passCtrl.clear();
      setState(() => _hydratedFromServer = false);
    }
  }

  Future<void> _sendTestEmail(BuildContext context, SystemOpsViewModel vm) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final recipient = _adminEmailCtrl.text.trim().isNotEmpty
        ? _adminEmailCtrl.text.trim()
        : _fromEmailCtrl.text.trim();
    final plan = vm.planSendTestMail(toEmail: recipient, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      riskTier: OperationRiskTier.low,
      action: () => vm.executeSendTestMail(toEmail: recipient, isZh: isZh),
      successMessage: isZh
          ? '测试邮件发送成功！请查收收件箱（如未收到请检查垃圾箱）。'
          : 'Test email sent successfully! Check your inbox.',
    );
  }

  Future<void> _openAlertServiceEditor(
    BuildContext context,
    SystemOpsViewModel vm, {
    AlertServiceDto? existing,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AlertServiceEditorDialog(
        existing: existing,
        defaultEmail: _adminEmailCtrl.text.trim().isNotEmpty
            ? _adminEmailCtrl.text.trim()
            : vm.mailConfig.fromEmail,
      ),
    );
    if (saved == true && mounted) {
      await vm.loadNotifications(force: true);
    }
  }

  Future<void> _openAlertClassRuleDialog(
    BuildContext context,
    SystemOpsViewModel vm,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final classCtrl = TextEditingController();
    String selectedPolicy = 'NEVER';
    String selectedLevel = 'WARNING';
    final commonClasses = const [
      'ScrubFinished',
      'SMART',
      'PoolUpgraded',
      'ReplicationSuccess',
      'SmbLegacyProtocol',
      'CertificateIsExpiringSoon',
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(isZh ? '添加告警类型频率/静音规则' : 'Add Alert Class Policy Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isZh
                      ? '选择常用 TrueNAS 告警类名或手动输入，自定义推送频率（如将非关键提醒设为「从不发送」避免邮箱刷屏）。'
                      : 'Choose a common TrueNAS alert class or enter one manually to customize frequency (e.g. NEVER to mute noisy notices).',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final cls in commonClasses)
                      ActionChip(
                        label: Text(cls, style: const TextStyle(fontSize: 12)),
                        onPressed: () => setModalState(() => classCtrl.text = cls),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('alert_class_name_input'),
                  controller: classCtrl,
                  decoration: InputDecoration(
                    labelText: isZh ? '告警类名 (Alert Class)' : 'Alert Class Name',
                    hintText: 'ScrubFinished',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectedPolicy,
                  decoration: InputDecoration(
                    labelText: isZh ? '发送频率策略' : 'Notification Frequency',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'IMMEDIATELY',
                      child: Text(isZh ? '立即推送 (IMMEDIATELY)' : 'Immediately'),
                    ),
                    DropdownMenuItem(
                      value: 'HOURLY',
                      child: Text(isZh ? '每小时汇总 (HOURLY)' : 'Hourly'),
                    ),
                    DropdownMenuItem(
                      value: 'DAILY',
                      child: Text(isZh ? '每日汇总 (DAILY)' : 'Daily'),
                    ),
                    DropdownMenuItem(
                      value: 'NEVER',
                      child: Text(isZh ? '静音 / 不推送 (NEVER)' : 'Never (Mute)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedPolicy = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectedLevel,
                  decoration: InputDecoration(
                    labelText: isZh ? '告警级别' : 'Severity Level',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'INFO', child: Text('INFO')),
                    DropdownMenuItem(value: 'NOTICE', child: Text('NOTICE')),
                    DropdownMenuItem(value: 'WARNING', child: Text('WARNING')),
                    DropdownMenuItem(value: 'ERROR', child: Text('ERROR')),
                    DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL')),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedLevel = v);
                  },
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
              key: const Key('alert_class_rule_save_btn'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(isZh ? '预览并保存' : 'Preview & Save'),
            ),
          ],
        ),
      ),
    );

    final clsName = classCtrl.text.trim();
    classCtrl.dispose();
    if (confirmed != true || clsName.isEmpty || !context.mounted) return;

    final nextMap = <String, Map<String, dynamic>>{
      for (final e in vm.alertClasses.rules.entries) e.key: e.value.toJson(),
      clsName: {'level': selectedLevel, 'policy': selectedPolicy},
    };
    final plan = vm.planUpdateAlertClasses(
      classesPayload: nextMap,
      isZh: isZh,
    );
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateAlertClasses(nextMap),
      successMessage: isZh
          ? '告警类型策略「$clsName」已更新。'
          : 'Alert class policy for "$clsName" saved.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final colors = context.semanticColors;
    final theme = Theme.of(context);

    _hydrateIfNeeded(vm);

    final smtpReady = vm.mailConfig.isConfigured;
    final adminEmailReady = (vm.currentAdminUser?.email.isNotEmpty ?? false);
    final enabledChannels = vm.alertServices.where((a) => a.enabled).length;
    final channelsReady = enabledChannels > 0;
    final activePreset = MailProviderPreset.presets.firstWhere(
      (p) => p.id == _selectedPresetId,
      orElse: () => MailProviderPreset.presets.last,
    );
    final isPro = prefs.isProMode;
    final showRawSmtpFields = isPro || _selectedPresetId == 'custom';
    final hasNonEmailChannels = vm.alertServices.any(
      (a) => a.type.toLowerCase() != 'mail',
    );
    final showExternalChannelsCard = isPro || hasNonEmailChannels;
    final showAlertClassesCard = isPro || vm.alertClasses.rules.isNotEmpty;
    final upsConfigured = vm.upsConfig.configured;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 80),
      child: PoolDeckFormConstrainedBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
        if (vm.loadingNotifications && !vm.notificationsLoaded)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              isZh ? '正在读取 TrueNAS 邮件与告警配置…' : 'Loading TrueNAS mail & alert settings…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

        // 1. 3-Step Alert Delivery Pipeline Overview Strip
        Card(
          key: const Key('notifications_pipeline_card'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.notifications_active_rounded,
                      color: theme.colorScheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isZh ? '异常告警送达链路自检（三步闭环）' : 'Alert Delivery Pipeline Check (3 Steps)',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: isZh ? '刷新' : 'Refresh',
                      onPressed: vm.loadingNotifications
                          ? null
                          : () {
                              setState(() => _hydratedFromServer = false);
                              vm.loadNotifications(force: true);
                            },
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _PipelineStepPill(
                      step: '1',
                      label: isZh ? '发信邮箱 (SMTP)' : 'Outbound SMTP',
                      ok: smtpReady,
                      colors: colors,
                    ),
                    _PipelineStepPill(
                      step: '2',
                      label: isZh ? '管理员收件邮箱' : 'Admin Recipient',
                      ok: adminEmailReady,
                      colors: colors,
                    ),
                    _PipelineStepPill(
                      step: '3',
                      label: isZh
                          ? '告警推送通道 ($enabledChannels 已启)'
                          : 'Alert Channels ($enabledChannels on)',
                      ok: channelsReady,
                      colors: colors,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Outbound Email (SMTP) Setup Card (Collapsible; auto-expanded if unconfigured)
        PoolDeckCollapsibleCard(
          key: const Key('notifications_mail_card'),
          leadingIcon: Icons.mail_outline_rounded,
          title: isPro
              ? (isZh ? '系统发信邮箱 (SMTP) 与管理员收件箱' : 'System Email (SMTP) & Admin Recipient')
              : (isZh ? '机器异常时邮件通知我（三步合一）' : 'Email Alerts Setup (3-in-1)'),
          summaryText: smtpReady
              ? (isPro
                  ? '${vm.mailConfig.outgoingServer}:${vm.mailConfig.port} (${vm.mailConfig.security})'
                  : (isZh ? '已配置通知邮箱：${vm.mailConfig.fromEmail}' : 'Alert email ready: ${vm.mailConfig.fromEmail}'))
              : (isZh ? '未配置 · 选邮箱填授权码，1 分钟配好坏盘提醒' : 'Not configured • Pick provider & set up in 1 minute'),
          trailingBadge: SoftBadgePill(
            label: smtpReady
                ? (isZh ? '已配置' : 'Configured')
                : (isZh ? '待配置' : 'Setup Needed'),
            color: smtpReady ? colors.healthy : colors.attention,
          ),
          accentColor: smtpReady ? colors.healthy : colors.attention,
          initiallyExpanded: !smtpReady,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isZh ? '快捷邮箱预设（自动填入服务器与加密端口）' : 'Quick SMTP Provider Presets',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in MailProviderPreset.presets)
                    ChoiceChip(
                      key: Key('mail_preset_${preset.id}'),
                      label: Text(isZh ? preset.labelZh : preset.labelEn),
                      selected: _selectedPresetId == preset.id,
                      onSelected: vm.isReadOnlySession
                          ? null
                          : (_) => _applyPreset(preset),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                isZh ? activePreset.hintZh : activePreset.hintEn,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('mail_from_email_input'),
                controller: _fromEmailCtrl,
                enabled: !vm.isReadOnlySession,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: isZh ? '发件人邮箱地址' : 'From Email Address',
                  hintText: 'nas-alerts@example.com',
                ),
              ),
              if (showRawSmtpFields) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        key: const Key('mail_server_input'),
                        controller: _serverCtrl,
                        enabled: !vm.isReadOnlySession,
                        decoration: InputDecoration(
                          labelText: isZh ? 'SMTP 发信服务器' : 'Outgoing SMTP Server',
                          hintText: 'smtp.qq.com',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        key: const Key('mail_port_input'),
                        controller: _portCtrl,
                        enabled: !vm.isReadOnlySession,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: isZh ? '端口' : 'Port',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: const Key('mail_security_dropdown'),
                  initialValue: _security,
                  decoration: InputDecoration(
                    labelText: isZh ? '传输加密方式' : 'Transport Security',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'SSL', child: Text('SSL / Implicit TLS (465)')),
                    DropdownMenuItem(value: 'TLS', child: Text('STARTTLS / TLS (587)')),
                    DropdownMenuItem(value: 'PLAIN', child: Text('Plain (25 - LAN Relay only)')),
                  ],
                  onChanged: vm.isReadOnlySession
                      ? null
                      : (v) {
                          if (v != null) setState(() => _security = v);
                        },
                ),
                const SizedBox(height: 8),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(isZh ? '启用 SMTP 账号密码认证' : 'Use SMTP Authentication'),
                    value: _smtpAuth,
                    onChanged: vm.isReadOnlySession
                        ? null
                        : (v) => setState(() => _smtpAuth = v),
                  ),
                ),
              ],
              if (_smtpAuth) ...[
                if (showRawSmtpFields) ...[
                  TextField(
                    key: const Key('mail_user_input'),
                    controller: _userCtrl,
                    enabled: !vm.isReadOnlySession,
                    decoration: InputDecoration(
                      labelText: isZh ? 'SMTP 账号（通常同发件邮箱）' : 'SMTP Username',
                    ),
                  ),
                  const SizedBox(height: 10),
                ] else
                  const SizedBox(height: 10),
                TextField(
                  key: const Key('mail_pass_input'),
                  controller: _passCtrl,
                  enabled: !vm.isReadOnlySession,
                  obscureText: _obscurePass,
                  decoration: InputDecoration(
                    labelText: isPro
                        ? (isZh ? 'SMTP 密码 / 授权码' : 'SMTP Password / App Password')
                        : (isZh ? '邮箱授权码 / 应用专用密码' : 'Email App Password / Auth Code'),
                    hintText: vm.mailConfig.hasPassword
                        ? (isZh ? '已保存密码（留空则保持不变）' : 'Saved (leave blank to keep existing)')
                        : null,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePass
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePass = !_obscurePass),
                    ),
                  ),
                ),
              ],
              if (prefs.isProMode) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _fromNameCtrl,
                  enabled: !vm.isReadOnlySession,
                  decoration: InputDecoration(
                    labelText: isZh ? '发件人显示名称 (fromname)' : 'From Display Name (fromname)',
                  ),
                ),
              ],
              const Divider(height: 22),
              TextField(
                key: const Key('mail_admin_recipient_input'),
                controller: _adminEmailCtrl,
                enabled: !vm.isReadOnlySession,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: isZh ? '管理员报警收件邮箱' : 'Admin Alert Recipient Email',
                  hintText: 'admin@example.com',
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _syncAdminEmail,
                  onChanged: vm.isReadOnlySession
                      ? null
                      : (v) => setState(() => _syncAdminEmail = v ?? true),
                  title: Text(
                    isZh
                        ? '保存时同步写入当前管理员账号邮箱（确保 TrueNAS 系统告警知道发给谁）'
                        : 'Also update current admin account email so system alerts know where to deliver',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
              if (!vm.alertServices.any((a) => a.type.toLowerCase() == 'mail' && a.enabled))
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _autoCreateEmailAlert,
                    onChanged: vm.isReadOnlySession
                        ? null
                        : (v) => setState(() => _autoCreateEmailAlert = v ?? true),
                    title: Text(
                      isZh
                          ? '顺手自动启用 1 条 Email 故障推送通道（WARNING 及以上立即通知）'
                          : 'Automatically create & enable an Email alert channel (WARNING+)',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const Key('mail_save_btn'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _saveMailConfig(context, vm),
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: Text(isZh ? '预览并保存邮箱配置' : 'Preview & Save Email'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('mail_send_test_btn'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _sendTestEmail(context, vm),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: Text(isZh ? '发送测试邮件' : 'Send Test Email'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2b. UPS Power Outage Protection (Mode-invariant: stays in Alerts & UPS in BOTH Simple and Pro)
        Card(
          key: const Key('simple_ups_protection_card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.battery_charging_full_rounded,
                    color: upsConfigured ? colors.healthy : theme.colorScheme.primary,
                    size: 26,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isZh ? 'UPS 停电自动安全关机' : 'UPS Power Outage Protection',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          upsConfigured
                              ? (isZh
                                  ? '已绑定 UPS（${vm.upsConfig.driver}），停电时自动安全刷盘保护硬盘。'
                                  : 'UPS active (${vm.upsConfig.driver}) — safe auto-shutdown armed.')
                              : (isZh
                                  ? '若 NAS 接有山特/APC/雷迪司等 USB 备用电源，点此 1 分钟开启停电自动关机防丢数据。'
                                  : 'Connect a USB UPS (APC/CyberPower/Eaton) so TrueNAS shuts down safely on outages.'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonalIcon(
                    key: const Key('simple_ups_configure_btn'),
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => UpsConfigSheet.show(context),
                    icon: const Icon(Icons.settings_input_component_rounded, size: 17),
                    label: Text(
                      upsConfigured
                          ? (isZh ? '修改配置' : 'Configure')
                          : (isZh ? '配置 UPS' : 'Set Up UPS'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),

        // 3. Alert Notification Services (`alertservice.*`)
        if (showExternalChannelsCard) ...[
        PoolDeckCollapsibleCard(
          key: const Key('notifications_alert_services_card'),
          leadingIcon: Icons.campaign_outlined,
          title: isZh ? '外部告警推送通道' : 'Alert Notification Channels',
          summaryText: isZh
              ? '共 ${vm.alertServices.length} 个通道，其中 $enabledChannels 个已启用（支持邮件 / Telegram / Slack 等）'
              : '${vm.alertServices.length} channel(s), $enabledChannels enabled (Email / Telegram / Slack)',
          trailingBadge: SoftBadgePill(
            label: '$enabledChannels / ${vm.alertServices.length}',
            color: channelsReady ? colors.healthy : colors.attention,
          ),
          accentColor: channelsReady ? colors.healthy : colors.attention,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isZh
                          ? '至少保持 1 个通道启用，硬盘故障、阵列降级或高温时才能第一时间收到提醒。'
                          : 'Keep at least 1 channel enabled so drive faults or pool degradation never go unnoticed.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    key: const Key('add_alert_service_btn'),
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => _openAlertServiceEditor(context, vm),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(isZh ? '新建通道' : 'Add Channel'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (vm.alertServices.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    isZh ? '暂未配置任何外部告警通道。' : 'No external alert services configured yet.',
                    style: theme.textTheme.bodySmall,
                  ),
                )
              else
                for (final svc in vm.alertServices) ...[
                  PoolDeckCollapsibleRow(
                    rowKey: Key('alert_service_row_${svc.id}'),
                    title: svc.name,
                    summaryHint: '${svc.type} • ${svc.level}',
                    statusLabel: svc.enabled
                        ? (isZh ? '已启用' : 'Enabled')
                        : (isZh ? '已停用' : 'Disabled'),
                    accentColor: svc.enabled ? colors.healthy : colors.attention,
                    icon: _iconForAlertType(svc.type),
                    expandedBody: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (svc.attributes.isNotEmpty)
                          Text(
                            '${isZh ? '通道参数' : 'Channel attributes'}: '
                            '${svc.attributes.keys.join(', ')}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              key: Key('alert_service_test_${svc.id}'),
                              onPressed: (vm.isReadOnlySession || vm.isBusy)
                                  ? null
                                  : () async {
                                      final payload = <String, dynamic>{
                                        'name': svc.name,
                                        'level': svc.level,
                                        'enabled': svc.enabled,
                                        'attributes': <String, dynamic>{
                                          ...svc.attributes,
                                          'type': svc.type,
                                        },
                                      };
                                      final plan = vm.planTestAlertService(
                                        payload: payload,
                                        isZh: isZh,
                                      );
                                      await confirmAndRunOpsAction(
                                        context,
                                        plan: plan,
                                        action: () =>
                                            vm.executeTestAlertService(payload),
                                        successMessage: isZh
                                            ? '已向「${svc.name}」发送测试告警！'
                                            : 'Test alert delivered to "${svc.name}"!',
                                      );
                                    },
                              icon: const Icon(Icons.send_outlined, size: 16),
                              label: Text(isZh ? '发送测试' : 'Test'),
                            ),
                            OutlinedButton.icon(
                              key: Key('alert_service_edit_${svc.id}'),
                              onPressed: vm.isReadOnlySession
                                  ? null
                                  : () => _openAlertServiceEditor(
                                        context,
                                        vm,
                                        existing: svc,
                                      ),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: Text(isZh ? '编辑' : 'Edit'),
                            ),
                            OutlinedButton.icon(
                              key: Key('alert_service_delete_${svc.id}'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colors.critical,
                              ),
                              onPressed: (vm.isReadOnlySession || vm.isBusy)
                                  ? null
                                  : () async {
                                      final plan = vm.planDeleteAlertService(
                                        service: svc,
                                        isZh: isZh,
                                      );
                                      await confirmAndRunOpsAction(
                                        context,
                                        plan: plan,
                                        action: () =>
                                            vm.executeDeleteAlertService(svc.id),
                                        successMessage: isZh
                                            ? '已删除告警通道「${svc.name}」。'
                                            : 'Deleted alert service "${svc.name}".',
                                      );
                                    },
                              icon: const Icon(Icons.delete_outline_rounded, size: 16),
                              label: Text(isZh ? '删除' : 'Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        ],

        // 4. Alert Classes Policy (`alertclasses.*`) — Collapsed by default
        if (showAlertClassesCard)
        PoolDeckCollapsibleCard(
          key: const Key('notifications_alert_classes_card'),
          leadingIcon: Icons.tune_rounded,
          title: isZh ? '高级：按告警类型静音或调整频率' : 'Advanced: Alert Class Rules & Muting',
          summaryText: vm.alertClasses.rules.isEmpty
              ? (isZh ? '当前全部使用 TrueNAS 默认推送策略' : 'Using TrueNAS defaults for all alert classes')
              : (isZh
                  ? '已自定义 ${vm.alertClasses.rules.length} 条告警类型策略'
                  : '${vm.alertClasses.rules.length} custom alert class override(s)'),
          trailingBadge: SoftBadgePill(
            label: '${vm.alertClasses.rules.length}',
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
                          ? '可针对特定告警类覆盖级别或推送周期（如把某些常态通知改为每日汇总或 NEVER 静音）。'
                          : 'Override severity or delivery policy for specific TrueNAS alert classes (e.g. DAILY or NEVER).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: const Key('add_alert_class_rule_btn'),
                    onPressed: vm.isReadOnlySession
                        ? null
                        : () => _openAlertClassRuleDialog(context, vm),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(isZh ? '新增规则' : 'Add Rule'),
                  ),
                ],
              ),
              if (vm.alertClasses.rules.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final rule in vm.alertClasses.rules.values)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      rule.className,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${rule.level ?? 'DEFAULT'} • ${rule.policy ?? 'DEFAULT'}',
                    ),
                    trailing: IconButton(
                      tooltip: isZh ? '恢复默认' : 'Reset to default',
                      onPressed: vm.isReadOnlySession
                          ? null
                          : () async {
                              final next = <String, Map<String, dynamic>>{
                                for (final e in vm.alertClasses.rules.entries)
                                  if (e.key != rule.className)
                                    e.key: e.value.toJson(),
                              };
                              final plan = vm.planUpdateAlertClasses(
                                classesPayload: next,
                                isZh: isZh,
                              );
                              await confirmAndRunOpsAction(
                                context,
                                plan: plan,
                                action: () => vm.executeUpdateAlertClasses(next),
                                successMessage: isZh
                                    ? '已恢复「${rule.className}」为默认策略。'
                                    : 'Reset "${rule.className}" to default policy.',
                              );
                            },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const ProModeSignpostBanner(
          signpostId: 'notifications_pro',
          messageZh: '需要自定义 SMTP 底层参数、接入 Telegram/Slack/Webhook 通道或按告警类别静音？',
          messageEn: 'Need raw SMTP tuning, Telegram/Slack/Webhook channels, or per-class alert muting?',
        ),
      ],
      ),
      ),
    );
  }

  IconData _iconForAlertType(String type) {
    return switch (type.toLowerCase()) {
      'mail' => Icons.mail_rounded,
      'telegram' => Icons.send_rounded,
      'slack' || 'mattermost' => Icons.forum_rounded,
      _ => Icons.notifications_rounded,
    };
  }
}

class _PipelineStepPill extends StatelessWidget {
  const _PipelineStepPill({
    required this.step,
    required this.label,
    required this.ok,
    required this.colors,
  });

  final String step;
  final String label;
  final bool ok;
  final PoolDeckSemanticColors colors;

  @override
  Widget build(BuildContext context) {
    final tint = ok ? colors.healthy : colors.attention;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tint.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 15,
            color: tint,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '$step. $label',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: tint,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertServiceEditorDialog extends StatefulWidget {
  const _AlertServiceEditorDialog({
    this.existing,
    this.defaultEmail = '',
  });

  final AlertServiceDto? existing;
  final String defaultEmail;

  @override
  State<_AlertServiceEditorDialog> createState() =>
      _AlertServiceEditorDialogState();
}

class _AlertServiceEditorDialogState extends State<_AlertServiceEditorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _botTokenCtrl;
  late final TextEditingController _chatIdsCtrl;
  late final TextEditingController _webhookUrlCtrl;
  late final TextEditingController _channelCtrl;
  late final TextEditingController _customJsonCtrl;

  String _type = 'Mail';
  String _level = 'WARNING';
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _type = ex?.type ?? 'Mail';
    _level = ex?.level ?? 'WARNING';
    _enabled = ex?.enabled ?? true;
    final attrs = ex?.attributes ?? const <String, dynamic>{};

    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _emailCtrl = TextEditingController(
      text: attrs['email']?.toString() ?? widget.defaultEmail,
    );
    _botTokenCtrl = TextEditingController(
      text: attrs['bot_token']?.toString() ?? '',
    );
    final rawChats = attrs['chat_ids'];
    _chatIdsCtrl = TextEditingController(
      text: rawChats is List ? rawChats.join(', ') : '',
    );
    _webhookUrlCtrl = TextEditingController(
      text: attrs['url']?.toString() ?? '',
    );
    _channelCtrl = TextEditingController(
      text: attrs['channel']?.toString() ?? '',
    );
    _customJsonCtrl = TextEditingController(
      text: attrs.isEmpty ? '{}' : const JsonEncoder.withIndent('  ').convert(attrs),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _botTokenCtrl.dispose();
    _chatIdsCtrl.dispose();
    _webhookUrlCtrl.dispose();
    _channelCtrl.dispose();
    _customJsonCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _buildAttributes(bool isZh) {
    switch (_type) {
      case 'Mail':
        return <String, dynamic>{
          if (_emailCtrl.text.trim().isNotEmpty) 'email': _emailCtrl.text.trim(),
        };
      case 'Telegram':
        final chatIds = _chatIdsCtrl.text
            .split(RegExp(r'[,\s]+'))
            .map((s) => int.tryParse(s.trim()))
            .whereType<int>()
            .toList();
        return <String, dynamic>{
          'bot_token': _botTokenCtrl.text.trim(),
          'chat_ids': chatIds,
        };
      case 'Slack':
        return <String, dynamic>{
          'url': _webhookUrlCtrl.text.trim(),
        };
      case 'Mattermost':
        return <String, dynamic>{
          'url': _webhookUrlCtrl.text.trim(),
          'channel': _channelCtrl.text.trim(),
          'username': 'TrueNAS',
        };
      default:
        try {
          final parsed = jsonDecode(_customJsonCtrl.text.trim());
          if (parsed is Map) return Map<String, dynamic>.from(parsed);
        } catch (_) {}
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isZh ? '自定义属性 JSON 格式无效。' : 'Invalid custom attributes JSON.',
            ),
          ),
        );
        return null;
    }
  }

  Future<void> _submit() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isZh ? '请填写通道名称。' : 'Please enter a channel name.'),
        ),
      );
      return;
    }
    final attrs = _buildAttributes(isZh);
    if (attrs == null) return;

    final payload = <String, dynamic>{
      'name': name,
      'level': _level,
      'enabled': _enabled,
      'attributes': <String, dynamic>{
        ...attrs,
        'type': _type,
      },
    };

    final vm = context.read<SystemOpsViewModel>();
    final plan = vm.planSaveAlertService(
      existingId: widget.existing?.id,
      payload: payload,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeSaveAlertService(
        existingId: widget.existing?.id,
        payload: payload,
      ),
      successMessage: isZh ? '告警通道「$name」已保存。' : 'Alert channel "$name" saved.',
    );
    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final supportedTypes = const ['Mail', 'Telegram', 'Slack', 'Mattermost', 'OpsGenie', 'PagerDuty'];
    if (!supportedTypes.contains(_type)) {
      _type = 'Mail';
    }
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? (isZh ? '新建外部告警推送通道' : 'Add Alert Notification Channel')
            : (isZh ? '编辑告警推送通道' : 'Edit Alert Notification Channel'),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('alert_svc_name_input'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: isZh ? '通道名称' : 'Channel Name',
                  hintText: isZh ? '例如：家庭 Telegram 机器人' : 'e.g. Home Telegram Bot',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const Key('alert_svc_type_dropdown'),
                initialValue: _type,
                decoration: InputDecoration(
                  labelText: isZh ? '推送类型' : 'Service Type',
                ),
                items: [
                  for (final t in supportedTypes)
                    DropdownMenuItem(value: t, child: Text(t)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _type = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const Key('alert_svc_level_dropdown'),
                initialValue: _level,
                decoration: InputDecoration(
                  labelText: isZh ? '最低触发级别' : 'Minimum Alert Level',
                ),
                items: const [
                  DropdownMenuItem(value: 'INFO', child: Text('INFO')),
                  DropdownMenuItem(value: 'NOTICE', child: Text('NOTICE')),
                  DropdownMenuItem(value: 'WARNING', child: Text('WARNING (Recommended)')),
                  DropdownMenuItem(value: 'ERROR', child: Text('ERROR')),
                  DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _level = v);
                },
              ),
              const SizedBox(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(isZh ? '启用此通道' : 'Enable this channel'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
              const Divider(height: 16),
              if (_type == 'Mail') ...[
                TextField(
                  key: const Key('alert_svc_email_input'),
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: isZh ? '覆盖收件邮箱（留空则发给管理员邮箱）' : 'Override Recipient Email (optional)',
                  ),
                ),
              ] else if (_type == 'Telegram') ...[
                TextField(
                  key: const Key('alert_svc_bot_token_input'),
                  controller: _botTokenCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: isZh ? 'Telegram Bot Token' : 'Telegram Bot Token',
                    hintText: '123456:ABC-DEF...',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('alert_svc_chat_ids_input'),
                  controller: _chatIdsCtrl,
                  decoration: InputDecoration(
                    labelText: isZh ? 'Chat IDs（多个用逗号分隔）' : 'Chat IDs (comma-separated)',
                    hintText: '123456789',
                  ),
                ),
              ] else if (_type == 'Slack' || _type == 'Mattermost') ...[
                TextField(
                  key: const Key('alert_svc_webhook_input'),
                  controller: _webhookUrlCtrl,
                  decoration: InputDecoration(
                    labelText: 'Incoming Webhook URL',
                    hintText: 'https://hooks.slack.com/services/...',
                  ),
                ),
                if (_type == 'Mattermost') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _channelCtrl,
                    decoration: InputDecoration(
                      labelText: isZh ? '频道名称' : 'Channel Name',
                    ),
                  ),
                ],
              ] else ...[
                TextField(
                  controller: _customJsonCtrl,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: isZh ? '通道属性 (JSON)' : 'Service Attributes (JSON)',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('alert_svc_save_btn'),
          onPressed: _submit,
          child: Text(isZh ? '预览并保存' : 'Preview & Save'),
        ),
      ],
    );
  }
}
