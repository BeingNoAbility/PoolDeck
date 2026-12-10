import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:provider/provider.dart';

class _CommandItem {
  const _CommandItem({
    required this.id,
    required this.titleZh,
    required this.titleEn,
    required this.subtitleZh,
    required this.subtitleEn,
    required this.keywords,
    required this.icon,
    required this.route,
    this.requiresProMode = false,
    this.actionId,
  });

  final String id;
  final String titleZh;
  final String titleEn;
  final String subtitleZh;
  final String subtitleEn;
  final String keywords;
  final IconData icon;
  final String route;
  final bool requiresProMode;
  final String? actionId;

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return titleZh.toLowerCase().contains(q) ||
        titleEn.toLowerCase().contains(q) ||
        subtitleZh.toLowerCase().contains(q) ||
        subtitleEn.toLowerCase().contains(q) ||
        keywords.toLowerCase().contains(q);
  }
}

/// Global Command & Feature Quick-Jump Palette (`Ctrl/⌘ + K` on Desktop).
///
/// Lets both newcomers and TrueNAS veterans jump straight to any feature across
/// Simple and Pro modes in 2 keystrokes. Selecting a Pro feature seamlessly
/// switches to Pro Mode (or reveals it) before navigating.
class PoolDeckCommandPalette extends StatefulWidget {
  const PoolDeckCommandPalette({
    super.key,
    this.onTriggerAction,
  });

  final ValueChanged<String>? onTriggerAction;

  static Future<void> show(
    BuildContext context, {
    ValueChanged<String>? onTriggerAction,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => PoolDeckCommandPalette(onTriggerAction: onTriggerAction),
    );
  }

  @override
  State<PoolDeckCommandPalette> createState() => _PoolDeckCommandPaletteState();
}

