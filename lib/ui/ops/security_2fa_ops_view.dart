import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/domain/security/totp_verifier.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/qr_code_widget.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/ops/tls_certificates_and_acme_card.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

/// Account Security & 2FA TOTP Management View (Phase 5.1).
///
/// Enforces an Anti-Lockout 3-Step Guard:
/// 1. Provision or rotate personal TOTP secret (`user.renew_2fa_secret`) -> render offline QR
/// 2. Verify a live 6-digit TOTP code locally via RFC 6238 [TotpVerifier]
/// 3. Only after verification passes (or if already provisioned & confirmed) allow
///    enabling global 2FA (`auth.twofactor.update`).
class Security2faOpsView extends StatefulWidget {
  const Security2faOpsView({super.key});

  @override
  State<Security2faOpsView> createState() => _Security2faOpsViewState();
}

class _Security2faOpsViewState extends State<Security2faOpsView> {
  TwoFactorSecretDto? _pendingSecret;
  bool _revealRawSecret = false;
  bool _totpVerified = false;
  String? _totpVerifyError;
  final _otpInputCtrl = TextEditingController();

  int _window = 1;
  bool _ssh2fa = false;
  bool _hydrated = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<SystemOpsViewModel>().loadSecurity();
      }
    });
  }

  @override
  void dispose() {
    _otpInputCtrl.dispose();
    super.dispose();
  }

  void _hydrateIfNeeded(SystemOpsViewModel vm) {
    if (!vm.securityLoaded || _hydrated) return;
    _hydrated = true;
    _window = vm.twoFactorConfig.window.clamp(0, 5);
    _ssh2fa = vm.twoFactorConfig.sshEnabled;
  }

  Future<void> _generateSecret(
    BuildContext context,
    SystemOpsViewModel vm,
    String username,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planRenewUser2faSecret(username: username, isZh: isZh);
    TwoFactorSecretDto? issued;
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        issued = await vm.executeRenewUser2faSecret(username);
      },
      successMessage: isZh
          ? '已生成新的动态口令密钥！请用验证器 App 扫描二维码并输入 6 位码完成核验。'
          : 'New 2FA TOTP secret issued! Scan the QR code and verify a 6-digit code.',
    );
    if (ok && issued != null && mounted) {
      setState(() {
        _pendingSecret = issued;
        _totpVerified = false;
        _totpVerifyError = null;
        _revealRawSecret = false;
        _otpInputCtrl.clear();
      });
    }
  }

  void _verifyEnteredOtp(bool isZh) {
    final secret = _pendingSecret;
    if (secret == null) return;
    final code = _otpInputCtrl.text.trim();
    final matched = TotpVerifier.verifyCode(
      base32Secret: secret.secret,
      code: code,
      intervalSeconds: secret.intervalSeconds,
      digits: secret.otpDigits,
      window: _window < 1 ? 1 : _window,
    );
    setState(() {
      if (matched) {
        _totpVerified = true;
        _totpVerifyError = null;
      } else {
        _totpVerified = false;
        _totpVerifyError = isZh
            ? '6 位动态码不匹配，请核对手机验证器与 NAS 时间是否同步后重试。'
            : '6-digit code did not match. Ensure phone and NAS clocks (NTP) are synced and retry.';
      }
    });
  }

  Future<void> _setGlobal2fa(
    BuildContext context,
    SystemOpsViewModel vm, {
    required bool enabled,
  }) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planUpdateGlobal2fa(
      enabled: enabled,
      window: _window,
      sshEnabled: _ssh2fa,
      isZh: isZh,
    );
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUpdateGlobal2fa(
        enabled: enabled,
        window: _window,
        sshEnabled: _ssh2fa,
      ),
      successMessage: enabled
          ? (isZh ? 'TrueNAS 全局双因素认证 (2FA) 已开启！' : 'Global TrueNAS 2FA is now ENABLED!')
          : (isZh ? 'TrueNAS 全局双因素认证已关闭。' : 'Global TrueNAS 2FA disabled.'),
    );
    if (ok && mounted) {
      setState(() {
        if (enabled) {
          _pendingSecret = null;
          _otpInputCtrl.clear();
        }
        _hydrated = false;
      });
    }
  }

  Future<void> _unsetPersonalSecret(
    BuildContext context,
    SystemOpsViewModel vm,
    String username,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planUnsetUser2faSecret(username: username, isZh: isZh);
    final ok = await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () => vm.executeUnsetUser2faSecret(username),
      successMessage: isZh
          ? '已清除账号「$username」的 2FA 密钥。'
          : 'Cleared 2FA secret for "$username".',
    );
    if (ok && mounted) {
      setState(() {
        _pendingSecret = null;
        _totpVerified = false;
        _otpInputCtrl.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final vm = context.watch<SystemOpsViewModel>();
    final dash = Provider.of<DashboardViewModel?>(context);
    final conn = Provider.of<ConnectionViewModel?>(context);
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final colors = context.semanticColors;
    final theme = Theme.of(context);

    _hydrateIfNeeded(vm);

    final globalEnabled = vm.twoFactorConfig.enabled;
    final adminUser = vm.currentAdminUser;
    final username = adminUser?.username ?? vm.repository.currentUsername ?? 'truenas_admin';
    final userConfigured = (adminUser?.twoFactorConfigured ?? false) || _pendingSecret != null;

    // Anti-lockout gate:
    // - If a new secret was just generated, user MUST verify its 6-digit TOTP code first.
    // - If user has NO secret at all, cannot enable global 2FA until generated & verified.
    final canEnableGlobal = !vm.isReadOnlySession &&
        !vm.isBusy &&
        ((_pendingSecret != null && _totpVerified) ||
            (_pendingSecret == null && (adminUser?.twoFactorConfigured ?? false)));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 80),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
        if (vm.loadingSecurity && !vm.securityLoaded)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              isZh ? '正在读取双因素认证 (2FA) 状态…' : 'Loading Two-Factor Authentication status…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

        // 1. Live 2FA Posture Card
        Card(
          key: const Key('security_2fa_status_card'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      globalEnabled
                          ? Icons.verified_user_rounded
                          : Icons.gpp_maybe_outlined,
                      color: globalEnabled ? colors.healthy : colors.attention,
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isZh
                                ? '管理员双因素认证 (2FA / TOTP)'
                                : 'Administrator Two-Factor Auth (2FA / TOTP)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            globalEnabled
                                ? (isZh
                                    ? 'TrueNAS 全局 2FA 已启用：密码登录均需 6 位动态口令保护（已签发的 API Key 不受影响）。'
                                    : 'Global 2FA is ACTIVE: password logins require a 6-digit TOTP code (API keys continue working).')
                                : (isZh
                                    ? '当前尚未启用全局 2FA。按下方防锁死三步向导绑定手机验证器后即可一键开启。'
                                    : 'Global 2FA is currently OFF. Follow the 3-step anti-lockout guide below to enable it safely.'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SoftBadgePill(
                      label: globalEnabled
                          ? (isZh ? '已开启' : 'Enabled')
                          : (isZh ? '未开启' : 'Off'),
                      color: globalEnabled ? colors.healthy : colors.attention,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: Icon(
                        userConfigured ? Icons.check_circle_rounded : Icons.key_off_rounded,
                        size: 16,
                        color: userConfigured ? colors.healthy : colors.attention,
                      ),
                      label: Text(
                        isZh
                            ? '当前账号 ($username)：${userConfigured ? '已绑定 TOTP 密钥' : '未绑定密钥'}'
                            : 'Current Admin ($username): ${userConfigured ? 'TOTP Bound' : 'Not Bound'}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    if (globalEnabled)
                      OutlinedButton.icon(
                        key: const Key('twofa_disable_global_btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.critical,
                        ),
                        onPressed: (vm.isReadOnlySession || vm.isBusy)
                            ? null
                            : () => _setGlobal2fa(context, vm, enabled: false),
                        icon: const Icon(Icons.lock_open_rounded, size: 16),
                        label: Text(isZh ? '关闭全局 2FA' : 'Disable Global 2FA'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Anti-Lockout 3-Step Personal TOTP Binding & Global Activation Card
        PoolDeckCollapsibleCard(
          key: const Key('twofa_setup_wizard_card'),
          leadingIcon: Icons.qr_code_2_rounded,
          title: isZh ? '防锁死三步向导：绑定验证器并启用 2FA' : 'Anti-Lockout 2FA Setup Wizard',
          summaryText: _pendingSecret != null
              ? (_totpVerified
                  ? (isZh ? '动态码核验通过 · 可安全开启全局 2FA' : '6-digit code verified • Ready to enable')
                  : (isZh ? '请扫码并输入 6 位动态码核验' : 'Scan QR & verify 6-digit code'))
              : (isZh ? '支持 Google / Apple 密码 / 1Password / Bitwarden' : 'Works with Google, Apple Passwords, 1Password, Bitwarden'),
          initiallyExpanded: !globalEnabled || _pendingSecret != null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Step 1
              Text(
                isZh
                    ? '第 1 步：为账号「$username」生成个人动态口令密钥'
                    : 'Step 1: Generate Personal TOTP Secret for "$username"',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('twofa_generate_secret_btn'),
                    onPressed: (vm.isReadOnlySession || vm.isBusy)
                        ? null
                        : () => _generateSecret(context, vm, username),
                    icon: const Icon(Icons.qr_code_rounded, size: 18),
                    label: Text(
                      userConfigured
                          ? (isZh ? '重新生成新二维码密钥' : 'Rotate / Regenerate QR Secret')
                          : (isZh ? '生成我的 2FA 二维码' : 'Generate My 2FA QR Code'),
                    ),
                  ),
                  if (userConfigured && !globalEnabled)
                    OutlinedButton.icon(
                      key: const Key('twofa_unset_secret_btn'),
                      onPressed: (vm.isReadOnlySession || vm.isBusy)
                          ? null
                          : () => _unsetPersonalSecret(context, vm, username),
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: Text(isZh ? '清除个人密钥' : 'Clear Personal Secret'),
                    ),
                ],
              ),

              if (_pendingSecret != null) ...[
                const SizedBox(height: 14),
                Center(
                  child: Column(
                    children: [
                      PoolDeckQrCodeWidget(
                        key: const Key('twofa_qr_widget'),
                        data: _pendingSecret!.provisioningUri,
                        size: 196,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isZh
                            ? '请使用身份验证器 App 扫描上方离线二维码（绝不经由任何云端服务）'
                            : 'Scan this offline QR code with your authenticator app',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => setState(
                              () => _revealRawSecret = !_revealRawSecret,
                            ),
                            icon: Icon(
                              _revealRawSecret
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 16,
                            ),
                            label: Text(
                              _revealRawSecret
                                  ? _pendingSecret!.secret
                                  : (isZh ? '显示手动输入密钥' : 'Reveal Setup Key'),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: _pendingSecret!.secret),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    isZh ? '已复制 Base32 密钥' : 'Copied Base32 setup key',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: Text(isZh ? '复制密钥' : 'Copy Key'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 24),

                // Step 2: Mandatory Local RFC 6238 Verification
                Text(
                  isZh
                      ? '第 2 步：输入验证器显示的 6 位动态码（防锁死强制核验）'
                      : 'Step 2: Verify 6-Digit Code (Anti-Lockout Guard)',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('twofa_verify_otp_input'),
                        controller: _otpInputCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: InputDecoration(
                          counterText: '',
                          labelText: isZh ? '6 位动态验证码' : '6-Digit TOTP Code',
                          hintText: '123456',
                          errorText: _totpVerifyError,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.tonal(
                      key: const Key('twofa_verify_otp_btn'),
                      onPressed: () => _verifyEnteredOtp(isZh),
                      child: Text(isZh ? '核验动态码' : 'Verify Code'),
                    ),
                  ],
                ),
                if (_totpVerified) ...[
                  const SizedBox(height: 8),
                  Row(
                    key: const Key('twofa_verified_badge'),
                    children: [
                      Icon(Icons.check_circle_rounded, color: colors.healthy, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isZh
                              ? '核验通过！动态口令同步正常，您现在可以安全开启全局 2FA。'
                              : 'Code verified! Your authenticator is in sync — safe to enable global 2FA.',
                          style: TextStyle(
                            color: colors.healthy,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],

              const Divider(height: 24),

              // Step 3: Global Activation & Pro options
              Text(
                isZh
                    ? '第 3 步：启用 TrueNAS 全局双因素认证'
                    : 'Step 3: Activate Global TrueNAS 2FA',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (prefs.isProMode) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _window,
                  decoration: InputDecoration(
                    labelText: isZh ? '时钟容错窗口 (Window, 推荐 1)' : 'Clock Tolerance Window (Recommended: 1)',
                  ),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('0 (Strict 30s)')),
                    DropdownMenuItem(value: 1, child: Text('1 (±30s, Recommended)')),
                    DropdownMenuItem(value: 2, child: Text('2 (±60s)')),
                  ],
                  onChanged: vm.isReadOnlySession
                      ? null
                      : (v) {
                          if (v != null) setState(() => _window = v);
                        },
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(isZh ? '同时对 SSH 登录强制 2FA (services.ssh)' : 'Also require 2FA for SSH logins'),
                    value: _ssh2fa,
                    onChanged: vm.isReadOnlySession
                        ? null
                        : (v) => setState(() => _ssh2fa = v),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (!canEnableGlobal && !globalEnabled && !vm.isReadOnlySession)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _pendingSecret != null
                        ? (isZh
                            ? '请先完成第 2 步 6 位动态码核验，通过后才允许开启全局 2FA（防锁死保护）。'
                            : 'Complete Step 2 code verification before enabling global 2FA (anti-lockout protection).')
                        : (isZh
                            ? '请先在第 1 步为当前管理员生成并核验 2FA 二维码密钥。'
                            : 'Generate and verify a personal 2FA QR secret in Step 1 first.'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.attention,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              FilledButton.icon(
                key: const Key('twofa_enable_global_btn'),
                onPressed: canEnableGlobal
                    ? () => _setGlobal2fa(context, vm, enabled: true)
                    : null,
                icon: const Icon(Icons.verified_user_rounded, size: 18),
                label: Text(
                  globalEnabled
                      ? (isZh ? '保存 2FA 高级参数' : 'Save 2FA Settings')
                      : (isZh ? '预览并开启全局 2FA' : 'Preview & Enable Global 2FA'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const TlsCertificatesAndAcmeCard(),
        if (!isPro) ...[
          const SizedBox(height: 16),
          Card(
            key: const Key('simple_basics_and_power_card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.settings_power_rounded,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isZh ? '系统基础状态与主机电源' : 'System Basics & Host Power',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(
                        avatar: const Icon(Icons.public_rounded, size: 15),
                        label: Text(
                          isZh
                              ? '时区：${vm.generalConfig.timezone.isEmpty ? "自动" : vm.generalConfig.timezone}'
                              : 'Timezone: ${vm.generalConfig.timezone.isEmpty ? "Auto" : vm.generalConfig.timezone}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Chip(
                        avatar: Icon(
                          vm.generalConfig.uiHttpsRedirect
                              ? Icons.lock_rounded
                              : Icons.lock_open_rounded,
                          size: 15,
                          color: vm.generalConfig.uiHttpsRedirect
                              ? colors.healthy
                              : colors.attention,
                        ),
                        label: Text(
                          vm.generalConfig.uiHttpsRedirect
                              ? (isZh ? '强制 HTTPS 已开启' : 'Force HTTPS ON')
                              : (isZh ? '未强制 HTTPS' : 'HTTP Allowed'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      if (conn?.activeProfile != null)
                        Chip(
                          avatar: const Icon(Icons.lan_outlined, size: 15),
                          label: Text(
                            conn!.activeProfile!.lanDisplayAddress,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  if (dash?.snapshot != null) ...[
                    const Divider(height: 22),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('device_reboot_nas_btn'),
                          onPressed: dash!.isReadOnlySession
                              ? null
                              : () => runSystemPowerFlow(
                                    context,
                                    dash,
                                    isShutdown: false,
                                    showTech: prefs.isProMode,
                                  ),
                          icon: const Icon(Icons.restart_alt_rounded, size: 17),
                          label: Text(isZh ? '重启 NAS' : 'Reboot NAS'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('device_shutdown_nas_btn'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.critical,
                          ),
                          onPressed: dash.isReadOnlySession
                              ? null
                              : () => runSystemPowerFlow(
                                    context,
                                    dash,
                                    isShutdown: true,
                                    showTech: prefs.isProMode,
                                  ),
                          icon: const Icon(
                            Icons.power_settings_new_rounded,
                            size: 17,
                          ),
                          label: Text(isZh ? '安全关机' : 'Shut Down NAS'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const ProModeSignpostBanner(
            signpostId: 'security_pro',
            messageZh: '需要配置 ACME DNS 自动续签、修改静态 IP/网桥、NTP 服务器、API 密钥或启动环境回滚？',
            messageEn: 'Need ACME DNS-01, Static IP/Bridge, NTP, API Keys, or Boot Environments?',
          ),
        ],
        ],
      ),
    );
  }
}
