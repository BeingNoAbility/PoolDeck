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
  final _flow = OnboardingFlowCoordinator();
  bool? _preferredReadOnlyMode;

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

  Future<void> _connectSaved(
    ConnectionViewModel vm,
    NasServerProfile profile,
  ) =>
      _flow.connectSavedProfile(
        context,
        vm,
        profile,
        readOnlyMode: profile.defaultReadOnly,
        onMissingCredential: () async {
          await ConnectionFormSheet.show(
            context,
            initialProfile: profile,
            initialReadOnlyMode: profile.defaultReadOnly,
            autoFocusPassword: true,
            reconnectNotice:
                AppLocalizations.of(context).mobNoCredentialWasSavedFor,
          );
        },
      );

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

  Future<void> _connectDemo(ConnectionViewModel vm) =>
      _flow.connectDemo(context, vm, readOnlyMode: false);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vm = context.watch<ConnectionViewModel>();
    final prefs = context.watch<AppPreferencesViewModel>();
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    _flow.schedulePendingTwoFactorIfNeeded(context, vm);
    final hasSaved = vm.savedProfiles.isNotEmpty;
    final awaitingOnboardingInit =
        (!prefs.isInitialized || !vm.isInitialized) &&
        !prefs.hasCompletedWelcomeGuide &&
        !hasSaved;
    final showWelcomeWizard = !hasSaved &&
        prefs.isInitialized &&
        vm.isInitialized &&
        !prefs.hasCompletedWelcomeGuide;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            18,
            showWelcomeWizard ? 10 : 12,
            18,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopHeaderRow(context, l10n, vm, prefs, theme, colors, hasSaved),
              const SizedBox(height: 4),
              Text(
                l10n.appTagline,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: showWelcomeWizard ? 10 : 16),
              if (hasSaved) ...[
                _buildSavedServersCard(context, l10n, vm, prefs, theme, colors),
                const SizedBox(height: 16),
              ] else if (!awaitingOnboardingInit) ...[
                _buildFirstLaunchHeroBanner(
                  l10n,
                  theme,
                  colors,
                  compact: showWelcomeWizard,
                ),
                SizedBox(height: showWelcomeWizard ? 10 : 18),
              ],
              if (awaitingOnboardingInit)
                const SizedBox.shrink()
              else if (showWelcomeWizard)
                FirstLaunchWelcomeWizard(
                  compact: true,
                  isBusy: vm.isConnecting,
                  onReadyToConnect: ({required bool readOnlyMode}) {
                    setState(() => _preferredReadOnlyMode = readOnlyMode);
                    if (!vm.isScanning) vm.startLanScan();
                    ConnectionFormSheet.show(
                      context,
                      initialReadOnlyMode: readOnlyMode,
                      autoExpandLanScan: true,
                    );
                  },
                  onTryDemo: () => _connectDemo(vm),
                  onSkipped: () => setState(() => _preferredReadOnlyMode = null),
                )
              else
                _buildPrimaryCtas(context, vm, colors, hasSaved),
              if (prefs.isInitialized &&
                  vm.isInitialized &&
                  !hasSaved &&
                  prefs.hasCompletedWelcomeGuide) ...[
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    key: const Key('mobile_reopen_welcome_btn'),
                    onPressed: prefs.resetWelcomeGuide,
                    icon: const Icon(Icons.explore_outlined, size: 15),
                    label: Text(l10n.onbReopenQuickStart),
                  ),
                ),
              ],
              if (vm.errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.localizeConnectionError(vm.errorMessage!),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.critical, fontSize: 13),
                ),
                if (_authFailedProfile(vm) != null) ...[
                  const SizedBox(height: 8),
                  Center(
                    child: OutlinedButton.icon(
                      key: const Key('onboarding_update_credentials_btn'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: colors.critical,
                        side: BorderSide(
                          color: colors.critical.withValues(alpha: 0.5),
                        ),
                      ),
                      onPressed: () => EditServerProfileSheet.show(
                        context,
                        profile: _authFailedProfile(vm)!,
                      ),
                      icon: const Icon(Icons.key_rounded, size: 15),
                      label: Text(l10n.bannerUpdateCredentialsAction),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 14),
              const Center(child: PoolDeckVersionFooterBadge()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeaderRow(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
    AppPreferencesViewModel prefs,
    ThemeData theme,
    PoolDeckSemanticColors colors,
    bool hasSaved,
  ) =>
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
                  color: vm.isConnecting ? null : colors.sandbox,
                ),
                label: Text(
                  AppLocalizations.of(context).mobDemo,
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: vm.isConnecting ? null : () => _connectDemo(vm),
              ),
            ),
            const SizedBox(width: 6),
          ],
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
              Localizations.localeOf(context).languageCode == 'zh' ? 'zh' : 'en',
            },
            onSelectionChanged: (s) => prefs.setLocale(Locale(s.first)),
          ),
        ],
      );

  Widget _buildSavedServersCard(
    BuildContext context,
    AppLocalizations l10n,
    ConnectionViewModel vm,
    AppPreferencesViewModel prefs,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) =>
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
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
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
                _buildMobileSavedProfileRow(context, vm, profile, theme, colors),
              const Divider(height: 10),
              SwitchListTile(
                key: const Key('mobile_auto_reconnect_switch'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  AppLocalizations.of(context).deskAutoReconnectLastServerOn,
                  style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                value: prefs.autoReconnectLastServer,
                onChanged: prefs.setAutoReconnectLastServer,
              ),
            ],
          ),
        ),
      );

  Widget _buildMobileSavedProfileRow(
    BuildContext context,
    ConnectionViewModel vm,
    NasServerProfile profile,
    ThemeData theme,
    PoolDeckSemanticColors colors,
  ) {
    final addr = profile.remoteDisplayAddress != null
        ? '${profile.lanDisplayAddress} • ${profile.remoteDisplayAddress}'
        : profile.lanDisplayAddress;
    final badge = credentialBadgeLabel(
      vm,
      profile,
      l10n: AppLocalizations.of(context),
    );
    final versionTag = _shortVersionLabel(profile.lastKnownServerVersion);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SquircleIconBadge(
        icon: Icons.storage_rounded,
        color: theme.colorScheme.primary,
        size: 38,
      ),
      onTap: vm.isConnecting ? null : () => _connectSaved(vm, profile),
      title: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            profile.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (versionTag != null)
            Container(
              key: Key('mobile_saved_version_${profile.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
      subtitle: Text(
        '$addr • $badge',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
            key: Key('mobile_connect_saved_${profile.id}'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: vm.isConnecting ? null : () => _connectSaved(vm, profile),
            child: Text(AppLocalizations.of(context).connConnect),
          ),
          PopupMenuButton<String>(
            key: Key('mobile_saved_more_${profile.id}'),
            enabled: !vm.isConnecting,
            tooltip: AppLocalizations.of(context).mobManageServer,
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (action) async {
              if (action == 'edit') {
                await EditServerProfileSheet.show(context, profile: profile);
              } else if (action == 'delete') {
                final ok = await confirmDeleteServerProfileDialog(context, profile);
                if (ok && mounted) await vm.deleteSavedProfile(profile.id);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                key: Key('mobile_edit_saved_${profile.id}'),
                value: 'edit',
                child: Row(
                  children: [
                    const Icon(Icons.edit_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(AppLocalizations.of(context).uiEditServer),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                key: Key('mobile_delete_saved_${profile.id}'),
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline_rounded, size: 18, color: colors.critical),
                    const SizedBox(width: 10),
                    Text(
                      AppLocalizations.of(context).mobDeleteServer,
                      style: TextStyle(color: colors.critical),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFirstLaunchHeroBanner(
    AppLocalizations l10n,
    ThemeData theme,
    PoolDeckSemanticColors colors, {
    bool compact = false,
  }) =>
      Container(
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
            : const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.heroGradientStart, colors.heroGradientEnd],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(compact ? 16 : 22),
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
              style: (compact
                      ? theme.textTheme.titleMedium
                      : theme.textTheme.titleLarge)
                  ?.copyWith(
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            if (!compact) ...[
              const SizedBox(height: 6),
              Text(
                l10n.onboardingWelcomeSubtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.92),
                  height: 1.45,
                ),
              ),
            ],
            SizedBox(height: compact ? 8 : 12),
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
      );

  Widget _buildPrimaryCtas(
    BuildContext context,
    ConnectionViewModel vm,
    PoolDeckSemanticColors colors,
    bool hasSaved,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            key: const Key('mobile_new_connection_btn'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: vm.isConnecting
                ? null
                : () => ConnectionFormSheet.show(
                      context,
                      initialReadOnlyMode: _preferredReadOnlyMode,
                    ),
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
              style: OutlinedButton.styleFrom(iconColor: colors.sandbox),
              onPressed: vm.isConnecting ? null : () => _connectDemo(vm),
              icon: const Icon(Icons.science_rounded, size: 18),
              label: Text(AppLocalizations.of(context).mobNoNasYetTryBuilt),
            ),
          ],
        ],
      );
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
