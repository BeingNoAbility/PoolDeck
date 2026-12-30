import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/ui/connection/connection_form_sheet.dart';

/// Compact in-place password dialog shown when switching to a saved server
/// whose credential mode is session-only (no persisted API key or password).
class QuickPasswordReconnectDialog extends StatefulWidget {
  const QuickPasswordReconnectDialog({
    super.key,
    required this.profile,
  });

  final NasServerProfile profile;

  static Future<bool?> show(
    BuildContext context, {
    required NasServerProfile profile,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => QuickPasswordReconnectDialog(profile: profile),
    );
  }

  @override
  State<QuickPasswordReconnectDialog> createState() =>
      _QuickPasswordReconnectDialogState();
}

class _QuickPasswordReconnectDialogState
    extends State<QuickPasswordReconnectDialog> {
  late final TextEditingController _userCtrl = TextEditingController(
    text: (widget.profile.username != null &&
            widget.profile.username!.trim().isNotEmpty)
        ? widget.profile.username!
        : 'truenas_admin',
  );
  final _passCtrl = TextEditingController();
  bool _showPassword = false;
  bool _saveInKeychain = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_submitting) return;
    final vm = context.read<ConnectionViewModel>();
    final dash = context.read<DashboardViewModel>();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      var ok = await vm.connectServer(
        profile: widget.profile,
        username: _userCtrl.text.trim(),
        password: _passCtrl.text,
        readOnlyMode: widget.profile.defaultReadOnly,
        credentialMode: _saveInKeychain
            ? CredentialPersistenceMode.savePasswordInKeychain
            : CredentialPersistenceMode.sessionOnly,
      );
      while (!ok) {
        if (!mounted) return;
        if (vm.pendingCertChallenge != null) {
          ok = await TofuTrustDialog.resolvePendingChallenge(context, vm);
          if (!mounted) return;
          if (!ok &&
              vm.pendingCertChallenge == null &&
              !vm.pendingTwoFactorChallenge &&
              vm.errorMessage == null) {
            return;
          }
        } else if (vm.pendingTwoFactorChallenge) {
          ok = await TwoFactorOtpDialog.resolvePendingChallenge(context, vm);
          if (!mounted) return;
          if (!ok &&
              !vm.pendingTwoFactorChallenge &&
              vm.errorMessage == null) {
            return;
          }
        } else {
          break;
        }
      }
      if (!mounted) return;
      if (ok) {
        unawaited(dash.refresh());
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _error = vm.errorMessage ??
            AppLocalizations.of(context).authErrUnknownFallback;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context).formatUserError(e));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ConnectionViewModel>();
    final keychainUnavailable = vm.vaultService.isUsingVolatileFallback;
    return AlertDialog(
      key: const Key('quick_password_reconnect_dialog'),
      scrollable: true,
      title: Text(
        AppLocalizations.of(context).connSignInTo((widget.profile.name).toString()),
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 400.0),
        ),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.profile.lanDisplayAddress,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _userCtrl,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).connUsername,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('quick_reconnect_password_input'),
                controller: _passCtrl,
                autofocus: true,
                obscureText: !_showPassword,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submitting ? null : _connect(),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).onboardingPasswordLabel,
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    key: const Key('quick_reconnect_password_visibility_btn'),
                    tooltip: _showPassword
                        ? AppLocalizations.of(context).tooltipHidePassword
                        : AppLocalizations.of(context).tooltipShowPassword,
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                AppLocalizations.of(context).connSavePasswordInOsKeychainZeroNas,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: !keychainUnavailable && _saveInKeychain,
              onChanged: keychainUnavailable
                  ? null
                  : (v) => setState(() => _saveInKeychain = v ?? false),
            ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  AppLocalizations.of(context).localizeConnectionError(_error!),
                  style: TextStyle(
                    color: context.semanticColors.critical,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(AppLocalizations.of(context).tofuCancel),
        ),
        FilledButton(
          onPressed: _submitting ? null : _connect,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(AppLocalizations.of(context).connConnect),
        ),
      ],
    );
  }
}

