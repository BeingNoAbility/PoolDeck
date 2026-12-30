import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/domain/models/api_compatibility_models.dart';
import 'package:pooldeck/domain/models/biometric_auth_result.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/shared_view_models/api_compatibility_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Specific reason why a write action or form is locked in the active session.
enum AccessLockReason {
  /// Client-enforced Read-Only Inspection Mode (unlockable via top bar).
  clientReadOnly,

  /// TrueNAS server-enforced Read-Only account (e.g. `READONLY_ADMIN`).
  serverReadOnly,

  /// Delegated TrueNAS account whose RBAC roles omit required write RPCs.
  serverRbacDenied,

  /// Runtime `core.get_methods` diff detected breaking API incompatibility.
  apiIncompatible,
}

/// Immutable permission verdict produced by [SessionAccessPolicy].
class AccessDecision {
  const AccessDecision.allowed()
      : lockReason = null,
        blockedMethods = const [];

  const AccessDecision.locked(
    AccessLockReason this.lockReason, {
    this.blockedMethods = const [],
  });

  final AccessLockReason? lockReason;
  final List<String> blockedMethods;

  bool get isAllowed => lockReason == null;
  bool get isLocked => lockReason != null;
  bool get canUnlock => lockReason == AccessLockReason.clientReadOnly;

  IconData get icon => switch (lockReason) {
        AccessLockReason.clientReadOnly => Icons.visibility_rounded,
        AccessLockReason.serverReadOnly => Icons.lock_outline_rounded,
        AccessLockReason.serverRbacDenied =>
          Icons.admin_panel_settings_outlined,
        AccessLockReason.apiIncompatible => Icons.gpp_maybe_rounded,
        null => Icons.check_circle_outline_rounded,
      };

  String localizedBannerMessage(AppLocalizations l10n) => switch (lockReason) {
        AccessLockReason.clientReadOnly => l10n.accessLockBannerClientReadOnly,
        AccessLockReason.serverReadOnly => l10n.accessLockBannerServerReadOnly,
        AccessLockReason.serverRbacDenied =>
          l10n.accessLockBannerServerRbacDenied,
        AccessLockReason.apiIncompatible =>
          l10n.accessLockBannerApiIncompatible,
        null => '',
      };

  String localizedShortBadge(AppLocalizations l10n) => switch (lockReason) {
        AccessLockReason.clientReadOnly => l10n.accessLockBadgeClientReadOnly,
        AccessLockReason.serverReadOnly => l10n.accessLockBadgeServerReadOnly,
        AccessLockReason.serverRbacDenied =>
          l10n.accessLockBadgeServerRbacDenied,
        AccessLockReason.apiIncompatible =>
          l10n.accessLockBadgeApiIncompatible,
        null => '',
      };
}

/// Single permission decision engine across PoolDeck's UI layer.
///
/// Combines session access mode (`clientReadOnly` / `serverReadOnly` /
/// `fullAdmin`), server-downgrade privilege status, and live TrueNAS
/// `core.get_methods` RBAC + schema compatibility results into one deterministic
/// [AccessDecision].
class SessionAccessPolicy {
  const SessionAccessPolicy({
    required this.accessMode,
    required this.callerIsFullAdmin,
    this.isServerDowngradedReadOnly = false,
    this.compatSummary,
  });

  static final RegExp _trueNasMethodRegex =
      RegExp(r'^[a-z][a-z0-9_]*\.[a-z0-9_.]+$');

  final SessionAccessMode accessMode;
  final bool callerIsFullAdmin;
  final bool isServerDowngradedReadOnly;
  final ApiCompatibilitySummary? compatSummary;

  bool get isReadOnlySession => accessMode.isReadOnly;
  bool get canUnlockFullAdmin => accessMode.canUnlockToAdmin;

