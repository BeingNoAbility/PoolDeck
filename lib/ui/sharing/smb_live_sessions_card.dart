import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_collapsible.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/sharing_and_pool_view_model.dart';
import 'package:provider/provider.dart';

/// TrueNAS 27.0+ capability-gated collapsible card displaying live active SMB
/// client sessions and open file locks via read-only `smb.status`.
///
/// Architectural contract:
/// - Automatically renders [SizedBox.shrink] on TrueNAS 25.04 / 25.10 (zero UI
///   clutter, zero grey locks).
class SmbLiveSessionsCard extends StatefulWidget {
  const SmbLiveSessionsCard({super.key});

  @override
  State<SmbLiveSessionsCard> createState() => _SmbLiveSessionsCardState();
}

class _SmbLiveSessionsCardState extends State<SmbLiveSessionsCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = Provider.of<SharingAndPoolViewModel?>(context, listen: false);
      if (vm != null && vm.supportsSmbStatus) {
        vm.loadSmbStatus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<SharingAndPoolViewModel?>(context);
    if (vm == null || !vm.supportsSmbStatus) {
      return const SizedBox.shrink();
    }

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final status = vm.smbLiveStatus;
    final sessions = status?.sessions ?? const [];
    final locks = status?.openLocks ?? const [];

    final summaryText = status == null
        ? (isZh ? '正在读取实时 SMB 连接状态…' : 'Loading live SMB status…')
        : (isZh
            ? '${sessions.length} 台活跃客户端 · ${locks.length} 个已打开文件'
            : '${sessions.length} active client(s) · ${locks.length} open file(s)');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PoolDeckCollapsibleCard(
        key: const Key('smb_live_sessions_card'),
        headerKey: const Key('smb_live_sessions_card_header'),
        title: isZh
            ? '实时 SMB 连接与文件占用'
            : 'Active SMB Sessions & Open Files',
        summaryText: summaryText,
        leadingIcon: Icons.devices_other_rounded,
        accentColor: theme.colorScheme.primary,
        trailingBadge: SoftBadgePill(
          label: '${sessions.length}',
          color: sessions.isNotEmpty
              ? colors.healthy
              : theme.colorScheme.onSurfaceVariant,
        ),
        initiallyExpanded: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isZh
                        ? '来自 TrueNAS 27.0+ 官方 smb.status 实时只读查询，排查“文件被占用无法删除”一目了然。'
                        : 'Live read-only TrueNAS 27.0+ smb.status view showing active LAN mounts and open file locks.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('smb_live_sessions_refresh_btn'),
                  tooltip: isZh ? '刷新' : 'Refresh',
                  onPressed: vm.loadingSmbStatus
                      ? null
                      : () => vm.loadSmbStatus(force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
            if (vm.loadingSmbStatus && status == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              const SizedBox(height: 8),
              Text(
                isZh
                    ? '已连接设备 (${sessions.length})'
                    : 'Connected Clients (${sessions.length})',
                style: theme.textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              if (sessions.isEmpty)
                Text(
                  isZh ? '当前没有活跃的 SMB 客户端连接。' : 'No active SMB client sessions.',
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final s in sessions)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              s.remoteMachine.isNotEmpty
                                  ? '${s.remoteMachine} (${s.clientHost})'
                                  : s.clientHost,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SoftBadgePill(
                              label: s.username,
                              color: theme.colorScheme.primary,
                            ),
                            if (s.dialect.isNotEmpty)
                              SoftBadgePill(
                                label: s.dialect,
                                color: colors.healthy,
                              ),
                          ],
                        ),
                        if (s.shareNames.isNotEmpty ||
                            s.encryptionCipher.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (s.shareNames.isNotEmpty)
                                '${isZh ? "共享" : "Shares"}: ${s.shareNames.join(", ")}',
                              if (s.encryptionCipher.isNotEmpty)
                                '${isZh ? "加密" : "Cipher"}: ${s.encryptionCipher}',
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              const SizedBox(height: 8),
              Text(
                isZh
                    ? '已打开文件 / 锁 (${locks.length})'
                    : 'Open Files / Locks (${locks.length})',
                style: theme.textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              if (locks.isEmpty)
                Text(
                  isZh ? '当前没有被占用的打开文件。' : 'No open file locks.',
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final lock in locks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• ${lock.filename} (${lock.servicePath}) — ${lock.username}${lock.machine.isNotEmpty ? " @ ${lock.machine}" : ""}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
