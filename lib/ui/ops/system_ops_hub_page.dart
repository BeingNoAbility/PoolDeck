import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/widgets/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/automation_and_boot_view.dart';
import 'package:pooldeck/ui/ops/network_ops_view.dart';
import 'package:pooldeck/ui/ops/notifications_ops_view.dart';
import 'package:pooldeck/ui/ops/security_2fa_ops_view.dart';
import 'package:pooldeck/ui/ops/services_ops_view.dart';
import 'package:pooldeck/ui/ops/system_general_and_keys_view.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:provider/provider.dart';

/// Canonical sub-tabs inside PoolDeck's unified System Management Hub (`/system`).
enum SystemOpsTab {
  notifications,
  audit,
  services,
  network,
  automation,
  security,
  general;

  bool get isProOnly => switch (this) {
        SystemOpsTab.services ||
        SystemOpsTab.network ||
        SystemOpsTab.automation ||
        SystemOpsTab.general =>
          true,
        SystemOpsTab.notifications ||
        SystemOpsTab.audit ||
        SystemOpsTab.security =>
          false,
      };

  static SystemOpsTab parse(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'audit' || 'vault' || 'config-vault' || 'backup' => SystemOpsTab.audit,
      'services' => SystemOpsTab.services,
      'network' || 'interfaces' || 'dns' => SystemOpsTab.network,
      'automation' || 'cron' || 'boot' => SystemOpsTab.automation,
      'security' || '2fa' => SystemOpsTab.security,
      'general' || 'keys' => SystemOpsTab.general,
      _ => SystemOpsTab.notifications,
    };
  }
}

