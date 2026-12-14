import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';

enum _CommandGroup { assets, actions, navigation }

class _CommandItem {
  const _CommandItem({
    required this.id,
    required this.group,
    required this.titleZh,
    required this.titleEn,
    required this.subtitleZh,
    required this.subtitleEn,
    required this.keywords,
    required this.icon,
    required this.route,
    this.requiresProMode = false,
    this.actionId,
    this.customExecute,
  });

  final String id;
  final _CommandGroup group;
  final String titleZh;
  final String titleEn;
  final String subtitleZh;
  final String subtitleEn;
  final String keywords;
  final IconData icon;
  final String route;
  final bool requiresProMode;
  final String? actionId;
  final Future<void> Function(BuildContext rootContext)? customExecute;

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

/// Global Command, Live Asset Search & Quick-Ops Palette (`Ctrl/⌘ + K`).
///
/// Features full keyboard navigation (`↑` / `↓` / `Enter` / `Esc`), live NAS
/// entity indexing (pools, shares, NICs, VMs/LXC, apps, services), quick ops
/// commands, and non-destructive Pro route previews (never mutates global
/// [WorkspaceMode] silently).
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
  final _scrollCtrl = ScrollController();
  final _inputFocusNode = FocusNode();
  String _query = '';
  int _selectedIndex = 0;

