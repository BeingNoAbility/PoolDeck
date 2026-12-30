import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/connection/connection_form_body_view.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

export 'connection_profile_edit_sheets.dart';

/// Shared helper to display a concise localized credential storage badge label
/// on saved server cards and switcher menus.
String credentialBadgeLabel(
  ConnectionViewModel vm,
  NasServerProfile profile, {
  required AppLocalizations l10n,
}) {
  if (vm.hasSavedApiKey(profile.id)) {
    return l10n.connApiKey;
  }
  if (vm.hasSavedPassword(profile.id)) {
    return l10n.connKeychainPassword;
  }
  return l10n.connSessionPassword;
}

/// Modal sheet wrapper for adding or reconnecting a TrueNAS server from Mobile
/// onboarding or the top-bar Server Switcher.
class ConnectionFormSheet extends StatefulWidget {
  const ConnectionFormSheet({
    super.key,
    this.initialProfile,
    this.initialReadOnlyMode,
    this.reconnectNotice,
    this.autoFocusPassword = false,
    this.autoExpandLanScan = false,
  });

  final NasServerProfile? initialProfile;
  final bool? initialReadOnlyMode;
  final String? reconnectNotice;
  final bool autoFocusPassword;
  final bool autoExpandLanScan;

  static Future<bool?> show(
    BuildContext context, {
    NasServerProfile? initialProfile,
    bool? initialReadOnlyMode,
    String? reconnectNotice,
    bool autoFocusPassword = false,
    bool autoExpandLanScan = false,
  }) {
    return showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 560,
      builder: (_) => ConnectionFormSheet(
        initialProfile: initialProfile,
        initialReadOnlyMode: initialReadOnlyMode,
        reconnectNotice: reconnectNotice,
        autoFocusPassword: autoFocusPassword,
        autoExpandLanScan: autoExpandLanScan,
      ),
    );
  }

  @override
  State<ConnectionFormSheet> createState() => _ConnectionFormSheetState();
}

class _ConnectionFormSheetState extends State<ConnectionFormSheet> {
  final _formCtrl = ConnectionFormController();

  @override
  void dispose() {
    _formCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isReconnect = widget.initialProfile != null;
    return ValueListenableBuilder<bool>(
      valueListenable: _formCtrl.isBusyListenable,
      builder: (context, isBusy, bodyChild) => PoolDeckSheetScaffold(
        accessScope: SheetAccessScope.localClientOnly,
        title: isReconnect
            ? l10n.connConnectTo(widget.initialProfile!.name)
            : l10n.connAddTruenasServer,
        subtitle: l10n.connConnectDirectlyToTruenasWith,
        icon: Icons.dns_rounded,
        isBusy: isBusy,
        actions: [
          TextButton(
            onPressed: isBusy ? null : () => Navigator.of(context).pop(false),
            child: Text(l10n.tofuCancel),
          ),
          FilledButton.icon(
            key: const Key('connection_submit_btn'),
            onPressed: isBusy ? null : _formCtrl.submit,
            icon: isBusy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(l10n.onboardingConnectButton),
          ),
        ],
        body: bodyChild,
      ),
      child: ConnectionFormBody(
        key: const Key('connection_form_sheet_body'),
        controller: _formCtrl,
        initialProfile: widget.initialProfile,
        initialReadOnlyMode: widget.initialReadOnlyMode,
        reconnectNotice: widget.reconnectNotice,
        autoFocusPassword: widget.autoFocusPassword,
        isCompactMobile: true,
        showInlineLanScan: !isReconnect,
        autoExpandLanScan: widget.autoExpandLanScan,
        hideInlineSubmitButton: true,
        onConnected: () {
          Provider.of<AppPreferencesViewModel?>(context, listen: false)
              ?.completeWelcomeGuide();
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop(true);
          }
          context.go('/overview');
        },
      ),
    );
  }
}

