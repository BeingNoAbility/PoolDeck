import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/config_vault_page.dart';
import 'package:pooldeck/ui/core/widgets/workspace_mode_widgets.dart';
import 'package:pooldeck/ui/ops/automation_and_boot_view.dart';
import 'package:pooldeck/ui/ops/network_ops_view.dart';
import 'package:pooldeck/ui/ops/notifications_ops_view.dart';
import 'package:pooldeck/ui/ops/security_2fa_ops_view.dart';
import 'package:pooldeck/ui/ops/services_ops_view.dart';
import 'package:pooldeck/ui/ops/system_general_and_keys_view.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:provider/provider.dart';

/// Canonical sub-sections inside PoolDeck's unified System Hub (`/system`).
enum SystemOpsTab {
  notifications,
  audit,
  security,
  network,
  services,
  automation,
  general;

  /// Strict superset rule: Notifications/UPS, Security Audit, 2FA/TLS, and
  /// Static IP / DNS Network stay anchored in Simple Mode; Pro Mode adds
  /// Services, Automation/Boot, and General/Keys/API Diagnostics in-place
  /// without ever teleporting existing items.
  bool get isProOnly => switch (this) {
        SystemOpsTab.services ||
        SystemOpsTab.automation ||
        SystemOpsTab.general =>
          true,
        SystemOpsTab.notifications ||
        SystemOpsTab.audit ||
        SystemOpsTab.security ||
        SystemOpsTab.network =>
          false,
      };

  static SystemOpsTab parse(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'audit' || 'vault' || 'config-vault' || 'backup' => SystemOpsTab.audit,
      'services' => SystemOpsTab.services,
      'network' || 'interfaces' || 'dns' => SystemOpsTab.network,
      'automation' || 'cron' || 'boot' => SystemOpsTab.automation,
      'security' || '2fa' || 'tls' => SystemOpsTab.security,
      'general' || 'keys' || 'compat' || 'diagnostics' => SystemOpsTab.general,
      _ => SystemOpsTab.notifications,
    };
  }
}

class _SystemNavGroup {
  const _SystemNavGroup({
    required this.id,
    required this.tabs,
  });

  final String id;
  final List<SystemOpsTab> tabs;

  String title(AppLocalizations l10n) => switch (id) {
        'alerts' => l10n.sysNavGroupAlerts,
        'security' => l10n.sysNavGroupSecurity,
        'network' => l10n.sysNavGroupNetwork,
        _ => l10n.sysNavGroupAutomation,
      };
}

