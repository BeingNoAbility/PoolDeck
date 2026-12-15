part of 'mobile_secondary_pages.dart';

class MobileAppsPage extends StatelessWidget {
  const MobileAppsPage({super.key, this.initialTab});

  final String? initialTab;

  @override
  Widget build(BuildContext context) {
    return AppCenterHub(
      isCompactMobile: true,
      initialTab: initialTab,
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
        // ── Group 1: Alerts & UPS (Mode-invariant) ──
        _sectionHeader(
          context,
          AppLocalizations.of(context).mobAlertsUps,
        ),
        Card(
          key: const Key('mobile_everyday_mgmt_card'),
          child: Column(
            children: [
              ListTile(
                key: const Key('mobile_ops_notifications_btn'),
                dense: true,
                leading: const Icon(Icons.notifications_active_outlined),
                title: Text(
                  AppLocalizations.of(context).mobAlertsUps4d9f,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  AppLocalizations.of(context).mobEmailAlertsUpsAutoShutdown,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/ops/notifications'),
              ),
            ],
          ),
        ),

        // ── Group 2: Security & Audit ──
        _sectionHeader(
          context,
          AppLocalizations.of(context).mobSecurityAudit,
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                key: const Key('mobile_open_config_vault_btn'),
                dense: true,
                leading: const Icon(Icons.shield_outlined),
                title: Text(
                  AppLocalizations.of(context).mobSecurityAuditVault,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  AppLocalizations.of(context).mob21CheckAuditOsConfig,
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
                  AppLocalizations.of(context).mob2faTls,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  AppLocalizations.of(context).mob2faTotpLoginTlsCertificates,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/device/ops/security'),
              ),
            ],
          ),
        ),

        // ── Group 3: Network & Services (Static IP available in Simple Mode!) ──
        _sectionHeader(
          context,
          AppLocalizations.of(context).mobNetworkServices,
        ),
        Card(
          key: const Key('mobile_system_ops_launcher_card'),
          child: Column(
            children: [
              ListTile(
                key: const Key('mobile_ops_network_btn'),
                dense: true,
                leading: const Icon(Icons.lan_outlined),
                title: Text(
                  isPro
                      ? l10n.opsTabNetwork
                      : (AppLocalizations.of(context).mobNetworkStaticIp),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  AppLocalizations.of(context).mobStaticIpDns60sRollback,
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
                    AppLocalizations.of(context).mobStartStopConfigureServices,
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

        // ── Group 4: System & Automation (Pro Mode) ──
        if (isPro) ...[
          _sectionHeader(
            context,
            AppLocalizations.of(context).mobSystemAutomation,
          ),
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
                    AppLocalizations.of(context).mobCronJobsScriptsBootEnvs,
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
                    AppLocalizations.of(context).mobGeneralKeysApi,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppLocalizations.of(context).mobTimezoneNtpApiKeysCompat,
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
            message: AppLocalizations.of(context).signpostMobileOpsPro,
          ),

        // ── Pure Client App Preferences (decoupled from NAS System) ──
        _sectionHeader(
          context,
          AppLocalizations.of(context).mobClientPreferences,
        ),
        Card(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      AppLocalizations.of(context).deskWorkspaceMode,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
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
                  title: Text(
                    AppLocalizations.of(context).mobReadOnlySafetyLock,
                  ),
                  subtitle: Text(
                    conn.isReadOnlySession
                        ? l10n.readOnlyBadgeClient
                        : l10n.loginModeFullAdminTitle,
                  ),
                  value: conn.isReadOnlySession,
                  onChanged: (lock) async {
                    if (lock) {
                      await conn.setClientReadOnly(true);
                      return;
                    }
                    if (await conn.vaultService.isBiometricLockEnabled()) {
                      if (!context.mounted) return;
                      final ok = await conn.vaultService.authenticateBiometric(
                        AppLocalizations.of(context).mobAuthenticateToUnlockFullManagement,
                      );
                      if (!ok) return;
                    }
                    await conn.setClientReadOnly(false);
                  },
                ),
                const Divider(height: 1),
              ],
              if (prefs.isProMode) ...[
                SwitchListTile(
                  key: const Key('mobile_always_preview_rpc_switch'),
                  title: Text(
                    AppLocalizations.of(context).mobAlwaysPreviewLowRiskRpc,
                  ),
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
                title: Text(
                  AppLocalizations.of(context).deskAutoRefreshFrequency,
                ),
                subtitle: Text(
                  AppLocalizations.of(context).mobPausesInBackgroundToSave,
                ),
                trailing: DropdownButton<DashboardRefreshPreset>(
                  key: const Key('settings_refresh_preset_dropdown'),
                  value: prefs.refreshPreset,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final p in DashboardRefreshPreset.values)
                      DropdownMenuItem(
                        value: p,
                        child: Text(
                          p.shortBadge(AppLocalizations.of(context)),
                        ),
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
              ListTile(
                title: Text(l10n.settingsLanguage),
                trailing: DropdownButton<String>(
                  value: prefs.locale?.languageCode ?? 'system',
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(
                      value: 'system',
                      child: Text(l10n.settingsThemeSystem),
                    ),
                    const DropdownMenuItem(value: 'en', child: Text('English')),
                    DropdownMenuItem(
                      value: 'zh',
                      child: Text(
                        AppLocalizations.of(context).langOptionChinese,
                      ),
                    ),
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
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text(l10n.settingsThemeSystem),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text(l10n.settingsThemeLight),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text(l10n.settingsThemeDark),
                    ),
                  ],
                  onChanged: (m) {
                    if (m != null) prefs.setThemeMode(m);
                  },
                ),
              ),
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
                  title: Text(
                    AppLocalizations.of(context).deskScreenCaptureProtection,
                  ),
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
                title: Text(
                  AppLocalizations.of(context).deskResetAllCardFoldStates,
                ),
                subtitle: Text(
                  AppLocalizations.of(context).mobRestoreAllPoolShareApp,
                ),
                onTap: () {
                  prefs.clearCardExpansionStates();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        AppLocalizations.of(context).mobAllCardFoldStatesHave,
                      ),
                    ),
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('settings_reopen_welcome_guide_btn'),
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(
                  AppLocalizations.of(context).deskReopenQuickStartGuide,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => TrueNasInstallGuideSheet.show(context),
              ),
            ],
          ),
        ),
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
          child: ListTile(
            leading: const PoolDeckLogo(size: 32),
            title: Text(l10n.settingsAbout),
            subtitle: Text(l10n.settingsAboutBody),
          ),
        ),
      ],
    );
  }
}
