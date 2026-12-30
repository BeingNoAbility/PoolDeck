import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/onboarding_flow_coordinator.dart';
import 'package:pooldeck/ui/core/l10n/wire_status_l10n_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/connection/connection_form_sheet.dart';
import 'package:pooldeck/ui/connection/first_launch_welcome_view.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_about_and_update_tile.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_logo.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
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
  final _flow = OnboardingFlowCoordinator();
  bool _readOnlyMode = false;
  bool _userToggledAccessMode = false;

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
      await _flow.maybeAutoReconnectOnLaunch(
        vm,
        prefs,
        onConnectSaved: (profile) => _connectSaved(vm, profile),
      );
    });
  }

  @override
  void dispose() {
    _formCtrl.dispose();
    super.dispose();
  }

  static String? _shortVersionLabel(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final m =
        RegExp(r'\d+\.\d+(?:\.\d+)?(?:-[A-Za-z0-9.]+)?').firstMatch(trimmed);
    return m?.group(0) ?? trimmed;
  }

  NasServerProfile? _authFailedProfile(ConnectionViewModel vm) {
    final id = vm.authFailedProfileId;
    if (id == null) return null;
    return vm.savedProfiles.where((p) => p.id == id).firstOrNull;
  }

  Future<void> _connectSaved(
    ConnectionViewModel vm,
    NasServerProfile profile,
  ) =>
      _flow.connectSavedProfile(
        context,
        vm,
        profile,
        readOnlyMode: _readOnlyMode || profile.defaultReadOnly,
        onMissingCredential: () async {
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
        },
      );

  Future<void> _connectDemo(ConnectionViewModel vm) => _flow.connectDemo(
        context,
        vm,
        readOnlyMode: _userToggledAccessMode ? _readOnlyMode : false,
      );

  bool _isAwaitingOnboardingInit(
    ConnectionViewModel vm,
    AppPreferencesViewModel prefs,
  ) =>
      (!prefs.isInitialized || !vm.isInitialized) &&
      !prefs.hasCompletedWelcomeGuide &&
      vm.savedProfiles.isEmpty;

  bool _shouldShowWelcomeWizard(
    ConnectionViewModel vm,
    AppPreferencesViewModel prefs,
  ) =>
      prefs.isInitialized &&
      vm.isInitialized &&
      !prefs.hasCompletedWelcomeGuide &&
      vm.savedProfiles.isEmpty;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<ConnectionViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    _flow.schedulePendingTwoFactorIfNeeded(context, vm);

    return Scaffold(
      body: Row(
        children: [
          Expanded(
            flex: 5,
            child: _buildBrandAndSavedColumn(context, l10n, vm, prefs, theme, colors),
          ),
          Expanded(
            flex: 6,
            child: _buildConnectionStudioColumn(context, l10n, vm, prefs, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandAndSavedColumn(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
    AppPreferencesViewModel prefs,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      Container(
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(right: BorderSide(color: colors.cardBorder)),
        ),
        child: ListView(
          children: [
            _buildBrandHeroCard(l10n, theme, colors),
            const SizedBox(height: 22),
            if (!_shouldShowWelcomeWizard(vm, prefs) &&
                !_isAwaitingOnboardingInit(vm, prefs))
              _buildDemoSandboxCard(context, l10n, vm, theme, colors),
            if (vm.savedProfiles.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                l10n.settingsSavedServers,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              for (final profile in vm.savedProfiles)
                _buildSavedProfileCard(context, l10n, vm, profile, colors),
              if (vm.errorMessage != null && _authFailedProfile(vm) != null) ...[
                const SizedBox(height: 6),
                _buildAuthErrorShortcutBanner(
                  context,
                  l10n,
                  vm,
                  _authFailedProfile(vm)!,
                  colors,
                ),
              ],
              const SizedBox(height: 6),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  key: const Key('desktop_auto_reconnect_switch'),
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(
                    AppLocalizations.of(context).deskAutoReconnectLastServerOn,
                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  value: prefs.autoReconnectLastServer,
                  onChanged: prefs.setAutoReconnectLastServer,
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Align(
              alignment: Alignment.centerLeft,
              child: PoolDeckVersionFooterBadge(),
            ),
          ],
        ),
      );

  Widget _buildBrandHeroCard(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
      Container(
        padding: const EdgeInsets.all(24),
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
                        style: theme.textTheme.headlineMedium?.copyWith(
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
      );

  Widget _buildDemoSandboxCard(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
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
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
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
              onPressed: vm.isConnecting ? null : () => _connectDemo(vm),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(l10n.onboardingTryDemoButton),
            ),
          ],
        ),
      );

  Widget _buildAuthErrorShortcutBanner(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
    NasServerProfile failedProfile,
    PoolDeckSemanticColors colors,
  ) =>
      Container(
        key: const Key('onboarding_auth_error_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.criticalContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.critical.withValues(alpha: 0.45)),
        ),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              l10n.localizeConnectionError(vm.errorMessage!),
              style: TextStyle(
                color: colors.critical,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            OutlinedButton.icon(
              key: const Key('onboarding_update_credentials_btn'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: colors.critical,
                side: BorderSide(color: colors.critical.withValues(alpha: 0.5)),
              ),
              onPressed: () => EditServerProfileSheet.show(
                context,
                profile: failedProfile,
              ),
              icon: const Icon(Icons.key_rounded, size: 15),
              label: Text(l10n.bannerUpdateCredentialsAction),
            ),
          ],
        ),
      );

  List<Widget> _buildSavedProfileActionWidgets(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
    NasServerProfile profile,
    PoolDeckSemanticColors colors,
  ) =>
      [
        FilledButton(
          key: Key('desktop_connect_saved_${profile.id}'),
          onPressed: vm.isConnecting ? null : () => _connectSaved(vm, profile),
          child: Text(l10n.onboardingConnectButton),
        ),
        IconButton(
          key: Key('desktop_edit_saved_${profile.id}'),
          tooltip: l10n.uiEditServer,
          icon: const Icon(Icons.edit_outlined, size: 18),
          onPressed: vm.isConnecting
              ? null
              : () => EditServerProfileSheet.show(context, profile: profile),
        ),
        IconButton(
          key: Key('desktop_delete_saved_${profile.id}'),
          color: colors.critical,
          tooltip: l10n.deskDeleteServer,
          icon: const Icon(Icons.delete_outline_rounded, size: 18),
          onPressed: vm.isConnecting
              ? null
              : () async {
                  final ok = await confirmDeleteServerProfileDialog(
                    context,
                    profile,
                  );
                  if (ok && mounted) {
                    await vm.deleteSavedProfile(profile.id);
                  }
                },
        ),
      ];

  Widget _buildSavedProfileCard(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
    NasServerProfile profile,
    PoolDeckSemanticColors colors,
  ) {
    final theme = Theme.of(context);
    final addr = profile.remoteDisplayAddress != null
        ? '${profile.lanDisplayAddress} • ${profile.remoteDisplayAddress}'
        : profile.lanDisplayAddress;
    final badge = credentialBadgeLabel(vm, profile, l10n: l10n);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 3.0);
    final actionWidgets = _buildSavedProfileActionWidgets(
      context,
      l10n,
      vm,
      profile,
      colors,
    );

    final versionTag = _shortVersionLabel(profile.lastKnownServerVersion);
    final infoHeader = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Icon(Icons.storage_rounded),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    profile.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (versionTag != null)
                    Container(
                      key: Key('desktop_saved_version_${profile.id}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.neutralBadgeContainer,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.cardBorder),
                      ),
                      child: Text(
                        versionTag,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.neutralBadge,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '$addr • $badge',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: vm.isConnecting ? null : () => _connectSaved(vm, profile),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stackActions = constraints.maxWidth < 430 * textScale;
              if (stackActions) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    infoHeader,
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: actionWidgets,
                      ),
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: infoHeader),
                  const SizedBox(width: 10),
                  Row(mainAxisSize: MainAxisSize.min, children: actionWidgets),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildConnectionStudioColumn(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
    AppPreferencesViewModel prefs,
    ThemeData theme,
  ) {
    final showWelcomeWizard = _shouldShowWelcomeWizard(vm, prefs);
    final awaitingOnboardingInit = _isAwaitingOnboardingInit(vm, prefs);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildStudioTopBar(context, vm, prefs),
              if (awaitingOnboardingInit)
                const SizedBox.shrink()
              else if (showWelcomeWizard) ...[
                const SizedBox(height: 8),
                FirstLaunchWelcomeWizard(
                  isBusy: vm.isConnecting,
                  onReadyToConnect: ({required bool readOnlyMode}) {
                    setState(() {
                      _readOnlyMode = readOnlyMode;
                      _userToggledAccessMode = true;
                    });
                    if (!vm.isScanning) vm.startLanScan();
                  },
                  onTryDemo: () => _flow.connectDemo(
                    context,
                    vm,
                    readOnlyMode: false,
                  ),
                  onSkipped: () => setState(() {
                    _readOnlyMode = false;
                    _userToggledAccessMode = false;
                  }),
                ),
                if (vm.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.localizeConnectionError(vm.errorMessage!),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.semanticColors.critical,
                      fontSize: 13,
                    ),
                  ),
                ],
              ] else ...[
                _buildLanDiscoveryCard(l10n, vm, theme),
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
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStudioTopBar(
    BuildContext context,
    ConnectionViewModel vm,
    AppPreferencesViewModel prefs,
  ) =>
      Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (prefs.isInitialized &&
                  vm.isInitialized &&
                  vm.savedProfiles.isEmpty &&
                  prefs.hasCompletedWelcomeGuide)
                TextButton.icon(
                  key: const Key('onboarding_reopen_welcome_btn'),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: prefs.resetWelcomeGuide,
                  icon: const Icon(Icons.explore_outlined, size: 16),
                  label: Text(AppLocalizations.of(context).onbReopenQuickStart),
                ),
              SegmentedButton<String>(
                key: const Key('onboarding_lang_switcher'),
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(
                    value: 'zh',
                    label: Text(AppLocalizations.of(context).langOptionChinese),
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
        ),
      );

  Widget _buildLanDiscoveryCard(
    AppLocalizations l10n,
    ConnectionViewModel vm,
    ThemeData theme,
  ) =>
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
                  Icon(Icons.radar_rounded, size: 18, color: theme.colorScheme.primary),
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
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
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
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(
                              '${d.name} (${d.host})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          onPressed: () {
                            final hasCustomPort =
                                d.port > 0 && d.port != 443 && d.port != 80;
                            _formCtrl.prefillHost(
                              hasCustomPort ? '${d.host}:${d.port}' : d.host,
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
      );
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
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
