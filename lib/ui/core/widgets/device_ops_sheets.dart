import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/connection_form_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_widgets.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';

/// Shared Dry-Run -> JobProgress flow to start an online ZFS pool scrub.
Future<void> runPoolScrubFlow(
  BuildContext context,
  DashboardViewModel vm,
  PoolDto pool,
  bool showTech,
) async {
  final plan = vm.buildPoolScrubPlan(pool);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => DryRunPreviewDialog(
      plan: plan,
      initiallyExpanded: showTech,
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => JobProgressDialog(
      title: plan.title,
      progressStream: vm.startPoolScrub(pool.id),
    ),
  );
  if (ok == true && context.mounted) {
    await vm.refresh(forceRefresh: true);
  }
}

/// Shared Dry-Run -> JobProgress flow to wipe an unused (or exported_zpool)
/// physical disk on both Desktop and Mobile overview/storage screens.
Future<void> runWipeUnusedDiskFlow(
  BuildContext context,
  DashboardViewModel vm,
  DiskDto disk,
  bool showTech,
) async {
  final plan = vm.poolWizard.buildWipeDiskPlan(disk);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => DryRunPreviewDialog(
      plan: plan,
      initiallyExpanded: showTech,
      confirmationTextTarget: disk.name,
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => JobProgressDialog(
      title: plan.title,
      progressStream: vm.wipeDisk(disk.name),
    ),
  );
  if (ok == true && context.mounted) {
    await vm.refresh(forceRefresh: true);
  }
}

/// Lightweight confirmation dialog on Disconnect offering optional revocation
/// of this device's provisioned API key on TrueNAS so users don't accumulate
/// stale admin keys.
Future<void> runDisconnectFlow(
  BuildContext context,
  ConnectionViewModel conn,
  DashboardViewModel dash,
) async {
  final profile = conn.activeProfile;
  final canRevokeKey = profile != null &&
      !profile.isDemo &&
      profile.apiKeyId != null &&
      !conn.isReadOnlySession;

  final result = await showDialog<_DisconnectDecision>(
    context: context,
    builder: (_) => _DisconnectConfirmDialog(
      serverName: profile?.name ?? 'TrueNAS',
      canRevokeKey: canRevokeKey,
    ),
  );
  if (result == null || !context.mounted) return;
  await conn.disconnect(revokeApiKey: result.revokeApiKey);
  dash.clear();
  if (context.mounted) {
    context.go('/onboarding');
  }
}

class _DisconnectDecision {
  const _DisconnectDecision({required this.revokeApiKey});
  final bool revokeApiKey;
}

class _DisconnectConfirmDialog extends StatefulWidget {
  const _DisconnectConfirmDialog({
    required this.serverName,
    required this.canRevokeKey,
  });

  final String serverName;
  final bool canRevokeKey;

  @override
  State<_DisconnectConfirmDialog> createState() =>
      _DisconnectConfirmDialogState();
}

