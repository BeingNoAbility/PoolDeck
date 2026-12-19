import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_write_scope.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

class PipelineStepPill extends StatelessWidget {
  const PipelineStepPill({super.key, 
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

class AlertServiceEditorDialog extends StatefulWidget {
  const AlertServiceEditorDialog({super.key, 
    this.existing,
    this.defaultEmail = '',
  });

  final AlertServiceDto? existing;
  final String defaultEmail;

  @override
  State<AlertServiceEditorDialog> createState() =>
      _AlertServiceEditorDialogState();
}

class _AlertServiceEditorDialogState extends State<AlertServiceEditorDialog> {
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
  bool _submitting = false;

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

  Map<String, dynamic>? _buildAttributes() {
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
              AppLocalizations.of(context).opsInvalidCustomAttributesJson,
            ),
          ),
        );
        return null;
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).opsPleaseEnterAChannelName),
        ),
      );
      return;
    }
    final attrs = _buildAttributes();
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
    setState(() => _submitting = true);
    try {
      final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
        context,
        operation: vm.repository.saveAlertServiceOp(
          existingId: widget.existing?.id,
          payload: payload,
        ),
        execute: (op) => vm.executeOperation(
          op,
          reloadNotifications: true,
          refreshDashboard: true,
        ),
        successMessage: AppLocalizations.of(context).opsAlertChannelSaved(name),
      );
      if (ok && mounted) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final supportedTypes = const ['Mail', 'Telegram', 'Slack', 'Mattermost', 'OpsGenie', 'PagerDuty'];
    if (!supportedTypes.contains(_type)) {
      _type = 'Mail';
    }
    final alertSvcMethods = [
      widget.existing == null ? 'alertservice.create' : 'alertservice.update',
    ];
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: alertSvcMethods);
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? (AppLocalizations.of(context).opsAddAlertNotificationChannel)
            : (AppLocalizations.of(context).opsEditAlertNotificationChannel),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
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
                    TextField(
                key: const Key('alert_svc_name_input'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).opsChannelName,
                  hintText: AppLocalizations.of(context).opsEGHomeTelegramBot,
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const Key('alert_svc_type_dropdown'),
                initialValue: _type,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).opsServiceType,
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
                  labelText: AppLocalizations.of(context).opsMinimumAlertLevel,
                ),
                items: [
                  const DropdownMenuItem(value: 'INFO', child: Text('INFO')),
                  const DropdownMenuItem(value: 'NOTICE', child: Text('NOTICE')),
                  DropdownMenuItem(
                    value: 'WARNING',
                    child: Text(
                      AppLocalizations.of(context).opsWarningRecommended,
                    ),
                  ),
                  const DropdownMenuItem(value: 'ERROR', child: Text('ERROR')),
                  const DropdownMenuItem(
                    value: 'CRITICAL',
                    child: Text('CRITICAL'),
                  ),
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
                  title: Text(AppLocalizations.of(context).opsEnableThisChannel),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
              const Divider(height: 16),
              ..._buildTypeSpecificFields(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          key: const Key('alert_svc_save_btn'),
          onPressed: (_submitting || writeDecision.isLocked)
              ? null
              : _submit,
          child: Text(AppLocalizations.of(context).bayPreviewSave),
        ),
      ],
    );
  }

  List<Widget> _buildTypeSpecificFields(BuildContext context) {
    if (_type == 'Mail') {
      return [
        TextField(
          key: const Key('alert_svc_email_input'),
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)
                .opsOverrideRecipientEmailOptional,
          ),
        ),
      ];
    }
    if (_type == 'Telegram') {
      return [
        TextField(
          key: const Key('alert_svc_bot_token_input'),
          controller: _botTokenCtrl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).opsTelegramBotToken,
            hintText: '123456:ABC-DEF...',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('alert_svc_chat_ids_input'),
          controller: _chatIdsCtrl,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).opsChatIdsCommaSeparated,
            hintText: '123456789',
          ),
        ),
      ];
    }
    if (_type == 'Slack' || _type == 'Mattermost') {
      return [
        TextField(
          key: const Key('alert_svc_webhook_input'),
          controller: _webhookUrlCtrl,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).opsIncomingWebhookUrl,
            hintText: 'https://hooks.slack.com/services/...',
          ),
        ),
        if (_type == 'Mattermost') ...[
          const SizedBox(height: 10),
          TextField(
            controller: _channelCtrl,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).opsAlertChannelName,
            ),
          ),
        ],
      ];
    }
    return [
      TextField(
        controller: _customJsonCtrl,
        maxLines: 5,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).opsServiceAttributesJson,
        ),
      ),
    ];
  }
}
