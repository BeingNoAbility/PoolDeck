import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Non-blocking, branching first-launch welcome card embedded on Onboarding
/// only for brand-new users (no saved servers yet & welcome not completed).
///
/// Design invariants:
/// - Zero friction for veterans: top-right 1-tap Skip AND existing connection
///   controls stay directly reachable without modal trapping.
/// - Zero premature security prompts: biometric lock is offered Just-in-Time
///   via [JustInTimeBiometricPromptBanner] after the first saved-credential login.
class FirstLaunchWelcomeCard extends StatelessWidget {
  const FirstLaunchWelcomeCard({
    super.key,
    required this.onHaveTrueNas,
    required this.onTryDemo,
    this.compact = false,
  });

  final VoidCallback onHaveTrueNas;
  final VoidCallback onTryDemo;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<AppPreferencesViewModel>();
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Card(
      key: const Key('first_launch_welcome_card'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
        side: BorderSide(
          color: theme.colorScheme.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.waving_hand_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).onbQuickStartGuide,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('welcome_skip_btn'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: prefs.completeWelcomeGuide,
                  child: Text(AppLocalizations.of(context).onbSkip),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              AppLocalizations.of(context).onbPooldeckIsALocalFirst,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  AppLocalizations.of(context).onbMode,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SegmentedButton<WorkspaceMode>(
                    key: const Key('welcome_workspace_mode_toggle'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: WorkspaceMode.simple,
                        label: Text(
                          AppLocalizations.of(context).onbSimple,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: WorkspaceMode.pro,
                        label: Text(
                          AppLocalizations.of(context).onbProAdmin,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {prefs.workspaceMode},
                    onSelectionChanged: (sel) =>
                        prefs.setWorkspaceMode(sel.first),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('welcome_branch_have_truenas'),
                  onPressed: () {
                    prefs.completeWelcomeGuide();
                    onHaveTrueNas();
                  },
                  icon: const Icon(Icons.dns_rounded, size: 16),
                  label: Text(AppLocalizations.of(context).onbIHaveTruenas),
                ),
                OutlinedButton.icon(
                  key: const Key('welcome_branch_install_guide'),
                  onPressed: () => TrueNasInstallGuideSheet.show(
                    context,
                    onTryDemo: () {
                      prefs.completeWelcomeGuide();
                      onTryDemo();
                    },
                  ),
                  icon: Icon(
                    Icons.menu_book_rounded,
                    size: 16,
                    color: colors.attention,
                  ),
                  label: Text(
                    AppLocalizations.of(context).onbNewToTruenas3Step,
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('welcome_branch_try_demo'),
                  onPressed: () {
                    prefs.completeWelcomeGuide();
                    onTryDemo();
                  },
                  icon: Icon(
                    Icons.science_rounded,
                    size: 16,
                    color: colors.sandbox,
                  ),
                  label: Text(
                    AppLocalizations.of(context).onbTryDemoNas,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Plain-language 3-step TrueNAS SCALE installation guide sheet for newcomers
/// who installed PoolDeck before setting up a TrueNAS appliance.
class TrueNasInstallGuideSheet extends StatelessWidget {
  const TrueNasInstallGuideSheet({
    super.key,
    this.onTryDemo,
  });

  final VoidCallback? onTryDemo;

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onTryDemo,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => TrueNasInstallGuideSheet(onTryDemo: onTryDemo),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    Widget stepCard(int num, String title, String body, IconData icon) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text(
                '$num',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 15, color: theme.colorScheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return PoolDeckSheetScaffold(
      key: const Key('truenas_install_guide_sheet'),
      title: AppLocalizations.of(context).onbInstallTruenasIn3Simple,
      icon: Icons.rocket_launch_rounded,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppLocalizations.of(context).onbPooldeckConnectsToYourOwn,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          stepCard(
            1,
            AppLocalizations.of(context).onbPrepareHardware,
            AppLocalizations.of(context).onbAny64BitPcOr,
            Icons.memory_rounded,
          ),
          stepCard(
            2,
            AppLocalizations.of(context).onbFlashOfficialIsoInstall,
            AppLocalizations.of(context).onbDownloadTruenasCommunityEditionIso,
            Icons.usb_rounded,
          ),
          stepCard(
            3,
            AppLocalizations.of(context).onbFindLanIpConnect,
            AppLocalizations.of(context).onbAfterRebootNoteTheLan,
            Icons.lan_rounded,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).uiClose),
        ),
        if (onTryDemo != null)
          FilledButton.icon(
            key: const Key('install_guide_try_demo_btn'),
            onPressed: () {
              Navigator.of(context).pop();
              onTryDemo?.call();
            },
            icon: const Icon(Icons.science_rounded, size: 16),
            label: Text(
              AppLocalizations.of(context).onbTryBuiltInDemoFirst,
            ),
          ),
      ],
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
                    final authed = await prefs.vaultService.authenticateBiometric(
                      AppLocalizations.of(context).onbAuthenticateToEnablePooldeckBiometric,
                    );
                    if (!context.mounted) return;
                    if (authed) {
                      await prefs.setBiometricLockEnabled(true);
                      prefs.dismissBiometricPrompt();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppLocalizations.of(context).onbBiometricLockEnabled,
                            ),
                          ),
                        );
                      }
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