/// Unified Desktop System Management Hub hosting dual-tier TrueNAS operations:
/// - **Simple Mode (default, 3 clean tabs)**:
///   1. Notifications & UPS (`notifications`)
///   2. Security Audit & Config Backup (`audit`)
///   3. Security & Basics (`security` — 2FA, TLS status, timezone/HTTPS & power)
/// - **Pro Mode (all 7 tabs)**:
///   Notifications, Audit & Config Vault, Services, Anti-Lockout Network,
///   Automation & Boot Environments, Security/2FA/TLS, General/NTP/API Keys.
///
/// Deep links to any Pro tab while in Simple Mode seamlessly reveal that tab
/// with a non-blocking [ProRouteAutoRevealBanner] instead of dead-ending.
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

  ButtonSegment<SystemOpsTab> _segmentFor(
    SystemOpsTab tab,
    AppLocalizations l10n,
    bool isZh,
    bool isPro,
  ) {
    return switch (tab) {
      SystemOpsTab.notifications => ButtonSegment(
          value: SystemOpsTab.notifications,
          icon: const Icon(Icons.notifications_active_outlined, size: 17),
          label: Text(
            isPro
                ? l10n.opsTabNotifications
                : (isZh ? '通知与保护' : 'Alerts & UPS'),
          ),
        ),
      SystemOpsTab.audit => ButtonSegment(
          value: SystemOpsTab.audit,
          icon: const Icon(Icons.shield_outlined, size: 17),
          label: Text(
            isPro
                ? (isZh ? '体检与配置库' : 'Audit & Vault')
                : (isZh ? '体检与备份' : 'Audit & Backup'),
          ),
        ),
      SystemOpsTab.services => ButtonSegment(
          value: SystemOpsTab.services,
          icon: const Icon(Icons.miscellaneous_services_outlined, size: 17),
          label: Text(l10n.opsTabServices),
        ),
      SystemOpsTab.network => ButtonSegment(
          value: SystemOpsTab.network,
          icon: const Icon(Icons.lan_outlined, size: 17),
          label: Text(l10n.opsTabNetwork),
        ),
      SystemOpsTab.automation => ButtonSegment(
          value: SystemOpsTab.automation,
          icon: const Icon(Icons.schedule_rounded, size: 17),
          label: Text(l10n.opsTabAutomation),
        ),
      SystemOpsTab.security => ButtonSegment(
          value: SystemOpsTab.security,
          icon: const Icon(Icons.verified_user_outlined, size: 17),
          label: Text(
            isPro
                ? l10n.opsTabSecurity
                : (isZh ? '安全与基础' : 'Security & Basics'),
          ),
        ),
      SystemOpsTab.general => ButtonSegment(
          value: SystemOpsTab.general,
          icon: const Icon(Icons.tune_rounded, size: 17),
          label: Text(l10n.opsTabGeneral),
        ),
    };
  }

  ({String zh, String en}) _proTitleFor(SystemOpsTab tab) => switch (tab) {
        SystemOpsTab.services => (zh: '系统服务', en: 'System Services'),
        SystemOpsTab.network => (zh: '防失联网络管理', en: 'Anti-Lockout Network'),
        SystemOpsTab.automation => (
            zh: '自动化与系统启动环境',
            en: 'Automation & Boot Environments',
          ),
        SystemOpsTab.general => (zh: '系统常规、NTP 与 API 密钥', en: 'General, NTP & API Keys'),
        _ => (zh: '系统管理', en: 'System Management'),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final prefs = context.watch<AppPreferencesViewModel>();
    final isPro = prefs.isProMode;
    final theme = Theme.of(context);

    final visibleTabs = isPro
        ? const <SystemOpsTab>[
            SystemOpsTab.notifications,
            SystemOpsTab.audit,
            SystemOpsTab.services,
            SystemOpsTab.network,
            SystemOpsTab.automation,
            SystemOpsTab.security,
            SystemOpsTab.general,
          ]
        : <SystemOpsTab>[
            SystemOpsTab.notifications,
            SystemOpsTab.audit,
            SystemOpsTab.security,
            // Preserve seamless deep-link access when a Pro tab is explicitly targeted
            if (_activeTab.isProOnly) _activeTab,
          ];

    final showAutoReveal = !isPro && _activeTab.isProOnly;
    final proTitle = _proTitleFor(_activeTab);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<SystemOpsTab>(
              key: const Key('system_ops_tab_selector'),
              segments: [
                for (final t in visibleTabs) _segmentFor(t, l10n, isZh, isPro),
              ],
              selected: {_activeTab},
              onSelectionChanged: (s) => setState(() => _activeTab = s.first),
            ),
          ),
        ),
        if (showAutoReveal)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: ProRouteAutoRevealBanner(
              featureTitleZh: proTitle.zh,
              featureTitleEn: proTitle.en,
            ),
          ),
        Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.4)),
        Expanded(
          child: switch (_activeTab) {
            SystemOpsTab.notifications => const NotificationsOpsView(),
            SystemOpsTab.audit => const ConfigVaultPage(),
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
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context, listen: false)?.isProMode ??
            false;
    return switch (tab) {
      SystemOpsTab.notifications => isPro
          ? l10n.opsTabNotifications
          : (isZh ? '通知与 UPS 保护' : 'Alerts & UPS'),
      SystemOpsTab.audit => isPro
          ? (isZh ? '体检与配置库' : 'Audit & Vault')
          : (isZh ? '系统体检与配置备份' : 'Audit & Config Backup'),
      SystemOpsTab.services => l10n.opsTabServices,
      SystemOpsTab.network => l10n.opsTabNetwork,
      SystemOpsTab.automation => l10n.opsTabAutomation,
      SystemOpsTab.security => isPro
          ? l10n.opsTabSecurity
          : (isZh ? '安全与基础设置' : 'Security & Basics'),
      SystemOpsTab.general => l10n.opsTabGeneral,
    };
  }

  @override
  Widget build(BuildContext context) {
    return switch (tab) {
      SystemOpsTab.notifications => const NotificationsOpsView(),
      SystemOpsTab.audit => const ConfigVaultPage(),
      SystemOpsTab.services => const ServicesOpsView(),
      SystemOpsTab.network => const NetworkOpsView(),
      SystemOpsTab.automation => const AutomationAndBootView(),
      SystemOpsTab.security => const Security2faOpsView(),
      SystemOpsTab.general => const SystemGeneralAndKeysView(),
    };
  }
}
