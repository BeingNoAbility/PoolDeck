# PoolDeck

[English](README.md) | **简体中文**

**PoolDeck** 是一款开源（Apache-2.0）、100% 纯本地运行、中英双语的跨平台控制台，专为 **官方原版 TrueNAS 25.04+ / 26.x / 27.x / 28.x** 打造。

它用温暖、清晰、大白话的个人云体验驾驭专业级 ZFS 与 TrueNAS —— **不修改 TrueNAS 系统的一行代码**，**无需任何云账号或中转服务器**，随时直吃官方更新。

---

## 为什么选择 PoolDeck？

- **零系统改动、100% 官方原版接口 & 运行时 API 兼容自动加锁**：全程仅通过 TrueNAS 官方 JSON-RPC 2.0 WebSocket 接口（`/api/current`）通信，不往 NAS 植入任何第三方脚本或守护进程。连接后仅在本地自动调用本机只读 `core.get_methods` 执行语义 Schema Diff（零静默外网请求）：新增返回值或可选入参保持绿灯不误杀；遇未来大版本破坏性写接口变更时，自动在传输层硬拦截并将界面对应按钮置灰加锁，同时附带一键跳转原版 TrueNAS WebUI 逃生入口。
- **100% 纯本地直连，零隐私泄露**：局域网支持 mDNS 自动发现与自签名 TLS 证书 **TOFU（SHA-256 指纹锁定）**，离家后自动无缝切换至你的专属远程地址（支持 Tailscale / ZeroTier / WireGuard / DDNS 或自定义端口域名）。无遥测、无云端绑定、冷启动零静默外网请求。
- **默认安全，凭据保存自主掌控**：首次登录默认提供 **只读巡检模式**（传输层硬锁拦截一切写 API、不生成 API Key），原生兼容 TrueNAS `READONLY_ADMIN` 只读账号；认证方式、权限模式与凭据保存彻底解耦（自由选择签发设备 API Key / 硬件钥匙串记住密码零写 NAS / 仅本次运行有效）；所有写入与高危操作前均提供清晰的 **执行前操作预览（Dry-Run）**。
- **简洁 / 专业双模式工作台 + 有存量自动显形 + `Ctrl/⌘ + K` 全局速查**：开箱默认清爽大白话 **简洁模式**（桌面精简 6 栏导航、移动端清晰分层「管理」页、每页底部仅保留 1 条可关闭静态轻引导，绝不做烦人跑马灯），同时坚守 **有存量自动显形（Smart Presence）** 铁律——只要实机已有虚拟机、NFS 或 Restic/ZFS 复制任务便自动带数量角标呈现，绝不向老用户藏掉正在运行的真实服务；随时按 **`Ctrl/⌘ + K`** 搜任意功能一键自动切模式直达，复杂 ACL 数据集自动受 **只读安全围栏** 保护。
- **三大「配一次、管三年」一键归一化向导**：**一键系统护航包** 合并时区/NTP/HTTPS、月度数据校验、全固态 Auto-TRIM 与定时硬盘体检于单次 Dry-Run；简洁模式 **通知与保护** 一屏搞定 3 步邮箱告警 + 显眼 **UPS 停电保护简卡**；**云端加密备份** 支持向导内联新建并实时验通网盘凭证。
- **原生全平台适配**：桌面端（**Linux / Windows / macOS**）高信息密度布局与移动端（**Android**）单手友好布局独立打磨，共用同一套协议与安全核心。

---

## 适合哪些用户？

| 使用场景 | PoolDeck 能为你解决什么 |
| :--- | :--- |
| **第一次折腾 NAS 的新手** | 通过「新手 0→1 三步开荒指南」，手把手完成建池、建家庭账号、建 SMB 共享空间、电脑一键挂载与发给家人的连接卡片。 |
| **习惯商业 NAS 的迁移用户** | 在享受 TrueNAS 与 ZFS 数据可靠性的同时，获得类似消费级个人云的可视化盘位、系统脉搏、防误删时光机、应用中心与轻量文件速览体验。 |
| **TrueNAS 老用户 / 管理员** | 先用只读模式零风险体检线上服务器；已有复杂 ACL 的企业/历史数据集会被自动紫锁保护，绝不会被应用向导或一键工具意外改权。 |

