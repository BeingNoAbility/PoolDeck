import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/connection/truenas_install_resources.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

enum _WelcomeStep {
  situation,
  accessMode,
  workspaceMode,
  installResources,
}

/// Skippable, stepped branching Q&A onboarding wizard embedded on Onboarding
/// only for brand-new users (no saved servers yet & welcome not completed).
///
/// Design invariants:
/// - Zero friction for veterans: top-right 1-tap Skip on every step discards
///   uncommitted wizard choices and reveals the standard connection screen.
/// - Every choice maps directly to real app configuration (`WorkspaceMode`,
///   pre-selected `readOnlyMode`, and automatic LAN discovery on handoff).
/// - Zero premature security prompts: biometric lock is offered Just-in-Time
///   via [JustInTimeBiometricPromptBanner] after the first saved-credential login.
class FirstLaunchWelcomeWizard extends StatefulWidget {
  const FirstLaunchWelcomeWizard({
    super.key,
    required this.onReadyToConnect,
    required this.onTryDemo,
    this.onSkipped,
    this.compact = false,
    this.isBusy = false,
  });

  final void Function({required bool readOnlyMode}) onReadyToConnect;
  final VoidCallback onTryDemo;
  final VoidCallback? onSkipped;
  final bool compact;
  final bool isBusy;

  @override
  State<FirstLaunchWelcomeWizard> createState() =>
      _FirstLaunchWelcomeWizardState();
}

class _FirstLaunchWelcomeWizardState extends State<FirstLaunchWelcomeWizard> {
  _WelcomeStep _step = _WelcomeStep.situation;
  bool _selectedReadOnly = true;

  void _goBack() {
    setState(() {
      _step = switch (_step) {
        _WelcomeStep.situation => _WelcomeStep.situation,
        _WelcomeStep.accessMode => _WelcomeStep.situation,
        _WelcomeStep.workspaceMode => _WelcomeStep.accessMode,
        _WelcomeStep.installResources => _WelcomeStep.situation,
      };
    });
  }

  void _handleSkip() {
    widget.onSkipped?.call();
    Provider.of<AppPreferencesViewModel?>(context, listen: false)
        ?.completeWelcomeGuide();
  }

  void _handleTryDemo() {
    if (widget.isBusy) return;
    widget.onTryDemo();
  }

