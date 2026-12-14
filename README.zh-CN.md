<div align="center">

<img src="assets/branding/pooldeck_logo.svg" alt="PoolDeck Logo" width="112" height="112" />

# PoolDeck

**面向 TrueNAS 25.10+（25.10 / 26.x / 27.x / 28.x）的开源本地大白话全平台控制台**

[English](README.md) · **简体中文**

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-0284C7.svg)](LICENSE)
[![TrueNAS 25.10+ / 27.x](https://img.shields.io/badge/TrueNAS-25.10%2B%20%2F%2026.x--28.x-0D9488.svg)](https://www.truenas.com/)
[![Platforms](https://img.shields.io/badge/Platforms-Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20Android-1E293B.svg)](https://github.com/BeingNoAbility/PoolDeck/releases)
[![CI](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml/badge.svg)](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml)
[![赞助支持](https://img.shields.io/badge/%E8%B5%9E%E5%8A%A9%E6%94%AF%E6%8C%81-%E7%88%B1%E5%8F%91%E7%94%B5-946CE6.svg?logo=githubsponsors&logoColor=white)](https://afdian.com/a/BeingNoAbility)

<br />

<img src="docs/images/zh/desktop_overview.png" alt="PoolDeck 桌面端总览" width="100%" />

</div>

---

## PoolDeck 是什么？

**PoolDeck** 是一款开源（Apache-2.0）、纯本地直连的桌面与移动端控制台（支持 **Linux / Windows / macOS / Android**），直接通过 TrueNAS 官方 JSON-RPC 2.0 WebSocket 接口（`/api/current`）通信，不经过任何第三方中转服务器，也不修改任何 TrueNAS 系统文件。

无论是初次搭建家用 NAS 的新手，还是日常运维多存储池的 TrueNAS 老用户，PoolDeck 都通过清爽大白话的 **简洁模式** 与高效可控的 **专业模式**，将可视化盘位、实时系统脉搏、3-2-1 数据保护、家庭共享空间、文件版本历史、融合应用中心、独立虚拟化工作区与全量系统运维融于一体。

### 核心特点

- **官方接口与自适应版本护栏**：按服务端版本自动匹配协议方言（`TrueNAS 25.10` / `27.0+`），并在连接后本地比对 `core.get_methods` 实时 Schema：当前版本不支持的功能自动隐藏，存在参数漂移的写接口自动置灰加锁并提供原生 TrueNAS WebUI 直达入口；原生识别 `READONLY_ADMIN` 只读管理员，零不兼容误报。
- **简洁 / 专业双模式与键盘效率**：首次启动提供清晰分流引导（直连已有 TrueNAS、准备全新安装或零门槛体验内置模拟沙盒）；默认清爽的 **简洁模式** 会通过 **存量自动显形（Smart Presence）** 带计数呈现已有虚拟机、LXC 容器、NFS 或复制任务。随时一键切换 **专业模式**，或按 **`Ctrl/⌘ + K`** 键盘速查实时存储池、共享、虚拟机、网卡、快捷命令与全部页面。
- **三级风险分级安全执行**：首次连接默认进入 **只读巡检模式**（支持不清空缓存的本地只读锁、原生 `READONLY_ADMIN` 与 TrueNAS 27.0 服务端 `privilege.become_readonly`）。常规低危操作直执并附可展开的 **查看 RPC** 审计提示，标准写入弹出清晰 **Dry-Run 预览**，高危破坏操作展示红色高危确认（如删除虚拟机时在同一弹窗内勾选是否连带清理 ZVOL）。
- **全局后台任务与告警抽屉**：桌面端与移动端顶栏常驻 **后台任务队列**（`core.get_jobs`）与 **系统告警中心** 滑出抽屉，在任意页面都能随时跟踪异步作业进度与查阅/忽略告警，不打断当前操作。
- **本地直连安全底座**：局域网 mDNS 自动发现、自签名证书 **TOFU（SHA-256 指纹锁）**、局域网/远程自动无缝切换（Tailscale / ZeroTier / WireGuard / DDNS / 自定义端口）、生物识别应用锁、自主选择凭据策略（可吊销设备 API Key、系统钥匙串保存密码或仅本次会话），以及带 HMAC 索引校验的 **AES-256-GCM（`PDV2`）整机配置保险箱**。

---

## 实机界面预览

### 可视化存储池、折叠硬盘盘位与 3-2-1 数据保护
直观掌握 ZFS 存储池健康态、按介质与角色区分的可折叠硬盘盘位（`数据盘` / `Special` / `L2ARC` / `SLOG` / `热备盘`）、24 小时温度区间、原生 + 可选 Scrutiny S.M.A.R.T. 融合健康徽章、定期 Scrub / Auto-TRIM / 定时 S.M.A.R.T. 自检，以及五大 3-2-1 备份引擎（定期快照、云同步、加密去重 Restic、ZFS 复制、Rsync）。

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_storage.png" alt="存储池与折叠硬盘盘位" width="100%" />
      <p align="center"><sub>存储池容量环、展开盘位架与 SMART 健康状态</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_protection.png" alt="3-2-1 数据保护中心" width="100%" />
      <p align="center"><sub>3-2-1 数据保护态势与五大备份引擎</sub></p>
    </td>
  </tr>
</table>

### 家庭共享空间与融合应用中心
四合一创建独立 SMB 共享空间、管理家庭成员权限、随时回溯文件版本历史（快照与安全克隆恢复）、一键挂载本地磁盘、查看 SMB 实时连接（`smb.status`）、管理 WebShare / 原生 S3 / TrueSearch 与轻量文件浏览；应用中心融合精选家用场景、570+ 官方应用市场、带安全校验的 Docker Compose 导入器与多容器实时日志流。

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_spaces.png" alt="家庭共享空间与成员权限" width="100%" />
      <p align="center"><sub>家庭共享空间、权限矩阵与轻量文件浏览</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_apps.png" alt="融合应用中心" width="100%" />
      <p align="center"><sub>精选家用场景、官方目录与安全 Compose 导入</sub></p>
    </td>
  </tr>
</table>

### 独立虚拟化工作区与分组式系统运维中枢
KVM 虚拟机（noVNC/SPICE 网页控制台、虚拟硬件设备、克隆与删机清理）与 TrueNAS 27.0 LXC 系统容器拥有独立顶层导航；系统运维采用 4 大分组纵栏，整齐收拢告警与 UPS、21 项安全体检与配置保险箱、2FA 与 TLS/ACME 证书、60 秒防失联网络控制台（含一键 `br0` 网桥向导）、系统服务、自动化与启动环境及常规诊断。

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_virtualization.png" alt="独立虚拟化工作区" width="100%" />
      <p align="center"><sub>独立虚拟化工作区（KVM 虚拟机与 LXC 容器）</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_system_pro.png" alt="分组式专业系统运维与防失联网络" width="100%" />
      <p align="center"><sub>4 分组系统运维纵栏与 60 秒防失联网络控制台</sub></p>
    </td>
  </tr>
</table>

### 键盘优先的 `Ctrl/⌘ + K` 实时资产与命令速查
支持 `↑/↓` 键选与 `Enter` 直达，实时检索当前 NAS 的存储池、共享空间、虚拟机、网卡、快捷运维命令与全部功能页，兼容中英文别名。

<p align="center">
  <img src="docs/images/zh/desktop_command_palette.png" alt="Ctrl+K 全局资产与命令速查" width="82%" />
</p>

### 原生移动端体验（Android）
单手友好 **5 栏底部导航**（总览 / 存储 / 共享 / 应用 / 系统），提供独立存储与盘位页、带文字标识的 `简洁 / 专业` 模式切换、顶栏全局任务与告警抽屉、多服务器一键切换，以及基于 Android 原生 SAF 的流式文件上传与加密配置导出。

<p align="center">
  <img src="docs/images/zh/mobile_showcase.png" alt="PoolDeck 移动端 5 栏导航预览" width="100%" />
</p>

---

## 核心功能一览

| 模块 | 主要能力 |
| :--- | :--- |
| **总览与系统脉搏** | 44px 语义健康状态条、4 格核心 KPI、桌面 65/35 黄金分栏、实时 CPU 趋势曲线、互斥三段式内存构成（`系统/应用` · `ZFS ARC` · `空闲`）、活跃网卡吞吐速率（2 分钟增量窗 `reporting.get_data`，5 档刷新频率，切后台自动暂停），以及顶栏全局后台任务与告警抽屉。 |
| **存储与硬盘健康** | 环形容量表、可折叠硬盘盘位架（24 小时温度区间与 `disk.update` 电源/备注设置）、原生 + 可选 **Scrutiny S.M.A.R.T.** 分层健康融合、建池向导、基于序列号后 6 位的四步换盘向导、定期 Scrub 与 SSD Auto-TRIM、存储池全生命周期（导入 / 在线扩容 / 加盘转镜像 / ZFS 特性升级 / 安全导出），以及基于官方 `cronjob.*` + 序列号定位 `smartctl` 的 **定时 S.M.A.R.T. 硬盘自检（短检 / 长检 / 运输模式）**。 |
| **3-2-1 数据保护** | 3-2-1 保护态势摘要、大白话一键备份向导、定期快照、云同步（支持向导内联新建并实时验证网盘凭证）、加密去重 Restic 云备份、ZFS 本地/SSH 复制、Rsync 同步与 SSH 密钥链（一键生成 Ed25519 密钥对与主机指纹扫描）。 |
| **共享、账号与文件** | 四合一 SMB 共享空间向导、SMB 共享与 Share 级 ACL 编辑、**SMB 实时连接与占用文件**（`smb.status`）、**WebShare**（含 AI MCP 开关与授权组保护）、**原生 S3** 存储桶与 SigV4 密钥、**TrueSearch** 文件检索、父子折叠全部数据集树（含在线属性编辑与加密卷解锁/锁定）、**文件版本历史**（快照安全克隆恢复与强确认回滚）、轻量文件浏览器（预览、TOFU HTTPS 下载、64 KB 流式上传）、NFS 完整 CRUD、iSCSI/NVMe-oF 只读监控与统一本地用户/用户组管理。 |
| **应用与虚拟化** | 精选家用场景（Immich、Jellyfin、Tailscale/ZeroTier、qBittorrent、Syncthing、FileBrowser、OpenList）、570+ 官方应用市场（多组附加存储挂载、核显透传、升级对比、顺序批量升级与回滚）、带安全校验的通用 Docker Compose 导入器 + 可选社区商店、多容器实时日志流（`app.container_log_follow`）、独立 **KVM 虚拟机** 工作区（系统预设、noVNC/SPICE 网页控制台、硬件设备管理、克隆与合并 ZVOL 删机保护）及 TrueNAS 27.0 **LXC 系统容器**。 |
| **系统运维中枢** | **一键系统自动护航包**（单次 Dry-Run 批量落盘时区/NTP/HTTPS、月度 Scrub、全固态 Auto-TRIM 与定时 SMART）、一体化告警通知与 USB **UPS** 断电保护、系统服务总控（`service.control`、SSH 公钥校验、SMB/NFS/FTP）、**60 秒两阶段防失联网络管理**与 `br0` 网桥向导、定时任务与开关机脚本、系统启动环境一键回滚、本地 RFC 6238 验证防锁死 2FA、TLS 证书与 ACME DNS-01 认证器、API Key 管理及实时 API 兼容矩阵。 |
| **安全底座与配置保险箱** | TOFU SHA-256 证书指纹锁定、生物识别应用锁（先解锁后重连）、可选 Android `FLAG_SECURE` 防截屏开关、系统钥匙串主密钥驱动的 **AES-256-GCM（`PDV2`）整机配置保险箱**（带索引 HMAC 校验与官方 `config.upload` 整机恢复）以及 **21 项安全体检**（站内引导式直达修复）。 |

---

## 下载与安装

请前往 [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases) 下载各平台预编译安装包与 `SHA256SUMS.txt` 校验文件：

| 平台 | 发布包 | 说明 |
| :--- | :--- | :--- |
| **Linux (x64)** | `pooldeck-*-linux-x64.tar.gz` | 解压后运行 `./pooldeck`（需 GTK 3 与 `libsecret`） |
| **Windows (x64)** | `pooldeck-*-windows-x64.zip` | 解压后直接运行 `pooldeck.exe` |
| **macOS (Universal)** | `pooldeck-*-macos-universal.zip` | 解压并将 `pooldeck.app` 拖入「应用程序」（原生支持 Apple Silicon 与 Intel） |
| **Android (ARM64)** | `pooldeck-*-android-arm64-v8a.apk` | 64 位安卓设备首选（R8 混淆优化，约 26 MB） |
| **Android (ARMv7)** | `pooldeck-*-android-armeabi-v7a.apk` | 32 位 ARM 安卓设备包（约 24 MB） |

> **系统要求**：推荐配合 **TrueNAS 25.10 及以上版本（25.10 / 26.x / 27.x / 28.x）** 使用（通过 `/api/current` 通信）。更低版本若开放 `/api/current` 仍可连接并收到升级提示，不受支持的功能将自动隐藏或加锁。

---

## 快速上手

1. **免硬件即刻体验**：打开 PoolDeck，在欢迎页点击 **体验内置模拟 TrueNAS**，无需任何 NAS 设备即可在本地内置模拟环境中完整体验所有界面、护栏、应用中心、虚拟化与文件版本历史。
2. **连接你的 TrueNAS**：
   - 从局域网自动发现列表点选设备，或点击「新建连接」输入局域网地址（支持自定义端口如 `192.168.1.50:8443` 及可选远程 VPN/域名自动切换）。
   - 首次连接核对并信任 SHA-256 证书指纹（TOFU）。
   - 默认可先以 **只读巡检模式** 浏览，需要修改配置时随时一键切换 **完整管理模式**。

---

## 从源码构建

需要 **Flutter 3.50.1+（Dart 3.14+）** 与 **JDK 21**（构建 Android 时需要）：

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_25_10_7_contracts_schema.json
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_27_0_0_contracts_schema.json

# 本地运行
flutter run -d linux   # 或 windows / macos / android
```

Android 正式发布签名配置请参见 [docs/RELEASE_SIGNING.md](docs/RELEASE_SIGNING.md)。

---

## 赞助支持

PoolDeck 基于 Apache-2.0 协议开源免费。如果这个项目帮你更轻松地管理 TrueNAS，欢迎通过 [爱发电](https://afdian.com/a/BeingNoAbility) 或页面顶部的 GitHub **Sponsor** 按钮请作者喝杯咖啡，支持项目持续维护与适配新版 TrueNAS。

---

## 开源协议与声明

本项目基于 **Apache License 2.0** 协议开源，详见 [LICENSE](LICENSE)。

TrueNAS 是 iXsystems, Inc. 的注册商标。PoolDeck 为独立开源客户端项目，与 iXsystems, Inc. 无官方隶属关系。
