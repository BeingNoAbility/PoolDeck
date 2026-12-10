# Changelog

All notable changes to **PoolDeck** are documented in this file.
Every GitHub Release automatically extracts its corresponding version section from this changelog.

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
