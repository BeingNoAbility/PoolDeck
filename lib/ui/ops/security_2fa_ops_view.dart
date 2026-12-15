import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/domain/security/totp_verifier.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/qr_code_widget.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/ops/tls_certificates_and_acme_card.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Account Security & 2FA TOTP Management View.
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
      successMessage: AppLocalizations.of(context).opsNew2faTotpSecretIssued,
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
        _totpVerifyError = AppLocalizations.of(context).ops6DigitCodeDidNot;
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
          ? (AppLocalizations.of(context).opsGlobalTruenas2faIsNow)
          : (AppLocalizations.of(context).opsGlobalTruenas2faDisabled),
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
      successMessage: AppLocalizations.of(context).opsCleared2faSecretFor((username).toString()),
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
      child: PoolDeckFormConstrainedBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        if (vm.isReadOnlySession) const OpsReadOnlyNoticeBanner(),
        if (vm.loadingSecurity && !vm.securityLoaded)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              AppLocalizations.of(context).opsLoadingTwoFactorAuthenticationStatus,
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
                            AppLocalizations.of(context).opsAdministratorTwoFactorAuth2fa,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            globalEnabled
                                ? (AppLocalizations.of(context).opsGlobal2faIsActivePassword)
                                : (AppLocalizations.of(context).opsGlobal2faIsCurrentlyOff),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SoftBadgePill(
                      label: globalEnabled
                          ? (AppLocalizations.of(context).auditCheckEnabled)
                          : (AppLocalizations.of(context).opsOffe3de),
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
                        userConfigured
                            ? AppLocalizations.of(context)
                                .sec2faUserBound(username)
                            : AppLocalizations.of(context)
                                .sec2faUserUnbound(username),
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
                        label: Text(AppLocalizations.of(context).opsDisableGlobal2fa),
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
          title: AppLocalizations.of(context).opsAntiLockout2faSetupWizard,
          summaryText: _pendingSecret != null
              ? (_totpVerified
                  ? (AppLocalizations.of(context).ops6DigitCodeVerifiedReady)
                  : (AppLocalizations.of(context).opsScanQrVerify6Digit))
              : (AppLocalizations.of(context).opsWorksWithGoogleApplePasswords),
          initiallyExpanded: !globalEnabled || _pendingSecret != null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Step 1
              Text(
                AppLocalizations.of(context).opsStep1GeneratePersonalTotp((username).toString()),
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
                          ? (AppLocalizations.of(context).opsRotateRegenerateQrSecret)
                          : (AppLocalizations.of(context).opsGenerateMy2faQrCode),
                    ),
                  ),
                  if (userConfigured && !globalEnabled)
                    OutlinedButton.icon(
                      key: const Key('twofa_unset_secret_btn'),
                      onPressed: (vm.isReadOnlySession || vm.isBusy)
                          ? null
                          : () => _unsetPersonalSecret(context, vm, username),
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: Text(AppLocalizations.of(context).opsClearPersonalSecret),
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
                        AppLocalizations.of(context).opsScanThisLocallyGeneratedQr,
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
                                  : (AppLocalizations.of(context).opsRevealSetupKey),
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
                                    AppLocalizations.of(context).opsCopiedBase32SetupKey,
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: Text(AppLocalizations.of(context).opsCopyKey),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 24),

                // Step 2: Mandatory Local RFC 6238 Verification
                Text(
                  AppLocalizations.of(context).opsStep2Verify6Digit,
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
                          labelText: AppLocalizations.of(context).ops6DigitTotpCode,
                          hintText: '123456',
                          errorText: _totpVerifyError,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.tonal(
                      key: const Key('twofa_verify_otp_btn'),
                      onPressed: () => _verifyEnteredOtp(isZh),
                      child: Text(AppLocalizations.of(context).opsVerifyCode),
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
                          AppLocalizations.of(context).opsCodeVerifiedYourAuthenticatorIs,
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
                AppLocalizations.of(context).opsStep3ActivateGlobalTruenas,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (prefs.isProMode) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _window,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).opsClockToleranceWindowRecommended1,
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
                    title: Text(AppLocalizations.of(context).opsAlsoRequire2faForSsh),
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
                        ? (AppLocalizations.of(context).opsCompleteStep2CodeVerification)
                        : (AppLocalizations.of(context).opsGenerateAndVerifyAPersonal),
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
                      ? (AppLocalizations.of(context).opsSave2faSettings)
                      : (AppLocalizations.of(context).opsPreviewEnableGlobal2fa),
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
                        Icons.info_outline_rounded,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppLocalizations.of(context).opsSystemBasics,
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
                          AppLocalizations.of(context).secTimezoneChip(
                            vm.generalConfig.timezone.isEmpty
                                ? AppLocalizations.of(context).secTimezoneAuto
                                : vm.generalConfig.timezone,
                          ),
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
                              ? (AppLocalizations.of(context).opsForceHttpsOn)
                              : (AppLocalizations.of(context).opsHttpAllowed),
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
                  const SizedBox(height: 8),
                  Text(
                    AppLocalizations.of(context).opsHostRebootAndSafeShutdown,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          ProModeSignpostBanner(
            signpostId: 'security_pro',
            message: AppLocalizations.of(context).signpostSecurityPro,
          ),
        ],
        ],
      ),
      ),
    );
  }
}
