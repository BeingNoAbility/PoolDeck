# PoolDeck

**English** | [简体中文](README.zh-CN.md)

**PoolDeck** is an open-source, 100% local-first, bilingual (English / 中文) desktop and mobile control deck for **official TrueNAS 25.04+ / 26.x / 27.x / 28.x**.

It brings a clean, warm, plain-language personal cloud experience to TrueNAS — **without modifying a single byte of the TrueNAS operating system** and **without any cloud account or relay server**.

---

## Why PoolDeck?

- **100% Vanilla TrueNAS, Zero OS Modification & Runtime API Version Auto-Lock**: Communicates exclusively through TrueNAS's official JSON-RPC 2.0 WebSocket API (`/api/current`). On connect, PoolDeck locally inspects `core.get_methods` against its built-in contract registry (zero silent external calls): harmless new fields stay green, while breaking write-RPC schema drifts in future TrueNAS releases automatically grey-out affected buttons, lock them at the transport layer, and offer a 1-click native TrueNAS WebUI fallback.
- **100% Local-First & Private**: Connects directly over your LAN (with mDNS discovery and TOFU SHA-256 self-signed TLS certificate pinning) and switches seamlessly to your own remote endpoint (Tailscale, ZeroTier, WireGuard, DDNS, or custom-port domain). Zero telemetry, zero cloud lock-in, and zero silent external network requests.
- **Safe by Default & Decoupled Credentials**: Starts in **Read-Only Inspection Mode** (transport-layer RPC write lock with zero API keys minted), supports TrueNAS `READONLY_ADMIN` accounts, lets you freely choose how credentials are stored (revocable Device API Key, OS Keychain password with zero NAS writes, or volatile session-only), and shows a transparent **Action Preview (Dry-Run)** before every write.
- **Built for Both Newcomers and Veterans (Simple / Pro Dual-Mode Workspace)**: Opens in a calm, plain-language **Simple Mode** by default (6 streamlined desktop sidebar sections, grouped mobile Manage screen, static contextual footer signposts — zero noisy marquees), paired with **Smart Presence Auto-Reveal** (existing VMs, NFS shares, or Restic/Replication tasks are automatically surfaced with live counts even in Simple Mode so veterans never lose visibility), a global **`Ctrl/⌘ + K` Command Palette** to jump directly to any feature, automatic **Read-Only Guardrails** over complex ACLs, and a 1-click **Pro Mode** toggle for full TrueNAS administration.
- **Set-and-Forget One-Click Normalizations**: Batch timezone/NTP/HTTPS, monthly Scrub, all-SSD Auto-TRIM, and scheduled S.M.A.R.T. tests in a single **Recommended Care Pack** Dry-Run; set up email alerts + USB **UPS power protection** on one Simple-Mode screen; and create/verify cloud storage credentials inline while setting up encrypted cloud backups.
- **Native Cross-Platform UX**: Dedicated high-density Desktop layouts (**Linux / Windows / macOS**) and thumb-friendly Mobile layouts (**Android**), built with Flutter.

---

## Who Is PoolDeck For?

| Audience | How PoolDeck Helps |
| :--- | :--- |
| **First-Time NAS Builders** | Walks you from bare drives to a protected ZFS pool, family accounts, SMB shared folders, and 1-click PC mounting with a 3-step guided checklist. |
| **Switchers from Commercial NAS** | Gives you the clarity of a consumer personal cloud — visual drive bays, live System Pulse, Time Machine snapshots, App Center, and quick file preview — backed by ZFS and official TrueNAS. |
| **Existing TrueNAS Users** | Inspect your production server safely in Read-Only mode. Legacy datasets with complex ACLs or non-standard ZFS pools are automatically protected against accidental overwrites. |

---

## Key Features

