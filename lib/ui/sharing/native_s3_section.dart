import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_dialog_primitives.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

part 'native_s3_editor_sheets.dart';

/// Capability-gated TrueNAS 27.0+ Native S3 Object Storage section
/// (`sharing.s3.*`, `s3.accesskey.*`, `s3.config`) mounted inside
/// [NfsAndBlockSharesView].
///
/// Renders [SizedBox.shrink] on TrueNAS 25.10 (zero lock clutter).
class NativeS3Section extends StatelessWidget {
  const NativeS3Section({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<SharingAndPoolViewModel?>(context);
    if (vm == null || !vm.supportsNativeS3) {
      return SessionScopedLoader<SharingAndPoolViewModel>(
        isEnabled: false,
        shouldLoad: (v) => !v.s3Loaded && !v.loadingS3,
        onLoad: (_, v) => unawaited(v.loadS3()),
        child: const SizedBox.shrink(),
      );
    }

    final policy = SessionAccessPolicy.of(context);
    return SessionScopedLoader<SharingAndPoolViewModel>(
      isEnabled: true,
      shouldLoad: (v) => !v.s3Loaded && !v.loadingS3,
      onLoad: (_, v) => unawaited(v.loadS3()),
      child: Column(
        key: const Key('native_s3_section'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          _buildBucketsCard(context, vm, policy),
          const SizedBox(height: 12),
          _buildAccessKeysCard(context, vm, policy),
        ],
      ),
    );
  }

  AccessDecision? _partialS3LockBanner(SessionAccessPolicy policy) {
    final decision = policy.evaluateWrite(
      requiredMethods: const [
        'sharing.s3.create',
        'sharing.s3.update',
        'sharing.s3.delete',
        's3.update',
        's3.accesskey.create',
        's3.accesskey.delete',
      ],
    );
    final isRbacOrDrift = decision.lockReason == AccessLockReason.serverRbacDenied ||
        decision.lockReason == AccessLockReason.apiIncompatible;
    final nfsAllowed = policy.canWrite(
      const ['sharing.nfs.create', 'sharing.nfs.update', 'sharing.nfs.delete'],
    );
    return (decision.isLocked && isRbacOrDrift && nfsAllowed) ? decision : null;
  }

  Widget _buildBucketsCard(
    BuildContext context,
    SharingAndPoolViewModel vm,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canCreateBucket = policy.canWrite(const ['sharing.s3.create']);
    final canUpdateS3Cfg = policy.canWrite(const ['s3.update']);
    final partialS3Lock = _partialS3LockBanner(policy);
    final cfg = vm.s3Config;
    final buckets = vm.s3Buckets;
    final listenerSummary = (cfg != null && cfg.listeners.isNotEmpty)
        ? cfg.listeners
            .map((l) => '${l.address}:${l.port}${l.tls ? " (TLS)" : ""}')
            .join(', ')
        : '0.0.0.0:9000';

    return PoolDeckCollapsibleCard(
      key: const Key('s3_buckets_card'),
      headerKey: const Key('s3_buckets_card_header'),
      leadingIcon: Icons.cloud_queue_rounded,
      accentColor: colors.neutralBadge,
      title: l10n.shrNativeS3ObjectBuckets,
      summaryText: !vm.s3Loaded && vm.loadingS3
          ? l10n.shrLoadingS3BucketsKeys
          : (cfg?.region.isNotEmpty == true
              ? l10n.s3SummaryWithRegion(
                  '${buckets.length}',
                  listenerSummary,
                  cfg!.region,
                )
              : l10n.s3SummaryBasic('${buckets.length}', listenerSummary)),
      trailingBadge: SoftBadgePill(
        label: '${buckets.length}',
        color: buckets.isNotEmpty ? colors.healthy : colors.neutralBadge,
      ),
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (partialS3Lock != null)
            OpsReadOnlyNoticeBanner(decision: partialS3Lock),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.shrEachBucketMapsDirectlyTo,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.actRefresh,
                onPressed: vm.loadingS3 ? null : () => vm.loadS3(force: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
          if (vm.s3Error != null) ...[
            const SizedBox(height: 6),
            Text(
              vm.s3Error!,
              style: TextStyle(color: colors.critical, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          if (buckets.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                l10n.shrNoNativeS3BucketsConfigured,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final bucket in buckets)
              _buildBucketRow(context, vm, bucket, policy),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const Key('s3_add_bucket_btn'),
                onPressed: canCreateBucket
                    ? () => S3BucketEditorSheet.show(context)
                    : null,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: Text(l10n.shrCreateS3Bucket),
              ),
              OutlinedButton.icon(
                key: const Key('s3_global_config_btn'),
                onPressed: (!canUpdateS3Cfg || cfg == null)
                    ? null
                    : () => S3GlobalConfigSheet.show(context, initial: cfg),
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: Text(l10n.shrS3ServiceSettings),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBucketRow(
    BuildContext context,
    SharingAndPoolViewModel vm,
    S3BucketDto bucket,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canEdit = policy.canWrite(const ['sharing.s3.update']);
    final canDelete = policy.canWrite(const ['sharing.s3.delete']);
    return Container(
      key: Key('s3_bucket_row_${bucket.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      bucket.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SoftBadgePill(
                      label: bucket.isReadOnlyDatasetOverlay
                          ? l10n.shrDatasetRo
                          : l10n.shrBucketRw,
                      color: bucket.isReadOnlyDatasetOverlay
                          ? colors.attention
                          : colors.healthy,
                    ),
                    if (!bucket.enabled)
                      SoftBadgePill(
                        label: l10n.opsDisabled,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${bucket.dataset}  •  ${l10n.shrOwner}: ${bucket.owner}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (canEdit)
            IconButton(
              key: Key('s3_bucket_edit_btn_${bucket.id}'),
              tooltip: l10n.acctEdit,
              onPressed: () =>
                  S3BucketEditorSheet.show(context, existing: bucket),
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
          if (canDelete)
            IconButton(
              key: Key('s3_bucket_delete_btn_${bucket.id}'),
              tooltip: l10n.shrDeregisterBucket,
              onPressed: () => _deleteBucket(context, vm, bucket),
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: colors.critical,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAccessKeysCard(
    BuildContext context,
    SharingAndPoolViewModel vm,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final canCreateKey = policy.canWrite(const ['s3.accesskey.create']);
    final keys = vm.s3AccessKeys;
    return PoolDeckCollapsibleCard(
      key: const Key('s3_accesskeys_card'),
      headerKey: const Key('s3_accesskeys_card_header'),
      leadingIcon: Icons.vpn_key_outlined,
      accentColor: theme.colorScheme.primary,
      title: l10n.shrS3Sigv4AccessKeys,
      summaryText: l10n.shrAccessKeySS3Sigv4(keys.length.toString()),
      trailingBadge: SoftBadgePill(
        label: '${keys.length}',
        color: theme.colorScheme.primary,
      ),
      initiallyExpanded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (keys.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                l10n.shrNoS3AccessKeysIssued,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final keyItem in keys)
              _buildAccessKeyRow(context, vm, keyItem, policy),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const Key('s3_create_key_btn'),
              onPressed: canCreateKey
                  ? () => S3AccessKeyCreateDialog.show(context)
                  : null,
              icon: const Icon(Icons.key_rounded, size: 17),
              label: Text(l10n.shrIssueS3AccessKey),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccessKeyRow(
    BuildContext context,
    SharingAndPoolViewModel vm,
    S3AccessKeyDto keyItem,
    SessionAccessPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final l10n = AppLocalizations.of(context);
    final canDeleteKey = policy.canWrite(const ['s3.accesskey.delete']);
    return Container(
      key: Key('s3_key_row_${keyItem.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      keyItem.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SoftBadgePill(
                      label: keyItem.status,
                      color: keyItem.isUsable ? colors.healthy : colors.critical,
                    ),
                    if (keyItem.manageBuckets)
                      SoftBadgePill(
                        label: l10n.shrManageBuckets,
                        color: colors.attention,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${keyItem.accessKey}  •  ${keyItem.username ?? "—"}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (canDeleteKey)
            IconButton(
              key: Key('s3_key_delete_btn_${keyItem.id}'),
              tooltip: l10n.shrRevokeKey,
              onPressed: () => _deleteAccessKey(context, vm, keyItem),
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: colors.critical,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _deleteBucket(
    BuildContext context,
    SharingAndPoolViewModel vm,
    S3BucketDto bucket,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.webShareAndS3.deleteS3BucketOp(bucket: bucket),
      execute: (op) => vm.executeOperation(
        op,
        reloadS3: true,
        refreshDashboard: false,
      ),
      successMessage: AppLocalizations.of(context)
          .shrDeregisteredS3BucketZfsDataset(bucket.name),
    );
  }

  Future<void> _deleteAccessKey(
    BuildContext context,
    SharingAndPoolViewModel vm,
    S3AccessKeyDto accessKey,
  ) async {
    await PoolDeckActionRunner.of(context).runOperationAction<void>(
      context,
      operation: vm.repository.webShareAndS3.deleteS3AccessKeyOp(
        accessKey: accessKey,
      ),
      execute: (op) => vm.executeOperation(
        op,
        reloadS3: true,
        refreshDashboard: false,
      ),
      successMessage:
          AppLocalizations.of(context).shrRevokedS3AccessKey(accessKey.name),
    );
  }
}