class _DisconnectConfirmDialogState extends State<_DisconnectConfirmDialog> {
  bool _revokeKey = false;

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return AlertDialog(
      title: Text(isZh ? '断开 NAS 连接' : 'Disconnect from NAS'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isZh
                ? '确定要断开与「${widget.serverName}」的当前连接吗？'
                : 'Disconnect from "${widget.serverName}"?',
          ),
          if (widget.canRevokeKey) ...[
            const SizedBox(height: 12),
            CheckboxListTile(
              key: const Key('disconnect_revoke_api_key_checkbox'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _revokeKey,
              onChanged: (v) => setState(() => _revokeKey = v ?? false),
              title: Text(
                isZh
                    ? '同时在 TrueNAS 吊销本机设备 API Key'
                    : 'Also revoke this device API key on TrueNAS',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              subtitle: Text(
                isZh
                    ? '勾选后下次需重新输入密码或 API Key 登录，适合公用设备或不再使用本机管理时。'
                    : 'You will need to re-enter your password or API key next time.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('disconnect_confirm_btn'),
          onPressed: () => Navigator.of(context).pop(
            _DisconnectDecision(revokeApiKey: _revokeKey),
          ),
          child: Text(isZh ? '确认断开' : 'Disconnect'),
        ),
      ],
    );
  }
}

/// Shared red destructive Dry-Run + hostname typed confirmation flow for
/// safely rebooting or shutting down the TrueNAS host.
Future<void> runSystemPowerFlow(
  BuildContext context,
  DashboardViewModel vm, {
  required bool isShutdown,
  required bool showTech,
}) async {
  final hostname = vm.snapshot?.systemInfo.hostname ?? 'truenas';
  final plan = isShutdown
      ? vm.buildShutdownSystemPlan(hostname)
      : vm.buildRebootSystemPlan(hostname);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => DryRunPreviewDialog(
      plan: plan,
      initiallyExpanded: showTech,
      confirmationTextTarget: hostname,
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final isZh = Localizations.localeOf(context).languageCode == 'zh';
  final vault = vm.repository.vaultService;
  if (await vault.isBiometricLockEnabled()) {
    final authed = await vault.authenticateBiometric(
      isZh
          ? (isShutdown ? '请验证身份以安全关闭 TrueNAS' : '请验证身份以重启 TrueNAS')
          : (isShutdown
              ? 'Authenticate to shut down TrueNAS'
              : 'Authenticate to reboot TrueNAS'),
    );
    if (!authed) return;
  }
  if (!context.mounted) return;
  try {
    if (isShutdown) {
      await vm.shutdownSystem();
    } else {
      await vm.rebootSystem();
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isShutdown
              ? (isZh
                  ? '已向 $hostname 发送安全关机指令。'
                  : 'Graceful shutdown command sent to $hostname.')
              : (isZh
                  ? '已向 $hostname 发送安全重启指令，约 1–3 分钟后恢复连接。'
                  : 'Graceful reboot command sent to $hostname. Reconnect in 1–3 minutes.'),
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(e.toString())),
    );
  }
}

/// Opens Saved Servers & TOFU Fingerprint Manager with optional biometric check
/// when Biometric Lock is enabled.
Future<void> openSavedServersAndTofuSheet(
  BuildContext context, {
  double desktopWidth = 580,
}) async {
  final conn = context.read<ConnectionViewModel>();
  final isZh = Localizations.localeOf(context).languageCode == 'zh';
  if (await conn.vaultService.isBiometricLockEnabled()) {
    final ok = await conn.vaultService.authenticateBiometric(
      isZh
          ? '请验证身份以管理已保存的服务器与受信任证书'
          : 'Authenticate to manage saved servers and trusted certificates',
    );
    if (!ok) return;
  }
  if (!context.mounted) return;
  await showPoolDeckActionSheet<void>(
    context: context,
    desktopWidth: desktopWidth,
    builder: (_) => const SavedServersAndTofuSheet(),
  );
}

/// Adaptive sheet managing Saved NAS Server Profiles and Pinned TOFU TLS
/// Certificate Fingerprints (view, copy, delete/revoke).
class SavedServersAndTofuSheet extends StatefulWidget {
  const SavedServersAndTofuSheet({super.key});

  @override
  State<SavedServersAndTofuSheet> createState() =>
      _SavedServersAndTofuSheetState();
}

class _SavedServersAndTofuSheetState extends State<SavedServersAndTofuSheet> {
  Map<String, String> _pins = const {};
  bool _loadingPins = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    final conn = context.read<ConnectionViewModel>();
    await conn.refreshSavedProfiles();
    final pins = await conn.vaultService.listPinnedFingerprints();
    if (mounted) {
      setState(() {
        _pins = pins;
        _loadingPins = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final conn = context.watch<ConnectionViewModel>();
    bool showTech = false;
    try {
      showTech = context.watch<AppPreferencesViewModel>().isProMode;
    } catch (_) {}
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final profiles = conn.savedProfiles;

    return PoolDeckSheetScaffold(
      title: showTech
          ? (isZh
              ? '已保存的服务器与受信任证书 (TOFU)'
              : 'Saved Servers & Trusted TLS Certificates (TOFU)')
          : (isZh
              ? '已保存的服务器与受信任证书'
              : 'Saved Servers & Trusted Certificates'),
      subtitle: isZh
          ? '管理本机钥匙串中保存的 NAS 档案与自签名证书指纹锁定记录'
          : 'Manage locally saved NAS profiles and pinned SHA-256 certificate fingerprints',
      icon: Icons.verified_user_outlined,
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '关闭' : 'Close'),
        ),
      ],
      body: Column(
        key: const Key('saved_servers_tofu_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isZh
                ? '已保存的 NAS 服务器档案（${profiles.length}）'
                : 'Saved NAS Server Profiles (${profiles.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (profiles.isEmpty)
            Text(
              isZh
                  ? '暂无已保存的服务器档案。'
                  : 'No saved server profiles yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final p in profiles)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    Icons.dns_rounded,
                    color: conn.activeProfile?.id == p.id
                        ? colors.healthy
                        : theme.colorScheme.primary,
                  ),
                  title: Text(
                    p.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      p.lanDisplayAddress,
                      if (p.remoteDisplayAddress != null)
                        '${isZh ? '远程' : 'Remote'}: ${p.remoteDisplayAddress}',
                      if (p.apiKeyId != null) 'API Key #${p.apiKeyId}',
                    ].join(' • '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: Key('manage_edit_profile_${p.id}'),
                        tooltip: isZh ? '编辑连接信息' : 'Edit server profile',
                        icon: const Icon(Icons.edit_outlined, size: 19),
                        onPressed: () async {
                          final updated = await EditServerProfileSheet.show(
                            context,
                            profile: p,
                          );
                          if (updated != null) {
                            await _reload();
                          }
                        },
                      ),
                      IconButton(
                        key: Key('manage_delete_profile_${p.id}'),
                        tooltip: isZh ? '删除档案并清理密钥' : 'Delete profile & keys',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: colors.critical,
                        ),
                        onPressed: () async {
                          await conn.deleteSavedProfile(p.id);
                          await _reload();
                        },
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 16),
          Text(
            showTech
                ? (isZh
                    ? '已锁定的自签名 TLS 证书指纹（TOFU：${_pins.length}）'
                    : 'Pinned TLS Certificate Fingerprints (TOFU: ${_pins.length})')
                : (isZh
                    ? '已信任的服务器证书指纹（${_pins.length}）'
                    : 'Trusted Server Certificate Fingerprints (${_pins.length})'),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (_loadingPins)
            const Center(child: CircularProgressIndicator())
          else if (_pins.isEmpty)
            Text(
              isZh
                  ? '当前未保存任何受信任的服务器证书指纹。'
                  : 'No trusted server certificate fingerprints stored.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final entry in _pins.entries)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    Icons.fingerprint_rounded,
                    color: colors.protected,
                  ),
                  title: Text(
                    entry.key,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    entry.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontFamilyFallback: kPoolDeckMonoFontFallback,
                      fontSize: 11,
                    ),
                  ),
                  trailing: Wrap(
                    spacing: 2,
                    children: [
                      IconButton(
                        tooltip: isZh ? '复制指纹' : 'Copy fingerprint',
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: entry.value));
                        },
                      ),
                      IconButton(
                        key: Key('tofu_forget_pin_${entry.key}'),
                        tooltip: isZh ? '忘记此证书指纹' : 'Forget certificate pin',
                        icon: Icon(
                          Icons.link_off_rounded,
                          size: 18,
                          color: colors.critical,
                        ),
                        onPressed: () async {
                          await conn.vaultService
                              .removePinnedFingerprint(entry.key);
                          await _reload();
                        },
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