/// Modal editor for updating an already-saved TrueNAS server profile (name,
/// LAN/remote endpoints & ports, TLS, default access mode, username, and
/// optional credential replacement/clearing) without deleting and re-adding.
class EditServerProfileSheet extends StatefulWidget {
  const EditServerProfileSheet({
    super.key,
    required this.profile,
  });

  final NasServerProfile profile;

  static Future<NasServerProfile?> show(
    BuildContext context, {
    required NasServerProfile profile,
  }) {
    return showPoolDeckActionSheet<NasServerProfile>(
      context: context,
      desktopWidth: 540,
      builder: (_) => EditServerProfileSheet(profile: profile),
    );
  }

  @override
  State<EditServerProfileSheet> createState() => _EditServerProfileSheetState();
}

class _EditServerProfileSheetState extends State<EditServerProfileSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _lanCtrl;
  late final TextEditingController _remoteCtrl;
  late final TextEditingController _userCtrl;
  final _passwordCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();

  late bool _useTls;
  late bool _defaultReadOnly;
  bool _showNewPassword = false;
  bool _showNewApiKey = false;
  ProfileCredentialEditAction _credAction = ProfileCredentialEditAction.keep;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _nameCtrl = TextEditingController(text: p.name);
    _lanCtrl = TextEditingController(text: p.lanDisplayAddress);
    _remoteCtrl = TextEditingController(text: p.remoteDisplayAddress ?? '');
    _userCtrl = TextEditingController(text: p.username ?? '');
    _useTls = Platform.isAndroid ? true : p.useTls;
    _defaultReadOnly = p.defaultReadOnly;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _lanCtrl.dispose();
    _remoteCtrl.dispose();
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  void _onLanChanged(String value) {
    final lower = value.trim().toLowerCase();
    if (!Platform.isAndroid &&
        (lower.startsWith('http://') || lower.startsWith('ws://')) &&
        _useTls) {
      setState(() => _useTls = false);
    } else if ((lower.startsWith('https://') || lower.startsWith('wss://')) &&
        !_useTls) {
      setState(() => _useTls = true);
    }
  }

  Future<void> _save({bool reconnectIfActive = false}) async {
    final rawLan = _lanCtrl.text.trim();
    if (rawLan.isEmpty) {
      setState(() {
        _error = AppLocalizations.of(context).connLanAddressCannotBeEmpty;
      });
      return;
    }

    final effectiveTls = Platform.isAndroid ? true : _useTls;
    final defaultPort = effectiveTls ? 443 : 80;
    final lanAddr = EndpointAddress.tryParse(rawLan, defaultPort: defaultPort);
    if (lanAddr == null || lanAddr.host.isEmpty) {
      setState(() {
        _error = AppLocalizations.of(context).connInvalidLanAddressEnterAn;
      });
      return;
    }

    final rawRemote = _remoteCtrl.text.trim();
    EndpointAddress? remoteAddr;
    if (rawRemote.isNotEmpty) {
      remoteAddr = EndpointAddress.tryParse(rawRemote, defaultPort: defaultPort);
      if (remoteAddr == null || remoteAddr.host.isEmpty) {
        setState(() {
          _error = AppLocalizations.of(context).connInvalidRemoteAddressCheckThe;
        });
        return;
      }
    }

    if (_credAction == ProfileCredentialEditAction.updatePassword &&
        _passwordCtrl.text.isEmpty) {
      setState(() {
        _error = AppLocalizations.of(context).connEnterTheNewPasswordTo;
      });
      return;
    }
    if (_credAction == ProfileCredentialEditAction.updateApiKey &&
        _apiKeyCtrl.text.trim().isEmpty) {
      setState(() {
        _error = AppLocalizations.of(context).connEnterTheNewApiKey;
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final conn = context.read<ConnectionViewModel>();
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    try {
      final updated = await conn.updateSavedProfile(
        original: widget.profile,
        name: _nameCtrl.text,
        lanHost: lanAddr.host,
        lanPort: lanAddr.port,
        remoteHost: remoteAddr?.host,
        remotePort: remoteAddr?.port,
        useTls: effectiveTls,
        defaultReadOnly: _defaultReadOnly,
        username: _userCtrl.text,
        credentialAction: _credAction,
        newPassword: _passwordCtrl.text,
        newApiKey: _apiKeyCtrl.text.trim(),
      );
      if (!mounted) return;
      if (reconnectIfActive && conn.activeProfile?.id == updated.id) {
        if (conn.hasStoredCredential(updated.id)) {
          final ok = await conn.switchToSavedProfile(updated);
          if (ok && mounted && dash != null) {
            await dash.refresh();
          }
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = AppLocalizations.of(context).formatUserError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final conn = context.watch<ConnectionViewModel>();
    final isActive =
        conn.activeProfile?.id == widget.profile.id && conn.isConnected;
    final keychainUnavailable = conn.vaultService.isUsingVolatileFallback;
    final currentCredLabel = credentialBadgeLabel(
      conn,
      widget.profile,
      l10n: l10n,
    );
    final canReconnectDirectly = isActive &&
        (_credAction == ProfileCredentialEditAction.updatePassword ||
            _credAction == ProfileCredentialEditAction.updateApiKey ||
            (_credAction == ProfileCredentialEditAction.keep &&
                conn.hasStoredCredential(widget.profile.id)));

    return PoolDeckSheetScaffold(
      title: l10n.connEditTruenasServer,
      accessScope: SheetAccessScope.localClientOnly,
      subtitle: '${widget.profile.name} • ${widget.profile.lanDisplayAddress}',
      icon: Icons.edit_outlined,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.tofuCancel),
        ),
        if (canReconnectDirectly)
          OutlinedButton(
            key: const Key('edit_profile_save_reconnect_btn'),
            onPressed: _saving ? null : () => _save(reconnectIfActive: true),
            child: Text(l10n.connSaveReconnect),
          ),
        FilledButton(
          key: const Key('edit_profile_save_btn'),
          onPressed: _saving ? null : () => _save(),
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.connSave),
        ),
      ],
      body: Column(
        key: const Key('edit_server_profile_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._buildEndpointFields(context, l10n),
          const SizedBox(height: 14),
          ..._buildCredentialFields(
            context,
            l10n,
            currentCredLabel: currentCredLabel,
            keychainUnavailable: keychainUnavailable,
            isActive: isActive,
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(
                color: colors.critical,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildEndpointFields(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    return [
      TextField(
        key: const Key('edit_profile_name_input'),
        controller: _nameCtrl,
        decoration: InputDecoration(
          isDense: true,
          labelText: l10n.connDisplayName,
          hintText: l10n.connEGHomeTruenas,
          prefixIcon: const Icon(Icons.label_outline_rounded),
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('edit_profile_lan_input'),
        controller: _lanCtrl,
        onChanged: _onLanChanged,
        decoration: InputDecoration(
          isDense: true,
          labelText: l10n.connLanAddressHostOrHost,
          hintText: l10n.connLanHostHint,
          prefixIcon: const Icon(Icons.lan_outlined),
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('edit_profile_remote_input'),
        controller: _remoteCtrl,
        decoration: InputDecoration(
          isDense: true,
          labelText: l10n.connOptionalRemoteAddressClearTo,
          hintText: l10n.connRemoteHostHint,
          prefixIcon: const Icon(Icons.public_rounded),
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        key: const Key('edit_profile_tls_switch'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(
          l10n.connUseEncryptedTlsHttpsWss,
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Platform.isAndroid
            ? Text(
                l10n.connAndroidEnforcesEncryptedWssTofu,
                style: theme.textTheme.bodySmall,
              )
            : null,
        value: Platform.isAndroid ? true : _useTls,
        onChanged:
            Platform.isAndroid ? null : (v) => setState(() => _useTls = v),
      ),
      SwitchListTile(
        key: const Key('edit_profile_readonly_switch'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(
          l10n.connStartInReadOnlyMode,
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          l10n.connLocksWriteRpcsOnConnect,
          style: theme.textTheme.bodySmall,
        ),
        value: _defaultReadOnly,
        onChanged: (v) => setState(() => _defaultReadOnly = v),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('edit_profile_user_input'),
        controller: _userCtrl,
        decoration: InputDecoration(
          isDense: true,
          labelText: l10n.connLoginUsername,
          hintText: 'truenas_admin',
          prefixIcon: const Icon(Icons.person_outline_rounded),
          border: const OutlineInputBorder(),
        ),
      ),
    ];
  }

  List<Widget> _buildCredentialFields(
    BuildContext context,
    AppLocalizations l10n, {
    required String currentCredLabel,
    required bool keychainUnavailable,
    required bool isActive,
  }) {
    final theme = Theme.of(context);
    return [
      Text(
        l10n.connStoredCredentialsCurrent(currentCredLabel),
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 6),
      DropdownButtonFormField<ProfileCredentialEditAction>(
        key: const Key('edit_profile_cred_action_dropdown'),
        initialValue: _credAction,
        isExpanded: true,
        decoration: const InputDecoration(
          isDense: true,
          border: OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem(
            value: ProfileCredentialEditAction.keep,
            child: Text(
              l10n.connKeepExistingStoredCredentials,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!keychainUnavailable)
            DropdownMenuItem(
              value: ProfileCredentialEditAction.updatePassword,
              child: Text(
                l10n.connSaveANewPasswordTo,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (!keychainUnavailable)
            DropdownMenuItem(
              value: ProfileCredentialEditAction.updateApiKey,
              child: Text(
                l10n.connReplaceWithANewApi,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          DropdownMenuItem(
            value: ProfileCredentialEditAction.clearCredentials,
            child: Text(
              l10n.connClearSavedCredentialsSessionOnly,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
        onChanged: (v) {
          if (v == null) return;
          setState(() {
            _credAction = v;
            _error = null;
          });
        },
      ),
      if (_credAction == ProfileCredentialEditAction.updatePassword) ...[
        const SizedBox(height: 10),
        _buildSecretField(
          l10n: l10n,
          fieldKey: const Key('edit_profile_new_password_input'),
          toggleKey: const Key('edit_profile_password_visibility_btn'),
          controller: _passwordCtrl,
          labelText: l10n.connNewPasswordOsKeychain,
          prefixIcon: Icons.lock_outline_rounded,
          visible: _showNewPassword,
          onToggle: () => setState(() => _showNewPassword = !_showNewPassword),
        ),
      ],
      if (_credAction == ProfileCredentialEditAction.updateApiKey) ...[
        const SizedBox(height: 10),
        _buildSecretField(
          l10n: l10n,
          fieldKey: const Key('edit_profile_new_apikey_input'),
          toggleKey: const Key('edit_profile_apikey_visibility_btn'),
          controller: _apiKeyCtrl,
          labelText: l10n.connNewApiKeyEG,
          prefixIcon: Icons.vpn_key_outlined,
          visible: _showNewApiKey,
          onToggle: () => setState(() => _showNewApiKey = !_showNewApiKey),
        ),
      ],
      if (isActive) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            l10n.connNoteNameAndRemoteFailover,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ],
    ];
  }

  Widget _buildSecretField({
    required AppLocalizations l10n,
    required Key fieldKey,
    required Key toggleKey,
    required TextEditingController controller,
    required String labelText,
    required IconData prefixIcon,
    required bool visible,
    required VoidCallback onToggle,
  }) =>
      TextField(
        key: fieldKey,
        controller: controller,
        obscureText: !visible,
        decoration: InputDecoration(
          isDense: true,
          labelText: labelText,
          prefixIcon: Icon(prefixIcon),
          suffixIcon: IconButton(
            key: toggleKey,
            tooltip:
                visible ? l10n.tooltipHidePassword : l10n.tooltipShowPassword,
            icon: Icon(
              visible
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
            onPressed: onToggle,
          ),
          border: const OutlineInputBorder(),
        ),
      );
}
