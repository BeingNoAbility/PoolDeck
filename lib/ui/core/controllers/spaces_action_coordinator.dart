import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/domain/models/dashboard_snapshot.dart';
import 'package:pooldeck/domain/use_cases/share_space_use_case.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';

/// Shared Desktop & Mobile shared-space actions (Family Connection Card
/// launcher and destructive managed-space deletion with Dry-Run + typed name
/// confirmation) eliminating cross-form-factor drift (AG-16).
class SpacesActionCoordinator {
  const SpacesActionCoordinator._();

  static void openFamilyCard(
    BuildContext context,
    DashboardViewModel vm,
    String shareName, {
    DatasetSpaceSummary? space,
  }) {
    final members = vm.snapshot?.familyMembers ?? const [];
    String? suggestedUser;
    if (space != null) {
      for (final m in members) {
        final lvl = space.familyAccess[m.uid];
        if (lvl != null && lvl != FamilyAccessLevel.hidden) {
          suggestedUser = m.username;
          break;
        }
      }
    }
    suggestedUser ??= members.firstOrNull?.username;
    final card = vm.buildFamilyConnectionCard(
      shareName: shareName,
      suggestedUsername: suggestedUser,
    );
    if (card == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => FamilyConnectionCardDialog(card: card),
    );
  }

  static Future<bool> deleteManagedSpace(
    BuildContext context,
    DashboardViewModel vm,
    DatasetSpaceSummary space, {
    required bool showTechnicalPreview,
  }) {
    final plan = vm.shareSpaceUseCase.buildDeleteManagedSpacePlan(space);
    final confirmTarget = space.smbShare?.name ?? space.dataset.name;
    return PoolDeckActionRunner.of(context).runAction(
      context,
      plan: plan,
      initiallyExpanded: showTechnicalPreview,
      confirmationTextTarget: confirmTarget,
      action: () => vm.deleteManagedSpace(space),
    );
  }
}
