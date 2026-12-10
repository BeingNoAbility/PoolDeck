<div align="center">

<img src="assets/branding/pooldeck_logo.svg" alt="PoolDeck Logo" width="112" height="112" />

# PoolDeck

**面向官方原版 TrueNAS 25.04+ / 26.x / 27.x / 28.x 的开源、纯本地、大白话全平台控制台**

[English](README.md) · **简体中文**

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-0284C7.svg)](LICENSE)
[![TrueNAS 25.04+ / 25.10](https://img.shields.io/badge/TrueNAS-25.04%2B%20%2F%2026.x--28.x-0D9488.svg)](https://www.truenas.com/)
[![Platforms](https://img.shields.io/badge/Platforms-Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20Android-1E293B.svg)](https://github.com/BeingNoAbility/PoolDeck/releases)
[![CI](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml/badge.svg)](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml)
[![赞助支持](https://img.shields.io/badge/%E8%B5%9E%E5%8A%A9%E6%94%AF%E6%8C%81-%E7%88%B1%E5%8F%91%E7%94%B5-946CE6.svg?logo=githubsponsors&logoColor=white)](https://afdian.com/a/BeingNoAbility)

<br />

<img src="docs/images/zh/desktop_overview.png" alt="PoolDeck 桌面端总览" width="100%" />

</div>

---

## PoolDeck 是什么？

**PoolDeck** 是一款开源（Apache-2.0）、100% 纯本地运行的桌面与移动端控制台（支持 **Linux / Windows / macOS / Android**），专为 **官方原版 TrueNAS** 打造。

它用温暖、清晰、大白话的个人云体验驾驭专业级 ZFS 与 TrueNAS —— 提供可视化盘位、实时系统脉搏、家庭共享空间、时光机快照、3-2-1 数据保护、精选应用与官方应用市场、KVM 虚拟机及完整日常运维 —— **不修改 TrueNAS 系统的一行代码**，**无需任何云账号、中转服务器或遥测上报**，随时安心直吃官方系统更新。

### 为什么选择 PoolDeck？

- **零系统改动 & 未来版本 API 兼容自动加锁**：全程仅通过 TrueNAS 官方 JSON-RPC 2.0 WebSocket 接口（`/api/current`）通信。连上后仅在本地自动比对本机 `core.get_methods`（按版本号持久化缓存，零外网静默请求）：兼容字段变动保持绿灯，遇未来大版本破坏性写接口漂移时自动将界面按钮置灰并在传输层硬拦截，同时提供一键直达原版 TrueNAS WebUI 的逃生入口。
- **简洁 / 专业双模式工作台**：开箱默认清爽大白话的 **简洁模式**；同时遵循 **有存量自动显形（Smart Presence）** 原则——只要实机已有虚拟机、NFS 或复制任务即自动带角标呈现，绝不向老用户藏掉真实运行中的服务。随时按 **`Ctrl/⌘ + K`** 全局速查任意功能，或一键切换 **专业模式**。
- **默认安全，凭据自主掌控**：首次连接默认进入 **只读巡检模式**（传输层硬锁拦截全部写 RPC，原生支持 `READONLY_ADMIN` 账号）；认证方式与凭据保存完全解耦（可签发可吊销设备 API Key、OS 钥匙串记住密码零写 NAS 或仅本次会话有效）；已有复杂 ACL 的企业/历史数据集自动紫锁保护；全部写操作前提供透明的 **执行前操作预览（Dry-Run）**。
- **100% 纯本地直连与安全加固**：局域网 mDNS 自动发现、自签名证书 **TOFU（SHA-256 指纹锁）**、局域网/远程地址自动无缝切换（Tailscale / ZeroTier / WireGuard / DDNS / 自定义端口）、生物识别应用锁、带 HMAC 防篡改校验的 AES-256-GCM 加密配置保险箱，以及零端口纯内存内置模拟 TrueNAS 沙盒。

---

## 实机界面预览

### 可视化存储池、折叠硬盘盘位与 3-2-1 数据保护
一目了然掌握 ZFS 存储池健康态、按介质与角色区分的可折叠硬盘盘位（`Data` / `Special` / `L2ARC` / `SLOG` / `Spare`）、单盘温度、定期 Scrub / Auto-TRIM / S.M.A.R.T. 定时自检，以及五大备份引擎（定期快照、云同步、加密去重 Restic、ZFS 复制、Rsync）。

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_storage.png" alt="存储池与折叠硬盘盘位" width="100%" />
      <p align="center"><sub>存储池容量环、展开盘位架与复杂池只读安全围栏</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_protection.png" alt="3-2-1 数据保护中心" width="100%" />
      <p align="center"><sub>独立 3-2-1 数据保护中枢与五大备份引擎</sub></p>
    </td>
  </tr>
</table>

### 家庭共享空间与融合应用中心
四合一创建独立 SMB 共享空间、可视化调整家庭成员读写权限、一键开启防误删时光机与桌面挂载、内置轻量文件速览；应用中心融合精选家用场景、570+ 官方应用市场、带安全审计的 Docker Compose 导入器、容器实时日志流与 KVM 虚拟机。

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_spaces.png" alt="家庭共享空间与成员权限" width="100%" />
      <p align="center"><sub>家庭共享空间、权限矩阵、时光机与轻量文件浏览</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_apps.png" alt="融合应用中心" width="100%" />
      <p align="center"><sub>精选家用场景、官方目录、Compose 导入与 KVM 虚拟机</sub></p>
    </td>
  </tr>
</table>

### 专业运维中枢与 `Ctrl/⌘ + K` 全局速查
统一覆盖邮件告警与 USB UPS 断电保护、系统服务总控、60 秒防失联网络管理（含一键虚拟机网桥 `br0`）、定时任务与开关机脚本、系统启动环境回滚、离线验证 2FA、TLS/ACME 证书与 21/21 站内全闭环高阶安全体检。

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_system_pro.png" alt="专业模式系统运维与防失联网络" width="100%" />
      <p align="center"><sub>专业模式 7 分区系统运维与 60 秒防失联网络控制台</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_command_palette.png" alt="Ctrl+K 全局功能速查" width="100%" />
      <p align="center"><sub>Ctrl/⌘ + K 全局功能速查（支持中英别名直达）</sub></p>
    </td>
  </tr>
</table>

### 原生移动端体验（Android）
单手友好四栏导航，支持顶栏一键切换/断开服务器、实时状态告警、共享空间、轻量文件浏览、应用中心以及基于 Android 原生 SAF 的流式上传与加密备份导出。

<p align="center">
  <img src="docs/images/zh/mobile_showcase.png" alt="PoolDeck 移动端界面预览" width="100%" />
</p>

---

## 核心功能一览

| 模块 | 主要能力 |
| :--- | :--- |
| **存储与硬盘健康** | 环形容量表、可折叠硬盘盘位架（含 24 小时温度区间统计与 `disk.update` 待机/备注设置）、傻瓜式建池向导、基于序列号后 6 位的四步换盘向导、定期 Scrub 与 SSD Auto-TRIM、存储池全生命周期（导入 / 在线扩容 / 加盘转镜像 / ZFS 特性升级 / 安全导出），以及基于官方 `cronjob.*` + 序列号定位 `smartctl` 恢复的 **定时 S.M.A.R.T. 硬盘自检（短检 / 长检 / 运输模式）**。 |
| **实时系统脉搏** | 实时 CPU 趋势曲线、内存与 ZFS ARC 缓存占比、活跃网卡吞吐速率；采用 2 分钟增量窗 `reporting.get_data`（单次流量节流 ~95%），支持 5 档可配置刷新频率，切后台自动停表省电。 |
| **3-2-1 数据保护** | 3-2-1 态势总览、大白话一键备份向导、定期快照、云同步（支持向导内联新建并实时验证网盘凭证）、加密去重 Restic 云备份、ZFS 本地/SSH 复制、Rsync 同步与 SSH 密钥链（一键生成 Ed25519 密钥对与主机指纹扫描）。 |
| **共享、账号与文件** | 四合一 SMB 共享空间向导、SMB 共享与 Share 级 ACL 编辑、真·父子折叠全部数据集树（含在线属性编辑与加密卷解锁/锁定）、时光机快照（安全克隆恢复与强确认回滚）、轻量文件浏览器（图片/文本预览、TOFU HTTPS 下载、64 KB 流式上传）、NFS 完整 CRUD、iSCSI/NVMe-oF 只读监控与完整本地用户/用户组管理（含 SSH 公钥与自定义 GID）。 |
| **应用与虚拟机** | 精选家用场景（Immich、Jellyfin、Tailscale/ZeroTier、qBittorrent、Syncthing、FileBrowser、OpenList）、570+ 官方应用市场（多组附加存储挂载、核显透传、升级对比与回滚）、带安全逃逸审计的通用 Docker Compose 导入器 + 可选社区商店、多容器实时日志流（`app.container_log_follow`）、**KVM 虚拟机管理**（系统预设、noVNC/SPICE 网页控制台、硬件设备管理、克隆与防删盘保护）及实验性 Incus 实例只读观测。 |
| **系统运维中枢** | **一键系统自动护航包**（单次 Dry-Run 批量落盘时区/NTP/HTTPS、月度 Scrub、全固态 Auto-TRIM 与定时 SMART）、一体化邮件通知与 USB **UPS** 断电保护、系统服务总控（SSH 公钥防锁死校验、SMB/NFS/FTP）、**60 秒两阶段防失联网络管理**与 `br0` 网桥向导、定时任务与开关机脚本、系统启动环境一键回滚、本机 RFC 6238 验证防锁死 2FA、TLS 证书与 ACME DNS-01 认证器及 API Key 管理。 |
| **安全底座与配置保险箱** | TOFU SHA-256 证书指纹锁定、生物识别应用锁（四层焦点/语义隔离，先解锁后重连）、系统钥匙串主密钥驱动的 **AES-256-GCM（`PDV2`）整机配置保险箱**（带索引 HMAC 防篡改与官方 `config.upload` 一键整机恢复）以及 **21 项高阶安全体检**（100% 站内原生直达闭环修复）。 |

---

## 下载与安装

请前往 [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases) 下载各平台预编译安装包与 `SHA256SUMS.txt` 校验文件：

| 平台 | 发布包 | 说明 |
| :--- | :--- | :--- |
| **Linux (x64)** | `pooldeck-*-linux-x64.tar.gz` | 解压后运行 `./pooldeck`（需 GTK 3 与 `libsecret`） |
| **Windows (x64)** | `pooldeck-*-windows-x64.zip` | 解压后直接运行 `pooldeck.exe` |
| **macOS** | `pooldeck-*-macos-*.zip` | 解压并将 `pooldeck.app` 拖入「应用程序」 |
| **Android (ARM64)** | `pooldeck-*-android-arm64-v8a.apk` | 现代 64 位安卓设备首选（R8 混淆优化，约 24 MB） |
| **Android (ARMv7)** | `pooldeck-*-android-armeabi-v7a.apk` | 较老的 32 位安卓设备兼容包（约 22 MB） |

> **系统要求**：需配合 **TrueNAS 25.04+（Fangtooth / Goldeye）或 26.x / 27.x / 28.x** 使用（依赖官方 JSON-RPC 2.0 WebSocket `/api/current` 接口；不支持 TrueNAS 24.10 及更早版本）。

---

## 快速上手

1. **零硬件即刻体验**：打开 PoolDeck 点击 **体验内置模拟 TrueNAS**，无需任何 NAS 设备或本地端口占用，即可在纯内存 TrueNAS 25.10 沙盒中完整体验所有界面与安全护栏。
2. **连接你的 TrueNAS**：
   - 从局域网自动发现列表点选设备，或点击「新建连接」输入局域网地址（支持自定义端口如 `192.168.1.50:8443` 及可选远程 VPN/域名自动切换）。
   - 首次连接核对并信任 SHA-256 证书指纹（TOFU）。
   - 建议先以 **只读巡检模式** 安心体检，需要修改配置时随时一键切换 **完整管理模式**。

---

## 从源码构建

需要 **Flutter 3.50.1+（Dart 3.14+）** 与 **JDK 21**（构建 Android 时需要）：

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_25_10_7_contracts_schema.json

# 本地运行
flutter run -d linux   # 或 windows / macos / android
```

Android 正式发布签名配置请参见 [docs/RELEASE_SIGNING.md](docs/RELEASE_SIGNING.md)。

---

## 赞助支持

PoolDeck 永久开源免费，无广告、无遥测、无云端绑定。如果这个项目帮你更轻松地管理 TrueNAS，欢迎通过 [爱发电](https://afdian.com/a/BeingNoAbility) 或页面顶部的 GitHub **Sponsor** 按钮请作者喝杯咖啡，支持项目持续维护与适配新版 TrueNAS。

---

## 开源协议与声明

本项目基于 **Apache License 2.0** 协议开源，详见 [LICENSE](LICENSE)。

TrueNAS 是 iXsystems, Inc. 的注册商标。PoolDeck 为独立开源客户端项目，与 iXsystems, Inc. 无官方隶属关系。
