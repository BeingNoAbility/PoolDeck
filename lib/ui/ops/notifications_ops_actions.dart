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

    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateMailConfigOp(
        mailPayload: payload,
        adminUserId: adminEmailToSave != null ? admin?.id : null,
        adminUsername: admin?.username,
        adminEmail: adminEmailToSave,
        createDefaultEmailAlertService: shouldCreateAlert,
      ),
      execute: (op) => vm.executeOperation(
        op,
        reloadNotifications: true,
        refreshDashboard: true,
      ),
      successMessage:
          AppLocalizations.of(context).opsEmailAlertNotificationSettingsSaved,
    );
    if (ok && mounted) {
      _passCtrl.clear();
      _rebuild(() => _hydratedFromServer = false);
    }
  }

  Future<void> _sendTestEmail(BuildContext context, SystemOpsViewModel vm) async {
    final recipient = _adminEmailCtrl.text.trim().isNotEmpty
        ? _adminEmailCtrl.text.trim()
        : _fromEmailCtrl.text.trim();
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.sendTestMailOp(toEmail: recipient),
      riskTier: OperationRiskTier.low,
      execute: (op) => vm.executeOperation(op),
      successMessage:
          AppLocalizations.of(context).opsTestEmailSentSuccessfullyCheck,
    );
  }

  Future<void> _openAlertServiceEditor(
    BuildContext context,
    SystemOpsViewModel vm, {
    AlertServiceDto? existing,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AlertServiceEditorDialog(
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
    final result = await showDialog<({String className, String policy, String level})>(
      context: context,
      builder: (_) => const _AlertClassRuleDialog(),
    );
    if (result == null || result.className.isEmpty || !context.mounted) return;

    final nextMap = <String, Map<String, dynamic>>{
      for (final e in vm.alertClasses.rules.entries) e.key: e.value.toJson(),
      result.className: {'level': result.level, 'policy': result.policy},
    };
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateAlertClassesOp(classesPayload: nextMap),
      execute: (op) => vm.executeOperation(op, reloadNotifications: true),
      successMessage: AppLocalizations.of(context)
          .opsAlertClassPolicyForSaved(result.className),
    );
  }
}

class _AlertClassRuleDialog extends StatefulWidget {
  const _AlertClassRuleDialog();

  @override
  State<_AlertClassRuleDialog> createState() => _AlertClassRuleDialogState();
}

class _AlertClassRuleDialogState extends State<_AlertClassRuleDialog> {
  static const _commonClasses = [
    'ScrubFinished',
    'SMART',
    'PoolUpgraded',
    'ReplicationSuccess',
    'SmbLegacyProtocol',
    'CertificateIsExpiringSoon',
  ];

  final _classCtrl = TextEditingController();
  String _selectedPolicy = 'NEVER';
  String _selectedLevel = 'WARNING';

  @override
  void dispose() {
    _classCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((
      className: _classCtrl.text.trim(),
      policy: _selectedPolicy,
      level: _selectedLevel,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['alertclasses.update']);
    return PoolDeckDialog(
      title: Text(l10n.opsAddAlertClassPolicyRule),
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
                Text(
                  l10n.opsChooseACommonTruenasAlert,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final cls in _commonClasses)
                      ActionChip(
                        label: Text(cls, style: const TextStyle(fontSize: 12)),
                        onPressed: () => setState(() => _classCtrl.text = cls),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('alert_class_name_input'),
                  controller: _classCtrl,
                  textInputAction: TextInputAction.done,
                  onSubmitted: writeDecision.isLocked ? null : (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: l10n.opsAlertClassName,
                    hintText: 'ScrubFinished',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _selectedPolicy,
                  decoration: InputDecoration(
                    labelText: l10n.opsNotificationFrequency,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'IMMEDIATELY',
                      child: Text(l10n.opsImmediately),
                    ),
                    DropdownMenuItem(
                      value: 'HOURLY',
                      child: Text(l10n.opsHourlySummary),
                    ),
                    DropdownMenuItem(
                      value: 'DAILY',
                      child: Text(l10n.opsDaily),
                    ),
                    DropdownMenuItem(
                      value: 'NEVER',
                      child: Text(l10n.opsNeverMute),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedPolicy = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _selectedLevel,
                  decoration: InputDecoration(
                    labelText: l10n.opsSeverityLevel,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'INFO', child: Text('INFO')),
                    DropdownMenuItem(value: 'NOTICE', child: Text('NOTICE')),
                    DropdownMenuItem(value: 'WARNING', child: Text('WARNING')),
                    DropdownMenuItem(value: 'ERROR', child: Text('ERROR')),
                    DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedLevel = v);
                  },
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
          key: const Key('alert_class_rule_save_btn'),
          onPressed: writeDecision.isLocked ? null : _submit,
          child: Text(l10n.bayPreviewSave),
        ),
      ],
    );
  }
}
