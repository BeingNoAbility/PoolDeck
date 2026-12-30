import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/ops/service_config_sheets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';
import 'notifications_alert_service_dialog.dart';

part 'notifications_ops_actions.dart';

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
    final vm = context.watch<SystemOpsViewModel>();
    final isPro = context.watch<AppPreferencesViewModel>().isProMode;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    _hydrateIfNeeded(vm);

    final policy = SessionAccessPolicy.of(context);
    final pageDecision = policy.evaluateWrite(
      requiredMethods: const [
        'mail.update',
        'alertservice.create',
        'alertclasses.update',
      ],
    );
    final smtpReady = vm.mailConfig.isConfigured;
    final adminEmailReady = vm.currentAdminUser?.email.isNotEmpty ?? false;
    final enabledChannels = vm.alertServices.where((a) => a.enabled).length;
    final hasNonEmailChannels =
        vm.alertServices.any((a) => a.type.toLowerCase() != 'mail');

    return SessionScopedLoader<SystemOpsViewModel>(
      shouldLoad: (v) =>
          (!v.notificationsLoaded && !v.loadingNotifications) ||
          (!v.servicesLoaded && !v.loadingServices),
      onLoad: (_, v) {
        _hydratedFromServer = false;
        unawaited(v.loadNotifications());
        unawaited(v.loadServices());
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
            if (vm.loadingNotifications && !vm.notificationsLoaded)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  l10n.opsLoadingTruenasMailAlertSettings,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            _buildPipelineOverviewCard(
              context,
              l10n,
              vm,
              smtpReady: smtpReady,
              adminEmailReady: adminEmailReady,
              enabledChannels: enabledChannels,
            ),
            const SizedBox(height: 14),
            _buildMailSetupCard(
              context,
              l10n,
              vm,
              isPro: isPro,
              smtpReady: smtpReady,
            ),
            const SizedBox(height: 14),
            _buildUpsProtectionCard(context, l10n, vm),
            const SizedBox(height: 14),
            if (isPro || hasNonEmailChannels) ...[
              _buildAlertServicesCard(
                context,
                l10n,
                vm,
                enabledChannels: enabledChannels,
              ),
              const SizedBox(height: 14),
            ],
            if (isPro || vm.alertClasses.rules.isNotEmpty)
              _buildAlertClassesCard(context, l10n, vm),
            ProModeSignpostBanner(
              signpostId: 'notifications_pro',
              message: l10n.signpostNotificationsPro,
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildPipelineOverviewCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required bool smtpReady,
    required bool adminEmailReady,
    required int enabledChannels,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return Card(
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
                    l10n.opsAlertDeliveryPipelineCheck3,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: l10n.actRefresh,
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
                PipelineStepPill(
                  step: '1',
                  label: l10n.opsOutboundSmtp,
                  ok: smtpReady,
                  colors: colors,
                ),
                PipelineStepPill(
                  step: '2',
                  label: l10n.opsAdminRecipient,
                  ok: adminEmailReady,
                  colors: colors,
                ),
                PipelineStepPill(
                  step: '3',
                  label: l10n.opsAlertChannelsOn(enabledChannels.toString()),
                  ok: enabledChannels > 0,
                  colors: colors,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMailSetupCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required bool isPro,
    required bool smtpReady,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final activePreset = MailProviderPreset.presets.firstWhere(
      (p) => p.id == _selectedPresetId,
      orElse: () => MailProviderPreset.presets.last,
    );
    final canEditMail =
        SessionAccessPolicy.of(context).canWrite(const ['mail.update']);
    final showRawSmtpFields = isPro || _selectedPresetId == 'custom';
    return PoolDeckCollapsibleCard(
      key: const Key('notifications_mail_card'),
      leadingIcon: Icons.mail_outline_rounded,
      title: isPro
          ? l10n.opsSystemEmailSmtpAdminRecipient
          : l10n.opsEmailAlertsSetup3In,
      summaryText: smtpReady
          ? (isPro
              ? '${vm.mailConfig.outgoingServer}:${vm.mailConfig.port} (${vm.mailConfig.security})'
              : l10n.opsAlertEmailReady(vm.mailConfig.fromEmail))
          : l10n.opsNotConfiguredPickProviderSet,
      trailingBadge: SoftBadgePill(
        label: smtpReady ? l10n.opsConfigured : l10n.opsSetupNeeded,
        color: smtpReady ? colors.healthy : colors.attention,
      ),
      accentColor: smtpReady ? colors.healthy : colors.attention,
      initiallyExpanded: !smtpReady,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PoolDeckWriteScope(
            locked: !canEditMail,
            dimWhenLocked: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.opsQuickSmtpProviderPresets,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in MailProviderPreset.presets)
                      ChoiceChip(
                        key: Key('mail_preset_${preset.id}'),
                        label: Text(l10n.resolveMessage(preset.labelMessage)),
                        selected: _selectedPresetId == preset.id,
                        onSelected:
                            !canEditMail ? null : (_) => _applyPreset(preset),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.resolveMessage(activePreset.hintMessage),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('mail_from_email_input'),
                  controller: _fromEmailCtrl,
                  enabled: canEditMail,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: l10n.opsFromEmailAddress,
                    hintText: 'nas-alerts@example.com',
                  ),
                ),
                if (showRawSmtpFields)
                  ..._buildRawSmtpFields(l10n, canEditMail: canEditMail),
                if (_smtpAuth)
                  ..._buildSmtpAuthFields(
                    l10n,
                    vm,
                    isPro: isPro,
                    showRawSmtpFields: showRawSmtpFields,
                    canEditMail: canEditMail,
                  ),
                if (isPro) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _fromNameCtrl,
                    enabled: canEditMail,
                    decoration: InputDecoration(
                      labelText: l10n.opsFromDisplayNameFromname,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 22),
          ..._buildAdminRecipientAndMailActions(
            context,
            l10n,
            vm,
            canEditMail: canEditMail,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildRawSmtpFields(
    AppLocalizations l10n, {
    required bool canEditMail,
  }) {
    return [
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            flex: 3,
            child: TextField(
              key: const Key('mail_server_input'),
              controller: _serverCtrl,
              enabled: canEditMail,
              decoration: InputDecoration(
                labelText: l10n.opsOutgoingSmtpServer,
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
              enabled: canEditMail,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l10n.opsPort),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        isExpanded: true,
        key: const Key('mail_security_dropdown'),
        initialValue: _security,
        decoration: InputDecoration(labelText: l10n.opsTransportSecurity),
        items: [
          DropdownMenuItem(value: 'SSL', child: Text(l10n.opsSmtpSsl465)),
          DropdownMenuItem(value: 'TLS', child: Text(l10n.opsSmtpTls587)),
          DropdownMenuItem(value: 'PLAIN', child: Text(l10n.opsSmtpPlain25)),
        ],
        onChanged: !canEditMail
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
          title: Text(l10n.opsUseSmtpAuthentication),
          value: _smtpAuth,
          onChanged:
              !canEditMail ? null : (v) => setState(() => _smtpAuth = v),
        ),
      ),
    ];
  }

  List<Widget> _buildSmtpAuthFields(
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required bool isPro,
    required bool showRawSmtpFields,
    required bool canEditMail,
  }) {
    return [
      if (showRawSmtpFields) ...[
        TextField(
          key: const Key('mail_user_input'),
          controller: _userCtrl,
          enabled: canEditMail,
          decoration: InputDecoration(labelText: l10n.opsSmtpUsername),
        ),
        const SizedBox(height: 10),
      ] else
        const SizedBox(height: 10),
      TextField(
        key: const Key('mail_pass_input'),
        controller: _passCtrl,
        enabled: canEditMail,
        obscureText: _obscurePass,
        decoration: InputDecoration(
          labelText: isPro
              ? l10n.opsSmtpPasswordAppPassword
              : l10n.opsEmailAppPasswordAuthCode,
          hintText: vm.mailConfig.hasPassword
              ? l10n.opsSavedLeaveBlankToKeep
              : null,
          suffixIcon: IconButton(
            tooltip: _obscurePass
                ? l10n.tooltipShowPassword
                : l10n.tooltipHidePassword,
            icon: Icon(
              _obscurePass
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            onPressed: () => setState(() => _obscurePass = !_obscurePass),
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildAdminRecipientAndMailActions(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required bool canEditMail,
  }) {
    final theme = Theme.of(context);
    final canSendTest =
        SessionAccessPolicy.of(context).canWrite(const ['mail.send']);
    return [
      PoolDeckWriteScope(
        locked: !canEditMail,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('mail_admin_recipient_input'),
              controller: _adminEmailCtrl,
              enabled: canEditMail,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: l10n.opsAdminAlertRecipientEmail,
                hintText: 'admin@example.com',
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _syncAdminEmail,
                onChanged: !canEditMail
                    ? null
                    : (v) => setState(() => _syncAdminEmail = v ?? true),
                title: Text(
                  l10n.opsAlsoUpdateCurrentAdminAccount,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
            if (!vm.alertServices
                .any((a) => a.type.toLowerCase() == 'mail' && a.enabled))
              Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _autoCreateEmailAlert,
                  onChanged: !canEditMail
                      ? null
                      : (v) =>
                          setState(() => _autoCreateEmailAlert = v ?? true),
                  title: Text(
                    l10n.opsAutomaticallyCreateEnableAnEmail,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            key: const Key('mail_save_btn'),
            onPressed: (!canEditMail || vm.isBusy)
                ? null
                : () => _saveMailConfig(context, vm),
            icon: const Icon(Icons.save_rounded, size: 18),
            label: Text(l10n.opsPreviewSaveEmail),
          ),
          OutlinedButton.icon(
            key: const Key('mail_send_test_btn'),
            onPressed: (!canSendTest || vm.isBusy)
                ? null
                : () => _sendTestEmail(context, vm),
            icon: const Icon(Icons.send_rounded, size: 18),
            label: Text(l10n.opsPlanSendTestEmail),
          ),
        ],
      ),
    ];
  }

  Widget _buildUpsProtectionCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final upsConfigured = vm.upsConfig.configured;
    return Card(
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
                    l10n.opsUpsPowerOutageProtection,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    upsConfigured
                        ? l10n.opsUpsActiveSafeAutoShutdown(vm.upsConfig.driver)
                        : l10n.opsConnectAUsbUpsApc,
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
              onPressed: SessionAccessPolicy.of(context)
                      .canWrite(const ['ups.update'])
                  ? () => UpsConfigSheet.show(context)
                  : null,
              icon: const Icon(Icons.settings_input_component_rounded, size: 17),
              label: Text(upsConfigured ? l10n.opsConfigure : l10n.opsSetUpUps),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertServicesCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required int enabledChannels,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final channelsReady = enabledChannels > 0;
    return PoolDeckCollapsibleCard(
      key: const Key('notifications_alert_services_card'),
      leadingIcon: Icons.campaign_outlined,
      title: l10n.opsAlertNotificationChannels,
      summaryText: l10n.opsChannelSEnabledEmailTelegram(
        vm.alertServices.length.toString(),
        enabledChannels.toString(),
      ),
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
                  l10n.opsKeepAtLeast1Channel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                key: const Key('add_alert_service_btn'),
                onPressed: SessionAccessPolicy.of(context)
                        .canWrite(const ['alertservice.create'])
                    ? () => _openAlertServiceEditor(context, vm)
                    : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.opsAddChannel),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vm.alertServices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                l10n.opsNoExternalAlertServicesConfigured,
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            for (final svc in vm.alertServices) ...[
              _buildAlertServiceRow(context, l10n, vm, svc),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _buildAlertServiceRow(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
    AlertServiceDto svc,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final policy = SessionAccessPolicy.of(context);
    return PoolDeckCollapsibleRow(
      rowKey: Key('alert_service_row_${svc.id}'),
      title: svc.name,
      summaryHint: '${svc.type} • ${svc.level}',
      statusLabel: svc.enabled ? l10n.opsEnabledStatus : l10n.opsDisabled,
      accentColor: svc.enabled ? colors.healthy : colors.attention,
      icon: _iconForAlertType(svc.type),
      expandedBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (svc.attributes.isNotEmpty)
            Text(
              '${l10n.opsChannelAttributes}: ${svc.attributes.keys.join(', ')}',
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
                onPressed: (!policy.canWrite(const ['alertservice.test']) ||
                        vm.isBusy)
                    ? null
                    : () => _testAlertService(context, vm, svc),
                icon: const Icon(Icons.send_outlined, size: 16),
                label: Text(l10n.opsTest),
              ),
              OutlinedButton.icon(
                key: Key('alert_service_edit_${svc.id}'),
                onPressed: !policy.canWrite(const ['alertservice.update'])
                    ? null
                    : () => _openAlertServiceEditor(context, vm, existing: svc),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(l10n.acctEdit),
              ),
              OutlinedButton.icon(
                key: Key('alert_service_delete_${svc.id}'),
                style: OutlinedButton.styleFrom(foregroundColor: colors.critical),
                onPressed: (!policy.canWrite(const ['alertservice.delete']) ||
                        vm.isBusy)
                    ? null
                    : () => _deleteAlertService(context, vm, svc),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(l10n.acctDeleteAction),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _testAlertService(
    BuildContext context,
    SystemOpsViewModel vm,
    AlertServiceDto svc,
  ) async {
    final l10n = AppLocalizations.of(context);
    final payload = <String, dynamic>{
      'name': svc.name,
      'level': svc.level,
      'enabled': svc.enabled,
      'attributes': <String, dynamic>{...svc.attributes, 'type': svc.type},
    };
    await PoolDeckActionRunner.of(context).runOperation<bool>(
      context,
      operation: vm.repository.testAlertServiceOp(payload: payload),
      execute: (op) async {
        final delivered = await vm.executeOperation(op);
        if (!delivered) {
          throw StateError(l10n.opsActionFailedFallback);
        }
        return delivered;
      },
      successMessage: l10n.opsTestAlertDeliveredTo(svc.name),
    );
  }

  Future<void> _deleteAlertService(
    BuildContext context,
    SystemOpsViewModel vm,
    AlertServiceDto svc,
  ) {
    return PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.deleteAlertServiceOp(service: svc),
      execute: (op) => vm.executeOperation(
        op,
        reloadNotifications: true,
        refreshDashboard: true,
      ),
      successMessage:
          AppLocalizations.of(context).opsDeletedAlertService(svc.name),
    );
  }

  Widget _buildAlertClassesCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
  ) {
    final theme = Theme.of(context);
    final canEditClasses = SessionAccessPolicy.of(context)
        .canWrite(const ['alertclasses.update']);
    return PoolDeckCollapsibleCard(
      key: const Key('notifications_alert_classes_card'),
      leadingIcon: Icons.tune_rounded,
      title: l10n.opsAdvancedAlertClassRulesMuting,
      summaryText: vm.alertClasses.rules.isEmpty
          ? l10n.opsUsingTruenasDefaultsForAll
          : l10n.opsCustomAlertClassOverrideS(
              vm.alertClasses.rules.length.toString(),
            ),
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
                  l10n.opsOverrideSeverityOrDeliveryPolicy,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('add_alert_class_rule_btn'),
                onPressed: !canEditClasses
                    ? null
                    : () => _openAlertClassRuleDialog(context, vm),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(l10n.opsAddRule),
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
                  '${rule.level ?? l10n.opsDefaultLabel} • ${rule.policy ?? l10n.opsDefaultLabel}',
                ),
                trailing: IconButton(
                  tooltip: l10n.opsResetToDefault,
                  onPressed: !canEditClasses
                      ? null
                      : () async {
                          final next = <String, Map<String, dynamic>>{
                            for (final e in vm.alertClasses.rules.entries)
                              if (e.key != rule.className)
                                e.key: e.value.toJson(),
                          };
                          await PoolDeckActionRunner.of(context)
                              .runOperationAction<void>(
                            context,
                            operation: vm.repository
                                .updateAlertClassesOp(classesPayload: next),
                            execute: (op) => vm.executeOperation(
                              op,
                              reloadNotifications: true,
                            ),
                            successMessage:
                                l10n.opsResetToDefaultPolicy(rule.className),
                          );
                        },
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                ),
              ),
          ],
        ],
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