  /// Resolves [SessionAccessPolicy] from [Provider], tolerating isolated widget
  /// tests where [ConnectionViewModel], [DashboardViewModel], or
  /// [ApiCompatibilityViewModel] may be omitted.
  factory SessionAccessPolicy.of(
    BuildContext context, {
    bool listen = true,
  }) {
    final conn = Provider.of<ConnectionViewModel?>(context, listen: listen);
    final dash = Provider.of<DashboardViewModel?>(context, listen: listen);
    final compat =
        Provider.of<ApiCompatibilityViewModel?>(context, listen: listen);

    final accessMode = (conn != null && conn.hasActiveSession)
        ? conn.accessMode
        : (dash?.accessMode ?? conn?.accessMode ?? SessionAccessMode.fullAdmin);
    final sessionUser =
        conn?.repository.currentUser ?? dash?.sessionRepository.currentUser;
    final serverDowngraded = (conn?.isServerDowngradedReadOnly ?? false) ||
        (dash?.sessionRepository.isServerDowngradedReadOnly ?? false);
    final callerIsFullAdmin = !serverDowngraded &&
        (sessionUser?.isFullAdmin ??
            (accessMode == SessionAccessMode.fullAdmin));
    final summary =
        (compat != null && compat.isInspected) ? compat.summary : null;

    return SessionAccessPolicy(
      accessMode: accessMode,
      callerIsFullAdmin: callerIsFullAdmin,
      isServerDowngradedReadOnly: serverDowngraded,
      compatSummary: summary,
    );
  }

  static bool isTrueNasRpcMethod(String method) {
    final trimmed = method.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('syncthing.')) return false;
    return _trueNasMethodRegex.hasMatch(trimmed);
  }

  /// Evaluates whether the current session may execute a write operation
  /// requiring [requiredMethods].
  AccessDecision evaluateWrite({
    Iterable<String> requiredMethods = const [],
  }) {
    if (accessMode == SessionAccessMode.serverReadOnly) {
      return const AccessDecision.locked(AccessLockReason.serverReadOnly);
    }
    if (accessMode == SessionAccessMode.clientReadOnly) {
      return const AccessDecision.locked(AccessLockReason.clientReadOnly);
    }

    final trueNasMethods = requiredMethods
        .map((m) => m.trim())
        .where(isTrueNasRpcMethod)
        .toList(growable: false);
    final summary = compatSummary;
    if (summary != null && summary.isInspected && trueNasMethods.isNotEmpty) {
      final incompatible = trueNasMethods
          .where(summary.isMethodLocked)
          .toList(growable: false);
      if (incompatible.isNotEmpty) {
        return AccessDecision.locked(
          AccessLockReason.apiIncompatible,
          blockedMethods: incompatible,
        );
      }
      if (!callerIsFullAdmin) {
        final rbacDenied = trueNasMethods.where((m) {
          if (summary.isMethodRbacRestricted(m)) return true;
          if (summary.exposedMethods.isNotEmpty &&
              !summary.exposedMethods.contains(m)) {
            return true;
          }
          return false;
        }).toList(growable: false);
        if (rbacDenied.isNotEmpty) {
          return AccessDecision.locked(
            AccessLockReason.serverRbacDenied,
            blockedMethods: rbacDenied,
          );
        }
      }
    }

    return const AccessDecision.allowed();
  }

  bool canWrite([Iterable<String> requiredMethods = const []]) =>
      evaluateWrite(requiredMethods: requiredMethods).isAllowed;
}

/// Canonical unlock coordinator enforcing confirmation & Biometric Lock before
/// elevating a `clientReadOnly` session back to Full Management.
class UnlockFullAdminCoordinator {
  const UnlockFullAdminCoordinator._();

