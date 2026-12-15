import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/ops/service_config_sheets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

part 'notifications_ops_actions.dart';
part 'notifications_alert_service_dialog.dart';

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
  void _rebuild(VoidCallback fn) => setState(fn);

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
              AppLocalizations.of(context).opsLoadingTruenasMailAlertSettings,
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
                        AppLocalizations.of(context).opsAlertDeliveryPipelineCheck3,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: AppLocalizations.of(context).actRefresh,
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
                      label: AppLocalizations.of(context).opsOutboundSmtp,
                      ok: smtpReady,
                      colors: colors,
                    ),
                    _PipelineStepPill(
                      step: '2',
                      label: AppLocalizations.of(context).opsAdminRecipient,
                      ok: adminEmailReady,
                      colors: colors,
                    ),
                    _PipelineStepPill(
                      step: '3',
                      label: AppLocalizations.of(context).opsAlertChannelsOn((enabledChannels).toString()),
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
              ? (AppLocalizations.of(context).opsSystemEmailSmtpAdminRecipient)
              : (AppLocalizations.of(context).opsEmailAlertsSetup3In),
          summaryText: smtpReady
              ? (isPro
                  ? '${vm.mailConfig.outgoingServer}:${vm.mailConfig.port} (${vm.mailConfig.security})'
                  : (AppLocalizations.of(context).opsAlertEmailReady((vm.mailConfig.fromEmail).toString())))
              : (AppLocalizations.of(context).opsNotConfiguredPickProviderSet),
          trailingBadge: SoftBadgePill(
            label: smtpReady
                ? (AppLocalizations.of(context).opsConfigured)
                : (AppLocalizations.of(context).opsSetupNeeded),
            color: smtpReady ? colors.healthy : colors.attention,
          ),
          accentColor: smtpReady ? colors.healthy : colors.attention,
          initiallyExpanded: !smtpReady,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context).opsQuickSmtpProviderPresets,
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
                      label: Text(
                        AppLocalizations.of(context)
                            .resolveMessage(preset.labelMessage),
                      ),
                      selected: _selectedPresetId == preset.id,
                      onSelected: vm.isReadOnlySession
                          ? null
                          : (_) => _applyPreset(preset),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                AppLocalizations.of(context)
                    .resolveMessage(activePreset.hintMessage),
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
                  labelText: AppLocalizations.of(context).opsFromEmailAddress,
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
                          labelText: AppLocalizations.of(context).opsOutgoingSmtpServer,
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
                          labelText: AppLocalizations.of(context).opsPort,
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
                    labelText: AppLocalizations.of(context).opsTransportSecurity,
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
                    title: Text(AppLocalizations.of(context).opsUseSmtpAuthentication),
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
                      labelText: AppLocalizations.of(context).opsSmtpUsername,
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
                        ? (AppLocalizations.of(context).opsSmtpPasswordAppPassword)
                        : (AppLocalizations.of(context).opsEmailAppPasswordAuthCode),
                    hintText: vm.mailConfig.hasPassword
                        ? (AppLocalizations.of(context).opsSavedLeaveBlankToKeep)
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
                    labelText: AppLocalizations.of(context).opsFromDisplayNameFromname,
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
                  labelText: AppLocalizations.of(context).opsAdminAlertRecipientEmail,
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
                    AppLocalizations.of(context).opsAlsoUpdateCurrentAdminAccount,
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
                      AppLocalizations.of(context).opsAutomaticallyCreateEnableAnEmail,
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
                    label: Text(AppLocalizations.of(context).opsPreviewSaveEmail),
                  ),
                  OutlinedButton.icon(
                    key: const Key('mail_send_test_btn'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _sendTestEmail(context, vm),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: Text(AppLocalizations.of(context).opsPlanSendTestEmail),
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
                          AppLocalizations.of(context).opsUpsPowerOutageProtection,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          upsConfigured
                              ? (AppLocalizations.of(context).opsUpsActiveSafeAutoShutdown((vm.upsConfig.driver).toString()))
                              : (AppLocalizations.of(context).opsConnectAUsbUpsApc),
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
                          ? (AppLocalizations.of(context).opsConfigure)
                          : (AppLocalizations.of(context).opsSetUpUps),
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
          title: AppLocalizations.of(context).opsAlertNotificationChannels,
          summaryText: AppLocalizations.of(context).opsChannelSEnabledEmailTelegram((vm.alertServices.length).toString(), (enabledChannels).toString()),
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
                      AppLocalizations.of(context).opsKeepAtLeast1Channel,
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
                    label: Text(AppLocalizations.of(context).opsAddChannel),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (vm.alertServices.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    AppLocalizations.of(context).opsNoExternalAlertServicesConfigured,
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
                        ? (AppLocalizations.of(context).opsEnabled2df)
                        : (AppLocalizations.of(context).opsDisabled),
                    accentColor: svc.enabled ? colors.healthy : colors.attention,
                    icon: _iconForAlertType(svc.type),
                    expandedBody: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (svc.attributes.isNotEmpty)
                          Text(
                            '${AppLocalizations.of(context).opsChannelAttributes}: '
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
                                        successMessage: AppLocalizations.of(context).opsTestAlertDeliveredTo((svc.name).toString()),
                                      );
                                    },
                              icon: const Icon(Icons.send_outlined, size: 16),
                              label: Text(AppLocalizations.of(context).opsTest),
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
                              label: Text(AppLocalizations.of(context).acctEdit),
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
                                        successMessage: AppLocalizations.of(context).opsDeletedAlertService((svc.name).toString()),
                                      );
                                    },
                              icon: const Icon(Icons.delete_outline_rounded, size: 16),
                              label: Text(AppLocalizations.of(context).acctDeletef6fd),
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
          title: AppLocalizations.of(context).opsAdvancedAlertClassRulesMuting,
          summaryText: vm.alertClasses.rules.isEmpty
              ? (AppLocalizations.of(context).opsUsingTruenasDefaultsForAll)
              : (AppLocalizations.of(context).opsCustomAlertClassOverrideS((vm.alertClasses.rules.length).toString())),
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
                      AppLocalizations.of(context).opsOverrideSeverityOrDeliveryPolicy,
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
                    label: Text(AppLocalizations.of(context).opsAddRule),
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
                      tooltip: AppLocalizations.of(context).opsResetToDefault,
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
                                successMessage: AppLocalizations.of(context).opsResetToDefaultPolicy((rule.className).toString()),
                              );
                            },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    ),
                  ),
              ],
            ],
          ),
        ),
        ProModeSignpostBanner(
          signpostId: 'notifications_pro',
          message: AppLocalizations.of(context).signpostNotificationsPro,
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