/// Unified Desktop System Hub featuring a Linear/Vercel-style 196px vertical
/// secondary navigation sidebar organized into 4 semantic groups:
/// 1. Alerts & UPS (`notifications`) — mode-invariant (zero teleportation)
/// 2. Security & Audit (`audit`, `security`)
/// 3. Network & Services (`network`, `[Pro] services`)
/// 4. System & Automation (`[Pro] automation`, `[Pro] general` + API compat)
///
/// Deep links to any Pro section while in Simple Mode reveal that section in
/// place with [ProRouteAutoRevealBanner] without mutating global WorkspaceMode.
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

  static const _groups = <_SystemNavGroup>[
    _SystemNavGroup(
      id: 'alerts',
      tabs: [SystemOpsTab.notifications],
    ),
    _SystemNavGroup(
      id: 'security',
      tabs: [SystemOpsTab.audit, SystemOpsTab.security],
    ),
    _SystemNavGroup(
      id: 'network',
      tabs: [SystemOpsTab.network, SystemOpsTab.services],
    ),
    _SystemNavGroup(
      id: 'automation',
      tabs: [SystemOpsTab.automation, SystemOpsTab.general],
    ),
  ];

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

  (IconData, String) _navMeta(
    SystemOpsTab tab,
    AppLocalizations l10n,
    bool isZh,
    bool isPro,
  ) {
    return switch (tab) {
      SystemOpsTab.notifications => (
          Icons.notifications_active_outlined,
          AppLocalizations.of(context).mobAlertsUps4d9f,
        ),
      SystemOpsTab.audit => (
          Icons.shield_outlined,
          isPro
              ? (AppLocalizations.of(context).opsAuditVault)
              : (AppLocalizations.of(context).opsAuditBackup),
        ),
      SystemOpsTab.security => (
          Icons.verified_user_outlined,
          AppLocalizations.of(context).mob2faTls,
        ),
      SystemOpsTab.network => (
          Icons.lan_outlined,
          isPro ? l10n.opsTabNetwork : (AppLocalizations.of(context).opsNetworkIp),
        ),
      SystemOpsTab.services => (
          Icons.miscellaneous_services_outlined,
          l10n.opsTabServices,
        ),
      SystemOpsTab.automation => (
          Icons.schedule_rounded,
          l10n.opsTabAutomation,
        ),
      SystemOpsTab.general => (
          Icons.tune_rounded,
          AppLocalizations.of(context).opsGeneralApi,
        ),
    };
  }

  String _proTitleFor(SystemOpsTab tab, AppLocalizations l10n) => switch (tab) {
        SystemOpsTab.services => l10n.sysTabTitleServices,
        SystemOpsTab.automation => l10n.sysTabTitleAutomation,
        SystemOpsTab.general => l10n.sysTabTitleGeneral,
        _ => l10n.sysTabTitleDefault,
      };

  /// Live micro status dot surfaced in the secondary vertical nav so Pro admins
  /// can spot unconfigured alerts, pending network drafts, expiring certs, or
  /// API compat locks at a glance.
  Color? _statusDotColor(
    BuildContext context,
    SystemOpsTab tab,
    SystemOpsViewModel? opsVm,
    NetworkAndAutomationViewModel? netAutoVm,
    ApiCompatibilityViewModel? compatVm,
  ) {
    final colors = context.semanticColors;
    return switch (tab) {
      SystemOpsTab.notifications =>
        (opsVm != null &&
                opsVm.notificationsLoaded &&
                opsVm.alertServices.every((s) => !s.enabled))
            ? colors.attention
            : null,
      SystemOpsTab.network =>
        (netAutoVm != null && netAutoVm.pendingState.hasPendingChanges)
            ? colors.attention
            : null,
      SystemOpsTab.security =>
        (opsVm != null &&
                opsVm.certificates.any(
                  (c) =>
                      c.id == opsVm.activeUiCertificateId &&
                      (c.isExpired || c.isExpiringSoon),
                ))
            ? colors.critical
            : null,
      SystemOpsTab.general =>
        (compatVm != null && compatVm.summary.incompatibleCount > 0)
            ? colors.attention
            : null,
      _ => null,
    };
  }

  Widget _buildActiveBody() {
    return switch (_activeTab) {
      SystemOpsTab.notifications => const NotificationsOpsView(),
      SystemOpsTab.audit => const ConfigVaultPage(),
      SystemOpsTab.services => const ServicesOpsView(),
      SystemOpsTab.network => const NetworkOpsView(),
      SystemOpsTab.automation => const AutomationAndBootView(),
      SystemOpsTab.security => const Security2faOpsView(),
      SystemOpsTab.general => const SystemGeneralAndKeysView(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final prefs = context.watch<AppPreferencesViewModel>();
    final opsVm = Provider.of<SystemOpsViewModel?>(context);
    final netAutoVm = Provider.of<NetworkAndAutomationViewModel?>(context);
    final compatVm = Provider.of<ApiCompatibilityViewModel?>(context);
    final isPro = prefs.isProMode;
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    final visibleTabs = <SystemOpsTab>[
      for (final g in _groups)
        for (final t in g.tabs)
          if (isPro || !t.isProOnly || _activeTab == t) t,
    ];

    final showAutoReveal = !isPro && _activeTab.isProOnly;
    final proTitle = _proTitleFor(_activeTab, l10n);

    return LayoutBuilder(
      builder: (context, constraints) {
        final useVerticalNav = constraints.maxWidth >= 720;

        if (!useVerticalNav) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                key: const Key('system_ops_tab_selector'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(
                  children: [
                    for (final tab in visibleTabs) ...[
                      Builder(
                        builder: (ctx) {
                          final (icon, label) = _navMeta(tab, l10n, isZh, isPro);
                          final selected = _activeTab == tab;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              key: Key('system_nav_${tab.name}'),
                              selected: selected,
                              avatar: Icon(icon, size: 16),
                              label: Text(label),
                              onSelected: (_) =>
                                  setState(() => _activeTab = tab),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              if (showAutoReveal)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: ProRouteAutoRevealBanner(
                    featureTitle: proTitle,
                  ),
                ),
              Divider(height: 1, color: colors.cardBorder),
              Expanded(child: _buildActiveBody()),
            ],
          );
        }

        final navSurface = theme.brightness == Brightness.dark
            ? const Color(0xFF0E1627)
            : const Color(0xFFF8FAFD);
        final activeBg = theme.brightness == Brightness.dark
            ? const Color(0xFF16324F)
            : const Color(0xFFE0F2FE);

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 176px Linear/Vercel-style grouped vertical secondary sidebar
            Container(
              key: const Key('system_ops_tab_selector'),
              width: 176,
              decoration: BoxDecoration(
                color: navSurface,
                border: Border(right: BorderSide(color: colors.cardBorder)),
              ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 20),
                children: [
                  for (final group in _groups) ...[
                    Builder(
                      builder: (ctx) {
                        final groupTabs = group.tabs
                            .where((t) => visibleTabs.contains(t))
                            .toList();
                        if (groupTabs.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 10, 10, 5),
                              child: Text(
                                group.title(l10n),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.45,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                            ),
                            for (final tab in groupTabs) ...[
                              Builder(
                                builder: (ctx) {
                                  final (icon, label) =
                                      _navMeta(tab, l10n, isZh, isPro);
                                  final selected = _activeTab == tab;
                                  final dotColor = _statusDotColor(
                                    ctx,
                                    tab,
                                    opsVm,
                                    netAutoVm,
                                    compatVm,
                                  );
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: Semantics(
                                      button: true,
                                      selected: selected,
                                      label: label,
                                      child: Material(
                                        color: selected
                                            ? activeBg
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(9),
                                        child: InkWell(
                                          key: Key('system_nav_${tab.name}'),
                                          borderRadius:
                                              BorderRadius.circular(9),
                                          onTap: () =>
                                              setState(() => _activeTab = tab),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 9,
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  icon,
                                                  size: 17,
                                                  color: selected
                                                      ? theme
                                                          .colorScheme.primary
                                                      : theme.colorScheme
                                                          .onSurfaceVariant,
                                                ),
                                                const SizedBox(width: 9),
                                                Expanded(
                                                  child: Text(
                                                    label,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme.bodySmall
                                                        ?.copyWith(
                                                      fontSize: 12.5,
                                                      fontWeight: selected
                                                          ? FontWeight.w700
                                                          : FontWeight.w500,
                                                      color: selected
                                                          ? theme.colorScheme
                                                              .primary
                                                          : theme.colorScheme
                                                              .onSurface,
                                                    ),
                                                  ),
                                                ),
                                                if (dotColor != null) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    width: 7,
                                                    height: 7,
                                                    decoration: BoxDecoration(
                                                      color: dotColor,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showAutoReveal)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: ProRouteAutoRevealBanner(
                        featureTitle: proTitle,
                      ),
                    ),
                  Expanded(child: _buildActiveBody()),
                ],
              ),
            ),
          ],
        );
      },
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
    final isPro =
        Provider.of<AppPreferencesViewModel?>(context, listen: false)?.isProMode ??
            false;
    return switch (tab) {
      SystemOpsTab.notifications => isPro
          ? l10n.opsTabNotifications
          : (AppLocalizations.of(context).opsAlertsUps),
      SystemOpsTab.audit => isPro
          ? (AppLocalizations.of(context).opsAuditVault)
          : (AppLocalizations.of(context).opsAuditConfigBackup),
      SystemOpsTab.services => l10n.opsTabServices,
      SystemOpsTab.network => l10n.opsTabNetwork,
      SystemOpsTab.automation => l10n.opsTabAutomation,
      SystemOpsTab.security => isPro
          ? l10n.opsTabSecurity
          : (AppLocalizations.of(context).opsSecurityBasics),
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
