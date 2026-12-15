part of 'app_deployment_wizards.dart';

/// Focused Encrypted Friend Off-Site Backup pairing wizard powered by
/// Syncthing's stable REST API (`untrusted: true` + `receiveencrypted` +
/// filename obfuscation + content encryption).
class SyncthingPeerBackupDialog extends StatefulWidget {
  const SyncthingPeerBackupDialog({
    super.key,
    this.initialPort = 8384,
  });

  final int initialPort;

  @override
  State<SyncthingPeerBackupDialog> createState() =>
      _SyncthingPeerBackupDialogState();
}

class _SyncthingPeerBackupDialogState extends State<SyncthingPeerBackupDialog> {
  final _apiKeyCtrl = TextEditingController();
  late final TextEditingController _portCtrl;
  final _peerIdCtrl = TextEditingController();
  final _peerNameCtrl = TextEditingController();
  final _folderLabelCtrl = TextEditingController(text: 'FamilyPhotos-Offsite');
  final _customFolderIdCtrl = TextEditingController();
  final _passphraseCtrl = TextEditingController();

  SyncthingBackupRole _role = SyncthingBackupRole.senderToFriend;
  SyncthingOverviewState? _overview;
  bool _useHttps = false;
  bool _obscurePassphrase = true;
  bool _showCustomFolderId = false;
  bool _loading = false;
  bool _submitting = false;
  String? _error;
  String? _successBanner;

  @override
  void initState() {
    super.initState();
    _portCtrl = TextEditingController(text: widget.initialPort.toString());
    // Default to HTTPS (TOFU) whenever managing a remote TrueNAS endpoint so
    // Syncthing API keys and E2E passphrases never traverse remote links in cleartext.
    _useHttps =
        context.read<DashboardViewModel>().snapshot?.endpoint.type ==
            ActiveEndpointType.remote;
    _loadInitial();
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _portCtrl.dispose();
    _peerIdCtrl.dispose();
    _peerNameCtrl.dispose();
    _folderLabelCtrl.dispose();
    _customFolderIdCtrl.dispose();
    _passphraseCtrl.dispose();
    super.dispose();
  }

  Future<SyncthingRestClient> _createClient(
    DashboardViewModel vm,
    String apiKey,
    int port,
  ) async {
    String? pinned;
    final host = EndpointAddress.extractHost(
      vm.snapshot?.endpoint.displayHost ?? '',
    );
    if (_useHttps && host.isNotEmpty) {
      final uri = Uri(scheme: 'https', host: host, port: port);
      pinned = await vm.getPinnedCertFingerprint(uri);
    }
    return vm.buildSyncthingClient(
      apiKey: apiKey,
      port: port,
      useHttps: _useHttps,
      pinnedCertFingerprint: pinned,
    );
  }

