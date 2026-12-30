import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Shared Desktop & Mobile onboarding flow controller uniting TOFU certificate
/// challenges, 2FA/OTP dialogs, saved-server connections, and Demo Sandbox
/// activation into one canonical path (AG-16).
class OnboardingFlowCoordinator {
  bool _showingTofuDialog = false;
  bool _connectingDemo = false;
  bool _scheduledPendingTwoFactor = false;

  /// Catches any pending 2FA challenge upon arriving at or rebuilding
  /// `/onboarding` (e.g. server switch cleared ghost session, or wrong-OTP
  /// retry after the shell banner unmounted) without stacking duplicates.
  void schedulePendingTwoFactorIfNeeded(
    BuildContext context,
    ConnectionViewModel vm,
  ) {
    if (!vm.pendingTwoFactorChallenge ||
        vm.isConnecting ||
        TwoFactorOtpDialog.isDialogOpen ||
        _scheduledPendingTwoFactor) {
      return;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _scheduledPendingTwoFactor = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _scheduledPendingTwoFactor = false;
      if (!context.mounted ||
          !vm.pendingTwoFactorChallenge ||
          vm.isConnecting ||
          TwoFactorOtpDialog.isDialogOpen ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      await handlePendingTwoFactor(context, vm);
    });
  }

  Future<void> handlePendingTwoFactor(
    BuildContext context,
    ConnectionViewModel vm,
  ) async {
    if (!vm.pendingTwoFactorChallenge ||
        TwoFactorOtpDialog.isDialogOpen ||
        !context.mounted) {
      return;
    }
    final ok = await TwoFactorOtpDialog.resolvePendingChallenge(context, vm);
    if (ok && context.mounted) {
      await context.read<DashboardViewModel>().refresh();
      if (context.mounted) context.go('/overview');
    } else if (context.mounted && vm.pendingTwoFactorChallenge) {
      await handlePendingTwoFactor(context, vm);
    }
  }

  Future<void> handlePendingChallenge(
    BuildContext context,
    ConnectionViewModel vm,
  ) async {
    final challenge = vm.pendingCertChallenge;
    if (challenge == null || _showingTofuDialog || !context.mounted) return;
    _showingTofuDialog = true;
    final ok = await TofuTrustDialog.resolvePendingChallenge(context, vm);
    _showingTofuDialog = false;
    if (!context.mounted) return;
    if (ok) {
      await context.read<DashboardViewModel>().refresh();
      if (context.mounted) context.go('/overview');
    } else if (vm.pendingTwoFactorChallenge) {
      await handlePendingTwoFactor(context, vm);
    } else if (vm.pendingCertChallenge != null) {
      await handlePendingChallenge(context, vm);
    }
  }

  Future<void> connectSavedProfile(
    BuildContext context,
    ConnectionViewModel vm,
    NasServerProfile profile, {
    required bool readOnlyMode,
    required Future<void> Function() onMissingCredential,
  }) async {
    if (!vm.hasStoredCredential(profile.id)) {
      if (!context.mounted) return;
      await onMissingCredential();
      return;
    }

    final ok = await vm.connectServer(
      profile: profile,
      readOnlyMode: readOnlyMode,
    );
    if (!context.mounted) return;
    if (ok) {
      await context.read<DashboardViewModel>().refresh();
      if (context.mounted) context.go('/overview');
    } else if (vm.pendingCertChallenge != null) {
      await handlePendingChallenge(context, vm);
    } else if (vm.pendingTwoFactorChallenge) {
      await handlePendingTwoFactor(context, vm);
    }
  }

  /// Runs cold-launch auto-reconnect at most once per app lifecycle so manually
  /// disconnecting and returning to `/onboarding` never reconnects in a loop.
  Future<void> maybeAutoReconnectOnLaunch(
    ConnectionViewModel vm,
    AppPreferencesViewModel prefs, {
    required Future<void> Function(NasServerProfile profile) onConnectSaved,
  }) async {
    if (!prefs.autoReconnectLastServer ||
        vm.hasActiveSession ||
        vm.isConnecting ||
        vm.pendingTwoFactorChallenge ||
        vm.savedProfiles.isEmpty ||
        !vm.tryConsumeLaunchAutoReconnect()) {
      return;
    }
    final sorted = [...vm.savedProfiles]..sort((a, b) {
        final at = a.lastConnectedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bt = b.lastConnectedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bt.compareTo(at);
      });
    if (vm.hasStoredCredential(sorted.first.id)) {
      await onConnectSaved(sorted.first);
    }
  }

  Future<void> connectDemo(
    BuildContext context,
    ConnectionViewModel vm, {
    bool readOnlyMode = false,
  }) async {
    if (_connectingDemo || vm.isConnecting) return;
    _connectingDemo = true;
    final prefs = context.read<AppPreferencesViewModel>();
    final displayName = AppLocalizations.of(context).demoServerDefaultName;
    try {
      final ok = await vm.connectDemoSandbox(
        readOnlyMode: readOnlyMode,
        displayName: displayName,
      );
      if (ok) {
        // Persist welcome completion only after Demo succeeds (even if
        // GoRouter's refreshListenable already redirected /onboarding away).
        prefs.completeWelcomeGuide();
        if (context.mounted) {
          await context.read<DashboardViewModel>().refresh();
          if (context.mounted) context.go('/overview');
        }
      }
    } finally {
      _connectingDemo = false;
    }
  }
}