/// Reusable decoupled TrueNAS connection form shared by [ConnectionFormSheet]
/// (Mobile / Switcher modal) and [DesktopOnboardingPage] (right-pane studio).
class ConnectionFormBody extends StatefulWidget {
  const ConnectionFormBody({
    super.key,
    this.initialProfile,
    this.initialReadOnlyMode,
    this.reconnectNotice,
    this.autoFocusPassword = false,
    this.isCompactMobile = false,
    this.showInlineLanScan = false,
    this.autoExpandLanScan = false,
    this.showAccessModeToggle = true,
    this.hideInlineSubmitButton = false,
    this.onReadOnlyChanged,
    this.onConnected,
    this.controller,
  });

  final NasServerProfile? initialProfile;
  final bool? initialReadOnlyMode;
  final String? reconnectNotice;
  final bool autoFocusPassword;
  final bool isCompactMobile;
  final bool showInlineLanScan;
  final bool autoExpandLanScan;
  final bool showAccessModeToggle;
  final bool hideInlineSubmitButton;
  final ValueChanged<bool>? onReadOnlyChanged;
  final VoidCallback? onConnected;
  final ConnectionFormController? controller;

  @override
  State<ConnectionFormBody> createState() => _ConnectionFormBodyState();
}

/// Optional imperative handle so parent screens (e.g. Desktop split-pane or
/// [ConnectionFormSheet] pinned actions) can prefill inputs, observe busy
/// state, and trigger form submission.
class ConnectionFormController {
  final ValueNotifier<bool> _isBusyNotifier = ValueNotifier<bool>(false);
  void Function(NasServerProfile profile, {String? notice})? _prefillProfile;
  void Function(String hostAddress, {bool? useTls})? _prefillHost;
  void Function(bool readOnly)? _setReadOnly;
  Future<void> Function()? _submitAction;

  ValueListenable<bool> get isBusyListenable => _isBusyNotifier;

  void prefillProfile(NasServerProfile profile, {String? notice}) =>
      _prefillProfile?.call(profile, notice: notice);

  void prefillHost(String hostAddress, {bool? useTls}) =>
      _prefillHost?.call(hostAddress, useTls: useTls);

  void setReadOnly(bool readOnly) => _setReadOnly?.call(readOnly);

  Future<void> submit() => _submitAction?.call() ?? Future<void>.value();

  void dispose() => _isBusyNotifier.dispose();
}

class _ConnectionFormBodyState extends State<ConnectionFormBody> {
  @override
  Widget build(BuildContext context) => ConnectionFormBodyView(
        hostCtrl: _hostCtrl,
        remoteCtrl: _remoteCtrl,
        userCtrl: _userCtrl,
        passwordCtrl: _passwordCtrl,
        apiKeyCtrl: _apiKeyCtrl,
        passwordFocusNode: _passwordFocusNode,
        isCompactMobile: widget.isCompactMobile,
        showInlineLanScan: widget.showInlineLanScan,
        autoExpandLanScan: widget.autoExpandLanScan,
        showAccessModeToggle: widget.showAccessModeToggle,
        hideInlineSubmitButton: widget.hideInlineSubmitButton,
        useTls: _useTls,
        useApiKey: _useApiKey,
        readOnlyMode: _readOnlyMode,
        showPassword: _showPassword,
        finishingConnect: _finishingConnect,
        passwordPersistence: _passwordPersistence,
        rememberApiKey: _rememberApiKey,
        showPersistenceDetails: _showPersistenceDetails,
        showRemoteAndTls: _showRemoteAndTls,
        reconnectNotice: _reconnectNotice,
        hostError: _hostError,
        passwordError: _passwordError,
        apiKeyError: _apiKeyError,
        onHostChanged: _onHostChanged,
        onClearVmError: _clearVmError,
        onUseTlsChanged: (v) => setState(() => _useTls = v),
        onShowRemoteAndTls: () => setState(() => _showRemoteAndTls = true),
        onReadOnlyChanged: (ro) {
          setState(() => _applyReadOnlyMode(ro));
          widget.onReadOnlyChanged?.call(ro);
        },
        onUseApiKeyChanged: (v) {
          _clearVmError();
          setState(() {
            _useApiKey = v;
            _passwordError = null;
            _apiKeyError = null;
          });
        },
        onToggleShowPassword: () =>
            setState(() => _showPassword = !_showPassword),
        onPasswordChanged: () {
          _clearVmError();
          if (_passwordError != null) setState(() => _passwordError = null);
        },
        onApiKeyChanged: () {
          _clearVmError();
          if (_apiKeyError != null) setState(() => _apiKeyError = null);
        },
        onPasswordPersistenceChanged: (m) =>
            setState(() => _passwordPersistence = m),
        onRememberApiKeyChanged: (v) => setState(() => _rememberApiKey = v),
        onTogglePersistenceDetails: () => setState(
          () => _showPersistenceDetails = !_showPersistenceDetails,
        ),
        onSubmit: _submit,
      );

