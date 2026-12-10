import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/ops/automation_and_boot_view.dart';
import 'package:pooldeck/ui/ops/network_ops_view.dart';
import 'package:pooldeck/ui/ops/notifications_ops_view.dart';
import 'package:pooldeck/ui/ops/security_2fa_ops_view.dart';
import 'package:pooldeck/ui/ops/services_ops_view.dart';
import 'package:pooldeck/ui/ops/system_general_and_keys_view.dart';

/// Canonical sub-tabs inside PoolDeck's cross-platform System Ops Hub (`/system`).
enum SystemOpsTab {
  notifications,
  services,
  network,
  automation,
  security,
  general;

  static SystemOpsTab parse(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'services' => SystemOpsTab.services,
      'network' || 'interfaces' || 'dns' => SystemOpsTab.network,
      'automation' || 'cron' || 'boot' => SystemOpsTab.automation,
      'security' || '2fa' => SystemOpsTab.security,
      'general' || 'keys' => SystemOpsTab.general,
      _ => SystemOpsTab.notifications,
    };
  }
}

/// Unified Desktop System Operations Hub hosting 6 focused TrueNAS OS tabs:
/// 1. Notifications & Alerts (`mail.*` + `alertservice.*` + `alertclasses.*`)
/// 2. System Services (`service.*` + UPS / SSH / SMB / NFS / FTP configs)
/// 3. Anti-Lockout Network (`interface.*` + `network.configuration.*` + `staticroute.*`)
/// 4. Automation & Boot Environments (`cronjob.*` + `initshutdownscript.*` + `boot.*`)
/// 5. 2FA & Account Security (`auth.twofactor.*` + `user.renew_2fa_secret`)
/// 6. General Settings, NTP & API Keys (`system.general.*` + `system.ntpserver.*` + `api_key.*`)
class SystemOpsHubPage extends StatefulWidget {
  const SystemOpsHubPage({
    super.key,
    this.initialTab,
  });

  final String? initialTab;

  @override
  State<SystemOpsHubPage> createState() => _SystemOpsHubPageState();
}

class _SystemOpsHubPageState extends State<SystemOpsHubPage> {
  late SystemOpsTab _activeTab;

  @override
  void initState() {
    super.initState();
    _activeTab = SystemOpsTab.parse(widget.initialTab);
  }

  @override
  void didUpdateWidget(covariant SystemOpsHubPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null &&
        widget.initialTab!.isNotEmpty) {
      _activeTab = SystemOpsTab.parse(widget.initialTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<SystemOpsTab>(
              key: const Key('system_ops_tab_selector'),
              segments: [
                ButtonSegment(
                  value: SystemOpsTab.notifications,
                  icon: const Icon(Icons.notifications_active_outlined, size: 17),
                  label: Text(l10n.opsTabNotifications),
                ),
                ButtonSegment(
                  value: SystemOpsTab.services,
                  icon: const Icon(Icons.miscellaneous_services_outlined, size: 17),
                  label: Text(l10n.opsTabServices),
                ),
                ButtonSegment(
                  value: SystemOpsTab.network,
                  icon: const Icon(Icons.lan_outlined, size: 17),
                  label: Text(l10n.opsTabNetwork),
                ),
                ButtonSegment(
                  value: SystemOpsTab.automation,
                  icon: const Icon(Icons.schedule_rounded, size: 17),
                  label: Text(l10n.opsTabAutomation),
                ),
                ButtonSegment(
                  value: SystemOpsTab.security,
                  icon: const Icon(Icons.verified_user_outlined, size: 17),
                  label: Text(l10n.opsTabSecurity),
                ),
                ButtonSegment(
                  value: SystemOpsTab.general,
                  icon: const Icon(Icons.tune_rounded, size: 17),
                  label: Text(l10n.opsTabGeneral),
                ),
              ],
              selected: {_activeTab},
              onSelectionChanged: (s) => setState(() => _activeTab = s.first),
            ),
          ),
        ),
        Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.4)),
        Expanded(
          child: switch (_activeTab) {
            SystemOpsTab.notifications => const NotificationsOpsView(),
            SystemOpsTab.services => const ServicesOpsView(),
            SystemOpsTab.network => const NetworkOpsView(),
            SystemOpsTab.automation => const AutomationAndBootView(),
            SystemOpsTab.security => const Security2faOpsView(),
            SystemOpsTab.general => const SystemGeneralAndKeysView(),
          },
        ),
      ],
    );
  }
}

/// Focused single-tab body used by Mobile's `/device/ops/:tab` routes so phone
/// users get one crisp AppBar + BackButton and 100% shared cross-platform UI.
class MobileSingleSystemOpsBody extends StatelessWidget {
  const MobileSingleSystemOpsBody({
    super.key,
    required this.tab,
  });

  final SystemOpsTab tab;

  static String titleFor(BuildContext context, SystemOpsTab tab) {
    final l10n = AppLocalizations.of(context);
    return switch (tab) {
      SystemOpsTab.notifications => l10n.opsTabNotifications,
      SystemOpsTab.services => l10n.opsTabServices,
      SystemOpsTab.network => l10n.opsTabNetwork,
      SystemOpsTab.automation => l10n.opsTabAutomation,
      SystemOpsTab.security => l10n.opsTabSecurity,
      SystemOpsTab.general => l10n.opsTabGeneral,
    };
  }

  @override
  Widget build(BuildContext context) {
    return switch (tab) {
      SystemOpsTab.notifications => const NotificationsOpsView(),
      SystemOpsTab.services => const ServicesOpsView(),
      SystemOpsTab.network => const NetworkOpsView(),
      SystemOpsTab.automation => const AutomationAndBootView(),
      SystemOpsTab.security => const Security2faOpsView(),
      SystemOpsTab.general => const SystemGeneralAndKeysView(),
    };
  }
}
