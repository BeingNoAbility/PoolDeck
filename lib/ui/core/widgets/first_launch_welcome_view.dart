import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:provider/provider.dart';

/// Non-blocking, branching first-launch welcome card embedded on Onboarding
/// only for brand-new users (no saved servers yet & welcome not completed).
///
/// Design invariants:
/// - Zero friction for veterans: top-right 1-tap Skip AND existing connection
///   controls stay directly reachable without modal trapping.
/// - Zero premature security prompts: biometric lock is offered Just-in-Time
///   via [JustInTimeBiometricPromptBanner] after the first saved-credential login.
class FirstLaunchWelcomeCard extends StatelessWidget {
  const FirstLaunchWelcomeCard({
    super.key,
    required this.onHaveTrueNas,
    required this.onTryDemo,
    this.compact = false,
  });

  final VoidCallback onHaveTrueNas;
  final VoidCallback onTryDemo;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<AppPreferencesViewModel>();
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Card(
      key: const Key('first_launch_welcome_card'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: theme.colorScheme.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.waving_hand_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isZh ? '首次使用快速引导' : 'Quick Start Guide',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('welcome_skip_btn'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: prefs.completeWelcomeGuide,
                  child: Text(isZh ? '跳过' : 'Skip'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              isZh
                  ? 'PoolDeck 是 TrueNAS 的本地优先客户端。选好适合你的界面风格，按当前状态直接起步：'
                  : 'PoolDeck is a local-first client for TrueNAS. Pick your workspace style and start from where you are:',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  isZh ? '界面模式：' : 'Mode:',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SegmentedButton<WorkspaceMode>(
                    key: const Key('welcome_workspace_mode_toggle'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: WorkspaceMode.simple,
                        label: Text(
                          isZh ? '大白话 (推荐)' : 'Simple',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: WorkspaceMode.pro,
                        label: Text(
                          isZh ? '专业全功能' : 'Pro Admin',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {prefs.workspaceMode},
                    onSelectionChanged: (sel) =>
                        prefs.setWorkspaceMode(sel.first),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('welcome_branch_have_truenas'),
                  onPressed: () {
                    prefs.completeWelcomeGuide();
                    onHaveTrueNas();
                  },
                  icon: const Icon(Icons.dns_rounded, size: 16),
                  label: Text(isZh ? '我已有 TrueNAS' : 'I Have TrueNAS'),
                ),
                OutlinedButton.icon(
                  key: const Key('welcome_branch_install_guide'),
                  onPressed: () => TrueNasInstallGuideSheet.show(
                    context,
                    onTryDemo: () {
                      prefs.completeWelcomeGuide();
                      onTryDemo();
                    },
                  ),
                  icon: Icon(
                    Icons.menu_book_rounded,
                    size: 16,
                    color: colors.attention,
                  ),
                  label: Text(
                    isZh ? '还没装 TrueNAS？3 步安装指南' : 'New to TrueNAS? 3-Step Guide',
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('welcome_branch_try_demo'),
                  onPressed: () {
                    prefs.completeWelcomeGuide();
                    onTryDemo();
                  },
                  icon: Icon(
                    Icons.science_rounded,
                    size: 16,
                    color: colors.protected,
                  ),
                  label: Text(
                    isZh ? '先体验模拟机' : 'Try Demo NAS',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Plain-language 3-step TrueNAS SCALE installation guide sheet for newcomers
/// who installed PoolDeck before setting up a TrueNAS appliance.
class TrueNasInstallGuideSheet extends StatelessWidget {
  const TrueNasInstallGuideSheet({
    super.key,
    this.onTryDemo,
  });

  final VoidCallback? onTryDemo;

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onTryDemo,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 560,
      builder: (_) => TrueNasInstallGuideSheet(onTryDemo: onTryDemo),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    Widget stepCard(int num, String title, String body, IconData icon) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text(
                '$num',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 15, color: theme.colorScheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return PoolDeckSheetScaffold(
      key: const Key('truenas_install_guide_sheet'),
      title: isZh ? '零基础 3 步安装 TrueNAS' : 'Install TrueNAS in 3 Simple Steps',
      icon: Icons.rocket_launch_rounded,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isZh
                ? 'PoolDeck 是手机与电脑端的 TrueNAS 控制客户端，需要先在你的 NAS 或闲置旧电脑上安装免费开源的 TrueNAS（支持 25.04 / 25.10 / 27.0+）：'
                : 'PoolDeck connects to your own TrueNAS server (25.04 / 25.10 / 27.0+). Here is how to get started:',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          stepCard(
            1,
            isZh ? '准备硬件（旧电脑或成品 NAS 均可）' : 'Prepare Hardware',
            isZh
                ? '建议 64 位处理器、8 GB 以上内存、1 块独立系统盘（如 32GB+ SSD）+ 至少 1 块数据盘，并接入路由器有线网口。'
                : 'Any 64-bit PC or NAS with 8 GB+ RAM, 1 small OS boot SSD (32 GB+), 1+ data drives, and wired Ethernet.',
            Icons.memory_rounded,
          ),
          stepCard(
            2,
            isZh ? '官网下载镜像并写 U 盘安装' : 'Flash Official ISO & Install',
            isZh
                ? '前往官网 truenas.com 下载最新版 TrueNAS Community Edition ISO，用 Ventoy / Rufus / BalenaEtcher 写入 U 盘，插入主机从 U 盘启动按提示安装到系统盘。'
                : 'Download TrueNAS Community Edition ISO from truenas.com, write it to a USB stick with Rufus / Ventoy / BalenaEtcher, boot from USB, and install onto the boot SSD.',
            Icons.usb_rounded,
          ),
          stepCard(
            3,
            isZh ? '查看屏幕 IP 并回到 PoolDeck 连接' : 'Find LAN IP & Connect',
            isZh
                ? '安装重启后，显示器（或路由器后台）会给出局域网管理地址（如 192.168.1.x）。打开 PoolDeck 填入该地址与安装时设置的管理员账号即可管理。'
                : 'After reboot, note the LAN IP shown on the console (e.g. 192.168.1.x) and enter it in PoolDeck with your admin credentials.',
            Icons.lan_rounded,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '关闭' : 'Close'),
        ),
        if (onTryDemo != null)
          FilledButton.icon(
            key: const Key('install_guide_try_demo_btn'),
            onPressed: () {
              Navigator.of(context).pop();
              onTryDemo?.call();
            },
            icon: const Icon(Icons.science_rounded, size: 16),
            label: Text(
              isZh ? '先体验内置模拟 TrueNAS' : 'Try Built-in Demo First',
            ),
          ),
      ],
    );
  }
}

/// Just-in-Time biometric lock prompt displayed once on `/overview` right after
/// a user saves real TrueNAS credentials to the OS keychain on a device with
/// biometric hardware (never shown prematurely on cold-start or Demo mode).
class JustInTimeBiometricPromptBanner extends StatelessWidget {
  const JustInTimeBiometricPromptBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = Provider.of<AppPreferencesViewModel?>(context);
    final conn = Provider.of<ConnectionViewModel?>(context);
    if (prefs == null || conn == null) return const SizedBox.shrink();

    final profile = conn.activeProfile;
    final hasSavedRealCredential = profile != null &&
        !profile.isDemo &&
        (profile.credentialMode != CredentialPersistenceMode.sessionOnly ||
            conn.hasStoredCredential(profile.id));
    if (!hasSavedRealCredential ||
        !prefs.biometricSupported ||
        prefs.biometricLockEnabled ||
        prefs.biometricPromptDismissed) {
      return const SizedBox.shrink();
    }

    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        key: const Key('jit_biometric_prompt_banner'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.protectedContainer.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colors.protected.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.fingerprint_rounded,
                  size: 20,
                  color: colors.protected,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isZh
                        ? '已保存服务器凭据，建议开启指纹 / 面容应用锁'
                        : 'Server credentials saved — protect with Biometric Lock?',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.protected,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              isZh
                  ? '开启后切回前台或解锁管理模式时需验证本机指纹/面容，随时可在设置中关闭。'
                  : 'Requires device biometrics when returning to the app or unlocking Full Admin. Toggle anytime in Settings.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('jit_biometric_enable_btn'),
                  onPressed: () async {
                    final authed = await prefs.vaultService.authenticateBiometric(
                      isZh
                          ? '请验证身份以开启 PoolDeck 生物识别应用锁'
                          : 'Authenticate to enable PoolDeck Biometric Lock',
                    );
                    if (!context.mounted) return;
                    if (authed) {
                      await prefs.setBiometricLockEnabled(true);
                      prefs.dismissBiometricPrompt();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isZh
                                  ? '已开启指纹 / 面容应用锁保护。'
                                  : 'Biometric Lock enabled.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.verified_user_rounded, size: 16),
                  label: Text(isZh ? '立即开启' : 'Enable Now'),
                ),
                TextButton(
                  key: const Key('jit_biometric_dismiss_btn'),
                  onPressed: prefs.dismissBiometricPrompt,
                  child: Text(isZh ? '暂不开启' : 'Not Now'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
