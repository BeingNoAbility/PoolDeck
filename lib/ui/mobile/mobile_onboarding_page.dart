import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/connection_form_sheet.dart';
import 'package:pooldeck/ui/core/widgets/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Compact Server-First Mobile Onboarding screen:
/// - Fits cleanly within a single phone viewport (no 1400px scroll wall!)
/// - Prioritizes the user's saved NAS servers with explicit credential badges
/// - Uses a modal [ConnectionFormSheet] for "+ Add TrueNAS Server" and
///   session-only password reconnects
/// - Dynamically scales the Demo Sandbox trigger (compact top chip when real
///   servers exist; subtle onboarding link when the list is empty).
class MobileOnboardingPage extends StatefulWidget {
  const MobileOnboardingPage({super.key});

  @override
  State<MobileOnboardingPage> createState() => _MobileOnboardingPageState();
}

class _MobileOnboardingPageState extends State<MobileOnboardingPage> {
  bool _showingTofuDialog = false;
  bool _autoReconnectTriggered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final vm = context.read<ConnectionViewModel>();
      final prefs = context.read<AppPreferencesViewModel>();
      await vm.initialize();
      if (!mounted) return;
      // Returning users with saved servers automatically bypass & mark complete.
      if (vm.savedProfiles.isNotEmpty && !prefs.hasCompletedWelcomeGuide) {
        prefs.completeWelcomeGuide();
      }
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
        // Auto-connect on cold launch ONLY when a persisted credential
        // (API key or OS hardware-keychain password) exists for that profile.
        if (vm.hasStoredCredential(sorted.first.id)) {
          await _connectSaved(vm, sorted.first);
        }
      }
    });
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

  Future<void> _connectSaved(
    ConnectionViewModel vm,
    NasServerProfile profile,
  ) async {
    final hasKey = vm.hasSavedApiKey(profile.id);
    final hasPwd = vm.hasSavedPassword(profile.id);
    if (!hasKey && !hasPwd) {
      if (!mounted) return;
      await ConnectionFormSheet.show(
        context,
        initialProfile: profile,
        initialReadOnlyMode: profile.defaultReadOnly,
        autoFocusPassword: true,
        reconnectNotice: AppLocalizations.of(context).mobNoCredentialWasSavedFor,
      );
      return;
    }

    final ok = await vm.connectServer(
      profile: profile,
      readOnlyMode: profile.defaultReadOnly,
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

  Future<void> _connectDemo(ConnectionViewModel vm) async {
    context.read<AppPreferencesViewModel>().completeWelcomeGuide();
    final ok = await vm.connectDemoSandbox(readOnlyMode: false);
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
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final hasSaved = vm.savedProfiles.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compact Top Bar: Brand + Dynamic Demo Pill + Language Switcher
              // Tagline sits on its own full-width line below so English copy never truncates.
              Row(
                children: [
                  const PoolDeckLogo(size: 34, showShadow: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.appTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  if (hasSaved) ...[
                    Tooltip(
                      message: l10n.onboardingTryDemoButton,
                      child: ActionChip(
                        key: const Key('mobile_demo_connect_btn'),
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(
                          Icons.science_rounded,
                          size: 15,
                          color: colors.sandbox,
                        ),
                        label: Text(
                          AppLocalizations.of(context).mobDemo,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed:
                            vm.isConnecting ? null : () => _connectDemo(vm),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  SegmentedButton<String>(
                    key: const Key('onboarding_lang_switcher'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: 'zh',
                        label: Text(
                          AppLocalizations.of(context).langOptionChinese,
                        ),
                      ),
                      const ButtonSegment(value: 'en', label: Text('EN')),
                    ],
                    selected: {
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? 'zh'
                          : 'en',
                    },
                    onSelectionChanged: (s) => prefs.setLocale(Locale(s.first)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l10n.appTagline,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),

              if (hasSaved) ...[
                // Saved NAS Servers prioritized cleanly on screen 1
                Card(
                  key: const Key('mobile_saved_servers_card'),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.settingsSavedServers,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              '${vm.savedProfiles.length}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        for (final profile in vm.savedProfiles)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: SquircleIconBadge(
                              icon: Icons.storage_rounded,
                              color: theme.colorScheme.primary,
                              size: 38,
                            ),
                            onTap: vm.isConnecting
                                ? null
                                : () => _connectSaved(vm, profile),
                            title: Text(
                              profile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              () {
                                final addr =
                                    profile.remoteDisplayAddress != null
                                        ? '${profile.lanDisplayAddress} • ${profile.remoteDisplayAddress}'
                                        : profile.lanDisplayAddress;
                                final badge = credentialBadgeLabel(
                                  vm,
                                  profile,
                                  l10n: AppLocalizations.of(context),
                                );
                                return '$addr • $badge';
                              }(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FilledButton.tonal(
                                  key: Key('mobile_connect_saved_${profile.id}'),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: vm.isConnecting
                                      ? null
                                      : () => _connectSaved(vm, profile),
                                  child: Text(AppLocalizations.of(context).connConnect),
                                ),
                                PopupMenuButton<String>(
                                  key: Key('mobile_saved_more_${profile.id}'),
                                  enabled: !vm.isConnecting,
                                  tooltip: AppLocalizations.of(context).mobManageServer,
                                  icon: const Icon(Icons.more_vert_rounded),
                                  onSelected: (action) async {
                                    if (action == 'edit') {
                                      await EditServerProfileSheet.show(
                                        context,
                                        profile: profile,
                                      );
                                    } else if (action == 'delete') {
                                      final ok =
                                          await confirmDeleteServerProfileDialog(
                                        context,
                                        profile,
                                      );
                                      if (ok && mounted) {
                                        await vm.deleteSavedProfile(profile.id);
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem<String>(
                                      key: Key('mobile_edit_saved_${profile.id}'),
                                      value: 'edit',
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            AppLocalizations.of(context).uiEditServer,
                                          ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem<String>(
                                      key: Key(
                                        'mobile_delete_saved_${profile.id}',
                                      ),
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.delete_outline_rounded,
                                            size: 18,
                                            color: colors.critical,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            AppLocalizations.of(context).mobDeleteServer,
                                            style: TextStyle(
                                              color: colors.critical,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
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
                            AppLocalizations.of(context).deskAutoReconnectLastServerOn,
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
                const SizedBox(height: 16),
              ] else ...[
                // Compact first-launch Hero Banner (only when server list is empty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        colors.heroGradientStart,
                        colors.heroGradientEnd,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: colors.heroGradientStart.withValues(alpha: 0.22),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.onboardingWelcomeTitle,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.onboardingWelcomeSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.92),
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 12),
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
                const SizedBox(height: 18),
              ],

              // Cold-start shows a single cohesive 3-branch Welcome Card (no duplicate buttons)
              if (!hasSaved &&
                  prefs.isInitialized &&
                  !prefs.hasCompletedWelcomeGuide) ...[
                FirstLaunchWelcomeCard(
                  compact: true,
                  onHaveTrueNas: () => ConnectionFormSheet.show(context),
                  onTryDemo: () => _connectDemo(vm),
                ),
              ] else ...[
                // Primary CTA: "+ Add TrueNAS Server" opens clean modal sheet
                FilledButton.icon(
                  key: const Key('mobile_new_connection_btn'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: vm.isConnecting
                      ? null
                      : () => ConnectionFormSheet.show(context),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: Text(
                    AppLocalizations.of(context).connAddTruenasServer,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (!hasSaved) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const Key('mobile_demo_connect_btn'),
                    onPressed: vm.isConnecting ? null : () => _connectDemo(vm),
                    icon: Icon(
                      Icons.science_rounded,
                      size: 18,
                      color: colors.sandbox,
                    ),
                    label: Text(
                      AppLocalizations.of(context).mobNoNasYetTryBuilt,
                    ),
                  ),
                ],
              ],
              if (hasSaved || prefs.hasCompletedWelcomeGuide) ...[
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    key: const Key('mobile_reopen_install_guide_btn'),
                    onPressed: () => TrueNasInstallGuideSheet.show(
                      context,
                      onTryDemo: () => _connectDemo(vm),
                    ),
                    icon: const Icon(Icons.menu_book_outlined, size: 15),
                    label: Text(
                      AppLocalizations.of(context).mob3StepTruenasInstallGuide,
                    ),
                  ),
                ),
              ],

              if (vm.errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  vm.errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ],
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
