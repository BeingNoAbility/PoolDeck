<div align="center">

<img src="assets/branding/pooldeck_logo.svg" alt="PoolDeck Logo" width="112" height="112" />

# PoolDeck

**A calm, local-first, plain-language control deck for TrueNAS 25.10+ (25.10 / 26.x / 27.x / 28.x)**

**English** · [简体中文](README.zh-CN.md)

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-0284C7.svg)](LICENSE)
[![TrueNAS 25.10+ / 27.x](https://img.shields.io/badge/TrueNAS-25.10%2B%20%2F%2026.x--28.x-0D9488.svg)](https://www.truenas.com/)
[![Platforms](https://img.shields.io/badge/Platforms-Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20Android-1E293B.svg)](https://github.com/BeingNoAbility/PoolDeck/releases)
[![CI](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml/badge.svg)](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml)
[![Sponsor](https://img.shields.io/badge/Sponsor-Afdian-946CE6.svg?logo=githubsponsors&logoColor=white)](https://afdian.com/a/BeingNoAbility)

<br />

<img src="docs/images/en/desktop_overview.png" alt="PoolDeck Desktop Overview" width="100%" />

</div>

---

## What Is PoolDeck?

**PoolDeck** is an open-source, local-first desktop and mobile control deck for **TrueNAS** (**Linux**, **Windows**, **macOS**, and **Android**). It communicates directly over TrueNAS's official JSON-RPC 2.0 WebSocket API (`/api/current`) with zero third-party cloud relays and zero modifications to your TrueNAS OS.

Whether you are setting up your first home NAS or operating a multi-pool production box, PoolDeck pairs a clean, plain-language **Simple Mode** with a keyboard-driven **Pro Mode** covering visual drive bays, live System Pulse, 3-2-1 backup, family shared spaces, File Version History, App Center, dedicated KVM/LXC Virtualization, and full System Operations.

### Highlights

- **Official API & Adaptive Version Guard**: Automatically matches versioned protocol dialects (`TrueNAS 25.10` and `27.0+`) and verifies the server's live `core.get_methods` JSON Schema on connect. Unavailable features stay hidden, any write RPC with schema drift is locked safely on the client with a direct link to the native TrueNAS WebUI, and `READONLY_ADMIN` accounts are recognized cleanly without false-positive warnings.
- **Simple & Pro Dual-Mode Workspace**: Starts with a focused **Simple Mode** and welcoming first-launch setup branches (connect existing TrueNAS, prepare a new install, or explore the in-memory Demo NAS), while **Smart Presence** surfaces existing VMs, LXC containers, NFS shares, and replication tasks with live counts. Switch to **Pro Mode** anytime — or press **`Ctrl/⌘ + K`** to search live pools, shares, VMs, NICs, commands, and pages from the keyboard.
- **3-Tier Risk-Graded Safety**: Defaults to **Read-Only Mode** on initial sign-in (with local lock that preserves cached views, native `READONLY_ADMIN`, and TrueNAS 27.0 server-side `privilege.become_readonly`). Routine low-risk actions execute directly with an audit-ready **View RPC** toast, standard writes present a clean **Dry-Run** preview, and destructive operations require an explicit red high-impact confirmation (combining related checks like VM ZVOL cleanup in a single dialog).
- **Persistent Global Jobs & Alerts**: Monitor live TrueNAS background jobs (`core.get_jobs`) and review or dismiss active alerts from slide-over drawers mounted in every desktop and mobile top bar — never lose context while working across tabs.
- **Local-First Security**: mDNS LAN discovery, TOFU SHA-256 TLS certificate pinning, automatic LAN ↔ remote failover (Tailscale, ZeroTier, WireGuard, DDNS, custom ports), biometric app lock, explicit credential choices (revocable Device API Key, OS Keychain password, or session-only), and an AES-256-GCM (`PDV2`) encrypted Config Vault with HMAC index verification.

---

## Screenshots

### Visual Storage, Drive Bays & 3-2-1 Data Protection
Inspect ZFS pool health, expandable color-coded drive bays (`Data`, `Special`, `L2ARC`, `SLOG`, `Spare`), 24-hour thermal telemetry, native + optional Scrutiny S.M.A.R.T. health fusion, scheduled Scrub / Auto-TRIM / S.M.A.R.T. self-tests, and all five 3-2-1 backup engines (Periodic Snapshots, Cloud Sync, Encrypted Restic, ZFS Replication, Rsync).

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_storage.png" alt="Storage Pools and Drive Bays" width="100%" />
      <p align="center"><sub>Storage Pools, Expanded Drive Bays & SMART Health Badges</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_protection.png" alt="3-2-1 Data Protection Hub" width="100%" />
      <p align="center"><sub>3-2-1 Data Protection Posture & Five Backup Engines</sub></p>
    </td>
  </tr>
</table>

### Family Shared Spaces & Unified App Center
Create isolated SMB shared spaces with per-member permissions, File Version History (snapshots & safe clone recovery), 1-click SMB mounting, live SMB sessions (`smb.status`), WebShare, Native S3, TrueSearch, and a lightweight file browser — paired with Curated Home Scenarios, the 570+ Official TrueNAS Catalog, a security-linted Docker Compose importer, and live container logs.

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_spaces.png" alt="Family Shared Spaces" width="100%" />
      <p align="center"><sub>Family Shared Spaces, Permissions & Lightweight File Browser</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_apps.png" alt="Unified App Center" width="100%" />
      <p align="center"><sub>Curated Home Scenarios, Official Catalog & Compose Importer</sub></p>
    </td>
  </tr>
</table>

### Dedicated Virtualization & Grouped Pro Operations Hub
Manage KVM virtual machines (noVNC/SPICE console, devices, cloning, safe ZVOL cleanup) and TrueNAS 27.0 LXC system containers in their own top-level workspace, alongside a 4-group vertical System Operations console covering alerts & UPS, 21-check Security Audit & Config Vault, 2FA & TLS/ACME, 60-second anti-lockout networking (`br0` VM bridge wizard), system services, automation & boot environments, and general diagnostics.

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_virtualization.png" alt="Dedicated Virtualization Workspace" width="100%" />
      <p align="center"><sub>Dedicated Virtualization Workspace (KVM VMs & LXC Containers)</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_system_pro.png" alt="Pro Mode System Operations" width="100%" />
      <p align="center"><sub>4-Group System Operations & 60s Anti-Lockout Network Console</sub></p>
    </td>
  </tr>
</table>

### Keyboard-First Live Asset & Command Palette (`Ctrl/⌘ + K`)
Jump straight to live pools, shared spaces, VMs, NICs, quick commands, or any screen using `↑/↓` and `Enter` — with bilingual aliases and live match counts.

<p align="center">
  <img src="docs/images/en/desktop_command_palette.png" alt="Global Command Palette" width="82%" />
</p>

### Native Mobile Experience (Android)
Thumb-friendly **5-tab navigation** (`Home`, `Storage`, `Shares`, `Apps`, `System`) with a dedicated Storage & Drive Bays view, labeled `Simple / Pro` toggle, top-bar Jobs & Alerts drawers, instant server switcher, and native Android SAF streaming uploads & encrypted backup exports.

<p align="center">
  <img src="docs/images/en/mobile_showcase.png" alt="PoolDeck Mobile App Showcase" width="100%" />
</p>

---

## Feature Overview

| Area | Capabilities |
| :--- | :--- |
| **Overview & Live Pulse** | 44px semantic health strip, 4 KPI cards, 65/35 desktop split layout, real-time CPU sparkline, mutually-exclusive 3-segment Memory bar (`System/Apps` · `ZFS ARC` · `Free`), active NIC RX/TX throughput via incremental 2-minute `reporting.get_data` polling (5 refresh presets, automatic background pause), and global Jobs/Alerts top-bar drawers. |
| **Storage & Drive Health** | Animated pool gauges, expandable drive bays with 24h thermal telemetry & `disk.update` controls, layered native + optional **Scrutiny S.M.A.R.T.** health inspection, guided Pool Wizard & 4-step Serial-Number Disk Replacement, Scrub schedules, SSD Auto-TRIM, Pool Lifecycle (Import / Expand / Attach Mirror / ZFS Upgrade / Safe Export), and **Scheduled S.M.A.R.T. Self-Tests** (Short / Long / Conveyance via official `cronjob.*` + serial-pinned `smartctl`). |
| **3-2-1 Data Protection** | Unified 3-2-1 posture summary, guided backup wizard, Periodic Snapshots, Cloud Sync (with inline credential creation & verification), Encrypted Restic Cloud Backup, ZFS Replication (local & SSH), Rsync Tasks, and SSH Keychain (Ed25519 generation & host-key scan). |
| **Spaces, Sharing & Accounts** | 4-in-1 SMB Shared Space Wizard, SMB Share & Share-ACL editor, live **SMB sessions & open file locks** (`smb.status`), **WebShare** (with AI MCP controls), **Native S3** buckets & SigV4 access keys, **TrueSearch** file search, collapsible All-Datasets tree with inline property editor & encrypted dataset unlock/lock, **File Version History** (safe clone & rollback), lightweight File Browser (preview, TOFU HTTPS download, 64 KB streaming upload), NFS CRUD, iSCSI/NVMe-oF monitor, and unified local Users & Groups CRUD. |
| **Apps & Virtualization** | Curated Home Scenarios (Immich, Jellyfin, Tailscale/ZeroTier, qBittorrent, Syncthing, FileBrowser, OpenList), 570+ Official TrueNAS Catalog with multi-mount storage, GPU toggles & sequential bulk upgrades, security-linted Docker Compose importer + community stores, live container logs (`app.container_log_follow`), dedicated **KVM Virtual Machines** workspace (presets, noVNC/SPICE console, devices, clone, unified ZVOL cleanup), and TrueNAS 27.0 **LXC System Containers**. |
| **System Operations** | One-Click **Recommended Care Pack** (timezone/NTP/HTTPS + monthly Scrub + Auto-TRIM + SMART in one Dry-Run), unified Alerts/SMTP & USB **UPS** protection, System Services console (`service.control`, SSH key guard, SMB/NFS/FTP), **60s Anti-Lockout Network Console** & `br0` VM Bridge Wizard, Cron & Init/Shutdown scripts, OS Boot Environments, locally verified 2FA (RFC 6238), TLS Certificates & ACME DNS-01 authenticators, API Keys manager, and live API Compatibility Matrix. |
| **Security & Config Vault** | TOFU SHA-256 certificate pinning, biometric app lock with strict focus/semantics isolation, opt-in Android `FLAG_SECURE` screen-capture protection, OS Keychain-backed **AES-256-GCM (`PDV2`) Config Vault** with HMAC-verified index & official `config.upload` full-system restore, and **21-Check Security Audit** with in-app guided remediation. |

---

## Download & Installation

Pre-built binaries and `SHA256SUMS.txt` are published on [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases):

| Platform | Package | Notes |
| :--- | :--- | :--- |
| **Linux (x64)** | `pooldeck-*-linux-x64.tar.gz` | Extract and run `./pooldeck` (requires GTK 3 & `libsecret`) |
| **Windows (x64)** | `pooldeck-*-windows-x64.zip` | Extract and run `pooldeck.exe` |
| **macOS (Universal)** | `pooldeck-*-macos-universal.zip` | Extract `pooldeck.app` to Applications (Apple Silicon & Intel) |
| **Android (ARM64)** | `pooldeck-*-android-arm64-v8a.apk` | Recommended for 64-bit Android devices (R8-optimized, ~26 MB) |
| **Android (ARMv7)** | `pooldeck-*-android-armeabi-v7a.apk` | For 32-bit ARM Android devices (~24 MB) |

> **System Requirements**: Recommended for **TrueNAS 25.10 or newer (25.10 / 26.x / 27.x / 28.x)** via `/api/current`. Older releases exposing `/api/current` can still connect with a version notice while unsupported features stay hidden or locked.

---

## Quick Start

1. **Explore Without Hardware**: Launch PoolDeck and choose **Try Built-in Demo NAS** on the welcome screen to experience every screen, guardrail, App Center, Virtualization console, and File Version History locally in memory.
2. **Connect Your TrueNAS**:
   - Select your NAS from LAN mDNS auto-discovery or add a connection manually (supporting custom ports such as `192.168.1.50:8443` and optional remote VPN/DDNS endpoints for automatic failover).
   - Verify and pin the server's SHA-256 TLS certificate fingerprint on first connect (TOFU).
   - Start safely in **Read-Only Mode**, and toggle **Full Management Mode** whenever you are ready to make changes.

---

## Build from Source

Requires **Flutter 3.50.1+ (Dart 3.14+)** and **JDK 21** (for Android builds).

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_25_10_7_contracts_schema.json
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_27_0_0_contracts_schema.json

# Run locally
flutter run -d linux   # or windows / macos / android
```

For production Android release signing configuration, see [docs/RELEASE_SIGNING.md](docs/RELEASE_SIGNING.md).

---

## Support the Project

PoolDeck is free and open-source under the Apache-2.0 license. If PoolDeck saves you time managing your TrueNAS server, you can support ongoing development on [Afdian](https://afdian.com/a/BeingNoAbility) or via the GitHub **Sponsor** button.

---

## License & Disclaimer

Licensed under the **Apache License 2.0** — see [LICENSE](LICENSE).

TrueNAS is a registered trademark of iXsystems, Inc. PoolDeck is an independent open-source client project and is not affiliated with or endorsed by iXsystems, Inc.
