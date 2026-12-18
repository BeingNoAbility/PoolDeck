import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/storage/pool_and_space_wizards.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Shared Desktop & Mobile overview action coordinator for TrueNAS OS updates,
/// storage pool creation, family member creation, and guided shared-space
/// creation with immediate Family Connection Card handoff (AG-16).
class DashboardActionCoordinator {
  const DashboardActionCoordinator._();

  static Future<void> previewAndRunUpdate(
    BuildContext context,
    DashboardViewModel vm, {
    required bool showTechnicalPreview,
  }) async {
    final plan = vm.buildOfficialUpdatePlan();
    if (plan == null) return;
    final ok = await PoolDeckActionRunner.of(context).runJob(
      context,
      plan: plan,
      initiallyExpanded: showTechnicalPreview,
      startJob: () => vm.startOfficialUpdate(reboot: false),
    );
    if (ok && context.mounted) {
      await vm.refresh();
    }
  }

  static void openCreatePoolSheet(BuildContext context) {
    PoolCreationWizardDialog.show(context);
  }

  static void openAddMemberSheet(BuildContext context) {
    AddFamilyMemberDialog.show(context);
  }

  static Future<void> openCreateSpaceSheet(BuildContext context) async {
    final createdName = await CreateSpaceWizardDialog.show(context);
    if (createdName == null || !context.mounted) return;
    final vm = context.read<DashboardViewModel>();
    final card = vm.buildFamilyConnectionCard(shareName: createdName);
    if (card != null && context.mounted) {
      await FamilyConnectionCardDialog.show(context, card: card);
    }
  }
}