  Future<bool> _handleSyncthingTofu(
    DashboardViewModel vm,
    TofuCertificateInfo cert, {
    required bool isMismatch,
    String? expectedFingerprint,
    required Uri uri,
  }) async {
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) => TofuTrustDialog(
        certificate: cert,
        previousFingerprint: isMismatch ? expectedFingerprint : null,
      ),
    );
    if (accepted == true) {
      await vm.savePinnedCertFingerprint(uri, cert.sha256Fingerprint);
      return true;
    }
    return false;
  }

  Future<void> _loadInitial() async {
    final vm = context.read<DashboardViewModel>();
    final savedKey = await vm.loadSyncthingApiKey();
    if (!mounted) return;
    if (savedKey != null && savedKey.isNotEmpty) {
      _apiKeyCtrl.text = savedKey;
    } else if (vm.snapshot?.serverProfile.isDemo == true) {
      _apiKeyCtrl.text = 'demo-syncthing-key';
    }
    if (_apiKeyCtrl.text.isNotEmpty) {
      await _connectSyncthing();
    }
  }

  Future<void> _connectSyncthing() async {
    final vm = context.read<DashboardViewModel>();
    final apiKey = _apiKeyCtrl.text.trim();
    if (apiKey.isEmpty) {
      setState(() => _error = 'Please enter the Syncthing REST API key.');
      return;
    }
    final port = int.tryParse(_portCtrl.text.trim()) ?? widget.initialPort;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await _createClient(vm, apiKey, port);
      final overview = await client.fetchOverview();
      await vm.saveSyncthingApiKey(apiKey);
      if (mounted) {
        setState(() {
          _overview = overview;
          _loading = false;
        });
      }
    } on UntrustedCertificateException catch (e) {
      final uri = e.wsUri ??
          Uri(scheme: 'https', host: e.certificate.host, port: e.certificate.port);
      final ok = await _handleSyncthingTofu(
        vm,
        e.certificate,
        isMismatch: false,
        uri: uri,
      );
      if (ok && mounted) {
        await _connectSyncthing();
        return;
      }
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } on CertificateMismatchException catch (e) {
      final uri = e.wsUri ??
          Uri(scheme: 'https', host: e.certificate.host, port: e.certificate.port);
      final ok = await _handleSyncthingTofu(
        vm,
        e.certificate,
        isMismatch: true,
        expectedFingerprint: e.expectedFingerprint,
        uri: uri,
      );
      if (ok && mounted) {
        await _connectSyncthing();
        return;
      }
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _submitPair() async {
    final l10n = AppLocalizations.of(context);
    final vm = context.read<DashboardViewModel>();
    final showTech =
        context.read<AppPreferencesViewModel>().isProMode;

    final req = SyncthingEncryptedPairRequest(
      peerDeviceId: _peerIdCtrl.text,
      peerName: _peerNameCtrl.text,
      folderLabel: _folderLabelCtrl.text,
      customFolderId: _customFolderIdCtrl.text,
      role: _role,
      encryptionPassword: _passphraseCtrl.text,
    );
    final validationErr = vm.syncthingPeerBackupUseCase.validateRequest(req);
    if (validationErr != null) {
      setState(() => _error = validationErr);
      return;
    }
    setState(() {
      _error = null;
      _successBanner = null;
    });

    final plan = vm.syncthingPeerBackupUseCase.buildPairPlan(req);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DryRunPreviewDialog(
        plan: plan,
        initiallyExpanded: showTech,
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final port = int.tryParse(_portCtrl.text.trim()) ?? widget.initialPort;
      final client = await _createClient(vm, _apiKeyCtrl.text.trim(), port);
      await vm.syncthingPeerBackupUseCase.applyEncryptedPair(
        client: client,
        request: req,
      );
      final refreshed = await client.fetchOverview();
      if (mounted) {
        setState(() {
          _overview = refreshed;
          _successBanner = l10n.syncthingPairSuccess;
          _submitting = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<DashboardViewModel>();
    final overview = _overview;

    return PoolDeckSheetScaffold(
      title: l10n.syncthingDialogTitle,
      icon: Icons.enhanced_encryption_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(
                    color: context.semanticColors.critical,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_successBanner != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        context.semanticColors.healthy.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _successBanner!,
                    style: TextStyle(
                      color: context.semanticColors.healthy,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Connection bar (responsive Wrap for both Desktop & Mobile dialogs)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    child: TextField(
                      key: const Key('syncthing_api_key_input'),
                      controller: _apiKeyCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: l10n.syncthingApiKeyLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 88,
                    child: TextField(
                      controller: _portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Port',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: _loading ? null : _connectSyncthing,
                    child: Text(l10n.syncthingConnectBtn),
                  ),
                  FilterChip(
                    key: const Key('syncthing_use_https_chip'),
                    selected: _useHttps,
                    label: const Text('HTTPS (TOFU)'),
                    onSelected: (v) => setState(() => _useHttps = v),
                  ),
                ],
              ),
              if (!_useHttps) ...[
                const SizedBox(height: 6),
                Text(
                  AppLocalizations.of(context).appWizNoteUsingPlaintextLanHttp,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.semanticColors.attention,
                      ),
                ),
              ],
              const SizedBox(height: 14),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (overview != null) ...[
                // My Device ID Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.syncthingMyDeviceIdLabel,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              overview.status.myId,
                              key: const Key('syncthing_my_device_id'),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontFamilyFallback: kPoolDeckMonoFontFallback,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () => Clipboard.setData(
                              ClipboardData(text: overview.status.myId),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (overview.folders.isNotEmpty) ...[
                  Text(
                    'Active Vaults (${overview.folders.length})',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  for (final f in overview.folders)
                    Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          f.isReceiveEncrypted || f.hasEncryptedPeer
                              ? Icons.lock_rounded
                              : Icons.sync_rounded,
                          color: context.semanticColors.healthy,
                        ),
                        title: Text(f.label.isNotEmpty ? f.label : f.id),
                        subtitle: Text('${f.type} • ${f.path}'),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],

                // Encrypted Role Selector
                SegmentedButton<SyncthingBackupRole>(
                  segments: [
                    ButtonSegment(
                      value: SyncthingBackupRole.senderToFriend,
                      label: Text(
                        l10n.syncthingRoleSender,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment(
                      value: SyncthingBackupRole.receiverForFriend,
                      label: Text(
                        l10n.syncthingRoleReceiver,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  selected: {_role},
                  onSelectionChanged: (s) => setState(() => _role = s.first),
                ),
                const SizedBox(height: 12),

                TextField(
                  key: const Key('syncthing_peer_id_input'),
                  controller: _peerIdCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.syncthingPeerIdLabel,
                    hintText: 'ABCDE12-FGHIJ34-...',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('syncthing_peer_name_input'),
                  controller: _peerNameCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.syncthingPeerNameLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('syncthing_folder_label_input'),
                  controller: _folderLabelCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.syncthingFolderLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${AppLocalizations.of(context).appWizSharedFolderId}'
                        '${SyncthingEncryptedPairRequest(peerDeviceId: '', peerName: '', folderLabel: _folderLabelCtrl.text, customFolderId: _customFolderIdCtrl.text, role: _role).folderId}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              fontFamilyFallback: const [
                                'Roboto',
                                'DejaVu Sans Mono',
                                'sans-serif',
                              ],
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ),
                    TextButton(
                      key: const Key('syncthing_toggle_custom_id_btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => setState(
                        () => _showCustomFolderId = !_showCustomFolderId,
                      ),
                      child: Text(
                        _showCustomFolderId
                            ? AppLocalizations.of(context).syncCustomFolderIdHide
                            : AppLocalizations.of(context).syncCustomFolderIdShow,
                      ),
                    ),
                  ],
                ),
                if (_showCustomFolderId) ...[
                  const SizedBox(height: 6),
                  TextField(
                    key: const Key('syncthing_custom_folder_id_input'),
                    controller: _customFolderIdCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      labelText:
                          AppLocalizations.of(context).appWizCustomSharedFolderIdMust,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                if (_role == SyncthingBackupRole.senderToFriend) ...[
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('syncthing_passphrase_input'),
                    controller: _passphraseCtrl,
                    obscureText: _obscurePassphrase,
                    decoration: InputDecoration(
                      labelText: l10n.syncthingPassphraseLabel,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        key: const Key('syncthing_passphrase_visibility_btn'),
                        icon: Icon(
                          _obscurePassphrase
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassphrase = !_obscurePassphrase,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('syncthing_gen_pass_btn'),
                    onPressed: () {
                      _passphraseCtrl.text = vm.syncthingPeerBackupUseCase
                          .generateStrongEncryptionPassphrase();
                    },
                    icon: const Icon(Icons.key_rounded, size: 16),
                    label: Text(l10n.syncthingGenPassBtn),
                  ),
                ],
              ],
            ],
          ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.dryRunCancel),
        ),
        FilledButton.icon(
          key: const Key('syncthing_pair_submit_btn'),
          onPressed: (_overview == null || _submitting || vm.isReadOnlySession)
              ? null
              : _submitPair,
          icon: const Icon(Icons.verified_user_outlined, size: 18),
          label: Text(l10n.syncthingPairSubmitBtn),
        ),
      ],
    );
  }
}
