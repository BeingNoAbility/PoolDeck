part of 'desktop_shell.dart';

extension _DesktopShellHelpers on _DesktopShellState {
  /// Context-Aware Global Refresh (`[↻]` and `Ctrl/⌘ + R`):
  /// Always refreshes the core [DashboardViewModel] snapshot AND refreshes the
  /// active workspace branch's domain ViewModel so pages never need duplicate
  /// local refresh buttons.
  void _triggerContextAwareRefresh() {
    final dash = context.read<DashboardViewModel>();
    if (!dash.isLoading) {
      unawaited(dash.refresh(forceRefresh: true));
    }
    final branch = widget.navigationShell.currentIndex;
    switch (branch) {
      case 0: // Overview
      case 1: // Storage
        final scrutiny =
            Provider.of<ScrutinyViewModel?>(context, listen: false);
        if (scrutiny != null && scrutiny.isConfigured) {
          unawaited(scrutiny.refreshSummary(invalidateDetails: true));
        }
        if (branch == 1) {
          final dp =
              Provider.of<DataProtectionViewModel?>(context, listen: false);
          if (dp != null && dp.loaded) {
            unawaited(dp.loadAll(force: true));
          }
        }
      case 2: // Spaces
        final sp =
            Provider.of<SharingAndPoolViewModel?>(context, listen: false);
        if (sp != null) {
          unawaited(sp.loadSmbStatus(force: true));
          unawaited(sp.loadNfsAndBlock(force: true));
          unawaited(sp.loadAccounts(force: true));
        }
      case 4: // System
        final ops = Provider.of<SystemOpsViewModel?>(context, listen: false);
        final net =
            Provider.of<NetworkAndAutomationViewModel?>(context, listen: false);
        if (ops != null) {
          if (ops.notificationsLoaded) {
            unawaited(ops.loadNotifications(force: true));
          }
          if (ops.servicesLoaded) unawaited(ops.loadServices(force: true));
          if (ops.securityLoaded) unawaited(ops.loadSecurity(force: true));
          if (ops.generalLoaded) unawaited(ops.loadGeneralAndKeys(force: true));
        }
        if (net != null) {
          if (net.networkLoaded) unawaited(net.loadNetwork(force: true));
          if (net.automationLoaded) unawaited(net.loadAutomation(force: true));
        }
      case 6: // Virtualization
        final virt =
            Provider.of<VirtualizationViewModel?>(context, listen: false);
        if (virt != null) {
          unawaited(virt.loadAll(force: true));
        }
      default:
        break;
    }
  }

  void _toggleSidebar(AppPreferencesViewModel prefs, bool currentlyCollapsed) {
    final next = !currentlyCollapsed;
    _rebuild(() => _manualCollapsed = next);
    prefs.setDesktopSidebarCollapsed(next);
  }

  void _toggleReadOnlyShortcut() {
    final conn = context.read<ConnectionViewModel>();
    if (!conn.isConnected) return;
    final l10n = AppLocalizations.of(context);
    if (!conn.isReadOnlySession) {
      unawaited(
        conn.setClientReadOnly(true).then((_) {
          if (!mounted) return;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(l10n.shortcutReadOnlyLockedNotice),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }),
      );
      return;
    }
    if (conn.accessMode == SessionAccessMode.clientReadOnly) {
      unawaited(
        UnlockFullAdminCoordinator.unlockWithConfirmationAndBiometrics(
          context,
        ),
      );
      return;
    }
    if (conn.accessMode == SessionAccessMode.serverReadOnly) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(l10n.shortcutServerReadOnlyCannotUnlock),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openCommandPalette() {
    PoolDeckCommandPalette.show(
      context,
      onTriggerAction: (actionId) {
        if (!mounted) return;
        if (actionId == 'open_care_pack') {
          RecommendedCarePackSheet.show(context);
        }
      },
    );
  }

}

class _BrandLogoMark extends StatelessWidget {
  const _BrandLogoMark({
    required this.colors,
    required this.size,
  });

  final PoolDeckSemanticColors colors;
  final double size;

  @override
  Widget build(BuildContext context) {
    return PoolDeckLogo(size: size, showShadow: true);
  }
}