---

## 核心功能

### 存储管理、盘位体检与实时系统脉搏
- **一体化容量环、折叠硬盘盘位架与存储池全生命周期**：直观展示存储池健康度、容量占用与可折叠归属盘位（区分数据盘、关键元数据盘 `Special`、`L2ARC`、`SLOG`、`Spare`）、单盘温度、深度硬件体检弹窗（含 `disk.temperature_agg`/`disk.temperature_alerts` 24 小时温度区间、标称转速、支持通过 `disk.update` 编辑待机休眠/APM/盘位备注及关联告警）、一键在线 **Scrub 体检**、**定期 Scrub 计划 CRUD**（`pool.scrub.*`）、**SSD Auto-TRIM 开关**（`pool.update`），并完整覆盖 **导入已有 ZFS 存储池**（`pool.import_find/import_pool`）、**换盘后在线扩容**（`pool.expand`）、**单盘/镜像加盘转镜像**（`pool.attach`，含容量校验）、**ZFS 特性版本升级**（`pool.is_upgraded/upgrade`，带红色单向不可逆警示）与 **安全导出/断开池**（`pool.export`，默认保留数据且需输入池名强确认）。
- **傻瓜式建池向导**：自动按机械盘/固态盘介质隔离分组，清晰解释冗余容错方案，遇到混盘时自动给出零浪费最优建议，全 SSD/NVMe 池自动建议开启 Auto-TRIM，并支持二手旧盘快速擦除残留 ZFS 签名。
- **四步换盘向导**：严格通过 **硬盘序列号后 6 位** 精准锁定故障盘（无视重启后盘符漂移），自动过滤容量不足的替换盘，引导完成安全离线 → 拔插换盘 → 实时 ZFS 重建（Resilver）。
- **定时 S.M.A.R.T. 硬盘自检（短检 / 长检 / 运输模式）**：针对 TrueNAS 25.10+ 移除官方 S.M.A.R.T. 定时界面的痛点，严格基于官方 `cronjob.*` + 系统自带 `smartctl` / `lsblk` 恢复一等公民自检向导 —— 执行期按硬盘序列号动态解析盘符（100% 免疫重启盘符漂移）、运输模式/机械盘模式自动跳过 NVMe/USB 防报错刷屏、无缝识别 TrueNAS 25.10 升级迁移来的历史 S.M.A.R.T. 任务，并支持一键立即自检（`cronjob.run`）与直达应用市场安装 Scrutiny。
- **实时系统脉搏与双速可配置自动刷新**：实时呈现 CPU 趋势曲线、系统负载、内存与 ZFS ARC 缓存分层占比以及活跃网卡的实时上下行吞吐速率；支持 5 档持久化的双速自动刷新（实时 5s / 标准 15s / 节能 30s / 低频 60s / 仅手动），切后台自动停表省电、回前台即刻恢复同步。

### 独立 3-2-1 数据保护中心
- **3-2-1 保护态势总览 & 一键备份向导**：同屏总览本地定期快照、云端同步/加密备份与跨池/机间复制三道防线覆盖情况，内置大白话 **3-2-1 一键备份向导** 自动预填安全默认策略。
- **五大备份引擎全生命周期管理**：原生支持 **定期快照**（`pool.snapshottask.*`，编辑与手动立即触发）、**云同步**（`cloudsync.*`，支持 S3 / 阿里云 OSS / Backblaze B2 / WebDAV / SFTP / GCS、客户端上传加密、立即同步与中止）、**加密去重云备份 Restic**（`cloud_backup.*`）、**ZFS 跨池/异地复制**（`replication.*`，支持本机与 SSH 增量复制）及 **Rsync 文件同步**（`rsynctask.*`）。
- **云存储凭证与 SSH 密钥库**：支持云凭证连通性实时校验（`cloudsync.credentials.verify`）及 SSH Keychain 一键生成 Ed25519 密钥对与远端主机指纹扫描（`keychaincredential.*`）；全部密钥、加密密码与私钥在 Dry-Run 预览中自动脱敏为 `••••••`。

