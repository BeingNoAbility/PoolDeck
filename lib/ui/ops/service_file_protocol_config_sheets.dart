import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Global SMB Service Configuration Sheet (`smb.*`).
class SmbGlobalConfigSheet extends StatefulWidget {
  const SmbGlobalConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 520,
      builder: (_) => const SmbGlobalConfigSheet(),
    );
  }

  @override
  State<SmbGlobalConfigSheet> createState() => _SmbGlobalConfigSheetState();
}

class _SmbGlobalConfigSheetState extends State<SmbGlobalConfigSheet> {
  late final TextEditingController _netbiosCtrl;
  late final TextEditingController _workgroupCtrl;
  late final TextEditingController _descCtrl;
  late bool _aapl;
  late bool _multichannel;
  late String _minimumProtocol;

  @override
  void initState() {
    super.initState();
    final cfg = context.read<SystemOpsViewModel>().smbConfig;
    _netbiosCtrl = TextEditingController(text: cfg.netbiosName);
    _workgroupCtrl = TextEditingController(text: cfg.workgroup);
    _descCtrl = TextEditingController(text: cfg.description);
    _aapl = cfg.appleExtensions;
    _multichannel = cfg.multichannel;
    _minimumProtocol = cfg.minimumProtocol;
  }

  @override
  void dispose() {
    _netbiosCtrl.dispose();
    _workgroupCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final payload = vm.buildSmbUpdatePayload(
      netbiosName: _netbiosCtrl.text.trim(),
      workgroup: _workgroupCtrl.text.trim().isEmpty
          ? 'WORKGROUP'
          : _workgroupCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      appleExtensions: _aapl,
      multichannel: _multichannel,
      minimumProtocol: _minimumProtocol,
    );
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateSmbGlobalConfigOp(payload: payload),
      execute: (op) => vm.executeOperation(op, reloadServices: true),
      successMessage: AppLocalizations.of(context).opsGlobalSmbSettingsSaved,
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SystemOpsViewModel>();
    final theme = Theme.of(context);
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['smb.update']);
    final isLocked = writeDecision.isLocked;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder_shared_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).opsGlobalSmbSettings,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: AppLocalizations.of(context).tooltipCloseSheet,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isLocked) OpsReadOnlyNoticeBanner(decision: writeDecision),
          PoolDeckWriteScope(
            locked: isLocked,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _netbiosCtrl,
                  enabled: !isLocked,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).opsNetbiosName,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _workgroupCtrl,
                  enabled: !isLocked,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).opsWorkgroup,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _descCtrl,
                  enabled: !isLocked,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).opsDescriptionDetail,
                  ),
                ),
                const SizedBox(height: 8),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsEnableAppleSmb23Extensions),
                    value: _aapl,
                    onChanged: isLocked ? null : (v) => setState(() => _aapl = v),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    key: const Key('smb_multichannel_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsEnableSmbMultichannel),
                    subtitle: Text(
                      AppLocalizations.of(context).opsAggregatesMultipleNicPathsFor,
                    ),
                    value: _multichannel,
                    onChanged: isLocked
                        ? null
                        : (v) => setState(() => _multichannel = v),
                  ),
                ),
                if (vm.supportsSmbMinimumProtocol) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: const Key('smb_minimum_protocol_dropdown'),
                    initialValue: _minimumProtocol,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).opsMinimumSmbProtocol,
                      helperText: AppLocalizations.of(context).opsSmb2IsRecommendedSmb1Is,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'SMB2',
                        child: Text(AppLocalizations.of(context).opsSmb2Recommended),
                      ),
                      DropdownMenuItem(
                        value: 'SMB3',
                        child: Text(AppLocalizations.of(context).opsSmb3ModernClientsOnly),
                      ),
                      DropdownMenuItem(
                        value: 'SMB1',
                        child: Text(AppLocalizations.of(context).opsSmb1LegacyUnsafe),
                      ),
                    ],
                    onChanged: isLocked
                        ? null
                        : (v) {
                            if (v != null) setState(() => _minimumProtocol = v);
                          },
                  ),
                ] else
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(AppLocalizations.of(context).opsEnableLegacySmb1SupportUnsafe),
                      value: _minimumProtocol == 'SMB1',
                      onChanged: isLocked
                          ? null
                          : (v) => setState(() => _minimumProtocol = v ? 'SMB1' : 'SMB2'),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('smb_config_save_btn'),
              onPressed: (isLocked || vm.isBusy)
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(AppLocalizations.of(context).opsPreviewSaveSmb),
            ),
          ),
        ],
      ),
    );
  }
}

