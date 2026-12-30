import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/domain/security/totp_verifier.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/core/widgets/qr_code_widget.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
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
    final host =
        vm.dashboardViewModel.snapshot?.systemInfo.hostname ?? 'truenas';
    final issued = await PoolDeckActionRunner.of(context)
        .runOperation<TwoFactorSecretDto>(
      context,
      operation: vm.repository.security.renewUser2faSecretOp(
        username: username,
        hostname: host,
      ),
      execute: (op) => vm.executeOperation(op, refreshDashboard: true),
      successMessage:
          AppLocalizations.of(context).opsNew2faTotpSecretIssued,
    );
    if (issued != null && mounted) {
      setState(() {
        _pendingSecret = issued;
        _totpVerified = false;
        _totpVerifyError = null;
        _revealRawSecret = false;
        _otpInputCtrl.clear();
      });
    }
  }

  void _verifyEnteredOtp() {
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
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.security.updateGlobal2faOp(
        enabled: enabled,
        window: _window,
        sshEnabled: _ssh2fa,
      ),
      execute: (op) => vm.executeOperation(
        op,
        reloadSecurity: true,
        refreshDashboard: true,
      ),
      successMessage: enabled
          ? AppLocalizations.of(context).opsGlobalTruenas2faIsNow
          : AppLocalizations.of(context).opsGlobalTruenas2faDisabled,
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
    final ok = await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.security.unsetUser2faSecretOp(username: username),
      execute: (op) => vm.executeOperation(op, refreshDashboard: true),
      successMessage:
          AppLocalizations.of(context).opsCleared2faSecretFor(username),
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
    final vm = context.watch<SystemOpsViewModel>();
    final conn = Provider.of<ConnectionViewModel?>(context);
    final isPro = context.watch<AppPreferencesViewModel>().isProMode;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    _hydrateIfNeeded(vm);

    final policy = SessionAccessPolicy.of(context);
    final pageDecision = policy.evaluateWrite(
      requiredMethods: const [
        'user.renew_2fa_secret',
        'auth.twofactor.update',
      ],
    );
    final canUpdateGlobal2fa =
        policy.canWrite(const ['auth.twofactor.update']);
    final globalEnabled = vm.twoFactorConfig.enabled;
    final adminUser = vm.currentAdminUser;
    final username =
        adminUser?.username ?? vm.repository.currentUsername ?? 'truenas_admin';
    final userConfigured =
        (adminUser?.twoFactorConfigured ?? false) || _pendingSecret != null;
    final canEnableGlobal = canUpdateGlobal2fa &&
        !vm.isBusy &&
        ((_pendingSecret != null && _totpVerified) ||
            (_pendingSecret == null &&
                (adminUser?.twoFactorConfigured ?? false)));

    return SessionScopedLoader<SystemOpsViewModel>(
      shouldLoad: (v) => !v.securityLoaded && !v.loadingSecurity,
      onLoad: (_, v) {
        _hydrated = false;
        _pendingSecret = null;
        _totpVerified = false;
        _totpVerifyError = null;
        unawaited(v.loadSecurity());
      },
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        80 + MediaQuery.paddingOf(context).bottom,
      ),
      child: PoolDeckFormConstrainedBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pageDecision.isLocked)
              OpsReadOnlyNoticeBanner(decision: pageDecision),
            if (vm.loadingSecurity && !vm.securityLoaded)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  l10n.opsLoadingTwoFactorAuthenticationStatus,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            _build2faStatusCard(
              context,
              l10n,
              vm,
              username: username,
              globalEnabled: globalEnabled,
              userConfigured: userConfigured,
            ),
            const SizedBox(height: 14),
            _build2faSetupWizardCard(
              context,
              l10n,
              vm,
              isPro: isPro,
              username: username,
              globalEnabled: globalEnabled,
              userConfigured: userConfigured,
              canEnableGlobal: canEnableGlobal,
            ),
            const SizedBox(height: 16),
            const TlsCertificatesAndAcmeCard(),
            if (!isPro) ...[
              const SizedBox(height: 16),
              _buildSimpleBasicsCard(context, l10n, vm, conn),
              ProModeSignpostBanner(
                signpostId: 'security_pro',
                message: l10n.signpostSecurityPro,
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }

  Widget _build2faStatusCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required String username,
    required bool globalEnabled,
    required bool userConfigured,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return Card(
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
                        l10n.opsAdministratorTwoFactorAuth2fa,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        globalEnabled
                            ? l10n.opsGlobal2faIsActivePassword
                            : l10n.opsGlobal2faIsCurrentlyOff,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                SoftBadgePill(
                  label: globalEnabled ? l10n.statusEnabled : l10n.opsStatusOff,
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
                    userConfigured
                        ? Icons.check_circle_rounded
                        : Icons.key_off_rounded,
                    size: 16,
                    color: userConfigured ? colors.healthy : colors.attention,
                  ),
                  label: Text(
                    userConfigured
                        ? l10n.sec2faUserBound(username)
                        : l10n.sec2faUserUnbound(username),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (globalEnabled)
                  OutlinedButton.icon(
                    key: const Key('twofa_disable_global_btn'),
                    style:
                        OutlinedButton.styleFrom(foregroundColor: colors.critical),
                    onPressed: (!SessionAccessPolicy.of(context)
                                .canWrite(const ['auth.twofactor.update']) ||
                            vm.isBusy)
                        ? null
                        : () => _setGlobal2fa(context, vm, enabled: false),
                    icon: const Icon(Icons.lock_open_rounded, size: 16),
                    label: Text(l10n.opsDisableGlobal2fa),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _build2faSetupWizardCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required bool isPro,
    required String username,
    required bool globalEnabled,
    required bool userConfigured,
    required bool canEnableGlobal,
  }) {
    final theme = Theme.of(context);
    return PoolDeckCollapsibleCard(
      key: const Key('twofa_setup_wizard_card'),
      leadingIcon: Icons.qr_code_2_rounded,
      title: l10n.opsAntiLockout2faSetupWizard,
      summaryText: _pendingSecret != null
          ? (_totpVerified
              ? l10n.ops6DigitCodeVerifiedReady
              : l10n.opsScanQrVerify6Digit)
          : l10n.opsWorksWithGoogleApplePasswords,
      initiallyExpanded: !globalEnabled || _pendingSecret != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.opsStep1GeneratePersonalTotp(username),
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const Key('twofa_generate_secret_btn'),
                onPressed: (!SessionAccessPolicy.of(context)
                            .canWrite(const ['user.renew_2fa_secret']) ||
                        vm.isBusy)
                    ? null
                    : () => _generateSecret(context, vm, username),
                icon: const Icon(Icons.qr_code_rounded, size: 18),
                label: Text(
                  userConfigured
                      ? l10n.opsRotateRegenerateQrSecret
                      : l10n.opsGenerateMy2faQrCode,
                ),
              ),
              if (userConfigured && !globalEnabled)
                OutlinedButton.icon(
                  key: const Key('twofa_unset_secret_btn'),
                  onPressed: (!SessionAccessPolicy.of(context)
                              .canWrite(const ['user.unset_2fa_secret']) ||
                          vm.isBusy)
                      ? null
                      : () => _unsetPersonalSecret(context, vm, username),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(l10n.opsClearPersonalSecret),
                ),
            ],
          ),
          if (_pendingSecret != null)
            ..._buildPendingQrAndVerifySection(context, l10n, _pendingSecret!)
          else
            ..._buildStep2PlaceholderSection(context, l10n),
          const Divider(height: 24),
          ..._buildGlobalActivationSection(
            context,
            l10n,
            vm,
            isPro: isPro,
            globalEnabled: globalEnabled,
            canEnableGlobal: canEnableGlobal,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildStep2PlaceholderSection(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return [
      const Divider(height: 24),
      Opacity(
        opacity: 0.72,
        child: Container(
          key: const Key('twofa_step2_placeholder'),
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colors.cardBorder.withValues(alpha: 0.8),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.qr_code_scanner_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.sec2faStep2PlaceholderTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l10n.sec2faStep2PlaceholderBody,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildPendingQrAndVerifySection(
    BuildContext context,
    AppLocalizations l10n,
    TwoFactorSecretDto secret,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return [
      const SizedBox(height: 14),
      Center(
        child: Column(
          children: [
            PoolDeckQrCodeWidget(
              key: const Key('twofa_qr_widget'),
              data: secret.provisioningUri,
              size: 196,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.opsScanThisLocallyGeneratedQr,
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
                  onPressed: () =>
                      setState(() => _revealRawSecret = !_revealRawSecret),
                  icon: Icon(
                    _revealRawSecret
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 16,
                  ),
                  label: Text(
                    _revealRawSecret ? secret.secret : l10n.opsRevealSetupKey,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: secret.secret));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.opsCopiedBase32SetupKey),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(l10n.opsCopyKey),
                ),
              ],
            ),
          ],
        ),
      ),
      const Divider(height: 24),
      Text(
        l10n.opsStep2Verify6Digit,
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
                labelText: l10n.ops6DigitTotpCode,
                hintText: '123456',
                errorText: _totpVerifyError,
              ),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonal(
            key: const Key('twofa_verify_otp_btn'),
            onPressed: _verifyEnteredOtp,
            child: Text(l10n.opsVerifyCode),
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
                l10n.opsCodeVerifiedYourAuthenticatorIs,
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
    ];
  }

  List<Widget> _buildGlobalActivationSection(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm, {
    required bool isPro,
    required bool globalEnabled,
    required bool canEnableGlobal,
  }) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final canUpdateGlobal2fa = SessionAccessPolicy.of(context)
        .canWrite(const ['auth.twofactor.update']);
    return [
      Text(
        l10n.opsStep3ActivateGlobalTruenas,
        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      if (isPro) ...[
        const SizedBox(height: 8),
        PoolDeckWriteScope(
          locked: !canUpdateGlobal2fa,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _window,
                decoration: InputDecoration(
                  labelText: l10n.opsClockToleranceWindowRecommended1,
                ),
                items: [
                  DropdownMenuItem(
                    value: 0,
                    child: Text(l10n.opsTotpWindowStrict),
                  ),
                  DropdownMenuItem(
                    value: 1,
                    child: Text(l10n.opsTotpWindowRecommended),
                  ),
                  const DropdownMenuItem(value: 2, child: Text('2 (±60s)')),
                ],
                onChanged: !canUpdateGlobal2fa
                    ? null
                    : (v) {
                        if (v != null) setState(() => _window = v);
                      },
              ),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.opsAlsoRequire2faForSsh),
                  value: _ssh2fa,
                  onChanged: !canUpdateGlobal2fa
                      ? null
                      : (v) => setState(() => _ssh2fa = v),
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 10),
      if (!canEnableGlobal && !globalEnabled && canUpdateGlobal2fa)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            _pendingSecret != null
                ? l10n.opsCompleteStep2CodeVerification
                : l10n.opsGenerateAndVerifyAPersonal,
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
              ? l10n.opsSave2faSettings
              : l10n.opsPreviewEnableGlobal2fa,
        ),
      ),
    ];
  }

  Widget _buildSimpleBasicsCard(
    BuildContext context,
    AppLocalizations l10n,
    SystemOpsViewModel vm,
    ConnectionViewModel? conn,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return Card(
      key: const Key('simple_basics_and_power_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    color: theme.colorScheme.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.opsSystemBasics,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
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
                    l10n.secTimezoneChip(
                      vm.generalConfig.timezone.isEmpty
                          ? l10n.secTimezoneAuto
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
                        ? l10n.opsForceHttpsOn
                        : l10n.opsHttpAllowed,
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
              l10n.opsHostRebootAndSafeShutdown,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