  final _hostCtrl = TextEditingController();
  final _remoteCtrl = TextEditingController();
  final _userCtrl = TextEditingController(text: 'truenas_admin');
  final _passwordCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _passwordFocusNode = FocusNode();

  bool _useTls = true;
  bool _useApiKey = false;
  bool _readOnlyMode = false;
  bool _showPassword = false;
  bool _finishingConnect = false;
  CredentialPersistenceMode _passwordPersistence =
      CredentialPersistenceMode.issueDeviceApiKey;
  bool _rememberApiKey = true;
  bool _showPersistenceDetails = false;
  bool _showRemoteAndTls = false;
  bool _showingTofuDialog = false;
  String? _reconnectNotice;
  String? _hostError;
  String? _passwordError;
  String? _apiKeyError;
  ConnectionViewModel? _boundVm;

  @override
  void initState() {
    super.initState();
    _readOnlyMode = widget.initialReadOnlyMode ??
        widget.initialProfile?.defaultReadOnly ??
        false;
    _reconnectNotice = widget.reconnectNotice;
    if (widget.initialProfile != null) {
      _applyProfile(widget.initialProfile!, notice: widget.reconnectNotice);
    } else {
      _passwordPersistence = _defaultPasswordModeFor(_readOnlyMode);
    }
    _attachController();
    if (widget.autoFocusPassword) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _passwordFocusNode.requestFocus();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vm = Provider.of<ConnectionViewModel?>(context, listen: false);
    if (!identical(vm, _boundVm)) {
      _boundVm?.removeListener(_syncControllerBusy);
      _boundVm = vm;
      _boundVm?.addListener(_syncControllerBusy);
      _syncControllerBusy();
    }
  }