  static void _showFloatingNotice(BuildContext context, String message) {
    if (!context.mounted || message.isEmpty) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null || !messenger.mounted) return;
    final width = MediaQuery.maybeSizeOf(context)?.width;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          width: (width != null && width >= 720.0) ? 520.0 : null,
          duration: const Duration(seconds: 4),
          persist: false,
          showCloseIcon: true,
        ),
      );
  }

  /// Displays a floating 4s notice explaining that the current TrueNAS session
  /// is server-enforced Read-Only and cannot be unlocked locally.
  static void showServerReadOnlyNotice(BuildContext context) {
    if (!context.mounted) return;
    _showFloatingNotice(
      context,
      AppLocalizations.of(context).shortcutServerReadOnlyCannotUnlock,
    );
  }

  /// Canonical entry point for locking an active session into Read-Only Safe
  /// Mode with unified floating 4s Toast feedback across all UI triggers.
  static Future<bool> lockToReadOnly(BuildContext context) async {
    final conn = Provider.of<ConnectionViewModel?>(context, listen: false);
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    final hasActiveConn = conn != null && conn.hasActiveSession;
    final bool locked;
    if (hasActiveConn) {
      if (conn.isReadOnlySession) return true;
      locked = await conn.setClientReadOnly(true);
    } else if (dash != null) {
      dash.sessionRepository.setClientReadOnly(true);
      dash.notifySessionChanged();
      locked = true;
    } else {
      return false;
    }
    if (locked && context.mounted) {
      _showFloatingNotice(
        context,
        AppLocalizations.of(context).shortcutReadOnlyLockedNotice,
      );
    }
    return locked;
  }

  static Future<bool> unlockWithConfirmationAndBiometrics(
    BuildContext context, {
    bool skipConfirmDialog = false,
  }) async {
    final conn = Provider.of<ConnectionViewModel?>(context, listen: false);
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    final hasActiveConn = conn != null && conn.hasActiveSession;
    if (hasActiveConn && conn.isElevatingPrivilege) return false;
    final canUnlock = hasActiveConn
        ? conn.canUnlockFullAdmin
        : (dash?.canUnlockFullAdmin ?? conn?.canUnlockFullAdmin ?? false);
    if (!canUnlock) return false;

    if (!skipConfirmDialog) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) {
          final dialogL10n = AppLocalizations.of(dialogCtx);
          return AlertDialog(
            title: Text(dialogL10n.readOnlyUnlockDialogTitle),
            content: Text(dialogL10n.readOnlyUnlockDialogBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: Text(dialogL10n.tofuCancel),
              ),
              FilledButton(
                key: const Key('confirm_unlock_admin_btn'),
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                child: Text(dialogL10n.readOnlyUnlockAction),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !context.mounted) return false;
    }

    final vault = conn?.vaultService ?? dash?.sessionRepository.vaultService;
    if (vault != null && await vault.isBiometricLockEnabled()) {
      if (!context.mounted) return false;
      final l10n = AppLocalizations.of(context);
      final result = await vault.authenticateBiometricDetailed(
        l10n.vaultAuthenticateToUnlockFullManagement,
      );
      if (!result.authenticated) {
        if (context.mounted) {
          final msgL10n = AppLocalizations.of(context);
          _showFloatingNotice(
            context,
            localizeBiometricFailure(
              msgL10n,
              result,
              fallback: msgL10n.vaultBiometricAuthenticationFailedStayingIn,
            ),
          );
        }
        return false;
      }
    }

    if (hasActiveConn) {
      final unlocked = await conn.setClientReadOnly(false);
      if (!unlocked) {
        if (conn.pendingTwoFactorChallenge ||
            conn.pendingCertChallenge != null) {
          return false;
        }
        if (context.mounted) {
          final l10n = AppLocalizations.of(context);
          final msg = conn.errorMessage == null
              ? l10n.vaultServerEnforcedReadOnlySession
              : l10n.formatUserError(conn.errorMessage!);
          _showFloatingNotice(context, msg);
        }
        return false;
      }
      if (context.mounted) {
        _showFloatingNotice(
          context,
          AppLocalizations.of(context).readOnlyUnlockedNotice,
        );
      }
      return true;
    }

    if (dash != null) {
      dash.sessionRepository.setClientReadOnly(false);
      dash.notifySessionChanged();
      if (context.mounted) {
        _showFloatingNotice(
          context,
          AppLocalizations.of(context).readOnlyUnlockedNotice,
        );
      }
      return true;
    }
    return false;
  }
}

/// Maps a failed [BiometricAuthResult] to a clear, localized message using
/// the categorized [BiometricAuthFailureReason] reported by local_auth.
String localizeBiometricFailure(
  AppLocalizations l10n,
  BiometricAuthResult result, {
  required String fallback,
}) =>
    switch (result.failureReason) {
      BiometricAuthFailureReason.canceled => l10n.bioErrCanceled,
      BiometricAuthFailureReason.notEnrolled => l10n.bioErrNotEnrolled,
      BiometricAuthFailureReason.lockedOut => l10n.bioErrLockedOut,
      BiometricAuthFailureReason.unavailable => l10n.bioErrUnavailable,
      BiometricAuthFailureReason.failed || null => fallback,
    };