### 家庭共享空间、多协议共享、账号用户组与轻量文件浏览
- **四合一共享与账号视图（SMB / 数据集树 / NFS 与块存储 / 用户与用户组）**：
  - **SMB 共享**：扁平展示全部 SMB 共享（含子目录共享），新增 **现有 SMB 共享完整编辑**（启停、用途预设含 macOS 时间机器、关闭匿名访客、隐藏无权目录 ABE、Share 级 ACL 编辑，严禁覆盖受保护底层 ZFS 复杂 ACL）；
  - **全部数据集树**：真·父子嵌套折叠树（自动收纳 `ix-apps`/`.system`），支持在线编辑数据集属性（配额、压缩、Recordsize、atime/sync、备注）与 **ZFS 加密卷口令/密钥解锁与安全锁定**（`pool.dataset.unlock/lock`）；
  - **NFS 与块存储监控**：提供 **NFS 共享完整 CRUD**（内置局域网段快捷预设、全网暴露风险警示、专业 `maproot`/`mapall` 映射）及默认折叠的 **iSCSI / NVMe-oF 只读目标与实时活跃会话监控**；
  - **本地用户与用户组**：保留新手「快速添加家庭成员」的同时开放完整用户编辑（邮箱、**SSH 公钥绑定**直接闭环 SSH 防锁死校验、登录 Shell、辅助组、锁定与重置密码）及完整 **用户组 CRUD**（支持自定义 GID 对齐 Docker `PGID`）。
- **四合一共享空间向导**：一步完成隔离 ZFS 数据集创建、家庭成员读写/只读/隐藏权限矩阵（无损保留系统与应用 NFSv4 ACL）、SMB 共享发布、启动文件共享服务与开启每日快照。
- **发给家人的连接卡片 & 桌面一键挂载**：自动生成适合 Windows / macOS / 手机复制的共享连接说明，桌面端支持直接唤起系统文件管理器挂载 SMB。
- **防误删时光机**：支持定时快照档位、手动瞬时拍快照、零破坏 **安全克隆恢复**（可选同时挂载为临时 SMB 共享方便拷回文件）、高危强确认原地回滚与单条历史快照安全删除（`pool.snapshot.delete`）。
- **轻量文件浏览器**：内置目录钻取、在线看图与文本预览、TOFU HTTPS 单文件下载、新建文件夹与 ≤50 MB 文件上传；需要大文件传输或批量删改时一键桥接 FileBrowser 或 SMB 挂载卡片。

### 融合应用中心、容器实时日志与 KVM 虚拟机控制台
- **精选家用场景**：一站式引导配置 **Tailscale / ZeroTier**（零中转费安全远程回家）、**Immich / PhotoPrism**（私有家庭相册）、**Jellyfin**（家庭影院）、**qBittorrent**（下载工具）、**Syncthing**（支持「好友加密互备保险库」）、**FileBrowser** 与 **OpenList**。
- **TrueNAS 官方应用市场**：直接浏览与搜索全部 570+ 官方目录应用，相关性排序确保精准词（如 `jellyfin`）稳居第 1；100% 纯本地双语分类图标（零外网图床请求）；支持动态多组 **附加存储挂载**（可选只读直挂不改 ACL）、核显硬件转码开关、升级差异预览、版本回滚与一键转为自定义 Compose。
- **通用 Compose 导入器与可选社区源**：粘贴任意 `docker-compose.yml` 或按需订阅 `x-casaos` 社区商店（默认 0 启用外部源），自动完成路径/命名卷转换、TrueNAS 宿主机保留端口（`22/53/80/139/443/445/5353`）避让提醒与红黄分级安全体检。全部应用入口共享三层 **数据集写防线（`DatasetWritePolicy`）**，从前端选择器到仓库执行层严禁对受保护复杂 ACL 目录自动执行 `setacl`。
- **已装应用在线编辑与容器实时日志**：通过官方 `app.config` + `app.update` 支持只读安全透视已装应用配置、在线编辑自定义 Compose YAML（带安全体检与操作前预览）；原生接入 `app.container_log_follow` 实时查看多容器日志流、关键字过滤与一键复制排查。
- **KVM 虚拟机管理（`vm.*` / `vm.device.*`）与 25.10 实验性 Incus 实例只读观测**：顶部宿主机虚拟化能力条（KVM 就绪度、可用空闲内存与最大 vCPU）、双轨新建虚拟机向导（Home Assistant OS / Ubuntu / Windows 11 / OpenWrt 软路由预设，自动生成 MAC 并一步挂载 ZVOL/ISO/NIC/noVNC）、完整电源控制（启动/ACPI 优雅关机/重启/强行断电）、一键打开官方 **noVNC / SPICE 网页控制台**（`vm.get_display_web_uri`）、完整虚拟硬件设备增删改、克隆与防误删保护（默认 `zvols=false`，勾选删盘强制输入虚拟机名确认）；底部提供默认折叠的 **Incus 实例只读观测**（`virt.instance.query`，严禁写入）。

