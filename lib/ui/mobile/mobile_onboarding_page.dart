import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/zh_plan_localizer.dart';
import 'package:pooldeck/ui/core/widgets/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class MobileOnboardingPage extends StatefulWidget {
  const MobileOnboardingPage({super.key});

  @override
  State<MobileOnboardingPage> createState() => _MobileOnboardingPageState();
}

class _MobileOnboardingPageState extends State<MobileOnboardingPage> {
  final _scrollCtrl = ScrollController();
  final _manualFormKey = GlobalKey();
  final _passwordFocusNode = FocusNode();
  final _hostCtrl = TextEditingController();
  final _remoteCtrl = TextEditingController();
  final _userCtrl = TextEditingController(text: 'truenas_admin');
  final _passwordCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();

  bool _useTls = true;
  bool _useApiKey = false;
  bool _readOnlyMode = true;
  bool _userToggledAccessMode = false;
  bool _showingTofuDialog = false;
  bool _autoReconnectTriggered = false;
  String? _reconnectNotice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final vm = context.read<ConnectionViewModel>();
      final prefs = context.read<AppPreferencesViewModel>();
      await vm.initialize();
      if (!mounted) return;
      if (!_autoReconnectTriggered &&
          prefs.autoReconnectLastServer &&
          !vm.hasActiveSession &&
          !vm.isConnecting &&
          vm.savedProfiles.isNotEmpty) {
        _autoReconnectTriggered = true;
        final sorted = [...vm.savedProfiles]..sort((a, b) {
            final at = a.lastConnectedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final bt = b.lastConnectedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            return bt.compareTo(at);
          });
        // Only auto-connect on cold launch when a persisted API key exists;
        // Read-Only password profiles require explicit password entry and must
        // not silently hijack or auto-scroll away from the landing screen.
        if (vm.hasSavedApiKey(sorted.first.id)) {
          await _connectSaved(vm, sorted.first);
        }
      }
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _passwordFocusNode.dispose();
    _hostCtrl.dispose();
    _remoteCtrl.dispose();
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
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
        await context.read<DashboardViewModel>().refresh();
        if (mounted) context.go('/overview');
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
        await context.read<DashboardViewModel>().refresh();
        if (mounted) context.go('/overview');
      } else if (mounted && vm.pendingTwoFactorChallenge) {
        await _handlePendingTwoFactor(vm);
      }
    } else {
      vm.dismissPendingCertificate();
    }
  }

  Future<void> _connectManual(ConnectionViewModel vm) async {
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
    final profile = NasServerProfile(
      id: 'nas-${lanAddr.host.toLowerCase()}-${lanAddr.port}',
      name: lanAddr.host,
      lanHost: lanAddr.host,
      lanPort: lanAddr.port,
      remoteHost: remoteAddr?.host,
      remotePort: remoteAddr?.port ?? defaultPort,
      useTls: _useTls,
      defaultReadOnly: _readOnlyMode,
      username: _useApiKey ? '' : enteredUser,
    );

    final ok = await vm.connectServer(
      profile: profile,
      // Never pass hidden default `truenas_admin` in API Key mode so
      // least-privilege accounts (e.g. `audit_ro`) authenticate seamlessly.
      username: _useApiKey ? null : enteredUser,
      password: _useApiKey ? null : _passwordCtrl.text,
      apiKey: _useApiKey ? _apiKeyCtrl.text.trim() : null,
      readOnlyMode: _readOnlyMode,
    );

    if (!mounted) return;
    if (ok) {
      await context.read<DashboardViewModel>().refresh();
      if (mounted) context.go('/overview');
    } else if (vm.pendingCertChallenge != null) {
      await _handlePendingChallenge(vm);
    } else if (vm.pendingTwoFactorChallenge) {
      await _handlePendingTwoFactor(vm);
    }
  }

  Future<void> _connectSaved(
    ConnectionViewModel vm,
    NasServerProfile profile,
  ) async {
    final savedKey = await vm.vaultService.getApiKey(profile.id);
    if (savedKey == null || savedKey.isEmpty) {
      // Read-only password sessions intentionally do not mint an API key;
      // pre-fill the form and guide the user to enter password instead of throwing.
      if (!mounted) return;
      final isZh = Localizations.localeOf(context).languageCode == 'zh';
      setState(() {
        _hostCtrl.text = profile.lanDisplayAddress;
        _remoteCtrl.text = profile.remoteDisplayAddress ?? '';
        _userCtrl.text = (profile.username != null &&
                profile.username!.trim().isNotEmpty)
            ? profile.username!
            : 'truenas_admin';
        _passwordCtrl.clear();
        _useTls = profile.useTls;
        _readOnlyMode = profile.defaultReadOnly;
        _useApiKey = false;
        _reconnectNotice = isZh
            ? '该服务器上次以只读密码模式登录（零写入未创建 API Key），已自动回填地址与账号，请在下方输入密码后连接。'
            : 'This profile used Read-Only password mode (zero writes, no stored API key). Address & username are prefilled — enter your password below to reconnect.';
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final formCtx = _manualFormKey.currentContext;
        if (formCtx != null) {
          Scrollable.ensureVisible(
            formCtx,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: 0.12,
          );
        }
        _passwordFocusNode.requestFocus();
      });
      return;
    }

    final ok = await vm.connectServer(
      profile: profile,
      readOnlyMode: _readOnlyMode || profile.defaultReadOnly,
    );
    if (!mounted) return;
    if (ok) {
      await context.read<DashboardViewModel>().refresh();
      if (mounted) context.go('/overview');
    } else if (vm.pendingCertChallenge != null) {
      await _handlePendingChallenge(vm);
    } else if (vm.pendingTwoFactorChallenge) {
      await _handlePendingTwoFactor(vm);
    }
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

  Future<void> _connectDemo(ConnectionViewModel vm) async {
    // Built-in Demo NAS is a 100% isolated sandbox: open in interactive mode
    // unless the user explicitly toggled the access-mode selector first.
    final ok = await vm.connectDemoSandbox(
      readOnlyMode: _userToggledAccessMode ? _readOnlyMode : false,
    );
    if (ok && mounted) {
      await context.read<DashboardViewModel>().refresh();
      if (mounted) context.go('/overview');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<ConnectionViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            Align(
              alignment: Alignment.centerRight,
              child: SegmentedButton<String>(
                key: const Key('onboarding_lang_switcher'),
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
                segments: const [
                  ButtonSegment(value: 'zh', label: Text('中文')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {isZh ? 'zh' : 'en'},
                onSelectionChanged: (s) => prefs.setLocale(Locale(s.first)),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [colors.heroGradientStart, colors.heroGradientEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: colors.heroGradientStart.withValues(alpha: 0.24),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: const Icon(
                          Icons.dns_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.onboardingWelcomeTitle,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              l10n.appTagline,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.onboardingWelcomeSubtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _MobileHeroTrustPill(
                        icon: Icons.verified_user_outlined,
                        label: l10n.onboardingPillZeroMod,
                      ),
                      _MobileHeroTrustPill(
                        icon: Icons.lan_outlined,
                        label: l10n.onboardingPillLocalFirst,
                      ),
                      _MobileHeroTrustPill(
                        icon: Icons.visibility_outlined,
                        label: l10n.onboardingPillReadOnlySafe,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Saved NAS Servers prioritized at top of viewport above Demo Sandbox
            if (vm.savedProfiles.isNotEmpty) ...[
              Card(
                key: const Key('mobile_saved_servers_card'),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.settingsSavedServers,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      for (final profile in vm.savedProfiles)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.storage_rounded),
                          onTap: vm.isConnecting
                              ? null
                              : () => _connectSaved(vm, profile),
                          title: Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            () {
                              final addr = profile.remoteDisplayAddress != null
                                  ? '${profile.lanDisplayAddress} • ${profile.remoteDisplayAddress}'
                                  : profile.lanDisplayAddress;
                              if (vm.hasSavedApiKey(profile.id)) return addr;
                              return '$addr • ${isZh ? '密码登录' : 'Password login'}';
                            }(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FilledButton.tonal(
                                key: Key('mobile_connect_saved_${profile.id}'),
                                onPressed: vm.isConnecting
                                    ? null
                                    : () => _connectSaved(vm, profile),
                                child: Text(isZh ? '连接' : 'Connect'),
                              ),
                              IconButton(
                                key: Key('mobile_delete_saved_${profile.id}'),
                                tooltip: isZh ? '删除服务器档案' : 'Delete server',
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: colors.critical,
                                ),
                                onPressed: vm.isConnecting
                                    ? null
                                    : () => vm.deleteSavedProfile(profile.id),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 10),
                      SwitchListTile(
                        key: const Key('mobile_auto_reconnect_switch'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          isZh
                              ? '启动时自动重连上次服务器'
                              : 'Auto-reconnect last server on launch',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        value: prefs.autoReconnectLastServer,
                        onChanged: prefs.setAutoReconnectLastServer,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Quick Demo Sandbox Card
            PoolDeckHoverCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SquircleIconBadge(
                        icon: Icons.science_rounded,
                        color: colors.protected,
                        backgroundColor: colors.protectedContainer,
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.onboardingTryDemoButton,
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.onboardingDemoSubtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      key: const Key('mobile_demo_connect_btn'),
                      onPressed:
                          vm.isConnecting ? null : () => _connectDemo(vm),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(l10n.onboardingTryDemoButton),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AccessModeSelectorCard(
              readOnlyMode: _readOnlyMode,
              onChanged: (v) => setState(() {
                _readOnlyMode = v;
                _userToggledAccessMode = true;
              }),
            ),
            const SizedBox(height: 16),

            // LAN mDNS Scan Section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.onboardingDiscoveredServers,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: vm.isScanning ? null : vm.startLanScan,
                          icon: vm.isScanning
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.radar_rounded, size: 18),
                          label: Text(l10n.onboardingScanLan),
                        ),
                      ],
                    ),
                    if (vm.discoveredDevices.isEmpty)
                      Text(
                        vm.isScanning
                            ? l10n.onboardingScanning
                            : l10n.onboardingNoDevicesFound,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                                  constraints: const BoxConstraints(
                                    maxWidth: 240,
                                  ),
                                  child: Text(
                                    '${d.name} (${d.host})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                onPressed: () {
                                  final hasCustomPort =
                                      d.port > 0 && d.port != 443 && d.port != 80;
                                  _hostCtrl.text = hasCustomPort
                                      ? '${d.host}:${d.port}'
                                      : d.host;
                                },
                              ),
                            )
                            .toList(),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Manual Connection Form
            Card(
              key: _manualFormKey,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.onboardingManualEntry,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 14),
                    TextField(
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
                      controller: _remoteCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.onboardingRemoteHostLabel,
                        hintText: l10n.onboardingRemoteHostHint,
                        prefixIcon: const Icon(Icons.vpn_lock_rounded),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n.onboardingUseHttps,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      value: _useTls,
                      onChanged: (v) => setState(() => _useTls = v),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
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
                      onSelectionChanged: (s) =>
                          setState(() => _useApiKey = s.first),
                    ),
                    const SizedBox(height: 14),
                    if (!_useApiKey) ...[
                      TextField(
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
                        onSubmitted: (_) => _connectManual(vm),
                        decoration: InputDecoration(
                          labelText: l10n.onboardingPasswordLabel,
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _readOnlyMode
                            ? (isZh
                                ? '只读巡检模式：密码仅用于本次会话身份校验，不生成 API Key、不落地保存密码、不修改任何 NAS 配置。'
                                : 'Read-Only Inspection Mode: password verifies this session only — no API key is minted, no password is saved, and zero NAS config changes occur.')
                            : l10n.onboardingPasswordNote,
                        key: const Key('mobile_onboarding_password_mode_note'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ] else ...[
                      TextField(
                        controller: _apiKeyCtrl,
                        decoration: InputDecoration(
                          labelText: l10n.onboardingApiKeyLabel,
                          hintText: l10n.onboardingApiKeyHint,
                          prefixIcon: const Icon(Icons.key_rounded),
                        ),
                      ),
                    ],
                    if (_reconnectNotice != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        key: const Key('mobile_onboarding_reconnect_notice'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.protected.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colors.protected.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          _reconnectNotice!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.protected,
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
                          isZh: Localizations.localeOf(context).languageCode ==
                              'zh',
                        ),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed:
                            vm.isConnecting ? null : () => _connectManual(vm),
                        child: vm.isConnecting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(l10n.onboardingConnectButton),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _MobileHeroTrustPill extends StatelessWidget {
  const _MobileHeroTrustPill({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