### Storage, Health & System Pulse
- **Visual Pool Capacity, Drive Bays & Full Pool Lifecycle**: Animated circular capacity gauges paired with collapsible color-coded drive bay racks (`Data`, `Special`, `L2ARC`, `SLOG`, `Spare`), drive temperatures, deep hardware detail sheets (24h min/avg/max thermal stats via `disk.temperature_agg`/`disk.temperature_alerts`, spindle RPM, standby/APM & bay label editing via `disk.update`, correlated drive alerts), 1-click online **ZFS Scrub**, **Scheduled Scrub CRUD** (`pool.scrub.*`), **SSD Auto-TRIM** (`pool.update`), plus full pool lifecycle operations: **Import Existing ZFS Pools** (`pool.import_find/import_pool`), **Online Expand** (`pool.expand`), **Attach Mirror Disk** (`pool.attach` with capacity check), **ZFS Feature Upgrade** (`pool.is_upgraded/upgrade` with irreversible red warning), and **Safe Pool Export** (`pool.export`, defaulting `destroy=false` with pool-name confirmation).
- **Guided ZFS Pool Wizard**: Smart drive grouping (never mixing HDD and NVMe automatically), clear redundancy explanations, mixed-drive bottleneck calculations with zero-waste recommendations, automatic SSD Auto-TRIM recommendation on all-SSD pools, and old-signature drive wipe (`disk.wipe`).
- **4-Step Guided Disk Replacement**: Identifies failing drives by **last-6 serial number** (immune to drive-letter drift across reboots), filters replacement candidates by capacity, and guides offline → swap → live ZFS Resilver.
- **Scheduled S.M.A.R.T. Disk Self-Tests (Short / Long / Conveyance)**: Restores scheduled SMART self-tests removed from the TrueNAS 25.10+ WebUI using 100% official `cronjob.*` + on-box `smartctl` / `lsblk` — pinned by drive serial number (immune to `/dev/sdX` drift), automatically skipping NVMe/USB drives on conveyance/HDD runs, detecting legacy TrueNAS 25.10 migrated SMART cron jobs, and supporting 1-click Run Now (`cronjob.run`) and Scrutiny installation.
- **Live System Pulse & Configurable Two-Tier Auto-Refresh**: Real-time CPU sparkline, load averages, Memory vs. ZFS ARC breakdown, and active NIC RX/TX throughput (`reporting.get_data`), with 5 persisted refresh presets (Real-Time 5s / Balanced 15s / Eco 30s / Low Power 60s / Manual Only) that pause automatically in the background to save battery and resume on foreground return.

### 3-2-1 Data Protection Hub
- **Unified Protection Posture & 3-2-1 Wizard**: Tracks all three protection layers in one place — Local Periodic Snapshots, Cloud Sync & Encrypted Restic Backups, and ZFS Replication & Rsync — with a plain-language **3-2-1 Backup Wizard** that prefills safe defaults.
- **5 Full-Lifecycle Backup Engines**: Create, edit, toggle, delete, trigger immediately, and abort **Periodic Snapshots** (`pool.snapshottask.*`), **Cloud Sync** (`cloudsync.*` for S3 / Aliyun OSS / Backblaze B2 / WebDAV / SFTP / GCS with client-side encryption), **Encrypted Deduplicated Cloud Backup / Restic** (`cloud_backup.*`), **ZFS Replication** (`replication.*`, local pool-to-pool or remote SSH), and **Rsync Tasks** (`rsynctask.*`).
- **Cloud Credentials & SSH Keychain Vault**: Manage cloud credentials with live connectivity verification (`cloudsync.credentials.verify`) and SSH Keychain pairs (`keychaincredential.*` with 1-click Ed25519 key generation and remote host-key scanning); all secret keys and passphrases are automatically redacted (`••••••`) in Dry-Run previews.

### Family Shared Spaces, Multi-Protocol Sharing, Accounts & File Browser
- **Shared-First, Dataset Tree, NFS & Block Storage, Users & Groups**: Switch cleanly across **SMB Shares** (now with full **SMB Share Edit**, official purpose presets including macOS Time Machine, guest access & ABE controls, and **Share-level ACL** editor while protecting complex ZFS filesystem ACLs), **All-Datasets Tree** (nested collapsible parent-child tree isolating `ix-apps`/`.system`, inline Dataset Properties editing, and **Encrypted Dataset Unlock/Lock**), **NFS & Block Storage** (full NFS CRUD with LAN CIDR presets, unrestricted-export warnings, Pro `maproot`/`mapall`, plus a collapsed read-only **iSCSI & NVMe-oF** targets & active sessions monitor), and **Users & Groups** (full local user editor with email, **SSH public key** binding, login shell, auxiliary groups, lock/password reset, plus local **Group CRUD** with custom GID for Docker `PGID` alignment).
- **4-in-1 Shared Space Wizard**: Creates an isolated ZFS dataset, applies family Read/Write/Hidden NFSv4 ACLs (preserving system/app ACLs), publishes the SMB share, enables SMB service, and schedules daily snapshots in one step.
- **Family Connection Cards & 1-Click SMB Mount**: Generates copy-ready Windows/macOS/mobile connection instructions and mounts SMB shares directly on desktop.
- **Time Machine Snapshots**: Automated snapshot presets, instant manual snapshots, non-destructive **Safe Clone Recovery** (with optional temporary SMB share), strong-confirmation Rollback, and single-snapshot deletion (`pool.snapshot.delete`).
- **Lightweight File Browser**: Browse directories, preview images and text files, download over TOFU-pinned HTTPS, create folders, and upload files up to 50 MB — with 1-tap bridges to FileBrowser or SMB mounting for bulk transfers and edits.

