part of 'notifications_ops_view.dart';

extension _NotificationsOpsActions on _NotificationsOpsViewState {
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
    _rebuild(() {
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
            AppLocalizations.of(context).opsPleaseFillInBothFrom,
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
      successMessage: AppLocalizations.of(context).opsEmailAlertNotificationSettingsSaved,
    );
    if (ok && mounted) {
      _passCtrl.clear();
      _rebuild(() => _hydratedFromServer = false);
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
      successMessage: AppLocalizations.of(context).opsTestEmailSentSuccessfullyCheck,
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
          title: Text(AppLocalizations.of(context).opsAddAlertClassPolicyRule),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context).opsChooseACommonTruenasAlert,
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
                    labelText: AppLocalizations.of(context).opsAlertClassName,
                    hintText: 'ScrubFinished',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectedPolicy,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).opsNotificationFrequency,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'IMMEDIATELY',
                      child: Text(AppLocalizations.of(context).opsImmediately),
                    ),
                    DropdownMenuItem(
                      value: 'HOURLY',
                      child: Text(AppLocalizations.of(context).opsHourlyd936),
                    ),
                    DropdownMenuItem(
                      value: 'DAILY',
                      child: Text(AppLocalizations.of(context).opsDaily),
                    ),
                    DropdownMenuItem(
                      value: 'NEVER',
                      child: Text(AppLocalizations.of(context).opsNeverMute),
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
                    labelText: AppLocalizations.of(context).opsSeverityLevel,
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
              child: Text(AppLocalizations.of(context).tofuCancel),
            ),
            FilledButton(
              key: const Key('alert_class_rule_save_btn'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(AppLocalizations.of(context).bayPreviewSave),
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
      successMessage: AppLocalizations.of(context).opsAlertClassPolicyForSaved((clsName).toString()),
    );
  }

}
