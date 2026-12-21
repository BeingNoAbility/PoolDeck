import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/session_access_policy.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';

/// Top posture summary banner for the 3-2-1 Data Protection Hub.
class ProtectionPostureStrip extends StatelessWidget {
  const ProtectionPostureStrip({
    super.key,
    required this.vm,
    required this.isPro,
    required this.policy,
    required this.showReplication,
    required this.showRsync,
    required this.onOpenWizard,
  });

  final DataProtectionViewModel vm;
  final bool isPro;
  final SessionAccessPolicy policy;
  final bool showReplication;
  final bool showRsync;
  final VoidCallback onOpenWizard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final canOpenWizard = policy.canWrite(const ['pool.snapshottask.create']) ||
        policy.canWrite(const ['cloudsync.create']) ||
        policy.canWrite(const ['cloud_backup.create']) ||
        policy.canWrite(const ['replication.create']);
    return Container(
      key: const Key('protection_321_posture_strip'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_user_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isPro
                            ? l10n.prot321DataProtection
                            : l10n.protBackupCloudSync,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                FilledButton.icon(
                  key: const Key('protection_321_wizard_btn'),
                  onPressed: canOpenWizard ? onOpenWizard : null,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: Text(
                    isPro ? l10n.prot321BackupWizard : l10n.protBackupWizard,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _PosturePill(
                icon: Icons.history_rounded,
                label:
                    l10n.protLocalSnapshots('${vm.activeLocalSnapshotCount}'),
                healthy: vm.activeLocalSnapshotCount > 0,
              ),
              _PosturePill(
                icon: Icons.cloud_upload_rounded,
                label: isPro
                    ? l10n.protCloudSyncRestic('${vm.activeOffsiteCloudCount}')
                    : l10n.protCloudBackup('${vm.activeOffsiteCloudCount}'),
                healthy: vm.activeOffsiteCloudCount > 0,
              ),
              if (showReplication || showRsync)
                _PosturePill(
                  icon: Icons.sync_alt_rounded,
                  label: l10n.protReplicationRsync(
                    '${vm.activeReplicationAndRsyncCount}',
                  ),
                  healthy: vm.activeReplicationAndRsyncCount > 0,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PosturePill extends StatelessWidget {
  const _PosturePill({
    required this.icon,
    required this.label,
    required this.healthy,
  });

  final IconData icon;
  final String label;
  final bool healthy;

  @override
  Widget build(BuildContext context) {
    final colors = context.semanticColors;
    final tint = healthy ? colors.healthy : colors.attention;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tint.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: tint),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: tint,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