### 系统运维中枢：通知警报、系统服务、防失联网络、自动化与启动环境、2FA 与常规设置
- **一体化通知与警报中心**：顶部三步链路自检（发信 SMTP → 管理员收件邮箱 → 外部推送通道）一眼看清配置断点；内置 QQ/163/Gmail/Outlook 快捷 SMTP 预设与一键测试发信（`mail.send`），支持邮件 / Telegram / Slack / Mattermost 等外部推送通道增删改测（`alertservice.*`）与按告警类别静音/降频规则（`alertclasses.*`）。
- **系统服务总控台**：统一控制全部 TrueNAS 守护服务的启动、停止、重启与开机自启（`service.*`），内置 **UPS 断电保护**（常见品牌快捷筛选 + 驱动/端口选择）、**SSH 安全加固**（关闭密码登录前自动校验当前管理员 SSH 公钥防锁死）、**SMB 全局**、**NFS 全局** 与 **FTP** 双轨配置面板。
- **防失联网络管理（`interface.*` / `network.configuration.*` / `staticroute.*`）**：自动标注当前 PoolDeck 会话所在的管理网卡（`interface.websocket_interface`），支持 DHCP / 静态 IP / 别名 / MTU / 网桥 / VLAN 编辑，内置 **「虚拟机网桥 `br0` 一键向导」**（将物理网卡 IP 无损迁移至 `br0` 让虚拟机与宿主机互通），严格接入 TrueNAS **60 秒两阶段防失联提交状态机**（暂存草稿 → `interface.commit` 60 秒实时倒计时横幅 → 连通点击 `interface.checkin` 固化，失联自动回滚或一键 `interface.rollback`），并提供全局主机名/网关/快捷 DNS 预设（阿里/腾讯/Cloudflare/Google）与静态路由 CRUD。
- **高级自动化与系统启动环境（`cronjob.*` / `initshutdownscript.*` / `boot.environment.*`）**：支持定时任务完整 CRUD、大白话定时预设、立即测试执行（`cronjob.run`）及 stdout/stderr 静默开关；支持开机前/开机后/关机前脚本（内置 Wake-on-LAN / `vm.swappiness` 一键模板）；完整管理 **系统启动环境** 与启动盘 Scrub（`boot.get_state` / `boot.scrub`），支持升级翻车一键「设为下次启动（`activate`）」回滚、锁定防清理（`keep`）、克隆与防自毁删除（严格禁止删活动/下次启动/锁定环境）。
- **防锁死 2FA、TLS 证书与 ACME、本机 API 兼容矩阵、系统常规、NTP 与 API 密钥中心**：纯本地离线生成 2FA TOTP 二维码（`user.renew_2fa_secret`），强制通过本机 **RFC 6238 6 位动态口令核验**后方允许开启全局 2FA（`auth.twofactor.update`）；内置 **WebUI TLS 证书与 ACME DNS-01 认证器管理**（`certificate.*` / `acme.dns.authenticator.*`，查看到期倒计时、一键生成新自签名证书、切换活动证书、严禁删除活动 WebUI 证书、Cloudflare/Route53/OVH 认证器脱敏 CRUD）；内置 **本机 API 版本兼容性自检矩阵**（`core.get_methods`）；支持时区设置、**管理后台强制 HTTPS 跳转**（`system.general.*`）、NTP 服务器（`system.ntpserver.*`）与 **API Key 管理中心**（`api_key.*`）。

