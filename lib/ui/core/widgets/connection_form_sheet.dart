import 'dart:io';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Shared helper to display a concise localized credential storage badge label
/// on saved server cards and switcher menus.
String credentialBadgeLabel(
  ConnectionViewModel vm,
  NasServerProfile profile, {
  required bool isZh,
}) {
  if (vm.hasSavedApiKey(profile.id)) {
    return isZh ? 'API Key' : 'API Key';
  }
  if (vm.hasSavedPassword(profile.id)) {
    return isZh ? '钥匙串密码' : 'Keychain password';
  }
  return isZh ? '每次输密' : 'Session password';
}

/// Modal sheet wrapper for adding or reconnecting a TrueNAS server from Mobile
/// onboarding or the top-bar Server Switcher.
class ConnectionFormSheet extends StatelessWidget {
  const ConnectionFormSheet({
    super.key,
    this.initialProfile,
    this.initialReadOnlyMode,
    this.reconnectNotice,
    this.autoFocusPassword = false,
  });

  final NasServerProfile? initialProfile;
  final bool? initialReadOnlyMode;
  final String? reconnectNotice;
  final bool autoFocusPassword;

  static Future<bool?> show(
    BuildContext context, {
    NasServerProfile? initialProfile,
    bool? initialReadOnlyMode,
    String? reconnectNotice,
    bool autoFocusPassword = false,
  }) {
    return showPoolDeckActionSheet<bool>(
      context: context,
      desktopWidth: 560,
      builder: (_) => ConnectionFormSheet(
        initialProfile: initialProfile,
        initialReadOnlyMode: initialReadOnlyMode,
        reconnectNotice: reconnectNotice,
        autoFocusPassword: autoFocusPassword,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final isReconnect = initialProfile != null;
    return PoolDeckSheetScaffold(
      title: isReconnect
          ? (isZh
              ? '连接到 ${initialProfile!.name}'
              : 'Connect to ${initialProfile!.name}')
          : (isZh ? '新建 TrueNAS 连接' : 'Add TrueNAS Server'),
      subtitle: isZh
          ? '本地直连 TrueNAS，凭据保存方式由你自由选择'
          : 'Connect directly to TrueNAS with your choice of credential storage',
      icon: Icons.dns_rounded,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
      ],
      body: ConnectionFormBody(
        key: const Key('connection_form_sheet_body'),
        initialProfile: initialProfile,
        initialReadOnlyMode: initialReadOnlyMode,
        reconnectNotice: reconnectNotice,
        autoFocusPassword: autoFocusPassword,
        isCompactMobile: true,
        showInlineLanScan: !isReconnect,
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
    this.showAccessModeToggle = true,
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
  final bool showAccessModeToggle;
  final ValueChanged<bool>? onReadOnlyChanged;
  final VoidCallback? onConnected;
  final ConnectionFormController? controller;

  @override
  State<ConnectionFormBody> createState() => _ConnectionFormBodyState();
}

/// Optional imperative handle so parent screens (e.g. Desktop split-pane) can
/// prefill a saved profile or discovered LAN host directly into the form.
class ConnectionFormController {
  void Function(NasServerProfile profile, {String? notice})? _prefillProfile;
  void Function(String hostAddress, {bool? useTls})? _prefillHost;
  void Function(bool readOnly)? _setReadOnly;

  void prefillProfile(NasServerProfile profile, {String? notice}) =>
      _prefillProfile?.call(profile, notice: notice);

  void prefillHost(String hostAddress, {bool? useTls}) =>
      _prefillHost?.call(hostAddress, useTls: useTls);

  void setReadOnly(bool readOnly) => _setReadOnly?.call(readOnly);
}

class _ConnectionFormBodyState extends State<ConnectionFormBody> {
  final _hostCtrl = TextEditingController();
  final _remoteCtrl = TextEditingController();
  final _userCtrl = TextEditingController(text: 'truenas_admin');
  final _passwordCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _passwordFocusNode = FocusNode();

  bool _useTls = true;
  bool _useApiKey = false;
  bool _readOnlyMode = false;
  CredentialPersistenceMode _passwordPersistence =
      CredentialPersistenceMode.issueDeviceApiKey;
  bool _rememberApiKey = true;
  bool _showPersistenceDetails = false;
  bool _showingTofuDialog = false;
  String? _reconnectNotice;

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
  void didUpdateWidget(covariant ConnectionFormBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _attachController();
    }
    if (widget.initialReadOnlyMode != null &&
        widget.initialReadOnlyMode != oldWidget.initialReadOnlyMode) {
      _applyReadOnlyMode(widget.initialReadOnlyMode!);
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
    _hostCtrl.dispose();
    _remoteCtrl.dispose();
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    _apiKeyCtrl.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _onHostChanged(String value) {
    final lower = value.trim().toLowerCase();
    if ((lower.startsWith('http://') || lower.startsWith('ws://')) && _useTls) {
      setState(() => _useTls = false);
    } else if ((lower.startsWith('https://') || lower.startsWith('wss://')) &&
        !_useTls) {
      setState(() => _useTls = true);
    }
  }

  Future<void> _finishConnected() async {
    if (!mounted) return;
    await context.read<DashboardViewModel>().refresh();
    if (!mounted) return;
    if (widget.onConnected != null) {
      widget.onConnected!();
    } else {
      context.go('/overview');
    }
  }

  Future<void> _handlePendingTwoFactor(ConnectionViewModel vm) async {
    final username = vm.pendingTwoFactorUsername;
    if (username == null || !mounted) return;
    final code = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TwoFactorOtpDialog(username: username),
    );
    if (!mounted) return;
    if (code != null && code.trim().isNotEmpty) {
      final ok = await vm.submitTwoFactorCode(code.trim());
      if (ok && mounted) {
        await _finishConnected();
      } else if (mounted && vm.pendingTwoFactorChallenge) {
        await _handlePendingTwoFactor(vm);
      }
    } else {
      vm.dismissTwoFactorChallenge();
    }
  }

  Future<void> _handlePendingChallenge(ConnectionViewModel vm) async {
    final challenge = vm.pendingCertChallenge;
    if (challenge == null || _showingTofuDialog) return;
    _showingTofuDialog = true;
    final trusted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TofuTrustDialog(
        certificate: challenge.certificate,
        previousFingerprint: challenge.expectedFingerprint,
      ),
    );
    _showingTofuDialog = false;
    if (!mounted) return;
    if (trusted == true) {
      final ok = await vm.acceptPendingCertificateAndRetry();
      if (ok && mounted) {
        await _finishConnected();
      } else if (mounted && vm.pendingTwoFactorChallenge) {
        await _handlePendingTwoFactor(vm);
      }
    } else {
      vm.dismissPendingCertificate();
    }
  }

  Future<void> _submit(ConnectionViewModel vm) async {
    final rawHost = _hostCtrl.text.trim();
    if (rawHost.isEmpty) return;
    if (_reconnectNotice != null) {
      setState(() => _reconnectNotice = null);
    }

    final defaultPort = _useTls ? 443 : 80;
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

    final profileId = widget.initialProfile?.id ??
        'nas-${lanAddr.host.toLowerCase()}-${lanAddr.port}';
    final profile = NasServerProfile(
      id: profileId,
      name: widget.initialProfile?.name ?? lanAddr.host,
      lanHost: lanAddr.host,
      lanPort: lanAddr.port,
      remoteHost: remoteAddr?.host,
      remotePort: remoteAddr?.port ?? defaultPort,
      useTls: _useTls,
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<ConnectionViewModel>();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final keychainUnavailable = vm.vaultService.isUsingVolatileFallback;

    final effectivePasswordMode = keychainUnavailable
        ? CredentialPersistenceMode.sessionOnly
        : (_readOnlyMode &&
                _passwordPersistence ==
                    CredentialPersistenceMode.issueDeviceApiKey)
            ? CredentialPersistenceMode.sessionOnly
            : _passwordPersistence;

    Widget buildPersistenceOption({
      required CredentialPersistenceMode mode,
      required String title,
      required String subtitle,
      required bool enabled,
    }) {
      final selected = effectivePasswordMode == mode;
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: selected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
              : theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: Key('cred_mode_${mode.name}'),
            borderRadius: BorderRadius.circular(12),
            onTap: enabled
                ? () => setState(() => _passwordPersistence = mode)
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected
                      ? theme.colorScheme.primary.withValues(alpha: 0.55)
                      : colors.cardBorder,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: !enabled
                        ? theme.disabledColor
                        : (selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: enabled ? null : theme.disabledColor,
                          ),
                        ),
                        if (_showPersistenceDetails || !enabled) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: enabled
                                  ? theme.colorScheme.onSurfaceVariant
                                  : theme.disabledColor,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showInlineLanScan) ...[
          PoolDeckCollapsibleCard(
            headerKey: const Key('connection_sheet_mdns_collapsible'),
            embedded: true,
            title: l10n.onboardingDiscoveredServers,
            summaryText: vm.discoveredDevices.isEmpty
                ? (vm.isScanning
                    ? l10n.onboardingScanning
                    : (isZh ? '点击展开扫描局域网 TrueNAS' : 'Tap to scan local LAN'))
                : (isZh
                    ? '发现 ${vm.discoveredDevices.length} 台设备，点击自动填地址'
                    : 'Found ${vm.discoveredDevices.length} device(s)'),
            leadingIcon: Icons.radar_rounded,
            initiallyExpanded: vm.discoveredDevices.isNotEmpty,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: vm.isScanning ? null : vm.startLanScan,
                    icon: vm.isScanning
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.radar_rounded, size: 16),
                    label: Text(l10n.onboardingScanLan),
                  ),
                ),
                const SizedBox(height: 8),
                if (vm.discoveredDevices.isEmpty)
                  Text(
                    vm.isScanning
                        ? l10n.onboardingScanning
                        : l10n.onboardingNoDevicesFound,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: vm.discoveredDevices
                        .map(
                          (d) => ActionChip(
                            avatar: Icon(
                              d.isLikelyTrueNas
                                  ? Icons.verified_rounded
                                  : Icons.router_rounded,
                              size: 16,
                            ),
                            label: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 240),
                              child: Text(
                                '${d.name} (${d.host})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            onPressed: () {
                              final hasCustomPort =
                                  d.port > 0 && d.port != 443 && d.port != 80;
                              final addr = hasCustomPort
                                  ? '${d.host}:${d.port}'
                                  : d.host;
                              _hostCtrl.text = addr;
                              _onHostChanged(addr);
                              if (!Platform.isAndroid || d.recommendedUseTls) {
                                setState(() => _useTls = d.recommendedUseTls);
                              }
                            },
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        if (widget.showAccessModeToggle) ...[
          SegmentedButton<bool>(
            key: const Key('connection_access_mode_toggle'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment<bool>(
                value: false,
                icon: const Icon(Icons.admin_panel_settings_outlined, size: 16),
                label: Text(isZh ? '完整管理' : 'Full Admin'),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: Text(isZh ? '只读巡检' : 'Read-Only'),
              ),
            ],
            selected: {_readOnlyMode},
            onSelectionChanged: (s) {
              setState(() => _applyReadOnlyMode(s.first));
              widget.onReadOnlyChanged?.call(s.first);
            },
          ),
          const SizedBox(height: 14),
        ],

        TextField(
          key: const Key('connection_host_field'),
          controller: _hostCtrl,
          onChanged: _onHostChanged,
          decoration: InputDecoration(
            labelText: l10n.onboardingHostLabel,
            hintText: l10n.onboardingHostHint,
            prefixIcon: const Icon(Icons.lan_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('connection_remote_field'),
          controller: _remoteCtrl,
          decoration: InputDecoration(
            labelText: isZh
                ? '远程地址（选填 — VPN IP / 域名 / DDNS）'
                : 'Remote Address (Optional — VPN IP / Domain / DDNS)',
            hintText: isZh
                ? '如 100.x.x.x 或 nas.example.com:8443'
                : 'e.g. 100.x.x.x or nas.example.com:8443',
            prefixIcon: const Icon(Icons.vpn_lock_rounded),
          ),
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(
            l10n.onboardingUseHttps,
            style: theme.textTheme.bodySmall,
          ),
          value: _useTls,
          onChanged: (v) => setState(() => _useTls = v),
        ),
        const SizedBox(height: 8),

        // Auth method selector (explicitly decoupled from access mode & persistence)
        SegmentedButton<bool>(
          key: const Key('connection_auth_method_toggle'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment<bool>(
              value: false,
              label: Text(l10n.onboardingAuthModePassword),
            ),
            ButtonSegment<bool>(
              value: true,
              label: Text(l10n.onboardingAuthModeApiKey),
            ),
          ],
          selected: {_useApiKey},
          onSelectionChanged: (s) => setState(() => _useApiKey = s.first),
        ),
        const SizedBox(height: 14),

        if (!_useApiKey) ...[
          if (widget.isCompactMobile) ...[
            TextField(
              key: const Key('connection_username_field'),
              controller: _userCtrl,
              decoration: InputDecoration(
                labelText: l10n.onboardingUsernameLabel,
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('mobile_password_field'),
              controller: _passwordCtrl,
              focusNode: _passwordFocusNode,
              obscureText: true,
              onSubmitted: (_) => _submit(vm),
              decoration: InputDecoration(
                labelText: l10n.onboardingPasswordLabel,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
              ),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('connection_username_field'),
                    controller: _userCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.onboardingUsernameLabel,
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('desktop_password_field'),
                    controller: _passwordCtrl,
                    focusNode: _passwordFocusNode,
                    obscureText: true,
                    onSubmitted: (_) => _submit(vm),
                    decoration: InputDecoration(
                      labelText: l10n.onboardingPasswordLabel,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  isZh ? '凭据保存方式' : 'Credential Persistence',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => setState(
                  () => _showPersistenceDetails = !_showPersistenceDetails,
                ),
                child: Text(
                  _showPersistenceDetails
                      ? (isZh ? '收起说明' : 'Hide details')
                      : (isZh ? '查看区别' : 'Compare'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          buildPersistenceOption(
            mode: CredentialPersistenceMode.issueDeviceApiKey,
            enabled: !_readOnlyMode && !keychainUnavailable,
            title: isZh
                ? '签发本机专属 API Key（推荐）'
                : 'Issue Device API Key (Recommended)',
            subtitle: _readOnlyMode
                ? (isZh
                    ? '仅完整管理模式可选（只读不创建 Key）。'
                    : 'Full Admin only (Read-Only never mints keys).')
                : (isZh
                    ? '不保存密码，换取可单点吊销的设备令牌，支持 2FA 无感重连。'
                    : 'Mints a revocable device key in OS Keychain without storing password.'),
          ),
          buildPersistenceOption(
            mode: CredentialPersistenceMode.savePasswordInKeychain,
            enabled: !keychainUnavailable,
            title: isZh
                ? '在系统钥匙串中保存账号密码'
                : 'Save Password in OS Keychain',
            subtitle: keychainUnavailable
                ? (isZh
                    ? '当前系统钥匙串不可用。'
                    : 'OS Keychain unavailable.')
                : (isZh
                    ? '加密存于本机钥匙串，不创建 API Key，支持只读账号自动重连。'
                    : 'Encrypted in OS Keychain without minting an API key.'),
          ),
          buildPersistenceOption(
            mode: CredentialPersistenceMode.sessionOnly,
            enabled: true,
            title: isZh
                ? '仅本次运行有效（不保存凭据）'
                : 'This Session Only (Do Not Save)',
            subtitle: isZh
                ? '仅内存中保留以防切后台掉线，退出即清空。'
                : 'Kept in memory for background resume and cleared on exit.',
          ),
          const SizedBox(height: 2),
          Text(
            effectivePasswordMode ==
                    CredentialPersistenceMode.issueDeviceApiKey
                ? l10n.onboardingPasswordNote
                : (effectivePasswordMode ==
                        CredentialPersistenceMode.savePasswordInKeychain
                    ? (isZh
                        ? '当前策略：钥匙串加密保存密码（不创建 API Key）。'
                        : 'Active policy: password encrypted in OS Keychain (no API key).')
                    : (isZh
                        ? '当前策略：仅本次会话有效（不创建 API Key，退出即清空）。'
                        : 'Active policy: in-memory session only (no API key, cleared on exit).')),
            key: Key(
              widget.isCompactMobile
                  ? 'mobile_onboarding_password_mode_note'
                  : 'onboarding_password_mode_note',
            ),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ] else ...[
          TextField(
            key: const Key('connection_apikey_field'),
            controller: _apiKeyCtrl,
            onSubmitted: (_) => _submit(vm),
            decoration: InputDecoration(
              labelText: l10n.onboardingApiKeyLabel,
              hintText: l10n.onboardingApiKeyHint,
              prefixIcon: const Icon(Icons.key_rounded),
            ),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            key: const Key('api_key_remember_switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              isZh
                  ? '在系统钥匙串中记住此 API Key'
                  : 'Remember this API key in OS Keychain',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              keychainUnavailable
                  ? (isZh
                      ? '当前系统钥匙串不可用，仅本次运行有效'
                      : 'OS Keychain unavailable — session-only')
                  : (_rememberApiKey
                      ? (isZh
                          ? '下次启动可一键直连，无需重复粘贴'
                          : 'Saved securely for 1-tap reconnect')
                      : (isZh
                          ? '仅本次运行有效，退出 App 后清空'
                          : 'Volatile session-only — wiped on exit')),
              style: theme.textTheme.labelSmall,
            ),
            value: !keychainUnavailable && _rememberApiKey,
            onChanged: keychainUnavailable
                ? null
                : (v) => setState(() => _rememberApiKey = v),
          ),
        ],

        if (_reconnectNotice != null) ...[
          const SizedBox(height: 12),
          Container(
            key: Key(
              widget.isCompactMobile
                  ? 'mobile_onboarding_reconnect_notice'
                  : 'onboarding_reconnect_notice',
            ),
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.guardrailContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colors.guardrail.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              _reconnectNotice!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.guardrail,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (vm.errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            PoolDeckZhLocalizer.localizeConnectionError(
              vm.errorMessage!,
              isZh: isZh,
            ),
            style: TextStyle(
              color: theme.colorScheme.error,
              fontSize: 13,
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('connection_submit_btn'),
            onPressed: vm.isConnecting ? null : () => _submit(vm),
            icon: vm.isConnecting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(l10n.onboardingConnectButton),
          ),
        ),
      ],
    );
  }
}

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
    final vm = context.read<ConnectionViewModel>();
    final dash = context.read<DashboardViewModel>();
    setState(() {
      _submitting = true;
      _error = null;
    });
    final ok = await vm.connectServer(
      profile: widget.profile,
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      readOnlyMode: widget.profile.defaultReadOnly,
      credentialMode: _saveInKeychain
          ? CredentialPersistenceMode.savePasswordInKeychain
          : CredentialPersistenceMode.sessionOnly,
    );
    if (!mounted) return;
    if (ok) {
      await dash.refresh();
      if (mounted) Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _submitting = false;
      _error = vm.errorMessage ?? 'Connection failed';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<ConnectionViewModel>();
    final keychainUnavailable = vm.vaultService.isUsingVolatileFallback;
    return AlertDialog(
      key: const Key('quick_password_reconnect_dialog'),
      title: Text(
        isZh
            ? '输入密码连接 ${widget.profile.name}'
            : 'Sign in to ${widget.profile.name}',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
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
              decoration: InputDecoration(
                labelText: isZh ? '用户名' : 'Username',
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('quick_reconnect_password_input'),
              controller: _passCtrl,
              autofocus: true,
              obscureText: true,
              onSubmitted: (_) => _submitting ? null : _connect(),
              decoration: InputDecoration(
                labelText: isZh ? '密码' : 'Password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                isZh
                    ? '在系统钥匙串中记住密码（不修改 NAS）'
                    : 'Save password in OS Keychain (zero NAS writes)',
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
                PoolDeckZhLocalizer.localizeConnectionError(_error!, isZh: isZh),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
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
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _connect,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(isZh ? '连接' : 'Connect'),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final rawLan = _lanCtrl.text.trim();
    if (rawLan.isEmpty) {
      setState(() {
        _error = isZh ? '局域网地址不能为空。' : 'LAN address cannot be empty.';
      });
      return;
    }

    final effectiveTls = Platform.isAndroid ? true : _useTls;
    final defaultPort = effectiveTls ? 443 : 80;
    final lanAddr = EndpointAddress.tryParse(rawLan, defaultPort: defaultPort);
    if (lanAddr == null || lanAddr.host.isEmpty) {
      setState(() {
        _error = isZh
            ? '局域网地址格式无效，请输入 IP、主机名或 host:port。'
            : 'Invalid LAN address. Enter an IP, hostname, or host:port.';
      });
      return;
    }

    final rawRemote = _remoteCtrl.text.trim();
    EndpointAddress? remoteAddr;
    if (rawRemote.isNotEmpty) {
      remoteAddr = EndpointAddress.tryParse(rawRemote, defaultPort: defaultPort);
      if (remoteAddr == null || remoteAddr.host.isEmpty) {
        setState(() {
          _error = isZh
              ? '远程地址格式无效，请检查域名/IP 或留空。'
              : 'Invalid remote address. Check the host/port or leave empty.';
        });
        return;
      }
    }

    if (_credAction == ProfileCredentialEditAction.updatePassword &&
        _passwordCtrl.text.isEmpty) {
      setState(() {
        _error = isZh ? '请输入要保存的新密码。' : 'Enter the new password to save.';
      });
      return;
    }
    if (_credAction == ProfileCredentialEditAction.updateApiKey &&
        _apiKeyCtrl.text.trim().isEmpty) {
      setState(() {
        _error = isZh ? '请输入要保存的新 API Key。' : 'Enter the new API key to save.';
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
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final conn = context.watch<ConnectionViewModel>();
    final isActive = conn.activeProfile?.id == widget.profile.id && conn.isConnected;
    final keychainUnavailable = conn.vaultService.isUsingVolatileFallback;
    final currentCredLabel = credentialBadgeLabel(conn, widget.profile, isZh: isZh);
    final canReconnectDirectly = isActive &&
        (_credAction == ProfileCredentialEditAction.updatePassword ||
            _credAction == ProfileCredentialEditAction.updateApiKey ||
            (_credAction == ProfileCredentialEditAction.keep &&
                conn.hasStoredCredential(widget.profile.id)));

    return PoolDeckSheetScaffold(
      title: isZh ? '编辑 TrueNAS 连接信息' : 'Edit TrueNAS Server',
      subtitle: '${widget.profile.name} • ${widget.profile.lanDisplayAddress}',
      icon: Icons.edit_outlined,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        if (canReconnectDirectly)
          OutlinedButton(
            key: const Key('edit_profile_save_reconnect_btn'),
            onPressed: _saving ? null : () => _save(reconnectIfActive: true),
            child: Text(isZh ? '保存并重连' : 'Save & Reconnect'),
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
              : Text(isZh ? '保存修改' : 'Save'),
        ),
      ],
      body: Column(
        key: const Key('edit_server_profile_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('edit_profile_name_input'),
            controller: _nameCtrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: isZh ? '服务器名称' : 'Display Name',
              hintText: isZh ? '例如：客厅 TrueNAS' : 'e.g. Home TrueNAS',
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
              labelText: isZh ? '局域网地址（支持自定义端口）' : 'LAN Address (host or host:port)',
              hintText: '192.168.1.50 或 192.168.1.50:8443',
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
              labelText: isZh
                  ? '可选：远程访问地址（留空则清除）'
                  : 'Optional Remote Address (clear to remove)',
              hintText: 'nas.tailnet.ts.net 或 nas.example.com:8443',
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
              isZh ? '使用加密连接 (HTTPS / WSS)' : 'Use Encrypted TLS (HTTPS / WSS)',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Platform.isAndroid
                ? Text(
                    isZh
                        ? 'Android 端强制使用 HTTPS/WSS + 证书指纹锁定。'
                        : 'Android enforces encrypted WSS + TOFU pinning.',
                    style: theme.textTheme.bodySmall,
                  )
                : null,
            value: Platform.isAndroid ? true : _useTls,
            onChanged: Platform.isAndroid
                ? null
                : (v) => setState(() => _useTls = v),
          ),
          SwitchListTile(
            key: const Key('edit_profile_readonly_switch'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              isZh ? '连接时默认进入只读巡检模式' : 'Start in Read-Only Mode by default',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              isZh
                  ? '开启后每次连接先锁定写操作，需要修改配置时可随时在顶栏解锁。'
                  : 'Locks write RPCs on connect until you explicitly unlock Full Management.',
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
              labelText: isZh ? '登录用户名' : 'Username',
              hintText: 'truenas_admin',
              prefixIcon: const Icon(Icons.person_outline_rounded),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isZh
                ? '本机凭据管理（当前：$currentCredLabel）'
                : 'Stored Credentials (Current: $currentCredLabel)',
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
                  isZh ? '保持当前已保存凭据不变' : 'Keep existing stored credentials',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!keychainUnavailable)
                DropdownMenuItem(
                  value: ProfileCredentialEditAction.updatePassword,
                  child: Text(
                    isZh
                        ? '更新并保存新密码至系统钥匙串'
                        : 'Save a new password to OS Keychain',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (!keychainUnavailable)
                DropdownMenuItem(
                  value: ProfileCredentialEditAction.updateApiKey,
                  child: Text(
                    isZh
                        ? '替换为新的 API Key（存入系统钥匙串）'
                        : 'Replace with a new API Key (OS Keychain)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              DropdownMenuItem(
                value: ProfileCredentialEditAction.clearCredentials,
                child: Text(
                  isZh
                      ? '清除已保存凭据（改为每次手动输入）'
                      : 'Clear saved credentials (session-only)',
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
            TextField(
              key: const Key('edit_profile_new_password_input'),
              controller: _passwordCtrl,
              obscureText: true,
              decoration: InputDecoration(
                isDense: true,
                labelText: isZh ? '新密码（加密存入本机钥匙串）' : 'New Password (OS Keychain)',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          if (_credAction == ProfileCredentialEditAction.updateApiKey) ...[
            const SizedBox(height: 10),
            TextField(
              key: const Key('edit_profile_new_apikey_input'),
              controller: _apiKeyCtrl,
              obscureText: true,
              decoration: InputDecoration(
                isDense: true,
                labelText: isZh ? '新 API Key（如 1-xxxx...）' : 'New API Key (e.g. 1-xxxx...)',
                prefixIcon: const Icon(Icons.vpn_key_outlined),
                border: const OutlineInputBorder(),
              ),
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
                isZh
                    ? '提示：名称与远程故障切换地址保存后立即生效；若更改了局域网地址、端口、TLS 或凭据，点击「保存并重连」或下次重连时生效。'
                    : 'Note: Name and remote failover address apply immediately; LAN address, port, TLS, or credential changes take effect after reconnecting.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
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
}
