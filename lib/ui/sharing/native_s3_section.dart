import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/sharing_and_accounts_dtos.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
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
class NativeS3Section extends StatefulWidget {
  const NativeS3Section({super.key});

  @override
  State<NativeS3Section> createState() => _NativeS3SectionState();
}

class _NativeS3SectionState extends State<NativeS3Section> {
  bool _initialLoadRequested = false;

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<SharingAndPoolViewModel?>(context);
    if (vm == null || !vm.supportsNativeS3) {
      return const SizedBox.shrink();
    }

    if (!_initialLoadRequested) {
      _initialLoadRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(vm.loadS3());
      });
    }

    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final ro = vm.isReadOnlySession;
    final cfg = vm.s3Config;
    final buckets = vm.s3Buckets;
    final keys = vm.s3AccessKeys;

    final listenerSummary = (cfg != null && cfg.listeners.isNotEmpty)
        ? cfg.listeners
            .map((l) => '${l.address}:${l.port}${l.tls ? " (TLS)" : ""}')
            .join(', ')
        : '0.0.0.0:9000';

    return Column(
      key: const Key('native_s3_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        // ── 1. Native S3 Buckets Card ──
        PoolDeckCollapsibleCard(
          key: const Key('s3_buckets_card'),
          headerKey: const Key('s3_buckets_card_header'),
          leadingIcon: Icons.cloud_queue_rounded,
          accentColor: colors.neutralBadge,
          title: AppLocalizations.of(context).shrNativeS3ObjectBuckets,
          summaryText: !vm.s3Loaded && vm.loadingS3
              ? (AppLocalizations.of(context).shrLoadingS3BucketsKeys)
              : (cfg?.region.isNotEmpty == true
                  ? AppLocalizations.of(context).s3SummaryWithRegion(
                      '${buckets.length}',
                      listenerSummary,
                      cfg!.region,
                    )
                  : AppLocalizations.of(context).s3SummaryBasic(
                      '${buckets.length}',
                      listenerSummary,
                    )),
          trailingBadge: SoftBadgePill(
            label: '${buckets.length}',
            color: buckets.isNotEmpty ? colors.healthy : colors.neutralBadge,
          ),
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).shrEachBucketMapsDirectlyTo,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: AppLocalizations.of(context).actRefresh,
                    onPressed: vm.loadingS3
                        ? null
                        : () => vm.loadS3(force: true),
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
                    AppLocalizations.of(context).shrNoNativeS3BucketsConfigured,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final bucket in buckets)
                  Container(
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
                                        ? (AppLocalizations.of(context).shrDatasetRo)
                                        : (AppLocalizations.of(context).shrBucketRw),
                                    color: bucket.isReadOnlyDatasetOverlay
                                        ? colors.attention
                                        : colors.healthy,
                                  ),
                                  if (!bucket.enabled)
                                    SoftBadgePill(
                                      label: AppLocalizations.of(context).opsDisabled,
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${bucket.dataset}  •  ${AppLocalizations.of(context).shrOwner}: ${bucket.owner}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!ro) ...[
                          IconButton(
                            key: Key('s3_bucket_edit_btn_${bucket.id}'),
                            tooltip: AppLocalizations.of(context).acctEdit,
                            onPressed: () => S3BucketEditorSheet.show(
                              context,
                              existing: bucket,
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                          ),
                          IconButton(
                            key: Key('s3_bucket_delete_btn_${bucket.id}'),
                            tooltip: AppLocalizations.of(context).shrDeregisterBucket,
                            onPressed: () =>
                                _deleteBucket(context, vm, bucket),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colors.critical,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('s3_add_bucket_btn'),
                    onPressed: ro
                        ? null
                        : () => S3BucketEditorSheet.show(context),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: Text(AppLocalizations.of(context).shrCreateS3Bucket),
                  ),
                  OutlinedButton.icon(
                    key: const Key('s3_global_config_btn'),
                    onPressed: (ro || cfg == null)
                        ? null
                        : () => S3GlobalConfigSheet.show(
                              context,
                              initial: cfg,
                            ),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(AppLocalizations.of(context).shrS3ServiceSettings),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── 2. SigV4 Access Keys Card ──
        PoolDeckCollapsibleCard(
          key: const Key('s3_accesskeys_card'),
          headerKey: const Key('s3_accesskeys_card_header'),
          leadingIcon: Icons.vpn_key_outlined,
          accentColor: theme.colorScheme.primary,
          title: AppLocalizations.of(context).shrS3Sigv4AccessKeys,
          summaryText: AppLocalizations.of(context).shrAccessKeySS3Sigv4((keys.length).toString()),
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
                    AppLocalizations.of(context).shrNoS3AccessKeysIssued,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final keyItem in keys)
                  Container(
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
                                    color: keyItem.isUsable
                                        ? colors.healthy
                                        : colors.critical,
                                  ),
                                  if (keyItem.manageBuckets)
                                    SoftBadgePill(
                                      label: AppLocalizations.of(context).shrManageBuckets,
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
                        if (!ro)
                          IconButton(
                            key: Key('s3_key_delete_btn_${keyItem.id}'),
                            tooltip: AppLocalizations.of(context).shrRevokeKey,
                            onPressed: () =>
                                _deleteAccessKey(context, vm, keyItem),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colors.critical,
                            ),
                          ),
                      ],
                    ),
                  ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  key: const Key('s3_create_key_btn'),
                  onPressed: ro
                      ? null
                      : () => S3AccessKeyCreateDialog.show(context),
                  icon: const Icon(Icons.key_rounded, size: 17),
                  label: Text(AppLocalizations.of(context).shrIssueS3AccessKey),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _deleteBucket(
    BuildContext context,
    SharingAndPoolViewModel vm,
    S3BucketDto bucket,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteS3Bucket(bucket: bucket, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteS3Bucket(bucket.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete S3 bucket failed');
        }
      },
      successMessage: AppLocalizations.of(context).shrDeregisteredS3BucketZfsDataset((bucket.name).toString()),
    );
  }

  Future<void> _deleteAccessKey(
    BuildContext context,
    SharingAndPoolViewModel vm,
    S3AccessKeyDto accessKey,
  ) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final plan = vm.planDeleteS3AccessKey(accessKey: accessKey, isZh: isZh);
    await confirmAndRunOpsAction(
      context,
      plan: plan,
      action: () async {
        final ok = await vm.deleteS3AccessKey(accessKey.id);
        if (!ok) {
          throw Exception(vm.lastActionError ?? 'Delete S3 key failed');
        }
      },
      successMessage: AppLocalizations.of(context).shrRevokedS3AccessKey((accessKey.name).toString()),
    );
  }
}