class _PoolDeckCommandPaletteState extends State<PoolDeckCommandPalette> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  static const List<_CommandItem> _items = [
    _CommandItem(
      id: 'overview',
      titleZh: '总览与系统脉搏',
      titleEn: 'Overview & System Pulse',
      subtitleZh: '健康状态、CPU/内存/网速实时监控与告警',
      subtitleEn: 'Health status, live CPU/RAM/NIC pulse & active alerts',
      keywords: 'overview dashboard pulse cpu ram arc alerts 总览 监控 告警',
      icon: Icons.dashboard_rounded,
      route: '/overview',
    ),
    _CommandItem(
      id: 'care_pack',
      titleZh: '一键系统护航包（自动养护）',
      titleEn: 'One-Click Recommended Care Pack',
      subtitleZh: '一次配齐时区、NTP、强制 HTTPS、月度校验、SSD TRIM 与硬盘体检',
      subtitleEn: 'Configure timezone, NTP, HTTPS, Scrub, Auto-TRIM & SMART in 1 flow',
      keywords: 'care pack scrub trim smart ntp https 一键 护航 养护 自动 体检',
      icon: Icons.auto_fix_high_rounded,
      route: '/overview',
      actionId: 'open_care_pack',
    ),
    _CommandItem(
      id: 'storage_pools',
      titleZh: '硬盘与空间（存储池与盘位）',
      titleEn: 'Drives & Storage Pools',
      subtitleZh: '容量环、硬盘温度、四步换盘与数据健康校验',
      subtitleEn: 'Pool capacity, drive bays, guided replacement & Scrub',
      keywords: 'storage pool disk bay scrub trim zfs 存储 硬盘 盘位 换盘 扩容',
      icon: Icons.storage_rounded,
      route: '/storage',
    ),
    _CommandItem(
      id: 'storage_backup',
      titleZh: '备份与同步（数据保护 3-2-1）',
      titleEn: 'Backup & Sync (3-2-1 Data Protection)',
      subtitleZh: '本地防误删快照、云端加密备份、ZFS 复制与 Rsync',
      subtitleEn: 'Periodic snapshots, Cloud Sync, Restic, ZFS Replication & Rsync',
      keywords: 'backup snapshot cloudsync restic replication rsync 321 备份 快照 云同步 网盘',
      icon: Icons.verified_user_outlined,
      route: '/storage?tab=protection',
    ),
    _CommandItem(
      id: 'smart_tests',
      titleZh: '硬盘定期体检（S.M.A.R.T. 短/长/运输检）',
      titleEn: 'Scheduled S.M.A.R.T. Disk Self-Tests',
      subtitleZh: '短检、长检、新盘运输验盘与立即运行',
      subtitleEn: 'Short, Long & Conveyance scheduled SMART self-tests',
      keywords: 'smart smartctl short long conveyance disk health 硬盘 体检 自检 运输 短检 长检',
      icon: Icons.monitor_heart_outlined,
      route: '/storage',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'spaces_smb',
      titleZh: '共享文件夹（SMB）',
      titleEn: 'Shared Folders (SMB)',
      subtitleZh: '家庭共享空间、文件速览、连接卡片与防误删时光机',
      subtitleEn: 'Shared folders, file browser, connection cards & Time Machine',
      keywords: 'smb share folder space time machine file browser 共享 文件夹 时光机 挂载',
      icon: Icons.folder_shared_rounded,
      route: '/spaces',
    ),
    _CommandItem(
      id: 'spaces_accounts',
      titleZh: '家庭成员 / 用户与用户组',
      titleEn: 'Family Members / Users & Groups',
      subtitleZh: '增删成员、修改密码、SSH 公钥绑定与用户组 GID',
      subtitleEn: 'Manage users, passwords, SSH public keys & local groups',
      keywords: 'user group account family member ssh key gid pgid 成员 用户 账号 密码 公钥',
      icon: Icons.people_outline_rounded,
      route: '/spaces?tab=accounts',
    ),
    _CommandItem(
      id: 'spaces_tree',
      titleZh: '全部数据集树（ZFS / 加密卷解锁）',
      titleEn: 'All Datasets Tree (ZFS / Encrypted Unlock)',
      subtitleZh: '查看父子数据集、调整配额压缩及解锁加密数据集',
      subtitleEn: 'Hierarchical dataset tree, properties & encrypted dataset unlock',
      keywords: 'dataset zfs tree quota unlock lock encryption 数据集 加密 解锁 配额',
      icon: Icons.account_tree_outlined,
      route: '/spaces?tab=tree',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'spaces_nfs',
      titleZh: 'NFS 共享与块存储（iSCSI / NVMe-oF）',
      titleEn: 'NFS Shares & Block Storage (iSCSI / NVMe-oF)',
      subtitleZh: '管理 Linux/Proxmox/播放器 NFS 导出与块存储会话监控',
      subtitleEn: 'Manage NFS exports and monitor iSCSI / NVMe-oF targets',
      keywords: 'nfs iscsi nvme block proxmox linux export 块存储 共享',
      icon: Icons.lan_outlined,
      route: '/spaces?tab=nfs',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'apps_installed',
      titleZh: '应用中心（我的应用与精选场景）',
      titleEn: 'App Center (My Apps & Curated Scenarios)',
      subtitleZh: '远程回家 Tailscale/ZeroTier、Immich、Jellyfin 与官方应用市场',
      subtitleEn: 'Installed apps, remote access, photos, media & official catalog',
      keywords: 'app docker jellyfin immich tailscale zerotier qbittorrent syncthing 应用 相册 影院 远程',
      icon: Icons.cloud_done_rounded,
      route: '/apps',
    ),
    _CommandItem(
      id: 'apps_vms',
      titleZh: '虚拟机控制台（KVM & Incus）',
      titleEn: 'Virtual Machines (KVM & Incus)',
      subtitleZh: '新建软路由/HAOS/Windows 虚拟机、noVNC 控制台与硬件管理',
      subtitleEn: 'Create & manage KVM VMs, noVNC console, devices & Incus preview',
      keywords: 'vm kvm qemu virtual machine haos openwrt windows novnc incus 虚拟机 软路由',
      icon: Icons.computer_rounded,
      route: '/apps?tab=vms',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'sys_notifications',
      titleZh: '通知与 UPS 停电保护',
      titleEn: 'Notifications & UPS Power Protection',
      subtitleZh: '一键配置 QQ/163/Gmail 告警通知、Telegram 与 USB UPS 自动关机',
      subtitleEn: 'Email/Telegram alerts and USB UPS graceful auto-shutdown',
      keywords: 'mail email smtp alert telegram slack ups battery power 通知 邮箱 告警 停电 断电',
      icon: Icons.notifications_active_outlined,
      route: '/system?tab=notifications',
    ),
    _CommandItem(
      id: 'sys_audit',
      titleZh: '系统体检（21 项）与配置备份恢复',
      titleEn: 'Security Audit (21 Checks) & Config Vault',
      subtitleZh: '全机安全体检、一键备份/恢复 TrueNAS 系统配置与历史变动对比',
      subtitleEn: '21-check security audit, encrypted config backup/restore & diff',
      keywords: 'audit security score config vault backup restore diff 体检 安全 保险箱 配置备份 恢复',
      icon: Icons.shield_outlined,
      route: '/system?tab=audit',
    ),
    _CommandItem(
      id: 'sys_services',
      titleZh: '系统服务（SMB / SSH / UPS / NFS / FTP）',
      titleEn: 'System Services (SMB / SSH / UPS / NFS / FTP)',
      subtitleZh: '管理后台服务启停、自启动与 SSH 防锁死安全配置',
      subtitleEn: 'Start/stop daemons, autostart and SSH anti-lockout hardening',
      keywords: 'service daemon ssh smb nfs ftp ups iscsi 服务 终端 守护进程',
      icon: Icons.miscellaneous_services_outlined,
      route: '/system?tab=services',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'sys_network',
      titleZh: '防失联网络管理（静态 IP / DNS / 网桥 br0）',
      titleEn: 'Anti-Lockout Network (Static IP / DNS / Bridge br0)',
      subtitleZh: '修改网卡静态 IP、一键创建虚拟机网桥 br0、60 秒失联自动回滚',
      subtitleEn: 'Static IP, DNS presets, VM bridge br0 & 60s rollback protection',
      keywords: 'network ip static dhcp dns gateway bridge br0 vlan route 网络 网卡 静态 网桥',
      icon: Icons.lan_outlined,
      route: '/system?tab=network',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'sys_automation',
      titleZh: '自动化脚本与系统启动环境（回退旧版）',
      titleEn: 'Automation Scripts & Boot Environments',
      subtitleZh: '定时任务 Cron、开关机脚本、系统启动盘 Scrub 与升级回滚',
      subtitleEn: 'Cron jobs, Init/Shutdown scripts, Boot pool scrub & OS rollback',
      keywords: 'cron init shutdown script boot environment rollback wol 定时任务 脚本 启动环境 回滚 升级',
      icon: Icons.schedule_rounded,
      route: '/system?tab=automation',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'sys_security',
      titleZh: '账号安全、2FA 与 TLS/ACME 证书',
      titleEn: 'Account Security, 2FA & TLS/ACME Certificates',
      subtitleZh: '双重验证二维码绑定、WebUI TLS 证书到期续签与 ACME DNS 认证器',
      subtitleEn: '2FA TOTP QR binding, WebUI TLS certificates & ACME DNS-01',
      keywords: '2fa totp qr tls ssl cert certificate acme cloudflare 安全 双重验证 证书 续签',
      icon: Icons.verified_user_rounded,
      route: '/system?tab=security',
    ),
    _CommandItem(
      id: 'sys_general',
      titleZh: '系统基础、时区、NTP 与 API 密钥',
      titleEn: 'System General, Timezone, NTP & API Keys',
      subtitleZh: '系统时区、强制 HTTPS 跳转、NTP 校时服务器与 API Key 管理',
      subtitleEn: 'Timezone, Force HTTPS redirect, NTP time sync & API keys',
      keywords: 'general timezone ntp https port api key 基础 时区 校时 密钥 端口',
      icon: Icons.tune_rounded,
      route: '/system?tab=general',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'settings_client',
      titleZh: '客户端偏好与接口兼容诊断',
      titleEn: 'App Preferences & API Compatibility Diagnostics',
      subtitleZh: '简洁/专业模式、刷新频率、外观语言、已保存服务器与 core.get_methods 矩阵',
      subtitleEn: 'Simple/Pro mode, refresh rate, theme, language & API compat matrix',
      keywords: 'settings preferences theme dark language refresh api compat tofu 设置 偏好 深色 刷新 兼容',
      icon: Icons.settings_rounded,
      route: '/settings',
    ),
    _CommandItem(
      id: 'toggle_mode',
      titleZh: '切换「简洁模式 / 专业模式」',
      titleEn: 'Toggle Simple / Pro Workspace Mode',
      subtitleZh: '立即在轻量大白话界面与完整 TrueNAS 专业运维台之间切换',
      subtitleEn: 'Switch immediately between Simple plain-language deck and Pro cockpit',
      keywords: 'mode simple pro technical toggle 简洁 专业 模式 切换',
      icon: Icons.swap_horiz_rounded,
      route: '',
      actionId: 'toggle_workspace_mode',
    ),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _execute(_CommandItem item) {
    final prefs = context.read<AppPreferencesViewModel>();
    Navigator.of(context).pop();
    if (item.actionId == 'toggle_workspace_mode') {
      prefs.toggleTechnicalDetails();
      return;
    }
    if (item.requiresProMode && !prefs.isProMode) {
      prefs.setWorkspaceMode(WorkspaceMode.pro);
    }
    if (item.actionId != null) {
      widget.onTriggerAction?.call(item.actionId!);
      return;
    }
    if (item.route.isNotEmpty) {
      context.go(item.route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final filtered =
        _items.where((it) => it.matches(_query)).toList(growable: false);

    return Dialog(
      key: const Key('command_palette_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    color: theme.colorScheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('command_palette_input'),
                      controller: _searchCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        filled: false,
                        hintText: isZh
                            ? '搜索功能直达（如：虚拟机、UPS、静态 IP、启动环境、一键护航…）'
                            : 'Jump to any feature (e.g. VM, UPS, Static IP, Boot Env, Care Pack…)',
                      ),
                      onChanged: (v) => setState(() => _query = v.trim()),
                      onSubmitted: (_) {
                        if (filtered.isNotEmpty) {
                          _execute(filtered.first);
                        }
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: isZh ? '关闭' : 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(28),
                      child: Center(
                        child: Text(
                          isZh
                              ? '未找到匹配功能，试试「存储」「备份」「通知」「虚拟机」「网络」'
                              : 'No matching features. Try "storage", "backup", "VM", or "network".',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final item = filtered[i];
                        return ListTile(
                          key: Key('command_item_${item.id}'),
                          dense: true,
                          leading: Icon(
                            item.icon,
                            size: 20,
                            color: theme.colorScheme.primary,
                          ),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  isZh ? item.titleZh : item.titleEn,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (item.requiresProMode) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.protectedContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    isZh ? '专业' : 'PRO',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: colors.protected,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            isZh ? item.subtitleZh : item.subtitleEn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                          ),
                          onTap: () => _execute(item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
