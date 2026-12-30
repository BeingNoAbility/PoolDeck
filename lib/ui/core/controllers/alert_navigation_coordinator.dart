import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/use_cases/alert_destination_resolver.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/ops/system_update_status_sheet.dart';

/// Shared Desktop, Mobile, and Activity Center coordinator for 1-tap alert
/// deep-linking (AG-16).
///
/// Centralizes the monotonic alert navigation nonce, re-entry guard,
/// destination label localization, and explicit [dismissCurrentSheet] control
/// so inline overview alert cards NEVER pop the root route while modal sheets
/// (such as `GlobalActivityCenterSheet`) cleanly dismiss themselves first.
class AlertNavigationCoordinator {
  static int _alertNavNonce = 0;

  bool _handlingNavigation = false;

  /// Resolves the localized target label for [dest].
  static String destinationLabel(
    AppLocalizations l10n,
    AlertDestination dest,
  ) =>
      switch (dest.kind) {
        AlertDestinationKind.systemUpdate => l10n.sysUpdateSheetTitle,
        AlertDestinationKind.storagePools => l10n.storageTabPools,
        AlertDestinationKind.storageDatasets => l10n.deskDatasetsZvols,
        AlertDestinationKind.protectionReplication =>
          l10n.protZfsReplicationTasks,
        AlertDestinationKind.protectionCloudSync => l10n.protCloudSyncTasks,
        AlertDestinationKind.protectionCloudBackup =>
          l10n.protEncryptedCloudBackupRestic,
        AlertDestinationKind.protectionRsync =>
          l10n.protRsyncSynchronizationTasks,
        AlertDestinationKind.protectionSnapshots =>
          l10n.protPeriodicSnapshotTasks,
        AlertDestinationKind.appsInstalled => l10n.uiApps,
        AlertDestinationKind.appsMarketplace => l10n.appHubMarketplace,
        AlertDestinationKind.spacesSmb => l10n.spacesTabSmb,
        AlertDestinationKind.spacesNfs => l10n.spacesTabNfs,
        AlertDestinationKind.spacesAccounts => l10n.spacesTabAccounts,
        AlertDestinationKind.virtualization => l10n.uiVirtualization,
        AlertDestinationKind.systemNotifications => l10n.opsTabNotifications,
        AlertDestinationKind.systemNetwork => l10n.opsTabNetwork,
        AlertDestinationKind.systemSecurity => l10n.opsTabSecurity,
        AlertDestinationKind.systemServices => l10n.opsTabServices,
        AlertDestinationKind.systemAutomation => l10n.opsTabAutomation,
        AlertDestinationKind.systemGeneral => l10n.opsTabGeneral,
        AlertDestinationKind.systemAudit => l10n.opsAuditVault,
      };

  /// Navigates to [dest]. Pass `dismissCurrentSheet: true` ONLY when invoked
  /// from an enclosing modal sheet (e.g. `GlobalActivityCenterSheet`). Leave
  /// `dismissCurrentSheet: false` (default) on inline overview pages so root
  /// routes are never popped.
  void openDestination(
    BuildContext context,
    AlertDestination dest, {
    bool dismissCurrentSheet = false,
  }) {
    if (_handlingNavigation) return;
    _handlingNavigation = true;

    void releaseGuard() {
      _handlingNavigation = false;
    }

    switch (dest) {
      case SheetAlertDestination(kind: AlertDestinationKind.systemUpdate):
        if (dismissCurrentSheet) {
          final rootNav = Navigator.of(context, rootNavigator: true);
          final route = ModalRoute.of(context);
          Navigator.of(context).pop();
          unawaited(
            (route?.completed ?? Future<void>.value()).then((_) async {
              try {
                if (rootNav.mounted) {
                  await SystemUpdateStatusSheet.show(rootNav.context);
                }
              } finally {
                releaseGuard();
              }
            }),
          );
        } else {
          unawaited(
            SystemUpdateStatusSheet.show(context).whenComplete(releaseGuard),
          );
        }
      case SheetAlertDestination():
        if (dismissCurrentSheet) {
          Navigator.of(context).pop();
        }
        releaseGuard();
      case RouteAlertDestination(:final route):
        final router = GoRouter.maybeOf(context);
        if (dismissCurrentSheet) {
          Navigator.of(context).pop();
        }
        router?.go(route, extra: ++_alertNavNonce);
        if (!dismissCurrentSheet) {
          WidgetsBinding.instance.addPostFrameCallback((_) => releaseGuard());
        }
    }
  }
}
