import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/data_protection_dtos.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/protection/protection_task_editors.dart';
import 'package:pooldeck/ui/shared_view_models/data_protection_view_model.dart';

/// Collapsible Cloud Sync Credentials & SSH Keychain management card inside
/// [DataProtectionHubView].
class ProtectionCredentialsCard extends StatelessWidget {
  const ProtectionCredentialsCard({
    super.key,
    required this.vm,
    required this.isPro,
    required this.policy,
    this.expanded,
    this.onExpansionChanged,
  });

  final DataProtectionViewModel vm;
  final bool isPro;
  final SessionAccessPolicy policy;
  final bool? expanded;
  final ValueChanged<bool>? onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return PoolDeckCollapsibleCard(
      key: const Key('protection_card_credentials'),
      title: isPro
          ? l10n.protCloudCredentialsSshKeychain
          : l10n.protSavedCloudCredentials,
      summaryText: isPro
          ? l10n.protCloudCredentialsSshKeychainSummary(
              '${vm.cloudCredentials.length}',
              '${vm.keychainCredentials.length}',
            )
          : l10n.protSavedCloudAccountS('${vm.cloudCredentials.length}'),
      leadingIcon: Icons.vpn_key_rounded,
      accentColor: theme.colorScheme.primary,
      expanded: expanded,
      onExpansionChanged: onExpansionChanged,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.protCloudCredentials,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                key: const Key('protection_add_cloud_cred_btn'),
                onPressed: policy.canWrite(const ['cloudsync.credentials.create'])
                    ? () => showPoolDeckActionSheet<bool>(
                          context: context,
                          desktopWidth: 520,
                          builder: (_) => const CloudCredentialEditorSheet(),
                        )
                    : null,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(l10n.protAdd),
              ),
            ],
          ),
          for (final cred in vm.cloudCredentials)
            _buildCloudCredentialTile(context, cred),
          if (isPro) ...[
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.protSshKeychain,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  key: const Key('protection_add_ssh_kc_btn'),
                  onPressed: policy.canWrite(const ['keychaincredential.create'])
                      ? () => showPoolDeckActionSheet<bool>(
                            context: context,
                            desktopWidth: 520,
                            builder: (_) => const SshKeychainEditorSheet(),
                          )
                      : null,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(l10n.protAddSshCredential),
                ),
              ],
            ),
            for (final kc in vm.keychainCredentials)
              _buildSshKeychainTile(context, kc),
          ],
        ],
      ),
    );
  }

  Widget _buildCloudCredentialTile(
    BuildContext context,
    CloudSyncCredentialDto cred,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final canEdit = policy.canWrite(const ['cloudsync.credentials.update']);
    final canDelete = policy.canWrite(const ['cloudsync.credentials.delete']);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.cloud_done_outlined, size: 18),
      title: Text(cred.name),
      subtitle: Text(cred.providerType),
      trailing: (!canEdit && !canDelete)
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canEdit)
                  IconButton(
                    tooltip: l10n.acctEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => showPoolDeckActionSheet<bool>(
                      context: context,
                      desktopWidth: 520,
                      builder: (_) => CloudCredentialEditorSheet(existing: cred),
                    ),
                  ),
                if (canDelete)
                  IconButton(
                    color: colors.critical,
                    tooltip: l10n.acctDeleteAction,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: () =>
                        PoolDeckActionRunner.of(context).runOperationAction(
                      context,
                      operation:
                          vm.repository.deleteCloudCredentialOp(credential: cred),
                      execute: (o) =>
                          vm.executeOperation(o, refreshDashboard: false),
                      successMessage: l10n.protCredentialDeleted,
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildSshKeychainTile(
    BuildContext context,
    KeychainCredentialDto kc,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    final canDelete = policy.canWrite(const ['keychaincredential.delete']);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        kc.isSshConnection ? Icons.link_rounded : Icons.key_rounded,
        size: 18,
      ),
      title: Text(kc.name),
      subtitle: Text(
        kc.isSshConnection
            ? '${kc.username}@${kc.host}:${kc.port}'
            : 'SSH Key Pair',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (kc.publicKey.isNotEmpty)
            IconButton(
              tooltip: l10n.protCopyPublicKey,
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: kc.publicKey));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.protPublicKeyCopied),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          if (canDelete)
            IconButton(
              color: colors.critical,
              tooltip: l10n.acctDeleteAction,
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              onPressed: () =>
                  PoolDeckActionRunner.of(context).runOperationAction(
                context,
                operation:
                    vm.repository.deleteKeychainCredentialOp(credential: kc),
                execute: (o) =>
                    vm.executeOperation(o, refreshDashboard: false),
                successMessage: l10n.protSshCredentialDeleted,
              ),
            ),
        ],
      ),
    );
  }
}
