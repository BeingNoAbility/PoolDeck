import 'dart:io';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/apps/app_center_hub.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/widgets/device_ops_sheets.dart';
import 'package:pooldeck/ui/connection/truenas_install_resources.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_about_and_update_tile.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

class MobileAppsPage extends StatelessWidget {
  const MobileAppsPage({
    super.key,
    this.initialTab,
    this.focusApp,
    this.focusNonce,
  });

  final String? initialTab;
  final String? focusApp;
  final Object? focusNonce;

  @override
  Widget build(BuildContext context) {
    return AppCenterHub(
      isCompactMobile: true,
      initialTab: initialTab,
      focusApp: focusApp,
      focusNonce: focusNonce,
    );
  }
}

class MobileDevicePage extends StatelessWidget {
  const MobileDevicePage({super.key});

  Widget _sectionHeader(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final conn = context.watch<ConnectionViewModel>();
    final dash = context.watch<DashboardViewModel>();

    return ListView(
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        ..._buildNasOpsSections(context, l10n, isPro),
        _sectionHeader(
          context,
          AppLocalizations.of(context).cmdNavSettingsTitle,
        ),
        _buildClientPrefsCard(context, l10n, prefs, conn, dash),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: dash.openNativeWebUi,
          icon: const Icon(Icons.open_in_new_rounded),
          label: Text(l10n.dashboardOpenNativeUi),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          key: const Key('mobile_disconnect_btn'),
          onPressed: () => runDisconnectFlow(context, conn, dash),
          icon: const Icon(Icons.logout_rounded),
          label: Text(AppLocalizations.of(context).uiDisconnect),
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              const PoolDeckPrivacyPolicyTile(),
              const Divider(height: 1),
              const PoolDeckAboutAndUpdateTile(),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildNasOpsSections(
    BuildContext context,
    AppLocalizations l10n,
    bool isPro,
  ) =>
      [
        ..._buildAlertsAndSecuritySections(context, l10n),
        ..._buildNetworkAndAutomationSections(context, l10n, isPro),
      ];

  List<Widget> _buildAlertsAndSecuritySections(
    BuildContext context,
    AppLocalizations l10n,
  ) =>
      [
        _sectionHeader(context, l10n.sysNavGroupAlerts),
        Card(
          key: const Key('mobile_everyday_mgmt_card'),
          child: Column(
            children: [
              ListTile(
                key: const Key('mobile_ops_notifications_btn'),
                dense: true,
                leading: const Icon(Icons.notifications_active_outlined),
                title: Text(
                  l10n.mobAlertsUpsItem,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  l10n.mobEmailAlertsUpsAutoShutdown,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/ops/notifications'),
              ),
            ],
          ),
        ),
        _sectionHeader(context, l10n.sysNavGroupSecurity),
        Card(
          child: Column(
            children: [
              ListTile(
                key: const Key('mobile_open_config_vault_btn'),
                dense: true,
                leading: const Icon(Icons.shield_outlined),
                title: Text(
                  l10n.mobSecurityAuditVault,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  l10n.mob21CheckAuditOsConfig,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/config-vault'),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('mobile_ops_security_btn'),
                dense: true,
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(
                  l10n.mob2faTls,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  l10n.mob2faTotpLoginTlsCertificates,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/ops/security'),
              ),
            ],
          ),
        ),
      ];

  List<Widget> _buildNetworkAndAutomationSections(
    BuildContext context,
    AppLocalizations l10n,
    bool isPro,
  ) =>
      [
        _sectionHeader(context, l10n.sysNavGroupNetwork),
        Card(
          key: const Key('mobile_system_ops_launcher_card'),
          child: Column(
            children: [
              ListTile(
                key: const Key('mobile_ops_network_btn'),
                dense: true,
                leading: const Icon(Icons.lan_outlined),
                title: Text(
                  isPro ? l10n.opsTabNetwork : l10n.mobNetworkStaticIp,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  l10n.mobStaticIpDns60sRollback,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/ops/network'),
              ),
              if (isPro) ...[
                const Divider(height: 1),
                ListTile(
                  key: const Key('mobile_ops_services_btn'),
                  dense: true,
                  leading: const Icon(Icons.miscellaneous_services_outlined),
                  title: Text(
                    l10n.opsTabServices,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    l10n.mobStartStopConfigureServices,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/device/ops/services'),
                ),
              ],
            ],
          ),
        ),
        if (isPro) ...[
          _sectionHeader(context, l10n.sysNavGroupAutomation),
          Card(
            child: Column(
              children: [
                ListTile(
                  key: const Key('mobile_ops_automation_btn'),
                  dense: true,
                  leading: const Icon(Icons.schedule_rounded),
                  title: Text(
                    l10n.opsTabAutomation,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    l10n.mobCronJobsScriptsBootEnvs,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/device/ops/automation'),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('mobile_ops_general_btn'),
                  dense: true,
                  leading: const Icon(Icons.tune_rounded),
                  title: Text(
                    l10n.mobGeneralKeysApi,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    l10n.mobTimezoneNtpApiKeysCompat,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/device/ops/general'),
                ),
              ],
            ),
          ),
        ] else
          ProModeSignpostBanner(
            signpostId: 'mobile_ops_pro',
            margin: const EdgeInsets.only(top: 12),
            message: l10n.signpostMobileOpsPro,
          ),
      ];

  Widget _buildClientPrefsCard(
    BuildContext context,
    AppLocalizations l10n,
    AppPreferencesViewModel prefs,
    ConnectionViewModel conn,
    DashboardViewModel dash,
  ) =>
      Card(
        child: Column(
          children: [
            ..._buildSessionAndDisplayPrefTiles(context, l10n, prefs, conn, dash),
            ..._buildSecurityAndUtilityPrefTiles(context, l10n, prefs),
          ],
        ),
      );

  List<Widget> _buildSessionAndDisplayPrefTiles(
    BuildContext context,
    AppLocalizations l10n,
    AppPreferencesViewModel prefs,
    ConnectionViewModel conn,
    DashboardViewModel dash,
  ) =>
      [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppLocalizations.of(context).deskWorkspaceMode,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const WorkspaceModeSwitcher(compact: true),
            ],
          ),
        ),
        const Divider(height: 1),
        if (conn.accessMode != SessionAccessMode.serverReadOnly) ...[
          SwitchListTile(
            key: const Key('mobile_readonly_lock_switch'),
            title: Text(AppLocalizations.of(context).mobReadOnlySafetyLock),
            subtitle: Text(
              conn.isReadOnlySession
                  ? l10n.readOnlyBadgeClient
                  : l10n.loginModeFullAdminTitle,
            ),
            value: conn.isReadOnlySession,
            onChanged: conn.isElevatingPrivilege
                ? null
                : (lock) async {
                    if (lock) {
                      await UnlockFullAdminCoordinator.lockToReadOnly(context);
                      return;
                    }
                    await UnlockFullAdminCoordinator
                        .unlockWithConfirmationAndBiometrics(
                      context,
                      skipConfirmDialog: true,
                    );
                  },
          ),
          const Divider(height: 1),
        ],
        if (prefs.isProMode) ...[
          SwitchListTile(
            key: const Key('mobile_always_preview_rpc_switch'),
            title: Text(AppLocalizations.of(context).mobAlwaysPreviewLowRiskRpc),
            subtitle: Text(
              AppLocalizations.of(context).mobWhenOffReversibleActionsRun,
            ),
            value: prefs.alwaysPreviewLowRiskRpc,
            onChanged: prefs.setAlwaysPreviewLowRiskRpc,
          ),
          const Divider(height: 1),
        ],
        ListTile(
          key: const Key('settings_refresh_preset_tile'),
          title: Text(AppLocalizations.of(context).deskAutoRefreshFrequency),
          subtitle: Text(AppLocalizations.of(context).mobPausesInBackgroundToSave),
          trailing: DropdownButton<DashboardRefreshPreset>(
            key: const Key('settings_refresh_preset_dropdown'),
            value: prefs.refreshPreset,
            underline: const SizedBox.shrink(),
            items: [
              for (final p in DashboardRefreshPreset.values)
                DropdownMenuItem(
                  value: p,
                  child: Text(p.shortBadge(AppLocalizations.of(context))),
                ),
            ],
            onChanged: (p) {
              if (p == null) return;
              prefs.setRefreshPreset(p);
              dash.setRefreshPreset(p);
            },
          ),
        ),
        const Divider(height: 1),
        ..._buildLocaleAndThemeTiles(l10n, prefs),
      ];

  List<Widget> _buildLocaleAndThemeTiles(
    AppLocalizations l10n,
    AppPreferencesViewModel prefs,
  ) =>
      [
        ListTile(
          title: Text(l10n.settingsLanguage),
          trailing: DropdownButton<String>(
            value: prefs.locale?.languageCode ?? 'system',
            underline: const SizedBox.shrink(),
            items: [
              DropdownMenuItem(value: 'system', child: Text(l10n.settingsThemeSystem)),
              const DropdownMenuItem(value: 'en', child: Text('English')),
              DropdownMenuItem(value: 'zh', child: Text(l10n.langOptionChinese)),
            ],
            onChanged: (v) {
              if (v == 'system') {
                prefs.setLocale(null);
              } else if (v != null) {
                prefs.setLocale(Locale(v));
              }
            },
          ),
        ),
        const Divider(height: 1),
        ListTile(
          title: Text(l10n.settingsAppearance),
          trailing: DropdownButton<ThemeMode>(
            value: prefs.themeMode,
            underline: const SizedBox.shrink(),
            items: [
              DropdownMenuItem(value: ThemeMode.system, child: Text(l10n.settingsThemeSystem)),
              DropdownMenuItem(value: ThemeMode.light, child: Text(l10n.settingsThemeLight)),
              DropdownMenuItem(value: ThemeMode.dark, child: Text(l10n.settingsThemeDark)),
            ],
            onChanged: (m) {
              if (m != null) prefs.setThemeMode(m);
            },
          ),
        ),
      ];

  List<Widget> _buildSecurityAndUtilityPrefTiles(
    BuildContext context,
    AppLocalizations l10n,
    AppPreferencesViewModel prefs,
  ) =>
      [
        if (prefs.biometricSupported) ...[
          const Divider(height: 1),
          SwitchListTile(
            title: Text(l10n.settingsBiometricLock),
            value: prefs.biometricLockEnabled,
            onChanged: prefs.setBiometricLockEnabled,
          ),
        ],
        if (Platform.isAndroid) ...[
          const Divider(height: 1),
          SwitchListTile(
            key: const Key('mobile_flag_secure_switch'),
            title: Text(AppLocalizations.of(context).deskScreenCaptureProtection),
            subtitle: Text(
              AppLocalizations.of(context).deskBlockScreenshotsScreenRecordingAnd,
            ),
            value: prefs.screenCaptureProtectionEnabled,
            onChanged: prefs.setScreenCaptureProtectionEnabled,
          ),
        ],
        const Divider(height: 1),
        ListTile(
          key: const Key('open_servers_tofu_manager_btn'),
          leading: const Icon(Icons.verified_user_outlined),
          title: Text(
            prefs.isProMode
                ? (AppLocalizations.of(context).mobSavedServersTrustedCertificatesTofu)
                : (AppLocalizations.of(context).devOpsSavedServersTrustedCertificates),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => openSavedServersAndTofuSheet(context),
        ),
        const Divider(height: 1),
        ListTile(
          key: const Key('settings_reset_card_folds_btn'),
          leading: const Icon(Icons.unfold_less_rounded),
          title: Text(AppLocalizations.of(context).deskResetAllCardFoldStates),
          subtitle: Text(AppLocalizations.of(context).mobRestoreAllPoolShareApp),
          onTap: () {
            prefs.clearCardExpansionStates();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppLocalizations.of(context).mobAllCardFoldStatesHave),
              ),
            );
          },
        ),
        const Divider(height: 1),
        ListTile(
          key: const Key('settings_reopen_welcome_guide_btn'),
          leading: const Icon(Icons.menu_book_outlined),
          title: Text(l10n.settingsInstallResourcesTitle),
          subtitle: Text(l10n.settingsInstallResourcesSubtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => TrueNasInstallResourcesSheet.show(context),
        ),
      ];
}