  void _completeWithMode(WorkspaceMode mode) {
    final prefs =
        Provider.of<AppPreferencesViewModel?>(context, listen: false);
    prefs?.setWorkspaceMode(mode);
    widget.onReadyToConnect(readOnlyMode: _selectedReadOnly);
    prefs?.completeWelcomeGuide();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return PopScope(
      canPop: _step == _WelcomeStep.situation,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !widget.isBusy && _step != _WelcomeStep.situation) {
          _goBack();
        }
      },
      child: Card(
        key: const Key('first_launch_welcome_card'),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
          side: BorderSide(
            color: theme.colorScheme.primary.withValues(alpha: 0.28),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(widget.compact ? 12 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeaderRow(l10n, theme),
              SizedBox(height: widget.compact ? 6 : 12),
              AnimatedSize(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: KeyedSubtree(
                  key: ValueKey<_WelcomeStep>(_step),
                  child: _buildStepBody(l10n, theme, colors),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderRow(AppLocalizations l10n, ThemeData theme) {
    final isRoot = _step == _WelcomeStep.situation;
    final stepNumber = switch (_step) {
      _WelcomeStep.accessMode => '2',
      _WelcomeStep.workspaceMode => '3',
      _ => null,
    };

    return Row(
      children: [
        if (isRoot) ...[
          Icon(
            Icons.waving_hand_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.onbQuickStartGuide,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ] else ...[
          IconButton(
            key: const Key('welcome_back_btn'),
            tooltip: l10n.appWizBack,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            onPressed: widget.isBusy ? null : _goBack,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: stepNumber != null
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        l10n.onbStepProgress(stepNumber, '3'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  )
                : Text(
                    l10n.onbInstallResourcesTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ],
        TextButton(
          key: const Key('welcome_skip_btn'),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: widget.isBusy ? null : _handleSkip,
          child: Text(l10n.onbSkip),
        ),
      ],
    );
  }

  Widget _buildStepBody(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      switch (_step) {
        _WelcomeStep.situation => _buildStep1Situation(l10n, theme, colors),
        _WelcomeStep.accessMode => _buildStep2AccessMode(l10n, theme, colors),
        _WelcomeStep.workspaceMode =>
          _buildStep3WorkspaceMode(l10n, theme, colors),
        _WelcomeStep.installResources => TrueNasInstallResourcesBody(
            compact: widget.compact,
            isDemoBusy: widget.isBusy,
            onTryDemo: _handleTryDemo,
          ),
      };

  Widget _buildStepPrompt(
    ThemeData theme, {
    required String question,
    required String subtitle,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            question,
            style: (widget.compact
                    ? theme.textTheme.titleSmall
                    : theme.textTheme.titleMedium)
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      );

  Widget _buildStep1Situation(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildStepPrompt(
            theme,
            question: l10n.onbStep1Question,
            subtitle: l10n.onbStep1Subtitle,
          ),
          SizedBox(height: widget.compact ? 8 : 14),
          _WelcomeChoiceTile(
            key: const Key('welcome_branch_have_truenas'),
            compact: widget.compact,
            icon: Icons.dns_rounded,
            accentColor: theme.colorScheme.primary,
            badgeBackgroundColor: theme.colorScheme.primaryContainer,
            title: l10n.onbIHaveTruenas,
            subtitle: l10n.onbHaveTruenasSubtitle,
            highlighted: true,
            onTap: widget.isBusy
                ? null
                : () => setState(() => _step = _WelcomeStep.accessMode),
          ),
          SizedBox(height: widget.compact ? 6 : 8),
          _WelcomeChoiceTile(
            key: const Key('welcome_branch_try_demo'),
            compact: widget.compact,
            icon: Icons.science_rounded,
            accentColor: colors.sandbox,
            badgeBackgroundColor: colors.sandboxContainer,
            title: l10n.onbTryDemoNas,
            subtitle: l10n.onbTryDemoSubtitle,
            onTap: widget.isBusy ? null : _handleTryDemo,
          ),
          SizedBox(height: widget.compact ? 6 : 8),
          _WelcomeChoiceTile(
            key: const Key('welcome_branch_install_guide'),
            compact: widget.compact,
            icon: Icons.menu_book_rounded,
            accentColor: colors.attention,
            badgeBackgroundColor: colors.attentionContainer,
            title: l10n.onbNotInstalledTitle,
            subtitle: l10n.onbNotInstalledSubtitle,
            onTap: widget.isBusy
                ? null
                : () => setState(() => _step = _WelcomeStep.installResources),
          ),
        ],
      );

  Widget _buildStep2AccessMode(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildStepPrompt(
            theme,
            question: l10n.onbStep2Question,
            subtitle: l10n.onbStep2Subtitle,
          ),
          SizedBox(height: widget.compact ? 10 : 14),
          _WelcomeChoiceTile(
            key: const Key('welcome_access_readonly'),
            compact: widget.compact,
            icon: Icons.visibility_rounded,
            accentColor: colors.guardrail,
            badgeBackgroundColor: colors.guardrailContainer,
            title: l10n.onbAccessReadOnlyTitle,
            subtitle: l10n.onbAccessReadOnlySubtitle,
            highlighted: true,
            onTap: () => setState(() {
              _selectedReadOnly = true;
              _step = _WelcomeStep.workspaceMode;
            }),
          ),
          const SizedBox(height: 8),
          _WelcomeChoiceTile(
            key: const Key('welcome_access_admin'),
            compact: widget.compact,
            icon: Icons.admin_panel_settings_rounded,
            accentColor: theme.colorScheme.primary,
            badgeBackgroundColor: theme.colorScheme.primaryContainer,
            title: l10n.onbAccessAdminTitle,
            subtitle: l10n.onbAccessAdminSubtitle,
            onTap: () => setState(() {
              _selectedReadOnly = false;
              _step = _WelcomeStep.workspaceMode;
            }),
          ),
        ],
      );

  Widget _buildStep3WorkspaceMode(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildStepPrompt(
            theme,
            question: l10n.onbStep3Question,
            subtitle: l10n.onbStep3Subtitle,
          ),
          SizedBox(height: widget.compact ? 10 : 14),
          _WelcomeChoiceTile(
            key: const Key('welcome_mode_simple'),
            compact: widget.compact,
            icon: Icons.spa_rounded,
            accentColor: colors.healthy,
            badgeBackgroundColor: colors.healthyContainer,
            title: l10n.onbModeSimpleTitle,
            subtitle: l10n.onbModeSimpleSubtitle,
            highlighted: true,
            onTap: () => _completeWithMode(WorkspaceMode.simple),
          ),
          const SizedBox(height: 8),
          _WelcomeChoiceTile(
            key: const Key('welcome_mode_pro'),
            compact: widget.compact,
            icon: Icons.tune_rounded,
            accentColor: colors.proBadge,
            badgeBackgroundColor: colors.proBadgeContainer,
            title: l10n.onbModeProTitle,
            subtitle: l10n.onbModeProSubtitle,
            onTap: () => _completeWithMode(WorkspaceMode.pro),
          ),
        ],
      );
}

class _WelcomeChoiceTile extends StatelessWidget {
  const _WelcomeChoiceTile({
    super.key,
    required this.icon,
    required this.accentColor,
    required this.badgeBackgroundColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.compact = false,
    this.highlighted = false,
  });

  final IconData icon;
  final Color accentColor;
  final Color badgeBackgroundColor;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool compact;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final radius = BorderRadius.circular(12);
    final disabled = onTap == null;

    return Opacity(
      opacity: disabled ? 0.6 : 1.0,
      child: Material(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 14,
              vertical: compact ? 8 : 12,
            ),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: highlighted
                    ? accentColor.withValues(alpha: 0.36)
                    : colors.cardBorder,
              ),
            ),
            child: Row(
              children: [
                SquircleIconBadge(
                  icon: icon,
                  color: accentColor,
                  backgroundColor: badgeBackgroundColor,
                  size: compact ? 34 : 38,
                  iconSize: compact ? 17 : 19,
                ),
                SizedBox(width: compact ? 10 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Just-in-Time biometric lock prompt displayed once on `/overview` right after
/// a user saves real TrueNAS credentials to the OS keychain on a device with
/// biometric hardware (never shown prematurely on cold-start or Demo mode).
class JustInTimeBiometricPromptBanner extends StatelessWidget {
  const JustInTimeBiometricPromptBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = Provider.of<AppPreferencesViewModel?>(context);
    final conn = Provider.of<ConnectionViewModel?>(context);
    if (prefs == null || conn == null) return const SizedBox.shrink();

    final profile = conn.activeProfile;
    final hasSavedRealCredential = profile != null &&
        !profile.isDemo &&
        (profile.credentialMode != CredentialPersistenceMode.sessionOnly ||
            conn.hasStoredCredential(profile.id));
    if (!hasSavedRealCredential ||
        !prefs.biometricSupported ||
        prefs.biometricLockEnabled ||
        prefs.biometricPromptDismissed) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        key: const Key('jit_biometric_prompt_banner'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.guardrailContainer.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colors.guardrail.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.fingerprint_rounded,
                  size: 20,
                  color: colors.guardrail,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).onbServerCredentialsSavedProtectWith,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.guardrail,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              AppLocalizations.of(context).onbRequiresDeviceBiometricsWhenReturning,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('jit_biometric_enable_btn'),
                  onPressed: () async {
                    final l10n = AppLocalizations.of(context);
                    final result = await prefs.vaultService
                        .authenticateBiometricDetailed(
                      l10n.onbAuthenticateToEnablePooldeckBiometric,
                    );
                    if (!context.mounted) return;
                    final msgL10n = AppLocalizations.of(context);
                    if (result.authenticated) {
                      await prefs.setBiometricLockEnabled(true);
                      prefs.dismissBiometricPrompt();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(msgL10n.onbBiometricLockEnabled),
                          ),
                        );
                      }
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            localizeBiometricFailure(
                              msgL10n,
                              result,
                              fallback: msgL10n.bioErrUnavailable,
                            ),
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.verified_user_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).onbEnableNow),
                ),
                TextButton(
                  key: const Key('jit_biometric_dismiss_btn'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: prefs.dismissBiometricPrompt,
                  child: Text(AppLocalizations.of(context).onbNotNow),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