  static const List<_CommandItem> _staticNavigationItems = [
    _CommandItem(
      id: 'overview',
      group: _CommandGroup.navigation,
      titleZh: '总览与系统脉搏',
      titleEn: 'Overview & System Pulse',
      subtitleZh: '健康状态、CPU/内存/网速实时监控与告警',
      subtitleEn: 'Health status, live CPU/RAM/NIC pulse & active alerts',
      keywords: 'overview dashboard pulse cpu ram arc alerts 总览 监控 告警',
      icon: Icons.dashboard_rounded,
      route: '/overview',
    ),
    _CommandItem(
      id: 'storage_pools',
      group: _CommandGroup.navigation,
      titleZh: '存储池与硬盘盘位',
      titleEn: 'Storage Pools & Drive Bays',
      subtitleZh: '容量环、硬盘温度、四步换盘与数据健康校验',
      subtitleEn: 'Pool capacity, drive bays, guided replacement & Scrub',
      keywords: 'storage pool disk bay scrub trim zfs 存储 硬盘 盘位 换盘 扩容',
      icon: Icons.storage_rounded,
      route: '/storage',
    ),
    _CommandItem(
      id: 'storage_datasets',
      group: _CommandGroup.navigation,
      titleZh: '数据集树与 ZVOL（含加密卷解锁）',
      titleEn: 'Datasets & ZVOLs (Encrypted Unlock)',
      subtitleZh: '查看 ZFS 父子数据集、调整配额压缩及解锁加密数据集',
      subtitleEn: 'Hierarchical ZFS datasets, ZVOLs & encrypted dataset unlock',
      keywords: 'dataset zvol zfs tree quota unlock lock encryption 数据集 加密 解锁 配额',
      icon: Icons.account_tree_outlined,
      route: '/storage?tab=datasets',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'storage_backup',
      group: _CommandGroup.navigation,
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
      group: _CommandGroup.navigation,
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
      group: _CommandGroup.navigation,
      titleZh: '共享文件夹（SMB）',
      titleEn: 'Shared Folders (SMB)',
      subtitleZh: '家庭共享空间、文件速览、连接卡片与文件版本历史',
      subtitleEn: 'Shared folders, file browser, connection cards & version history',
      keywords: 'smb share folder space time machine file browser 共享 文件夹 版本历史 挂载',
      icon: Icons.folder_shared_rounded,
      route: '/spaces',
    ),
    _CommandItem(
      id: 'spaces_accounts',
      group: _CommandGroup.navigation,
      titleZh: '家庭成员 / 用户与用户组',
      titleEn: 'Family Members / Users & Groups',
      subtitleZh: '增删成员、修改密码、SSH 公钥绑定与用户组 GID',
      subtitleEn: 'Manage users, passwords, SSH public keys & local groups',
      keywords: 'user group account family member ssh key gid pgid 成员 用户 账号 密码 公钥',
      icon: Icons.people_outline_rounded,
      route: '/spaces?tab=accounts',
    ),
    _CommandItem(
      id: 'spaces_nfs',
      group: _CommandGroup.navigation,
      titleZh: 'NFS 共享、块存储与 S3',
      titleEn: 'NFS Shares, Block Storage & S3',
      subtitleZh: '管理 Linux/Proxmox/播放器 NFS 导出、iSCSI/NVMe-oF 与原生 S3',
      subtitleEn: 'Manage NFS exports, iSCSI/NVMe-oF targets & Native S3 buckets',
      keywords: 'nfs iscsi nvme block s3 minio proxmox linux export 块存储 共享',
      icon: Icons.lan_outlined,
      route: '/spaces?tab=nfs',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'apps_installed',
      group: _CommandGroup.navigation,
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
      group: _CommandGroup.navigation,
      titleZh: '虚拟化控制台（KVM 虚拟机 & LXC 容器）',
      titleEn: 'Virtualization (KVM VMs & LXC Containers)',
      subtitleZh: '管理软路由/HAOS/Windows 虚拟机、noVNC 控制台与 27.0 LXC 容器',
      subtitleEn: 'Manage KVM VMs, noVNC console, devices & TrueNAS 27.0 LXC',
      keywords: 'vm kvm qemu lxc container virtual machine haos openwrt windows novnc incus 虚拟机 容器 软路由',
      icon: Icons.computer_rounded,
      route: '/virtualization',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'sys_notifications',
      group: _CommandGroup.navigation,
      titleZh: '告警通知与 UPS 停电保护',
      titleEn: 'Alerts & UPS Power Protection',
      subtitleZh: '一键配置 QQ/163/Gmail 告警通知、Telegram 与 USB UPS 自动关机',
      subtitleEn: 'Email/Telegram alerts and USB UPS graceful auto-shutdown',
      keywords: 'mail email smtp alert telegram slack ups battery power 通知 邮箱 告警 停电 断电',
      icon: Icons.notifications_active_outlined,
      route: '/system?tab=notifications',
    ),
    _CommandItem(
      id: 'sys_audit',
      group: _CommandGroup.navigation,
      titleZh: '安全体检（21 项）与配置保险箱',
      titleEn: 'Security Audit (21 Checks) & Config Vault',
      subtitleZh: '全机安全体检、一键备份/恢复 TrueNAS 系统配置与历史变动对比',
      subtitleEn: '21-check security audit, encrypted config backup/restore & diff',
      keywords: 'audit security score config vault backup restore diff 体检 安全 保险箱 配置备份 恢复',
      icon: Icons.shield_outlined,
      route: '/system?tab=audit',
    ),
    _CommandItem(
      id: 'sys_services',
      group: _CommandGroup.navigation,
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
      group: _CommandGroup.navigation,
      titleZh: '网络设置（静态 IP / DNS / 60 秒防失联）',
      titleEn: 'Network Settings (Static IP / DNS / 60s Anti-Lockout)',
      subtitleZh: '修改网卡静态 IP、网关 DNS 与虚拟机网桥 br0，60 秒断连自动回滚',
      subtitleEn: 'Static IP, DNS presets, VM bridge br0 & 60s rollback protection',
      keywords: 'network ip static dhcp dns gateway bridge br0 vlan route 网络 网卡 静态 网桥',
      icon: Icons.lan_outlined,
      route: '/system?tab=network',
    ),
    _CommandItem(
      id: 'sys_automation',
      group: _CommandGroup.navigation,
      titleZh: '自动化脚本与系统启动环境（升级回滚）',
      titleEn: 'Automation Scripts & Boot Environments',
      subtitleZh: '定时任务 Cron、开关机脚本、系统启动盘 Scrub 与版本回滚',
      subtitleEn: 'Cron jobs, Init/Shutdown scripts, Boot pool scrub & OS rollback',
      keywords: 'cron init shutdown script boot environment rollback wol 定时任务 脚本 启动环境 回滚 升级',
      icon: Icons.schedule_rounded,
      route: '/system?tab=automation',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'sys_security',
      group: _CommandGroup.navigation,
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
      group: _CommandGroup.navigation,
      titleZh: '系统常规、电源、API 密钥与接口兼容诊断',
      titleEn: 'System General, Power, API Keys & API Compat',
      subtitleZh: '时区、NTP、强制 HTTPS、重启关机、API Key 与接口兼容矩阵',
      subtitleEn: 'Timezone, NTP, HTTPS, Power, API Keys & core.get_methods matrix',
      keywords: 'general timezone ntp https port api key compat reboot shutdown 基础 时区 校时 密钥 兼容 诊断',
      icon: Icons.tune_rounded,
      route: '/system?tab=general',
      requiresProMode: true,
    ),
    _CommandItem(
      id: 'settings_client',
      group: _CommandGroup.navigation,
      titleZh: '客户端偏好设置',
      titleEn: 'Client Preferences',
      subtitleZh: '工作模式、自动刷新频率、外观语言、生物锁与已保存服务器/TOFU',
      subtitleEn: 'Workspace mode, refresh rate, theme, language & saved servers',
      keywords: 'settings preferences theme dark language refresh tofu 设置 偏好 深色 刷新',
      icon: Icons.settings_rounded,
      route: '/settings',
    ),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  List<_CommandItem> _buildAllItems(BuildContext context, bool isZh) {
    final dash = Provider.of<DashboardViewModel?>(context, listen: false);
    final conn = Provider.of<ConnectionViewModel?>(context, listen: false);
    final ops = Provider.of<SystemOpsViewModel?>(context, listen: false);
    final net = Provider.of<NetworkAndAutomationViewModel?>(context, listen: false);
    final virt = Provider.of<VirtualizationViewModel?>(context, listen: false);

    final snap = dash?.snapshot;
    final items = <_CommandItem>[];

    // ── 1. Live NAS Assets ──
    if (snap != null) {
      for (final pool in snap.pools) {
        final name = pool.dto.name;
        items.add(
          _CommandItem(
            id: 'asset_pool_$name',
            group: _CommandGroup.assets,
            titleZh: '存储池 · $name',
            titleEn: 'Pool · $name',
            subtitleZh: '${pool.dto.status} · 已用 ${(pool.usedRatio * 100).round()}% · 点击定位盘位',
            subtitleEn: '${pool.dto.status} · ${(pool.usedRatio * 100).round()}% used · Jump to bays',
            keywords: 'pool zfs storage $name ${pool.dto.status} 存储池 硬盘',
            icon: Icons.storage_rounded,
            route: '/storage?pool=${Uri.encodeQueryComponent(name)}',
          ),
        );
      }
      for (final share in snap.allSmbShares) {
        items.add(
          _CommandItem(
            id: 'asset_share_${share.id}',
            group: _CommandGroup.assets,
            titleZh: '共享空间 · ${share.name}',
            titleEn: 'Share · ${share.name}',
            subtitleZh: share.path,
            subtitleEn: share.path,
            keywords: 'share smb folder ${share.name} ${share.path} 共享 文件夹',
            icon: Icons.folder_shared_rounded,
            route: '/spaces',
          ),
        );
      }
      for (final app in snap.installedApps) {
        items.add(
          _CommandItem(
            id: 'asset_app_${app.name}',
            group: _CommandGroup.assets,
            titleZh: '应用 · ${app.name}',
            titleEn: 'App · ${app.name}',
            subtitleZh: '${app.state}${app.upgradeAvailable ? " · 有新版可升级" : ""}',
            subtitleEn: '${app.state}${app.upgradeAvailable ? " · Upgrade available" : ""}',
            keywords: 'app docker container ${app.name} ${app.state} 应用',
            icon: Icons.apps_rounded,
            route: '/apps',
          ),
        );
      }
    }
    if (virt != null) {
      for (final vmItem in virt.vms) {
        items.add(
          _CommandItem(
            id: 'asset_vm_${vmItem.id}',
            group: _CommandGroup.assets,
            titleZh: '虚拟机 · ${vmItem.name}',
            titleEn: 'VM · ${vmItem.name}',
            subtitleZh: '${vmItem.status} · ${vmItem.vcpus} vCPU / ${vmItem.memoryMiB} MiB',
            subtitleEn: '${vmItem.status} · ${vmItem.vcpus} vCPU / ${vmItem.memoryMiB} MiB',
            keywords: 'vm kvm ${vmItem.name} ${vmItem.status} 虚拟机',
            icon: Icons.computer_rounded,
            route: '/virtualization',
          ),
        );
      }
      for (final lxc in virt.lxcContainers) {
        items.add(
          _CommandItem(
            id: 'asset_lxc_${lxc.name}',
            group: _CommandGroup.assets,
            titleZh: 'LXC 容器 · ${lxc.name}',
            titleEn: 'LXC · ${lxc.name}',
            subtitleZh: lxc.status,
            subtitleEn: lxc.status,
            keywords: 'lxc container ${lxc.name} ${lxc.status} 容器',
            icon: Icons.view_in_ar_rounded,
            route: '/virtualization',
          ),
        );
      }
    }
    if (net != null) {
      for (final nic in net.interfaces) {
        final ips = nic.displayIps.isEmpty ? 'DHCP' : nic.displayIps.join(', ');
        items.add(
          _CommandItem(
            id: 'asset_nic_${nic.id}',
            group: _CommandGroup.assets,
            titleZh: '网卡 · ${nic.name}',
            titleEn: 'NIC · ${nic.name}',
            subtitleZh: '${nic.type} · $ips',
            subtitleEn: '${nic.type} · $ips',
            keywords: 'nic interface network ip ${nic.name} ${nic.type} $ips 网卡 网络',
            icon: nic.isBridge
                ? Icons.device_hub_rounded
                : Icons.settings_ethernet_rounded,
            route: '/system?tab=network',
          ),
        );
      }
    }
    if (ops != null) {
      for (final svc in ops.services.where(
        (s) => const {'cifs', 'ssh', 'nfs', 'ups', 'ftp'}.contains(s.service),
      )) {
        items.add(
          _CommandItem(
            id: 'asset_svc_${svc.service}',
            group: _CommandGroup.assets,
            titleZh: '系统服务 · ${svc.service.toUpperCase()}',
            titleEn: 'Service · ${svc.service.toUpperCase()}',
            subtitleZh: svc.isRunning ? '运行中' : '已停止',
            subtitleEn: svc.isRunning ? 'Running' : 'Stopped',
            keywords: 'service daemon ${svc.service} 服务',
            icon: Icons.miscellaneous_services_rounded,
            route: '/system?tab=services',
          ),
        );
      }
    }

    // ── 2. Quick Ops Commands ──
    items.add(
      const _CommandItem(
        id: 'care_pack',
        group: _CommandGroup.actions,
        titleZh: '打开一键系统护航包',
        titleEn: 'Open Recommended Care Pack',
        subtitleZh: '一次配齐时区、NTP、强制 HTTPS、月度校验与 SSD TRIM',
        subtitleEn: 'Configure timezone, NTP, HTTPS, Scrub & Auto-TRIM in 1 flow',
        keywords: 'care pack scrub trim smart ntp https 一键 护航 养护 自动',
        icon: Icons.auto_fix_high_rounded,
        route: '/overview',
        actionId: 'open_care_pack',
      ),
    );
    if (dash != null) {
      items.add(
        _CommandItem(
          id: 'action_refresh_all',
          group: _CommandGroup.actions,
          titleZh: '立即刷新全部 NAS 状态',
          titleEn: 'Refresh All NAS Telemetry',
          subtitleZh: '强制重新拉取存储池、共享、应用与系统告警',
          subtitleEn: 'Force refresh pools, shares, apps & system alerts',
          keywords: 'refresh reload sync 刷新 同步',
          icon: Icons.refresh_rounded,
          route: '',
          customExecute: (_) async {
            unawaited(dash.refresh(forceRefresh: true));
          },
        ),
      );
    }
    if (conn != null &&
        conn.isConnected &&
        (!conn.isReadOnlySession || conn.canUnlockFullAdmin)) {
      final locking = !conn.isReadOnlySession;
      items.add(
        _CommandItem(
          id: 'action_toggle_readonly',
          group: _CommandGroup.actions,
          titleZh: locking ? '锁定为只读保护模式' : '解锁完整管理权限',
          titleEn: locking ? 'Lock Read-Only Safety Mode' : 'Unlock Full Admin',
          subtitleZh: locking
              ? '本地立即锁定所有写操作（保留当前页面缓存，不重载）'
              : '恢复对当前 TrueNAS 服务器的写入控制',
          subtitleEn: locking
              ? 'Lock all writes locally without wiping cached views'
              : 'Restore write access for the active server',
          keywords: 'readonly lock unlock safe 只读 锁定 解锁 安全',
          icon: locking ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
          route: '',
          customExecute: (_) async {
            await conn.setClientReadOnly(locking);
          },
        ),
      );
    }
    if (ops != null && !ops.isReadOnlySession) {
      final smbSvc = ops.services
          .where((s) => s.service == 'cifs' || s.service == 'smb')
          .firstOrNull;
      if (smbSvc != null) {
        items.add(
          _CommandItem(
            id: 'action_restart_smb',
            group: _CommandGroup.actions,
            titleZh: '重启 SMB 文件共享服务',
            titleEn: 'Restart SMB File Sharing Service',
            subtitleZh: '预览并重启 SMB 守护进程以刷新网络共享会话',
            subtitleEn: 'Preview & restart SMB daemon to refresh share sessions',
            keywords: 'restart smb cifs service 重启 共享 服务',
            icon: Icons.restart_alt_rounded,
            route: '',
            customExecute: (rootCtx) async {
              final plan = ops.planRestartService(service: smbSvc, isZh: isZh);
              await confirmAndRunOpsAction(
                rootCtx,
                plan: plan,
                action: () => ops.executeRestartService(smbSvc.service),
                successMessage: isZh ? 'SMB 服务已重启' : 'SMB service restarted',
              );
            },
          ),
        );
      }
    }
    if (snap != null && snap.pools.isNotEmpty) {
      final firstPool = snap.pools.first.dto.name;
      items.add(
        _CommandItem(
          id: 'action_scrub_pool',
          group: _CommandGroup.actions,
          titleZh: '前往校验存储池「$firstPool」',
          titleEn: 'Inspect & Scrub Pool "$firstPool"',
          subtitleZh: '直达存储池盘位并执行数据完整性校验 (Scrub)',
          subtitleEn: 'Jump directly to pool bays to run ZFS Scrub',
          keywords: 'scrub pool verify $firstPool 校验 体检 存储池',
          icon: Icons.health_and_safety_outlined,
          route: '/storage?pool=${Uri.encodeQueryComponent(firstPool)}',
        ),
      );
    }
    items.add(
      const _CommandItem(
        id: 'toggle_mode',
        group: _CommandGroup.actions,
        titleZh: '切换「简洁模式 / 专业模式」',
        titleEn: 'Toggle Simple / Pro Workspace Mode',
        subtitleZh: '立即在轻量大白话界面与完整 TrueNAS 专业运维台之间切换',
        subtitleEn: 'Switch immediately between Simple plain-language deck and Pro cockpit',
        keywords: 'mode simple pro technical toggle 简洁 专业 模式 切换',
        icon: Icons.swap_horiz_rounded,
        route: '',
        actionId: 'toggle_workspace_mode',
      ),
    );

    // ── 3. Feature Pages ──
    items.addAll(_staticNavigationItems);
    return items;
  }

  void _execute(_CommandItem item, BuildContext rootContext) {
    final prefs = context.read<AppPreferencesViewModel>();
    Navigator.of(context).pop();
    if (item.actionId == 'toggle_workspace_mode') {
      prefs.toggleWorkspaceMode();
      return;
    }
    // Intentionally preserve WorkspaceMode: jumping to a Pro route in Simple
    // Mode relies on ProRouteAutoRevealBanner rather than silently mutating
    // the user's global workspace preference.
    if (item.customExecute != null) {
      unawaited(item.customExecute!(rootContext));
      return;
    }
    if (item.actionId != null) {
      widget.onTriggerAction?.call(item.actionId!);
      return;
    }
    if (item.route.isNotEmpty) {
      rootContext.go(item.route);
    }
  }

  void _moveSelection(int delta, int count) {
    if (count <= 0) return;
    setState(() {
      _selectedIndex = (_selectedIndex + delta + count) % count;
    });
    if (_scrollCtrl.hasClients) {
      final targetOffset = (_selectedIndex * 58.0 - 116.0).clamp(
        0.0,
        _scrollCtrl.position.maxScrollExtent,
      );
      _scrollCtrl.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final rootContext = Navigator.of(context).context;

    final allItems = _buildAllItems(context, isZh);
    final matched =
        allItems.where((it) => it.matches(_query)).toList(growable: false);

    // When query is empty, show up to 4 live assets so actions & pages stay above fold.
    final assets = matched
        .where((i) => i.group == _CommandGroup.assets)
        .take(_query.isEmpty ? 4 : 30)
        .toList(growable: false);
    final actions = matched
        .where((i) => i.group == _CommandGroup.actions)
        .toList(growable: false);
    final navs = matched
        .where((i) => i.group == _CommandGroup.navigation)
        .toList(growable: false);

    final orderedItems = <_CommandItem>[...assets, ...actions, ...navs];
    final effectiveSelected = orderedItems.isEmpty
        ? 0
        : _selectedIndex.clamp(0, orderedItems.length - 1);

    final rows = <({String? header, _CommandItem? item, int flatIndex})>[];
    var flatIdx = 0;
    void appendSection(String header, List<_CommandItem> section) {
      if (section.isEmpty) return;
      rows.add((header: header, item: null, flatIndex: -1));
      for (final it in section) {
        rows.add((header: null, item: it, flatIndex: flatIdx++));
      }
    }

    appendSection(isZh ? '当前 NAS 资产' : 'LIVE NAS ASSETS', assets);
    appendSection(isZh ? '快捷运维命令' : 'QUICK COMMANDS', actions);
    appendSection(isZh ? '功能页面' : 'PAGES', navs);

    return Focus(
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          _moveSelection(1, orderedItems.length);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          _moveSelection(-1, orderedItems.length);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.enter) {
          if (orderedItems.isNotEmpty) {
            _execute(orderedItems[effectiveSelected], rootContext);
            return KeyEventResult.handled;
          }
        }
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        key: const Key('command_palette_dialog'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 560),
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
                        focusNode: _inputFocusNode,
                        autofocus: true,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          filled: false,
                          hintText: isZh
                              ? '搜索池、共享、虚拟机、网卡、快捷命令或页面…'
                              : 'Search pools, shares, VMs, NICs, commands or pages…',
                        ),
                        onChanged: (v) => setState(() {
                          _query = v.trim();
                          _selectedIndex = 0;
                        }),
                        onSubmitted: (_) {
                          if (orderedItems.isNotEmpty) {
                            _execute(
                              orderedItems[effectiveSelected],
                              rootContext,
                            );
                          }
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: isZh ? '关闭 (Esc)' : 'Close (Esc)',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: orderedItems.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Center(
                          child: Text(
                            isZh
                                ? '未找到匹配资产或功能，试试「存储」「备份」「只读」「虚拟机」「网络」'
                                : 'No matching assets or commands. Try "pool", "backup", "VM", or "network".',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: rows.length,
                        itemBuilder: (ctx, idx) {
                          final entry = rows[idx];
                          if (entry.header != null) {
                            return Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 10, 16, 4),
                              child: Text(
                                entry.header!,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            );
                          }
                          final item = entry.item!;
                          final isSelected =
                              entry.flatIndex == effectiveSelected;
                          return MouseRegion(
                            onEnter: (_) {
                              if (_selectedIndex != entry.flatIndex) {
                                setState(() => _selectedIndex = entry.flatIndex);
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 1,
                              ),
                              child: Material(
                                color: isSelected
                                    ? theme.colorScheme.primaryContainer
                                        .withValues(alpha: 0.45)
                                    : Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: isSelected
                                      ? BorderSide(
                                          color: theme.colorScheme.primary
                                              .withValues(alpha: 0.35),
                                        )
                                      : BorderSide.none,
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: ListTile(
                                key: Key('command_item_${item.id}'),
                                selected: isSelected,
                                dense: true,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                leading: Icon(
                                  item.icon,
                                  size: 19,
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurfaceVariant,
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
                                          color: colors.proBadgeContainer,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                            color: colors.proBadge
                                                .withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: Text(
                                          isZh ? '专业' : 'PRO',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: colors.proBadge,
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
                                trailing: Icon(
                                  isSelected
                                      ? Icons.keyboard_return_rounded
                                      : Icons.arrow_forward_rounded,
                                  size: 16,
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                onTap: () => _execute(item, rootContext),
                              ),
                            ),
                            ),
                          );
                        },
                      ),
              ),
              const Divider(height: 1),
              Container(
                key: const Key('command_palette_footer'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(18),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      isZh
                          ? '↑↓ 选择  ·  ↵ 执行  ·  Esc 关闭'
                          : '↑↓ Navigate  ·  ↵ Run  ·  Esc Close',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      isZh
                          ? '${orderedItems.length} 项匹配'
                          : '${orderedItems.length} match(es)',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