/// Global NFS Service Configuration Sheet (`nfs.*`).
class NfsGlobalConfigSheet extends StatefulWidget {
  const NfsGlobalConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => const NfsGlobalConfigSheet(),
    );
  }

  @override
  State<NfsGlobalConfigSheet> createState() => _NfsGlobalConfigSheetState();
}

class _NfsGlobalConfigSheetState extends State<NfsGlobalConfigSheet> {
  late bool _nfsV4;
  late bool _allowNonRoot;
  late bool _v4Krb;

  @override
  void initState() {
    super.initState();
    final cfg = context.read<SystemOpsViewModel>().nfsConfig;
    _nfsV4 = cfg.nfsV4Enabled;
    _allowNonRoot = cfg.allowNonRoot;
    _v4Krb = cfg.v4Krb;
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final payload = <String, dynamic>{
      'protocols': _nfsV4 ? ['NFSV3', 'NFSV4'] : ['NFSV3'],
      'allow_nonroot': _allowNonRoot,
      'v4_krb': _v4Krb,
    };
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateNfsGlobalConfigOp(payload: payload),
      execute: (op) => vm.executeOperation(op, reloadServices: true),
      successMessage: AppLocalizations.of(context).opsGlobalNfsSettingsSaved,
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SystemOpsViewModel>();
    final theme = Theme.of(context);
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['nfs.update']);
    final isLocked = writeDecision.isLocked;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lan_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).opsGlobalNfsSettings,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: AppLocalizations.of(context).tooltipCloseSheet,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isLocked) OpsReadOnlyNoticeBanner(decision: writeDecision),
          PoolDeckWriteScope(
            locked: isLocked,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsEnableNfsv4Protocol),
                    value: _nfsV4,
                    onChanged: isLocked ? null : (v) => setState(() => _nfsV4 = v),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsAllowNonRootMount),
                    subtitle: Text(
                      AppLocalizations.of(context).opsHelpfulForMacosAndCertain,
                    ),
                    value: _allowNonRoot,
                    onChanged: isLocked
                        ? null
                        : (v) => setState(() => _allowNonRoot = v),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsRequireKerberosForNfsv4),
                    value: _v4Krb,
                    onChanged: isLocked ? null : (v) => setState(() => _v4Krb = v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('nfs_config_save_btn'),
              onPressed: (isLocked || vm.isBusy)
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(AppLocalizations.of(context).opsPreviewSaveNfs),
            ),
          ),
        ],
      ),
    );
  }
}

/// Global FTP Service Configuration Sheet (`ftp.*`).
class FtpGlobalConfigSheet extends StatefulWidget {
  const FtpGlobalConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 500,
      builder: (_) => const FtpGlobalConfigSheet(),
    );
  }

  @override
  State<FtpGlobalConfigSheet> createState() => _FtpGlobalConfigSheetState();
}

class _FtpGlobalConfigSheetState extends State<FtpGlobalConfigSheet> {
  late final TextEditingController _portCtrl;
  late final TextEditingController _clientsCtrl;
  late final TextEditingController _timeoutCtrl;
  late bool _tls;
  late bool _onlyLocal;
  int? _sslTlsCertificateId;

  @override
  void initState() {
    super.initState();
    final vm = context.read<SystemOpsViewModel>();
    final cfg = vm.ftpConfig;
    _portCtrl = TextEditingController(text: cfg.port.toString());
    _clientsCtrl = TextEditingController(text: cfg.clients.toString());
    _timeoutCtrl = TextEditingController(text: cfg.timeout.toString());
    _tls = cfg.tls;
    _onlyLocal = cfg.onlyLocal;
    _sslTlsCertificateId =
        cfg.sslTlsCertificateId ?? vm.generalConfig.uiCertificateId ?? vm.certificates.firstOrNull?.id;
  }

