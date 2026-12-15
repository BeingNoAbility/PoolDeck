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

/// Dedicated Desktop Split-Pane Onboarding Studio (optimized for keyboard & wide monitors).
class DesktopOnboardingPage extends StatefulWidget {
  const DesktopOnboardingPage({super.key});

  @override
  State<DesktopOnboardingPage> createState() => _DesktopOnboardingPageState();
}

class _DesktopOnboardingPageState extends State<DesktopOnboardingPage> {
  final _formCtrl = ConnectionFormController();
  final _manualFormKey = GlobalKey();
  bool _readOnlyMode = false;
  bool _userToggledAccessMode = false;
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
    final hasStored = vm.hasStoredCredential(profile.id);
    if (!hasStored) {
      if (!mounted) return;
      setState(() => _readOnlyMode = profile.defaultReadOnly);
      _formCtrl.prefillProfile(
        profile,
        notice: AppLocalizations.of(context).deskNoCredentialWasSavedFor,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = _manualFormKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: 0.15,
          );
        }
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

  Future<void> _connectDemo(ConnectionViewModel vm) async {
    context.read<AppPreferencesViewModel>().completeWelcomeGuide();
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
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Scaffold(
      body: Row(
        children: [
          // Left Brand & Quick Launch Column
          Expanded(
            flex: 5,
            child: Container(
              padding: const EdgeInsets.all(36),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  right: BorderSide(color: colors.cardBorder),
                ),
              ),
              child: ListView(
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          colors.heroGradientStart,
                          colors.heroGradientEnd,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: colors.heroGradientStart.withValues(alpha: 0.24),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const PoolDeckLogo(size: 54, showShadow: true),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.appTitle,
                                    style: theme.textTheme.headlineMedium
                                        ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      letterSpacing: -0.3,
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
                        const SizedBox(height: 16),
                        Text(
                          l10n.onboardingWelcomeSubtitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: Colors.white.withValues(alpha: 0.94),
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _HeroTrustPill(
                              icon: Icons.verified_user_outlined,
                              label: l10n.onboardingPillZeroMod,
                            ),
                            _HeroTrustPill(
                              icon: Icons.lan_outlined,
                              label: l10n.onboardingPillLocalFirst,
                            ),
                            _HeroTrustPill(
                              icon: Icons.visibility_outlined,
                              label: l10n.onboardingPillReadOnlySafe,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Demo Sandbox Card (hidden on cold-start when FirstLaunchWelcomeCard already surfaces it)
                  if (!(prefs.isInitialized &&
                      !prefs.hasCompletedWelcomeGuide &&
                      vm.savedProfiles.isEmpty)) ...[
                    PoolDeckHoverCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              SquircleIconBadge(
                                icon: Icons.science_rounded,
                                color: colors.sandbox,
                                backgroundColor: colors.sandboxContainer,
                                size: 38,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  AppLocalizations.of(context).deskBuiltInDemoSandbox,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.onboardingDemoSubtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.tonalIcon(
                            key: const Key('desktop_demo_connect_btn'),
                            onPressed:
                                vm.isConnecting ? null : () => _connectDemo(vm),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(l10n.onboardingTryDemoButton),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (vm.savedProfiles.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      l10n.settingsSavedServers,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final profile in vm.savedProfiles)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.storage_rounded),
                          onTap: vm.isConnecting
                              ? null
                              : () => _connectSaved(vm, profile),
                          title: Text(profile.name),
                          subtitle: Text(
                            () {
                              final addr = profile.remoteDisplayAddress != null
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
                                key: Key('desktop_connect_saved_${profile.id}'),
                                onPressed: vm.isConnecting
                                    ? null
                                    : () => _connectSaved(vm, profile),
                                child: Text(l10n.onboardingConnectButton),
                              ),
                              IconButton(
                                key: Key('desktop_edit_saved_${profile.id}'),
                                tooltip: AppLocalizations.of(context).uiEditServer,
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: vm.isConnecting
                                    ? null
                                    : () => EditServerProfileSheet.show(
                                          context,
                                          profile: profile,
                                        ),
                              ),
                              IconButton(
                                key: Key('desktop_delete_saved_${profile.id}'),
                                tooltip: AppLocalizations.of(context).deskDeleteServer,
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: colors.critical,
                                ),
                                onPressed: vm.isConnecting
                                    ? null
                                    : () async {
                                        final ok =
                                            await confirmDeleteServerProfileDialog(
                                          context,
                                          profile,
                                        );
                                        if (ok && mounted) {
                                          await vm
                                              .deleteSavedProfile(profile.id);
                                        }
                                      },
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        key: const Key('desktop_auto_reconnect_switch'),
                        dense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 4),
                        title: Text(
                          AppLocalizations.of(context).deskAutoReconnectLastServerOn,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        value: prefs.autoReconnectLastServer,
                        onChanged: prefs.setAutoReconnectLastServer,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Right Connection Studio Column
          Expanded(
            flex: 6,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 36,
                vertical: 20,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (prefs.hasCompletedWelcomeGuide ||
                                vm.savedProfiles.isNotEmpty)
                              TextButton.icon(
                                key: const Key('onboarding_reopen_welcome_btn'),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => TrueNasInstallGuideSheet.show(
                                  context,
                                  onTryDemo: () => _connectDemo(vm),
                                ),
                                icon: const Icon(
                                  Icons.help_outline_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  AppLocalizations.of(context).deskInstallGuide,
                                ),
                              ),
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
                                    AppLocalizations.of(context)
                                        .langOptionChinese,
                                  ),
                                ),
                                const ButtonSegment(
                                  value: 'en',
                                  label: Text('EN'),
                                ),
                              ],
                              selected: {
                                Localizations.localeOf(context).languageCode ==
                                        'zh'
                                    ? 'zh'
                                    : 'en',
                              },
                              onSelectionChanged: (s) =>
                                  prefs.setLocale(Locale(s.first)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (prefs.isInitialized &&
                        !prefs.hasCompletedWelcomeGuide &&
                        vm.savedProfiles.isEmpty) ...[
                      FirstLaunchWelcomeCard(
                        onHaveTrueNas: () {
                          final ctx = _manualFormKey.currentContext;
                          if (ctx != null) {
                            Scrollable.ensureVisible(
                              ctx,
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                            );
                          }
                        },
                        onTryDemo: () => _connectDemo(vm),
                      ),
                      const SizedBox(height: 18),
                    ],
                    Card(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: vm.discoveredDevices.isEmpty ? 10 : 14,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.radar_rounded,
                                  size: 18,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    vm.discoveredDevices.isEmpty
                                        ? (vm.isScanning
                                            ? l10n.onboardingScanning
                                            : l10n.onboardingDiscoveredServers)
                                        : l10n.onboardingDiscoveredServers,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                  ),
                                  onPressed:
                                      vm.isScanning ? null : vm.startLanScan,
                                  icon: vm.isScanning
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.radar_rounded, size: 16),
                                  label: Text(l10n.onboardingScanLan),
                                ),
                              ],
                            ),
                            if (vm.discoveredDevices.isNotEmpty) ...[
                              const SizedBox(height: 10),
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
                                            maxWidth: 260,
                                          ),
                                          child: Text(
                                            '${d.name} (${d.host})',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        onPressed: () {
                                          final hasCustomPort = d.port > 0 &&
                                              d.port != 443 &&
                                              d.port != 80;
                                          _formCtrl.prefillHost(
                                            hasCustomPort
                                                ? '${d.host}:${d.port}'
                                                : d.host,
                                            useTls: d.recommendedUseTls,
                                          );
                                        },
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      key: _manualFormKey,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.onboardingManualEntry,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 14),
                            ConnectionFormBody(
                              controller: _formCtrl,
                              initialReadOnlyMode: _readOnlyMode,
                              isCompactMobile: false,
                              showInlineLanScan: false,
                              showAccessModeToggle: true,
                              onReadOnlyChanged: (v) => setState(() {
                                _readOnlyMode = v;
                                _userToggledAccessMode = true;
                              }),
                              onConnected: () {
                                prefs.completeWelcomeGuide();
                                context.go('/overview');
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroTrustPill extends StatelessWidget {
  const _HeroTrustPill({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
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
