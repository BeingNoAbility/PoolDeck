# Privacy Policy / 隐私政策 — PoolDeck

**Effective Date / 生效日期:** 2026-12-25  
**Developer / 开发者:** BeingNoAbility (PoolDeck Contributors)  
**Source Code / 开源仓库:** https://github.com/BeingNoAbility/PoolDeck

---

## English

### 1. Summary — Local-First, Zero Data Collection
PoolDeck is an independent, open-source client for managing your own TrueNAS 25.10+ server directly over your local network or private encrypted tunnel.
- **No personal data collection:** PoolDeck does **not** collect, store on developer servers, sell, or share any personal information, usage analytics, crash telemetry, advertising identifiers, or device fingerprints.
- **No developer-operated servers:** PoolDeck connects directly from your device to the TrueNAS server (and optional self-hosted Scrutiny server) that you explicitly configure. No traffic is proxied through any developer backend.

### 2. Data Stored Strictly on Your Device
All application state remains solely on your local device:
- **Credentials & Security Material:** Saved TrueNAS usernames/passwords, API keys, Trust-On-First-Use (TOFU) TLS certificate SHA-256 fingerprints, and local Config Vault encryption keys are stored strictly in your operating system's secure storage (Android Keystore, macOS Keychain, Windows Credential Locker, Linux Secret Service). On Android, cloud backup and device-to-device transfer are explicitly disabled (`android:allowBackup="false"`, `dataExtractionRules`, and `fullBackupContent` exclude all domains).
- **Preferences & Local Config Backups:** UI preferences (theme, language, Simple/Pro mode, card fold state) and encrypted local configuration snapshots are saved inside the app's private storage directory. You can delete any saved profile, credential, or local backup inside the app at any time, or remove all local data by uninstalling the app.

### 3. Network Connections Initiated by Your Actions
PoolDeck only performs network requests directly initiated by you:
- **Your TrueNAS & Scrutiny Servers:** Direct TLS/WSS JSON-RPC connections and HTTPS API calls to the hosts you configure, plus optional local-network mDNS discovery (`ACCESS_WIFI_STATE` / `CHANGE_WIFI_MULTICAST_STATE`) to find TrueNAS appliances on your LAN.
- **Optional External App Stores & Documentation Links:** If you explicitly subscribe to a third-party Docker Compose catalog (such as community app repositories) or open external documentation/tutorial/privacy links, your device fetches those public URLs directly from their respective hosts.
- **Optional On-Demand Version Check (Non-Play Builds Only):** On direct GitHub/desktop releases, tapping "Check for updates" sends a single manual, read-only request to the public GitHub Releases API to compare the latest release tag. PoolDeck performs zero background update polling and sends zero telemetry, cookies, account credentials, or device identifiers. Google Play builds omit this check completely and rely solely on Google Play for updates.
- **Remote Container Management Only:** PoolDeck's App Marketplace and Docker Compose import features only send container configuration payloads to your own TrueNAS server. PoolDeck never downloads, installs, or executes external code or APK packages on your Android device.

### 4. Permissions (Android)
- `INTERNET`: Connect to your TrueNAS server and user-selected public catalog/documentation URLs.
- `ACCESS_WIFI_STATE` & `CHANGE_WIFI_MULTICAST_STATE`: Discover TrueNAS appliances on your local network via mDNS.
- `USE_BIOMETRIC`: Optional on-device biometric app lock and confirmation before unlocking full management mode. Biometric verification is handled exclusively by the Android OS; PoolDeck never sees or stores biometric data.

### 5. Children's Privacy
PoolDeck is a server administration utility not directed at children under 13 and knowingly collects no personal data from anyone.

### 6. Changes & Contact
Any future updates to this Privacy Policy will be published transparently in this file in the public repository. For privacy questions or security reports, please open an issue at https://github.com/BeingNoAbility/PoolDeck/issues.

---

## 简体中文

### 1. 核心承诺：纯本地直连，零数据收集
PoolDeck 是一款独立开源的 TrueNAS 25.10+ 客户端，用于通过局域网或您的私有加密隧道直接管理您自己的 NAS 服务器。
- **零个人信息收集**：PoolDeck **不收集、不上传、不出售、不共享**任何个人身份信息、行为埋点、崩溃遥测、广告标识符或设备指纹。
- **无开发者中转服务器**：您的所有管理请求均由您的设备直连您自行填写的 TrueNAS（及可选的自托管 Scrutiny）地址，不经过任何开发者服务器中转。

### 2. 仅保存在本机的数据
- **凭据与安全密钥**：已保存的 TrueNAS 账号密码、API 密钥、首次信任（TOFU）TLS 证书 SHA-256 指纹以及本地配置保险箱主密钥，均严格存储在系统安全存储（Android Keystore、macOS 钥匙串、Windows 凭据管理器、Linux Secret Service）中。Android 版已显式关闭系统云备份与换机迁移导出（`android:allowBackup="false"` 并排除全部备份域）。
- **界面偏好与本地配置快照**：主题、语言、简洁/专业模式、卡片折叠记忆及加密后的配置快照仅保存在应用私有目录内；您随时可在应用内清除档案或卸载应用以彻底移除。

### 3. 仅由您主动触发的网络通信
- **您的 TrueNAS 与 Scrutiny 主机**：直连您配置的地址，以及在局域网内通过 mDNS 发现 TrueNAS 设备。
- **可选的外部应用商店索引与文档外链**：仅当您主动订阅社区 Docker Compose 商店源，或点击打开官方文档、安装教程与本隐私政策外链时，设备才会向对应公开地址发起请求。
- **可选的手动版本更新检测（仅限非 Google Play 渠道）**：在 GitHub 直装版与桌面端中，仅当您手动点击「检查更新」时，应用才会向公开的 GitHub Releases 接口发起一次只读请求以比对最新版本号；全程无后台静默轮询，不携带任何遥测数据、Cookie、账号凭据或设备标识。Google Play 渠道完全不含该检测逻辑，由 Google Play 统一管理更新。
- **仅远程编排服务端容器**：应用市场与自定义 Compose 功能仅向您自己的 TrueNAS 服务器下发 Docker 容器配置，移动端本地绝不下载、安装或执行任何外部代码或 APK。

### 4. Android 权限用途说明
- `INTERNET`：连接您的 TrueNAS 服务器及您主动打开的公开目录/文档链接。
- `ACCESS_WIFI_STATE`、`CHANGE_WIFI_MULTICAST_STATE`：在局域网内通过 mDNS 自动发现 TrueNAS 设备。
- `USE_BIOMETRIC`：可选的本机生物识别应用锁与高危操作解锁确认，验证完全由 Android 系统完成，应用无法读取或存储任何生物特征数据。

### 5. 政策更新与联系方式
本隐私政策如有更新将在开源仓库本文件中公开记录。如有隐私或安全疑问，请通过 https://github.com/BeingNoAbility/PoolDeck/issues 联系开发者。