### App Center, Live Container Logs & KVM Virtual Machines
- **Curated Home Scenarios**: Guided setup for **Tailscale / ZeroTier** (zero-relay remote access), **Immich / PhotoPrism** (family photos), **Jellyfin** (home theater), **qBittorrent** (downloads), **Syncthing** (including Encrypted Friend Off-site Backup Vaults), **FileBrowser**, and **OpenList**.
- **TrueNAS Official App Catalog**: Browse and search all official TrueNAS catalog apps with relevance-ranked search, pure-local bilingual category icons, dynamic multi-mount **Additional Storage** (with read-only option), GPU passthrough toggles, upgrade previews, version rollback, and convert-to-custom.
- **Universal Docker Compose Importer & Community Stores**: Paste any `docker-compose.yml` or subscribe opt-in to `x-casaos` ZIP community stores (zero external sources enabled by default). Automatically adapts paths, checks TrueNAS reserved ports (`22/53/80/139/443/445/5353`), flags privileged/risky containers, and protects complex-ACL datasets from automatic `setacl` via a 3-layer **Dataset Write Policy**.
- **Online App Config & Real-Time Container Logs**: Inspect live installed app configs (`app.config`, even in Read-Only mode), edit Custom Compose YAML online with security linting and Dry-Run preview (`app.update`), and stream live container logs (`app.container_log_follow`) with multi-container switching, keyword filtering, pause, and copy.
- **KVM Virtual Machines (`vm.*` / `vm.device.*`) & Experimental Incus Read-Only Preview (`virt.instance.query`)**: Host KVM readiness strip (available RAM & max vCPUs), guided Create VM Wizard (Home Assistant OS / Ubuntu / Windows 11 / OpenWrt presets, auto `vm.random_mac`, ZVOL disk / ISO / NIC / noVNC attachment), full power lifecycle (`start`, graceful ACPI `stop`, `restart`, `poweroff`), 1-click **noVNC / SPICE Web Console** (`vm.get_display_web_uri`), full hardware device manager, cloning, safe deletion (defaults `zvols: false` with VM-name confirmation when destroying ZVOLs), plus a collapsed strictly read-only preview of TrueNAS 25.10 experimental Incus instances.

### System Operations Hub: Alerts, Services, Anti-Lockout Network, Automation, Boot & Security
- **Unified Alerts & Mail Center**: 3-step live notification pipeline check (Outbound SMTP → Admin Recipient Email → Active Alert Channels) with quick SMTP presets (QQ / 163 / Gmail / Outlook / Custom), test email delivery (`mail.send`), external channel CRUD & testing (`alertservice.*`: Email, Telegram, Slack, Mattermost, custom JSON), and per-class alert muting/frequency rules (`alertclasses.*`).
- **System Services Console**: Start, stop, restart, and configure autostart for all TrueNAS daemons (`service.*`), plus native guided & pro configuration sheets for **UPS** (brand quick-filter, USB/NUT driver & port choices), **SSH** (with anti-lockout SSH public-key guard before disabling password login), **SMB Global**, **NFS Global**, and **FTP**.
- **Anti-Lockout Network Console (`interface.*`, `network.configuration.*`, `staticroute.*`)**: Highlights the NIC carrying your active PoolDeck session (`interface.websocket_interface`), supports full DHCP / Static IP / alias / MTU / VLAN / Bridge editing, includes a **1-Click VM Bridge (`br0`) Wizard** that migrates your physical NIC IP to `br0` so VMs communicate seamlessly with the TrueNAS host, enforces TrueNAS's **two-phase 60-second anti-lockout commit** (`interface.commit` → live 60s countdown banner → `interface.checkin` to persist or `interface.rollback` to revert), plus Global Hostname/Gateway/DNS presets (AliDNS / DNSPod / Cloudflare / Google) and Static Routes CRUD.
- **Advanced Automation & Boot Environments (`cronjob.*`, `initshutdownscript.*`, `boot.environment.*`)**: Scheduled Cron Jobs CRUD with plain-language schedule presets, Run Now (`cronjob.run`), and stdout/stderr mail silence switches; Init/Shutdown Scripts (`PREINIT`/`POSTINIT`/`SHUTDOWN`, with 1-click Wake-on-LAN & sysctl templates); and OS **Boot Environments** manager with Boot Pool health & Scrub (`boot.get_state`/`boot.scrub`), 1-click **Activate on Reboot** for instant OS-upgrade rollback, Lock (`keep`), Clone, and Safe Delete (blocks deleting active, next-boot, or locked snapshots).
- **Anti-Lockout 2FA, TLS Certificates & ACME, System General, API Compatibility Matrix, NTP & API Keys**: Offline QR code provisioning (`user.renew_2fa_secret`) with mandatory local **RFC 6238 6-digit TOTP verification** before activating global 2FA (`auth.twofactor.update`); **WebUI TLS Certificates & ACME DNS-01 Authenticators** (`certificate.*`, `acme.dns.authenticator.*`) with expiry countdown, 1-click self-signed cert generation, active WebUI cert switching, active-cert delete guard, and secret-redacted Cloudflare/Route53/OVH authenticator CRUD; live local **API Compatibility Matrix** (`core.get_methods`); system timezone & **Force HTTP→HTTPS Redirect** (`system.general.*`); NTP servers (`system.ntpserver.*`); and an **API Keys Manager** (`api_key.*`) with active-session self-revocation protection.