  @override
  void didUpdateWidget(covariant ConnectionFormBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _attachController();
      _syncControllerBusy();
    }
    if (widget.initialReadOnlyMode != null &&
        widget.initialReadOnlyMode != oldWidget.initialReadOnlyMode) {
      _applyReadOnlyMode(widget.initialReadOnlyMode!);
    }
  }

  void _syncControllerBusy() {
    final c = widget.controller;
    if (c == null) return;
    final busy = (_boundVm?.isConnecting ?? false) || _finishingConnect;
    if (c._isBusyNotifier.value != busy) {
      c._isBusyNotifier.value = busy;
    }
  }

  void _attachController() {
    final c = widget.controller;
    if (c == null) return;
    c._prefillProfile = (profile, {String? notice}) {
      if (!mounted) return;
      setState(() => _applyProfile(profile, notice: notice));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _passwordFocusNode.requestFocus();
      });
    };
    c._prefillHost = (hostAddr, {bool? useTls}) {
      if (!mounted) return;
      setState(() {
        _hostCtrl.text = hostAddr;
        _hostError = null;
        _onHostChanged(hostAddr);
        if (useTls != null && (!Platform.isAndroid || useTls)) {
          _useTls = useTls;
        }
      });
    };
    c._setReadOnly = (ro) {
      if (!mounted) return;
      setState(() => _applyReadOnlyMode(ro));
    };
    c._submitAction = () async {
      if (!mounted) return;
      final vm = context.read<ConnectionViewModel>();
      await _submit(vm);
    };
  }

  CredentialPersistenceMode _defaultPasswordModeFor(bool readOnly) {
    return readOnly
        ? CredentialPersistenceMode.sessionOnly
        : CredentialPersistenceMode.issueDeviceApiKey;
  }

  void _applyReadOnlyMode(bool readOnly) {
    _readOnlyMode = readOnly;
    if (readOnly &&
        _passwordPersistence == CredentialPersistenceMode.issueDeviceApiKey) {
      _passwordPersistence = CredentialPersistenceMode.sessionOnly;
    } else if (!readOnly &&
        _passwordPersistence == CredentialPersistenceMode.sessionOnly &&
        widget.initialProfile == null) {
      _passwordPersistence = CredentialPersistenceMode.issueDeviceApiKey;
    }
  }

  void _applyProfile(NasServerProfile profile, {String? notice}) {
    _hostCtrl.text = profile.lanDisplayAddress;
    _remoteCtrl.text = profile.remoteDisplayAddress ?? '';
    _userCtrl.text =
        (profile.username != null && profile.username!.trim().isNotEmpty)
            ? profile.username!
            : 'truenas_admin';
    _passwordCtrl.clear();
    _useTls = profile.useTls;
    _readOnlyMode = profile.defaultReadOnly;
    _useApiKey = false;
    _reconnectNotice = notice;
    if (profile.credentialMode ==
        CredentialPersistenceMode.savePasswordInKeychain) {
      _passwordPersistence = CredentialPersistenceMode.savePasswordInKeychain;
    } else if (!profile.defaultReadOnly &&
        profile.credentialMode == CredentialPersistenceMode.issueDeviceApiKey) {
      _passwordPersistence = CredentialPersistenceMode.issueDeviceApiKey;
    } else {
      _passwordPersistence = CredentialPersistenceMode.sessionOnly;
    }
  }

  @override
  void dispose() {
    _boundVm?.removeListener(_syncControllerBusy);
    _hostCtrl.dispose();
    _remoteCtrl.dispose();
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    _apiKeyCtrl.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _clearVmError() {
    final vm = Provider.of<ConnectionViewModel?>(context, listen: false);
    if (vm != null && vm.errorMessage != null) {
      vm.clearError();
    }
  }

  void _onHostChanged(String value) {
    _clearVmError();
    final lower = value.trim().toLowerCase();
    final nextTls = (lower.startsWith('http://') || lower.startsWith('ws://'))
        ? false
        : ((lower.startsWith('https://') || lower.startsWith('wss://'))
            ? true
            : _useTls);
    if (_hostError != null || nextTls != _useTls) {
      setState(() {
        _hostError = null;
        _useTls = nextTls;
      });
    }
  }

  Future<void> _finishConnected() async {
    if (!mounted || _finishingConnect) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _finishingConnect = true);
    _syncControllerBusy();
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    if (dash != null) {
      unawaited(dash.refresh());
    }
    if (widget.onConnected != null) {
      widget.onConnected!();
    } else {
      context.go('/overview');
    }
  }

  Future<void> _handlePendingTwoFactor(ConnectionViewModel vm) async {
    if (!vm.pendingTwoFactorChallenge ||
        TwoFactorOtpDialog.isDialogOpen ||
        !mounted) {
      return;
    }
    final ok = await TwoFactorOtpDialog.resolvePendingChallenge(context, vm);
    if (ok && mounted) {
      await _finishConnected();
    } else if (mounted && vm.pendingTwoFactorChallenge) {
      await _handlePendingTwoFactor(vm);
    }
  }

  Future<void> _handlePendingChallenge(ConnectionViewModel vm) async {
    final challenge = vm.pendingCertChallenge;
    if (challenge == null || _showingTofuDialog) return;
    _showingTofuDialog = true;
    final ok = await TofuTrustDialog.resolvePendingChallenge(context, vm);
    _showingTofuDialog = false;
    if (!mounted) return;
    if (ok) {
      await _finishConnected();
    } else if (vm.pendingTwoFactorChallenge) {
      await _handlePendingTwoFactor(vm);
    } else if (vm.pendingCertChallenge != null) {
      await _handlePendingChallenge(vm);
    }
  }

  bool _isLocalLanOrOverlayHost(String rawHost) {
    final host = rawHost.trim().toLowerCase();
    if (host.isEmpty) return true;
    if (host == 'localhost' ||
        host == '::1' ||
        host.endsWith('.local') ||
        host.endsWith('.lan') ||
        host.endsWith('.home.arpa') ||
        host.endsWith('.ts.net') ||
        !host.contains('.')) {
      return true;
    }
    final parsed = InternetAddress.tryParse(host);
    if (parsed != null) {
      if (parsed.isLoopback || parsed.isLinkLocal) return true;
      if (parsed.type == InternetAddressType.IPv4) {
        final b = parsed.rawAddress;
        if (b[0] == 10 || b[0] == 127) return true;
        if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
        if (b[0] == 192 && b[1] == 168) return true;
        if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return true;
      } else if (parsed.type == InternetAddressType.IPv6) {
        if ((parsed.rawAddress[0] & 0xfe) == 0xfc) return true;
      }
    }
    return false;
  }

  Future<bool?> _confirmNonLanPlaintextWs(String host) async {
    var acknowledged = false;
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        final colors = dialogCtx.semanticColors;
        final l10n = AppLocalizations.of(dialogCtx);
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            key: const Key('non_lan_plaintext_ws_dialog'),
            icon: Icon(Icons.gpp_bad_rounded, color: colors.critical, size: 32),
            title: Text(l10n.connHighRiskPlaintextCredentialTransmission),
            content: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.connTargetIsOutsidePrivateLan(host)),
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      key: const Key('plaintext_ws_risk_checkbox'),
                      value: acknowledged,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (v) =>
                          setDialogState(() => acknowledged = v ?? false),
                      title: Text(
                        l10n.connIConfirmThisHostRuns,
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: Text(l10n.tofuCancel),
              ),
              OutlinedButton(
                key: const Key('plaintext_ws_proceed_btn'),
                onPressed:
                    acknowledged ? () => Navigator.of(ctx).pop(false) : null,
                child: Text(l10n.connContinuePlaintext),
              ),
              FilledButton.icon(
                key: const Key('plaintext_ws_switch_tls_btn'),
                onPressed: () => Navigator.of(ctx).pop(true),
                icon: const Icon(Icons.lock_rounded, size: 16),
                label: Text(l10n.connSwitchToWss),
              ),
            ],
          ),
        );
      },
    );
  }

  String _resolveProfileId(
    ConnectionViewModel vm,
    EndpointAddress lanAddr,
    String enteredUser,
  ) {
    if (widget.initialProfile != null) {
      return widget.initialProfile!.id;
    }
    final baseId = 'nas-${lanAddr.host.toLowerCase()}-${lanAddr.port}';
    final existing = vm.savedProfiles.where((p) => p.id == baseId).firstOrNull;
    if (existing == null) return baseId;
    final normUser = enteredUser.trim().toLowerCase();
    final sameUser = !_useApiKey &&
        (existing.username ?? '').trim().toLowerCase() == normUser &&
        existing.defaultReadOnly == _readOnlyMode;
    if (sameUser) return baseId;
    final suffix = normUser.isNotEmpty
        ? normUser.replaceAll(RegExp(r'[^a-z0-9_-]'), '_')
        : (_readOnlyMode ? 'ro' : 'key');
    final candidate = '$baseId-$suffix';
    if (!vm.savedProfiles.any((p) => p.id == candidate)) {
      return candidate;
    }
    return '$baseId-${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<void> _submit(ConnectionViewModel vm) async {
    if (vm.isConnecting || _finishingConnect) return;
    final l10n = AppLocalizations.of(context);
    final rawHost = _hostCtrl.text.trim();
    final hostErr = rawHost.isEmpty ? l10n.connHostRequiredError : null;
    final pwdErr = (!_useApiKey && _passwordCtrl.text.isEmpty)
        ? l10n.connPasswordRequiredError
        : null;
    final keyErr = (_useApiKey && _apiKeyCtrl.text.trim().isEmpty)
        ? l10n.connApiKeyRequiredError
        : null;
    if (hostErr != null || pwdErr != null || keyErr != null) {
      setState(() {
        _hostError = hostErr;
        _passwordError = pwdErr;
        _apiKeyError = keyErr;
      });
      return;
    }
    if (_hostError != null ||
        _passwordError != null ||
        _apiKeyError != null ||
        _reconnectNotice != null) {
      setState(() {
        _hostError = null;
        _passwordError = null;
        _apiKeyError = null;
        _reconnectNotice = null;
      });
    }

    var effectiveUseTls = _useTls;
    final initialDefaultPort = effectiveUseTls ? 443 : 80;
    final preliminaryAddr = EndpointAddress.parse(
      rawHost,
      defaultPort: initialDefaultPort,
    );
    if (!effectiveUseTls && !_isLocalLanOrOverlayHost(preliminaryAddr.host)) {
      final decision = await _confirmNonLanPlaintextWs(preliminaryAddr.host);
      if (!mounted || decision == null) return;
      if (decision == true) {
        setState(() => _useTls = true);
        effectiveUseTls = true;
      }
    }

    final defaultPort = effectiveUseTls ? 443 : 80;
    final lanAddr = EndpointAddress.parse(rawHost, defaultPort: defaultPort);
    final rawRemote = _remoteCtrl.text.trim();
    final remoteAddr = rawRemote.isNotEmpty
        ? EndpointAddress.tryParse(rawRemote, defaultPort: defaultPort)
        : null;
    final enteredUser = _userCtrl.text.trim();

    final keychainUnavailable = vm.vaultService.isUsingVolatileFallback;
    final CredentialPersistenceMode chosenMode;
    if (_useApiKey) {
      chosenMode = (!keychainUnavailable && _rememberApiKey)
          ? CredentialPersistenceMode.saveApiKeyInKeychain
          : CredentialPersistenceMode.sessionOnly;
    } else {
      if (keychainUnavailable) {
        chosenMode = CredentialPersistenceMode.sessionOnly;
      } else if (_readOnlyMode &&
          _passwordPersistence == CredentialPersistenceMode.issueDeviceApiKey) {
        chosenMode = CredentialPersistenceMode.sessionOnly;
      } else {
        chosenMode = _passwordPersistence;
      }
    }

    final profileId = _resolveProfileId(vm, lanAddr, enteredUser);
    final sharesHostWithDifferentPort = vm.savedProfiles.any(
      (p) =>
          p.lanHost.toLowerCase() == lanAddr.host.toLowerCase() &&
          p.lanPort != lanAddr.port,
    );
    final hostLabel = sharesHostWithDifferentPort
        ? '${lanAddr.host}:${lanAddr.port}'
        : lanAddr.host;
    final defaultDisplayName = widget.initialProfile?.name ??
        (profileId == 'nas-${lanAddr.host.toLowerCase()}-${lanAddr.port}'
            ? hostLabel
            : (enteredUser.isNotEmpty
                ? '$hostLabel ($enteredUser)'
                : '$hostLabel (${_readOnlyMode ? 'RO' : 'Key'})'));
    final profile = NasServerProfile(
      id: profileId,
      name: defaultDisplayName,
      lanHost: lanAddr.host,
      lanPort: lanAddr.port,
      remoteHost: remoteAddr?.host,
      remotePort: remoteAddr?.port ?? defaultPort,
      useTls: effectiveUseTls,
      defaultReadOnly: _readOnlyMode,
      username: _useApiKey ? '' : enteredUser,
      apiKeyId: widget.initialProfile?.apiKeyId,
      credentialMode: chosenMode,
    );

    final ok = await vm.connectServer(
      profile: profile,
      username: _useApiKey ? null : enteredUser,
      password: _useApiKey ? null : _passwordCtrl.text,
      apiKey: _useApiKey ? _apiKeyCtrl.text.trim() : null,
      readOnlyMode: _readOnlyMode,
      credentialMode: chosenMode,
    );

    if (!mounted) return;
    if (ok) {
      await _finishConnected();
    } else if (vm.pendingCertChallenge != null) {
      await _handlePendingChallenge(vm);
    } else if (vm.pendingTwoFactorChallenge) {
      await _handlePendingTwoFactor(vm);
    }
  }

}

