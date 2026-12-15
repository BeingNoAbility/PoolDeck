import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Declarative descriptor for a single top-level Desktop navigation destination.
class PoolDeckNavItem {
  const PoolDeckNavItem({
    required this.branchIndex,
    required this.routePath,
    required this.icon,
    required this.label,
    required this.key,
  });

  final int branchIndex;
  final String routePath;
  final IconData icon;
  final String label;
  final Key key;
}

/// Single Source of Truth for PoolDeck's Desktop navigation order, OS-aware
/// shortcut labels (`⌘` on macOS, `Ctrl+` on Linux/Windows), and dynamic
/// `Ctrl/⌘ + 1..7` keyboard shortcut mappings.
class PoolDeckNavRegistry {
  const PoolDeckNavRegistry._();

  static bool get isMacOs => defaultTargetPlatform == TargetPlatform.macOS;

  /// Returns `⌘` on macOS and `Ctrl+` on Linux/Windows/other platforms.
  static String get primaryModifierLabel => isMacOs ? '⌘' : 'Ctrl+';

  /// Formats a human-readable shortcut hint such as `⌘K` or `Ctrl+K`.
  static String shortcutHint(String key, {bool shift = false}) {
    if (isMacOs) {
      return shift ? '⇧⌘$key' : '⌘$key';
    }
    return shift ? 'Ctrl+Shift+$key' : 'Ctrl+$key';
  }

  /// Builds the exact visual sequence of Desktop sidebar navigation items.
  ///
  /// Branch indices preserve GoRouter's canonical `0..6` numbering while
  /// visually placing Virtualization (branch 6) right below Apps (branch 3)
  /// whenever Pro Mode or existing VMs/LXCs are present.
  static List<PoolDeckNavItem> buildDesktopNavItems({
    required AppLocalizations l10n,
    required bool isZh,
    required bool showVirtualizationNav,
  }) {
    return <PoolDeckNavItem>[
      PoolDeckNavItem(
        branchIndex: 0,
        routePath: '/overview',
        icon: Icons.dashboard_rounded,
        label: l10n.navOverview,
        key: const Key('desktop_nav_item_0'),
      ),
      PoolDeckNavItem(
        branchIndex: 1,
        routePath: '/storage',
        icon: Icons.storage_rounded,
        label: l10n.uiStorage,
        key: const Key('desktop_nav_item_1'),
      ),
      PoolDeckNavItem(
        branchIndex: 2,
        routePath: '/spaces',
        icon: Icons.folder_shared_rounded,
        label: l10n.uiShares,
        key: const Key('desktop_nav_item_2'),
      ),
      PoolDeckNavItem(
        branchIndex: 3,
        routePath: '/apps',
        icon: Icons.apps_rounded,
        label: l10n.uiApps,
        key: const Key('desktop_nav_item_3'),
      ),
      if (showVirtualizationNav)
        PoolDeckNavItem(
          branchIndex: 6,
          routePath: '/virtualization',
          icon: Icons.developer_board_rounded,
          label: l10n.uiVirtualization,
          key: const Key('desktop_nav_item_virtualization'),
        ),
      PoolDeckNavItem(
        branchIndex: 4,
        routePath: '/system',
        icon: Icons.tune_rounded,
        label: l10n.uiSystem,
        key: const Key('desktop_nav_item_4'),
      ),
      PoolDeckNavItem(
        branchIndex: 5,
        routePath: '/settings',
        icon: Icons.settings_rounded,
        label: l10n.uiPreferences,
        key: const Key('desktop_nav_item_5'),
      ),
    ];
  }

  static const _digitKeys = <LogicalKeyboardKey>[
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
  ];

  /// Builds dynamic Desktop keyboard shortcuts aligned 1:1 with the rendered
  /// visual order of [navItems] (`Ctrl/⌘+1..7`), plus global ProOps commands:
  /// - `Ctrl/⌘ + K`: Command Palette
  /// - `Ctrl/⌘ + R`: Context-Aware Global Refresh
  /// - `Ctrl/⌘ + B`: Toggle Sidebar
  /// - `Ctrl/⌘ + J`: Open Activity Center (Jobs Tab)
  /// - `Ctrl/⌘ + Shift + A`: Open Activity Center (Alerts Tab)
  /// - `Ctrl/⌘ + Shift + L`: Toggle Read-Only Lock
  static Map<ShortcutActivator, VoidCallback> buildDesktopShortcuts({
    required List<PoolDeckNavItem> navItems,
    required ValueChanged<int> onSelectBranch,
    required VoidCallback onOpenCommandPalette,
    required VoidCallback onContextAwareRefresh,
    required VoidCallback onToggleSidebar,
    required VoidCallback onOpenJobs,
    required VoidCallback onOpenAlerts,
    required VoidCallback onToggleReadOnlyLock,
  }) {
    final map = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyK, control: true):
          onOpenCommandPalette,
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
          onOpenCommandPalette,
      const SingleActivator(LogicalKeyboardKey.keyR, control: true):
          onContextAwareRefresh,
      const SingleActivator(LogicalKeyboardKey.keyR, meta: true):
          onContextAwareRefresh,
      const SingleActivator(LogicalKeyboardKey.keyB, control: true):
          onToggleSidebar,
      const SingleActivator(LogicalKeyboardKey.keyB, meta: true):
          onToggleSidebar,
      const SingleActivator(LogicalKeyboardKey.keyJ, control: true):
          onOpenJobs,
      const SingleActivator(LogicalKeyboardKey.keyJ, meta: true):
          onOpenJobs,
      const SingleActivator(
        LogicalKeyboardKey.keyA,
        control: true,
        shift: true,
      ): onOpenAlerts,
      const SingleActivator(
        LogicalKeyboardKey.keyA,
        meta: true,
        shift: true,
      ): onOpenAlerts,
      const SingleActivator(
        LogicalKeyboardKey.keyL,
        control: true,
        shift: true,
      ): onToggleReadOnlyLock,
      const SingleActivator(
        LogicalKeyboardKey.keyL,
        meta: true,
        shift: true,
      ): onToggleReadOnlyLock,
    };

    final count =
        navItems.length < _digitKeys.length ? navItems.length : _digitKeys.length;
    for (var i = 0; i < count; i++) {
      final branch = navItems[i].branchIndex;
      map[SingleActivator(_digitKeys[i], control: true)] =
          () => onSelectBranch(branch);
      map[SingleActivator(_digitKeys[i], meta: true)] =
          () => onSelectBranch(branch);
    }
    return map;
  }
}