### Security, Config Vault & Safety Baseline
- **TOFU TLS Pinning & 2FA**: Pins self-signed TrueNAS certificates by SHA-256 fingerprint (including built-in expired self-signed certs with a friendly notice), detects certificate rotation with side-by-side fingerprint diff, and supports full **2FA (TOTP)** login.
- **Encrypted Config Vault & Official Config Restore (`config.save` / `config.upload`)**: Downloads official TrueNAS configuration backups, encrypts sensitive archives locally with Keychain-backed **AES-256-GCM (`PDV2` with AAD)**, supports decrypt-on-export to USB / offline storage (including native Android SAF), and restores directly to TrueNAS via TOFU-pinned HTTPS `POST /_upload` (`config.upload`) from either an encrypted vault archive or a local `.db`/`.tar` file with mandatory hostname confirmation.
- **4-Domain 21-Check Pro Security Audit & 100% Native In-App Remediation**: Lazily audits Storage & Hardware, Data Protection & Backup, Identity & Network Security (TLS cert expiry, HTTPS redirect, alert channels, SMB guest exposure, unrestricted NFS exports, 2FA, SSH hardening), and Apps/VMs/NIC Runtime — presented in compact single-line collapsible rows with per-check persisted "Ignore", direct 1-click jump into PoolDeck's native remediation pages (**21 / 21 checks — 100%** closed natively in-app), and deep configuration Diff across VMs, NICs, Cron jobs, Init/Shutdown scripts, NFS shares, and Compose images/ports.

---

## Download & Installation

Pre-built binaries and `SHA256SUMS.txt` are available on the [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases) page:

| Platform | Package | Notes |
| :--- | :--- | :--- |
| **Linux (x64)** | `pooldeck-*-linux-x64.tar.gz` | Extract and run `./pooldeck` (requires GTK 3 & `libsecret`) |
| **Windows (x64)** | `pooldeck-*-windows-x64.zip` | Extract and run `pooldeck.exe` |
| **macOS** | `pooldeck-*-macos.zip` | Extract `pooldeck.app` to Applications |
| **Android (ARM64)** | `pooldeck-*-android-arm64-v8a.apk` | Recommended for modern Android devices (~22 MB) |
| **Android (ARMv7)** | `pooldeck-*-android-armeabi-v7a.apk` | For older 32-bit ARM Android devices (~20 MB) |

> **Compatibility**: Requires **TrueNAS 25.04+ (Fangtooth / Goldeye) or 26.x / 27.x / 28.x** with the official JSON-RPC 2.0 WebSocket API (`/api/current`). Built-in runtime `core.get_methods` schema diff automatically guards write actions across future TrueNAS releases. TrueNAS 24.10 and earlier are not supported.

---

## Quick Start

1. **Try Instantly Without a NAS**: Launch PoolDeck and click **Try Built-in Demo NAS** to explore the complete interface, guardrails, App Center, and Time Machine against an embedded local TrueNAS 25.10 simulator.
2. **Connect to Your TrueNAS**:
   - Pick your server from LAN auto-discovery or enter its LAN IP/hostname (custom ports like `192.168.1.50:8443` and optional remote VPN/domain endpoints like `nas.example.com:28443` are fully preserved).
   - Verify the SHA-256 certificate fingerprint on first connect (TOFU).
   - Start safely in **Read-Only Inspection Mode**, or unlock **Full Management Mode** whenever you are ready to create pools, spaces, or apps.

---

## Build from Source

Requires **Flutter 3.50+ (Dart 3.14+)**.

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_25_10_live_schema.json
dart run tool/api_contract_test/sync_official_api_matrix.dart --versions v25.10,v27.0,v27.1,v28.0

# Run locally
flutter run -d linux   # or windows / macos / android

# Build reproducible local Linux + split-ABI Android release packages
bash tool/release/build_release.sh v1.2.0
```

---

## License & Disclaimer

Licensed under the **Apache License 2.0** — see [LICENSE](LICENSE).

TrueNAS is a registered trademark of iXsystems, Inc. PoolDeck is an independent open-source client project and is not affiliated with or endorsed by iXsystems, Inc.
