<div align="center">

<img src="assets/branding/pooldeck_logo.svg" alt="PoolDeck Logo" width="108" height="108" />

# PoolDeck

**面向 TrueNAS 25.10+ 的开源本地直连全平台控制面板**

[English](README.md) · **简体中文**

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-0284C7.svg)](LICENSE)
[![TrueNAS 25.10+ / 27.x](https://img.shields.io/badge/TrueNAS-25.10%2B%20%2F%2027.x-0D9488.svg)](https://www.truenas.com/)
[![Platforms](https://img.shields.io/badge/Platforms-Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20Android-1E293B.svg)](https://github.com/BeingNoAbility/PoolDeck/releases)
[![CI](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml/badge.svg)](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml)
[![赞助支持 - 爱发电](https://img.shields.io/badge/%E8%B5%9E%E5%8A%A9%E6%94%AF%E6%8C%81-%E7%88%B1%E5%8F%91%E7%94%B5-946CE6.svg?logo=githubsponsors&logoColor=white)](https://afdian.com/a/BeingNoAbility)
[![赞助支持 - Ko-fi](https://img.shields.io/badge/%E8%B5%9E%E5%8A%A9%E6%94%AF%E6%8C%81-Ko--fi-FF5E5B.svg?logo=kofi&logoColor=white)](https://ko-fi.com/beingnoability)

<br />

<img src="docs/images/zh/desktop_overview.png" alt="PoolDeck 桌面端总览" width="100%" />

</div>

---

## 为什么选择 PoolDeck？

**PoolDeck** 是一款免费开源的 **Linux / Windows / macOS / Android** 全平台客户端，直接连向你的 TrueNAS 服务器——无需云账号、没有第三方中转，也不改动 TrueNAS 系统本身。

- **新手清爽，老手顺手**：日常家用可在大白话 **简洁模式** 下轻松搞定存储、共享与备份；随时一键切入 **专业模式**，掌控完整 ZFS、虚拟机、网络与系统运维。桌面端按 **`Ctrl/⌘ + K`** 即可从键盘直达任意存储池、共享、虚拟机或设置项。
- **信息清晰不臃肿**：总览页直观呈现全机硬盘健康点阵、实时 CPU/内存/网络曲线、活跃应用与 3-2-1 备份态势，顶栏随时呼出全局后台任务与系统告警；全仓默认折叠高密度卡片并按服务器记住展开偏好，盘位多、应用多也无需反复长划。
- **默认可管理，改动前先看清**：默认以 **管理模式** 登录即可直接配置；标准写入操作执行前均提供清晰预览，高危删除需要明确二次确认。需要安全巡检时，随时可在顶栏一键开启 **只读锁**，也完整兼容 TrueNAS 原生只读管理员账号。
- **在家出门无缝连**：支持局域网自动发现，离家自动切换你的远程 VPN 或自有域名（Tailscale / ZeroTier / WireGuard / DDNS）；安卓端支持 Tab 内左右滑动切栏与单手 5 栏导航。

---

## 界面预览

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_storage.png" alt="存储池与硬盘盘位" width="100%" />
      <p align="center"><sub><b>存储与盘位</b> — 存储池容量环、分介质温控预警与 S.M.A.R.T. 体检</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_protection.png" alt="3-2-1 数据保护中心" width="100%" />
      <p align="center"><sub><b>3-2-1 数据保护</b> — 定期快照、云同步、Restic、ZFS 复制与 Rsync</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_spaces.png" alt="家庭共享空间" width="100%" />
      <p align="center"><sub><b>共享空间与文件</b> — 成员权限管理、文件版本历史与轻量文件浏览</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_apps.png" alt="融合应用中心" width="100%" />
      <p align="center"><sub><b>应用中心</b> — 精选家用场景、570+ 官方应用、Compose 导入与实时日志</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/zh/desktop_virtualization.png" alt="独立虚拟化工作区" width="100%" />
      <p align="center"><sub><b>虚拟化</b> — KVM 虚拟机（网页控制台）与 TrueNAS 27.0 LXC 容器</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/zh/desktop_system_pro.png" alt="系统运维中枢" width="100%" />
      <p align="center"><sub><b>系统运维</b> — 系统服务、60 秒防失联网络、告警通知、UPS、2FA 与备份</sub></p>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/images/zh/desktop_command_palette.png" alt="Ctrl+K 全局速查" width="80%" />
  <br />
  <sub><b>全局速查（<code>Ctrl/⌘ + K</code>）</b> — 键盘直达存储池、共享、虚拟机、快捷命令与全部页面</sub>
</p>

<p align="center">
  <img src="docs/images/zh/mobile_showcase.png" alt="PoolDeck 安卓移动端预览" width="100%" />
  <br />
  <sub><b>安卓移动端</b> — 5 栏底部导航、Tab 内左右滑切栏、2 列紧凑盘位网与多机快速切换</sub>
</p>

---

## 核心功能一览

| 模块 | 你可以做什么 |
| :--- | :--- |
| **总览与系统脉搏** | 统一整机健康横幅、全机硬盘健康点阵、活跃应用/虚拟机与 3-2-1 保护态势、实时 CPU/三段式内存/网卡速率（可调刷新频率）、全局置顶 60 秒网络防失联倒计时条，以及统一 **活动中心**（告警与后台任务）。 |
| **存储与硬盘健康** | 建池与池生命周期（导入 / 扩容 / 加盘转镜像 / 安全导出）、按盘体区分温度阈值（机械盘 / SATA 固态 / NVMe）、原生 + 可选 **Scrutiny** S.M.A.R.T. 深度体检、序列号引导换盘、Scrub、Auto-TRIM 与定时 S.M.A.R.T. 自检。 |
| **共享空间与文件** | 一键建 SMB 共享空间、家庭成员/用户组权限管理、SMB 实时连接查看、**文件版本历史**（快照安全克隆与回滚）、轻量文件浏览与上传、NFS 与 iSCSI/NVMe-oF 监控，以及 TrueNAS 27.0 **WebShare**、**原生 S3** 与 **TrueSearch**。 |
| **3-2-1 数据保护** | 大白话引导配置定期快照、网盘云同步、加密去重 Restic 云备份、ZFS 本地/异机复制、Rsync 任务与 SSH 密钥。 |
| **应用与虚拟化** | 精选家用向导（Immich、Jellyfin、qBittorrent、Syncthing、Tailscale/ZeroTier、FileBrowser、OpenList）、570+ 官方目录应用、带安全检查的 Docker Compose 导入、多应用搜索筛选与实时日志、KVM 虚拟机及 TrueNAS 27.0 LXC 容器。 |
| **系统与安全** | 一键自动护航包、邮件告警与 UPS 保护、系统服务管理、60 秒防失联网络与 `br0` 网桥向导、定时任务与开机脚本、系统启动环境回滚、两步验证（2FA）、TLS/ACME 证书、21 项安全体检与加密整机配置保险箱。 |

---

## 下载与快速上手

前往 [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases) 下载对应平台安装包与 `SHA256SUMS.txt` 校验文件：

| 平台 | 发布包 | 说明 |
| :--- | :--- | :--- |
| **Linux (x64)** | `pooldeck-*-linux-x64.tar.gz` | 解压后运行 `./pooldeck`（需 GTK 3 与 `libsecret`） |
| **Windows (x64)** | `pooldeck-*-windows-x64.zip` | 解压后直接运行 `pooldeck.exe` |
| **macOS (Universal)** | `pooldeck-*-macos-universal.zip` | 将 `pooldeck.app` 拖入「应用程序」（兼容 Apple Silicon 与 Intel） |
| **Android (ARM64 / ARMv7)** | `pooldeck-*-android-*.apk` | 现代 64 位手机选 `arm64-v8a`，旧款 32 位设备选 `armeabi-v7a` |

> **系统要求**：推荐搭配 **TrueNAS 25.10 及以上版本（25.10 / 26.x / 27.x / 28.x）** 使用。更低版本若开放官方新接口仍可连接并显示升级提示，不支持的功能会自动隐藏或锁定。

### 两步开始使用
1. **无硬件零门槛试用**：打开应用后点击 **体验内置模拟 TrueNAS**，即可在本地模拟环境中完整体验所有页面与操作。
2. **连接你的 TrueNAS**：从局域网自动发现点选服务器（或手动填入地址、端口及可选远程地址），首次连接核对证书指纹后登录即可开始管理；可按需选择保存 API Key、系统钥匙串保存密码或仅本次会话，随时可从顶栏切换 **只读锁**。

---

## 技术实现与源码构建

<details>
<summary><b>技术架构与安全机制简述</b></summary>

- **官方直连与版本自适应**：完全基于 TrueNAS 官方 JSON-RPC 2.0 WebSocket 接口（`/api/current`），按服务端版本自动匹配 `25.10` / `27.0+` 协议方言，并在连接时比对 `core.get_methods` 实时 Schema，遇破坏性参数变更自动置灰加锁。
- **可审计的透明执行**：所有写入预览均支持展开查看底层 JSON-RPC 调用，采用类似 `jq` 的 2 空格缩进与 WCAG AA 浅/深色语法高亮展示，支持全屏放大与一键复制标准 JSON。
- **本地安全底座**：启动根层生物识别硬门禁、钥匙串凭据与 UI 偏好物理隔离（Fail-Closed）、SHA-256 证书指纹锁定（TOFU）、可选安卓防截屏开关、系统钥匙串主密钥驱动的 AES-256-GCM 配置保险箱（含 HMAC 索引校验），以及 TrueNAS 27.0 服务端只读降权（`privilege.become_readonly`）。
- **工程质量保障**：全仓覆盖 415+ 项自动化回归（安全 PoC / 单元 / 组件 / Golden / 网络混沌）、10 条零白名单 CI 架构守卫（`AG-01..AG-10`）、双版本官方 Schema 契约校验（`25.10.7` & `27.0.0`）与 53 项核心安全变异测试（100% 击杀率），详见 [ARCHITECTURE.md](ARCHITECTURE.md)。

</details>

从源码构建需准备 **Flutter 3.50.1+（Dart 3.14+）** 与 **JDK 21**（构建 Android 时需要）：

```bash
flutter pub get && flutter gen-l10n
flutter analyze && flutter test
flutter run -d linux                    # 或 windows / macos
flutter run -d android --flavor github  # 或 --flavor play
```

Android 多渠道签名与 Google Play 上架配置请参见 [docs/RELEASE_SIGNING.md](docs/RELEASE_SIGNING.md)，隐私承诺请参见 [PRIVACY.md](PRIVACY.md)。

---

## 赞助与协议

PoolDeck 基于 **Apache License 2.0** 协议免费开源（详见 [LICENSE](LICENSE)）。如果这个工具帮你省下了不少折腾 NAS 的时间，欢迎通过 [爱发电](https://afdian.com/a/BeingNoAbility)、[Ko-fi](https://ko-fi.com/beingnoability) 或页面顶部的 GitHub **Sponsor** 按钮请作者喝杯咖啡。

<sub>TrueNAS 是 iXsystems, Inc. 的注册商标。PoolDeck 为独立开源客户端项目，与 iXsystems, Inc. 无官方隶属关系。</sub>
