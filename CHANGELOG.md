# Changelog

All notable changes to **PoolDeck** are documented in this file.
Every GitHub Release automatically extracts its corresponding version section from this changelog.

---

## [v1.7.4] - 2026-12-31

### English
- Added zero-telemetry app version display and a manual-only "Check for Updates" button under Settings (GitHub channel only; never polls in the background), alongside broad security, biometric lock, and accessibility hardening ([`a4d45c1`](https://github.com/BeingNoAbility/PoolDeck/commit/a4d45c11aed7f8a8841d8cdee6516572783994ae)).
- Fixed `ZFS Scrub` getting stuck at 0% on screen, added universal "Run in Background" and readable failure details to progress dialogs, fixed sticky bottom notifications, and resolved a TrueNAS 27 issue where unlocking from Read-Only mode could trap full admins as read-only ([`33bcf69`](https://github.com/BeingNoAbility/PoolDeck/commit/33bcf6942c6bcee3e6c639c8949a436a3e1aabda), [`8a0e814`](https://github.com/BeingNoAbility/PoolDeck/commit/8a0e81409a6d35b40601c0b8bdc1cc1a54903591)).
- Made multi-server switching (`25.10 ↔ 27.0`) seamless and safe: fixed Virtualization and other tabs getting stuck loading after switching servers, kept your current server online when a switch or new login fails, stopped endless retries on revoked API keys with a one-tap "Update Credentials" button, preserved per-server read-only locks during switches, and added clearer certificate-change warnings with fingerprint copy ([`f1b06c9`](https://github.com/BeingNoAbility/PoolDeck/commit/f1b06c97a6fc058d517beb460752992b9520cb76), [`bf5519f`](https://github.com/BeingNoAbility/PoolDeck/commit/bf5519f5ba002d0ec397cf761e24829a8f9110ea)).
- Fixed TrueNAS 27 KVM VM network interface choices, localized LXC automatic bridge labels, restored accurate snapshot timestamps and newest-first ordering with ASCII-note guidance, prevented LXC containers from flickering during reconnects, and improved Linux one-click SMB mount fallback, Compose re-parsing, and Android Back navigation ([`bf5519f`](https://github.com/BeingNoAbility/PoolDeck/commit/bf5519f5ba002d0ec397cf761e24829a8f9110ea)).
- Polished mobile and desktop ergonomics: fixed Android landscape status-bar overlap and sidebar scrolling, replaced overlapping sheet scroll pills with non-obstructing cues and pinned Connect buttons with password reveal, made Marketplace admin passwords viewable/copyable and required mounts visible up front, auto-switched to Installed after Featured app installs, stripped raw HTML tags from drive alerts with natural disk ordering and clear offline/read-only banners, and expanded automated guardrails (`AG-26`/`AG-27`, 116 security mutations) ([`4d17040`](https://github.com/BeingNoAbility/PoolDeck/commit/4d1704080365c538eb2fd33f4d827a478d584c0e), [`2911473`](https://github.com/BeingNoAbility/PoolDeck/commit/291147342747bbef3c516a81cd5096c024b679ca), [`00c84cc`](https://github.com/BeingNoAbility/PoolDeck/commit/00c84cc5549550ea428a2ba1901a2ab3ecb049ff)).

### 简体中文
- 在设置与启动页新增零遥测的应用版本展示与纯手动「检查更新」入口（仅 GitHub 渠道可用、绝不后台联网），并同步完成全应用安全、生物识别与无障碍深度加固（[`a4d45c1`](https://github.com/BeingNoAbility/PoolDeck/commit/a4d45c11aed7f8a8841d8cdee6516572783994ae)）。
- 修复「立即校验 (Scrub)」弹窗永久卡死在 0% 的问题、为进度框补全「后台运行」与清晰失败原因、根治底部提示条常驻不消失，并彻底修复 TrueNAS 27 锁定只读后再解锁被误判为永久只读的阻断问题（[`33bcf69`](https://github.com/BeingNoAbility/PoolDeck/commit/33bcf6942c6bcee3e6c639c8949a436a3e1aabda)、[`8a0e814`](https://github.com/BeingNoAbility/PoolDeck/commit/8a0e81409a6d35b40601c0b8bdc1cc1a54903591)）。
- 全面加固多机与跨版本（`25.10 ↔ 27.0`）切换体验：根治切服后虚拟化等页面永久空白转圈、切机或输错密码失败不再踢出当前健康服务器或清空表单、API 密钥失效立刻止损并直出「更新凭据」、跨机切回保留当前会话只读锁，并为证书变更弹窗补齐风险提醒与一键复制指纹（[`f1b06c9`](https://github.com/BeingNoAbility/PoolDeck/commit/f1b06c97a6fc058d517beb460752992b9520cb76)、[`bf5519f`](https://github.com/BeingNoAbility/PoolDeck/commit/bf5519f5ba002d0ec397cf761e24829a8f9110ea)）。
- 修复 TrueNAS 27 新建 KVM 虚拟机网卡下拉错乱与 LXC 网桥原始 `[AUTO]` 展示、恢复 27.0 快照真实时间戳与最新置顶排序并提示英文备注规范、消除切后台重连时 LXC 容器短暂跳变，并优化 Linux 一键挂载降级提示、Compose 重新解析改名与 Android 非首页单按返回回总览（[`bf5519f`](https://github.com/BeingNoAbility/PoolDeck/commit/bf5519f5ba002d0ec397cf761e24829a8f9110ea)）。
- 全面打磨双端视觉与新手易用性：修复 Android 横屏状态栏重叠与侧栏滚动条、取消遮挡按钮的悬浮滚动气泡并将连接主按钮固定到底栏加配密码小眼睛、支持应用市场管理员密码查看/复制并外露必填目录挂载、精选装完自动切至「已装」防丢密码、清除硬盘告警中的原始 HTML 标签并统一盘符自然序与离线/只读状态显示，同时补齐 `AG-26`/`AG-27` 与 116 项变异测试守卫（[`4d17040`](https://github.com/BeingNoAbility/PoolDeck/commit/4d1704080365c538eb2fd33f4d827a478d584c0e)、[`2911473`](https://github.com/BeingNoAbility/PoolDeck/commit/291147342747bbef3c516a81cd5096c024b679ca)、[`00c84cc`](https://github.com/BeingNoAbility/PoolDeck/commit/00c84cc5549550ea428a2ba1901a2ab3ecb049ff)）。

---

## [v1.7.3] - 2026-12-25

### English
- Fixed App Marketplace categories getting cut off by letting all categories wrap with a clean `More (+N)` / `Collapse` toggle, and added desktop scroll arrows, mouse-wheel scrolling, and horizontal scrollbars across wide tabs, breadcrumbs, and Markdown blocks ([`7a706e8`](https://github.com/BeingNoAbility/PoolDeck/commit/7a706e80a293b5ff519208fb1f9e7c116cad904d)).
- Fixed disabled buttons, switches, chips, and menus across the app (including API Key delete and System Services autostart under read-only accounts) so unavailable actions are consistently muted gray instead of staying bright red or green ([`7a706e8`](https://github.com/BeingNoAbility/PoolDeck/commit/7a706e80a293b5ff519208fb1f9e7c116cad904d)).
- Fixed the Config Audit `Ignored` filter so tapping it cleanly shows only ignored checks, auto-expands them for one-tap restore, and returns to `All` after restoring the last item ([`7a706e8`](https://github.com/BeingNoAbility/PoolDeck/commit/7a706e80a293b5ff519208fb1f9e7c116cad904d)).
- Fixed Activity Center alert jumps so system update alerts open the Update Status sheet directly, replication/backup/cloud-sync alerts jump straight to and expand the exact task, and every alert clearly shows where it leads ([`7a706e8`](https://github.com/BeingNoAbility/PoolDeck/commit/7a706e80a293b5ff519208fb1f9e7c116cad904d)).
- Standardized app identifiers across all platforms and separated Android GitHub vs. Google Play channels so both editions can coexist on the same device (existing testers on older Android builds should uninstall the previous package before installing) ([`7be380f`](https://github.com/BeingNoAbility/PoolDeck/commit/7be380f7268721ba5311a7c1e75f52b4f64c2ca3)).
- Added a built-in Privacy Policy link under Settings, Android 15/16 full-screen edge-to-edge bottom-sheet spacing, predictive back support, and a themed monochrome launcher icon for Google Play readiness ([`7be380f`](https://github.com/BeingNoAbility/PoolDeck/commit/7be380f7268721ba5311a7c1e75f52b4f64c2ca3)).

### 简体中文
- 修复应用市场分类无法折行且看不到全部分类的问题，改为支持全部真实分类自动折行与「更多分类 (+N) / 收起」展开，并为宽标签栏、面包屑与 Markdown 代码块/表格补齐桌面端横向滚动箭头、滚轮横滚与滚动条（[`7a706e8`](https://github.com/BeingNoAbility/PoolDeck/commit/7a706e80a293b5ff519208fb1f9e7c116cad904d)）。
- 修复只读等受限账号下 API 密钥删除按钮仍亮红、系统服务开机自启仍亮绿等全应用禁用态配色不一致问题，所有不可用按钮与菜单项现均统一呈标准禁用灰（[`7a706e8`](https://github.com/BeingNoAbility/PoolDeck/commit/7a706e80a293b5ff519208fb1f9e7c116cad904d)）。
- 修复声明式配置审计点击「已忽略」无反应、仍显示全部检查项的问题，现可精准筛出已忽略项、自动展开并支持一键恢复检查（[`7a706e8`](https://github.com/BeingNoAbility/PoolDeck/commit/7a706e80a293b5ff519208fb1f9e7c116cad904d)）。
- 修复活动中心告警跳转偏差（如系统更新告警误跳应用页、复制成功告警只跳存储总页），现系统更新告警直开更新状态弹窗，复制/快照/云同步等任务告警直达并自动展开对应任务，同时明确展示每条告警的跳转目标（[`7a706e8`](https://github.com/BeingNoAbility/PoolDeck/commit/7a706e80a293b5ff519208fb1f9e7c116cad904d)）。
- 统一全平台应用标识并拆分 Android GitHub 直装版与 Google Play 渠道，两版可在同一台手机并存互不覆盖（旧包名测试机本次需先卸载旧版再安装）（[`7be380f`](https://github.com/BeingNoAbility/PoolDeck/commit/7be380f7268721ba5311a7c1e75f52b4f64c2ca3)）。
- 在设置页新增公开隐私政策入口，并补齐 Android 15/16 全面屏底部弹窗避让、预测性返回与自适应单色主题图标以适配 Google Play 上架要求（[`7be380f`](https://github.com/BeingNoAbility/PoolDeck/commit/7be380f7268721ba5311a7c1e75f52b4f64c2ca3)）。

---

## [v1.7.2] - 2026-12-19

### English
- Fixed read-only and delegated-role permission mismatches across the app (including Shared Spaces user access controls and Command Palette unlock) so buttons accurately reflect TrueNAS permissions and explain why an action is locked ([`c60fd61`](https://github.com/BeingNoAbility/PoolDeck/commit/c60fd611fb17fcaea3e05325183af11b7dbb1f78)).
- Fixed the Overview System Update card in read-only and up-to-date sessions so tapping it opens a dedicated update status sheet with official release notes and a safe re-check action instead of redirecting to the System page ([`c60fd61`](https://github.com/BeingNoAbility/PoolDeck/commit/c60fd611fb17fcaea3e05325183af11b7dbb1f78)).
- Added clean, safe Markdown rendering with clickable links, tables, checklists, and text selection for System Update release notes, App Upgrade changelogs, and `.md`/`.markdown` files in the File Browser (with a quick Rendered/Raw Source toggle) ([`c60fd61`](https://github.com/BeingNoAbility/PoolDeck/commit/c60fd611fb17fcaea3e05325183af11b7dbb1f78)).

### 简体中文
- 统一并修复全应用在服务端只读与分权账号下的权限判定不一致问题（含共享空间用户访问权限与命令面板解锁），按钮状态准确匹配 TrueNAS 实际权限并清晰告知锁定原因（[`c60fd61`](https://github.com/BeingNoAbility/PoolDeck/commit/c60fd611fb17fcaea3e05325183af11b7dbb1f78)）。
- 修复只读账号或已是最新版时点击总览「系统更新」误跳至系统页的问题，改为弹出专属系统更新状态面板，随时查看版本、官方发行说明并安全重新检查更新（[`c60fd61`](https://github.com/BeingNoAbility/PoolDeck/commit/c60fd611fb17fcaea3e05325183af11b7dbb1f78)）。
- 为系统更新发行说明、应用升级变更日志及文件浏览器 `.md` / `.markdown` 预览新增安全 Markdown 排版渲染（支持标题、表格、勾选清单、可选复制、安全外链及「渲染预览 / 源码」一键切换）（[`c60fd61`](https://github.com/BeingNoAbility/PoolDeck/commit/c60fd611fb17fcaea3e05325183af11b7dbb1f78)）。

---

## [v1.7.1] - 2026-12-19

### English
- Replaced the static 3-step install guide with a skippable, step-by-step first-launch Q&A wizard that lets newcomers choose between connecting an existing TrueNAS (Read-Only or Full Control + Simple or Pro layout, with automatic LAN discovery), trying the built-in Demo NAS in one tap, or opening up-to-date official downloads, docs, and video tutorial search ([`3d02141`](https://github.com/BeingNoAbility/PoolDeck/commit/3d021412d801a3ca85cb312d2edc4e9b59418238)).
- Cleaned up the connection screen for returning users by hiding install-guide clutter once servers are saved, and improved cold-start stability so early preference toggles and Demo launches never flash or overwrite settings ([`3d02141`](https://github.com/BeingNoAbility/PoolDeck/commit/3d021412d801a3ca85cb312d2edc4e9b59418238)).

### 简体中文
- 将静态「3 步安装指南」升级为可随时跳过的分步式首启问答引导：按当前状态智能分流至连接已有 TrueNAS（依次选定只读/管理与大白话/专业风格，随后自动扫描局域网）、一键进入内置模拟机体验，或直达官方镜像下载、官方文档与最新视频教程搜索（[`3d02141`](https://github.com/BeingNoAbility/PoolDeck/commit/3d021412d801a3ca85cb312d2edc4e9b59418238)）。
- 精简老用户连接页视觉干扰（已保存服务器后不再展示安装指引），并优化冷启动偏好初始化与模拟机启动流程，杜绝界面闪烁、重复点击与设置被覆盖（[`3d02141`](https://github.com/BeingNoAbility/PoolDeck/commit/3d021412d801a3ca85cb312d2edc4e9b59418238)）。

---

## [v1.7.0] - 2026-12-19

### English
- Fixed real-world reliability issues including TrueNAS 27.0 two-factor (TOTP) login, community-train official app installs & removals, ZeroTier startup status, Keychain-unavailable certificate recovery, manual disconnect re-triggering launch auto-reconnect, obfuscated Android error messages, and Windows Config Vault file updates ([`5f86491`](https://github.com/BeingNoAbility/PoolDeck/commit/5f86491ec246094940fd7af9697d4c56fd9e0cb4), [`9d13cd2`](https://github.com/BeingNoAbility/PoolDeck/commit/9d13cd2cee0f260771f1175d18e5a097b180b08a)).
- Hardened cross-platform security with mandatory Config Vault integrity checks, owner-only direct backup exports, external store DNS-rebinding SSRF blocking, Docker Compose escape protection, stricter Dry-Run secret redaction, and reliable read-only & 60-second anti-lockout controls on mobile ([`5f86491`](https://github.com/BeingNoAbility/PoolDeck/commit/5f86491ec246094940fd7af9697d4c56fd9e0cb4)).
- Eliminated duplicate background job triggers on theme/screen changes, fixed dark-mode contrast and narrow-screen layout overflows, improved Scrutiny drive health recovery on flaky Wi-Fi, and polished bilingual copy across all views ([`5f86491`](https://github.com/BeingNoAbility/PoolDeck/commit/5f86491ec246094940fd7af9697d4c56fd9e0cb4)).
- Streamlined the internal architecture with unified command execution, cleaner modular structure, Dart AST quality gates (`AG-01..AG-23`), and 82 security mutation checks at a 100% kill rate ([`5f86491`](https://github.com/BeingNoAbility/PoolDeck/commit/5f86491ec246094940fd7af9697d4c56fd9e0cb4), [`17b5be8`](https://github.com/BeingNoAbility/PoolDeck/commit/17b5be878e2dc0eb4d456602199bec0b764c227e)).

### 简体中文
- 修复多项实机高频与高版本问题：TrueNAS 27.0 双因素（TOTP）登录、`community` 官方应用安装与卸载、ZeroTier 启动状态、系统钥匙串不可用时的证书临时恢复、手动断开后又触发启动自动重连、Android 正式包错误提示可读性，以及 Windows 配置保险箱的可靠读写更新（[`5f86491`](https://github.com/BeingNoAbility/PoolDeck/commit/5f86491ec246094940fd7af9697d4c56fd9e0cb4)、[`9d13cd2`](https://github.com/BeingNoAbility/PoolDeck/commit/9d13cd2cee0f260771f1175d18e5a097b180b08a)）。
- 全面加固跨平台本地与网络安全：强制配置保险箱完整性校验与仅属主加密导出、阻断外部应用商店 DNS 重绑定 SSRF、补全 Docker Compose 容器逃逸防护、扩大干跑预览密钥脱敏范围，并补齐移动端网络页 60 秒防失联确认条（[`5f86491`](https://github.com/BeingNoAbility/PoolDeck/commit/5f86491ec246094940fd7af9697d4c56fd9e0cb4)）。
- 根治切主题/转屏重复触发破坏性任务、修复暗黑模式关键按钮对比度与窄屏大字号溢出、增强移动 Wi-Fi 下 Scrutiny 单盘体检失败自动重试，并全面统一双语提示与危险操作确认体验（[`5f86491`](https://github.com/BeingNoAbility/PoolDeck/commit/5f86491ec246094940fd7af9697d4c56fd9e0cb4)）。
- 完成极简架构减重与工程门禁升级：收敛单一命令与交互执行管道、精简模块分层并接入纯 Dart AST 架构守卫（`AG-01..AG-23`）与 82 项安全变异测试（100% 击杀率）（[`5f86491`](https://github.com/BeingNoAbility/PoolDeck/commit/5f86491ec246094940fd7af9697d4c56fd9e0cb4)、[`17b5be8`](https://github.com/BeingNoAbility/PoolDeck/commit/17b5be878e2dc0eb4d456602199bec0b764c227e)）。

---

## [v1.6.0] - 2026-12-15

### English
- Hardened local security with a root-level biometric lock barrier, fail-closed OS keychain handling, stricter Docker Compose host-path & external app store ZIP/SSRF protection, accurate scheduled S.M.A.R.T. self-test reporting, and full IPv6 endpoint handling ([`019e6a8`](https://github.com/BeingNoAbility/PoolDeck/commit/019e6a8ae3976cc207e99d79b16c6716d7904c36)).
- Unified whole-NAS health alerts across Overview, Storage Pools, and Drive Bays with media-aware HDD/SSD/NVMe thermal thresholds, automatic Scrutiny background hydration without manual taps, and a unified Activity Center plus persistent 60-second anti-lockout network bar ([`019e6a8`](https://github.com/BeingNoAbility/PoolDeck/commit/019e6a8ae3976cc207e99d79b16c6716d7904c36)).
- Refined mobile and desktop ergonomics with single-line swipeable tabs, WCAG AA light/dark contrast, zero truncation across narrow viewports and sidebars, and unified bilingual localization ([`019e6a8`](https://github.com/BeingNoAbility/PoolDeck/commit/019e6a8ae3976cc207e99d79b16c6716d7904c36), [`8da3b20`](https://github.com/BeingNoAbility/PoolDeck/commit/8da3b20a8593fb0bfaee6e7b6ee37fe5290ca782)).
- Added permanent CI architecture & localization guardrails (`AG-01..AG-11`), expanded security mutation testing to 53 checks (100% kill rate), and refreshed the bilingual READMEs and Demo screenshots ([`274b5b4`](https://github.com/BeingNoAbility/PoolDeck/commit/274b5b4ac5530dc0d7389ba3318cb5c41e2617b1), [`8da3b20`](https://github.com/BeingNoAbility/PoolDeck/commit/8da3b20a8593fb0bfaee6e7b6ee37fe5290ca782)).

### 简体中文
- 全面升级本地零信任安全防护：生物识别锁定在根路由层彻底隔绝业务与凭据读取，系统钥匙串异常严格保守降级，强化 Docker Compose 主机路径与外部商店 ZIP 炸弹/SSRF 防护、定时 S.M.A.R.T. 真实路径与退出码回传，并修复 IPv6 地址解析（[`019e6a8`](https://github.com/BeingNoAbility/PoolDeck/commit/019e6a8ae3976cc207e99d79b16c6716d7904c36)）。
- 统一总览、存储池与盘位间的整机健康状态源，支持机械盘/固态/NVMe 分介质温控阈值与 Scrutiny 后台自动全量拉齐（无需手动点入），并新增「统一活动中心（告警 + 后台任务）」与全局置顶 60 秒网络防失联确认条（[`019e6a8`](https://github.com/BeingNoAbility/PoolDeck/commit/019e6a8ae3976cc207e99d79b16c6716d7904c36)）。
- 细化桌面与移动端界面体验：单行手势切栏、明暗双色 WCAG AA 对比度达标、消除桌面侧栏与移动端窄屏截断溢出，并完成全应用标准 ARB 双语国际化与语义复用校验（[`019e6a8`](https://github.com/BeingNoAbility/PoolDeck/commit/019e6a8ae3976cc207e99d79b16c6716d7904c36)、[`8da3b20`](https://github.com/BeingNoAbility/PoolDeck/commit/8da3b20a8593fb0bfaee6e7b6ee37fe5290ca782)）。
- 引入零例外 CI 架构与翻译门禁（`AG-01..AG-11`）与 53 项安全变异测试（100% 击杀率），并精简重写双语 README 与刷新全套演示截图（[`274b5b4`](https://github.com/BeingNoAbility/PoolDeck/commit/274b5b4ac5530dc0d7389ba3318cb5c41e2617b1)、[`8da3b20`](https://github.com/BeingNoAbility/PoolDeck/commit/8da3b20a8593fb0bfaee6e7b6ee37fe5290ca782)）。

---

## [v1.5.1] - 2026-12-15

### English
- Fixed Scrutiny drive health integration so NVMe drives show accurate spare capacity without false red alerts, SMART warning details and card colors refresh automatically on connect, and saved Scrutiny endpoints persist reliably across reconnects and read-only accounts ([`b6a471d`](https://github.com/BeingNoAbility/PoolDeck/commit/b6a471d8a6d776ff2e397fcf0438da7954a5fffd)).
- Added horizontal swipe switching for mobile sub-tabs (Storage, Shares, Apps), compact 2-column drive bay grids, default-collapsed high-density cards with per-server fold memory and app search/filter bars, plus a richer Desktop Overview with a Drive Health Matrix and Active Workloads & 3-2-1 Protection card ([`329d81f`](https://github.com/BeingNoAbility/PoolDeck/commit/329d81fa8f9048d22f1da3b8bddf7dd0bed0c046)).
- Upgraded underlying operation previews and official app config viewers with `jq`-style 2-space indentation, light/dark syntax highlighting, and one-click JSON copy ([`af26997`](https://github.com/BeingNoAbility/PoolDeck/commit/af2699766586d8a2eea28cc59b5771db312734c4)).

### 简体中文
- 修复 Scrutiny 硬盘体检集成：消除 NVMe 可用冗余块 0% 误报红警，关联后后台自动刷新全部异常属性与盘位卡片配色，并彻底解决只读账号下断线/切后台重连丢失已保存 Scrutiny 地址的问题（[`b6a471d`](https://github.com/BeingNoAbility/PoolDeck/commit/b6a471d8a6d776ff2e397fcf0438da7954a5fffd)）。
- 新增移动端存储/共享/应用 Tab 内左右滑动切栏、2 列紧凑盘位网格（一屏总览 6–8 盘）、全仓默认折叠高密度卡片与按服务器记忆折叠状态、多应用搜索/状态筛选栏，并在桌面总览左栏补齐「全机硬盘健康点阵」与「活跃工作负载与 3-2-1 保护」卡片（[`329d81f`](https://github.com/BeingNoAbility/PoolDeck/commit/329d81fa8f9048d22f1da3b8bddf7dd0bed0c046)）。
- 底层操作预览与官方应用只读配置升级为类似 `jq` 的 2 空格缩进与浅/深色语法高亮代码块，支持单步与整批一键复制标准 JSON（[`af26997`](https://github.com/BeingNoAbility/PoolDeck/commit/af2699766586d8a2eea28cc59b5771db312734c4)）。

---

## [v1.5.0] - 2026-12-15

### English
- Added full support for TrueNAS 27.0+ with automatic version adaptation, native disk health telemetry, live SMB sessions, fast background resume, and a guided first-launch setup experience ([`491b530`](https://github.com/BeingNoAbility/PoolDeck/commit/491b5306d7711c85639a10da650586241f92364e)).
- Added native management for TrueNAS 27.0 WebShare (with AI MCP controls), Native S3 buckets & access keys, TrueSearch file search, LXC system containers, and optional Scrutiny S.M.A.R.T. health fusion ([`b216b5d`](https://github.com/BeingNoAbility/PoolDeck/commit/b216b5d9fe23aae2445adba1cec558a4442bf0a0)).
- Redesigned desktop and mobile navigation with a dedicated Virtualization workspace, 5-tab mobile layout, persistent global Jobs & Alerts drawers, keyboard-driven live asset search (`Ctrl/⌘ + K`), and 3-tier risk-graded execution previews ([`45365e2`](https://github.com/BeingNoAbility/PoolDeck/commit/45365e2cecdb2ace93a945063712be7826970775)).
- Updated system service controls for TrueNAS 25.10+ and refined in-app copy with clear upgrade notices for older TrueNAS releases ([`e4eaab7`](https://github.com/BeingNoAbility/PoolDeck/commit/e4eaab7d1a164b3a7fc62bcda729411411c8f04e), [`40e475d`](https://github.com/BeingNoAbility/PoolDeck/commit/40e475dc356ffd93bef8eeeb88a9b42e197cfa30)).
- Hardened API parity against the official TrueNAS WebUI across 25.10 and 27.0 so everyday storage, sharing, apps, virtualization, and network operations behave consistently ([`f48147c`](https://github.com/BeingNoAbility/PoolDeck/commit/f48147cc287e1bd12e73638bd6cf05869da29372)).
- Fixed a rendering error in the global Alerts drawer when active alerts are present and ensured TrueNAS 27.0 WebShare AI MCP and Native S3 bucket settings save reliably ([`2c4aa7d`](https://github.com/BeingNoAbility/PoolDeck/commit/2c4aa7dc839cb87833d73a6fc9fe282be4d30e09)).

### 简体中文
- 正式支持 TrueNAS 27.0+ 并按版本自动适配接口，新增无需外装插件的原生硬盘健康评估、SMB 实时连接查看、移动端切后台无感快连及首次启动欢迎向导（[`491b530`](https://github.com/BeingNoAbility/PoolDeck/commit/491b5306d7711c85639a10da650586241f92364e)）。
- 新增 TrueNAS 27.0 原生生态支持（WebShare 浏览器共享与 AI MCP 设置、原生 S3 存储桶与密钥、TrueSearch 秒搜文件、LXC 系统容器）及可选 Scrutiny S.M.A.R.T. 深度硬盘体检融合（[`b216b5d`](https://github.com/BeingNoAbility/PoolDeck/commit/b216b5d9fe23aae2445adba1cec558a4442bf0a0)）。
- 全面重构桌面与移动端交互架构：新增独立「虚拟化」导航、移动端 5 栏底部导航与独立存储页、全局后台任务/告警抽屉、键盘直达实时资产的 `Ctrl/⌘ + K` 速查及三级风险分级执行预览（[`45365e2`](https://github.com/BeingNoAbility/PoolDeck/commit/45365e2cecdb2ace93a945063712be7826970775)）。
- 升级系统服务启停与重启控制以全面适配 TrueNAS 25.10+，并优化全端文案与低版本 TrueNAS 友好升级提示（[`e4eaab7`](https://github.com/BeingNoAbility/PoolDeck/commit/e4eaab7d1a164b3a7fc62bcda729411411c8f04e)、[`40e475d`](https://github.com/BeingNoAbility/PoolDeck/commit/40e475dc356ffd93bef8eeeb88a9b42e197cfa30)）。
- 全面对照 TrueNAS 官方 WebUI 校验 25.10 与 27.0 协议行为，确保日常存储、共享、应用、虚拟化与网络操作结果稳定一致（[`f48147c`](https://github.com/BeingNoAbility/PoolDeck/commit/f48147cc287e1bd12e73638bd6cf05869da29372)）。
- 修复存在活跃告警时打开全局告警抽屉的渲染异常，并确保 TrueNAS 27.0 开启 WebShare AI MCP 与新建原生 S3 存储桶时稳定保存（[`2c4aa7d`](https://github.com/BeingNoAbility/PoolDeck/commit/2c4aa7dc839cb87833d73a6fc9fe282be4d30e09)）。

---

## [v1.2.5] - 2026-12-10

### English
- Added support for editing already-saved TrueNAS server connection profiles (name, LAN/remote address & port, TLS, default access mode, username, and stored credentials) without deleting and re-adding ([`e6dd794`](https://github.com/BeingNoAbility/PoolDeck/commit/e6dd794862da9969a1baf33c824593e650a77f6b)).
- Fixed Docker Compose validation so apps starting directly with `include:` (without inline `services:`) can be inspected, edited, and deployed cleanly ([`d524acb`](https://github.com/BeingNoAbility/PoolDeck/commit/d524acb0cb1bb1bae04534a379817186b0f25127)).
- Improved community App Center Compose compatibility (auto-remapping `<1024` ports, preventing container name collisions, resolving built-in variables & alerting on custom placeholders) and completed category localization ([`1c0471e`](https://github.com/BeingNoAbility/PoolDeck/commit/1c0471ea60949b9e51d167f1a519fc6c7209a605)).

### 简体中文
- 支持直接编辑已保存的 TrueNAS 服务器连接信息（名称、局域网/远程地址与端口、HTTPS/TLS、默认只读/管理模式、用户名及钥匙串凭据），无需删掉重加（[`e6dd794`](https://github.com/BeingNoAbility/PoolDeck/commit/e6dd794862da9969a1baf33c824593e650a77f6b)）。
- 修复直接以 `include:` 开头（无内联 `services:`）的 Docker Compose 应用编辑与导入报错问题（[`d524acb`](https://github.com/BeingNoAbility/PoolDeck/commit/d524acb0cb1bb1bae04534a379817186b0f25127)）。
- 优化社区应用商店模板一键适配兼容性（自动避让 `<1024` 特权端口、消除容器重名冲突、自动解析内置变量并提醒需手填的自定义占位符），同时补齐中文分类展示（[`1c0471e`](https://github.com/BeingNoAbility/PoolDeck/commit/1c0471ea60949b9e51d167f1a519fc6c7209a605)）。

---

## [v1.2.4] - 2026-12-10

### English
- Fixed CasaOS AppStore archive-size errors and replaced the offline BigBearCasaOS source with 4 fast, verified community presets (CasaOS, LinuxServer.io, AppStore Play, Coolstore) and smoother background syncing ([`b52184d`](https://github.com/BeingNoAbility/PoolDeck/commit/b52184d64d01e5e21061c643712c95cb0bd7b3b3)).
- Strengthened Config Vault backup encryption and signature checks while removing internal legacy compatibility code ([`3f416c5`](https://github.com/BeingNoAbility/PoolDeck/commit/3f416c542e69ada102148c497de506388b228af8)).

### 简体中文
- 修复社区应用商店下载超限与失效源 404 问题，内置 4 个活跃轻量社区源（CasaOS、LinuxServer.io、AppStore Play、Coolstore）并优化后台解析流畅度（[`b52184d`](https://github.com/BeingNoAbility/PoolDeck/commit/b52184d64d01e5e21061c643712c95cb0bd7b3b3)）。
- 强化配置保险箱加密备份与完整性校验，并清理内部历史兼容冗余代码（[`3f416c5`](https://github.com/BeingNoAbility/PoolDeck/commit/3f416c542e69ada102148c497de506388b228af8)）。

---

## [v1.2.3] - 2026-12-10

### English

#### Fixed
- **Accurate 3-Way Memory Distribution Bar (System/Apps · ZFS ARC · Free)**: Fixed ZFS ARC double-counting in `SystemPulseCard` where TrueNAS SCALE's `total - available` already includes ZFS ARC cache, which previously inflated System/Apps and squeezed Free RAM to 0%. `SystemMetricsPulseDto.resolveMemoryBreakdown` now splits RAM into three mutually-exclusive slices matching TrueNAS SCALE's official dashboard (`System/Apps = total - free - arc`, `ZFS ARC`, and `Free`, always summing to 100%) with safe clamping against minor RRD timestamp skew.
- **Complete 3-Category Memory Legend & Consistent Incremental Pulse Updates**: Added the `Free` (`空闲`) legend entry alongside `System/Apps` (`系统/应用`) and `ZFS ARC` with consistent 1-decimal GiB formatting, and ensured `hasLiveCharts`, `withSystemInfo`, and `mergeIncremental` keep `memAvailableBytes` and `memUsedBytes` synchronized across 2-minute incremental pulse refreshes.

### 简体中文

#### 修复与改进
- **修复内存分布条比例失真（系统/应用 · ZFS ARC · 空闲三段精准拆分）**：修复 TrueNAS SCALE 上 `总内存 - 可用内存` 已包含 ZFS ARC 导致的重复计算问题（此前会把 ZFS ARC 叠算进「系统/应用」，并将「空闲」挤压为 0%）。现通过 `SystemMetricsPulseDto.resolveMemoryBreakdown` 按 TrueNAS 官方仪表盘公式互斥拆分为「系统/应用（`总内存 - 空闲 - ZFS ARC`）」、「ZFS ARC」与「空闲」三段，比例总和恒为 100%，并对 RRD 采样微小时间差做安全钳位。
- **补全「空闲」图例与增量刷新一致性**：图例完整展示三类内存（统一保留 1 位小数 GiB），并同步修复并行加载与 2 分钟增量刷新（`withSystemInfo` / `mergeIncremental`）期间可用内存与已用内存字段的一致性。

---

## [v1.2.2] - 2026-12-10

### English

#### Fixed
- **RBAC-Aware API Compatibility Guard (`READONLY_ADMIN` / Restricted Accounts)**: TrueNAS `core.get_methods` filters methods by the authenticated user's RBAC roles. PoolDeck now classifies write RPCs omitted by non-`FULL_ADMIN` accounts as **RBAC Restricted** rather than falsely flagging them as version incompatibilities or showing red API-drift lock banners across the UI, while still strictly checking all exposed methods and required read RPCs for real schema drift.
- **Per-Scope API Compatibility Cache Isolation**: Versioned API compatibility cache keys (`v2-<full_admin|rbac_restricted>-...`) now isolate `FULL_ADMIN` and `READONLY_ADMIN` sessions and automatically invalidate any older `v1.2.1` cache files so restricted sessions can never poison Full Admin logins.
- **Mobile Top Bar Narrow-Screen Overflow**: Compacted `ReadOnlyModePill` labels/padding and added a `LayoutBuilder` width guard in `MobileShell` so narrow phones under server-enforced Read-Only accounts render with zero `RenderFlex` overflow.
- **VM Web Console Error Clarity**: `vm.get_display_web_uri` now parses both flat and nested TrueNAS 25.10 response formats and surfaces TrueNAS's actual diagnostic reason (e.g., `"Web display is not configured"`) when a VM has no web display enabled.

### 简体中文

#### 修复与改进
- **修复只读管理员账号下 API 兼容性误报「64 项不兼容」**：TrueNAS 的 `core.get_methods` 会按登录账号的 RBAC 角色过滤接口。现已引入 `rbacRestricted`（权限未开放）一等状态，区分「只读账号权限隐藏」与「TrueNAS 版本接口不兼容」，彻底消除只读账号下的红色误锁横幅；同时对所有已暴露接口和必选只读接口仍保持严格 Schema 漂移校验。
- **修复 API 兼容缓存跨权限域串用隐患**：缓存指纹升级为 `v2-<full_admin|rbac_restricted>-...`，自动作废 `v1.2.1` 旧缓存并彻底隔离完整管理员与只读账号缓存，杜绝先登录只读账号污染管理员会话。
- **修复移动端只读账号顶栏微像素溢出**：精简紧凑态只读徽章文案与内边距，并在 `MobileShell` 顶栏增加 `LayoutBuilder` 宽度自适应保护，窄屏手机下零溢出。
- **透出虚拟机 Web 控制台真实错误信息**：兼容 TrueNAS 25.10 `vm.get_display_web_uri` 扁平/嵌套双返回格式，当虚拟机未启用 Web DISPLAY 时直接提示 TrueNAS 原始诊断信息。

---

## [v1.2.1] - 2026-12-10

### English

#### Highlights
- **New Brand Identity & Bilingual README**: Refreshed PoolDeck vector logo across in-app UI, Android Adaptive Icons, iOS, macOS, Windows multi-res `.ico`, and Linux GTK window icons, paired with freshly captured desktop & mobile screenshots.
- **GA Security & Signing Hardening**: Android Release builds enforce fail-fast production signing + R8 minification/obfuscation + `apksigner` verification rejecting debug certs; 4-layer biometric lock screen isolation (`Offstage + ExcludeFocus + ExcludeSemantics + AbsorbPointer`) with unlock-before-reconnect; HMAC-protected AES-256-GCM Config Vault index + integrity check on restore; expanded Docker Compose escape linter; HTTP timeouts and Repository-layer `DatasetWritePolicy` enforcement.
- **TrueNAS 25.10 Write Paths & Async Reliability**: Fixed `replication.create` (PUSH snapshot-bound & unbound modes + `retention_policy`), `rsynctask.create` (Keychain SSH & manual), `ups.update` composite `driver$model`, `ftp.update` TLS cert validation, `callJob()` disconnect anti-hang, unified `TrueNasJobRunner`, and atomic `ActiveSession` switching.
- **Performance & Multi-Platform Polish**: Zero-port in-memory Demo NAS transport (macOS App Sandbox friendly), native `file_selector` pickers, 64 KB Android SAF streaming uploads, off-main-thread `Isolate.run` JSON decoding for `>64 KB` RPC frames, 2-minute incremental `reporting.get_data` System Pulse (~95% lower bandwidth), 68 parameter-level API contract CI gates, and macOS Universal (`x86_64 + arm64`) packaging.

### 简体中文

#### 核心亮点
- **全新品牌 Logo 与图文双语 README**：全端替换全新矢量 Logo（应用内矢量组件、Android 自适应图标、iOS/macOS/Windows 多分辨率 `.ico` 及 Linux GTK 窗口图标），配套中英双语桌面与移动端实机截图。
- **GA 级安全与签名加固**：Android 正式发布强制生产签名校验 + R8 混淆裁剪 + `apksigner` 验签拒绝 debug 证书；生物识别锁屏四层焦点/语义隔离与先解锁后重连；配置保险箱索引 HMAC 防篡改与恢复前 SHA-256 校验；Docker Compose 容器逃逸审计补全；Repository 层数据集写保护与 HTTP 超时闭环。
- **TrueNAS 25.10 写路径与异步引擎闭环**：全面修复 ZFS 复制、Rsync Keychain SSH、UPS 复合键、FTP TLS 证书等写接口；修复 `callJob()` 断连挂起并统一 `TrueNasJobRunner`；引入不可变 `ActiveSession` 消除切服残留。
- **性能与全平台体验升级**：纯内存零端口内置 Demo 沙盒（原生兼容 macOS 沙盒）、官方 `file_selector` 原生文件选择器、Android SAF 64 KB 流式上传、`>64 KB` 大帧独立 Isolate 解码、2 分钟增量系统脉搏（节流 ~95%）、68 项参数级契约 CI 门禁与 macOS Universal 双架构打包。