  @override
  void dispose() {
    _portCtrl.dispose();
    _clientsCtrl.dispose();
    _timeoutCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context, SystemOpsViewModel vm) async {
    final effectiveCertId = _sslTlsCertificateId ??
        vm.generalConfig.uiCertificateId ??
        vm.certificates.firstOrNull?.id;
    if (_tls && effectiveCertId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).opsAValidTruenasTlsCertificate,
          ),
        ),
      );
      return;
    }
    final payload = <String, dynamic>{
      'port': (int.tryParse(_portCtrl.text.trim()) ?? 21).clamp(1, 65535),
      'clients': (int.tryParse(_clientsCtrl.text.trim()) ?? 32).clamp(1, 10000),
      'timeout': (int.tryParse(_timeoutCtrl.text.trim()) ?? 600).clamp(0, 10000),
      'tls': _tls,
      'ssltls_certificate': _tls ? effectiveCertId : null,
      'onlylocal': _onlyLocal,
    };
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.updateFtpGlobalConfigOp(payload: payload),
      execute: (op) => vm.executeOperation(op, reloadServices: true),
      successMessage: AppLocalizations.of(context).opsFtpSettingsSaved,
    );
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SystemOpsViewModel>();
    final theme = Theme.of(context);
    final writeDecision = SessionAccessPolicy.of(context)
        .evaluateWrite(requiredMethods: const ['ftp.update']);
    final isLocked = writeDecision.isLocked;
    return SessionScopedLoader<SystemOpsViewModel>(
      shouldLoad: (v) => v.certificates.isEmpty && !v.loadingSecurity,
      onLoad: (_, v) => unawaited(v.loadSecurity()),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_upload_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).opsFtpServiceSettings,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: AppLocalizations.of(context).tooltipCloseSheet,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isLocked) OpsReadOnlyNoticeBanner(decision: writeDecision),
          PoolDeckWriteScope(
            locked: isLocked,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _portCtrl,
                        enabled: !isLocked,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: AppLocalizations.of(context).opsPort),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _clientsCtrl,
                        enabled: !isLocked,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: AppLocalizations.of(context).opsMaxClients),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _timeoutCtrl,
                        enabled: !isLocked,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: AppLocalizations.of(context).opsTimeoutSecondsShort),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsAllowLocalUsersOnlyNo),
                    value: _onlyLocal,
                    onChanged: isLocked ? null : (v) => setState(() => _onlyLocal = v),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppLocalizations.of(context).opsEnableFtpsTlsEncryption),
                    value: _tls,
                    onChanged: isLocked ? null : (v) => setState(() => _tls = v),
                  ),
                ),
                if (_tls) ...[
                  const SizedBox(height: 8),
                  if (vm.certificates.isNotEmpty)
                    DropdownButtonFormField<int>(
                      key: const Key('ftp_tls_cert_dropdown'),
                      isExpanded: true,
                      initialValue: vm.certificates.any((c) => c.id == _sslTlsCertificateId)
                          ? _sslTlsCertificateId
                          : (vm.certificates.any((c) => c.id == vm.generalConfig.uiCertificateId)
                              ? vm.generalConfig.uiCertificateId
                              : vm.certificates.first.id),
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).opsTlsCertificateForFtps,
                      ),
                      items: [
                        for (final cert in vm.certificates)
                          DropdownMenuItem<int>(
                            value: cert.id,
                            child: Text(
                              '${cert.name} (#${cert.id})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: isLocked
                          ? null
                          : (v) => setState(() => _sslTlsCertificateId = v),
                    )
                  else
                    Text(
                      AppLocalizations.of(context).opsNoTlsCertificatesFoundCreate,
                      style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('ftp_config_save_btn'),
              onPressed: (isLocked ||
                      vm.isBusy ||
                      (_tls && vm.certificates.isEmpty && _sslTlsCertificateId == null))
                  ? null
                  : () => _save(context, vm),
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(AppLocalizations.of(context).opsPreviewSaveFtp),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