### 安全底座、配置保险箱与高阶体检
- **TOFU 证书锁 & 双重验证（2FA）**：支持 TrueNAS 默认自签名证书（含已过期内置自签名证书）的 SHA-256 指纹锁定与轮换对比告警，完整支持 TOTP 2FA 登录流程。
- **官方整机配置保险箱与一键恢复（`config.save` / `config.upload`）**：一键通过官方接口下载 TrueNAS 整机配置归档，含密钥备份自动使用本机系统钥匙串主密钥进行 **AES-256-GCM（`PDV2` + AAD）** 加密落盘；随时可解密导出至 U 盘（Android 走原生 SAF），亦支持直接从加密保险箱内存解密或本地 `.db`/`.tar` 文件通过 TOFU HTTPS `POST /_upload`（`config.upload`）整机恢复配置（强制输入主机名二次确认）。
- **4 大域 21 项高阶安全体检 & 100% 站内一键直达闭环**：惰性并发审计存储硬件、数据保护、账号网络安全（TLS 证书到期倒计时、HTTPS 强制跳转、告警推送通道、SMB 匿名暴露、NFS 无网段暴露、2FA、SSH 禁 Root/密钥加固）及应用/虚拟机/网卡降速运行态，采用双层折叠卡片与单行紧凑条展示、支持单项持久化「已知悉/忽略」，**全部 21 / 21 项检查（100%）支持点击直接跳转 PoolDeck 站内原生配置页闭环修复**；同时支持虚拟机、网卡、定时任务、启停脚本、NFS 共享与 Compose 镜像/端口的跨快照深度变动对比。

---

## 下载与安装

可直接前往 [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases) 下载对应平台的预编译安装包与 `SHA256SUMS.txt` 校验文件：

| 平台 | 发布包 | 说明 |
| :--- | :--- | :--- |
| **Linux (x64)** | `pooldeck-*-linux-x64.tar.gz` | 解压后运行 `./pooldeck`（需 GTK 3 与 `libsecret`） |
| **Windows (x64)** | `pooldeck-*-windows-x64.zip` | 解压后直接运行 `pooldeck.exe` |
| **macOS** | `pooldeck-*-macos.zip` | 解压并将 `pooldeck.app` 拖入「应用程序」 |
| **Android (ARM64)** | `pooldeck-*-android-arm64-v8a.apk` | 现代 64 位安卓设备首选（约 22 MB） |
| **Android (ARMv7)** | `pooldeck-*-android-armeabi-v7a.apk` | 较老的 32 位安卓设备兼容包（约 20 MB） |

> **系统要求**：需配合 **TrueNAS 25.04+（Fangtooth / Goldeye）或 26.x / 27.x / 28.x** 使用（依赖官方 JSON-RPC 2.0 WebSocket `/api/current` 接口，内置运行期 `core.get_methods` 兼容性自动加锁保护；不支持 TrueNAS 24.10 及更早版本）。

---

## 快速上手

1. **零硬件即刻体验**：打开 PoolDeck 点击 **体验内置模拟 TrueNAS**，即可在本地嵌入式 TrueNAS 25.10 沙盒中零风险体验全部页面、只读安全围栏、应用中心与防误删时光机。
2. **连接你自己的 TrueNAS**：
   - 从局域网自动发现列表点选设备，或点击「新建连接」输入局域网地址（完整支持自定义端口如 `192.168.1.50:8443` 以及可选远程 VPN/域名如 `nas.example.com:28443`），已登录状态可在顶栏一键切换或断开服务器。
   - 首次连接核对并信任 SHA-256 证书指纹（TOFU）。
   - 建议先以 **只读巡检** 模式安心浏览，需要建池、建空间或装应用时随时一键解锁为 **完整管理模式**。

---

## 从源码构建

需要 **Flutter 3.50+（Dart 3.14+）** 环境：

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_25_10_live_schema.json
dart run tool/api_contract_test/sync_official_api_matrix.dart --versions v25.10,v27.0,v27.1,v28.0

# 本地运行
flutter run -d linux   # 或 windows / macos / android

# 本地构建 Linux 便携包与 Android 分架构 APK（含 SHA256SUMS）
bash tool/release/build_release.sh v1.2.0
```

---

## 开源协议与声明

本项目基于 **Apache License 2.0** 协议开源，详见 [LICENSE](LICENSE)。

TrueNAS 是 iXsystems, Inc. 的注册商标。PoolDeck 为独立开源客户端项目，与 iXsystems, Inc. 无官方隶属关系。
